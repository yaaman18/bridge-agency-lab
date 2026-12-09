# S95-3b (Phase 2 P2-2 conserved main-component translation x pure continuous evolution CONT_LIN30, n_cost = 6, no plasticity)
# main run with the 2-axis independent spatial-swap probe E2c' on fresh evaluation seeds: W_0 = 0 lineages of 4 arms (p_mut = 1/4,
# N_POP = 24, G = 64) on the P2-2 world, the self-contained vision donors and self-policy move donors (tag
# "S95-3b:donor_patch_dir"), the SporeRegistry, 9 primary + 1 auxiliary re-evaluation conditions at g_reeval = G, E2c' (X: E<->W,
# Y: S<->N, exact Rational{BigInt}, measured in REEVAL_LIVE, the null control EVOLVED_OFF_IN_LIVE and the baseline REEVAL_ZERO_C6),
# the old S95-3a E2c (descriptive only), the 2 runtime probe negative controls, the paired tests and the 7-class verdict.
# Spec: discussion/specs/S95-3b-draft-spatial-p22-probe.md (r1); predictions: predictions.toml (r1); both frozen in
# experiments/freeze-s95-3b.txt. This file is the S95-3a run (experiments/s95_3a_spatial_p22_evo/s95_3a_run.jl) with the S95-3b
# differences patched in; s95_3b_core.jl includes the frozen s95_3a_core.jl (and through it s95_3_core.jl, s95_2b_core.jl,
# s95_2_core.jl, s95_0_core.jl) unchanged; every spore settlement is the frozen SC.try_spore! (2400-bit verify_settlement) and
# every move the frozen C3.move_main_comp_conserved! (2400-bit verify_move_settlement, never called with verify = false).
#
#   julia --project=. -t 12 experiments/s95_3b_spatial_p22_probe/s95_3b_run.jl --mode smoke   (synthetic seed 959987, G = 4)
#   julia --project=. -t 12 experiments/s95_3b_spatial_p22_probe/s95_3b_run.jl --mode run     (eval seeds 957001..957016, G = 64;
#                                                                                                only after the independent I-R)
#   (--mode smoke_t1 is the -t 1 child process of the smoke GS-2; it prints digests only and writes nothing)
#
# Interpretation points fixed here (the spec leaves them open; reviewed at I-R). (r1)..(r14) are those of S95-3a with the
# S95-3b tags; (r7) and (r11) are now the old E2c (descriptive); (b1)..(b6) are new:
#   (b1) the E2c' probe is computed from the same living heads (s, inp, vel_cmd) for REEVAL_LIVE, EVOLVED_OFF_IN_LIVE,
#        REEVAL_ZERO_C6 and the Gen 0 P22_LIVE_MUT / P22_LIVE_NOMUT probe individuals (probe :flip / :gen0_live / :const_zero),
#        with S953bCore.probe_heads_p22_axes; the per-world digest also hashes the E2c' counts.
#   (b2) NC_PROBE_LIVE_EQ_BASE compares y with the commanded velocity on every living head (n_all, n_mismatch_all).
#   (b3) NC_PROBE_CONST_W_ZERO "align == 0" is: no T_act head with dir != 0 and dsum over T_asym == 0 per axis (align != 0
#        needs y != y_swap, i.e. an active head); flip is counted over T_asym.
#   (b4) the representative reason of a lineage is the earlier of (reason_x, reason_y) in :sym_policy > :inactive_policy >
#        :low_contrib > :threshold_fail > :pass.
#   (b5) INSUFFICIENT_PROBE_STEPS and PROBE_NULL_FALSE_POSITIVE are both listed when both hold; E2c_prime is then INVALID.
#   (b6) outcome_category: INCONCLUSIVE_INVALID for any INVALID verdict, VALID_TEST_PASS for PHASE2_SPATIAL_PASS, else
#        VALID_TEST_UNSUPPORTED.
#   (r1) live! is the arithmetic of the frozen C3.run_p22_episode! with plast_mode :off, step for step in the same order (head:
#        centroid, vision, input, eval_lin30, ctl_to_vel; SC.step!(w, sources, SC.NOCTL); C3.move_main_comp_conserved!;
#        SC.kc_upkeep!(w, n_cost); SC.try_spore! when a body is left), plus the Gen 0 body or germinate_p22!, the child weights,
#        the probe, the audits and the ledger. NC-S1 / NC-P22-1 / GS-2 check it bit-identical to the frozen engines and builders.
#   (r2) slots are 1..N_POP; emit_seq is per individual (seed, arm, g, slot), 1-based, advanced only when SC.try_spore! returns a
#        settled record; the child weights are mutate_lin30_3b(W_parent, seed, g, slot, emit_seq) (is_mut arms only). A port
#        deferral leaves emit_seq unchanged and is counted in port_deferred_count.
#   (r3) billed == n_cost always; the billing audit (billed, charged, port outflow) and the KC audit (min(KC_LIFE n_cost, body B)
#        per living step) count violations; the declared cost is cost_of(arm / condition): 6, and 4 for REEVAL_NOCTL_C4 only.
#        A move with status :moved and need 0 would be an illegal zero-cost move (counted; the frozen gate refuses it anyway).
#   (r4) the ledger: Gen 0 and donor worlds (start and each restart) record exact_total(buf.w) right after SC.reset_world! of the
#        running world, checked against bf(RESERVOIR) (layer 1, |d| < 4 eps(RESERVOIR)) and against the exact total of the core
#        C3.ref_fresh_p22 world (layer 2); a germinated world records bf(RESERVOIR) + exsum(cell_B). 1 + restarts entries per donor.
#   (r5) memory: a lineage keeps per-generation summaries, its per-world digests, bank digests, bank_{G-1}, the weights of
#        generation G-1 and the Gen 0 probe counts (P22_LIVE_MUT and P22_LIVE_NOMUT) of the runtime probe NCs.
#   (r6) re-evaluation spores are settled and verified but neither registered nor kept (counted only: S_cond).
#   (r7) the old E2c classes (descriptive): :extinct (expected_len == 0), :valid (N_k >= 200), else :nonextinct_shortfall with the cause
#        :survival_steps (living heads of all individuals < 200) or :vision_nonunique.
#   (r8) checkpoints: CHECKPOINT_GENS within 0..G-1 plus G-1 (smoke G = 4: g = 0 and 3).
#   (r9) GS-2 "-t 1 vs -t 12": a child `julia -t 1 ... --mode smoke_t1` runs the smoke forward on one thread and prints its key map
#        and visit log; the parent (-t 12) compares them with its threaded run and with its own one-thread reversed run.
#   (r10) visit logs: forward = dispatch order (spawn order when threaded); the reversed run is one thread. The reversed log must be
#        exactly the 4-axis reversal of the forward log: arms, slots within each generation, the 10 conditions and their slots,
#        vision donor generations and self-move donor slots; generation order kept. Arm calls, generation calls (empty / extinct
#        generations included) and condition calls (empty conditions included) are logged at the call sites.
#   (r11) (S95-3a NC_PROBE_CONST_W_ZERO on T_unique; replaced by (b3).)
#   (r12) the YOKED-MOVE donor of snapshot entry k is the individual W of that entry on make_donor_env_p22_3b(seed, G); run_reeval
#        checks the donor's weights, environment and the override == shifted_vel(donor vel, yoked_shift_3b(seed, G, k)).
#   (r13) a failing GS-0 stops the smoke at once (no world, nothing written); main_run stops before the lock.
#   (r14) the NC-S11 summary carries script_sha256 (run=, nc=, core=); GS-0 checks it against the scripts on disk.

module S953bRun

using SHA
using Printf
using TOML

include(joinpath(@__DIR__, "s95_3b_core.jl"))     # includes the frozen s95_3a_core.jl unchanged (sha256 checked in GS-0)
using .S953bCore
const B3 = S953bCore
const A3 = B3.A3
const C3 = A3.C3
const SC = A3.SC
const S2 = A3.S952Core
using .S953bCore: Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, ctl_to_vel, shifted_vel, N_COST_CONT, N_COST_NOCTL,
                  probe_step_p22, probe_heads_p22, aggregate_probe_p22, proj_dir, yoked_shift_3b, mutate_lin30_3b,
                  make_env_p22, AxesProbe, AxisStats, probe_step_p22_axes, probe_heads_p22_axes, aggregate_probe_axis, axis_reason,
                  lineage_class_3b, lineage_pass_3b
const World = SC.World
const Env = SC.Env
const SimBuf = SC.SimBuf
const SporeRec = SC.SporeRec
const YokedInput = SC.YokedInput
const MoveRec = C3.MoveRec
const MoveStats = C3.MoveStats

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
const HERE = @__DIR__
const OUT = joinpath(HERE, "out")
const CORE_FILE = joinpath(HERE, "s95_3b_core.jl")
const CORE3A_FILE = joinpath(LAB, "experiments", "s95_3a_spatial_p22_evo", "s95_3a_core.jl")
const CORE3_FILE = joinpath(LAB, "experiments", "s95_3_spatial_p22", "s95_3_core.jl")
const RUN_FILE = joinpath(HERE, "s95_3b_run.jl")
const NC_FILE = joinpath(HERE, "neg_controls.jl")
const NC_OUT = joinpath(OUT, "neg_controls.out")
const SMOKE_OUT = joinpath(OUT, "smoke.out")
const SMOKE_FP = joinpath(OUT, "smoke.fingerprint")
const FREEZE_S953B = joinpath(LAB, "experiments", "freeze-s95-3b.txt")
const FREEZE_S953A = joinpath(LAB, "experiments", "freeze-s95-3a.txt")
const FREEZE_S953A_DEV = joinpath(LAB, "experiments", "freeze-s95-3a-dev.txt")
const NS = SC.NS
const T_GEN = SC.T_GEN
const RESERVOIR = SC.RESERVOIR
const P_EDGE = SC.P_EDGE
const N_POP = 24
const N_REEVAL = 24
const G_RUN = 64
const G_SMOKE = 4
const P_MUT_NUM = 1
const P_MUT_DEN = 4
const PROBE_MIN_STEPS = 200                 # old S95-3a E2c class (descriptive only)
const PROBE_MIN_CONTRIB_IND = 12            # old S95-3a E2c (descriptive only)
const PROBE_AXIS_MIN_STEPS = B3.PROBE_AXIS_MIN_STEPS        # E2c': A_a >= 100 and N_a >= 100 per axis
const PROBE_AXIS_MIN_CONTRIB = B3.PROBE_AXIS_MIN_CONTRIB    # E2c': n_contrib_a >= 12
const PROBE_MAX_ENV_SHORTFALL = 4           # n_env_shortfall >= 5 -> INVALID [INSUFFICIENT_PROBE_STEPS]
const PROBE_MAX_NULL_PASS = 4               # n_pass_null >= 5 -> INVALID [PROBE_NULL_FALSE_POSITIVE]
const PROBE_NC_RAND_N = 100
const PROBE_NC_RAND_MAX_PASS = 25
const PROBE_MIN_FLIP_Q = 1 // 4             # exact rationals (the lineage decisions compare Rational{BigInt})
const PROBE_MIN_DELTA_Q = 1 // 5
const PROBE_MIN_PASS = 12                   # E2c': n_pass_live >= 12 (also the old E2c descriptive count)
(PROBE_MIN_FLIP_Q == B3.PROBE_FLIP_Q && PROBE_MIN_DELTA_Q == B3.PROBE_DELTA_Q) || error("S95-3b: probe thresholds differ from s95_3b_core.jl")
const MIN_WINS = 12
const N_EVAL = 16
const ALPHA = 0.05
const MAX_GEN0_COLLAPSE = 3
const MAX_CONS_ERR = 1e-9
const NC_COUNT = 22
const GS5_MAX_R = 0.50
const YM_RATIO_MIN = 0.8
const YM_RATIO_MAX = 1.25
const CHECKPOINT_GENS = [0, 8, 16, 32, 48, 63]
const PICK_TAG = "S95-3b:pick"
const REEVAL_PICK_TAG = "S95-3b:reeval_pick"

const ARMS = ["P22_LIVE_MUT", "P22_OFF_MUT", "P22_YOKED_MUT", "P22_LIVE_NOMUT"]
const MUT3 = ["P22_LIVE_MUT", "P22_OFF_MUT", "P22_YOKED_MUT"]
const LIVE_ARM = "P22_LIVE_MUT"
const NOMUT_ARM = "P22_LIVE_NOMUT"
# arm => (vision, is_mut); every arm starts at W_0 = 0 with n_cost = 6 and its own s_intero
const ARM_DEF = Dict("P22_LIVE_MUT" => (:live, true), "P22_OFF_MUT" => (:off, true),
                     "P22_YOKED_MUT" => (:yoked, true), "P22_LIVE_NOMUT" => (:live, false))
const REEVALS = ["REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_YOKED_MOVE", "REEVAL_ZERO_C6", "REEVAL_NOCTL_C4",
                 "EVOLVED_OFF", "EVOLVED_YOKED", "EVOLVED_NOMUT"]
const AUX_REEVALS = ["EVOLVED_OFF_IN_LIVE"]
const CONDS = vcat(REEVALS, AUX_REEVALS)     # the 10 re-evaluation conditions, in their fixed order
# condition => (source arm, vision, weight override (nothing = the spore's own), n_cost, probe, move (:own or :self_move))
const REEVAL_DEF = Dict(
    "REEVAL_LIVE" => ("P22_LIVE_MUT", :live, nothing, N_COST_CONT, :flip, :own),
    "REEVAL_OFF" => ("P22_LIVE_MUT", :off, nothing, N_COST_CONT, :none, :own),
    "REEVAL_YOKED_2D" => ("P22_LIVE_MUT", :yoked, nothing, N_COST_CONT, :none, :own),
    "REEVAL_YOKED_MOVE" => ("P22_LIVE_MUT", :live, nothing, N_COST_CONT, :none, :self_move),
    "REEVAL_ZERO_C6" => ("P22_LIVE_MUT", :live, W_ZERO, N_COST_CONT, :flip, :own),      # E2c' baseline T_asym_x/y
    "REEVAL_NOCTL_C4" => ("P22_LIVE_MUT", :live, W_ZERO, N_COST_NOCTL, :none, :own),   # == CIRCUIT_NOCTL in behaviour (NC-S1)
    "EVOLVED_OFF" => ("P22_OFF_MUT", :off, nothing, N_COST_CONT, :none, :own),
    "EVOLVED_YOKED" => ("P22_YOKED_MUT", :yoked, nothing, N_COST_CONT, :none, :own),
    "EVOLVED_NOMUT" => ("P22_LIVE_NOMUT", :live, nothing, N_COST_CONT, :none, :own),
    "EVOLVED_OFF_IN_LIVE" => ("P22_OFF_MUT", :live, nothing, N_COST_CONT, :flip, :own))   # E2c' null control
const DONOR_NAMES = ["VISION_DONOR", "SELF_MOVE_DONOR"]
# The fixed cost of an arm, a condition or a donor (§3.1): 6, and 4 for REEVAL_NOCTL_C4 only.
function cost_of(name::AbstractString)
    name == "REEVAL_NOCTL_C4" && return N_COST_NOCTL
    (name in ARMS || name in CONDS || name in DONOR_NAMES) && return N_COST_CONT
    error("COST: unknown arm / condition $name")
end
# the maximum execution slots (§5.3): per seed 4 G N_POP + (G + 1) + 10 N_REEVAL + N_REEVAL
max_slots(n_seeds::Int, G::Int) = n_seeds * (4 * G * N_POP + (G + 1) + length(CONDS) * N_REEVAL + N_REEVAL)
const MAX_SLOTS_RUN = 103_568
const MAX_SLOTS_DET = 6_473
const MAX_SLOTS_TOTAL = 110_041
(max_slots(16, G_RUN) == MAX_SLOTS_RUN && max_slots(1, G_RUN) == MAX_SLOTS_DET && MAX_SLOTS_RUN + MAX_SLOTS_DET == MAX_SLOTS_TOTAL) ||
    error("S95-3b: execution slot bounds")

# ================================================================ seeds (§2.4)
const EVAL_SEEDS = collect(957001:957016)
const DET_SEEDS = [957001]
const MARGIN_SEEDS = 957017:957024
const SMOKE_SEED = 959987
const SMOKE_RESERVE = [959986]
const RESERVE_TEST_SEEDS = collect(959701:959708)
const S953A_EVAL_CONSUMED = collect(956001:956016)
# every explicitly refused interval (spec §2.4), with its label; everything outside the whitelist is refused as well
const REFUSED = [
    (1600:1617, "unused main-series seed"), (2860:2899, "unused main-series seed"),
    (920001:920024, "S92-0 seed"), (921001:921024, "S92-1 seed"), (921101:921148, "S92-1 seed"), (922001:922024, "S92-2 seed"),
    (923001:923024, "S92-3 seed"), (924001:924024, "S92-4 seed"), (925001:925024, "S92-5 seed"), (926001:926024, "S92-6 seed"),
    (929101:929608, "S92 seed"), (950001:950024, "S95-0 seed"), (959001:959008, "S95-0 seed"), (959999:959999, "S95-0 seed"),
    (951001:951024, "S95-1 seed"), (959101:959108, "S95-1 seed"), (959998:959998, "S95-1 seed"),
    (952001:952024, "S95-2 seed"), (959201:959208, "S95-2 seed"), (959996:959997, "S95-2 seed"),
    (953001:953024, "S95-2b seed"), (959301:959308, "S95-2b seed"), (959994:959995, "S95-2b seed"),
    (956001:956024, "S95-3 / S95-3a seed"), (959601:959608, "S95-3 / S95-3a dev seed"), (959988:959989, "S95-3 / S95-3a synthetic seed"),
    (MARGIN_SEEDS, "S95-3b unused evaluation margin seed"), (959701:959708, "S95-3b reserve test seed"),
    (959986:959986, "S95-3b smoke reserve seed")]
const N_REFUSED = 29
const MODE = Ref(:nc)
function seed_guard(mode::Symbol, seed::Integer)
    for (r, what) in REFUSED
        seed in r && error("SEED: $seed is a $what (refused)")
    end
    if mode === :run
        seed in EVAL_SEEDS || error("SEED: $seed is not an evaluation seed (run)")
    elseif mode === :smoke || mode === :nc
        seed == SMOKE_SEED || error("SEED: $seed refused in $mode (only the synthetic seed $SMOKE_SEED)")
    else
        error("SEED: mode $mode")
    end
    return Int(seed)
end
genv(seed, g) = make_env_p22(seed_guard(MODE[], seed), g)
denv(seed, g) = make_donor_env_p22_3b(seed_guard(MODE[], seed), g)
pick_tag(seed, g, slot) = SC.derive_u32(PICK_TAG, seed, g, slot)
reeval_pick_tag(seed, arm_src, g, slot) = SC.derive_u32(REEVAL_PICK_TAG, seed, arm_src, g, slot)

# ================================================================ spores and the registry (§3.2)
struct Spore
    seed::Int                 # owner seed
    arm::String               # owner arm
    gen::Int                  # spore_id == (emitted_gen, parent_slot, emit_seq)
    slot::Int
    seq::Int
    rec::SporeRec
    W::Lin30                  # the child weights
    mutated::Bool
    row::Int                  # the mutated output row (0 = none)
    n_cost::Int               # the parent's billed cost
end
spore_id(sp::Spore) = (sp.gen, sp.slot, sp.seq)
same_spore(a::Spore, b::Spore) = a.seed == b.seed && a.arm == b.arm && same_content(a, b)
# The same without the owner (GS-3 bank_0 identity across arms).
same_content(a::Spore, b::Spore) = spore_id(a) == spore_id(b) && SC.same_rec(a.rec, b.rec) && a.W === b.W &&
    a.mutated == b.mutated && a.row == b.row && a.n_cost == b.n_cost
# The content digest of a bank (§5.3 ③): every spore's spore_id, rec, W_child, mutated, mutated_row and n_cost, ascending id.
function bank_digest(bank::Vector{Spore})
    ctx = SHA.SHA256_CTX()
    for sp in sort(bank; by = spore_id)
        r = sp.rec
        SHA.update!(ctx, reinterpret(UInt8, Int64[spore_id(sp)..., r.step, r.S..., (x for c in r.cell_rel for x in c)..., r.billed,
                                                 Int(sp.mutated), sp.row, sp.n_cost]))
        SHA.update!(ctx, reinterpret(UInt8, [r.cell_B..., r.charged]))
        SHA.update!(ctx, reinterpret(UInt8, Int64[x for x in sp.W]))
    end
    return bytes2hex(SHA.digest!(ctx))
end

mutable struct RegEntry
    sp::Spore
    consumed::Bool
end
struct RegBook
    live::Dict{NTuple{3,Int},RegEntry}
    spent::Set{NTuple{3,Int}}       # consumed ids of retired generations (tombstones)
    retired::Set{Int}               # retired generations (no spore of them can germinate)
end
RegBook() = RegBook(Dict{NTuple{3,Int},RegEntry}(), Set{NTuple{3,Int}}(), Set{Int}())
struct Registry
    d::Dict{Tuple{Int,String},RegBook}
end
Registry(seeds, arms) = Registry(Dict((s, a) => RegBook() for s in seeds for a in arms))
function register!(reg::Registry, sp::Spore)
    book = reg.d[(sp.seed, sp.arm)]
    sp.gen in book.retired && error("REG-RETIRED: generation $(sp.gen) is retired")
    (haskey(book.live, spore_id(sp)) || spore_id(sp) in book.spent) && error("REG-DUP: spore $(spore_id(sp)) registered twice")
    book.live[spore_id(sp)] = RegEntry(sp, false)
    return sp
end
# Consume sp for the consumer (seed, arm) that germinates from bank_{g_from}.
function consume!(reg::Registry, sp::Spore, seed::Integer, arm::AbstractString, g_from::Integer)
    book = get(reg.d, (sp.seed, sp.arm), nothing)
    book === nothing && error("REG-UNREGISTERED: $(sp.seed)/$(sp.arm)/$(spore_id(sp))")
    spore_id(sp) in book.spent && error("REG-DOUBLE: spore $(spore_id(sp)) already germinated")
    haskey(book.live, spore_id(sp)) || error("REG-UNREGISTERED: $(sp.seed)/$(sp.arm)/$(spore_id(sp))")
    e = book.live[spore_id(sp)]
    same_spore(e.sp, sp) || error("REG-CONTENT: the presented spore differs from the registered one")
    e.consumed && error("REG-DOUBLE: spore $(spore_id(sp)) already germinated")
    sp.seed == seed || error("REG-SEED: owner seed $(sp.seed) != $seed")
    sp.arm == arm || error("REG-ARM: owner arm $(sp.arm) != $arm")
    sp.gen == g_from || error("REG-GEN: emitted_gen $(sp.gen) != $g_from")
    e.consumed = true
    return sp
end
# Retire generation g of (seed, arm): its unconsumed spores leave the registry, its consumed ids stay as tombstones.
function retire!(reg::Registry, seed::Integer, arm::AbstractString, g::Integer)
    book = reg.d[(seed, arm)]
    for (id, e) in collect(book.live)
        e.sp.gen == g || continue
        e.consumed && push!(book.spent, id)
        delete!(book.live, id)
    end
    push!(book.retired, g)
    return book
end
# The remainder-based non-replacement pick (§3.2 / §3.3): rem = bank sorted by spore_id; for slot = 1..min(n, |bank|),
# k = Int(tag(slot) % UInt32(length(rem))) + 1, then deleteat!(rem, k).
function pick_spores(bank::Vector{Spore}, n::Integer, tagf)
    rem = sort(bank; by = spore_id); out = Spore[]
    for slot in 1:min(n, length(rem))
        k = Int(tagf(slot) % UInt32(length(rem))) + 1
        push!(out, rem[k]); deleteat!(rem, k)
    end
    return out
