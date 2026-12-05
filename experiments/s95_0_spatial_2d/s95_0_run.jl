# S95-0 (P2-1) main run: multi-generation spore lineages, mutation, SporeRegistry, independent re-evaluation snapshots,
# the 1-bit vision-flip probe, the paired tests and the gates. Spec: discussion/specs/S95-0-draft-spatial-2d.md (r1, frozen
# in experiments/freeze-s95-0.txt); predictions: predictions.toml (r1). The frozen s95_0_core.jl is included unchanged and
# its physics, Port, SimBuf, U63, 2400-bit arithmetic, make_env, make_donor, yoked_shift and derive_u32 are reused.
#
#   julia -t 12 experiments/s95_0_spatial_2d/s95_0_run.jl --mode smoke    (synthetic seed 959999, G = 4)
#   julia -t 12 experiments/s95_0_spatial_2d/s95_0_run.jl --mode run      (eval seeds 950001..950016, G = 32; after I-R)
#
# Interpretation points fixed here (the spec leaves them open; reviewed at I-R):
#   (r1) slots are 1..N_POP (dev_check.jl used slot 1); emit_seq is 1-based per individual (seed, arm, g, slot) and counts
#        settled spores only (a port-boundary deferral redraws the same emit_seq, so the same mutation, at a later step).
#   (r2) the mutation is drawn after select_spore! (the conservative C_req of the parent) and before the port check; the
#        port check is core's creq_set(n_parent) plus the child's billed count (the same as core when the child == parent).
#   (r3) settlements of the parent's own circuit (billed == n_parent) also go through the frozen SC.verify_settlement; every
#        settlement goes through verify_settlement_mut (the same 9 items with billed = length(child) <= C_req).
#   (r4) Gen 0 worlds are reset_world! (port_take! of 3 x 0.6 from RESERVOIR); their ledger value is the exact total of the
#        core reference Gen 0 world (ref_fresh), so the exact Gen 0 capital is "RESERVOIR as port_take! leaves it". A
#        germinated world's ledger value is RESERVOIR + sum(cell_B) (2400-bit exact). Every Gen 0 capital (recorded and
#        actual) is also checked against RESERVOIR itself (spec: Gen 0 = RESERVOIR x count): |total - RESERVOIR| must stay
#        below GEN0_TOL = 4 eps(RESERVOIR), the bound of the 3 Float64 port_take!(0.6) roundings (~2.73e-13 observed).
#   (r5) re-evaluation spores (g_reeval) are settled and verified but not registered (no later generation consumes them).
#   (r6) the probe-shortfall cause of a lineage: :extinct (no re-evaluation individual), :survival_steps (living heads < 100
#        over all its individuals), else :vision_nonunique.
#   (r7) E_EXPR order (spec L112): REF14_PROBE_INSUFFICIENT if the REF14 probe has < 12 valid lineages (first, whatever the
#        pair test says); else SIGNED_BEATS if REEVAL_LIVE > REEVAL_REF14_LIVE passes; else NOT_DETECTED_ADOPT_REF14 if
#        R2a & R2b & R2c; else REF14_R2_FAIL. The pair test REEVAL_LIVE > REEVAL_REF14_LIVE is recorded on its own line.

module S950Run

using SHA
using Printf
using TOML

include(joinpath(@__DIR__, "s95_0_core.jl"))
const SC = S950Core
using .S950Core: World, Env, Arm, YokedInput, Circuit, SimBuf, SporeRec, Metrics, U63, CIRCUIT_NOCTL, REF_TRACK, derive_u32,
                 make_env, make_donor, yoked_shift, total, port_give!, validate_circuit, world_digest

const LAB = SC.LAB
const HERE = @__DIR__
const OUT = joinpath(HERE, "out")
const NS = SC.NS
const T_GEN = SC.T_GEN
const RESERVOIR = SC.RESERVOIR
const P_EDGE = SC.P_EDGE
const N_POP = 12
const N_REEVAL = 12
const G_RUN = 32
const G_SMOKE = 4
const P_DEL = 0.20
const P_ADD = 0.20
const P_ADD_POS_SIGNED = 0.10
const PROBE_MIN_STEPS = 100
const PROBE_MIN_VALID = 12
const PROBE_MIN_FLIP = 0.25
const PROBE_MIN_DELTA = 0.20
const PROBE_MIN_PASS = 12
const MIN_WINS = 12
const N_EVAL = 16
const ALPHA = 0.05
const MAX_GEN0_COLLAPSE = 3
const MAX_CONS_ERR = 1e-9

const ARMS = ["SPATIAL_LIVE_MUT", "SPATIAL_OFF_MUT", "SPATIAL_YOKED_MUT", "SPATIAL_LIVE_NOMUT", "SPATIAL_REF14_MUT"]
const SIGNED3 = ["SPATIAL_LIVE_MUT", "SPATIAL_OFF_MUT", "SPATIAL_YOKED_MUT"]
# arm => (representation, vision, is_mut)
const ARM_DEF = Dict("SPATIAL_LIVE_MUT" => (:SIGNED, :live, true), "SPATIAL_OFF_MUT" => (:SIGNED, :off, true),
                     "SPATIAL_YOKED_MUT" => (:SIGNED, :yoked, true), "SPATIAL_LIVE_NOMUT" => (:SIGNED, :live, false),
                     "SPATIAL_REF14_MUT" => (:REF14, :live, true))
const REEVALS = ["REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_NOCTL", "EVOLVED_OFF", "EVOLVED_YOKED", "EVOLVED_NOMUT",
                 "REEVAL_REF14_LIVE", "REEVAL_REF14_OFF", "REEVAL_REF14_YOKED_2D"]
# condition => (source arm, vision, circuit override (nothing = the spore's own), probe)
const REEVAL_DEF = Dict(
    "REEVAL_LIVE" => ("SPATIAL_LIVE_MUT", :live, nothing, :flip), "REEVAL_OFF" => ("SPATIAL_LIVE_MUT", :off, nothing, :none),
    "REEVAL_YOKED_2D" => ("SPATIAL_LIVE_MUT", :yoked, nothing, :none), "REEVAL_NOCTL" => ("SPATIAL_LIVE_MUT", :live, CIRCUIT_NOCTL, :none),
    "EVOLVED_OFF" => ("SPATIAL_OFF_MUT", :off, nothing, :none), "EVOLVED_YOKED" => ("SPATIAL_YOKED_MUT", :yoked, nothing, :none),
    "EVOLVED_NOMUT" => ("SPATIAL_LIVE_NOMUT", :live, nothing, :none),
    "REEVAL_REF14_LIVE" => ("SPATIAL_REF14_MUT", :live, nothing, :flip), "REEVAL_REF14_OFF" => ("SPATIAL_REF14_MUT", :off, nothing, :none),
    "REEVAL_REF14_YOKED_2D" => ("SPATIAL_REF14_MUT", :yoked, nothing, :none))

# ================================================================ seeds (§2.2)
const EVAL_SEEDS = collect(950001:950016)
const DET_SEEDS = [950001, 950002]
const MARGIN_SEEDS = 950017:950024
const DEV_CONSUMED = 959001:959004
const DEV_RESERVE = 959005:959008
const SMOKE_SEED = 959999
const MODE = Ref(:nc)
function seed_guard(mode::Symbol, seed::Integer)
    seed in DEV_CONSUMED && error("SEED: $seed is a consumed dev seed")
    seed in DEV_RESERVE && error("SEED: $seed is a reserve dev seed (unused)")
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

