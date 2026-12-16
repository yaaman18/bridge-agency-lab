module EFEP3Core
using TOML
export P,G,F,seeds,predictions,phenomenal_claim,World,Agent,LocalObs,GROUPS,
       act!,step!,step_wave!,step_body!,observe,energy,policy,episode,
       STAY,PROBE_N,PROBE_S,M,Audit,plan!,train!,I_epi,Risk_int,IDLE

const phenomenal_claim = :not_certified
const config = TOML.parsefile(joinpath(@__DIR__, "efe_p3_predictions.toml"))
@assert Symbol(config["meta"]["phenomenal_claim"]) === phenomenal_claim
section(name) = (; (Symbol(k)=>v for (k,v) in config[name])...)
const P,G,F,seeds = section("physics"),section("gates"),section("efe"),section("seeds")
const predictions = config["predictions"]
const N = P.grid_n
const E0 = P.e_env_init + P.e_body_init
@assert P.dx == 1.0 && P.dt == P.body_dt && P.u_release == P.u_explore_end+1
const C1 = (2.0-P.wave_damp)-P.wave_mu
const C2 = 1.0-P.wave_damp

mutable struct SplitMix64
    state::UInt64
end
function draw!(rng::SplitMix64)
    rng.state += 0x9e3779b97f4a7c15
    z = rng.state
    z = (z ⊻ (z >> 30)) * 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) * 0x94d049bb133111eb
    return z ⊻ (z >> 31)
end
side!(rng) = 1 + Int(draw!(rng) >> 63)

struct LocalObs
    r_here::Int64
    r_l::Int64
    r_r::Int64
    r_u::Int64
    r_d::Int64
    w_here::Float64
    w_l::Float64
    w_r::Float64
    w_u::Float64
    w_d::Float64
    vx::Float64
    vy::Float64
    dx_prop::Float64
    dy_prop::Float64
    e_body::Int64
    membrane::Int64
end

# BEGIN POLICIES
const M=section("model")
const GROUPS=(:TRM_ADAPT,:TRM_ADAPT_RL,:TRM_RL_STOP,:NONREC_MATCH,:NONREC_CHEAP,
    :TRM_FIXED_K0,:TRM_FIXED_K1,:TRM_FIXED_K3,:TRM_PA_SHUFFLE,
    :ABL_AUE_ZERO,:ABL_HEAD_ZERO,:ABL_BUF_ZERO,:SWAP_HISTORY)
const INTERVENTIONS=(:ABL_AUE_ZERO,:ABL_HEAD_ZERO,:SWAP_HISTORY)
const IDLE,LEFT,RIGHT,UP,DOWN=0,1,2,3,4
const STAY,PROBE_N,PROBE_S=0,1,2
const BURN=P.c_base+P.c_mem+P.c_head
const SPEED=P.body_dt*P.body_thrust/P.body_drag
const SITES=Tuple(Tuple(v) for v in P.sites)
const SIGNS=Tuple(Tuple(v) for v in P.signs)
const PRIOR=(0.5,0.5)
const Example=NTuple{3,Int}
polarity(k)=k==1 ? 1 : -1
target(k)=k<=2 ? (0,polarity(k)*P.probe_dist) : SITES[k-2]
function uniform!(rng,n)
    d=UInt64(n)
    while true
        v=draw!(rng)
        v>=mod(-d,d) && return Int(mod(v,d))+1
    end
end
function permute!(v,rng)
    for j in length(v):-1:2
        i=uniform!(rng,j)
        v[i],v[j]=v[j],v[i]
    end
    v
end

# Each scalar product accumulated into a sum counts once. Standalone products,
# additions, bias shifts, divisions and nonlinearities are not MACs.
Base.@kwdef mutable struct Audit
    reserved::Int=0
    executed::Int=0
    rounds::Int=0
    paid::Int=0
    forward::Int=0
    backward::Int=0
    head::Int=0
    optimizer::Int=0
end
training(m)=m.forward+m.backward+m.head+m.optimizer
function mac!(m,part,x,y,z)
    setfield!(m,part,getfield(m,part)+1)
    x*y+z
end
function product(m,part,A,x)
    y=zeros(size(A,1))
    for i in eachindex(y), j in eachindex(x)
        y[i]=mac!(m,part,A[i,j],x[j],y[i])
    end
    y
