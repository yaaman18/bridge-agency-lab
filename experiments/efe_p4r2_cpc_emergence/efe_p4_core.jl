module P4
using Random, TOML
const cfg=TOML.parsefile(joinpath(@__DIR__,"efe_p4_predictions.toml"))
params(k)=(; (Symbol(a)=>b for (a,b) in cfg[k])...)
const P=params("physics")
const M=params("model")
const G=params("gates")
const S=params("seeds")
const F=params("reversal")
const N=P.N
const SPEED=P.body_dt*P.body_thrust/P.body_drag
const C1=round(2-P.eta_w-P.mu_w,digits=2)
const C2=1-P.eta_w
const PairWord=Tuple{Int,Int}
splitid(i,n=3)=(1+div(i-1,n),mod1(i,n))
code(w,n=3)=n*(w[1]-1)+w[2]
site(j)=getindex.(Ref(P.sites),splitid(j))
near(x,y,j)=sum(abs2,(x,y).-site(j))<=P.radius^2
signbit4(v,k)=iszero((v-1)&(isodd(k) ? 2 : 1)) ? 1 : -1
polarity(w,k)=signbit4(w[cld(k,2)],k)
struct LocalObs
    w_here::Float64
    r_here::Int64
    e_body::Int64
    membrane::Int
    dx_prop::Float64
    dy_prop::Float64
end
mutable struct Agent
    tables::Vector{Matrix{Float64}}
    rng::Xoshiro
    elapsed::Int
end
function agent(seed,h)
    rng=Xoshiro(seed)
    f=h ? M.holistic_factor : 1.
    tables=[f .* (M.prior .+ M.width .* rand(rng,(h ? (9,16) : (3,4))...)) for _ in 1:(h ? 1 : 2)]
    Agent(tables,rng,0)
end

# BEGIN POLICIES
hol(a)=length(a.tables)==1
function say(a::Agent,m,learn)
    function draw(A,i)
        row=@view A[i,:]
        learn || return argmax(row)
        weights=row.^M.power
        searchsortedfirst(cumsum(weights),rand(a.rng)*sum(weights)) |> k->min(k,length(row))
    end
    hol(a) && return splitid(draw(a.tables[1],m),4)
    ntuple(k->draw(a.tables[k],splitid(m)[k]),2)
end
function posterior(A,v)
    v==0 && return fill(1/size(A,1),size(A,1))
    l=A[:,v]./vec(sum(A,dims=2))
    l./sum(l)
end
function belief(a::Agent,w)
    hol(a) && return posterior(a.tables[1],0 in w ? 0 : code(w,4))
    px,py=posterior(a.tables[1],w[1]),posterior(a.tables[2],w[2])
    kron(px,py)
end
function choose(a::Agent,o::LocalObs,p,visited)
    margin=o.e_body-(P.c_base+P.c_mem)*max(1,P.T-a.elapsed)
    risk=o.membrane<=M.mem_low ? M.risk : 1.
    best=-log(max(M.epsilon,margin>0 ? M.stay : 0.))
    action=0
    for j in 1:9
        j in visited && continue
        x,y=site(j)
        cost=P.c_move*ceil(Int,(abs(x-o.dx_prop)+abs(y-o.dy_prop))/SPEED)
        reserve=margin<=cost ? 0. : max(0.,1-cost/max(1,margin))
        r=-log(max(M.epsilon,reserve*p[j]*(p[j]+(1-p[j])*risk)))
        if r<best
            best,action=r,j
        end
    end
    action
end
function update!(a::Agent,m,w,kind)
    0 in w && return false
    if kind==:late
        p=belief(a,w)
        rand(a.rng)<min(1.,(p[m]+M.mh_bias)/(maximum(p)+M.mh_bias)) || return false
    end
    floor=M.floor*(hol(a) ? M.holistic_factor : 1.)
    for (k,A) in enumerate(a.tables)
        i,v=hol(a) ? (m,code(w,4)) : (splitid(m)[k],w[k])
        if kind==:miss
            A[i,v]=max(floor,A[i,v]*M.decay)
        else
            A[i,v]+=kind==:late ? M.late_boost : M.boost
            for j in axes(A,1)
                j==i || (A[j,v]=max(floor,A[j,v]*(kind==:late ? M.late_inhibit : M.inhibit)))
            end
        end
    end
    true
