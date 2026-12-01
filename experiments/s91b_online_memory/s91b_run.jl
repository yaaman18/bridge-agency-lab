# S91b run (discussion/specs/S91b-draft-online-memory.md r2 §4-§6; predictions frozen in predictions.toml / experiments/freeze-s91b.txt).
# smoke: the gates only (4-seam regression on the unchanged bed_mem.jl, GB-M0..GB-M6); no run metric and no E1-E3 is computed.
# run: frozen91b + out/neg_controls.out (14 NC, 7-file SHA-256) + all smoke gates, then 4 environments x 12 seeds x 5 capacities
# (4000 steps each, replay_from_audit checked), the P4 guards and E1-E3 to out/s91b.out. Not executed before the independent I-R.
# Fixtures and tests use only the test seeds 919201..919210; the outcome seeds 910201..910248 are read here only by GB-M0's two
# non-result checks (BO_CUR 800-step survival, rand_u64 value / lag-1 autocorrelation) and by run. No environment drive
# (env_stat / env_rev / env_depl / env_dwell) is executed on an outcome seed outside run.
# Includes experiments/onestep/onestep.jl (the memoryless _live_aue hook path of the GB-M1 reference), experiments/nesting_cpc_c/NestingCPCC.jl
# and experiments/aue_seam/adapter_aue_b.jl (4-seam regression) unchanged; the bed is experiments/s91_aue_memory/bed_mem.jl, unchanged.
# The GB-M1 / GB-M4 / GB-M6 TabL reference (RefTab) is written here independently of the adapter, in the text of s72.jl:96-116.
# Each gate is a function (gate_4seam, gate_gbm0 .. gate_gbm6) that throws on failure; neg_controls.jl calls them one by one.
# `inj` (a NamedTuple of AUEATabLMemAdapter keyword flags) is passed to every memory adapter a gate builds (negative controls only).
# Sums of run metrics are left-associative Float64 folds in ascending seed / step / key order; a non-finite metric aborts.
# phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 8 experiments/s91b_online_memory/s91b_run.jl [smoke|run]

using SHA
using Printf

const S91B = @__DIR__
const LAB91 = normpath(joinpath(S91B, "..", ".."))
const BED_PATH = joinpath(LAB91, "experiments", "s91_aue_memory", "bed_mem.jl")
include(joinpath(LAB91, "experiments", "onestep", "onestep.jl"))           # Main: LabCore, one_life.jl, _live_aue
include(joinpath(LAB91, "experiments", "nesting_cpc_c", "NestingCPCC.jl"))
include(joinpath(S91B, "adapter_aue_a_tabl_mem.jl"))                       # bed_mem.jl as module AUESeamBed
include(joinpath(LAB91, "experiments", "aue_seam", "adapter_aue_b.jl"))
using .AUESeamBed
using .AdapterAUEB
import .AdapterAUEATabLMem as AM
const MC = AM.S90MemCore
const OUT91 = joinpath(S91B, "out"); mkpath(OUT91)

# ================================================================ frozen inputs (spec §1.5, GB-M0)
const FROZEN91B = [
    ("experiments/s91b_online_memory/predictions.toml", "360576185f97b345528c730545dbda14aef983f2291825fc376ef5ddfe85b8d3"),
    ("discussion/specs/S91b-draft-online-memory.md", "2642d387d453d72ba6dcb5a9b44c902ebd03491bb7ebe9d7cb874133ed5b608e"),
]
# the unchanged includes (spec §1.2): bed_mem.jl and mem_core.jl as recorded in the spec, core/one_life.jl as committed (11c771c)
const UNCHANGED91B = [
    ("experiments/s91_aue_memory/bed_mem.jl", "ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a"),
    ("experiments/s90_l2l_trm/mem_core.jl", "e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08"),
    ("core/one_life.jl", "c61c5a2152e47c9bb8555e4ed91e815255ebbf2560bf456d6faa1f9943fb6044"),
]
filesha(p) = bytes2hex(open(sha256, joinpath(LAB91, p)))

# experiments/freeze-s91b.txt: the raw readlines (no line dropped, blank lines included) are exactly the 2 lines "<sha256>  <path>"
# of FROZEN91B, in order; both files and the 3 unchanged includes match their SHA-256.
function freeze_lines_check(lines)
    length(lines) == length(FROZEN91B) || return "freeze-s91b.txt has $(length(lines)) lines, expected exactly $(length(FROZEN91B))"
    for (j, (l, (p, h))) in enumerate(zip(lines, FROZEN91B))
        l == "$h  $p" || return "freeze-s91b.txt line $j $(repr(l)) != the code constant for $p"
    end
    return nothing
end
function frozen91b()
    r = freeze_lines_check(readlines(joinpath(LAB91, "experiments", "freeze-s91b.txt"))); r === nothing || error("frozen91b: $r")
    for (p, h) in FROZEN91B
        filesha(p) == h || error("frozen91b: SHA-256 of $p is $(filesha(p)), frozen $h")
    end
    for (p, h) in UNCHANGED91B
        filesha(p) == h || error("frozen91b: SHA-256 of $p is $(filesha(p)), expected $h (unchanged include)")
    end
    return true
end

# ================================================================ seeds, environments, capacities (spec §4, §2)
const SEEDS91B = 910201:910248
const ENVS91B = ((:env_stat, 910201:910212), (:env_rev, 910213:910224), (:env_depl, 910225:910236), (:env_dwell, 910237:910248))
const SEEDS91A = 910101:910136
const MAIN_UNUSED = vcat(collect(1600:1617), collect(2860:2899))
const TEST_SEEDS = 919201:919210
const CAPS91 = AM.CAPACITIES                       # (:C0_B8, :C0_B9, :C1, :C2, :C130)
const FINCAPS91 = (:C1, :C2, :C130)
const STEPS91 = 4000
const K91 = 0.002
const U91 = 0.02
# frozen guard labels (predictions.toml [guards])
const T_SHIFT = 2000
const MIN_SUPPORT = 20
const MIN_SHIFT = 0.10
const SAT_MULT = 10

tseed(s) = (s in TEST_SEEDS) ? s : error("fixture seed $s outside the test block 919201..919210")
mkad(cap::Symbol; inj = NamedTuple(), kw...) = AM.AUEATabLMemAdapter(cap; inj..., kw...)
chk(c::Bool, msg) = c || error(msg)
function expect_throw(T::Type, f; want::Union{Nothing,String} = nothing)
    try
        f()
        return (false, "expected $T but succeeded")
    catch e
        e isa T || return (false, "expected $T, got $(typeof(e)): $(first(sprint(showerror, e), 300))")
        m = sprint(showerror, e)
        (want === nothing || occursin(want, m)) || return (false, "expected $T containing $(repr(want)), got: $(first(m, 300))")
        return (true, m)
    end
end
function rep1(f, anchor, new)
    n = length(findall(anchor, f)); n == 1 || error("anchor occurs $n times: $anchor")
    return replace(f, anchor => new)
end
# threaded map in index order; a job's error is rethrown unwrapped, the first failing index first (deterministic)
function tmap91(f, xs)
    out = Vector{Any}(undef, length(xs))
    Threads.@threads for i in eachindex(xs)
        out[i] = try; (true, f(xs[i])); catch e; (false, e); end
    end
    for o in out; o[1] || throw(o[2]); end
    return [o[2] for o in out]
end
g6(x) = @sprintf("%.6g", x)
gE(x) = @sprintf("%.3e", Float64(x))
mean0(v) = isempty(v) ? NaN : sum(v) / length(v)
# run metrics: left-associative Float64 fold in the given (ascending) order; a non-finite term or result aborts
function lsum(v)
    s = 0.0
    for x in v
        xf = Float64(x); isfinite(xf) || error("non-finite metric term $x")
        s = s + xf
    end
    isfinite(s) || error("non-finite metric sum")
    return s
end
lmean(v) = isempty(v) ? NaN : lsum(v) / length(v)

# ---- state helpers (fixtures: copies of a state with chosen fields rewritten; production paths never use them)
withmem(st::AM.AUEATabLMemState, slots; life = st.life, exp_step = st.exp_step) =
    AM.AUEATabLMemState(life, st.pred, MC.MemoryState(collect(MC.MemSlot, slots)), st.cfg, exp_step, AM.NOPENDING, AM.NOREC)
recap(st::AM.AUEATabLMemState, ad::AM.AUEATabLMemAdapter) = AM.AUEATabLMemState(st.life, st.pred, MC.MemoryState(), ad.cfg, st.exp_step, AM.NOPENDING, AM.NOREC)
withlife(st::AM.AUEATabLMemState, life) = AM.AUEATabLMemState(life, st.pred, st.M, st.cfg, st.exp_step, st.pending_write, st.last_rec)
function famine_life(life; Bv)                     # every body cell's bound matter set to Bv, all free matter removed
    c = deepcopy(life); w = c.w
    for i in eachindex(w.C); w.C[i] != 0 && (w.B[i] = Bv); end
    fill!(w.A, 0.0)
    return c
end
function lone_cell_life(life; Bv)                  # only the first body cell kept (balance Bv); the others die into free matter
    c = deepcopy(life); w = c.w; first = true
    for i in eachindex(w.C)
        w.C[i] == 0 && continue
        if first; w.B[i] = Bv; first = false; else; w.A[i] += w.B[i]; w.B[i] = 0.0; w.C[i] = 0; end
    end
    return c
end
function with_port(life, p::Float64)
    c = deepcopy(life); c.w.port.reservoir = p; return c
end
inputs_with(seed, steps; g = nothing) = (ru = AM.rand_u64_stream(seed, steps);
    [StampedInput(s, Dict{String,Any}("g1" => g[1], "g2" => g[2], "rand_u64" => ru[s+1])) for s in 0:steps-1])
replace_ru(si::StampedInput, ru::UInt64) = StampedInput(si.step, Dict{String,Any}("g1" => si.ports["g1"], "g2" => si.ports["g2"], "rand_u64" => ru))
replace_g(si::StampedInput, g) = StampedInput(si.step, Dict{String,Any}("g1" => g[1], "g2" => g[2], "rand_u64" => si.ports["rand_u64"]))
u_of(ru::UInt64) = Float64(ru >> 11) * 2.0^-53
ru_of(u::Float64) = (k = u * 2.0^53; (isinteger(k) && 0 <= k < 2.0^53) || error("u = $u is not on the 53-bit draw grid"); UInt64(k) << 11)
memcount(m::Vector{UInt8}) = Int(UInt32(m[1]) | (UInt32(m[2]) << 8) | (UInt32(m[3]) << 16) | (UInt32(m[4]) << 24))
patch_motors(b) = (ms = [m for m in eachindex(b.names) if b.kind[m] == 'M' && b.patch[m] <= 2];
                   (ms[findfirst(m -> b.patch[m] == 1, ms)], ms[findfirst(m -> b.patch[m] == 2, ms)]))

# A run through the bed recording the state after every step and every Phase 2 report.
function bedrun(ad, id, st0, ins)
    states = Dict{Int,Any}(); sets = Dict{Int,Any}(); nset = Dict{Int,Int}()
    res = run_species!(ad, id, st0, ins; on_step = (s, st, d) -> (states[s] = st),
                       on_settle = (s, x) -> (sets[s] = x; nset[s] = get(nset, s, 0) + 1))
    return (res = res, states = states, sets = sets, nset = nset, st0 = st0)
end
before(r, s) = s == 0 ? r.st0 : r.states[s-1]

# ================================================================ independent TabL(FGT) reference (s72.jl:96-116 text)
# Not the adapter's code: S72's mutable learner with in-place broadcast decay, S72's integer literals, clip = clamp(p, LO, HI);
# its bytes are produced by explicit shifts (not htol / write).
mutable struct RefTab; n::Vector{Float64}; n1::Vector{Float64}; rn::Vector{Float64}; rn1::Vector{Float64}; lam::Float64; end
const REF_LAMBDA = 1 - 1 / 2000
const REF_ALPHA_R1 = 1.0
const REF_LO = 1 / 200; const REF_HI = 199 / 200
RefTab() = RefTab(zeros(2), zeros(2), zeros(130), zeros(130), REF_LAMBDA)
reftab(t::AM.TabL) = RefTab(copy(t.n), copy(t.n1), copy(t.rn), copy(t.rn1), t.lam)
ref_clip(p) = clamp(p, REF_LO, REF_HI)
ref_key(k::Integer, a::Integer) = 2 * Int(k) + Int(a)
function ref_predict(L, k::Integer, a::Integer)        # s72.jl predict_block, one (k, a)
    rate = (L.n1[a] + 1) / (L.n[a] + 2)
    return ref_clip((L.rn1[ref_key(k, a)] + REF_ALPHA_R1 * rate) / (L.rn[ref_key(k, a)] + REF_ALPHA_R1))
end
function ref_update!(L::RefTab, k::Integer, a::Integer, y::Bool)   # s72.jl update_block!, one (k, a, y)
    if L.lam < 1; L.n .*= L.lam; L.n1 .*= L.lam; L.rn .*= L.lam; L.rn1 .*= L.lam; end
    kk = ref_key(k, a)
    L.n[a] += 1; L.n1[a] += y; L.rn[kk] += 1; L.rn1[kk] += y
    return L
end
le8(x::Float64) = (u = reinterpret(UInt64, x); UInt8[UInt8((u >> (8 * i)) & 0xff) for i in 0:7])
function ref_pred_bytes(L)
    out = UInt8[0x02]; append!(out, le8(L.lam))
    for v in (L.n, L.n1, L.rn, L.rn1), x in v; append!(out, le8(x)); end
    return out
end
const R1IDX_S90 = (1, 2, 3, 4, 7, 8)
ref_ctx(old) = (k = UInt64(0); for i in 1:6; old[R1IDX_S90[i]] && (k += UInt64(1) << (i - 1)); end; k)

# Phase 2-only wrapper (GB-M2 fixtures): Phase 1 returns a copy of the state unchanged (no circuit step, no pending write), so the
# settlement runs on exactly the balances / port / memory of the fixture; every other hook is the memory adapter's.
struct P2Only <: AbstractSpeciesAdapter
    a::AM.AUEATabLMemAdapter
end
AUESeamBed.species_spec(p::P2Only) = species_spec(p.a)
AUESeamBed.uses_two_phase_memory(::P2Only) = true
AUESeamBed.is_run_invalid_exception(p::P2Only, e) = AUESeamBed.is_run_invalid_exception(p.a, e)
for f in (:state_digest, :is_alive, :body_cell_ids, :body_balances, :port_balance, :port_outflow, :total_matter, :memory_bytes, :digest_excl_settle)
    @eval AUESeamBed.$f(p::P2Only, st) = AUESeamBed.$f(p.a, st)
end
AUESeamBed.settle_species_memory!(p::P2Only, w, alive::Bool, b::Budget) = settle_species_memory!(p.a, w, alive, b)
function AUESeamBed.step_species_pre_settle(p::P2Only, st, si::StampedInput, ::Budget)
    mid = AM.AUEATabLMemState(deepcopy(st.life), st.pred, copy(st.M), st.cfg, st.exp_step + 1, AM.NOPENDING, st.last_rec)
    return (mid, AM._out(p.a, mid), StepCost(0, 0.0, 0.0, 0.0), nothing)
end

# Single-phase wrapper (4-seam negatives): the inner adapter's step with its output / cost rewritten.
struct WrapSingle <: AbstractSpeciesAdapter
    inner::AbstractSpeciesAdapter
    fout::Function
    fcost::Function
end
AUESeamBed.species_spec(w::WrapSingle) = species_spec(w.inner)
AUESeamBed.state_digest(w::WrapSingle, st) = state_digest(w.inner, st)
function AUESeamBed.step_species(w::WrapSingle, st, si::StampedInput, b::Budget)
    ns, out, c, alive, sp = step_species(w.inner, st, si, b)
    return (ns, w.fout(out), w.fcost(c), alive, sp)
end

# ================================================================ 4-seam regression (spec §5, unchanged bed_mem.jl)
const FORBIDDEN16 = ["AUE-A", "AUE-B", "AUEA", "AUEB", "OneLife", "LabCore", "NestingCPCC", "CPC-Prolif", "Runaway-Cancer",
                     "body_org", "TracePred", "R-MID", "ctx_key", "S90MemCore", "TabL", "FGT"]
const AUEB_TOML = joinpath(LAB91, "experiments", "aue_seam", "species_aue_b.toml")
aueb_spec(f = identity) = load_species_spec_text(f(read(AUEB_TOML, String)))
mem_text(cap = :C2) = AM.capacity_spec_text(cap)