end
function outer!(m,d,y,x)
    for j in eachindex(x), i in eachindex(y)
        d[i,j]=mac!(m,:backward,y[i],x[j],d[i,j])
    end
end
onehot(x,n)=[Float64(i==x) for i in 1:n]
function soft(v)
    p=exp.(v .- maximum(v))
    p ./ foldl(+,p)
end
transition(w)=hcat((soft(view(w,:,i)) for i in 1:6)...)
mutable struct Memory
    q::NTuple{2,Float64}
    buf::Vector{Example}
    weights::Vector{Matrix{Float64}}
end
function initial(kind,seed)
    rng=SplitMix64(UInt64(seed) ⊻ 0x243f6a8885a308d3)
    init(n,d)=[M.init_scale*(Float64(draw!(rng)>>11)*0x1p-52-1.0) for i in 1:n,j in 1:d]
    if kind in (:NONREC_MATCH,:NONREC_CHEAP)
        return [init(M.hidden,9),init(6,M.hidden),zeros(M.hidden,1),zeros(6,1)]
    end
    w=[init(6,6)]
    kind==:TRM_RL_STOP || push!(w,reshape(copy(M.prior),4,1))
    w
end
Base.@kwdef mutable struct Agent
    kind::Symbol
    seed::Int
    rng::SplitMix64
    mem::Memory
    audit::Audit=Audit()
    we_rl_shadow::Union{Nothing,Matrix{Float64}}=kind==:TRM_ADAPT ? reshape(copy(M.prior),4,1) : nothing
    shadow_audit::Audit=Audit()
    shadow_k::Int=0
    elapsed::Int=0
    choice::Int=0
    first_choice::Int=0
    bad::BitVector=falses(6)
    seen::BitVector=falses(2)
    samples::Vector{Float64}=zeros(4)
    last::Int=-1
    points::Int=0
    decoded::Tuple{Int,Int}=(0,0)
    source::Int=0
    pa::Vector{Float64}=fill(1/6,6)
    label::Int=0
    membrane::Int=P.membrane_max
    k::Int=0
    debit::Int=0
    inferred::Bool=false
end
function policy(kind,seed)
    @assert kind in GROUPS || kind in (:ORACLE,:UNIFORM_6)
    Agent(kind=kind,seed=seed,rng=SplitMix64(UInt64(seed) ⊻ 0xd1b54a32d192ed03),
          mem=Memory(PRIOR,Example[],initial(kind,seed)))
end
function intervene!(a,which,donor)
    if which==:ABL_AUE_ZERO
        a.mem.q=PRIOR
    elseif which==:ABL_HEAD_ZERO
        a.mem.weights=initial(a.kind,a.seed)
    elseif which==:ABL_BUF_ZERO
        empty!(a.mem.buf)
    elseif which==:SWAP_HISTORY
        a.mem=deepcopy(donor)
    end
end
function anchor!(a,c,donor)
    if a.kind != :SWAP_HISTORY || c==F.swap_cycle
        intervene!(a,a.kind,donor)
    end
    a.elapsed=a.choice=a.first_choice=a.points=a.label=a.k=a.debit=a.source=0
    a.last=-1
    a.decoded=(0,0)
    a.inferred=false
    fill!(a.pa,1/6)
    fill!(a.bad,false)
    fill!(a.seen,false)
    fill!(a.samples,0)
end
function features(z,prev,r,rl)
    delta=h=0.0
    for i in eachindex(z)
        delta+=abs(z[i]-prev[i])
        z[i]>0 && (h-=z[i]*log(z[i]))
    end
    [1.0,rl ? Float64(r==0) : delta,maximum(z),h/log(6.0)]
end
function uncertainty(m,part,w,phi)
    t=0.0
    for i in 1:4
        t=mac!(m,part,w[i],phi[i],t)
    end
    1.0/(1.0+exp(-t))
end
function mlp(m,part,w,x,r)
    input=vcat(onehot(x,6),onehot(r,3))
    b1,b2=vec(w[3]),vec(w[4])
    hidden=tanh.(product(m,part,w[1],input) .+ b1)
    soft(product(m,part,w[2],hidden) .+ b2),hidden,input
