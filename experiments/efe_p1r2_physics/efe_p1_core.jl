module EFEP1Core
using TOML
export P, G, predictions, seeds, phenomenal_claim, World, LocalObs, SplitMix64,
       GROUPS, Agent, Oracle, policy, act!, act_oracle!, observe, step!, step_wave!,
       step_body!, diffuse!, peak, energy, IDLE, LEFT, RIGHT, resetcue!, waves

const phenomenal_claim = :not_certified
const config = TOML.parsefile(joinpath(@__DIR__, "efe_p1_predictions.toml"))
@assert Symbol(config["meta"]["phenomenal_claim"]) === phenomenal_claim
section(name) = (; (Symbol(k)=>v for (k,v) in config[name])...)
const P = section("physics")
const G = section("gates")
const seeds = section("seeds")
const predictions = config["predictions"]
const N = P.grid_n
const E0 = P.e_env_init + P.e_body_init
@assert P.dx == 1.0 && P.dt == P.body_dt && P.u_release == P.u_tether_end + 1
const C1 = (2.0 - P.wave_damp) - P.wave_mu
const C2 = 1.0 - P.wave_damp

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
    e_body::Int64
    membrane::Int64
end
waves(o::LocalObs) = (o.w_here,o.w_l,o.w_r,o.w_u,o.w_d)

# BEGIN POLICIES
const IDLE, LEFT, RIGHT, UP, DOWN = 0, 1, 2, 3, 4
const GROUPS = (:REFLEX_IDLE,:REFLEX_GRAD,:REFLEX_WAVE,:REFLEX_FIXED_L,
                :REFLEX_FIXED_R,:REFLEX_RAND,:ORACLE,:CUE_1BIT_MEM,:CUE_1BIT_MEM_RESET)
mutable struct Agent
    kind::Symbol
    rng::SplitMix64
    cue::Int
    launched::Bool
end
struct Oracle end
function policy(k,seed)
    k in GROUPS || error("unknown policy")
    k == :ORACLE && return Oracle()
    return Agent(k,SplitMix64(UInt64(seed) ⊻ 0xd1b54a32d192ed03),IDLE,false)
end
paid(a::Agent) = a.kind in (:CUE_1BIT_MEM,:CUE_1BIT_MEM_RESET)
paid(::Oracle) = false
resetcue!(a::Agent) = (a.cue = IDLE; a.launched = false)
resources(o) = (o.r_here,o.r_l,o.r_r,o.r_u,o.r_d)
function gradient(values)
    best = 1
    for i in 2:5
        values[i] > values[best] && (best = i)
    end
    return best - 1
end
function act_oracle!(::Oracle,o::LocalObs,target_dir::Int)::Int
    r = resources(o)
    return maximum(r) > 0 ? gradient(r) : target_dir
end
function act!(a::Agent,o::LocalObs)::Int
    k = a.kind
    k == :REFLEX_IDLE && return IDLE
    r = resources(o)
    found = maximum(r) > 0
    diff = o.w_l - o.w_r
    go = o.w_here > 1.0 && abs(diff) < 1e-3
    if paid(a)
        if found
            resetcue!(a)
            return o.r_here > 0 ? IDLE : gradient(r)
        end
        # Latch the first arrival. Later lobes and the moving release
        # front must not reverse a decision already made.
        if !a.launched && a.cue == IDLE && abs(diff) > 0.01
            a.cue = diff > 0 ? LEFT : RIGHT
        end
        go && a.cue != IDLE && (a.launched = true)
        return a.launched ? a.cue : IDLE
    end
    (found || k == :REFLEX_GRAD) && return gradient(r)
    k == :REFLEX_WAVE && return gradient(waves(o))
    k == :REFLEX_FIXED_L && return LEFT
    k == :REFLEX_FIXED_R && return RIGHT
    # Direction persists only through observable physical momentum.
    go && return side!(a.rng)
    return o.vx == 0.0 ? IDLE : (o.vx < 0 ? LEFT : RIGHT)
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
    i0::Int
    j0::Int
    g::Int
    rng::SplitMix64
