using Random
using Statistics: median

const GROUPS = (:UNIFIED,:NO_CIRC_SAME_COST,:NO_CIRC_FREE,:RISK_ONLY,
    :NO_CIRC_RISK_ONLY,:MEM_RESET,:DECOUPLED_ROT80,:DECOUPLED_YOKED,
    :BEST_STATIC_SPLIT,:SIMPLE_BASELINE,:CURIOSITY_ERR)
const STAY, PROBE_N, PROBE_S, GO_L, GO_R = 0,1,2,3,4
const N=32
const SHELTER=5
const dt=0.5
const TARGETS=((0,3),(0,-3),(-6,0),(6,0),(0,0))
const KEEP=0.999
const TOTAL=224400
wrap(x)=let r=rem(x,32.,RoundNearest); r==16 ? -16. : r end
cell(x)=mod1(round(Int,x),32)
sqdist(x,y,k)=wrap(x-TARGETS[k][1])^2+wrap(y-TARGETS[k][2])^2
pol(z)=3-2z
harvest(p)=34<=p<94
source(i)=1+((i-1)÷4)
meaning(i)=iszero((i-1)&2) ? 1 : -1
site(i)=isodd(i) ? 1 : 2
partner(i)=isodd(i) ? i+1 : i-1

Base.@kwdef mutable struct World
    rng::Xoshiro
    phase::Int
    s::Int
    m::Int
    z::Int
    tv::Int
    R::Matrix{Int64}=zeros(Int64,N,N)
    tmp::Matrix{Int64}=similar(R)
    W::Matrix{Float64}=zeros(N,N)
    prev::Matrix{Float64}=zeros(N,N)
    env::Int64=220000
    e::Int64=4400
    diss::Int64=0
    membrane::Int=100
    x::Float64=16.
    y::Float64=16.
    vx::Float64=0.
    vy::Float64=0.
    dx::Float64=0.
    dy::Float64=0.
    odo_x::Float64=16.
    odo_y::Float64=16.
end
energy(b)=sum(b.R)+b.env+b.e+b.diss
function diffuse!(b)
    r=b.R
    a=b.tmp
    copyto!(a,r)
    @inbounds for j=1:N
        v=j==N ? 1 : j+1
        for i=1:N
            u=i==N ? 1 : i+1
            fx=div(r[i,j]-r[u,j],64)
            fy=div(r[i,j]-r[i,v],64)
            a[i,j]-=fx+fy
            a[u,j]+=fx
            a[i,v]+=fy
        end
    end
    b.R,b.tmp=a,r
    nothing
end
function recover!(b)
    b.env+=sum(b.R)
    fill!(b.R,0)
end
function release!(b,t)
    recover!(b)
    pulse=t<2400 ? 4800 : 3600
    b.env-=pulse
    b.R[16+TARGETS[b.z+2][1],16]=pulse
end
function birth(seed,p=nothing)
    rng=Xoshiro(seed)
    initial=rand(rng,0:239)
    b=World(rng=rng,phase=something(p,initial),s=rand(rng,1:2),
            m=pol(rand(rng,1:2)),z=rand(rng,1:2),tv=pol(rand(rng,1:2)))
    if harvest(b.phase)
        release!(b,1)
        for _=1:(b.phase-34)
            diffuse!(b)
        end
    end
    b
end
function advance!(b,t)
    harvest(b.phase) && diffuse!(b)
    stop=b.phase+(t==1440 ? 120 : 1)
    for h=(b.phase+1):stop
        p=mod(h,240)
        if p==0
            rand(b.rng)>=.75 && (b.z=3-b.z)
        elseif p==34
            release!(b,t)
        elseif p==94
            recover!(b)
        end
    end
    b.phase=mod(stop,240)
end
function wave!(b)
    w=b.W
    out=b.prev
    @inbounds for j=1:N
        jm=j==1 ? N : j-1
        jp=j==N ? 1 : j+1
        for i=1:N
            im=i==1 ? N : i-1
            ip=i==N ? 1 : i+1
            lap=((w[im,j]+w[ip,j])+w[i,jm])+w[i,jp]-4.0*w[i,j]
            out[i,j]=(1.15*w[i,j]-0.40*out[i,j])+0.25*lap
        end
    end
    if b.phase<30
        b.phase%6==0 && (b.tv=pol(rand(b.rng,1:2)))
        out[16,16+TARGETS[b.s][2]]+=4.0*b.m*pol(b.z)
        out[16,16+TARGETS[3-b.s][2]]+=4.0*b.tv
    end
    b.prev,b.W=w,out
    nothing
end
struct LocalObs
    dx_prop::Float64
    dy_prop::Float64
    w_here::Float64
    r_here::Int64
    r_l::Int64
    r_r::Int64
    r_u::Int64
    r_d::Int64
    membrane::Int
    e_body::Int
end
function observe(b)
    i,j=cell(b.x),cell(b.y)
    r=b.R
    LocalObs(b.dx,b.dy,sqdist(b.x-16,b.y-16,5)<=2.25 ? 0. : round(b.W[i,j]/1e-4)*1e-4,r[i,j],r[mod1(i-1,N),j],
        r[mod1(i+1,N),j],r[i,mod1(j+1,N)],r[i,mod1(j-1,N)],b.membrane,b.e)
