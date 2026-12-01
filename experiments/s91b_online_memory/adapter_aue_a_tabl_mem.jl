# S91b adapter (discussion/specs/S91b-draft-online-memory.md r2 §2-§3, S91B-1..S91B-3): OneLife{LawL2} (core/one_life.jl) +
# the online learner TabL(FGT) (skill layer K; experiments/s72_open/s72.jl:13,96-116, c0r_dev/lib.jl:29-30 constants) + the
# [memory] core experiments/s90_l2l_trm/mem_core.jl (fragment layer M), as a two-phase species of the unchanged
# experiments/s91_aue_memory/bed_mem.jl. core/, bed_mem.jl and mem_core.jl are included / copied from source text, never changed.
# As S91a: core/circuit.jl's step! and one_life.jl's _live are copied from their source text with ONE draw hook added;
# the hook receives `old` (the previous-step receptor vector st.active), never `nw` (nw: negative control NC-M3 only).
# Phase 1: OneLife step + TabL prediction (before Y_t) + memory read (M unchanged) + TabL update on drawn steps (also on the
# dying step; M never passed) + read-only sequential replay of the port saturation (one_life.jl:57-75);
# Phase 2: R1 write candidate + prepaid upkeep settlement (writes only w.B, w.port, M), as S91a.
# Negative-control flags (inject_*) default to false / :none; production paths never set them.
# phenomenal_claim = :not_certified (fixed).

isdefined(Main, :LabCore) || Base.include(Main, normpath(joinpath(@__DIR__, "..", "..", "core", "LabCore.jl")))
isdefined(Main, :AUESeamBed) || Base.include(Main, normpath(joinpath(@__DIR__, "..", "s91_aue_memory", "bed_mem.jl")))

module AdapterAUEATabLMem

using SHA
import Main.LabCore
using ..AUESeamBed

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
include(joinpath(LAB, "core", "one_life.jl"))
include(joinpath(LAB, "experiments", "s90_l2l_trm", "mem_core.jl"))
using .S90MemCore

export AUEATabLMemAdapter, AUEATabLMemState, PendingWrite, StepRec, NOPENDING, NOREC, TabL,
       make_s91b_initial_state, make_s91b_inputs, capacity_spec_text, capacity_bytes, CAPACITIES,
       ctx_key_s91b, rand_u64_stream, env_drive, life_digest, MAPPING_SPEC, MAPPING_SPEC_HASH, OPS_PRED_WORST,
       OpCount, ops_total, predict_c, pi_u4_c, update_c, pred_bytes, tab_idx, sat_seq!, port_sat_replay,
       LAMBDA, ALPHA_R1, LO, HI

# ---------------------------------------------------------------- mapping spec (species_aue_a_tabl_mem.toml mapping_spec_hash)
const MAPPING_SPEC = "S91b mapping r2: ctx_key(old, exp_step) = (exp_step == 0) ? UInt64(64) : sum(UInt64(old[R1IDX[i]]) << (i-1) for i in 1:6), " *
    "R1IDX = (1,2,3,4,7,8), old = previous-step receptor vector st.active in the b.perm body frame (never nw); " *
    "action coord {1,2} = patch motors b.patch; Y_t = (y[a] > 0); " *
    "TabL(FGT): LAMBDA = 1 - 1/2000, ALPHA_R1 = 1, clip [1/200, 199/200], tab_idx(k, a) = 2k + a, " *
    "p_f32[a] = Float32(clamp((rn1[idx] + ALPHA_R1 * (n1[a] + 1) / (n[a] + 2)) / (rn[idx] + ALPHA_R1), LO, HI)) before Y_t, " *
    "update on drawn steps only (decay all 264 by LAMBDA ascending, then n[a] += 1, n1[a] += Y, rn[idx] += 1, rn1[idx] += Y; M never read); " *
    "draw u = Float64(rand_u64 >> 11) * 2.0^-53, pis = pi_u4(p1::Float32, p2::Float32), a = (u < Float64(pis[1])) ? 1 : 2 (strict <)"
const MAPPING_SPEC_HASH = bytes2hex(sha256(MAPPING_SPEC))

# ---------------------------------------------------------------- step_s91b! / _live_s91b (source copies with the draw hook)
function rep1(f, anchor, new)
    n = length(findall(anchor, f)); n == 1 || error("anchor occurs $n times: $anchor")
    return replace(f, anchor => new)
end
function _aue_step_source(src, name::String, recv::String)
    i = findfirst("function step!(st::CState, b::Circuit, y;", src); i === nothing && error("anchor: function step!")
    j = findnext("\nend\n", src, i[1]); j === nothing && error("anchor: end")
    f = src[i[1]:j[end]]
    f = rep1(f, "function step!(st::CState, b::Circuit, y;", "function $name(st::CState, b::Circuit, y;")
    f = rep1(f, "rest_off = false, body_flag = nothing)", "rest_off = false, body_flag = nothing, draw = nothing)")
    a = "        for m in cand; m != win && (nw[m] = false); end\n"
    f = rep1(f, a, """
        if draw !== nothing
            dcs = cand
            if idle_first; didl = [m for m in cand if now - st.lastM[m] > FORGET]; isempty(didl) || (dcs = didl); end
            win = draw(cand, dcs, win, key, b, conf, habit, total, y, $recv)
        end
""" * a)
    return f
