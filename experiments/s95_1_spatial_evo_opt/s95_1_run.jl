# S95-1 (P2-1) main run: positive-weight REF14 lineages (4 arms, p_mut = 0.16, N_POP = 24, G = 96), the SporeRegistry, the
# independent re-evaluation snapshots (7 conditions at g_reeval = G), the strengthened 1-bit vision-flip probe (E2c), the
# paired tests and the 7-gate verdict. Spec: discussion/specs/S95-1-draft-spatial-evo-opt.md (r1); predictions:
# predictions.toml (r1); both frozen in experiments/freeze-s95-1.txt. The frozen experiments/s95_0_spatial_2d/s95_0_core.jl
# is included unchanged; its physics, Port, SimBuf, U63, 2400-bit arithmetic, make_env, make_donor, yoked_shift and
# derive_u32 are reused.
#
#   julia -t 12 experiments/s95_1_spatial_evo_opt/s95_1_run.jl --mode smoke    (synthetic seed 959998, G = 4)
#   julia -t 12 experiments/s95_1_spatial_evo_opt/s95_1_run.jl --mode run      (eval seeds 951001..951016, G = 96; after I-R)
#
# Interpretation points fixed here (the spec leaves them open; reviewed at I-R):
#   (r1) slots are 1..N_POP; emit_seq is 1-based per individual (seed, arm, g, slot) and counts settled spores only (a port-
#        boundary deferral redraws the same emit_seq, hence the same (kind, child), at a later step; the deferrals are counted
#        apart in port_deferred_count).
#   (r2) the mutation is drawn after select_spore! (conservative C_req of the parent) and before the port check; the port
#        check is creq_set(n_parent) plus the child's billed count; settlements with billed == n_parent also go through the
#        frozen SC.verify_settlement (S95-0 r2, r3 unchanged).
#   (r3) Gen 0 ledger: the recorded capital is the exact total of the core reference Gen 0 world (ref_fresh); every Gen 0
#        capital (recorded and actual) is also checked against bf(RESERVOIR) directly, |total - RESERVOIR| < 4 eps(RESERVOIR)
#        (S95-0 r4). A germinated world's capital is RESERVOIR + exsum(cell_B). The ledger is verified per generation batch
#        (every individual world of every lineage and re-evaluation) and only the counts and the exact sum are kept.
#   (r4) memory at G = 96: a lineage keeps per-generation summaries, its per-world digests and bank_{G-1}; the registry
#        retires bank_{g-1} once generation g has germinated (consumed ids stay as tombstones, so a second germination of a
#        retired spore is still REG-DOUBLE and an unconsumed retired spore is REG-UNREGISTERED / REG-RETIRED).
#   (r5) re-evaluation spores (g_reeval) are settled and verified but neither registered nor kept (only counted: the score).
#   (r6) the probe-shortfall cause of a lineage: :extinct (no re-evaluation individual), :survival_steps (living heads < 200
#        over all its individuals), else :vision_nonunique.
#   (r7) checkpoint generations: CHECKPOINT_GENS within 0..G-1 plus G-1 (smoke G = 4: g = 0 and 3).
#   (r8) "s_d -> ctl_d" counts the same-direction vision edges (s_E->ctl_E, s_W->ctl_W, s_S->ctl_S, s_N->ctl_N);
#        "b_const -> ctl_d" counts the edges (b_const, ctl_E..ctl_N).
#   (r9) the E2c lineage decisions compare exact rationals of the integer counts (pooled nflip / n, dsum / n; the individual
#        means sum_j (nflip_j / n_j) / |I_contrib|) with 1/4 and 1/5, so a boundary value is never moved by Float64 summation
#        order; the Float64 values are for display only.

module S951Run

using SHA
using Printf
using TOML

include(joinpath(@__DIR__, "..", "s95_0_spatial_2d", "s95_0_core.jl"))
const SC = S950Core
using .S950Core: World, Env, Arm, YokedInput, Circuit, SimBuf, SporeRec, Metrics, U63, CIRCUIT_NOCTL, REF_TRACK, derive_u32,
                 make_env, make_donor, yoked_shift, total, port_give!, validate_circuit, world_digest

const LAB = SC.LAB
const HERE = @__DIR__
const OUT = joinpath(HERE, "out")
const CORE_FILE = joinpath(LAB, "experiments", "s95_0_spatial_2d", "s95_0_core.jl")
const NS = SC.NS
const T_GEN = SC.T_GEN
const RESERVOIR = SC.RESERVOIR
const P_EDGE = SC.P_EDGE
const N_POP = 24
const N_REEVAL = 24
const G_RUN = 96
const G_SMOKE = 4
const P_DEL = 0.08
const P_ADD = 0.08
const PROBE_MIN_STEPS = 200
const PROBE_MIN_VALID = 12
const PROBE_MIN_CONTRIB_IND = 12
const PROBE_MIN_FLIP = 0.25
const PROBE_MIN_DELTA = 0.20
const PROBE_MIN_FLIP_Q = 1 // 4             # the same thresholds as exact rationals (the gate compares exactly, r9)
const PROBE_MIN_DELTA_Q = 1 // 5
const PROBE_MIN_PASS = 12
const MIN_WINS = 12
const N_EVAL = 16
const ALPHA = 0.05
const MAX_GEN0_COLLAPSE = 3
const MAX_CONS_ERR = 1e-9
const NC_COUNT = 18
const CHECKPOINT_GENS = [0, 16, 32, 48, 64, 80, 95]

const ARMS = ["REF14_LIVE_MUT", "REF14_OFF_MUT", "REF14_YOKED_MUT", "REF14_LIVE_NOMUT"]
const MUT3 = ["REF14_LIVE_MUT", "REF14_OFF_MUT", "REF14_YOKED_MUT"]
# arm => (vision, is_mut); every arm is the positive-weight REF14 representation
const ARM_DEF = Dict("REF14_LIVE_MUT" => (:live, true), "REF14_OFF_MUT" => (:off, true),
                     "REF14_YOKED_MUT" => (:yoked, true), "REF14_LIVE_NOMUT" => (:live, false))
const REEVALS = ["REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_NOCTL", "EVOLVED_OFF", "EVOLVED_YOKED", "EVOLVED_NOMUT"]
# condition => (source arm, vision, circuit override (nothing = the spore's own), probe)
const REEVAL_DEF = Dict(
    "REEVAL_LIVE" => ("REF14_LIVE_MUT", :live, nothing, :flip), "REEVAL_OFF" => ("REF14_LIVE_MUT", :off, nothing, :none),
    "REEVAL_YOKED_2D" => ("REF14_LIVE_MUT", :yoked, nothing, :none), "REEVAL_NOCTL" => ("REF14_LIVE_MUT", :live, CIRCUIT_NOCTL, :none),
    "EVOLVED_OFF" => ("REF14_OFF_MUT", :off, nothing, :none), "EVOLVED_YOKED" => ("REF14_YOKED_MUT", :yoked, nothing, :none),
    "EVOLVED_NOMUT" => ("REF14_LIVE_NOMUT", :live, nothing, :none))

# ================================================================ seeds (§2.2)
const EVAL_SEEDS = collect(951001:951016)
const DET_SEEDS = [951001]
const MARGIN_SEEDS = 951017:951024
const RESERVE_SEEDS = 959101:959108
const SMOKE_SEED = 959998
const S950_SEEDS = vcat(collect(950001:950024), collect(959001:959008), [959999])   # S95-0 consumed / unused seeds
const MODE = Ref(:nc)
function seed_guard(mode::Symbol, seed::Integer)
    seed in S950_SEEDS && error("SEED: $seed is an S95-0 seed (never reused)")
    seed in RESERVE_SEEDS && error("SEED: $seed is a reserve test seed (unused)")
    seed in MARGIN_SEEDS && error("SEED: $seed is an unused evaluation margin seed")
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

# ================================================================ circuits: REF14 check and mutation (§3.2)
function validate_rep(c::Circuit)
    validate_circuit(c)
    any(e -> e[3] != 1, c) && error("CIRCUIT: REF14 circuit carries a negative weight")
    return true
end
mut_tag(seed, g, slot, seq) = derive_u32("S95-1:mut", seed, g, slot, seq)
pick_tag(seed, g, slot) = derive_u32("S95-1:pick", seed, g, slot)
reeval_pick_tag(seed, arm_src, g, slot) = derive_u32("S95-1:reeval_pick", seed, arm_src, g, slot)
mut_kind(u::Float64) = u < P_DEL ? :DEL : u < P_DEL + P_ADD ? :ADD : :NONE
# (kind, child, tag); the tag does not depend on the arm (common random numbers across arms).
function mutate(parent::Circuit, is_mut::Bool, seed, g, slot, seq)
    is_mut || return (:NONE, parent, UInt32(0))                    # circuits are never mutated in place
    tag = mut_tag(seed, g, slot, seq)
    cr = SC.Mulberry(Int64(tag)); k = mut_kind(cr())
    if k === :DEL
        n = length(parent); n == 0 && return (:NONE, parent, tag)
        j = 1 + floor(Int, cr() * n); child = copy(parent); deleteat!(child, j)
        return (:DEL, child, tag)
    elseif k === :ADD
        have = Set((a, b) for (a, b, _) in parent)
        rem = [p for p in U63 if !(p in have)]                     # ascending
        isempty(rem) && return (:NONE, parent, tag)                # length(parent) == 63
        j = 1 + floor(Int, cr() * length(rem)); (a, b) = rem[j]
        return (:ADD, sort!(vcat(parent, [(a, b, 1)])), tag)
    end
    return (:NONE, parent, tag)
end

# ================================================================ spores and the registry (§3.2)
struct Spore
    seed::Int                 # owner seed
    arm::String               # owner arm
    gen::Int                  # id: (emitted_gen, parent_slot, emit_seq)
    slot::Int
    seq::Int
    rec::SporeRec
    circuit::Circuit          # the child circuit
    kind::Symbol
    tag::UInt32
    n_parent::Int
end
spore_id(sp::Spore) = (sp.gen, sp.slot, sp.seq)
same_spore(a::Spore, b::Spore) = a.seed == b.seed && a.arm == b.arm && spore_id(a) == spore_id(b) && SC.same_rec(a.rec, b.rec) &&
    a.circuit == b.circuit && a.kind === b.kind && a.tag == b.tag && a.n_parent == b.n_parent
# The same without the owner (GS-3 bank_0 identity across arms).
same_content(a::Spore, b::Spore) = spore_id(a) == spore_id(b) && SC.same_rec(a.rec, b.rec) && a.circuit == b.circuit &&
    a.kind === b.kind && a.tag == b.tag && a.n_parent == b.n_parent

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