end
function intake!(b)
    i,j=cell(b.x),cell(b.y)
    u,v=i,j
    best=Inf
    @inbounds for y=j-2:j+2,x=i-2:i+2
        a,c=mod1(x,N),mod1(y,N)
        b.R[a,c]==0 && continue
        d=wrap(b.x-a)^2+wrap(b.y-c)^2
        if d<=2.25 && d<best
            best=d
            u,v=a,c
        end
    end
    n=min(140,6400-b.e,b.R[u,v])
    b.e+=n
    b.R[u,v]-=n
    n
end
function move!(b,dir)
    b.vx+=dt*(0.25*dir[1]-0.25*b.vx)
    b.vy+=dt*(0.25*dir[2]-0.25*b.vy)
    b.x=mod1(b.x+dt*b.vx,N)
    b.y=mod1(b.y+dt*b.vy,N)
    # Keep the origin offset during addition. Translating before adding
    # changes the Float64 ulp at half-cell crossings.
    b.odo_x=mod1(b.odo_x+dt*b.vx,N)
    b.odo_y=mod1(b.odo_y+dt*b.vy,N)
    b.dx=wrap(b.odo_x-16.)
    b.dy=wrap(b.odo_y-16.)
    nothing
end

# POLICY BEGIN
const STILL=(0,0)
const DIRS=(STILL,(-1,0),(1,0),(0,1),(0,-1))
nocirc(g)=g in (:NO_CIRC_SAME_COST,:NO_CIRC_FREE,:NO_CIRC_RISK_ONLY)
riskonly(g)=g in (:RISK_ONLY,:NO_CIRC_RISK_ONLY)
function steer(x,y,vx,vy,u,v)
    dx,dy=wrap(u-(x+3.5*vx)),wrap(v-(y+3.5*vy))
    max(abs(dx),abs(dy))<0.25 && return STILL
    abs(dx)>=abs(dy) ? (Int(sign(dx)),0) : (0,Int(sign(dy)))
end
near(o,k)=sqdist(o.dx_prop,o.dy_prop,k)<=2.25
arrived(o,k)=k>0 && max(abs(wrap(TARGETS[k][1]-o.dx_prop)),abs(wrap(TARGETS[k][2]-o.dy_prop)))<0.5
resources(o)=(o.r_here,o.r_l,o.r_r,o.r_u,o.r_d)
gradient(o)=DIRS[argmax(resources(o))]
signal(w)=w>=1 ? 1 : w<=-1 ? -1 : 0
pairid(y,v)=3*(y+1)+v+2

# Rows represent equal likelihood vectors. Columns enumerate all nine outcomes.
# 1 closed, 2:4 both open, 5:7 first open, 8:10 second open (TV,+,-).
function likelihoods()
    l=zeros(10,9)
    quiet(y)=y==0 ? .98 : .01
    for y=-1:1,v=-1:1
        j=pairid(y,v)
        l[1,j]=quiet(y)*quiet(v)
        l[2,j]=y*v==0 ? .004 : .245
        for mu in (1,-1)
            l[mu==1 ? 3 : 4,j]=y==v==mu ? .94 : .0075
        end
    end
    for y=-1:1,v=-1:1,c=2:4
        j=pairid(y,v)
        l[c+3,j]=sum(l[c,pairid(y,h)] for h=-1:1)*quiet(v)
        l[c+6,j]=quiet(y)*sum(l[c,pairid(h,v)] for h=-1:1)
    end
    l
end
const L=likelihoods()
@inline function row(p,i,k)
    30<=p<234 && return 1
    c=source(i)!=k ? 2 : meaning(i)*pol(site(i))==1 ? 3 : 4
    p<24 ? c : p<30 ? c+3 : c+6
end

Base.@kwdef mutable struct Agent
    group::Symbol
    q::Matrix{Float64}=fill(1/1920,8,240)
    buf::Matrix{Float64}=similar(q)
    buf_sh::Matrix{Float64}=similar(q)
    buf_h::Matrix{Float64}=similar(q)
    best_k2::Int=0
    viewq::Matrix{Float64}=similar(q)
    marg::Vector{Float64}=zeros(8)
    weights::Vector{Float64}=zeros(12)
    hazards::Matrix{Float64}=zeros(2,10)
    hits::Matrix{Float64}=zeros(2,10)
    dest::Int=0
    left::Int=0
    sample::Int=0
    gap::Int=0
    first::Int=0
    observed::Int=0
    afterfood::Bool=false
    ate_site::Int=0
    prev_dx::Float64=0.0
    prev_dy::Float64=0.0
    has_prev::Bool=false
    pm::Vector{Float64}=zeros(240)
    lastM::Int=100
    errors::Vector{UInt8}=zeros(UInt8,2)
    counts::Vector{Int}=zeros(Int,2)
    patrol::Int=3
    rho::Int=0
    info::Int=rho*4400
    motor::Int=(100-rho)*4400
    velx::Float64=0.
    vely::Float64=0.