end
const _CIRCUIT_SRC = read(joinpath(LAB, "core", "circuit.jl"), String)
Core.eval(LabCore, Meta.parse(_aue_step_source(_CIRCUIT_SRC, "step_s91b!", "old")))
Core.eval(LabCore, Meta.parse(_aue_step_source(_CIRCUIT_SRC, "step_s91b_leak!", "nw")))   # NC-M3 only

function _live_source(name::String, stepname::String)
    src = read(joinpath(LAB, "core", "one_life.jl"), String)
    i = findfirst("function _live(s::OneLife{L}, g,", src); i === nothing && error("anchor: _live")
    j = findnext("\nend\n", src, i[1]); f = src[i[1]:j[end]]
    f = rep1(f, "function _live(s::OneLife{L}, g,", "function $name(draw, s::OneLife{L}, g,")
    f = rep1(f, "out = step!(circuit, b, [y[1], y[2], 0.0]; noise = noise,", "out = LabCore.$stepname(circuit, b, [y[1], y[2], 0.0]; draw = draw, noise = noise,")
    return f
end
Core.eval(@__MODULE__, Meta.parse(_live_source("_live_s91b", "step_s91b!")))
Core.eval(@__MODULE__, Meta.parse(_live_source("_live_s91b_leak", "step_s91b_leak!")))

# ---------------------------------------------------------------- TabL(FGT) (spec §3.1; S72 constants, unchanged)
const LAMBDA = 1.0 - 1.0 / 2000.0
const ALPHA_R1 = 1.0
const LO = 1.0 / 200.0
const HI = 199.0 / 200.0
const NCTX = 65
const NTAB = 2 * NCTX           # 130 = 65 ctx x 2 act
struct TabL
    n::Vector{Float64}          # length 2
    n1::Vector{Float64}         # length 2
    rn::Vector{Float64}         # length 130
    rn1::Vector{Float64}        # length 130
    lam::Float64
end
TabL() = TabL(zeros(2), zeros(2), zeros(NTAB), zeros(NTAB), LAMBDA)
tab_idx(k::UInt64, a::Int) = 2 * Int(k) + a
# tag UInt8(2) + LE lam + LE n[1..2], n1[1..2], rn[1..130], rn1[1..130] (1 + 8 + 8 * 264 = 2121 bytes)
function pred_bytes(t::TabL)
    (length(t.n) == 2 && length(t.n1) == 2 && length(t.rn) == NTAB && length(t.rn1) == NTAB) || error("TabL: wrong lengths")
    io = IOBuffer(); write(io, UInt8(2)); write(io, htol(t.lam))
    for v in (t.n, t.n1, t.rn, t.rn1), x in v; write(io, htol(x)); end
    return take!(io)
end

# Counted primitive operations of one drawn step, by component (spec §2): ctx_key 16 (OPS_CTX_KEY); predict 12 per action
# (index 2, rate 3, raw 4, clamp 2, Float32 1) = 24; pi_u4 = add 1, zero test 1 (zero branch ends here: 2), else divisions 2,
# multiplications 2, additions 2 (8); draw = shift, conversion, multiplication of u, Float64(pi1), strict < (5);
# update = lam < 1 test 1, decay 264, outcome select 1, index 2, additions 4 (272). Drawn step 325 (zero branch 319); a step
# without a draw costs 0. Checked against OPS_PRED_WORST every drawn step. The counted forms are the only implementation.
const OPS_PRED_WORST = 1024
mutable struct OpCount; ctx::Int; predict::Int; pi::Int; draw::Int; update::Int; end
OpCount() = OpCount(0, 0, 0, 0, 0)
ops_total(c::OpCount) = c.ctx + c.predict + c.pi + c.draw + c.update

# Prediction (before Y_t): p_base64 (Float64 intermediate) and p_f32 = Float32(p_base64), explicit parentheses, no FMA.
function predict_c(t::TabL, k::UInt64, c::OpCount)
    c.predict += 2; i1 = 2 * Int(k) + 1
    c.predict += 3; r1 = (t.n1[1] + 1.0) / (t.n[1] + 2.0)
    c.predict += 4; w1 = (t.rn1[i1] + ALPHA_R1 * r1) / (t.rn[i1] + ALPHA_R1)
    c.predict += 2; b1 = clamp(w1, LO, HI)
    c.predict += 1; f1 = Float32(b1)
    c.predict += 2; i2 = 2 * Int(k) + 2
    c.predict += 3; r2 = (t.n1[2] + 1.0) / (t.n[2] + 2.0)
    c.predict += 4; w2 = (t.rn1[i2] + ALPHA_R1 * r2) / (t.rn[i2] + ALPHA_R1)
    c.predict += 2; b2 = clamp(w2, LO, HI)
    c.predict += 1; f2 = Float32(b2)
    (isfinite(b1) && isfinite(b2) && isfinite(f1) && isfinite(f2)) || error("TabL prediction not finite ($b1, $b2) at key $k")
    return (f1, f2, b1, b2)