# ================================================================ settlement with mutation (§3.2), 2400-bit gate
function verify_settlement_mut(preA, preB, preC, pre_port::NTuple{3,Float64}, w::World, rec::SporeRec, n_parent::Integer, child::Circuit)
    S = rec.S; inS = Set(S); nb4 = w.nb4
    S_ref = SC.select_spore_ref(preC, preB, nb4, n_parent)
    S_ref == S || error("SETTLE-1: the cut $(S) is not the independent lex-min patch $(S_ref)")
    comp = only([c for c in SC.ref_components(preC, nb4) if S[1] in c])
    (all(i -> i in comp, S) && length(comp) >= SC.K_CELLS + SC.K_REM_MIN && SC.ref_connected(nb4, collect(S)) &&
     SC.ref_connected(nb4, setdiff(comp, collect(S)))) || error("SETTLE-2: the patch / remainder is not connected inside one component")
    body_rem = [i for i in 1:NS if preC[i] != 0 && !(i in inS)]
    length(body_rem) >= SC.K_REM_MIN || error("SETTLE-2: remainder < $(SC.K_REM_MIN)")
    for i in body_rem; SC.q_units_fast(preB[i]) == SC.q_units_exact(preB[i]) || error("SETTLE-3: q_units fast != exact at $i"); end
    need = SC.creq_units(n_parent)
    sum(SC.q_units_exact(preB[i]) for i in body_rem) >= need || error("SETTLE-3: body_rem pays < C_req = $need units")
    validate_rep(child)
    rec.billed == length(child) || error("SETTLE-4: billed $(rec.billed) != length(child) $(length(child))")
    need >= rec.billed || error("SETTLE-4: C_req $need < billed $(rec.billed)")
    rec.charged === Float64(rec.billed) * P_EDGE || error("SETTLE-4: charged $(rec.charged)")
    for k in 1:3; rec.cell_B[k] === preB[S[k]] || error("SETTLE-5: carrier $k"); end
    rec.cell_rel == SC.rel_coords(S) || error("SETTLE-5: cell_rel")
    for i in 1:NS
        reinterpret(UInt64, w.A[i]) == reinterpret(UInt64, preA[i]) || error("SETTLE-6: A[$i] changed")
        if i in inS
            (w.C[i] == 0x00 && w.B[i] === 0.0 && preC[i] != 0) || error("SETTLE-6: patch cell $i not cleared")
        else
            w.C[i] == preC[i] || error("SETTLE-6: C[$i] changed")
            (preC[i] != 0 || w.B[i] === preB[i]) || error("SETTLE-6: B[$i] of an empty site changed")
        end
    end
    w.port.inflow === pre_port[3] || error("SETTLE-7: port inflow changed")
    w.port.outflow === pre_port[2] + rec.charged || error("SETTLE-7: outflow")
    expected = SC.bf(Float64(rec.billed) * P_EDGE)
    debit = SC.bf(0.0)
    for i in body_rem
        SC.bf(w.B[i]) >= SC.bf(SC.THETA_EXIST) || error("SETTLE-8: remaining cell $i at $(w.B[i]) < THETA_EXIST")
        SC.sub_d!(SC.add_d!(debit, preB[i]), w.B[i])
    end
    SC.prec_ok(debit, expected)
    debit == expected || error("SETTLE-8: exact debit $(Float64(debit)) != $(Float64(expected))")
    inc = SC.sub_d!(SC.bf(w.port.reservoir), pre_port[1]); SC.prec_ok(inc)
    inc == expected || error("SETTLE-8: port increase $(Float64(inc)) != $(Float64(expected))")
    lhs = SC.exsum(w.A); SC.add!(lhs, SC.exsum(w.B)); SC.add_d!(lhs, w.port.reservoir); SC.add!(lhs, SC.exsum(rec.cell_B))
    rhs = SC.exsum(preA); SC.add!(rhs, SC.exsum(preB)); SC.add_d!(rhs, pre_port[1])
    SC.prec_ok(lhs, rhs)
    lhs == rhs || error("SETTLE-9: total(w_post) + sum(cell_B) != total(w_pre)")
    return :ok
end

# Settlement classes (GS-1): legal zero-edge (n == 0, charged == 0) vs illegal zero charge (n > 0, charged == 0).
settle_class(billed::Integer, charged::Float64) =
    billed == 0 ? (charged === 0.0 ? :legal_zero : :illegal_charge) : (charged == 0.0 ? :illegal_zero : :normal)

# ================================================================ individuals
struct Ind
    seed::Int
    g::Int
    slot::Int
    arm::String               # the owner of the spores it emits (a condition name in a re-evaluation)
    is_mut::Bool
    circuit::Circuit
    vision::Symbol            # :live, :off, :yoked
    yoked::Union{Nothing,YokedInput}
    init::Union{Nothing,Spore}    # nothing = the Gen 0 body
    probe::Symbol             # :none, :flip, :off_nc, :gen0_nc
end
mutable struct Probe
    n::Int                    # |T_unique| of the individual
    nflip::Int                # heads with y_flip != y_orig
    dsum::Int                 # sum of ctl_{d*}(orig) - ctl_{d*}(flip)
    nd::Vector{Int}           # heads per d* = E, W, S, N
end
Probe() = Probe(0, 0, 0, zeros(Int, 4))
struct IndResult
    slot::Int
    steps::Int
    spores::Vector{Spore}                 # empty when keep_spores = false
    n_spores::Int
    deferred::Int                         # port_deferred_count
    maxerr::Float64
    track::Int
    intero_on::Int
    vis_on::NTuple{4,Int}
    probe::Probe
    kc_viol::Int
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
    inp_rec::Vector{NTuple{4,Int}}        # vision bits fed to the circuit (keep = true)
    intero_rec::Vector{Int}
    trace::Vector{String}                 # per-step world digests (trace = true)
    pre_first::String                     # world digest before the first cut (trace = true)
    first_cut::Int                        # step of the first cut (-1 none)
    circuit::Circuit
    init_kind::Symbol                     # kind of the germinated spore (:GEN0 for the Gen 0 body)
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
# (r3) layer 1: the Gen 0 capital against bf(RESERVOIR) directly (not against ref_fresh, which shares the port_take! roundings)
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

vis_off(v::NTuple{4,Int}) = (0, 0, 0, 0)
function settle!(buf::SimBuf, w::World, ind::Ind, n_parent::Int, s::Int, seq::Int; tamper::Symbol = :none, on_settle = nothing)
    S = SC.select_spore!(buf, w, tamper === :creq_lax ? n_parent - 1 : n_parent)
    S === nothing && return (nothing, false)
    kind, child, tag = mutate(ind.circuit, ind.is_mut, ind.seed, ind.g, ind.slot, seq)
    billed = tamper === :bconst_exempt ? count(e -> e[1] != 6, child) : length(child)
    (all(m -> SC.port_exact(w.port.reservoir, m), SC.creq_set(n_parent)) && SC.port_exact(w.port.reservoir, billed)) ||
        return (nothing, true)                                     # deferred: seq is not advanced (same draw later)
    copyto!(buf.preA, w.A); copyto!(buf.preB, w.B); copyto!(buf.preC, w.C)
    pre_port = (w.port.reservoir, w.port.outflow, w.port.inflow)
    cell_B = (w.B[S[1]], w.B[S[2]], w.B[S[3]])
    for i in S; w.C[i] = 0x00; w.B[i] = 0.0; end
    left = billed
    for i in 1:NS
        left == 0 && break
        w.C[i] == 0 && continue
        u = min(buf.q[i], left); left -= u
        w.B[i] -= Float64(u) * P_EDGE
    end
    left == 0 || error("SETTLE-0: $left units left undebited")
    charged = Float64(billed) * P_EDGE
    port_give!(w.port, charged)
    rec = SporeRec(s, S, SC.rel_coords(S), cell_B, billed, charged)
    on_settle === nothing || on_settle(copy(buf.preA), copy(buf.preB), copy(buf.preC), pre_port, deepcopy(w), rec, n_parent, child)
    verify_settlement_mut(buf.preA, buf.preB, buf.preC, pre_port, w, rec, n_parent, child)
    billed == n_parent && SC.verify_settlement(buf.preA, buf.preB, buf.preC, pre_port, w, rec, n_parent)
    return (Spore(ind.seed, ind.arm, ind.g, ind.slot, seq, rec, child, kind, tag, n_parent), false)
end

stream_id(vis::Vector{NTuple{4,Int}}) = bytes2hex(sha256(reinterpret(UInt8, Int64[x for v in vis for x in v])))