end

# Settlement classes (GS-1): with the fixed cost every settlement bills n_cost > 0 units at P_EDGE each.
settle_class(billed::Integer, charged::Float64, n_cost::Integer) =
    charged == 0.0 ? :illegal_zero : (billed == n_cost && charged === Float64(n_cost) * P_EDGE) ? :normal : :illegal_bill
# The independent billing audit of one settled record (r3).
bill_ok(rec::SporeRec, n_cost::Integer, pre_outflow::Float64, w::World) =
    rec.billed == n_cost && rec.charged === Float64(n_cost) * P_EDGE && w.port.outflow === pre_outflow + rec.charged

# ================================================================ the ledger primitives (§3.1)
function exact_total(w::World)
    z = SC.exsum(w.A); SC.add!(z, SC.exsum(w.B)); SC.add_d!(z, w.port.reservoir); SC.prec_ok(z); return z
end
bigcopy(x::BigFloat) = (z = SC.bf(0.0); SC.add!(z, x); z)     # copy(::BigFloat) would alias
const GEN0_EXACT = Dict{Int,BigFloat}()
const GEN0_LOCK = ReentrantLock()
gen0_ref_total(d0::Integer) = lock(GEN0_LOCK) do
    bigcopy(get!(GEN0_EXACT, Int(d0)) do; exact_total(C3.ref_fresh_p22(d0)); end)
end
gen0_ledger(env::Env) = gen0_ref_total(env.dirs[1])
germ_expected(rec::SporeRec) = (z = SC.bf(RESERVOIR); SC.add!(z, SC.exsum(rec.cell_B)); z)
# layer 1: a Gen 0 capital against bf(RESERVOIR) directly (not against ref_fresh_p22, which shares the port_take! roundings)
const GEN0_TOL = 4 * eps(RESERVOIR)
function gen0_dev(z::BigFloat)
    d = SC.bf(0.0); SC.add!(d, z); SC.sub_d!(d, RESERVOIR); SC.prec_ok(d); return d    # z - bf(RESERVOIR), exact
end
function check_gen0_capital(z::BigFloat, what::AbstractString)
    d = gen0_dev(z)
    (d < GEN0_TOL && d > -GEN0_TOL) || error("LEDGER: $what: Gen 0 capital differs from RESERVOIR by $(Float64(d)) (>= $GEN0_TOL)")
    return Float64(d)
end

# ================================================================ germination (§3.1): the single germination rule
# buf is a P22Buf (buf.w.p.EROSION === EROSION_P22 == 0.02, kept). tamper (:shift, :nowrap) is used by NC-S16 only.
function germinate_p22!(buf::SimBuf, rec::SporeRec; anchor = (12, 12), tamper::Symbol = :none)
    w = buf.w
    w.p.EROSION === C3.EROSION_P22 || error("GERM: the buffer World is not a P22 World (EROSION $(w.p.EROSION))")
    w.A .= 0.0; w.B .= 0.0; w.C .= 0x00
    w.port.reservoir = SC.RESERVOIR; w.port.inflow = 0.0; w.port.outflow = 0.0
    w.t = 0; w.born = 0; w.died = 0
    for k in 1:3
        dx, dy = rec.cell_rel[k]
        i = tamper === :shift ? SC.site(anchor[1] + 1 + dx, anchor[2] + dy) :
            tamper === :nowrap ? (anchor[2] + dy) * SC.WW + (anchor[1] + dx) + 1 : SC.site(anchor[1] + dx, anchor[2] + dy)
        w.B[i] = rec.cell_B[k]; w.C[i] = 0x01
    end
    return w
end
function verify_germination(w::World, rec::SporeRec; anchor = (12, 12))
    want = [SC.site(anchor[1] + rec.cell_rel[k][1], anchor[2] + rec.cell_rel[k][2]) for k in 1:3]
    length(unique(want)) == 3 || error("GERM: cell_rel collide")
    for i in 1:NS
        k = findfirst(==(i), want)
        w.A[i] === 0.0 || error("GERM: A[$i] != 0")
        if k === nothing
            (w.C[i] == 0x00 && w.B[i] === 0.0) || error("GERM: site $i is not empty")
        else
            (w.C[i] == 0x01 && w.B[i] === rec.cell_B[k]) || error("GERM: cell $k not at site $i")
        end
    end
    (w.port.reservoir === RESERVOIR && w.port.inflow === 0.0 && w.port.outflow === 0.0 && w.t == 0 && w.born == 0 && w.died == 0) ||
        error("GERM: port / counters")
    w.p.EROSION === 0.02 || error("GERM: EROSION $(w.p.EROSION) != 0.02")
    return true
end

# ================================================================ individuals
struct Ind
    seed::Int
    g::Int
    slot::Int
    arm::String               # the owner of the spores it emits (a condition or donor name otherwise)
    is_mut::Bool
    W::Lin30
    n_cost::Int
    vision::Symbol            # :live, :off, :yoked
    yoked::Union{Nothing,YokedInput}
    init::Union{Nothing,Spore}    # nothing = the Gen 0 body
    probe::Symbol             # :none, :flip, :gen0_live, :const_zero, :off_nc
    move::Union{Nothing,Vector{NTuple{2,Int}}}   # move_override_seq (REEVAL_YOKED_MOVE)
    donor::Bool               # restart on death (donor worlds)
end
mkind(seed, g, slot, arm, is_mut, W, n_cost, vision, yoked, init, probe; move = nothing, donor = false) =
    Ind(seed, g, slot, arm, is_mut, W, n_cost, vision, yoked, init, probe, move, donor)
mutable struct ProbeInd
    n::Int                    # n_j = |T_unique(j)|
    nflip::Int
    dsum::Int
    n_mismatch::Int           # T_unique heads with probe y != the engine's commanded velocity
    ndnz::Int                 # T_unique heads with dir_score != 0
    nd::Vector{Int}           # heads per d* = E, W, S, N
    ni::Vector{Int}           # heads per s_intero = 0, 1
    nflipi::Vector{Int}
    dsumi::Vector{Int}
    ax::AxesProbe             # the E2c' 2-axis spatial-swap probe over every living head (S953bCore.probe_heads_p22_axes)
end
ProbeInd() = ProbeInd(0, 0, 0, 0, 0, zeros(Int, 4), zeros(Int, 2), zeros(Int, 2), zeros(Int, 2), AxesProbe())
probe_triple(p::ProbeInd) = (p.n, p.nflip, p.dsum)
const PROBE_HEADS = (:flip, :gen0_live, :const_zero)
# The probe of one individual from its heads (s, inp, vel_cmd) with the frozen probe_heads_p22 (totals, mismatches) and the
# frozen probe_step_p22 (breakdowns); the breakdown sums must equal the frozen totals.
function probe_of(W::Lin30, heads)
    ph = probe_heads_p22(W, heads)
    p = ProbeInd(); p.n = ph.n; p.nflip = ph.nflip; p.dsum = ph.dsum; p.n_mismatch = ph.n_mismatch
    for (_, inp, _) in heads
        q = probe_step_p22(W, inp)
        q.unique || continue
        p.nd[q.d] += 1; p.ni[inp[5]+1] += 1; p.nflipi[inp[5]+1] += q.flip; p.dsumi[inp[5]+1] += q.dir_score
        q.dir_score != 0 && (p.ndnz += 1)
    end
    (sum(p.nd) == p.n && sum(p.nflipi) == p.nflip && sum(p.dsumi) == p.dsum) || error("PROBE: breakdown != frozen totals")
    p.ax = probe_heads_p22_axes(W, heads)
    return p
end
# The OFF block probe NC (NC-S5 / GS-4): T_unique from the own vision before the block; both the vision and its flip are blocked
# to (0, 0, 0, 0); the commands must agree. tamper :block_leak passes the vision through.
function off_probe!(p::ProbeInd, W::Lin30, vis::NTuple{4,Int}, own_i::Int, leak::Bool)
    vis[1] + vis[2] + vis[3] + vis[4] == 1 || return p
    d = findfirst(k -> vis[k] == 1, 1:4)
    fv = ntuple(k -> k == d ? 0 : vis[k], 4)
    b0 = leak ? vis : (0, 0, 0, 0); b1 = leak ? fv : (0, 0, 0, 0)
    y0 = ctl_to_vel(eval_lin30(W, (b0..., own_i))); y1 = ctl_to_vel(eval_lin30(W, (b1..., own_i)))
    f = Int(y1 != y0); ds = sign(-(proj_dir(d, y1) - proj_dir(d, y0)))
    p.n += 1; p.nflip += f; p.dsum += ds; ds != 0 && (p.ndnz += 1)
    p.nd[d] += 1; p.ni[own_i+1] += 1; p.nflipi[own_i+1] += f; p.dsumi[own_i+1] += ds
    return p
end

struct LedgerEntry
    what::String
    cell_B::Union{Nothing,NTuple{3,Float64}}
    gen0::Union{Nothing,Int}          # d_0 of a Gen 0 world (start or restart)
    expected::BigFloat
    actual::BigFloat
end

struct IndResult
    slot::Int
    steps::Int                            # living heads
    spores::Vector{Spore}                 # empty when keep_spores = false
    n_spores::Int
    deferred::Int                         # port_deferred_count
    trials::Int                           # mutate_lin30_3b draws (settled spores of an is_mut individual)
    n_mut::Int                            # spores whose child was mutated
    rows::NTuple{5,Int}                   # mutated rows 1..5
    maxerr::Float64
    track::Int
    intero_on::Int
    probe::ProbeInd
    kc_viol::Int
    bill_viol::Int
    input_viol::Int
    move_illegal::Int                     # :moved with need 0 (r3)
    classes::Dict{Symbol,Int}
    ledgers::Vector{LedgerEntry}          # the start world, then each donor restart
    cap::Union{Nothing,NTuple{3,Float64}} # cell_B of the germinated spore (nothing = Gen 0)
    dirs::NTuple{4,Int}                   # env dirs
    env_g::Int
    yoke_id::String                       # sha of the donor vision stream fed ("" when not yoked)
    yshift::Int                           # the cyclic shift fed (-1 when not yoked)
    move_id::String                       # sha of the move override sequence ("" when none)
    digest::String                        # per-world digest (every step, final world, spores, track, move stats, probe)
    final_digest::String
    ms::MoveStats
    l1c::NTuple{3,Int}                    # heads with L1 of the used velocity 0, 1, 2
    restarts::Int
    vis_rec::Vector{NTuple{4,Int}}        # own vision at living heads (keep = true)
    inp_rec::Vector{NTuple{4,Int}}        # vision bits fed to the controller (keep = true)
    vel_cmd::Vector{NTuple{2,Int}}        # commanded velocity (keep = true)
    trace::Vector{String}                 # per-step world digests (trace = true)
    W::Lin30
    n_cost::Int
    init_mut::Bool                        # the germinated spore carried a mutated child (false for Gen 0)
end

stream_id(v::Vector{NTuple{4,Int}}) = bytes2hex(sha256(reinterpret(UInt8, Int64[x for t in v for x in t])))
move_stream_id(v::Vector{NTuple{2,Int}}) = bytes2hex(sha256(reinterpret(UInt8, Int64[x for t in v for x in t])))
want_vision(ind::Ind, vis::NTuple{4,Int}, s::Int) =
    ind.vision === :live ? vis : ind.vision === :off ? (0, 0, 0, 0) : ind.yoked.vis[mod(s + ind.yoked.shift, T_GEN)+1]
# the 8 move statistics compared by the determinism audit (§5.3 ②)
move8(ms::MoveStats) = (ms.moves, ms.cmd, ms.blocked_collision, ms.blocked_energy, ms.blocked_port, ms.total_units, ms.n_consec_moves, ms.n_rev)
function digest_move!(ctx, mv::MoveRec)
    SHA.update!(ctx, codeunits(string(mv.status)))
    SHA.update!(ctx, reinterpret(UInt8, Int64[mv.vel..., mv.ncomp, mv.need, length(mv.comp), mv.comp..., mv.u...]))
end
# The environment guard: a receiver runs on make_env_p22(seed, g), a donor on make_donor_env_p22_3b(seed, g) (NC-P22-2).
function check_env(env::Env, ind::Ind)
    (env.seed == ind.seed && env.g == ind.g) || error("LIVE: env ($(env.seed), $(env.g)) != individual ($(ind.seed), $(ind.g))")
    if ind.donor
        env.dirs == donor_patch_dirs_3b(ind.seed, ind.g) || error("DONOR-ENV: the donor of ($(ind.seed), $(ind.g)) does not run on make_donor_env_p22_3b")
    else
        env.dirs == SC.patch_dirs(ind.seed, ind.g) || error("ENV: ($(ind.seed), $(ind.g)) does not run on make_env_p22")
    end
    env.centers == C3.patch_centers_p22(env.dirs) || error("ENV: patch centres are not the P22 path of the env dirs")
    return true
end

# The in-place life of one individual in its own 24 x 24 P22 world (r1). Tampers are used by neg_controls.jl only.
function live!(buf::SimBuf, env::Env, ind::Ind; trace::Bool = false, keep::Bool = false, keep_spores::Bool = true, obs = nothing,
               tamper::Symbol = :none, on_settle = nothing, tamper_restart::Float64 = 0.0)
    S2.validate_lin30_any(ind.W)
    ind.n_cost == cost_of(ind.arm) || error("COST: $(ind.arm) declares n_cost $(ind.n_cost), the fixed cost is $(cost_of(ind.arm))")
    (ind.vision in (:live, :off, :yoked) && ((ind.vision === :yoked) == (ind.yoked !== nothing))) || error("LIVE: vision / yoked input")
    buf.w.p.EROSION === C3.EROSION_P22 || error("LIVE: the buffer World is not a P22 World (use P22Buf())")
    check_env(env, ind)
    if ind.move !== nothing
        (length(ind.move) == T_GEN && all(v -> v[1] in (-1, 0, 1) && v[2] in (-1, 0, 1), ind.move)) || error("LIVE: move override")
    end
    (ind.donor && ind.init !== nothing) && error("LIVE: a donor starts from the Gen 0 body")
    what = "($(ind.seed), $(ind.arm), $(ind.g), $(ind.slot))"
    ledgers = LedgerEntry[]
    if ind.init === nothing
        w = SC.reset_world!(buf, env.dirs[1])
        e = LedgerEntry("$what start", nothing, env.dirs[1], gen0_ledger(env), exact_total(w))
        check_gen0_capital(e.actual, "Gen 0 world $what")
    else
        w = germinate_p22!(buf, ind.init.rec; tamper = tamper in (:shift, :nowrap) ? tamper : :none)
        verify_germination(w, ind.init.rec)
        e = LedgerEntry("$what germinated", ind.init.rec.cell_B, nothing, germ_expected(ind.init.rec), exact_total(w))
    end
    e.expected == e.actual || error("LEDGER: initial total of $what != its capital")
    push!(ledgers, e)
    W = ind.W; n_cost = ind.n_cost
    # the costs actually applied (equal to n_cost unless a tamper of NC-S9 replaces them)
    kc_cost = tamper === :kc_exempt ? 0 : tamper === :cost4 ? 4 : tamper === :weight_cost ? min(n_cost, count(!=(0), W)) : n_cost
    sp_cost = tamper === :cost4 ? 4 : tamper === :weight_cost ? min(n_cost, count(!=(0), W)) : n_cost
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = MoveStats(); spores = Spore[]; nsp = 0; seq = 0; trials = 0; nmut = 0; rows = zeros(Int, 5)
    vis_rec = NTuple{4,Int}[]; inp_rec = NTuple{4,Int}[]; vel_cmd = NTuple{2,Int}[]; heads = Tuple{Int,NTuple{5,Int},NTuple{2,Int}}[]
    pr = ProbeInd(); kc_viol = 0; bill_viol = 0; input_viol = 0; move_illegal = 0; l1c = zeros(Int, 3)
    classes = Dict(:normal => 0, :illegal_zero => 0, :illegal_bill => 0)
    ctx = SHA.SHA256_CTX(); tr = String[]
    yid = ind.yoked === nothing ? "" : stream_id(ind.yoked.vis); ysh = ind.yoked === nothing ? -1 : ind.yoked.shift
    mid = ind.move === nothing ? "" : move_stream_id(ind.move)
    steps = 0
    for s in 0:T_GEN-1
        nb = 0
        for i in 1:NS; w.C[i] != 0 && (nb += 1); end
        if nb == 0
            ind.donor || break
            w = SC.reset_world!(buf, env.dirs[1])
            tamper_restart == 0.0 || (w.port.reservoir += tamper_restart)
            er = LedgerEntry("$what restart $(restarts + 1)", nothing, env.dirs[1], gen0_ledger(env), exact_total(w))
            push!(ledgers, er)
            total0 = SC.total(w); exported = 0.0; restarts += 1
            nb = 0
            for i in 1:NS; w.C[i] != 0 && (nb += 1); end
        end
        cx, cy = SC.torus_centroid(w)
        vis = SC.vision(w.A, cx, cy)
        keep && push!(vis_rec, vis)
        want = want_vision(ind, vis, s)
        vu = want
        (tamper === :off_leak && ind.vision === :off) && (vu = vis)
        (tamper === :yoked_leak && ind.vision === :yoked) && (vu = vis)
        own_i = SC.intero(w)
        inp = (vu[1], vu[2], vu[3], vu[4], tamper === :intero_swap ? 1 - own_i : own_i)
        # input audit: the 4 vision bits follow the arm rule; s_intero is always the individual's own
        ((inp[1], inp[2], inp[3], inp[4]) == want && inp[5] == own_i) || (input_viol += 1)
        keep && push!(inp_rec, (inp[1], inp[2], inp[3], inp[4]))
        c = eval_lin30(W, inp)
        S2.check_head(inp, c)
        vc = ctl_to_vel(c)
        vel = ind.move === nothing ? vc : ind.move[s+1]
        keep && push!(vel_cmd, vc)
        ind.probe in PROBE_HEADS && push!(heads, (s, inp, vc))
        ind.probe === :off_nc && off_probe!(pr, W, vis, own_i, tamper === :block_leak)
        out = (c[1], c[2], c[3], c[4], c[5], 1, nb)
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        ps = env.sites[s+1]
        for k in 1:9; buf.sources[k] = (ps[k], SC.PATCH_AMT); end
        SC.step!(w, buf.sources, SC.NOCTL)
        mv = if tamper === :free_move
            # NC-P22-3: the receiver's move is refunded after the move and before the frozen gate (an unpaid move)
            C3.move_main_comp_conserved!(w, vel[1], vel[2]; tamper_fn = (ww, u, comp) -> begin
                for (k, i) in enumerate(comp)
                    t = C3.torus_shift_site(i, vel[1], vel[2]); ww.B[t] += Float64(u[k]) / 256.0
                end
                ww.port.reservoir -= Float64(sum(u)) / 256.0
            end)
        else
            C3.move_main_comp_conserved!(w, vel[1], vel[2])
        end
        (mv.status === :moved && mv.need <= 0) && (move_illegal += 1)
        l1c[abs(vel[1])+abs(vel[2])+1] += 1
        # KC audit: the upkeep paid this step is min(KC_LIFE n_cost, body B) with the fixed n_cost
        r0 = w.port.reservoir; sb = 0.0
        for i in 1:NS; w.C[i] != 0 && (sb += w.B[i]); end
        SC.kc_upkeep!(w, kc_cost)
        abs((w.port.reservoir - r0) - (sb > 0.0 ? min(SC.KC_LIFE * n_cost, sb) : 0.0)) <= 1e-10 || (kc_viol += 1)
        if tamper === :flip_bit && s == 100
            w.A[1] = reinterpret(Float64, reinterpret(UInt64, w.A[1]) ⊻ UInt64(1))
        end
        rec = nothing; sp = nothing
        if any(!=(0x00), w.C)
            # :port_defer_once (NC-S13): the reservoir is 2^53 at the first settlement attempt, so port_exact fails there and the
            # frozen try_spore! defers before touching w; the reservoir is put back.
            pd = tamper === :port_defer_once && deferred == 0; r_keep = w.port.reservoir
            pd && (w.port.reservoir = 2.0^53)
            pre_port = (w.port.reservoir, w.port.outflow, w.port.inflow)
            rec, dfr = SC.try_spore!(buf, w, sp_cost, s)          # select_spore!, port_exact, verify_settlement (2400-bit)
            if pd
                rec === nothing || error("PORT-DEFER: a settlement passed the port check at reservoir 2^53")
                w.port.reservoir = r_keep
            end
            dfr && (deferred += 1)
            if rec !== nothing
                tamper === :pedge_cut && (rec = SporeRec(rec.step, rec.S, rec.cell_rel, rec.cell_B, rec.billed, rec.charged / 2))
                bill_ok(rec, n_cost, pre_port[2], w) || (bill_viol += 1)
                classes[settle_class(rec.billed, rec.charged, n_cost)] += 1
                on_settle === nothing ||
                    on_settle(copy(buf.preA), copy(buf.preB), copy(buf.preC), pre_port, deepcopy(w), rec, sp_cost)
                seq += 1                                           # emit_seq: settled spores only, 1-based
                if ind.is_mut
                    child, mutated, o = mutate_lin30_3b(W, ind.seed, ind.g, ind.slot, seq; force = false)
                    trials += 1
                    mutated && (nmut += 1; rows[o] += 1)
                else
                    child, mutated, o = W, false, 0
                end
                sp = Spore(ind.seed, ind.arm, ind.g, ind.slot, seq, rec, child, mutated, o, rec.billed)
                keep_spores && push!(spores, sp); nsp += 1
                exported += rec.cell_B[1]; exported += rec.cell_B[2]; exported += rec.cell_B[3]
            end
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < MAX_CONS_ERR || error("CONSERVATION: |total + exported - total0| = $err at step $s $what")
        SC.metrics_post!(m, w)
        C3.movestats!(ms, env, s, c, mv)
        SHA.update!(ctx, reinterpret(UInt8, [Int64(s), Int64.(inp)..., Int64.(out)..., Int64(w.t), Int64(w.born), Int64(w.died),
                                             Int64(restarts)]))
        SHA.update!(ctx, reinterpret(UInt8, [w.port.reservoir, w.port.inflow, w.port.outflow, SC.total(w)]))
        digest_move!(ctx, mv)
        if sp !== nothing
            SHA.update!(ctx, reinterpret(UInt8, [Int64(rec.step), Int64.(rec.S)..., Int64(rec.billed), Int64(sp.seq), Int64(sp.row)]))
            SHA.update!(ctx, reinterpret(UInt8, [rec.cell_B..., rec.charged]))
            SHA.update!(ctx, reinterpret(UInt8, Int64[x for x in sp.W]))
        end
        trace && push!(tr, SC.world_digest(w))
        obs === nothing || obs(s, w, inp, out, rec, mv)
    end
    ind.probe in PROBE_HEADS && (pr = probe_of(W, heads))
    fd = SC.world_digest(w)
    SHA.update!(ctx, codeunits(fd))
    SHA.update!(ctx, reinterpret(UInt8, Int64[restarts, steps, nsp, m.track, move8(ms)..., pr.n, pr.nflip, pr.dsum, pr.n_mismatch,
                                             pr.ndnz, pr.nd..., pr.ni..., pr.nflipi..., pr.dsumi...]))
    SHA.update!(ctx, reinterpret(UInt8, axes_ints(pr.ax)))
    return IndResult(ind.slot, steps, spores, nsp, deferred, trials, nmut, Tuple(rows), maxerr, m.track, m.intero_on, pr, kc_viol,
                     bill_viol, input_viol, move_illegal, classes, ledgers, ind.init === nothing ? nothing : ind.init.rec.cell_B,
                     env.dirs, env.g, yid, ysh, mid, bytes2hex(SHA.digest!(ctx)), fd, ms, Tuple(l1c), restarts, vis_rec, inp_rec,
                     vel_cmd, tr, W, n_cost, ind.init === nothing ? false : ind.init.mutated)
