# S95-2 (Phase 2b, CONT_LIN30) main run: W_0 = 0 lineages of the 30-parameter linear-threshold controller (4 arms, p_mut = 0.50,
# fixed n_cost = 6, N_POP = 24, G = 64), the SporeRegistry, the independent re-evaluation snapshots (8 conditions at g_reeval = G),
# the 1-bit vision-flip probe (E2c, exact Rational{BigInt}, :extinct kept apart from the probe shortfall), the paired tests and the
# 8-gate verdict. Spec: discussion/specs/S95-2-draft-spatial-cont.md (r1); predictions: predictions.toml (r1); both frozen in
# experiments/freeze-s95-2.txt. The frozen s95_2_core.jl (and through it the frozen s95_0_core.jl) is included unchanged; every
# settlement is the frozen SC.try_spore! (select_spore!, port_exact over creq_set(n_cost), 2400-bit verify_settlement).
#
#   julia --project=. -t 12 experiments/s95_2_spatial_cont/s95_2_run.jl --mode smoke   (synthetic seed 959997, G = 4)
#   julia --project=. -t 12 experiments/s95_2_spatial_cont/s95_2_run.jl --mode run     (eval seeds 952001..952016, G = 64; after I-R)
#   (--mode smoke_t1 is the -t 1 child process of the smoke GS-2; it prints digests only and writes nothing)
#
# Interpretation points fixed here (the spec leaves them open; reviewed at I-R):
#   (r1) slots are 1..N_POP; emit_seq is per individual (seed, arm, g, slot), starts at 0 and is advanced only when SC.try_spore!
#        returns a settled record; the child weights are drawn after that, by mutate_lin30(W_parent, seed, g, slot, emit_seq)
#        (is_mut arms only). A port-boundary deferral leaves emit_seq unchanged and is counted in port_deferred_count.
#   (r2) billed == n_cost always (the cost does not depend on the weights); an independent billing audit (billed, charged, port
#        outflow) and the KC audit (min(KC_LIFE n_cost, body B) per living step) count violations; the declared cost of an
#        individual must be cost_of(its arm / condition): 6, and 4 for REEVAL_NOCTL_C4 only.
#   (r3) Gen 0 ledger: the recorded capital is the exact total of the core reference Gen 0 world (ref_fresh); every Gen 0 capital
#        (recorded and actual) is also checked against bf(RESERVOIR) directly, |total - RESERVOIR| < 4 eps(RESERVOIR). A germinated
#        world's capital is RESERVOIR + exsum(cell_B). The ledger is verified per generation batch and per re-evaluation.
#   (r4) memory: a lineage keeps per-generation summaries, its per-world digests, bank_{G-1} and the weights of generation G-1; the
#        registry retires bank_{g-1} once generation g has germinated (consumed ids stay as tombstones).
#   (r5) re-evaluation spores (g_reeval) are settled and verified but neither registered nor kept (only counted: the score).
#   (r6) the E2c classes of a lineage: :extinct (expected_len == 0), :valid (N_k >= 200), else :nonextinct_shortfall with the
#        cause :survival_steps (living heads of all its individuals < 200) or :vision_nonunique.
#   (r7) checkpoint generations: CHECKPOINT_GENS within 0..G-1 plus G-1 (smoke G = 4: g = 0 and 3).
#   (r8) GS-2 "-t 1 vs -t 12": a child process `julia -t 1 ... --mode smoke_t1` runs the smoke forward on one thread and prints its
#        world digests and its visit log; the parent (-t 12) compares them with its threaded run and its own one-thread reversed run.
#   (r9) visit logs: the forward log is the dispatch order (spawn order when threaded, execution order on one thread); the reversed
#        run is one thread, so its log is the execution order. The reversed log must be exactly the 4-axis reversal of the forward
#        log (arms, slots within each generation, conditions and their slots, donor generations; generation order kept). The arm
#        calls (seed, arm) and the condition calls (seed, cond) are logged at the call sites as well, so an empty condition or an
#        extinct generation (no slot entry) still carries its call order; both must be exactly reversed. GS-2 needs -t 12 exactly.
#   (r11) the external capital ledger also holds every donor world (seed, g): its start and each restart germinate the core Gen 0
#        body, so 1 + restarts Gen 0 entries per donor, checked by both layers (check_gen0_capital and verify_ledger).
#   (r13) the donor ledger is read off the running world: run_donor_audited! records exact_total(buf.w) right after each
#        reset_world! of the actual donor run (start and restarts); GS-2 checks it bit-identical to the frozen make_donor.
#   (r12) smoke: a GS-0 failure stops at once (spec §2.3); no world is generated and nothing is written.
#   (r10) the overall verdict follows spec L117 exactly: given E2a..E2c, any E4a / E4b / E4c miss -> NOCTL_NOT_BEATEN first (whatever
#         E3a, E3b), then any E3a / E3b miss -> EVOL_GAP_UNPROVEN; E2a..E2c missing -> HOLD_NO_SPATIAL_GAIN.

module S952Run

using SHA
using Printf
using TOML

include(joinpath(@__DIR__, "s95_2_core.jl"))     # unchanged (sha256 checked in GS-0 and by verify_contracts!)
using .S952Core
using .S952Core: Lin30, W_ZERO, W_REF_TRACK, lin_idx, validate_lin30, validate_lin30_any, eval_lin30, mutate_lin30,
                 N_COST_CONT, N_COST_NOCTL, W_MAX
const SC = S952Core.SC
using .S952Core.S950Core: World, Env, YokedInput, SimBuf, SporeRec, Metrics, CIRCUIT_NOCTL, REF_TRACK, derive_u32, make_env,
                          make_donor, yoked_shift, total, world_digest

const LAB = SC.LAB
const HERE = @__DIR__
const OUT = joinpath(HERE, "out")
const CORE_FILE = joinpath(HERE, "s95_2_core.jl")
const RUN_FILE = joinpath(HERE, "s95_2_run.jl")
const NC_FILE = joinpath(HERE, "neg_controls.jl")
const NC_OUT = joinpath(OUT, "neg_controls.out")
const SMOKE_OUT = joinpath(OUT, "smoke.out")
const SMOKE_FP = joinpath(OUT, "smoke.fingerprint")
const FREEZE_S952 = joinpath(LAB, "experiments", "freeze-s95-2.txt")
const FREEZE_S952_DEV = joinpath(LAB, "experiments", "freeze-s95-2-dev.txt")
const EXPECTED_P2B_SHA = "2260cd702f6093c1578e26bbee6adc79b0e1bbd005bdbe1c79eba00e0ef3696b"
const NS = SC.NS
const T_GEN = SC.T_GEN
const RESERVOIR = SC.RESERVOIR
const P_EDGE = SC.P_EDGE
const N_POP = 24
const N_REEVAL = 24
const G_RUN = 64
const G_SMOKE = 4
const P_MUT = 0.50                          # the top bit of S95-2:mut_gate (mutate_lin30)
const PROBE_MIN_STEPS = 200
const PROBE_MAX_SHORTFALL = 4               # n_nonextinct_shortfall >= 5 -> INVALID [INSUFFICIENT_PROBE_STEPS]
const PROBE_MIN_CONTRIB_IND = 12
const PROBE_MIN_FLIP_Q = 1 // 4             # exact rationals (the lineage decisions compare Rational{BigInt})
const PROBE_MIN_DELTA_Q = 1 // 5
const PROBE_MIN_PASS = 12
const MIN_WINS = 12
const N_EVAL = 16
const ALPHA = 0.05
const MAX_GEN0_COLLAPSE = 3
const MAX_CONS_ERR = 1e-9
const NC_COUNT = 18
const GS5_MAX_R = 0.50
const CHECKPOINT_GENS = [0, 8, 16, 32, 48, 63]

const ARMS = ["CONT_LIVE_MUT", "CONT_OFF_MUT", "CONT_YOKED_MUT", "CONT_LIVE_NOMUT"]
const MUT3 = ["CONT_LIVE_MUT", "CONT_OFF_MUT", "CONT_YOKED_MUT"]
# arm => (vision, is_mut); every arm starts at W_0 = 0 with n_cost = 6 and its own s_intero
const ARM_DEF = Dict("CONT_LIVE_MUT" => (:live, true), "CONT_OFF_MUT" => (:off, true),
                     "CONT_YOKED_MUT" => (:yoked, true), "CONT_LIVE_NOMUT" => (:live, false))
const REEVALS = ["REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_ZERO_C6", "REEVAL_NOCTL_C4", "EVOLVED_OFF", "EVOLVED_YOKED",
                 "EVOLVED_NOMUT"]
# condition => (source arm, vision, weight override (nothing = the spore's own), n_cost, probe)
const REEVAL_DEF = Dict(
    "REEVAL_LIVE" => ("CONT_LIVE_MUT", :live, nothing, N_COST_CONT, :flip),
    "REEVAL_OFF" => ("CONT_LIVE_MUT", :off, nothing, N_COST_CONT, :none),
    "REEVAL_YOKED_2D" => ("CONT_LIVE_MUT", :yoked, nothing, N_COST_CONT, :none),
    "REEVAL_ZERO_C6" => ("CONT_LIVE_MUT", :live, W_ZERO, N_COST_CONT, :none),
    "REEVAL_NOCTL_C4" => ("CONT_LIVE_MUT", :live, W_ZERO, N_COST_NOCTL, :none),   # W_ZERO == CIRCUIT_NOCTL in behaviour (NC-S1)
    "EVOLVED_OFF" => ("CONT_OFF_MUT", :off, nothing, N_COST_CONT, :none),
    "EVOLVED_YOKED" => ("CONT_YOKED_MUT", :yoked, nothing, N_COST_CONT, :none),
    "EVOLVED_NOMUT" => ("CONT_LIVE_NOMUT", :live, nothing, N_COST_CONT, :none))
# The fixed cost of an arm or a condition (§3.1): 6, and 4 for REEVAL_NOCTL_C4 only.
function cost_of(name::AbstractString)
    name == "REEVAL_NOCTL_C4" && return N_COST_NOCTL
    (name in ARMS || name in REEVALS) && return N_COST_CONT
    error("COST: unknown arm / condition $name")
end

# ================================================================ seeds (§2.4)
const EVAL_SEEDS = collect(952001:952016)
const DET_SEEDS = [952001]
const MARGIN_SEEDS = 952017:952024
const DEV_SEEDS = 959201:959204
const RESERVE_SEEDS = 959205:959208
const SMOKE_SEED = 959997
const SMOKE_RESERVE = [959996]
# every explicitly refused interval (spec §2.4), with its label
const REFUSED = [
    (1600:1617, "unused main-series seed"), (2860:2899, "unused main-series seed"),
    (920001:920024, "S92-0 seed"), (921001:921024, "S92-1 seed"), (921101:921148, "S92-1 seed"), (922001:922024, "S92-2 seed"),
    (923001:923024, "S92-3 seed"), (924001:924024, "S92-4 seed"), (925001:925024, "S92-5 seed"), (926001:926024, "S92-6 seed"),
    (929101:929608, "S92 seed"), (950001:950024, "S95-0 seed"), (959001:959008, "S95-0 seed"), (959999:959999, "S95-0 seed"),
    (951001:951024, "S95-1 seed"), (959101:959108, "S95-1 seed"), (959998:959998, "S95-1 seed"),
    (DEV_SEEDS, "S95-2 consumed dev seed"), (MARGIN_SEEDS, "S95-2 unused evaluation margin seed"),
    (RESERVE_SEEDS, "S95-2 reserve test seed"), (959996:959996, "S95-2 synthetic reserve seed")]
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
genv(seed, g) = make_env(seed_guard(MODE[], seed), g)

pick_tag(seed, g, slot) = derive_u32("S95-2:pick", seed, g, slot)
reeval_pick_tag(seed, arm_src, g, slot) = derive_u32("S95-2:reeval_pick", seed, arm_src, g, slot)

# ================================================================ spores and the registry (§3.2)
struct Spore
    seed::Int                 # owner seed
    arm::String               # owner arm
    gen::Int                  # id: (emitted_gen, parent_slot, emit_seq)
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
# Non-replacement pick of up to n spores from the bank (ascending id), tag(slot) mod the remaining length.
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
# The independent billing audit of one settled record (r2): billed == n_cost, charged == n_cost P_EDGE and the port outflow.
bill_ok(rec::SporeRec, n_cost::Integer, pre_outflow::Float64, w::World) =
    rec.billed == n_cost && rec.charged === Float64(n_cost) * P_EDGE && w.port.outflow === pre_outflow + rec.charged

# ================================================================ individuals
struct Ind
    seed::Int
    g::Int
    slot::Int
    arm::String               # the owner of the spores it emits (a condition name in a re-evaluation)
    is_mut::Bool
    W::Lin30
    n_cost::Int
    vision::Symbol            # :live, :off, :yoked
    yoked::Union{Nothing,YokedInput}
    init::Union{Nothing,Spore}    # nothing = the Gen 0 body
    probe::Symbol             # :none, :flip, :off_nc, :gen0_nc