end
function pi_u4_c(p1::Float32, p2::Float32, c::OpCount)
    c.pi += 1; denom = p1 + p2
    c.pi += 1; denom == 0.0f0 && return (0.5f0, 0.5f0)
    c.pi += 2; q1 = p1 / denom; q2 = p2 / denom
    c.pi += 2; m1 = 0.75f0 * q1; m2 = 0.75f0 * q2
    c.pi += 2; return (0.125f0 + m1, 0.125f0 + m2)
end
# Update (drawn steps only): a new TabL; arguments (t, k, a_t, Y_t) only (M is never passed).
function update_c(t::TabL, k::UInt64, a::Int, Y::Bool, c::OpCount)
    n = copy(t.n); n1 = copy(t.n1); rn = copy(t.rn); rn1 = copy(t.rn1); lam = t.lam
    c.update += 1
    if lam < 1.0
        c.update += 2 * 2 + 2 * NTAB
        for i in 1:2; n[i] = n[i] * lam; end
        for i in 1:2; n1[i] = n1[i] * lam; end
        for i in 1:NTAB; rn[i] = rn[i] * lam; end
        for i in 1:NTAB; rn1[i] = rn1[i] * lam; end
    end
    c.update += 1; yval = Y ? 1.0 : 0.0
    c.update += 2; idx = 2 * Int(k) + a
    c.update += 4; n[a] += 1.0; n1[a] += yval; rn[idx] += 1.0; rn1[idx] += yval
    return TabL(n, n1, rn, rn1, lam)
end

# ---------------------------------------------------------------- ctx_key (spec §3.2, exp_step == 0 -> 64)
const R1IDX = (1, 2, 3, 4, 7, 8)
function ctx_key_s91b(old::AbstractVector{Bool}, exp_step::Integer)::UInt64
    exp_step == 0 && return UInt64(64)
    k = UInt64(0)
    for i in 1:6
        old[R1IDX[i]] && (k |= UInt64(1) << (i - 1))
    end
    return k
end

# ---------------------------------------------------------------- sequential port saturation replay (spec §3.2.4, read only)
# k = 1 then k = 2 on ONE port, in the order of one_life.jl:72-75; returns (pool, over, sat). `over` is pool - 50 U (any sign).
function sat_seq!(p::Port, pool::Vector{Float64}, g, U::Float64)
    over = [0.0, 0.0]; sat = [false, false]
    for k in 1:2
        pool[k] += LabCore.port_take!(p, Float64(g[k]) * U)
        ov = pool[k] - 50 * U
        sat[k] = ov > 0.0
        over[k] = ov
        if ov > 0.0
            pool[k] -= ov
            LabCore.port_give!(p, ov)
        end
    end
    return (pool, over, sat)
end
# The port after the KC and MCOST payments (one_life.jl:57-71, same operations and order) on a copy of the pre-step port, the
# pools after the harvest, then sat_seq!. life = the state before _live, nl = after (circuit q / sg after the circuit step).
function port_sat_replay(life::OneLife, nl::OneLife, pool_pre::Vector{Float64}, d, acts, g; U = 0.02, MCOST = 0.004, KC = 0.002)
    w = life.w
    body = [i for i in eachindex(w.C) if w.C[i] != 0]
    Bc = copy(w.B); p = deepcopy(w.port); pool = copy(pool_pre)
    q = nl.circuit.q; sg = nl.circuit.sg
    nk = count(k -> q[k] >= 1 || sg[k] >= 1, eachindex(q))
    cost = KC * nk; paid = 0.0
    for i in body; m = min(Bc[i], cost / length(body)); Bc[i] -= m; paid += m; end
    LabCore.port_give!(p, paid)
    if !isempty(acts)
        for k in 1:2
            if d[k] > 0
                take = min(pool[k], d[k] * U); pool[k] -= take
            end
        end
        cost = MCOST * length(acts); paid = 0.0
        for i in body; m = min(Bc[i], cost / length(body)); Bc[i] -= m; paid += m; end
        LabCore.port_give!(p, paid)
    end
    return sat_seq!(p, pool, g, U)
end

# ---------------------------------------------------------------- state
struct PendingWrite
    drawn::Bool
    k::UInt64
    a::Int
    Y_t::Bool
    p_pre::Float32
    p_base::Float32               # = p_f32[a_t] (TabL, before Y_t)
    remaining_ops::Int
end
const NOPENDING = PendingWrite(false, UInt64(0), 0, false, 0.0f0, 0.0f0, 0)

# Read-only record of the last Phase 1 (statistics; part of digest_excl_settle).
struct StepRec
    drawn::Bool
    k::UInt64
    a::Int                 # executed patch (route_det: the DET winner's patch)
    a_draw::Int            # drawn patch (production: a_t === a_draw === a_exec)
    det_patch::Int
    Y_t::Bool              # y[a_draw] > 0
    take::Float64          # harvest of the executed patch a this step (drawn steps)
    take1::Float64; take2::Float64   # harvest of patch 1 / 2 this step (every alive step, drawn or not)
    take_all::Float64      # take1 + take2
    y1::Float64; y2::Float64
    p1_base::Float32; p2_base::Float32         # p_f32 (TabL, before Y_t)
    p1_base64::Float64; p2_base64::Float64     # p_base64 (Float64 intermediate)
    p1::Float32; p2::Float32                   # after the memory read (R-MID on a hit)
    pi1::Float32; pi2::Float32
    u::Float64
    hit1::Bool; hit2::Bool
    ops_ctx::Int; ops_predict::Int; ops_pi::Int; ops_draw::Int; ops_update::Int
    ops_pred::Int
    read_ops::Int
    live_exec::Bool        # alive at the step head and _live executed (including the dying step)
    sat1::Bool; sat2::Bool # over_k > 0.0 in the sequential replay
    over1::Float64; over2::Float64
    pool1r::Float64; pool2r::Float64           # replayed pools (= nl.pool, checked)