end
function infer!(a,e)
    x,r=a.decoded
    m,w,k=a.audit,a.mem.weights,a.kind
    a.k=0
    fill!(a.pa,1/6)
    before=m.executed
    m.reserved+=M.mac_limit
    a.inferred=true
    if k in (:NONREC_MATCH,:NONREC_CHEAP)
        units=k==:NONREC_MATCH ? M.kmax : 1
        if e>=units*P.c_rec
            a.pa=first(mlp(m,:executed,w,x,r))
            @assert m.executed-before==M.mac_limit
            a.k=units
        end
    else
        z=onehot(x,6)
        A=transition(w[1])
        limit=k==:TRM_FIXED_K0 ? 0 : k==:TRM_FIXED_K1 ? 1 : M.kmax
        limit==0 && (a.pa=z)
        active=true
        shadow=a.we_rl_shadow!==nothing
        a.shadow_k=0
        for t in 1:limit
            e>=P.c_rec || break
            e-=P.c_rec
            prev=z
            if r>0
                # Only the shadow can continue beyond the paid trajectory.
                z=product(active ? m : a.shadow_audit,:executed,A,prev)
                r-=1
            end
            if shadow
                a.shadow_k=t
                err_rl=uncertainty(a.shadow_audit,:executed,a.we_rl_shadow,features(z,prev,r,true))
                shadow=!(err_rl<M.tau || e<=M.guard)
            end
            if !active
                shadow || break
                continue
            end
            a.k=t
            a.pa=z
            if k==:TRM_RL_STOP
                (r==0 || e<=M.guard) && break
            else
                phi=features(z,prev,r,k==:TRM_ADAPT_RL)
                err=uncertainty(m,:executed,w[2],phi)
                if !(k in (:TRM_FIXED_K1,:TRM_FIXED_K3)) && (err<M.tau || e<=M.guard)
                    active=false
                    shadow || break
                end
            end
        end
        k==:TRM_PA_SHUFFLE && permute!(a.pa,a.rng)
    end
    @assert m.executed-before<=M.mac_limit
    a.debit=a.k*P.c_rec
    m.rounds+=a.k
end

# Full batch cross entropy. The detached BCE has no path into dP.
function head_grad!(m,d,w,phi,z,g,age)
    err=uncertainty(m,:head,w,phi)
    grad=(err-(argmax(z) != g))*M.head_decay^age/M.kmax
    for j in 1:4
        d[j]=mac!(m,:head,grad,phi[j],d[j])
    end
end
function bptt!(m,d,w,A,buf,rl,shadow=nothing)
    dp=zeros(6,6)
    for (index,(x,r,g)) in enumerate(buf)
        states=[onehot(x,6)]
        for t in 1:M.kmax
            prev=last(states)
            z=t<=r ? product(m,:forward,A,prev) : prev
            push!(states,z)
            if length(w)>1
                phi=features(z,prev,max(0,r-t),rl)
                head_grad!(m,d[2],w[2],phi,z,g,length(buf)-index)
                if shadow!==nothing
                    head_grad!(shadow...,features(z,prev,max(0,r-t),true),z,g,length(buf)-index)
                end
            end
        end
        dz=zeros(6)
        dz[g]=-1/last(states)[g]
        for t in M.kmax:-1:1
            t>r && continue # identity: dP += 0, dz unchanged
            outer!(m,dp,dz,states[t])
            t>1 && (dz=product(m,:backward,transpose(A),dz))
        end
    end
    for j in 1:6
        proj=0.0
        for i in 1:6
            proj=mac!(m,:backward,A[i,j],dp[i,j],proj)
        end
        for i in 1:6
            d[1][i,j]=A[i,j]*(dp[i,j]-proj)
        end
    end
end
function mlp_grad!(m,d,w,buf)
    for (x,r,g) in buf
        p,h,v=mlp(m,:forward,w,x,r)
        p[g]-=1
        vec(d[4]) .+= p
        outer!(m,d[2],p,h)
        dh=product(m,:backward,transpose(w[2]),p)
        for i in eachindex(h)
            dh[i]*=1-h[i]*h[i]
        end
        vec(d[3]) .+= dh
        outer!(m,d[1],dh,v)
    end
end
function adam!(m,w,d,mom,var,t,n,ishead)
    for i in eachindex(w)
        prior=ishead ? M.prior[i] : 0.0
        part=ishead ? :head : :optimizer
        grad=mac!(m,part,ishead ? M.head_l2/n : M.l2,w[i]-prior,d[i]/n)
        mom[i]=mac!(m,part,M.beta1,mom[i],(1-M.beta1)*grad)
        var[i]=mac!(m,part,M.beta2,var[i],(1-M.beta2)*(grad*grad))
        step=(mom[i]/(1-M.beta1^t))/(sqrt(var[i]/(1-M.beta2^t))+M.adam_eps)
        w[i]=mac!(m,part,-M.lr,step,w[i])
    end