end
function World(seed)
    m = N ÷ 2
    World(zeros(Int64,N,N),zeros(Int64,N,N),zeros(N,N),zeros(N,N),
          P.e_env_init,P.e_body_init,0,P.membrane_max,true,
          Float64(m),Float64(m),0.0,0.0,m,m,LEFT,SplitMix64(UInt64(seed)))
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
function step_wave!(b::World)
    w,prev = b.W,b.W_prev
    # Only the center uses the old time slice, so overwrite it in place.
    @inbounds for j in 1:N, i in 1:N
        xp,xm = w[wrap(i+1),j],w[wrap(i-1),j]
        yp,ym = w[i,wrap(j+1)],w[i,wrap(j-1)]
        c = w[i,j]
        lap = (((xp + xm) + yp) + ym) - 4.0*c
        prev[i,j] = (C1*c - C2*prev[i,j]) + P.wave_alpha*lap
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
             quantize(W[i,u]),quantize(W[i,d]),b.vx,b.vy,b.E_body,b.membrane)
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
function step_body!(b::World,action::Int,memory::Bool,free::Bool)
    b.alive || return
    cost = P.c_base + (memory ? P.c_mem : 0) +
           (free && action != IDLE ? P.c_move : 0)
    debit = min(cost,b.E_body)
    b.E_body -= debit
    b.E_diss += debit
    if free && distance2(b,site(b,3-b.g),b.j0) <= P.hazard_radius^2
        b.membrane = max(0,b.membrane-P.hazard_membrane_dmg)
    end
    if b.E_body <= 0 || b.membrane <= 0
        b.alive = false
        return
    end
    free || return
    intake!(b)
    # Semi-implicit Euler, coordinates in (0,N].
    fx = P.body_thrust*((action == RIGHT)-(action == LEFT))
    fy = P.body_thrust*((action == UP)-(action == DOWN))
    b.vx += P.body_dt*(fx-P.body_drag*b.vx)
    b.vy += P.body_dt*(fy-P.body_drag*b.vy)
    b.x = mod1(b.x + P.body_dt*b.vx,Float64(N))
    b.y = mod1(b.y + P.body_dt*b.vy,Float64(N))
    return nothing
end
function step!(b::World,a,u::Int; force::Int=0)
    if u == 1
        b.i0,b.j0 = cell(b.x),cell(b.y)
        b.x,b.y = Float64(b.i0),Float64(b.j0)
        b.vx,b.vy = 0.0,0.0
        choice = side!(b.rng)
        b.g = force == 0 ? choice : force
    end
    target = site(b,b.g)
    if u <= P.wave_cue_steps
        b.W[target,b.j0] += P.wave_cue_amp
    elseif u == P.u_release
        b.W[b.i0,b.j0] += P.wave_go_amp
        @assert b.E_env >= P.r_pulse
        b.E_env -= P.r_pulse
        b.R[target,b.j0] += P.r_pulse
    end
    step_wave!(b)
    diffuse!(b)
    obs = observe(b)
    action = b.alive ? (a isa Oracle ? act_oracle!(a,obs,b.g) : act!(a,obs)) : IDLE
    if u == P.u_tether_end
        @assert peak(b) < G.wave_u60_max_abs
        @assert all(v -> v === 0.0,waves(obs))
        a isa Agent && a.kind == :CUE_1BIT_MEM_RESET && resetcue!(a)
    end
    step_body!(b,action,paid(a),u >= P.u_release)
    if u == P.t_cyc
        @assert peak(b) < 1e-14
        b.E_env += sum_int64(b.R)
        fill!(b.R,0)
    end
    @assert abs(energy(b)-E0) == G.cons_err_max == 0
    @assert minimum(b.R) >= 0 && all(isfinite,b.W) && all(isfinite,b.W_prev)
    return action
end
end
