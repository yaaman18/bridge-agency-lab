# S92-1 run (discussion/specs/S92-1-draft-divide-headroom.md r2; predictions frozen in predictions.toml / experiments/freeze-s92-1.txt).
# Stage 0b: the existing Ctl.may_divide gate (core/matter.jl:77,112) on the unchanged OneLife{LawL2} + the S91b C0_B8 forager
# (TabL(FGT), no memory); 7 arms (ALWAYS_DIVIDE, ALWAYS_NO_DIVIDE, FIXED_NCAP, FIXED_PERIOD, FIXED_MIX, ENV_ONLY, ORACLE_BODY)
# x 3 environments (env_depl, env_depl_hard, env_stat).
# smoke: frozen92_1 + the gates GD-1..GD-4 + the KC guard on the test seeds 929101..929104 only (fixed representative candidates,
# SMOKE_REP); no selection, no run metric and no E0-E3 is computed.
# run: frozen92_1 + out/neg_controls.out (5 NC, the 2 script SHA-256 lines exactly) + all smoke gates (a failure of any of them
# is recorded with its reason, E0: MISS and stage1_gate: INVALID in out/s92_1.out, then run stops with an error), then the
# selection stage (seeds 921001..921024, every candidate, threaded, then a full reverse-order threaded rerun (I-R P6): all 1,656
# candidate digests and the 5 selected rules must match), then 48 evaluation seeds x 7 arms = 336 runs (4000 steps, threaded) and
# a full reverse-order single-thread rerun (336/336 digest match), the metrics, G-a / G-b, E0-E3 and stage1_gate to out/s92_1.out.
# Not executed before the independent I-R. The selection and evaluation seeds are driven by run only.
# The engine is core/one_life.jl's _live copied from its source text, with the circuit step replaced by LabCore.step_s91b! (the
# S91b adapter's source copy of circuit.jl step! with its draw hook, unchanged) and `step!(w, ())` replaced by
# `step!(w, (), Ctl(may_divide = _ -> allow_div))` (the only change of the physics); further insertions are read-only meters of the
# KC / MCOST payments and the harvest, and the negative-control flags inj_* (default false; production never sets them).
# Death (spec §2.1, S48 §3.2 order): a step whose pre-step life is dead or has an empty body runs the detection only (dead: as it
# is; empty: _detect, dead = true, death = t); decide and _live_s92_1 are not called on it. A living step that leaves the body
# empty is followed by that detection at once (the bed's step-end alive check; alive_steps = that step's index, as the bed).
# core/, rust/, formal/ and experiments/s91b_online_memory/ are not changed. Sums of run metrics are left-associative Float64 folds
# in ascending seed / step order; a non-finite metric aborts. phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 4 experiments/s92_1_divide_headroom/s92_1_run.jl [smoke|run]

using SHA
using Printf