# ================================================================ circuits: representation check and mutation (§3.2)
function validate_rep(c::Circuit, rep::Symbol)
    validate_circuit(c)
    rep === :REF14 && any(e -> e[3] != 1, c) && error("CIRCUIT: REF14 circuit carries a negative weight")
    rep in (:SIGNED, :REF14) || error("CIRCUIT: representation $rep")
    return true
end
mut_tag(seed, g, slot, seq) = derive_u32("S95-0:mut", seed, g, slot, seq)
pick_tag(seed, g, slot) = derive_u32("S95-0:pick", seed, g, slot)
reeval_pick_tag(seed, arm_src, g, slot) = derive_u32("S95-0:reeval_pick", seed, arm_src, g, slot)
# (kind, child, tag); the tag does not depend on the arm (common random numbers across arms).
function mutate(parent::Circuit, rep::Symbol, is_mut::Bool, seed, g, slot, seq)
    is_mut || return (:NONE, parent, UInt32(0))                    # circuits are never mutated in place
    tag = mut_tag(seed, g, slot, seq)
    cr = SC.Mulberry(Int64(tag)); u = cr()
    if u < P_DEL
        n = length(parent); n == 0 && return (:NONE, parent, tag)
        k = 1 + floor(Int, cr() * n); child = copy(parent); deleteat!(child, k)
        return (:DEL, child, tag)
    elseif u < P_DEL + P_ADD
        have = Set((a, b) for (a, b, _) in parent)
        rem = [p for p in U63 if !(p in have)]
        isempty(rem) && return (:NONE, parent, tag)
        k = 1 + floor(Int, cr() * length(rem)); (a, b) = rem[k]
        wt = rep === :REF14 ? 1 : (u < P_DEL + P_ADD_POS_SIGNED ? 1 : -1)
        child = sort!(vcat(parent, [(a, b, wt)]))
        return (wt == 1 ? :ADD_POS : :ADD_NEG, child, tag)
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
struct Registry
    d::Dict{Tuple{Int,String},Dict{NTuple{3,Int},RegEntry}}
end
Registry(seeds, arms) = Registry(Dict((s, a) => Dict{NTuple{3,Int},RegEntry}() for s in seeds for a in arms))
function register!(reg::Registry, sp::Spore)
    inner = reg.d[(sp.seed, sp.arm)]
    haskey(inner, spore_id(sp)) && error("REG-DUP: spore $(spore_id(sp)) registered twice")
    inner[spore_id(sp)] = RegEntry(sp, false)
    return sp
end
# Consume sp for the consumer (seed, arm) that germinates from bank_{g_from}.
function consume!(reg::Registry, sp::Spore, seed::Integer, arm::AbstractString, g_from::Integer)
    inner = get(reg.d, (sp.seed, sp.arm), nothing)
    (inner === nothing || !haskey(inner, spore_id(sp))) && error("REG-UNREGISTERED: $(sp.seed)/$(sp.arm)/$(spore_id(sp))")
    e = inner[spore_id(sp)]
    same_spore(e.sp, sp) || error("REG-CONTENT: the presented spore differs from the registered one")
    e.consumed && error("REG-DOUBLE: spore $(spore_id(sp)) already germinated")
    sp.seed == seed || error("REG-SEED: owner seed $(sp.seed) != $seed")
    sp.arm == arm || error("REG-ARM: owner arm $(sp.arm) != $arm")
    sp.gen == g_from || error("REG-GEN: emitted_gen $(sp.gen) != $g_from")
    e.consumed = true
    return sp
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
    validate_circuit(child)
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
    arm::String               # the owner of the spores it emits
    rep::Symbol
    is_mut::Bool
    circuit::Circuit
    vision::Symbol            # :live, :off, :yoked
    yoked::Union{Nothing,YokedInput}
    init::Union{Nothing,Spore}    # nothing = the Gen 0 body
    probe::Symbol             # :none, :flip, :off_nc, :gen0_nc
end
mutable struct Probe
    n::Int                    # |T_unique|
    nflip::Int                # heads with y_flip != y_orig
    dsum::Int                 # sum of ctl_{d*}(orig) - ctl_{d*}(flip)
end
Probe() = Probe(0, 0, 0)
struct IndResult
    slot::Int
    steps::Int
    spores::Vector{Spore}
    deferred::Int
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
    dirs::NTuple{4,Int}                   # env dirs (the Gen 0 reference world)
    digest::String
    vis_rec::Vector{NTuple{4,Int}}        # own vision at living heads
    inp_rec::Vector{NTuple{4,Int}}        # vision bits fed to the circuit
    intero_rec::Vector{Int}
    trace::Vector{String}                 # per-step world digests (trace = true)
    pre_first::String                     # world digest before the first cut (trace = true)
    first_cut::Int                        # step of the first cut (-1 none)
    circuit::Circuit
end

function exact_total(w::World)
    z = SC.exsum(w.A); SC.add!(z, SC.exsum(w.B)); SC.add_d!(z, w.port.reservoir); SC.prec_ok(z); return z
end
const GEN0_EXACT = Dict{NTuple{4,Int},BigFloat}()
const GEN0_LOCK = ReentrantLock()
function gen0_ledger(env::Env)
    lock(GEN0_LOCK) do
        z = get!(GEN0_EXACT, env.dirs) do; exact_total(SC.ref_fresh(env.dirs[1])); end
        c = SC.bf(0.0); SC.add!(c, z); c                       # a fresh value (copy(::BigFloat) would alias)
    end
end
germ_expected(rec::SporeRec) = (z = SC.bf(RESERVOIR); SC.add!(z, SC.exsum(rec.cell_B)); z)
# (r4) the Gen 0 capital against RESERVOIR directly (not against ref_fresh, which shares the port_take! roundings)
const GEN0_TOL = 4 * eps(RESERVOIR)
function gen0_dev(z::BigFloat)
    d = SC.bf(0.0); SC.add!(d, z); SC.sub_d!(d, RESERVOIR); SC.prec_ok(d); return d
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
    kind, child, tag = mutate(ind.circuit, ind.rep, ind.is_mut, ind.seed, ind.g, ind.slot, seq)
    billed = tamper === :bconst_exempt ? count(e -> e[1] != 6, child) : length(child)
    (all(m -> SC.port_exact(w.port.reservoir, m), SC.creq_set(n_parent)) && SC.port_exact(w.port.reservoir, billed)) ||
        return (nothing, true)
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

# The in-place life of one individual in its own 24x24 world: the arithmetic of SC.run_episode! in the same order, with the
# Gen 0 body or a germinated spore, the mutating settlement, the probe and the input / KC audits.
# keep = false drops the per-step vision / input records (memory; only the YOKED audit reads them).
function live!(buf::SimBuf, env::Env, ind::Ind; trace::Bool = false, keep::Bool = true, obs = nothing, tamper::Symbol = :none,
               on_settle = nothing)
    validate_rep(ind.circuit, ind.rep)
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
    m = Metrics(); spores = Spore[]; seq = 1
    vis_rec = NTuple{4,Int}[]; inp_rec = NTuple{4,Int}[]; intero_rec = Int[]
    pr = Probe(); kc_viol = 0; input_viol = 0
    classes = Dict(:legal_zero => 0, :illegal_zero => 0, :illegal_charge => 0, :normal => 0)
    ctx = SHA.SHA256_CTX(); tr = String[]; pre_first = ""; first_cut = -1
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
            if inp[1] + inp[2] + inp[3] + inp[4] == 1
                d = findfirst(k -> inp[k] == 1, 1:4)
                fi = ntuple(k -> k == d ? 0 : inp[k], 5)
                cf = SC.eval_circuit!(buf.x, circuit, fi)
                pr.n += 1; cf != c && (pr.nflip += 1); pr.dsum += c[d] - cf[d]
            end
        elseif ind.probe === :off_nc
            if vis[1] + vis[2] + vis[3] + vis[4] == 1                     # T_unique from the own vision before the block
                d = findfirst(k -> vis[k] == 1, 1:4)
                fv = ntuple(k -> k == d ? 0 : vis[k], 4)
                blk = tamper === :block_leak ? identity : vis_off
                b0 = blk(vis); b1 = blk(fv)
                y0 = SC.eval_circuit!(buf.x, circuit, (b0..., own_i))
                y1 = SC.eval_circuit!(buf.x, circuit, (b1..., own_i))
                pr.n += 1; y1 != y0 && (pr.nflip += 1); pr.dsum += y0[d] - y1[d]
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
            sp, dfr = settle!(buf, w, ind, n_edges, s, seq; tamper = tamper in (:creq_lax, :bconst_exempt) ? tamper : :none,
                              on_settle = on_settle)
            dfr && (deferred += 1)
            if sp !== nothing
                push!(spores, sp); seq += 1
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
    return IndResult(ind.slot, steps, spores, deferred, maxerr, m.track, m.intero_on, m.vis_on, pr, kc_viol, input_viol, classes,
                     led, ind.init === nothing ? nothing : ind.init.rec.cell_B, env.dirs, bytes2hex(SHA.digest!(ctx)), vis_rec, inp_rec, intero_rec, tr, pre_first, first_cut, circuit)