end
mutable struct Probe
    n::Int                    # |T_unique| of the individual
    nflip::Int                # heads with y_flip != y_orig
    dsum::Int                 # sum of y_orig[d*] - y_flip[d*]
    nd::Vector{Int}           # heads per d* = E, W, S, N
    ni::Vector{Int}           # heads per s_intero = 0, 1
    nflipi::Vector{Int}
    dsumi::Vector{Int}
end
Probe() = Probe(0, 0, 0, zeros(Int, 4), zeros(Int, 2), zeros(Int, 2), zeros(Int, 2))
# The single-head counterfactual (§4.2): s_{d*}: 1 -> 0 with s_intero and the other 3 vision bits kept; the state is not advanced.
flip_input(inp::NTuple{5,Int}, d::Int) = ntuple(k -> k == d ? 0 : inp[k], 5)
function probe_step(W::Lin30, inp::NTuple{5,Int})
    inp[1] + inp[2] + inp[3] + inp[4] == 1 || return nothing      # T_unique: exactly one direction d* on
    d = findfirst(k -> inp[k] == 1, 1:4)
    y0 = eval_lin30(W, inp); y1 = eval_lin30(W, flip_input(inp, d))
    return (d, Int(y1 != y0), y0[d] - y1[d])
end
function probe_add!(pr::Probe, d::Int, intero::Int, f::Int, dl::Int)
    pr.n += 1; pr.nd[d] += 1; pr.nflip += f; pr.dsum += dl
    pr.ni[intero+1] += 1; pr.nflipi[intero+1] += f; pr.dsumi[intero+1] += dl
    return pr
end
struct IndResult
    slot::Int
    steps::Int
    spores::Vector{Spore}                 # empty when keep_spores = false
    n_spores::Int
    deferred::Int                         # port_deferred_count
    trials::Int                           # mutate_lin30 draws (settled spores of an is_mut individual)
    n_mut::Int                            # spores whose child was mutated
    rows::NTuple{5,Int}                   # mutated rows 1..5
    maxerr::Float64
    track::Int
    intero_on::Int
    vis_on::NTuple{4,Int}
    probe::Probe
    kc_viol::Int
    bill_viol::Int
    input_viol::Int
    classes::Dict{Symbol,Int}
    ledger::Tuple{BigFloat,BigFloat}      # (expected, actual) exact initial total
    cap::Union{Nothing,NTuple{3,Float64}} # cell_B of the germinated spore (nothing = Gen 0)
    dirs::NTuple{4,Int}                   # env dirs
    env_g::Int
    yoke_id::String                       # sha of the donor stream fed ("" when not yoked)
    yshift::Int                           # the cyclic shift fed (-1 when not yoked)
    digest::String
    vis_rec::Vector{NTuple{4,Int}}        # own vision at living heads (keep = true)
    inp_rec::Vector{NTuple{4,Int}}        # vision bits fed to the controller (keep = true)
    trace::Vector{String}                 # per-step world digests (trace = true)
    W::Lin30
    n_cost::Int
    init_mut::Bool                        # the germinated spore carried a mutated child (false for Gen 0)
end

function exact_total(w::World)
    z = SC.exsum(w.A); SC.add!(z, SC.exsum(w.B)); SC.add_d!(z, w.port.reservoir); SC.prec_ok(z); return z
end
bigcopy(x::BigFloat) = (z = SC.bf(0.0); SC.add!(z, x); z)     # copy(::BigFloat) would alias
const GEN0_EXACT = Dict{NTuple{4,Int},BigFloat}()
const GEN0_LOCK = ReentrantLock()
function gen0_ledger(env::Env)
    lock(GEN0_LOCK) do
        z = get!(GEN0_EXACT, env.dirs) do; exact_total(SC.ref_fresh(env.dirs[1])); end
        bigcopy(z)
    end
end
germ_expected(rec::SporeRec) = (z = SC.bf(RESERVOIR); SC.add!(z, SC.exsum(rec.cell_B)); z)
# layer 1: the Gen 0 capital against bf(RESERVOIR) directly (not against ref_fresh, which shares the port_take! roundings)
const GEN0_TOL = 4 * eps(RESERVOIR)
function gen0_dev(z::BigFloat)
    d = SC.bf(0.0); SC.add!(d, z); SC.sub_d!(d, RESERVOIR); SC.prec_ok(d); return d    # z - bf(RESERVOIR), exact
end
function check_gen0_capital(z::BigFloat, what::AbstractString)
    d = gen0_dev(z)
    (d < GEN0_TOL && d > -GEN0_TOL) || error("LEDGER: $what: Gen 0 capital differs from RESERVOIR by $(Float64(d)) (>= $GEN0_TOL)")
    return Float64(d)
end

germ_site(ax, ay, dx, dy) = SC.site(ax + dx, ay + dy)
# The germinated world (§3.2): make_world(reservoir = RESERVOIR, spontaneous = false) with the 3 cells of the spore.
function germinate!(buf::SimBuf, rec::SporeRec; anchor = (12, 12), tamper::Symbol = :none)
    w = buf.w
    fill!(w.A, 0.0); fill!(w.B, 0.0); fill!(w.C, 0x00)
    w.port.reservoir = RESERVOIR; w.port.inflow = 0.0; w.port.outflow = 0.0
    w.t = 0; w.born = 0; w.died = 0
    for k in 1:3
        dx, dy = rec.cell_rel[k]
        i = tamper === :shift ? germ_site(anchor[1] + 1, anchor[2], dx, dy) :
            tamper === :nowrap ? (anchor[2] + dy) * SC.WW + (anchor[1] + dx) + 1 : germ_site(anchor[1], anchor[2], dx, dy)
        w.B[i] = rec.cell_B[k]; w.C[i] = 1
    end
    return w
end
function verify_germination(w::World, rec::SporeRec; anchor = (12, 12))
    want = [germ_site(anchor[1], anchor[2], rec.cell_rel[k]...) for k in 1:3]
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
    return true
end

stream_id(vis::Vector{NTuple{4,Int}}) = bytes2hex(sha256(reinterpret(UInt8, Int64[x for v in vis for x in v])))
vis_off(v::NTuple{4,Int}) = (0, 0, 0, 0)
want_vision(ind::Ind, vis::NTuple{4,Int}, s::Int) =
    ind.vision === :live ? vis : ind.vision === :off ? (0, 0, 0, 0) : ind.yoked.vis[mod(s + ind.yoked.shift, T_GEN)+1]

# The in-place life of one individual in its own 24x24 world: the arithmetic of S952Core.run_cont_episode! in the same order
# (eval_lin30, step!, kc_upkeep!(w, n_cost), the frozen SC.try_spore!), with the Gen 0 body or a germinated spore, the child
# weights drawn after a settled spore, the probe and the input / KC / billing audits. Tampers are used by neg_controls.jl only.
function live!(buf::SimBuf, env::Env, ind::Ind; trace::Bool = false, keep::Bool = true, keep_spores::Bool = true, obs = nothing,
               tamper::Symbol = :none, on_settle = nothing)
    validate_lin30_any(ind.W)
    ind.n_cost == cost_of(ind.arm) || error("COST: $(ind.arm) declares n_cost $(ind.n_cost), the fixed cost is $(cost_of(ind.arm))")
    (ind.vision in (:live, :off, :yoked) && ((ind.vision === :yoked) == (ind.yoked !== nothing))) || error("LIVE: vision / yoked input")
    (env.seed == ind.seed && env.g == ind.g) || error("LIVE: env ($(env.seed), $(env.g)) != individual ($(ind.seed), $(ind.g))")
    if ind.init === nothing
        w = SC.reset_world!(buf, env.dirs[1])
        led = (gen0_ledger(env), exact_total(w))
        check_gen0_capital(led[2], "Gen 0 world ($(ind.seed), $(ind.arm), $(ind.g), $(ind.slot))")
    else
        w = germinate!(buf, ind.init.rec; tamper = tamper in (:shift, :nowrap) ? tamper : :none)
        verify_germination(w, ind.init.rec)
        led = (germ_expected(ind.init.rec), exact_total(w))
    end
    led[1] == led[2] || error("LEDGER: initial total of ($(ind.seed), $(ind.arm), $(ind.g), $(ind.slot)) != its capital")
    W = ind.W; n_cost = ind.n_cost; ctl = buf.ctl
    # the costs actually applied (equal to n_cost unless a tamper of NC-S9 replaces them)
    kc_cost = tamper === :kc_exempt ? 0 : tamper === :cost4 ? 4 : tamper === :weight_cost ? min(n_cost, count(!=(0), W)) : n_cost
    sp_cost = tamper === :cost4 ? 4 : tamper === :weight_cost ? min(n_cost, count(!=(0), W)) : n_cost
    total0 = total(w); exported = 0.0; maxerr = 0.0; deferred = 0
    m = Metrics(); spores = Spore[]; nsp = 0; seq = 0; trials = 0; nmut = 0; rows = zeros(Int, 5)
    vis_rec = NTuple{4,Int}[]; inp_rec = NTuple{4,Int}[]
    pr = Probe(); kc_viol = 0; bill_viol = 0; input_viol = 0
    classes = Dict(:normal => 0, :illegal_zero => 0, :illegal_bill => 0)
    ctx = SHA.SHA256_CTX(); tr = String[]
    yid = ind.yoked === nothing ? "" : stream_id(ind.yoked.vis); ysh = ind.yoked === nothing ? -1 : ind.yoked.shift
    steps = 0
    for s in 0:T_GEN-1
        nb = 0
        for i in 1:NS; w.C[i] != 0 && (nb += 1); end
        nb == 0 && break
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
        if ind.probe === :flip || ind.probe === :gen0_nc
            q = probe_step(W, inp)
            q === nothing || probe_add!(pr, q[1], inp[5], q[2], q[3])
        elseif ind.probe === :off_nc
            if vis[1] + vis[2] + vis[3] + vis[4] == 1                     # T_unique from the own vision before the block
                d = findfirst(k -> vis[k] == 1, 1:4)
                fv = ntuple(k -> k == d ? 0 : vis[k], 4)
                blk = tamper === :block_leak ? identity : vis_off
                b0 = blk(vis); b1 = blk(fv)
                y0 = eval_lin30(W, (b0..., own_i)); y1 = eval_lin30(W, (b1..., own_i))
                probe_add!(pr, d, own_i, Int(y1 != y0), y0[d] - y1[d])
            end
        end
        nbody = 0
        for i in 1:NS
            w.C[i] == 0 && continue
            nbody += 1; x, y = SC.xy(i)
            md, bv = SC.ctl_of(SC.cell_sector(SC.torus_delta(Float64(x), cx), SC.torus_delta(Float64(y), cy)), c)
            buf.md[i] = md; buf.bv[i] = bv
        end
        out = (c[1], c[2], c[3], c[4], c[5], 1, nbody)
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        ps = env.sites[s+1]
        for k in 1:9; buf.sources[k] = (ps[k], SC.PATCH_AMT); end
        SC.step!(w, buf.sources, ctl)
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
                    child, mutated, o = mutate_lin30(W, ind.seed, ind.g, ind.slot, seq; force = false, tag_prefix = "S95-2")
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
        err = abs(total(w) + exported - total0); maxerr = max(maxerr, err)
        err < MAX_CONS_ERR || error("CONSERVATION: |total + exported - total0| = $err at step $s ($(ind.arm) g $(ind.g) slot $(ind.slot))")
        SC.metrics_post!(m, w)
        SHA.update!(ctx, reinterpret(UInt8, [Int64(s), Int64.(inp)..., Int64.(out)..., Int64(w.t), Int64(w.born), Int64(w.died)]))
        SHA.update!(ctx, reinterpret(UInt8, [w.port.reservoir, w.port.inflow, w.port.outflow, total(w)]))
        if sp !== nothing
            SHA.update!(ctx, reinterpret(UInt8, [Int64(rec.step), Int64.(rec.S)..., Int64(rec.billed), Int64(sp.seq), Int64(sp.row)]))
            SHA.update!(ctx, reinterpret(UInt8, [rec.cell_B..., rec.charged]))
            SHA.update!(ctx, reinterpret(UInt8, Int64[x for x in sp.W]))
        end
        trace && push!(tr, world_digest(w))
        obs === nothing || obs(s, w, inp, out, rec)
    end
    SHA.update!(ctx, codeunits(world_digest(w)))
    SHA.update!(ctx, reinterpret(UInt8, Int64[pr.n, pr.nflip, pr.dsum, pr.nd..., pr.ni..., pr.nflipi..., pr.dsumi...]))
    return IndResult(ind.slot, steps, spores, nsp, deferred, trials, nmut, Tuple(rows), maxerr, m.track, m.intero_on, m.vis_on, pr,
                     kc_viol, bill_viol, input_viol, classes, led, ind.init === nothing ? nothing : ind.init.rec.cell_B, env.dirs,
                     env.g, yid, ysh, bytes2hex(SHA.digest!(ctx)), vis_rec, inp_rec, tr, W, n_cost,
                     ind.init === nothing ? false : ind.init.mutated)
end

# ================================================================ ledger (§3.1), two layers
struct LedgerEntry
    what::String
    cell_B::Union{Nothing,NTuple{3,Float64}}
    gen0::Union{Nothing,NTuple{4,Int}}
    expected::BigFloat
    actual::BigFloat