end
function forget!(a::Agent,o::LocalObs)
    o.e_body<M.urgent || return
    for A in a.tables, row in eachrow(A)
        avg=sum(row)/length(row)
        row .= M.retain .* row .+ (1-M.retain)*avg
    end
end
joined(o::LocalObs)=o.r_here>=P.threshold
identify(o::LocalObs)=o.r_here>0 ? something(findfirst(j->near(o.dx_prop,o.dy_prop,j),1:9),0) : 0
function sense(w,u,o::LocalObs)
    if u<=P.env_slots && w==(0,0) && o.w_here!=0
        return splitid(2u-(o.w_here>0))
    end
    w
end
function decode(w,k,o::LocalObs)
    i=cld(k,2)
    (o.w_here==0 || (!isodd(k) && w[i]==0)) && return Base.setindex(w,0,i)
    v=isodd(k) ? (o.w_here<0 ? 3 : 1) : w[i]+(o.w_here<0)
    Base.setindex(w,v,i)
end
function drive(o::LocalObs,target)
    dx,dy=target.-(o.dx_prop,o.dy_prop)
    dx!=0 ? (sign(dx),0.) : (0.,sign(dy))
end
# END POLICIES

mutable struct Body
    x::Float64
    y::Float64
    vx::Float64
    vy::Float64
    e::Int64
    m::Int
end
body(pos)=Body(pos...,0,0,P.E_init,P.M_max)
alive(b)=b.e>0 && b.m>0
mutable struct World
    R::Matrix{Int64}
    flux::Matrix{Int64}
    W::Matrix{Float64}
    prev::Matrix{Float64}
    env::Int64
    diss::Int64
    s::Body
    l::Body
end
world()=World(zeros(Int64,N,N),zeros(Int64,N,N),zeros(N,N),zeros(N,N),P.E_env,0,body(P.source),body(P.wait))
both(b)=alive(b.s)&&alive(b.l)
energy(b)=sum(b.R)+b.env+b.diss+b.s.e+b.l.e
cell(d)=(mod1(round(Int,d.x),N),mod1(round(Int,d.y),N))
quant(w)=abs(w)<=P.deadzone ? 0. : round(w*P.scale)/P.scale
observe(b,d)=LocalObs(quant(b.W[cell(d)...]),b.R[cell(d)...],d.e,d.m,d.x,d.y)
function wave!(b::World,pos,h)
    w,v=b.W,b.prev
    @inbounds for j in 1:N,i in 1:N
        c=w[i,j]
        lap=(((w[i==N ? 1 : i+1,j]+w[i==1 ? N : i-1,j])+w[i,j==N ? 1 : j+1])+w[i,j==1 ? N : j-1])-4*c
        v[i,j]=(C1*c-C2*v[i,j])+P.alpha*lap
    end
    v[pos...]+=h
    b.W,b.prev=v,w
    nothing
end
function diffuse!(b::World)
    R,f=b.R,b.flux
    fill!(f,0)
    @inbounds for j in 1:N,i in 1:N
        for (x,y) in ((i==N ? 1 : i+1,j),(i,j==N ? 1 : j+1))
            q=div(R[i,j]-R[x,y],P.D_div)
            f[i,j]-=q
            f[x,y]+=q
        end
    end
    R .+= f
end
function pay!(b,d,c)
    q=min(c,d.e)
    d.e-=q
    b.diss+=q
end
function release!(b,j,q)
    @assert b.env>=q
    b.R[site(j)...]+=q
    b.env-=q