end

# ================================================================ lineages (§3.2, §3.3)
struct GenResult
    g::Int
    inds::Vector{IndResult}           # by slot
    bank::Vector{Spore}               # ascending id
end
struct Lineage
    seed::Int
    arm::String
    gens::Vector{GenResult}
    digest::String
end
yoked_of(donors, seed, g, slot) = YokedInput(donors[(seed, g)].vis_rec, yoked_shift(seed, g, slot))

function run_lineage(seed::Int, arm::String, G::Int, donors, reg::Registry; buf::SimBuf = SimBuf(), slot_rev::Bool = false,
                     trace0::Bool = false)
    rep, vmode, is_mut = ARM_DEF[arm]
    gens = GenResult[]; ctx = SHA.SHA256_CTX()
    for g in 0:G-1
        env = genv(seed, g)
        if g == 0
            starts = [(slot, nothing) for slot in 1:N_POP]
        else
            picks = pick_spores(gens[g].bank, N_POP, slot -> pick_tag(seed, g, slot))
            for sp in picks; consume!(reg, sp, seed, arm, g - 1); end
            starts = [(slot, picks[slot]) for slot in 1:length(picks)]
        end
        res = Vector{IndResult}(undef, length(starts))
        order = slot_rev ? reverse(1:length(starts)) : (1:length(starts))
        for j in order
            slot, sp = starts[j]
            circ = sp === nothing ? copy(CIRCUIT_NOCTL) : sp.circuit
            yk = vmode === :yoked ? yoked_of(donors, seed, g, slot) : nothing
            ind = Ind(seed, g, slot, arm, rep, is_mut, circ, vmode, yk, sp, :none)
            res[j] = live!(buf, env, ind; trace = trace0 && g == 0, keep = vmode === :yoked && (g == 0 || g == G - 1))
        end
        bank = sort!(Spore[sp for r in res for sp in r.spores]; by = spore_id)
        for sp in bank; register!(reg, sp); end
        push!(gens, GenResult(g, res, bank))
        for r in res; SHA.update!(ctx, codeunits(r.digest)); end
        SHA.update!(ctx, reinterpret(UInt8, Int64[x for sp in bank for x in spore_id(sp)]))
        isempty(bank) && g < G - 1 && (for gg in g+1:G-1; push!(gens, GenResult(gg, IndResult[], Spore[])); end; break)
    end
    return Lineage(seed, arm, gens, bytes2hex(SHA.digest!(ctx)))
end

# The snapshot of (seed, arm_src): one consuming pick of up to N_REEVAL spores from bank_{G-1}.
struct SnapEntry
    slot::Int
    sp::Spore
end
function make_snapshot(lin::Lineage, G::Int, reg::Registry)
    bank = lin.gens[G].bank
    picks = pick_spores(bank, N_REEVAL, slot -> reeval_pick_tag(lin.seed, lin.arm, G, slot))
    for sp in picks; consume!(reg, sp, lin.seed, lin.arm, G - 1); end
    return [SnapEntry(k, picks[k]) for k in 1:length(picks)]
end
# NC-S17 / run: each individual of a condition must be the snapshot entry of its slot (same id and contents).
function verify_snapshot_use(snap::Vector{SnapEntry}, used::Vector{Spore})
    length(used) == length(snap) || error("SNAP: $(length(used)) individuals for a snapshot of $(length(snap))")
    for k in 1:length(snap)
        same_spore(snap[k].sp, used[k]) || error("SNAP: individual $k is not snapshot spore $(spore_id(snap[k].sp))")
    end
    return true
end

# P2: the source arm a condition requires (an explicit table, cross-checked against REEVAL_DEF in run_reeval).
function expected_arm_src(cond::AbstractString)
    cond in ("REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_NOCTL") && return "SPATIAL_LIVE_MUT"
    cond == "EVOLVED_OFF" && return "SPATIAL_OFF_MUT"
    cond == "EVOLVED_YOKED" && return "SPATIAL_YOKED_MUT"
    cond == "EVOLVED_NOMUT" && return "SPATIAL_LIVE_NOMUT"
    cond in ("REEVAL_REF14_LIVE", "REEVAL_REF14_OFF", "REEVAL_REF14_YOKED_2D") && return "SPATIAL_REF14_MUT"
    error("REEVAL-SRC: unknown condition $cond")
end
# Every snapshot spore must be owned by (seed, expected_arm_src(cond)) and emitted at G - 1.
function verify_snapshot_src(seed::Int, cond::String, snap::Vector{SnapEntry}, G::Int)
    want = expected_arm_src(cond)
    REEVAL_DEF[cond][1] == want || error("REEVAL-SRC: REEVAL_DEF source of $cond != $want")
    for (k, e) in enumerate(snap)
        e.slot == k || error("REEVAL-SRC: snapshot entry $k has slot $(e.slot)")
        sp = e.sp
        (sp.seed == seed && sp.arm == want && sp.gen == G - 1) ||
            error("REEVAL-SRC: $cond (seed $seed, g $G) needs spores of ($seed, $want, $(G - 1)); entry $k is ($(sp.seed), $(sp.arm), $(sp.gen))")
    end
    return true
end

struct ReevalResult
    cond::String
    seed::Int
    inds::Vector{IndResult}
    used::Vector{Spore}
    score::Int
    probe::Probe
    digest::String
end
function run_reeval(seed::Int, cond::String, snap::Vector{SnapEntry}, G::Int, donors; buf::SimBuf = SimBuf(), slot_rev::Bool = false)
    verify_snapshot_src(seed, cond, snap, G)
    arm_src, vmode, circ_over, probe = REEVAL_DEF[cond]
    env = genv(seed, G)
    rep = ARM_DEF[arm_src][1]
    used = Spore[e.sp for e in snap]
    verify_snapshot_use(snap, used)
    res = Vector{IndResult}(undef, length(snap))
    order = slot_rev ? reverse(1:length(snap)) : (1:length(snap))
    for k in order
        e = snap[k]
        circ = circ_over === nothing ? e.sp.circuit : copy(circ_over)
        r = circ_over === nothing ? rep : :SIGNED
        yk = vmode === :yoked ? yoked_of(donors, seed, G, e.slot) : nothing
        ind = Ind(seed, G, e.slot, cond, r, false, circ, vmode, yk, e.sp, probe)
        res[k] = live!(buf, env, ind; keep = vmode === :yoked)
    end
    pr = Probe(sum((x.probe.n for x in res); init = 0), sum((x.probe.nflip for x in res); init = 0),
               sum((x.probe.dsum for x in res); init = 0))
    ctx = SHA.SHA256_CTX()
    for x in res; SHA.update!(ctx, codeunits(x.digest)); end
    return ReevalResult(cond, seed, res, used, sum((length(x.spores) for x in res); init = 0), pr, bytes2hex(SHA.digest!(ctx)))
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
    wins::Int
    med::Float64
    p::Float64
    pass::Bool