end
ledger_entry(what, r::IndResult) = LedgerEntry(what, r.cap, r.dirs, r.ledger[1], r.ledger[2])
# Layer 1: every Gen 0 capital (recorded and actual) against bf(RESERVOIR). Layer 2: every recorded capital recomputed
# independently (Gen 0: exact total of the core ref_fresh world; germinated: bf(RESERVOIR) + exsum(cell_B)) and every actual
# initial world total equal to it. Returns (n, exact sum).
function verify_ledger(es::Vector{LedgerEntry})
    se = SC.bf(0.0); sa = SC.bf(0.0); sr = SC.bf(0.0)
    for e in es
        if e.cell_B === nothing
            check_gen0_capital(e.expected, "$(e.what) (recorded)"); check_gen0_capital(e.actual, "$(e.what) (actual)")
        end
        recomp = e.cell_B === nothing ? exact_total(SC.ref_fresh(e.gen0[1])) : (z = SC.bf(RESERVOIR); SC.add!(z, SC.exsum(e.cell_B)); z)
        recomp == e.expected || error("LEDGER: $(e.what): recorded capital != its independent recomputation")
        e.actual == e.expected || error("LEDGER: $(e.what): initial world total != its capital")
        SC.add!(se, e.expected); SC.add!(sa, e.actual); SC.add!(sr, recomp)
    end
    (se == sa && se == sr) || error("LEDGER: sums differ")
    return (length(es), se)
end

# Integrity counters of a batch of worlds (a lineage or a re-evaluation).
mutable struct WorldAudit
    n_worlds::Int
    n_gen0::Int
    gen0_maxdev::Float64
    maxerr::Float64
    classes::Dict{Symbol,Int}
    n_settle::Int
    kc_viol::Int
    bill_viol::Int
    input_viol::Int
    ledger_n::Int
    ledger_sum::BigFloat
    ledger_err::String
end
WorldAudit() = WorldAudit(0, 0, 0.0, 0.0, Dict(:normal => 0, :illegal_zero => 0, :illegal_bill => 0), 0, 0, 0, 0, 0, SC.bf(0.0), "")
function audit_add!(a::WorldAudit, what::AbstractString, inds::Vector{IndResult})
    isempty(inds) && return a
    for r in inds
        a.n_worlds += 1; a.maxerr = max(a.maxerr, r.maxerr); a.n_settle += r.n_spores
        a.kc_viol += r.kc_viol; a.bill_viol += r.bill_viol; a.input_viol += r.input_viol
        for (k, v) in r.classes; a.classes[k] += v; end
        if r.cap === nothing
            a.n_gen0 += 1; a.gen0_maxdev = max(a.gen0_maxdev, abs(check_gen0_capital(r.ledger[2], "$what slot $(r.slot)")))
        end
    end
    try
        n, s = verify_ledger([ledger_entry("$what slot $(r.slot)", r) for r in inds])
        a.ledger_n += n; SC.add!(a.ledger_sum, s)
    catch e
        isempty(a.ledger_err) && (a.ledger_err = first(sprint(showerror, e), 300))
    end
    return a
end

# ================================================================ weight statistics (§5.4); W[o, j] = W[lin_idx(o, j)]
wv(W::Lin30, o, j) = Int(W[lin_idx(o, j)])
diag_sum(W::Lin30) = wv(W, 1, 1) + wv(W, 2, 2) + wv(W, 3, 3) + wv(W, 4, 4)
w_l1(W::Lin30) = sum(abs(Int(x)) for x in W)
offdiag_abs(W::Lin30) = sum(abs(wv(W, o, j)) for o in 1:4 for j in 1:4 if o != j) / 12
dir_bias(W::Lin30) = (wv(W, 1, 6) + wv(W, 2, 6) + wv(W, 3, 6) + wv(W, 4, 6)) / 4
sat_rate(W::Lin30) = count(x -> abs(Int(x)) == Int(W_MAX), W) / length(W)

# ================================================================ lineages (§3.2)
struct GenSummary
    g::Int
    n_ind::Int
    bank::Int
    spores_paid::Int
    deferred::Int             # port_deferred_count
    trials::Int               # mutate_lin30 draws (settled spores of is_mut individuals; 0 for NOMUT)
    mut_spores::Int           # spores with a mutated child
    rows::NTuple{5,Int}       # their mutated rows
    germ_mut::Int             # germinated individuals whose spore carried a mutated child (g >= 1)
    l1::Float64               # mean ||W||_1 (integer units); NaN when n_ind == 0
    diag::Float64             # mean over individuals of mean_d W[d, d]
    diag_total::Int           # sum over individuals of W[1,1] + W[2,2] + W[3,3] + W[4,4] (pool means)
    offdiag::Float64
    dirbias::Float64
    retract::Float64          # mean W[5, 6]
    sat::Float64
    track::Float64            # centroid_track_rate = track heads / (n_ind T_GEN)
    steps::Float64
    intero::Float64           # s_intero == 1 over living heads
end
function summarize(g::Int, res::Vector{IndResult}, bank::Vector{Spore})
    n = length(res)
    mean_(f) = n == 0 ? NaN : sum(f(r) for r in res) / n
    st = sum((r.steps for r in res); init = 0)
    return GenSummary(g, n, length(bank), sum((r.n_spores for r in res); init = 0), sum((r.deferred for r in res); init = 0),
                      sum((r.trials for r in res); init = 0), sum((r.n_mut for r in res); init = 0),
                      ntuple(o -> sum((r.rows[o] for r in res); init = 0), 5), count(r -> r.init_mut, res),
                      mean_(r -> w_l1(r.W)), mean_(r -> diag_sum(r.W) / 4), sum((diag_sum(r.W) for r in res); init = 0),
                      mean_(r -> offdiag_abs(r.W)), mean_(r -> dir_bias(r.W)), mean_(r -> wv(r.W, 5, 6)), mean_(r -> sat_rate(r.W)),
                      n == 0 ? NaN : sum(r.track for r in res) / (n * T_GEN), mean_(r -> r.steps), st == 0 ? NaN : sum(r.intero_on for r in res) / st)
end
empty_summary(g) = GenSummary(g, 0, 0, 0, 0, 0, 0, (0, 0, 0, 0, 0), 0, NaN, NaN, 0, NaN, NaN, NaN, NaN, NaN, NaN, NaN)

struct Lineage
    seed::Int
    arm::String
    sums::Vector{GenSummary}              # g = 0..G-1 at index g + 1
    gen0::Vector{IndResult}               # the Gen 0 individuals (keep0 only)
    bank0::Vector{Spore}                  # bank_0 (keep0 only)
    last_bank::Vector{Spore}              # bank_{G-1}
    lastW::Vector{Lin30}                  # weights of the individuals that ran at g = G - 1 (empty if extinct before)
    worlds::Vector{Pair{String,String}}   # per-world key => result digest
    audit::WorldAudit
    cors_own::Vector{Float64}             # YOKED arm: corr(fed vision, own vision) at g = 0 and G - 1
    visits::Vector{Tuple{String,Int,Int}} # (arm, g, slot) in dispatch / execution order
    digest::String
end
yoked_of(donors, seed, g, slot) = YokedInput(donors[(seed, g)].vis_rec, yoked_shift(seed, g, slot))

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

# Runs f(buf, j) for j in order: in parallel tasks with a fresh SimBuf each (threaded), else on buf in that order. log(j) is called
# in dispatch order before each task is spawned / each call is made.
function run_slots(f, n::Int, order, threaded::Bool, buf, log)
    res = Vector{IndResult}(undef, n)
    if threaded
        tasks = Task[]
        for j in order
            log(j); push!(tasks, Threads.@spawn f(SimBuf(), j))
        end
        for (k, j) in enumerate(order); res[j] = fetch(tasks[k]); end
    else
        for j in order
            log(j); res[j] = f(buf, j)
        end
    end
    return res
end

function run_lineage(seed::Int, arm::String, G::Int, donors, reg::Registry; threaded::Bool = true, buf::SimBuf = SimBuf(),
                     slot_rev::Bool = false, keep0::Bool = false)
    vmode, is_mut = ARM_DEF[arm]
    sums = GenSummary[]; worlds = Pair{String,String}[]; au = WorldAudit(); cors = Float64[]; visits = Tuple{String,Int,Int}[]
    ctx = SHA.SHA256_CTX(); bank = Spore[]; gen0 = IndResult[]; bank0 = Spore[]; lastW = Lin30[]
    for g in 0:G-1
        if g > 0 && isempty(bank)                                  # extinct: no later generation germinates
            push!(sums, empty_summary(g)); continue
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
        one = (b, j) -> begin
            slot, sp = starts[j]
            W = sp === nothing ? W_ZERO : sp.W
            yk = vmode === :yoked ? yoked_of(donors, seed, g, slot) : nothing
            live!(b, env, Ind(seed, g, slot, arm, is_mut, W, N_COST_CONT, vmode, yk, sp, :none); trace = keep0 && g == 0, keep = keepv)
        end
        res = run_slots(one, n, slot_rev ? (n:-1:1) : (1:n), threaded, buf, j -> push!(visits, (arm, g, starts[j][1])))
        nb = sort!(Spore[sp for r in res for sp in r.spores]; by = spore_id)
        for sp in nb; register!(reg, sp); end
        audit_add!(au, "($seed, $arm, g $g)", res)
        keepv && append!(cors, yoked_cors(res))
        for r in res
            push!(worlds, "L $seed $arm $g $(r.slot)" => r.digest); SHA.update!(ctx, codeunits(r.digest))
        end
        SHA.update!(ctx, reinterpret(UInt8, Int64[x for sp in nb for x in spore_id(sp)]))
        push!(sums, summarize(g, res, nb))
        if keep0 && g == 0
            gen0 = res; bank0 = nb
        end
        g == G - 1 && (lastW = Lin30[r.W for r in res])
        bank = nb
    end
    return Lineage(seed, arm, sums, gen0, bank0, bank, lastW, worlds, au, cors, visits, bytes2hex(SHA.digest!(ctx)))
end

# ================================================================ re-evaluation snapshots (§3.3)
struct SnapEntry
    slot::Int
    sp::Spore
end
# The snapshot fixed by make_snapshot: expected_len = min(N_REEVAL, length(bank_{G-1})) and the ordered entries.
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
    cond in ("REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_ZERO_C6", "REEVAL_NOCTL_C4") && return "CONT_LIVE_MUT"
    cond == "EVOLVED_OFF" && return "CONT_OFF_MUT"
    cond == "EVOLVED_YOKED" && return "CONT_YOKED_MUT"
    cond == "EVOLVED_NOMUT" && return "CONT_LIVE_NOMUT"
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

# ================================================================ the E2c probe (§4.2), exact Rational{BigInt}
struct ProbeStat
    n::Int                    # N_k = |T_unique(k)|
    nd::NTuple{4,Int}         # (n_E, n_W, n_S, n_N)
    ni::NTuple{2,Int}         # heads with s_intero = 0, 1
    nflipi::NTuple{2,Int}
    dsumi::NTuple{2,Int}
    n_contrib::Int            # n_contrib_ind(k): individuals with n_j >= 1
    n_ind::Int                # expected_len (0 = :extinct)
    steps::Int                # living heads over all individuals
    q::Union{Nothing,NTuple{4,Rational{BigInt}}}   # (flip_pooled, delta_pooled, flip_ind_mean, delta_ind_mean); nothing when N_k == 0