end
# Axis guides arrest transverse velocity. Dock at the target within half a cell.
function axis(x,v,f,t)
    f==0 && return (x,0.)
    v+=P.body_dt*(P.body_thrust*f-P.body_drag*v)/P.body_mass
    x+=P.body_dt*v
    abs(t-x)<=P.dock ? (Float64(t),0.) : (x,v)
end
function step_body!(b,d,target)
    alive(d) || return
    fx,fy=drive(observe(b,d),target)
    pay!(b,d,P.c_base+P.c_mem+P.c_move*(fx!=0 || fy!=0))
    alive(d) || return
    i,j=cell(d)
    q=min(P.intake_max,P.E_max-d.e,b.R[i,j])
    d.e+=q
    b.R[i,j]-=q
    d.x,d.vx=axis(d.x,d.vx,fx,target[1])
    d.y,d.vy=axis(d.y,d.vy,fy,target[2])
end
function reset!(d,pos)
    d.x,d.y=pos
    d.vx=d.vy=0.
end
environment(j,u)=u==cld(j,2) ? (isodd(j) ? P.amp : -P.amp) : 0.
function pulse(w,t)
    k=cld(t,P.block)
    w[cld(k,2)]==0 ? 0. : P.amp*P.pulse[mod1(t,P.block)]*polarity(w,k)
end

Base.@kwdef mutable struct Stats
    late::Int=0
    novel::Int=0
    nl::Int=0
    nn::Int=0
    changed::Int=0
    received::Int=0
    full::Int=0
    sites::Int=0
    damage::Int=0
    tape::Vector{PairWord}=PairWord[]
    snap::Union{Nothing,Tuple{Agent,Agent}}=nothing
    finished::Bool=false
    trace::IOBuffer=IOBuffer()
end
function step!(b,u,j,training,released)
    amount=0
    if u==P.release && alive(b.s) && near(b.s.x,b.s.y,j)
        amount=alive(b.l)&&near(b.l.x,b.l.y,j) ? P.R_full : P.R_solo
    elseif u>P.release && training && !released && alive(b.l) && near(b.l.x,b.l.y,j)
        amount=P.R_late
    end
    amount>0 && release!(b,j,amount)
    # One local decision immediately after release. Ground truth is audit-only.
    hit=u==P.release && joined(observe(b,b.s))
    @assert hit==(amount==P.R_full)
    if u>=P.release && alive(b.l) && any(i->i!=j && near(b.l.x,b.l.y,i),1:9)
        b.l.m+=P.hazard_membrane_dmg
    end
    ol=observe(b,b.l)
    u>=P.release && diffuse!(b)
    amount,hit,ol