const S921 = @__DIR__
const LAB921 = normpath(joinpath(S921, "..", ".."))
include(joinpath(LAB921, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl"))   # Main: LabCore, AUESeamBed
using .AUESeamBed
import .AdapterAUEATabLMem as AM
const MC = AM.S90MemCore
const OUT921 = joinpath(S921, "out"); mkpath(OUT921)

# ================================================================ frozen inputs (spec §1)
const FROZEN921 = [
    ("experiments/s92_1_divide_headroom/predictions.toml", "72fadb3b7239c1efad32c73c6898a06fa7d9a608cb5b9dbd1df30e61050d41a5"),
    ("discussion/specs/S92-1-draft-divide-headroom.md", "c4f77c0460756c389ab6b8f00d947e887d77252e490bfb6f65747e3f3c3c5b44"),
]
# the unchanged references (spec §1): as found at I (= the S92-0 constants; core/ = git HEAD 65c67b2)
const UNCHANGED921 = [
    ("core/one_life.jl", "c61c5a2152e47c9bb8555e4ed91e815255ebbf2560bf456d6faa1f9943fb6044"),
    ("core/circuit.jl", "295a6e17b4d99f90a67961187911ca36270d199b5806a9acbe4be4d8a20d1473"),
    ("core/matter.jl", "00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca"),
    ("core/LabCore.jl", "2a687291b52d9d158bdb971e4feb333377fb4a918937bfe67b9d5d0748ade21c"),
    ("experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl", "a35f87830c4ca41330e9276cfc3bd9bc5b2fc4fea1339225b89efb16eda576f5"),
    ("experiments/s91_aue_memory/bed_mem.jl", "ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a"),
    ("experiments/s90_l2l_trm/mem_core.jl", "e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08"),
]
filesha(p) = bytes2hex(open(sha256, joinpath(LAB921, p)))

# experiments/freeze-s92-1.txt: the raw readlines (blank lines included) are exactly the 2 lines "<sha256>  <path>" of FROZEN921, in order.
function freeze_lines_check(lines)
    length(lines) == length(FROZEN921) || return "freeze-s92-1.txt has $(length(lines)) lines, expected exactly $(length(FROZEN921))"
    for (j, (l, (p, h))) in enumerate(zip(lines, FROZEN921))
        l == "$h  $p" || return "freeze-s92-1.txt line $j $(repr(l)) != the code constant for $p"
    end
    return nothing
end
function frozen92_1()
    r = freeze_lines_check(readlines(joinpath(LAB921, "experiments", "freeze-s92-1.txt"))); r === nothing || error("frozen92_1: $r")
    for (p, h) in FROZEN921
        filesha(p) == h || error("frozen92_1: SHA-256 of $p is $(filesha(p)), frozen $h")
    end
    for (p, h) in UNCHANGED921
        filesha(p) == h || error("frozen92_1: SHA-256 of $p is $(filesha(p)), expected $h (unchanged reference)")
    end
    return true
end

# ================================================================ seeds, environments (spec §1)
const SEL_ENVS = ((:env_depl, 921001:921008), (:env_depl_hard, 921009:921016), (:env_stat, 921017:921024))
const EVAL_ENVS = ((:env_depl, 921101:921116), (:env_depl_hard, 921117:921132), (:env_stat, 921133:921148))
const ENV_NAMES = (:env_depl, :env_depl_hard, :env_stat)
const TEST_SEEDS921 = 929101:929104
const STEPS921 = 4000
const T_CRIT = 3.0362832228
const DELTA = 10.0

tseed(s) = (s in TEST_SEEDS921) ? s : error("fixture seed $s outside the test block 929101..929104")
chk(c::Bool, msg) = c || error(msg)
function rep1(f, anchor, new)
    n = length(findall(anchor, f)); n == 1 || error("anchor occurs $n times: $anchor")
    return replace(f, anchor => new)
end

function env921(env::Symbol, s::Integer)::Tuple{Int,Int}
    env === :env_depl && return AM.env_drive(:env_depl, s)
    env === :env_stat && return AM.env_drive(:env_stat, s)
    if env === :env_depl_hard
        c = (s % 200) + 1
        return c <= 40 ? (1, 1) : (0, 0)
    end
    error("unknown environment $env")
end

# FIXED_MIX's own stream (spec §2.1): Mulberry(seed + 200_000), the construction of AM.rand_u64_stream (two uint32 draws per
# entry); 1-based, exp_step s reads rand_div_u64[s + 1]. Separate from the S91b draw stream (seed + 100_000).
function rand_div_stream(seed::Integer, steps::Integer)::Vector{UInt64}
    rng = LabCore.Mulberry(seed + 200_000)
    out = Vector{UInt64}(undef, steps)
    for s in 1:steps
        u1 = UInt32(trunc(UInt64, rng() * 4294967296.0))
        u2 = UInt32(trunc(UInt64, rng() * 4294967296.0))
        out[s] = (UInt64(u1) << 32) | UInt64(u2)
    end
    return out
end
u_div_of(x::UInt64) = Float64(x >> 11) * 2.0^-53

# ================================================================ arms and candidate grids (spec §2.2; permissive -> restrictive, fixed index)
const ARMS921 = (:ALWAYS_DIVIDE, :ALWAYS_NO_DIVIDE, :FIXED_NCAP, :FIXED_PERIOD, :FIXED_MIX, :ENV_ONLY, :ORACLE_BODY)
const CONTROLS = (:ALWAYS_DIVIDE, :ALWAYS_NO_DIVIDE, :FIXED_NCAP, :FIXED_PERIOD, :FIXED_MIX, :ENV_ONLY)
const MULTI_ARMS = (:FIXED_NCAP, :FIXED_PERIOD, :FIXED_MIX, :ENV_ONLY, :ORACLE_BODY)
const NCAP = (28, 24, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10)
const PERIOD = (2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 30, 50)
const PMIX = (0.90, 0.80, 0.70, 0.60, 0.50, 0.40, 0.30, 0.20, 0.15, 0.10, 0.05, 0.02)
const BMIN = (0.30, 0.40, 0.50, 0.55, 0.60, 0.65)        # ORACLE_BODY 1..6
const BMEAN = (0.45, 0.55, 0.60, 0.65, 0.70, 0.75)       # ORACLE_BODY 7..12
const BENV = (0.35, 0.45, 0.55, 0.65)                    # ORACLE_BODY 13..16
const NCAND = Dict(:ALWAYS_DIVIDE => 1, :ALWAYS_NO_DIVIDE => 1, :FIXED_NCAP => 12, :FIXED_PERIOD => 12, :FIXED_MIX => 12,
                   :ENV_ONLY => 16, :ORACLE_BODY => 16)

struct Rule
    arm::Symbol
    idx::Int
    function Rule(arm::Symbol, idx::Integer)
        haskey(NCAND, arm) || error("unknown arm $arm")
        1 <= idx <= NCAND[arm] || error("candidate $idx outside 1..$(NCAND[arm]) for $arm")
        return new(arm, Int(idx))
    end
end
candidates(arm::Symbol) = [Rule(arm, k) for k in 1:NCAND[arm]]
function rule_name(r::Rule)
    a = r.arm; k = r.idx
    a === :ALWAYS_DIVIDE && return "ALWAYS_DIVIDE"
    a === :ALWAYS_NO_DIVIDE && return "ALWAYS_NO_DIVIDE"
    a === :FIXED_NCAP && return "FIXED_NCAP[$k] N_pre < $(NCAP[k])"
    a === :FIXED_PERIOD && return "FIXED_PERIOD[$k] exp_step % $(PERIOD[k]) == 0"
    a === :FIXED_MIX && return "FIXED_MIX[$k] u_div < $(PMIX[k])"
    a === :ENV_ONLY && return "ENV_ONLY[$k] E$((k + 1) ÷ 2):$(isodd(k) ? "pos" : "neg")"
    k <= 6 && return "ORACLE_BODY[$k] B_MIN min_B >= $(BMIN[k])"
    k <= 12 && return "ORACLE_BODY[$k] B_MEAN mean_B >= $(BMEAN[k-6])"
    return "ORACLE_BODY[$k] B_ENV !(old[3] && old[4]) && min_B >= $(BENV[k-12])"
end
# smoke / NC only: one fixed representative candidate per arm (the selection seeds are driven by run only)
const SMOKE_REP = (Rule(:ALWAYS_DIVIDE, 1), Rule(:ALWAYS_NO_DIVIDE, 1), Rule(:FIXED_NCAP, 6), Rule(:FIXED_PERIOD, 4),
                   Rule(:FIXED_MIX, 5), Rule(:ENV_ONLY, 3), Rule(:ORACLE_BODY, 3))
const RULE_AD = Rule(:ALWAYS_DIVIDE, 1)
const RULE_AND = Rule(:ALWAYS_NO_DIVIDE, 1)

# ENV_ONLY (spec §2.2.6): the signature takes the 6 allowed slots of `old` (old[1], old[2], old[3], old[4], old[7], old[8]) and
# nonempty_streak only; no body state (w, N_pre, B) can reach it.
function eval_env_only(rule_idx::Int, old_env6::NTuple{6,Bool}, nonempty_streak::Int)::Bool
    1 <= rule_idx <= 16 || error("ENV_ONLY candidate $rule_idx outside 1..16")
    o = old_env6; e = (rule_idx + 1) ÷ 2
    c = e == 1 ? (o[1] || o[2]) :               # E1: old[1] || old[2]
        e == 2 ? !(o[3] && o[4]) :              # E2: at least one patch non-empty
        e == 3 ? (!o[3] && !o[4]) :             # E3: both patches non-empty
        e == 4 ? (o[1] && o[2]) :               # E4: old[1] && old[2]
        e == 5 ? (o[5] || o[6]) :               # E5: old[7] || old[8]
        e == 6 ? nonempty_streak >= 5 :
        e == 7 ? nonempty_streak >= 10 : nonempty_streak >= 20
    return isodd(rule_idx) ? c : !c
end
function eval_oracle_body(rule_idx::Int, old_env6::NTuple{6,Bool}, min_B::Float64, mean_B::Float64)::Bool
    k = rule_idx
    k <= 6 && return min_B >= BMIN[k]
    k <= 12 && return mean_B >= BMEAN[k-6]
    return !(old_env6[3] && old_env6[4]) && min_B >= BENV[k-12]
end

# Negative-control injections (spec §3.5); NOINJ in production.
Base.@kwdef struct Inj
    nc_d1_bypass::Bool = false       # NC-D1: may_divide passes the first eligible site with an empty neighbour although allow_div == false
    nonconserving::Bool = false      # NC-D2: w.A[1] += 0.01 after step!(w, (), ctl)
    skip_mcost::Bool = false         # NC-D3: the MCOST debit skipped
    env_body_leak::Bool = false      # NC-D4: ENV_ONLY's decision && min_B >= 0.5
    future_g::Bool = false           # NC-D5: allow_div xor (g[exp_step + 1] == (0, 0))
end
const NOINJ = Inj()

# Call counters of decide and _live_s92_1 (atomic; read by the smoke death fixtures only, I-R P2).
const NDECIDE921 = Threads.Atomic{Int}(0)
const NLIVE921 = Threads.Atomic{Int}(0)

# The decision of a rule at the step head (spec §2.1 step 3) from the already-extracted inputs. No supply g is an argument.
function decide(r::Rule, exp_step::Int, o6::NTuple{6,Bool}, streak::Int, N_pre::Int, min_B::Float64, mean_B::Float64,
                u_div::Float64; inj::Inj = NOINJ)::Bool
    Threads.atomic_add!(NDECIDE921, 1)
    a = r.arm
    a === :ALWAYS_DIVIDE && return true
    a === :ALWAYS_NO_DIVIDE && return false
    a === :FIXED_NCAP && return N_pre < NCAP[r.idx]
    a === :FIXED_PERIOD && return (exp_step % PERIOD[r.idx]) == 0
    a === :FIXED_MIX && return u_div < PMIX[r.idx]
    if a === :ENV_ONLY
        v = eval_env_only(r.idx, o6, streak)
        inj.env_body_leak && (v = v && min_B >= 0.5)   # NC-D4 only
        return v
    end
    a === :ORACLE_BODY && return eval_oracle_body(r.idx, o6, min_B, mean_B)
    error("unknown arm $a")
end
# The inputs of the step head read from the pre-step life (old = life.circuit.active, the body of w), then decide.
function decide_from_state(r::Rule, life, exp_step::Int, streak::Int, rdu::Vector{UInt64}; inj::Inj = NOINJ)
    old = life.circuit.active
    o6 = (old[1], old[2], old[3], old[4], old[7], old[8])
    w = life.w
    body = [i for i in eachindex(w.C) if w.C[i] != 0]
    N = length(body); N > 0 || error("decide: empty body at exp_step $exp_step")
    mn = Inf; sb = 0.0
    for i in body; mn = min(mn, w.B[i]); sb = sb + w.B[i]; end   # left fold in site order
    mb = sb / N
    u = u_div_of(rdu[exp_step+1])
    return (allow = decide(r, exp_step, o6, streak, N, mn, mb, u; inj = inj), o6 = o6, N = N, min_B = mn, mean_B = mb, u = u)
end

# ================================================================ the engine: _live_s92_1 (source copy of one_life.jl _live)
function _s92_1_live_source()
    src = read(joinpath(LAB921, "core", "one_life.jl"), String)
    i = findfirst("function _live(s::OneLife{L}, g,", src); i === nothing && error("anchor: _live")
    j = findnext("\nend\n", src, i[1]); f = src[i[1]:j[end]]
    f = rep1(f, "function _live(s::OneLife{L}, g,", "function _live_s92_1(hx, s::OneLife{L}, g,")
    f = rep1(f, "out = step!(circuit, b, [y[1], y[2], 0.0]; noise = noise,",
                "out = LabCore.step_s91b!(circuit, b, [y[1], y[2], 0.0]; draw = hx.draw, noise = noise,")
    pay = "    for i in body; m = min(w.B[i], cost / length(body)); w.B[i] -= m; paid += m; end\n    port_give!(w.port, paid)\n"
    f = rep1(f, "    cost = KC * nk; paid = 0.0\n" * pay, "    cost = KC * nk; paid = 0.0\n" * pay * "    hx.kc += paid\n")
    t = "                take = min(pool[k], d[k] * U); pool[k] -= take\n"
    f = rep1(f, t, t * "                hx.harvest += take\n")
    pay2 = "        for i in body; m = min(w.B[i], cost / length(body)); w.B[i] -= m; paid += m; end\n        port_give!(w.port, paid)\n"
    f = rep1(f, "        cost = MCOST * length(acting); paid = 0.0\n" * pay2,
                "        cost = MCOST * length(acting); paid = 0.0\n" *
                "        if !hx.inj_skip_mcost   # NC-D3 only: the MCOST debit skipped\n" * pay2 * "        end\n" *
                "        hx.mcost += paid\n")
    f = rep1(f, "    step!(w, ())\n",
                "    ctl = hx.nc_d1 === nothing ? LabCore.Ctl(may_divide = _ -> hx.allow_div) : LabCore.Ctl(may_divide = i -> hx.nc_d1(w, i))\n" *
                "    step!(w, (), ctl)\n" *
                "    hx.inj_nonconserving && (w.A[1] += 0.01)   # NC-D2 only\n")
    return f
end
const S921_LIVE_SRC = _s92_1_live_source()

module S921Live
import Main.LabCore
import Main.LabCore: Mulberry, step!, port_give!, port_take!, state_int32
import Main.AdapterAUEATabLMem: OneLife
end
Core.eval(S921Live, Meta.parse(S921_LIVE_SRC))

# Per-step hook object (the meters are read-only records).
mutable struct H921
    draw::Any; allow_div::Bool; nc_d1::Any
    kc::Float64; mcost::Float64; harvest::Float64
    inj_skip_mcost::Bool; inj_nonconserving::Bool
end

live921(hx, life, g) = (Threads.atomic_add!(NLIVE921, 1);
                        Base.invokelatest(S921Live._live_s92_1, hx, life, g, 0.02, 0.004, 0.002, :bin3, true, true, false))

const AD8 = AM.AUEATabLMemAdapter(:C0_B8)
init921(seed::Integer) = AM.make_s91b_initial_state(seed, AD8)
matter_sum(l) = LabCore.total(l.w) + l.pool[1] + l.pool[2]
patch_exec(l) = (a = AM.onelife_acts(l); isempty(a) ? 0 : (length(a) == 1 ? a[1] : error("two patch acts")))
life_digest921(l, pred::AM.TabL) = bytes2hex(sha256(vcat(AM.onelife_encode(l), AM.pred_bytes(pred))))
const PERM17 = collect(1:length(LabCore.FEATURES))

# One run. gsub: an optional drive override s -> (g1, g2) (GD-4 non-leak A only); rsub: an optional rand_div_u64 (non-leak B only).
# trace: keep the per-step states. alive_steps = the bed convention (S91b run_one / S92-0 run92): the step index at which the body
# is empty after the step (0 for a life dead or empty at exp_step 0), else `steps`. nexec = living steps (_live_s92_1 calls),
# ndetect = detection-only steps (0 or 1). A run with alive_steps == 0 is returned here (kc_paid_per_step = NaN) and made invalid
# by run_checked (kc_per_step_checked throws), as before.
function run921(seed::Integer, env::Symbol, rule::Rule; steps::Integer = STEPS921, inj::Inj = NOINJ, init = nothing,
                gsub = nothing, rsub = nothing, trace::Bool = false)
    st0 = init === nothing ? init921(seed) : init
    life = st0.life; pred = st0.pred
    ru = AM.rand_u64_stream(seed, steps)
    rdu = rsub === nothing ? rand_div_stream(seed, steps) : rsub
    length(rdu) == steps || error("run921: rand_div_u64 length $(length(rdu)) != $steps")
    gf = gsub === nothing ? (s -> env921(env, s)) : gsub
    m0 = matter_sum(life)
    N_start = LabCore.nconstituents(life.w); born0 = life.w.born; died0 = life.w.died
    n = steps
    allow = fill(Int8(-1), n); aex = zeros(Int8, n); drawn = falses(n); dm = fill(NaN, n); udiv = fill(NaN, n)
    npre = zeros(Int, n); strk = zeros(Int, n); pbh = String[]; ldig = String[]
    lives = trace ? Any[life] : Any[]; preds = trace ? Any[pred] : Any[]; gs = Tuple{Int,Int}[]
    kc = 0.0; mc = 0.0; hv_tot = 0.0; nupd = 0; dead = false; death = -1; nexec = 0; ndet = 0; ndec = 0; nliv = 0
    streak = 0; fires = Ref(0); fired = Ref(false)
    for s in 0:steps-1
        # spec §2.1 / S48 §3.2: a dead or empty pre-step life runs the detection only (no decide, no _live_s92_1, the drive unread)
        if life.dead || AM._empty_body(life)
            life = life.dead ? deepcopy(life) : AM._detect(life); ndet += 1
            dead = true; death = s; break
        end
        g = gf(s)
        push!(gs, g)
        AM._drive_ok(g) || error("run921: drive $g outside {0..5}^2")
        # spec §2.1 step head: (1) old, (2) nonempty_streak updated from old, (3) allow_div decided once
        life.b.perm == PERM17 || error("GD-4: b.perm $(life.b.perm) != 1:$(length(PERM17)) at step $s")
        old = life.circuit.active
        streak = !(old[3] && old[4]) ? streak + 1 : 0
        ndec += 1; dec = decide_from_state(rule, life, s, streak, rdu; inj = inj)
        al = dec.allow
        inj.future_g && (al = xor(al, gf(s + 1) == (0, 0)))   # NC-D5 only: reads the next step's supply
        nc = nothing
        if inj.nc_d1_bypass
            nc = function (w, i)
                if !al && !fired[] && w.C[i] != 0 && w.B[i] >= w.p.THETA_DIV && any(m -> w.C[w.nb4[m, i]] == 0, 1:4)
                    fired[] = true; fires[] += 1; return true
                end
                return al
            end
        end
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        hx = H921(AM._make_draw(box, AD8, ast, ru[s+1]), al, nc, 0.0, 0.0, 0.0, inj.skip_mcost, inj.nonconserving)
        nliv += 1; nl = live921(hx, life, g)
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred   # drawn steps only (also on a dying step)
        nupd += r.drawn
        i = s + 1; nexec += 1
        allow[i] = Int8(al); aex[i] = Int8(patch_exec(nl)); drawn[i] = r.drawn; udiv[i] = dec.u; npre[i] = dec.N; strk[i] = streak
        kc = kc + hx.kc; mc = mc + hx.mcost; hv_tot = hv_tot + hx.harvest
        dm[i] = matter_sum(nl) - m0
        push!(pbh, bytes2hex(sha256(AM.pred_bytes(pred))))
        life = nl
        push!(ldig, life_digest921(life, pred))
        if trace; push!(lives, life); push!(preds, pred); end
        if AM._empty_body(life)   # the bed's step-end alive check: the detection follows at once, death = this step's index
            life = AM._detect(life); ndet += 1
            dead = true; death = s; break
        end
    end
    fd_live = nexec == 0 ? life_digest921(life, pred) : ldig[nexec]   # the state the bed ends on (before the detection)
    for x in (kc, mc, hv_tot); isfinite(x) || error("run921: non-finite meter"); end
    alive_steps = dead ? death : steps
    N_end = LabCore.nconstituents(life.w); born = life.w.born - born0; loss = life.w.died - died0
    born == loss + N_end - N_start ||
        error("run921: identity born_during_exp $born != cell_loss $loss + N_end $N_end - N_start $N_start")
    kcps = alive_steps > 0 ? kc_per_step_checked(kc, alive_steps) : NaN   # alive_steps == 0: invalid in run_checked
    k = 1:nexec
    fd = life_digest921(life, pred)
    io = IOBuffer()
    write(io, fd); write(io, allow[k]); write(io, aex[k]); write(io, drawn[k] .|> UInt8)
    for x in (alive_steps, born, loss, N_start, N_end, nupd); write(io, htol(Int64(x))); end
    for x in (kc, mc, hv_tot); write(io, htol(x)); end
    return (seed = seed, env = env, rule = rule, arm = rule.arm, nexec = nexec, dead = dead, alive_steps = alive_steps,
            censored = !dead && alive_steps == steps, cell_loss = loss, born_during_exp = born, N_start = N_start, N_end = N_end,
            ndetect = ndet, n_decide = ndec, n_live = nliv, life_dead = life.dead, life_death = life.death, life_t = life.t,
            final_live_digest = fd_live,
            born_abs = life.w.born, died_abs = life.w.died, divide_allowed_steps = count(==(Int8(1)), allow[k]),
            tabl_updates = nupd, harvest = hv_tot, mcost = mc, kc = kc, kc_paid_per_step = kcps, nc_d1_fires = fires[],
            allow = allow[k], aex = aex[k], drawn = drawn[k], udiv = udiv[k], npre = npre[k], streak = strk[k], dm = dm[k],
            pbh = pbh, ldig = ldig, lives = lives, preds = preds, gs = gs, rdu = rdu,
            final_digest = fd, run_digest = bytes2hex(sha256(take!(io))))
end

# threaded map in index order; a job's error is rethrown unwrapped, the first failing index first (deterministic)
function tmap921(f, xs)
    out = Vector{Any}(undef, length(xs))
    Threads.@threads for i in eachindex(xs)
        out[i] = try; (true, f(xs[i])); catch e; (false, e); end
    end
    for o in out; o[1] || throw(o[2]); end
    return [o[2] for o in out]
end
# run921 plus the KC-per-step guard (alive_steps <= 0 or a non-finite ratio throws): the run's validity in the run mode
function run_checked(seed, env, rule; kw...)
    r = run921(seed, env, rule; kw...)
    kc_per_step_checked(r.kc, r.alive_steps)
    return r
end

# ================================================================ gates (spec §3); each throws "GD-<n>: ..." on failure
const GD_STEPS = 300

# The unchanged S91b adapter :C0_B8 through the unchanged bed (per step: executed patch, TabL pred_bytes, life digest).
function s91b_ref(seed::Integer, env::Symbol, steps::Integer)
    ru = AM.rand_u64_stream(seed, steps)
    ins = [StampedInput(s, Dict{String,Any}("g1" => env921(env, s)[1], "g2" => env921(env, s)[2], "rand_u64" => ru[s+1])) for s in 0:steps-1]
    aex = Int8[]; pbh = String[]; ldig = String[]
    onstep(s, st, d) = (push!(aex, Int8(patch_exec(st.life))); push!(pbh, bytes2hex(sha256(AM.pred_bytes(st.pred))));
                        push!(ldig, AM.life_digest(st)))
    res = run_species!(AD8, "s92-1-ref-$env-$seed", init921(seed), ins; on_step = onstep)
    L = res.ledger
    died = L.termination == METABOLIC_OR_ORG_DEATH
    return (aex = aex, pbh = pbh, ldig = ldig, alive_steps = died ? L.death_step : steps, final = AM.life_digest(res.state),
            born = res.state.life.w.born, died = res.state.life.w.died)
end

function gate_gd1(; inj::Inj = NOINJ)
    jobs = [(sd, env) for sd in tseed.(929101:929102) for env in (:env_depl, :env_stat)]
    rs = tmap921(jobs) do (sd, env)
        (ref = s91b_ref(sd, env, GD_STEPS), ad = run921(sd, env, RULE_AD; steps = GD_STEPS, inj = inj), sd = sd, env = env)
    end
    nst = 0; born = Int[]
    for x in rs
        ref = x.ref; ad = x.ad; tag = "$(x.env) $(x.sd)"
        chk(length(ref.aex) >= ad.nexec, "GD-1: $tag executed steps $(ad.nexec) > S91b $(length(ref.aex))")
        for i in 1:ad.nexec
            chk(ad.aex[i] == ref.aex[i], "GD-1: $tag step $(i-1) a_exec $(ad.aex[i]) != S91b $(ref.aex[i])")
            chk(ad.pbh[i] == ref.pbh[i], "GD-1: $tag step $(i-1) TabL pred_bytes digest differs from S91b")
            chk(ad.ldig[i] == ref.ldig[i], "GD-1: $tag step $(i-1) life_digest differs from S91b")
            nst += 1
        end
        chk(ad.final_live_digest == ref.final, "GD-1: $tag final life_digest differs from S91b")
        ad.dead || chk(ad.final_digest == ref.final, "GD-1: $tag final life_digest (alive) differs from S91b")
        chk(ad.alive_steps == ref.alive_steps, "GD-1: $tag alive_steps $(ad.alive_steps) != S91b $(ref.alive_steps)")
        chk(ad.born_abs == ref.born && ad.died_abs == ref.died, "GD-1: $tag w.born/w.died $(ad.born_abs)/$(ad.died_abs) != S91b $(ref.born)/$(ref.died)")
        chk(ad.born_during_exp >= 1, "GD-1: $tag ALWAYS_DIVIDE born_during_exp $(ad.born_during_exp) < 1 (no division, vacuous)")
        push!(born, ad.born_during_exp)
    end
    return (runs = length(rs), steps = nst, born_during_exp = born)
end

function gate_gd2(; inj::Inj = NOINJ)
    jobs = [(sd, env, r) for sd in tseed.(929101:929102) for env in ENV_NAMES for r in SMOKE_REP]
    rs = tmap921(j -> run921(j[1], j[2], j[3]; steps = GD_STEPS, inj = inj), jobs)
    worst = 0.0; nst = 0
    for r in rs
        for i in 1:r.nexec
            e = abs(r.dm[i]); nst += 1
            chk(e <= 1e-9, "GD-2: $(r.env) $(r.seed) $(rule_name(r.rule)) step $(i-1) matter drift $(e) > 1e-9")
            worst = max(worst, e)
        end
        chk(r.born_during_exp == r.cell_loss + r.N_end - r.N_start, "GD-2: $(r.env) $(r.seed) $(rule_name(r.rule)) identity fails")
    end
    return (runs = length(rs), steps = nst, worst = worst)
end

function gate_gd3(; inj::Inj = NOINJ)
    jobs = [(sd, env) for sd in tseed.(929101:929104) for env in (:env_depl, :env_stat)]
    rs = tmap921(jobs) do (sd, env)
        (ad = run921(sd, env, RULE_AD; steps = GD_STEPS, inj = inj), nd = run921(sd, env, RULE_AND; steps = GD_STEPS, inj = inj))
    end
    bad = Int[]; bnd = Int[]
    for x in rs
        ad = x.ad; nd = x.nd; tag = "$(ad.env) $(ad.seed)"
        chk(ad.born_during_exp >= 1, "GD-3: $tag ALWAYS_DIVIDE born_during_exp $(ad.born_during_exp) < 1 (no division, vacuous)")
        chk(nd.born_during_exp == 0, "GD-3: $tag ALWAYS_NO_DIVIDE born_during_exp $(nd.born_during_exp) != 0 (nc_d1_fires $(nd.nc_d1_fires))")
        chk(nd.N_end <= nd.N_start, "GD-3: $tag ALWAYS_NO_DIVIDE N_end $(nd.N_end) > N_start $(nd.N_start)")
        push!(bad, ad.born_during_exp); push!(bnd, nd.N_start - nd.N_end)
    end
    return (runs = 2 * length(rs), always_divide_born = bad, no_divide_N_drop = bnd)
end

# GD-4 (5): an independent reference of allow_div from the traced pre-step states. old is not read from the circuit: for
# exp_step >= 1 the receptor slots are recomputed from the pool of the previous pre-step state (y = min(5, floor(pool / U + 1e-9)),
# FEATURES 1-4, 7, 8 as written in circuit.jl); exp_step 0 reads the BO_CUR carry-over. min / mean via foldl; u_div from a fresh stream.
function ref_old6(lives, s::Int)
    s == 0 && (a = lives[1].circuit.active; return (a[1], a[2], a[3], a[4], a[7], a[8]))
    y = [min(5.0, floor(q / 0.02 + 1e-9)) for q in lives[s].pool]
    return (y[1] >= 3, y[2] >= 3, y[1] == 0, y[2] == 0, y[1] > y[2], y[2] > y[1])
end
function ref_allow(r::Rule, s::Int, o::NTuple{6,Bool}, streak::Int, w, u::Float64)::Bool
    Bs = [w.B[i] for i in eachindex(w.C) if w.C[i] != 0]
    N = length(Bs); mn = foldl(min, Bs); mb = foldl(+, Bs) / N
    k = r.idx
    r.arm === :ALWAYS_DIVIDE && return true
    r.arm === :ALWAYS_NO_DIVIDE && return false
    r.arm === :FIXED_NCAP && return N < (28, 24, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10)[k]
    r.arm === :FIXED_PERIOD && return mod(s, (2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 30, 50)[k]) == 0
    r.arm === :FIXED_MIX && return u < (0.90, 0.80, 0.70, 0.60, 0.50, 0.40, 0.30, 0.20, 0.15, 0.10, 0.05, 0.02)[k]
    if r.arm === :ENV_ONLY
        conds = (o[1] | o[2], !(o[3] & o[4]), !o[3] & !o[4], o[1] & o[2], o[5] | o[6], streak >= 5, streak >= 10, streak >= 20)
        c = conds[(k + 1) ÷ 2]
        return k % 2 == 1 ? c : !c
    end
    th = (0.30, 0.40, 0.50, 0.55, 0.60, 0.65, 0.45, 0.55, 0.60, 0.65, 0.70, 0.75, 0.35, 0.45, 0.55, 0.65)[k]
    k <= 6 && return mn >= th
    k <= 12 && return mb >= th
    return (!o[3] || !o[4]) && mn >= th
end

function gate_gd4(; inj::Inj = NOINJ, det::Bool = true)
    # (1) b.perm (asserted at every step head inside run921) and the receptors of known inputs vs E2 / E3
    ms = methods(eval_env_only)
    chk(length(ms) == 1 && ms[1].sig == Tuple{typeof(eval_env_only),Int,NTuple{6,Bool},Int},
        "GD-4: eval_env_only has a signature other than (Int, NTuple{6,Bool}, Int)")
    b0 = init921(tseed(929101)).life.b
    chk(b0.perm == PERM17 && all(u -> b0.kind[u] == 'R' && b0.feat[u] == u, 1:8), "GD-4: receptor units 1..8 are not features 1..8")
    rng = LabCore.Mulberry(1)
    known = (([2.0, 0.0], true, false), ([0.0, 0.0], false, false), ([2.0, 2.0], true, true))   # (y, E2, E3)
    for (y, e2, e3) in known
        ys = Float64[y[1], y[2], 0, 0]
        a = [LabCore.feature(b0.perm, b0.feat[u])(ys, 1, rng) for u in 1:8]
        chk(a[3] == (y[1] == 0) && a[4] == (y[2] == 0), "GD-4: receptors old[3], old[4] $(a[3]), $(a[4]) for y = $y")
        o = (a[1], a[2], a[3], a[4], a[7], a[8])
        chk(eval_env_only(3, o, 0) == e2 && eval_env_only(4, o, 0) == !e2, "GD-4: E2 for y = $y is not $e2")
        chk(eval_env_only(5, o, 0) == e3 && eval_env_only(6, o, 0) == !e3, "GD-4: E3 for y = $y is not $e3")
    end
    # traced runs (every candidate of every arm, 929101..929102, 3 environments): the receptor slots of `old` vs the previous y
    allr = [r for a in ARMS921 for r in candidates(a)]
    jobs = [(sd, env, r) for sd in tseed.(929101:929102) for env in ENV_NAMES for r in allr]
    # (2) ENV_ONLY body independence on mid states (traced representative runs; pairs differ in w.B only / in w.C only)
    jb = [(sd, env) for sd in tseed.(929101:929102) for env in ENV_NAMES]
    pr = tmap921(jb) do (sd, env)
        t = run921(sd, env, SMOKE_REP[7]; steps = GD_STEPS, inj = inj, trace = true)
        np = 0
        for s in (50, 100, 150, 200, 250)
            s < t.nexec || continue
            l = t.lives[s+1]; body = [i for i in eachindex(l.w.C) if l.w.C[i] != 0]
            length(body) >= 2 || continue
            st = t.streak[s+1]
            mk(f) = (c = deepcopy(l); f(c.w); c)
            pa1 = mk(w -> (for i in body; w.B[i] = 0.35; end)); pa2 = mk(w -> (for i in body; w.B[i] = 0.75; end))
            setb(w) = (w.B[body[1]] = 0.35; for i in body[2:end]; w.B[i] = 0.75; end)
            pb1 = mk(setb); pb2 = mk(w -> (setb(w); w.C[body[1]] = 0x00))
            for (tag, p1, p2) in (("w.B", pa1, pa2), ("w.C", pb1, pb2))
                ch = 0
                for k in 1:16
                    d1 = decide_from_state(Rule(:ENV_ONLY, k), p1, s, st, t.rdu; inj = inj)
                    d2 = decide_from_state(Rule(:ENV_ONLY, k), p2, s, st, t.rdu; inj = inj)
                    chk(d1.o6 == d2.o6, "GD-4: body-independence pair ($tag) changed old_env6")
                    chk(d1.allow == d2.allow, "GD-4: body-independence: ENV_ONLY[$k] output changed under a $tag change ($env $sd step $s)")
                    o1 = decide_from_state(Rule(:ORACLE_BODY, k), p1, s, st, t.rdu).allow
                    o2 = decide_from_state(Rule(:ORACLE_BODY, k), p2, s, st, t.rdu).allow
                    ch += o1 != o2
                end
                chk(ch >= 1, "GD-4: body-independence pair ($tag, $env $sd step $s) changed no ORACLE_BODY candidate (vacuous)")
                np += 1
            end
        end
        np
    end
    npairs = sum(pr)
    chk(npairs >= 2, "GD-4: body-independence tested on $npairs pairs (need >= 2)")
    # (3) non-leak A: the drive at exp_step >= 50 replaced by (0, 0); steps 0..49 (allow_div, life_digest) and the allow_div at
    # the head of step 50 (before its supply) bit-identical in every arm; exp_step 50 must be a living step
    T = 50; NS = 100
    jA = [(sd, env, r) for sd in tseed.(929101:929104) for env in ENV_NAMES for r in SMOKE_REP]
    nA = tmap921(jA) do (sd, env, r)
        a = run921(sd, env, r; steps = NS, inj = inj)
        alt(s) = s >= T ? (0, 0) : env921(env, s)
        b = run921(sd, env, r; steps = NS, inj = inj, gsub = alt)
        chk(a.nexec >= T + 1 && b.nexec >= T + 1, "GD-4: non-leak A $env $sd $(rule_name(r)): exp_step $T is not a living step")
        for i in 1:T
            chk(a.allow[i] == b.allow[i] && a.ldig[i] == b.ldig[i],
                "GD-4: non-leak A $env $sd $(rule_name(r)) step $(i-1) (allow_div / life_digest) depends on the drive at s >= $T")
        end
        chk(a.allow[T+1] == b.allow[T+1], "GD-4: non-leak A $env $sd $(rule_name(r)) allow_div at the head of step $T depends on g[$T]")
        (env921(env, T) != (0, 0), a.final_digest != b.final_digest)
    end
    chk(count(x -> x[1], nA) >= 1 && count(x -> x[2], nA) >= 1, "GD-4: non-leak A replacement changed no run (vacuous)")
    # (4) non-leak B: rand_div_u64[51:end] (1-based, exp_step >= 50) replaced by its bitwise complement; steps 0..49 identical
    jB = [(sd, env, r) for sd in tseed.(929101:929104) for env in ENV_NAMES for r in SMOKE_REP]
    nB = tmap921(jB) do (sd, env, r)
        a = run921(sd, env, r; steps = NS, inj = inj)
        rs = copy(a.rdu); rs[T+1:end] .= .~rs[T+1:end]
        b = run921(sd, env, r; steps = NS, inj = inj, rsub = rs)
        chk(a.nexec >= T + 1 && b.nexec >= T + 1, "GD-4: non-leak B $env $sd $(rule_name(r)): exp_step $T is not a living step")
        for i in 1:T
            chk(a.allow[i] == b.allow[i] && a.ldig[i] == b.ldig[i],
                "GD-4: non-leak B $env $sd $(rule_name(r)) step $(i-1) (allow_div / life_digest) depends on rand_div_u64[>= $(T+1)]")
        end
        (r.arm === :FIXED_MIX && a.udiv[T+1] != b.udiv[T+1], r.arm === :FIXED_MIX && a.allow != b.allow)
    end
    chk(count(x -> x[1], nB) >= 1, "GD-4: non-leak B: FIXED_MIX u_div at exp_step $T changed in no run (vacuous)")
    # (5) independent recomputation of allow_div at every step, every candidate of every arm
    nr = tmap921(jobs) do (sd, env, r)
        t = run921(sd, env, r; steps = GD_STEPS, inj = inj, trace = true)
        rdu = rand_div_stream(sd, GD_STEPS); stk = 0; nt = 0
        for i in 1:t.nexec
            s = i - 1
            o = ref_old6(t.lives, s)
            if s >= 1
                a = t.lives[i].circuit.active
                chk(o == (a[1], a[2], a[3], a[4], a[7], a[8]), "GD-4: $env $sd step $s receptor slots of old != the previous y")
            end
            stk = (!o[3] || !o[4]) ? stk + 1 : 0
            v = ref_allow(r, s, o, stk, t.lives[i].w, Float64(rdu[i] >> 11) * 2.0^-53)
            chk(t.allow[i] == Int8(v), "GD-4: $env $sd $(rule_name(r)) step $s allow_div $(t.allow[i]) != independent $(Int8(v))")
            nt += v
        end
        (r.arm, t.nexec, nt)
    end
    for a in MULTI_ARMS
        xs = [x for x in nr if x[1] === a]
        chk(sum(x[3] for x in xs) >= 1 && sum(x[2] - x[3] for x in xs) >= 1, "GD-4: recomputation of $a saw only one allow_div value")
    end
    out = (signature = "eval_env_only(Int, NTuple{6,Bool}, Int)", known_inputs = 3, body_pairs = npairs,
           nonleak_A_runs = length(jA), nonleak_A_envs = ENV_NAMES, nonleak_A_g50_changed = count(x -> x[1], nA),
           nonleak_A_final_changed = count(x -> x[2], nA), nonleak_B_runs = length(jB), nonleak_B_udiv50_changed = count(x -> x[1], nB),
           nonleak_B_mix_allow_changed = count(x -> x[2], nB), recompute_runs = length(jobs),
           recompute_steps = sum(x[2] for x in nr), recompute_allow_true = sum(x[3] for x in nr))
    det || return merge(out, (determinism = "not run here (smoke runs it)",))
    # (6) single thread vs threads
    Threads.nthreads() >= 2 || error("GD-4: the determinism check needs julia -t >= 2 (nthreads = $(Threads.nthreads()))")
    jc = [(sd, env, r) for sd in tseed.(929101:929104) for env in ENV_NAMES for r in SMOKE_REP]
    dt = tmap921(j -> run921(j...; steps = GD_STEPS, inj = inj).run_digest, jc)
    ds = [run921(j...; steps = GD_STEPS, inj = inj).run_digest for j in reverse(jc)]
    chk(dt == reverse(ds), "GD-4: threaded vs single-thread reverse-order run digests differ")
    return merge(out, (det_runs = length(jc), nthreads = Threads.nthreads()))
end

# smoke-only (I-R P2, spec §2.1): the death path on 3 fixtures, every SMOKE_REP arm, serial (the call counters are global):
# (a) a life dead at exp_step 0, (b) an empty body at exp_step 0, (c) env_depl_hard 929101 for 200 steps (every arm dies).
# decide / _live_s92_1 are called once per living step and never on the detection step; the detection sets dead = true,
# death = t; alive_steps, the identity born_during_exp == cell_loss + N_end - N_start, and (c) ALWAYS_DIVIDE vs the S91b bed.
function check_death_path()
    st = init921(tseed(929101)); t0 = st.life.t
    deadl = AM._detect(st.life)
    emptyl = deepcopy(st.life); emptyl.w.C .= 0
    (deadl.dead && deadl.death == t0 && !emptyl.dead && AM._empty_body(emptyl)) || error("DEATH: fixtures (a) / (b) malformed")
    function one_run(tag, seed, env, r, init, steps)
        d0 = NDECIDE921[]; l0 = NLIVE921[]
        x = run921(seed, env, r; steps = steps, init = init)
        dd = NDECIDE921[] - d0; dl = NLIVE921[] - l0
        n = "DEATH: $tag $(rule_name(r))"
        chk(dd == x.n_decide == x.nexec && dl == x.n_live == x.nexec, "$n decide $dd / _live $dl calls != living steps $(x.nexec)")
        chk(x.dead && x.ndetect == 1 && x.life_dead && x.life_death == x.life_t, "$n detection: dead $(x.dead) ndetect $(x.ndetect) life.dead $(x.life_dead) death $(x.life_death) t $(x.life_t)")
        chk(x.life_t == t0 + x.nexec, "$n t $(x.life_t) != t0 + living steps")
        chk(x.born_during_exp == x.cell_loss + x.N_end - x.N_start, "$n identity fails")
        chk(x.N_end == 0 || tag == "(a) dead", "$n N_end $(x.N_end) != 0")
        chk(x.alive_steps == max(x.nexec - 1, 0), "$n alive_steps $(x.alive_steps) != living steps - 1")
        return x
    end
    throws(f) = try; f(); false; catch e; e isa ErrorException; end
    na = 0; nb = 0; alive_c = Int[]
    for r in SMOKE_REP
        a = one_run("(a) dead", tseed(929101), :env_depl, r, (life = deadl, pred = st.pred), 200)
        chk(a.nexec == 0 && a.alive_steps == 0 && a.life_death == deadl.death && a.born_during_exp == 0 && a.cell_loss == 0 &&
            a.N_end == a.N_start > 0, "DEATH: (a) $(rule_name(r)) the dead life changed")
        chk(throws(() -> run_checked(tseed(929101), :env_depl, r; steps = 200, init = (life = deadl, pred = st.pred))),
            "DEATH: (a) $(rule_name(r)) run_checked did not make alive_steps == 0 invalid")
        na += 1
        b = one_run("(b) empty", tseed(929101), :env_depl, r, (life = emptyl, pred = st.pred), 200)
        chk(b.nexec == 0 && b.alive_steps == 0 && b.N_start == 0 && b.born_during_exp == 0, "DEATH: (b) $(rule_name(r)) not detected at step 0")
        nb += 1
        c = one_run("(c) env_depl_hard 929101", tseed(929101), :env_depl_hard, r, nothing, 200)
        chk(c.nexec < 200 && c.alive_steps == c.nexec - 1, "DEATH: (c) $(rule_name(r)) did not die within 200 steps")
        push!(alive_c, c.alive_steps)
        if r == RULE_AD
            ref = s91b_ref(tseed(929101), :env_depl_hard, 200)
            chk(c.alive_steps == ref.alive_steps && length(ref.ldig) == c.nexec && c.ldig == ref.ldig && c.aex == ref.aex &&
                c.pbh == ref.pbh && c.final_live_digest == ref.final && c.born_abs == ref.born && c.died_abs == ref.died,
                "DEATH: (c) ALWAYS_DIVIDE dying run differs from the S91b bed (alive_steps $(c.alive_steps) vs $(ref.alive_steps))")
        end
    end
    return (dead_runs = na, empty_runs = nb, dying_runs = length(alive_c), dying_alive_steps = alive_c,
            decide_and_live_calls_on_detection = 0, always_divide_vs_s91b_bed = "identical (env_depl_hard 929101, 200 steps)")
end

function smoke_gates(; inj::Inj = NOINJ)
    return (gd1 = gate_gd1(; inj = inj), gd2 = gate_gd2(; inj = inj), gd3 = gate_gd3(; inj = inj), gd4 = gate_gd4(; inj = inj))
end

# ================================================================ negative controls record (written by neg_controls.jl)
const NC_IDS = ("NC-D1", "NC-D2", "NC-D3", "NC-D4", "NC-D5")
const NC_PATH = joinpath(OUT921, "neg_controls.out")
const SCRIPTS921 = ("experiments/s92_1_divide_headroom/s92_1_run.jl", "experiments/s92_1_divide_headroom/neg_controls.jl")
nc_log_check() = (isfile(NC_PATH) || error("run: $(NC_PATH) missing (run neg_controls.jl first)"); nc_log_check(readlines(NC_PATH)))
# the lines starting with "script_sha256 " are exactly the 2 current lines of SCRIPTS921, in order (an extra or a wrong one is
# rejected, I-R P3); the NC ids are NC_IDS in order, each FAILED_AS_EXPECTED.
function nc_log_check(ls::Vector{String})
    sh = [l for l in ls if startswith(l, "script_sha256 ")]
    want = ["script_sha256 $(filesha(p))  $p" for p in SCRIPTS921]
    sh == want || error("run: neg_controls.out script_sha256 lines $(sh) != the $(length(want)) current lines $(want)")
    ids = [split(l)[1] for l in ls if startswith(l, "NC-D")]
    Tuple(ids) == NC_IDS || error("run: neg_controls.out NC ids $(ids) != $(NC_IDS)")
    all(l -> !startswith(l, "NC-D") || split(l)[2] == "FAILED_AS_EXPECTED", ls) || error("run: a negative control did not fail as expected")
    return true
end

# E0's required checks of run (spec §4.3, I-R P1): frozen92_1, the NC record (nc_check(), read inside the try so that a missing or
# unreadable file is recorded too; default nc_log_check() reads NC_PATH), all smoke gates and the KC guard, in this order. On the first failure the reason, "E0: MISS" and "stage1_gate: INVALID" are said and
# (ok = false, ...) is returned; the caller writes the record and stops with an error.
function run_prechecks(say; nc_check::Function = () -> nc_log_check(), gates = smoke_gates)
    step = "frozen92_1"
    try
        frozen92_1()
        step = "nc_log_check"
        nc_check()
        say("frozen92_1: OK; neg_controls.out: 5 ids + 2 script SHA-256 lines OK")
        step = "smoke gates"; sg = gates(); say("smoke gates: GD-1..GD-4 PASS $(sg)")
        step = "KC-guard"; kg = check_kc_per_step_guards(); say("KC-guard PASS $(kg)")
    catch e
        msg = first(replace(sprint(showerror, e), '\n' => ' '), 300)
        say("E0 required check failed ($step): $msg")
        say("E0: MISS (required check $step failed); stage1_gate: INVALID")
        return (ok = false, step = step, msg = msg)
    end
    return (ok = true, step = "", msg = "")
end
# write the record so far (with the failure lines of run_prechecks) to outpath, then stop with an error (non-zero exit)
function stop_invalid(io::IOBuffer, outpath::AbstractString, pc)
    write(outpath, take!(io))
    error("run: E0 required check failed ($(pc.step)): $(pc.msg); E0: MISS and stage1_gate: INVALID recorded in $outpath")
end

# smoke-only (I-R P1 / P3): run_prechecks + stop_invalid on in-memory NC logs, to a temporary file (never out/s92_1.out); the smoke
# gates are not run (a stub stands for them).
function check_precheck_record()
    good = ["# synthetic NC log (smoke test only)"; ["script_sha256 $(filesha(p))  $p" for p in SCRIPTS921];
            ["$id FAILED_AS_EXPECTED GD-x :: synthetic" for id in NC_IDS]]
    nc_log_check(good) || error("PRECHECK: the synthetic valid NC log was rejected")
    throws(f) = try; f(); false; catch e; e isa ErrorException; end
    nogates() = error("PRECHECK: the smoke gates were reached")
    function rec(lines; gates = nogates)
        io = IOBuffer(); say(x...) = println(io, string(x...))
        nc_check = lines isa Function ? lines :
                   lines === nothing ? () -> error("run: $(NC_PATH) missing (run neg_controls.jl first)") : () -> nc_log_check(lines)
        pc = run_prechecks(say; nc_check = nc_check, gates = gates)
        pc.ok && error("PRECHECK: run_prechecks passed a bad case")
        tmp = tempname(); startswith(abspath(tmp), OUT921) && error("PRECHECK: the temporary path is inside out/")
        stopped = throws(() -> stop_invalid(io, tmp, pc)); txt = read(tmp, String); rm(tmp)
        stopped || error("PRECHECK: stop_invalid did not stop")
        for want in ("E0 required check failed ($(pc.step))", "E0: MISS", "stage1_gate: INVALID")
            occursin(want, txt) || error("PRECHECK: the record lacks \"$want\": $txt")
        end
        return (pc.step, txt)
    end
    noD5 = [l for l in good if !startswith(l, "NC-D5")]
    s1, t1 = rec(noD5); (s1 == "nc_log_check" && occursin("NC ids", t1)) || error("PRECHECK: missing NC-D5 not recorded as the reason")
    s2, _ = rec(nothing); s2 == "nc_log_check" || error("PRECHECK: a missing neg_controls.out not recorded")
    # I-R Round 2 P1: an I/O error while reading the NC log (e.g. no read permission) is recorded too
    s4, t4 = rec(() -> nc_log_check(throw(SystemError("opening file $(NC_PATH)", 13))))
    (s4 == "nc_log_check" && occursin("opening file", t4)) || error("PRECHECK: an NC read I/O error not recorded")
    s3, t3 = rec(good; gates = () -> error("GD-2: synthetic gate failure"))
    (s3 == "smoke gates" && occursin("GD-2: synthetic", t3)) || error("PRECHECK: a gate failure not recorded")
    # P3: the script_sha256 lines must be exactly the 2 current ones
    i1 = findfirst(l -> startswith(l, "script_sha256 "), good)
    wrong = "script_sha256 $(repeat('0', 64))  $(SCRIPTS921[1])"
    bad = Dict("extra wrong line" => [good[1:i1]; wrong; good[i1+1:end]],
               "extra duplicate line" => [good[1:i1]; good[i1]; good[i1+1:end]],
               "wrong SHA replacing" => [good[1:i1-1]; wrong; good[i1+1:end]],
               "swapped order" => [good[1:i1-1]; good[i1+1]; good[i1]; good[i1+2:end]],
               "one line missing" => [good[1:i1-1]; good[i1+1:end]])
    for (tag, ls) in bad
        throws(() -> nc_log_check(ls)) || error("PRECHECK: nc_log_check accepted the $tag")
    end
    rec(bad["extra wrong line"])[1] == "nc_log_check" || error("PRECHECK: the extra wrong SHA line not recorded")
    return (missing_nc_d5 = "E0: MISS + stage1_gate: INVALID recorded, stopped", missing_file = "recorded", read_io_error = "recorded",
            gate_failure = "recorded", sha_rejected = sort(collect(keys(bad))))
end

# ================================================================ metrics helpers
function lsum(v)
    s = 0.0
    for x in v
        xf = Float64(x); isfinite(xf) || error("non-finite metric term $x")
        s = s + xf
    end
    isfinite(s) || error("non-finite metric sum")
    return s
end
lmean(v) = lsum(v) / length(v)
# per-run KC per alive step (denominator = that run's alive_steps) and the pooled ratio over runs (denominator = Σ alive_steps);
# a zero or negative denominator or a non-finite ratio throws.
function kc_per_step_checked(kc_total, alive_steps)
    alive_steps <= 0 && error("kc_per_step: alive_steps = $(alive_steps) <= 0 (kc_paid_total $(kc_total))")
    v = Float64(kc_total) / Float64(alive_steps)
    isfinite(v) || error("kc_per_step: non-finite $(v) (kc_paid_total $(kc_total), alive_steps $(alive_steps))")
    return v
end
function pooled_kc_per_step_checked(rs)
    den = lsum([r.alive_steps for r in rs])
    den <= 0.0 && error("pooled_kc_per_step: sum alive_steps = $(den) <= 0")
    v = lsum([r.kc for r in rs]) / den
    isfinite(v) || error("pooled_kc_per_step: non-finite $(v) (sum alive_steps $(den))")
    return v
end
# smoke-only check on synthetic records (no run): alive_steps == 0 (death on the first step) must throw in both helpers,
# and a positive record must give the plain ratio.
function check_kc_per_step_guards()
    throws(f) = try; f(); false; catch e; e isa ErrorException; end
    z = (kc = 0.0, alive_steps = 0); p = (kc = 0.5, alive_steps = 4)
    a1 = throws(() -> kc_per_step_checked(z.kc, z.alive_steps)); a1 || error("KC-guard: kc_per_step_checked did not throw on alive_steps == 0")
    a2 = throws(() -> kc_per_step_checked(0.02, 0)); a2 || error("KC-guard: kc_per_step_checked did not throw on kc > 0, alive_steps == 0")
    a3 = throws(() -> pooled_kc_per_step_checked([z])); a3 || error("KC-guard: pooled_kc_per_step_checked did not throw on [alive_steps == 0]")
    a4 = throws(() -> pooled_kc_per_step_checked([z, z])); a4 || error("KC-guard: pooled_kc_per_step_checked did not throw on sum alive_steps == 0")
    a5 = throws(() -> kc_per_step_checked(NaN, 4)); a5 || error("KC-guard: kc_per_step_checked did not throw on a non-finite kc")
    kc_per_step_checked(p.kc, p.alive_steps) == 0.125 || error("KC-guard: kc_per_step_checked(0.5, 4) != 0.125")
    pooled_kc_per_step_checked([z, p]) == 0.125 || error("KC-guard: pooled_kc_per_step_checked([z, p]) != 0.125")
    return (zero_run_throws = a1, zero_run_kc_throws = a2, pooled_zero_throws = a3, pooled_allzero_throws = a4, nonfinite_throws = a5,
            positive = 0.125, pooled_with_zero_run = 0.125)
end
function dstats(d::Vector{Float64})
    n = length(d); m = lmean(d)
    sd = n > 1 ? sqrt(lsum([(x - m)^2 for x in d]) / (n - 1)) : NaN
    srt = sort(d); med = isodd(n) ? srt[(n + 1) ÷ 2] : (srt[n ÷ 2] + srt[n ÷ 2 + 1]) / 2
    return (mean = m, median = med, sd = sd, se = sd / sqrt(n), min = srt[1], max = srt[end], npos = count(>(0.0), d), n = n)
end
g6(x) = @sprintf("%.6g", x)
# pos(Δ>0) on the difference lines only (I-R P7)
fmtd(s; pos::Bool = true) = "mean=$(g6(s.mean)) median=$(g6(s.median)) sd=$(g6(s.sd)) se=$(g6(s.se)) min=$(g6(s.min)) max=$(g6(s.max))" *
                            (pos ? " pos(Δ>0)=$(s.npos)/$(s.n)" : " n=$(s.n)")
uvar(d) = (m = lmean(d); lsum([(x - m)^2 for x in d]) / (length(d) - 1))   # unbiased variance, left folds
# simultaneous CI (spec §4.1): equal-weight mean over the given per-env difference vectors; SE == 0 -> the point interval
function eqci(ds::Vector{Vector{Float64}})
    K = length(ds)
    Δ = lsum([lmean(d) for d in ds]) / K
    se = sqrt(lsum([uvar(d) / length(d) for d in ds])) / K
    isfinite(Δ) && isfinite(se) || error("eqci: non-finite Δ $Δ / SE $se")
    lo, hi = se == 0.0 ? (Δ, Δ) : (Δ - T_CRIT * se, Δ + T_CRIT * se)
    return (Δ = Δ, se = se, lo = lo, hi = hi)
end

# ================================================================ selection (spec §2.3)
function select_rule(arm::Symbol, M::Dict, sel_envs)
    m(r, env) = M[(r, env)]
    stat_ad = m(RULE_AD, :env_stat)
    cs = candidates(arm)
    score = [0.5 * (m(r, :env_depl) + m(r, :env_depl_hard)) for r in cs]
    ok = [m(r, :env_stat) >= stat_ad for r in cs]
    F = findall(ok); S = isempty(F) ? collect(eachindex(cs)) : F
    best = maximum(score[S])
    k = S[findfirst(i -> score[i] == best, S)]
    return (arm = arm, idx = k, rule = cs[k], name = rule_name(cs[k]), n_stat_ok = length(F), stat_ok_empty = isempty(F),
            tie_count = count(i -> score[i] == best, S), score = best,
            means = (env_depl = m(cs[k], :env_depl), env_depl_hard = m(cs[k], :env_depl_hard), env_stat = m(cs[k], :env_stat)),
            scores = score, stat_ok = ok)
end

# envs / steps / outpath / gates are parameters only for a dry run of this code path on the test seeds (to a file outside out/);
# the production call is main_run() (SEL_ENVS, EVAL_ENVS, STEPS921, out/s92_1.out, frozen92_1 + nc_log_check + all smoke gates).
function main_run(sel_envs = SEL_ENVS, eval_envs = EVAL_ENVS; steps::Integer = STEPS921,
                  outpath::AbstractString = joinpath(OUT921, "s92_1.out"), gates::Bool = true)
    prod = sel_envs === SEL_ENVS || eval_envs === EVAL_ENVS
    if prod
        (sel_envs === SEL_ENVS && eval_envs === EVAL_ENVS && steps == STEPS921 && gates && outpath == joinpath(OUT921, "s92_1.out")) ||
            error("run: production parameters changed")
    else
        all(sd -> sd in TEST_SEEDS921, (sd for envs in (sel_envs, eval_envs) for (_, ss) in envs for sd in ss)) ||
            error("run: a dry run uses the test seeds only")
        startswith(abspath(outpath), OUT921) && error("run: a dry run writes outside out/")
        gates && error("run: a dry run does not run the gates")
    end
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); println(io, s))
    t0 = time()
    e0 = true
    if gates
        say("S92-1 run (spec r2). phenomenal_claim = :not_certified")
        pc = run_prechecks(say)
        pc.ok || stop_invalid(io, outpath, pc)
    else
        say("S92-1 DRY RUN of the run code path (test seeds, $steps steps, no gates); not a result")
        e0 = false
    end
    one(j) = try; (valid = true, r = run_checked(j[1], j[2], j[3]; steps = steps), msg = ""); catch e; (valid = false, r = nothing, msg = first(sprint(showerror, e), 300)); end
    # ---- selection stage
    selr = [RULE_AD; [r for a in MULTI_ARMS for r in candidates(a)]]
    sj = [(sd, env, r) for (env, seeds) in sel_envs for sd in seeds for r in selr]
    (!prod || length(sj) == 24 * 69) || error("run: $(length(sj)) selection jobs")
    sres = tmap921(one, sj)
    srer = reverse(tmap921(one, reverse(sj)))   # threaded reverse-order rerun (I-R P6; the evaluation rerun stays single-thread)
    snv = count(x -> x.valid, sres)
    sdet = count(i -> sres[i].valid && srer[i].valid && sres[i].r.run_digest == srer[i].r.run_digest, eachindex(sj))
    say("\n# selection stage (seeds $(join(["$env $(first(s))..$(last(s))" for (env, s) in sel_envs], ", ")); $(length(selr)) rules)")
    say("selection runs: valid $(snv)/$(length(sj)), determinism (threaded vs threaded reverse-order rerun) $(sdet)/$(length(sj))")
    for (i, x) in enumerate(sres); x.valid || say("  invalid: $(sj[i][1]) $(sj[i][2]) $(rule_name(sj[i][3])) :: $(x.msg)"); end
    if snv < length(sj) || sdet < length(sj)
        say("E0: MISS (selection stage invalid or non-deterministic); stage1_gate: INVALID")
        write(outpath, take!(io)); return
    end
    meanmap(res) = Dict((r, env) => lmean([res[findfirst(i -> sj[i] == (sd, env, r), eachindex(sj))].r.alive_steps for sd in seeds])
                        for r in selr for (env, seeds) in sel_envs)
    M1 = meanmap(sres); M2 = meanmap(srer)
    sel = Dict(a => select_rule(a, M1, sel_envs) for a in MULTI_ARMS)
    sel2 = Dict(a => select_rule(a, M2, sel_envs) for a in MULTI_ARMS)
    reselect = all(a -> sel[a].idx == sel2[a].idx, MULTI_ARMS)
    say("ALWAYS_DIVIDE selection means: " * join(["$env=$(g6(M1[(RULE_AD, env)]))" for (env, _) in sel_envs], " "))
    for a in MULTI_ARMS
        x = sel[a]
        say("selected $(rpad(a, 12)) idx=$(x.idx) rule=\"$(x.name)\" stat_ok=$(x.n_stat_ok)/$(NCAND[a]) stat_ok_empty=$(x.stat_ok_empty) " *
            "tie_count=$(x.tie_count) score_main=$(g6(x.score)) mean_alive env_depl=$(g6(x.means.env_depl)) " *
            "env_depl_hard=$(g6(x.means.env_depl_hard)) env_stat=$(g6(x.means.env_stat))")
        say("    per candidate score_main: $(g6.(x.scores)) stat_ok: $(Int.(x.stat_ok))")
    end
    say("reselection (reverse-order rerun) identical: $(reselect)")
    reselect || (e0 = false)
    # ---- evaluation (7 arms, once)
    arms7 = [RULE_AD, RULE_AND, sel[:FIXED_NCAP].rule, sel[:FIXED_PERIOD].rule, sel[:FIXED_MIX].rule, sel[:ENV_ONLY].rule, sel[:ORACLE_BODY].rule]
    jobs = [(sd, env, r) for (env, seeds) in eval_envs for sd in seeds for r in arms7]
    NJ = length(jobs)
    (!prod || NJ == 336) || error("run: $(NJ) evaluation jobs")
    res = tmap921(one, jobs)
    rer = reverse([one(j) for j in reverse(jobs)])
    nvalid = count(x -> x.valid, res)
    ndet = count(i -> res[i].valid && rer[i].valid && res[i].r.run_digest == rer[i].r.run_digest, eachindex(jobs))
    nid = count(x -> x.valid && x.r.born_during_exp == x.r.cell_loss + x.r.N_end - x.r.N_start, res)
    say("\n# evaluation (seeds $(join(["$env $(first(s))..$(last(s))" for (env, s) in eval_envs], ", ")))")
    say("E0 runs: valid $(nvalid)/$(NJ), determinism (threaded vs single-thread reverse-order rerun) $(ndet)/$(NJ), identity born == loss + N_end - N_start $(nid)/$(NJ)")
    for (i, x) in enumerate(res); x.valid || say("  invalid: $(jobs[i][1]) $(jobs[i][2]) $(rule_name(jobs[i][3])) :: $(x.msg)"); end
    if nvalid < NJ || ndet < NJ || nid < NJ
        say("E0: MISS (invalid or non-deterministic evaluation runs); metrics not computed; stage1_gate: INVALID")
        write(outpath, take!(io)); return
    end
    R = Dict((x.r.env, x.r.seed, x.r.arm) => x.r for x in res)
    say("\n# per-environment metrics (left-associative Float64 sums over ascending seeds)")
    for (env, seeds) in eval_envs
        say("\n## $env (seeds $(first(seeds))..$(last(seeds)))")
        for r0 in arms7
            a = r0.arm
            rs = [R[(env, sd, a)] for sd in seeds]
            s = dstats(Float64[r.alive_steps for r in rs])
            say("$(rpad(a, 16)) [$(rule_name(r0))] alive: $(fmtd(s; pos = false)) dead=$(count(r -> r.dead, rs)) censored=$(count(r -> r.censored, rs)) " *
                "cell_loss_mean=$(g6(lmean([r.cell_loss for r in rs]))) born_during_exp_mean=$(g6(lmean([r.born_during_exp for r in rs]))) " *
                "divide_allowed_steps_total=$(sum(r.divide_allowed_steps for r in rs)) N_start_mean=$(g6(lmean([r.N_start for r in rs]))) " *
                "N_end_mean=$(g6(lmean([r.N_end for r in rs]))) harvest_total=$(g6(lsum([r.harvest for r in rs]))) " *
                "mean_run_kc_per_step=$(g6(lmean([r.kc_paid_per_step for r in rs]))) pooled_kc_per_step=$(g6(pooled_kc_per_step_checked(rs)))")
            say("    per seed alive: $([r.alive_steps for r in rs]) cell_loss: $([r.cell_loss for r in rs]) born: $([r.born_during_exp for r in rs])")
        end
    end
    say("\n# censored_count per environment (alive_steps == $steps && !dead)")
    for (env, seeds) in eval_envs
        say("  $env: " * join(["$a=$(count(sd -> R[(env, sd, a)].censored, seeds))" for a in ARMS921], " "))
    end
    seedsof(env) = eval_envs[findfirst(x -> x[1] === env, eval_envs)][2]
    dvec(env, a, b) = Float64[R[(env, sd, a)].alive_steps - R[(env, sd, b)].alive_steps for sd in seedsof(env)]
    say("\n# G-a: ORACLE_BODY vs each control, equal-weight mean of env_depl and env_depl_hard; simultaneous 95% CI (t_crit = $(T_CRIT))")
    Ga = Dict{Symbol,Any}()
    for c in CONTROLS
        dd = dvec(:env_depl, :ORACLE_BODY, c); dh = dvec(:env_depl_hard, :ORACLE_BODY, c)
        x = eqci([dd, dh]); Ga[c] = x
        say("  vs $(rpad(c, 16)) Δ=$(g6(x.Δ)) SE=$(g6(x.se)) LO=$(g6(x.lo)) HI=$(g6(x.hi)) LO<=10:$(x.lo <= DELTA) HI<=10:$(x.hi <= DELTA) HI<=0:$(x.hi <= 0.0)" *
            " | env_depl $(fmtd(dstats(dd))) | env_depl_hard $(fmtd(dstats(dh)))")
    end
    say("\n# G-b (descriptive): equal-weight mean of the 3 environments (env_stat included), same t_crit")
    for c in CONTROLS
        x = eqci([dvec(e, :ORACLE_BODY, c) for e in ENV_NAMES])
        say("  vs $(rpad(c, 16)) Δ3=$(g6(x.Δ)) SE=$(g6(x.se)) LO=$(g6(x.lo)) HI=$(g6(x.hi)) LO<=10:$(x.lo <= DELTA) HI<=10:$(x.hi <= DELTA) HI<=0:$(x.hi <= 0.0)")
    end
    say("\n# env_stat non-degradation")
    sm = Dict(c => lmean(dvec(:env_stat, :ORACLE_BODY, c)) for c in CONTROLS)
    for c in CONTROLS; say("  mean Δlife(ORACLE_BODY vs $c) on env_stat = $(g6(sm[c])) (>= 0: $(sm[c] >= 0.0))"); end
    cen(a) = count(sd -> R[(:env_stat, sd, a)].censored, seedsof(:env_stat))
    nd1 = all(c -> sm[c] >= 0.0, CONTROLS); nd2 = cen(:ORACLE_BODY) >= cen(:ALWAYS_DIVIDE)
    say("  (i) all 6 mean Δ >= 0: $nd1; (ii) censored ORACLE_BODY $(cen(:ORACLE_BODY)) >= ALWAYS_DIVIDE $(cen(:ALWAYS_DIVIDE)): $nd2")
    nondeg = nd1 && nd2
    say("\n# predictions (frozen r2)")
    say("E0: $(e0 ? "HIT" : gates ? "MISS" : "N/A (dry run, gates not run)") (GD-1..GD-4 PASS, NC-D1..NC-D5 recorded as failing, selection valid & reselection $(reselect), " *
        "$(nvalid)/$(NJ) valid, finite, $(ndet)/$(NJ) deterministic, identity $(nid)/$(NJ), censored_count reported)")
    e1 = lmean(dvec(:env_depl, :ALWAYS_NO_DIVIDE, :ALWAYS_DIVIDE))
    say("E1: $(e1 > 0.0 ? "HIT" : "MISS") (env_depl mean Δlife(ALWAYS_NO_DIVIDE vs ALWAYS_DIVIDE) = $(g6(e1)); predicted > 0)")
    e2 = Ga[:ALWAYS_DIVIDE].Δ
    say("E2: $(e2 > 0.0 ? "HIT" : "MISS") (G-a mean Δlife(ORACLE_BODY vs ALWAYS_DIVIDE) = $(g6(e2)); predicted > 0)")
    lo10 = [c for c in CONTROLS if Ga[c].lo <= DELTA]
    say("E3: $(isempty(lo10) ? "MISS" : "HIT") (controls with LO(c) <= 10: $(lo10); predicted non-empty)")
    hi10 = [c for c in CONTROLS if Ga[c].hi <= DELTA]
    gate = !e0 ? "INVALID" : (all(c -> Ga[c].lo > DELTA, CONTROLS) && nondeg) ? "PROCEED" : !isempty(hi10) ? "STOP_REDESIGN" : "HOLD_UNCERTAIN"
    say("stage1_gate: $gate (HI(c) <= 10: " * join(["$c(HI=$(g6(Ga[c].hi)), $(Ga[c].hi <= 0.0 ? "HI<=0" : "0<HI<=10"))" for c in hi10], ", ") *
        "; env_stat non-degradation $nondeg)")
    say("\n# run digests (env seed arm run_digest)")
    for j in jobs; say("$(j[2]) $(j[1]) $(j[3].arm) $(R[(j[2], j[1], j[3].arm)].run_digest)"); end
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t0, Threads.nthreads()))
    write(outpath, take!(io))
