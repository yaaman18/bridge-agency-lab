# S92-0 run (discussion/specs/S92-0-draft-rest-headroom.md r3; predictions frozen in predictions.toml / experiments/freeze-s92-0.txt).
# Stage 0: the {forage, rest} two-act space on the unchanged OneLife{LawL2} + the S91b C0_B8 forager (TabL(FGT), no memory);
# 8 arms (ALWAYS_FORAGE, ALWAYS_REST, ORACLE_THR_1..5, ZERO_MCOST_REF) x 3 environments (env_depl, env_depl_hard, env_stat).
# smoke: frozen92_0 + the gates GH-1..GH-4 on the test seeds 929001..929004 only; no run metric and no E0-E3 is computed.
# run: frozen92_0 + out/neg_controls.out (5 NC, script SHA-256) + all smoke gates, then 24 seeds x 8 arms = 192 runs (4000 steps,
# threaded), a full reverse-order single-thread rerun (192/192 digest match), the metrics, E0-E3 and stage1_gate to out/s92_0.out.
# Not executed before the independent I-R. The evaluation seeds 920001..920024 are driven by run only.
# The engine is core/circuit.jl's step! (via the S91b adapter's _aue_step_source, its draw hook unchanged) and core/one_life.jl's
# _live, copied from their source text with these insertions only: the rest_gate hook (between circuit.jl:170 and :171), a
# read-only counter of the FORGET resets (circuit.jl:207-208), read-only meters of the KC / MCOST payments and the harvest, the
# cost-rule flag zero_mcost (ZERO_MCOST_REF) and the negative-control flags inj_* (default false; production never sets them).
# core/, rust/, formal/ and experiments/s91b_online_memory/ are not changed. Sums of run metrics are left-associative Float64 folds
# in ascending seed / step order; a non-finite metric aborts. phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 4 experiments/s92_0_rest_headroom/s92_0_run.jl [smoke|run]

using SHA
using Printf