end
function marginal!(v,q)
    fill!(v,0.)
    @inbounds for j=1:240,i=1:8
        v[i]+=q[i,j]
    end
    v
end
# A jump restores uniform Z and clock while preserving source and meaning.
mix(w)=let r=0.5^w; (0.5*(1+r),0.5*(1-r)) end
function predict!(out,q,d,v)
    marginal!(v,q)
    h=KEEP^d
    @inbounds for j=1:240
        same,flip=mix(div(j-1+d,240))
        u=mod1(j+d,240)
        for i=1:2:7
            jump=(1-h)*(v[i]+v[i+1])/480
            l,r=q[i,j],q[i+1,j]
            out[i,u]=h*(same*l+flip*r)+jump
            out[i+1,u]=h*(flip*l+same*r)+jump
        end
    end
    out
end
function normalize!(q)
    mass=sum(q)
    @assert mass>0
    q ./= mass
end
function forget!(a,f)
    q=a.q
    v=marginal!(a.marg,q)
    pm=phases!(a.pm,q)
    @inbounds for i=1:2:7
        old=v[i]+v[i+1]
        if old<=1e-300
            for j=1:240
                q[i,j]=q[i+1,j]=0.125*f*pm[j]
            end
            continue
        end
        scale=1-f+0.25*f/old
        for j=1:240
            q[i,j]*=scale
            q[i+1,j]*=scale
        end
    end
end
function project!(a,fresh=false)
    v=marginal!(a.marg,a.q)
    @inbounds for i=1:2:7
        if fresh
            v[i]=v[i+1]=(v[i]+v[i+1])/2
        end
    end
    @inbounds for j=1:240,i=1:8
        a.q[i,j]=v[i]/240
    end
end
function update!(a,o)
    q=a.q
    k=arrived(o,1) ? 1 : arrived(o,2) ? 2 : 0
    y=signal(o.w_here)
    shock=o.membrane<a.lastM
    a.lastM=o.membrane
    j=near(o,3) ? 1 : near(o,4) ? 2 : 0
    j>0 && o.r_here>0 && (a.ate_site=j)
    if shock || o.r_here>0
        a.afterfood=true
        a.observed=0
    elseif k>0 && y!=0 && a.afterfood
        a.group==:MEM_RESET && forget!(a,1.)
        nocirc(a.group) && project!(a,true)
        a.afterfood=false
        a.ate_site=0
    end
    if k>0
        y==0 && (a.observed=0)
        @inbounds for p=0:239
            f=(p<30)==(y!=0) ? .9 : .1
            for i=1:8
                q[i,p+1]*=f
            end
        end
    elseif j>0 && !(j==a.ate_site && o.r_here==0 && !shock)
        @inbounds for p=0:239,i=1:8
            hit=site(i)==j
            f=if !harvest(p)
                shock || o.r_here>0 ? .04 : .92
            elseif o.r_here>0
                hit ? .96 : 1e-4
            elseif shock
                hit ? 1e-4 : .96
            else
                .04
            end
            q[i,p+1]*=f
        end
    end
    if a.sample>0
        a.gap-=1
        if k!=a.sample
            a.sample=a.left=0
        elseif a.gap==0
            id=pairid(a.first,y)
            @inbounds for p=0:239,i=1:8
                # q already indexes the terminal Z after the six transitions.
                p1=mod(p-6,240)
                q[i,p+1]*=L[row(p1,i,k),id]
            end
            if y!=0
                a.observed |= 1<<(k-1)
            end
            a.errors[k]=(a.errors[k]<<1) | UInt8(y!=a.first)
            a.counts[k]=min(8,a.counts[k]+1)
            a.sample=a.left=0
        end
    end
    normalize!(q)
    o.e_body<350 && forget!(a,0.05)
    nocirc(a.group) && project!(a)
    sum(@view q[:,1:30])<0.10 && (a.observed=0)
    sum(@view q[:,35:94])<0.10 && (a.ate_site=0)
    nothing
end
function planningbelief!(a,other)
    q=a.q
    out=a.viewq
    if a.group==:DECOUPLED_ROT80
        @inbounds for j=1:240,i=1:8
            out[i,mod1(j+80,240)]=q[i,j]
        end
    elseif a.group==:DECOUPLED_YOKED
        v=marginal!(a.marg,q)
        @inbounds for j=1:240,i=1:8
            out[i,j]=other[j]*v[i]
        end
    else
        return q
    end
    out
end

# All trajectories start in the local proprioceptive frame.
outside(x,y)=x*x+y*y>2.25
function trajectory(x,y,vx,vy,u,v,n,stop,idle)
    ox,oy=mod1(x+16.,N),mod1(y+16.,N)
    d=thrusts=exposed=0
    while d<n
        stop && max(abs(wrap(u-x)),abs(wrap(v-y)))<.5 && break
        dir=idle ? STILL : steer(x,y,vx,vy,u,v)
        thrusts+=dir!=STILL
        exposed+=outside(x,y)
        vx+=dt*(.25*dir[1]-.25*vx)
        vy+=dt*(.25*dir[2]-.25*vy)
        ox=mod1(ox+dt*vx,N)
        oy=mod1(oy+dt*vy,N)
        x,y=wrap(ox-16.),wrap(oy-16.)
        d+=1
    end
    d,thrusts,exposed,x,y,vx,vy