end
function pair_test(a::AbstractVector{<:Real}, b::AbstractVector{<:Real})
    length(a) == length(b) || error("PAIR: lengths")
    d = Float64.(a) .- Float64.(b)
    wins = count(>(0), d); med = median_val(d); p = wilcoxon_p(d)
    return PairTest(wins, med, p, wins >= MIN_WINS && med > 0 && p < ALPHA)
end
fmt(t::PairTest) = @sprintf("wins %2d/%d  median_diff %+.2f  p %.6f  -> %s", t.wins, N_EVAL, t.med, t.p, t.pass ? "PASS" : "FAIL")

# Probe gate over lineages: (:INSUFFICIENT, n_valid, n_pass) or (true / false, n_valid, n_pass).
function probe_gate(ns::Vector{Int}, flips::Vector{Float64}, deltas::Vector{Float64})
    n_valid = count(>=(PROBE_MIN_STEPS), ns)
    n_pass = count(k -> ns[k] >= PROBE_MIN_STEPS && flips[k] >= PROBE_MIN_FLIP && deltas[k] >= PROBE_MIN_DELTA, 1:length(ns))
    n_valid < PROBE_MIN_VALID && return (:INSUFFICIENT, n_valid, n_pass)
    return (n_pass >= PROBE_MIN_PASS, n_valid, n_pass)
end
probe_rates(p::Probe) = p.n == 0 ? (0.0, 0.0) : (p.nflip / p.n, p.dsum / p.n)
function probe_cause(r::ReevalResult)
    isempty(r.inds) && return :extinct
    sum(x.steps for x in r.inds) < PROBE_MIN_STEPS && return :survival_steps
    return :vision_nonunique
end
# NC-S5 / NC-S6 verdict of a probe negative control.
probe_nc_verdict(n::Integer, diff::Integer) = (n > 0 && diff == 0) ? :PASS : :INVALID

function overall_gate(; invalid::Vector{String}, gen0_empty::Int, probe_live, e2a::Bool, e2b::Bool, e3a::Bool, e3b::Bool)
    probe_live[1] === :INSUFFICIENT && push!(invalid, "INSUFFICIENT_PROBE_STEPS")
    isempty(invalid) || return "INVALID [" * join(invalid, ", ") * "]"
    gen0_empty > MAX_GEN0_COLLAPSE && return "HOLD_GEN0_COLLAPSE"
    e2c = probe_live[1] === true
    (e2a && e2b && e2c) || return "HOLD_NO_SPATIAL_GAIN"
    (e3a && e3b) && return "PHASE2_SPATIAL_PASS"
    return "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]"
end
function expr_gate(signed_vs_ref::Bool, probe_ref, r2a::Bool, r2b::Bool)
    probe_ref[1] === :INSUFFICIENT && return "REF14_PROBE_INSUFFICIENT"
    signed_vs_ref && return "SIGNED_BEATS"
    (r2a && r2b && probe_ref[1] === true) && return "NOT_DETECTED_ADOPT_REF14"
    return "REF14_R2_FAIL"
end

# ================================================================ ledger (§3.2)
struct LedgerEntry
    what::String
    cell_B::Union{Nothing,NTuple{3,Float64}}
    gen0::Union{Nothing,NTuple{4,Int}}
    expected::BigFloat
    actual::BigFloat
end
function verify_ledger(es::Vector{LedgerEntry})
    se = SC.bf(0.0); sa = SC.bf(0.0); sr = SC.bf(0.0)
    for e in es
        if e.cell_B === nothing
            check_gen0_capital(e.expected, "$(e.what) (recorded)"); check_gen0_capital(e.actual, "$(e.what) (actual)")
        end
        recomp = e.cell_B === nothing ? exact_total(SC.ref_fresh(e.gen0[1])) : (z = SC.bf(RESERVOIR); SC.add!(z, SC.exsum(e.cell_B)); z)
        recomp == e.expected || error("LEDGER: $(e.what): recorded capital != RESERVOIR + sum(cell_B)")
        e.actual == e.expected || error("LEDGER: $(e.what): initial world total != its capital")
        SC.add!(se, e.expected); SC.add!(sa, e.actual); SC.add!(sr, recomp)
    end
    (se == sa && se == sr) || error("LEDGER: sums differ")
    return (length(es), Float64(se))
end
# ================================================================ GS-0 checks (freeze, unchanged_refs, NC record, fingerprint)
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
function check_entries(es::Vector{Tuple{String,String}}, n::Int, what::String; shaf = relsha)
    length(es) == n || error("FREEZE: $what has $(length(es)) entries, expected $n")
    for (h, rel) in es
        length(h) == 64 || error("FREEZE: $what: $rel sha is not 64 hex")
        shaf(rel) == h || error("FREEZE: $what: $rel sha mismatch")
    end
    return n
end
function unchanged_refs()
    t = TOML.parsefile(joinpath(HERE, "predictions.toml"))
    return [(String(v), String(k)) for (k, v) in sort(collect(t["unchanged_refs"]); by = first)]
end
script_shas() = (run = sha_file(joinpath(HERE, "s95_0_run.jl")), nc = sha_file(joinpath(HERE, "neg_controls.jl")),
                 core = sha_file(joinpath(HERE, "s95_0_core.jl")))
function check_nc_record(text::AbstractString, shas)
    occursin(r"(?m)^verdict = ALL_18_NC_PASS$", text) || error("NC-RECORD: verdict is not ALL_18_NC_PASS")
    # each of NC-S1..NC-S18 has exactly one PASS line, and there are no other NC result lines
    for k in 1:18
        n = count(_ -> true, eachmatch(Regex("(?m)^NC-S$k +PASS : "), text))
        n == 1 || error("NC-RECORD: NC-S$k has $n PASS lines (exactly 1 required)")
    end
    nall = count(_ -> true, eachmatch(r"(?m)^NC-S\d+ +(PASS|FAIL) : ", text))
    nall == 18 || error("NC-RECORD: $nall NC result lines (exactly 18 required)")
    m = match(r"(?m)^script_sha256 run=([0-9a-f]{64}) nc=([0-9a-f]{64}) core=([0-9a-f]{64})$", text)
    m === nothing && error("NC-RECORD: no script_sha256 line")
    (m.captures[1] == shas.run && m.captures[2] == shas.nc && m.captures[3] == shas.core) ||
        error("NC-RECORD: script_sha256 differs from the scripts on disk")
    return true
end
function fingerprint_text(shas, fz::String, fzd::String, smoke_sha::String, gs::Vector{Pair{String,Bool}})
    return "run=$(shas.run)\nnc=$(shas.nc)\ncore=$(shas.core)\nfreeze_s95_0=$fz\nfreeze_s95_0_dev=$fzd\nsmoke_out=$smoke_sha\n" *
           "gs=" * join(["$(k):$(v ? "PASS" : "FAIL")" for (k, v) in gs], ",") * "\n"