end

# ================================================================ ledger (§3.1), two layers
# Layer 1: every Gen 0 capital (recorded and actual) against bf(RESERVOIR). Layer 2: every recorded capital recomputed
# independently (Gen 0: exact total of the core C3.ref_fresh_p22 world; germinated: bf(RESERVOIR) + exsum(cell_B)) and every
# actual initial world total equal to it. Returns (n, exact sum).
function verify_ledger(es::Vector{LedgerEntry})
    se = SC.bf(0.0); sa = SC.bf(0.0); sr = SC.bf(0.0)
    for e in es
        if e.cell_B === nothing
            check_gen0_capital(e.expected, "$(e.what) (recorded)"); check_gen0_capital(e.actual, "$(e.what) (actual)")
        end
        recomp = e.cell_B === nothing ? exact_total(C3.ref_fresh_p22(e.gen0)) : (z = SC.bf(RESERVOIR); SC.add!(z, SC.exsum(e.cell_B)); z)
        recomp == e.expected || error("LEDGER: $(e.what): recorded capital != its independent recomputation")
        e.actual == e.expected || error("LEDGER: $(e.what): initial world total != its capital")
        SC.add!(se, e.expected); SC.add!(sa, e.actual); SC.add!(sr, recomp)
    end
    (se == sa && se == sr) || error("LEDGER: sums differ")
    return (length(es), se)
end
# A donor world: exactly 1 + restarts Gen 0 entries, all through both layers.
function verify_donor_ledger(r::IndResult)
    length(r.ledgers) == 1 + r.restarts || error("LEDGER: donor slot $(r.slot): $(length(r.ledgers)) entries for 1 + $(r.restarts) restarts")
    all(e -> e.cell_B === nothing, r.ledgers) || error("LEDGER: donor slot $(r.slot): a non-Gen 0 entry")
    return verify_ledger(r.ledgers)
end

# Integrity counters of a batch of worlds (a lineage generation, a re-evaluation, a donor set).
mutable struct WorldAudit
    n_worlds::Int
    n_gen0::Int
    gen0_maxdev::Float64
    maxerr::Float64
    classes::Dict{Symbol,Int}
    n_settle::Int
    n_moves::Int
    move_illegal::Int
    kc_viol::Int
    bill_viol::Int
    input_viol::Int
    ledger_n::Int
    ledger_sum::BigFloat
    ledger_err::String
end
WorldAudit() = WorldAudit(0, 0, 0.0, 0.0, Dict(:normal => 0, :illegal_zero => 0, :illegal_bill => 0), 0, 0, 0, 0, 0, 0, 0, SC.bf(0.0), "")
function audit_add!(a::WorldAudit, what::AbstractString, inds::Vector{IndResult}; donor::Bool = false)
    isempty(inds) && return a
    for r in inds
        a.n_worlds += 1; a.maxerr = max(a.maxerr, r.maxerr); a.n_settle += r.n_spores; a.n_moves += r.ms.moves
        a.move_illegal += r.move_illegal; a.kc_viol += r.kc_viol; a.bill_viol += r.bill_viol; a.input_viol += r.input_viol
        for (k, v) in r.classes; a.classes[k] += v; end
        for e in r.ledgers
            e.cell_B === nothing || continue
            a.n_gen0 += 1; a.gen0_maxdev = max(a.gen0_maxdev, abs(check_gen0_capital(e.actual, "$what slot $(r.slot)")))
        end
    end
    try
        if donor
            for r in inds
                n, s = verify_donor_ledger(r); a.ledger_n += n; SC.add!(a.ledger_sum, s)
            end
        else
            all(r -> length(r.ledgers) == 1, inds) || error("LEDGER: $what: a non-donor world restarted")
            n, s = verify_ledger(LedgerEntry[r.ledgers[1] for r in inds]); a.ledger_n += n; SC.add!(a.ledger_sum, s)
        end
    catch e
        isempty(a.ledger_err) && (a.ledger_err = first(sprint(showerror, e), 300))
    end
    return a
end
function merge_audit!(a::WorldAudit, b::WorldAudit)
    a.n_worlds += b.n_worlds; a.n_gen0 += b.n_gen0; a.gen0_maxdev = max(a.gen0_maxdev, b.gen0_maxdev); a.maxerr = max(a.maxerr, b.maxerr)
    for (k, v) in b.classes; a.classes[k] += v; end
    a.n_settle += b.n_settle; a.n_moves += b.n_moves; a.move_illegal += b.move_illegal; a.kc_viol += b.kc_viol
    a.bill_viol += b.bill_viol; a.input_viol += b.input_viol; a.ledger_n += b.ledger_n; SC.add!(a.ledger_sum, b.ledger_sum)
    isempty(a.ledger_err) && (a.ledger_err = b.ledger_err)
    return a
end

# ================================================================ weight statistics (§5.4); W[o, j] = W[lin_idx(o, j)]
wv(W::Lin30, o, j) = Int(W[lin_idx(o, j)])
diag_sum(W::Lin30) = wv(W, 1, 1) + wv(W, 2, 2) + wv(W, 3, 3) + wv(W, 4, 4)
w_l1(W::Lin30) = sum(abs(Int(x)) for x in W)
offdiag_abs(W::Lin30) = sum(abs(wv(W, o, j)) for o in 1:4 for j in 1:4 if o != j) / 12
dir_bias(W::Lin30) = (wv(W, 1, 6) + wv(W, 2, 6) + wv(W, 3, 6) + wv(W, 4, 6)) / 4
sat_rate(W::Lin30) = count(x -> abs(Int(x)) == Int(S2.W_MAX), W) / length(W)

# ================================================================ lineages (§3.2)
struct GenSummary
    g::Int
    n_ind::Int
    bank::Int
    spores_paid::Int
    deferred::Int             # port_deferred_count
    trials::Int               # mutate_lin30_3b draws (settled spores of is_mut individuals; 0 for NOMUT)
    mut_spores::Int
    rows::NTuple{5,Int}
    germ_mut::Int             # germinated individuals whose spore carried a mutated child (g >= 1)
    l1::Float64               # mean ||W||_1 (integer units); NaN when n_ind == 0
    diag::Float64             # mean over individuals of mean_d W[d, d]
    diag_total::Int           # sum over individuals of W[1,1] + W[2,2] + W[3,3] + W[4,4] (pool means)
    offdiag::Float64
    dirbias::Float64
    brake::Float64            # mean W[5, 6]
    sat::Float64
    track::Float64            # centroid_track_rate = track heads / (n_ind T_GEN)
    steps::Float64
    moves::Int
    cmd::Int
    consec::Int
    rev::Int
end
function summarize(g::Int, res::Vector{IndResult}, bank::Vector{Spore})
    n = length(res)
    mean_(f) = n == 0 ? NaN : sum(f(r) for r in res) / n
    sm(f) = sum((f(r) for r in res); init = 0)
    return GenSummary(g, n, length(bank), sm(r -> r.n_spores), sm(r -> r.deferred), sm(r -> r.trials), sm(r -> r.n_mut),
                      ntuple(o -> sm(r -> r.rows[o]), 5), count(r -> r.init_mut, res),
                      mean_(r -> w_l1(r.W)), mean_(r -> diag_sum(r.W) / 4), sm(r -> diag_sum(r.W)), mean_(r -> offdiag_abs(r.W)),
                      mean_(r -> dir_bias(r.W)), mean_(r -> wv(r.W, 5, 6)), mean_(r -> sat_rate(r.W)),
                      n == 0 ? NaN : sum(r.track for r in res) / (n * T_GEN), mean_(r -> r.steps),
                      sm(r -> r.ms.moves), sm(r -> r.ms.cmd), sm(r -> r.ms.n_consec_moves), sm(r -> r.ms.n_rev))
end
empty_summary(g) = GenSummary(g, 0, 0, 0, 0, 0, 0, (0, 0, 0, 0, 0), 0, NaN, NaN, 0, NaN, NaN, NaN, NaN, NaN, NaN, 0, 0, 0, 0)

struct Lineage
    seed::Int
    arm::String
    sums::Vector{GenSummary}              # g = 0..G-1 at index g + 1
    gen0::Vector{IndResult}               # the Gen 0 individuals (keep0 only)
    bank0::Vector{Spore}                  # bank_0 (keep0 only)
    last_bank::Vector{Spore}              # bank_{G-1}
    lastW::Vector{Lin30}                  # weights of the individuals that ran at g = G - 1 (empty if extinct before)
    worlds::Vector{Pair{String,String}}   # per-world key => digest, and per-generation bank digests
    audit::WorldAudit
    cors_own::Vector{Float64}             # YOKED arm: corr(fed vision, own vision) at g = 0 and G - 1
    gen0_probe::ProbeInd                  # Gen 0 probe totals (P22_LIVE_MUT: live-eq fallback; P22_LIVE_NOMUT: const W = 0)
    visits::Vector{Tuple{String,Int,Int}} # (arm, g, slot) in dispatch / execution order
    gen_calls::Vector{Tuple{String,Int}}  # (arm, g) for every generation call, empty ones included
    digest::String
end
yoked_of(donors, seed, g, slot) = YokedInput(donors[(seed, g)].vis_rec, yoked_shift_3b(seed, g, slot))

function corr(a::Vector{Int}, b::Vector{Int})
    n = length(a); n == length(b) || return NaN; n < 2 && return NaN
    ma = sum(a) / n; mb = sum(b) / n
    sab = sum((a[i] - ma) * (b[i] - mb) for i in 1:n); saa = sum((x - ma)^2 for x in a); sbb = sum((x - mb)^2 for x in b)
    (saa == 0 || sbb == 0) && return NaN
    return sab / sqrt(saa * sbb)
end
function yoked_cors(res::Vector{IndResult})
    v = Float64[]
    for r in res, d in 1:4
        c = corr([x[d] for x in r.inp_rec], [x[d] for x in r.vis_rec]); isnan(c) || push!(v, c)
    end
    return v
end
function add_axis!(a::AxisStats, p::AxisStats)
    for f in fieldnames(AxisStats)
        x = getfield(a, f); y = getfield(p, f)
        x isa Vector ? (x .+= y) : setfield!(a, f, x + y)
    end
    return a
end
add_axes!(a::AxesProbe, p::AxesProbe) = (a.n_all += p.n_all; a.n_mismatch += p.n_mismatch; add_axis!(a.x, p.x); add_axis!(a.y, p.y); a)
axis_ints(a::AxisStats) = Int64[a.asym, a.act, a.nflip_act, a.dsum_act, a.ndnz_act, a.nflip_asym, a.dsum_asym, a.act_i..., a.nflip_i...,
                               a.dsum_i..., a.asym_d..., a.act_d..., a.nflip_d..., a.dsum_d...]
axes_ints(p::AxesProbe) = vcat(Int64[p.n_all, p.n_mismatch], axis_ints(p.x), axis_ints(p.y))
axes_str(p::AxesProbe) = join(axes_ints(p), ",")
function add_probe!(a::ProbeInd, p::ProbeInd)
    a.n += p.n; a.nflip += p.nflip; a.dsum += p.dsum; a.n_mismatch += p.n_mismatch; a.ndnz += p.ndnz
    a.nd .+= p.nd; a.ni .+= p.ni; a.nflipi .+= p.nflipi; a.dsumi .+= p.dsumi
    add_axes!(a.ax, p.ax)
    return a
end

# Runs f(buf, j) for j in order: in parallel tasks with a fresh P22Buf each (threaded), else on buf in that order. log(j) is called
# in dispatch order before each task is spawned / each call is made.
function run_slots(f, n::Int, order, threaded::Bool, buf, log)
    res = Vector{IndResult}(undef, n)
    if threaded
        tasks = Task[]
        for j in order
            log(j); push!(tasks, Threads.@spawn f(C3.P22Buf(), j))
        end
        for (k, j) in enumerate(order); res[j] = fetch(tasks[k]); end
    else
        for j in order
            log(j); res[j] = f(buf, j)
        end
    end
    return res
end

function run_lineage(seed::Int, arm::String, G::Int, donors, reg::Registry; threaded::Bool = true, buf::SimBuf = C3.P22Buf(),
                     slot_rev::Bool = false, keep0::Bool = false)
    vmode, is_mut = ARM_DEF[arm]
    sums = GenSummary[]; worlds = Pair{String,String}[]; au = WorldAudit(); cors = Float64[]; visits = Tuple{String,Int,Int}[]
    gen_calls = Tuple{String,Int}[]; g0p = ProbeInd()
    ctx = SHA.SHA256_CTX(); bank = Spore[]; gen0 = IndResult[]; bank0 = Spore[]; lastW = Lin30[]
    for g in 0:G-1
        push!(gen_calls, (arm, g))
        if g > 0 && isempty(bank)                                  # extinct: no later generation germinates
            push!(sums, empty_summary(g)); push!(worlds, "B $seed $arm $g" => bank_digest(Spore[])); continue
        end
        env = genv(seed, g)
        if g == 0
            starts = Tuple{Int,Union{Nothing,Spore}}[(slot, nothing) for slot in 1:N_POP]
        else
            picks = pick_spores(bank, N_POP, slot -> pick_tag(seed, g, slot))
            for sp in picks; consume!(reg, sp, seed, arm, g - 1); end
            retire!(reg, seed, arm, g - 1)
            starts = Tuple{Int,Union{Nothing,Spore}}[(slot, picks[slot]) for slot in 1:length(picks)]
        end
        n = length(starts)
        keepv = vmode === :yoked && (g == 0 || g == G - 1)
        pb = g == 0 ? (arm == LIVE_ARM ? :gen0_live : arm == NOMUT_ARM ? :const_zero : :none) : :none
        one = (b, j) -> begin
            slot, sp = starts[j]
            W = sp === nothing ? W_ZERO : sp.W
            yk = vmode === :yoked ? yoked_of(donors, seed, g, slot) : nothing
            live!(b, env, mkind(seed, g, slot, arm, is_mut, W, N_COST_CONT, vmode, yk, sp, pb); trace = keep0 && g == 0, keep = keepv)
        end
        res = run_slots(one, n, slot_rev ? (n:-1:1) : (1:n), threaded, buf, j -> push!(visits, (arm, g, starts[j][1])))
        nb = sort!(Spore[sp for r in res for sp in r.spores]; by = spore_id)
        for sp in nb; register!(reg, sp); end
        audit_add!(au, "($seed, $arm, g $g)", res)
        keepv && append!(cors, yoked_cors(res))
        g == 0 && for r in res; add_probe!(g0p, r.probe); end
        for r in res
            push!(worlds, "L $seed $arm $g $(r.slot)" => r.digest); SHA.update!(ctx, codeunits(r.digest))
        end
        bd = bank_digest(nb)
        push!(worlds, "B $seed $arm $g" => bd); SHA.update!(ctx, codeunits(bd))
        push!(sums, summarize(g, res, nb))
        if keep0 && g == 0
            gen0 = res; bank0 = nb
        end
        g == G - 1 && (lastW = Lin30[r.W for r in res])
        bank = nb
    end
    return Lineage(seed, arm, sums, gen0, bank0, bank, lastW, worlds, au, cors, g0p, visits, gen_calls, bytes2hex(SHA.digest!(ctx)))
end

# ================================================================ re-evaluation snapshots (§3.3)
struct SnapEntry
    slot::Int
    sp::Spore
end
struct SnapExpect
    seed::Int
    arm::String
    G::Int
    bank_len::Int
    expected_len::Int
    entries::Vector{SnapEntry}
end
# One consuming pick of up to N_REEVAL spores from bank_{G-1} of (seed, arm); bank_{G-1} is retired afterwards.
function make_snapshot(seed::Int, arm::String, bank::Vector{Spore}, G::Int, reg::Registry)
    picks = pick_spores(bank, N_REEVAL, slot -> reeval_pick_tag(seed, arm, G, slot))
    for sp in picks; consume!(reg, sp, seed, arm, G - 1); end
    retire!(reg, seed, arm, G - 1)
    snap = [SnapEntry(k, picks[k]) for k in 1:length(picks)]
    exl = min(N_REEVAL, length(bank))
    length(snap) == exl || error("SNAP: the pick gave $(length(snap)) spores, expected $exl")
    return snap, SnapExpect(seed, arm, G, length(bank), exl, deepcopy(snap))
end
# The source arm a condition requires (an explicit table, cross-checked against REEVAL_DEF).
function expected_arm_src(cond::AbstractString)
    cond in ("REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_YOKED_MOVE", "REEVAL_ZERO_C6", "REEVAL_NOCTL_C4") && return "P22_LIVE_MUT"
    cond in ("EVOLVED_OFF", "EVOLVED_OFF_IN_LIVE") && return "P22_OFF_MUT"
    cond == "EVOLVED_YOKED" && return "P22_YOKED_MUT"
    cond == "EVOLVED_NOMUT" && return "P22_LIVE_NOMUT"
    error("REEVAL-SRC: unknown condition $cond")
end
# The run_reeval entry check: the snapshot handed in is exactly the one make_snapshot fixed for (seed, expected_arm_src(cond)):
# length(snap) == expected_len and every entry k = (seed, arm_src, G - 1, slot == k, same_spore).
function verify_reeval_entry(seed::Int, cond::String, snap::Vector{SnapEntry}, book::Dict{Tuple{Int,String},SnapExpect}, G::Int)
    want = expected_arm_src(cond)
    REEVAL_DEF[cond][1] == want || error("REEVAL-SRC: REEVAL_DEF source of $cond != $want")
    haskey(book, (seed, want)) || error("REEVAL-SNAP: no snapshot of ($seed, $want) was fixed")
    ex = book[(seed, want)]
    (ex.seed == seed && ex.arm == want && ex.G == G) || error("REEVAL-SNAP: the fixed snapshot is of ($(ex.seed), $(ex.arm), G $(ex.G))")
    (ex.expected_len == min(N_REEVAL, ex.bank_len) && length(ex.entries) == ex.expected_len) ||
        error("REEVAL-SNAP: the fixed snapshot of ($seed, $want) is inconsistent")
    length(snap) == ex.expected_len ||
        error("REEVAL-SNAP: $cond (seed $seed) got $(length(snap)) entries, expected $(ex.expected_len) (bank_$(G - 1) of $(ex.bank_len))")
    for k in 1:ex.expected_len
        e = snap[k]; sp = e.sp
        e.slot == k || error("REEVAL-SNAP: $cond entry $k has slot $(e.slot)")
        (sp.seed == seed && sp.arm == want && sp.gen == G - 1) ||
            error("REEVAL-SRC: $cond (seed $seed, g $G) needs spores of ($seed, $want, $(G - 1)); entry $k is ($(sp.seed), $(sp.arm), $(sp.gen))")
        (ex.entries[k].slot == k && same_spore(sp, ex.entries[k].sp)) ||
            error("REEVAL-SNAP: $cond entry $k is not the fixed snapshot spore $(spore_id(ex.entries[k].sp))")
    end
    return true
end
function verify_snapshot_use(snap::Vector{SnapEntry}, used::Vector{Spore})
    length(used) == length(snap) || error("SNAP: $(length(used)) individuals for a snapshot of $(length(snap))")
    for k in 1:length(snap)
        same_spore(snap[k].sp, used[k]) || error("SNAP: individual $k is not snapshot spore $(spore_id(snap[k].sp))")
    end
    return true
end

# ================================================================ the probes (§4.2), exact Rational{BigInt}
# E2c' (gate) from S953bCore (2-axis spatial swap over every living head) and the old S95-3a E2c (descriptive only, frozen
# probe_heads_p22 / aggregate_probe_p22, its own 200-step class).
struct ProbeStat
    n::Int                    # old E2c: N_k = |T_unique(k)|
    nd::NTuple{4,Int}         # (n_E, n_W, n_S, n_N)
    ni::NTuple{2,Int}         # heads with s_intero = 0, 1
    nflipi::NTuple{2,Int}
    dsumi::NTuple{2,Int}
    n_contrib::Int            # n_contrib_ind(k): individuals with n_j >= 1
    n_ind::Int                # expected_len (0 = :extinct)
    steps::Int                # living heads over all individuals
    n_lt200::Int              # individuals with n_j < 200
    n_mismatch::Int           # old E2c: T_unique heads with probe y != commanded velocity
    q::Union{Nothing,NTuple{4,Rational{BigInt}}}   # (flip_pooled, delta_pooled, flip_ind_mean, delta_ind_mean) from aggregate_probe_p22
    inds::Vector{NTuple{3,Int}}                    # (n_j, nflip_j, dsum_j)
    n_all::Int                # E2c': every living head (NC_PROBE_LIVE_EQ_BASE)
    n_mismatch_all::Int       # E2c': living heads with probe y != the engine's commanded velocity
    ax::NamedTuple            # (x = aggregate_probe_axis, y = aggregate_probe_axis) over the expected_len individuals
    axs::NTuple{2,AxisStats}  # summed per-axis breakdowns (x, y)
    ax_inds::Vector{NTuple{8,Int}}                 # (A_x, n_x, nflip_x, dsum_x, A_y, n_y, nflip_y, dsum_y) per individual
end
function probe_stat_from(ps::Vector{ProbeInd}, n_ind::Int, steps::Int)
    length(ps) == n_ind || error("PROBE: $(length(ps)) individuals for expected_len $n_ind")
    inds = NTuple{3,Int}[probe_triple(p) for p in ps]
    a = aggregate_probe_p22(inds)                                  # frozen exact aggregation (Rational{BigInt})
    nd = ntuple(d -> sum((p.nd[d] for p in ps); init = 0), 4)
    ni = ntuple(i -> sum((p.ni[i] for p in ps); init = 0), 2)
    nfi = ntuple(i -> sum((p.nflipi[i] for p in ps); init = 0), 2)
    dsi = ntuple(i -> sum((p.dsumi[i] for p in ps); init = 0), 2)
    nmm = sum((p.n_mismatch for p in ps); init = 0)
    q = a.N_k == 0 ? nothing : (a.flip_pooled_q, a.delta_pooled_q, a.flip_ind_mean_q, a.delta_ind_mean_q)
    axp = [p.ax for p in ps]
    tot = AxesProbe(); for x in axp; add_axes!(tot, x); end
    tot.n_all <= steps || error("PROBE: E2c' heads $(tot.n_all) > living heads $steps")
    ag = B3.aggregate_probe_axes_p22(axp)
    ai = NTuple{8,Int}[(x.x.asym, x.x.act, x.x.nflip_act, x.x.dsum_act, x.y.asym, x.y.act, x.y.nflip_act, x.y.dsum_act) for x in axp]
    return ProbeStat(a.N_k, nd, ni, nfi, dsi, a.n_contrib_ind, n_ind, steps, count(p -> p.n < PROBE_MIN_STEPS, ps), nmm, q, inds,
                     tot.n_all, tot.n_mismatch, ag, (tot.x, tot.y), ai)