end
const NOREC = StepRec(false, UInt64(0), 0, 0, 0, false, 0.0, 0.0, 0.0, 0.0, NaN, NaN, NaN32, NaN32, NaN, NaN, NaN32, NaN32, NaN32, NaN32, NaN,
                      false, false, 0, 0, 0, 0, 0, 0, 0, false, false, false, NaN, NaN, NaN, NaN)

struct AUEATabLMemState
    life::OneLife{LawL2}
    pred::TabL
    M::MemoryState
    cfg::MemoryConfig
    exp_step::Int
    pending_write::PendingWrite
    last_rec::StepRec
end

# ---------------------------------------------------------------- capacities and the species spec text
const CAPACITIES = (:C0_B8, :C0_B9, :C1, :C2, :C130)
const _CAP_BYTES = Dict(:C0_B8 => 8, :C0_B9 => 9, :C1 => 24, :C2 => 40, :C130 => 2088)
capacity_bytes(c::Symbol) = _CAP_BYTES[c]
const SPEC_PATH = joinpath(@__DIR__, "species_aue_a_tabl_mem.toml")

# The species text of a capacity: the default text with the reserved_bytes and max_read_ops_per_step lines rewritten.
function capacity_spec_text(c::Symbol; path::AbstractString = SPEC_PATH)
    B = capacity_bytes(c); C = fld(B - 8, 16)
    src = read(path, String)
    src = rep1(src, "\nreserved_bytes = 40\n", "\nreserved_bytes = $B\n")
    src = rep1(src, "\nmax_read_ops_per_step = 24\n", "\nmax_read_ops_per_step = $(OPS_MEM_READ_WORST(C))\n")
    return src
end

struct AUEATabLMemAdapter <: AbstractSpeciesAdapter
    spec::SpeciesSpec
    cfg::MemoryConfig
    capacity::Symbol
    organ_type::String
    route_det::Bool                 # NC-M5: records the draw, acts as DET
    inject_leak_nw::Bool            # NC-M3: the hook (ctx_key, TabL) receives nw instead of old
    inject_c0_ctx::Bool             # NC-M1b: a memory read charged on C_spec == 0
    inject_c0b9_surplus::Bool       # NC-M1a: surplus byte of the memory bytes non-zero
    inject_fake_paid::Bool          # NC-M2a: settlement on a copy of the cell balances (cells untouched), port credited, payment reported
    inject_fake_port_delta::Bool    # NC-M2b: cells debited, port untouched, port delta reported
    inject_scalar_inflate::Bool     # NC-M2c: memory_upkeep_paid + 1.0 reported
    inject_free_hold::Bool          # NC-M4: non-drawn steps keep the memory without settlement
    inject_false_death::Bool        # NC-M6: is_alive reports false
    inject_phase2_tamper::Bool      # NC-M7a (circuit): Phase 2 writes the circuit
    inject_phase2_tabl::Bool        # NC-M7a (TabL): Phase 2 writes a TabL array
    inject_pending_tamper::Bool     # NC-M7b: Phase 2 rewrites pending_write.a
    inject_phase1_write::Bool       # NC-M8: Phase 1 writes M
    inject_m_to_k_leak::Bool        # NC-M9: Phase 1 mixes the content of M into the updated TabL
    inject_leak_amount::Float64     # GB-M2 leak: matter removed from a body cell after settlement
    inject_outflow_tamper::Symbol   # GB-M3: Phase 2 adds to w.port.outflow on a dead step (:dead) / a settling step (:live)
end