end
function check_fingerprint(text::AbstractString, shas, fz::String, fzd::String, smoke_sha::String)
    kv = Dict{String,String}()
    for ln in split(text, '\n'); isempty(ln) && continue; k, v = split(ln, '='; limit = 2); kv[k] = v; end
    get(kv, "run", "") == shas.run || error("FINGERPRINT: run sha")
    get(kv, "nc", "") == shas.nc || error("FINGERPRINT: nc sha")
    get(kv, "core", "") == shas.core || error("FINGERPRINT: core sha")
    get(kv, "freeze_s95_0", "") == fz || error("FINGERPRINT: freeze-s95-0 sha")
    get(kv, "freeze_s95_0_dev", "") == fzd || error("FINGERPRINT: freeze-s95-0-dev sha")
    get(kv, "smoke_out", "") == smoke_sha || error("FINGERPRINT: smoke.out sha")
    get(kv, "gs", "") == join(["GS-$k:PASS" for k in 0:5], ",") || error("FINGERPRINT: GS-0..GS-5 not all PASS")
    return true
end
function gs0(mode::Symbol; say = println)
    fz = joinpath(LAB, "experiments", "freeze-s95-0.txt"); fzd = joinpath(LAB, "experiments", "freeze-s95-0-dev.txt")
    n1 = check_entries(parse_freeze(fz), 2, "freeze-s95-0.txt")
    n2 = check_entries(parse_freeze(fzd), 5, "freeze-s95-0-dev.txt")
    refs = unchanged_refs()
    n3 = check_entries(refs, 9, "[unchanged_refs]")
    shas = script_shas()
    ncp = joinpath(OUT, "neg_controls.out")
    isfile(ncp) || error("NC-RECORD: out/neg_controls.out missing")
    check_nc_record(read(ncp, String), shas)
    say(@sprintf("GS-0 freeze-s95-0 %d/2 OK, freeze-s95-0-dev %d/5 OK, [unchanged_refs] %d/9 OK, neg_controls.out ALL_18_NC_PASS with matching script_sha256",
                 n1, n2, n3))
    if mode === :run
        fp = joinpath(OUT, "smoke.fingerprint"); so = joinpath(OUT, "smoke.out")
        (isfile(fp) && isfile(so)) || error("FINGERPRINT: out/smoke.fingerprint or out/smoke.out missing")
        check_fingerprint(read(fp, String), shas, sha_file(fz), sha_file(fzd), sha_file(so))
        say("GS-0 smoke.fingerprint matches (scripts, freeze files, smoke.out, GS-0..GS-5 PASS)")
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
# threaded: lineages in parallel tasks; else one thread, arms / slots / conditions in reverse order (determinism audit).
function run_experiment(seeds::Vector{Int}, G::Int; threaded::Bool = true, donors = nothing, trace0::Bool = false)
    donors === nothing && (donors = make_donors(seeds, G; threaded = threaded))
    reg = Registry(seeds, ARMS)
    keys_ = [(s, a) for s in seeds for a in ARMS]
    lins = Dict{Tuple{Int,String},Lineage}()
    if threaded
        tasks = [Threads.@spawn run_lineage(k[1], k[2], G, donors, reg; trace0 = trace0) for k in keys_]
        for (j, t) in enumerate(tasks); lins[keys_[j]] = fetch(t); end
    else
        buf = SimBuf()
        for k in reverse(keys_); lins[k] = run_lineage(k[1], k[2], G, donors, reg; buf = buf, slot_rev = true, trace0 = trace0); end
    end
    snaps = Dict{Tuple{Int,String},Vector{SnapEntry}}()
    for s in seeds, a in (threaded ? ARMS : reverse(ARMS)); snaps[(s, a)] = make_snapshot(lins[(s, a)], G, reg); end
    rkeys = [(s, c) for s in seeds for c in REEVALS]
    reevals = Dict{Tuple{Int,String},ReevalResult}()
    if threaded
        tasks = [Threads.@spawn run_reeval(k[1], k[2], snaps[(k[1], REEVAL_DEF[k[2]][1])], G, donors) for k in rkeys]
        for (j, t) in enumerate(tasks); reevals[rkeys[j]] = fetch(t); end
    else
        buf = SimBuf()
        for k in reverse(rkeys)
            reevals[k] = run_reeval(k[1], k[2], snaps[(k[1], REEVAL_DEF[k[2]][1])], G, donors; buf = buf, slot_rev = true)
        end
    end
    # every condition of a group used its snapshot (NC-S17 check on the real run)
    for ((s, c), r) in reevals; verify_snapshot_use(snaps[(s, REEVAL_DEF[c][1])], r.used); end
    return Experiment(seeds, G, donors, lins, snaps, reevals, reg)
end

function all_inds(ex::Experiment)
    v = IndResult[]
    for L in values(ex.lins), gr in L.gens; append!(v, gr.inds); end
    for r in values(ex.reevals); append!(v, r.inds); end
    return v
end
function integrity(ex::Experiment)
    inds = all_inds(ex)
    maxerr = maximum((r.maxerr for r in inds); init = 0.0)
    cls = Dict(:legal_zero => 0, :illegal_zero => 0, :illegal_charge => 0, :normal => 0)
    for r in inds, (k, v) in r.classes; cls[k] += v; end
    es = [LedgerEntry("ind $(k)", r.cap, r.dirs, r.ledger[1], r.ledger[2]) for (k, r) in enumerate(inds)]
    ledger_ok = try; verify_ledger(es); true; catch; false; end
    se = SC.bf(0.0); for e in es; SC.add!(se, e.expected); end
    n_settle = sum(length(r.spores) for r in inds; init = 0)
    kc = sum(r.kc_viol for r in inds; init = 0); iv = sum(r.input_viol for r in inds; init = 0)
    return (maxerr = maxerr, classes = cls, ledger_ok = ledger_ok, ledger_n = length(es), ledger_sum = Float64(se), n_settle = n_settle,
            kc_viol = kc, input_viol = iv, n_worlds = length(inds))
end

score_vec(ex, cond) = [ex.reevals[(s, cond)].score for s in ex.seeds]
function probe_vecs(ex, cond)
    ns = Int[]; fl = Float64[]; de = Float64[]
    for s in ex.seeds
        p = ex.reevals[(s, cond)].probe; f, d = probe_rates(p)
        push!(ns, p.n); push!(fl, f); push!(de, d)
    end
    return ns, fl, de
end
node_name(k) = ("s_E", "s_W", "s_S", "s_N", "s_intero", "b_const", "h1", "h2", "h3", "ctl_E", "ctl_W", "ctl_S", "ctl_N", "ctl_retract")[k]
topo(c::Circuit) = isempty(c) ? "(no edges)" : join(["$(node_name(u))->$(node_name(v))($(w > 0 ? "+" : "-"))" for (u, v, w) in c], " ")

function corr(a::Vector{Int}, b::Vector{Int})
    n = length(a); n == length(b) || return NaN; n < 2 && return NaN
    ma = sum(a) / n; mb = sum(b) / n
    sab = sum((a[i] - ma) * (b[i] - mb) for i in 1:n); saa = sum((x - ma)^2 for x in a); sbb = sum((x - mb)^2 for x in b)
    (saa == 0 || sbb == 0) && return NaN
    return sab / sqrt(saa * sbb)
end
function runlen(v::Vector{Int})
    runs = Int[]; k = 0
    for x in v
        if x == 1; k += 1; elseif k > 0; push!(runs, k); k = 0; end
    end
    k > 0 && push!(runs, k)
    return isempty(runs) ? 0.0 : sum(runs) / length(runs)