end
function cycle!(b,s,l,c,j,g,rng,z,tape=PairWord[])
    training=c<=P.train
    scripted=g in (:ORACLE_PAIR,:RANDOM_PAIR)
    reset!(b.s,P.source)
    reset!(b.l,P.wait)
    seen=word=sent=heard=(0,0)
    dest=first=meaning=0
    visited=Int[]
    p=zeros(9)
    released=found=false
    initial=observe(b,b.l).membrane
    for u in 1:P.T
        s.elapsed=l.elapsed=u-1
        if u==P.speak
            meaning=code(seen)
            word=scripted ? seen : say(s,meaning,training)
            sent=word
            if g==:YOKED_WAVE
                sent=tape[mod1(c,length(tape))]
            elseif g==:NO_COMM
                sent=(0,0)
            elseif g in (:MASK_SLOT1,:MASK_SLOT2,:SWAP_SLOT1,:SWAP_SLOT2)
                k=g in (:MASK_SLOT1,:SWAP_SLOT1) ? 1 : 2
                other=Base.setindex(seen,mod1(seen[k]+1,3),k)
                v=g in (:MASK_SLOT1,:MASK_SLOT2) ? 0 : say(s,code(other),false)[k]
                sent=Base.setindex(sent,v,k)
            end
        end
        t=u-P.speak+1
        if u<P.travel
            wave!(b,Tuple(P.source),environment(j,u))
            seen=sense(seen,u,observe(b,b.s))
        elseif P.speak<=u<P.choose
            if mod1(t,P.block)==1 && g!=:NO_COMM
                pay!(b,b.s,P.c_emit)
            end
            wave!(b,cell(b.s),alive(b.s) ? pulse(sent,t) : 0.)
            if mod1(t,P.block)==1+P.read_delay
                heard=decode(heard,cld(t,P.block),observe(b,b.l))
            end
            u==P.choose-1 && both(b) && push!(z.tape,word)
        else
            wave!(b,(1,1),0.)
        end
        if u==P.choose
            if g==:SHUFFLE_WAVE
                noise=splitid(rand(rng,1:16),4)
                z.changed+=noise!=heard
                z.received+=1
                heard=noise
            end
            p=belief(l,heard)
            first=dest=g==:ORACLE_PAIR ? j : g==:RANDOM_PAIR ? rand(rng,1:9) : choose(l,observe(b,b.l),p,visited)
        end
        q,hit,ol=step!(b,u,j,training,released)
        released |= q in (P.R_full,P.R_late)
        if u==P.release
            if q==P.R_full
                z.full+=1
                z.sites |= 1<<(j-1)
            end
            if training && alive(b.s) && (scripted || update!(s,meaning,word,hit ? :hit : :miss))
                pay!(b,b.s,P.c_upd)
            end
        end
        if u>=P.release && !found && alive(b.l)
            m=identify(ol)
            if m!=0
                found=true
                if training && (scripted || update!(l,m,heard,ol.membrane==initial ? :hit : :late))
                    pay!(b,b.l,P.c_upd)
                end
            elseif training && dest!=0 && near(ol.dx_prop,ol.dy_prop,dest) && ol.membrane<initial && length(visited)<P.retries
                push!(visited,dest)
                dest=g==:RANDOM_PAIR ? rand(rng,setdiff(1:9,visited)) : choose(l,ol,p,visited)
            end
        end
        step_body!(b,b.s,u<P.travel ? Tuple(P.source) : u<P.choose ? Tuple(P.talk) : site(meaning))
        step_body!(b,b.l,dest==0 ? Tuple(P.wait) : site(dest))
        if training && !scripted
            forget!(s,observe(b,b.s))
            forget!(l,observe(b,b.l))
        end
        if u==P.T
            b.env+=sum(b.R)
            fill!(b.R,0)
        end
        @assert energy(b)==P.E_env+2P.E_init
        both(b) || break
    end
    z.damage+=initial-b.l.m
    print(z.trace,(c,j,word,heard,first,b.s.e,b.l.e,b.s.m,b.l.m,b.env,b.diss,maximum(abs,b.W)))
    first
end
function schedule(seed)
    rng=Xoshiro(seed)
    v=Int[]
    for block in 1:3
        a=shuffle(rng,M.train)
        for half in (a[1:3],a[4:6])
            rest=setdiff(M.train,half)
            append!(v,vec(permutedims(hcat(half,shuffle(rng,rest)))))
        end
    end
    for _ in 1:2
        append!(v,vec(permutedims(hcat(shuffle(rng,M.unseen),shuffle(rng,M.unseen)))))
    end
    v
end
function episode(seed,g,tape=PairWord[])
    b=world()
    z=Stats()
    rng=Xoshiro(S.rng_origin-seed)
    a,d=agent(2seed,g==:HOLISTIC_9),agent(2seed+1,g==:HOLISTIC_9)
    for (c,j) in enumerate(schedule(seed))
        if g==:MEM_RESET
            a.tables=agent(2seed,false).tables
            d.tables=agent(2seed+1,false).tables
        end
        s,l=isodd(c) ? (a,d) : (d,a)
        k=cycle!(b,s,l,c,j,g,rng,z,tape)
        both(b) || return z
        if P.late_start<=c<=P.train
            z.late+=k==j
            z.nl+=1
        elseif c>P.train
            z.novel+=k==j
            z.nn+=1
        end
        c==P.train && (z.snap=deepcopy((a,d)))
        b.s,b.l=b.l,b.s
    end
    z.finished=true
    z
end
end