end
probe_stat(inds::Vector{IndResult}) = probe_stat_from([r.probe for r in inds], length(inds), sum((r.steps for r in inds); init = 0))
# old E2c (descriptive): the 3 exclusive S95-3a classes
probe_class(ps::ProbeStat) = ps.n_ind == 0 ? :extinct : ps.n >= PROBE_MIN_STEPS ? :valid : :nonextinct_shortfall
function probe_cause(ps::ProbeStat)
    ps.n_ind == 0 && return :extinct
    ps.steps < PROBE_MIN_STEPS && return :survival_steps
    return :vision_nonunique
end
lineage_probe_pass(ps::ProbeStat) = probe_class(ps) === :valid && ps.q !== nothing && ps.n_contrib >= PROBE_MIN_CONTRIB_IND &&
    ps.q[1] >= PROBE_MIN_FLIP_Q && ps.q[2] >= PROBE_MIN_DELTA_Q &&      # pooled
    ps.q[3] >= PROBE_MIN_FLIP_Q && ps.q[4] >= PROBE_MIN_DELTA_Q         # individual means (a split fails)
old_e2c_pass_count(stats) = count(lineage_probe_pass, stats)

# E2c' (§4.2): per-axis reasons (S953bCore.axis_reason, exclusive first match), the representative reason, the upper classes
# (:extinct, :env_probe_shortfall, :valid_env; REEVAL_LIVE only) and the null control EVOLVED_OFF_IN_LIVE. live / null: anything
# with .n_ind and .ax = (x, y) aggregates; zero_A[k] = (A_x, A_y) of REEVAL_ZERO_C6 of lineage k.
const REASON_ORDER = (:sym_policy, :inactive_policy, :low_contrib, :threshold_fail, :pass)
ax_reasons(ps) = ps.n_ind == 0 ? (:extinct, :extinct) : (axis_reason(ps.ax.x), axis_reason(ps.ax.y))
rep_reason(r::NTuple{2,Symbol}) = r[1] === :extinct ? :extinct :
    REASON_ORDER[min(findfirst(==(r[1]), REASON_ORDER), findfirst(==(r[2]), REASON_ORDER))]
evaluable(ps) = ps.n_ind >= 1 && all(r -> r in (:pass, :threshold_fail), ax_reasons(ps))
function e2c_prime_gate(live, zero_A::Vector{NTuple{2,Int}}, null)
    n = length(live)
    (length(zero_A) == n && length(null) == n) || error("PROBE: E2c' gate lengths $n / $(length(zero_A)) / $(length(null))")
    cls = [lineage_class_3b(live[k].n_ind, live[k].ax, zero_A[k]) for k in 1:n]
    rl = [ax_reasons(p) for p in live]; rn = [ax_reasons(p) for p in null]
    pass_live = [cls[k] === :valid_env && lineage_pass_3b(live[k].n_ind, live[k].ax) for k in 1:n]
    pass_null = [lineage_pass_3b(p.n_ind, p.ax) for p in null]
    n_short = count(==(:env_probe_shortfall), cls); n_pass = count(pass_live); n_pn = count(pass_null)
    inv = String[]
    n_short > PROBE_MAX_ENV_SHORTFALL && push!(inv, "INSUFFICIENT_PROBE_STEPS")
    n_pn > PROBE_MAX_NULL_PASS && push!(inv, "PROBE_NULL_FALSE_POSITIVE")
    return (invalid = inv, pass = isempty(inv) && n_pass >= PROBE_MIN_PASS, cls = cls, reasons = rl, pass_live = pass_live,
            n_extinct = count(==(:extinct), cls), n_short = n_short, n_valid = count(==(:valid_env), cls), n_pass = n_pass,
            reasons_null = rn, pass_null = pass_null, n_pass_null = n_pn, n_null_evaluable = count(evaluable, null),
            n_null_extinct = count(p -> p.n_ind == 0, null))
end
qstr(q::Rational{BigInt}) = @sprintf("%s/%s (%.4f)", string(numerator(q)), string(denominator(q)), Float64(q))
qstr(::Nothing) = "NA"
ratio_str(a::Integer, b::Integer) = b == 0 ? "NA" : @sprintf("%.4f", a / b)
function fmt_probe(ps::ProbeStat)
    head = @sprintf("N_k %5d  E/W/S/N %d/%d/%d/%d  contrib %2d/%2d (n_j == 0 excluded %d, n_j < 200 %d)  [%s]", ps.n, ps.nd...,
                    ps.n_contrib, ps.n_ind, ps.n_ind - ps.n_contrib, ps.n_lt200, probe_class(ps))
    ps.n == 0 && return head * (ps.n_ind == 0 ? "  :extinct" : "  NA [zero_unique_steps]")
    return head * @sprintf("  pooled flip %s delta %s  ind-mean flip %s delta %s", qstr(ps.q[1]), qstr(ps.q[2]), qstr(ps.q[3]), qstr(ps.q[4])) *
           @sprintf("  intero0 n %d flip %s delta %s | intero1 n %d flip %s delta %s", ps.ni[1], ratio_str(ps.nflipi[1], ps.ni[1]),
                    ratio_str(ps.dsumi[1], ps.ni[1]), ps.ni[2], ratio_str(ps.nflipi[2], ps.ni[2]), ratio_str(ps.dsumi[2], ps.ni[2]))
end
function fmt_axis(nm::String, ag, a::AxisStats, sides::NTuple{2,String})
    s = @sprintf("%s: A %d N %d contrib %d [%s]  pooled flip %s delta %s  ind-mean flip %s delta %s", nm, ag.A, ag.N, ag.n_contrib,
                 ag.A < PROBE_AXIS_MIN_STEPS ? "sym_policy" : axis_reason(ag), qstr(ag.flip_pooled_q), qstr(ag.delta_pooled_q),
                 qstr(ag.flip_ind_q), qstr(ag.delta_ind_q))
    s *= @sprintf("  (T_asym flip %s delta %s; dir != 0 %d; intero0 n %d flip %s delta %s | intero1 n %d flip %s delta %s; %s n %d/%d flip %s delta %s | %s n %d/%d flip %s delta %s)",
                  ratio_str(a.nflip_asym, a.asym), ratio_str(a.dsum_asym, a.asym), a.ndnz_act, a.act_i[1], ratio_str(a.nflip_i[1], a.act_i[1]),
                  ratio_str(a.dsum_i[1], a.act_i[1]), a.act_i[2], ratio_str(a.nflip_i[2], a.act_i[2]), ratio_str(a.dsum_i[2], a.act_i[2]),
                  sides[1], a.act_d[1], a.asym_d[1], ratio_str(a.nflip_d[1], a.act_d[1]), ratio_str(a.dsum_d[1], a.act_d[1]),
                  sides[2], a.act_d[2], a.asym_d[2], ratio_str(a.nflip_d[2], a.act_d[2]), ratio_str(a.dsum_d[2], a.act_d[2]))
    return s
end
function fmt_axes(ps::ProbeStat)
    ps.n_ind == 0 && return "E2c' :extinct (expected_len 0)"
    r = ax_reasons(ps)
    return @sprintf("E2c' heads %d  reasons (%s, %s) rep %s  ", ps.n_all, r[1], r[2], rep_reason(r)) *
           fmt_axis("X", ps.ax.x, ps.axs[1], ("E", "W")) * "  " * fmt_axis("Y", ps.ax.y, ps.axs[2], ("S", "N"))
end
# The OFF block probe NC verdict (NC-S5 / GS-4).
probe_nc_verdict(n::Integer, diff::Integer) = (n > 0 && diff == 0) ? :PASS : :INVALID
# The 2 runtime probe NCs (§4.3, part of E0). n_extinct < n_seeds: NC_PROBE_LIVE_EQ_BASE on every REEVAL_LIVE living head
# (N_steps_live > 0 and diff == 0); n_extinct == n_seeds (all_16_extinct, N_steps_live == 0): on every living head of the Gen 0
# P22_LIVE_MUT trajectories (n_gen0_steps > 0 and diff == 0). NC_PROBE_CONST_W_ZERO always on the Gen 0 P22_LIVE_NOMUT
# trajectories (W = 0): n_const_steps > 0, |T_asym_x| > 0, |T_asym_y| > 0, flip_x = flip_y = 0 and align_x = align_y = 0 over
# T_asym (cz_align counts dir != 0 heads and |dsum|; align != 0 implies an active head), |T_act_x| = |T_act_y| = 0.
function probe_runtime_ncs(; n_seeds::Int, n_extinct::Int, live_n::Int, live_diff::Int, gen0_live_n::Int, gen0_live_diff::Int,
                           cz_n::Int, cz_nx::Int, cz_ny::Int, cz_flip::Int, cz_align::Int, cz_act::Int)
    (0 <= n_extinct <= n_seeds && n_seeds >= 1) || error("PROBE-NC: n_extinct $n_extinct of $n_seeds")
    mode = n_extinct < n_seeds ? :reeval_live : :all_extinct_gen0
    eq = mode === :reeval_live ? (live_n > 0 && live_diff == 0) : (live_n == 0 && gen0_live_n > 0 && gen0_live_diff == 0)
    cz = cz_n > 0 && cz_nx > 0 && cz_ny > 0 && cz_flip == 0 && cz_align == 0 && cz_act == 0
    inv = String[]
    eq || push!(inv, "PROBE_NC_LIVE_EQ_BASE")
    cz || push!(inv, "PROBE_NC_CONST_W_ZERO")
    return (mode = mode, live_eq = eq, const_zero = cz, invalid = inv)
end
const_zero_args(p::ProbeInd) = (cz_n = p.ax.n_all, cz_nx = p.ax.x.asym, cz_ny = p.ax.y.asym, cz_flip = p.ax.x.nflip_asym + p.ax.y.nflip_asym,
    cz_align = p.ax.x.ndnz_act + p.ax.y.ndnz_act + abs(p.ax.x.dsum_asym) + abs(p.ax.y.dsum_asym), cz_act = p.ax.x.act + p.ax.y.act)

struct ReevalResult
    cond::String
    seed::Int
    g::Int
    inds::Vector{IndResult}
    used::Vector{Spore}
    score::Int                            # S_cond(k)
    probe::ProbeStat
    worlds::Vector{Pair{String,String}}
    audit::WorldAudit
    cors_own::Vector{Float64}
    visits::Vector{Tuple{String,Int}}     # (cond, slot) in dispatch / execution order
    digest::String
end
# The YOKED-MOVE override of snapshot entry k (r12): the self-move donor of (seed, k) ran the entry's own weights on
# make_donor_env_p22_3b(seed, G); the override is its commanded sequence shifted by yoked_shift_3b(seed, G, k) in [250, 750].
function yoked_move_seq(mdonors, seed::Int, G::Int, e::SnapEntry; shift = nothing)
    haskey(mdonors, (seed, e.slot)) || error("YOKED-MOVE: no self-move donor for ($seed, slot $(e.slot))")
    md = mdonors[(seed, e.slot)]
    md.W === e.sp.W || error("YOKED-MOVE: the self-move donor of slot $(e.slot) ran other weights")
    (md.env_g == G && md.dirs == donor_patch_dirs_3b(seed, G)) || error("YOKED-MOVE: the self-move donor ran on another environment")
    length(md.vel_cmd) == T_GEN || error("YOKED-MOVE: donor command list of $(length(md.vel_cmd))")
    sh_ok = yoked_shift_3b(seed, G, e.slot)
    sh = shift === nothing ? sh_ok : shift
    (250 <= sh <= 750 && sh == sh_ok) || error("YOKED-MOVE: shift $sh != yoked_shift_3b = $sh_ok (range [250, 750])")
    seq = shifted_vel(md.vel_cmd, sh)
    seq == shifted_vel(md.vel_cmd, sh_ok) || error("YOKED-MOVE: override differs from the shifted donor commands")
    return seq
end
# Every condition of seed runs in the shared environment make_env_p22(seed, G), the vision donor of (seed, G), the per-slot shift
# yoked_shift_3b(seed, G, slot), and (YOKED-MOVE) the self-move donors of (seed, slot).
function run_reeval(seed::Int, cond::String, snap::Vector{SnapEntry}, book::Dict{Tuple{Int,String},SnapExpect}, G::Int, donors,
                    mdonors; threaded::Bool = true, buf::SimBuf = C3.P22Buf(), slot_rev::Bool = false, tamper::Symbol = :none,
                    ym_shift = nothing)
    verify_reeval_entry(seed, cond, snap, book, G)
    arm_src, vmode, Wover, n_cost, probe, mmode = REEVAL_DEF[cond]
    n_cost == cost_of(cond) || error("COST: REEVAL_DEF cost of $cond")
    env = genv(seed, G)
    used = Spore[e.sp for e in snap]; visits = Tuple{String,Int}[]
    n = length(snap)
    seqs = mmode === :self_move ? [yoked_move_seq(mdonors, seed, G, e; shift = ym_shift) for e in snap] : nothing
    one = (b, k) -> begin
        e = snap[k]
        W = Wover === nothing ? e.sp.W : Wover
        yk = vmode === :yoked ? yoked_of(donors, seed, G, e.slot) : nothing
        live!(b, env, mkind(seed, G, e.slot, cond, false, W, n_cost, vmode, yk, e.sp, probe; move = seqs === nothing ? nothing : seqs[k]);
              keep = vmode === :yoked, keep_spores = false, tamper = tamper)
    end
    res = run_slots(one, n, slot_rev ? (n:-1:1) : (1:n), threaded, buf, k -> push!(visits, (cond, snap[k].slot)))
    au = WorldAudit(); audit_add!(au, "($seed, $cond, g $G)", res)
    worlds = ["R $seed $cond $(r.slot)" => r.digest for r in res]
    ctx = SHA.SHA256_CTX()
    for r in res; SHA.update!(ctx, codeunits(r.digest)); end
    return ReevalResult(cond, seed, G, res, used, sum((r.n_spores for r in res); init = 0), probe_stat(res), worlds, au,
                        vmode === :yoked ? yoked_cors(res) : Float64[], visits, bytes2hex(SHA.digest!(ctx)))
end
# All 10 conditions of a seed used the same environment, donor stream, per-slot shifts, move overrides, their weights and costs.
function verify_shared_env(rs::Vector{ReevalResult}, seed::Int, G::Int, donors, mdonors)
    dirs = SC.patch_dirs(seed, G); did = stream_id(donors[(seed, G)].vis_rec)
    for r in rs
        (r.seed == seed && r.g == G) || error("SHARED-ENV: $(r.cond) is of ($(r.seed), g $(r.g))")
        _, vmode, Wover, n_cost, _, mmode = REEVAL_DEF[r.cond]
        for (k, x) in enumerate(r.inds)
            (x.env_g == G && x.dirs == dirs) || error("SHARED-ENV: $(r.cond) slot $(x.slot) ran in another environment")
            if vmode === :yoked
                (x.yoke_id == did && x.yshift == yoked_shift_3b(seed, G, x.slot)) ||
                    error("SHARED-ENV: $(r.cond) slot $(x.slot) was fed another donor stream / shift")
            else
                (x.yoke_id == "" && x.yshift == -1) || error("SHARED-ENV: $(r.cond) slot $(x.slot) was fed a donor stream")
            end
            if mmode === :self_move
                md = mdonors[(seed, x.slot)]
                (md.W === r.used[k].W && x.move_id == move_stream_id(shifted_vel(md.vel_cmd, yoked_shift_3b(seed, G, x.slot)))) ||
                    error("SHARED-ENV: $(r.cond) slot $(x.slot) replayed another move sequence")
            else
                x.move_id == "" || error("SHARED-ENV: $(r.cond) slot $(x.slot) replayed a move sequence")
            end
            x.n_cost == n_cost || error("SHARED-ENV: $(r.cond) slot $(x.slot) ran at n_cost $(x.n_cost)")
            x.W === (Wover === nothing ? r.used[k].W : Wover) || error("SHARED-ENV: $(r.cond) slot $(x.slot) ran other weights")
        end
    end
    return true
end

# ================================================================ statistics and gates (§4)
function avg_ranks(a::Vector{Float64})
    n = length(a); p = sortperm(a); r = zeros(n); i = 1
    while i <= n
        j = i
        while j < n && a[p[j+1]] == a[p[i]]; j += 1; end
        for k in i:j; r[p[k]] = (i + j) / 2; end
        i = j + 1
    end
    return r
end
# Exact one-sided Wilcoxon signed-rank p (zeros dropped, average ranks, all 2^n_nz sign assignments; n_nz == 0 -> 1.0).
function wilcoxon_p(d::AbstractVector{<:Real})
    nz = Float64[x for x in d if x != 0]; n = length(nz)
    n == 0 && return 1.0
    r2 = round.(Int, 2 .* avg_ranks(abs.(nz)))          # doubled ranks are integers
    wobs = sum(r2[i] for i in 1:n if nz[i] > 0; init = 0)
    cnt = 0
    for mask in 0:(1<<n)-1
        s = 0
        for i in 1:n; (mask >> (i - 1)) & 1 == 1 && (s += r2[i]); end
        s >= wobs && (cnt += 1)
    end
    return cnt / 2.0^n
end
function median_val(d::AbstractVector{<:Real})
    isempty(d) && return NaN
    v = sort(Float64.(d)); n = length(v)
    return isodd(n) ? v[(n+1)÷2] : (v[n÷2] + v[n÷2+1]) / 2
end
struct PairTest
    d::Vector{Float64}
    wins::Int
    med::Float64
    p::Float64
    pass::Bool
end
function pair_test(a::AbstractVector{<:Real}, b::AbstractVector{<:Real})
    length(a) == length(b) || error("PAIR: lengths")
    d = Float64.(a) .- Float64.(b)
    wins = count(>(0), d); med = median_val(d); p = wilcoxon_p(d)
    return PairTest(d, wins, med, p, wins >= MIN_WINS && med > 0 && p < ALPHA)
end
fmt(t::PairTest) = @sprintf("wins %2d/%d  median_diff %+.2f  p %.6f  -> %s", t.wins, length(t.d), t.med, t.p, t.pass ? "PASS" : "FAIL")

# Same-lineage joint passes (§4.4): n_joint_causal = #k with d_E2a, d_E2b, d_E2d > 0 and the E2c' lineage pass; n_joint_all = the
# same and d > 0 on E3a, E3b, E4a, E4b, E4c.
function joint_counts(d2a, d2b, pc::Vector{Bool}, d2d, rest::Vector{Vector{Float64}})
    jc = [d2a[k] > 0 && d2b[k] > 0 && pc[k] && d2d[k] > 0 for k in 1:length(pc)]
    return (count(jc), count(k -> jc[k] && all(v -> v[k] > 0, rest), 1:length(pc)))
end

# The overall verdict (§4.4, 7 classes, strict priority): INVALID > HOLD_GEN0_COLLAPSE > PHASE2_SPATIAL_PASS >
# STAGE_PARTIAL_HOLD [NOCTL_OR_ZERO_NOT_BEATEN] > [EVOL_GAP_UNPROVEN] > [MOVE_ONLY_UNPROVEN] > HOLD_NO_SPATIAL_GAIN.
# probe_live = e2c_prime_gate(...). Returns (label, detail).
function overall_gate(; invalid::Vector{String}, gen0_empty::Int, probe_live, e2a::Bool, e2b::Bool, e2d::Bool, e3a::Bool, e3b::Bool,
                      e4a::Bool, e4b::Bool, e4c::Bool)
    inv = vcat(invalid, probe_live.invalid)
    isempty(inv) || return ("INVALID [" * join(inv, ", ") * "]", "")
    gen0_empty > MAX_GEN0_COLLAPSE && return ("HOLD_GEN0_COLLAPSE", "")
    e2c = probe_live.pass
    failed(ps) = "failed: " * join([n for (n, ok) in ps if !ok], "+")
    (e2a && e2b && e2c && e2d && e3a && e3b && e4a && e4b && e4c) && return ("PHASE2_SPATIAL_PASS", "")
    (e2a && e2b && e2c) || return ("HOLD_NO_SPATIAL_GAIN", failed(["E2a" => e2a, "E2b" => e2b, "E2c_prime" => e2c]))
    e2d || return ("STAGE_PARTIAL_HOLD [MOVE_ONLY_UNPROVEN]", failed(["E2d" => e2d]))
    (e3a && e3b) || return ("STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]", failed(["E3a" => e3a, "E3b" => e3b]))
    return ("STAGE_PARTIAL_HOLD [NOCTL_OR_ZERO_NOT_BEATEN]", failed(["E4a" => e4a, "E4b" => e4b, "E4c" => e4c]))
end
outcome_category(label::AbstractString) = startswith(label, "INVALID") ? "INCONCLUSIVE_INVALID" :
    label == "PHASE2_SPATIAL_PASS" ? "VALID_TEST_PASS" : "VALID_TEST_UNSUPPORTED"

# The judgement of a finished experiment (also driven with synthetic inputs by NC-S18): E0 invalid list (integrity and the 2
# runtime probe NCs), E1, the 9 evaluation gates (E2c' from REEVAL_LIVE, REEVAL_ZERO_C6 A_x / A_y and EVOLVED_OFF_IN_LIVE), the
# verdict, the outcome category and the 12 observed labels.
function judge(; invalid_base::Vector{String}, gen0_empty::Int, scores::Dict{String,Vector{Int}}, probes, zero_A::Vector{NTuple{2,Int}},
               nulls, gen0_live::ProbeInd, gen0_const::ProbeInd)
    n = length(probes)
    pnc = probe_runtime_ncs(; n_seeds = n, n_extinct = count(ps -> ps.n_ind == 0, probes), live_n = sum(ps.n_all for ps in probes),
                            live_diff = sum(ps.n_mismatch_all for ps in probes), gen0_live_n = gen0_live.ax.n_all,
                            gen0_live_diff = gen0_live.ax.n_mismatch, const_zero_args(gen0_const)...)
    invalid = vcat(invalid_base, pnc.invalid)
    live = scores["REEVAL_LIVE"]
    t = Dict(k => pair_test(live, scores[c]) for (k, c) in ("E2a" => "REEVAL_OFF", "E2b" => "REEVAL_YOKED_2D",
             "E2d" => "REEVAL_YOKED_MOVE", "E3a" => "EVOLVED_OFF", "E3b" => "EVOLVED_YOKED", "E4a" => "REEVAL_NOCTL_C4",
             "E4b" => "EVOLVED_NOMUT", "E4c" => "REEVAL_ZERO_C6"))
    pg = e2c_prime_gate(probes, zero_A, nulls)
    label, detail = overall_gate(; invalid = invalid, gen0_empty = gen0_empty, probe_live = pg, e2a = t["E2a"].pass, e2b = t["E2b"].pass,
                                 e2d = t["E2d"].pass, e3a = t["E3a"].pass, e3b = t["E3b"].pass, e4a = t["E4a"].pass,
                                 e4b = t["E4b"].pass, e4c = t["E4c"].pass)
    pf(b) = b ? "PASS" : "FAIL"
    obs = Dict("E0" => pf(isempty(invalid)), "E1" => pf(gen0_empty <= MAX_GEN0_COLLAPSE),
               "E2c_prime" => isempty(pg.invalid) ? pf(pg.pass) : "INVALID", "verdict" => label)
    for k in ("E2a", "E2b", "E2d", "E3a", "E3b", "E4a", "E4b", "E4c"); obs[k] = pf(t[k].pass); end
    return (verdict = label, detail = detail, outcome = outcome_category(label), invalid = vcat(invalid, pg.invalid), pnc = pnc,
            tests = t, pg = pg, obs = obs)
end
const LABELS = ["E0", "E1", "E2a", "E2b", "E2c_prime", "E2d", "E3a", "E3b", "E4a", "E4b", "E4c", "verdict"]