end
# GS-5 / §5.4: the YOKED-2D donor streams, the cyclic shifts and the residual correlation with the own vision.
function yoked_audit(ex::Experiment; say = println)
    ok = true; shifts = Int[]; cors_own = Float64[]; cors_seg = Float64[]
    for s in ex.seeds, g in 0:ex.G
        dn = ex.donors[(s, g)]; V = dn.vis_rec
        length(V) == T_GEN || (ok = false)
        on = [sum(v[d] for v in V) / T_GEN for d in 1:4]
        rl = [runlen([v[d] for v in V]) for d in 1:4]
        seg = [[sum(V[t][d] for t in (k-1)*SC.T_SEG+1:k*SC.T_SEG) / SC.T_SEG for d in 1:4] for k in 1:4]
        if s == ex.seeds[1] && (g <= 1 || g == ex.G)
            say(@sprintf("  donor (%d, g %2d): restarts %d  ON E/W/S/N %.3f %.3f %.3f %.3f  runlen %.1f %.1f %.1f %.1f  seg-ON(E) %.2f %.2f %.2f %.2f",
                         s, g, dn.restarts, on..., rl..., (seg[k][1] for k in 1:4)...))
        end
        if s == ex.seeds[1] && (g <= 1 || g == ex.G)
            sh1 = yoked_shift(s, g, 1); Y1 = [V[mod(t - 1 + sh1, T_GEN)+1] for t in 1:T_GEN]
            say(@sprintf("    slot 1 shift %d: shifted-stream seg-ON(E) %.2f %.2f %.2f %.2f", sh1,
                         (sum(Y1[t][1] for t in (k-1)*SC.T_SEG+1:k*SC.T_SEG) / SC.T_SEG for k in 1:4)...))
        end
        for slot in 1:N_POP
            sh = yoked_shift(s, g, slot); push!(shifts, sh)
            (250 <= sh <= 750) || (ok = false)
            # the shifted stream vs the unshifted donor (residual cross-segment correlation), direction-wise
            ys = [V[mod(t - 1 + sh, T_GEN)+1] for t in 1:T_GEN]
            for d in 1:4
                c = corr([v[d] for v in ys], [v[d] for v in V]); isnan(c) || push!(cors_seg, c)
            end
        end
    end
    # yoked individuals: the vision bits fed vs their own vision (lineage YOKED arm and the YOKED re-evaluations)
    for L in values(ex.lins)
        ARM_DEF[L.arm][2] === :yoked || continue
        for gr in L.gens, r in gr.inds, d in 1:4
            c = corr([v[d] for v in r.inp_rec], [v[d] for v in r.vis_rec]); isnan(c) || push!(cors_own, c)
        end
    end
    for r in values(ex.reevals)
        REEVAL_DEF[r.cond][2] === :yoked || continue
        for x in r.inds, d in 1:4
            c = corr([v[d] for v in x.inp_rec], [v[d] for v in x.vis_rec]); isnan(c) || push!(cors_own, c)
        end
    end
    for s in ex.seeds
        r = ex.reevals[(s, "REEVAL_LIVE")]; st = sum((x.steps for x in r.inds); init = 0)
        st == 0 && continue
        on = [sum(x.vis_on[d] for x in r.inds) / st for d in 1:4]
        s == ex.seeds[1] && say(@sprintf("  REEVAL_LIVE own vision (%d, %d living heads): ON E/W/S/N %.3f %.3f %.3f %.3f", s, st, on...))
    end
    mabs(v) = isempty(v) ? NaN : sum(abs, v) / length(v)
    say(@sprintf("  shifts: %d slots, min %d max %d (range [250, 750]: %s)", length(shifts), minimum(shifts), maximum(shifts),
                 all(x -> 250 <= x <= 750, shifts)))
    say(@sprintf("  residual corr(shifted donor, donor) mean|r| %.4f over %d streams; corr(yoked input, own vision) mean|r| %.4f over %d",
                 mabs(cors_seg), length(cors_seg), mabs(cors_own), length(cors_own)))
    return ok && all(isfinite, cors_seg) && all(isfinite, cors_own) && !isempty(cors_seg)
end

function lineage_summary(ex::Experiment, s::Int, a::String)
    L = ex.lins[(s, a)]
    last = L.gens[end]
    inds = last.inds
    n = length(inds)
    me = n == 0 ? 0.0 : sum(length(r.circuit) for r in inds) / n
    vision_e = n == 0 ? 0.0 : count(r -> any(e -> e[1] <= 4, r.circuit), inds) / n
    retr = n == 0 ? 0.0 : count(r -> any(e -> e[2] == 14, r.circuit), inds) / n
    tr = n == 0 ? 0.0 : sum(r.track for r in inds) / (n * T_GEN)
    st = n == 0 ? 0.0 : sum(r.steps for r in inds) / n
    io = sum(r.intero_on for r in inds; init = 0) / max(1, sum(r.steps for r in inds; init = 0))
    banks = [length(gr.bank) for gr in L.gens]
    return (banks = banks, mean_edges = me, vision_edge = vision_e, retract = retr, track = tr, steps = st, intero = io)
end

function report(ex::Experiment, say; full::Bool)
    say("== lineages (bank sizes per generation; final generation: mean edges, vision-edge / ctl_retract possession, track, steps, s_intero=1)")
    for s in ex.seeds, a in ARMS
        q = lineage_summary(ex, s, a)
        bs = length(q.banks) <= 8 ? join(q.banks, " ") : join(q.banks[1:4], " ") * " .. " * join(q.banks[end-2:end], " ")
        say(@sprintf("%d %-18s banks [%s]  edges %.2f  vis-edge %.2f  retract %.2f  track %.3f  steps %.0f  intero1 %.3f",
                     s, a, bs, q.mean_edges, q.vision_edge, q.retract, q.track, q.steps, q.intero))
    end
    say("== re-evaluation (score = spores paid by up to 12 individuals; track; living steps; probe n / flip_rate / delta_dir)")
    for s in ex.seeds, c in REEVALS
        r = ex.reevals[(s, c)]; f, d = probe_rates(r.probe)
        tr = isempty(r.inds) ? 0.0 : sum(x.track for x in r.inds) / (length(r.inds) * T_GEN)
        pstr = REEVAL_DEF[c][4] === :flip ? @sprintf("  probe n %d flip %.3f delta %.3f", r.probe.n, f, d) : ""
        diag = c in ("REEVAL_NOCTL", "EVOLVED_NOMUT") ? "  [diagnostic only]" : ""
        say(@sprintf("%d %-22s n_ind %2d  score %4d  track %.3f  steps %6d%s%s", s, c, length(r.inds), r.score, tr,
                     sum((x.steps for x in r.inds); init = 0), pstr, diag))
    end
    s1 = ex.seeds[1]
    say("== representative acquired circuits (seed $s1, final bank, most frequent child circuits)")
    for a in ARMS
        bank = ex.lins[(s1, a)].gens[end].bank
        cnt = Dict{Circuit,Int}()
        for sp in bank; cnt[sp.circuit] = get(cnt, sp.circuit, 0) + 1; end
        top = sort(collect(cnt); by = x -> (-x[2], x[1]))
        say("  $a: $(length(bank)) spores, $(length(cnt)) distinct circuits")
        for (c, k) in top[1:min(3, length(top))]; say("    x$k  [$(length(c)) edges] $(topo(c))"); end
    end
end

# ================================================================ modes
function digests(ex::Experiment)
    d = Dict{String,String}()
    for ((s, a), L) in ex.lins; d["lin $s $a"] = L.digest; end
    for ((s, c), r) in ex.reevals; d["re $s $c"] = r.digest; end
    return d
end