# aueb_wrap: applied to the AUE-B adapter of the 120-step regression run (identity in production; NC-M1c only).
function gate_4seam(; io = stdout, inj = NamedTuple(), aueb_wrap = identity)
    # static invariant: zero species-specific tokens in bed_mem.jl
    src = read(BED_PATH, String)
    leaked = [t for t in FORBIDDEN16 if occursin(t, src)]
    chk(isempty(leaked), "4-seam: bed_mem.jl contains species tokens $(leaked)")
    println(io, "PASS 4-seam static: bed_mem.jl contains 0 of the $(length(FORBIDDEN16)) species tokens (incl. TabL, FGT)")

    # unchanged adapter_aue_b.jl ([memory] absent: single-phase path) 120 steps; per-step direct NestingCPCC (full theta); replay; tamper
    sd = tseed(919201)
    adb = aueb_wrap(AUEBAdapter(; organ_type = "cpc_local_link_pruning"))
    chk(!species_spec(adb).has_memory && species_spec(adb).memory_c_spec == 0 && species_spec(adb).memory_reserved_bytes == 8,
        "4-seam: AUE-B spec defaults are not B = 8, C_spec = 0")
    dig = String[]
    st1, inb, tape, thetas = make_aue_b_initial_state(:CPC, sd)
    r1 = run_species!(adb, "aue-b-cpc-91b", st1, inb; on_step = (s, st, d) -> push!(dig, d))
    st2, _, _, _ = make_aue_b_initial_state(:CPC, sd)
    r2 = run_species!(adb, "aue-b-cpc-91b", st2, inb)
    st3, _, _, _ = make_aue_b_initial_state(:CPC, sd)
    rp = replay_from_audit(adb, st3, r1.audit)
    ref = String[]
    sys = NestingCPCC.init_system(:CPC, thetas)
    for k in 1:length(tape); NestingCPCC.step!(sys, tape[k], k); push!(ref, canonical_aue_b_digest(sys)); end
    chk(length(dig) == length(tape) == 120 && dig == ref, "4-seam: AUE-B per-step digests differ from direct NestingCPCC")
    chk(r1.final_digest == r2.final_digest == rp.final_digest && verify_audit_chain(r1.audit), "4-seam: AUE-B not deterministic / replay differs")
    chk(canonical_aue_b_digest(NestingCPCC.run_config(:CPC, sd).sys) == r1.final_digest, "4-seam: AUE-B final digest != NestingCPCC.run_config")
    chk(!any(r -> occursin("mem_", r.payload), r1.audit.rows), "4-seam: single-phase commit rows carry memory fields")
    ta = deepcopy(r1.audit); i = findfirst(r -> r.kind == "input", ta.rows); o = ta.rows[i]
    ta.rows[i] = AuditRow(o.seq, o.kind, o.step, o.payload * " ", o.prev_hash, o.hash)
    ok, m = expect_throw(ChainIntegrityError, () -> replay_from_audit(adb, make_aue_b_initial_state(:CPC, sd)[1], ta)); chk(ok, "4-seam: tampered AUE-B audit: $m")
    println(io, "PASS 4-seam regression: unchanged adapter_aue_b.jl 120 steps = direct NestingCPCC at every step (full theta), deterministic, replay_from_audit equal, 1-character tamper rejected")

    # ports, species boundary
    adm = mkad(:C2; inj = inj); stm = AM.make_s91b_initial_state(tseed(919201), adm); inm = AM.make_s91b_inputs(919201, :env_stat, 3)
    bad = [StampedInput(0, Dict{String,Any}("x" => inb[1].ports["x"], "h" => inb[1].ports["h"], "r" => inb[1].ports["r"], "t_abs" => 1, "hidden_cheat" => 99))]
    for (name, T, f) in (
        ("undeclared input port (AUE-B)", PortViolation, () -> run_species!(adb, "neg-in", make_aue_b_initial_state(:CPC, sd)[1], bad)),
        ("undeclared output port (AUE-B wrapper)", PortViolation, () -> run_species!(
            WrapSingle(adb, o -> DeclaredOutput(merge(o.ports, Dict{String,Any}("secret_sidechannel" => 1)), o.organ_type), identity),
            "neg-out", make_aue_b_initial_state(:CPC, sd)[1], inb[1:3])),
        ("undeclared input port (memory species)", PortViolation, () -> run_species!(adm, "neg-in-m", stm,
            [StampedInput(0, merge(inm[1].ports, Dict{String,Any}("hidden_cheat" => 1)))])),
        ("organ outside allowed_organ_types (AUE-B)", SpeciesBoundaryViolation, () -> run_species!(
            AUEBAdapter(species_spec(adb), "unauthorized_llm_controller", nothing), "neg-organ", make_aue_b_initial_state(:CPC, sd)[1], inb[1:3])),
        ("organ outside allowed_organ_types (memory species)", SpeciesBoundaryViolation, () -> run_species!(
            mkad(:C2; inj = inj, organ_type = "unauthorized_llm_controller"), "neg-organ-m", stm, inm)))
        ok, m = expect_throw(T, f); chk(ok, "4-seam: $name: $m")
    end
    rv = run_species!(AUEBAdapter(species_spec(adb), "cpc_runaway_control", nothing), "pos-organ", make_aue_b_initial_state(:CPC, sd)[1], inb[1:3])
    chk(rv.ledger.steps_completed == 3, "4-seam: allowed organ variant did not pass")
    rvm = run_species!(mkad(:C2; inj = inj), "pos-organ-m", stm, inm)
    chk(rvm.ledger.steps_completed == 3, "4-seam: the memory species with its allowed organ did not pass")
    println(io, "PASS 4-seam ports / species boundary: undeclared input (both paths) / output ports and disallowed organs (both paths) rejected; allowed variants pass")

    # budget: per step, instantaneous rate, rolling 3600 s window (low-window specs on AUE-B); free dormancy
    spec_rate = aueb_spec(t -> rep1(rep1(rep1(t, "step_granularity_sec = 1.0", "step_granularity_sec = 0.01"),
                                      "ops_per_step = 5000", "ops_per_step = 1000"), "ops_per_hour = 18000000", "ops_per_hour = 100000"))
    spec_roll = aueb_spec(t -> rep1(rep1(rep1(t, "step_granularity_sec = 1.0", "step_granularity_sec = 1000.0"),
                                      "ops_per_step = 5000", "ops_per_step = 200"), "ops_per_hour = 18000000", "ops_per_hour = 360"))
    s0() = make_aue_b_initial_state(:CPC, sd)[1]
    rr3 = run_species!(AUEBAdapter(spec_roll, "cpc_local_link_pruning", 100), "pos-roll", s0(), inb[1:3])
    chk(rr3.ledger.steps_completed == 3, "4-seam: rolling window: 3 steps (300 <= 360) did not pass")
    stsp, insp, _, _ = make_aue_b_initial_state(:CPC, sd; emit_spore_at = 2, spore_id = "sp-2")
    rsp = run_species!(adb, "pos-dorm", stsp, insp[1:6])
    chk(rsp.ledger.dormancy_slots_used == 1 && rsp.ledger.cumulative_dormancy_upkeep > 0.0, "4-seam: paid dormancy did not pass")
    for (name, T, f) in (
        ("per-step ops", BudgetViolation, () -> run_species!(AUEBAdapter(species_spec(adb), "cpc_local_link_pruning", 5001), "neg-step", s0(), inb[1:3])),
        ("instantaneous wall-clock rate", BudgetViolation, () -> run_species!(AUEBAdapter(spec_rate, "cpc_local_link_pruning", 100), "neg-rate", s0(), inb[1:3])),
        ("rolling 3600 s window (step 4: 400 > 360)", BudgetViolation, () -> run_species!(AUEBAdapter(spec_roll, "cpc_local_link_pruning", 100), "neg-roll", s0(), inb[1:4])),
        ("free dormancy (spore held at zero upkeep)", DormancyAccountingViolation, () -> run_species!(
            WrapSingle(adb, identity, c -> StepCost(c.ops_used, c.upkeep_paid, c.act_cost, 0.0)), "neg-dorm",
            make_aue_b_initial_state(:CPC, sd; emit_spore_at = 2, spore_id = "sp-2")[1], insp[1:6])),
        ("dormancy upkeep rate 0 at load", DormancyAccountingViolation, () -> aueb_spec(t -> rep1(t, "upkeep_rate_per_slot = 0.01", "upkeep_rate_per_slot = 0.0"))))
        ok, m = expect_throw(T, f); chk(ok, "4-seam: $name: $m")
    end
    println(io, "PASS 4-seam budget / dormancy: per-step, instantaneous-rate and rolling-3600 s-window (low-window spec: 3 steps pass, step 4 rejected) overruns rejected; free dormancy rejected (run and load); paid dormancy passes")

    # absorbing death, zero post-death commits, post-death / death-step spores, lineage child
    adr = AUEBAdapter(; organ_type = "cpc_runaway_control")
    sr, inr, _, _ = make_aue_b_initial_state(:Runaway, sd; emit_spore_at = 5, spore_id = "sp-5")
    rm_ = run_species!(adr, "aue-b-runaway-91b", sr, inr); ds = rm_.ledger.death_step
    chk(rm_.ledger.termination == METABOLIC_OR_ORG_DEATH && ds !== nothing && ds > 5, "4-seam: Runaway fixture did not die after the spore")
    chk(count(r -> r.kind == "commit" && r.step > ds, rm_.audit.rows) == 0 && rm_.ledger.steps_completed == ds &&
        rm_.audit.rows[end].kind == "termination", "4-seam: commits after the absorbing death")
    rpm = replay_from_audit(adr, make_aue_b_initial_state(:Runaway, sd; emit_spore_at = 5, spore_id = "sp-5")[1], rm_.audit)
    chk(rpm.ledger.termination == METABOLIC_OR_ORG_DEATH && rpm.audit.rows[end].hash == rm_.audit.rows[end].hash, "4-seam: death replay differs")
    ch = germinate_lineage_child(rm_.ledger, rm_.audit, "sp-5", "child-91b")
    chk(!ch.same_individual && ch.lineage_child && ch.verified_pre_death, "4-seam: pre-death spore lineage child")
    ok, m = expect_throw(ProhibitedRescueError, () -> attempt_post_death_spore!(rm_.ledger, rm_.audit, "rescue", ds + 1)); chk(ok, "4-seam: post-death spore: $m")
    ok, m = expect_throw(ProhibitedRescueError, () -> run_species!(adr, "death-step-spore",
        make_aue_b_initial_state(:Runaway, sd; emit_spore_at = ds, spore_id = "sp-d")[1], inr)); chk(ok, "4-seam: death-step spore: $m")
    println(io, "PASS 4-seam absorbing death: Runaway (seed $sd) dies at step $ds, 0 commits after death, replay equal; post-death and death-step spores rejected; pre-death spore -> lineage child")

    # shared-medium double chain (claims parsed from the hash-chained input rows)
    function shared(tag, a1, a2)
        med = SharedMediumAudit("medium-$tag"); i1 = StampedInput[]; i2 = StampedInput[]
        t1 = make_aue_b_initial_state(:CPC, 919201)[2]; t2 = make_aue_b_initial_state(:CPC, 919202)[2]
        for t in 1:5
            record_medium_event!(med, "ev-$tag-$t", t, 5.0)
            push!(i1, StampedInput(t1[t].step, t1[t].ports, [("ev-$tag-$t", a1)]))
            push!(i2, StampedInput(t2[t].step, t2[t].ports, [("ev-$tag-$t", a2)]))
        end
        q1 = run_species!(adb, "ind-$tag-1", make_aue_b_initial_state(:CPC, 919201)[1], i1)
        q2 = run_species!(adb, "ind-$tag-2", make_aue_b_initial_state(:CPC, 919202)[1], i2)
        return (med, q1.audit, q2.audit)
    end
    med, a1, a2 = shared("ok", 3.0, 2.0); chk(verify_shared_medium(med, [a1, a2]), "4-seam: valid shared-medium split rejected")
    med, a1, a2 = shared("ds", 3.0, 3.0)
    ok, m = expect_throw(DoubleSpendViolation, () -> verify_shared_medium(med, [a1, a2])); chk(ok, "4-seam: double spend: $m")
    ta = deepcopy(a2); i = findfirst(r -> r.kind == "input", ta.rows); o = ta.rows[i]
    ta.rows[i] = AuditRow(o.seq, o.kind, o.step, split(o.payload, "|refs=")[1] * "|refs=", o.prev_hash, o.hash)
    ok, m = expect_throw(ChainIntegrityError, () -> verify_shared_medium(med, [a1, ta])); chk(ok, "4-seam: stripped ref: $m")
    println(io, "PASS 4-seam shared medium: valid split passes, double spend (3 + 3 > 5) rejected, stripped event_ref breaks the chain")

    # [memory] schema: invalid tables rejected at load; [memory] on a single-phase adapter rejected at run; species text checks
    for (name, T, f) in (
        ("header_bytes 7", MemoryAccountingViolation, t -> rep1(t, "\nheader_bytes = 8\n", "\nheader_bytes = 7\n")),
        ("slot_bytes 15", MemoryAccountingViolation, t -> rep1(t, "\nslot_bytes = 16\n", "\nslot_bytes = 15\n")),
        ("reserved_bytes 4 < header", MemoryAccountingViolation, t -> rep1(t, "\nreserved_bytes = 40\n", "\nreserved_bytes = 4\n")),
        ("upkeep_rate_per_slot 0", MemoryAccountingViolation, t -> rep1(t, "\nupkeep_rate_per_slot = 0.002\n", "\nupkeep_rate_per_slot = 0.0\n")),
        ("max_body_cells 0", MemoryAccountingViolation, t -> rep1(t, "\nmax_body_cells = 576\n", "\nmax_body_cells = 0\n")),
        ("max_read_ops_per_step 23 < 24", MemoryAccountingViolation, t -> rep1(t, "\nmax_read_ops_per_step = 24\n", "\nmax_read_ops_per_step = 23\n")),
        ("ops_per_step below mandatory memory ops", BudgetViolation, t -> rep1(t, "ops_per_step = 6000000", "ops_per_step = 1000")),
        ("phenomenal_claim certified", SpeciesBoundaryViolation, t -> rep1(t, "phenomenal_claim = \"not_certified\"", "phenomenal_claim = \"certified\"")))
        ok, m = expect_throw(T, () -> load_species_spec_text(f(mem_text(:C2)))); chk(ok, "4-seam: invalid [memory] $name: $m")
    end
    for c in CAPS91
        sp = load_species_spec_text(mem_text(c))
        chk(sp.has_memory && sp.memory_reserved_bytes == AM.capacity_bytes(c) && sp.memory_c_spec == fld(AM.capacity_bytes(c) - 8, 16),
            "4-seam: capacity $c spec")
    end
    sp2 = load_species_spec_text(mem_text(:C2))
    chk(sp2.species_id == "AUE-A-OneLife-L2-tabl-mem" && sp2.allowed_organ_types == Set(["L2_circuit_bin3_tabl_fgt_mem"]) &&
        sp2.mapping_spec_hash == AM.MAPPING_SPEC_HASH == bytes2hex(sha256(AM.MAPPING_SPEC)) && sp2.budget_per_step == 6_000_000 &&
        sp2.memory_upkeep_rate == 0.002 && sp2.memory_max_body_cells == 576 && sp2.memory_reserved_bytes == 40 && sp2.memory_max_read_ops == 24,
        "4-seam: species_aue_a_tabl_mem.toml fields")
    ok, m = expect_throw(ErrorException, () -> AM.AUEATabLMemAdapter(:C2; spec_text = rep1(mem_text(:C2), AM.MAPPING_SPEC_HASH, "0"^64));
                         want = "mapping_spec_hash != SHA-256(MAPPING_SPEC)")
    chk(ok, "4-seam: a wrong mapping_spec_hash was not rejected at adapter load: $m")
    memb = aueb_spec(t -> t * "\n[memory]\nreserved_bytes = 40\nheader_bytes = 8\nslot_bytes = 16\nupkeep_rate_per_slot = 0.002\nmax_body_cells = 4\nmax_read_ops_per_step = 24\n")
    ok, m = expect_throw(MemoryAccountingViolation, () -> run_species!(AUEBAdapter(memb, "cpc_local_link_pruning", nothing), "neg-mem-b", s0(), inb[1:2]))
    chk(ok, "4-seam: [memory] on a single-phase adapter: $m")
    println(io, "PASS 4-seam [memory] schema: 8 invalid tables rejected at load, the 5 capacity texts parse (B, C_spec), species id / organ / ",
            "mapping_spec_hash = SHA-256(MAPPING_SPEC) ($(first(AM.MAPPING_SPEC_HASH, 12))), a wrong hash rejected at adapter load, [memory] on a single-phase adapter rejected")
    return true
end

# ================================================================ GB-M0 (frozen, seeds, BO_CUR survival, rand_u64)
# Independent mulberry32 (the JavaScript text: a += 0x6D2B79F5; t = imul(a ^ a >>> 15, a | 1); t = (t + imul(t ^ t >>> 7, t | 61)) ^ t;
# out = t ^ t >>> 14), not LabCore.Mulberry; rand_u64 = out1 << 32 | out2 of the stream seeded seed + 100000.
function mulberry32_raw(seed::Integer, n::Integer)
    a = UInt32(mod(Int64(seed), 4294967296)); out = Vector{UInt32}(undef, n)
    for i in 1:n
        a += 0x6D2B79F5
        t = (a ⊻ (a >> 15)) * (a | 0x00000001)
        t = (t + (t ⊻ (t >> 7)) * (t | 0x0000003d)) ⊻ t
        out[i] = t ⊻ (t >> 14)
    end
    return out
end
const RU_910201_S0 = 0x8aa4f6764874f088                   # from mulberry32_raw(910201 + 100000, 2)
function acf1(x::Vector{Float64})
    m = sum(x) / length(x)
    num = sum((x[i] - m) * (x[i+1] - m) for i in 1:length(x)-1); den = sum((v - m)^2 for v in x)
    return num / den
end
# Textual scan of the experiment sources outside this directory: every integer literal >= 100000 and every literal range a:b
# with a >= 100000 (seed-like); none may meet the S91b outcome block or the S91b test block.
function seed_literal_scan()
    blocks = (collect(SEEDS91B), collect(TEST_SEEDS)); nfile = 0; nlit = 0; hits = String[]
    meets(a, b) = any(s -> a <= s <= b, Iterators.flatten(blocks))
    num(t) = (v = tryparse(BigInt, replace(t, "_" => "")); v === nothing ? BigInt(-1) : v)
    for (root, _, files) in walkdir(joinpath(LAB91, "experiments"))
        startswith(normpath(root), normpath(S91B)) && continue
        for f in files
            (endswith(f, ".jl") || endswith(f, ".toml") || endswith(f, ".py")) || continue
            src = read(joinpath(root, f), String); nfile += 1
            for m in eachmatch(r"(?<![\w.])(\d[\d_]{5,})\s*:\s*(\d[\d_]{5,})(?![\w.])", src)
                a = num(m.captures[1]); b = num(m.captures[2])
                nlit += 1; a >= 100000 && meets(a, b) && push!(hits, "$(joinpath(root, f)): $(m.match)")
            end
            for m in eachmatch(r"(?<![\w.])(\d[\d_]{5,})(?![\w.])", src)
                v = num(m.captures[1]); nlit += 1
                meets(v, v) && push!(hits, "$(joinpath(root, f)): $(m.match)")
            end
        end
    end
    return (nfile = nfile, nlit = nlit, hits = hits)
end