# The in-place life of one individual in its own 24x24 world: the arithmetic of SC.run_episode! in the same order, with the
# Gen 0 body or a germinated spore, the mutating settlement, the probe and the input / KC audits.
# keep = false drops the per-step vision / input records; keep_spores = false only counts the spores (re-evaluations).
function live!(buf::SimBuf, env::Env, ind::Ind; trace::Bool = false, keep::Bool = true, keep_spores::Bool = true, obs = nothing,
               tamper::Symbol = :none, on_settle = nothing)
    validate_rep(ind.circuit)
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
    circuit = ind.circuit; n_edges = length(circuit); ctl = buf.ctl
    nb_const = count(e -> e[1] == 6, circuit)
    total0 = total(w); exported = 0.0; maxerr = 0.0; deferred = 0
    m = Metrics(); spores = Spore[]; nsp = 0; seq = 1
    vis_rec = NTuple{4,Int}[]; inp_rec = NTuple{4,Int}[]; intero_rec = Int[]
    pr = Probe(); kc_viol = 0; input_viol = 0
    classes = Dict(:legal_zero => 0, :illegal_zero => 0, :illegal_charge => 0, :normal => 0)
    ctx = SHA.SHA256_CTX(); tr = String[]; pre_first = ""; first_cut = -1
    yid = ind.yoked === nothing ? "" : stream_id(ind.yoked.vis); ysh = ind.yoked === nothing ? -1 : ind.yoked.shift
    steps = 0
    for s in 0:T_GEN-1
        nb = 0
        for i in 1:NS; w.C[i] != 0 && (nb += 1); end
        nb == 0 && break
        cx, cy = SC.torus_centroid(w)
        vis = SC.vision(w.A, cx, cy)
        keep && push!(vis_rec, vis)
        vu = ind.vision === :live ? vis : ind.vision === :off ? (0, 0, 0, 0) : ind.yoked.vis[mod(s + ind.yoked.shift, T_GEN)+1]
        (tamper === :off_leak && ind.vision === :off) && (vu = vis)
        (tamper === :yoked_leak && ind.vision === :yoked) && (vu = vis)
        own_i = SC.intero(w)
        inp = (vu[1], vu[2], vu[3], vu[4], tamper === :intero_swap ? 1 - own_i : own_i)
        # input audit: the 4 vision bits follow the arm rule; s_intero is always the individual's own
        want = ind.vision === :live ? vis : ind.vision === :off ? (0, 0, 0, 0) : ind.yoked.vis[mod(s + ind.yoked.shift, T_GEN)+1]
        ((inp[1], inp[2], inp[3], inp[4]) == want && inp[5] == own_i) || (input_viol += 1)
        keep && (push!(inp_rec, (inp[1], inp[2], inp[3], inp[4])); push!(intero_rec, own_i))
        c = SC.eval_circuit!(buf.x, circuit, inp)
        if ind.probe === :flip || ind.probe === :gen0_nc
            if inp[1] + inp[2] + inp[3] + inp[4] == 1                    # T_unique: exactly one direction d* on
                d = findfirst(k -> inp[k] == 1, 1:4)
                fi = ntuple(k -> k == d ? 0 : inp[k], 5)                  # s_{d*}: 1 -> 0, the state is not advanced
                cf = SC.eval_circuit!(buf.x, circuit, fi)
                pr.n += 1; pr.nd[d] += 1; cf != c && (pr.nflip += 1); pr.dsum += c[d] - cf[d]
            end
        elseif ind.probe === :off_nc
            if vis[1] + vis[2] + vis[3] + vis[4] == 1                     # T_unique from the own vision before the block
                d = findfirst(k -> vis[k] == 1, 1:4)
                fv = ntuple(k -> k == d ? 0 : vis[k], 4)
                blk = tamper === :block_leak ? identity : vis_off
                b0 = blk(vis); b1 = blk(fv)
                y0 = SC.eval_circuit!(buf.x, circuit, (b0..., own_i))
                y1 = SC.eval_circuit!(buf.x, circuit, (b1..., own_i))
                pr.n += 1; pr.nd[d] += 1; y1 != y0 && (pr.nflip += 1); pr.dsum += y0[d] - y1[d]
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
        # KC audit: the upkeep paid this step is min(KC_LIFE n_edges, body B) over every edge (b_const included)
        r0 = w.port.reservoir; sb = 0.0
        for i in 1:NS; w.C[i] != 0 && (sb += w.B[i]); end
        SC.kc_upkeep!(w, tamper === :kc_exempt ? n_edges - nb_const : n_edges)
        abs((w.port.reservoir - r0) - (sb > 0.0 ? min(SC.KC_LIFE * n_edges, sb) : 0.0)) <= 1e-10 || (kc_viol += 1)
        if tamper === :flip_bit && s == 100
            w.A[1] = reinterpret(Float64, reinterpret(UInt64, w.A[1]) ⊻ UInt64(1))
        end
        sp = nothing
        if any(!=(0x00), w.C)
            if trace && first_cut < 0
                hdr = world_digest(w)
            end
            # :port_defer_once (NC-S13): the reservoir is set to 2^53 for the first settlement that reaches the port check, so
            # port_exact fails there and settle! defers; the deferral leaves w unchanged and the reservoir is put back.
            pd = tamper === :port_defer_once && deferred == 0; r_keep = w.port.reservoir
            pd && (w.port.reservoir = 2.0^53)
            sp, dfr = settle!(buf, w, ind, n_edges, s, seq; tamper = tamper in (:creq_lax, :bconst_exempt) ? tamper : :none,
                              on_settle = on_settle)
            if pd
                sp === nothing || error("PORT-DEFER: a settlement passed the port check at reservoir 2^53")
                w.port.reservoir = r_keep
            end
            dfr && (deferred += 1)
            if sp !== nothing
                keep_spores && push!(spores, sp); nsp += 1; seq += 1
                exported += sp.rec.cell_B[1]; exported += sp.rec.cell_B[2]; exported += sp.rec.cell_B[3]
                classes[settle_class(sp.rec.billed, sp.rec.charged)] += 1
                if trace && first_cut < 0
                    first_cut = s; pre_first = hdr
                end
            end
        end
        err = abs(total(w) + exported - total0); maxerr = max(maxerr, err)
        err < MAX_CONS_ERR || error("CONSERVATION: |total + exported - total0| = $err at step $s ($(ind.arm) g $(ind.g) slot $(ind.slot))")
        SC.metrics_post!(m, w)
        SHA.update!(ctx, reinterpret(UInt8, [Int64(s), Int64.(inp)..., Int64.(out)..., Int64(w.t), Int64(w.born), Int64(w.died)]))
        SHA.update!(ctx, reinterpret(UInt8, [w.port.reservoir, w.port.inflow, w.port.outflow, total(w)]))
        if sp !== nothing
            SHA.update!(ctx, reinterpret(UInt8, [Int64(sp.rec.step), Int64.(sp.rec.S)..., Int64(sp.rec.billed), Int64(sp.seq)]))
            SHA.update!(ctx, reinterpret(UInt8, [sp.rec.cell_B..., sp.rec.charged]))
            SHA.update!(ctx, reinterpret(UInt8, Int64[x for e in sp.circuit for x in e]))
        end
        trace && push!(tr, world_digest(w))
        obs === nothing || obs(s, w, inp, out, sp === nothing ? nothing : sp.rec)
    end
    SHA.update!(ctx, codeunits(world_digest(w)))
    SHA.update!(ctx, reinterpret(UInt8, Int64[pr.n, pr.nflip, pr.dsum, pr.nd...]))
    return IndResult(ind.slot, steps, spores, nsp, deferred, maxerr, m.track, m.intero_on, m.vis_on, pr, kc_viol, input_viol, classes,
                     led, ind.init === nothing ? nothing : ind.init.rec.cell_B, env.dirs, env.g, yid, ysh, bytes2hex(SHA.digest!(ctx)),
                     vis_rec, inp_rec, intero_rec, tr, pre_first, first_cut, circuit,
                     ind.init === nothing ? :GEN0 : ind.init.kind)
end

# ================================================================ ledger (§3.2), two layers
struct LedgerEntry
    what::String
    cell_B::Union{Nothing,NTuple{3,Float64}}
    gen0::Union{Nothing,NTuple{4,Int}}
    expected::BigFloat
    actual::BigFloat
end
ledger_entry(what, r::IndResult) = LedgerEntry(what, r.cap, r.dirs, r.ledger[1], r.ledger[2])
# Layer 1: every Gen 0 capital (recorded and actual) against bf(RESERVOIR). Layer 2: every recorded capital recomputed
# independently (Gen 0: exact total of the core ref_fresh world; germinated: bf(RESERVOIR) + exsum(cell_B)) and every
# actual initial world total equal to it. Returns (n, exact sum).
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
    input_viol::Int
    ledger_n::Int
    ledger_sum::BigFloat
    ledger_err::String
end
WorldAudit() = WorldAudit(0, 0, 0.0, 0.0, Dict(:legal_zero => 0, :illegal_zero => 0, :illegal_charge => 0, :normal => 0), 0, 0, 0, 0,
                          SC.bf(0.0), "")
function audit_add!(a::WorldAudit, what::AbstractString, inds::Vector{IndResult})
    isempty(inds) && return a
    for r in inds
        a.n_worlds += 1; a.maxerr = max(a.maxerr, r.maxerr); a.n_settle += r.n_spores
        a.kc_viol += r.kc_viol; a.input_viol += r.input_viol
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

# ================================================================ lineages (§3.2, §3.3)
struct GenSummary
    g::Int
    n_ind::Int
    bank::Int
    spores_paid::Int
    deferred::Int             # port_deferred_count
    trials::Int               # mutation draws settled (emit_seq units; 0 for NOMUT)
    paid_del::Int
    paid_add::Int
    germ_mut::Int             # germinated individuals whose spore was DEL / ADD (g >= 1)
    mean_edges::Float64       # NaN when n_ind == 0
    bconst::Float64           # mean number of b_const -> ctl_{E,W,S,N} edges
    sd::Float64               # mean number of s_d -> ctl_d edges
    sd_hold::Float64          # fraction holding >= 1 s_d -> ctl_d edge
    vis_edge::Float64         # fraction holding >= 1 edge out of s_E..s_N
    retract::Float64          # fraction holding >= 1 edge into ctl_retract
    track::Float64            # centroid_track_rate = track heads / (n_ind T_GEN)
    steps::Float64
    intero::Float64           # s_intero == 1 over living heads
end
n_bconst(c::Circuit) = count(e -> e[1] == 6 && 10 <= e[2] <= 13, c)
n_sd(c::Circuit) = count(e -> 1 <= e[1] <= 4 && e[2] == 9 + e[1], c)
function summarize(g::Int, res::Vector{IndResult}, bank::Vector{Spore}, is_mut::Bool)
    n = length(res)
    mean_(f) = n == 0 ? NaN : sum(f(r) for r in res) / n
    st = sum((r.steps for r in res); init = 0)
    return GenSummary(g, n, length(bank), sum((r.n_spores for r in res); init = 0), sum((r.deferred for r in res); init = 0),
                      is_mut ? length(bank) : 0, count(sp -> sp.kind === :DEL, bank), count(sp -> sp.kind === :ADD, bank),
                      count(r -> r.init_kind === :DEL || r.init_kind === :ADD, res),
                      mean_(r -> length(r.circuit)), mean_(r -> n_bconst(r.circuit)), mean_(r -> n_sd(r.circuit)),
                      mean_(r -> n_sd(r.circuit) > 0 ? 1.0 : 0.0), mean_(r -> any(e -> e[1] <= 4, r.circuit) ? 1.0 : 0.0),
                      mean_(r -> any(e -> e[2] == 14, r.circuit) ? 1.0 : 0.0), n == 0 ? NaN : sum(r.track for r in res) / (n * T_GEN),
                      mean_(r -> r.steps), st == 0 ? NaN : sum(r.intero_on for r in res) / st)
end
empty_summary(g) = GenSummary(g, 0, 0, 0, 0, 0, 0, 0, 0, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN)

struct Lineage
    seed::Int
    arm::String
    sums::Vector{GenSummary}              # g = 0..G-1 at index g + 1
    gen0::Vector{IndResult}               # the Gen 0 individuals (keep0 only)
    bank0::Vector{Spore}                  # bank_0 (keep0 only)
    last_bank::Vector{Spore}              # bank_{G-1}
    worlds::Vector{Pair{String,String}}   # per-world key => result digest
    audit::WorldAudit
    cors_own::Vector{Float64}             # YOKED arm: corr(fed vision, own vision) at g = 0 and G - 1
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

function run_lineage(seed::Int, arm::String, G::Int, donors, reg::Registry; buf::SimBuf = SimBuf(), slot_rev::Bool = false,
                     keep0::Bool = false)
    vmode, is_mut = ARM_DEF[arm]
    sums = GenSummary[]; worlds = Pair{String,String}[]; au = WorldAudit(); cors = Float64[]
    ctx = SHA.SHA256_CTX(); bank = Spore[]; gen0 = IndResult[]; bank0 = Spore[]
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
        res = Vector{IndResult}(undef, length(starts))
        order = slot_rev ? reverse(1:length(starts)) : (1:length(starts))
        keepv = vmode === :yoked && (g == 0 || g == G - 1)
        for j in order
            slot, sp = starts[j]
            circ = sp === nothing ? copy(CIRCUIT_NOCTL) : sp.circuit
            yk = vmode === :yoked ? yoked_of(donors, seed, g, slot) : nothing
            ind = Ind(seed, g, slot, arm, is_mut, circ, vmode, yk, sp, :none)
            res[j] = live!(buf, env, ind; trace = keep0 && g == 0, keep = keepv)
        end
        nb = sort!(Spore[sp for r in res for sp in r.spores]; by = spore_id)
        for sp in nb; register!(reg, sp); end
        audit_add!(au, "($seed, $arm, g $g)", res)
        keepv && append!(cors, yoked_cors(res))
        for r in res
            push!(worlds, "L $seed $arm $g $(r.slot)" => r.digest); SHA.update!(ctx, codeunits(r.digest))
        end
        SHA.update!(ctx, reinterpret(UInt8, Int64[x for sp in nb for x in spore_id(sp)]))
        push!(sums, summarize(g, res, nb, is_mut))
        if keep0 && g == 0
            gen0 = res; bank0 = nb
        end
        bank = nb
    end
    return Lineage(seed, arm, sums, gen0, bank0, bank, worlds, au, cors, bytes2hex(SHA.digest!(ctx)))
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
    # the expectation is a deep copy: an in-place change of a presented sp.circuit never reaches it (I-R r1 P2)
    return snap, SnapExpect(seed, arm, G, length(bank), exl, deepcopy(snap))