function AUEATabLMemAdapter(capacity::Symbol = :C2; spec_text::Union{Nothing,String} = nothing,
                            organ_type::String = "L2_circuit_bin3_tabl_fgt_mem",
                            route_det::Bool = false, inject_leak_nw::Bool = false, inject_c0_ctx::Bool = false,
                            inject_c0b9_surplus::Bool = false, inject_fake_paid::Bool = false, inject_fake_port_delta::Bool = false,
                            inject_scalar_inflate::Bool = false, inject_free_hold::Bool = false, inject_false_death::Bool = false,
                            inject_phase2_tamper::Bool = false, inject_phase2_tabl::Bool = false, inject_pending_tamper::Bool = false,
                            inject_phase1_write::Bool = false, inject_m_to_k_leak::Bool = false,
                            inject_leak_amount::Float64 = 0.0, inject_outflow_tamper::Symbol = :none)
    inject_outflow_tamper in (:none, :dead, :live) || error("inject_outflow_tamper must be :none, :dead or :live")
    spec = load_species_spec_text(spec_text === nothing ? capacity_spec_text(capacity) : spec_text)
    spec.has_memory || error("species spec has no [memory]")
    spec.mapping_spec_hash == MAPPING_SPEC_HASH || error("mapping_spec_hash != SHA-256(MAPPING_SPEC)")
    cfg = load_memory_config(reserved_bytes = spec.memory_reserved_bytes, header_bytes = spec.memory_header_bytes,
                             slot_bytes = spec.memory_slot_bytes, upkeep_rate_per_slot = spec.memory_upkeep_rate,
                             max_body_cells = spec.memory_max_body_cells, max_read_ops_per_step = spec.memory_max_read_ops,
                             B_max = spec.budget_per_step, ops_trm_min = OPS_PRED_WORST)
    cfg.C == spec.memory_c_spec || error("C_spec mismatch between bed and memory core")
    OPS_MEM_MANDATORY(cfg) + OPS_MEM_WRITE_WORST(cfg) + OPS_PRED_WORST <= spec.budget_per_step ||
        error("per-step budget below the worst-case reservation")
    AUEATabLMemAdapter(spec, cfg, capacity, organ_type, route_det, inject_leak_nw, inject_c0_ctx, inject_c0b9_surplus,
                       inject_fake_paid, inject_fake_port_delta, inject_scalar_inflate, inject_free_hold, inject_false_death,
                       inject_phase2_tamper, inject_phase2_tabl, inject_pending_tamper, inject_phase1_write, inject_m_to_k_leak,
                       inject_leak_amount, inject_outflow_tamper)
end

AUESeamBed.species_spec(a::AUEATabLMemAdapter) = a.spec
AUESeamBed.uses_two_phase_memory(::AUEATabLMemAdapter) = true
AUESeamBed.is_run_invalid_exception(::AUEATabLMemAdapter, e) = e isa InvalidResourceError

# ---------------------------------------------------------------- initial state (spec §3.2)
function make_s91b_initial_state(seed::Integer, cfg::MemoryConfig)::AUEATabLMemState
    life = onelife_birth(seed, LawL2)
    for g in LabCore.BO_CUR
        life, err = onelife_step(life, Int.(g))
        err && error("BO_CUR drive rejected")
    end
    return AUEATabLMemState(life, TabL(), MemoryState(), cfg, 0, NOPENDING, NOREC)
end
make_s91b_initial_state(seed::Integer, a::AUEATabLMemAdapter) = make_s91b_initial_state(seed, a.cfg)

# ---------------------------------------------------------------- environments and rand_u64 (spec §4)
function env_drive(env::Symbol, s::Integer)::Tuple{Int,Int}
    if env === :env_stat
        g = Int.(LabCore.bo_season(s)); return (g[1], g[2])
    elseif env === :env_rev
        g = Int.(LabCore.bo_season(s)); return s < 2000 ? (g[1], g[2]) : (g[2], g[1])
    elseif env === :env_depl
        c = (s % 200) + 1
        return c <= 60 ? (2, 1) : c <= 120 ? (1, 2) : (0, 0)
    elseif env === :env_dwell
        s < 2000 && return ((s ÷ 200) % 2 == 0) ? (5, 0) : (0, 5)
        return (((s - 2000) ÷ 5) % 2 == 0) ? (5, 0) : (0, 5)
    end
    error("unknown environment $env")
end
function rand_u64_stream(seed::Integer, steps::Integer)::Vector{UInt64}
    rng = LabCore.Mulberry(seed + 100_000)
    out = Vector{UInt64}(undef, steps)
    for s in 1:steps
        u1 = UInt32(trunc(UInt64, rng() * 4294967296.0))
        u2 = UInt32(trunc(UInt64, rng() * 4294967296.0))
        out[s] = (UInt64(u1) << 32) | UInt64(u2)
    end
    return out
end
function make_s91b_inputs(seed::Integer, env::Symbol, steps::Integer)::Vector{StampedInput}
    ru = rand_u64_stream(seed, steps)
    [StampedInput(s, Dict{String,Any}("g1" => env_drive(env, s)[1], "g2" => env_drive(env, s)[2], "rand_u64" => ru[s+1]))
     for s in 0:steps-1]
end

# ---------------------------------------------------------------- digests (little-endian canonical bytes)
function _rec_bytes(io::IO, r::StepRec)
    for f in fieldnames(StepRec)
        v = getfield(r, f)
        v isa Bool ? write(io, UInt8(v)) : write(io, htol(v))
    end
end
function _pw_bytes(io::IO, p::PendingWrite)
    write(io, UInt8(p.drawn)); write(io, htol(p.k)); write(io, htol(Int64(p.a))); write(io, UInt8(p.Y_t))
    write(io, htol(p.p_pre)); write(io, htol(p.p_base)); write(io, htol(Int64(p.remaining_ops)))
end
function _tail_bytes(io::IO, st::AUEATabLMemState)
    write(io, pred_bytes(st.pred)); write(io, htol(Int64(st.exp_step))); _pw_bytes(io, st.pending_write); _rec_bytes(io, st.last_rec)
    write(io, htol(Int64(st.cfg.B)))
end
# Every component except the Phase 2 write set {w.B at body cells, w.port.reservoir, w.port.outflow, M}.
# The bytes are those of onelife_encode on a copy whose body-cell B, port.reservoir and port.outflow are 0.0, written without the copy.
function _enc_fields(io::IO, x, subst)
    for f in fieldnames(typeof(x))
        v = haskey(subst, f) ? subst[f] : getfield(x, f)
        if Nothing <: fieldtype(typeof(x), f)
            v === nothing ? write(io, 0x00) : (write(io, 0x01); _enc(io, v))
        else
            _enc(io, v)
        end
    end