function gate_gbm0(; io = stdout)
    frozen91b()
    println(io, "PASS GB-M0 frozen91b: freeze-s91b.txt = exactly the 2 entries (predictions.toml, S91b-draft-online-memory.md), SHA-256 match; ",
            "unchanged includes bed_mem.jl ($(first(UNCHANGED91B[1][2], 12))), mem_core.jl ($(first(UNCHANGED91B[2][2], 12))), core/one_life.jl ($(first(UNCHANGED91B[3][2], 12)))")
    chk(length(SEEDS91B) == 48 && sort(vcat([collect(s) for (_, s) in ENVS91B]...)) == collect(SEEDS91B) && all(length(s) == 12 for (_, s) in ENVS91B),
        "GB-M0: seed blocks")
    for other in (collect(SEEDS91A), MAIN_UNUSED, collect(TEST_SEEDS), collect(919001:919099))
        chk(isempty(intersect(collect(SEEDS91B), other)), "GB-M0: outcome seeds meet $(first(other))..$(last(other))")
    end
    chk(isempty(intersect(collect(TEST_SEEDS), vcat(collect(SEEDS91A), MAIN_UNUSED, collect(919001:919099)))), "GB-M0: test seeds meet a past block")
    sc = seed_literal_scan()
    chk(isempty(sc.hits), "GB-M0: S91b seed literals found in past experiment sources: $(first(sc.hits, 5))")
    println(io, "PASS GB-M0 seeds: 910201..910248 (48 = 4 x 12) disjoint from S91a 910101..910136, 1600:1617, 2860:2899, S91a test 919001..919099 ",
            "and the S91b test block 919201..919210; textual scan of $(sc.nfile) experiment sources outside s91b_online_memory/ ($(sc.nlit) seed-like literals / ranges): none meets either block")
    ad = mkad(:C0_B8)
    alive = tmap91(s -> (st = AM.make_s91b_initial_state(s, ad); (st.life.t == 800 && !st.life.dead && AUESeamBed.is_alive(ad, st))), collect(SEEDS91B))
    chk(all(alive), "GB-M0: BO_CUR 800 steps: not alive for seeds $(collect(SEEDS91B)[.!alive])")
    println(io, "PASS GB-M0 BO_CUR: all 48 seeds alive after the 800 BO_CUR steps (t = 800); no environment drive and no other quantity of these seeds is computed in smoke")
    ru = AM.rand_u64_stream(910201, STEPS91)
    raw = mulberry32_raw(910201 + 100_000, 2 * STEPS91)
    ind = [(UInt64(raw[2s-1]) << 32) | UInt64(raw[2s]) for s in 1:STEPS91]
    chk(ru[1] == ind[1] == RU_910201_S0, "GB-M0: rand_u64(910201, s=0) = $(ru[1]), independent $(ind[1]), constant $(RU_910201_S0)")
    chk(ru == ind, "GB-M0: rand_u64 stream of 910201 differs from the independent mulberry32 at some step")
    a1 = acf1(u_of.(ru))
    chk(abs(a1) < 0.1, "GB-M0: |acf1| = $(abs(a1)) >= 0.1")
    println(io, "PASS GB-M0 rand_u64: (910201, s=0) = 0x$(string(ru[1], base = 16)) = independent mulberry32 (all 4000 steps equal); u lag-1 acf1 = $(g6(a1)) (|acf1| < 0.1)")
    return true
end

# ================================================================ GB-M1 (C0 = memoryless OneLife + TabL(FGT) + U4 reference)
# The reference: onestep.jl's _live_aue (core/circuit.jl step! + one_life.jl _live copies, draw hook without `old`; old is read as
# the life's receptor vector at the step head) with RefTab predict / update, Main's own OneLife, the U4 map pi_u4 on Float32(p).
# ops: the declared count of the branches the reference took (ctx 16, predict 24, pi_u4 2 on p1 + p2 == 0 else 8, draw 5,
# update 272), compared with the adapter's executed per-component count on every drawn step.
mutable struct BaseBox; drawn::Bool; a::Int; ans::Bool; p1::Float32; p2::Float32; ops::Int; end
function base_step(life::OneLife, tab::RefTab, g::Tuple{Int,Int}, ru::UInt64, s::Int)
    life.dead && return (life, tab, false, 0, 0, UInt64(0), NaN32, NaN32)
    _empty_body(life) && return (_detect(life), tab, false, 0, 0, UInt64(0), NaN32, NaN32)
    old = copy(life.circuit.active); k = s == 0 ? UInt64(64) : ref_ctx(old)
    box = BaseBox(false, 0, false, NaN32, NaN32, 0); u = u_of(ru)
    hook = function (cand, cs, win, key, b, conf, habit, total, y)
        sm = sort([m for m in cs if b.patch[m] <= 2]; by = m -> (b.patch[m], m))
        length(unique(b.patch[m] for m in sm)) >= 2 || return win
        p1 = Float32(ref_predict(tab, k, 1)); p2 = Float32(ref_predict(tab, k, 2))
        pis = MC.pi_u4(p1, p2)
        a = u < Float64(pis[1]) ? 1 : 2
        box.drawn = true; box.a = a; box.ans = y[a] > 0; box.p1 = p1; box.p2 = p2
        box.ops = 16 + 24 + (p1 + p2 == 0.0f0 ? 2 : 8) + 5 + 272
        return sm[findfirst(m -> b.patch[m] == a, sm)]
    end
    nl = Base.invokelatest(_live_aue, hook, life, g, 0.02, 0.004, 0.002, :bin3, true, true, false)
    t2 = deepcopy(tab); box.drawn && ref_update!(t2, k, box.a, box.ans)
    return (nl, t2, box.drawn, box.a, box.ops, k, box.p1, box.p2)
end
base_digest(life::OneLife, tab::RefTab) = bytes2hex(sha256(vcat(onelife_encode(life), ref_pred_bytes(tab))))
function base_init(seed)
    life = onelife_birth(seed, LawL2)
    for g in LabCore.BO_CUR; life, err = onelife_step(life, Int.(g)); err && error("BO_CUR"); end
    return life
end

# Bed run of a C0 capacity vs the reference from the same life, every step: life + learner bytes, ctx_key, p_f32, drawn flag, drawn
# patch, death step; memory bytes all 0x00, memory ops 0, ops = the reference's branch count by component on drawn steps, 0 otherwise.
function c0_compare(cap, life_a, life_b, ins; inj = NamedTuple(), tag = "")
    ad = mkad(cap; inj = inj)
    chk(ad.cfg.C == 0, "GB-M1: $cap is not C_spec = 0")
    st0 = AM.AUEATabLMemState(life_a, AM.TabL(), MC.MemoryState(), ad.cfg, 0, AM.NOPENDING, AM.NOREC)
    chk(bytes2hex(sha256(onelife_encode(life_b))) == bytes2hex(sha256(AM.onelife_encode(life_a))), "GB-M1 $tag: initial lives differ")
    r = bedrun(ad, "gbm1-$cap$tag", st0, ins)
    bl = life_b; bt = RefTab(); nd = 0; dsb = nothing; digs = String[]; nupd = 0
    for si in ins
        s = si.step
        bl, bt, drawn, a, ops_ref, kref, p1r, p2r = base_step(bl, bt, (Int(si.ports["g1"]), Int(si.ports["g2"])), UInt64(si.ports["rand_u64"]), s)
        haskey(r.states, s) || break
        st = r.states[s]; rec = st.last_rec
        chk(AM.life_digest(st) == base_digest(bl, bt), "GB-M1 $cap$tag: life + learner bytes differ from the reference at step $s")
        chk(AM.pred_bytes(st.pred) == ref_pred_bytes(bt), "GB-M1 $cap$tag: TabL bytes differ from the reference at step $s")
        chk(rec.drawn == drawn && (!drawn || (rec.a_draw == a && rec.a == a)), "GB-M1 $cap$tag: draw / patch differs at step $s")
        chk(rec.read_ops == 0 && !rec.hit1 && !rec.hit2, "GB-M1 $cap$tag: memory read on C_spec = 0 at step $s (ops $(rec.read_ops))")
        chk(rec.live_exec, "GB-M1 $cap$tag: live step $s not marked live_exec")
        if drawn
            chk(rec.k === kref && rec.p1_base === p1r && rec.p2_base === p2r && rec.p1 === p1r && rec.p2 === p2r &&
                rec.p1_base === Float32(rec.p1_base64) && rec.p2_base === Float32(rec.p2_base64),
                "GB-M1 $cap$tag: ctx_key / p_f32 differ from the reference at step $s")
            chk(rec.ops_ctx == 16 && rec.ops_predict == 24 && rec.ops_pi == (ops_ref - 16 - 24 - 5 - 272) && rec.ops_draw == 5 &&
                rec.ops_update == 272 && rec.ops_pred == ops_ref == 325 && rec.ops_pred <= AM.OPS_PRED_WORST,
                "GB-M1 $cap$tag: ops components ($(rec.ops_ctx), $(rec.ops_predict), $(rec.ops_pi), $(rec.ops_draw), $(rec.ops_update)) = $(rec.ops_pred) != reference $ops_ref at step $s")
            nupd += 1
        else
            chk(rec.ops_pred == 0, "GB-M1 $cap$tag: ops on a non-drawn step $s")
        end
        sc = r.sets[s]
        chk(sc.ops_used == rec.ops_pred && sc.settle.memory_settle_ops == 0 && sc.settle.memory_write_ops == 0 && sc.verified_paid === 0.0,
            "GB-M1 $cap$tag: memory ops / payment on C_spec = 0 at step $s")
        mb = AUESeamBed.memory_bytes(ad, st)
        chk(length(mb) == AM.capacity_bytes(cap) && all(==(0x00), mb), "GB-M1 $cap$tag: memory bytes not $(AM.capacity_bytes(cap)) x 0x00 at step $s")
        drawn && (nd += 1); push!(digs, AM.life_digest(st))
        _empty_body(bl) && (dsb = s; break)
    end
    chk(r.res.ledger.death_step == dsb, "GB-M1 $cap$tag: death step $(r.res.ledger.death_step) != reference $dsb")
    chk(r.res.ledger.cumulative_memory_ops == 0 && r.res.ledger.cumulative_memory_upkeep === 0.0, "GB-M1 $cap$tag: ledger memory ops / upkeep")
    chk(AM.life_digest(r.res.state) == digs[end] && AM.pred_bytes(r.res.state.pred) == ref_pred_bytes(bt), "GB-M1 $cap$tag: final digest")
    return (r = r, ad = ad, nd = nd, ds = dsb, digs = digs, nupd = nupd, bt = bt)
end

function gate_gbm1(; io = stdout, inj = NamedTuple(), steps = 1000)
    chk(AM.LAMBDA === 1 - 1 / 2000 === REF_LAMBDA && AM.ALPHA_R1 === 1.0 && AM.LO === 1 / 200 && AM.HI === 199 / 200 &&
        AM.tab_idx(UInt64(0), 1) == 1 && AM.tab_idx(UInt64(64), 2) == 130, "GB-M1: TabL constants / index")
    sd = tseed(919201)
    la = AM.make_s91b_initial_state(sd, mkad(:C0_B8; inj = inj)).life; lb = base_init(sd)
    ins = AM.make_s91b_inputs(sd, :env_stat, steps)
    R = tmap91(c -> c0_compare(c, la, lb, ins; inj = inj), [:C0_B8, :C0_B9])
    chk(R[1].digs == R[2].digs, "GB-M1: C0_B9 life + learner bytes != C0_B8")
    chk(R[1].nd > 0, "GB-M1: no drawn step")
    println(io, "PASS GB-M1 C0_B8 / C0_B9 = memoryless reference (onestep.jl _live_aue + independent S72-text TabL(FGT) + U4) at every step of $steps (seed $sd env_stat): ",
            "life + TabL bytes (rng state, balances, pools, 264 + lam), ctx_key, p_f32, $(R[1].nd) draws and patches, death step $(R[1].ds), final digest; ",
            "memory bytes 8 / 9 x 0x00, memory read / write / settle ops 0; ops (16, 24, 8, 5, 272) = 325 on every drawn step")
    # a fixture that dies metabolically on a drawn step (every body cell at B = Bv, free matter removed; first Bv of the list whose death step is drawn)
    D = nothing; bvx = NaN
    for Bv in (0.21, 0.22, 0.2, 0.23, 0.19, 0.24, 0.18, 0.25)
        fa = famine_life(la; Bv = Bv); fb = famine_life(lb; Bv = Bv)
        Dx = tmap91(c -> c0_compare(c, fa, fb, ins[1:40]; inj = inj, tag = "-death"), [:C0_B8, :C0_B9])
        if all(d -> d.ds !== nothing && d.r.res.ledger.termination == METABOLIC_OR_ORG_DEATH && d.r.states[d.ds].last_rec.drawn, Dx)
            D = Dx; bvx = Bv; break
        end
    end
    chk(D !== nothing, "GB-M1 death fixture: no famine fixture dies on a drawn step")
    for d in D
        ds = d.ds; stD = d.r.states[ds]; prv = before(d.r, ds)
        chk(stD.last_rec.live_exec && !AUESeamBed.is_alive(d.ad, stD) && AUESeamBed.is_alive(d.ad, prv), "GB-M1 death fixture: the death step is not a dying live step")
        chk(AM.pred_bytes(stD.pred) != AM.pred_bytes(prv.pred) && AM.pred_bytes(stD.pred) == ref_pred_bytes(d.bt),
            "GB-M1 death fixture: TabL not updated exactly once on the dying drawn step")
        chk(d.nupd == count(s -> d.r.states[s].last_rec.drawn, keys(d.r.states)), "GB-M1 death fixture: update count")
        # the next step head detects the absorbing death: no update, no draw (TabL bytes unchanged)
        nx = step_species_pre_settle(d.ad, stD, AM.make_s91b_inputs(sd, :env_stat, ds + 2)[ds+2], Budget(d.ad.spec))[1]
        chk(nx.life.dead && !nx.last_rec.drawn && !nx.last_rec.live_exec && AM.pred_bytes(nx.pred) == AM.pred_bytes(stD.pred),
            "GB-M1 death fixture: the absorbing detection step changed the TabL or drew")
    end
    println(io, "PASS GB-M1 death on a drawn step (seed $sd, body B = $bvx, A = 0): dying live step $(D[1].ds) (drawn, body empty after it), TabL updated ",
            "once there (= reference), $(D[1].nupd) updates = $(D[1].nupd) drawn steps (no duplicate, none missing), life + TabL bytes = reference at every step, ",
            "C0_B8 = C0_B9; the next step head detects the death without update or draw")
    # decision boundary: u == Float64(pi1) -> 2, the next lower 53-bit draw -> 1 (through rand_u64 and Phase 1), and on the hook
    # itself u = prevfloat(Float64(pi1)) -> 1; p1 + p2 == 0 -> (0.5, 0.5)
    r8 = R[1].r; ad8 = R[1].ad; bud = Budget(ad8.spec); nb = 0; pis = Float32[]
    dsteps = sort([s for (s, st) in r8.states if st.last_rec.drawn])
    pick = unique(vcat(dsteps[1:min(4, end)], [s for s in dsteps if r8.states[s].last_rec.pi1 > 0.5f0][1:min(3, end)],
                       [s for s in dsteps if r8.states[s].last_rec.pi1 < 0.5f0][1:min(3, end)]))
    for s in pick
        rec = r8.states[s].last_rec; p = Float64(rec.pi1); prev = before(r8, s)
        for (u, want) in ((p, 2), (p - 2.0^-53, 1))
            mid = step_species_pre_settle(ad8, prev, replace_ru(ins[s+1], ru_of(u)), bud)[1]
            chk(mid.last_rec.drawn && mid.last_rec.pi1 === rec.pi1 && mid.last_rec.u === u && mid.last_rec.a_draw == want,
                "GB-M1 boundary: step $s, u = $u, pi1 = $p: patch $(mid.last_rec.a_draw), expected $want")
        end
        b = prev.life.b; m1, m2 = patch_motors(b)
        for (u, want) in ((p, 2), (prevfloat(p), 1), (nextfloat(p), 2))
            box = AM._Box(AM.NOREC)
            hook = AM._make_draw(box, ad8, prev, u)
            ex = hook([m1, m2], [m1, m2], m1, nothing, b, nothing, nothing, nothing, [1.0, 1.0, 0.0], prev.life.circuit.active)
            chk(box.rec.drawn && box.rec.pi1 === rec.pi1 && box.rec.a_draw == want && b.patch[ex] == want,
                "GB-M1 boundary (hook): step $s, u = $u, pi1 = $p: patch $(box.rec.a_draw), expected $want")
        end
        nb += 1; push!(pis, rec.pi1)
    end
    chk(nb >= 3 && any(<(0.5f0), pis) && any(>(0.5f0), pis), "GB-M1 boundary: too few boundary steps ($nb) / pi1 values")
    chk(MC.pi_u4(0.0f0, 0.0f0) === (0.5f0, 0.5f0), "GB-M1: pi_u4(0, 0) != (0.5, 0.5)")
    println(io, "PASS GB-M1 boundary at $nb drawn steps (pi1 in $(g6(minimum(pis)))..$(g6(maximum(pis)))): u == Float64(pi1) -> patch 2, ",
            "u = Float64(pi1) - 2^-53 -> 1 (rand_u64 through Phase 1), hook u = prevfloat -> 1 / nextfloat -> 2; pi_u4(0, 0) = (0.5, 0.5)")
    # executed operation count by component (codex P2): each counted form, values bit-identical to the reference / pi_u4
    c = AM.OpCount(); v = AM.pi_u4_c(0.0f0, 0.0f0, c); chk(v === MC.pi_u4(0.0f0, 0.0f0) && c.pi == 2 && AM.ops_total(c) == 2, "GB-M1 ops: pi_u4_c zero branch ($(c.pi))")
    c = AM.OpCount(); v = AM.pi_u4_c(0.3f0, 0.6f0, c); chk(v === MC.pi_u4(0.3f0, 0.6f0) && c.pi == 8 && AM.ops_total(c) == 8, "GB-M1 ops: pi_u4_c normal ($(c.pi))")
    tt = R[1].r.res.state.pred; rt = reftab(tt)
    for k in (UInt64(0), UInt64(17), UInt64(64))
        c = AM.OpCount(); f1, f2, b1, b2 = AM.predict_c(tt, k, c)
        chk(c.predict == 24 && AM.ops_total(c) == 24 && b1 === ref_predict(rt, k, 1) && b2 === ref_predict(rt, k, 2) &&
            f1 === Float32(b1) && f2 === Float32(b2), "GB-M1 ops: predict_c key $k ($(c.predict))")
        for (a_, y_) in ((1, true), (1, false), (2, true), (2, false))
            c = AM.OpCount(); t2 = AM.update_c(tt, k, a_, y_, c); r2 = ref_update!(deepcopy(rt), k, a_, y_)
            chk(c.update == 272 && AM.ops_total(c) == 272 && AM.pred_bytes(t2) == ref_pred_bytes(r2) && AM.pred_bytes(tt) == ref_pred_bytes(rt),
                "GB-M1 ops: update_c key $k ($a_, $y_) ($(c.update)) / values / input unchanged")
        end
    end
    s = pick[1]; prev = before(r8, s); b = prev.life.b; m1, m2 = patch_motors(b)
    hc = Int[]
    for po in (nothing, (0.0f0, 0.0f0))
        box = AM._Box(AM.NOREC)
        AM._make_draw(box, ad8, prev, 0.25; p_override = po)([m1, m2], [m1, m2], m1, nothing, b, nothing, nothing, nothing, [1.0, 1.0, 0.0], prev.life.circuit.active)
        q = box.rec
        wantpi = po === nothing ? 8 : 2
        chk(q.drawn && q.ops_ctx == 16 && q.ops_predict == 24 && q.ops_pi == wantpi && q.ops_draw == 5 && q.ops_update == 0 &&
            q.ops_pred == 16 + 24 + wantpi + 5, "GB-M1 ops: hook components ($(q.ops_ctx), $(q.ops_predict), $(q.ops_pi), $(q.ops_draw)) with p_override $po")
        po === nothing || chk(q.pi1 === 0.5f0, "GB-M1 ops: zero branch pi1 $(q.pi1)")
        push!(hc, q.ops_pred + 272)
    end
    chk(hc == [325, 319] && maximum(hc) <= AM.OPS_PRED_WORST == 1024, "GB-M1 ops: drawn-step totals $hc")
    # no FMA / contraction / fast-math in the counted forms (LLVM IR)
    for (f, T) in ((AM.predict_c, (AM.TabL, UInt64, AM.OpCount)), (AM.update_c, (AM.TabL, UInt64, Int, Bool, AM.OpCount)),
                   (AM.pi_u4_c, (Float32, Float32, AM.OpCount)))
        chk(MC.no_fma_ir(f, T), "GB-M1: $f has FMA / contraction / fast-math in its LLVM IR")
    end
    println(io, "PASS GB-M1 ops by component (codex P2): ctx_key 16, predict_c 24 (3 keys, = reference p_base64, Float32 p_f32), pi_u4_c normal 8 / zero 2, ",
            "draw 5, update_c 272 (3 keys x 4 (a, Y), = reference, input unchanged); hook + update totals $(hc[1]) (normal) / $(hc[2]) (zero branch fixture) <= ",
            "OPS_PRED_WORST = $(AM.OPS_PRED_WORST); every drawn step of both runs (16, 24, 8, 5, 272); no FMA / contract / fast flags in the LLVM IR of predict_c, update_c, pi_u4_c")
    # pred_bytes: independent little-endian bytes of a TabL with lam and all 264 elements distinct finite values
    vals = [((-1.0)^j) * (j + 0.375) * 2.0^((j % 23) - 11) for j in 1:265]
    tx = AM.TabL(vals[1:2], vals[3:4], vals[5:134], vals[135:264], vals[265])
    chk(length(unique(vals)) == 265 && all(isfinite, vals), "GB-M1 pred_bytes fixture: values not distinct / finite")
    pb = AM.pred_bytes(tx); rb = ref_pred_bytes(reftab(tx))
    chk(length(pb) == 2121 == 1 + 8 + 8 * 264 && pb[1] == 0x02 && pb == rb, "GB-M1 pred_bytes: $(length(pb)) bytes, independent LE equal: $(pb == rb)")
    chk(pb[2:9] == le8(vals[265]) && pb[10:17] == le8(vals[1]) && pb[end-7:end] == le8(vals[264]), "GB-M1 pred_bytes: field order")
    println(io, "PASS GB-M1 pred_bytes (codex P2): TabL with lam and 264 distinct finite values: 2121 bytes = tag 0x02 + LE lam + LE n, n1, rn, rn1, ",
            "equal to the independent shift-built bytes at all 2121 positions")
    return true