end
function train!(a)
    m,w,buf=a.audit,a.mem.weights,a.mem.buf
    @assert 1<=length(buf)<=F.capacity
    nonrec=a.kind in (:NONREC_MATCH,:NONREC_CHEAP)
    mom,var,d=zero.(w),zero.(w),zero.(w)
    sw=a.we_rl_shadow
    if sw!==nothing
        sm,sv,sd=zero(sw),zero(sw),zero(sw)
    end
    for t in 1:M.epochs
        foreach(v->fill!(v,0),d)
        if nonrec
            mlp_grad!(m,d,w,buf)
        else
            if sw===nothing
                bptt!(m,d,w,transition(w[1]),buf,a.kind==:TRM_ADAPT_RL)
            else
                fill!(sd,0)
                bptt!(m,d,w,transition(w[1]),buf,false,(a.shadow_audit,sd,sw))
                adam!(a.shadow_audit,sw,sd,sm,sv,t,length(buf),true)
                @assert all(isfinite,sw)
            end
        end
        for i in eachindex(w)
            adam!(m,w[i],d[i],mom[i],var[i],t,length(buf),!nonrec && i==2)
            @assert all(isfinite,w[i])
        end
    end
end

slot(elapsed)=mod(div(elapsed,P.probe_obs_gap),4)+1
function band(v)
    x=abs(v)
    x<=P.windows[1] ? 0 : x<P.windows[2] ? 1 : x<P.windows[3] ? 2 : 3
end
function decode(v)
    r=band(v[1])
    # Slot 1 follows its own duplicate in slot 4. Its band therefore
    # survives the second-tick overshoot following a sign reversal.
    all(z->band(z)>0,v) && sign(v[1])==sign(v[4]) || return (0,0)
    x=findfirst(==(ntuple(i->Int(sign(v[i])),3)),SIGNS)
    isnothing(x) ? (0,0) : (x,r)
end
consistent(v)=decode(v)[1]>0 && all(z->band(z)==band(v[1]),v)
allow_relaxed(a,k)=a.mem.q[k]>=0.5 && a.decoded[1]==0 &&
    mod(a.elapsed+1,P.probe_obs_gap)==2
function sample!(a,w)
    gap=P.probe_obs_gap
    # Prefer block ends. If waiting would lose the fourth sample, use
    # the arrival phase and retain it for the entire sequence.
    u=a.elapsed+1
    last_start=P.u_explore_end-3gap
    if a.points>0
        a.elapsed-a.last<gap && return false
        a.elapsed-a.last==gap || (a.points=0)
    end
    if a.points==0
        u<=last_start || return false
        u<=(last_start÷gap)*gap && mod(u,gap)!=0 && return false
    end
    a.samples[slot(a.elapsed)]=w
    a.last=a.elapsed
    a.points+=1
    a.points==4
end
function posterior(q,k,c)
    v=ntuple(i->begin
        p=i==k ? F.p_info : F.p_noise
        q[i]*(c ? p : 1-p)
    end,2)
    mass=v[1]+v[2]
    (v[1]/mass,v[2]/mass),mass
end
function I_epi(q,k)
    k in (1,2) && q[k]>0 && q[3-k]>0 || return 0.0
    info=0.0
    for c in (true,false)
        _,mix=posterior(q,k,c)
        for i in (k,3-k)
            p=i==k ? F.p_info : F.p_noise
            p=c ? p : 1-p
            info+=q[i]*p*log(p/mix)
        end
    end
    max(0.0,info)
end
travel(x,y,k)=ceil(Int,(abs(target(k)[1]-x)+abs(target(k)[2]-y))/SPEED)
function go(a,x,y,e,wait,j,p)
    moves=travel(x,y,j+2)
    cost=P.c_move*moves
    (a.bad[j] || e<=BURN*max(wait,moves)+cost) && return 0.0
    max(0.0,1.0-cost/max(1,e-BURN*wait))*p