end
function AUESeamBed.digest_excl_settle(::AUEATabLMemAdapter, st::AUEATabLMemState)::String
    w = st.life.w
    Bz = copy(w.B); for i in eachindex(w.C); w.C[i] != 0 && (Bz[i] = 0.0); end
    p = w.port
    pz = Port(0.0, p.scale, p.unit, p.inflow, 0.0)
    io = IOBuffer()
    for f in fieldnames(OneLife{LawL2})
        v = getfield(st.life, f)
        if f === :w
            _enc_fields(io, w, Dict{Symbol,Any}(:B => Bz, :port => pz))
        elseif Nothing <: fieldtype(OneLife{LawL2}, f)
            v === nothing ? write(io, 0x00) : (write(io, 0x01); _enc(io, v))
        else
            _enc(io, v)
        end
    end
    _tail_bytes(io, st)
    bytes2hex(sha256(take!(io)))
end
# Reference form (deep copy, used by the self-test to check the fast form above byte for byte).
function _excl_bytes_ref(st::AUEATabLMemState)
    c = deepcopy(st.life)
    for i in eachindex(c.w.C); c.w.C[i] != 0 && (c.w.B[i] = 0.0); end
    c.w.port.reservoir = 0.0; c.w.port.outflow = 0.0
    io = IOBuffer(); write(io, onelife_encode(c)); _tail_bytes(io, st)
    bytes2hex(sha256(take!(io)))
end
# The full state: the life (with w.B and w.port), the tail of digest_excl_settle, and the fixed-length memory bytes.
function AUESeamBed.state_digest(a::AUEATabLMemAdapter, st::AUEATabLMemState)::String
    io = IOBuffer(); write(io, onelife_encode(st.life)); _tail_bytes(io, st); write(io, AUESeamBed.memory_bytes(a, st))
    bytes2hex(sha256(take!(io)))
end
# The life and the learner only (memory bytes excluded; GB-M1 comparison with the memoryless baseline).
life_digest(st::AUEATabLMemState) = bytes2hex(sha256(vcat(onelife_encode(st.life), pred_bytes(st.pred))))

function AUESeamBed.memory_bytes(a::AUEATabLMemAdapter, st::AUEATabLMemState)::Vector{UInt8}
    m = serialize_memory(st.cfg, st.M)
    (a.inject_c0b9_surplus && length(m) > st.cfg.H + st.cfg.C * st.cfg.s) && (m[end] = 0x01)
    return m
end
AUESeamBed.is_alive(a::AUEATabLMemAdapter, st::AUEATabLMemState) = a.inject_false_death ? false : (!st.life.dead && !_empty_body(st.life))
AUESeamBed.body_cell_ids(::AUEATabLMemAdapter, st::AUEATabLMemState) = [i for i in eachindex(st.life.w.C) if st.life.w.C[i] != 0]
AUESeamBed.body_balances(a::AUEATabLMemAdapter, st::AUEATabLMemState) = st.life.w.B[AUESeamBed.body_cell_ids(a, st)]
AUESeamBed.port_balance(::AUEATabLMemAdapter, st::AUEATabLMemState) = st.life.w.port.reservoir
AUESeamBed.port_outflow(::AUEATabLMemAdapter, st::AUEATabLMemState) = st.life.w.port.outflow
# Exact sum (2400-bit, explicit precision; the global default is never changed here, see bed_mem.jl) rounded once to Float64,
# so that the reported total is monotone in the exact total.
_bf(x) = BigFloat(x; precision = BIGPREC)
function _pk(x::BigFloat)
    (precision(x) == BIGPREC && bigprec_ok()) || throw(MemoryAccountingViolation("BigFloat precision $(precision(x)) != $(BIGPREC) (precision downgraded)"))
    return x
end
function _exact_sum(xs)
    s = _pk(_bf(0))
    for x in xs; s = _pk(s + _pk(_bf(x))); end
    return s
end
function AUESeamBed.total_matter(::AUEATabLMemAdapter, st::AUEATabLMemState)::Float64
    w = st.life.w
    return Float64(_exact_sum(Iterators.flatten(((w.port.reservoir,), (v for i in eachindex(w.A) for v in (w.A[i], w.B[i]))))))
end
body_R(life::OneLife) = (w = life.w; sum((w.B[i] for i in eachindex(w.C) if w.C[i] != 0); init = 0.0))

# ---------------------------------------------------------------- Phase 1 (spec §3.2; M is not changed)
mutable struct _Box
    rec::StepRec
end

# test hooks: a given u (u_override) in place of the rand_u64 conversion; given (p1, p2) fed to pi_u4 (p_override, the zero
# branch fixture of GB-M1 only)
_make_draw(box::_Box, ad::AUEATabLMemAdapter, st::AUEATabLMemState, u::Float64; kw...) =
    _make_draw(box, ad, st, UInt64(0); u_override = u, kw...)