end

# ================================================================ GB-M2 (upkeep eviction on real balances, bounds, port 2^40)
const RES_HI91 = ldexp(1.0, 40)
slots_distinct(n; k0 = 100) = [MC.MemSlot(UInt64(k0 + j), 0x01, UInt8(j % 2)) for j in 0:n-1]   # keys >= 100: never read or written
# p0 such that the settlement of st ends exactly at 2^40 (below 2^40 the grid is 2^-13 and add_down rounds down; the last slot
# lands on 2^40 since its remainder is < 2^-13 < 2^-12, the grid above).
function land_2p40(ad, st)
    p1 = RES_HI91 - 1.0
    w = deepcopy(AM.AUEATabLMemState(with_port(st.life, p1), st.pred, copy(st.M), st.cfg, st.exp_step, st.pending_write, st.last_rec))
    settle_species_memory!(ad, w, true, Budget(ad.spec))
    D = w.life.w.port.reservoir - p1
    return RES_HI91 - D
end
setport(st, p) = AM.AUEATabLMemState(with_port(st.life, p), st.pred, copy(st.M), st.cfg, st.exp_step, AM.NOPENDING, st.last_rec)
p2in(st) = [StampedInput(st.exp_step, Dict{String,Any}("g1" => 0, "g2" => 0, "rand_u64" => UInt64(0)))]

# explicit-precision BigFloat helpers (no precision setter anywhere in a gate's computation; see bed_mem.jl)
bf91(x) = BigFloat(x; precision = BIGPREC)
pk91(x::BigFloat) = (precision(x) == BIGPREC || error("BigFloat precision $(precision(x)) != $BIGPREC"); x)
bsum91(xs) = (s = bf91(0); for x in xs; s = pk91(s + bf91(x)); end; s)
const SETPREC_TOKEN = "setprec" * "ision("

# P1: is the do-block precision setter task-local in this Julia? (measured: another task blocked inside the do-block, the main
# task reads the default); the production files never call the setter except bed_mem.jl's one load-time global setting; the
# precision guard rejects a lowered default; 8 threads running the bed's exact checks concurrently get the single-threaded results.
function gate_gbm2_prec(; io = stdout)
    chk(precision(BigFloat) == BIGPREC, "GB-M2 precision: default $(precision(BigFloat)) != $BIGPREC at gate start")
    inside = Channel{Nothing}(1); release = Channel{Nothing}(1)
    t = Threads.@spawn setprecision(BigFloat, 64) do
        put!(inside, nothing); take!(release); precision(BigFloat)
    end
    take!(inside); seen = precision(BigFloat); put!(release, nothing); inner = fetch(t)
    chk(inner == 64 && precision(BigFloat) == BIGPREC, "GB-M2 precision probe: inner $inner, after $(precision(BigFloat))")
    scope = seen == 64 ? "process-global (another task sees 64)" : seen == BIGPREC ? "task-local (another task sees $BIGPREC)" : "unknown ($seen)"
    nb = length(findall(SETPREC_TOKEN, read(BED_PATH, String)))
    na = length(findall(SETPREC_TOKEN, read(joinpath(S91B, "adapter_aue_a_tabl_mem.jl"), String)))
    chk(nb == 1 && na == 0, "GB-M2 precision: precision setter calls bed_mem.jl $nb (expected 1, load time), adapter $na (expected 0)")
    ok, m = expect_throw(MemoryAccountingViolation, () -> setprecision(() -> memory_rounding_bound(1, 4, 0.002, 1.0, 1.0), BigFloat, 256);
                         want = "precision downgraded")
    chk(ok && precision(BigFloat) == BIGPREC, "GB-M2 precision guard under a lowered default: $m")
    # fixture: the positive control shape (N = 576, 130 slots), checked by verify_memory_settlement and total_matter
    ad = mkad(:C130); cfg = ad.cfg; rng = LabCore.Mulberry(tseed(919206))
    Bv = [10.0 + 90.0 * rng() for _ in 1:576]; Bp = copy(Bv); M = MC.MemoryState(slots_distinct(130)); mem_pre = MC.serialize_memory(cfg, M)
    pref = Ref(300.0); stt = MC.settle_upkeep!(cfg, M, Bp, collect(1:576), pref)
    lo = Float64[x.paid_lo for x in stt.trace if x.purchased]
    sc = SettleCost(length(M.slots), lo, Float64(bsum91(lo)), stt.port_delta, stt.ops, 0)
    tpre = Float64(bsum91(vcat([300.0], Bv))); tpost = Float64(bsum91(vcat([pref[]], Bp))); mem_post = MC.serialize_memory(cfg, M)
    st0 = AM.make_s91b_initial_state(tseed(919206), ad)
    job() = (v = verify_memory_settlement(ad.spec, true, sc, Bv, Bp, 300.0, pref[], tpre, tpost, mem_pre, mem_post);
             (v[1], v[2], v[3], v[4], precision(v[3]), precision(v[4]), AUESeamBed.total_matter(ad, st0), precision(BigFloat)))
    ref = job()
    chk(ref[5] == ref[6] == ref[8] == BIGPREC, "GB-M2 precision: single-threaded reference precision")
    nth = Threads.nthreads()
    chk(nth >= 8, "GB-M2 precision: the concurrency check needs >= 8 threads (got $nth; run with -t 8)")
    seenid = fill(false, Threads.maxthreadid())
    out = tmap91(i -> (seenid[Threads.threadid()] = true; [job() for _ in 1:4]), 1:128)
    nbad = count(r -> r != ref, (r for o in out for r in o))
    chk(nbad == 0, "GB-M2 precision: $nbad of $(4 * 128) concurrent results differ from the single-threaded reference (precision race)")
    chk(precision(BigFloat) == BIGPREC, "GB-M2 precision: default changed after the concurrent run")
    println(io, "PASS GB-M2 BigFloat precision (P1): Julia $(VERSION): the do-block precision setter is $scope; precision setter calls: bed_mem.jl 1 ",
            "(load-time global $BIGPREC), adapter 0; guard rejects a lowered default (256: \"precision downgraded\"); $(4 * 128) concurrent ",
            "verify_memory_settlement + total_matter calls on $nth threads ($(count(seenid)) used; N = 576, kept = $(ref[2])) equal the ",
            "single-threaded result bit for bit, every bound / loss at precision $BIGPREC, default unchanged")
    return true
end

function gate_gbm2(; io = stdout, inj = NamedTuple())
    gate_gbm2_prec(; io = io)
    # depletion fixture: seed 919202, C130 with 130 slots, a single body cell at B = 1.0, env_depl drive (real Phase 1 and 2)
    sd = tseed(919202)
    ad = mkad(:C130; inj = inj)
    base = AM.make_s91b_initial_state(sd, ad)
    st = withmem(base, slots_distinct(130); life = lone_cell_life(base.life; Bv = 1.0))
    r = bedrun(ad, "gbm2-depl", st, AM.make_s91b_inputs(sd, :env_depl, 40))
    ev = [(s, get(x.settle.info, "settle", nothing)) for (s, x) in r.sets if x.alive]
    nev = sum((t === nothing ? 0 : t.upkeep_evicted for (_, t) in ev); init = 0)
    chk(nev >= 1, "GB-M2: no upkeep eviction on the depletion fixture")
    mg = minimum(Float64(x.margin) for (_, x) in r.sets if x.alive)
    println(io, "PASS GB-M2 depletion (seed $sd, C130 x 130 slots, one body cell B = 1.0): upkeep_evicted = $nev over $(length(ev)) alive steps ",
            "(death at $(r.res.ledger.death_step)); every step passed the bed's two-phase checks (min bound - loss = $(gE(mg)))")

    # positive control of the separated bound: 576 cells B_i in [10, 100] (Mulberry(919205)), 130 slots, port 300.0 (unit level)
    ad130 = mkad(:C130; inj = inj); cfg = ad130.cfg; rng = LabCore.Mulberry(tseed(919205))
    Bv = [10.0 + 90.0 * rng() for _ in 1:576]; Bp = copy(Bv); M = MC.MemoryState(slots_distinct(130)); mem_pre = MC.serialize_memory(cfg, M)
    pref = Ref(300.0)
    tot(B, p) = Float64(bsum91(vcat([p], B)))
    tpre = tot(Bv, 300.0)
    stt = MC.settle_upkeep!(cfg, M, Bp, collect(1:576), pref)
    lo = Float64[t.paid_lo for t in stt.trace if t.purchased]
    paid = Float64(bsum91(lo))
    sc = SettleCost(length(M.slots), lo, paid, stt.port_delta, stt.ops, 0)
    vp, kept, bnd, loss = verify_memory_settlement(ad130.spec, true, sc, Bv, Bp, 300.0, pref[], tpre, tot(Bp, pref[]), mem_pre, MC.serialize_memory(cfg, M))
    chk(kept == 130 && length(lo) == 130 && loss <= bnd, "GB-M2 positive control: kept $kept")
    exE = bsum91([pk91(bf91(Bv[i]) - bf91(Bp[i])) for i in 1:576]); pd = pk91(bf91(pref[]) - bf91(300.0)); slo = bsum91(lo)
    cell = pk91(exE - slo); port_side = pk91(slo - pd)
    exact_cells = count(i -> (d = pk91(bf91(Bv[i]) - bf91(Bp[i])); bf91(Float64(d)) == d), 1:576)
    chk(exact_cells == 576, "GB-M2 positive control: $(576 - exact_cells) cells with an inexact total decrement (Sterbenz)")
    println(io, "PASS GB-M2 positive control (N = 576, B_i in [10, 100], kept = 130, port 300.0): passes verify_memory_settlement; ",
            "bound $(gE(bnd)), loss $(gE(loss)) (cell side exact_E - paid $(gE(cell)), port side paid - port_delta $(gE(port_side))), ",
            "bound - loss $(gE(bnd - loss)); every cell's decrement B_pre - B_post exact in Float64 (Sterbenz) 576 / 576")

    # leak injection: matter removed from a body cell after the settlement must be rejected by the separated bound
    l0 = AM.make_s91b_initial_state(tseed(919202), mkad(:C2; inj = inj))
    for (cap, n, port, leak) in ((:C1, 1, :p2p40, 1e-3), (:C130, 130, :p2p40, 0.05), (:C130, 130, 300.0, 1e-10))
        adc = mkad(cap; inj = inj); s1 = withmem(recap(l0, adc), slots_distinct(n))
        p0 = port === :p2p40 ? land_2p40(adc, s1) : port
        s1 = setport(s1, p0)
        cl = Any[]
        run_species!(P2Only(adc), "gbm2-clean", s1, p2in(s1); on_settle = (s, x) -> push!(cl, x))
        x = cl[1]; pp = x.state.life.w.port.reservoir
        chk(x.settle.memory_slots_kept == n && (port !== :p2p40 || pp === RES_HI91), "GB-M2 leak fixture $cap: kept $(x.settle.memory_slots_kept), port_post $pp")
        ok, m = expect_throw(MemoryAccountingViolation, () -> run_species!(P2Only(mkad(cap; inj = inj, inject_leak_amount = leak)), "gbm2-leak", s1, p2in(s1));
                             want = "rounding bound")
        chk(ok, "GB-M2 leak ($cap, kept $n, port_post $pp, leak $leak) not rejected: $m")
        println(io, "PASS GB-M2 leak rejected: kept = $n, port_pre = $(@sprintf("%.17g", p0)), port_post = $(@sprintf("%.17g", pp)), leak = $leak: ",
                "bound $(gE(x.bound)), clean loss $(gE(x.loss)), margin = leak - bound = $(gE(leak - x.bound))")
    end

    # port 2^40, 4 points (C1, kept = 1, Phase 2 only): (a) ends at prevfloat(2^40), (b) ends at 2^40, (c) pre-input nextfloat(2^40),
    # (d) valid prevfloat(2^40) crossing 2^40; (c)(d) -> RunInvalidError with the pre-Phase-2 state intact
    adc = mkad(:C1; inj = inj); s1 = withmem(recap(l0, adc), slots_distinct(1))
    pb = land_2p40(adc, s1); pa = pb - 2.0^-13
    for (name, p0, want) in (("(a)", pa, prevfloat(RES_HI91)), ("(b)", pb, RES_HI91))
        st = setport(s1, p0); cl = Any[]
        r = run_species!(P2Only(adc), "gbm2-port", st, p2in(st); on_settle = (s, x) -> push!(cl, x))
        chk(r.ledger.steps_completed == 1 && cl[1].state.life.w.port.reservoir === want && cl[1].settle.memory_slots_kept == 1,
            "GB-M2 port $name: port_post $(cl[1].state.life.w.port.reservoir), expected $want")
    end
    for (name, p0) in (("(c) pre-input nextfloat(2^40)", nextfloat(RES_HI91)), ("(d) prevfloat(2^40) crossing", prevfloat(RES_HI91)))
        st = setport(s1, p0); d0 = state_digest(adc, st)
        e = try; run_species!(P2Only(adc), "gbm2-port", st, p2in(st)); nothing; catch x; x; end
        chk(e isa RunInvalidError && e.mid_intact && occursin("InvalidResourceError", e.msg), "GB-M2 port $name: $(e === nothing ? "passed" : sprint(showerror, e))")
        chk(state_digest(adc, st) == d0, "GB-M2 port $name: input state changed")
    end
    println(io, "PASS GB-M2 port 2^40: (a) ends at prevfloat(2^40) and (b) ends at 2^40 pass; (c) nextfloat(2^40) and (d) prevfloat(2^40) + paid ",
            "-> InvalidResourceError -> RunInvalidError (run invalid), pre-Phase-2 state bit-identical (mid_intact), input state unchanged")
    return true
end