end
travel_exact(x,y,vx,vy,u,v)=trajectory(x,y,vx,vy,u,v,80,true,false)
hold_exact(x,y,vx,vy,u,v,n)=Base.tail(trajectory(x,y,vx,vy,u,v,n,false,false))
stay_exact(x,y,vx,vy,n)=Base.tail(Base.tail(trajectory(x,y,vx,vy,0,0,n,false,true)))
varcost(f,r)=8*f+16*r
@inline pref_safe(e_end,t_used) =
    e_end<=0 ? 0.0 : 0.12 * clamp((e_end - 5 * max(0,220 - t_used) + 1200) / 6400.0,1e-4,1.0)
reserve(e,c)=max(0.,1-c/max(1,e-400))
function go(e,m,d,c,hit,haz)
    e<=5d+c && return 0.
    reserve(e,c)*max(0.,hit-haz*(m>50 ? .25 : .80))
end
function gofuture(q,e,m,k,path,delay=0,depleted::Bool=false,nocirc_flag::Bool=false)
    d,f,r=path
    n=d+delay
    h=KEEP^n
    jump=(1-h)/8
    left=depleted && k==3 ? 0.0 : jump
    right=depleted && k==4 ? 0.0 : jump
    @inbounds for p=34:93
        same,flip=mix(p<n ? div(n-p-1,240)+1 : 0)
        j=mod(p-n,240)+1
        for i=1:2:7
            l,z=q[i,j],q[i+1,j]
            # Only the target's unwrapped harvest has been consumed.
            if !(depleted && k==3 && p>=n)
                left+=h*(same*l+flip*z)
            end
            if !(depleted && k==4 && p>=n)
                right+=h*(flip*l+same*z)
            end
        end
    end
    c=varcost(f,r)
    hit,haz=k==3 ? (left,right) : (right,left)
    go(e,m,d,c,depleted && nocirc_flag ? 0.0 : hit,haz)
end
# Two distinct structured rows at the wrap, one for each current polarity.
like(c,y)=c<=10 ? L[c,y] : .75*L[c-2,y]+.25*L[21-c,y]
miclass(p,i,k)=row(p,i,k)+2*(p>=234 && source(i)==k)
function information(w)
    count(>(0.),w)<=1 && return 0.
    mi=0.
    @inbounds for y=1:9
        py=0.
        for c=1:12
            py+=w[c]*like(c,y)
        end
        for c=1:12
            l=like(c,y)
            w[c]>0 && (mi+=w[c]*l*log(l/py))
        end
    end
    max(0.,mi)
end
@inline affordable(a,accounts,x,y,vx,vy,k,n)=
    min(budget(a,accounts,x,y,vx,vy,k,n)...)>=0

@inline active_depleted(a,q,j) =
    a.ate_site==j && (nocirc(a.group) || sum(@view q[:,35:94])>=0.10)