function _make_draw(box::_Box, ad::AUEATabLMemAdapter, st::AUEATabLMemState, ru::UInt64;
                    u_override::Union{Nothing,Float64} = nothing, p_override::Union{Nothing,Tuple{Float32,Float32}} = nothing)
    cfg = st.cfg
    return function (cand, cs, win, key, b, conf, habit, total, y, old)
        s = sort([m for m in cs if b.patch[m] <= 2]; by = m -> (b.patch[m], m))
        length(unique(b.patch[m] for m in s)) >= 2 || return win
        c = OpCount()
        k = ctx_key_s91b(old, st.exp_step); c.ctx += OPS_CTX_KEY
        p1f, p2f, p1b, p2b = predict_c(st.pred, k, c)
        rops = 0; h1 = h2 = false
        if cfg.C == 0
            p1, p2 = p1f, p2f
            ad.inject_c0_ctx && (rops = OPS_CTX_KEY)          # NC-M1b only: a memory read charged on C_spec == 0
        else
            p1, p2, rops, h1, h2 = read_memory_pair(cfg, st.M, () -> k, p1f, p2f)
        end
        p_override === nothing || ((p1, p2) = p_override)
        pis = pi_u4_c(p1, p2, c)
        u = u_override === nothing ? Float64(ru >> 11) * 2.0^-53 : u_override
        c.draw += 3                                  # u = Float64(rand_u64 >> 11) * 2^-53 (only on a drawn step)
        c.draw += 2; a = (u < Float64(pis[1])) ? 1 : 2
        ch = s[findfirst(m -> b.patch[m] == a, s)]
        ex = ad.route_det ? win : ch
        box.rec = StepRec(true, k, b.patch[ex], a, b.patch[win], y[a] > 0, 0.0, 0.0, 0.0, 0.0, Float64(y[1]), Float64(y[2]),
                          p1f, p2f, p1b, p2b, p1, p2, pis[1], pis[2], u, h1, h2, c.ctx, c.predict, c.pi, c.draw, 0,
                          ops_total(c), rops, false, false, false, NaN, NaN, NaN, NaN)
        return ex
    end
end

function _out(a::AUEATabLMemAdapter, st::AUEATabLMemState)
    acts = onelife_acts(st.life)
    DeclaredOutput(Dict{String,Any}("act_patch_1" => (1 in acts ? 1 : 0), "act_patch_2" => (2 in acts ? 1 : 0),
                                    "alive" => AUESeamBed.is_alive(a, st), "constituents" => count(!=(0), st.life.w.C)), a.organ_type)
end

# NC-M9 only: the kept memory content mixed into the TabL that Phase 1 returns.
function _m_to_k_leak(t::TabL, M::MemoryState)
    isempty(M.slots) && return t
    n1 = copy(t.n1)
    for x in M.slots; n1[1] += 1.0e-3 * (Float64(x.outcome) + 1.0); end
    return TabL(copy(t.n), n1, copy(t.rn), copy(t.rn1), t.lam)
end

function AUESeamBed.step_species_pre_settle(a::AUEATabLMemAdapter, st::AUEATabLMemState, si::StampedInput, budget::Budget)
    life = st.life
    g = (Int(si.ports["g1"]), Int(si.ports["g2"]))
    ru = UInt64(si.ports["rand_u64"])
    M = copy(st.M)
    if life.dead || _empty_body(life)
        nl = life.dead ? deepcopy(life) : _detect(life)
        mid = AUEATabLMemState(nl, st.pred, M, st.cfg, st.exp_step + 1, NOPENDING, NOREC)
        return (mid, _out(a, mid), StepCost(0, 0.0, 0.0, 0.0), nothing)
    end
    _drive_ok(g) || throw(ArgumentError("drive $g outside {0..5}^2"))
    box = _Box(NOREC)
    U = 0.02
    pool_pre = copy(life.pool)
    y = [min(5.0, floor(r / U + 1e-9)) for r in pool_pre]
    hook = _make_draw(box, a, st, ru)
    live = a.inject_leak_nw ? _live_s91b_leak : _live_s91b
    nl = Base.invokelatest(live, hook, life, g, U, 0.004, 0.002, :bin3, true, true, false)
    r = box.rec
    uc = OpCount()
    pred2 = r.drawn ? update_c(st.pred, r.k, r.a_draw, r.Y_t, uc) : st.pred     # drawn steps only (also on a dying step)
    a.inject_m_to_k_leak && (pred2 = _m_to_k_leak(pred2, st.M))                 # NC-M9 only
    # the harvest of every patch this step (drawn or not), recomputed read-only from the acting motors (same arithmetic as _live)
    acts = onelife_acts(nl)
    offer = [0.0, 0.0]; for p in acts; offer[p] = y[p]; end
    d = LabCore.allocate(offer)
    tk = [(!isempty(acts) && d[k] > 0) ? min(pool_pre[k], d[k] * U) : 0.0 for k in 1:2]
    pr, ov, sat = port_sat_replay(life, nl, pool_pre, d, acts, g)
    (pr[1] === nl.pool[1] && pr[2] === nl.pool[2]) ||
        error("saturation replay: pools $(pr) != the life's pools $(nl.pool) at step $(si.step)")
    pw = NOPENDING
    if !r.drawn
        r = StepRec(false, UInt64(0), 0, 0, 0, false, 0.0, tk[1], tk[2], tk[1] + tk[2], NaN, NaN, NaN32, NaN32, NaN, NaN, NaN32, NaN32,
                    NaN32, NaN32, NaN, false, false, 0, 0, 0, 0, 0, 0, 0, true, sat[1], sat[2], ov[1], ov[2], pr[1], pr[2])
    else
        ops_pred = r.ops_pred + uc.update
        ops_pred <= OPS_PRED_WORST || error("ops_pred $(ops_pred) > OPS_PRED_WORST")
        r = StepRec(r.drawn, r.k, r.a, r.a_draw, r.det_patch, r.Y_t, tk[r.a], tk[1], tk[2], tk[1] + tk[2], r.y1, r.y2, r.p1_base, r.p2_base,
                    r.p1_base64, r.p2_base64, r.p1, r.p2, r.pi1, r.pi2, r.u, r.hit1, r.hit2, r.ops_ctx, r.ops_predict, r.ops_pi, r.ops_draw,
                    uc.update, ops_pred, r.read_ops, true, sat[1], sat[2], ov[1], ov[2], pr[1], pr[2])
        if st.cfg.C > 0
            remaining = budget.ops_per_step - r.ops_pred - r.read_ops - OPS_MEM_SETTLE_WORST(st.cfg)
            p_pre = r.a_draw == 1 ? r.p1 : r.p2
            p_base = r.a_draw == 1 ? r.p1_base : r.p2_base
            pw = PendingWrite(true, r.k, r.a_draw, r.Y_t, p_pre, p_base, remaining)
        end
    end
    if a.inject_phase1_write && st.cfg.C > 0 && length(M.slots) < st.cfg.C &&
       !any(x -> x.ctx_key == UInt64(0xdead) && x.action == 0x01, M.slots)
        push!(M.slots, MemSlot(UInt64(0xdead), 0x01, 0x01))
    end
    mid = AUEATabLMemState(nl, pred2, M, st.cfg, st.exp_step + 1, pw, r)
    return (mid, _out(a, mid), StepCost(r.ops_pred + r.read_ops, 0.0, 0.0, 0.0), nothing)