# ================================================================ GB-M3 (death absorbs, memory frozen)
function gate_gbm3(; io = stdout, inj = NamedTuple())
    sd = tseed(919203)
    ad = mkad(:C2; inj = inj)
    b0 = AM.make_s91b_initial_state(sd, ad)
    st = withmem(b0, [MC.MemSlot(UInt64(100), 0x01, 0x01), MC.MemSlot(UInt64(101), 0x02, 0x00)]; life = famine_life(b0.life; Bv = 0.22))
    ins = inputs_with(sd, 80; g = (0, 0))
    r = bedrun(ad, "gbm3-famine", st, ins); L = r.res.ledger; d = L.death_step
    chk(L.termination == METABOLIC_OR_ORG_DEATH && d !== nothing, "GB-M3: famine fixture did not die")
    x = r.sets[d]; sc = x.settle
    chk(!x.alive && isempty(sc.slot_paid_lo) && sc.memory_upkeep_paid === 0.0 && x.verified_paid === 0.0 && sc.memory_port_delta === 0.0 &&
        sc.memory_settle_ops == 0 && sc.memory_write_ops == 0, "GB-M3: the death step paid / moved / counted memory")
    mid = step_species_pre_settle(ad, before(r, d), ins[d+1], Budget(ad.spec))[1]
    fin = r.res.state
    mpre = AUESeamBed.memory_bytes(ad, mid); mpost = AUESeamBed.memory_bytes(ad, fin)
    chk(memcount(mpre) >= 1, "GB-M3: no kept slot at the death step")
    chk(isequal(body_balances(ad, mid), body_balances(ad, fin)) && isequal(mid.life.w.B, fin.life.w.B) &&
        port_balance(ad, mid) === port_balance(ad, fin) && mpre == mpost && state_digest(ad, mid) == state_digest(ad, fin) &&
        AM.pred_bytes(mid.pred) == AM.pred_bytes(fin.pred),
        "GB-M3: Phase 2 changed the state on the death step")
    chk(x.outflow_pre === x.outflow_post === mid.life.w.port.outflow === fin.life.w.port.outflow,
        "GB-M3: port outflow moved on the death step ($(x.outflow_pre) -> $(x.outflow_post))")
    nlive = 0
    for (s, y) in r.sets
        y.alive || continue
        chk(y.outflow_post === y.outflow_pre + y.settle.memory_port_delta && y.settle.memory_port_delta > 0.0,
            "GB-M3: settling step $s: outflow $(y.outflow_pre) -> $(y.outflow_post), port delta $(y.settle.memory_port_delta)")
        nlive += 1
    end
    rows = r.res.audit.rows
    chk(L.steps_completed == d + 1 && count(q -> q.kind == "commit", rows) == d + 1 && count(q -> q.kind == "input", rows) == d + 1 &&
        !any(q -> q.kind in ("commit", "input") && q.step > d, rows) && rows[end].kind == "termination" && sum(values(r.nset)) == d + 1,
        "GB-M3: steps or commits after the death")
    chk(occursin("mem_paid=0;", rows[end-1].payload) || occursin("mem_paid=0.0", rows[end-1].payload) || occursin("mem_paid=0;mem_port_delta=0;mem_ops=0", rows[end-1].payload),
        "GB-M3: death-step commit row memory fields: $(rows[end-1].payload[max(1, end-80):end])")
    println(io, "PASS GB-M3 famine death (seed $sd, C2, 2 slots, B = 0.22, A = 0, drive (0, 0)): death at step $d with kept = $(memcount(mpre)); ",
            "paid === 0.0, port_delta === 0.0, settle / write ops 0, B_post == B_pre, port_post === port_pre, outflow_post === outflow_pre, ",
            "mem_post == mem_pre, TabL bytes unchanged by Phase 2 (independent Phase 1 snapshot, full state digest equal); 0 steps and 0 commits after death")
    # port outflow tamper (P2): Phase 2 adds to w.port.outflow only (outside digest_excl_settle and the port balance)
    ok, m = expect_throw(MemoryAccountingViolation, () -> run_species!(mkad(:C2; inj = inj, inject_outflow_tamper = :dead), "gbm3-of-dead", st, ins);
                         want = "dead step: port outflow changed")
    chk(ok, "GB-M3 outflow tamper on the death step not rejected: $m")
    stp = Ref(-1)
    ok2, m2 = expect_throw(MemoryAccountingViolation, () -> run_species!(mkad(:C2; inj = inj, inject_outflow_tamper = :live), "gbm3-of-live", st, ins;
                                                                         on_step = (s, _, _) -> (stp[] = s)); want = "!== outflow_pre + memory_port_delta")
    chk(ok2 && stp[] == -1, "GB-M3 outflow tamper on a settling step not rejected at the first step: $m2 (last committed step $(stp[]))")
    println(io, "PASS GB-M3 port outflow (P2): $nlive settling steps outflow_post === outflow_pre + memory_port_delta; outflow + 1.0 on the death step ",
            "rejected (\"$(first(m, 70))...\"); outflow + 2^-20 on a settling step rejected at step 0")
    return true
end

# ================================================================ GB-M4 (no future leak, ctx_key = S90 definition, Y_t boundary,
# p_OFF binding, non-drawn TabL freeze, sequential port saturation)
# S90 definition (experiments/s90_l2l_trm/l2l_trm.jl ctx_key with the identity map; c0r_dev/lib.jl R1IDX): s == 0 -> 64, else bit
# i-1 = r[R1IDX[i], s], where column s of the receptor stream r holds the 8 receptor units after step s-1.
function ctx_key_s90(r::AbstractMatrix{Bool}, s::Int)
    s == 0 && return UInt64(64)
    k = UInt64(0)
    for i in 1:6; r[R1IDX_S90[i], s] && (k |= UInt64(1) << (i - 1)); end
    return k
end
full_slots() = [MC.MemSlot(UInt64(k), UInt8(a), UInt8((k + a) % 2)) for k in 0:64 for a in 1:2]   # 130 slots: every key, both patches

function gbm4_trace(ad, st0, ins, tag)
    r = bedrun(ad, "gbm4-$tag", st0, ins)
    S = length(ins); rm_ = falses(8, S)
    for s in 1:S-1; haskey(r.states, s - 1) && (rm_[:, s] .= r.states[s-1].life.circuit.active[1:8]); end
    nk = 0; ndiff = 0
    for s in 0:S-1
        haskey(r.states, s) || break
        rec = r.states[s].last_rec; rec.drawn || continue
        s >= 1 && chk(collect(rm_[:, s]) == before(r, s).life.circuit.active[1:8], "GB-M4 $tag: stream column $s")
        k90 = s == 0 ? UInt64(64) : ctx_key_s90(rm_, s)
        chk(rec.k == k90, "GB-M4 $tag: ctx_key $(rec.k) != S90 definition $k90 at step $s")
        nw = r.states[s].life.circuit.active
        s >= 1 && any(i -> nw[R1IDX_S90[i]] != before(r, s).life.circuit.active[R1IDX_S90[i]], 1:6) && (ndiff += 1)
        nk += 1
    end
    return (r = r, nk = nk, ndiff = ndiff)
end

# p_OFF === p_f32[a_t] before Y_t (independent reference prediction on the state before the step), the pending write carries the
# same bits; drawn steps update TabL (= reference), non-drawn steps leave it bit-identical (neither update nor decay).
function tabl_record_checks(t, tag)
    nd = 0; nn = 0
    for s in sort(collect(keys(t.r.states)))
        st = t.r.states[s]; q = st.last_rec; prev = before(t.r, s); q.live_exec || continue
        if q.drawn
            rt = reftab(prev.pred)
            b1 = ref_predict(rt, q.k, 1); b2 = ref_predict(rt, q.k, 2)
            chk(q.p1_base64 === b1 && q.p2_base64 === b2 && q.p1_base === Float32(b1) && q.p2_base === Float32(b2),
                "GB-M4 $tag: p_f32 at step $s != the reference prediction from the state before the step")
            poff = q.a == 1 ? q.p1_base : q.p2_base
            (st.cfg.C > 0) && chk(st.pending_write.p_base === poff && st.pending_write.a == q.a == q.a_draw,
                "GB-M4 $tag: p_OFF in the pending write !== p_f32[a_t] at step $s")
            chk(AM.pred_bytes(st.pred) == ref_pred_bytes(ref_update!(rt, q.k, q.a_draw, q.Y_t)), "GB-M4 $tag: drawn-step TabL update at step $s")
            nd += 1
        else
            chk(AM.pred_bytes(st.pred) == AM.pred_bytes(prev.pred), "GB-M4 $tag: TabL changed (update / decay) on the non-drawn step $s")
            nn += 1
        end
        chk(q.pool1r === st.life.pool[1] && q.pool2r === st.life.pool[2] && q.sat1 == (q.over1 > 0.0) && q.sat2 == (q.over2 > 0.0),
            "GB-M4 $tag: saturation replay record at step $s")
    end
    return (nd = nd, nn = nn)
end

# fixture seed: the first test seed (ascending) whose two full-memory traces (b.perm, cross!(b.perm)) both have a drawn step with
# old != nw on the 6 packed receptors (the full 130-slot memory dies of upkeep within ~25 steps; on some seeds old == nw throughout)
function gate_gbm4(; io = stdout, inj = NamedTuple(), steps = 300)
    ad = mkad(:C130; inj = inj)
    sd = 0; ins = StampedInput[]; T = nothing; nskip = 0
    for s0 in TEST_SEEDS
        b0 = AM.make_s91b_initial_state(tseed(s0), ad)
        ins = AM.make_s91b_inputs(s0, :env_stat, steps)
        lc = deepcopy(b0.life); LabCore.cross!(lc.b.perm)
        chk(lc.b.perm != b0.life.b.perm, "GB-M4: cross! did not change b.perm")
        T = tmap91(x -> gbm4_trace(ad, x[1], ins, x[2]), [(withmem(b0, full_slots()), "perm"), (withmem(b0, full_slots(); life = lc), "cross")])
        all(t -> t.nk > 0 && t.ndiff > 0, T) && (sd = s0; break)
        nskip += 1
    end
    chk(sd != 0, "GB-M4: no drawn step / no step where old and nw differ on the 6 packed receptors (all test seeds)")
    println(io, "PASS GB-M4 ctx_key = S90 definition (old = receptors after step s-1, R1IDX (1,2,3,4,7,8), s = 0 -> 64) on every drawn step ",
            "(seed $sd, the first test seed with old != nw steps on both traces; $nskip earlier test seeds checked, ctx_key equal there too): ",
            "b.perm $(T[1].nk) steps ($(T[1].ndiff) with old != nw on the packed bits), cross!(b.perm) $(T[2].nk) steps ($(T[2].ndiff))")
    # fixed old, changed current y: ctx_key, p_f32, p_pre, pi, drawn patch bit-identical (through Phase 1, pools rewritten; and on the hook)
    r = T[1].r; bud = Budget(ad.spec); ncmp = 0; nydiff = 0
    hs = sort([s for (s, st) in r.states if st.last_rec.drawn && (st.last_rec.hit1 || st.last_rec.hit2) && s >= 1])
    chk(!isempty(hs), "GB-M4: no drawn step with a memory hit")
    for s in hs[1:min(6, end)]
        prev = before(r, s); rec = r.states[s].last_rec; pw0 = r.states[s].pending_write
        for pool in ([0.0, 0.0], [0.1, 0.0], [0.0, 0.1], [0.1, 0.1], [0.03, 0.07], [0.07, 0.03])
            l = deepcopy(prev.life); l.pool .= pool
            v = withlife(prev, l)
            mid = step_species_pre_settle(ad, v, ins[s+1], bud)[1]; q = mid.last_rec
            q.drawn || continue
            chk(q.k === rec.k && q.p1 === rec.p1 && q.p2 === rec.p2 && q.pi1 === rec.pi1 && q.pi2 === rec.pi2 && q.a_draw == rec.a_draw &&
                q.p1_base === rec.p1_base && q.p2_base === rec.p2_base && q.p1_base64 === rec.p1_base64 && q.p2_base64 === rec.p2_base64 &&
                q.hit1 == rec.hit1 && q.hit2 == rec.hit2 && mid.pending_write.p_base === pw0.p_base && mid.pending_write.p_pre === pw0.p_pre,
                "GB-M4: step $s, pools $pool: ctx_key / p / pi / patch changed with the current y")
            ncmp += 1; (q.y1, q.y2) != (rec.y1, rec.y2) && (nydiff += 1)
        end
        b = prev.life.b; m1, m2 = patch_motors(b)
        ref = nothing
        for y in ([0.0, 0.0, 0.0], [5.0, 0.0, 0.0], [0.0, 5.0, 0.0], [3.0, 3.0, 0.0])
            box = AM._Box(AM.NOREC)
            AM._make_draw(box, ad, prev, rec.u)([m1, m2], [m1, m2], m1, nothing, b, nothing, nothing, nothing, y, prev.life.circuit.active)
            x = box.rec
            t = (x.k, x.p1, x.p2, x.pi1, x.pi2, x.a_draw, x.p1_base, x.p2_base)
            ref === nothing && (ref = t)
            chk(t === ref && x.k == rec.k, "GB-M4 hook: step $s, y $y: ctx_key / p / pi / patch changed with y")
        end
    end
    chk(ncmp >= 3 && nydiff >= 1, "GB-M4: too few drawn pool variants ($ncmp, $nydiff with another y)")
    println(io, "PASS GB-M4 no future leak: $ncmp drawn Phase 1 variants with rewritten pools ($nydiff with another current y) at $(min(6, length(hs))) hit steps ",
            "and 4 current-y vectors on the hook: ctx_key, TabL p_base64 / p_f32, p_pre, pi, drawn patch and the pending (p_pre, p_OFF) bit-identical")
    # Y_t is y[a_t] > 0 in the selected-action frame, recorded apart from the harvest take of the executed patch
    nat = [(s, st.last_rec) for t in T for (s, st) in t.r.states if st.last_rec.drawn && st.last_rec.Y_t && st.last_rec.take == 0.0]
    for t in T, (s, st) in t.r.states
        q = st.last_rec; q.drawn || continue
        chk(q.Y_t == ((q.a_draw == 1 ? q.y1 : q.y2) > 0), "GB-M4: Y_t != (y[a_t] > 0) at step $s")
    end
    # boundary fixture y[a_t] > 0 and take == 0.0 (as S91a): the executed patch separated from the drawn one (route_det) at a drawn
    # step whose DET patch differs, pools rewritten (DET patch y = 0, drawn patch y = 5); production adapter on the same state as contrast.
    adr = mkad(:C130; inj = inj, route_det = true); found = false
    for s in sort([s for (s, st) in r.states if st.last_rec.drawn && st.last_rec.det_patch != st.last_rec.a_draw])
        q0 = r.states[s].last_rec; prev = before(r, s)
        l = deepcopy(prev.life); l.pool[q0.det_patch] = 0.0; l.pool[q0.a_draw] = 0.1
        v = withlife(prev, l)
        q = step_species_pre_settle(adr, v, ins[s+1], bud)[1].last_rec
        (q.drawn && q.det_patch == q0.det_patch && q.a_draw == q0.a_draw) || continue
        qp = step_species_pre_settle(ad, v, ins[s+1], bud)[1].last_rec
        chk(q.a == q0.det_patch && (q.a == 1 ? q.y1 : q.y2) == 0.0 && (q.a_draw == 1 ? q.y1 : q.y2) == 5.0 && q.Y_t == true && q.take === 0.0,
            "GB-M4 Y_t boundary: step $s: Y_t $(q.Y_t), take $(q.take), a $(q.a), a_draw $(q.a_draw)")
        chk(qp.drawn && qp.a == qp.a_draw == q0.a_draw && qp.Y_t == true && qp.take > 0.0, "GB-M4 Y_t boundary contrast at step $s")
        found = true
        println(io, "PASS GB-M4 Y_t boundary: natural y[a_t] > 0 & take == 0 steps: $(length(nat)) (unreachable with executed = drawn); fixture step $s ",
                "(pools: DET patch $(q.a) y = 0, drawn patch $(q.a_draw) y = 5; executed = DET): Y_t == true and take == 0.0 recorded separately; ",
                "production adapter on the same state: executed = drawn, take $(g6(qp.take)) > 0; Y_t == (y[a_t] > 0) on every drawn step")
        break
    end
    chk(found, "GB-M4 Y_t boundary: no drawn step with DET patch != drawn patch")
    # harvest on every alive step: non-drawn steps with take > 0 rerun with drive (0, 0): pool_post[k] === pool_pre[k] - take_k
    # (a third natural trace: seed 919204, the same adapter, empty memory, has non-drawn single-patch steps)
    sd4 = tseed(919204); ins4 = AM.make_s91b_inputs(sd4, :env_stat, steps)
    T4 = (r = bedrun(ad, "gbm4-take", AM.make_s91b_initial_state(sd4, ad), ins4), ins = ins4)
    TT = [[(r = t.r, ins = ins) for t in T]; T4]
    ntk = 0; nnd = 0; tot_all = 0.0; tot_drawn = 0.0
    for t in TT, (s, st) in t.r.states
        q = st.last_rec
        chk(q.take_all === q.take1 + q.take2 && (!q.drawn || q.take === (q.a == 1 ? q.take1 : q.take2)), "GB-M4 take record at step $s")
        tot_all += q.take_all; q.drawn && (tot_drawn += q.take)
    end
    for t in TT, s in sort([s for (s, st) in t.r.states if !st.last_rec.drawn && st.last_rec.take_all > 0.0])
        nnd += 1; ntk >= 8 && continue
        prev = before(t.r, s); si = t.ins[s+1]
        mid = step_species_pre_settle(ad, prev, replace_g(si, (0, 0)), bud)[1]; q = mid.last_rec; q0 = t.r.states[s].last_rec
        chk(!q.drawn && q.take_all === q0.take_all && q.take1 === q0.take1 && q.take2 === q0.take2, "GB-M4 take: step $s rerun with drive (0, 0) differs")
        for k in 1:2
            tk = k == 1 ? q.take1 : q.take2
            chk(mid.life.pool[k] === (tk > 0.0 ? prev.life.pool[k] - tk : prev.life.pool[k]),
                "GB-M4 take: step $s patch $k: pool $(prev.life.pool[k]) -> $(mid.life.pool[k]), recorded take $tk")
        end
        ntk += 1
    end
    chk(ntk >= 1, "GB-M4 take: no non-drawn alive step with take > 0")
    println(io, "PASS GB-M4 harvest on every alive step: $nnd non-drawn steps with take > 0; $ntk of them rerun with drive (0, 0): ",
            "pool_post === pool_pre - take per patch (life's own pools); take_all = take1 + take2 on every step; total take ",
            "$(g6(tot_all)) over all steps vs $(g6(tot_drawn)) over drawn steps only")
    # p_OFF binding and the TabL freeze on non-drawn steps, on the three traces (codex P6, spec §5 GB-M4)
    C = [tabl_record_checks(t, tg) for (t, tg) in zip(TT, ("perm", "cross", "take"))]
    chk(sum(c.nd for c in C) > 0 && sum(c.nn for c in C) > 0, "GB-M4: no drawn / non-drawn live step for the TabL record checks")
    println(io, "PASS GB-M4 p_OFF === p_f32[a_t] before Y_t: on $(sum(c.nd for c in C)) drawn steps p_base64 / p_f32 = the independent reference prediction ",
            "from the state before the step, the pending write carries the same Float32 bits (C130), TabL updated = reference; on $(sum(c.nn for c in C)) ",
            "non-drawn live steps TabL bytes bit-identical (no update, no decay); saturation replay pools === the life's pools on every live step")
    gbm4_saturation(; io = io, inj = inj, T4 = T4)
    return true