# For split planning the caller supplies balances after travel and hold.
function probe!(a,q,k,path,e,m,remaining,t_base::Int=0)
    d,f,r,x,y,vx,vy=path
    f6,r6,x6,y6,u,v=hold_exact(x,y,vx,vy,TARGETS[k]...,6)
    c=varcost(f+f6,r+r6)+180
    rem_e=e-5*(d+6)-c
    ret_path=travel_exact(x6,y6,u,v,0,0)
    ret_e=rem_e-5*ret_path[1]-varcost(ret_path[2],ret_path[3])
    ret_safe=pref_safe(ret_e,t_base+d+6+ret_path[1])
    pred=predict!(a.buf,q,d,a.marg)
    w=fill!(a.weights,0.)
    hits=fill!(a.hits,0.)
    paths=(travel_exact(x6,y6,u,v,TARGETS[3]...),travel_exact(x6,y6,u,v,TARGETS[4]...))
    allowed=(affordable(a,remaining,x6,y6,u,v,3,paths[1][1]),
             affordable(a,remaining,x6,y6,u,v,4,paths[2][1]))
    # Separate arrival times imply separate hazard and hit masses.
    hazards=fill!(a.hazards,0.)
    nocirc_flag=nocirc(a.group)
    depleted=(active_depleted(a,q,1),active_depleted(a,q,2))
    hd=KEEP^d
    @inbounds for p=0:239,i=1:8
        r=row(p,i,k)
        cls=miclass(p,i,k)
        mass=pred[i,p+1]
        w[cls]+=mass
        for j=1:2
            n=6+paths[j][1]
            harvest(mod(p+n,240)) || continue
            wraps=div(p+n,240)
            # predict! already mixed polarity across any outbound wrap.
            total_wraps=(p<d ? 1 : 0)+wraps
            available=depleted[j] ? 0.0 : mass
            if depleted[j] && !nocirc_flag && total_wraps>=1
                # Outbound jumps carry no evidence of a wrap restoring this site.
                src=mod(p-d,240)+1
                so,fo=mix(div(src-1+d,240))
                pair=partner(i)
                available=hd*(so*q[i,src]+fo*q[pair,src])
            end
            if p>=234 && source(i)==k
                # The second sample and arrival share the first wrap's polarity.
                s2,f2=mix(wraps-1)
                r_flip=19-r
                hits[j,r]+=0.75*available*(site(i)==j ? s2 : f2)
                hazards[j,r]+=0.75*mass*(site(i)==j ? f2 : s2)
                hits[j,r_flip]+=0.25*available*(site(i)==j ? f2 : s2)
                hazards[j,r_flip]+=0.25*mass*(site(i)==j ? s2 : f2)
            else
                same,flip=mix(wraps)
                hits[j,r]+=available*(site(i)==j ? same : flip)
                hazards[j,r]+=mass*(site(i)==j ? flip : same)
            end
        end
    end
    mi=iszero(a.observed & (1<<(k-1))) ? information(w) : 0.
    expected=0.
    @inbounds for id=1:9
        mass_id=0.
        for cls=1:12
            mass_id+=w[cls]*like(cls,id)
        end
        best=mass_id*ret_safe
        for j=1:2
            allowed[j] || continue  # unaffordable GO contributes zero
            hit=haz=0.
            for r=1:10
                l=L[r,id]
                hit+=hits[j,r]*l
                haz+=hazards[j,r]*l
            end
            dg,fg,rg=paths[j]
            h=KEEP^(6+dg)
            jump=mass_id*(1-h)/8
            target_hit=depleted[j] && nocirc_flag ? 0.0 : h*hit+(depleted[j] ? 0.0 : jump)
            best=max(best,go(rem_e,m,dg,varcost(fg,rg),target_hit,h*haz+jump))
        end
        expected+=best
    end
    mi,rem_e<=0 ? 0. : reserve(e,c)*expected
end
function lost(q,d)
    h=KEEP^d
    ans=0.
    @inbounds for p=34:93,i=1:8
        ans+=q[i,p+1]*(h*(p+d>=94)+(1-h)*.75)
    end
    ans
end
keep(q,d)=1.0-lost(q,d)
# In hundredths. Only unavoidable physical spending may cross accounts.
function physical(info,motor,rho,base)
    left=max(0,info+motor-100base)
    i=clamp(info-rho*base,0,left)
    i,left-i
end
function maintained(a,x,y)
    a.group!=:BEST_STATIC_SPLIT || first(physical(a.info,a.motor,a.rho,3+16outside(x,y)))>=200
end
function budget(a,accounts,x,y,vx,vy,k,n)
    a.group!=:BEST_STATIC_SPLIT && return accounts
    info,motor=accounts
    ox,oy=mod1(x+16.,N),mod1(y+16.,N)
    for step_i=1:n
        dir=k==0 ? STILL : steer(x,y,vx,vy,TARGETS[k]...)
        info,motor=physical(info,motor,a.rho,3+16outside(x,y))
        if info>=200
            info-=200
        elseif k in (1,2)
            return (-1,-1)
        end
        if k in (1,2) && step_i>n-6
            info-=3000
            info<0 && return (-1,-1)
        end
        if dir!=STILL
            if k in (1,2)
                info-=800
            else
                motor-=800
            end
        end
        min(info,motor)<0 && return (-1,-1)
        vx+=dt*(.25*dir[1]-.25*vx)
        vy+=dt*(.25*dir[2]-.25*vy)
        ox,oy=mod1(ox+dt*vx,N),mod1(oy+dt*vy,N)
        x,y=wrap(ox-16.),wrap(oy-16.)
    end
    info,motor
end
function continuation!(a,q,x,y,vx,vy,e,m,epi,accounts,factor,t_base::Int=0)
    best=Inf
    choice=0
    for k=1:4
        path=travel_exact(x,y,vx,vy,TARGETS[k]...)
        remaining=budget(a,accounts,x,y,vx,vy,k,path[1]+6*(k<=2))
        min(remaining...)<0 && continue
        if k<=2
            mi,surv=probe!(a,q,k,path,e,m,remaining,t_base)
        else
            site_j=k-2
            mi,surv=0.,gofuture(q,e,m,k,path,0,active_depleted(a,q,site_j),nocirc(a.group))
        end
        score=-log(max(factor*surv,1e-4))-(epi ? mi : 0.)
        if score<best
            best,choice=score,k
        end
    end
    best,choice
