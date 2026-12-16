module EFEP2Core
using TOML
export P,G,F,seeds,predictions,phenomenal_claim,World,Agent,LocalObs,GROUPS,
       act!,step!,step_wave!,step_body!,observe,energy,policy,episode,
       STAY,PROBE_N,PROBE_S,GO_L,GO_R,I_epi,Risk_int,IDLE

const phenomenal_claim = :not_certified
const config = TOML.parsefile(joinpath(@__DIR__, "efe_p2_predictions.toml"))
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
const IDLE, LEFT, RIGHT, UP, DOWN = 0,1,2,3,4
const STAY, PROBE_N, PROBE_S, GO_L, GO_R = 0,1,2,3,4
const GROUPS = (:EFE_INTACT,:RISK_ONLY,:MEM_RESET,:YOKED,:PASSIVE,
                :CURIOSITY_ERR,:DARK_ROOM_IDLE)
const Q8 = NTuple{8,Float64}
const YS = ((1,1),(1,-1),(-1,1),(-1,-1))
const PRIOR = ntuple(_ -> 0.25,4)
const BURN = P.c_base+P.c_mem
const SPEED = P.body_dt*P.body_thrust/P.body_drag
const OFF = 0.5
role(i) = i <= 4 ? 1 : 2
meaning(i) = mod1(i,4) <= 2 ? 1 : -1
side(i) = isodd(i) ? 1 : 2
polarity(z) = z == 1 ? 1 : -1
target(k) = k <= 2 ? (0,polarity(k)*P.probe_dist) : (-polarity(k-2)*P.site_dist,0)
expand(ep) = ntuple(i -> ep[cld(i,2)]*0.5,8)
marginal(q) = ntuple(i -> q[2i-1]+q[2i],4)
mass(v) = foldl(+,v;init=0.0)
normalize(v) = (p=mass(v); ntuple(i -> v[i]/p,length(v)))
pz(q,z) = ((q[z]+q[z+2])+(q[z+4]+q[z+6]))
function likelihood(i,k,y)
    role(i)  !=  k && return 0.25
    mu = meaning(i)*polarity(side(i))
    y == (mu,mu) ? F.p_info_match : (1-F.p_info_match)/3
end
joint(q,k,y) = ntuple(i -> q[i]*likelihood(i,k,y),8)
result(q,z) = normalize(ntuple(i -> q[i]*(side(i)==z ? F.p_res_match : 1-F.p_res_match),8))
function I_epi(q::Q8,k::Int)
    k in (PROBE_N,PROBE_S) || return 0.0
    # Evaluate the candidate role first for bit-identical symmetric cases.
    order = ntuple(i -> mod1(i+4*(k-1),8),8)
    all(i -> q[order[i]]==0.0,1:4) && return 0.0
    info = 0.0
    for y in YS
        mix = 0.0
        for i in order
            mix += q[i]*likelihood(i,k,y)
        end
        for i in order
            p = likelihood(i,k,y)
            info += q[i]*p*log(p/mix)
        end
    end
    max(info,0.0)
end

Base.@kwdef mutable struct Agent
    kind::Symbol
    rng::SplitMix64
    eps::Float64 = F.eps_base
    horizon::Int = F.h_plan_base
    ep::NTuple{4,Float64} = PRIOR
    q::Q8 = expand(PRIOR)
    seen::NTuple{2,Bool} = (false,false)
    err::NTuple{2,Float64} = (0.5,0.5)
    off::Bool = false
    outcome::Bool = false
    membrane::Int = P.membrane_max
    elapsed::Int = 0
    choice::Int = STAY
    ticks::Int = 0
    y1::Int = 0
    gap::Int = 0
    first_go::Int = 0
    uncertain::Bool = false
end
function policy(kind,seed,eps=F.eps_base,h=F.h_plan_base)
    @assert kind in GROUPS && eps in F.eps_grid && h in F.h_plan_grid
    Agent(kind=kind,rng=SplitMix64(UInt64(seed) ⊻ 0xd1b54a32d192ed03),eps=eps,horizon=h)