end
function probe_stat_from(ps::Vector{Probe}, n_ind::Int, steps::Int)
    n = sum((p.n for p in ps); init = 0)
    nd = ntuple(d -> sum((p.nd[d] for p in ps); init = 0), 4)
    ni = ntuple(i -> sum((p.ni[i] for p in ps); init = 0), 2)
    nfi = ntuple(i -> sum((p.nflipi[i] for p in ps); init = 0), 2)
    dsi = ntuple(i -> sum((p.dsumi[i] for p in ps); init = 0), 2)
    con = [p for p in ps if p.n >= 1]
    n == 0 && return ProbeStat(0, nd, ni, nfi, dsi, 0, n_ind, steps, nothing)
    fq = big(sum(p.nflip for p in ps)) // big(n); dq = big(sum(p.dsum for p in ps)) // big(n)
    fiq = sum(big(p.nflip) // big(p.n) for p in con) // big(length(con))
    diq = sum(big(p.dsum) // big(p.n) for p in con) // big(length(con))
    return ProbeStat(n, nd, ni, nfi, dsi, length(con), n_ind, steps, (fq, dq, fiq, diq))
end
probe_stat(inds::Vector{IndResult}) = probe_stat_from([r.probe for r in inds], length(inds), sum((r.steps for r in inds); init = 0))
# (r6) the 3 exclusive classes of a lineage
probe_class(ps::ProbeStat) = ps.n_ind == 0 ? :extinct : ps.n >= PROBE_MIN_STEPS ? :valid : :nonextinct_shortfall
function probe_cause(ps::ProbeStat)
    ps.n_ind == 0 && return :extinct
    ps.steps < PROBE_MIN_STEPS && return :survival_steps
    return :vision_nonunique
end
lineage_probe_pass(ps::ProbeStat) = probe_class(ps) === :valid && ps.q !== nothing && ps.n_contrib >= PROBE_MIN_CONTRIB_IND &&
    ps.q[1] >= PROBE_MIN_FLIP_Q && ps.q[2] >= PROBE_MIN_DELTA_Q &&      # pooled
    ps.q[3] >= PROBE_MIN_FLIP_Q && ps.q[4] >= PROBE_MIN_DELTA_Q         # individual means (a split fails)
# status: :INSUFFICIENT when n_nonextinct_shortfall >= 5, else true / false (>= 12 lineages pass); :extinct is a lineage FAIL.
function probe_gate(stats::Vector{ProbeStat})
    cls = [probe_class(ps) for ps in stats]
    n_valid = count(==(:valid), cls); n_ext = count(==(:extinct), cls); n_short = count(==(:nonextinct_shortfall), cls)
    n_pass = count(lineage_probe_pass, stats)
    causes = [probe_cause(ps) for ps in stats if probe_class(ps) === :nonextinct_shortfall]
    st = n_short > PROBE_MAX_SHORTFALL ? :INSUFFICIENT : n_pass >= PROBE_MIN_PASS
    return (status = st, n_valid = n_valid, n_extinct = n_ext, n_short = n_short, n_pass = n_pass,
            n_survival = count(==(:survival_steps), causes), n_nonunique = count(==(:vision_nonunique), causes))
end
qstr(q::Rational{BigInt}) = @sprintf("%s/%s (%.4f)", string(numerator(q)), string(denominator(q)), Float64(q))
ratio_str(a::Integer, b::Integer) = b == 0 ? "NA" : @sprintf("%.4f", a / b)
function fmt_probe(ps::ProbeStat)
    head = @sprintf("N_k %5d  E/W/S/N %d/%d/%d/%d  contrib %2d/%2d  [%s]", ps.n, ps.nd..., ps.n_contrib, ps.n_ind, probe_class(ps))
    ps.n == 0 && return head * (ps.n_ind == 0 ? "  :extinct" : "  NA [zero_unique_steps]")
    return head * @sprintf("  pooled flip %s delta %s  ind-mean flip %s delta %s", qstr(ps.q[1]), qstr(ps.q[2]), qstr(ps.q[3]), qstr(ps.q[4])) *
           @sprintf("  intero0 n %d flip %s delta %s | intero1 n %d flip %s delta %s", ps.ni[1], ratio_str(ps.nflipi[1], ps.ni[1]),
                    ratio_str(ps.dsumi[1], ps.ni[1]), ps.ni[2], ratio_str(ps.nflipi[2], ps.ni[2]), ratio_str(ps.dsumi[2], ps.ni[2]))
end
# NC-S5 / NC-S6 (GS-4) verdict of a probe negative control.
probe_nc_verdict(n::Integer, diff::Integer) = (n > 0 && diff == 0) ? :PASS : :INVALID

struct ReevalResult
    cond::String
    seed::Int
    g::Int
    inds::Vector{IndResult}
    used::Vector{Spore}
    score::Int
    probe::ProbeStat
    worlds::Vector{Pair{String,String}}
    audit::WorldAudit
    cors_own::Vector{Float64}
    visits::Vector{Tuple{String,Int}}     # (cond, slot) in dispatch / execution order
    digest::String
end
# Every condition of seed runs in the shared environment make_env(seed, G), the donor stream V_donor(seed, G) and the per-slot
# shift yoked_shift(seed, G, slot).
function run_reeval(seed::Int, cond::String, snap::Vector{SnapEntry}, book::Dict{Tuple{Int,String},SnapExpect}, G::Int, donors;
                    threaded::Bool = true, buf::SimBuf = SimBuf(), slot_rev::Bool = false, tamper::Symbol = :none)
    verify_reeval_entry(seed, cond, snap, book, G)
    arm_src, vmode, Wover, n_cost, probe = REEVAL_DEF[cond]
    n_cost == cost_of(cond) || error("COST: REEVAL_DEF cost of $cond")
    env = genv(seed, G)
    used = Spore[e.sp for e in snap]; visits = Tuple{String,Int}[]
    n = length(snap)
    one = (b, k) -> begin
        e = snap[k]
        W = Wover === nothing ? e.sp.W : Wover
        yk = vmode === :yoked ? yoked_of(donors, seed, G, e.slot) : nothing
        live!(b, env, Ind(seed, G, e.slot, cond, false, W, n_cost, vmode, yk, e.sp, probe); keep = vmode === :yoked, keep_spores = false,
              tamper = tamper)
    end
    res = run_slots(one, n, slot_rev ? (n:-1:1) : (1:n), threaded, buf, k -> push!(visits, (cond, snap[k].slot)))
    au = WorldAudit(); audit_add!(au, "($seed, $cond, g $G)", res)
    worlds = ["R $seed $cond $(r.slot)" => r.digest for r in res]
    ctx = SHA.SHA256_CTX()
    for r in res; SHA.update!(ctx, codeunits(r.digest)); end
    return ReevalResult(cond, seed, G, res, used, sum((r.n_spores for r in res); init = 0), probe_stat(res), worlds, au,
                        vmode === :yoked ? yoked_cors(res) : Float64[], visits, bytes2hex(SHA.digest!(ctx)))
end
# All 8 conditions of a seed used the same environment, donor stream and per-slot shifts, their weights and their costs.
function verify_shared_env(rs::Vector{ReevalResult}, seed::Int, G::Int, donors)
    dirs = SC.patch_dirs(seed, G); did = stream_id(donors[(seed, G)].vis_rec)
    for r in rs
        (r.seed == seed && r.g == G) || error("SHARED-ENV: $(r.cond) is of ($(r.seed), g $(r.g))")
        _, vmode, Wover, n_cost, _ = REEVAL_DEF[r.cond]
        for (k, x) in enumerate(r.inds)
            (x.env_g == G && x.dirs == dirs) || error("SHARED-ENV: $(r.cond) slot $(x.slot) ran in another environment")
            if vmode === :yoked
                (x.yoke_id == did && x.yshift == yoked_shift(seed, G, x.slot)) ||
                    error("SHARED-ENV: $(r.cond) slot $(x.slot) was fed another donor stream / shift")
            else
                (x.yoke_id == "" && x.yshift == -1) || error("SHARED-ENV: $(r.cond) slot $(x.slot) was fed a donor stream")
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
# Exact one-sided Wilcoxon signed-rank p (zeros dropped, average ranks, all 2^n_nz sign assignments).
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

# Same-lineage joint passes: n_joint_causal = #k with d_E2a(k) > 0, d_E2b(k) > 0 and the E2c lineage pass;
# n_joint_all = the same and d_E4a(k) > 0 and d_E4c(k) > 0.
function joint_counts(d2a::Vector{Float64}, d2b::Vector{Float64}, pc::Vector{Bool}, d4a::Vector{Float64}, d4c::Vector{Float64})
    jc = [d2a[k] > 0 && d2b[k] > 0 && pc[k] for k in 1:length(pc)]
    return (count(jc), count(k -> jc[k] && d4a[k] > 0 && d4c[k] > 0, 1:length(pc)))
end

# The overall verdict (§4.3, spec L117): INVALID > HOLD_GEN0_COLLAPSE > PHASE2_SPATIAL_PASS > STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN]
# (E4a / E4b / E4c missing) > STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] (E3a / E3b missing) > HOLD_NO_SPATIAL_GAIN (E2a..E2c missing).
function overall_gate(; invalid::Vector{String}, gen0_empty::Int, probe_live, e2a::Bool, e2b::Bool, e3a::Bool, e3b::Bool,
                      e4a::Bool, e4b::Bool, e4c::Bool, n_ind::Vector{Pair{String,Int}} = Pair{String,Int}[])
    inv = copy(invalid)
    probe_live.status === :INSUFFICIENT && push!(inv, "INSUFFICIENT_PROBE_STEPS")
    isempty(inv) || return "INVALID [" * join(inv, ", ") * "]"
    gen0_empty > MAX_GEN0_COLLAPSE && return "HOLD_GEN0_COLLAPSE"
    e2c = probe_live.status === true
    (e2a && e2b && e2c) || return "HOLD_NO_SPATIAL_GAIN"
    nstr = isempty(n_ind) ? "" : "; re-evaluated individuals " * join(["$k=$v" for (k, v) in n_ind], ", ")
    failed(ps) = join([n for (n, ok) in ps if !ok], "+")
    (e4a && e4b && e4c) ||
        return "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: $(failed(["E4a" => e4a, "E4b" => e4b, "E4c" => e4c]))$nstr)"
    (e3a && e3b) || return "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] (failed: $(failed(["E3a" => e3a, "E3b" => e3b]))$nstr)"
    return "PHASE2_SPATIAL_PASS"
end

# The cost decomposition ratio (§4.3): exact sum_nomut // sum_noctl_c4 and 4 decimals; "undefined" when the denominator is 0.
cost_ratio(num::Integer, den::Integer) = den == 0 ? (nothing, "undefined") : (q = big(num) // big(den); (q, @sprintf("%.4f", Float64(q))))
# mean_diag_w_g63 (§4.3): per lineage the mean over its g = G - 1 individuals of (W[1,1] + W[2,2] + W[3,3] + W[4,4]) // 4, then the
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
# The 16 freeze files and their required path sets (spec §2.3): 38 entries.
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
    ("freeze-s95-2.txt", ["experiments/s95_2_spatial_cont/predictions.toml", "discussion/specs/S95-2-draft-spatial-cont.md"])]
const N_FREEZE_ENTRIES = 38
const UNCHANGED_PATHS = ["core/matter.jl", "core/jsmath.jl", "rust/onelife-trm/src/spec.rs", "rust/onelife-trm/src/bed.rs",
    "experiments/s92_common/spore_bed_common.jl", "experiments/s92_common/nc_common.jl", "experiments/s95_0_spatial_2d/s95_0_core.jl",
    "experiments/s95_0_spatial_2d/port_mapping_contract.toml", "experiments/s95_0_spatial_2d/species_aue_2d.toml",
    "experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml", "experiments/s95_2_spatial_cont/s95_2_core.jl",
    "experiments/s95_2_spatial_cont/dev_predictions.toml", "experiments/s95_2_spatial_cont/dev_check.jl",
    "discussion/notes/D-S95-2-SPATIAL-CONTINUOUS.md"]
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
function check_freezes(; shaf = relsha, parsef = f -> parse_freeze(joinpath(LAB, "experiments", f)))
    n = 0
    for (f, paths) in FREEZES
        n += check_entries(parsef(f), length(paths), f; shaf = shaf, paths = Set(paths))
    end
    (n == N_FREEZE_ENTRIES && length(FREEZES) == 16) || error("FREEZE: $n entries in $(length(FREEZES)) files (38 in 16 required)")
    return n
end
predictions_toml() = TOML.parsefile(joinpath(HERE, "predictions.toml"))
unchanged_refs(t = predictions_toml()) = [(String(v), String(k)) for (k, v) in sort(collect(t["unchanged_refs"]); by = first)]
function check_refs(; shaf = relsha, t = predictions_toml())
    refs = unchanged_refs(t)
    n = check_entries(refs, 14, "[unchanged_refs]"; shaf = shaf, paths = Set(UNCHANGED_PATHS))
    Dict(r[2] => r[1] for r in refs)["experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml"] == EXPECTED_P2B_SHA ||
        error("FREEZE: [unchanged_refs] species_aue_2d_p2b.toml != expected_p2b_sha")
    return n
end
# The constants of this script against predictions.toml [params] / [gates] / [seeds] / [arms] (every key checked, no extra key).
function check_params(t = predictions_toml())
    p = t["params"]; q = t["gates"]; s = t["seeds"]; a = t["arms"]
    seen = Dict("params" => Set{String}(), "gates" => Set{String}(), "seeds" => Set{String}(), "arms" => Set{String}())
    function eq(sec, k, x)
        tab = t[sec]; haskey(tab, k) || error("PARAMS: $sec.$k missing in predictions.toml")
        push!(seen[sec], k)
        y = tab[k]
        x == y || error("PARAMS: $sec.$k = $y in predictions.toml, $x in the script")
    end
    eq("params", "G", G_RUN); eq("params", "T_GEN", T_GEN); eq("params", "N_POP", N_POP); eq("params", "N_REEVAL", N_REEVAL)
    eq("params", "REEVAL_GEN", G_RUN); eq("params", "SMOKE_G", G_SMOKE); eq("params", "SMOKE_REEVAL_GEN", G_SMOKE)
    eq("params", "REP", "CONT_LIN30"); eq("params", "N_PARAMS", S952Core.N_PARAMS); eq("params", "N_OUT", S952Core.N_OUT)
    eq("params", "N_IN", S952Core.N_IN); eq("params", "Q_SCALE", S952Core.Q_SCALE); eq("params", "W_MAX", Int(W_MAX))
    eq("params", "N_COST_CONT", N_COST_CONT); eq("params", "N_COST_NOCTL", N_COST_NOCTL); eq("params", "P_MUT", P_MUT)
    eq("params", "U5_LIMIT", Int(S952Core.U5_LIMIT)); eq("params", "U33_LIMIT", Int(S952Core.U33_LIMIT))
    eq("params", "IH_K", S952Core.IH_K); eq("params", "IH_HALF_SPAN", S952Core.IH_HALF_SPAN); eq("params", "RESERVOIR", RESERVOIR)
    eq("params", "T_SEG", SC.T_SEG); eq("params", "T_MOVE", SC.T_MOVE); eq("params", "PATCH_SRC_SCALE", SC.PATCH_SRC_SCALE)
    eq("params", "INIT_OFFSET", SC.INIT_OFFSET); eq("params", "R_SENSE", SC.R_SENSE); eq("params", "INTERO_THETA_A", SC.INTERO_THETA_A)
    eq("params", "KC_LIFE", SC.KC_LIFE); eq("params", "P_EDGE", P_EDGE); eq("params", "K_CELLS", SC.K_CELLS)
    eq("params", "K_REM_MIN", SC.K_REM_MIN); eq("params", "BIGPREC", SC.BIGPREC); eq("params", "YOKED_SHIFT_MIN", 250)
    eq("params", "YOKED_SHIFT_SPAN", 501); eq("params", "TRACK_CHEB", SC.TRACK_CHEB); eq("params", "CHECKPOINT_GENS", CHECKPOINT_GENS)
    eq("gates", "max_gen0_collapse", MAX_GEN0_COLLAPSE); eq("gates", "min_wins", MIN_WINS); eq("gates", "n_eval", N_EVAL)
    eq("gates", "wilcoxon_alpha", ALPHA); eq("gates", "min_median_diff_strict_gt", 0.0); eq("gates", "probe_min_steps", PROBE_MIN_STEPS)
    eq("gates", "probe_max_nonextinct_shortfall", PROBE_MAX_SHORTFALL); eq("gates", "probe_min_contrib_ind", PROBE_MIN_CONTRIB_IND)
    eq("gates", "probe_min_flip_num", numerator(PROBE_MIN_FLIP_Q)); eq("gates", "probe_min_flip_den", denominator(PROBE_MIN_FLIP_Q))
    eq("gates", "probe_min_delta_num", numerator(PROBE_MIN_DELTA_Q)); eq("gates", "probe_min_delta_den", denominator(PROBE_MIN_DELTA_Q))
    eq("gates", "probe_require_both_pooled_and_ind_mean", true); eq("gates", "probe_min_pass_lineages", PROBE_MIN_PASS)
    eq("gates", "gs5_max_mean_abs_r", GS5_MAX_R); eq("gates", "nc_count", NC_COUNT); eq("gates", "max_cons_err_per_world", MAX_CONS_ERR)
    eq("seeds", "eval_seeds", EVAL_SEEDS); eq("seeds", "eval_margin_unused", collect(MARGIN_SEEDS)); eq("seeds", "det_rep_seeds", DET_SEEDS)
    eq("seeds", "dev_seeds_consumed", collect(DEV_SEEDS)); eq("seeds", "reserve_test_seeds_unused", collect(RESERVE_SEEDS))
    eq("seeds", "smoke_synthetic_seed", SMOKE_SEED); eq("seeds", "smoke_reserve_unused", SMOKE_RESERVE)
    eq("arms", "names", ARMS); eq("arms", "reeval_names", REEVALS)
    for (sec, ks) in seen
        extra = setdiff(Set(keys(t[sec])), ks)
        isempty(extra) || error("PARAMS: $sec has unchecked keys $(join(sort(collect(extra)), ", "))")
    end
    # the parameters the frozen cores fix, against the same table
    (P_MUT == 0.5 && S952Core.N_PARAMS == S952Core.N_OUT * S952Core.N_IN && SC.creq_units(N_COST_CONT) == 7) || error("PARAMS: core constants")
    return true
end
script_shas() = (run = sha_file(RUN_FILE), nc = sha_file(NC_FILE), core = sha_file(CORE_FILE))
script_sha_line(shas) = "script_sha256 run=$(shas.run) nc=$(shas.nc) core=$(shas.core)"
# out/neg_controls.out (spec §5.1): exactly 18 lines ^NC-S(1[0-8]|[1-9])\tPASS\t(.+)$, each k = 1..18 once, then ALL_18_NC_PASS as
# the last line; nothing else. The NC-S11 summary carries the script_sha256 of the 3 scripts that produced the record.
const NC_LINE = r"^NC-S(1[0-8]|[1-9])\tPASS\t(.+)$"
function check_nc_record(text::AbstractString, shas)
    endswith(text, "\n") || error("NC-RECORD: no final newline")
    lines = split(chop(text), '\n')
    length(lines) == NC_COUNT + 1 || error("NC-RECORD: $(length(lines)) lines (exactly $(NC_COUNT + 1) required)")
    lines[end] == "ALL_18_NC_PASS" || error("NC-RECORD: the last line is not ALL_18_NC_PASS")
    ids = Int[]; s11 = ""
    for (i, ln) in enumerate(lines[1:end-1])
        m = match(NC_LINE, ln)
        m === nothing && error("NC-RECORD: line $i does not match NC-S<k>\\tPASS\\t<summary>")
        k = parse(Int, m.captures[1]); push!(ids, k)
        k == 11 && (s11 = m.captures[2])
    end
    for k in 1:NC_COUNT
        c = count(==(k), ids)
        c == 1 || error("NC-RECORD: NC-S$k has $c PASS lines (exactly 1 required)")
    end
    occursin(script_sha_line(shas), s11) || error("NC-RECORD: the NC-S11 script_sha256 differs from the scripts on disk")
    return true
end
# out/smoke.fingerprint (spec §5.2): exactly these 10 keys.
const FP_KEYS = ["julia_version", "arch", "os", "s95_2_run_sha256", "s95_2_core_sha256", "neg_controls_sha256", "neg_controls_out_sha256",
                 "freeze_s95_2_sha256", "freeze_s95_2_dev_sha256", "smoke_out_sha256"]
current_fingerprint(smoke_sha::AbstractString; nc_out_sha::AbstractString = sha_file(NC_OUT)) = Dict(
    "julia_version" => string(VERSION), "arch" => string(Sys.ARCH), "os" => string(Sys.KERNEL),
    "s95_2_run_sha256" => sha_file(RUN_FILE), "s95_2_core_sha256" => sha_file(CORE_FILE), "neg_controls_sha256" => sha_file(NC_FILE),
    "neg_controls_out_sha256" => nc_out_sha, "freeze_s95_2_sha256" => sha_file(FREEZE_S952),
    "freeze_s95_2_dev_sha256" => sha_file(FREEZE_S952_DEV), "smoke_out_sha256" => String(smoke_sha))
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
    Set(keys(kv)) == Set(FP_KEYS) || error("FINGERPRINT: key set differs from the 10 required keys")
    for k in FP_KEYS
        kv[k] == cur[k] || error("FINGERPRINT: $k differs (recorded $(kv[k]), now $(cur[k]))")
    end
    return true
end
function gs0(mode::Symbol; say = println)
    nf = check_freezes()
    nr = check_refs()
    S952Core.verify_contracts!(; expected_p2b_sha = EXPECTED_P2B_SHA)
    check_params()
    shas = script_shas()
    isfile(NC_OUT) || error("NC-RECORD: out/neg_controls.out missing")
    check_nc_record(read(NC_OUT, String), shas)
    say(@sprintf("GS-0 16 freeze files %d/38 OK (required path sets), [unchanged_refs] %d/14 OK, 4 seam contracts (verify_contracts! expected_p2b_sha %s) OK, [params]/[gates]/[seeds]/[arms] match the script (no unchecked key), neg_controls.out exactly 18 NC-S<k>\\tPASS lines (each once) + ALL_18_NC_PASS with matching script_sha256",
                 nf, nr, EXPECTED_P2B_SHA[1:8]))
    if mode === :run
        (isfile(SMOKE_FP) && isfile(SMOKE_OUT)) || error("FINGERPRINT: out/smoke.fingerprint or out/smoke.out missing")
        check_fingerprint(read(SMOKE_FP, String), current_fingerprint(sha_file(SMOKE_OUT)))
        say("GS-0 smoke.fingerprint: all 10 keys recomputed and equal (julia_version, arch, os, 7 file sha256 incl. smoke.out)")
    end
    return shas
end

# ================================================================ the whole experiment
struct Experiment
    seeds::Vector{Int}
    G::Int
    donors::Dict{Tuple{Int,Int},SC.EpResult}
    lins::Dict{Tuple{Int,String},Lineage}
    snaps::Dict{Tuple{Int,String},Vector{SnapEntry}}
    book::Dict{Tuple{Int,String},SnapExpect}
    reevals::Dict{Tuple{Int,String},ReevalResult}
    reg::Registry
    lin_order::Vector{Tuple{Int,String}}
    re_order::Vector{Tuple{Int,String}}
    donor_order::Vector{Tuple{Int,Int}}
    arm_calls::Vector{Tuple{Int,String}}        # (seed, arm) at each lineage call (spawn or run), empty ones included
    cond_calls::Vector{Tuple{Int,String}}       # (seed, cond) at each re-evaluation call, empty ones included
    donor_ledger::Dict{Tuple{Int,Int},Vector{LedgerEntry}}
end
# (r11, r13) The donor world (s, g) with its ledger read off the running world: the frozen SC.run_episode!(buf, env,
# Arm("DONOR", REF_TRACK, :live); donor = true) step for step (the same frozen calls in the same order), and at the start and at
# each restart, right after SC.reset_world!, the exact total of buf.w itself is recorded: 1 + restarts Gen 0 entries, checked by
# both layers (verify_ledger). tamper_restart (NC-S15 only) adds to buf.w.port.reservoir right after each restart's reset.
function run_donor_audited!(buf::SimBuf, env::Env; tamper_restart::Float64 = 0.0)
    arm = SC.Arm("DONOR", REF_TRACK, :live)
    SC.validate_circuit(arm.circuit)
    led = LedgerEntry[]
    w = SC.reset_world!(buf, env.dirs[1])
    push!(led, LedgerEntry("donor ($(env.seed), $(env.g)) start", nothing, env.dirs, gen0_ledger(env), exact_total(buf.w)))
    n_edges = length(arm.circuit); ctl = buf.ctl
    total0 = total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = Metrics(); spores = SporeRec[]; vis_rec = NTuple{4,Int}[]
    steps = 0
    for s in 0:SC.T_GEN-1
        nb = 0
        for i in 1:SC.NS; w.C[i] != 0 && (nb += 1); end
        if nb == 0
            w = SC.reset_world!(buf, env.dirs[1])
            tamper_restart == 0.0 || (buf.w.port.reservoir += tamper_restart)
            push!(led, LedgerEntry("donor ($(env.seed), $(env.g)) restart $(restarts + 1)", nothing, env.dirs, gen0_ledger(env), exact_total(buf.w)))
            total0 = total(w); exported = 0.0; restarts += 1
        end
        cx, cy = SC.torus_centroid(w)
        vis = SC.vision(w.A, cx, cy)
        push!(vis_rec, vis)
        vu = vis
        inp = (vu[1], vu[2], vu[3], vu[4], SC.intero(w))
        c = SC.eval_circuit!(buf.x, arm.circuit, inp)
        for i in 1:SC.NS
            w.C[i] == 0 && continue
            x, y = SC.xy(i)
            md, bv = SC.ctl_of(SC.cell_sector(SC.torus_delta(Float64(x), cx), SC.torus_delta(Float64(y), cy)), c)
            buf.md[i] = md; buf.bv[i] = bv
        end
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        ps = env.sites[s+1]
        for k in 1:9; buf.sources[k] = (ps[k], SC.PATCH_AMT); end
        SC.step!(w, buf.sources, ctl)
        SC.kc_upkeep!(w, n_edges)
        if any(!=(0x00), w.C)
            sp, dfr = SC.try_spore!(buf, w, n_edges, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($(arm.name))")
        SC.metrics_post!(m, w)
    end
    length(vis_rec) == SC.T_GEN || error("DONOR: $(length(vis_rec)) heads")
    return SC.EpResult(arm.name, steps, spores, deferred, vis_rec, maxerr, m, world_digest(w), restarts), led
end
same_donor(a::SC.EpResult, b::SC.EpResult) = a.vis_rec == b.vis_rec && a.restarts == b.restarts && a.final_digest == b.final_digest &&
    a.steps == b.steps && a.deferred == b.deferred && a.max_cons_err === b.max_cons_err &&
    [(r.step, r.S, r.cell_B) for r in a.spores] == [(r.step, r.S, r.cell_B) for r in b.spores]
# Every donor world has exactly 1 + restarts entries, all through layer 1 and layer 2 (verify_ledger). Returns (n, exact sum).
function verify_donor_ledger(dl::Dict{Tuple{Int,Int},Vector{LedgerEntry}}, donors::Dict{Tuple{Int,Int},SC.EpResult})
    Set(keys(dl)) == Set(keys(donors)) || error("LEDGER: donor ledger keys != donor worlds")
    for (k, d) in donors
        length(dl[k]) == 1 + d.restarts || error("LEDGER: donor $k: $(length(dl[k])) entries for 1 + $(d.restarts) restarts")
    end
    return verify_ledger(vcat(LedgerEntry[], [dl[k] for k in sort(collect(keys(dl)))]...))
end
function make_donors(seeds, G; threaded = true, rev = false)
    keys_ = [(s, g) for s in seeds for g in 0:G]
    order = rev ? reverse(keys_) : keys_
    res = Dict{Tuple{Int,Int},SC.EpResult}(); led = Dict{Tuple{Int,Int},Vector{LedgerEntry}}()
    donor_one(k, b) = run_donor_audited!(b, genv(k[1], k[2]))
    if threaded
        tasks = [Threads.@spawn donor_one(k, SimBuf()) for k in order]
        for (j, t) in enumerate(tasks); res[order[j]], led[order[j]] = fetch(t); end
    else
        buf = SimBuf()
        for k in order; res[k], led[k] = donor_one(k, buf); end
    end
    return res, order, led
end
# threaded: lineages and slots in parallel tasks; else one thread, in forward order (rev = false) or with the 4 axes reversed
# (rev = true: donor generations, arms, slots within each generation, conditions and their slots; generation order kept).
function run_experiment(seeds::Vector{Int}, G::Int; threaded::Bool = true, rev::Bool = false, keep0::Bool = false, say = nothing)
    (threaded && rev) && error("RUN: the reversed order is single-threaded")
    t0 = time()
    donors, donor_order, donor_led = make_donors(seeds, G; threaded = threaded, rev = rev)
    say === nothing || (say(@sprintf("  donors %d (%.1f s)", length(donors), time() - t0)); flush(stdout))
    reg = Registry(seeds, ARMS)
    keys_ = [(s, a) for s in seeds for a in ARMS]
    lin_order = rev ? reverse(keys_) : keys_
    lins = Dict{Tuple{Int,String},Lineage}()
    arm_calls = Tuple{Int,String}[]; cond_calls = Tuple{Int,String}[]
    if threaded
        tasks = [(push!(arm_calls, k); Threads.@spawn run_lineage(k[1], k[2], G, donors, reg; threaded = true, keep0 = keep0)) for k in lin_order]
        for (j, t) in enumerate(tasks); lins[lin_order[j]] = fetch(t); end
    else
        buf = SimBuf()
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
    rkeys = [(s, c) for s in seeds for c in REEVALS]
    re_order = rev ? reverse(rkeys) : rkeys
    reevals = Dict{Tuple{Int,String},ReevalResult}()
    if threaded
        tasks = [(push!(cond_calls, k); Threads.@spawn run_reeval(k[1], k[2], snaps[(k[1], REEVAL_DEF[k[2]][1])], book, G, donors; threaded = true))
                 for k in re_order]
        for (j, t) in enumerate(tasks); reevals[re_order[j]] = fetch(t); end
    else
        buf = SimBuf()
        for k in re_order
            push!(cond_calls, k)
            reevals[k] = run_reeval(k[1], k[2], snaps[(k[1], REEVAL_DEF[k[2]][1])], book, G, donors; threaded = false, buf = buf,
                                    slot_rev = rev)
        end
    end
    say === nothing || (say(@sprintf("  re-evaluations %d (%.1f s)", length(reevals), time() - t0)); flush(stdout))
    for ((s, c), r) in reevals; verify_snapshot_use(snaps[(s, REEVAL_DEF[c][1])], r.used); end
    for s in seeds; verify_shared_env([reevals[(s, c)] for c in REEVALS], s, G, donors); end
    return Experiment(seeds, G, donors, lins, snaps, book, reevals, reg, lin_order, re_order, donor_order, arm_calls, cond_calls, donor_led)
end

donor_digest(d::SC.EpResult) = bytes2hex(sha256(d.final_digest * stream_id(d.vis_rec) * string(d.restarts) * string(d.steps)))
# Every executed independent world of the given seeds (lineage individuals, re-evaluation individuals, donors) => digest.
function world_map(ex::Experiment, seeds)
    m = Dict{String,String}()
    add_world!(k, v) = (haskey(m, k) && error("WORLDS: key $k twice"); m[k] = v)
    for s in seeds
        for a in ARMS, (k, v) in ex.lins[(s, a)].worlds; add_world!(k, v); end
        for c in REEVALS, (k, v) in ex.reevals[(s, c)].worlds; add_world!(k, v); end
        for g in 0:ex.G; add_world!("D $s $g", donor_digest(ex.donors[(s, g)])); end
    end
    return m
end
function compare_worlds(m1::Dict{String,String}, m2::Dict{String,String})
    ks = Set(keys(m1)) == Set(keys(m2)); nn = length(m1) == length(m2)
    same = ks && nn && all(k -> m1[k] == m2[k], collect(keys(m1)))
    return (keys = ks, count = nn, n1 = length(m1), n2 = length(m2), ndiff = ks ? count(k -> m1[k] != m2[k], collect(keys(m1))) : -1,
            pass = same)
end
# The visit log of one seed: lineage (arm, g, slot), re-evaluation (cond, slot) and donor generations, in the recorded order;
# and the arm calls (seed, arm) and condition calls (seed, cond), empty arms / conditions included.
struct VisitLog
    lin::Vector{Tuple{String,Int,Int}}
    re::Vector{Tuple{String,Int}}
    donors::Vector{Int}
    arm_calls::Vector{Tuple{Int,String}}
    cond_calls::Vector{Tuple{Int,String}}
end
visit_log(ex::Experiment, s::Int) = VisitLog(vcat(Tuple{String,Int,Int}[], [ex.lins[k].visits for k in ex.lin_order if k[1] == s]...),
                                             vcat(Tuple{String,Int}[], [ex.reevals[k].visits for k in ex.re_order if k[1] == s]...),
                                             [g for (ss, g) in ex.donor_order if ss == s],
                                             [k for k in ex.arm_calls if k[1] == s], [k for k in ex.cond_calls if k[1] == s])
# runs of equal key(x), in order
function runs_by(v::Vector, key)
    out = Vector{typeof(v)}()
    for x in v
        (isempty(out) || key(out[end][1]) != key(x)) ? push!(out, [x]) : push!(out[end], x)
    end
    return out
end
# The 4-axis reversal of a forward log: arms reversed, within an arm the generations kept and the slots of each generation
# reversed; conditions reversed and their slots reversed; donor generations reversed.
function reverse_log(f::VisitLog)
    lin = Tuple{String,Int,Int}[]
    for arm_run in reverse(runs_by(f.lin, x -> x[1])), g_run in runs_by(arm_run, x -> x[2]); append!(lin, reverse(g_run)); end
    re = Tuple{String,Int}[]
    for c_run in reverse(runs_by(f.re, x -> x[1])); append!(re, reverse(c_run)); end
    return VisitLog(lin, re, reverse(f.donors), reverse(f.arm_calls), reverse(f.cond_calls))
end
# The forward log is canonical: arms in ARMS order, generations ascending, slots ascending; conditions in REEVALS order, slots
# ascending; donors g = 0..G.
function canonical_forward(f::VisitLog, G::Int)
    arms = [r[1][1] for r in runs_by(f.lin, x -> x[1])]
    lin_ok = arms == ARMS && all(r -> issorted([x[2] for x in r]) && all(gr -> [x[3] for x in gr] == collect(1:length(gr)), runs_by(r, x -> x[2])),
                                 runs_by(f.lin, x -> x[1]))
    conds = [r[1][1] for r in runs_by(f.re, x -> x[1])]
    re_ok = all(c -> c in REEVALS, conds) && issorted(conds; by = c -> findfirst(==(c), REEVALS)) && length(unique(conds)) == length(conds) &&
            all(r -> [x[2] for x in r] == collect(1:length(r)), runs_by(f.re, x -> x[1]))
    calls_ok = [x[2] for x in f.arm_calls] == ARMS && [x[2] for x in f.cond_calls] == REEVALS &&
               length(unique([x[1] for x in [f.arm_calls; f.cond_calls]])) == 1 &&
               all(a -> a in [x[2] for x in f.arm_calls], arms) && all(c -> c in [x[2] for x in f.cond_calls], conds)
    return lin_ok && re_ok && calls_ok && f.donors == collect(0:G)
end
same_log(a::VisitLog, b::VisitLog) = a.lin == b.lin && a.re == b.re && a.donors == b.donors && a.arm_calls == b.arm_calls &&
                                     a.cond_calls == b.cond_calls
# (r9) the reversed log is exactly the 4-axis reversal of the canonical forward log and differs from it.
function check_reversal(fwd::VisitLog, rev::VisitLog, G::Int)
    canon = canonical_forward(fwd, G)
    exact = same_log(rev, reverse_log(fwd)) && rev.arm_calls == reverse(fwd.arm_calls) && rev.cond_calls == reverse(fwd.cond_calls) &&
            rev.donors == reverse(fwd.donors)
    # a slot log of <= 1 entry is its own reversal (e.g. no re-evaluation when every source arm went extinct); the 4 arm calls and
    # the 8 condition calls are always there and must differ
    differs = fwd.lin != rev.lin && (length(fwd.re) <= 1 || fwd.re != rev.re) && (length(fwd.donors) <= 1 || fwd.donors != rev.donors) &&
              fwd.arm_calls != rev.arm_calls && fwd.cond_calls != rev.cond_calls
    return (canon = canon, exact = exact, differs = differs, nlin = length(rev.lin), nre = length(rev.re), nd = length(rev.donors),
            narm = length(rev.arm_calls), ncond = length(rev.cond_calls), pass = canon && exact && differs)
end

function integrity(ex::Experiment)
    aus = vcat([L.audit for L in values(ex.lins)], [r.audit for r in values(ex.reevals)])
    cls = Dict(:normal => 0, :illegal_zero => 0, :illegal_bill => 0)
    for a in aus, (k, v) in a.classes; cls[k] += v; end
    se = SC.bf(0.0); for a in aus; SC.add!(se, a.ledger_sum); end
    errs = [a.ledger_err for a in aus if !isempty(a.ledger_err)]
    nw = sum(a.n_worlds for a in aus)
    dn_want = sum(1 + d.restarts for d in values(ex.donors)); dn_n = 0
    try
        dn_n = verify_donor_ledger(ex.donor_ledger, ex.donors)[1]
    catch e
        push!(errs, first(sprint(showerror, e), 300))
    end
    return (maxerr = maximum(a.maxerr for a in aus), classes = cls,
            ledger_ok = isempty(errs) && sum(a.ledger_n for a in aus) == nw && dn_n == dn_want, donor_ledger_n = dn_n,
            ledger_err = isempty(errs) ? "" : errs[1], ledger_n = sum(a.ledger_n for a in aus), ledger_sum = Float64(se),
            n_settle = sum(a.n_settle for a in aus), kc_viol = sum(a.kc_viol for a in aus), bill_viol = sum(a.bill_viol for a in aus),
            input_viol = sum(a.input_viol for a in aus), n_worlds = nw, n_gen0 = sum(a.n_gen0 for a in aus),
            gen0_maxdev = maximum(a.gen0_maxdev for a in aus), n_donors = length(ex.donors))
end
integrity_ok(it) = it.maxerr < MAX_CONS_ERR && it.ledger_ok && it.gen0_maxdev < GEN0_TOL && it.classes[:illegal_zero] == 0 &&
    it.classes[:illegal_bill] == 0 && it.kc_viol == 0 && it.bill_viol == 0 && it.input_viol == 0 && it.n_settle == it.classes[:normal]
fmt_integrity(it) = @sprintf("settlements %d (2400-bit verified by the frozen try_spore!; normal %d, illegal zero charge %d, illegal billing %d), worlds %d (+ %d donors), max per-world conservation error %.3e (< 1e-9), Gen 0 worlds %d max |capital - bf(RESERVOIR)| %.3e (< %.3e), external capital ledger %d worlds + %d donor worlds (start and restarts) exact (2 layers) %s%s, KC / billing / input audit violations %d / %d / %d",
    it.n_settle, it.classes[:normal], it.classes[:illegal_zero], it.classes[:illegal_bill], it.n_worlds, it.n_donors, it.maxerr,
    it.n_gen0, it.gen0_maxdev, GEN0_TOL, it.ledger_n, it.donor_ledger_n, it.ledger_ok, isempty(it.ledger_err) ? "" : " [" * it.ledger_err * "]",
    it.kc_viol, it.bill_viol, it.input_viol)

score_vec(ex, cond) = [ex.reevals[(s, cond)].score for s in ex.seeds]
probe_vec(ex) = [ex.reevals[(s, "REEVAL_LIVE")].probe for s in ex.seeds]
n_ind_of(ex, cond) = sum(length(ex.reevals[(s, cond)].inds) for s in ex.seeds)

function runlen(v::Vector{Int})
    runs = Int[]; k = 0
    for x in v
        if x == 1; k += 1; elseif k > 0; push!(runs, k); k = 0; end
    end
    k > 0 && push!(runs, k)
    return isempty(runs) ? 0.0 : sum(runs) / length(runs)
end
# GS-5 / §5.4: the YOKED-2D donor streams, the cyclic shifts and the residual correlations. PASS iff every shift is in
# [250, 750] and both mean|r| < 0.50.
function yoked_audit(ex::Experiment; say = println)
    ok = true; shifts = Int[]; cors_seg = Float64[]
    for s in ex.seeds, g in 0:ex.G
        dn = ex.donors[(s, g)]; V = dn.vis_rec
        length(V) == T_GEN || (ok = false)
        if s == ex.seeds[1] && (g <= 1 || g == ex.G)
            on = [sum(v[d] for v in V) / T_GEN for d in 1:4]
            rl = [runlen([v[d] for v in V]) for d in 1:4]
            say(@sprintf("  donor (%d, g %2d): restarts %d  ON E/W/S/N %.3f %.3f %.3f %.3f  runlen %.1f %.1f %.1f %.1f",
                         s, g, dn.restarts, on..., rl...))
        end
        for slot in 1:N_POP
            sh = yoked_shift(s, g, slot); push!(shifts, sh)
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
    all(s -> (q = mutation_counts(ex.lins[(s, "CONT_LIVE_NOMUT")]); q.trials == 0 && q.mut == 0 && q.germ == 0), ex.seeds)
grand_diag(ex::Experiment) = grand_mean_diag([ex.lins[(s, "CONT_LIVE_MUT")].lastW for s in ex.seeds])
function cost_decomposition(ex::Experiment, say)
    z = score_vec(ex, "REEVAL_ZERO_C6"); c4 = score_vec(ex, "REEVAL_NOCTL_C4"); nm = score_vec(ex, "EVOLVED_NOMUT")
    say("  REEVAL_ZERO_C6 - REEVAL_NOCTL_C4 per lineage: $(z .- c4); sums $(sum(z)) vs $(sum(c4)) (difference $(sum(z) - sum(c4)))")
    q, dec = cost_ratio(sum(nm), sum(c4))
    say("  EVOLVED_NOMUT / REEVAL_NOCTL_C4 (sums over the $(length(ex.seeds)) lineages): " *
        (q === nothing ? "undefined (numerator $(sum(nm)), denominator 0)" : "$(numerator(q))//$(denominator(q)) = $dec (numerator $(sum(nm)), denominator $(sum(c4)))") *
        "; per lineage EVOLVED_NOMUT $nm, REEVAL_NOCTL_C4 $c4, difference $(nm .- c4)")
    return q
end
wstr(W::Lin30) = join([join([string(wv(W, o, j)) for j in 1:6], ",") for o in 1:5], " | ")

function report(ex::Experiment, say)
    G = ex.G
    say("== lineages (bank sizes per generation; spores paid over all generations; final generation g = $(G - 1): mean ||W||_1, diag, retract bias W[5,6], track, steps, s_intero=1)")
    for s in ex.seeds, a in ARMS
        L = ex.lins[(s, a)]; f = L.sums[end]; bs = [x.bank for x in L.sums]
        bstr = length(bs) <= 8 ? join(bs, " ") : join(bs[1:4], " ") * " .. " * join(bs[end-2:end], " ")
        say(@sprintf("%d %-16s banks [%s]  paid %7d  n_ind %2d  ||W||_1 %7.1f  diag %+7.2f  W[5,6] %+7.2f  track %.3f  steps %4.0f  intero1 %.3f",
                     s, a, bstr, sum(x.spores_paid for x in L.sums), f.n_ind, f.l1, f.diag, f.retract, f.track, f.steps, f.intero))
    end
    say("== mutation counts per (seed, arm): (1) trials = settled emit_seq draws (port_deferred_count apart); (2) mutated spores (rows 1..5); (3) germinated mutant individuals g = 1..$(G - 1)")
    for s in ex.seeds, a in ARMS
        q = mutation_counts(ex.lins[(s, a)])
        say(@sprintf("%d %-16s paid %7d  trials %7d  port_deferred_count %6d  mutated %7d rows %s  germinated mutants %5d%s", s, a, q.paid,
                     q.trials, q.deferred, q.mut, string(q.rows), q.germ,
                     a == "CONT_LIVE_NOMUT" ? ((q.trials == 0 && q.mut == 0 && q.germ == 0) ? "  [NOMUT: all 0]" : "  [NOMUT: NONZERO]") : ""))
    end
    say("== checkpoints g = $(join(checkpoints(G), ", ")) (lineage-equal means over lineages with individuals; diag also as the all-individual pool mean; ||W||_1 in integer units and q8 = /256)")
    for g in checkpoints(G), a in ARMS
        xs = [ex.lins[(s, a)].sums[g+1] for s in ex.seeds]
        ni = sum(x.n_ind for x in xs); l1 = nanmean([x.l1 for x in xs])
        say(@sprintf("g %2d %-16s lineages %2d/%d  ||W||_1 %7.1f (q8 %6.3f)  diag %+7.2f (pool %+7.2f)  |offdiag| %6.2f  dir bias %+7.2f  W[5,6] %+7.2f  sat %.4f  track %.3f",
                     g, a, count(x -> x.n_ind > 0, xs), length(xs), l1, l1 / 256, nanmean([x.diag for x in xs]),
                     ni == 0 ? NaN : sum(x.diag_total for x in xs) / (4 * ni), nanmean([x.offdiag for x in xs]),
                     nanmean([x.dirbias for x in xs]), nanmean([x.retract for x in xs]), nanmean([x.sat for x in xs]), nanmean([x.track for x in xs])))
    end
    for g in checkpoints(G), s in ex.seeds
        x = ex.lins[(s, "CONT_LIVE_MUT")].sums[g+1]
        say(@sprintf("  g %2d %d CONT_LIVE_MUT n_ind %2d  ||W||_1 %7.1f  diag %+7.2f  |offdiag| %6.2f  dir bias %+7.2f  W[5,6] %+7.2f  track %.3f",
                     g, s, x.n_ind, x.l1, x.diag, x.offdiag, x.dirbias, x.retract, x.track))
    end
    gq, pq, nk = grand_diag(ex)
    say("mean_diag_w_g$(G - 1) (CONT_LIVE_MUT, g = $(G - 1)): " * (gq === nothing ? "NA [all_lineages_extinct]" :
        "equal-lineage $(qstr(gq)) over K_alive = $nk; all-individual pool $(qstr(pq))"))
    say("== re-evaluation at g = $G (score = spores paid by up to $N_REEVAL individuals; track; living steps)")
    for s in ex.seeds, c in REEVALS
        r = ex.reevals[(s, c)]
        tr = isempty(r.inds) ? 0.0 : sum(x.track for x in r.inds) / (length(r.inds) * T_GEN)
        pstr = REEVAL_DEF[c][5] === :flip ? "  probe " * fmt_probe(r.probe) : ""
        say(@sprintf("%d %-16s n_ind %2d  score %5d  track %.3f  steps %6d%s", s, c, length(r.inds), r.score, tr,
                     sum((x.steps for x in r.inds); init = 0), pstr))
    end
    say("== cost decomposition")
    cost_decomposition(ex, say)
    say("== representative final weights (bank_$(G - 1); most frequent child weights, rows o = 1..5: s_E,s_W,s_S,s_N,s_intero,1)")
    for s in ex.seeds, a in (s == ex.seeds[1] ? ARMS : ["CONT_LIVE_MUT"])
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
    ref = "CONT_LIVE_MUT"
    for slot in 1:N_POP
        rs = Dict(a => ex.lins[(s, a)].gen0[slot] for a in ARMS)
        for a in ARMS
            r = rs[a]
            (r.slot == slot && r.steps == rs[ref].steps && length(r.trace) == r.steps && r.trace == rs[ref].trace && r.W === W_ZERO &&
             r.n_spores == rs[ref].n_spores) || (ok = false)
        end
    end
    b0 = Dict(a => ex.lins[(s, a)].bank0 for a in ARMS)
    bank_ok = all(a -> length(b0[a]) == length(b0[ref]) && all(k -> same_content(b0[a][k], b0[ref][k]), 1:length(b0[a])), MUT3)
    nomut_ok = length(b0["CONT_LIVE_NOMUT"]) == length(b0[ref]) &&
               all(k -> (x = b0["CONT_LIVE_NOMUT"][k]; y = b0[ref][k]; spore_id(x) == spore_id(y) && SC.same_rec(x.rec, y.rec) && x.W === W_ZERO && !x.mutated),
                   1:length(b0[ref]))
    nm = count(sp -> sp.mutated, b0[ref])
    say(@sprintf("GS-3 Gen 0 (seed %d, %d slots, W = 0, n_cost = 6): 4 arms identical per-step world digests over the whole life: %s; bank_0 (%d spores, %d mutated children; owner excluded) identical across the 3 mutating arms: %s; NOMUT bank_0 same ids / records with W = 0: %s",
                 s, N_POP, ok, length(b0[ref]), nm, bank_ok, nomut_ok))
    return ok && bank_ok && nomut_ok && !isempty(b0[ref])
end

# ================================================================ GS-4: probe negative controls (NC-S5 OFF block, NC-S6 W = 0)
function probe_ncs(seed::Int, Ws_off::Vector{Lin30}; say = println)
    env0 = genv(seed, 0); b = SimBuf()
    n5 = 0; d5 = 0
    for (k, W) in enumerate(Ws_off)
        r = live!(b, env0, Ind(seed, 0, k, "CONT_OFF_MUT", false, W, N_COST_CONT, :off, nothing, nothing, :off_nc))
        n5 += r.probe.n; d5 += r.probe.nflip
    end
    n6 = 0; d6 = 0
    for slot in 1:4
        r = live!(b, env0, Ind(seed, 0, slot, "CONT_LIVE_NOMUT", false, W_ZERO, N_COST_CONT, :live, nothing, nothing, :gen0_nc))
        n6 += r.probe.n; d6 += r.probe.nflip
    end
    v5 = probe_nc_verdict(n5, d5); v6 = probe_nc_verdict(n6, d6)
    say("GS-4 NC-S5 OFF block probe ($(length(Ws_off)) weight vectors): n_probe_nc $n5, difference $d5 -> $v5; NC-S6 W = 0 live probe: n_probe_nc $n6, difference $d6 -> $v6")
    return v5 === :PASS && v6 === :PASS
end

# ================================================================ smoke
# The -t 1 child (r8): forward on one thread, the world digests and the visit log to stdout; nothing is written.
function main_smoke_t1()
    Threads.nthreads() == 1 || error("smoke_t1 runs with -t 1 only (threads $(Threads.nthreads()))")
    MODE[] = :smoke
    ex = run_experiment([SMOKE_SEED], G_SMOKE; threaded = false, rev = false)
    m = world_map(ex, ex.seeds)
    for k in sort(collect(keys(m))); println("W\t$k\t$(m[k])"); end
    v = visit_log(ex, SMOKE_SEED)
    for x in v.lin; println("VL\t$(x[1])\t$(x[2])\t$(x[3])"); end
    for x in v.re; println("VR\t$(x[1])\t$(x[2])"); end
    for g in v.donors; println("VD\t$g"); end
    for x in v.arm_calls; println("VA\t$(x[1])\t$(x[2])"); end
    for x in v.cond_calls; println("VC\t$(x[1])\t$(x[2])"); end
    println("THREADS\t$(Threads.nthreads())")
    return 0
end
function run_t1_child()
    cmd = `$(Base.julia_cmd()) --project=$(Base.active_project()) -t 1 $RUN_FILE --mode smoke_t1`
    txt = read(cmd, String)
    m = Dict{String,String}(); lin = Tuple{String,Int,Int}[]; re = Tuple{String,Int}[]; dn = Int[]; th = -1
    ac = Tuple{Int,String}[]; cc = Tuple{Int,String}[]
    for ln in split(txt, '\n')
        f = split(ln, '\t')
        if f[1] == "W"; m[f[2]] = f[3]
        elseif f[1] == "VL"; push!(lin, (String(f[2]), parse(Int, f[3]), parse(Int, f[4])))
        elseif f[1] == "VR"; push!(re, (String(f[2]), parse(Int, f[3])))
        elseif f[1] == "VD"; push!(dn, parse(Int, f[2]))
        elseif f[1] == "VA"; push!(ac, (parse(Int, f[2]), String(f[3])))
        elseif f[1] == "VC"; push!(cc, (parse(Int, f[2]), String(f[3])))
        elseif f[1] == "THREADS"; th = parse(Int, f[2])
        end
    end
    return m, VisitLog(lin, re, dn, ac, cc), th
end

# gs0f / runf are replaced only by NC-S12 (a failing GS-0 must stop before any world is generated).
function main_smoke(; gs0f = gs0, runf = run_experiment)
    MODE[] = :smoke
    mkpath(OUT)
    lines = String[]; say(x) = (push!(lines, x); println(x); flush(stdout))
    say("== S95-2 smoke (synthetic seed $SMOKE_SEED, G = $G_SMOKE, N_POP = $N_POP, re-evaluation g = $G_SMOKE from bank_$(G_SMOKE - 1), N_REEVAL = $N_REEVAL), threads = $(Threads.nthreads()), julia $VERSION")
    say("phenomenal_claim = not_certified")
    gs = Pair{String,Bool}[]
    try
        gs0f(:smoke; say = say); push!(gs, "GS-0" => true)
    catch e
        say("GS-0 FAIL (smoke stopped; no world generated, nothing written): " * sprint(showerror, e))
        rethrow()                                       # (r12) spec §2.3: stop at once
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
        gs1 = integrity_ok(it) && cls_ok && it.n_settle > 0 && it.n_gen0 == 4 * N_POP
        say("GS-1 " * fmt_integrity(it) * " (classifier $cls_ok) -> " * (gs1 ? "PASS" : "FAIL"))
    catch e
        say("GS-1 FAIL (exception): " * sprint(showerror, e))
    end
    push!(gs, "GS-1" => gs1)
    g3 = false; g4 = false; g5 = false
    if ex !== nothing
        try
            fin = all(L -> isfinite(L.audit.maxerr), values(ex.lins)) && all(r -> isfinite(r.audit.maxerr), values(ex.reevals)) &&
                  length(ex.reevals) == 8 && length(ex.lins) == 4 && all(L -> length(L.sums) == G, values(ex.lins))
            # (r13) every audited donor == the frozen core in-place make_donor; the g = G donor also == the deepcopy reference
            dref = SC.make_donor(genv(SMOKE_SEED, G))          # the core deepcopy reference engine
            dn = ex.donors[(SMOKE_SEED, G)]
            donor_same = same_donor(dref, dn) &&
                         all(k -> same_donor(SC.make_donor(genv(k...); buf = SimBuf()), ex.donors[k]), collect(keys(ex.donors)))
            t1 = time()
            m1, f1, th1 = run_t1_child()
            say(@sprintf("  -t 1 child process (threads %d): %d worlds (%.1f s)", th1, length(m1), time() - t1))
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
            gs2 = fin && donor_same && th1 == 1 && Threads.nthreads() == 12 && c01.pass && c02.pass && dl && dr && same_disp && chk.pass && nz
            say(@sprintf("GS-2 4 arms x G=%d and 8 re-evaluations at g=%d valid/finite %s; audited donors (run_donor_audited!, %d) == core in-place make_donor, g %d also == core deepcopy reference %s; -t %d (threaded) vs -t 1 (child) worlds %d vs %d (key set equal %s, count equal %s, differing digests %d); threaded vs single-thread reversed worlds %d vs %d (key set %s, count %s, differing %d; incl. %d donors), lineage digests %s, re-evaluation digests %s; visit logs: threaded dispatch == -t 1 execution %s, forward canonical %s, reversed log == exact 4-axis reversal %s (lineage %d / condition %d / donor %d visits, arm calls %d / condition calls %d reversed), differs from forward %s; shared env / donor / shifts / weights / costs of the 8 conditions and snapshot use verified; NOMUT mutation counts all 0 %s -> %s",
                         G, G, fin, length(ex.donors), G, donor_same, Threads.nthreads(), c01.n1, c01.n2, c01.keys, c01.count, c01.ndiff, c02.n1, c02.n2,
                         c02.keys, c02.count, c02.ndiff, G + 1, dl, dr, same_disp, chk.canon, chk.exact, chk.nlin, chk.nre, chk.nd, chk.narm, chk.ncond, chk.differs,
                         nz, gs2 ? "PASS" : "FAIL"))
        catch e
            say("GS-2 FAIL: " * sprint(showerror, e))
        end
        try; g3 = gs3(ex, say); catch e; say("GS-3 FAIL: " * sprint(showerror, e)); end
        try
            evolved = unique([sp.W for sp in ex.lins[(SMOKE_SEED, "CONT_OFF_MUT")].last_bank])
            Ws = vcat([W_REF_TRACK], evolved[1:min(3, length(evolved))])
            g4 = probe_ncs(SMOKE_SEED, Ws; say = say)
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
        say("== smoke diagnostics (seed $SMOKE_SEED is synthetic; no gate is judged on it)")
        try
            ps = ex.reevals[(SMOKE_SEED, "REEVAL_LIVE")].probe
            say("E2c probe (smoke, descriptive): " * fmt_probe(ps) * " -> lineage " * (lineage_probe_pass(ps) ? "pass" : "fail"))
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
# touched. It is never removed: an existing lock or out/s95_2.out refuses every later start.
const RUN_LOCK = joinpath(OUT, "s95_2.run.lock")
const RUN_OUT = joinpath(OUT, "s95_2.out")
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
    "run=$(shas.run)\nnc=$(shas.nc)\ncore=$(shas.core)\nfreeze_s95_2=$(sha_file(FREEZE_S952))\nfreeze_s95_2_dev=$(sha_file(FREEZE_S952_DEV))\n"

# GS-0 and the lock run outside the try; a GS-0 failure or a refused lock leaves neither the lock nor the output, and the output
# is written only after acquire_run_lock succeeded. lockp / outp / gs0f are replaced only by NC-S12 (temporary directories).
function main_run(; lockp::AbstractString = RUN_LOCK, outp::AbstractString = RUN_OUT, gs0f = gs0)
    lines = String[]; say(x) = (push!(lines, x); println(x); flush(stdout))
    isfile(outp) && error("RUN: $outp exists; the evaluation seeds are consumed once")
    ispath(lockp) && error("RUN: $lockp exists; a run has already started (stopped; report to the user)")
    say("== S95-2 run (evaluation seeds $(EVAL_SEEDS[1])..$(EVAL_SEEDS[end]), G = $G_RUN, N_POP = $N_POP, re-evaluation g = $G_RUN from bank_$(G_RUN - 1), N_REEVAL = $N_REEVAL), threads = $(Threads.nthreads()), julia $VERSION")
    say("phenomenal_claim = not_certified")
    invalid = String[]
    verdict = "INVALID [EXECUTION]"
    obs = Dict{String,String}()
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
        (it.classes[:illegal_zero] == 0 && it.classes[:illegal_bill] == 0 && it.bill_viol == 0 && it.n_settle == it.classes[:normal]) ||
            push!(invalid, "ILLEGAL_BILLING")
        (it.kc_viol == 0 && it.input_viol == 0) || push!(invalid, "AUDIT")
        nomut_zero(ex) || push!(invalid, "NOMUT_MUTATED")
        say("E0 " * fmt_integrity(it))
        # representative determinism: 952001, one thread, the 4 axes reversed (r9)
        t1 = time()
        say("determinism re-run (seed $(DET_SEEDS[1]), single thread, reversed):")
        exr = run_experiment(DET_SEEDS, G_RUN; threaded = false, rev = true, say = say)
        cw = compare_worlds(world_map(ex, DET_SEEDS), world_map(exr, DET_SEEDS))
        dl = all(k -> ex.lins[k].digest == exr.lins[k].digest, collect(keys(exr.lins)))
        dr = all(k -> ex.reevals[k].digest == exr.reevals[k].digest, collect(keys(exr.reevals)))
        chk = check_reversal(visit_log(ex, DET_SEEDS[1]), visit_log(exr, DET_SEEDS[1]), G_RUN)
        say(@sprintf("determinism (seed %d only, single thread, reversed; %.1f s): executed worlds %d vs %d (key set equal %s, count equal %s, differing digests %d; incl. %d donors), lineage digests %s, re-evaluation digests %s; visit logs: forward (threaded dispatch) canonical %s, reversed == exact 4-axis reversal %s (lineage %d / condition %d / donor %d visits), differs %s",
                     DET_SEEDS[1], time() - t1, cw.n1, cw.n2, cw.keys, cw.count, cw.ndiff, G_RUN + 1, dl, dr, chk.canon, chk.exact, chk.nlin,
                     chk.nre, chk.nd, chk.differs))
        (cw.pass && dl && dr && chk.pass && length(exr.lins) == 4 && length(exr.reevals) == 8) || push!(invalid, "DETERMINISM")
        exr = nothing
        gen0_empty = count(s -> ex.lins[(s, "CONT_LIVE_MUT")].sums[1].bank == 0, EVAL_SEEDS)
        say("E1 CONT_LIVE_MUT Gen 0 empty banks: $gen0_empty/16 (collapse at >= 4)")
        live = score_vec(ex, "REEVAL_LIVE")
        e2a = pair_test(live, score_vec(ex, "REEVAL_OFF")); e2b = pair_test(live, score_vec(ex, "REEVAL_YOKED_2D"))
        e3a = pair_test(live, score_vec(ex, "EVOLVED_OFF")); e3b = pair_test(live, score_vec(ex, "EVOLVED_YOKED"))
        e4a = pair_test(live, score_vec(ex, "REEVAL_NOCTL_C4")); e4b = pair_test(live, score_vec(ex, "EVOLVED_NOMUT"))
        e4c = pair_test(live, score_vec(ex, "REEVAL_ZERO_C6"))
        pv = probe_vec(ex); pg = probe_gate(pv)
        for c in REEVALS; say(@sprintf("scores %-16s %s", c, score_vec(ex, c))); end
        say("E2a REEVAL_LIVE > REEVAL_OFF       " * fmt(e2a))
        say("E2b REEVAL_LIVE > REEVAL_YOKED_2D  " * fmt(e2b))
        say("E2c probe: valid $(pg.n_valid)/16, :extinct $(pg.n_extinct)/16 (E2c lineage FAIL, not INVALID), non-extinct shortfall $(pg.n_short)/16 (survival_steps $(pg.n_survival), vision_nonunique $(pg.n_nonunique); INVALID at >= 5), passing $(pg.n_pass)/16 -> " *
            (pg.status === :INSUFFICIENT ? "INVALID [INSUFFICIENT_PROBE_STEPS]" : pg.status ? "PASS" : "FAIL"))
        for (k, s) in enumerate(EVAL_SEEDS)
            ps = pv[k]
            say(@sprintf("    %d %s  -> %s%s", s, fmt_probe(ps), lineage_probe_pass(ps) ? "pass" : "fail",
                         probe_class(ps) === :nonextinct_shortfall ? "  [shortfall: $(probe_cause(ps))]" : ""))
        end
        say("E3a REEVAL_LIVE > EVOLVED_OFF      " * fmt(e3a))
        say("E3b REEVAL_LIVE > EVOLVED_YOKED    " * fmt(e3b))
        say("E4a REEVAL_LIVE > REEVAL_NOCTL_C4  " * fmt(e4a))
        say("E4b REEVAL_LIVE > EVOLVED_NOMUT    " * fmt(e4b))
        say("E4c REEVAL_LIVE > REEVAL_ZERO_C6   " * fmt(e4c))
        say("cost decomposition:")
        cost_decomposition(ex, say)
        jc, ja = joint_counts(e2a.d, e2b.d, [lineage_probe_pass(ps) for ps in pv], e4a.d, e4c.d)
        say("n_joint_causal (same lineage d_E2a > 0, d_E2b > 0, E2c lineage pass) = $jc/16; n_joint_all (and d_E4a > 0, d_E4c > 0) = $ja/16")
        nind = ["$c" => n_ind_of(ex, c) for c in REEVALS]
        verdict = overall_gate(; invalid = invalid, gen0_empty = gen0_empty, probe_live = pg, e2a = e2a.pass, e2b = e2b.pass,
                               e3a = e3a.pass, e3b = e3b.pass, e4a = e4a.pass, e4b = e4b.pass, e4c = e4c.pass, n_ind = nind)
        say("re-evaluated individuals per condition: " * join(["$k $v" for (k, v) in nind], ", "))
        pf(b) = b ? "PASS" : "FAIL"
        obs["E0"] = pf(isempty(invalid)); obs["E1"] = pf(gen0_empty <= MAX_GEN0_COLLAPSE)
        obs["E2a"] = pf(e2a.pass); obs["E2b"] = pf(e2b.pass)
        obs["E2c"] = pg.status === :INSUFFICIENT ? "INVALID" : pf(pg.status); obs["E3a"] = pf(e3a.pass); obs["E3b"] = pf(e3b.pass)
        obs["E4a"] = pf(e4a.pass); obs["E4b"] = pf(e4b.pass); obs["E4c"] = pf(e4c.pass)
        gq, pq, nk = grand_diag(ex)
        t = predictions_toml(); pr = t["predictions"]; sp = t["secondary_predictions"]
        say("== predictions (frozen) vs observed")
        for k in ["E0", "E1", "E2a", "E2b", "E2c", "E3a", "E3b", "E4a", "E4b", "E4c"]
            say(@sprintf("  %-4s predicted %s observed %s -> %s", k, pr[k], obs[k], pr[k] == obs[k] ? "hit" : "MISS"))
        end
        vlabel = first(split(verdict, " ("))
        say("  verdict predicted $(pr["verdict"]) observed $vlabel -> $(pr["verdict"] == vlabel ? "hit" : "MISS")")
        say("  secondary n_joint_causal_min predicted >= $(sp["n_joint_causal_min"]) observed $jc -> $(jc >= sp["n_joint_causal_min"] ? "hit" : "MISS")")
        if gq === nothing
            say("  secondary mean_diag_w_g63_gt_zero predicted $(sp["mean_diag_w_g63_gt_zero"]) observed NA [all_lineages_extinct] -> MISS")
        else
            say("  secondary mean_diag_w_g63_gt_zero predicted $(sp["mean_diag_w_g63_gt_zero"]) observed grand_mean_diag_w_g63 = $(qstr(gq)) over K_alive = $nk (> 0: $(gq > 0); pool $(qstr(pq))) -> $((gq > 0) == sp["mean_diag_w_g63_gt_zero"] ? "hit" : "MISS")")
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
    exit(S952Run.main(ARGS))
end