end
function rest!(a,q,x,y,vx,vy,e,m,epi,sh)
    d=f=r=0
    accounts=(a.info,a.motor)
    start=q
    if sh
        path=travel_exact(x,y,vx,vy,0,0)
        accounts=budget(a,accounts,x,y,vx,vy,5,path[1])
        min(accounts...)<0 && return Inf
        d,f,r,x,y,vx,vy=path
        e-=5d+varcost(f,r)
        e<=0 && return Inf
        start=nocirc(a.group) ? q : predict!(a.buf_sh,q,d,a.marg)
    end
    already_ate = (a.ate_site != 0) && (nocirc(a.group) || sum(@view q[:,35:94]) >= 0.10)
    best=(sh || !outside(x,y)) ? -log(max(pref_safe(e,d),1e-4)) : Inf
    for extra=0:24:144
        h=extra+(sh ? 0 : 6)
        exposed,xn,yn,u,v=stay_exact(x,y,vx,vy,h)
        rem_e=e-5h-16exposed
        rem_e<=0 && break
        bal=budget(a,accounts,x,y,vx,vy,0,h)
        future=nocirc(a.group) ? start : predict!(a.buf_h,start,h,a.marg)
        score,k=continuation!(a,future,xn,yn,u,v,rem_e,m,epi,bal,already_ate ? 1.0 : keep(q,d+h),d+h)
        if score<best
            best=score
            sh || (a.best_k2=k)
        end
    end
    isfinite(best) ? best : -log(1e-4)
end
stay!(a,q,x,y,vx,vy,e,m,epi)=rest!(a,q,x,y,vx,vy,e,m,epi,false)
shelter!(a,q,x,y,vx,vy,e,m,epi)=rest!(a,q,x,y,vx,vy,e,m,epi,true)
function plan!(a,o,other=nothing,epi=!riskonly(a.group))
    q=planningbelief!(a,other)
    x,y,e,m=o.dx_prop,o.dy_prop,o.e_body,o.membrane
    vx,vy=a.velx,a.vely
    best=stay!(a,q,x,y,vx,vy,e,m,epi)
    chosen=0
    if outside(x,y) || outside(x+3.5*vx,y+3.5*vy)
        score=shelter!(a,q,x,y,vx,vy,e,m,epi)
        floor_score = -log(1e-4)
        if score < best || (score <= best && best >= floor_score - 1e-12 && isfinite(score))
            best, chosen = score, 5
        end
    end
    score,k=continuation!(a,q,x,y,vx,vy,e,m,epi,(a.info,a.motor),1.)
    score<best ? k : chosen
end
function curiosity(a)
    a.counts[1]==0 && return 1
    a.counts[2]==0 && return 2
    count_ones(a.errors[1])/a.counts[1]>=count_ones(a.errors[2])/a.counts[2] ? 1 : 2
end
function velocity!(a,o)
    vx=a.has_prev ? wrap(o.dx_prop-a.prev_dx)/dt : 0.0
    vy=a.has_prev ? wrap(o.dy_prop-a.prev_dy)/dt : 0.0
    a.prev_dx,a.prev_dy,a.has_prev=o.dx_prop,o.dy_prop,true
    a.velx,a.vely=vx,vy
    vx,vy
end
inshelter_stable(x,y,vx,vy)=x*x+y*y<=2.25 && (x+3.5*vx)^2+(y+3.5*vy)^2<=2.25
function act!(a,o,other=nothing)
    vx,vy=velocity!(a,o)
    a.best_k2=0  # one event per planning decision
    if maximum(resources(o))>=25
        a.left=a.sample=a.dest=0
        return gradient(o)
    end
    a.sample>0 && return steer(o.dx_prop,o.dy_prop,vx,vy,TARGETS[a.sample]...)
    if a.dest in (1,2) && arrived(o,a.dest) && signal(o.w_here)==0
        a.left=0
    end
    if a.left==0 || (a.dest>=3 && arrived(o,a.dest)) ||
       (a.dest==5 && inshelter_stable(o.dx_prop,o.dy_prop,vx,vy))
        if a.group==:SIMPLE_BASELINE
            if arrived(o,a.patrol)
                a.patrol=7-a.patrol
                a.dest=0
            else
                a.dest=a.patrol
            end
        elseif a.group==:CURIOSITY_ERR
            a.dest=curiosity(a)
        else
            a.dest=plan!(a,o,other)
        end
        if a.dest==0
            a.left=6
        else
            d_exact=travel_exact(o.dx_prop,o.dy_prop,vx,vy,TARGETS[a.dest]...)[1]
            a.left=clamp(max(12,d_exact+2),12,80)
        end
    end
    a.left-=1
    k=a.dest
    k==0 && return STILL
    if k<=2 && arrived(o,k)
        y=signal(o.w_here)
        if y!=0 || a.group==:CURIOSITY_ERR
            a.first=y
            a.gap=6
            a.sample=k
        else
            a.left=0
        end
    end
    steer(o.dx_prop,o.dy_prop,vx,vy,TARGETS[k]...)
end
# POLICY END