# The cost decomposition ratio (§5.4): exact num // den and 4 decimals; "undefined" when the denominator is 0.
cost_ratio(num::Integer, den::Integer) = den == 0 ? (nothing, "undefined") : (q = big(num) // big(den); (q, @sprintf("%.4f", Float64(q))))
# mean_diag_w_g63 (§4.4): per lineage the mean over its g = G - 1 individuals of (W[1,1] + W[2,2] + W[3,3] + W[4,4]) // 4, then the
# equal-lineage mean over K_alive; nothing (NA [all_lineages_extinct]) when K_alive is empty. Returns (grand, pool, |K_alive|).
function grand_mean_diag(lastWs::Vector{Vector{Lin30}})
    alive = [ws for ws in lastWs if !isempty(ws)]
    isempty(alive) && return (nothing, nothing, 0)
    lin = [sum(big(diag_sum(W)) // big(4) for W in ws) // big(length(ws)) for ws in alive]
    grand = sum(lin) // big(length(alive))
    pool = sum(big(diag_sum(W)) for ws in alive for W in ws) // big(4 * sum(length, alive))
    return (grand, pool, length(alive))
end

# ================================================================ GS-0 checks (freeze, unchanged_refs, contracts, params, NC record, fingerprint)
sha_file(p) = bytes2hex(open(sha256, p))
relsha(rel) = sha_file(joinpath(LAB, rel))
function parse_freeze(path)
    es = Tuple{String,String}[]
    for ln in eachline(path)
        isempty(strip(ln)) && continue
        m = match(r"^([0-9a-f]{64})  (\S.*)$", ln)
        m === nothing && error("FREEZE: malformed line in $path")
        push!(es, (m.captures[1], m.captures[2]))
    end
    return es
end
# The 21 freeze files and their required path sets (spec §2.2): 18 existing (48 entries) + freeze-s95-3a-dev.txt (3) +
# freeze-s95-3a.txt (2) + freeze-s95-3b.txt (2) = 55 entries.
const FREEZES = [
    ("freeze-s90.txt", ["experiments/s90_l2l_trm/predictions.toml", "discussion/specs/S90-draft-l2l-trm-memory-type.md",
                        "discussion/specs/L2L-TRM-draft-memory-type.md"]),
    ("freeze-s91a.txt", ["experiments/s91_aue_memory/predictions.toml", "discussion/specs/S91a-draft-aue-memory.md"]),
    ("freeze-s91b.txt", ["experiments/s91b_online_memory/predictions.toml", "discussion/specs/S91b-draft-online-memory.md"]),
    ("freeze-s92-0.txt", ["experiments/s92_0_rest_headroom/predictions.toml", "discussion/specs/S92-0-draft-rest-headroom.md"]),
    ("freeze-s92-1.txt", ["experiments/s92_1_divide_headroom/predictions.toml", "discussion/specs/S92-1-draft-divide-headroom.md"]),
    ("freeze-s92-2.txt", ["experiments/s92_2_structural_spore/predictions.toml", "discussion/specs/S92-2-draft-structural-spore.md"]),
    ("freeze-s92-3.txt", ["experiments/s92_3_multigen_topo/predictions.toml", "discussion/specs/S92-3-draft-multigen-topo.md"]),
    ("freeze-s92-4.txt", ["experiments/s92_4_longterm_denovo/predictions.toml", "discussion/specs/S92-4-draft-longterm-denovo.md"]),
    ("freeze-s92-5.txt", ["experiments/s92_5_depl_intero/predictions.toml", "discussion/specs/S92-5-draft-depl-intero.md"]),
    ("freeze-s92-6.txt", ["experiments/s92_6_intero_signal/predictions.toml", "discussion/specs/S92-6-draft-intero-signal.md"]),
    ("freeze-s92-common.txt", ["experiments/s92_common/spore_bed_common.jl", "experiments/s92_common/nc_common.jl"]),
    ("freeze-s95-0-dev.txt", ["experiments/s95_0_spatial_2d/" * f for f in
                              ("dev_predictions.toml", "port_mapping_contract.toml", "species_aue_2d.toml", "s95_0_core.jl", "dev_check.jl")]),
    ("freeze-s95-0.txt", ["experiments/s95_0_spatial_2d/predictions.toml", "discussion/specs/S95-0-draft-spatial-2d.md"]),
    ("freeze-s95-1.txt", ["experiments/s95_1_spatial_evo_opt/predictions.toml", "discussion/specs/S95-1-draft-spatial-evo-opt.md"]),
    ("freeze-s95-2-dev.txt", ["experiments/s95_2_spatial_cont/" * f for f in
                              ("dev_predictions.toml", "species_aue_2d_p2b.toml", "s95_2_core.jl", "dev_check.jl")]),
    ("freeze-s95-2.txt", ["experiments/s95_2_spatial_cont/predictions.toml", "discussion/specs/S95-2-draft-spatial-cont.md"]),
    ("freeze-s95-2b-dev.txt", ["experiments/s95_2b_lifetime_plasticity/" * f for f in
                               ("dev_predictions.toml", "species_aue_2d_p2b_plast.toml", "s95_2b_core.jl", "dev_check.jl")]),
    ("freeze-s95-3-dev.txt", ["formal/SpatialMoveConserved.lean", "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml",
                              "experiments/s95_3_spatial_p22/species_aue_2d_p22.toml", "experiments/s95_3_spatial_p22/dev_predictions.toml",
                              "experiments/s95_3_spatial_p22/s95_3_core.jl", "experiments/s95_3_spatial_p22/dev_check.jl"]),
    ("freeze-s95-3a-dev.txt", ["experiments/s95_3a_spatial_p22_evo/" * f for f in ("dev_predictions.toml", "s95_3a_core.jl", "dev_check.jl")]),
    ("freeze-s95-3a.txt", ["experiments/s95_3a_spatial_p22_evo/predictions.toml", "discussion/specs/S95-3a-draft-spatial-p22-evo.md"]),
    ("freeze-s95-3b.txt", ["experiments/s95_3b_spatial_p22_probe/predictions.toml", "discussion/specs/S95-3b-draft-spatial-p22-probe.md"])]
const N_FREEZE_FILES = 21
const N_FREEZE_ENTRIES = 55
# The 24 unchanged references (spec §2.1), code constants checked against predictions.toml [unchanged_refs] and the files.
const UNCHANGED_REFS = [
    ("core/matter.jl", "00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca"),
    ("core/jsmath.jl", "65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1"),
    ("rust/onelife-trm/src/spec.rs", "cca8c1d3e291cee2994e9253dc7d02a348663fa4a94374360e36df7979df374e"),
    ("rust/onelife-trm/src/bed.rs", "679c4a2b1ca800bab4b561dcdf608c5ebfe90823489fdfb62eeba2f8ba72235e"),
    ("experiments/s92_common/spore_bed_common.jl", "9094d2b895db287a11680d8f39733520b3731df9fd1a72a4d588ab33bd118c8c"),
    ("experiments/s92_common/nc_common.jl", "ca5814951c88358b5a5e6a34cd7fc17a1ab3aca804011cd8252e657ba6be2098"),
    ("experiments/s95_0_spatial_2d/s95_0_core.jl", "a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db"),
    ("experiments/s95_0_spatial_2d/port_mapping_contract.toml", "c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee"),
    ("experiments/s95_0_spatial_2d/species_aue_2d.toml", "1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a"),
    ("experiments/s95_2_spatial_cont/s95_2_core.jl", "82f13606a0476c81b11a9994c8ec53f817ba6701f8e067fcaf94920a04beb8e9"),
    ("experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml", "2260cd702f6093c1578e26bbee6adc79b0e1bbd005bdbe1c79eba00e0ef3696b"),
    ("experiments/s95_2b_lifetime_plasticity/s95_2b_core.jl", "f5b3e4f74147833405c82fb3458ac11c571241ce4de98303c7b8c7b43261ab29"),
    ("experiments/s95_2b_lifetime_plasticity/species_aue_2d_p2b_plast.toml", "d6e521f1f1e01e5dfac0a7be4879197327d4f392b77f92b1a4078779ca21ab33"),
    ("formal/SpatialMoveConserved.lean", "50bc5e572f75937d144ecb195402dad8f268a30e5aadefa8a3a148ee3f234bca"),
    ("experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml", "9435f039fea583e0883d2a14dc512a9af654fe19db29b9890d96fa4e2e34ebf4"),
    ("experiments/s95_3_spatial_p22/species_aue_2d_p22.toml", "d65b93452bed96a4cf7a06ad62db6b352e4fe2fa0c109270c454c7c082d194b8"),
    ("experiments/s95_3_spatial_p22/s95_3_core.jl", "3cfd250ac1383398a6d053f24b560e14c33a1ea2ce84f7cfb217d081129a3108"),
    ("experiments/s95_3a_spatial_p22_evo/dev_predictions.toml", "378bc3f24865a642c1c24471de7641ef6381ffb1545ece143164050a0ed7e0ba"),
    ("experiments/s95_3a_spatial_p22_evo/s95_3a_core.jl", "8fff35c3752bfdd80bc6720a45adc68408af96b8bb34651a5c98824f0961f8be"),
    ("experiments/s95_3a_spatial_p22_evo/dev_check.jl", "7b07c7744aea404832013a2c3a77076beda661403424cd750dca8e484855c15e"),
    ("discussion/notes/D-S95-3a-SPATIAL-P22-EVO.md", "65bc10abee631332e341a3ec1539a2912bf370d9963a959ebc39177e50b2d41e"),
    ("experiments/s95_3a_spatial_p22_evo/predictions.toml", "c4c7cbf75cfce679f3f73dc39162e1ca24ed30f9286ac8410ebb8050d34bae9d"),
    ("discussion/specs/S95-3a-draft-spatial-p22-evo.md", "673d24e574abcbfdaed366bb178ec2dc659a41b6f9399fe4674c7b40f0828370"),
    ("discussion/notes/D-S95-3b-CAUSAL-PROBE-P22.md", "3f7a6ad4c51e9e0e48b7ac212f0c77fd1957f63412661be69ff434145fe5f035")]
const N_UNCHANGED = 24
const SHA_S95_3A_CORE = "8fff35c3752bfdd80bc6720a45adc68408af96b8bb34651a5c98824f0961f8be"
const SHA_S95_3_CORE = "3cfd250ac1383398a6d053f24b560e14c33a1ea2ce84f7cfb217d081129a3108"
function check_entries(es::Vector{Tuple{String,String}}, n::Int, what::String; shaf = relsha, paths = nothing)
    length(es) == n || error("FREEZE: $what has $(length(es)) entries, expected $n")
    length(unique(last.(es))) == n || error("FREEZE: $what lists a file twice")
    (paths === nothing || Set(last.(es)) == paths) ||
        error("FREEZE: $what path set differs from the required one (extra: $(join(sort(collect(setdiff(Set(last.(es)), paths))), ", ")))")
    for (h, rel) in es
        occursin(r"^[0-9a-f]{64}$", h) || error("FREEZE: $what: $rel sha is not 64 hex")
        shaf(rel) == h || error("FREEZE: $what: $rel sha mismatch")
    end
    return n
end
function check_freezes(; shaf = relsha, parsef = f -> parse_freeze(joinpath(LAB, "experiments", f)), freezes = FREEZES)
    n = 0
    for (f, paths) in freezes
        n += check_entries(parsef(f), length(paths), f; shaf = shaf, paths = Set(paths))
    end
    (n == N_FREEZE_ENTRIES && length(freezes) == N_FREEZE_FILES) ||
        error("FREEZE: $n entries in $(length(freezes)) files ($N_FREEZE_ENTRIES in $N_FREEZE_FILES required)")
    return n
end
predictions_toml() = TOML.parsefile(joinpath(HERE, "predictions.toml"))
function check_refs(; shaf = relsha, t = predictions_toml())
    tab = t["unchanged_refs"]
    refs = [(String(v), String(k)) for (k, v) in tab]
    Dict(k => String(v) for (k, v) in tab) == Dict(p => h for (p, h) in UNCHANGED_REFS) ||
        error("FREEZE: [unchanged_refs] of predictions.toml != the 24 code constants")
    length(UNCHANGED_REFS) == N_UNCHANGED || error("FREEZE: $(length(UNCHANGED_REFS)) code refs")
    return check_entries(refs, N_UNCHANGED, "[unchanged_refs]"; shaf = shaf, paths = Set(first.(UNCHANGED_REFS)))
end
# The constants of this script against predictions.toml: every section, every key checked, no extra key.
function check_params(t = predictions_toml())
    secs = ["meta", "unchanged_refs", "seeds", "params", "arms", "gates", "predictions", "secondary_predictions", "nc_p22_4"]
    Set(keys(t)) == Set(secs) || error("PARAMS: sections $(sort(collect(keys(t))))")
    seen = Dict(s => Set{String}() for s in secs)
    function eq(sec, k, x)
        tab = t[sec]; haskey(tab, k) || error("PARAMS: $sec.$k missing in predictions.toml")
        push!(seen[sec], k)
        y = tab[k]
        x == y || error("PARAMS: $sec.$k = $y in predictions.toml, $x in the script")
    end
    eq("meta", "experiment", "S95-3b"); eq("meta", "spec_file", "discussion/specs/S95-3b-draft-spatial-p22-probe.md")
    eq("meta", "design_doc", "discussion/notes/D-S95-3b-CAUSAL-PROBE-P22.md")
    eq("meta", "blueprint", "discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md")
    eq("meta", "approval_id", "decisions-log #102 (S95-3b-1..S95-3b-5)"); eq("meta", "species_id", C3.SPECIES_ID_P22)
    eq("meta", "organ_type", A3.ORGAN_TYPE_3A)
    eq("meta", "inherited_prior_experiment", "S95-3a (verdict HOLD_NO_SPATIAL_GAIN permanently unchanged)")
    eq("meta", "inherited_s95_3a_freeze", "experiments/freeze-s95-3a.txt")
    eq("meta", "phenomenal_claim", "not_certified")
    for (p, _) in UNCHANGED_REFS; push!(seen["unchanged_refs"], p); end         # values checked by check_refs
    eq("seeds", "eval_seeds", EVAL_SEEDS); eq("seeds", "eval_margin_unused", collect(MARGIN_SEEDS)); eq("seeds", "det_rep_seeds", DET_SEEDS)
    eq("seeds", "smoke_synthetic_seed", SMOKE_SEED); eq("seeds", "smoke_reserve_unused", SMOKE_RESERVE)
    eq("seeds", "reserve_test_seeds_unused", RESERVE_TEST_SEEDS); eq("seeds", "s95_3a_eval_seeds_consumed_refused", S953A_EVAL_CONSUMED)
    (length(REFUSED) == N_REFUSED && length(t["seeds"]["refused_ranges"]) == N_REFUSED) || error("PARAMS: refused_ranges count")
    eq("seeds", "refused_ranges", [[first(r), last(r)] for (r, _) in REFUSED])          # 1:1 with the seed_guard intervals
    eq("params", "G", G_RUN); eq("params", "T_GEN", T_GEN); eq("params", "N_POP", N_POP); eq("params", "N_REEVAL", N_REEVAL)
    eq("params", "REEVAL_GEN", G_RUN); eq("params", "SMOKE_G", G_SMOKE); eq("params", "SMOKE_REEVAL_GEN", G_SMOKE)
    eq("params", "REP", "CONT_LIN30"); eq("params", "PLAST_MODE", "off"); eq("params", "N_PARAMS", S2.N_PARAMS)
    eq("params", "N_OUT", S2.N_OUT); eq("params", "N_IN", S2.N_IN); eq("params", "Q_SCALE", S2.Q_SCALE); eq("params", "W_MAX", Int(S2.W_MAX))
    eq("params", "EROSION_P22", C3.EROSION_P22); eq("params", "INIT_OFFSET_P22", C3.INIT_OFFSET_P22)
    eq("params", "MOVE_COST_NUM", C3.MOVE_COST_NUM); eq("params", "MOVE_COST_DEN", C3.MOVE_COST_DEN)
    eq("params", "N_COST_CONT", N_COST_CONT); eq("params", "N_COST_NOCTL", N_COST_NOCTL)
    eq("params", "P_MUT_NUM", P_MUT_NUM); eq("params", "P_MUT_DEN", P_MUT_DEN); eq("params", "P_MUT_SHIFT_BITS", A3.P_MUT_SHIFT)
    eq("params", "U5_LIMIT", Int(S2.U5_LIMIT)); eq("params", "U33_LIMIT", Int(S2.U33_LIMIT)); eq("params", "U257_LIMIT", Int(B3.U257_LIMIT))
    eq("params", "IH_K", S2.IH_K)
    eq("params", "IH_HALF_SPAN", S2.IH_HALF_SPAN); eq("params", "RESERVOIR", RESERVOIR); eq("params", "T_SEG", SC.T_SEG)
    eq("params", "T_MOVE", SC.T_MOVE); eq("params", "PATCH_SRC_SCALE", SC.PATCH_SRC_SCALE); eq("params", "R_SENSE", SC.R_SENSE)
    eq("params", "INTERO_THETA_A", SC.INTERO_THETA_A); eq("params", "KC_LIFE", SC.KC_LIFE); eq("params", "P_EDGE", P_EDGE)
    eq("params", "K_CELLS", SC.K_CELLS); eq("params", "K_REM_MIN", SC.K_REM_MIN); eq("params", "BIGPREC", SC.BIGPREC)
    eq("params", "YOKED_SHIFT_MIN", 250); eq("params", "YOKED_SHIFT_SPAN", 501); eq("params", "TRACK_CHEB", SC.TRACK_CHEB)
    eq("params", "CHECKPOINT_GENS", CHECKPOINT_GENS); eq("params", "DONOR_PATCH_DIR_TAG", B3.TAGS_3B[1])
    eq("params", "YOKED_SHIFT_TAG", B3.TAGS_3B[2]); eq("params", "MUT_GATE_TAG", B3.TAGS_3B[3]); eq("params", "MUT_ROW_TAG", B3.TAGS_3B[4])
    eq("params", "MUT_VAL_TAG", B3.TAGS_3B[5]); eq("params", "PICK_TAG", PICK_TAG); eq("params", "REEVAL_PICK_TAG", REEVAL_PICK_TAG)
    eq("params", "NC_RAND_TAG", B3.NC_RAND_TAG)
    (B3.TAGS_3B[6] == PICK_TAG && B3.TAGS_3B[7] == REEVAL_PICK_TAG) || error("PARAMS: pick tags")
    eq("arms", "names", ARMS); eq("arms", "reeval_names", REEVALS); eq("arms", "aux_reeval_names", AUX_REEVALS)
    eq("gates", "max_gen0_collapse", MAX_GEN0_COLLAPSE); eq("gates", "min_wins", MIN_WINS); eq("gates", "n_eval", N_EVAL)
    eq("gates", "wilcoxon_alpha", ALPHA); eq("gates", "min_median_diff_strict_gt", 0.0)
    eq("gates", "probe_axis_min_steps", PROBE_AXIS_MIN_STEPS); eq("gates", "probe_max_env_shortfall", PROBE_MAX_ENV_SHORTFALL)
    eq("gates", "probe_max_null_pass", PROBE_MAX_NULL_PASS); eq("gates", "probe_nc_rand_n", PROBE_NC_RAND_N)
    eq("gates", "probe_nc_rand_max_pass", PROBE_NC_RAND_MAX_PASS); eq("gates", "probe_axis_min_contrib_ind", PROBE_AXIS_MIN_CONTRIB)
    eq("gates", "probe_min_flip_num", numerator(PROBE_MIN_FLIP_Q)); eq("gates", "probe_min_flip_den", denominator(PROBE_MIN_FLIP_Q))
    eq("gates", "probe_min_delta_num", numerator(PROBE_MIN_DELTA_Q)); eq("gates", "probe_min_delta_den", denominator(PROBE_MIN_DELTA_Q))
    eq("gates", "probe_require_both_axes", true)
    eq("gates", "probe_require_both_pooled_and_ind_mean", true); eq("gates", "probe_min_pass_lineages", PROBE_MIN_PASS)
    eq("gates", "yoked_move_ratio_min", YM_RATIO_MIN); eq("gates", "yoked_move_ratio_max", YM_RATIO_MAX)
    eq("gates", "gs5_max_mean_abs_r", GS5_MAX_R); eq("gates", "nc_count", NC_COUNT); eq("gates", "total_freeze_files", N_FREEZE_FILES)
    eq("gates", "total_freeze_entries", N_FREEZE_ENTRIES); eq("gates", "max_cons_err_per_world", MAX_CONS_ERR)
    Set(keys(t["predictions"])) == Set(LABELS) || error("PARAMS: [predictions] labels")
    all(k -> t["predictions"][k] isa String, LABELS) || error("PARAMS: [predictions] values")
    for k in LABELS; push!(seen["predictions"], k); end
    (t["secondary_predictions"]["n_joint_causal_min"] isa Integer && t["secondary_predictions"]["mean_diag_w_g63_gt_zero"] isa Bool) ||
        error("PARAMS: [secondary_predictions] values")
    push!(seen["secondary_predictions"], "n_joint_causal_min"); push!(seen["secondary_predictions"], "mean_diag_w_g63_gt_zero")
    eq("nc_p22_4", "formula", NC_P22_4_FORMULA); eq("nc_p22_4", "n_inputs", length(B3.synth_32_inputs()))
    eq("nc_p22_4", "n_false_positive_patterns", 8); eq("nc_p22_4", "n_valid_patterns", 4)
    eq("nc_p22_4", "n_rand_weights", PROBE_NC_RAND_N); eq("nc_p22_4", "max_rand_pass", PROBE_NC_RAND_MAX_PASS)
    eq("nc_p22_4", "rand_weight_half_span", 128); eq("nc_p22_4", "u257_limit", Int(B3.U257_LIMIT))
    eq("nc_p22_4", "nc_rand_tag", B3.NC_RAND_TAG)
    for sec in secs
        extra = setdiff(Set(keys(t[sec])), seen[sec])
        isempty(extra) || error("PARAMS: $sec has unchecked keys $(join(sort(collect(extra)), ", "))")
    end
    # the parameters the frozen cores fix, against the same table
    (2^(32 - A3.P_MUT_SHIFT) == P_MUT_DEN && S2.N_PARAMS == S2.N_OUT * S2.N_IN && SC.creq_units(N_COST_CONT) == 7 &&
     C3.MOVE_COST_CELL == C3.MOVE_COST_NUM / C3.MOVE_COST_DEN && A3.N_COST_CONT == N_COST_CONT && A3.N_COST_NOCTL == N_COST_NOCTL &&
     Int(B3.U257_LIMIT) % 257 == 0 && 2^32 % 257 == 1 &&
     yoked_shift_3b(SMOKE_SEED, 0, 1) == 250 + Int(SC.derive_u32(B3.TAGS_3B[2], SMOKE_SEED, 0, 1) % 501)) || error("PARAMS: core constants")
    return true
end
const NC_P22_4_FORMULA = "n_x >= 1 && n_y >= 1 && flip_x >= 1//4 && delta_x >= 1//5 && flip_y >= 1//4 && delta_y >= 1//5"
script_shas() = (run = sha_file(RUN_FILE), nc = sha_file(NC_FILE), core = sha_file(CORE_FILE))
script_sha_line(shas) = "script_sha256 run=$(shas.run) nc=$(shas.nc) core=$(shas.core)"
# out/neg_controls.out (spec §5.1): the non-empty lines are exactly 23: lines 1..22 each ^NC-(S(1[0-8]|[1-9])|P22-[1-4])\tPASS\t(.+)$
# with each of the 22 ids once, line 23 exactly ALL_22_NC_PASS; nothing else. (r14) the NC-S11 summary carries the script_sha256.
const NC_LINE = r"^NC-(S(1[0-8]|[1-9])|P22-[1-4])\tPASS\t(.+)$"
const NC_IDS = vcat(["S$k" for k in 1:18], ["P22-$k" for k in 1:4])
function check_nc_record(text::AbstractString, shas)
    lines = [ln for ln in split(text, '\n') if !isempty(ln)]
    length(lines) == NC_COUNT + 1 || error("NC-RECORD: $(length(lines)) non-empty lines (exactly $(NC_COUNT + 1) required)")
    lines[end] == "ALL_22_NC_PASS" || error("NC-RECORD: line 23 is not ALL_22_NC_PASS")
    ids = String[]; s11 = ""
    for (i, ln) in enumerate(lines[1:end-1])
        m = match(NC_LINE, ln)
        m === nothing && error("NC-RECORD: line $i does not match NC-<id>\\tPASS\\t<summary>")
        push!(ids, m.captures[1])
        m.captures[1] == "S11" && (s11 = m.captures[3])
    end
    for k in NC_IDS
        c = count(==(k), ids)
        c == 1 || error("NC-RECORD: NC-$k has $c PASS lines (exactly 1 required)")
    end
    occursin(script_sha_line(shas), s11) || error("NC-RECORD: the NC-S11 script_sha256 differs from the scripts on disk")
    return true
end
# out/smoke.fingerprint (spec §5.2): exactly these 11 keys.
const FP_KEYS = ["julia_version", "arch", "os", "s95_3b_run_sha256", "s95_3b_core_sha256", "s95_3a_core_sha256", "neg_controls_sha256",
                 "neg_controls_out_sha256", "freeze_s95_3b_sha256", "freeze_s95_3a_sha256", "smoke_out_sha256"]
current_fingerprint(smoke_sha::AbstractString; nc_out_sha::AbstractString = sha_file(NC_OUT)) = Dict(
    "julia_version" => string(VERSION), "arch" => string(Sys.ARCH), "os" => string(Sys.KERNEL),
    "s95_3b_run_sha256" => sha_file(RUN_FILE), "s95_3b_core_sha256" => sha_file(CORE_FILE), "s95_3a_core_sha256" => sha_file(CORE3A_FILE),
    "neg_controls_sha256" => sha_file(NC_FILE), "neg_controls_out_sha256" => nc_out_sha, "freeze_s95_3b_sha256" => sha_file(FREEZE_S953B),
    "freeze_s95_3a_sha256" => sha_file(FREEZE_S953A), "smoke_out_sha256" => String(smoke_sha))
fingerprint_text(d::Dict) = join(["$k=$(d[k])" for k in FP_KEYS], "\n") * "\n"
function check_fingerprint(text::AbstractString, cur::Dict)
    kv = Dict{String,String}()
    for ln in split(text, '\n')
        isempty(ln) && continue
        m = match(r"^([a-z0-9_]+)=(\S+)$", ln)
        m === nothing && error("FINGERPRINT: malformed line")
        haskey(kv, m.captures[1]) && error("FINGERPRINT: key $(m.captures[1]) twice")
        kv[m.captures[1]] = m.captures[2]
    end
    Set(keys(kv)) == Set(FP_KEYS) || error("FINGERPRINT: key set differs from the 11 required keys")
    for k in FP_KEYS
        kv[k] == cur[k] || error("FINGERPRINT: $k differs (recorded $(kv[k]), now $(cur[k]))")
    end
    return true
end
function gs0(mode::Symbol; say = println)
    nf = check_freezes()
    fz = A3.verify_existing_freezes!()
    nr = check_refs()
    B3.verify_contracts!()
    (sha_file(CORE3A_FILE) == SHA_S95_3A_CORE && sha_file(CORE3_FILE) == SHA_S95_3_CORE) || error("CONTRACT: core sha256")
    check_params()
    shas = script_shas()
    isfile(NC_OUT) || error("NC-RECORD: out/neg_controls.out missing")
    check_nc_record(read(NC_OUT, String), shas)
    say(@sprintf("GS-0 %d freeze files %d/%d OK (required path sets; S953aCore.verify_existing_freezes! %d/%d), [unchanged_refs] %d/%d OK (== code constants), 4 seam contracts (S953bCore.verify_contracts!: S953aCore 13 unchanged + P22 mapping / species + organ type + s95_3a_core.jl sha256) OK, predictions.toml (9 sections incl. [nc_p22_4] and the 29 refused_ranges, every key) == script constants, neg_controls.out exactly 23 non-empty lines (22 NC-<id>\\tPASS lines, each id once, + ALL_22_NC_PASS) with matching script_sha256",
                 N_FREEZE_FILES, nf, N_FREEZE_ENTRIES, fz.files, fz.entries, nr, N_UNCHANGED))
    if mode === :run
        (isfile(SMOKE_FP) && isfile(SMOKE_OUT)) || error("FINGERPRINT: out/smoke.fingerprint or out/smoke.out missing")
        check_fingerprint(read(SMOKE_FP, String), current_fingerprint(sha_file(SMOKE_OUT)))
        say("GS-0 smoke.fingerprint: all 11 keys recomputed and equal (julia_version, arch, os, 8 file sha256 incl. smoke.out)")
    end
    return shas
end

# ================================================================ the whole experiment
struct Experiment
    seeds::Vector{Int}
    G::Int
    donors::Dict{Tuple{Int,Int},IndResult}      # vision donors (seed, g), g = 0..G
    mdonors::Dict{Tuple{Int,Int},IndResult}     # self-move donors (seed, slot) of snap(seed, P22_LIVE_MUT)
    lins::Dict{Tuple{Int,String},Lineage}
    snaps::Dict{Tuple{Int,String},Vector{SnapEntry}}
    book::Dict{Tuple{Int,String},SnapExpect}
    reevals::Dict{Tuple{Int,String},ReevalResult}
    reg::Registry
    lin_order::Vector{Tuple{Int,String}}
    re_order::Vector{Tuple{Int,String}}
    donor_order::Vector{Tuple{Int,Int}}
    mdonor_order::Vector{Tuple{Int,Int}}
    arm_calls::Vector{Tuple{Int,String}}        # (seed, arm) at each lineage call (spawn or run)
    cond_calls::Vector{Tuple{Int,String}}       # (seed, cond) at each re-evaluation call, empty ones included
end
# A donor world (r4): live! on make_donor_env_p22_3b(seed, g) with W, n_cost 6, own vision, plasticity off, restarts on death; the
# ledger is read off the running world (start and each restart).
function run_donor_audited!(buf::SimBuf, seed::Int, g::Int, W::Lin30, name::String, slot::Int; env = denv(seed, g),
                            tamper_restart::Float64 = 0.0)
    r = live!(buf, env, mkind(seed, g, slot, name, false, W, N_COST_CONT, :live, nothing, nothing, :none; donor = true); keep = true,
              keep_spores = false, tamper_restart = tamper_restart)
    (length(r.vis_rec) == T_GEN && length(r.vel_cmd) == T_GEN && r.steps == T_GEN) || error("DONOR: $(length(r.vel_cmd)) heads")
    return r
end
# The audited donor against the frozen builder result (build_vision_donor_p22_3b / build_self_move_donor_p22_3b).
function same_as_frozen(r::IndResult, fz)
    ep = fz.res.pr.ep
    return r.vis_rec == fz.vis && r.vel_cmd == fz.vel && r.restarts == fz.restarts && r.final_digest == ep.final_digest &&
           r.steps == ep.steps && r.deferred == ep.deferred && r.maxerr === ep.max_cons_err && r.track == ep.metrics.track &&
           r.n_spores == length(ep.spores) && move8(r.ms) == move8(fz.res.ms) && r.ms.heads == fz.res.ms.heads
end
function run_keyed(f, order, threaded::Bool)
    res = Dict{eltype(order),IndResult}()
    if threaded
        tasks = [Threads.@spawn f(C3.P22Buf(), k) for k in order]
        for (j, t) in enumerate(tasks); res[order[j]] = fetch(t); end
    else
        b = C3.P22Buf()
        for k in order; res[k] = f(b, k); end
    end
    return res
end
function make_vision_donors(seeds, G; threaded = true, rev = false)
    keys_ = [(s, g) for s in seeds for g in 0:G]
    order = rev ? reverse(keys_) : keys_
    return run_keyed((b, k) -> run_donor_audited!(b, k[1], k[2], W_REF_TRACK_P22, "VISION_DONOR", 0), order, threaded), order
end
function make_move_donors(seeds, G, snaps; threaded = true, rev = false)
    keys_ = [(s, e.slot) for s in seeds for e in snaps[(s, LIVE_ARM)]]
    order = rev ? reverse(keys_) : keys_
    W_of = Dict((s, e.slot) => e.sp.W for s in seeds for e in snaps[(s, LIVE_ARM)])
    return run_keyed((b, k) -> run_donor_audited!(b, k[1], G, W_of[k], "SELF_MOVE_DONOR", k[2]), order, threaded), order
end
# threaded: lineages and slots in parallel tasks; else one thread, in forward order (rev = false) or with the 4 axes reversed
# (rev = true: vision donor generations, arms, slots within each generation, self-move donor slots, conditions and their slots;
# generation order kept).
function run_experiment(seeds::Vector{Int}, G::Int; threaded::Bool = true, rev::Bool = false, keep0::Bool = false, say = nothing)
    (threaded && rev) && error("RUN: the reversed order is single-threaded")
    t0 = time()
    donors, donor_order = make_vision_donors(seeds, G; threaded = threaded, rev = rev)
    say === nothing || (say(@sprintf("  vision donors %d (%.1f s)", length(donors), time() - t0)); flush(stdout))
    reg = Registry(seeds, ARMS)
    keys_ = [(s, a) for s in seeds for a in ARMS]
    lin_order = rev ? reverse(keys_) : keys_
    lins = Dict{Tuple{Int,String},Lineage}()
    arm_calls = Tuple{Int,String}[]; cond_calls = Tuple{Int,String}[]
    if threaded
        tasks = [(push!(arm_calls, k); Threads.@spawn run_lineage(k[1], k[2], G, donors, reg; threaded = true, keep0 = keep0)) for k in lin_order]
        for (j, t) in enumerate(tasks); lins[lin_order[j]] = fetch(t); end
    else
        buf = C3.P22Buf()
        for k in lin_order
            push!(arm_calls, k)
            lins[k] = run_lineage(k[1], k[2], G, donors, reg; threaded = false, buf = buf, slot_rev = rev, keep0 = keep0)
        end
    end
    say === nothing || (say(@sprintf("  lineages %d (%.1f s)", length(lins), time() - t0)); flush(stdout))
    snaps = Dict{Tuple{Int,String},Vector{SnapEntry}}(); book = Dict{Tuple{Int,String},SnapExpect}()
    for s in seeds, a in (rev ? reverse(ARMS) : ARMS)
        snaps[(s, a)], book[(s, a)] = make_snapshot(s, a, lins[(s, a)].last_bank, G, reg)
    end
    mdonors, mdonor_order = make_move_donors(seeds, G, snaps; threaded = threaded, rev = rev)
    say === nothing || (say(@sprintf("  self-move donors %d (%.1f s)", length(mdonors), time() - t0)); flush(stdout))
    rkeys = [(s, c) for s in seeds for c in CONDS]
    re_order = rev ? reverse(rkeys) : rkeys
    reevals = Dict{Tuple{Int,String},ReevalResult}()
    if threaded
        tasks = [(push!(cond_calls, k); Threads.@spawn run_reeval(k[1], k[2], snaps[(k[1], REEVAL_DEF[k[2]][1])], book, G, donors, mdonors;
                                                                  threaded = true)) for k in re_order]
        for (j, t) in enumerate(tasks); reevals[re_order[j]] = fetch(t); end
    else
        buf = C3.P22Buf()
        for k in re_order
            push!(cond_calls, k)
            reevals[k] = run_reeval(k[1], k[2], snaps[(k[1], REEVAL_DEF[k[2]][1])], book, G, donors, mdonors; threaded = false, buf = buf,
                                    slot_rev = rev)
        end
    end
    say === nothing || (say(@sprintf("  re-evaluations %d (%.1f s)", length(reevals), time() - t0)); flush(stdout))
    for ((s, c), r) in reevals; verify_snapshot_use(snaps[(s, REEVAL_DEF[c][1])], r.used); end
    for s in seeds; verify_shared_env([reevals[(s, c)] for c in CONDS], s, G, donors, mdonors); end
    return Experiment(seeds, G, donors, mdonors, lins, snaps, book, reevals, reg, lin_order, re_order, donor_order, mdonor_order,
                      arm_calls, cond_calls)
end

# Every compared item of the given seeds (§5.3 ①..⑤) => value: executed worlds (L lineage individual, R re-evaluation individual,
# D vision donor, M self-move donor) => digest; donor restart world counts (DW, MW) => 1 + restarts; bank_g content digests (B);
# old E2c probe (n_j, nflip_j, dsum_j) (P); the E2c' 2-axis probe of REEVAL_LIVE, EVOLVED_OFF_IN_LIVE and REEVAL_ZERO_C6 (PX); S_cond
# (S); the Gen 0 runtime probe NC counts (G0, G0X).
function world_map(ex::Experiment, seeds)
    m = Dict{String,String}()
    add!(k, v) = (haskey(m, k) && error("WORLDS: key $k twice"); m[k] = v)
    for s in seeds
        for a in ARMS
            for (k, v) in ex.lins[(s, a)].worlds; add!(k, v); end
            p = ex.lins[(s, a)].gen0_probe
            add!("G0 $s $a", "$(p.n),$(p.nflip),$(p.dsum),$(p.n_mismatch),$(p.ndnz)")
            add!("G0X $s $a", axes_str(p.ax))
        end
        for c in CONDS
            r = ex.reevals[(s, c)]
            for (k, v) in r.worlds; add!(k, v); end
            add!("S $s $c", string(r.score))
        end
        for x in ex.reevals[(s, "REEVAL_LIVE")].inds; add!("P $s $(x.slot)", "$(x.probe.n),$(x.probe.nflip),$(x.probe.dsum)"); end
        for c in ("REEVAL_LIVE", "EVOLVED_OFF_IN_LIVE", "REEVAL_ZERO_C6"), x in ex.reevals[(s, c)].inds
            add!("PX $s $c $(x.slot)", axes_str(x.probe.ax))     # E2c' 2-axis probe (n_all, mismatches, both axes, breakdowns)
        end
        for g in 0:ex.G
            d = ex.donors[(s, g)]; add!("D $s $g", d.digest); add!("DW $s $g", string(1 + d.restarts))
        end
        for e in ex.snaps[(s, LIVE_ARM)]
            d = ex.mdonors[(s, e.slot)]; add!("M $s $(e.slot)", d.digest); add!("MW $s $(e.slot)", string(1 + d.restarts))
        end
    end
    return m
end
n_slots(m::Dict{String,String}) = count(k -> split(k, ' ')[1] in ("L", "R", "D", "M"), collect(keys(m)))
n_donor_worlds(m::Dict{String,String}) = sum((parse(Int, v) for (k, v) in m if split(k, ' ')[1] in ("DW", "MW")); init = 0)
function compare_worlds(m1::Dict{String,String}, m2::Dict{String,String})
    ks = Set(keys(m1)) == Set(keys(m2)); nn = length(m1) == length(m2)
    same = ks && nn && all(k -> m1[k] == m2[k], collect(keys(m1)))
    return (keys = ks, count = nn, n1 = length(m1), n2 = length(m2), ndiff = ks ? count(k -> m1[k] != m2[k], collect(keys(m1))) : -1,
            slots1 = n_slots(m1), slots2 = n_slots(m2), dw1 = n_donor_worlds(m1), dw2 = n_donor_worlds(m2), pass = same)
end
# The visit log of one seed.
struct VisitLog
    lin::Vector{Tuple{String,Int,Int}}
    gen_calls::Vector{Tuple{String,Int}}
    re::Vector{Tuple{String,Int}}
    donors::Vector{Int}
    mdonors::Vector{Int}
    arm_calls::Vector{Tuple{Int,String}}
    cond_calls::Vector{Tuple{Int,String}}
end
visit_log(ex::Experiment, s::Int) = VisitLog(vcat(Tuple{String,Int,Int}[], [ex.lins[k].visits for k in ex.lin_order if k[1] == s]...),
                                             vcat(Tuple{String,Int}[], [ex.lins[k].gen_calls for k in ex.lin_order if k[1] == s]...),
                                             vcat(Tuple{String,Int}[], [ex.reevals[k].visits for k in ex.re_order if k[1] == s]...),
                                             [g for (ss, g) in ex.donor_order if ss == s], [k for (ss, k) in ex.mdonor_order if ss == s],
                                             [k for k in ex.arm_calls if k[1] == s], [k for k in ex.cond_calls if k[1] == s])
function runs_by(v::Vector, key)
    out = Vector{typeof(v)}()
    for x in v
        (isempty(out) || key(out[end][1]) != key(x)) ? push!(out, [x]) : push!(out[end], x)
    end
    return out
end
# The 4-axis reversal of a forward log (r10).
function reverse_log(f::VisitLog)
    lin = Tuple{String,Int,Int}[]
    for arm_run in reverse(runs_by(f.lin, x -> x[1])), g_run in runs_by(arm_run, x -> x[2]); append!(lin, reverse(g_run)); end
    gc = Tuple{String,Int}[]
    for arm_run in reverse(runs_by(f.gen_calls, x -> x[1])); append!(gc, arm_run); end
    re = Tuple{String,Int}[]
    for c_run in reverse(runs_by(f.re, x -> x[1])); append!(re, reverse(c_run)); end
    return VisitLog(lin, gc, re, reverse(f.donors), reverse(f.mdonors), reverse(f.arm_calls), reverse(f.cond_calls))
end
# The forward log is canonical: arms in ARMS order, generations ascending (every generation called), slots ascending; conditions in
# CONDS order, slots ascending; vision donors g = 0..G; self-move donors slots 1..n.
function canonical_forward(f::VisitLog, G::Int)
    arms = [r[1][1] for r in runs_by(f.lin, x -> x[1])]
    lin_ok = arms == ARMS && all(r -> issorted([x[2] for x in r]) && all(gr -> [x[3] for x in gr] == collect(1:length(gr)), runs_by(r, x -> x[2])),
                                 runs_by(f.lin, x -> x[1]))
    gc_ok = f.gen_calls == [(a, g) for a in ARMS for g in 0:G-1]
    conds = [r[1][1] for r in runs_by(f.re, x -> x[1])]
    re_ok = all(c -> c in CONDS, conds) && issorted(conds; by = c -> findfirst(==(c), CONDS)) && length(unique(conds)) == length(conds) &&
            all(r -> [x[2] for x in r] == collect(1:length(r)), runs_by(f.re, x -> x[1]))
    calls_ok = [x[2] for x in f.arm_calls] == ARMS && [x[2] for x in f.cond_calls] == CONDS &&
               length(unique([x[1] for x in [f.arm_calls; f.cond_calls]])) == 1
    return lin_ok && gc_ok && re_ok && calls_ok && f.donors == collect(0:G) && f.mdonors == collect(1:length(f.mdonors))
end
same_log(a::VisitLog, b::VisitLog) = a.lin == b.lin && a.gen_calls == b.gen_calls && a.re == b.re && a.donors == b.donors &&
                                     a.mdonors == b.mdonors && a.arm_calls == b.arm_calls && a.cond_calls == b.cond_calls
function check_reversal(fwd::VisitLog, rev::VisitLog, G::Int)
    canon = canonical_forward(fwd, G)
    exact = same_log(rev, reverse_log(fwd))
    # a slot log of <= 1 entry is its own reversal; the 4 arm calls and the 10 condition calls are always there and must differ
    differs = fwd.lin != rev.lin && fwd.gen_calls != rev.gen_calls && (length(fwd.re) <= 1 || fwd.re != rev.re) &&
              (length(fwd.donors) <= 1 || fwd.donors != rev.donors) && (length(fwd.mdonors) <= 1 || fwd.mdonors != rev.mdonors) &&
              fwd.arm_calls != rev.arm_calls && fwd.cond_calls != rev.cond_calls
    return (canon = canon, exact = exact, differs = differs, nlin = length(rev.lin), ngen = length(rev.gen_calls), nre = length(rev.re),
            nd = length(rev.donors), nm = length(rev.mdonors), narm = length(rev.arm_calls), ncond = length(rev.cond_calls),
            pass = canon && exact && differs)
end

function integrity(ex::Experiment)
    tot = WorldAudit()
    for L in values(ex.lins); merge_audit!(tot, L.audit); end
    for r in values(ex.reevals); merge_audit!(tot, r.audit); end
    nw = tot.n_worlds
    da = WorldAudit()
    for k in sort(collect(keys(ex.donors))); audit_add!(da, "vision donor $k", [ex.donors[k]]; donor = true); end
    for k in sort(collect(keys(ex.mdonors))); audit_add!(da, "self-move donor $k", [ex.mdonors[k]]; donor = true); end
    dn_want = sum((1 + d.restarts for d in values(ex.donors)); init = 0) + sum((1 + d.restarts for d in values(ex.mdonors)); init = 0)
    n_lin_led = tot.ledger_n
    merge_audit!(tot, da)
    return (maxerr = tot.maxerr, classes = tot.classes, ledger_ok = isempty(tot.ledger_err) && n_lin_led == nw && da.ledger_n == dn_want,
            ledger_err = tot.ledger_err, ledger_n = n_lin_led, donor_ledger_n = da.ledger_n, donor_ledger_want = dn_want,
            n_settle = tot.n_settle, n_moves = tot.n_moves, move_illegal = tot.move_illegal, kc_viol = tot.kc_viol,
            bill_viol = tot.bill_viol, input_viol = tot.input_viol, n_worlds = nw, n_donors = length(ex.donors),
            n_mdonors = length(ex.mdonors), n_gen0 = tot.n_gen0, gen0_maxdev = tot.gen0_maxdev, ledger_sum = Float64(tot.ledger_sum))
end
integrity_ok(it) = it.maxerr < MAX_CONS_ERR && it.ledger_ok && it.gen0_maxdev < GEN0_TOL && it.classes[:illegal_zero] == 0 &&
    it.classes[:illegal_bill] == 0 && it.kc_viol == 0 && it.bill_viol == 0 && it.input_viol == 0 && it.move_illegal == 0 &&
    it.n_settle == it.classes[:normal]
fmt_integrity(it) = @sprintf("spore settlements %d (2400-bit verified by the frozen try_spore!; normal %d, illegal zero charge %d, illegal billing %d), moves %d (2400-bit verified by the frozen move_main_comp_conserved!; illegal zero-cost moves %d), worlds %d (+ %d vision donors, %d self-move donors), max per-world conservation error %.3e (< 1e-9), Gen 0 worlds (incl. donor starts / restarts) %d max |capital - bf(RESERVOIR)| %.3e (< %.3e), external capital ledger %d worlds + %d donor worlds (= 1 + restarts each, expected %d) exact (2 layers) %s%s, KC / billing / input audit violations %d / %d / %d",
    it.n_settle, it.classes[:normal], it.classes[:illegal_zero], it.classes[:illegal_bill], it.n_moves, it.move_illegal, it.n_worlds,
    it.n_donors, it.n_mdonors, it.maxerr, it.n_gen0, it.gen0_maxdev, GEN0_TOL, it.ledger_n, it.donor_ledger_n, it.donor_ledger_want,
    it.ledger_ok, isempty(it.ledger_err) ? "" : " [" * it.ledger_err * "]", it.kc_viol, it.bill_viol, it.input_viol)

score_vec(ex, cond) = [ex.reevals[(s, cond)].score for s in ex.seeds]
probe_vec(ex, cond = "REEVAL_LIVE") = [ex.reevals[(s, cond)].probe for s in ex.seeds]
zero_A_vec(ex) = [(ps.ax.x.A, ps.ax.y.A) for ps in probe_vec(ex, "REEVAL_ZERO_C6")]
n_ind_of(ex, cond) = sum(length(ex.reevals[(s, cond)].inds) for s in ex.seeds)
gen0_probe_sum(ex, arm) = (p = ProbeInd(); for s in ex.seeds; add_probe!(p, ex.lins[(s, arm)].gen0_probe); end; p)
judge_experiment(ex::Experiment, invalid_base::Vector{String}) =
    judge(; invalid_base = invalid_base, gen0_empty = count(s -> ex.lins[(s, LIVE_ARM)].sums[1].bank == 0, ex.seeds),
          scores = Dict(c => score_vec(ex, c) for c in CONDS), probes = probe_vec(ex), zero_A = zero_A_vec(ex),
          nulls = probe_vec(ex, "EVOLVED_OFF_IN_LIVE"),
          gen0_live = gen0_probe_sum(ex, LIVE_ARM), gen0_const = gen0_probe_sum(ex, NOMUT_ARM))
fmt_pnc(j) = @sprintf("NC_PROBE_LIVE_EQ_BASE [%s] %s; NC_PROBE_CONST_W_ZERO %s", j.pnc.mode === :reeval_live ? "REEVAL_LIVE" :
                      "all_extinct: REEVAL_LIVE 0 heads, Gen 0 P22_LIVE_MUT", j.pnc.live_eq ? "PASS" : "INVALID", j.pnc.const_zero ? "PASS" : "INVALID")

function runlen(v::Vector{Int})
    runs = Int[]; k = 0
    for x in v
        if x == 1; k += 1; elseif k > 0; push!(runs, k); k = 0; end
    end
    k > 0 && push!(runs, k)
    return isempty(runs) ? 0.0 : sum(runs) / length(runs)
end
# GS-5 / §5.4: the YOKED-2D vision donor streams, the cyclic shifts and the residual correlations. PASS iff every shift is in
# [250, 750] and both mean|r| < 0.50.
function yoked_audit(ex::Experiment; say = println)
    ok = true; shifts = Int[]; cors_seg = Float64[]
    for s in ex.seeds, g in 0:ex.G
        dn = ex.donors[(s, g)]; V = dn.vis_rec
        length(V) == T_GEN || (ok = false)
        if s == ex.seeds[1] && (g <= 1 || g == ex.G)
            on = [sum(v[d] for v in V) / T_GEN for d in 1:4]
            rl = [runlen([v[d] for v in V]) for d in 1:4]
            say(@sprintf("  vision donor (%d, g %2d): restarts %d  moves %d  ON E/W/S/N %.3f %.3f %.3f %.3f  runlen %.1f %.1f %.1f %.1f",
                         s, g, dn.restarts, dn.ms.moves, on..., rl...))
        end
        for slot in 1:N_POP
            sh = yoked_shift_3b(s, g, slot); push!(shifts, sh)
            ys = [V[mod(t - 1 + sh, T_GEN)+1] for t in 1:T_GEN]
            for d in 1:4
                c = corr([v[d] for v in ys], [v[d] for v in V]); isnan(c) || push!(cors_seg, c)
            end
        end
    end
    cors_own = vcat(Float64[], [L.cors_own for L in values(ex.lins)]..., [r.cors_own for r in values(ex.reevals)]...)
    mabs(v) = isempty(v) ? NaN : sum(abs, v) / length(v)
    range_ok = all(x -> 250 <= x <= 750, shifts)
    r1 = mabs(cors_seg); r2 = mabs(cors_own)
    say(@sprintf("  shifts: %d slots, min %d max %d (range [250, 750]: range_ok = %s)", length(shifts), minimum(shifts), maximum(shifts), range_ok))
    say(@sprintf("  residual corr(shifted donor, donor) mean|r| %.4f over %d streams (< %.2f: %s); corr(yoked input, own vision) mean|r| %.4f over %d (< %.2f: %s)",
                 r1, length(cors_seg), GS5_MAX_R, r1 < GS5_MAX_R, r2, length(cors_own), GS5_MAX_R, r2 < GS5_MAX_R))
    return ok && range_ok && !isempty(cors_seg) && !isempty(cors_own) && r1 < GS5_MAX_R && r2 < GS5_MAX_R
end

checkpoints(G) = sort(unique(vcat([g for g in CHECKPOINT_GENS if g <= G - 1], [G - 1])))
nanmean(v) = (w = [x for x in v if !isnan(x)]; isempty(w) ? NaN : sum(w) / length(w))
function mutation_counts(L::Lineage)
    return (trials = sum(x.trials for x in L.sums), deferred = sum(x.deferred for x in L.sums), mut = sum(x.mut_spores for x in L.sums),
            rows = ntuple(o -> sum(x.rows[o] for x in L.sums), 5), germ = sum((x.germ_mut for x in L.sums[2:end]); init = 0),
            paid = sum(x.spores_paid for x in L.sums))
end
nomut_zero(ex::Experiment) =
    all(s -> (q = mutation_counts(ex.lins[(s, NOMUT_ARM)]); q.trials == 0 && q.mut == 0 && q.germ == 0), ex.seeds)
grand_diag(ex::Experiment) = grand_mean_diag([ex.lins[(s, LIVE_ARM)].lastW for s in ex.seeds])
function cost_decomposition(ex::Experiment, say)
    z = score_vec(ex, "REEVAL_ZERO_C6"); c4 = score_vec(ex, "REEVAL_NOCTL_C4"); nm = score_vec(ex, "EVOLVED_NOMUT")
    say("  REEVAL_ZERO_C6 - REEVAL_NOCTL_C4 per lineage: $(z .- c4); sums $(sum(z)) vs $(sum(c4)) (difference $(sum(z) - sum(c4)))")
    q, dec = cost_ratio(sum(nm), sum(c4))
    say("  EVOLVED_NOMUT / REEVAL_NOCTL_C4 (sums over the $(length(ex.seeds)) lineages): " *
        (q === nothing ? "undefined (numerator $(sum(nm)), denominator 0)" : "$(numerator(q))//$(denominator(q)) = $dec (numerator $(sum(nm)), denominator $(sum(c4)))") *
        "; per lineage EVOLVED_NOMUT $nm, REEVAL_NOCTL_C4 $c4, difference $(nm .- c4)")
    return q
end
rate_str(a, b) = b == 0 ? "NA" : @sprintf("%.4f", a / b)
rev_str(n, r) = n == 0 ? "NA [zero_consec_moves]" : @sprintf("%.4f", r / n)
# REEVAL_YOKED_MOVE disclosures (§3.3): donor restarts, command / move rates (lineage-pooled), L1 distributions and the r_move
# sensitivity subset [0.8, 1.25] (NA [zero_rate_or_steps] excluded and listed).
function yoked_move_disclosure(ex::Experiment, say)
    sub_live = Int[]; sub_ym = Int[]; na = String[]; inr = Int[]
    for s in ex.seeds
        ds = [ex.mdonors[(s, e.slot)] for e in ex.snaps[(s, LIVE_ARM)]]
        rl = ex.reevals[(s, "REEVAL_LIVE")]; ry = ex.reevals[(s, "REEVAL_YOKED_MOVE")]
        sl = sum((x.ms.heads for x in rl.inds); init = 0); cl = sum((x.ms.cmd for x in rl.inds); init = 0); ml = sum((x.ms.moves for x in rl.inds); init = 0)
        sy = sum((x.ms.heads for x in ry.inds); init = 0); cy = sum((x.ms.cmd for x in ry.inds); init = 0); my = sum((x.ms.moves for x in ry.inds); init = 0)
        l1l = ntuple(b -> sum((x.l1c[b] for x in rl.inds); init = 0), 3); l1y = ntuple(b -> sum((x.l1c[b] for x in ry.inds); init = 0), 3)
        ml1(c) = sum(c) == 0 ? NaN : (c[2] + 2 * c[3]) / sum(c)
        rstr = "NA [zero_rate_or_steps]"
        if sl == 0 || sy == 0 || ml == 0
            push!(na, "$s (steps_live $sl, steps_ym $sy, moves_live $ml)")
        else
            r = (my / sy) / (ml / sl); rstr = @sprintf("%.4f", r)
            if YM_RATIO_MIN <= r <= YM_RATIO_MAX
                push!(sub_live, rl.score); push!(sub_ym, ry.score); push!(inr, s)
            end
        end
        say(@sprintf("  %d donors %d: restarts total %d, with restarts >= 1: %d | LIVE cmd rate %s move rate %s L1 0/1/2 %s | YOKED_MOVE cmd rate %s move rate %s L1 0/1/2 %s | mean L1 diff %+.4f | r_move %s",
                     s, length(ds), sum((d.restarts for d in ds); init = 0), count(d -> d.restarts >= 1, ds), rate_str(cl, sl), rate_str(ml, sl),
                     string(l1l), rate_str(cy, sy), rate_str(my, sy), string(l1y), ml1(l1l) - ml1(l1y), rstr))
    end
    say("  r_move NA [zero_rate_or_steps] excluded: $(length(na))" * (isempty(na) ? "" : " (" * join(na, "; ") * ")"))
    if isempty(inr)
        say("  E2d sensitivity (r_move in [0.8, 1.25]): 0 lineages")
    else
        t = pair_test(sub_live, sub_ym)
        say(@sprintf("  E2d sensitivity (r_move in [0.8, 1.25], %d lineages %s): wins %d/%d, median diff %+.2f, Wilcoxon p %.6f (reference only)",
                     length(inr), string(inr), t.wins, length(t.d), t.med, t.p))
    end
end
wstr(W::Lin30) = join([join([string(wv(W, o, j)) for j in 1:6], ",") for o in 1:5], " | ")

function report(ex::Experiment, say)
    G = ex.G
    say("== lineages (bank sizes per generation; spores paid over all generations; final generation g = $(G - 1): mean ||W||_1, diag, brake bias W[5,6], track, steps)")
    for s in ex.seeds, a in ARMS
        L = ex.lins[(s, a)]; f = L.sums[end]; bs = [x.bank for x in L.sums]
        bstr = length(bs) <= 8 ? join(bs, " ") : join(bs[1:4], " ") * " .. " * join(bs[end-2:end], " ")
        say(@sprintf("%d %-15s banks [%s]  paid %7d  n_ind %2d  ||W||_1 %7.1f  diag %+7.2f  W[5,6] %+7.2f  track %.3f  steps %4.0f",
                     s, a, bstr, sum(x.spores_paid for x in L.sums), f.n_ind, f.l1, f.diag, f.brake, f.track, f.steps))
    end
    say("== mutation counts per (seed, arm): (1) settled emit_seq draws (port_deferred_count apart); (2) mutated spores (rows 1..5); (3) germinated mutant individuals g = 1..$(G - 1)")
    for s in ex.seeds, a in ARMS
        q = mutation_counts(ex.lins[(s, a)])
        say(@sprintf("%d %-15s paid %7d  trials %7d  port_deferred_count %6d  mutated %7d rows %s  germinated mutants %5d%s", s, a, q.paid,
                     q.trials, q.deferred, q.mut, string(q.rows), q.germ,
                     a == NOMUT_ARM ? ((q.trials == 0 && q.mut == 0 && q.germ == 0) ? "  [NOMUT: all 0]" : "  [NOMUT: NONZERO]") : ""))
    end
    say("== checkpoints g = $(join(checkpoints(G), ", ")) (lineage-equal means over lineages with individuals; diag also as the all-individual pool mean; ||W||_1 in integer units and q8 = /256)")
    for g in checkpoints(G), a in ARMS
        xs = [ex.lins[(s, a)].sums[g+1] for s in ex.seeds]
        ni = sum(x.n_ind for x in xs); l1 = nanmean([x.l1 for x in xs])
        mv = sum(x.moves for x in xs); cm = sum(x.cmd for x in xs); nc_ = sum(x.consec for x in xs); rv = sum(x.rev for x in xs)
        say(@sprintf("g %2d %-15s lineages %2d/%d  ||W||_1 %7.1f (q8 %6.3f)  diag %+7.2f (pool %+7.2f)  |offdiag| %6.2f  dir bias %+7.2f  W[5,6] %+7.2f  sat %.4f  track %.3f  move success %s (%d/%d)  immediate reversal %s (%d/%d)",
                     g, a, count(x -> x.n_ind > 0, xs), length(xs), l1, l1 / 256, nanmean([x.diag for x in xs]),
                     ni == 0 ? NaN : sum(x.diag_total for x in xs) / (4 * ni), nanmean([x.offdiag for x in xs]),
                     nanmean([x.dirbias for x in xs]), nanmean([x.brake for x in xs]), nanmean([x.sat for x in xs]), nanmean([x.track for x in xs]),
                     rate_str(mv, cm), mv, cm, rev_str(nc_, rv), rv, nc_))
    end
    gq, pq, nk = grand_diag(ex)
    say("mean_diag_w_g$(G - 1) (P22_LIVE_MUT, g = $(G - 1)): " * (gq === nothing ? "NA [all_lineages_extinct]" :
        "equal-lineage $(qstr(gq)) over K_alive = $nk; all-individual pool $(qstr(pq))"))
    say("== re-evaluation at g = $G (S_cond = spores paid by up to $N_REEVAL individuals; per-individual mean; track; living steps; moves)")
    for s in ex.seeds, c in CONDS
        r = ex.reevals[(s, c)]; n = length(r.inds)
        tr = n == 0 ? 0.0 : sum(x.track for x in r.inds) / (n * T_GEN)
        pstr = REEVAL_DEF[c][5] === :flip ? (c == "REEVAL_LIVE" ? "  old E2c probe " * fmt_probe(r.probe) : "") * "  " * fmt_axes(r.probe) : ""
        say(@sprintf("%d %-19s n_ind %2d  S_cond %5d  mean %s  track %.3f  steps %6d  moves %6d%s%s", s, c, n, r.score,
                     n == 0 ? "NA" : @sprintf("%.3f", r.score / n), tr, sum((x.steps for x in r.inds); init = 0),
                     sum((x.ms.moves for x in r.inds); init = 0), c in AUX_REEVALS ? "  [auxiliary, outside the gates]" : "", pstr))
    end
    say("== REEVAL_YOKED_MOVE disclosure")
    yoked_move_disclosure(ex, say)
    say("== cost decomposition")
    cost_decomposition(ex, say)
    say("== representative final weights (bank_$(G - 1); most frequent child weights, rows o = 1..5: s_E,s_W,s_S,s_N,s_intero,1)")
    for s in ex.seeds, a in (s == ex.seeds[1] ? ARMS : [LIVE_ARM])
        bank = ex.lins[(s, a)].last_bank
        cnt = Dict{Lin30,Int}()
        for sp in bank; cnt[sp.W] = get(cnt, sp.W, 0) + 1; end
        top = sort(collect(cnt); by = x -> (-x[2], x[1]))
        say("  $s $a: $(length(bank)) spores, $(length(cnt)) distinct weight vectors")
        for (W, k) in top[1:min(s == ex.seeds[1] ? 3 : 1, length(top))]; say("    x$k  [$(wstr(W))]"); end
    end
end

# ================================================================ GS-3: Gen 0 identity
function gs3(ex::Experiment, say)
    s = ex.seeds[1]; ok = true
    ref = LIVE_ARM
    for slot in 1:N_POP
        rs = Dict(a => ex.lins[(s, a)].gen0[slot] for a in ARMS)
        for a in ARMS
            r = rs[a]
            (r.slot == slot && r.steps == rs[ref].steps && length(r.trace) == r.steps && r.trace == rs[ref].trace && r.W === W_ZERO &&
             r.n_spores == rs[ref].n_spores && r.final_digest == rs[ref].final_digest && move8(r.ms) == move8(rs[ref].ms)) || (ok = false)
        end
    end
    b0 = Dict(a => ex.lins[(s, a)].bank0 for a in ARMS)
    bank_ok = all(a -> length(b0[a]) == length(b0[ref]) && all(k -> same_content(b0[a][k], b0[ref][k]), 1:length(b0[a])), MUT3)
    nomut_ok = length(b0[NOMUT_ARM]) == length(b0[ref]) &&
               all(k -> (x = b0[NOMUT_ARM][k]; y = b0[ref][k]; spore_id(x) == spore_id(y) && SC.same_rec(x.rec, y.rec) && x.W === W_ZERO &&
                         !x.mutated && x.row == 0 && x.n_cost == y.n_cost), 1:length(b0[ref]))
    nm = count(sp -> sp.mutated, b0[ref])
    say(@sprintf("GS-3 Gen 0 (seed %d, %d slots, W = 0, n_cost = 6): 4 arms identical per-step world digests over the whole life: %s; bank_0 (%d spores, %d mutated children; owner excluded) identical across the 3 mutating arms: %s; NOMUT bank_0 same ids / records with W = 0, unmutated, row 0: %s",
                 s, N_POP, ok, length(b0[ref]), nm, bank_ok, nomut_ok))
    return ok && bank_ok && nomut_ok && !isempty(b0[ref])
end

# ================================================================ GS-4: probe negative controls
function gs4(ex::Experiment, say)
    j = judge_experiment(ex, String[])
    g0l = gen0_probe_sum(ex, LIVE_ARM); g0c = gen0_probe_sum(ex, NOMUT_ARM)
    pv = probe_vec(ex)
    say(@sprintf("GS-4 NC_PROBE_LIVE_EQ_BASE (every living head): lineages %d, :extinct %d, REEVAL_LIVE N_steps_live %d, differences %d (A_x %d, A_y %d); Gen 0 P22_LIVE_MUT n_gen0_steps %d, differences %d -> mode %s, %s",
                 length(pv), count(ps -> ps.n_ind == 0, pv), sum(ps.n_all for ps in pv), sum(ps.n_mismatch_all for ps in pv),
                 sum(ps.ax.x.A for ps in pv), sum(ps.ax.y.A for ps in pv), g0l.ax.n_all, g0l.ax.n_mismatch, j.pnc.mode, j.pnc.live_eq ? "PASS" : "INVALID"))
    say(@sprintf("GS-4 NC_PROBE_CONST_W_ZERO (Gen 0 P22_LIVE_NOMUT, W = 0, every living head): n_const_steps %d, T_asym_x %d, T_asym_y %d, flip_x %d, flip_y %d, dir_x != 0 %d, dir_y != 0 %d, dsum_x %d, dsum_y %d, |T_act_x| %d, |T_act_y| %d -> %s",
                 g0c.ax.n_all, g0c.ax.x.asym, g0c.ax.y.asym, g0c.ax.x.nflip_asym, g0c.ax.y.nflip_asym, g0c.ax.x.ndnz_act, g0c.ax.y.ndnz_act,
                 g0c.ax.x.dsum_asym, g0c.ax.y.dsum_asym, g0c.ax.x.act, g0c.ax.y.act, j.pnc.const_zero ? "PASS" : "INVALID"))
    pz = probe_vec(ex, "REEVAL_ZERO_C6"); pn = probe_vec(ex, "EVOLVED_OFF_IN_LIVE")
    say(@sprintf("GS-4 E2c' measured in REEVAL_LIVE (heads %d), EVOLVED_OFF_IN_LIVE (heads %d, differences %d), REEVAL_ZERO_C6 (A_x %d, A_y %d, |T_act| %d)",
                 sum(ps.n_all for ps in pv), sum(ps.n_all for ps in pn), sum(ps.n_mismatch_all for ps in pn), sum(ps.ax.x.A for ps in pz),
                 sum(ps.ax.y.A for ps in pz), sum(ps.ax.x.N + ps.ax.y.N for ps in pz)))
    zero_ok = all(ps -> ps.ax.x.N == 0 && ps.ax.y.N == 0 && ps.n_mismatch_all == 0, pz) && sum(ps.n_mismatch_all for ps in pn) == 0
    # the OFF block probe NC on the Gen 0 environment: W_REF_TRACK_P22 and up to 3 evolved P22_OFF_MUT weights
    s = ex.seeds[1]; env0 = genv(s, 0); b = C3.P22Buf()
    evolved = unique([sp.W for sp in ex.lins[(s, "P22_OFF_MUT")].last_bank])
    Ws = vcat([W_REF_TRACK_P22], evolved[1:min(3, length(evolved))])
    n5 = 0; d5 = 0
    for (k, W) in enumerate(Ws)
        r = live!(b, env0, mkind(s, 0, k, "P22_OFF_MUT", false, W, N_COST_CONT, :off, nothing, nothing, :off_nc))
        n5 += r.probe.n; d5 += r.probe.nflip
    end
    v5 = probe_nc_verdict(n5, d5)
    say("GS-4 OFF block probe NC ($(length(Ws)) weight vectors): n_probe_nc $n5, difference $d5 -> $v5")
    return j.pnc.live_eq && j.pnc.const_zero && v5 === :PASS && isempty(j.pnc.invalid) && zero_ok
end

# ================================================================ smoke
# The -t 1 child (r9): forward on one thread, the key map and the visit log to stdout; nothing is written.
function main_smoke_t1()
    Threads.nthreads() == 1 || error("smoke_t1 runs with -t 1 only (threads $(Threads.nthreads()))")
    MODE[] = :smoke
    ex = run_experiment([SMOKE_SEED], G_SMOKE; threaded = false, rev = false)
    m = world_map(ex, ex.seeds)
    for k in sort(collect(keys(m))); println("W\t$k\t$(m[k])"); end
    v = visit_log(ex, SMOKE_SEED)
    for x in v.lin; println("VL\t$(x[1])\t$(x[2])\t$(x[3])"); end
    for x in v.gen_calls; println("VG\t$(x[1])\t$(x[2])"); end
    for x in v.re; println("VR\t$(x[1])\t$(x[2])"); end
    for g in v.donors; println("VD\t$g"); end
    for k in v.mdonors; println("VM\t$k"); end
    for x in v.arm_calls; println("VA\t$(x[1])\t$(x[2])"); end
    for x in v.cond_calls; println("VC\t$(x[1])\t$(x[2])"); end
    println("THREADS\t$(Threads.nthreads())")
    return 0
end
function run_t1_child()
    cmd = `$(Base.julia_cmd()) --project=$(Base.active_project()) -t 1 $RUN_FILE --mode smoke_t1`
    txt = read(cmd, String)
    m = Dict{String,String}(); lin = Tuple{String,Int,Int}[]; gc = Tuple{String,Int}[]; re = Tuple{String,Int}[]; dn = Int[]; md = Int[]
    th = -1; ac = Tuple{Int,String}[]; cc = Tuple{Int,String}[]
    for ln in split(txt, '\n')
        f = split(ln, '\t')
        if f[1] == "W"; m[f[2]] = f[3]
        elseif f[1] == "VL"; push!(lin, (String(f[2]), parse(Int, f[3]), parse(Int, f[4])))
        elseif f[1] == "VG"; push!(gc, (String(f[2]), parse(Int, f[3])))
        elseif f[1] == "VR"; push!(re, (String(f[2]), parse(Int, f[3])))
        elseif f[1] == "VD"; push!(dn, parse(Int, f[2]))
        elseif f[1] == "VM"; push!(md, parse(Int, f[2]))
        elseif f[1] == "VA"; push!(ac, (parse(Int, f[2]), String(f[3])))
        elseif f[1] == "VC"; push!(cc, (parse(Int, f[2]), String(f[3])))
        elseif f[1] == "THREADS"; th = parse(Int, f[2])
        end
    end
    return m, VisitLog(lin, gc, re, dn, md, ac, cc), th
end
# Every audited donor == the frozen in-place builder (vision donors g = 0..G, self-move donors of every slot); the g = G vision
# donor and the first self-move donor also == the frozen deepcopy reference builder.
function donors_vs_frozen(ex::Experiment, G::Int)
    s = ex.seeds[1]
    vd = all(k -> same_as_frozen(ex.donors[k], build_vision_donor_p22_3b(k[1], k[2]; buf = C3.P22Buf())), collect(keys(ex.donors)))
    vd_ref = same_as_frozen(ex.donors[(s, G)], build_vision_donor_p22_3b(s, G))
    W_of = Dict((ss, e.slot) => e.sp.W for ss in ex.seeds for e in ex.snaps[(ss, LIVE_ARM)])
    md = all(k -> same_as_frozen(ex.mdonors[k], build_self_move_donor_p22_3b(k[1], G, W_of[k]; buf = C3.P22Buf())), collect(keys(ex.mdonors)))
    k1 = isempty(ex.mdonors) ? nothing : first(sort(collect(keys(ex.mdonors))))
    md_ref = k1 === nothing || same_as_frozen(ex.mdonors[k1], build_self_move_donor_p22_3b(k1[1], G, W_of[k1]))
    return (vd = vd, vd_ref = vd_ref, md = md, md_ref = md_ref, pass = vd && vd_ref && md && md_ref,
            restarts = sum((d.restarts for d in values(ex.donors)); init = 0) + sum((d.restarts for d in values(ex.mdonors)); init = 0))
end

# gs0f / runf are replaced only by NC-S12 (a failing GS-0 must stop before any world is generated).
function main_smoke(; gs0f = gs0, runf = run_experiment)
    MODE[] = :smoke
    mkpath(OUT)
    lines = String[]; say(x) = (push!(lines, x); println(x); flush(stdout))
    say("== S95-3b smoke (synthetic seed $SMOKE_SEED, G = $G_SMOKE, N_POP = $N_POP, re-evaluation g = $G_SMOKE from bank_$(G_SMOKE - 1), N_REEVAL = $N_REEVAL, 9 + 1 conditions), threads = $(Threads.nthreads()), julia $VERSION")
    say("phenomenal_claim = not_certified")
    gs = Pair{String,Bool}[]
    try
        gs0f(:smoke; say = say); push!(gs, "GS-0" => true)
    catch e
        say("GS-0 FAIL (smoke stopped; no world generated, nothing written): " * sprint(showerror, e))
        rethrow()                                       # (r13) stop at once
    end
    seeds = [SMOKE_SEED]; G = G_SMOKE
    t0 = time()
    ex = nothing; gs1 = false; gs2 = false
    try
        say("main run (threaded):")
        ex = runf(seeds, G; threaded = true, keep0 = true, say = say)
        say(@sprintf("main run (threaded, %d threads) %.1f s", Threads.nthreads(), time() - t0))
        it = integrity(ex)
        cls_ok = settle_class(6, 6 * P_EDGE, 6) === :normal && settle_class(6, 0.0, 6) === :illegal_zero &&
                 settle_class(4, 4 * P_EDGE, 6) === :illegal_bill && settle_class(6, 3 * P_EDGE, 6) === :illegal_bill
        gs1 = integrity_ok(it) && cls_ok && it.n_settle > 0 && it.n_moves > 0 && it.n_worlds > 4 * N_POP
        say("GS-1 " * fmt_integrity(it) * " (classifier $cls_ok) -> " * (gs1 ? "PASS" : "FAIL"))
    catch e
        say("GS-1 FAIL (exception): " * sprint(showerror, e))
    end
    push!(gs, "GS-1" => gs1)
    g3 = false; g4 = false; g5 = false
    if ex !== nothing
        try
            fin = all(L -> isfinite(L.audit.maxerr), values(ex.lins)) && all(r -> isfinite(r.audit.maxerr), values(ex.reevals)) &&
                  length(ex.reevals) == length(CONDS) && length(ex.lins) == 4 && all(L -> length(L.sums) == G, values(ex.lins))
            dv = donors_vs_frozen(ex, G)
            t1 = time()
            m1, f1, th1 = run_t1_child()
            say(@sprintf("  -t 1 child process (threads %d): %d keys (%.1f s)", th1, length(m1), time() - t1))
            t2 = time()
            say("single-thread reversed run:")
            ex2 = runf(seeds, G; threaded = false, rev = true, say = say)
            say(@sprintf("  reversed run %.1f s", time() - t2))
            m0 = world_map(ex, seeds); m2 = world_map(ex2, seeds)
            c01 = compare_worlds(m0, m1); c02 = compare_worlds(m0, m2)
            dl = all(k -> ex.lins[k].digest == ex2.lins[k].digest, collect(keys(ex.lins)))
            dr = all(k -> ex.reevals[k].digest == ex2.reevals[k].digest, collect(keys(ex.reevals)))
            v0 = visit_log(ex, SMOKE_SEED); v2 = visit_log(ex2, SMOKE_SEED)
            same_disp = same_log(v0, f1)
            chk = check_reversal(f1, v2, G)
            nz = nomut_zero(ex)
            bound = c01.slots1 <= max_slots(1, G)
            gs2 = fin && dv.pass && th1 == 1 && Threads.nthreads() == 12 && c01.pass && c02.pass && dl && dr && same_disp && chk.pass && nz && bound
            say(@sprintf("GS-2 4 arms x G=%d and 9 + 1 re-evaluations at g=%d valid/finite %s; audited donors == frozen in-place builders (vision %d: %s, self-move %d: %s), == frozen deepcopy builders (vision g %d: %s, first self-move: %s), donor restarts %d; -t %d (threaded) vs -t 1 (child) keys %d vs %d (key set equal %s, count equal %s, differing %d; execution slots %d vs %d (<= %d: %s), donor worlds incl. restarts %d vs %d); threaded vs single-thread reversed keys %d vs %d (key set %s, count %s, differing %d; execution slots %d vs %d, donor worlds %d vs %d), lineage digests %s, re-evaluation digests %s; visit logs: threaded dispatch == -t 1 execution %s, forward canonical %s, reversed log == exact 4-axis reversal %s (lineage %d / generation calls %d / condition %d / vision donor %d / self-move donor %d visits, arm calls %d / condition calls %d reversed), differs from forward %s; shared env / donors / shifts / move overrides / weights / costs of the 10 conditions and snapshot use verified; NOMUT mutation counts all 0 %s -> %s",
                         G, G, fin, length(ex.donors), dv.vd, length(ex.mdonors), dv.md, G, dv.vd_ref, dv.md_ref, dv.restarts, Threads.nthreads(),
                         c01.n1, c01.n2, c01.keys, c01.count, c01.ndiff, c01.slots1, c01.slots2, max_slots(1, G), bound, c01.dw1, c01.dw2,
                         c02.n1, c02.n2, c02.keys, c02.count, c02.ndiff, c02.slots1, c02.slots2, c02.dw1, c02.dw2, dl, dr, same_disp, chk.canon,
                         chk.exact, chk.nlin, chk.ngen, chk.nre, chk.nd, chk.nm, chk.narm, chk.ncond, chk.differs, nz, gs2 ? "PASS" : "FAIL"))
        catch e
            say("GS-2 FAIL: " * sprint(showerror, e))
        end
        try; g3 = gs3(ex, say); catch e; say("GS-3 FAIL: " * sprint(showerror, e)); end
        try
            g4 = gs4(ex, say)
            say("GS-4 -> " * (g4 ? "PASS" : "FAIL"))
        catch e
            say("GS-4 FAIL: " * sprint(showerror, e))
        end
        try
            say("GS-5 YOKED-2D donor audit:")
            g5 = yoked_audit(ex; say = say)
            say("GS-5 -> " * (g5 ? "PASS" : "FAIL"))
        catch e
            say("GS-5 FAIL: " * sprint(showerror, e))
        end
    end
    push!(gs, "GS-2" => gs2); push!(gs, "GS-3" => g3); push!(gs, "GS-4" => g4); push!(gs, "GS-5" => g5)
    sort!(gs; by = first)
    if ex !== nothing
        say("== smoke diagnostics (seed $SMOKE_SEED is synthetic, 1 lineage; no gate is judged on it)")
        try
            ps = ex.reevals[(SMOKE_SEED, "REEVAL_LIVE")].probe
            say("old E2c probe (smoke, descriptive): " * fmt_probe(ps) * " -> lineage " * (lineage_probe_pass(ps) ? "pass" : "fail"))
            for c in ("REEVAL_LIVE", "EVOLVED_OFF_IN_LIVE", "REEVAL_ZERO_C6")
                say("E2c' $c (smoke, descriptive): " * fmt_axes(ex.reevals[(SMOKE_SEED, c)].probe))
            end
            report(ex, say)
        catch e
            say("diagnostics exception: " * sprint(showerror, e))
        end
    end
    allp = all(last, gs) && length(gs) == 6
    say("smoke = " * join(["$(k) $(v ? "PASS" : "FAIL")" for (k, v) in gs], ", "))
    say("verdict = " * (allp ? "SMOKE_PASS" : "SMOKE_FAIL"))
    write(SMOKE_OUT, join(lines, "\n") * "\n")
    if allp
        write(SMOKE_FP, fingerprint_text(current_fingerprint(sha_file(SMOKE_OUT))))
    else
        isfile(SMOKE_FP) && error("smoke failed: a stale out/smoke.fingerprint exists (not written over)")
    end
    return allp
end

# ================================================================ the production run
# The one-time start record of the run, created atomically (O_CREAT | O_EXCL) after GS-0 and before any evaluation seed is
# touched. It is never removed: an existing lock or out/s95_3b.out refuses every later start.
const RUN_LOCK = joinpath(OUT, "s95_3b.run.lock")
const RUN_OUT = joinpath(OUT, "s95_3b.out")
struct RunLockError <: Exception
    msg::String
end
Base.showerror(io::IO, e::RunLockError) = print(io, "RUN-LOCK: ", e.msg)
function acquire_run_lock(lockp::AbstractString, outp::AbstractString, info::AbstractString)
    (lockp == RUN_LOCK && MODE[] !== :run) && throw(RunLockError("the production lock is taken in --mode run only (mode $(MODE[]))"))
    ispath(outp) && throw(RunLockError("$outp exists; the evaluation seeds are consumed once"))
    ispath(lockp) && throw(RunLockError("$lockp exists; a run has already started"))
    f = try
        Base.Filesystem.open(lockp, Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644)
    catch e
        throw(RunLockError("cannot create $lockp exclusively (" * sprint(showerror, e) * ")"))
    end
    try
        write(f, info)
    finally
        close(f)
    end
    return lockp
end
run_lock_info(shas) = "started_unix=$(time())\nstarted=$(Libc.strftime("%Y-%m-%dT%H:%M:%S%z", time()))\npid=$(getpid())\n" *
    "run=$(shas.run)\nnc=$(shas.nc)\ncore=$(shas.core)\nfreeze_s95_3b=$(sha_file(FREEZE_S953B))\nfreeze_s95_3a=$(sha_file(FREEZE_S953A))\n"

# GS-0 and the lock run outside the try; a GS-0 failure or a refused lock leaves neither the lock nor the output, and the output
# is written only after acquire_run_lock succeeded. lockp / outp / gs0f are replaced only by NC-S12 (temporary directories).
function main_run(; lockp::AbstractString = RUN_LOCK, outp::AbstractString = RUN_OUT, gs0f = gs0)
    lines = String[]; say(x) = (push!(lines, x); println(x); flush(stdout))
    isfile(outp) && error("RUN: $outp exists; the evaluation seeds are consumed once")
    ispath(lockp) && error("RUN: $lockp exists; a run has already started (stopped; report to the user)")
    say("== S95-3b run (evaluation seeds $(EVAL_SEEDS[1])..$(EVAL_SEEDS[end]), G = $G_RUN, N_POP = $N_POP, re-evaluation g = $G_RUN from bank_$(G_RUN - 1), N_REEVAL = $N_REEVAL, 9 + 1 conditions), threads = $(Threads.nthreads()), julia $VERSION")
    say("phenomenal_claim = not_certified")
    invalid = String[]
    verdict = "INVALID [EXECUTION]"
    shas = gs0f(:run; say = say)                        # a failure here: no lock, no output, the error propagates
    acquire_run_lock(lockp, outp, run_lock_info(shas))  # refused: no output, the error propagates
    say("start record $(basename(lockp)) created (exclusive; never removed)")
    try
        t0 = time()
        say("main run (threaded):")
        ex = run_experiment(EVAL_SEEDS, G_RUN; threaded = true, say = say)
        say(@sprintf("main run (threaded) %.1f s", time() - t0))
        it = integrity(ex)
        it.maxerr < MAX_CONS_ERR || push!(invalid, "CONSERVATION")
        (it.ledger_ok && it.gen0_maxdev < GEN0_TOL) || push!(invalid, "LEDGER")
        (it.classes[:illegal_zero] == 0 && it.classes[:illegal_bill] == 0 && it.bill_viol == 0 && it.n_settle == it.classes[:normal] &&
         it.move_illegal == 0) || push!(invalid, "ILLEGAL_BILLING")
        (it.kc_viol == 0 && it.input_viol == 0) || push!(invalid, "AUDIT")
        nomut_zero(ex) || push!(invalid, "NOMUT_MUTATED")
        say("E0 " * fmt_integrity(it))
        m_all = world_map(ex, EVAL_SEEDS)
        say(@sprintf("execution slots %d (<= %d), donor worlds incl. restarts %d (counted apart from the slots)", n_slots(m_all),
                     MAX_SLOTS_RUN, n_donor_worlds(m_all)))
        n_slots(m_all) <= MAX_SLOTS_RUN || push!(invalid, "SLOT_BOUND")
        m_all = nothing
        # representative determinism: 957001, one thread, the 4 axes reversed (r10)
        t1 = time()
        say("determinism re-run (seed $(DET_SEEDS[1]), single thread, reversed):")
        exr = run_experiment(DET_SEEDS, G_RUN; threaded = false, rev = true, say = say)
        cw = compare_worlds(world_map(ex, DET_SEEDS), world_map(exr, DET_SEEDS))
        dl = all(k -> ex.lins[k].digest == exr.lins[k].digest, collect(keys(exr.lins)))
        dr = all(k -> ex.reevals[k].digest == exr.reevals[k].digest, collect(keys(exr.reevals)))
        chk = check_reversal(visit_log(ex, DET_SEEDS[1]), visit_log(exr, DET_SEEDS[1]), G_RUN)
        say(@sprintf("determinism (seed %d only, single thread, reversed; %.1f s): compared keys %d vs %d (key set equal %s, count equal %s, differing %d; execution slots %d vs %d (<= %d), donor worlds incl. restarts %d vs %d), lineage digests %s, re-evaluation digests %s; visit logs: forward (threaded dispatch) canonical %s, reversed == exact 4-axis reversal %s (lineage %d / generation calls %d / condition %d / vision donor %d / self-move donor %d visits), differs %s",
                     DET_SEEDS[1], time() - t1, cw.n1, cw.n2, cw.keys, cw.count, cw.ndiff, cw.slots1, cw.slots2, MAX_SLOTS_DET, cw.dw1, cw.dw2,
                     dl, dr, chk.canon, chk.exact, chk.nlin, chk.ngen, chk.nre, chk.nd, chk.nm, chk.differs))
        (cw.pass && dl && dr && chk.pass && length(exr.lins) == 4 && length(exr.reevals) == length(CONDS) && cw.slots2 <= MAX_SLOTS_DET) ||
            push!(invalid, "DETERMINISM")
        exr = nothing
        j = judge_experiment(ex, invalid)
        g0l = gen0_probe_sum(ex, LIVE_ARM); g0c = gen0_probe_sum(ex, NOMUT_ARM); pv0 = probe_vec(ex)
        say("E0 runtime probe NCs: " * fmt_pnc(j) * @sprintf(" (REEVAL_LIVE :extinct %d/16%s, N_steps_live %d, differences %d; Gen 0 P22_LIVE_MUT n_gen0_steps %d differences %d; Gen 0 P22_LIVE_NOMUT n_const_steps %d T_asym_x %d T_asym_y %d flip_x %d flip_y %d dir_x != 0 %d dir_y != 0 %d |T_act_x| %d |T_act_y| %d)",
                 count(ps -> ps.n_ind == 0, pv0), count(ps -> ps.n_ind == 0, pv0) == 16 ? " all_16_extinct" : "", sum(ps.n_all for ps in pv0),
                 sum(ps.n_mismatch_all for ps in pv0), g0l.ax.n_all, g0l.ax.n_mismatch, g0c.ax.n_all, g0c.ax.x.asym, g0c.ax.y.asym,
                 g0c.ax.x.nflip_asym, g0c.ax.y.nflip_asym, g0c.ax.x.ndnz_act, g0c.ax.y.ndnz_act, g0c.ax.x.act, g0c.ax.y.act))
        gen0_empty = count(s -> ex.lins[(s, LIVE_ARM)].sums[1].bank == 0, EVAL_SEEDS)
        say("E1 P22_LIVE_MUT Gen 0 empty banks: $gen0_empty/16 (collapse at >= 4)")
        for c in CONDS; say(@sprintf("S_cond %-19s %s%s", c, score_vec(ex, c), c in AUX_REEVALS ? "  [auxiliary, outside the gates]" : "")); end
        t = j.tests; pg = j.pg; pv = probe_vec(ex)
        say("E2a REEVAL_LIVE > REEVAL_OFF        " * fmt(t["E2a"]))
        say("E2b REEVAL_LIVE > REEVAL_YOKED_2D   " * fmt(t["E2b"]))
        pz = probe_vec(ex, "REEVAL_ZERO_C6"); pn = probe_vec(ex, "EVOLVED_OFF_IN_LIVE")
        say("E2c_prime (2-axis spatial swap X: E<->W, Y: S<->N; REEVAL_LIVE): :extinct $(pg.n_extinct)/16 (lineage FAIL, not INVALID), :env_probe_shortfall $(pg.n_short)/16 (INVALID at >= 5), valid_env $(pg.n_valid)/16, n_pass_live $(pg.n_pass)/16 (>= 12); null EVOLVED_OFF_IN_LIVE n_pass_null $(pg.n_pass_null)/16 (INVALID at >= 5), n_null_evaluable $(pg.n_null_evaluable)/16, :extinct $(pg.n_null_extinct)/16 -> " *
            (isempty(pg.invalid) ? (pg.pass ? "PASS" : "FAIL") : "INVALID [" * join(pg.invalid, ", ") * "]"))
        for (k, s) in enumerate(EVAL_SEEDS)
            say(@sprintf("    %d LIVE [%s] %s  -> %s  | ZERO_C6 A_x %d A_y %d", s, pg.cls[k], fmt_axes(pv[k]), pg.pass_live[k] ? "pass" : "fail",
                         pz[k].ax.x.A, pz[k].ax.y.A))
        end
        for (k, s) in enumerate(EVAL_SEEDS)
            say(@sprintf("    %d NULL EVOLVED_OFF_IN_LIVE %s  -> %s", s, fmt_axes(pn[k]), pg.pass_null[k] ? "pass" : "fail"))
        end
        say("old S95-3a E2c (T_unique 1-bit flip; descriptive, outside the gates): passing $(old_e2c_pass_count(pv))/16")
        for (k, s) in enumerate(EVAL_SEEDS)
            ps = pv[k]
            say(@sprintf("    %d %s  -> %s%s", s, fmt_probe(ps), lineage_probe_pass(ps) ? "pass" : "fail",
                         probe_class(ps) === :nonextinct_shortfall ? "  [shortfall: $(probe_cause(ps))]" : ""))
        end
        say("E2d REEVAL_LIVE > REEVAL_YOKED_MOVE " * fmt(t["E2d"]))
        say("E3a REEVAL_LIVE > EVOLVED_OFF       " * fmt(t["E3a"]))
        say("E3b REEVAL_LIVE > EVOLVED_YOKED     " * fmt(t["E3b"]))
        say("E4a REEVAL_LIVE > REEVAL_NOCTL_C4   " * fmt(t["E4a"]))
        say("E4b REEVAL_LIVE > EVOLVED_NOMUT     " * fmt(t["E4b"]))
        say("E4c REEVAL_LIVE > REEVAL_ZERO_C6    " * fmt(t["E4c"]))
        jc, ja = joint_counts(t["E2a"].d, t["E2b"].d, pg.pass_live, t["E2d"].d,
                              [t[k].d for k in ("E3a", "E3b", "E4a", "E4b", "E4c")])
        say("n_joint_causal (same lineage d_E2a > 0, d_E2b > 0, E2c' lineage pass, d_E2d > 0) = $jc/16; n_joint_all (and d > 0 on E3a, E3b, E4a, E4b, E4c) = $ja/16")
        say("re-evaluated individuals per condition: " * join(["$c $(n_ind_of(ex, c))" for c in CONDS], ", "))
        verdict = j.verdict * (isempty(j.detail) ? "" : " ($(j.detail))")
        say("outcome_category = $(j.outcome)")
        gq, pq, nk = grand_diag(ex)
        tp = predictions_toml(); pr = tp["predictions"]; sp = tp["secondary_predictions"]
        say("== predictions (frozen) vs observed")
        for k in LABELS
            say(@sprintf("  %-9s predicted %s observed %s -> %s", k, pr[k], j.obs[k], pr[k] == j.obs[k] ? "HIT" : "MISS"))
        end
        say("  secondary n_joint_causal_min predicted >= $(sp["n_joint_causal_min"]) observed $jc -> $(jc >= sp["n_joint_causal_min"] ? "HIT" : "MISS")")
        if gq === nothing
            say("  secondary mean_diag_w_g63_gt_zero predicted $(sp["mean_diag_w_g63_gt_zero"]) observed NA [all_lineages_extinct] -> MISS")
        else
            say("  secondary mean_diag_w_g63_gt_zero predicted $(sp["mean_diag_w_g63_gt_zero"]) observed grand_mean_diag_w_g63 = $(qstr(gq)) over K_alive = $nk (> 0: $(gq > 0); pool $(qstr(pq))) -> $((gq > 0) == sp["mean_diag_w_g63_gt_zero"] ? "HIT" : "MISS")")
        end
        jc < 12 && say("  n_joint_causal < 12/16: conclusions are restricted to population-level individual gate passes")
        say("determinism was measured on the representative seed $(DET_SEEDS[1]) only")
        say("GS-5 / YOKED-2D audit:"); yoked_audit(ex; say = say)
        report(ex, say)
    catch e
        say("EXCEPTION: " * sprint(showerror, e))
        verdict = "INVALID [EXECUTION: " * first(sprint(showerror, e), 200) * "]"
    end
    say("verdict = $verdict")
    isfile(lockp) || error("RUN: $lockp missing at the output write")
    write(outp, join(lines, "\n") * "\n")
    return verdict
end

function main(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && error("usage: --mode smoke | --mode run")
    m = args[i+1]
    m == "smoke" && return main_smoke() ? 0 : 1
    m == "smoke_t1" && return main_smoke_t1()
    m == "run" && (MODE[] = :run; return startswith(main_run(), "INVALID") ? 1 : 0)
    error("mode $m")
end

end # module

if abspath(PROGRAM_FILE) == @__FILE__
    exit(S953bRun.main(ARGS))
end