end
function survival(a,o,k)
    x,y=o.dx_prop,o.dy_prop
    e=o.e_body-a.debit
    wait=max(0,P.u_explore_end-a.elapsed)
    e>0 && o.membrane>0 || return 0.0
    k>=3 && return go(a,x,y,e,wait,k-2,a.pa[k-2])
    wait>0 || return 0.0
    if k==STAY
        dt=min(wait,F.t_macro_max)
        return maximum(j->go(a,x,y,e-BURN*dt,wait-dt,j,a.pa[j]),1:6)
    end
    a.seen[k] && return 0.0
    moves=travel(x,y,k)
    dt=moves+3P.probe_obs_gap
    dt<=wait || return 0.0
    cost=moves*P.c_move
    left=e-BURN*dt-cost
    px,py=target(k)
    # Before seeing the code, marginalize the six symmetric possible targets.
    # A consistent informative sample resolves the target in the internal
    # continuation estimate. No hypothetical predictor runs are free.
    expected=0.0
    for c in (true,false)
        post,mass=posterior(a.mem.q,k,c)
        confidence=c ? post[k] : 0.0
        for j in 1:6
            best=0.0
            for i in 1:6
                p=confidence*(i==j)+(1-confidence)*a.pa[i]
                best=max(best,go(a,px,py,left,wait-dt,i,p))
            end
            expected+=mass*best/6
        end
    end
    max(0.0,1.0-cost/max(1,e-BURN*wait))*expected
end
Risk_int(a,o,k)=-log(max(survival(a,o,k),F.eps))
function plan!(a,o)
    best=Inf
    pick=STAY
    for k in (1,2,3,4,5,6,7,8,0)
        info=0.0
        if k in (1,2)
            (a.elapsed>=P.u_explore_end || a.seen[k] ||
             a.elapsed+travel(o.dx_prop,o.dy_prop,k)+3P.probe_obs_gap>P.u_explore_end) && continue
            info=I_epi(a.mem.q,k)
        end
        score=Risk_int(a,o,k)-info
        if score<best
            best,pick=score,k
        end
    end
    a.choice=pick
end
function local_site(o)
    for (i,(x,y)) in enumerate(SITES)
        (x-o.dx_prop)^2+(y-o.dy_prop)^2<=P.hazard_radius^2 && return i
    end
    0
end
function perceive!(a,o)
    if o.e_body<P.e_forget_thresh
        a.mem.q=ntuple(i->F.forget*a.mem.q[i]+(1-F.forget)*0.5,2)
    end
    j=local_site(o)
    if j>0 && o.r_here>0
        @assert a.label in (0,j)
        a.label=j
    end
    if o.membrane<a.membrane
        # Damage precedes displacement.
        for (i,(x,y)) in enumerate(SITES)
            dx=o.dx_prop-P.body_dt*o.vx-x
            dy=o.dy_prop-P.body_dt*o.vy-y
            if dx^2+dy^2<=P.hazard_radius^2 && !a.bad[i]
                a.bad[i]=true
                a.choice=STAY
                if count(a.bad)<=F.retries
                    best=-Inf
                    for l in 1:6
                        if !a.bad[l] && a.pa[l]>best && survival(a,o,l+2)>0
                            a.choice=l+2
                            best=a.pa[l]
                        end
                    end
                end
            end
        end
    end
    a.membrane=o.membrane
end
function steer(o,k)
    x,y=target(k)
    coast=(1-P.body_dt*P.body_drag)/P.body_drag/2
    dx=x-o.dx_prop-coast*o.vx
    dy=y-o.dy_prop-coast*o.vy
    max(abs(dx),abs(dy))<SPEED/2 && return IDLE
    abs(dx)>abs(dy) ? (dx<0 ? LEFT : RIGHT) : (dy<0 ? DOWN : UP)
end
# plan! is evaluated on private copies before the real inference debit.
function decide!(a,o)
    if a.decoded[1]>0 && !a.inferred
        infer!(a,o.e_body)
    end
    plan!(a,o)
end
function counterfactual(a,o,donor)
    picks=Int[]
    baseline_debit=0
    for kind in (:TRM_ADAPT,INTERVENTIONS...)
        b=deepcopy(a)
        intervene!(b,kind,donor)
        if b.decoded[1]>0 && !b.inferred
            infer!(b,o.e_body)
        end
        kind==:TRM_ADAPT && (baseline_debit=b.debit)
        b.debit=baseline_debit # clamp the planner's remaining balance
        plan!(b,o)
        push!(picks,b.choice)
    end
    picks
