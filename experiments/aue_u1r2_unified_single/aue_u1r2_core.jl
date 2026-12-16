using Random

const GROUPS = (:UNIFIED,:NO_CIRC_SAME_COST,:NO_CIRC_FREE,:RISK_ONLY,
    :NO_CIRC_RISK_ONLY,:MEM_RESET,:DECOUPLED_ROT90,:DECOUPLED_YOKED,
    :BEST_STATIC_SPLIT,:SIMPLE_BASELINE,:CURIOSITY_ERR)
const STAY, PROBE_N, PROBE_S, GO_L, GO_R = 0,1,2,3,4
const N=32
const SPEED=0.5
const dt=0.5
const TARGETS=((0,4),(0,-4),(-8,0),(8,0))
const KEEP=0.999
const TOTAL=122600
wrap(x)=let r=rem(x,32.,RoundNearest); r==16 ? -16. : r end
cell(x)=mod1(round(Int,x),32)
sqdist(x,y,k)=wrap(x-TARGETS[k][1])^2+wrap(y-TARGETS[k][2])^2
travel(x,y,k)=ceil(Int,(abs(wrap(x-TARGETS[k][1]))+abs(wrap(y-TARGETS[k][2])))/SPEED)
pol(z)=3-2z
harvest(p)=60<=p<120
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
    env::Int64=120000
    e::Int64=2600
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
    pulse=t<2160 ? 2200 : 1450
    b.env-=pulse
    b.R[16+TARGETS[b.z+2][1],16]=pulse
end
function birth(seed,p=nothing)
    rng=Xoshiro(seed)
    initial=rand(rng,0:179)
    b=World(rng=rng,phase=something(p,initial),s=rand(rng,1:2),
            m=pol(rand(rng,1:2)),z=rand(rng,1:2),tv=pol(rand(rng,1:2)))
    if harvest(b.phase)
        release!(b,1)
        for _=61:b.phase
            diffuse!(b)
        end
    end
    b