function reversal()
    a=Agent(group=:UNIFIED)
    fill!(a.q,0.)
    # All mass is on L. At phase 4 the north TV pair is open on
    # arrival (21,27), and only the detour arrives in harvest (55 vs 29).
    # Phase 20 allows either route. Phase 68 rewards immediate GO (93).
    a.q[5,21]=.68
    a.q[5,5]=.14
    a.q[5,69]=.18
    obs(e)=LocalObs(0.,0.,0.,0,0,0,0,0,100,e)
    path=travel_exact(0.,0.,0.,0.,0,3)
    d,f,r,x,y,vx,vy=path
    g,s,x,y,vx,vy=hold_exact(x,y,vx,vy,0,3,6)
    for k=3:4
        n,j,l=travel_exact(x,y,vx,vy,TARGETS[k]...)
        @assert 1600>5*(d+6+n)+varcost(f+g+j,r+s+l)+180
        n,j,l=travel_exact(0.,0.,0.,0.,TARGETS[k]...)
        @assert 1600>5n+varcost(j,l)
    end
    high=plan!(a,obs(4800))
    low=plan!(a,obs(1600))
    offhigh=plan!(a,obs(4800),nothing,false)
    offlow=plan!(a,obs(1600),nothing,false)
    mi=first(probe!(a,a.q,1,path,4800,100,(a.info,a.motor)))
    (;high,low,offhigh,offlow,mi)
end

# Calibration controls are outside the decision path for experimental agents.
function control(g,b,o,rng,a,t)
    vx,vy=velocity!(a,o)
    g==:RANDOM && return rand(rng,DIRS)
    if g==:BLIND_HARVEST
        a.dest=3
    elseif g==:ORACLE
        a.dest = (9 <= b.phase < 80) ? 2 + b.z : 5
    else
        camp=g==:CAMP_PROBE
        if a.dest==0 || (a.dest in (3,4) && b.phase>=94)
            a.dest=camp ? b.s : 5
        end
        if !camp && a.dest==5 && mod(t-1,30)==0
            a.dest=b.s
        end
        if a.dest==b.s && arrived(o,b.s)
            if signal(o.w_here)!=0
                a.dest=2+b.z
            elseif !camp
                a.dest=5
            end
        end
    end
    maximum(resources(o))>0 && a.dest in (3,4) && return gradient(o)
    steer(o.dx_prop,o.dy_prop,vx,vy,TARGETS[a.dest]...)
end
function phases!(v,q)
    @inbounds for j=1:240
        z=0.
        for i=1:8
            z+=q[i,j]
        end
        v[j]=z
    end
    v
end
function auditprop(b)
    for (v,u) in ((b.dx,b.x),(b.dy,b.y))
        @assert -16<=v<16 && v==wrap(u-16.)
    end
    for k=1:4
        x,y=b.x-16,b.y-16
        @assert (sqdist(x,y,k)<=2.25)==(sqdist(b.dx,b.dy,k)<=2.25)
        u,v=TARGETS[k]
        distance=max(abs(wrap(u-x)),abs(wrap(v-y)))
        @assert (distance<.5)==arrived(observe(b),k)
        @assert (distance<.25)==(steer(b.dx,b.dy,0.,0.,u,v)==STILL)
    end
end
function debit!(a,paid,probe,dir,base,sense::Int=0)
    a.info,a.motor=physical(a.info,a.motor,a.rho,base)
    paid && (a.info-=200)
    actual_sense=0
    if sense>0
        if paid && a.info>=100*sense
            a.info-=100*sense
            actual_sense=sense
        else
            a.sample=0
        end
    end
    if dir!=STILL
        (probe ? (!paid || a.info<800) : a.motor<800) && return (STILL,actual_sense)
        if probe
            a.info-=800
        else
            a.motor-=800
        end
    end
    dir,actual_sense