end
function act!(a::Agent,o::LocalObs,probe_log=nothing)
    a.debit=0
    perceive!(a,o)
    k=a.choice
    event=false
    if k in (1,2) && a.elapsed<P.u_explore_end && !a.seen[k]
        x,y=target(k)
        if abs(o.dx_prop-x)<0.5 && abs(o.dy_prop-y)<0.5 && sample!(a,o.w_here)
            decoded=decode(a.samples)
            valid=consistent(a.samples)
            relaxed=allow_relaxed(a,k) && decoded[1]>0
            a.mem.q=first(posterior(a.mem.q,k,valid))
            a.seen[k]=true
            a.points=0
            # The role observation always uses strict four-band consistency.
            # At the forced second-tick phase the code can be read even
            # when a switching slot crosses the band edge. Do not promote C.
            if valid || relaxed
                a.inferred=false
                a.decoded=decoded
                a.source=k
            end
            event=true
        end
    end
    if a.elapsed==0 || event || a.elapsed==P.u_explore_end
        if !isnothing(probe_log) && (a.elapsed==0 || event)
            probe_log[event ? k : 0]=(deepcopy(a),o)
        end
        decide!(a,o)
        if a.elapsed==P.u_explore_end && a.choice>=3
            a.first_choice=a.choice-2
        end
    end
    a.elapsed+=1
    a.choice==STAY ? IDLE : steer(o,a.choice)
end
# END POLICIES

mutable struct World
    R::Matrix{Int64}
    R_next::Matrix{Int64}
    W::Matrix{Float64}
    W_prev::Matrix{Float64}
    E_env::Int64
    E_body::Int64
    E_diss::Int64
    membrane::Int64
    alive::Bool
    x::Float64
    y::Float64
    vx::Float64
    vy::Float64
    dx_prop::Float64
    dy_prop::Float64
    i0::Int
    j0::Int
    g::Int
    s::Int
    cycle::Int
    x0::Int
    r0::Int
    noise::Float64
    rng::SplitMix64
end
function World(seed)
    rng=SplitMix64(UInt64(seed))
    m=N÷2
    World(zeros(Int64,N,N),zeros(Int64,N,N),zeros(N,N),zeros(N,N),
          P.e_env_init,P.e_body_init,0,P.membrane_max,true,
          Float64(m),Float64(m),0.,0.,0.,0.,m,m,0,side!(rng),uniform!(rng,6),0,0,0.,rng)
end
probe(b,k)=wrap(b.j0+polarity(k)*P.probe_dist)
site(b,j)=(wrap(b.i0+SITES[j][1]),wrap(b.j0+SITES[j][2]))
wrap(i) = mod1(i,N)
cell(x) = wrap(round(Int,x))

function sum_int64(r::Matrix{Int64})
    total = Int64(0)
    for v in r
        total += v
    end
    return total
end
energy(b) = sum_int64(b.R) + b.E_env + b.E_body + b.E_diss
peak(b) = max(maximum(abs,b.W),maximum(abs,b.W_prev))
function diffuse!(b::World)
    r, dest = b.R,b.R_next
    copyto!(dest,r)
    @inbounds for j in 1:N, i in 1:N
        ip,jp = wrap(i+1),wrap(j+1)
        jx = div(r[i,j]-r[ip,j],P.d_div)
        jy = div(r[i,j]-r[i,jp],P.d_div)
        dest[i,j] -= jx
        dest[ip,j] += jx
        dest[i,j] -= jy
        dest[i,jp] += jy
    end
    @assert sum_int64(dest) == sum_int64(r) && minimum(dest) >= 0
    b.R,b.R_next = dest,r
    return nothing
end
function step_wave!(b::World,u::Int)
    w,prev = b.W,b.W_prev
    # Only the center uses the old time slice, so overwrite it in place.
    @inbounds for j in 1:N, i in 1:N
        xp,xm = w[wrap(i+1),j],w[wrap(i-1),j]
        yp,ym = w[i,wrap(j+1)],w[i,wrap(j-1)]
        c = w[i,j]
        lap = (((xp + xm) + yp) + ym) - 4.0*c
        prev[i,j] = (C1*c - C2*prev[i,j]) + P.wave_alpha*lap
    end
    if u<=P.u_explore_end
        if mod(u-1,P.probe_obs_gap)==0
            b.noise=polarity(side!(b.rng))*P.amp[uniform!(b.rng,3)]
        end
        t=slot(u-1)
        prev[b.i0,probe(b,b.s)]+=P.amp[b.r0]*SIGNS[b.x0][t==4 ? 1 : t]
        prev[b.i0,probe(b,3-b.s)]+=b.noise
    end
    b.W,b.W_prev=prev,w
    nothing