end
# P2: the source arm a condition requires (an explicit table, cross-checked against REEVAL_DEF).
function expected_arm_src(cond::AbstractString)
    cond in ("REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_NOCTL") && return "REF14_LIVE_MUT"
    cond == "EVOLVED_OFF" && return "REF14_OFF_MUT"
    cond == "EVOLVED_YOKED" && return "REF14_YOKED_MUT"
    cond == "EVOLVED_NOMUT" && return "REF14_LIVE_NOMUT"
    error("REEVAL-SRC: unknown condition $cond")
end
# The run_reeval entry check: the snapshot handed in is exactly the one make_snapshot fixed for (seed, expected_arm_src(cond)).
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

# ================================================================ the E2c probe (§4.2)
struct ProbeStat
    n::Int                    # |T_unique(k)|
    nd::NTuple{4,Int}         # (n_E, n_W, n_S, n_N)
    n_contrib::Int            # individuals with >= 1 head in T_unique
    n_ind::Int
    steps::Int                # living heads over all individuals
    flip_pooled::Float64      # NaN when n == 0 (NA [zero_unique_steps])
    delta_pooled::Float64
    flip_ind::Float64         # mean over contributing individuals
    delta_ind::Float64
    q::Union{Nothing,NTuple{4,Rational{BigInt}}}   # exact (flip_pooled, delta_pooled, flip_ind, delta_ind); nothing when n == 0