end
function anchor!(a)
    a.kind == :MEM_RESET && (a.ep=PRIOR; a.err=(0.5,0.5))
    a.q=expand(a.ep)
    a.seen=(false,false)
    a.off=a.outcome=a.uncertain=false
    a.elapsed=a.ticks=a.choice=a.y1=a.gap=a.first_go=0
end
I_epi(a::Agent,k) = k in (1,2) && !a.off && !a.seen[k] ? I_epi(a.q,k) : 0.0

# Internal estimate only. A unit of extra propulsion consumes that fraction
# of the available reserve. Failure to finance the trip is absorbing.
travel(x,y,k) = ceil(Int,(abs(target(k)[1]-x)+abs(target(k)[2]-y))/SPEED)
function survival(q,seen,x,y,e,mem,wait,k,h)
    e > 0 && mem > 0 || return 0.0
    moves = k==STAY ? 0 : travel(x,y,k)
    cost = moves*P.c_move
    reserve = max(0.0,1-cost/max(1,e-BURN*wait))
    if k in (GO_L,GO_R)
        e > BURN*max(wait,moves)+cost || return 0.0
        correct = pz(q,k-2)
        # A wrong site entails exposure throughout an observation interval.
        escape = mem > P.hazard_membrane_dmg*P.probe_obs_gap &&
                 e > BURN*P.t_cyc+cost
        return reserve*(correct+(escape ? pz(q,5-k) : 0.0))
    end
    if wait<=0
        return e > BURN*P.t_cyc+cost ? reserve : 0.0
    end
    duration = k==STAY ? min(wait,F.t_macro_max) : moves+P.probe_obs_gap
    left = e-BURN*duration-cost
    left > 0 || return 0.0
    h==1 && return reserve
    rem = max(0,wait-duration)
    function continuation(post,visited,px,py)
        best = max(survival(post,visited,px,py,left,mem,rem,GO_L,h-1),
                   survival(post,visited,px,py,left,mem,rem,GO_R,h-1))
        if h>2
            for j in 1:2
                if !visited[j] && travel(px,py,j)+P.probe_obs_gap < rem
                    best=max(best,survival(post,visited,px,py,left,mem,rem,j,h-1))
                end
            end
        end
        best
    end
    k==STAY && return continuation(q,seen,x,y)
    px,py=target(k)
    (seen[k] || rem==0) && return reserve*continuation(q,seen,px,py)
    expected=0.0
    for ypair in YS
        v=joint(q,k,ypair)
        expected += mass(v)*continuation(normalize(v),Base.setindex(seen,true,k),px,py)
    end
    reserve*expected
end
function Risk_int(a,o,k)
    wait=a.off ? 0 : max(0,P.u_explore_end-a.elapsed)
    prob=survival(a.q,a.seen,o.dx_prop,o.dy_prop,o.e_body,o.membrane,wait,k,a.horizon)
    -log(clamp(prob,a.eps,1.0))
end
function plan!(a,o)
    best=Inf
    ties=0
    pick=STAY
    for k in STAY:GO_R
        value=0.0
        if k in (PROBE_N,PROBE_S)
            (a.off || a.kind==:PASSIVE || (a.seen[k] && a.kind != :CURIOSITY_ERR)) && continue
            if a.kind==:CURIOSITY_ERR
                value=a.err[k]
            elseif a.kind != :RISK_ONLY
                value=I_epi(a,k)
            end
        end
        score=Risk_int(a,o,k)-value
        if score<best
            pick,best,ties=k,score,1
        elseif score==best && pick != STAY
            ties+=1
            mod(draw!(a.rng),UInt64(ties))==0 && (pick=k)
        end
    end
    select_action!(a,pick)