end
function quantize(w)
    v = round(w*P.wave_sensor_scale)/P.wave_sensor_scale
    return v == 0.0 ? 0.0 : v
end
function observe(b::World)
    i,j = cell(b.x),cell(b.y)
    l,r,u,d = wrap(i-1),wrap(i+1),wrap(j+1),wrap(j-1)
    R,W = b.R,b.W
    LocalObs(R[i,j],R[l,j],R[r,j],R[i,u],R[i,d],
             quantize(W[i,j]),quantize(W[l,j]),quantize(W[r,j]),
             quantize(W[i,u]),quantize(W[i,d]),b.vx,b.vy,b.dx_prop,b.dy_prop,b.E_body,b.membrane)
end
function distance2(b,i,j)
    dx,dy = abs(b.x-i),abs(b.y-j)
    dx,dy = min(dx,N-dx),min(dy,N-dy)
    return dx*dx + dy*dy
end
function intake!(b::World)
    i,j = cell(b.x),cell(b.y)
    if b.R[i,j] == 0
        best = Inf
        radius = ceil(Int,P.intake_radius)
        for dj in -radius:radius, di in -radius:radius
            x,y = wrap(cell(b.x)+di),wrap(cell(b.y)+dj)
            b.R[x,y] > 0 || continue
            d = distance2(b,x,y)
            if d <= P.intake_radius^2 && d < best
                i,j,best = x,y,d
            end
        end
    end
    amount = min(b.R[i,j],P.intake_max,P.e_body_max-b.E_body)
    b.R[i,j] -= amount
    b.E_body += amount
end
function pay!(b,cost)
    debit=min(cost,b.E_body)
    b.E_body-=debit
    b.E_diss+=debit
    b.alive=b.alive && b.E_body>0 && b.membrane>0
end
function step_body!(b::World,action::Int,released::Bool)
    b.alive || return
    if released
        for j in 1:6
            if j != b.g && distance2(b,site(b,j)...)<=P.hazard_radius^2
                b.membrane=max(0,b.membrane-P.hazard_membrane_dmg)
            end
        end
    end
    pay!(b,BURN+(action != IDLE ? P.c_move : 0))
    b.alive || return
    released && intake!(b)
    # Semi-implicit Euler, coordinates in (0,N].
    fx = P.body_thrust*((action == RIGHT)-(action == LEFT))
    fy = P.body_thrust*((action == UP)-(action == DOWN))
    b.vx += P.body_dt*(fx-P.body_drag*b.vx)
    b.vy += P.body_dt*(fy-P.body_drag*b.vy)
    b.dx_prop += P.body_dt*b.vx
    b.dy_prop += P.body_dt*b.vy
    b.x = mod1(b.x + P.body_dt*b.vx,Float64(N))
    b.y = mod1(b.y + P.body_dt*b.vy,Float64(N))
    return nothing
end
function begin_cycle!(b)
    b.i0,b.j0=cell(b.x),cell(b.y)
    b.x,b.y=Float64(b.i0),Float64(b.j0)
    b.vx=b.vy=b.dx_prop=b.dy_prop=0.0
    b.x0=uniform!(b.rng,6)
    b.r0=uniform!(b.rng,3)
    b.g=b.x0
    for t in 1:b.r0
        b.g=P.cycles[b.cycle][b.g]
    end
end

# Scripted balance controls. Both visit the same probe, wait for four
# samples, pay the full inference allowance and the cycle update allowance.
# A random permutation gives uniform choices without replacement.
function scripted!(b,a,o,u)
    a.debit=0
    perceive!(a,o)
    if u==1
        a.choice=b.s
    elseif !a.inferred && u<=P.u_explore_end
        x,y=target(a.choice)
        if abs(o.dx_prop-x)<0.5 && abs(o.dy_prop-y)<0.5 && sample!(a,o.w_here)
            @assert decode(a.samples)==(b.x0,b.r0)
            order=permute!(collect(1:6),a.rng)
            if a.kind==:ORACLE
                pos=findfirst(==(b.g),order)
                order[1],order[pos]=order[pos],order[1]
            end
            for (i,j) in enumerate(order)
                a.pa[j]=(7-i)/21
            end
            a.inferred=true
            a.choice=order[1]+2
            a.debit=min(b.E_body,M.kmax*P.c_rec)
        end
    end
    u==P.u_release && (a.first_choice=a.choice-2)
    a.elapsed+=1
    a.choice==STAY ? IDLE : steer(o,a.choice)