end

# Sequential port saturation (claude P3 / codex P4): pure units of sat_seq! and real Phase 1 fixtures against core/one_life.jl.
function gbm4_saturation(; io = stdout, inj = NamedTuple(), T4)
    U = U91; cap = 50 * U
    chk(cap === 1.0, "GB-M4 saturation: 50 U !== 1.0")
    # (i) unit: port 0.05 < g1 U = 0.1, pool [1.0, 0.0], g (5, 5): k = 1 takes 0.05, over_1 = 0.05 > 0 is returned and k = 2 takes it
    p = LabCore.Port(0.05); pool, ov, sat = AM.sat_seq!(p, [1.0, 0.0], (5, 5), U)
    par = 0.0 + max(0.0, min(5.0 * U, 0.05 - min(5.0 * U, 0.05)))          # a parallel (non-sequential) form: k = 2 sees the port after k = 1's take only
    chk(sat == [true, false] && ov[1] > 0.0 && pool[1] === 1.0 && pool[2] === min(5.0 * U, ov[1]) && pool[2] === ov[1] && pool[2] > par && p.reservoir === 0.0,
        "GB-M4 saturation unit (i): sat $sat, over $ov, pools $pool, parallel $par, port $(p.reservoir)")
    # (ii) unit: pool exactly 50 U after the intake -> over == 0.0, sat false; nextfloat -> over > 0, sat true
    x = 1.0 - 5.0 * U
    chk(x + 5.0 * U === 1.0 && nextfloat(x) + 5.0 * U > 1.0, "GB-M4 saturation unit (ii): fixture arithmetic")
    pz, oz, sz = AM.sat_seq!(LabCore.Port(300.0), [x, 0.0], (5, 0), U)
    pn, on, sn = AM.sat_seq!(LabCore.Port(300.0), [nextfloat(x), 0.0], (5, 0), U)
    chk(oz[1] === 0.0 && !sz[1] && pz[1] === 1.0 && on[1] > 0.0 && sn[1] && pn[1] === 1.0 && !sz[2] && !sn[2],
        "GB-M4 saturation unit (ii): over $(oz[1]) / $(on[1]), sat $(sz[1]) / $(sn[1])")
    # real Phase 1: states of the empty-memory trace (seed 919204) with the pools / port rewritten; the production core's own pools
    # nl.pool are compared with the replay inside Phase 1 and here
    ad = mkad(:C130; inj = inj); bud = Budget(ad.spec); r = T4.r; ins = T4.ins
    fi = nothing; fb = nothing
    for s in sort(collect(keys(r.states)))
        s >= 1 || continue
        prev = before(r, s); AUESeamBed.is_alive(ad, prev) || continue
        if fi === nothing
            l = deepcopy(prev.life); l.pool .= [cap, 0.0]; l.w.port.reservoir = 0.0
            mid = step_species_pre_settle(ad, withlife(prev, l), replace_g(ins[s+1], (5, 5)), bud)[1]; q = mid.last_rec
            if q.live_exec && q.sat1 && q.over1 > 0.0 && q.take2 == 0.0 && mid.life.pool[1] === cap &&
               q.over1 < 5.0 * U && mid.life.pool[2] === q.over1 && q.pool2r === mid.life.pool[2] && q.pool1r === mid.life.pool[1]
                fi = (s, q.over1, mid.life.pool[2])
            end
        end
        if fb === nothing
            q0 = r.states[s].last_rec
            if q0.take1 == 0.0
                res = Any[]
                for x0 in (x, nextfloat(x))
                    l = deepcopy(prev.life); l.pool .= [x0, 0.0]; l.w.port.reservoir = 300.0
                    mid = step_species_pre_settle(ad, withlife(prev, l), replace_g(ins[s+1], (5, 0)), bud)[1]; q = mid.last_rec
                    push!(res, (q, mid.life.pool[1]))
                end
                (qz, plz), (qn, pln) = res
                if qz.live_exec && qn.live_exec && qz.take1 == 0.0 && qn.take1 == 0.0
                    chk(qz.over1 === 0.0 && !qz.sat1 && plz === 1.0 && qz.pool1r === plz && qn.over1 > 0.0 && qn.sat1 && pln === 1.0 && qn.pool1r === pln,
                        "GB-M4 saturation 50 U boundary (real Phase 1, step $s): over $(qz.over1) / $(qn.over1), sat $(qz.sat1) / $(qn.sat1), pools $plz / $pln")
                    fb = (s, qn.over1)
                end
            end
        end
        fi !== nothing && fb !== nothing && break
    end
    chk(fi !== nothing, "GB-M4 saturation: no real Phase 1 fixture with port exhaustion at k = 1 and over_1 > 0 reaching k = 2")
    chk(fb !== nothing, "GB-M4 saturation: no real Phase 1 fixture for the 50 U boundary (patch 1 not harvested)")
    println(io, "PASS GB-M4 sequential port saturation (claude P3 / codex P4): unit (i) port 0.05 < g1 U: over_1 = $(g6(ov[1])) returned and taken by k = 2 ",
            "(pool_2 $(g6(pool[2])) vs parallel form $(g6(par))); unit (ii) pool == 50 U -> over === 0.0, sat false, nextfloat -> over > 0, sat true; ",
            "real Phase 1 (seed 919204): step $(fi[1]) port 0, pools [50 U, 0], g (5, 5): sat1, over_1 = $(gE(fi[2])) < g2 U -> nl.pool[2] = $(gE(fi[3])) === over_1 ",
            "(k = 1 exhausted the port, k = 2 took exactly the returned over_1; the production core's pools equal the sequential replay); step $(fb[1]) pool_1 = 50 U - g1 U: over === 0.0 / nextfloat over = $(gE(fb[2])) > 0, ",
            "nl.pool[1] === 50 U in both, replayed pools === nl.pool")
    return true
end

# ================================================================ GB-M5 (no free holding on non-drawn steps; replay)
function gate_gbm5(; io = stdout, inj = NamedTuple(), steps = 450)
    sd = tseed(919201)
    ad = mkad(:C2; inj = inj)
    mk() = withmem(AM.make_s91b_initial_state(sd, ad), [MC.MemSlot(UInt64(100), 0x01, 0x01), MC.MemSlot(UInt64(101), 0x02, 0x00)])
    ins = AM.make_s91b_inputs(sd, :env_stat, steps)
    r = bedrun(ad, "gbm5", mk(), ins); L = r.res.ledger
    chk(all(==(1), values(r.nset)) && length(r.nset) == L.steps_completed == count(q -> q.kind == "commit", r.res.audit.rows),
        "GB-M5: not exactly one settlement per step")
    nnd = 0; nd = 0
    for s in 0:L.steps_completed-1
        x = r.sets[s]; x.alive || continue
        kpre = length(before(r, s).M.slots); kpre >= 1 || continue
        sc = x.settle; rec = x.state.last_rec
        chk(length(sc.slot_paid_lo) == sc.memory_slots_kept >= 1 && x.verified_paid >= sc.memory_slots_kept * K91 &&
            sc.memory_upkeep_paid === x.verified_paid && sc.memory_settle_ops > 0, "GB-M5: step $s (kept before $kpre): no prepaid settlement")
        chk(x.outflow_post === x.outflow_pre + sc.memory_port_delta, "GB-M5: step $s port outflow != outflow_pre + port delta")
        rec.drawn ? (nd += 1) : (nnd += 1)
    end
    chk(nnd >= 1, "GB-M5: no non-drawn step with a kept slot")
    paidrows = count(q -> q.kind == "commit" && !occursin("mem_paid=0;", q.payload), r.res.audit.rows)
    rp = replay_from_audit(ad, mk(), r.res.audit)
    chk(rp.final_digest == r.res.final_digest && rp.ledger.cumulative_memory_upkeep === L.cumulative_memory_upkeep &&
        rp.ledger.cumulative_memory_ops == L.cumulative_memory_ops, "GB-M5: replay_from_audit differs")
    for kind in ("input", "commit")
        ta = deepcopy(r.res.audit); i = findall(q -> q.kind == kind, ta.rows)[3]; o = ta.rows[i]
        j = findfirst(c -> isdigit(c), collect(o.payload[findfirst(kind == "input" ? "u64:" : "mem_paid=", o.payload)[end]+1:end]))
        pos = findfirst(kind == "input" ? "u64:" : "mem_paid=", o.payload)[end] + j
        ch = o.payload[pos] == '1' ? '2' : '1'
        ta.rows[i] = AuditRow(o.seq, o.kind, o.step, o.payload[1:pos-1] * ch * o.payload[pos+1:end], o.prev_hash, o.hash)
        ok, m = expect_throw(ChainIntegrityError, () -> replay_from_audit(ad, mk(), ta)); chk(ok, "GB-M5: 1-character $kind tamper: $m")
    end
    println(io, "PASS GB-M5 (seed $sd, C2, 2 kept slots never read): one prepaid settlement per step on all $(L.steps_completed) steps; ",
            "$nnd non-drawn and $nd drawn alive steps with kept >= 1 each paid >= kept * K_mem and moved the port outflow by exactly the port delta (commit rows with mem_paid > 0: $paidrows); ",
            "replay_from_audit equal (state incl. TabL, cumulative memory upkeep $(g6(L.cumulative_memory_upkeep)), ops); 1-character input / commit tampers rejected")
    return true
end

# ================================================================ GB-M6 (M -> K independence on the production Phase 1; reachable R1 write
# -> R-MID hit -> executed patch divergence)
function gate_gbm6(; io = stdout, inj = NamedTuple(), steps = 600)
    sd = tseed(919204)
    ad = mkad(:C130; inj = inj); ad0 = mkad(:C0_B8; inj = inj)
    ins = AM.make_s91b_inputs(sd, :env_stat, steps)
    r = bedrun(ad, "gbm6", AM.make_s91b_initial_state(sd, ad), ins)
    W = sort([s for (s, x) in r.sets if haskey(x.settle.info, "write") && (x.settle.info["write"].appended || x.settle.info["write"].replaced)])
    chk(!isempty(W), "GB-M6: no R1 write from the empty memory in $steps steps")
    # (ii) trajectory reconstruction: the recorded drawn-step (k, a_t, Y_t) of the C130 run alone rebuild TabL (independent reference)
    # at every prefix and the last step
    rt = RefTab(); nrec = 0; nm = 0
    for s in sort(collect(keys(r.states)))
        q = r.states[s].last_rec
        q.drawn && (ref_update!(rt, q.k, q.a_draw, q.Y_t); nrec += 1)
        isempty(before(r, s).M.slots) || (nm += 1)
        chk(AM.pred_bytes(r.states[s].pred) == ref_pred_bytes(rt), "GB-M6: M -> K: TabL at step $s != the reconstruction from the recorded (k, a_t, Y_t) (memory kept $(length(before(r, s).M.slots)))")
    end
    chk(AM.pred_bytes(r.res.state.pred) == ref_pred_bytes(rt) && nm > 0, "GB-M6: M -> K: final TabL / no step with a non-empty memory")
    # (i) the production Phase 1 on the same (life, tab_old, k, a_t, Y_t) with the empty vs a non-empty memory (130 slots, every key):
    # u = 0 (a_t = 1) and u = 1 - 2^-53 (a_t = 2) select the same patch on both; the returned TabL bytes are identical
    bud = Budget(ad.spec); ncase = 0; nhit = 0
    ds = sort([s for (s, st) in r.states if st.last_rec.drawn && !isempty(before(r, s).M.slots)])
    for s in ds[1:min(6, end)], u in (0.0, 1.0 - 2.0^-53)
        prev = before(r, s); si = replace_ru(ins[s+1], ru_of(u))
        me = step_species_pre_settle(ad, withmem(prev, MC.MemSlot[]), si, bud)[1]
        mf = step_species_pre_settle(ad, withmem(prev, full_slots()), si, bud)[1]
        mo = step_species_pre_settle(ad, prev, si, bud)[1]
        qe = me.last_rec; qf = mf.last_rec
        chk(qe.drawn && qf.drawn && qe.a_draw == qf.a_draw == (u == 0.0 ? 1 : 2) && qe.k === qf.k && qe.Y_t == qf.Y_t,
            "GB-M6: M -> K fixture: (k, a_t, Y_t) not the same on the empty / full memory at step $s")
        want = ref_pred_bytes(ref_update!(reftab(prev.pred), qe.k, qe.a_draw, qe.Y_t))
        chk(AM.pred_bytes(me.pred) == AM.pred_bytes(mf.pred) == AM.pred_bytes(mo.pred) == want,
            "GB-M6: M -> K: the Phase 1 TabL differs between the empty and a non-empty memory at step $s (u = $u)")
        (qf.hit1 || qf.hit2) && (nhit += 1); ncase += 1
    end
    chk(ncase >= 2 && nhit >= 1, "GB-M6: M -> K fixture: too few cases ($ncase) / no memory hit on the full memory")
    println(io, "PASS GB-M6 M -> K independence (claude P5 / codex P7): (ii) the C130 run's TabL (seed $sd, $(length(keys(r.states))) steps, $nm with kept >= 1) ",
            "= the independent reconstruction from its $nrec recorded drawn (k, a_t, Y_t) at every prefix and the last step; (i) production Phase 1 at $(ncase ÷ 2) ",
            "drawn steps x u in {0, 1 - 2^-53}: empty / run's own / full 130-slot memory ($nhit with a hit) -> identical TabL bytes = reference update")
    for tw in W
        pw = r.states[tw].pending_write; rw = r.states[tw].last_rec
        chk(pw.drawn && r.sets[tw].settle.info["write"].miss && pw.k == rw.k && pw.a == rw.a_draw, "GB-M6: write record at $tw")
        pp = rw.a_draw == 1 ? rw.p1 : rw.p2
        chk((rw.Y_t && pp < 0.5f0) || (!rw.Y_t && pp > 0.5f0), "GB-M6: R1 write at $tw without a strict misprediction (p_pre $pp, Y_t $(rw.Y_t))")
        ts = [s for s in sort(collect(keys(r.states))) if s > tw && (q = r.states[s].last_rec; q.drawn && q.k == pw.k && (pw.a == 1 ? q.hit1 : q.hit2))]
        isempty(ts) && continue
        th = ts[1]; q = r.states[th].last_rec
        chk(any(x -> x.ctx_key == pw.k && x.action == UInt8(pw.a), before(r, th).M.slots), "GB-M6: slot not kept at the hit")
        pon = Float64(q.pi1); poff = Float64(MC.pi_u4(q.p1_base, q.p2_base)[1])
        pon == poff && continue
        lo, hi = minmax(pon, poff); u = lo; ru = ru_of(u)
        chk(lo <= u_of(ru) < hi, "GB-M6: draw outside [min, max)")
        si = replace_ru(ins[th+1], ru); prev = before(r, th)
        ron = bedrun(ad, "gbm6-on", prev, [si]); roff = bedrun(ad0, "gbm6-off", recap(prev, ad0), [si])
        qon = ron.states[th].last_rec; qoff = roff.states[th].last_rec
        chk(qon.drawn && qoff.drawn && Float64(qon.pi1) == pon && Float64(qoff.pi1) == poff && (pw.a == 1 ? qon.hit1 : qon.hit2) && !qoff.hit1 && !qoff.hit2,
            "GB-M6: the hit step did not recompute the recorded pi (ON $(qon.pi1), OFF $(qoff.pi1))")
        aon = u < pon ? 1 : 2; aoff = u < poff ? 1 : 2
        actson = AM.onelife_acts(ron.states[th].life); actsoff = AM.onelife_acts(roff.states[th].life)
        chk(aon != aoff, "GB-M6: design error (no divergence expected)")
        chk(qon.a == aon && qoff.a == aoff && aon in actson && !((3 - aon) in actson) && aoff in actsoff && !((3 - aoff) in actsoff),
            "GB-M6: executed patch C130 $(qon.a) (acts $actson), C0_B8 $(qoff.a) (acts $actsoff); expected $aon / $aoff")
        cz = cause91(qon.a, qon.u, MC.pi_u4(qon.p1_base, qon.p2_base)[1], qon.hit1 || qon.hit2)
        chk(cz == "R-MID", "GB-M6: first-divergence cause on the R-MID fixture is $cz")
        # cause unit checks: pi_ON 0.625, pi_OFF 0.5, pi_C0 0.75, u 0.6875 -> a_ON 2 = a_OFF 2, a_C0 1: economic; u 0.5625 -> a_ON 1, a_OFF 2: R-MID
        u1 = 0.6875; chk((u1 < 0.625 ? 1 : 2) == 2 && (u1 < 0.75 ? 1 : 2) == 1, "GB-M6 cause: counterexample design")
        chk(cause91(2, u1, 0.5f0, true) == "economic", "GB-M6 cause: (0.625, 0.5, 0.75, 0.6875) is not economic")
        chk(cause91(1, 0.5625, 0.5f0, true) == "R-MID", "GB-M6 cause: (0.625, 0.5, u 0.5625) is not R-MID")
        chk(cause91(1, 0.5625, 0.5f0, false) == "economic", "GB-M6 cause: no hit must be economic")
        chk(cause91(2, 0.5, 0.5f0, true) == "economic" && cause91(1, prevfloat(0.5), 0.5f0, true) == "economic", "GB-M6 cause: u boundary at pi_OFF")
        println(io, "PASS GB-M6 (seed $sd, C130 from empty memory): TabL strict misprediction -> R1 write at step $tw (key $(pw.k), patch $(pw.a), Y_t $(rw.Y_t), p_pre $(g6(pp))), ",
                "R-MID hit at step $th (same key and patch); u = $(g6(u)) in [min, max) of pi_ON $(g6(pon)) / pi_OFF $(g6(poff)): ",
                "executed patch C130 $(qon.a), C0_B8 $(qoff.a) (same prefix state incl. TabL), both acted on the body; first-divergence cause R-MID ",
                "(a_ON != a_OFF on the C run's own pi_OFF); cause units: (pi_ON 0.625, pi_OFF 0.5, pi_C0 0.75, u 0.6875) -> economic, u 0.5625 -> R-MID, no hit -> economic")
        return true
    end
    error("GB-M6: no R1 write followed by an R-MID hit with pi_ON != pi_OFF in $steps steps")