function gs3(ex::Experiment, say)
    s = ex.seeds[1]; ok = true; oks = true; npre = 0
    for slot in 1:N_POP
        rs = Dict(a => ex.lins[(s, a)].gens[1].inds[slot] for a in ARMS)
        fc = rs["SPATIAL_LIVE_MUT"].first_cut
        for a in ARMS
            r = rs[a]
            r.first_cut == fc || (ok = false)
            n = fc < 0 ? length(r.trace) : fc
            (length(r.trace) >= n && r.trace[1:n] == rs["SPATIAL_LIVE_MUT"].trace[1:n] && r.pre_first == rs["SPATIAL_LIVE_MUT"].pre_first) ||
                (ok = false)
            npre = max(npre, n)
        end
        for a in SIGNED3
            (length(rs[a].trace) == rs[a].steps && rs[a].trace == rs["SPATIAL_LIVE_MUT"].trace) || (oks = false)
            rs[a].steps == rs["SPATIAL_LIVE_MUT"].steps || (oks = false)
        end
    end
    b0 = Dict(a => ex.lins[(s, a)].gens[1].bank for a in SIGNED3)
    bank_ok = all(a -> length(b0[a]) == length(b0["SPATIAL_LIVE_MUT"]) &&
                       all(k -> same_content(b0[a][k], b0["SPATIAL_LIVE_MUT"][k]), 1:length(b0[a])), SIGNED3)
    fcs = [ex.lins[(s, "SPATIAL_LIVE_MUT")].gens[1].inds[k].first_cut for k in 1:N_POP]
    say(@sprintf("GS-3 Gen 0 (seed %d, 12 slots): 5 arms identical up to the first cut (first cut steps %s): %s; signed 3 arms all 1000-step world digests identical: %s; bank_0 (%d spores, owner excluded) identical: %s",
                 s, join(fcs, ","), ok, oks, length(b0["SPATIAL_LIVE_MUT"]), bank_ok))
    return ok && oks && bank_ok
end

function main_smoke()
    MODE[] = :smoke
    mkpath(OUT)
    lines = String[]; say(x) = (push!(lines, x); println(x))
    say("== S95-0 smoke (synthetic seed $SMOKE_SEED, G = $G_SMOKE, re-evaluation g = $G_SMOKE from bank_$(G_SMOKE - 1)), threads = $(Threads.nthreads()), julia $VERSION")
    say("phenomenal_claim = not_certified")
    gs = Pair{String,Bool}[]
    local shas
    try
        shas = gs0(:smoke; say = say); push!(gs, "GS-0" => true)
    catch e
        say("GS-0 FAIL: " * sprint(showerror, e)); push!(gs, "GS-0" => false)
        shas = script_shas()
    end
    seeds = [SMOKE_SEED]; G = G_SMOKE
    t0 = time()
    ex = nothing; gs1 = false; gs2 = false
    try
        ex = run_experiment(seeds, G; threaded = true, trace0 = true)
        say(@sprintf("main run (threaded) %.1f s", time() - t0))
        it = integrity(ex)
        # the classifier sees both zero-charge classes (synthetic records) and the real run has no illegal one
        cls_ok = settle_class(0, 0.0) === :legal_zero && settle_class(3, 0.0) === :illegal_zero && settle_class(3, 3 * P_EDGE) === :normal
        gs1 = it.maxerr < MAX_CONS_ERR && it.ledger_ok && it.classes[:illegal_zero] == 0 && it.classes[:illegal_charge] == 0 &&
              it.kc_viol == 0 && it.input_viol == 0 && cls_ok && it.n_settle > 0
        say(@sprintf("GS-1 settlements %d all 2400-bit verified; legal zero-edge (n=0, charged=0) %d, illegal nonzero-edge zero charge %d, illegal charge on 0 edges %d (classifier both classes: %s); worlds %d, max per-world conservation error %.3e (< 1e-9); external capital ledger %d worlds exact: %s (sum %.6f); KC audit violations %d; input audit violations %d -> %s",
                     it.n_settle, it.classes[:legal_zero], it.classes[:illegal_zero], it.classes[:illegal_charge], cls_ok, it.n_worlds,
                     it.maxerr, it.ledger_n, it.ledger_ok, it.ledger_sum, it.kc_viol, it.input_viol, gs1 ? "PASS" : "FAIL"))
        fin = all(r -> isfinite(r.maxerr), all_inds(ex)) && length(ex.reevals) == 10 && length(ex.lins) == 5
        pl = ex.reevals[(SMOKE_SEED, "REEVAL_LIVE")]; pr = ex.reevals[(SMOKE_SEED, "REEVAL_REF14_LIVE")]
        fl, dl = probe_rates(pl.probe); fr, dr = probe_rates(pr.probe)
        probe_ran = pl.probe.n > 0 && pr.probe.n > 0
        gs2 = fin && probe_ran
        say(@sprintf("GS-2 5 arms x G=%d and 10 re-evaluations at g=%d valid/finite: %s; probe REEVAL_LIVE n_unique %d flip_rate %.3f delta_dir %.3f (cause if < 100: %s); REEVAL_REF14_LIVE n_unique %d flip_rate %.3f delta_dir %.3f (cause if < 100: %s) -> %s",
                     G, G, fin, pl.probe.n, fl, dl, pl.probe.n >= PROBE_MIN_STEPS ? "-" : string(probe_cause(pl)),
                     pr.probe.n, fr, dr, pr.probe.n >= PROBE_MIN_STEPS ? "-" : string(probe_cause(pr)), gs2 ? "PASS" : "FAIL"))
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
            d1 = digests(ex); d2 = digests(ex2)
            g4 = d1 == d2 && length(d1) == 15
            say(@sprintf("GS-4 single-thread reverse order (arms, slots, conditions reversed; %.1f s): %d/15 digests bit-identical (5 lineages + 10 re-evaluations), donors identical: %s -> %s",
                         time() - t1, count(k -> get(d2, k, "") == d1[k], collect(keys(d1))),
                         all(k -> ex.donors[k].final_digest == ex2.donors[k].final_digest && ex.donors[k].vis_rec == ex2.donors[k].vis_rec, collect(keys(ex.donors))),
                         g4 ? "PASS" : "FAIL"))
            g4 = g4 && all(k -> ex.donors[k].vis_rec == ex2.donors[k].vis_rec, collect(keys(ex.donors)))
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
        report(ex, say; full = false)
    end
    allp = all(last, gs)
    say("smoke = " * join(["$(k) $(v ? "PASS" : "FAIL")" for (k, v) in gs], ", "))
    say("verdict = " * (allp ? "SMOKE_PASS" : "SMOKE_FAIL"))
    so = joinpath(OUT, "smoke.out")
    write(so, join(lines, "\n") * "\n")
    if allp
        fz = sha_file(joinpath(LAB, "experiments", "freeze-s95-0.txt")); fzd = sha_file(joinpath(LAB, "experiments", "freeze-s95-0-dev.txt"))
        write(joinpath(OUT, "smoke.fingerprint"), fingerprint_text(script_shas(), fz, fzd, sha_file(so), gs))
    else
        isfile(joinpath(OUT, "smoke.fingerprint")) && error("smoke failed: a stale out/smoke.fingerprint exists (not written over)")
    end
    return allp
end

# P3-2: the one-time start record of the run, created atomically (O_CREAT | O_EXCL) after GS-0 and before any evaluation
# seed is touched. It is never removed: an existing lock or out/s95_0.out refuses every later start.
const RUN_LOCK = joinpath(OUT, "s95_0.run.lock")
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
    "run=$(shas.run)\nnc=$(shas.nc)\ncore=$(shas.core)\n" *
    "freeze_s95_0=$(sha_file(joinpath(LAB, "experiments", "freeze-s95-0.txt")))\n" *
    "freeze_s95_0_dev=$(sha_file(joinpath(LAB, "experiments", "freeze-s95-0-dev.txt")))\n"