end

# ---------------------------------------------------------------- Phase 2 (spec §3.2; writes only w.B, w.port, M; S91a)
function AUESeamBed.settle_species_memory!(a::AUEATabLMemAdapter, w::AUEATabLMemState, alive_post::Bool, ::Budget)
    cfg = w.cfg
    info = Dict{String,Any}()
    if !alive_post || cfg.C == 0
        a.inject_outflow_tamper === :dead && !alive_post && (w.life.w.port.outflow += 1.0)
        return (w, SettleCost(length(w.M.slots), Float64[], 0.0, 0.0, 0, 0, info))
    end
    pw = w.pending_write
    cand = copy(w.M)
    wops = 0
    if pw.drawn && pw.remaining_ops >= OPS_MEM_WRITE_WORST(cfg)
        wr = write_memory_candidate!(cfg, cand, pw.k, UInt8(pw.a), UInt8(pw.Y_t), pw.p_pre, pw.p_base; remaining_ops = pw.remaining_ops)
        wops = wr.ops
        info["write"] = wr
    end
    wl = w.life.w
    body_post = [i for i in eachindex(wl.C) if wl.C[i] != 0]
    if a.inject_free_hold && !pw.drawn
        w.M.slots = cand.slots
        info["settle"] = nothing
        return (w, SettleCost(length(w.M.slots), Float64[], 0.0, 0.0, 0, wops, info))
    end
    if a.inject_fake_paid
        Bc = copy(wl.B); p_ref = Ref(wl.port.reservoir)
        st = settle_upkeep!(cfg, w.M, Bc, body_post, p_ref; cand = cand)
        wl.port.reservoir = p_ref[]; wl.port.outflow += st.port_delta
    else
        p_ref = Ref(wl.port.reservoir)
        st = settle_upkeep!(cfg, w.M, wl.B, body_post, p_ref; cand = cand)
        if !a.inject_fake_port_delta
            wl.port.reservoir = p_ref[]
            wl.port.outflow += st.port_delta
        end
    end
    a.inject_leak_amount != 0.0 && (wl.B[body_post[1]] -= a.inject_leak_amount)
    a.inject_outflow_tamper === :live && (wl.port.outflow += 2.0^-20)
    info["settle"] = st
    slot_paid_lo = Float64[tr.paid_lo for tr in st.trace if tr.purchased]
    paid = Float64(_exact_sum(slot_paid_lo))
    a.inject_scalar_inflate && (paid += 1.0)
    out = w
    a.inject_phase2_tamper && (w.life.circuit.t += 1)
    a.inject_phase2_tabl && (w.pred.rn1[1] += 1.0)
    if a.inject_pending_tamper && pw.drawn
        p2 = PendingWrite(pw.drawn, pw.k, 3 - pw.a, pw.Y_t, pw.p_pre, pw.p_base, pw.remaining_ops)
        out = AUEATabLMemState(w.life, w.pred, w.M, w.cfg, w.exp_step, p2, w.last_rec)
    end
    return (out, SettleCost(length(w.M.slots), slot_paid_lo, paid, st.port_delta, st.ops, wops, info))
end

end # module AdapterAUEATabLMem