end
function simulate(seed,g;rho=0,donor=nothing,record=nothing,trace=nothing,diagnostic=false,
                  initial=nothing,completed_per_cycle=nothing,ledger=nothing,start_e::Int=4400)
    b=birth(seed,initial)
    a=Agent(group=g,rho=rho)
    rng=Xoshiro(seed+5000)
    calibrated=g in (:ORACLE,:CAMP_PROBE,:SHELTER_PEEK,:BLIND_HARVEST,:RANDOM)
    split=g==:BEST_STATIC_SPLIT
    if !split && start_e != 4400
        b.e = start_e
        b.env += 4400 - start_e
    end
    pm=zeros(240)
    err=Int[]
    correct=trials=normal=famine=noisy=life=0
    sense_normal=sense_famine=pairs_normal=pairs_famine=0
    clock=Ref(0)
    shelters=0
    actions=stays=run=max_stay_run=rest_flips=prev_rest_dest=0
    stay_cont_counts=zeros(Int,4)
    completed=false
    charged=false
    steps=ledger!==nothing ? 240*size(ledger,2) : completed_per_cycle===nothing ? 3600 : 240*length(completed_per_cycle)
    for t=1:steps
        t>1 && advance!(b,t)
        wave!(b)
        if harvest(b.phase) && sqdist(b.x-16,b.y-16,5-b.z)<=2.25
            b.membrane-=5
        end
        @assert energy(b)==TOTAL
        life=t
        b.membrane<=0 && break
        o=observe(b)
        paid=maintained(a,o.dx_prop,o.dy_prop)
        if calibrated
            dir=control(g,b,o,rng,a,t)
        else
            if !paid
                fill!(a.q,1/1920)
                a.observed=a.sample=a.ate_site=0
                a.afterfood=false
                a.dest in (1,2) && (a.left=a.dest=0)
            elseif g!=:SIMPLE_BASELINE
                if charged && !nocirc(g)
                    predict!(a.buf,a.q,1,a.marg)
                    a.q,a.buf=a.buf,a.q
                end
                finishing=a.sample>0 && a.gap==1 && arrived(o,a.sample)
                update!(a,o)
                pairs_normal+=finishing && 720<=t<=1439
                pairs_famine+=finishing && 2400<=t<=3599
                if finishing && completed_per_cycle!==nothing
                    completed_per_cycle[cld(t,240)]+=1
                end
                if diagnostic
                    @assert g==:NO_CIRC_SAME_COST
                    # dev-only elapsed comparator, anchored at birth
                    j=mod1(clock[]+1,240)
                    marginal!(a.marg,a.q)
                    fill!(a.q,0.)
                    a.q[:,j].=a.marg
                    clock[]+=1
                end
            end
            other=donor===nothing ? nothing : view(donor,:,t)
            dir=act!(a,o,other)
            actions+=1
            stays+=a.dest==0
            shelters+=a.dest==5
            run=a.dest==0 ? run+1 : 0
            max_stay_run=max(max_stay_run,run)
            if a.dest==0 && a.best_k2>0
                stay_cont_counts[a.best_k2]+=1
            end
            rest_dest=94<=b.phase<240 ? a.dest : 0
            rest_flips+=prev_rest_dest in (1,2) && rest_dest==3-prev_rest_dest
            prev_rest_dest=rest_dest
            if record!==nothing || 1920<=t<=2399
                phases!(pm,a.q)
                record===nothing || (record[:,t].=pm)
                if 1920<=t<=2399
                    delta=abs(argmax(pm)-1-b.phase)
                    push!(err,min(delta,240-delta))
                    if harvest(b.phase)
                        v=marginal!(a.marg,a.q)
                        correct+=((v[1]+v[3]+v[5]+v[7]>=.5 ? 1 : 2)==b.z)
                        trials+=1
                    end
                end
            end
        end
        charged=paid
        noisy+=sqdist(b.x-16,b.y-16,3-b.s)<=2.25
        probe=a.dest in (1,2)
        expose=16*(sqdist(b.x-16,b.y-16,5)>2.25)
        sense=(!calibrated && a.sample>0 && paid) ? 30 : 0
        if split
            dir,sense=debit!(a,paid,probe,dir,3+expose,sense)
        end
        if probe && dir!=STILL
            normal+=8*(720<=t<=1439)
            famine+=8*(2400<=t<=3599)
        end
        c_mem=paid && !(g in (:SIMPLE_BASELINE,:CAMP_PROBE,:SHELTER_PEEK))
        c_circ=c_mem && g!=:NO_CIRC_FREE
        # Charge sensing last, even though the ledger groups it with memory.
        prior=3+expose+8*(dir!=STILL)+c_mem+c_circ
        paid_sense=split ? sense : clamp(b.e-prior,0,sense)
        sense_normal+=paid_sense==30 && 720<=t<=1439
        sense_famine+=paid_sense==30 && 2400<=t<=3599
        cost=min(b.e,prior+sense)
        b.e-=cost
        b.diss+=cost
        n=b.e>0 && harvest(b.phase) ? intake!(b) : 0
        if ledger!==nothing
            j=cld(t,240)
            left=cost-paid_sense
            ledger[1,j]+=n
            ledger[5,j]+=paid_sense
            for (i,fee) in enumerate((3,expose,8*(dir!=STILL),Int(c_mem),Int(c_circ)))
                debit=min(left,fee)
                ledger[i+1,j]+=debit
                left-=debit
            end
            ledger[7,j]=b.e
        end
        if split
            a.info+=rho*n
            a.motor+=(100-rho)*n
            @assert a.info+a.motor==100b.e && min(a.info,a.motor)>=0
        end
        move!(b,dir)
        @assert energy(b)==TOTAL
        auditprop(b)
        if trace!==nothing
            write(trace,t,b.phase,b.z,b.x,b.y,b.dx,b.dy,b.e,b.membrane,b.env,b.diss,
                b.R,b.W,a.q,a.dest,dir[1],dir[2])
        end
        b.e<=0 && break
        completed=t==3600
    end
    if record!==nothing
        last=life-(b.membrane<=0)
        @assert last>0
        for t=last+1:3600,j=1:240
            record[j,t]=record[mod1(j-1,240),t-1]
        end
    end
    (;life,completed,normal_total=normal::Int,famine_total=famine::Int,normal=normal/3,famine=famine/5,noisy=noisy/life,
      sense_normal,sense_famine,pairs_normal,pairs_famine,
      reached=!isempty(err),error=isempty(err) ? 120. : median(err),
      accuracy=correct/max(trials,1),stay_rate=stays/max(actions,1),
      shelter_rate=shelters/max(actions,1),max_stay_run,rest_flips,stay_cont_counts,
      physical_death=b.membrane<=0 || b.e<=0)
end