end
function advance!(b,t)
    harvest(b.phase) && diffuse!(b)
    stop=b.phase+(t==1440 ? 90 : 1)
    for h=60*(div(b.phase,60)+1):60:stop
        p=mod(h,180)
        if p==120
            recover!(b)
        elseif p==0
            b.z=rand(b.rng,1:2)
        else
            release!(b,t)
        end
    end
    b.phase=mod(stop,180)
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
    if b.phase<60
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
    LocalObs(b.dx,b.dy,round(b.W[i,j]/1e-4)*1e-4,r[i,j],r[mod1(i-1,N),j],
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
    n=min(80,b.R[u,v],3200-b.e)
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
    60<=p<174 && return 1
    c=source(i)!=k ? 2 : meaning(i)*pol(site(i))==1 ? 3 : 4
    p<54 ? c : p<60 ? c+3 : c+6
end

Base.@kwdef mutable struct Agent
    group::Symbol
    q::Matrix{Float64}=fill(1/1440,8,180)
    buf::Matrix{Float64}=similar(q)
    buf12::Matrix{Float64}=similar(q)
    best_k2::Int=0
    viewq::Matrix{Float64}=similar(q)
    marg::Vector{Float64}=zeros(8)
    weights::Vector{Float64}=zeros(11)
    hits::Matrix{Float64}=zeros(2,11)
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
    pm::Vector{Float64}=zeros(180)
    lastM::Int=100
    errors::Vector{UInt8}=zeros(UInt8,2)
    counts::Vector{Int}=zeros(Int,2)
    patrol::Int=3
    rho::Int=0
    info::Int=rho*2600
    motor::Int=(100-rho)*2600
    elapsed::Int=0
end
function marginal!(v,q)
    fill!(v,0.)
    @inbounds for j=1:180,i=1:8
        v[i]+=q[i,j]
    end
    v
end
# K^d: at least one jump gives uniform phase and fresh Z. Otherwise at
# least one wrap refreshes Z, preserving the mass of each (s,m) pair.
function predict!(out,q,d,v)
    marginal!(v,q)
    h=KEEP^d
    @inbounds for i=1:2:7
        v[i]=v[i+1]=(1-h)*(v[i]+v[i+1])/360
    end
    @inbounds for j=1:180
        u=j+d
        dest=mod1(u,180)
        if u>180
            for i=1:2:7
                out[i,dest]=out[i+1,dest]=h*(0.5*(q[i,j]+q[i+1,j]))+v[i]
            end
        else
            for i=1:8
                out[i,dest]=h*q[i,j]+v[i]
            end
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
            for j=1:180
                q[i,j]=q[i+1,j]=0.125*f*pm[j]
            end
            continue
        end
        scale=1-f+0.25*f/old
        for j=1:180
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
    @inbounds for j=1:180,i=1:8
        a.q[i,j]=v[i]/180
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
        @inbounds for p=0:179
            f=(p<60)==(y!=0) ? .9 : .1
            for i=1:8
                q[i,p+1]*=f
            end
        end
    elseif j>0 && !(j==a.ate_site && o.r_here==0 && !shock)
        @inbounds for p=0:179,i=1:8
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
            @inbounds for p=0:179,i=1:8
                q[i,p+1]*=L[row(mod(p-6,180),i,k),id]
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
    sum(@view q[:,1:60])<0.10 && (a.observed=0)
    sum(@view q[:,61:120])<0.10 && (a.ate_site=0)
    nothing
end
function planningbelief!(a,other)
    q=a.q
    out=a.viewq
    if a.group==:DECOUPLED_ROT90
        @inbounds for j=1:180,i=1:8
            out[i,mod1(j+90,180)]=q[i,j]
        end
    elseif a.group==:DECOUPLED_YOKED
        v=marginal!(a.marg,q)
        @inbounds for j=1:180,i=1:8
            out[i,j]=other[j]*v[i]
        end
    else
        return q
    end
    out
end

reserve(e,d)=max(0.,1-4d/max(1,e-300))
function go(e,m,d,hit,haz,mass=1.)
    e<=9d && return 0.
    reserve(e,d)*(hit+(mass-hit-haz)*.35+haz*(m>50 ? .5 : .05))
end
function gofuture(q,x,y,e,m,k,delay)
    d=travel(x,y,k)
    n=d+delay
    h=KEEP^n
    left=right=(1-h)/6
    @inbounds for p=60:119
        j=mod(p-n,180)+1
        for i=1:2:7
            l,r=q[i,j],q[i+1,j]
            if p<n
                l=r=.5*(l+r)
            end
            left+=h*l
            right+=h*r
        end
    end
    k==3 ? go(e,m,d,left,right) : go(e,m,d,right,left)
end
# At p>=174 a new structured sign is drawn before y2. Row 11 is
# its marginal given the arrival state. The two GO distances are equal.
like(c,y)=c==11 ? (L[9,y]+L[10,y])/2 : L[c,y]
miclass(p,i,k)=p>=174 && source(i)==k ? 11 : row(p,i,k)
function information(w)
    count(>(0.),w)<=1 && return 0.
    mi=0.
    @inbounds for y=1:9
        py=0.
        for c=1:11
            py+=w[c]*like(c,y)
        end
        for c=1:11
            l=like(c,y)
            w[c]>0 && (mi+=w[c]*l*log(l/py))
        end
    end
    max(0.,mi)
end
function probe!(a,q,k,d,e,m)
    pred=predict!(a.buf,q,d,a.marg)
    w=fill!(a.weights,0.)
    hits=fill!(a.hits,0.)
    dg=travel(TARGETS[k]...,3)
    n=6+dg
    h=KEEP^n
    @inbounds for p=0:179,i=1:8
        c=miclass(p,i,k)
        v=pred[i,p+1]
        w[c]+=v
        # n=30, so a wrap can never land in the harvest window.
        if harvest(p+n)
            hits[site(i),c]+=h*v
        end
    end
    mi=iszero(a.observed & (1<<(k-1))) ? information(w) : 0.
    rem_e=e-9d-30
    expected=0.
    @inbounds for y=1:9
        mass=l=r=0.
        for c=1:11
            f=like(c,y)
            mass+=w[c]*f
            l+=hits[1,c]*f
            r+=hits[2,c]*f
        end
        l+=mass*(1-h)/6
        r+=mass*(1-h)/6
        # go is homogeneous in mass, hence no posterior division required
        expected+=max(go(rem_e,m,dg,l,r,mass),go(rem_e,m,dg,r,l,mass))
    end
    mi,reserve(e,d)*expected
end
function affordable_after12(a,k2,d2,paid)
    a.group!=:BEST_STATIC_SPLIT && return true
    info,motor=a.info,a.motor
    bi,bm=3a.rho,3*(100-a.rho)
    # Reproduce debit! for idle ticks, including base-cost transfers.
    for _=1:12
        info+motor>=300 || return false
        fee=paid ? 200 : 0
        remaining=info+motor-300
        info=clamp(info-bi,0,remaining)
        motor=remaining-info
        info=max(0,info-fee)
        paid=info>=bi+200
    end
    if !paid
        return k2>=3 && motor>=(bm+400)*d2
    end
    n=d2+(k2<=2 ? 6 : 0)
    info>=(bi+200)*n+(k2<=2 ? 400d2 : 0) &&
        motor>=bm*n+(k2>=3 ? 400d2 : 0)
end
function stay!(a,q,x,y,e,m,epi)
    a.best_k2=0
    e12=e-60
    e12<=0 && return -log(.01)
    lost=0.
    @inbounds for p=60:119,i=1:8
        lost+=q[i,p+1]*(KEEP^12*(p>=108)+(1-KEEP^12)*2/3)
    end
    keep=1.0-lost
    q12=nocirc(a.group) ? q : predict!(a.buf12,q,12,a.marg)
    paid=maintained(a)
    best=Inf
    for k2 in (1,2,3,4)
        d2=travel(x,y,k2)
        affordable_after12(a,k2,d2,paid) || continue
        if k2<=2
            mi2,surv2=probe!(a,q12,k2,d2,e12,m)
            score2=-log(max(keep*surv2,.01))-(epi ? mi2 : 0.)
        else
            surv2=keep*gofuture(q12,x,y,e12,m,k2,0)
            score2=-log(max(surv2,.01))
        end
        if score2<best
            best=score2
            a.best_k2=k2
        end
    end
    a.best_k2==0 ? -log(.01) : best
end
maintained(a)=a.group!=:BEST_STATIC_SPLIT || a.info>=200+3a.rho
function affordable(a,k,d)
    a.group!=:BEST_STATIC_SPLIT && return true
    k==STAY && return true
    if !maintained(a)
        return k>=3 && a.motor>=(400+3*(100-a.rho))*d
    end
    n=d+(k<=2 ? 6 : 0)
    a.info>=(200+3a.rho)*n+(k<=2 ? 400d : 0) &&
        a.motor>=3*(100-a.rho)*n+(k>2 ? 400d : 0)
end
function plan!(a,o,other=nothing,epi=!riskonly(a.group))
    q=planningbelief!(a,other)
    x,y,e,m=o.dx_prop,o.dy_prop,o.e_body,o.membrane
    best=Inf
    chosen=0
    for k in (0,1,2,3,4)
        d=k==0 ? 0 : travel(x,y,k)
        k!=0 && !affordable(a,k,d) && continue
        score=if k==0
            stay!(a,q,x,y,e,m,epi)
        elseif k<=2
            mi,surv=probe!(a,q,k,d,e,m)
            -log(max(surv,.01))-(epi ? mi : 0.)
        else
            -log(max(gofuture(q,x,y,e,m,k,0),.01))
        end
        if score<best
            best=score
            chosen=k
        end
    end
    chosen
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
    vx,vy
end
function act!(a,o,other=nothing)
    vx,vy=velocity!(a,o)
    a.best_k2=0  # one event per planning decision
    if maximum(resources(o))>0
        a.left=a.sample=a.dest=0
        return gradient(o)
    end
    a.sample>0 && return steer(o.dx_prop,o.dy_prop,vx,vy,TARGETS[a.sample]...)
    if a.dest in (1,2) && arrived(o,a.dest) && signal(o.w_here)==0
        a.left=0
    end
    if a.left==0 || (a.dest>=3 && arrived(o,a.dest))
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
        a.left=12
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
    # At phase 45 the directly reachable left site opens on arrival.
    # Residual uncertainty about meaning makes N informative.
    a.q[1,46]=.98
    a.q[3,46]=.02
    obs(e)=LocalObs(0.,0.,0.,0,0,0,0,0,100,e)
    @assert 900>9*(8+24)+30 && 900>9*16
    high=plan!(a,obs(2600))
    low=plan!(a,obs(900))
    offhigh=plan!(a,obs(2600),nothing,false)
    offlow=plan!(a,obs(900),nothing,false)
    mi=first(probe!(a,a.q,1,8,2600,100))
    (;high,low,offhigh,offlow,mi)
end

# Calibration controls are outside the decision path for experimental agents.
function control(g,b,o,rng,a)
    vx,vy=velocity!(a,o)
    g==:RANDOM && return rand(rng,DIRS)
    maximum(resources(o))>0 && return gradient(o)
    target=g==:BLIND_HARVEST ? TARGETS[3] : b.phase<120 ? TARGETS[2+b.z] : (0,0)
    steer(o.dx_prop,o.dy_prop,vx,vy,target...)
end
function phases!(v,q)
    @inbounds for j=1:180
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
function debit!(a,paid,probe,dir)
    bi=min(a.info,3a.rho)
    bm=min(a.motor,3*(100-a.rho))
    deficit=min(a.info+a.motor,300)-bi-bm
    a.info-=bi
    a.motor-=bm
    extra=min(deficit,a.info)
    a.info-=extra
    a.motor-=deficit-extra
    # On the terminal tick the body may have less than the full fee left.
    paid && (a.info-=min(200,a.info))
    if dir!=STILL
        (probe ? (!paid || a.info<400) : a.motor<400) && return STILL
        if probe
            a.info-=400
        else
            a.motor-=400
        end
    end
    dir
end
function simulate(seed,g;rho=0,donor=nothing,record=nothing,trace=nothing,diagnostic=false,
                  initial=nothing,completed_per_cycle=nothing)
    b=birth(seed,initial)
    a=Agent(group=g,rho=rho)
    rng=Xoshiro(seed+5000)
    calibrated=g in (:ORACLE,:BLIND_HARVEST,:RANDOM)
    split=g==:BEST_STATIC_SPLIT
    pm=zeros(180)
    err=Int[]
    correct=trials=normal=famine=noisy=life=0
    actions=stays=run=max_stay_run=rest_flips=prev_rest_dest=0
    stay_cont_counts=zeros(Int,4)
    completed=false
    charged=false
    steps=completed_per_cycle===nothing ? 3600 : 180*length(completed_per_cycle)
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
        paid=maintained(a)
        if calibrated
            dir=control(g,b,o,rng,a)
        else
            if !paid
                fill!(a.q,1/1440)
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
                if finishing && completed_per_cycle!==nothing
                    completed_per_cycle[cld(t,180)]+=1
                end
                if diagnostic
                    @assert g==:NO_CIRC_SAME_COST
                    # dev-only elapsed comparator, anchored at birth
                    j=mod1(a.elapsed+1,180)
                    marginal!(a.marg,a.q)
                    fill!(a.q,0.)
                    a.q[:,j].=a.marg
                    a.elapsed+=1
                end
            end
            other=donor===nothing ? nothing : view(donor,:,t)
            dir=act!(a,o,other)
            actions+=1
            stays+=a.dest==0
            run=a.dest==0 ? run+1 : 0
            max_stay_run=max(max_stay_run,run)
            if a.dest==0 && a.best_k2>0
                stay_cont_counts[a.best_k2]+=1
            end
            rest_dest=120<=b.phase<180 ? a.dest : 0
            rest_flips+=prev_rest_dest in (1,2) && rest_dest==3-prev_rest_dest
            prev_rest_dest=rest_dest
            if record!==nothing || 1801<=t<=2160
                phases!(pm,a.q)
                record===nothing || (record[:,t].=pm)
                if 1801<=t<=2160
                    delta=abs(argmax(pm)-1-b.phase)
                    push!(err,min(delta,180-delta))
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
        split && (dir=debit!(a,paid,probe,dir))
        if probe && dir!=STILL
            normal+=4*(721<=t<=1440)
            famine+=4*(2161<=t<=3600)
        end
        c_mem=paid && g!=:SIMPLE_BASELINE
        c_circ=c_mem && g!=:NO_CIRC_FREE
        cost=min(b.e,3+c_mem+c_circ+4*(dir!=STILL))
        b.e-=cost
        b.diss+=cost
        n=b.e>0 && harvest(b.phase) ? intake!(b) : 0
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
        for t=last+1:3600,j=1:180
            record[j,t]=record[mod1(j-1,180),t-1]
        end
    end
    (;life,completed,normal=normal/4,famine=famine/8,noisy=noisy/life,
      reached=!isempty(err),error=isempty(err) ? 90. : median(err),
      accuracy=correct/max(trials,1),stay_rate=stays/max(actions,1),
      max_stay_run,rest_flips,stay_cont_counts,
      physical_death=b.membrane<=0 || b.e<=0)
end