function main_run()
    MODE[] = :run
    lines = String[]; say(x) = (push!(lines, x); println(x))
    outp = joinpath(OUT, "s95_0.out")
    isfile(outp) && error("RUN: out/s95_0.out exists; the evaluation seeds are consumed once")
    ispath(RUN_LOCK) && error("RUN: out/s95_0.run.lock exists; a run has already started")
    say("== S95-0 run (evaluation seeds $(EVAL_SEEDS[1])..$(EVAL_SEEDS[end]), G = $G_RUN, re-evaluation g = $G_RUN from bank_$(G_RUN - 1)), threads = $(Threads.nthreads()), julia $VERSION")
    say("phenomenal_claim = not_certified")
    invalid = String[]
    verdict = "INVALID [EXECUTION]"
    try
        shas = gs0(:run; say = say)
        acquire_run_lock(RUN_LOCK, outp, run_lock_info(shas))
        say("start record out/s95_0.run.lock created (exclusive)")
        t0 = time()
        ex = run_experiment(EVAL_SEEDS, G_RUN; threaded = true)
        say(@sprintf("main run (threaded) %.1f s", time() - t0))
        it = integrity(ex)
        it.maxerr < MAX_CONS_ERR || push!(invalid, "CONSERVATION")
        it.ledger_ok || push!(invalid, "LEDGER")
        (it.classes[:illegal_zero] == 0 && it.classes[:illegal_charge] == 0) || push!(invalid, "ILLEGAL_ZERO_CHARGE")
        (it.kc_viol == 0 && it.input_viol == 0) || push!(invalid, "AUDIT")
        say(@sprintf("E0 settlements %d (legal zero-edge %d, illegal zero charge %d), worlds %d, max per-world conservation error %.3e, ledger exact %s (%d worlds), KC/input audit violations %d/%d",
                     it.n_settle, it.classes[:legal_zero], it.classes[:illegal_zero], it.n_worlds, it.maxerr, it.ledger_ok, it.ledger_n,
                     it.kc_viol, it.input_viol))
        # representative determinism: 950001, 950002 x 5 arms (10/80) and x 10 re-evaluations (20/160), one thread, reversed
        t1 = time()
        exr = run_experiment(DET_SEEDS, G_RUN; threaded = false)
        dl = [ex.lins[k].digest == exr.lins[k].digest for k in keys(exr.lins)]
        dr = [ex.reevals[k].digest == exr.reevals[k].digest for k in keys(exr.reevals)]
        say(@sprintf("determinism (single thread, reversed; %.1f s): lineages %d/%d, re-evaluations %d/%d bit-identical",
                     time() - t1, count(dl), length(dl), count(dr), length(dr)))
        (all(dl) && all(dr) && length(dl) == 10 && length(dr) == 20) || push!(invalid, "DETERMINISM")
        gen0_empty = count(s -> isempty(ex.lins[(s, "SPATIAL_LIVE_MUT")].gens[1].bank), EVAL_SEEDS)
        say("E1 SPATIAL_LIVE_MUT Gen 0 empty banks: $gen0_empty/16 (collapse at >= 4)")
        live = score_vec(ex, "REEVAL_LIVE")
        e2a = pair_test(live, score_vec(ex, "REEVAL_OFF")); e2b = pair_test(live, score_vec(ex, "REEVAL_YOKED_2D"))
        e3a = pair_test(live, score_vec(ex, "EVOLVED_OFF")); e3b = pair_test(live, score_vec(ex, "EVOLVED_YOKED"))
        ns, fl, de = probe_vecs(ex, "REEVAL_LIVE"); pg = probe_gate(ns, fl, de)
        ref = score_vec(ex, "REEVAL_REF14_LIVE")
        r2a = pair_test(ref, score_vec(ex, "REEVAL_REF14_OFF")); r2b = pair_test(ref, score_vec(ex, "REEVAL_REF14_YOKED_2D"))
        nsr, flr, der = probe_vecs(ex, "REEVAL_REF14_LIVE"); pgr = probe_gate(nsr, flr, der)
        sx = pair_test(live, ref)
        say("scores REEVAL_LIVE $(live)")
        for c in REEVALS[2:end]; say(@sprintf("scores %-22s %s", c, score_vec(ex, c))); end
        say("E2a REEVAL_LIVE > REEVAL_OFF       " * fmt(e2a))
        say("E2b REEVAL_LIVE > REEVAL_YOKED_2D  " * fmt(e2b))
        say("E2c probe: valid lineages $(pg[2])/16, passing $(pg[3])/16 -> $(pg[1] === :INSUFFICIENT ? "INVALID [INSUFFICIENT_PROBE_STEPS]" : pg[1] ? "PASS" : "FAIL")")
        for (k, s) in enumerate(EVAL_SEEDS)
            r = ex.reevals[(s, "REEVAL_LIVE")]
            say(@sprintf("    %d n_unique %5d flip_rate %.3f delta_dir %+.3f%s", s, ns[k], fl[k], de[k],
                         ns[k] < PROBE_MIN_STEPS ? "  [short: $(probe_cause(r))]" : ""))
        end
        say("E3a REEVAL_LIVE > EVOLVED_OFF      " * fmt(e3a))
        say("E3b REEVAL_LIVE > EVOLVED_YOKED    " * fmt(e3b))
        say("R2a REEVAL_REF14_LIVE > REEVAL_REF14_OFF       " * fmt(r2a))
        say("R2b REEVAL_REF14_LIVE > REEVAL_REF14_YOKED_2D  " * fmt(r2b))
        say("R2c REF14 probe: valid lineages $(pgr[2])/16, passing $(pgr[3])/16 -> $(pgr[1] === :INSUFFICIENT ? "UNDECIDED (REF14_PROBE_INSUFFICIENT)" : pgr[1] ? "PASS" : "FAIL")")
        for (k, s) in enumerate(EVAL_SEEDS)
            nsr[k] < PROBE_MIN_STEPS && say(@sprintf("    %d n_unique %5d [short: %s]", s, nsr[k], probe_cause(ex.reevals[(s, "REEVAL_REF14_LIVE")])))
        end
        say("E_EXPR REEVAL_LIVE > REEVAL_REF14_LIVE  " * fmt(sx))
        expr = expr_gate(sx.pass, pgr, r2a.pass, r2b.pass)
        verdict = overall_gate(; invalid = invalid, gen0_empty = gen0_empty, probe_live = pg, e2a = e2a.pass, e2b = e2b.pass,
                               e3a = e3a.pass, e3b = e3b.pass)
        say("E_EXPR = $expr")
        say("E_EXPR pair test REEVAL_LIVE > REEVAL_REF14_LIVE (recorded apart from E_EXPR) = $(sx.pass ? "PASS" : "FAIL")")
        say("GS-5 / YOKED-2D audit:"); yoked_audit(ex; say = say)
        report(ex, say; full = true)
    catch e
        e isa RunLockError && rethrow()                 # refused start: nothing was evaluated, nothing is written
        say("EXCEPTION: " * sprint(showerror, e))
        verdict = "INVALID [EXECUTION: " * first(sprint(showerror, e), 200) * "]"
    end
    say("verdict = $verdict")
    write(outp, join(lines, "\n") * "\n")
    return verdict
end

function main(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && error("usage: --mode smoke | --mode run")
    m = args[i+1]
    m == "smoke" && return main_smoke() ? 0 : 1
    m == "run" && return startswith(main_run(), "INVALID") ? 1 : 0
    error("mode $m")
end

end # module

if abspath(PROGRAM_FILE) == @__FILE__
    exit(S950Run.main(ARGS))
end