end
function select_action!(a,pick)
    if pick in (GO_L,GO_R) && a.first_go==0
        a.first_go=pick-2
        pm=a.ep[1]+a.ep[3]
        # Flag first GO if sign-mapping confidence max(pm, 1-pm) < F.p_res_match.
        a.uncertain=max(pm,1.0-pm)<F.p_res_match
    end
    if a.choice != pick
        a.y1=a.gap=0
    end
    a.choice=pick
    a.ticks=0
end
function perceive!(a,o)
    if o.e_body<P.e_forget_thresh
        old=marginal(a.q)
        a.ep=ntuple(i -> 0.95*a.ep[i]+0.05*0.25,4)
        a.q=ntuple(i -> (j=cld(i,2); a.ep[j]*a.q[i]/old[j]),8)
    end
    hit=o.membrane<a.membrane
    a.membrane=o.membrane
    if !a.outcome && (hit || o.r_here>0) && o.dx_prop != 0
        z=o.dx_prop<0 ? 1 : 2
        a.q=result(a.q,hit ? 3-z : z)
        a.ep=marginal(a.q)
        a.off=a.outcome=true
        a.ticks=0
    end
    k=a.choice
    if k in (1,2) && !a.off
        near=abs(o.dx_prop)<=0.5 && abs(o.dy_prop-target(k)[2])<=0.5
        if near && abs(o.w_here)<OFF
            a.off=true
            a.ticks=0
        elseif a.y1==0
            if near && abs(o.w_here)>P.probe_obs_thresh
                a.y1=Int(sign(o.w_here))
                a.gap=P.probe_obs_gap
            end
        elseif (a.gap-=1)==0
            if near && abs(o.w_here)>P.probe_obs_thresh
                pair=(a.y1,Int(sign(o.w_here)))
                a.err=Base.setindex(a.err,(a.err[k]+(pair[1] != pair[2]))/2,k)
                if !a.seen[k]
                    a.q=normalize(joint(a.q,k,pair))
                    a.ep=marginal(a.q)
                    a.seen=Base.setindex(a.seen,true,k)
                end
            end
            a.y1=a.ticks=0
        end
    end
end
function steer(o,k)
    x,y=target(k)
    coast=(1-P.body_dt*P.body_drag)/P.body_drag/2
    dx=x-o.dx_prop-coast*o.vx
    dy=y-o.dy_prop-coast*o.vy
    max(abs(dx),abs(dy))<SPEED/2 && return IDLE
    abs(dx)>abs(dy) ? (dx<0 ? LEFT : RIGHT) : (dy<0 ? DOWN : UP)
end
function act!(a::Agent,o::LocalObs)::Int
    a.kind==:DARK_ROOM_IDLE && return IDLE
    perceive!(a,o)
    # Count own actions since proprioceptive reset, never read a world clock.
    if a.elapsed>=P.u_explore_end && !a.off
        a.off=true
        a.ticks=0
    end
    r=(o.r_here,o.r_l,o.r_r,o.r_u,o.r_d)
    if maximum(r)>0
        a.elapsed+=1
        a.ticks=0
        return argmax(r)-1
    end
    if a.ticks==0 || a.ticks>=F.t_macro_max || (a.choice>=GO_L && abs(o.dx_prop-target(a.choice)[1])<=0.5 && abs(o.dy_prop)<=0.5)
        plan!(a,o)
    end
    a.elapsed+=1
    a.ticks+=1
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
    m::Int
    nsign::Int
    rng::SplitMix64
end
function World(seed)
    rng=SplitMix64(UInt64(seed))
    m = N ÷ 2
    World(zeros(Int64,N,N),zeros(Int64,N,N),zeros(N,N),zeros(N,N),
          P.e_env_init,P.e_body_init,0,P.membrane_max,true,
          Float64(m),Float64(m),0.0,0.0,0.0,0.0,m,m,LEFT,side!(rng),polarity(side!(rng)),1,rng)