end

# ================================================================ smoke
const GATES91 = (("4-seam", gate_4seam), ("GB-M0", gate_gbm0), ("GB-M1", gate_gbm1), ("GB-M2", gate_gbm2), ("GB-M3", gate_gbm3),
                 ("GB-M4", gate_gbm4), ("GB-M5", gate_gbm5), ("GB-M6", gate_gbm6), ("units", (; io) -> gate_units(; io = io)))
function smoke_gates(io)
    for (name, g) in GATES91
        t0 = time()
        try
            g(; io = io)
        catch e
            error("$name: $(first(sprint(showerror, e), 600))")
        end
        @printf(io, "  (%s %.0f s)\n", name, time() - t0); flush(io)
    end
end
function smoke91b()
    t0 = time(); io = IOBuffer()
    tee(s) = (print(io, s); print(s); flush(stdout))
    ok = true
    try
        sb = IOBuffer()
        try
            smoke_gates(sb)
        finally
            tee(String(take!(sb)))
        end
    catch e
        tee("GATE FAILURE: " * sprint(showerror, e) * "\n"); ok = false
    end
    ok && tee("ALL GATES PASS (4-seam regression, GB-M0..GB-M6, units P1-P4/P6). No run metrics and no E1-E3 computed in smoke; no environment drive on 910201..910248.\n")
    tee(@sprintf("time: %.0f s, threads %d\n", time() - t0, Threads.nthreads()))
    write(joinpath(OUT91, "smoke.out"), String(take!(io)))
    ok || exit(1)
end

# ================================================================ run (spec §4, §6); not executed before the independent I-R
# gate priority (spec §6): the NC log counts only if it ends with the all-failed line and records the SHA-256 of the 7 files exactly
# once each ("sha256 <name> <hex>"), all equal to the files now on disk; returns nothing or the reason
const NCFILES91B = (("adapter_aue_a_tabl_mem.jl", joinpath(S91B, "adapter_aue_a_tabl_mem.jl")), ("s91b_run.jl", joinpath(S91B, "s91b_run.jl")),
                    ("neg_controls.jl", joinpath(S91B, "neg_controls.jl")), ("species_aue_a_tabl_mem.toml", joinpath(S91B, "species_aue_a_tabl_mem.toml")),
                    ("../s91_aue_memory/bed_mem.jl", BED_PATH), ("../s90_l2l_trm/mem_core.jl", joinpath(LAB91, "experiments", "s90_l2l_trm", "mem_core.jl")),
                    ("../../core/one_life.jl", joinpath(LAB91, "core", "one_life.jl")))
const NCLAST91B = "negative controls: all 14 failed at their intended gates"
# the 14 expected case rows (id, gate, exception type, failure fragment), written here independently of neg_controls.jl's NCCASES;
# a row is "<id> gate=<gate> expected=<type> containing <repr(fragment)> got: <message containing fragment> => ok (<n> s)"
const NCPH2MSG91B = "Phase 2 wrote outside {body balances, port, memory}"
const NCEXPECT91B = (
    ("NC-M1a", "GB-M1", "MemoryAccountingViolation", "memory surplus bytes not zero"),
    ("NC-M1b", "GB-M1", "ErrorException", "memory read on C_spec = 0"),
    ("NC-M1c", "4-seam", "ErrorException", "AUE-B per-step digests differ from direct NestingCPCC"),
    ("NC-M2a", "bed_mem (GB-M5 run)", "MemoryAccountingViolation", "(fictitious payment)"),
    ("NC-M2b", "bed_mem (GB-M5 run)", "MemoryAccountingViolation", "reported port delta"),
    ("NC-M2c", "bed_mem (P2Only, kept 0)", "MemoryAccountingViolation", "memory_upkeep_paid 1.0 !== verified 0.0"),
    ("NC-M3", "GB-M4", "ErrorException", "!= S90 definition"),
    ("NC-M4", "bed_mem (GB-M5)", "MemoryAccountingViolation", "(unpaid holding)"),
    ("NC-M5", "GB-M6", "ErrorException", "GB-M6: executed patch"),
    ("NC-M6", "bed_mem is_alive (GB-M5 run)", "MemoryAccountingViolation", "alive judgement false disagrees with body cells"),
    ("NC-M7a", "bed_mem digest_excl_settle (GB-M5 run; TabL array, after the circuit sub-case)", "MemoryAccountingViolation", NCPH2MSG91B),
    ("NC-M7b", "bed_mem digest_excl_settle (GB-M5 run)", "MemoryAccountingViolation", NCPH2MSG91B),
    ("NC-M8", "bed_mem mem_pre == mem_init (GB-M6 run)", "MemoryAccountingViolation", "Phase 1 wrote the memory bytes (early write)"),
    ("NC-M9", "GB-M6 (production Phase 1 M -> K, trajectory reconstruction)", "ErrorException", "GB-M6: M -> K"),
)
length(NCEXPECT91B) == 14 || error("NCEXPECT91B: expected 14 cases")
# every line starting with "NC-" is a case row: the 14 ids each exactly once, no other id; each row carries its intended gate,
# type and fragment, the fragment in the message and "=> ok"; plus the footer and the 7 SHA-256 rows
function nc_log_check(lines)
    (!isempty(lines) && last(lines) == NCLAST91B) || return "last line is not the all-failed line"
    for (f, path) in NCFILES91B
        h = [l[length("sha256 $f ")+1:end] for l in lines if startswith(l, "sha256 $f ")]
        length(h) == 1 || return "sha256 $f recorded $(length(h)) times"
        (occursin(r"^[0-9a-f]{64}$", h[1]) && h[1] == bytes2hex(open(sha256, path))) || return "sha256 $f differs from the file on disk"
    end
    rows = [l for l in lines if startswith(l, "NC-")]
    ids = first.(NCEXPECT91B)
    for l in rows
        id = first(split(l, ' '; limit = 2))
        id in ids || return "unexpected case row $(repr(first(l, 120)))"
    end
    for (id, gate, T, want) in NCEXPECT91B
        r = [l for l in rows if startswith(l, "$id ")]
        length(r) == 1 || return "case $id recorded $(length(r)) times"
        pre = "$id gate=$gate expected=$T containing $(repr(want)) got: "
        startswith(r[1], pre) || return "case $id: row does not carry its intended gate / type / fragment"
        m = match(r"^(.*) => ok \(\d+ s\)$", r[1][length(pre)+1:end])
        m === nothing && return "case $id: row does not end with => ok"
        occursin(want, m.captures[1]) || return "case $id: the recorded message does not contain $(repr(want))"
    end
    length(rows) == length(NCEXPECT91B) || return "$(length(rows)) case rows, expected $(length(NCEXPECT91B))"
    return nothing
end

# famine entry balance: unreached stays `missing` (run_one); an observed non-finite value aborts here
famine_obs(seed, cap, s, val) = (isfinite(val) || error("nonfinite famine_entry_B: seed=$seed cap=$cap step=$s val=$val"); Float64(val))

# One run (seed, environment, capacity), 4000 steps, through the bed; per-step records of the drawn / executed patch, key, Y_t,
# hits, predictions (Float32 p_ON = p_pre[a_t], p_OFF = p_f32[a_t], both before Y_t), writes, payments, saturation; replay_from_audit
# checked. A RunInvalidError marks the run invalid (excluded with all its prefixes, counted).
function run_one(seed::Integer, env::Symbol, cap::Symbol; steps = STEPS91)
    ad = mkad(cap)
    ins = AM.make_s91b_inputs(seed, env, steps)
    n = steps
    drawn = falses(n); alive = falses(n); live = falses(n); aex = zeros(Int8, n); hit = falses(n); anyhit = falses(n)
    kk = zeros(UInt8, n); pon = fill(NaN32, n); poff = fill(NaN32, n); yt = falses(n); take = zeros(n); uu = fill(NaN, n); pioff = fill(NaN32, n)
    sat1 = falses(n); sat2 = falses(n)
    nw = 0; nclr = 0; nd1 = 0; nev = 0; Bfam::Union{Missing,Float64} = missing; pass1 = false; sumB = 0.0
    function onset(s, x)
        st = x.state; q = st.last_rec; alive[s+1] = x.alive; live[s+1] = q.live_exec; take[s+1] = q.take_all
        sat1[s+1] = q.live_exec && q.sat1; sat2[s+1] = q.live_exec && q.sat2
        if q.drawn
            q.a == q.a_draw || error("run: executed patch != drawn patch on the production path")
            drawn[s+1] = true; aex[s+1] = q.a; kk[s+1] = UInt8(q.k)
            hit[s+1] = q.a == 1 ? q.hit1 : q.hit2; anyhit[s+1] = q.hit1 || q.hit2
            uu[s+1] = q.u; pioff[s+1] = MC.pi_u4(q.p1_base, q.p2_base)[1]
            pon[s+1] = q.a == 1 ? q.p1 : q.p2; poff[s+1] = q.a == 1 ? q.p1_base : q.p2_base
            (isfinite(pon[s+1]) && isfinite(poff[s+1])) || error("run: non-finite prediction at $env $seed $cap step $s")
            yt[s+1] = q.Y_t
        end
        w = get(x.settle.info, "write", nothing)
        if w !== nothing
            (w.appended || w.replaced) && (nw += 1); w.cleared && (nclr += 1); w.evicted_d1 && (nd1 += 1)
        end
        t = get(x.settle.info, "settle", nothing); t === nothing || (nev += t.upkeep_evicted)
        s == 119 && (Bfam = famine_obs(seed, cap, s, AM.body_R(st.life)))   # famine entry: sum w.B[body] before step 120
        s == 199 && x.alive && (pass1 = true)                        # first famine s = 120..199 passed
        s == steps - 1 && x.alive && (sumB = AM.body_R(st.life))
    end
    res = nothing; invalid = false; inv_step = -1
    try
        res = run_species!(ad, "s91b-$env-$seed-$cap", AM.make_s91b_initial_state(seed, ad), ins; on_settle = onset)
    catch e
        e isa RunInvalidError || rethrow()
        invalid = true; inv_step = e.step
    end
    invalid && return (seed = seed, env = env, cap = cap, valid = false, inv_step = inv_step)
    L = res.ledger
    rp = replay_from_audit(ad, AM.make_s91b_initial_state(seed, ad), res.audit)
    replay_ok = rp.final_digest == res.final_digest && rp.ledger.cumulative_memory_upkeep === L.cumulative_memory_upkeep
    died = L.termination == METABOLIC_OR_ORG_DEATH
    return (seed = seed, env = env, cap = cap, valid = true, inv_step = -1, replay_ok = replay_ok, final_digest = res.final_digest,
            died = died, surv = died ? L.death_step : steps, final_B = died ? 0.0 : sumB, paid = L.cumulative_memory_upkeep,
            drawn = drawn, alive = alive, live = live, aex = aex, kk = kk, hit = hit, anyhit = anyhit, uu = uu, pioff = pioff, pon = pon, poff = poff,
            yt = yt, take = take, sat1 = sat1, sat2 = sat2, nw = nw, nclr = nclr, nd1 = nd1, nev = nev, Bfam = Bfam, pass1 = pass1)
end

brier91(p::Float32, y::Bool) = (Float64(p) - (y ? 1.0 : 0.0))^2
dbrier91(x, i) = brier91(x.pon[i], x.yt[i]) - brier91(x.poff[i], x.yt[i])
acc91(p::Float32, y::Bool) = y ? p > 0.5f0 : p < 0.5f0
# (C, C0_B8) pair on one seed: jointly alive (both runs executed the step), jointly drawn steps; the first step with another
# executed patch and its cause: R-MID iff the C run had a memory hit there and its executed patch differs from the patch the same u
# draws on the C run's own memoryless pi_OFF = pi_u4(p1_base, p2_base); else economic.
cause91(a_on::Integer, u::Float64, pi_off::Float32, hit::Bool) = (hit && a_on != (u < Float64(pi_off) ? 1 : 2)) ? "R-MID" : "economic"
function pair91(c, b)
    js = [i for i in eachindex(c.drawn) if c.live[i] && b.live[i] && c.drawn[i] && b.drawn[i]]
    dv = [i for i in js if c.aex[i] != b.aex[i]]
    first_cause = isempty(dv) ? "" : cause91(c.aex[dv[1]], c.uu[dv[1]], c.pioff[dv[1]], c.anyhit[dv[1]])
    return (njoint = length(js), ndiv = length(dv), first = isempty(dv) ? -1 : dv[1] - 1, cause = first_cause, dsurv = c.surv - b.surv)
end
# saturation occupancy: saturated live steps / live_exec steps, the denominator explicit; 0/0 is undefined (descriptive only)
function occfmt(sat::Integer, n::Integer)
    (0 <= sat <= n) || error("occfmt: saturated $sat outside 0..$n")
    return n == 0 ? "0/0 (undef)" : @sprintf("%d/%d (%.4f)", sat, n, sat / n)
end
# step windows: all, env_dwell pre (s < T_SHIFT), post (s >= T_SHIFT); index i = s + 1
const WINDOWS = (("all", i -> true), ("pre", i -> i - 1 < T_SHIFT), ("post", i -> i - 1 >= T_SHIFT))

# Shift guard counts on valid C0_B8 runs (seeds ascending): per (k, a) the drawn-step n and n1 before / after T_SHIFT.
function shift_counts(runs)
    d = Dict{Tuple{Int,Int},NTuple{4,Int}}()
    for x in runs, i in findall(x.drawn)
        key = (Int(x.kk[i]), Int(x.aex[i])); c = get(d, key, (0, 0, 0, 0))
        d[key] = i - 1 < T_SHIFT ? (c[1] + 1, c[2] + x.yt[i], c[3], c[4]) : (c[1], c[2], c[3] + 1, c[4] + x.yt[i])
    end
    return d
end
function shift_score(d)
    S = sort([key for (key, c) in d if min(c[1], c[3]) >= MIN_SUPPORT])
    isempty(S) && return (score = NaN, nS = 0, wsum = 0.0)
    w = [Float64(min(d[key][1], d[key][3])) for key in S]
    dp = [abs(d[key][4] / d[key][3] - d[key][2] / d[key][1]) for key in S]
    ws = lsum(w)
    return (score = lsum(w .* dp) / ws, nS = length(S), wsum = ws)
end