end

function main_smoke()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); println(io, s))
    frozen92_1(); say("S92-1 smoke (spec r2, test seeds 929101..929104 only). phenomenal_claim = :not_certified")
    say("frozen92_1: OK")
    say("SMOKE_REP: " * join(rule_name.(SMOKE_REP), "; "))
    t = time()
    g1 = gate_gd1(); say("GD-1 PASS $(g1)")
    g2 = gate_gd2(); say("GD-2 PASS $(g2)")
    g3 = gate_gd3(); say("GD-3 PASS $(g3)")
    g4 = gate_gd4(); say("GD-4 PASS $(g4)")
    kg = check_kc_per_step_guards(); say("KC-guard PASS (synthetic records, alive_steps == 0 throws in kc_per_step_checked and pooled_kc_per_step_checked) $(kg)")
    dp = check_death_path(); say("DEATH-path PASS (I-R P2: (a) dead / (b) empty at exp_step 0, (c) env_depl_hard 929101 200 steps; SMOKE_REP) $(dp)")
    pr = check_precheck_record(); say("PRECHECK PASS (I-R P1/P3: in-memory NC logs, temporary record file, gates stubbed) $(pr)")
    for p in SCRIPTS921; say("script_sha256 $(filesha(p))  $p"); end
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t, Threads.nthreads()))
    write(joinpath(OUT921, "smoke.out"), take!(io))
end

if abspath(PROGRAM_FILE) == @__FILE__
    mode = isempty(ARGS) ? "smoke" : ARGS[1]
    mode == "smoke" ? main_smoke() : mode == "run" ? main_run() : error("usage: s92_1_run.jl [smoke|run]")
end