end
wrap(i) = mod1(i,N)
cell(x) = wrap(round(Int,x))
site(b,dir) = wrap(b.i0 + (dir == LEFT ? -P.site_dist : P.site_dist))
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
            b.nsign=polarity(side!(b.rng))
        end
        prev[b.i0,probe(b,b.s)] += P.probe_amp*b.m*(b.g==1 ? 1.0 : -1.0)
        prev[b.i0,probe(b,3-b.s)] += P.probe_amp*b.nsign
    end
    b.W,b.W_prev = prev,w
    return nothing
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
function step_body!(b::World,action::Int,released::Bool)
    b.alive || return
    cost = P.c_base + P.c_mem +
           (action != IDLE ? P.c_move : 0)
    debit = min(cost,b.E_body)
    b.E_body -= debit
    b.E_diss += debit
    if released && distance2(b,site(b,3-b.g),b.j0) <= P.hazard_radius^2
        b.membrane = max(0,b.membrane-P.hazard_membrane_dmg)
    end
    if b.E_body <= 0 || b.membrane <= 0
        b.alive = false
        return
    end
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
    b.g=side!(b.rng)
end
probe(b,k)=wrap(b.j0+polarity(k)*P.probe_dist)
function step!(b::World,a::Agent,u::Int,forced::Int=-1)
    if u==1
        begin_cycle!(b)
        anchor!(a)
    elseif u==P.u_release
        @assert b.E_env>=P.r_pulse
        b.E_env-=P.r_pulse
        b.R[site(b,b.g),b.j0]+=P.r_pulse
    end
    step_wave!(b,u)
    diffuse!(b)
    obs=observe(b)
    action=IDLE
    if b.alive
        if a.kind==:YOKED
            @assert IDLE<=forced<=DOWN
            perceive!(a,obs)
            action=forced
        else
            action=act!(a,obs)
        end
    end
    step_body!(b,action,u>=P.u_release)
    if u==P.t_cyc
        b.E_env+=sum_int64(b.R)
        fill!(b.R,0)
    end
    @assert abs(energy(b)-E0)==G.cons_err_max==0
    @assert min(minimum(b.R),b.E_env,b.E_diss,b.E_body,b.membrane)>=0
    @assert all(isfinite,b.W) && all(isfinite,b.W_prev)
    action
end

function episode(kind,seed,eps=F.eps_base,h=F.h_plan_base; trace=nothing)
    tape=kind==:YOKED ? episode(:EFE_INTACT,seed+1000,eps,h).actions : nothing
    actions=zeros(Int,P.t_cyc*P.n_cyc)
    b=World(seed)
    a=policy(kind,seed,eps,h)
    correct=visits=noisy=steps=cycles=choices=hits=uncertain=0
    for c in 1:P.n_cyc
        visited=false
        decision=0
        for u in 1:P.t_cyc
            t=(c-1)*P.t_cyc+u
            actions[t]=step!(b,a,u,isnothing(tape) ? -1 : tape[t])
            if trace!==nothing
                write(trace,b.R,b.W,b.W_prev,b.E_env,b.E_body,b.E_diss,b.membrane,
                      b.x,b.y,b.vx,b.vy,b.dx_prop,b.dy_prop,b.s,b.m,b.g,b.rng.state,
                      actions[t],a.rng.state)
                for v in a.q
                    write(trace,v)
                end
            end
            if c>=4
                steps+=1
                visited |= distance2(b,b.i0,probe(b,b.s))<=P.intake_radius^2
                noisy += distance2(b,b.i0,probe(b,3-b.s))<=P.intake_radius^2
            end
            if u>=P.u_release && decision==0
                for z in 1:2
                    if distance2(b,site(b,z),b.j0)<=P.hazard_radius^2
                        decision=z
                        break
                    end
                end
            end
            b.alive || break
        end
        if c>=4
            cycles+=1
            visits+=visited
        end
        correct+=decision==b.g
        selected=kind==:YOKED ? decision : a.first_go
        choices+=selected != 0
        hits+=selected==b.g
        uncertain+=a.uncertain
        b.alive || break
    end
    (;complete=b.alive,correct,visits,noisy,steps,cycles,choices,hits,uncertain,actions)
end
end