# Unit checks of the run-side checks (I-R round 1 P1-P4) and the threaded determinism of run_one (P6); test seed 919205 only.
function gate_units(; io = stdout)
    # P1: a synthetic NC log with the 7 on-disk SHA-256 rows, the 14 expected rows and the footer is accepted; each deletion,
    # a duplicate, an extra id, a wrong gate, a FAIL row and the zero-row log are rejected
    shas = ["sha256 $f $(bytes2hex(open(sha256, path)))" for (f, path) in NCFILES91B]
    rows = ["$id gate=$gate expected=$T containing $(repr(want)) got: $T: $want at step 0 => ok (1 s)" for (id, gate, T, want) in NCEXPECT91B]
    mklog(rs) = vcat(["frozen91b: OK"], shas, rs, ["time: 1 s, threads 8", NCLAST91B])
    r0 = nc_log_check(mklog(rows)); chk(r0 === nothing, "units P1: the complete synthetic NC log is rejected: $r0")
    for j in eachindex(rows)
        chk(nc_log_check(mklog(deleteat!(copy(rows), j))) !== nothing, "units P1: NC log without $(NCEXPECT91B[j][1]) accepted")
    end
    chk(nc_log_check(mklog(rows[1:0])) !== nothing, "units P1: NC log with 0 case rows accepted")
    chk(nc_log_check(mklog(vcat(rows, rows[3:3]))) !== nothing, "units P1: duplicated case row accepted")
    chk(nc_log_check(mklog(vcat(rows, ["NC-M10 gate=GB-M1 expected=ErrorException containing \"x\" got: x => ok (1 s)"]))) !== nothing,
        "units P1: extra case id accepted")
    chk(nc_log_check(mklog([j == 5 ? replace(l, "gate=bed_mem (GB-M5 run)" => "gate=GB-M5") : l for (j, l) in enumerate(rows)])) !== nothing,
        "units P1: wrong gate accepted")
    chk(nc_log_check(mklog([j == 7 ? replace(l, "=> ok" => "=> FAIL") : l for (j, l) in enumerate(rows)])) !== nothing, "units P1: FAIL row accepted")
    chk(nc_log_check(mklog([j == 9 ? replace(l, r"got: .*" => "got: other => ok (1 s)") : l for (j, l) in enumerate(rows)])) !== nothing,
        "units P1: row whose message lacks the fragment accepted")
    chk(nc_log_check(vcat(shas, rows)) !== nothing, "units P1: NC log without the footer accepted")
    ondisk = (f = joinpath(OUT91, "neg_controls.out"); isfile(f) ? something(nc_log_check(readlines(f)), "accepted") : "missing")
    # P2: an observed non-finite famine-entry balance aborts with (seed, cap, step); unreached is missing and skipped by ismissing only
    for bad in (NaN, Inf)
        ok, m = expect_throw(ErrorException, () -> famine_obs(919205, :C130, 119, bad); want = "nonfinite famine_entry_B: seed=919205 cap=C130 step=119 val=$bad")
        chk(ok, "units P2: famine_obs($bad): $m")
    end
    chk(famine_obs(919205, :C130, 119, 2.5) === 2.5, "units P2: finite famine_obs")
    fam = Union{Missing,Float64}[missing, 1.0, 3.0]
    chk(lmean([b for b in fam if !ismissing(b)]) === 2.0, "units P2: ismissing aggregation")
    # P3: raw readlines of freeze-s91b.txt; one blank line at the end or in the middle, or swapped order, is rejected
    fz = readlines(joinpath(LAB91, "experiments", "freeze-s91b.txt"))
    chk(freeze_lines_check(fz) === nothing, "units P3: freeze-s91b.txt rejected")
    txt = join(fz, "\n") * "\n"
    chk(freeze_lines_check(readlines(IOBuffer(txt))) === nothing, "units P3: the 2-line text rejected")
    chk(freeze_lines_check(readlines(IOBuffer(txt * "\n"))) !== nothing, "units P3: trailing blank line accepted")
    chk(freeze_lines_check(readlines(IOBuffer(fz[1] * "\n\n" * fz[2] * "\n"))) !== nothing, "units P3: middle blank line accepted")
    chk(freeze_lines_check(reverse(fz)) !== nothing, "units P3: swapped order accepted")
    # P4: 0/0 is undefined, distinct from 0/n with n > 0
    chk(occfmt(0, 0) == "0/0 (undef)" && occfmt(0, 10) == "0/10 (0.0000)" && occfmt(3, 1200) == "3/1200 (0.0025)", "units P4: occfmt")
    chk(expect_throw(ErrorException, () -> occfmt(1, 0))[1], "units P4: occfmt(1, 0) must throw")
    # P6: run_one on test seed 919205, env_depl 400 steps (C130 writes, pays, hits and dies there; 120 steps has no write) x (C0_B8, C130)
    # x 2 repetitions, threaded; two whole passes are bit-identical
    jobs = [(tseed(919205), :env_depl, cap) for r in 1:2 for cap in (:C0_B8, :C130)]
    summ(x) = (chk(x.valid && x.replay_ok, "units P6: run invalid or replay mismatch ($(x.cap))");
               (x.final_digest, x.paid, count(x.hit), lsum([dbrier91(x, i) for i in findall(x.hit)])))
    A = [summ(x) for x in tmap91(j -> run_one(j...; steps = 400), jobs)]
    B = [summ(x) for x in tmap91(j -> run_one(j...; steps = 400), jobs)]
    chk(A[2][2] > 0.0 && A[2][3] >= 1, "units P6: C130 fixture has no payment or no hit (vacuous comparison)")
    same(a, b) = a[1] == b[1] && a[2] === b[2] && a[3] == b[3] && a[4] === b[4]
    chk(all(same.(A, B)), "units P6: two threaded passes differ")
    chk(same(A[1], A[3]) && same(A[2], A[4]), "units P6: repetitions within a pass differ")
    println(io, "PASS units: P1 nc_log_check accepts the complete synthetic log and rejects each of the 14 single-row deletions, 0 rows, ",
            "a duplicate, an extra id, a wrong gate, a FAIL row, a row without its fragment, no footer (on-disk out/neg_controls.out: $ondisk); ",
            "P2 famine_obs NaN / Inf abort with seed=919205 cap=C130 step=119, missing skipped by ismissing; ",
            "P3 raw readlines: trailing / middle blank line and swapped order rejected; P4 occfmt 0/0 (undef) vs 0/10 (0.0000); ",
            "P6 919205 env_depl 400 steps x (C0_B8, C130) x 2, $(Threads.nthreads()) threads, 2 passes bit-identical: ",
            join(["$(c) paid $(gE(a[2])) |R_hit| $(a[3]) dBrier sum $(gE(a[4])) digest $(first(a[1], 12))"
                  for (c, a) in zip((:C0_B8, :C130), A[1:2])], ", "))
    return true
end

function run91b()
    t00 = time(); io = IOBuffer(); gates_ok = true; msg = ""
    tee(s) = (println(io, s); println(s); flush(stdout))
    try
        frozen91b()
        ncf = joinpath(OUT91, "neg_controls.out")
        isfile(ncf) || error("NC-M1..NC-M9: out/neg_controls.out missing")
        ncr = nc_log_check(readlines(ncf)); ncr === nothing || error("NC-M1..NC-M9 (out/neg_controls.out): $ncr")
        tee("PASS NC-M1..NC-M9: 14 negative controls failed at their intended gates (out/neg_controls.out; SHA-256 of $(join(first.(NCFILES91B), " / ")) = files on disk)")
        sb = IOBuffer(); smoke_gates(sb); tee(String(take!(sb)))
    catch e
        gates_ok = false; msg = sprint(showerror, e)
    end
    if !gates_ok
        tee("GATE FAILURE: $(first(msg, 600))")
        tee("S91b-E1: miss\nS91b-E2: undecidable\nS91b-E3: undecidable\n(gate priority rule, spec r2 §6)")
        write(joinpath(OUT91, "s91b.out"), String(take!(io))); exit(1)
    end
    jobs = [(seed, env, cap) for (env, seeds) in ENVS91B for seed in seeds for cap in CAPS91]
    R = tmap91(j -> run_one(j...), jobs)
    tee(@sprintf("runs: %d (4 environments x 12 seeds x 5 capacities, %d steps each), %.0f s, threads %d", length(R), STEPS91, time() - t00, Threads.nthreads()))
    report91b(R, tee, ENVS91B)
    @printf(io, "time: %.0f s, threads %d\n", time() - t00, Threads.nthreads())
    write(joinpath(OUT91, "s91b.out"), String(take!(io)))
end

# The 20-cell table (+ env_dwell pre / post), the P4 guards and E1-E3 from the run results R.
function report91b(R, tee, envs)
    idx = Dict((x.env, x.seed, x.cap) => i for (i, x) in enumerate(R))
    get1(env, seed, cap) = R[idx[(env, seed, cap)]]
    tee("== invalid runs (port > 2^40 -> run invalid, excluded with all prefixes): " *
        join(["$cap $(count(x -> x.cap == cap && !x.valid, R))" for cap in CAPS91], ", "))
    tee("== all 20 cells (descriptive; no capacity is selected, #89). Pairs are (C, C0_B8) on the same seed, both valid. Sums ascending seed / step.")
    for (env, seeds) in envs, cap in CAPS91, (wn, wf) in (env === :env_dwell ? WINDOWS : WINDOWS[1:1])
        rs = [get1(env, s, cap) for s in seeds]; v = [x for x in rs if x.valid]
        ninv = count(x -> !x.valid, rs)
        sel(x, m) = [i for i in findall(m) if wf(i)]
        nd = sum((length(sel(x, x.drawn)) for x in v); init = 0); nal = sum((length(sel(x, x.live)) for x in v); init = 0)
        hs = [(x, i) for x in v for i in sel(x, x.hit)]
        dB = [dbrier91(x, i) for (x, i) in hs]
        seedB = [lmean([dbrier91(x, i) for i in sel(x, x.hit)]) for x in v if !isempty(sel(x, x.hit))]
        seedB5 = [lmean([dbrier91(x, i) for i in sel(x, x.hit)]) for x in v if length(sel(x, x.hit)) >= 5]
        nzero = count(x -> isempty(sel(x, x.hit)), v)
        dBall = [dbrier91(x, i) for x in v for i in sel(x, x.drawn)]
        aon = lmean([acc91(x.pon[i], x.yt[i]) for (x, i) in hs]); aoff = lmean([acc91(x.poff[i], x.yt[i]) for (x, i) in hs])
        nsat = sum((count(i -> wf(i) && (x.sat1[i] || x.sat2[i]), eachindex(x.live)) for x in v); init = 0)
        nsat1 = sum((count(i -> wf(i) && x.sat1[i], eachindex(x.live)) for x in v); init = 0)
        nsat2 = sum((count(i -> wf(i) && x.sat2[i], eachindex(x.live)) for x in v); init = 0)
        P = [pair91(x, get1(env, x.seed, :C0_B8)) for x in v if get1(env, x.seed, :C0_B8).valid]
        tee("$env $cap [$wn]: valid $(length(v)) / invalid $ninv (invalid steps $(join([x.inv_step for x in rs if !x.valid], ",")))")
        tee("    drawn $nd  non-drawn live $(nal - nd)  |R_hit| $(length(hs))  zero-hit seeds $nzero" *
            (wn == "all" ? "  R1 writes $(sum((x.nw for x in v); init = 0))  K-UNIQ-CLEAR $(sum((x.nclr for x in v); init = 0))  D1 $(sum((x.nd1 for x in v); init = 0))  " *
                           "upkeep_evicted $(sum((x.nev for x in v); init = 0))  paid $(g6(lsum([x.paid for x in v])))" : ""))
        wn == "all" && tee("    vs C0_B8: seeds with a_t divergence $(count(p -> p.ndiv > 0, P)) / $(length(P))  first cause R-MID $(count(p -> p.cause == "R-MID", P)) " *
                           "economic $(count(p -> p.cause == "economic", P))  unequal survival without divergence $(count(p -> p.ndiv == 0 && p.dsurv != 0, P))")
        tee("    hit dBrier seed-equal $(g6(lmean(seedB))) (seeds $(length(seedB)))  pooled $(g6(lmean(dB)))  |R_hit| >= 5 seed-equal $(g6(lmean(seedB5))) (seeds $(length(seedB5)))  " *
            "all-drawn dBrier $(g6(lmean(dBall)))  acc_ON - acc_OFF $(g6(aon - aoff))  take $(g6(lsum([lsum([x.take[i] for i in eachindex(x.take) if wf(i)]) for x in v])))")
        tee("    saturated live steps $nsat / $nal (patch 1 $(occfmt(nsat1, nal)), patch 2 $(occfmt(nsat2, nal)))" *
            (wn == "all" ? "  surv mean $(g6(lmean([x.surv for x in v])))  completion $(g6(lmean([!x.died for x in v])))  final_B mean $(g6(lmean([x.final_B for x in v])))  " *
                           (env === :env_depl ? "famine-entry sum B mean $(g6(lmean([x.Bfam for x in v if !ismissing(x.Bfam)])))  first famine passed $(g6(lmean([x.pass1 for x in v])))  " : "") *
                           (env === :env_dwell ? "alive at s = 2000 $(count(x -> x.alive[T_SHIFT+1], v))  " : "") *
                           "replay match $(g6(lmean([x.replay_ok for x in v])))" : ""))
    end
    # E1 (each finite capacity individually on its valid (C, C0_B8) pairs)
    e1 = "miss"; anypair = false
    for (env, seeds) in envs
        a = true; b = false
        for cap in FINCAPS91
            ps = [(get1(env, s, cap), get1(env, s, :C0_B8)) for s in seeds if get1(env, s, cap).valid && get1(env, s, :C0_B8).valid]
            isempty(ps) || (anypair = true)
            nwc = sum((c.nw for (c, _) in ps); init = 0); pdc = lsum([c.paid for (c, _) in ps])
            a = a && nwc >= 1 && pdc > 0.0
            nb = count(((c, z),) -> pair91(c, z).ndiv > 0, ps); nb > 0 && (b = true)
            tee("E1 $env $cap: valid pairs $(length(ps))  R1 writes $nwc  verified paid $(g6(pdc))  seeds with a_t divergence $nb")
        end
        tee("E1 $env: (a) each of C1 / C2 / C130 individually R1 writes >= 1 and paid > 0: $a  (b) a_t divergence on >= 1 valid paired seed: $b")
        (a && b) && (e1 = "hit")
    end
    anypair || (e1 = "undecidable")
    # E2
    dseeds = [s for s in envs[3][2] if get1(:env_depl, s, :C130).valid && get1(:env_depl, s, :C0_B8).valid]
    ds = [get1(:env_depl, s, :C130).surv - get1(:env_depl, s, :C0_B8).surv for s in dseeds]
    e2 = isempty(ds) ? "undecidable" : lmean(ds) < 0 ? "hit" : "miss"
    c130 = [get1(:env_depl, s, :C130) for s in dseeds]; c0 = [get1(:env_depl, s, :C0_B8) for s in dseeds]
    tee("E2 env_depl (C130, C0_B8): valid pairs $(length(ds))  mean surv diff $(g6(lmean(ds)))  per seed $(join(ds, ","))")
    tee("    descriptive: final_B mean C130 $(g6(lmean([x.final_B for x in c130]))) / C0_B8 $(g6(lmean([x.final_B for x in c0])))  right-censored C130 $(count(x -> !x.died, c130)) / C0_B8 $(count(x -> !x.died, c0))  " *
        "famine-entry sum B C130 $(g6(lmean([x.Bfam for x in c130 if !ismissing(x.Bfam)]))) / C0_B8 $(g6(lmean([x.Bfam for x in c0 if !ismissing(x.Bfam)])))  " *
        "first famine passed C130 $(count(x -> x.pass1, c130)) / C0_B8 $(count(x -> x.pass1, c0))  upkeep_evicted C130 $(sum((x.nev for x in c130); init = 0))")
    # E3: P4 guards on env_dwell valid C0_B8 runs ((1) shift, then (2) saturation), then the seed-equal post-shift C130 hit dBrier
    dw = envs[4][2]
    v0 = [get1(:env_dwell, s, :C0_B8) for s in dw if get1(:env_dwell, s, :C0_B8).valid]
    nv0 = length(v0)
    sh = shift_score(shift_counts(v0))
    pers = [(x.seed, shift_score(shift_counts([x]))) for x in v0]
    tee("E3 guard (1) shift: n_valid_c0 $nv0  shared keys with min(n_pre, n_post) >= $MIN_SUPPORT: $(sh.nS)  sum w $(g6(sh.wsum))  shift score $(g6(sh.score)) (>= $MIN_SHIFT required)")
    tee("    per-seed shift (descriptive): " * join(["$s:$(g6(p.score))" for (s, p) in pers], " "))
    occ(m, f) = occfmt(sum((count(i -> f(i) && x.live[i] && m(x)[i], eachindex(x.live)) for x in v0); init = 0),
                       sum((count(i -> f(i) && x.live[i], eachindex(x.live)) for x in v0); init = 0))
    tee("    patch saturation occupancy C0_B8 (descriptive): pre patch 1 $(occ(x -> x.sat1, i -> i - 1 < T_SHIFT)) patch 2 $(occ(x -> x.sat2, i -> i - 1 < T_SHIFT))  " *
        "post patch 1 $(occ(x -> x.sat1, i -> i - 1 >= T_SHIFT)) patch 2 $(occ(x -> x.sat2, i -> i - 1 >= T_SHIFT))")
    v130 = [get1(:env_dwell, s, :C130) for s in dw if get1(:env_dwell, s, :C130).valid]
    tee("    C130 alive at s = 2000 (descriptive): $(count(x -> x.alive[T_SHIFT+1], v130)) / $(length(v130)) valid")
    e3 = ""
    if nv0 == 0 || sh.nS == 0 || !(sh.score >= MIN_SHIFT)
        e3 = "undecidable(shift_unverified)"
    else
        nsat = count(x -> any(i -> i - 1 >= T_SHIFT && x.live[i] && (x.sat1[i] || x.sat2[i]), eachindex(x.live)), v0)
        tee("E3 guard (2) saturation: n_sat $nsat (valid C0_B8 seeds with >= 1 post-shift live_exec step over > 0)  $SAT_MULT * n_sat = $(SAT_MULT * nsat) <= n_valid_c0 $nv0: $(SAT_MULT * nsat <= nv0)")
        SAT_MULT * nsat <= nv0 || (e3 = "undecidable(saturation)")
    end
    post(x) = [i for i in findall(x.hit) if i - 1 >= T_SHIFT]
    seedE = [(x.seed, lmean([dbrier91(x, i) for i in post(x)]), length(post(x))) for x in v130 if !isempty(post(x))]
    pooled = lmean([dbrier91(x, i) for x in v130 for i in post(x)])
    se = lmean([m for (_, m, _) in seedE]); se5 = lmean([m for (_, m, n) in seedE if n >= 5])
    if e3 == ""
        e3 = isempty(seedE) ? "undecidable" : se < 0 ? "hit" : "miss"
    end
    tee("E3 env_dwell post-shift C130 R_hit_post: eligible seeds $(length(seedE))  zero-hit seeds $(length(v130) - length(seedE))  seed-equal dBrier $(g6(se))  " *
        "pooled $(g6(pooled))  |R_hit_post| >= 5 seed-equal $(g6(se5)) (seeds $(count(((_, _, n),) -> n >= 5, seedE)))" *
        ((!isnan(se) && !isnan(se5) && sign(se) != sign(se5)) ? "  [fragile: the >= 5 row's sign differs from the primary]" : ""))
    tee("    per seed (seed, mean dBrier, |R_hit_post|): " * join(["($s, $(g6(m)), $n)" for (s, m, n) in seedE], " "))
    tee("S91b-E1: $e1\nS91b-E2: $e2\nS91b-E3: $e3")
    tee("note: capacities are all reported, none is adopted (#89). E1 is a wiring check, not efficacy; E3 is a time-scale complement on the shared 130 (k, a) keys, " *
        "not abstract episodic memory; U-SP1a covers only the [memory] increment M. phenomenal_claim = :not_certified.")
    return (e1 = e1, e2 = e2, e3 = e3)
end

if abspath(PROGRAM_FILE) == @__FILE__
    (isempty(ARGS) || ARGS[1] == "smoke") ? smoke91b() : ARGS[1] == "run" ? run91b() : error("smoke|run")
end