end
function step!(b,a,u,log=nothing)
    if u==P.u_release
        @assert b.E_env>=P.r_pulse
        b.E_env-=P.r_pulse
        b.R[site(b,b.g)...]+=P.r_pulse
    end
    step_wave!(b,u)
    diffuse!(b)
    o=observe(b)
    control=a.kind in (:ORACLE,:UNIFORM_6)
    action=control ? scripted!(b,a,o,u) : act!(a,o,log)
    @assert a.label==0 || a.label==b.g
    @assert 0<=a.debit<=b.E_body
    pay!(b,a.debit)
    a.audit.paid+=a.debit
    step_body!(b,action,u>=P.u_release)
    if u==P.t_cyc
        if b.alive && (control || (a.label>0 && a.decoded[1]>0))
            pay!(b,P.c_upd)
            if b.alive && !control
                push!(a.mem.buf,(a.decoded...,a.label))
                train!(a)
            end
        end
        b.E_env+=sum_int64(b.R)
        fill!(b.R,0)
    end
    @assert abs(energy(b)-E0)==G.cons_err_max==0
    @assert min(minimum(b.R),b.E_env,b.E_diss,b.E_body,b.membrane)>=0
    @assert all(isfinite,b.W) && all(isfinite,b.W_prev)
    action
end

function episode(kind,seed;donor=nothing,trace=nothing,shadow=true)
    b,a=World(seed),policy(kind,seed)
    shadow || (a.we_rl_shadow=nothing)
    agree=common=0
    snapshots=Dict{Int,Tuple{Agent,LocalObs}}()
    correct=late=visits=noisy=steps=cycles=labels=started=0
    stops=fill(-1,2,P.n_cyc) # decision ordinal within cycle
    decisions=0
    history=nothing
    for c in 1:P.n_cyc
        begin_cycle!(b)
        anchor!(a,c,donor)
        visited=false
        decisions=0
        started+=1
        log=kind==:TRM_ADAPT && c==F.probe_cycle ? snapshots : nothing
        for u in 1:P.t_cyc
            reserved=a.audit.reserved
            action=step!(b,a,u,log)
            if a.audit.reserved>reserved
                decisions+=1
                stops[decisions,c]=a.k
                if a.we_rl_shadow!==nothing
                    common+=1
                    agree+=a.k==a.shadow_k
                end
            end
            if trace!==nothing
                write(trace,b.R,b.W,b.W_prev,b.E_env,b.E_body,b.E_diss,b.membrane,
                    b.x,b.y,b.vx,b.vy,b.dx_prop,b.dy_prop,b.s,b.cycle,b.x0,b.r0,b.g,
                    b.rng.state,action,a.rng.state,a.mem.q...,a.pa,a.k,a.label,a.audit.paid,
                    training(a.audit))
                for w in a.mem.weights
                    write(trace,w)
                end
            end
            if c>=F.visit_start
                steps+=1
                visited |= distance2(b,b.i0,probe(b,b.s))<=P.intake_radius^2
                noisy+=distance2(b,b.i0,probe(b,3-b.s))<=P.intake_radius^2
            end
            b.alive || break
        end
        if c>=F.visit_start
            cycles+=1
            visits+=visited
        end
        labels+=a.label>0
        correct+=a.first_choice==b.g
        late+=c>=F.late_start && a.first_choice==b.g
        b.alive || break
        c==F.swap_cycle && (history=deepcopy(a.mem))
    end
    audit=a.audit
    if kind in GROUPS
        @assert audit.paid==audit.rounds*P.c_rec
        @assert audit.executed<=audit.reserved
    end
    (;seed,s=b.s,cycle=b.cycle,complete=b.alive,correct,late,visits,noisy,steps,cycles,
      labels,started,stops,agree,common,audit,history,snapshots,remaining=b.E_body,membrane=b.membrane)
end
end