end
function probe_stat_from(ps::Vector{Probe}, n_ind::Int, steps::Int)
    n = sum((p.n for p in ps); init = 0)
    nd = ntuple(d -> sum((p.nd[d] for p in ps); init = 0), 4)
    con = [p for p in ps if p.n >= 1]
    n == 0 && return ProbeStat(0, nd, 0, n_ind, steps, NaN, NaN, NaN, NaN, nothing)
    fq = big(sum(p.nflip for p in ps)) // n; dq = big(sum(p.dsum for p in ps)) // n
    fiq = sum(big(p.nflip) // p.n for p in con) / length(con); diq = sum(big(p.dsum) // p.n for p in con) / length(con)
    return ProbeStat(n, nd, length(con), n_ind, steps, Float64(fq), Float64(dq), Float64(fiq), Float64(diq), (fq, dq, fiq, diq))
end
probe_stat(inds::Vector{IndResult}) =
    probe_stat_from([r.probe for r in inds], length(inds), sum((r.steps for r in inds); init = 0))
probe_valid(ps::ProbeStat) = ps.n >= PROBE_MIN_STEPS
lineage_probe_pass(ps::ProbeStat) = ps.n > 0 && ps.q !== nothing && ps.n >= PROBE_MIN_STEPS && ps.n_contrib >= PROBE_MIN_CONTRIB_IND &&
    ps.q[1] >= PROBE_MIN_FLIP_Q && ps.q[2] >= PROBE_MIN_DELTA_Q &&      # pooled
    ps.q[3] >= PROBE_MIN_FLIP_Q && ps.q[4] >= PROBE_MIN_DELTA_Q         # individual means (a split fails)
# (:INSUFFICIENT, n_valid, n_pass) or (true / false, n_valid, n_pass).
function probe_gate(stats::Vector{ProbeStat})
    n_valid = count(probe_valid, stats)
    n_pass = count(lineage_probe_pass, stats)
    n_valid < PROBE_MIN_VALID && return (:INSUFFICIENT, n_valid, n_pass)
    return (n_pass >= PROBE_MIN_PASS, n_valid, n_pass)
end
function probe_cause(ps::ProbeStat)
    ps.n_ind == 0 && return :extinct
    ps.steps < PROBE_MIN_STEPS && return :survival_steps
    return :vision_nonunique
end
function fmt_probe(ps::ProbeStat)
    ps.n == 0 && return @sprintf("|T_unique| %5d  E/W/S/N %d/%d/%d/%d  contrib %2d/%2d  NA [zero_unique_steps]", ps.n, ps.nd..., ps.n_contrib, ps.n_ind)
    return @sprintf("|T_unique| %5d  E/W/S/N %d/%d/%d/%d  contrib %2d/%2d  pooled flip %.3f delta %+.3f  ind-mean flip %.3f delta %+.3f",
                    ps.n, ps.nd..., ps.n_contrib, ps.n_ind, ps.flip_pooled, ps.delta_pooled, ps.flip_ind, ps.delta_ind)
end
# NC-S5 / NC-S6 verdict of a probe negative control.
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
    digest::String
end
# Every condition of seed runs in the shared environment make_env(seed, G), the donor stream V_donor(seed, G) and the
# per-slot shift yoked_shift(seed, G, slot).
function run_reeval(seed::Int, cond::String, snap::Vector{SnapEntry}, book::Dict{Tuple{Int,String},SnapExpect}, G::Int, donors;
                    buf::SimBuf = SimBuf(), slot_rev::Bool = false, tamper::Symbol = :none)
    verify_reeval_entry(seed, cond, snap, book, G)
    arm_src, vmode, circ_over, probe = REEVAL_DEF[cond]
    env = genv(seed, G)
    used = Spore[e.sp for e in snap]
    res = Vector{IndResult}(undef, length(snap))
    order = slot_rev ? reverse(1:length(snap)) : (1:length(snap))
    for k in order
        e = snap[k]
        circ = circ_over === nothing ? e.sp.circuit : copy(circ_over)
        yk = vmode === :yoked ? yoked_of(donors, seed, G, e.slot) : nothing
        ind = Ind(seed, G, e.slot, cond, false, circ, vmode, yk, e.sp, probe)
        res[k] = live!(buf, env, ind; keep = vmode === :yoked, keep_spores = false, tamper = tamper)
    end
    au = WorldAudit(); audit_add!(au, "($seed, $cond, g $G)", res)
    worlds = ["R $seed $cond $(r.slot)" => r.digest for r in res]
    ctx = SHA.SHA256_CTX()
    for r in res; SHA.update!(ctx, codeunits(r.digest)); end
    return ReevalResult(cond, seed, G, res, used, sum((r.n_spores for r in res); init = 0), probe_stat(res), worlds, au,
                        vmode === :yoked ? yoked_cors(res) : Float64[], bytes2hex(SHA.digest!(ctx)))
end
# All 7 conditions of a seed used the same environment, donor stream and per-slot shifts.
function verify_shared_env(rs::Vector{ReevalResult}, seed::Int, G::Int, donors)
    dirs = SC.patch_dirs(seed, G); did = stream_id(donors[(seed, G)].vis_rec)
    for r in rs
        (r.seed == seed && r.g == G) || error("SHARED-ENV: $(r.cond) is of ($(r.seed), g $(r.g))")
        for x in r.inds
            (x.env_g == G && x.dirs == dirs) || error("SHARED-ENV: $(r.cond) slot $(x.slot) ran in another environment")
            if REEVAL_DEF[r.cond][2] === :yoked
                (x.yoke_id == did && x.yshift == yoked_shift(seed, G, x.slot)) ||
                    error("SHARED-ENV: $(r.cond) slot $(x.slot) was fed another donor stream / shift")
            else
                (x.yoke_id == "" && x.yshift == -1) || error("SHARED-ENV: $(r.cond) slot $(x.slot) was fed a donor stream")
            end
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
# n_joint_all = the same and d_E4a(k) > 0.
function joint_counts(d2a::Vector{Float64}, d2b::Vector{Float64}, pc::Vector{Bool}, d4a::Vector{Float64})
    jc = [d2a[k] > 0 && d2b[k] > 0 && pc[k] for k in 1:length(pc)]
    return (count(jc), count(k -> jc[k] && d4a[k] > 0, 1:length(pc)))
end

# The overall verdict (§4.3), strict priority: INVALID > HOLD_GEN0_COLLAPSE > PHASE2_SPATIAL_PASS >
# STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] > STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] > HOLD_NO_SPATIAL_GAIN.
function overall_gate(; invalid::Vector{String}, gen0_empty::Int, probe_live, e2a::Bool, e2b::Bool, e3a::Bool, e3b::Bool,
                      e4a::Bool, e4b::Bool, n_ind::Vector{Pair{String,Int}} = Pair{String,Int}[])
    inv = copy(invalid)
    probe_live[1] === :INSUFFICIENT && push!(inv, "INSUFFICIENT_PROBE_STEPS")
    isempty(inv) || return "INVALID [" * join(inv, ", ") * "]"
    gen0_empty > MAX_GEN0_COLLAPSE && return "HOLD_GEN0_COLLAPSE"
    e2c = probe_live[1] === true
    (e2a && e2b && e2c) || return "HOLD_NO_SPATIAL_GAIN"
    nstr = isempty(n_ind) ? "" : "; re-evaluated individuals " * join(["$k=$v" for (k, v) in n_ind], ", ")
    failed(ps) = join([n for (n, ok) in ps if !ok], "+")
    if e3a && e3b
        (e4a && e4b) && return "PHASE2_SPATIAL_PASS"
        return "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: $(failed(["E4a" => e4a, "E4b" => e4b]))$nstr)"
    end
    return "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] (failed: $(failed(["E3a" => e3a, "E3b" => e3b]))$nstr)"
end

# ================================================================ GS-0 checks (freeze, unchanged_refs, params, NC record, fingerprint)
sha_file(p) = bytes2hex(open(sha256, p))
relsha(rel) = sha_file(joinpath(LAB, rel))
const FREEZE_S951 = joinpath(LAB, "experiments", "freeze-s95-1.txt")
const FREEZE_S950 = joinpath(LAB, "experiments", "freeze-s95-0.txt")
const FREEZE_S950_DEV = joinpath(LAB, "experiments", "freeze-s95-0-dev.txt")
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
# The required path sets of the 3 freeze files (spec §5 GS-0); check_entries compares Set(paths) exactly (I-R r1 P3-2a).
const FREEZE_S951_PATHS = Set(["experiments/s95_1_spatial_evo_opt/predictions.toml", "discussion/specs/S95-1-draft-spatial-evo-opt.md"])
const FREEZE_S950_DEV_PATHS = Set(["experiments/s95_0_spatial_2d/" * f for f in
    ("s95_0_core.jl", "dev_check.jl", "dev_predictions.toml", "port_mapping_contract.toml", "species_aue_2d.toml")])
const FREEZE_S950_PATHS = Set(["experiments/s95_0_spatial_2d/predictions.toml", "discussion/specs/S95-0-draft-spatial-2d.md"])
function check_entries(es::Vector{Tuple{String,String}}, n::Int, what::String; shaf = relsha, paths = nothing)
    length(es) == n || error("FREEZE: $what has $(length(es)) entries, expected $n")
    length(unique(last.(es))) == n || error("FREEZE: $what lists a file twice")
    (paths === nothing || Set(last.(es)) == paths) ||
        error("FREEZE: $what path set differs from the required one (extra: $(join(sort(collect(setdiff(Set(last.(es)), paths))), ", ")))")
    for (h, rel) in es
        length(h) == 64 || error("FREEZE: $what: $rel sha is not 64 hex")
        shaf(rel) == h || error("FREEZE: $what: $rel sha mismatch")
    end
    return n
end
predictions_toml() = TOML.parsefile(joinpath(HERE, "predictions.toml"))
function unchanged_refs()
    t = predictions_toml()
    return [(String(v), String(k)) for (k, v) in sort(collect(t["unchanged_refs"]); by = first)]
end
# The constants of this script against predictions.toml [params] / [gates] / [seeds] / [arms].
function check_params(t = predictions_toml())
    p = t["params"]; q = t["gates"]; s = t["seeds"]; a = t["arms"]
    eq(k, x, y) = x == y || error("PARAMS: $k = $y in predictions.toml, $x in the script")
    eq("G", G_RUN, p["G"]); eq("T_GEN", T_GEN, p["T_GEN"]); eq("N_POP", N_POP, p["N_POP"]); eq("N_REEVAL", N_REEVAL, p["N_REEVAL"])
    eq("REEVAL_GEN", G_RUN, p["REEVAL_GEN"]); eq("SMOKE_G", G_SMOKE, p["SMOKE_G"]); eq("SMOKE_REEVAL_GEN", G_SMOKE, p["SMOKE_REEVAL_GEN"])
    eq("P_DEL", P_DEL, p["P_DEL"]); eq("P_ADD", P_ADD, p["P_ADD"]); eq("P_MUT", P_DEL + P_ADD, p["P_MUT"])
    isapprox(1.0 - P_DEL - P_ADD, p["P_NONE"]; atol = 1e-12) || error("PARAMS: P_NONE")
    eq("REP", "REF14", p["REP"]); eq("NU63", SC.NU63, p["NU63"]); eq("NU63 (U63)", length(U63), p["NU63"])
    eq("INIT_EDGES", length(CIRCUIT_NOCTL), p["INIT_EDGES"]); eq("RESERVOIR", RESERVOIR, p["RESERVOIR"])
    eq("T_SEG", SC.T_SEG, p["T_SEG"]); eq("T_MOVE", SC.T_MOVE, p["T_MOVE"]); eq("PATCH_SRC_SCALE", SC.PATCH_SRC_SCALE, p["PATCH_SRC_SCALE"])
    eq("INIT_OFFSET", SC.INIT_OFFSET, p["INIT_OFFSET"]); eq("R_SENSE", SC.R_SENSE, p["R_SENSE"])
    eq("INTERO_THETA_A", SC.INTERO_THETA_A, p["INTERO_THETA_A"]); eq("KC_LIFE", SC.KC_LIFE, p["KC_LIFE"]); eq("P_EDGE", P_EDGE, p["P_EDGE"])
    eq("K_CELLS", SC.K_CELLS, p["K_CELLS"]); eq("K_REM_MIN", SC.K_REM_MIN, p["K_REM_MIN"]); eq("BIGPREC", SC.BIGPREC, p["BIGPREC"])
    eq("YOKED_SHIFT_MIN", 250, p["YOKED_SHIFT_MIN"]); eq("YOKED_SHIFT_SPAN", 501, p["YOKED_SHIFT_SPAN"])
    eq("TRACK_CHEB", SC.TRACK_CHEB, p["TRACK_CHEB"]); eq("CHECKPOINT_GENS", CHECKPOINT_GENS, p["CHECKPOINT_GENS"])
    eq("max_gen0_collapse", MAX_GEN0_COLLAPSE, q["max_gen0_collapse"]); eq("min_wins", MIN_WINS, q["min_wins"])
    eq("n_eval", N_EVAL, q["n_eval"]); eq("wilcoxon_alpha", ALPHA, q["wilcoxon_alpha"]); eq("min_median_diff", 0.0, q["min_median_diff_strict_gt"])
    eq("probe_min_steps", PROBE_MIN_STEPS, q["probe_min_steps"]); eq("probe_min_valid_lineages", PROBE_MIN_VALID, q["probe_min_valid_lineages"])
    eq("probe_min_contrib_ind", PROBE_MIN_CONTRIB_IND, q["probe_min_contrib_ind"]); eq("probe_min_flip_rate", PROBE_MIN_FLIP, q["probe_min_flip_rate"])
    eq("probe_min_delta_dir", PROBE_MIN_DELTA, q["probe_min_delta_dir"])
    eq("probe_min_flip_rate (exact)", Float64(PROBE_MIN_FLIP_Q), q["probe_min_flip_rate"])
    eq("probe_min_delta_dir (exact)", Float64(PROBE_MIN_DELTA_Q), q["probe_min_delta_dir"]); eq("probe_both", true, q["probe_require_both_pooled_and_ind_mean"])
    eq("probe_min_pass_lineages", PROBE_MIN_PASS, q["probe_min_pass_lineages"]); eq("nc_count", NC_COUNT, q["nc_count"])
    eq("max_cons_err_per_world", MAX_CONS_ERR, q["max_cons_err_per_world"])
    eq("eval_seeds", EVAL_SEEDS, s["eval_seeds"]); eq("eval_margin_unused", collect(MARGIN_SEEDS), s["eval_margin_unused"])
    eq("det_rep_seeds", DET_SEEDS, s["det_rep_seeds"]); eq("smoke_synthetic_seed", SMOKE_SEED, s["smoke_synthetic_seed"])
    eq("reserve_test_seeds_unused", collect(RESERVE_SEEDS), s["reserve_test_seeds_unused"])
    eq("arms", ARMS, a["names"]); eq("reeval_names", REEVALS, a["reeval_names"])
    return true
end
script_shas() = (run = sha_file(joinpath(HERE, "s95_1_run.jl")), nc = sha_file(joinpath(HERE, "neg_controls.jl")), core = sha_file(CORE_FILE))
function check_nc_record(text::AbstractString, shas)
    occursin(r"(?m)^verdict = ALL_18_NC_PASS$", text) || error("NC-RECORD: verdict is not ALL_18_NC_PASS")
    # exactly one verdict line, and no NC_FAIL anywhere (I-R r1 P3-2b: a contradicting extra verdict is refused)
    nv = count(_ -> true, eachmatch(r"(?m)^[ \t]*verdict[ \t]*=", text))
    nv == 1 || error("NC-RECORD: $nv verdict lines (exactly 1 required)")
    occursin("NC_FAIL", text) && error("NC-RECORD: the record contains NC_FAIL")
    # each of NC-S1..NC-S18 has exactly one PASS line, and there are no other NC result lines
    for k in 1:NC_COUNT
        n = count(_ -> true, eachmatch(Regex("(?m)^NC-S$k +PASS : "), text))
        n == 1 || error("NC-RECORD: NC-S$k has $n PASS lines (exactly 1 required)")
    end
    nall = count(_ -> true, eachmatch(r"(?m)^NC-S\d+ +(PASS|FAIL) : ", text))
    nall == NC_COUNT || error("NC-RECORD: $nall NC result lines (exactly 18 required)")
    m = match(r"(?m)^script_sha256 run=([0-9a-f]{64}) nc=([0-9a-f]{64}) core=([0-9a-f]{64})$", text)
    m === nothing && error("NC-RECORD: no script_sha256 line")
    (m.captures[1] == shas.run && m.captures[2] == shas.nc && m.captures[3] == shas.core) ||
        error("NC-RECORD: script_sha256 differs from the scripts on disk")
    return true
end
freeze_shas() = (s951 = sha_file(FREEZE_S951), s950 = sha_file(FREEZE_S950), s950dev = sha_file(FREEZE_S950_DEV))
function fingerprint_text(shas, fz, smoke_sha::String, gs::Vector{Pair{String,Bool}})
    return "run=$(shas.run)\nnc=$(shas.nc)\ncore=$(shas.core)\nfreeze_s95_1=$(fz.s951)\nfreeze_s95_0=$(fz.s950)\n" *
           "freeze_s95_0_dev=$(fz.s950dev)\nsmoke_out=$smoke_sha\n" *
           "gs=" * join(["$(k):$(v ? "PASS" : "FAIL")" for (k, v) in gs], ",") * "\n"
end
function check_fingerprint(text::AbstractString, shas, fz, smoke_sha::String)
    kv = Dict{String,String}()
    for ln in split(text, '\n'); isempty(ln) && continue; k, v = split(ln, '='; limit = 2); kv[k] = v; end
    get(kv, "run", "") == shas.run || error("FINGERPRINT: run sha")
    get(kv, "nc", "") == shas.nc || error("FINGERPRINT: nc sha")
    get(kv, "core", "") == shas.core || error("FINGERPRINT: core sha")
    get(kv, "freeze_s95_1", "") == fz.s951 || error("FINGERPRINT: freeze-s95-1 sha")
    get(kv, "freeze_s95_0", "") == fz.s950 || error("FINGERPRINT: freeze-s95-0 sha")
    get(kv, "freeze_s95_0_dev", "") == fz.s950dev || error("FINGERPRINT: freeze-s95-0-dev sha")
    get(kv, "smoke_out", "") == smoke_sha || error("FINGERPRINT: smoke.out sha")
    get(kv, "gs", "") == join(["GS-$k:PASS" for k in 0:5], ",") || error("FINGERPRINT: GS-0..GS-5 not all PASS")
    return true
end
function gs0(mode::Symbol; say = println)
    n1 = check_entries(parse_freeze(FREEZE_S951), 2, "freeze-s95-1.txt"; paths = FREEZE_S951_PATHS)
    n2 = check_entries(parse_freeze(FREEZE_S950_DEV), 5, "freeze-s95-0-dev.txt"; paths = FREEZE_S950_DEV_PATHS)
    n3 = check_entries(parse_freeze(FREEZE_S950), 2, "freeze-s95-0.txt"; paths = FREEZE_S950_PATHS)
    n4 = check_entries(unchanged_refs(), 9, "[unchanged_refs]")
    check_params()
    shas = script_shas()
    ncp = joinpath(OUT, "neg_controls.out")
    isfile(ncp) || error("NC-RECORD: out/neg_controls.out missing")
    check_nc_record(read(ncp, String), shas)
    say(@sprintf("GS-0 freeze-s95-1 %d/2 OK, freeze-s95-0-dev %d/5 OK, freeze-s95-0 %d/2 OK, [unchanged_refs] %d/9 OK, [params]/[gates]/[seeds]/[arms] match the script, neg_controls.out ALL_18_NC_PASS (18 lines, each once) with matching script_sha256",
                 n1, n2, n3, n4))
    if mode === :run
        fp = joinpath(OUT, "smoke.fingerprint"); so = joinpath(OUT, "smoke.out")
        (isfile(fp) && isfile(so)) || error("FINGERPRINT: out/smoke.fingerprint or out/smoke.out missing")
        check_fingerprint(read(fp, String), shas, freeze_shas(), sha_file(so))
        say("GS-0 smoke.fingerprint matches (scripts, 3 freeze files, smoke.out, GS-0..GS-5 PASS)")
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
end
function make_donors(seeds, G; threaded = true)
    keys_ = [(s, g) for s in seeds for g in 0:G]
    res = Vector{SC.EpResult}(undef, length(keys_))
    if threaded
        tasks = [Threads.@spawn make_donor(genv(k[1], k[2]); buf = SimBuf()) for k in keys_]
        for (j, t) in enumerate(tasks); res[j] = fetch(t); end
    else
        buf = SimBuf()
        for j in reverse(1:length(keys_)); res[j] = make_donor(genv(keys_[j]...); buf = buf); end
    end
    return Dict(keys_[j] => res[j] for j in 1:length(keys_))
end
# threaded: lineages in parallel tasks; else one thread, arms / slots / conditions / donors in reverse order (determinism).
function run_experiment(seeds::Vector{Int}, G::Int; threaded::Bool = true, keep0::Bool = false)
    donors = make_donors(seeds, G; threaded = threaded)
    reg = Registry(seeds, ARMS)
    keys_ = [(s, a) for s in seeds for a in ARMS]
    lins = Dict{Tuple{Int,String},Lineage}()
    if threaded
        tasks = [Threads.@spawn run_lineage(k[1], k[2], G, donors, reg; keep0 = keep0) for k in keys_]
        for (j, t) in enumerate(tasks); lins[keys_[j]] = fetch(t); end
    else
        buf = SimBuf()
        for k in reverse(keys_); lins[k] = run_lineage(k[1], k[2], G, donors, reg; buf = buf, slot_rev = true, keep0 = keep0); end
    end
    snaps = Dict{Tuple{Int,String},Vector{SnapEntry}}(); book = Dict{Tuple{Int,String},SnapExpect}()
    for s in seeds, a in (threaded ? ARMS : reverse(ARMS))
        snaps[(s, a)], book[(s, a)] = make_snapshot(s, a, lins[(s, a)].last_bank, G, reg)
    end
    rkeys = [(s, c) for s in seeds for c in REEVALS]
    reevals = Dict{Tuple{Int,String},ReevalResult}()
    if threaded
        tasks = [Threads.@spawn run_reeval(k[1], k[2], snaps[(k[1], REEVAL_DEF[k[2]][1])], book, G, donors) for k in rkeys]
        for (j, t) in enumerate(tasks); reevals[rkeys[j]] = fetch(t); end
    else
        buf = SimBuf()
        for k in reverse(rkeys)
            reevals[k] = run_reeval(k[1], k[2], snaps[(k[1], REEVAL_DEF[k[2]][1])], book, G, donors; buf = buf, slot_rev = true)
        end
    end
    for ((s, c), r) in reevals; verify_snapshot_use(snaps[(s, REEVAL_DEF[c][1])], r.used); end
    for s in seeds; verify_shared_env([reevals[(s, c)] for c in REEVALS], s, G, donors); end
    return Experiment(seeds, G, donors, lins, snaps, book, reevals, reg)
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

function integrity(ex::Experiment)
    aus = vcat([L.audit for L in values(ex.lins)], [r.audit for r in values(ex.reevals)])
    cls = Dict(:legal_zero => 0, :illegal_zero => 0, :illegal_charge => 0, :normal => 0)
    for a in aus, (k, v) in a.classes; cls[k] += v; end
    se = SC.bf(0.0); for a in aus; SC.add!(se, a.ledger_sum); end
    errs = [a.ledger_err for a in aus if !isempty(a.ledger_err)]
    nw = sum(a.n_worlds for a in aus)
    return (maxerr = maximum(a.maxerr for a in aus), classes = cls, ledger_ok = isempty(errs) && sum(a.ledger_n for a in aus) == nw,
            ledger_err = isempty(errs) ? "" : errs[1], ledger_n = sum(a.ledger_n for a in aus), ledger_sum = Float64(se),
            n_settle = sum(a.n_settle for a in aus), kc_viol = sum(a.kc_viol for a in aus), input_viol = sum(a.input_viol for a in aus),
            n_worlds = nw, n_gen0 = sum(a.n_gen0 for a in aus), gen0_maxdev = maximum(a.gen0_maxdev for a in aus),
            n_donors = length(ex.donors))
end

score_vec(ex, cond) = [ex.reevals[(s, cond)].score for s in ex.seeds]
probe_vec(ex) = [ex.reevals[(s, "REEVAL_LIVE")].probe for s in ex.seeds]
n_ind_of(ex, cond) = sum(length(ex.reevals[(s, cond)].inds) for s in ex.seeds)
node_name(k) = ("s_E", "s_W", "s_S", "s_N", "s_intero", "b_const", "h1", "h2", "h3", "ctl_E", "ctl_W", "ctl_S", "ctl_N", "ctl_retract")[k]
topo(c::Circuit) = isempty(c) ? "(no edges)" : join(["$(node_name(u))->$(node_name(v))($(w > 0 ? "+" : "-"))" for (u, v, w) in c], " ")

function runlen(v::Vector{Int})
    runs = Int[]; k = 0
    for x in v
        if x == 1; k += 1; elseif k > 0; push!(runs, k); k = 0; end
    end
    k > 0 && push!(runs, k)
    return isempty(runs) ? 0.0 : sum(runs) / length(runs)
end
# GS-5 / §5.4: the YOKED-2D donor streams, the cyclic shifts and the residual correlations.
function yoked_audit(ex::Experiment; say = println)
    ok = true; shifts = Int[]; cors_seg = Float64[]
    for s in ex.seeds, g in 0:ex.G
        dn = ex.donors[(s, g)]; V = dn.vis_rec
        length(V) == T_GEN || (ok = false)
        if s == ex.seeds[1] && (g <= 1 || g == ex.G)
            on = [sum(v[d] for v in V) / T_GEN for d in 1:4]
            rl = [runlen([v[d] for v in V]) for d in 1:4]
            seg = [sum(V[t][1] for t in (k-1)*SC.T_SEG+1:k*SC.T_SEG) / SC.T_SEG for k in 1:4]
            say(@sprintf("  donor (%d, g %2d): restarts %d  ON E/W/S/N %.3f %.3f %.3f %.3f  runlen %.1f %.1f %.1f %.1f  seg-ON(E) %.2f %.2f %.2f %.2f",
                         s, g, dn.restarts, on..., rl..., seg...))
            sh1 = yoked_shift(s, g, 1); Y1 = [V[mod(t - 1 + sh1, T_GEN)+1] for t in 1:T_GEN]
            say(@sprintf("    slot 1 shift %d: shifted-stream seg-ON(E) %.2f %.2f %.2f %.2f", sh1,
                         (sum(Y1[t][1] for t in (k-1)*SC.T_SEG+1:k*SC.T_SEG) / SC.T_SEG for k in 1:4)...))
        end
        for slot in 1:N_POP
            sh = yoked_shift(s, g, slot); push!(shifts, sh)
            (250 <= sh <= 750) || (ok = false)
            ys = [V[mod(t - 1 + sh, T_GEN)+1] for t in 1:T_GEN]
            for d in 1:4
                c = corr([v[d] for v in ys], [v[d] for v in V]); isnan(c) || push!(cors_seg, c)
            end
        end
    end
    cors_own = vcat([L.cors_own for L in values(ex.lins)]..., [r.cors_own for r in values(ex.reevals)]...)
    for s in ex.seeds[1:1]
        r = ex.reevals[(s, "REEVAL_LIVE")]; st = sum((x.steps for x in r.inds); init = 0)
        st == 0 && continue
        on = [sum(x.vis_on[d] for x in r.inds) / st for d in 1:4]
        say(@sprintf("  REEVAL_LIVE own vision (%d, %d living heads): ON E/W/S/N %.3f %.3f %.3f %.3f", s, st, on...))
    end
    mabs(v) = isempty(v) ? NaN : sum(abs, v) / length(v)
    say(@sprintf("  shifts: %d slots, min %d max %d (range [250, 750]: %s)", length(shifts), minimum(shifts), maximum(shifts),
                 all(x -> 250 <= x <= 750, shifts)))
    say(@sprintf("  residual corr(shifted donor, donor) mean|r| %.4f over %d streams; corr(yoked input, own vision) mean|r| %.4f over %d",
                 mabs(cors_seg), length(cors_seg), mabs(cors_own), length(cors_own)))
    return ok && all(isfinite, cors_seg) && all(isfinite, cors_own) && !isempty(cors_seg)
end

checkpoints(G) = sort(unique(vcat([g for g in CHECKPOINT_GENS if g <= G - 1], [G - 1])))
nanmean(v) = (w = [x for x in v if !isnan(x)]; isempty(w) ? NaN : sum(w) / length(w))
function mutation_counts(L::Lineage)
    sm = L.sums[2:end]                                              # g = 1..G-1 for the germinated mutants
    return (trials = sum(x.trials for x in L.sums), deferred = sum(x.deferred for x in L.sums),
            del = sum(x.paid_del for x in L.sums), add = sum(x.paid_add for x in L.sums),
            germ = sum((x.germ_mut for x in sm); init = 0))
end
function nomut_zero(ex::Experiment)
    all(s -> (q = mutation_counts(ex.lins[(s, "REF14_LIVE_NOMUT")]); q.trials == 0 && q.del == 0 && q.add == 0 && q.germ == 0), ex.seeds)
end

function report(ex::Experiment, say)
    G = ex.G
    say("== lineages (bank sizes per generation; spores paid over all generations; final generation g = $(G - 1): mean edges, vision-edge / ctl_retract possession, track, steps, s_intero=1)")
    for s in ex.seeds, a in ARMS
        L = ex.lins[(s, a)]; f = L.sums[end]; bs = [x.bank for x in L.sums]
        bstr = length(bs) <= 8 ? join(bs, " ") : join(bs[1:4], " ") * " .. " * join(bs[end-2:end], " ")
        say(@sprintf("%d %-17s banks [%s]  paid %7d  n_ind %2d  edges %5.2f  vis-edge %.2f  retract %.2f  track %.3f  steps %4.0f  intero1 %.3f",
                     s, a, bstr, sum(x.spores_paid for x in L.sums), f.n_ind, f.mean_edges, f.vis_edge, f.retract, f.track, f.steps, f.intero))
    end
    say("== mutation counts per (seed, arm): (1) trials = settled mutation draws (emit_seq units), port_deferred_count apart; (2) paid mutant spores DEL / ADD; (3) germinated mutant individuals g = 1..$(G - 1)")
    for s in ex.seeds, a in ARMS
        q = mutation_counts(ex.lins[(s, a)])
        say(@sprintf("%d %-17s trials %8d  port_deferred_count %6d  paid DEL %7d ADD %7d  germinated mutants %5d%s", s, a, q.trials,
                     q.deferred, q.del, q.add, q.germ, a == "REF14_LIVE_NOMUT" ? ((q.trials == 0 && q.del == 0 && q.add == 0 && q.germ == 0) ? "  [NOMUT: all 0]" : "  [NOMUT: NONZERO]") : ""))
    end
    say("== checkpoints g = $(join(checkpoints(G), ", ")) (mean over lineages with individuals: edges, b_const->ctl_d edges, s_d->ctl_d edges / holders, ctl_retract holders, centroid_track_rate)")
    for g in checkpoints(G), a in ARMS
        xs = [ex.lins[(s, a)].sums[g+1] for s in ex.seeds]
        say(@sprintf("g %2d %-17s lineages %2d/%d  edges %5.2f  b_const->ctl_d %.2f  s_d->ctl_d %.2f (holders %.2f)  retract %.2f  track %.3f",
                     g, a, count(x -> x.n_ind > 0, xs), length(xs), nanmean([x.mean_edges for x in xs]), nanmean([x.bconst for x in xs]),
                     nanmean([x.sd for x in xs]), nanmean([x.sd_hold for x in xs]), nanmean([x.retract for x in xs]), nanmean([x.track for x in xs])))
    end
    for g in checkpoints(G), s in ex.seeds
        x = ex.lins[(s, "REF14_LIVE_MUT")].sums[g+1]
        say(@sprintf("  g %2d %d REF14_LIVE_MUT n_ind %2d  edges %5.2f  b_const->ctl_d %.2f  s_d->ctl_d %.2f  retract %.2f  track %.3f",
                     g, s, x.n_ind, x.mean_edges, x.bconst, x.sd, x.retract, x.track))
    end
    me = nanmean([ex.lins[(s, "REF14_LIVE_MUT")].sums[G].mean_edges for s in ex.seeds])
    say(@sprintf("mean edges REF14_LIVE_MUT g = %d over %d lineages: %.3f  (< 5.0: %s%s)", G - 1,
                 count(s -> ex.lins[(s, "REF14_LIVE_MUT")].sums[G].n_ind > 0, ex.seeds), me, me < 5.0,
                 5.0 <= me <= 11.0 ? "; stays in S95-0's 5..11 range: falsification of the edge-bloat suppression hypothesis recorded" : ""))
    say("== re-evaluation at g = $G (score = spores paid by up to $N_REEVAL individuals; track; living steps)")
    for s in ex.seeds, c in REEVALS
        r = ex.reevals[(s, c)]
        tr = isempty(r.inds) ? 0.0 : sum(x.track for x in r.inds) / (length(r.inds) * T_GEN)
        pstr = REEVAL_DEF[c][4] === :flip ? "  probe " * fmt_probe(r.probe) : ""
        say(@sprintf("%d %-16s n_ind %2d  score %5d  track %.3f  steps %6d%s", s, c, length(r.inds), r.score, tr,
                     sum((x.steps for x in r.inds); init = 0), pstr))
    end
    say("== representative acquired circuits (final bank bank_$(G - 1); most frequent child circuits)")
    for s in ex.seeds, a in (s == ex.seeds[1] ? ARMS : ["REF14_LIVE_MUT"])
        bank = ex.lins[(s, a)].last_bank
        cnt = Dict{Circuit,Int}()
        for sp in bank; cnt[sp.circuit] = get(cnt, sp.circuit, 0) + 1; end
        top = sort(collect(cnt); by = x -> (-x[2], x[1]))
        say("  $s $a: $(length(bank)) spores, $(length(cnt)) distinct circuits")
        for (c, k) in top[1:min(s == ex.seeds[1] ? 3 : 1, length(top))]; say("    x$k  [$(length(c)) edges] $(topo(c))"); end
    end
end

# ================================================================ GS-3
function gs3(ex::Experiment, say)
    s = ex.seeds[1]; ok = true; oks = true
    ref = "REF14_LIVE_MUT"
    for slot in 1:N_POP
        rs = Dict(a => ex.lins[(s, a)].gen0[slot] for a in ARMS)
        all(a -> rs[a].slot == slot, ARMS) || (ok = false)
        fc = rs[ref].first_cut
        for a in ARMS
            r = rs[a]
            r.first_cut == fc || (ok = false)
            n = fc < 0 ? length(r.trace) : fc
            (length(r.trace) >= n && r.trace[1:n] == rs[ref].trace[1:n] && r.pre_first == rs[ref].pre_first) || (ok = false)
        end
        for a in MUT3
            (length(rs[a].trace) == rs[a].steps && rs[a].trace == rs[ref].trace && rs[a].steps == rs[ref].steps) || (oks = false)
        end
    end
    b0 = Dict(a => ex.lins[(s, a)].bank0 for a in MUT3)
    bank_ok = all(a -> length(b0[a]) == length(b0[ref]) && all(k -> same_content(b0[a][k], b0[ref][k]), 1:length(b0[a])), MUT3)
    fcs = [ex.lins[(s, ref)].gen0[k].first_cut for k in 1:N_POP]
    say(@sprintf("GS-3 Gen 0 (seed %d, %d slots): 4 arms identical up to the first cut (first cut steps %s): %s; mutating 3 arms all 1000-step world digests identical: %s; bank_0 (%d spores, owner excluded) identical across the 3 mutating arms: %s",
                 s, N_POP, join(fcs, ","), ok, oks, length(b0[ref]), bank_ok))
    return ok && oks && bank_ok && !isempty(b0[ref])
end

function main_smoke()
    MODE[] = :smoke
    mkpath(OUT)
    lines = String[]; say(x) = (push!(lines, x); println(x))
    say("== S95-1 smoke (synthetic seed $SMOKE_SEED, G = $G_SMOKE, N_POP = $N_POP, re-evaluation g = $G_SMOKE from bank_$(G_SMOKE - 1), N_REEVAL = $N_REEVAL), threads = $(Threads.nthreads()), julia $VERSION")
    say("phenomenal_claim = not_certified")
    gs = Pair{String,Bool}[]
    try
        gs0(:smoke; say = say); push!(gs, "GS-0" => true)
    catch e
        say("GS-0 FAIL: " * sprint(showerror, e)); push!(gs, "GS-0" => false)
    end
    seeds = [SMOKE_SEED]; G = G_SMOKE
    t0 = time()
    ex = nothing; gs1 = false; gs2 = false
    try
        ex = run_experiment(seeds, G; threaded = true, keep0 = true)
        say(@sprintf("main run (threaded) %.1f s", time() - t0))
        it = integrity(ex)
        cls_ok = settle_class(0, 0.0) === :legal_zero && settle_class(3, 0.0) === :illegal_zero && settle_class(3, 3 * P_EDGE) === :normal &&
                 settle_class(0, P_EDGE) === :illegal_charge
        gs1 = it.maxerr < MAX_CONS_ERR && it.ledger_ok && it.classes[:illegal_zero] == 0 && it.classes[:illegal_charge] == 0 &&
              it.kc_viol == 0 && it.input_viol == 0 && cls_ok && it.n_settle > 0 && it.n_gen0 == 4 * N_POP && it.gen0_maxdev < GEN0_TOL
        say(@sprintf("GS-1 settlements %d all 2400-bit verified; legal zero-edge (n=0, charged=0) %d, illegal nonzero-edge zero charge %d, illegal charge on 0 edges %d (classifier all classes: %s); worlds %d, max per-world conservation error %.3e (< 1e-9); Gen 0 worlds %d, max |capital - bf(RESERVOIR)| %.3e (< GEN0_TOL %.3e); external capital ledger %d worlds exact (2 layers): %s (sum %.6f)%s; KC audit violations %d; input audit violations %d -> %s",
                     it.n_settle, it.classes[:legal_zero], it.classes[:illegal_zero], it.classes[:illegal_charge], cls_ok, it.n_worlds,
                     it.maxerr, it.n_gen0, it.gen0_maxdev, GEN0_TOL, it.ledger_n, it.ledger_ok, it.ledger_sum,
                     isempty(it.ledger_err) ? "" : " [" * it.ledger_err * "]", it.kc_viol, it.input_viol, gs1 ? "PASS" : "FAIL"))
        fin = all(L -> isfinite(L.audit.maxerr), values(ex.lins)) && all(r -> isfinite(r.audit.maxerr), values(ex.reevals)) &&
              length(ex.reevals) == 7 && length(ex.lins) == 4 && all(L -> length(L.sums) == G, values(ex.lins))
        # the donor of g_reeval through the core deepcopy reference engine (same physics, Port and donor path)
        dref = SC.make_donor(genv(SMOKE_SEED, G))
        dn = ex.donors[(SMOKE_SEED, G)]
        donor_same = dref.vis_rec == dn.vis_rec && dref.final_digest == dn.final_digest && dref.restarts == dn.restarts
        ps = ex.reevals[(SMOKE_SEED, "REEVAL_LIVE")].probe
        probe_ran = ps.n > 0 && sum(ps.nd) == ps.n && 0 < ps.n_contrib <= ps.n_ind && isfinite(ps.flip_pooled) && isfinite(ps.flip_ind) &&
                    isfinite(ps.delta_pooled) && isfinite(ps.delta_ind)
        nz = nomut_zero(ex)
        gs2 = fin && donor_same && probe_ran && nz
        say(@sprintf("GS-2 4 arms x G=%d and 7 re-evaluations at g=%d valid/finite: %s; donor (g %d) in-place == core deepcopy reference: %s; shared environment / donor / shifts across the 7 conditions and snapshot use verified; NOMUT mutation counts all 0: %s; E2c probe REEVAL_LIVE %s (valid >= %d: %s%s) -> %s",
                     G, G, fin, G, donor_same, nz, fmt_probe(ps), PROBE_MIN_STEPS, probe_valid(ps),
                     probe_valid(ps) ? "" : ", cause " * string(probe_cause(ps)), gs2 ? "PASS" : "FAIL"))
    catch e
        say("GS-1/GS-2 FAIL (exception): " * sprint(showerror, e))
    end
    push!(gs, "GS-1" => gs1); push!(gs, "GS-2" => gs2)
    g3 = false; g4 = false; g5 = false
    if ex !== nothing
        try; g3 = gs3(ex, say); catch e; say("GS-3 FAIL: " * sprint(showerror, e)); end
        try
            t1 = time()
            ex2 = run_experiment(seeds, G; threaded = false)
            cw = compare_worlds(world_map(ex, seeds), world_map(ex2, seeds))
            dl = all(k -> ex.lins[k].digest == ex2.lins[k].digest, collect(keys(ex.lins)))
            dr = all(k -> ex.reevals[k].digest == ex2.reevals[k].digest, collect(keys(ex.reevals)))
            g4 = cw.pass && dl && dr
            say(@sprintf("GS-4 single-thread reverse order (donors, arms, slots, conditions reversed; %.1f s): executed worlds %d vs %d (key set equal %s, count equal %s, differing digests %d; incl. %d donors), lineage digests %s, re-evaluation digests %s -> %s",
                         time() - t1, cw.n1, cw.n2, cw.keys, cw.count, cw.ndiff, G + 1, dl, dr, g4 ? "PASS" : "FAIL"))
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
    push!(gs, "GS-3" => g3); push!(gs, "GS-4" => g4); push!(gs, "GS-5" => g5)
    if ex !== nothing
        say("== smoke diagnostics (seed $SMOKE_SEED is synthetic; no gate is judged on it)")
        report(ex, say)
    end
    allp = all(last, gs)
    say("smoke = " * join(["$(k) $(v ? "PASS" : "FAIL")" for (k, v) in gs], ", "))
    say("verdict = " * (allp ? "SMOKE_PASS" : "SMOKE_FAIL"))
    so = joinpath(OUT, "smoke.out")
    write(so, join(lines, "\n") * "\n")
    if allp
        write(joinpath(OUT, "smoke.fingerprint"), fingerprint_text(script_shas(), freeze_shas(), sha_file(so), gs))
    else
        isfile(joinpath(OUT, "smoke.fingerprint")) && error("smoke failed: a stale out/smoke.fingerprint exists (not written over)")
    end
    return allp
end

# P3: the one-time start record of the run, created atomically (O_CREAT | O_EXCL) after GS-0 and before any evaluation
# seed is touched. It is never removed: an existing lock or out/s95_1.out refuses every later start.
const RUN_LOCK = joinpath(OUT, "s95_1.run.lock")
const RUN_OUT = joinpath(OUT, "s95_1.out")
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
run_lock_info(shas) = (fz = freeze_shas();
    "started_unix=$(time())\nstarted=$(Libc.strftime("%Y-%m-%dT%H:%M:%S%z", time()))\npid=$(getpid())\n" *
    "run=$(shas.run)\nnc=$(shas.nc)\ncore=$(shas.core)\nfreeze_s95_1=$(fz.s951)\nfreeze_s95_0=$(fz.s950)\nfreeze_s95_0_dev=$(fz.s950dev)\n")

# I-R r1 P3-1: GS-0 and the lock run outside the try; a GS-0 failure or a refused lock leaves neither the lock nor the output,
# and the output is written only after acquire_run_lock succeeded. lockp / outp / gs0f are replaced only by NC-S12 (temporary
# directories); MODE is set to :run by main, so the production lock stays refused elsewhere.
function main_run(; lockp::AbstractString = RUN_LOCK, outp::AbstractString = RUN_OUT, gs0f = gs0)
    lines = String[]; say(x) = (push!(lines, x); println(x))
    isfile(outp) && error("RUN: $outp exists; the evaluation seeds are consumed once")
    ispath(lockp) && error("RUN: $lockp exists; a run has already started")
    say("== S95-1 run (evaluation seeds $(EVAL_SEEDS[1])..$(EVAL_SEEDS[end]), G = $G_RUN, N_POP = $N_POP, re-evaluation g = $G_RUN from bank_$(G_RUN - 1), N_REEVAL = $N_REEVAL), threads = $(Threads.nthreads()), julia $VERSION")
    say("phenomenal_claim = not_certified")
    invalid = String[]
    verdict = "INVALID [EXECUTION]"
    obs = Dict{String,String}()
    shas = gs0f(:run; say = say)                        # a failure here: no lock, no output, the error propagates
    acquire_run_lock(lockp, outp, run_lock_info(shas))  # refused: no output, the error propagates
    say("start record $(basename(lockp)) created (exclusive)")
    try
        t0 = time()
        ex = run_experiment(EVAL_SEEDS, G_RUN; threaded = true)
        say(@sprintf("main run (threaded) %.1f s", time() - t0))
        it = integrity(ex)
        it.maxerr < MAX_CONS_ERR || push!(invalid, "CONSERVATION")
        (it.ledger_ok && it.gen0_maxdev < GEN0_TOL) || push!(invalid, "LEDGER")
        (it.classes[:illegal_zero] == 0 && it.classes[:illegal_charge] == 0) || push!(invalid, "ILLEGAL_ZERO_CHARGE")
        (it.kc_viol == 0 && it.input_viol == 0) || push!(invalid, "AUDIT")
        nomut_zero(ex) || push!(invalid, "NOMUT_MUTATED")
        say(@sprintf("E0 settlements %d (legal zero-edge %d, illegal zero charge %d, illegal charge on 0 edges %d), worlds %d (+ %d donors), max per-world conservation error %.3e, Gen 0 worlds %d max |capital - bf(RESERVOIR)| %.3e, ledger exact (2 layers) %s (%d worlds)%s, KC/input audit violations %d/%d",
                     it.n_settle, it.classes[:legal_zero], it.classes[:illegal_zero], it.classes[:illegal_charge], it.n_worlds, it.n_donors,
                     it.maxerr, it.n_gen0, it.gen0_maxdev, it.ledger_ok, it.ledger_n, isempty(it.ledger_err) ? "" : " [" * it.ledger_err * "]",
                     it.kc_viol, it.input_viol))
        # representative determinism: 951001 x (4 lineages + donors g = 0..96 + 7 re-evaluations), one thread, reversed
        t1 = time()
        exr = run_experiment(DET_SEEDS, G_RUN; threaded = false)
        cw = compare_worlds(world_map(ex, DET_SEEDS), world_map(exr, DET_SEEDS))
        dl = all(k -> ex.lins[k].digest == exr.lins[k].digest, collect(keys(exr.lins)))
        dr = all(k -> ex.reevals[k].digest == exr.reevals[k].digest, collect(keys(exr.reevals)))
        say(@sprintf("determinism (seed %d, single thread, reversed; %.1f s): executed worlds %d vs %d (key set equal %s, count equal %s, differing digests %d; incl. %d donors), lineage digests %s, re-evaluation digests %s",
                     DET_SEEDS[1], time() - t1, cw.n1, cw.n2, cw.keys, cw.count, cw.ndiff, G_RUN + 1, dl, dr))
        (cw.pass && dl && dr && length(exr.lins) == 4 && length(exr.reevals) == 7) || push!(invalid, "DETERMINISM")
        exr = nothing
        gen0_empty = count(s -> ex.lins[(s, "REF14_LIVE_MUT")].sums[1].bank == 0, EVAL_SEEDS)
        say("E1 REF14_LIVE_MUT Gen 0 empty banks: $gen0_empty/16 (collapse at >= 4)")
        live = score_vec(ex, "REEVAL_LIVE")
        e2a = pair_test(live, score_vec(ex, "REEVAL_OFF")); e2b = pair_test(live, score_vec(ex, "REEVAL_YOKED_2D"))
        e3a = pair_test(live, score_vec(ex, "EVOLVED_OFF")); e3b = pair_test(live, score_vec(ex, "EVOLVED_YOKED"))
        e4a = pair_test(live, score_vec(ex, "REEVAL_NOCTL")); e4b = pair_test(live, score_vec(ex, "EVOLVED_NOMUT"))
        pv = probe_vec(ex); pg = probe_gate(pv)
        for c in REEVALS; say(@sprintf("scores %-16s %s", c, score_vec(ex, c))); end
        say("E2a REEVAL_LIVE > REEVAL_OFF       " * fmt(e2a))
        say("E2b REEVAL_LIVE > REEVAL_YOKED_2D  " * fmt(e2b))
        say("E2c probe: valid lineages (|T_unique| >= $PROBE_MIN_STEPS) $(pg[2])/16, passing $(pg[3])/16 -> " *
            (pg[1] === :INSUFFICIENT ? "INVALID [INSUFFICIENT_PROBE_STEPS]" : pg[1] ? "PASS" : "FAIL"))
        for (k, s) in enumerate(EVAL_SEEDS)
            ps = pv[k]
            say(@sprintf("    %d %s  -> %s%s", s, fmt_probe(ps), lineage_probe_pass(ps) ? "pass" : "fail",
                         probe_valid(ps) ? "" : "  [invalid: $(probe_cause(ps))]"))
        end
        if pg[1] === :INSUFFICIENT
            cs = [probe_cause(ps) for ps in pv if !probe_valid(ps)]
            say("    shortfall causes: extinct $(count(==(:extinct), cs)), survival_steps $(count(==(:survival_steps), cs)), vision_nonunique $(count(==(:vision_nonunique), cs))")
        end
        say("E3a REEVAL_LIVE > EVOLVED_OFF      " * fmt(e3a))
        say("E3b REEVAL_LIVE > EVOLVED_YOKED    " * fmt(e3b))
        say("E4a REEVAL_LIVE > REEVAL_NOCTL     " * fmt(e4a))
        say("E4b REEVAL_LIVE > EVOLVED_NOMUT    " * fmt(e4b))
        jc, ja = joint_counts(e2a.d, e2b.d, [lineage_probe_pass(ps) for ps in pv], e4a.d)
        say("n_joint_causal (same lineage d_E2a > 0, d_E2b > 0, E2c pass) = $jc/16; n_joint_all (and d_E4a > 0) = $ja/16")
        nind = ["$c" => n_ind_of(ex, c) for c in REEVALS]
        verdict = overall_gate(; invalid = invalid, gen0_empty = gen0_empty, probe_live = pg, e2a = e2a.pass, e2b = e2b.pass,
                               e3a = e3a.pass, e3b = e3b.pass, e4a = e4a.pass, e4b = e4b.pass, n_ind = nind)
        say("re-evaluated individuals per condition: " * join(["$k $v" for (k, v) in nind], ", "))
        pf(b) = b ? "PASS" : "FAIL"
        obs["E0"] = pf(isempty(invalid)); obs["E1"] = pf(gen0_empty <= MAX_GEN0_COLLAPSE)
        obs["E2a"] = pf(e2a.pass); obs["E2b"] = pf(e2b.pass)
        obs["E2c"] = pg[1] === :INSUFFICIENT ? "INVALID" : pf(pg[1]); obs["E3a"] = pf(e3a.pass); obs["E3b"] = pf(e3b.pass)
        obs["E4a"] = pf(e4a.pass); obs["E4b"] = pf(e4b.pass)
        me = nanmean([ex.lins[(s, "REF14_LIVE_MUT")].sums[G_RUN].mean_edges for s in EVAL_SEEDS])
        t = predictions_toml(); pr = t["predictions"]; sp = t["secondary_predictions"]
        say("== predictions (frozen) vs observed")
        for k in ["E0", "E1", "E2a", "E2b", "E2c", "E3a", "E3b", "E4a", "E4b"]
            say(@sprintf("  %-4s predicted %s observed %s -> %s", k, pr[k], obs[k], pr[k] == obs[k] ? "hit" : "MISS"))
        end
        vlabel = first(split(verdict, " ("))
        say("  verdict predicted $(pr["verdict"]) observed $vlabel -> $(pr["verdict"] == vlabel ? "hit" : "MISS")")
        say("  secondary n_joint_causal_min predicted >= $(sp["n_joint_causal_min"]) observed $jc -> $(jc >= sp["n_joint_causal_min"] ? "hit" : "MISS")")
        say(@sprintf("  secondary mean_edges_g95_lt_5 predicted %s observed %.3f -> %s", sp["mean_edges_g95_lt_5"], me,
                     (me < 5.0) == sp["mean_edges_g95_lt_5"] ? "hit" : "MISS"))
        jc < 12 && say("  n_joint_causal < 12/16: conclusions are restricted to population-level individual gate passes")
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
    m == "run" && (MODE[] = :run; return startswith(main_run(), "INVALID") ? 1 : 0)
    error("mode $m")
end

end # module

if abspath(PROGRAM_FILE) == @__FILE__
    exit(S951Run.main(ARGS))
end