const S92 = @__DIR__
const LAB92 = normpath(joinpath(S92, "..", ".."))
include(joinpath(LAB92, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl"))   # Main: LabCore, AUESeamBed
using .AUESeamBed
import .AdapterAUEATabLMem as AM
const MC = AM.S90MemCore
const OUT92 = joinpath(S92, "out"); mkpath(OUT92)

# ================================================================ frozen inputs (spec §1)
const FROZEN92 = [
    ("experiments/s92_0_rest_headroom/predictions.toml", "60d502c7ca711c468bc0372dcdd208c40103c4ea1640380fbf1e6af64652a53a"),
    ("discussion/specs/S92-0-draft-rest-headroom.md", "0029b78cb0aef38b5c98a02f687943aed7ea88ea4f2bbe7f92d1551604510c4c"),
]
# the unchanged references (spec §1): as found at I (core/ = git HEAD 65c67b2; one_life.jl = the S91b record c61c5a21...)
const UNCHANGED92 = [
    ("core/one_life.jl", "c61c5a2152e47c9bb8555e4ed91e815255ebbf2560bf456d6faa1f9943fb6044"),
    ("core/circuit.jl", "295a6e17b4d99f90a67961187911ca36270d199b5806a9acbe4be4d8a20d1473"),
    ("core/matter.jl", "00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca"),
    ("core/LabCore.jl", "2a687291b52d9d158bdb971e4feb333377fb4a918937bfe67b9d5d0748ade21c"),
    ("experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl", "a35f87830c4ca41330e9276cfc3bd9bc5b2fc4fea1339225b89efb16eda576f5"),
    ("experiments/s91_aue_memory/bed_mem.jl", "ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a"),
    ("experiments/s90_l2l_trm/mem_core.jl", "e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08"),
]
filesha(p) = bytes2hex(open(sha256, joinpath(LAB92, p)))

# experiments/freeze-s92-0.txt: the raw readlines (blank lines included) are exactly the 2 lines "<sha256>  <path>" of FROZEN92, in order.
function freeze_lines_check(lines)
    length(lines) == length(FROZEN92) || return "freeze-s92-0.txt has $(length(lines)) lines, expected exactly $(length(FROZEN92))"
    for (j, (l, (p, h))) in enumerate(zip(lines, FROZEN92))
        l == "$h  $p" || return "freeze-s92-0.txt line $j $(repr(l)) != the code constant for $p"
    end
    return nothing
end
function frozen92_0()
    r = freeze_lines_check(readlines(joinpath(LAB92, "experiments", "freeze-s92-0.txt"))); r === nothing || error("frozen92_0: $r")
    for (p, h) in FROZEN92
        filesha(p) == h || error("frozen92_0: SHA-256 of $p is $(filesha(p)), frozen $h")
    end
    for (p, h) in UNCHANGED92
        filesha(p) == h || error("frozen92_0: SHA-256 of $p is $(filesha(p)), expected $h (unchanged reference)")
    end
    return true
end

# ================================================================ seeds, environments, arms (spec §1, §2.2)
const ENVS92 = ((:env_depl, 920001:920008), (:env_depl_hard, 920009:920016), (:env_stat, 920017:920024))
const ENV_NAMES = (:env_depl, :env_depl_hard, :env_stat)
const TEST_SEEDS92 = 929001:929004
const STEPS92 = 4000
const ARMS92 = (:ALWAYS_FORAGE, :ALWAYS_REST, :ORACLE_THR_1, :ORACLE_THR_2, :ORACLE_THR_3, :ORACLE_THR_4, :ORACLE_THR_5, :ZERO_MCOST_REF)
const THR_ARMS = (:ORACLE_THR_1, :ORACLE_THR_2, :ORACLE_THR_3, :ORACLE_THR_4, :ORACLE_THR_5)
thr_k(arm::Symbol) = (i = findfirst(==(arm), THR_ARMS); i === nothing ? 0 : i)

tseed(s) = (s in TEST_SEEDS92) ? s : error("fixture seed $s outside the test block 929001..929004")
chk(c::Bool, msg) = c || error(msg)
function rep1(f, anchor, new)
    n = length(findall(anchor, f)); n == 1 || error("anchor occurs $n times: $anchor")
    return replace(f, anchor => new)
end

function env92(env::Symbol, s::Integer)::Tuple{Int,Int}
    env === :env_depl && return AM.env_drive(:env_depl, s)
    env === :env_stat && return AM.env_drive(:env_stat, s)
    if env === :env_depl_hard
        c = (s % 200) + 1
        return c <= 40 ? (1, 1) : (0, 0)
    end
    error("unknown environment $env")
end

# ================================================================ the engine: step_s92! / _live_s92 (source copies)
# step_s92! = the S91b step source (circuit.jl step! + the S91b draw hook, receiving `old`) + rest_gate + forget_ctr.
function _s92_step_source()
    f = AM._aue_step_source(read(joinpath(LAB92, "core", "circuit.jl"), String), "step_s92!", "old")
    f = rep1(f, "rest_off = false, body_flag = nothing, draw = nothing)",
                "rest_off = false, body_flag = nothing, draw = nothing, rest_gate = nothing, forget_ctr = nothing)")
    a = "    acting = [m for m in motors if nw[m] && !(m in sil)]\n"
    f = rep1(f, "    end\n" * a, "    end\n    rest_gate === nothing || rest_gate(nw, motors, b, cand, y)\n" * a)
    r = "            elseif L2 && now - st.lastM[m] == FORGET\n"
    f = rep1(f, r, r * "                forget_ctr === nothing || (forget_ctr[] += 1)\n")
    return f
end
const S92_STEP_SRC = _s92_step_source()
Core.eval(LabCore, Meta.parse(S92_STEP_SRC))

function _s92_live_source()
    src = read(joinpath(LAB92, "core", "one_life.jl"), String)
    i = findfirst("function _live(s::OneLife{L}, g,", src); i === nothing && error("anchor: _live")
    j = findnext("\nend\n", src, i[1]); f = src[i[1]:j[end]]
    f = rep1(f, "function _live(s::OneLife{L}, g,", "function _live_s92(hx, s::OneLife{L}, g,")
    f = rep1(f, "out = step!(circuit, b, [y[1], y[2], 0.0]; noise = noise,",
                "out = LabCore.step_s92!(circuit, b, [y[1], y[2], 0.0]; draw = hx.draw, rest_gate = hx.gate, forget_ctr = hx.forget, noise = noise,")
    pay = "    for i in body; m = min(w.B[i], cost / length(body)); w.B[i] -= m; paid += m; end\n    port_give!(w.port, paid)\n"
    f = rep1(f, "    cost = KC * nk; paid = 0.0\n" * pay, "    cost = KC * nk; paid = 0.0\n" * pay * "    hx.kc += paid\n")
    t = "                take = min(pool[k], d[k] * U); pool[k] -= take\n"
    f = rep1(f, t, t * "                hx.harvest += take\n")
    pay2 = "        for i in body; m = min(w.B[i], cost / length(body)); w.B[i] -= m; paid += m; end\n        port_give!(w.port, paid)\n"
    f = rep1(f, "        cost = MCOST * length(acting); paid = 0.0\n" * pay2,
                "        cost = (hx.zero_mcost ? 0.0 : MCOST) * length(acting); paid = 0.0\n" *
                "        if !hx.inj_skip_mcost   # NC-H1 only: the MCOST debit skipped\n" * pay2 * "        end\n" *
                "        hx.mcost += paid; hx.foraged = true\n" *
                "        (hx.zero_mcost && hx.inj_zero_mcost_port_leak) && port_give!(w.port, MCOST * length(acting))   # NC-H4 only\n")
    sat = "    for k in 1:2\n        pool[k] += port_take!(w.port, Float64(g[k]) * U)"
    f = rep1(f, sat,
        "    if hx.inj_rest_harvest && hx.act === :rest   # NC-H2 only: a harvest on a rest step\n" *
        "        for k in 1:2; if pool[k] > 0; tk = min(pool[k], U); pool[k] -= tk; for i in body; w.A[i] += tk / length(body); end; hx.harvest += tk; end; end\n" *
        "    end\n" *
        "    hx.inj_free_A && (w.A[body[1]] += U)   # NC-H3 only: matter added without port_take!\n" * sat)
    return f
end
const S92_LIVE_SRC = _s92_live_source()

module S92Live
import Main.LabCore
import Main.LabCore: Mulberry, step!, port_give!, port_take!, state_int32
import Main.AdapterAUEATabLMem: OneLife
end
Core.eval(S92Live, Meta.parse(S92_LIVE_SRC))

# Negative-control injections (spec §3.5); NOINJ in production.
Base.@kwdef struct Inj
    skip_mcost::Bool = false            # NC-H1
    rest_harvest::Bool = false          # NC-H2
    free_A::Bool = false                # NC-H3
    zero_mcost_port_leak::Bool = false  # NC-H4
    single_bypass::Bool = false         # NC-H5
end
const NOINJ = Inj()

# Per-step hook object (the meters are read-only records; zero_mcost is the cost rule of ZERO_MCOST_REF).
mutable struct H92
    draw::Any; gate::Any; forget::Base.RefValue{Int}
    kc::Float64; mcost::Float64; harvest::Float64; foraged::Bool
    zero_mcost::Bool
    inj_skip_mcost::Bool; inj_rest_harvest::Bool; inj_free_A::Bool; inj_zero_mcost_port_leak::Bool; inj_single_bypass::Bool
    # gate record
    act::Symbol; cls::Int8; pc_empty::Bool; yp::Float64; ncalls::Int
end

# The decision of an arm from (patch_cand, y) (spec §2.2).
function arm_act(arm::Symbol, pc::Vector{Int}, b, y)::Symbol
    (arm === :ALWAYS_FORAGE || arm === :ZERO_MCOST_REF) && return :forage
    arm === :ALWAYS_REST && return :rest
    k = thr_k(arm); k > 0 || error("unknown arm $arm")
    isempty(pc) && return :rest
    p = b.patch[pc[1]]
    return Float64(y[p]) >= Float64(k) ? :forage : :rest
end
function make_gate(arm::Symbol, hx::H92)
    return function (nw, motors, b, cand, y)
        all(m -> b.patch[m] <= 2, cand) || error("rest_gate: a non-patch candidate $(cand)")
        pc = [m for m in motors if nw[m] && b.patch[m] <= 2]
        length(pc) <= 1 || error("rest_gate: patch_cand $(pc) after the winner")
        hx.cls = isempty(cand) ? Int8(0) : length(cand) == 1 ? Int8(1) : Int8(2)
        hx.pc_empty = isempty(pc)
        hx.yp = isempty(pc) ? NaN : Float64(y[b.patch[pc[1]]])
        act = arm_act(arm, pc, b, y)
        hx.act = act; hx.ncalls += 1
        if act === :rest && !(hx.inj_single_bypass && hx.cls == 1)
            for m in motors; b.patch[m] <= 2 && (nw[m] = false); end
        end
        return nothing
    end
end

const AD8 = AM.AUEATabLMemAdapter(:C0_B8)
init92(seed::Integer) = AM.make_s91b_initial_state(seed, AD8)
matter_sum(l) = LabCore.total(l.w) + l.pool[1] + l.pool[2]
patch_exec(l) = (a = AM.onelife_acts(l); isempty(a) ? 0 : (length(a) == 1 ? a[1] : error("two patch acts")))
life_digest92(l, pred::AM.TabL) = bytes2hex(sha256(vcat(AM.onelife_encode(l), AM.pred_bytes(pred))))

# One run. gsub: an optional drive override s -> (g1, g2) (GH-4 non-leak only). trace: keep the per-step states.
# alive_steps = the bed convention (S91b run_one): the step index at which the body is empty after the step, else `steps`.
function run92(seed::Integer, env::Symbol, arm::Symbol; steps::Integer = STEPS92, inj::Inj = NOINJ, init = nothing,
               gsub = nothing, trace::Bool = false)
    st0 = init === nothing ? init92(seed) : init
    life = st0.life; pred = st0.pred
    (!life.dead && !AM._empty_body(life)) || error("run92: the initial life is not alive")
    ru = AM.rand_u64_stream(seed, steps)
    m0 = matter_sum(life); died0 = life.w.died
    n = steps
    act = fill(Int8(-1), n); cls = fill(Int8(-1), n); pce = falses(n); yp = fill(NaN, n); drawn = falses(n); forg = falses(n)
    aex = zeros(Int8, n); kcv = zeros(n); mcv = zeros(n); hv = zeros(n); dm = fill(NaN, n); pbh = Vector{String}(undef, 0)
    ldig = String[]; lives = trace ? Any[life] : Any[]; preds = trace ? Any[pred] : Any[]; gs = Tuple{Int,Int}[]
    kc = 0.0; mc = 0.0; hv_tot = 0.0; nupd = 0; fr = Ref(0); dead = false; death = -1; nexec = 0
    for s in 0:steps-1
        g = gsub === nothing ? env92(env, s) : gsub(s)
        push!(gs, g)
        AM._drive_ok(g) || error("run92: drive $g outside {0..5}^2")
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        hx = H92(AM._make_draw(box, AD8, ast, ru[s+1]), nothing, fr, 0.0, 0.0, 0.0, false, arm === :ZERO_MCOST_REF,
                 inj.skip_mcost, inj.rest_harvest, inj.free_A, inj.zero_mcost_port_leak, inj.single_bypass, :none, Int8(-1), false, NaN, 0)
        hx.gate = make_gate(arm, hx)
        nl = Base.invokelatest(S92Live._live_s92, hx, life, g, 0.02, 0.004, 0.002, :bin3, true, true, false)
        hx.ncalls == 1 || error("run92: rest_gate called $(hx.ncalls) times at step $s")
        r = box.rec
        upd = r.drawn && hx.foraged                   # spec §2.1: drawn && acted_forage (also on the dying step)
        pred = upd ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        nupd += upd
        i = s + 1; nexec += 1
        act[i] = hx.act === :forage ? Int8(0) : Int8(1); cls[i] = hx.cls; pce[i] = hx.pc_empty; yp[i] = hx.yp
        drawn[i] = r.drawn; forg[i] = hx.foraged; aex[i] = Int8(patch_exec(nl))
        (aex[i] != 0) == hx.foraged || error("run92: executed patch $(aex[i]) vs foraged $(hx.foraged) at step $s")
        kcv[i] = hx.kc; mcv[i] = hx.mcost; hv[i] = hx.harvest
        kc = kc + hx.kc; mc = mc + hx.mcost; hv_tot = hv_tot + hx.harvest
        dm[i] = matter_sum(nl) - m0
        push!(pbh, bytes2hex(sha256(AM.pred_bytes(pred))))
        life = nl
        if trace; push!(lives, life); push!(preds, pred); push!(ldig, life_digest92(life, pred)); end
        if life.dead || AM._empty_body(life)
            dead = true; death = s; break
        end
    end
    for x in (kc, mc, hv_tot); isfinite(x) || error("run92: non-finite meter"); end
    alive_steps = dead ? death : steps
    kcps = kc_per_step_checked(kc, alive_steps)   # aborts this run on alive_steps <= 0 or a non-finite ratio (I-R P1/P2)
    k = 1:nexec
    fd = life_digest92(life, pred)
    io = IOBuffer()
    write(io, fd); write(io, act[k]); write(io, cls[k]); write(io, aex[k]); write(io, drawn[k] .|> UInt8)
    for x in (alive_steps, life.w.died - died0, nupd, fr[]); write(io, htol(Int64(x))); end
    for x in (kc, mc, hv_tot); write(io, htol(x)); end
    return (seed = seed, env = env, arm = arm, nexec = nexec, dead = dead, alive_steps = alive_steps,
            censored = !dead && alive_steps == steps, cell_loss = life.w.died - died0,
            rest_steps = count(!, forg[k]), forage_steps = count(forg[k]), gate_rest = count(==(Int8(1)), act[k]),
            tabl_updates = nupd, forget_resets = fr[], harvest = hv_tot, mcost = mc, kc = kc, kc_paid_per_step = kcps,
            act = act[k], cls = cls[k], pce = pce[k], yp = yp[k], drawn = drawn[k], forg = forg[k], aex = aex[k],
            kcv = kcv[k], mcv = mcv[k], hv = hv[k], dm = dm[k], pbh = pbh, ldig = ldig, lives = lives, preds = preds, gs = gs, ru = ru,
            final_digest = fd, run_digest = bytes2hex(sha256(take!(io))))
end

# threaded map in index order; a job's error is rethrown unwrapped, the first failing index first (deterministic)
function tmap92(f, xs)
    out = Vector{Any}(undef, length(xs))
    Threads.@threads for i in eachindex(xs)
        out[i] = try; (true, f(xs[i])); catch e; (false, e); end
    end
    for o in out; o[1] || throw(o[2]); end
    return [o[2] for o in out]
end

# ================================================================ gates (spec §3); each throws "GH-<n>: ..." on failure
const GH_STEPS = 300

# The unchanged S91b adapter :C0_B8 through the unchanged bed (per step: executed patch, TabL pred_bytes, life digest).
function s91b_ref(seed::Integer, env::Symbol, steps::Integer)
    ru = AM.rand_u64_stream(seed, steps)
    ins = [StampedInput(s, Dict{String,Any}("g1" => env92(env, s)[1], "g2" => env92(env, s)[2], "rand_u64" => ru[s+1])) for s in 0:steps-1]
    aex = Int8[]; pbh = String[]; ldig = String[]
    onstep(s, st, d) = (push!(aex, Int8(patch_exec(st.life))); push!(pbh, bytes2hex(sha256(AM.pred_bytes(st.pred))));
                        push!(ldig, AM.life_digest(st)))
    res = run_species!(AD8, "s92-0-ref-$env-$seed", init92(seed), ins; on_step = onstep)
    L = res.ledger
    died = L.termination == METABOLIC_OR_ORG_DEATH
    return (aex = aex, pbh = pbh, ldig = ldig, alive_steps = died ? L.death_step : steps, final = AM.life_digest(res.state))
end
# The S91b one-step transition of the unchanged adapter from a given (life, TabL, exp_step).
function s91b_onestep(life, pred, s::Integer, g, ru::UInt64)
    st = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
    si = StampedInput(s, Dict{String,Any}("g1" => g[1], "g2" => g[2], "rand_u64" => ru))
    return AUESeamBed.step_species_pre_settle(AD8, st, si, Budget(AD8.spec))[1]
end

function gate_gh1(; inj::Inj = NOINJ)
    n1 = 0; n1d = 0
    jobs = [(sd, env) for sd in tseed.(929001:929002) for env in (:env_depl, :env_stat)]
    rs = tmap92(jobs) do (sd, env)
        ref = s91b_ref(sd, env, GH_STEPS)
        af = run92(sd, env, :ALWAYS_FORAGE; steps = GH_STEPS, inj = inj, trace = true)
        th = run92(sd, env, :ORACLE_THR_1; steps = GH_STEPS, inj = inj, trace = true)
        (ref = ref, af = af, th = th, sd = sd, env = env)
    end
    for x in rs
        ref = x.ref; af = x.af; tag = "$(x.env) $(x.sd)"
        chk(length(ref.aex) == af.nexec, "GH-1: $tag executed steps $(af.nexec) != S91b $(length(ref.aex))")
        for i in 1:af.nexec
            chk(af.aex[i] == ref.aex[i], "GH-1: $tag step $(i-1) a_exec $(af.aex[i]) != S91b $(ref.aex[i])")
            chk(af.pbh[i] == ref.pbh[i], "GH-1: $tag step $(i-1) TabL pred_bytes digest differs from S91b")
            chk(af.ldig[i] == ref.ldig[i], "GH-1: $tag step $(i-1) life_digest differs from S91b")
        end
        chk(af.final_digest == ref.final, "GH-1: $tag final life_digest differs from S91b")
        chk(af.alive_steps == ref.alive_steps, "GH-1: $tag alive_steps $(af.alive_steps) != S91b $(ref.alive_steps)")
        th = x.th
        for i in 1:th.nexec
            (th.act[i] == 0 && !th.pce[i]) || continue
            nx = s91b_onestep(th.lives[i], th.preds[i], i - 1, th.gs[i], th.ru[i])
            chk(AM.onelife_encode(nx.life) == AM.onelife_encode(th.lives[i+1]), "GH-1: $tag ORACLE_THR_1 forage step $(i-1) life != S91b one step")
            chk(AM.pred_bytes(nx.pred) == AM.pred_bytes(th.preds[i+1]), "GH-1: $tag ORACLE_THR_1 forage step $(i-1) TabL != S91b one step")
            n1 += 1; n1d += th.drawn[i]
        end
    end
    chk(n1 >= 1 && n1d >= 1, "GH-1: no ORACLE_THR_1 forage step checked ($n1, drawn $n1d)")
    return (runs = length(rs), thr1_forage_steps = n1, thr1_forage_drawn = n1d)
end

function gate_gh2(; inj::Inj = NOINJ)
    jobs = [(sd, env, arm) for sd in tseed.(929001:929002) for env in ENV_NAMES for arm in ARMS92]
    rs = tmap92(j -> run92(j[1], j[2], j[3]; steps = GH_STEPS, inj = inj), jobs)
    worst = 0.0; nst = 0
    for r in rs, i in 1:r.nexec
        e = abs(r.dm[i]); nst += 1
        chk(e <= 1e-9, "GH-2: $(r.env) $(r.seed) $(r.arm) step $(i-1) matter drift $(e) > 1e-9")
        worst = max(worst, e)
    end
    return (runs = length(rs), steps = nst, worst = worst)
end

function gate_gh3(; inj::Inj = NOINJ)
    jobs = [(sd, env) for sd in tseed.(929001:929004) for env in ENV_NAMES]
    rs = tmap92(j -> run92(j[1], j[2], :ALWAYS_REST; steps = GH_STEPS, inj = inj), jobs)
    for r in rs
        tag = "$(r.env) $(r.seed)"
        for i in 1:r.nexec
            chk(r.mcv[i] == 0.0, "GH-3: $tag ALWAYS_REST step $(i-1) mcost_paid $(r.mcv[i]) != 0 (cand class $(r.cls[i]))")
            chk(r.hv[i] == 0.0, "GH-3: $tag ALWAYS_REST step $(i-1) harvest $(r.hv[i]) != 0 (cand class $(r.cls[i]))")
            chk(!r.forg[i], "GH-3: $tag ALWAYS_REST step $(i-1) foraged (cand class $(r.cls[i]))")
        end
        chk(r.forage_steps == 0, "GH-3: $tag ALWAYS_REST forage_steps $(r.forage_steps)")
        chk(r.tabl_updates == 0, "GH-3: $tag ALWAYS_REST tabl_updates $(r.tabl_updates)")
        chk(r.kc > 0.0, "GH-3: $tag ALWAYS_REST kc_paid_total $(r.kc) not > 0")
    end
    nc = [sum(count(==(Int8(c)), r.cls) for r in rs) for c in 0:2]
    chk(all(>=(1), nc), "GH-3: candidate patterns (empty, single patch, multiple) reached $(nc); each must be >= 1")
    return (runs = length(rs), empty = nc[1], single = nc[2], multi = nc[3])
end

oracle_ref(k::Integer, pc_empty::Bool, yp::Float64) = pc_empty ? Int8(1) : (yp >= Float64(k) ? Int8(0) : Int8(1))
function gate_gh4(; inj::Inj = NOINJ)
    # (a) every k: (isempty(patch_cand), y[p], act) recomputed from the pre-step state by the unchanged S91b one step
    jobs = [(sd, env, k) for sd in tseed.(929001:929002) for env in ENV_NAMES for k in 1:5]
    na = tmap92(jobs) do (sd, env, k)
        r = run92(sd, env, THR_ARMS[k]; steps = GH_STEPS, inj = inj, trace = true)
        for i in 1:r.nexec
            l = r.lives[i]
            y = [min(5.0, floor(q / 0.02 + 1e-9)) for q in l.pool]
            nx = s91b_onestep(l, r.preds[i], i - 1, r.gs[i], r.ru[i])
            p = patch_exec(nx.life); e = p == 0; ypr = e ? NaN : y[p]
            chk(r.pce[i] == e, "GH-4: $env $sd k=$k step $(i-1) isempty(patch_cand) $(r.pce[i]) != independent $e")
            chk(r.yp[i] === ypr, "GH-4: $env $sd k=$k step $(i-1) y[p] $(r.yp[i]) != independent $ypr")
            chk(r.act[i] == oracle_ref(k, e, ypr), "GH-4: $env $sd k=$k step $(i-1) act $(r.act[i]) != independent")
        end
        (r.nexec, count(==(Int8(0)), r.act), count(==(Int8(1)), r.act))
    end
    nfor = sum(x[2] for x in na); nrest = sum(x[3] for x in na)
    chk(nfor >= 1 && nrest >= 1, "GH-4: the recomputation saw forage $nfor / rest $nrest steps (both must be >= 1)")
    # (b) future non-leak: the drive at s >= 50 replaced; s < 50 bit-identical (act, life_digest); the replacement has an effect
    T = 50; NS = 100
    jb = [(sd, env, arm) for sd in tseed.(929001:929004) for env in ENV_NAMES for arm in ARMS92]
    nb = tmap92(jb) do (sd, env, arm)
        a = run92(sd, env, arm; steps = NS, inj = inj, trace = true)
        alt(s) = s >= T ? (g = env92(env, s); (5 - g[1], 5 - g[2])) : env92(env, s)
        b = run92(sd, env, arm; steps = NS, inj = inj, trace = true, gsub = alt)
        chk(a.nexec >= T && b.nexec >= T, "GH-4: $env $sd $arm died before step $T")
        for i in 1:T
            chk(a.act[i] == b.act[i] && a.ldig[i] == b.ldig[i], "GH-4: $env $sd $arm step $(i-1) < $T depends on the drive at s >= $T")
        end
        a.final_digest != b.final_digest
    end
    chk(count(nb) >= 1, "GH-4: the drive replacement at s >= $T changed no run (vacuous non-leak test)")
    # (c) single thread vs threads
    Threads.nthreads() >= 2 || error("GH-4: the determinism check needs julia -t >= 2 (nthreads = $(Threads.nthreads()))")
    jc = [(sd, env, arm) for sd in tseed.(929001:929004) for env in ENV_NAMES for arm in ARMS92]
    dt = tmap92(j -> run92(j...; steps = GH_STEPS, inj = inj).run_digest, jc)
    ds = [run92(j...; steps = GH_STEPS, inj = inj).run_digest for j in reverse(jc)]
    chk(dt == reverse(ds), "GH-4: threaded vs single-thread reverse-order run digests differ")
    return (recompute_runs = length(jobs), forage = nfor, rest = nrest, nonleak_runs = length(jb), nonleak_changed = count(nb),
            det_runs = length(jc), nthreads = Threads.nthreads())
end

function smoke_gates(; inj::Inj = NOINJ)
    return (gh1 = gate_gh1(; inj = inj), gh2 = gate_gh2(; inj = inj), gh3 = gate_gh3(; inj = inj), gh4 = gate_gh4(; inj = inj))
end

# ================================================================ negative controls record (written by neg_controls.jl)
const NC_IDS = ("NC-H1", "NC-H2", "NC-H3", "NC-H4", "NC-H5")
const NC_PATH = joinpath(OUT92, "neg_controls.out")
const SCRIPTS92 = ("experiments/s92_0_rest_headroom/s92_0_run.jl", "experiments/s92_0_rest_headroom/neg_controls.jl")
function nc_check()
    isfile(NC_PATH) || error("run: $(NC_PATH) missing (run neg_controls.jl first)")
    ls = readlines(NC_PATH)
    for p in SCRIPTS92
        want = "script_sha256 $(filesha(p))  $p"
        count(==(want), ls) == 1 || error("run: neg_controls.out does not record the current SHA-256 of $p")
    end
    ids = [split(l)[1] for l in ls if startswith(l, "NC-H")]
    Tuple(ids) == NC_IDS || error("run: neg_controls.out NC ids $(ids) != $(NC_IDS)")
    all(l -> !startswith(l, "NC-H") || split(l)[2] == "FAILED_AS_EXPECTED", ls) || error("run: a negative control did not fail as expected")
    return true
end

# ================================================================ run (spec §4); not executed before the independent I-R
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
# a zero or negative denominator or a non-finite ratio throws (I-R P1/P2). alive_steps is the bed convention (run92).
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
fmtd(s) = "mean=$(g6(s.mean)) median=$(g6(s.median)) sd=$(g6(s.sd)) se=$(g6(s.se)) min=$(g6(s.min)) max=$(g6(s.max)) pos(Δ>0)=$(s.npos)/$(s.n)"

# envs / steps / outpath / gates are parameters only for a dry run of this code path on the test seeds (to a file outside out/);
# the production call is main_run() (ENVS92, STEPS92, out/s92_0.out, frozen92_0 + nc_check + all smoke gates).
function main_run(envs = ENVS92; steps::Integer = STEPS92, outpath::AbstractString = joinpath(OUT92, "s92_0.out"), gates::Bool = true)
    prod = envs === ENVS92
    prod && (steps == STEPS92 && gates && outpath == joinpath(OUT92, "s92_0.out") || error("run: production parameters changed"))
    prod || all(sd -> sd in TEST_SEEDS92, (sd for (_, ss) in envs for sd in ss)) || error("run: a dry run uses the test seeds only")
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); println(io, s))
    if gates
        frozen92_0(); nc_check()
        say("S92-0 run (spec r3). phenomenal_claim = :not_certified")
        say("frozen92_0: OK; neg_controls.out: 5 ids + script SHA-256 OK")
        sg = smoke_gates(); say("smoke gates: GH-1..GH-4 PASS $(sg)")
    else
        say("S92-0 DRY RUN of the run code path (test seeds, $steps steps, no gates); not a result")
    end
    jobs = [(sd, env, arm) for (env, seeds) in envs for sd in seeds for arm in ARMS92]
    NJ = length(jobs)
    (!prod || NJ == 192) || error("run: $(NJ) jobs")
    inits = Dict(sd => init92(sd) for (_, seeds) in envs for sd in seeds)
    one(j) = try; (valid = true, r = run92(j[1], j[2], j[3]; steps = steps, init = inits[j[1]]), msg = ""); catch e; (valid = false, r = nothing, msg = first(sprint(showerror, e), 300)); end
    res = tmap92(one, jobs)
    rer = [one(j) for j in reverse(jobs)]; rer = reverse(rer)
    nvalid = count(x -> x.valid, res)
    ndet = count(i -> res[i].valid && rer[i].valid && res[i].r.run_digest == rer[i].r.run_digest, eachindex(jobs))
    say("E0 runs: valid $(nvalid)/$(NJ), determinism (threaded vs single-thread reverse-order rerun) $(ndet)/$(NJ)")
    for (i, x) in enumerate(res); x.valid || say("  invalid: $(jobs[i]) :: $(x.msg)"); end
    if nvalid < NJ || ndet < NJ
        say("E0: MISS (invalid or non-deterministic runs); metrics not computed")
        write(outpath, take!(io)); return
    end
    R = Dict((x.r.env, x.r.seed, x.r.arm) => x.r for x in res)
    say("\n# per-environment metrics (left-associative Float64 sums over ascending seeds)")
    say("# rest_steps = executed steps with no patch act (gate :rest or empty candidate); gate_rest = steps the gate returned :rest")
    dl = Dict{Tuple{Symbol,Symbol,Symbol},Any}()   # (env, arm, base) -> dstats
    bestfixed = Dict{Symbol,Symbol}()
    for (env, seeds) in envs
        say("\n## $env (seeds $(first(seeds))..$(last(seeds)))")
        for arm in ARMS92
            rs = [R[(env, sd, arm)] for sd in seeds]
            al = lmean([r.alive_steps for r in rs])
            mkc = lmean([r.kc_paid_per_step for r in rs]); pkc = pooled_kc_per_step_checked(rs)
            say("$(rpad(arm, 15)) alive_mean=$(g6(al)) dead=$(count(r -> r.dead, rs)) censored=$(count(r -> r.censored, rs)) " *
                "cell_loss_mean=$(g6(lmean([r.cell_loss for r in rs]))) rest_steps=$(sum(r.rest_steps for r in rs)) gate_rest=$(sum(r.gate_rest for r in rs)) " *
                "forage_steps=$(sum(r.forage_steps for r in rs)) tabl_updates=$(sum(r.tabl_updates for r in rs)) forget_resets=$(sum(r.forget_resets for r in rs)) " *
                "harvest_total=$(g6(lsum([r.harvest for r in rs]))) mcost_paid_total=$(g6(lsum([r.mcost for r in rs]))) " *
                "kc_paid_total=$(g6(lsum([r.kc for r in rs]))) mean_run_kc_per_step=$(g6(mkc)) (= mean over the $(length(rs)) seeds of kc_paid_total / alive_steps per run) " *
                "pooled_kc_per_step=$(g6(pkc)) (= kc_paid_total / sum alive_steps $(sum(r.alive_steps for r in rs)))")
            say("    per seed alive: $([r.alive_steps for r in rs]) cell_loss: $([r.cell_loss for r in rs]) kc_paid_per_step: $(g6.([r.kc_paid_per_step for r in rs]))")
        end
        mf = lmean([R[(env, sd, :ALWAYS_FORAGE)].alive_steps for sd in seeds]); mr = lmean([R[(env, sd, :ALWAYS_REST)].alive_steps for sd in seeds])
        bf = mr > mf ? :ALWAYS_REST : :ALWAYS_FORAGE; bestfixed[env] = bf
        say("BEST_FIXED = $bf (mean alive ALWAYS_FORAGE $(g6(mf)), ALWAYS_REST $(g6(mr)); tie -> ALWAYS_FORAGE)")
        for (bkey, base) in ((:ALWAYS_FORAGE, :ALWAYS_FORAGE), (:BEST_FIXED, bf))
            for arm in ARMS92
                arm === base && continue
                d = Float64[R[(env, sd, arm)].alive_steps - R[(env, sd, base)].alive_steps for sd in seeds]
                dc = Float64[R[(env, sd, arm)].cell_loss - R[(env, sd, base)].cell_loss for sd in seeds]
                s = dstats(d); dl[(env, arm, bkey)] = s
                say("  Δlife($(arm) vs $(bkey === :BEST_FIXED ? "BEST_FIXED=$bf" : base)): $(fmtd(s)); per seed $(d); Δcell_loss mean=$(g6(lmean(dc)))")
            end
        end
        means = [dl[(env, a, :BEST_FIXED)].mean for a in THR_ARMS]
        kb = findfirst(==(maximum(means)), means)
        say("ORACLE_BEST (post-hoc, max mean Δlife vs BEST_FIXED, tie -> smallest k) = ORACLE_THR_$(kb): $(fmtd(dl[(env, THR_ARMS[kb], :BEST_FIXED)]))")
        dmax = Float64[maximum(R[(env, sd, a)].alive_steps for a in THR_ARMS) - R[(env, sd, bf)].alive_steps for sd in seeds]
        say("ORACLE_SEED_MAX (post-hoc, per-seed max over k vs BEST_FIXED): $(fmtd(dstats(dmax)))")
    end
    say("\n# censored_count per environment (alive_steps == $steps && !dead)")
    for (env, seeds) in envs
        say("  $env: " * join(["$a=$(count(sd -> R[(env, sd, a)].censored, seeds))" for a in ARMS92], " "))
    end
    say("\n# predictions (frozen r3)")
    say("E0: $(gates ? "HIT" : "N/A (dry run, gates not run)") (GH-1..GH-4 PASS, NC-H1..NC-H5 recorded as failing, $(NJ)/$(NJ) valid, finite, $(NJ)/$(NJ) deterministic, censored_count reported)")
    e1 = dl[(:env_depl, :ORACLE_THR_1, :ALWAYS_FORAGE)].mean
    say("E1: $(0.0 < e1 < 30.0 ? "HIT" : "MISS") (env_depl mean Δlife(ORACLE_THR_1 vs ALWAYS_FORAGE) = $(g6(e1)); predicted 0 < Δ < 30)")
    e2k = [k for k in 1:5 if dl[(:env_depl, THR_ARMS[k], :BEST_FIXED)].mean >= 10.0 && dl[(:env_depl, THR_ARMS[k], :BEST_FIXED)].npos >= 6]
    say("E2: $(isempty(e2k) ? "MISS" : "HIT") (env_depl k with mean Δlife vs BEST_FIXED >= 10 and pos >= 6/8: $(e2k); per k: " *
        join(["k=$k $(g6(dl[(:env_depl, THR_ARMS[k], :BEST_FIXED)].mean)) pos=$(dl[(:env_depl, THR_ARMS[k], :BEST_FIXED)].npos)" for k in 1:5], ", ") * ")")
    e3 = dl[(:env_depl, :ZERO_MCOST_REF, :ALWAYS_FORAGE)].mean
    say("E3: $(e3 > 0.0 ? "HIT" : "MISS") (env_depl mean Δlife(ZERO_MCOST_REF vs ALWAYS_FORAGE) = $(g6(e3)); predicted > 0; KC / FORGET breakdown above)")
    stop = all(env -> all(k -> dl[(env, THR_ARMS[k], :BEST_FIXED)].mean <= 0.0, 1:5), (:env_depl, :env_depl_hard))
    gate = !isempty(e2k) ? "PROCEED" : stop ? "STOP_REDESIGN" : "HOLD_UNCERTAIN"
    say("stage1_gate: $gate")
    say("\n# run digests (env seed arm run_digest)")
    for j in jobs; say("$(j[2]) $(j[1]) $(j[3]) $(R[(j[2], j[1], j[3])].run_digest)"); end
    write(outpath, take!(io))
end

function main_smoke()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); println(io, s))
    frozen92_0(); say("S92-0 smoke (spec r3, test seeds 929001..929004 only). phenomenal_claim = :not_certified")
    say("frozen92_0: OK")
    t = time()
    g1 = gate_gh1(); say("GH-1 PASS $(g1)")
    g2 = gate_gh2(); say("GH-2 PASS $(g2)")
    g3 = gate_gh3(); say("GH-3 PASS $(g3)")
    g4 = gate_gh4(); say("GH-4 PASS $(g4)")
    kg = check_kc_per_step_guards(); say("KC-guard PASS (synthetic records, alive_steps == 0 throws in kc_per_step_checked and pooled_kc_per_step_checked) $(kg)")
    for p in SCRIPTS92; say("script_sha256 $(filesha(p))  $p"); end
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t, Threads.nthreads()))
    write(joinpath(OUT92, "smoke.out"), take!(io))
end

if abspath(PROGRAM_FILE) == @__FILE__
    mode = isempty(ARGS) ? "smoke" : ARGS[1]
    mode == "smoke" ? main_smoke() : mode == "run" ? main_run() : error("usage: s92_0_run.jl [smoke|run]")
end
