# S92-2 run (discussion/specs/S92-2-draft-structural-spore.md r2; predictions frozen in predictions.toml / experiments/freeze-s92-2.txt).
# Stage 2: the structural spore = a connected k = 3 live-cell patch of the parent (values copied, never computed) + the parent's
# duplicate-free unit wire set (every edge, dormant ones included, paid P_EDGE = 2^-7 mu per edge), settled atomically at the end of
# a living step under the independent 2400-bit gate verify_spore_settlement!, germinated once (SporeRegistry) into a fresh world
# (reservoir 300.0, spontaneous = false) whose circuit is built from the wires only. Primary arms STD_22, EMPTY_0, SHUF_22 (24 seeds
# each: same_env 922001..922012, indep_env 922013..922024); diagnostics STD_22_ALT_PATCH (lex-max patch) and PARENT_MULTI DIV / NODIV.
# smoke: frozen92_2 + GS-1..GS-6 on the test seeds 929201..929204 only.
# run: run_prechecks (frozen92_2, out/neg_controls.out, GS-1..GS-6; every file read inside try: a failure records E0: MISS and
# stage2_gate: INVALID, or STOP_REDESIGN on a confirmed unexpected NC acceptance, and stops), then 72 primary pairs + 24 alt-patch
# pairs + 24 parent-multi runs (dynamic worker pool) and a full reverse-order single-thread rerun of the 72 primary pairs, E0-E3 and
# the 5-way stage2_gate to out/s92_2.out. run is not executed before the independent I-R ACCEPT; the evaluation seeds are driven by
# run only (check_seed).
# Engine: core/one_life.jl's _live copied from its source text with LabCore.step_s91b! (the S91b draw hook) and
# step!(w, (), Ctl(may_divide = _ -> allow_div)); the only insertion is a read-only harvest meter. core/, rust/, formal/ and the earlier
# experiments are not changed. The 2400-bit checks run under setprecision(BigFloat, 2400) (the global value bed_mem.jl sets once; asserted).
# Negative-control flags (Inj922) default to off; production never sets them. phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 12 experiments/s92_2_structural_spore/s92_2_run.jl [smoke|run]

using SHA
using Printf
using TOML

const S922 = @__DIR__
const LAB922 = normpath(joinpath(S922, "..", ".."))
const OUT922 = joinpath(S922, "out")
# bootstrap guard (I-R P4): a load failure of the unchanged references read at top level (the adapter include, core/one_life.jl)
# is recorded under run as E0: MISS / stage2_gate: INVALID in out/s92_2.out and stdout before any evaluation, then exits 0.
const RUN_MODE922 = abspath(PROGRAM_FILE) == abspath(@__FILE__) && !isempty(ARGS) && ARGS[1] == "run"
function bootstrap_fail922(e, what)
    RUN_MODE922 || rethrow(e)
    m = first(replace(sprint(showerror, e), '\n' => ' '), 400)
    txt = "E0 required check failed: bootstrap: $what: $m\nE0: MISS; stage2_gate: INVALID\n"
    try; mkpath(OUT922); write(joinpath(OUT922, "s92_2.out"), txt); catch; end
    print(stdout, txt); flush(stdout)
    exit(0)
end
try
    include(joinpath(LAB922, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl"))   # Main: LabCore, AUESeamBed
catch e
    bootstrap_fail922(e, "experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl")
end
using .AUESeamBed
import .AdapterAUEATabLMem as AM
const MC = AM.S90MemCore
mkpath(OUT922)
const OneLife2 = AM.OneLife{AM.LawL2}

chk(c::Bool, msg) = c || error(msg)
emsg(e) = first(replace(sprint(showerror, e), '\n' => ' '), 400)
throws_prefix(f, pre::AbstractString) = try; f(); false; catch e; startswith(emsg(e), pre); end

# ================================================================ frozen inputs (spec §1)
const FREEZE922 = "experiments/freeze-s92-2.txt"
const FROZEN922 = [
    ("experiments/s92_2_structural_spore/predictions.toml", "755329acb8d2128ce9769c9bf139ec004e6f7efc9617a27140907e4560f705e1"),
    ("discussion/specs/S92-2-draft-structural-spore.md", "36ee58c538cfed5a15defff32cb35bcaa67794927f083bdb58c56039eb0e287f"),
]
# the unchanged references (spec §1), as found at I (core/ = git HEAD 65c67b2)
const UNCHANGED922 = [
    ("core/LabCore.jl", "2a687291b52d9d158bdb971e4feb333377fb4a918937bfe67b9d5d0748ade21c"),
    ("core/one_life.jl", "c61c5a2152e47c9bb8555e4ed91e815255ebbf2560bf456d6faa1f9943fb6044"),
    ("core/circuit.jl", "295a6e17b4d99f90a67961187911ca36270d199b5806a9acbe4be4d8a20d1473"),
    ("core/matter.jl", "00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca"),
    ("experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl", "a35f87830c4ca41330e9276cfc3bd9bc5b2fc4fea1339225b89efb16eda576f5"),
    ("experiments/s91_aue_memory/bed_mem.jl", "ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a"),
    ("experiments/s90_l2l_trm/mem_core.jl", "e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08"),
]
filesha(p) = bytes2hex(open(sha256, joinpath(LAB922, p)))
read_lines_lab(p) = readlines(joinpath(LAB922, p))
read_text_lab(p) = read(joinpath(LAB922, p), String)

# ================================================================ world constants (spec §2.1) and seeds (spec §1)
const MD = LabCore.MATTER_DEF
const THETA_EXIST = MD.THETA_EXIST
const K_CELLS = 3
const K_REM_MIN = K_CELLS + 1
const P_EDGE = 1.0 / 128.0
const T_PARENT = 2000
const T_CHILD = 2000
const CHILD_RESERVOIR = 300.0
const BIGPREC922 = 2400
(P_EDGE === 2.0^-7 && MD.W == 24 && MD.H == 24 && THETA_EXIST == 0.2 && MD.THETA_DIV == 0.8 && MD.CAP == 1.0 && MD.METAB == 0.004 &&
 MD.TURNOVER == 0.02 && MD.BIND == 0.25 && MD.EROSION == 0.002) || error("S92-2: the world constants differ from spec §2.1")

const SAME_SEEDS = 922001:922012
const INDEP_SEEDS = 922013:922024
const EVAL_SEEDS = 922001:922024
const TEST_SEEDS922 = 929201:929204
const EVAL_ALLOWED = Ref(false)   # set by main_run only, after run_prechecks passed
function check_seed(seed::Integer)
    seed in TEST_SEEDS922 && return Int(seed)
    (seed in EVAL_SEEDS && EVAL_ALLOWED[]) && return Int(seed)
    error("seed $seed: only the test seeds 929201..929204 outside run (evaluation seeds are driven by run only)")
end
# test seeds: 929201..929202 in the same_env block, 929203..929204 in the indep_env block (same phase formula)
block_of(seed) = (seed in SAME_SEEDS || seed in 929201:929202) ? :same_env :
                 (seed in INDEP_SEEDS || seed in 929203:929204) ? :indep_env : error("block_of: seed $seed")
phase_shift(seed) = ((seed - 922012) * 173) % 2000 + 1
parent_drive(s) = AM.env_drive(:env_stat, s)
child_drive(seed, s) = block_of(seed) === :same_env ? AM.env_drive(:env_stat, s) : AM.env_drive(:env_stat, s + phase_shift(seed))
child_seed_of(seed) = seed + 500_000

# The frozen inputs: experiments/freeze-s92-2.txt is exactly the 2 lines "<sha256>  <path>" of FROZEN922 in order, the frozen
# files and the unchanged references match, and the constants above match predictions.toml. Every read goes through the given
# readers (run_prechecks calls this inside its try; GS-6 passes failing readers).
function freeze_lines_check(lines)
    length(lines) == length(FROZEN922) || return "freeze-s92-2.txt has $(length(lines)) lines, expected exactly $(length(FROZEN922))"
    for (j, (l, (p, h))) in enumerate(zip(lines, FROZEN922))
        l == "$h  $p" || return "freeze-s92-2.txt line $j $(repr(l)) != the code constant for $p"
    end
    return nothing
end
function toml_check(txt::AbstractString)
    t = TOML.parse(txt); m = t["meta"]
    (m["t_parent"] == T_PARENT && m["t_child"] == T_CHILD && m["k_cells"] == K_CELLS && m["k_rem_min"] == K_REM_MIN &&
     m["p_edge"] == P_EDGE && m["std_edges_count"] == length(STD22) && m["std_copy_cost"] == length(STD22) * P_EDGE &&
     m["child_reservoir"] == CHILD_RESERVOIR && m["child_spontaneous"] == false && m["phenomenal_claim"] == "not_certified") ||
        error("predictions.toml [meta] differs from the code constants")
    (t["seeds"]["evaluation"]["same_env"] == [first(SAME_SEEDS), last(SAME_SEEDS)] &&
     t["seeds"]["evaluation"]["indep_env"] == [first(INDEP_SEEDS), last(INDEP_SEEDS)] &&
     t["seeds"]["test_fixtures"]["smoke_nc"] == [first(TEST_SEEDS922), last(TEST_SEEDS922)]) || error("predictions.toml seeds differ")
    t["arms"]["primary"] == ["STD_22", "EMPTY_0", "SHUF_22"] || error("predictions.toml primary arms differ")
    p = t["predictions"]
    (p["E0"]["required_primary_pairs"] == 72 && p["E0"]["required_diagnostic_runs"] == 48 && p["E0"]["required_nc_count"] == 8 &&
     p["E1"]["parent_emitted_ge"] == 12 && p["E1"]["child_reproduced_eq"] == 0 && p["E2"]["child_reproduced_total_ge"] == 12 &&
     p["E2"]["child_reproduced_same_env_ge"] == 6 && p["E2"]["child_reproduced_indep_env_ge"] == 6 &&
     p["E3"]["child_reproduced_gt_baseline"] == true) || error("predictions.toml E0-E3 thresholds differ from the code")
    return true
end
function frozen92_2(; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha)
    r = freeze_lines_check(read_lines(FREEZE922)); r === nothing || error("frozen92_2: $r")
    for (p, h) in FROZEN922
        (x = sha(p)) == h || error("frozen92_2: SHA-256 of $p is $x, frozen $h")
    end
    for (p, h) in UNCHANGED922
        (x = sha(p)) == h || error("frozen92_2: SHA-256 of $p is $x, expected $h (unchanged reference)")
    end
    toml_check(read_text(FROZEN922[1][1]))
    return true
end

# ================================================================ wiring (spec §2.1-§2.2): 12 fixed nodes, duplicate-free unit wires
const STD_B = LabCore.newborn(false)
const NNODE = 12
STD_B.names == vcat(["r$i" for i in 1:8], ["c1", "c2", "m1", "m2"]) || error("newborn(false) nodes differ from spec §2.1")
const KIND = copy(STD_B.kind)
const PERM17 = collect(1:length(LabCore.FEATURES))
const WireList = Vector{Tuple{Int,Int}}

# The canonical form: every edge within the 12 nodes, sorted ascending; a duplicate edge (multi-edge) is rejected.
function canon_wires(ws)::WireList
    v = Tuple{Int,Int}[(Int(e[1]), Int(e[2])) for e in ws]
    for (a, c) in v
        (1 <= a <= NNODE && 1 <= c <= NNODE) || error("WIRES: edge ($a, $c) outside the 12 fixed nodes")
    end
    s = sort(v)
    for k in 2:length(s)
        s[k] == s[k-1] && error("WIRES: duplicate edge $(s[k]) (multi-edges are rejected)")
    end
    return s
end
is_canonical(ws) = try; canon_wires(ws) == ws; catch; false; end
q0_rule(a, c) = (KIND[a] == 'C' && KIND[c] == 'C') ? 4 : 0
# The circuit has the edges of `ws` only (an empty set gives no edge; nothing is filled in); weight 1, q0 by q0_rule.
function build_circuit_from_wires(ws)
    s = canon_wires(ws)
    b = LabCore.Circuit(copy(STD_B.names), copy(STD_B.kind), copy(STD_B.feat), copy(STD_B.theta), copy(STD_B.patch),
                        NTuple{3,Int}[(a, c, 1) for (a, c) in s], Int[q0_rule(a, c) for (a, c) in s],
                        [n[1] == 'c' for n in STD_B.names], copy(PERM17), Vector{Int}[])
    LabCore.reindex!(b)
    length(b.edges) == length(s) || error("WIRES: the circuit has $(length(b.edges)) edges for $(length(s)) wires")
    return b
end
# The real edge set of a circuit (the parent's wires for the copy cost and the spore).
function canonical_wires(b::LabCore.Circuit)::WireList
    (b.names == STD_B.names && b.kind == STD_B.kind) || error("WIRES: the node set differs from the 12 fixed nodes")
    all(e -> e[3] == 1, b.edges) || error("WIRES: an edge weight is not 1")
    return canon_wires([(e[1], e[2]) for e in b.edges])
end
const STD22 = canonical_wires(STD_B)
length(STD22) == 22 || error("STD_22 has $(length(STD22)) edges")
all(k -> STD_B.q0[k] == q0_rule(STD_B.edges[k][1], STD_B.edges[k][2]), eachindex(STD_B.edges)) || error("q0 rule != newborn(false)")
const EMPTY0 = Tuple{Int,Int}[]

# SHUF_22 (spec §4.1.3): the 4 C->C edges kept, 18 of the 44 edges with dst in {C, M} and not C->C drawn without replacement by a
# partial Fisher-Yates on the ascending candidate list with LabCore.Mulberry(seed + 700_000): for i in 1:18, j = i + floor(u (45 - i)).
const CC4 = [(a, c) for a in 1:NNODE for c in 1:NNODE if KIND[a] == 'C' && KIND[c] == 'C']
const SHUF_POOL = [(a, c) for a in 1:NNODE for c in 1:NNODE if KIND[c] != 'R' && !(KIND[a] == 'C' && KIND[c] == 'C')]
(length(CC4) == 4 && length(SHUF_POOL) == 44 && issorted(SHUF_POOL)) || error("SHUF_22 candidate sets malformed")
function wire_comp(ws)
    k(x, y) = count(e -> KIND[e[1]] == x && KIND[e[2]] == y, ws)
    return (n = length(ws), CC = k('C', 'C'), CM = k('C', 'M'), RM = k('R', 'M'), RC = k('R', 'C'), MC = k('M', 'C'), MM = k('M', 'M'),
            to_R = count(e -> KIND[e[2]] == 'R', ws))
end
function shuf22_wires(seed::Integer)
    rng = LabCore.Mulberry(seed + 700_000)
    pool = copy(SHUF_POOL); n = length(pool)
    for i in 1:18
        j = i + floor(Int, rng() * (n - i + 1))
        pool[i], pool[j] = pool[j], pool[i]
    end
    ws = canon_wires(vcat(CC4, pool[1:18]))
    c = wire_comp(ws)
    (c.n == 22 && c.CC == 4 && c.to_R == 0 && ws != STD22) || error("SHUF_22: seed $seed composition $c")
    return ws
end

# ================================================================ the patch (spec §2.2 layer 1)
const WW = MD.W
const HH = MD.H
xy(i) = ((i - 1) % WW, (i - 1) ÷ WW)
site(x, y) = mod(y, HH) * WW + mod(x, WW) + 1
torus_d(d, L) = mod(d + L ÷ 2, L) - L ÷ 2             # mod(d + 12, 24) - 12 in -12..11
function rel_coords(S)
    x1, y1 = xy(S[1])
    return [(torus_d(xy(i)[1] - x1, WW), torus_d(xy(i)[2] - y1, HH)) for i in S]
end
function connected_set(w, set)::Bool
    isempty(set) && return false
    inset = Set(set); s0 = first(set); seen = Set([s0]); q = [s0]
    while !isempty(q)
        u = pop!(q)
        for m in 1:4
            v = w.nb4[m, u]
            (v in inset && !(v in seen)) && (push!(seen, v); push!(q, v))
        end
    end
    return length(seen) == length(inset)
end
# 4-neighbour torus components of the live cells (each sorted).
function components(w)
    n = length(w.C); seen = falses(n); comps = Vector{Vector{Int}}()
    for i in 1:n
        (w.C[i] != 0 && !seen[i]) || continue
        q = [i]; seen[i] = true; comp = Int[]
        while !isempty(q)
            u = pop!(q); push!(comp, u)
            for m in 1:4
                v = w.nb4[m, u]
                (w.C[v] != 0 && !seen[v]) && (seen[v] = true; push!(q, v))
            end
        end
        push!(comps, sort(comp))
    end
    return comps
end
# nothing if S is a valid patch of comp, else the reason
function patch_check(w, comp, S)
    all(i -> w.C[i] == 0x01 && w.B[i] >= THETA_EXIST, S) || return "a patch cell is not alive with B >= THETA_EXIST"
    connected_set(w, S) || return "the patch is not 4-connected"
    rem = setdiff(comp, S)
    length(rem) >= K_REM_MIN || return "the remainder has $(length(rem)) < $K_REM_MIN cells"
    connected_set(w, rem) || return "the remainder is disconnected (a bridge cell would be cut)"
    return nothing
end
# Every valid sorted site triple of every component of size >= 2 K_CELLS + 1 (connected triples = trominoes), sorted.
function patch_candidates(w)
    out = NTuple{3,Int}[]
    for comp in components(w)
        length(comp) >= 2 * K_CELLS + 1 || continue
        cs = Set(comp); trip = Set{NTuple{3,Int}}()
        for a in comp, m in 1:4
            b = w.nb4[m, a]; b in cs || continue
            for x in (a, b), m2 in 1:4
                c = w.nb4[m2, x]
                (c in cs && c != a && c != b) || continue
                v = sort([a, b, c]); push!(trip, (v[1], v[2], v[3]))
            end
        end
        for t in trip; patch_check(w, comp, collect(t)) === nothing && push!(out, t); end
    end
    return sort(out)
end
function select_patch(w, order::Symbol)
    order in (:min, :max) || error("select_patch: order $order")
    cs = patch_candidates(w)
    isempty(cs) && return nothing
    return collect(order === :min ? cs[1] : cs[end])
end

# ================================================================ 2400-bit arithmetic (spec §3.1)
bf(x) = BigFloat(x; precision = BIGPREC922)
function prec_ok(xs::BigFloat...)
    precision(BigFloat) == BIGPREC922 || error("PREC: default BigFloat precision $(precision(BigFloat)) != $BIGPREC922")
    for x in xs; precision(x) == BIGPREC922 || error("PREC: a value with precision $(precision(x)) != $BIGPREC922"); end
    return true
end
function exsum(xs)
    s = bf(0)
    for x in xs; s += bf(x); end
    prec_ok(s); return s
end
# q_i: the number of P_EDGE units cell B can pay while staying >= THETA_EXIST (2400-bit floor, then the Float64 / BigFloat check).
function q_units(B::Float64)::Int
    setprecision(BigFloat, BIGPREC922) do
        d = bf(B) - bf(THETA_EXIST); prec_ok(d)
        q = d <= 0 ? 0 : Int(floor(BigInt, d / bf(P_EDGE)))
        if q > 0 && (B - Float64(q) * P_EDGE < THETA_EXIST || bf(B - Float64(q) * P_EDGE) < bf(THETA_EXIST))
            q -= 1
        end
        return q
    end
end

# ================================================================ negative-control injections (spec §4.3); NOINJ922 in production
Base.@kwdef struct Inj922
    free_copy::Bool = false          # NC-S1: charge, debit and port credit all 0.0
    post_death_cut::Bool = false     # NC-S2: a cut requested on the dying step
    double_germinate::Bool = false   # NC-S3: the germinated spore germinated again
    port_delta::Float64 = 0.0        # NC-S4: the port credited +1e-6 (creation) / -1e-6 (loss) beyond the debit
    dormant_free::Bool = false       # NC-S5: only the active edges (q >= 1 or sg >= 1) charged
    no_carrier::Bool = false         # NC-S6: germination with cell_B = []
    spontaneous::Bool = false        # NC-S7: the child world spontaneous = true with A injected
    restore_std::Bool = false        # NC-S8: an empty-wire spore given newborn(false)'s 22 edges
end
const NOINJ922 = Inj922()

# ================================================================ spore record, settlement (spec §3.1)
struct SporeRecord
    spore_id::Int
    parent_id::String
    emitted_step::Int
    n_edges::Int
    copy_cost::Float64
    sites::Vector{Int}
    cell_rel::Vector{Tuple{Int,Int}}
    cell_B::Vector{Float64}
    wires::WireList
    wires_sha256::String
end
function wires_sha(ws)
    io = IOBuffer(); write(io, htol(Int64(length(ws))))
    for (a, c) in ws; write(io, htol(Int64(a)), htol(Int64(c))); end
    return bytes2hex(sha256(take!(io)))
end
function rec_bytes(io::IO, r::SporeRecord)
    write(io, htol(Int64(r.spore_id)), htol(Int64(ncodeunits(r.parent_id)))); write(io, codeunits(r.parent_id))
    write(io, htol(Int64(r.emitted_step)), htol(Int64(r.n_edges)), htol(r.copy_cost))
    write(io, htol(Int64(length(r.sites)))); for i in r.sites; write(io, htol(Int64(i))); end
    for (dx, dy) in r.cell_rel; write(io, htol(Int64(dx)), htol(Int64(dy))); end
    for b in r.cell_B; write(io, htol(b)); end
    write(io, htol(Int64(length(r.wires)))); for (a, c) in r.wires; write(io, htol(Int64(a)), htol(Int64(c))); end
    write(io, codeunits(r.wires_sha256))
end
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && all(i -> a[i] === b[i], eachindex(a))
active_edges(c) = count(k -> c.q[k] >= 1 || c.sg[k] >= 1, eachindex(c.q))

# The independent gate (spec §3.1 items 1-7). Returns :ok, or :port_boundary_deferred when item (4) alone fails by the IEEE rounding
# of the honest port sum across a 2^n boundary (1 ULP); any other violation throws "SETTLE-<item>: ...".
function verify_spore_settlement!(w_pre, w_cand, parent_b::LabCore.Circuit, S::Vector{Int}, body_rem::Vector{Int},
                                  cell_B::Vector{Float64}, charged_cost::Float64)
    setprecision(BigFloat, BIGPREC922) do
        prec_ok()
        parent_wires = canonical_wires(parent_b)          # recomputed from the parent's real edges, not from the claim
        n = length(parent_wires)
        expected = BigInt(n) * bf(P_EDGE); prec_ok(expected)
        inS = Set(S)
        rem_all = [i for i in eachindex(w_pre.C) if w_pre.C[i] != 0 && !(i in inS)]
        sort(rem_all) == sort(body_rem) || error("SETTLE-0: the debited cells differ from the parent's remaining live cells")
        # (1) the charge against the independent expected cost (NC-S1 / NC-S5)
        bf(charged_cost) == expected ||
            error("SETTLE-1: charged $(charged_cost) != $(Float64(expected)) recomputed from the parent's $n real wires")
        # (2) every remaining cell alive and >= THETA_EXIST
        for i in rem_all
            (w_cand.C[i] != 0 && w_cand.B[i] >= THETA_EXIST && bf(w_cand.B[i]) >= bf(THETA_EXIST)) ||
                error("SETTLE-2: remaining cell $i at $(w_cand.B[i]) < THETA_EXIST")
        end
        # (3) the exact debit
        debit = bf(0)
        for i in rem_all; debit += bf(w_pre.B[i]) - bf(w_cand.B[i]); end
        prec_ok(debit)
        debit == expected || error("SETTLE-3: exact debit $(Float64(debit)) != expected $(Float64(expected))")
        # (5) the outflow counter, bit for bit with the plain Float64 addition
        w_cand.port.outflow === (w_pre.port.outflow + Float64(expected)) ||
            error("SETTLE-5: outflow $(w_cand.port.outflow) !== $(w_pre.port.outflow) + $(Float64(expected))")
        # (7) the parent keeps >= K_REM_MIN cells and the patch's component stays connected
        comp = only([c for c in components(w_pre) if S[1] in c])
        all(i -> i in comp, S) || error("SETTLE-7: the patch spans components")
        rem = setdiff(comp, S)
        (length(rem) >= K_REM_MIN && all(i -> w_cand.C[i] != 0, rem) && connected_set(w_cand, rem) &&
         LabCore.nconstituents(w_cand) >= K_REM_MIN) || error("SETTLE-7: the remainder ($(length(rem)) cells) is not a connected body >= $K_REM_MIN")
        # (0) nothing else changed: A, C outside the patch, B outside the patch and the remaining cells, the inflow counter
        bits_eq(w_cand.A, w_pre.A) || error("SETTLE-0: free matter A changed")
        for i in eachindex(w_cand.C)
            if i in inS
                (w_cand.C[i] == 0x00 && w_cand.B[i] === 0.0) || error("SETTLE-0: patch cell $i not cleared")
            else
                w_cand.C[i] == w_pre.C[i] || error("SETTLE-0: C[$i] changed")
                (w_pre.C[i] != 0 || w_cand.B[i] === w_pre.B[i]) || error("SETTLE-0: B[$i] of an empty site changed")
            end
        end
        w_cand.port.inflow === w_pre.port.inflow || error("SETTLE-0: port inflow changed")
        # the 2400-bit totals, computed before (4): the deferral is allowed only if the total's difference is exactly the port's
        # rounding difference (no other bit changed anywhere, the carrier cell_B included)
        lhs = exsum(w_cand.A) + exsum(w_cand.B) + bf(w_cand.port.reservoir) + exsum(cell_B)
        rhs = exsum(w_pre.A) + exsum(w_pre.B) + bf(w_pre.port.reservoir)
        prec_ok(lhs, rhs)
        # (4) the exact port credit
        inc = bf(w_cand.port.reservoir) - bf(w_pre.port.reservoir); prec_ok(inc)
        if inc != expected
            honest = w_pre.port.reservoir + Float64(expected)
            boundary = w_pre.port.reservoir != 0.0 && w_cand.port.reservoir === honest &&
                       exponent(honest) != exponent(w_pre.port.reservoir) && abs(inc - expected) <= bf(eps(honest)) &&
                       (lhs - rhs) == (inc - expected)
            boundary && return :port_boundary_deferred
            error("SETTLE-4: port increase $(Float64(inc)) != expected $(Float64(expected)) (exact difference $(Float64(inc - expected)); " *
                  "total difference $(Float64(lhs - rhs)))")
        end
        # (6) the total, 2400-bit exact
        lhs == rhs || error("SETTLE-6: total not conserved (exact difference $(Float64(lhs - rhs)))")
        return :ok
    end
end

const NCUT922 = Threads.Atomic{Int}(0)
# The atomic settlement at the end of a living step (spec §3.1). Returns (status, life, rec); status :no_patch / :insufficient /
# :port_boundary_deferred leave the life as it is (the parent's world is never written: every change is made on w_cand).
function try_emit_structural_spore!(life::OneLife2, exp_step::Integer; order::Symbol = :min, inj::Inj922 = NOINJ922,
                                    spore_id::Integer = 1, parent_id::AbstractString = "")
    Threads.atomic_add!(NCUT922, 1)
    (life.dead || AM._empty_body(life)) &&
        error("DEATH-GATE: cut requested on a $(life.dead ? "dead life" : "life with an empty body") at exp_step $exp_step (forbidden on the dying step and after death)")
    w_pre = life.w
    B0 = copy(w_pre.B); A0 = copy(w_pre.A); C0 = copy(w_pre.C); r0 = w_pre.port.reservoir; o0 = w_pre.port.outflow
    S = select_patch(w_pre, order)
    S === nothing && return (status = :no_patch, life = life, rec = nothing)
    inS = Set(S)
    body_rem = [i for i in eachindex(w_pre.C) if w_pre.C[i] != 0 && !(i in inS)]
    sort!(body_rem; lt = (i, j) -> w_pre.B[i] != w_pre.B[j] ? w_pre.B[i] > w_pre.B[j] : i < j)
    q = [q_units(w_pre.B[i]) for i in body_rem]
    parent_wires = canonical_wires(life.b)
    n_edges = length(parent_wires)
    sum(q; init = 0) < n_edges && return (status = :insufficient, life = life, rec = nothing)
    n_charge = inj.free_copy ? 0 : inj.dormant_free ? active_edges(life.circuit) : n_edges
    w_cand = deepcopy(w_pre)
    for i in S; w_cand.C[i] = 0x00; w_cand.B[i] = 0.0; end
    left = n_charge
    for (k, i) in enumerate(body_rem)
        left == 0 && break
        u = min(q[k], left); left -= u
        w_cand.B[i] -= Float64(u) * P_EDGE
    end
    left == 0 || error("SETTLE-0: $left units left undebited")
    charged_cost = Float64(n_charge) * P_EDGE
    LabCore.port_give!(w_cand.port, charged_cost)
    inj.port_delta != 0.0 && (w_cand.port.reservoir += inj.port_delta)     # NC-S4 only
    cell_B = [w_pre.B[i] for i in S]                                       # values copied, no arithmetic
    cell_rel = rel_coords(S)
    st = verify_spore_settlement!(w_pre, w_cand, life.b, S, body_rem, cell_B, charged_cost)
    (bits_eq(w_pre.B, B0) && bits_eq(w_pre.A, A0) && w_pre.C == C0 && w_pre.port.reservoir === r0 && w_pre.port.outflow === o0) ||
        error("SETTLE-0: the parent's world changed during the attempt")
    st === :port_boundary_deferred && return (status = :port_boundary_deferred, life = life, rec = nothing)
    rec = SporeRecord(spore_id, parent_id, exp_step, n_edges, charged_cost, copy(S), cell_rel, cell_B, parent_wires, wires_sha(parent_wires))
    return (status = :emitted, life = OneLife2(life.circuit, life.b, life.perm, life.noise, w_cand, life.pool, life.t, false, nothing), rec = rec)
end

# ================================================================ single germination (spec §3.2)
struct SporeRegistry
    lk::ReentrantLock
    spores::Dict{Tuple{String,Int},SporeRecord}
    germinated::Set{Tuple{String,Int}}
end
SporeRegistry() = SporeRegistry(ReentrantLock(), Dict{Tuple{String,Int},SporeRecord}(), Set{Tuple{String,Int}}())
function register_spore!(reg::SporeRegistry, rec::SporeRecord)
    lock(reg.lk) do
        key = (rec.parent_id, rec.spore_id)
        haskey(reg.spores, key) && error("REGISTRY: spore $key registered twice")
        reg.spores[key] = deepcopy(rec)        # an independent copy: a later change to the caller's arrays does not reach the registry
    end
end
# All checks before the consumption mark; a failure leaves the spore unconsumed.
function germinate_structural_spore!(reg::SporeRegistry, parent_id::AbstractString, spore_id::Integer, child_seed::Integer;
                                     inj::Inj922 = NOINJ922)
    lock(reg.lk) do
        key = (String(parent_id), Int(spore_id))
        haskey(reg.spores, key) || error("REGISTRY: spore $key is not registered")
        key in reg.germinated && error("REGISTRY: spore $key has already germinated (a second germination is rejected)")
        sp = reg.spores[key]
        cell_B = inj.no_carrier ? Float64[] : sp.cell_B            # NC-S6 only
        cell_rel = inj.no_carrier ? Tuple{Int,Int}[] : sp.cell_rel
        (length(cell_B) == K_CELLS && length(cell_rel) == K_CELLS) ||
            error("GERM-CARRIER: $(length(cell_B)) carrier cells / $(length(cell_rel)) coordinates, need $K_CELLS")
        all(b -> isfinite(b) && b >= THETA_EXIST, cell_B) || error("GERM-CARRIER: a carrier cell below THETA_EXIST")
        (cell_rel[1] == (0, 0) && all(d -> -12 <= d[1] <= 11 && -12 <= d[2] <= 11, cell_rel)) ||
            error("GERM-CARRIER: relative coordinates $(cell_rel) not anchored in -12..11")
        ws = sp.wires
        (is_canonical(ws) && wires_sha(ws) == sp.wires_sha256) || error("GERM-WIRES: the wires are not canonical or their SHA-256 differs")
        wc = LabCore.make_world(; reservoir = CHILD_RESERVOIR, spontaneous = false)
        sites = [site(12 + dx, 12 + dy) for (dx, dy) in cell_rel]
        length(unique(sites)) == K_CELLS || error("GERM-CARRIER: carrier cells overlap")
        connected_set(wc, sites) || error("GERM-CARRIER: the carrier cells are not 4-connected")
        for (m, i) in enumerate(sites); wc.B[i] = cell_B[m]; wc.C[i] = 0x01; end
        if inj.spontaneous                                         # NC-S7 only
            wc.spontaneous = true; wc.A[site(0, 0)] += 0.5
        end
        setprecision(BigFloat, BIGPREC922) do
            (exsum(wc.B) == exsum(cell_B) && bf(wc.port.reservoir) == bf(CHILD_RESERVOIR) && exsum(wc.A) == 0 &&
             wc.spontaneous === false && LabCore.nconstituents(wc) == K_CELLS) ||
                error("GERM-CONSERVE: the child world is not exactly the carrier + reservoir $(CHILD_RESERVOIR) with spontaneous = false " *
                      "(A sum $(Float64(exsum(wc.A))), spontaneous $(wc.spontaneous), cells $(LabCore.nconstituents(wc)))")
        end
        b = (inj.restore_std && isempty(ws)) ? LabCore.newborn(false) : build_circuit_from_wires(ws)   # NC-S8 only: newborn
        (length(b.edges) == length(ws) && canonical_wires(b) == ws) ||
            error("GERM-WIRES: the child circuit has $(length(b.edges)) edges for $(length(ws)) spore wires")
        life = OneLife2(LabCore.init(b), b, copy(PERM17), LabCore.state_int32(LabCore.Mulberry(child_seed)), wc, [0.0, 0.0], 0, false, nothing)
        push!(reg.germinated, key)
        return life
    end
end

# ================================================================ the engine: _live_s92_2 (source copy of one_life.jl _live)
function rep1(f, anchor, new)
    n = length(findall(anchor, f)); n == 1 || error("anchor occurs $n times: $anchor")
    return replace(f, anchor => new)
end
function _s92_2_live_source()
    src = read(joinpath(LAB922, "core", "one_life.jl"), String)
    i = findfirst("function _live(s::OneLife{L}, g,", src); i === nothing && error("anchor: _live")
    j = findnext("\nend\n", src, i[1]); f = src[i[1]:j[end]]
    f = rep1(f, "function _live(s::OneLife{L}, g,", "function _live_s92_2(hx, s::OneLife{L}, g,")
    f = rep1(f, "out = step!(circuit, b, [y[1], y[2], 0.0]; noise = noise,",
                "out = LabCore.step_s91b!(circuit, b, [y[1], y[2], 0.0]; draw = hx.draw, noise = noise,")
    t = "                take = min(pool[k], d[k] * U); pool[k] -= take\n"
    f = rep1(f, t, t * "                hx.harvest += take\n")
    f = rep1(f, "    step!(w, ())\n", "    step!(w, (), LabCore.Ctl(may_divide = _ -> hx.allow_div))\n")
    return f
end
const S922_LIVE_SRC = try; _s92_2_live_source(); catch e; bootstrap_fail922(e, "core/one_life.jl"); end
module S922Live
import Main.LabCore
import Main.LabCore: Mulberry, step!, port_give!, port_take!, state_int32
import Main.AdapterAUEATabLMem: OneLife
end
Core.eval(S922Live, Meta.parse(S922_LIVE_SRC))

mutable struct H922
    draw::Any
    allow_div::Bool
    harvest::Float64
end
const NLIVE922 = Threads.Atomic{Int}(0)
const NDETECT922 = Threads.Atomic{Int}(0)
live922(hx, life, g) = (Threads.atomic_add!(NLIVE922, 1);
                        Base.invokelatest(S922Live._live_s92_2, hx, life, g, 0.02, 0.004, 0.002, :bin3, true, true, false))
detect922(life) = (Threads.atomic_add!(NDETECT922, 1); AM._detect(life))

const AD8 = AM.AUEATabLMemAdapter(:C0_B8)
life_digest922(l, pred::AM.TabL) = bytes2hex(sha256(vcat(AM.onelife_encode(l), AM.pred_bytes(pred))))

# One life (parent or child), exp_step s = 0..steps-1 (S48 §3.2 order): (1) dead: returned as it is (no _detect, no _live, no cut);
# (2) alive flag with an empty body: the detection only; (3) the living step (_live_s92_2 + the TabL update on drawn steps); a step
# that leaves the body empty is the dying step: no cut, the detection follows at once; (4) otherwise, while fewer than max_spores
# spores were emitted, the settlement attempt at the step end.
function run_life(life::OneLife2, pred::AM.TabL, gf, ru::Vector{UInt64}, steps::Integer; allow_div::Bool = true,
                  max_spores::Integer = 1, order::Symbol = :min, parent_id::AbstractString = "", reg = nothing,
                  inj::Inj922 = NOINJ922, trace_cells::Bool = false)
    length(ru) >= steps || error("run_life: rand_u64 stream shorter than $steps")
    emits = SporeRecord[]; preB = Vector{Vector{Float64}}()
    N_start = LabCore.nconstituents(life.w); born0 = life.w.born; died0 = life.w.died
    nexec = 0; ndet = 0; ncut = 0; dead = life.dead; death = -1
    dtot = 0; drun = 0; dmax = 0; dlast = false; harvest = 0.0
    ncells = Int[]
    for s in 0:steps-1
        life.dead && break
        if AM._empty_body(life)
            life = detect922(life); ndet += 1; dead = true; death = s; break
        end
        g = gf(s)
        AM._drive_ok(g) || error("run_life: drive $g outside {0..5}^2 at step $s")
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        hx = H922(AM._make_draw(box, AD8, ast, ru[s+1]), allow_div, 0.0)
        nl = live922(hx, life, g); nexec += 1
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        harvest = harvest + hx.harvest
        life = nl
        if AM._empty_body(life)
            inj.post_death_cut && try_emit_structural_spore!(life, s; order = order)   # NC-S2 only
            life = detect922(life); ndet += 1; dead = true; death = s; break
        end
        trace_cells && push!(ncells, LabCore.nconstituents(life.w))
        if length(emits) < max_spores
            ncut += 1
            res = try_emit_structural_spore!(life, s; order = order, inj = inj, spore_id = length(emits) + 1, parent_id = parent_id)
            if res.status === :emitted
                push!(preB, [life.w.B[i] for i in res.rec.sites])   # independent read of the pre-settlement state
                reg === nothing || register_spore!(reg, res.rec)
                push!(emits, res.rec); life = res.life
                trace_cells && (ncells[end] = LabCore.nconstituents(life.w))
            end
            if res.status === :port_boundary_deferred
                dtot += 1; drun += 1; dmax = max(dmax, drun)
            else
                drun = 0
            end
            dlast = res.status === :port_boundary_deferred
        end
    end
    finite = all(isfinite, life.w.A) && all(isfinite, life.w.B) && isfinite(life.w.port.reservoir) && isfinite(life.w.port.outflow) &&
             all(isfinite, life.pool) && isfinite(harvest) && all(r -> isfinite(r.copy_cost) && all(isfinite, r.cell_B), emits)
    return (life = life, pred = pred, emits = emits, preB = preB, nexec = nexec, ndet = ndet, ncut = ncut, dead = dead, death = death,
            deferred_total = dtot, deferred_max_run = dmax, deferred_final = dlast ? 1 : 0, harvest = harvest,
            born = life.w.born - born0, died = life.w.died - died0, N_start = N_start, N_end = LabCore.nconstituents(life.w),
            ncells = ncells, final_digest = life_digest922(life, pred), finite = finite)
end
function liferun_bytes(io::IO, x)
    write(io, codeunits(x.final_digest))
    for v in (x.nexec, x.ndet, x.ncut, Int(x.dead), x.death, x.deferred_total, x.deferred_max_run, x.deferred_final, x.born, x.died,
              x.N_start, x.N_end)
        write(io, htol(Int64(v)))
    end
    write(io, htol(x.harvest))
    write(io, htol(Int64(length(x.emits)))); for r in x.emits; rec_bytes(io, r); end
end

# ================================================================ initial states (BO_CUR 800 steps, cached by (seed, code hash))
# The code hash is computed lazily (no file read at load time): run_prechecks computes it inside its try, cached_init on first use.
compute_code_hash(; sha = filesha) = bytes2hex(sha256(join([sha(p) for (p, _) in UNCHANGED922], "\n")))
const CODE_HASH922 = Ref{Union{Nothing,String}}(nothing)
const INIT_CACHE = Dict{Tuple{Int,String},Task}()
const INIT_LOCK = ReentrantLock()
const NINIT922 = Threads.Atomic{Int}(0)
code_hash922() = lock(INIT_LOCK) do
    CODE_HASH922[] === nothing && (CODE_HASH922[] = compute_code_hash())
    return CODE_HASH922[]
end
function cached_init(seed::Integer)
    key = (Int(seed), code_hash922())
    t = lock(INIT_LOCK) do
        get!(INIT_CACHE, key) do
            Threads.@spawn (Threads.atomic_add!(NINIT922, 1); AM.make_s91b_initial_state(seed, AD8))
        end
    end
    return deepcopy(fetch(t))
end
# Every arm (STD_22 included): the circuit rebuilt from the arm's wires, CState = init(b) (the raised q / sg reset), a new TabL.
function arm_parent(seed::Integer, wires)
    l = cached_init(seed).life
    b = build_circuit_from_wires(wires)
    return (OneLife2(LabCore.init(b), b, l.perm, l.noise, l.w, l.pool, l.t, l.dead, l.death), AM.TabL())
end

# ================================================================ arms (spec §4.1-§4.2) and one pair
const PRIMARY = (:STD_22, :EMPTY_0, :SHUF_22)
const DIAG_ALT = :STD_22_ALT_PATCH
const DIAG_MULTI = (:PARENT_MULTI_DIV, :PARENT_MULTI_NODIV)
const ARMCFG = Dict(
    :STD_22 => (order = :min, allow_div = true, max_spores = 1, child = true),
    :EMPTY_0 => (order = :min, allow_div = true, max_spores = 1, child = true),
    :SHUF_22 => (order = :min, allow_div = true, max_spores = 1, child = true),
    :STD_22_ALT_PATCH => (order = :max, allow_div = true, max_spores = 1, child = true),
    :PARENT_MULTI_DIV => (order = :min, allow_div = true, max_spores = typemax(Int), child = false),
    :PARENT_MULTI_NODIV => (order = :min, allow_div = false, max_spores = typemax(Int), child = false))
arm_wires(arm::Symbol, seed::Integer) =
    arm in (:STD_22, :STD_22_ALT_PATCH, :PARENT_MULTI_DIV, :PARENT_MULTI_NODIV) ? copy(STD22) :
    arm === :EMPTY_0 ? copy(EMPTY0) : arm === :SHUF_22 ? shuf22_wires(seed) : error("unknown arm $arm")

# The parent (T_PARENT steps) and, if it emitted, its first spore germinated and the child run (T_CHILD steps) under the same rule.
function run_pair(arm::Symbol, seed::Integer; inj::Inj922 = NOINJ922, t_parent::Integer = T_PARENT, t_child::Integer = T_CHILD,
                  allow_div::Union{Nothing,Bool} = nothing, child::Union{Nothing,Bool} = nothing)
    check_seed(seed)
    cfg = ARMCFG[arm]
    ad = allow_div === nothing ? cfg.allow_div : allow_div
    wires = arm_wires(arm, seed)
    life, pred = arm_parent(seed, wires)
    reg = SporeRegistry()
    pid = "$(arm)/$(seed)/P"; cid = "$(arm)/$(seed)/G1"
    P = run_life(life, pred, parent_drive, AM.rand_u64_stream(seed, t_parent), t_parent; allow_div = ad, max_spores = cfg.max_spores,
                 order = cfg.order, parent_id = pid, reg = reg, inj = inj)
    C = nothing
    if (child === nothing ? cfg.child : child) && !isempty(P.emits)
        cs = child_seed_of(seed)
        cl = germinate_structural_spore!(reg, pid, 1, cs; inj = inj)
        inj.double_germinate && germinate_structural_spore!(reg, pid, 1, cs; inj = inj)   # NC-S3 only
        C = run_life(cl, AM.TabL(), s -> child_drive(seed, s), AM.rand_u64_stream(cs, t_child), t_child; allow_div = true,
                     max_spores = 1, order = cfg.order, parent_id = cid, reg = reg, inj = inj)
    end
    rep = C !== nothing && !isempty(C.emits)
    reach = rep ? C.emits[1].emitted_step + 1 : -1
    io = IOBuffer()
    write(io, codeunits(String(arm))); write(io, htol(Int64(seed)), htol(Int64(t_parent)), htol(Int64(t_child)))
    write(io, htol(Int64(length(wires)))); for (a, c) in wires; write(io, htol(Int64(a)), htol(Int64(c))); end
    liferun_bytes(io, P)
    C === nothing ? write(io, 0x00) : (write(io, 0x01); liferun_bytes(io, C))
    rio = IOBuffer(); for r in P.emits; rec_bytes(rio, r); end; C === nothing || for r in C.emits; rec_bytes(rio, r); end
    lives = C === nothing ? (P,) : (P, C)
    return (arm = arm, seed = Int(seed), block = block_of(seed), wires = wires, comp = wire_comp(wires), P = P, C = C,
            parent_emitted = length(P.emits), germinated = C !== nothing, child_reproduced = rep, reach = reach,
            child_dead = C !== nothing && C.dead && !rep, child_alive = C !== nothing && !C.dead && !rep, first_step = rep && reach == 1,
            deferred_total = sum(x.deferred_total for x in lives), deferred_max_run = maximum(x.deferred_max_run for x in lives),
            deferred_final = sum(x.deferred_final for x in lives), finite = all(x -> x.finite, lives),
            records_digest = bytes2hex(sha256(take!(rio))), digest = bytes2hex(sha256(take!(io))))
end

# Dynamic worker pool (a Channel of job indices, nthreads tasks); results in job order; a job's error is rethrown unwrapped, the
# first failing index first (deterministic).
function tmap922(f, xs)
    out = tmap_try922(f, xs)
    for o in out; o[1] || throw(o[2]); end
    return [o[2] for o in out]
end
function tmap_try922(f, xs)
    n = length(xs); out = Vector{Any}(undef, n)
    ch = Channel{Int}(n); for i in 1:n; put!(ch, i); end; close(ch)
    @sync for _ in 1:max(1, min(Threads.nthreads(), n))
        Threads.@spawn for i in ch
            out[i] = try; (true, f(xs[i])); catch e; (false, e); end
        end
    end
    return out
end

# ================================================================ fixtures
function synth_world(cells; reservoir = 300.0)
    w = LabCore.make_world(; reservoir = reservoir, spontaneous = false)
    for (x, y, b) in cells; i = site(x, y); w.B[i] = Float64(b); w.C[i] = 0x01; end
    return w
end
function synth_life(w, wires; seed = 929201)
    b = build_circuit_from_wires(wires)
    return OneLife2(LabCore.init(b), b, copy(PERM17), LabCore.state_int32(LabCore.Mulberry(seed)), w, [0.0, 0.0], 0, false, nothing)
end
line7(; reservoir = 300.0) = synth_world([(x, 8, 0.6) for x in 4:10]; reservoir = reservoir)
synth_record(wires, cell_B, cell_rel; pid = "SYNTH/P", id = 1) =
    SporeRecord(id, pid, 0, length(wires), length(wires) * P_EDGE, Int[], cell_rel, cell_B, copy(wires), wires_sha(wires))
function synth_child(wires, cell_B, cell_rel, child_seed; inj = NOINJ922, pid = "SYNTH/P")
    reg = SporeRegistry(); register_spore!(reg, synth_record(wires, cell_B, cell_rel; pid = pid))
    return germinate_structural_spore!(reg, pid, 1, child_seed; inj = inj)
end

# The 3 primary arms on the 4 test seeds (threaded, cached in the process; GS-1 / GS-3 / GS-4 / GS-5 read them).
const SMOKE_PAIRS = Ref{Any}(nothing)
smoke_jobs() = [(a, s) for a in PRIMARY for s in TEST_SEEDS922]
function smoke_pairs()
    SMOKE_PAIRS[] === nothing && (SMOKE_PAIRS[] = tmap922(j -> run_pair(j[1], j[2]), smoke_jobs()))
    return SMOKE_PAIRS[]
end
pair_of(rs, arm, seed) = only([r for r in rs if r.arm === arm && r.seed == seed])

# ================================================================ negative-control scenarios (NC-S1..NC-S8; clean = NOINJ922 must pass)
# settlement: the test-seed STD_22 parents (child not run) and the synthetic 7-cell settlement (fresh CState: nk = 4 active edges)
function nc_scenario_settle(; inj::Inj922 = NOINJ922)
    rs = tmap922(s -> run_pair(:STD_22, s; inj = inj, child = false), collect(TEST_SEEDS922))
    life = synth_life(line7(), STD22)
    x = try_emit_structural_spore!(life, 0; inj = inj)
    em = sum(r.parent_emitted for r in rs)
    chk(em >= 1 && x.status === :emitted, "NC-SCENARIO: settlement vacuous (test parents emitted $em, synthetic $(x.status))")
    return (test_parents_emitted = em, synthetic = x.status, synthetic_active_edges = active_edges(life.circuit))
end
# death: a 3-cell child (B = 0.25, no wires) that dies; the run must not cut on its dying step; a cut on the dead life and on an
# alive-flag empty body is rejected by the death gate
function nc_scenario_death(; inj::Inj922 = NOINJ922)
    cs = child_seed_of(929201)
    cl = synth_child(EMPTY0, [0.25, 0.25, 0.25], [(0, 0), (1, 0), (2, 0)], cs)
    x = run_life(cl, AM.TabL(), s -> child_drive(929201, s), AM.rand_u64_stream(cs, T_CHILD), T_CHILD; inj = inj)
    chk(x.dead && x.death >= 0 && x.ndet == 1, "NC-SCENARIO: the death fixture did not die within $T_CHILD steps (vacuous)")
    chk(x.ncut == x.nexec - 1, "NC-SCENARIO: $(x.ncut) cut attempts for $(x.nexec) living steps (the dying step must have none)")
    chk(throws_prefix(() -> try_emit_structural_spore!(x.life, x.death + 1), "DEATH-GATE"), "NC-SCENARIO: a cut on a dead life was not rejected")
    e = deepcopy(cl); e.w.C .= 0x00
    chk(throws_prefix(() -> try_emit_structural_spore!(e, 0), "DEATH-GATE"), "NC-SCENARIO: a cut on an empty body was not rejected")
    return (died_at = x.death, living_steps = x.nexec, cut_attempts = x.ncut)
end
# germination: the test-seed pairs STD_22 and EMPTY_0 929201, then synthetic spores with the standard and the empty wires
function nc_scenario_germ(; inj::Inj922 = NOINJ922)
    rs = tmap922(a -> run_pair(a, 929201; inj = inj), [:STD_22, :EMPTY_0])
    for (k, ws) in enumerate((STD22, EMPTY0))
        pid = "SYNTH/G$k"
        reg = SporeRegistry(); register_spore!(reg, synth_record(ws, [0.5, 0.5, 0.5], [(0, 0), (1, 0), (1, 1)]; pid = pid))
        cl = germinate_structural_spore!(reg, pid, 1, 929201; inj = inj)
        inj.double_germinate && germinate_structural_spore!(reg, pid, 1, 929201; inj = inj)   # NC-S3 only
        chk(LabCore.nconstituents(cl.w) == K_CELLS && length(cl.b.edges) == length(ws), "NC-SCENARIO: synthetic germination malformed")
    end
    ng = count(r -> r.germinated, rs)
    chk(ng >= 1, "NC-SCENARIO: no test-seed germination (vacuous)")
    return (test_germinated = [(r.arm, r.germinated) for r in rs], synthetic = 2)
end

# ================================================================ gates GS-1..GS-6 (spec §4.3); each throws "GS-<n>: ..." on failure
function gate_gs1()
    # (a) a known lattice with a bridge cell: blocks (5..6, 5..6) and (8..9, 5..6) joined by (7, 5)
    cells = [(5, 5), (6, 5), (5, 6), (6, 6), (7, 5), (8, 5), (9, 5), (8, 6), (9, 6)]
    vals = [0.61, prevfloat(0.7), 0.63, nextfloat(0.55), 0.65, 0.66, 0.67, 0.68, 0.69]
    w = synth_world([(c[1], c[2], v) for (c, v) in zip(cells, vals)])
    comps = components(w); chk(length(comps) == 1 && length(comps[1]) == 9, "GS-1: bridge lattice components $(length.(comps))")
    bridge = site(7, 5)
    cands = patch_candidates(w)
    chk(!isempty(cands), "GS-1: no candidate on the bridge lattice (vacuous)")
    chk(all(t -> !(bridge in t), cands), "GS-1: a candidate contains the bridge cell")
    r1 = patch_check(w, comps[1], sort([site(6, 5), bridge, site(8, 5)]))
    chk(r1 !== nothing && occursin("bridge", r1), "GS-1: the bridge-cutting patch was not rejected as such ($r1)")
    r2 = patch_check(w, comps[1], sort([site(5, 5), site(6, 6), site(9, 6)]))
    chk(r2 !== nothing && occursin("not 4-connected", r2), "GS-1: a disconnected patch was not rejected ($r2)")
    w2 = deepcopy(w); w2.B[site(5, 5)] = 0.19
    chk(all(t -> !(site(5, 5) in t), patch_candidates(w2)), "GS-1: a cell below THETA_EXIST was a patch candidate")
    smin = select_patch(w, :min); smax = select_patch(w, :max)
    chk(smin == collect(cands[1]) && smax == collect(cands[end]) && smin != smax, "GS-1: lex-min / lex-max selection")
    # (b) value copy: the settlement on this lattice (STD_22 wires)
    life = synth_life(w, STD22); B0 = copy(w.B)
    x = try_emit_structural_spore!(life, 0)
    chk(x.status === :emitted, "GS-1: the bridge lattice did not settle ($(x.status))")
    chk(x.rec.sites == smin && bits_eq(x.rec.cell_B, B0[smin]), "GS-1: cell_B is not bit-identical to the parent values")
    chk(bits_eq(life.w.B, B0) && all(i -> x.life.w.C[i] == 0 && x.life.w.B[i] === 0.0, smin), "GS-1: parent world written / patch not cleared")
    chk(x.rec.cell_rel == rel_coords(smin) && x.rec.cell_rel[1] == (0, 0), "GS-1: relative coordinates")
    # (c) torus-shortest relative coordinates (known answers)
    chk(rel_coords(sort([site(0, 3), site(23, 3), site(22, 3)])) == [(0, 0), (-2, 0), (-1, 0)], "GS-1: x wrap")
    chk(rel_coords([site(5, 0), site(5, 23)]) == [(0, 0), (0, -1)], "GS-1: y wrap")
    chk(rel_coords([site(0, 0), site(12, 0)]) == [(0, 0), (-12, 0)] && rel_coords([site(0, 0), site(11, 0)]) == [(0, 0), (11, 0)],
        "GS-1: the range -12..11")
    # (d) test seeds (STD_22, SHUF_22, EMPTY_0 parents and children): cell_B bit-identical to the pre-settlement state
    nb = 0
    for r in smoke_pairs(), x in (r.C === nothing ? (r.P,) : (r.P, r.C))
        for (rec, pb) in zip(x.emits, x.preB)
            chk(bits_eq(rec.cell_B, pb), "GS-1: $(r.arm) $(r.seed) spore $(rec.parent_id) cell_B differs from the parent values")
            chk(rec.cell_rel == rel_coords(rec.sites) && length(rec.sites) == K_CELLS, "GS-1: $(r.arm) $(r.seed) record coordinates")
            nb += 1
        end
    end
    chk(nb >= 1, "GS-1: no test-seed settlement to check (vacuous)")
    return (bridge_candidates = length(cands), bridge_rejected = r1, test_seed_settlements_checked = nb)
end

function gate_gs2()
    # (a) the known 7-cell line (B = 0.6) + STD_22: an actual settlement with every 2400-bit equality and the outflow bits
    life = synth_life(line7(), STD22); w0 = deepcopy(life.w)
    x = try_emit_structural_spore!(life, 0)
    chk(x.status === :emitted, "GS-2: the 7-cell settlement did not succeed ($(x.status))")
    S = x.rec.sites; wc = x.life.w
    chk(S == [site(4, 8), site(5, 8), site(6, 8)], "GS-2: the 7-cell patch $(S) is not the lex-min end")
    nsucc = 0
    setprecision(BigFloat, BIGPREC922) do
        exp22 = BigInt(22) * bf(P_EDGE)
        rem = [site(x, 8) for x in 7:10]
        debit = exsum(w0.B[rem]) - exsum(wc.B[rem])
        chk(debit == exp22 && bf(x.rec.copy_cost) == exp22 && x.rec.n_edges == 22, "GS-2: debit / charge")
        chk(bf(wc.B[site(7, 8)]) == bf(0.6) - exp22 && all(i -> wc.B[i] === 0.6, rem[2:end]), "GS-2: debit order (B desc, index asc)")
        chk(bf(wc.port.reservoir) - bf(w0.port.reservoir) == exp22, "GS-2: port credit")
        chk(wc.port.outflow === w0.port.outflow + Float64(exp22), "GS-2: outflow bits")
        chk(exsum(wc.A) + exsum(wc.B) + bf(wc.port.reservoir) + exsum(x.rec.cell_B) == exsum(w0.A) + exsum(w0.B) + bf(w0.port.reservoir),
            "GS-2: total not conserved")
        nsucc += 1
    end
    # (b) q_i at 0.95 is 95 (not 96); a few more known values
    chk(q_units(0.95) == 95, "GS-2: q_units(0.95) = $(q_units(0.95)) != 95")
    chk(q_units(0.6) == 51 && q_units(THETA_EXIST) == 0 && q_units(0.19) == 0 && q_units(1.0) == 102, "GS-2: q_units known values")
    # (c) the port boundary 2^8: reservoir prevfloat(256.0) -> deferred, the parent unchanged bit for bit; 255.5 and 300.0 settle
    lb = synth_life(line7(; reservoir = prevfloat(256.0)), STD22); wb = deepcopy(lb.w)
    xb = try_emit_structural_spore!(lb, 0)
    chk(xb.status === :port_boundary_deferred && xb.life === lb, "GS-2: prevfloat(256.0) gave $(xb.status), expected :port_boundary_deferred")
    chk(bits_eq(lb.w.B, wb.B) && lb.w.port.reservoir === wb.port.reservoir && lb.w.port.outflow === wb.port.outflow && lb.w.C == wb.C,
        "GS-2: the deferred attempt changed B / reservoir / outflow")
    for r in (255.5, 300.0)
        xr = try_emit_structural_spore!(synth_life(line7(; reservoir = r), STD22), 0)
        chk(xr.status === :emitted, "GS-2: reservoir $r gave $(xr.status)")
        nsucc += 1
    end
    # (d) the boundary with a second violation: the honest candidate at prevfloat(256.0) (built as in try_emit_structural_spore!)
    # defers; with cell_B[1] -> nextfloat(cell_B[1]) it is rejected by SETTLE-4, not deferred
    wp = lb.w; Sb = select_patch(wp, :min); inSb = Set(Sb)
    remb = [i for i in eachindex(wp.C) if wp.C[i] != 0 && !(i in inSb)]
    sort!(remb; lt = (i, j) -> wp.B[i] != wp.B[j] ? wp.B[i] > wp.B[j] : i < j)
    wq = deepcopy(wp); for i in Sb; wq.C[i] = 0x00; wq.B[i] = 0.0; end
    left = length(STD22)
    for i in remb
        left == 0 && break
        u = min(q_units(wp.B[i]), left); left -= u; wq.B[i] -= Float64(u) * P_EDGE
    end
    chk(left == 0, "GS-2: (d) fixture debit")
    cost = Float64(length(STD22)) * P_EDGE; LabCore.port_give!(wq.port, cost)
    cb = [wp.B[i] for i in Sb]
    chk(verify_spore_settlement!(wp, deepcopy(wq), lb.b, Sb, remb, copy(cb), cost) === :port_boundary_deferred,
        "GS-2: (d) the honest boundary candidate was not deferred (vacuous)")
    cbx = copy(cb); cbx[1] = nextfloat(cbx[1])
    rd = try; verify_spore_settlement!(wp, deepcopy(wq), lb.b, Sb, remb, cbx, cost); "returned"; catch e; emsg(e); end
    chk(startswith(rd, "SETTLE-4:"), "GS-2: (d) boundary + cell_B[1] nextfloat was not rejected by SETTLE-4 ($rd)")
    return (settlements_ok = nsucc, q_095 = q_units(0.95), boundary = xb.status, boundary_plus_cellB = first(rd, 9))
end

function gate_gs3()
    # (a) no wires: 0 edges, no filling; multi-edges rejected
    b0 = build_circuit_from_wires(Tuple{Int,Int}[])
    chk(isempty(b0.edges) && isempty(b0.q0) && isempty(LabCore.init(b0).q), "GS-3: the empty wire set gave edges")
    chk(throws_prefix(() -> build_circuit_from_wires([(9, 9), (9, 9)]), "WIRES: duplicate"), "GS-3: the multi-edge [(9,9),(9,9)] was accepted")
    chk(throws_prefix(() -> build_circuit_from_wires([(0, 9)]), "WIRES:"), "GS-3: an edge outside the nodes was accepted")
    rs = smoke_pairs()
    em = Tuple{Int,Int,Bool}[]
    for s in TEST_SEEDS922
        r = pair_of(rs, :EMPTY_0, s)
        chk(isempty(r.wires) && r.P.nexec >= 1, "GS-3: EMPTY_0 $s did not run")
        chk(r.P.harvest == 0.0 && (r.C === nothing || r.C.harvest == 0.0), "GS-3: EMPTY_0 $s harvested $(r.P.harvest) / child")
        chk(!r.child_reproduced, "GS-3: EMPTY_0 $s child reproduced")
        push!(em, (s, r.parent_emitted, r.germinated))
    end
    # (b) 3-cell no-forage children (B = 1.0, A = 0) for T_CHILD steps: <= 6 cells at every step, no reproduction
    nf = []
    for (tag, ws, gf) in (("EMPTY_0 wires, env_stat drive", EMPTY0, s -> child_drive(929201, s)), ("STD_22 wires, (0,0) drive", STD22, s -> (0, 0)))
        cs = child_seed_of(929201)
        cl = synth_child(ws, [1.0, 1.0, 1.0], [(0, 0), (1, 0), (2, 0)], cs)
        x = run_life(cl, AM.TabL(), gf, AM.rand_u64_stream(cs, T_CHILD), T_CHILD; trace_cells = true)
        mx = isempty(x.ncells) ? 0 : maximum(x.ncells)
        chk(mx <= 2 * K_CELLS && isempty(x.emits) && x.harvest == 0.0, "GS-3: no-forage child ($tag) reached $mx cells / emitted $(length(x.emits))")
        chk(x.dead || x.nexec == T_CHILD, "GS-3: no-forage child ($tag) did not cover $T_CHILD steps")
        push!(nf, (tag = tag, max_cells = mx, living_steps = x.nexec, died_at = x.death))
    end
    # (c) SHUF_22 structure on the test seeds
    sh = [(s, wire_comp(shuf22_wires(s))) for s in TEST_SEEDS922]
    for (s, c) in sh; chk(c.n == 22 && c.CC == 4 && c.to_R == 0 && shuf22_wires(s) != STD22, "GS-3: SHUF_22 $s $c"); end
    return (empty0_runs = em, no_forage = nf, shuf22 = sh)
end

# The engine copy against the S91b adapter's _live_s91b (allow_div = true is the unchanged physics), 50 steps from a raised state.
function engine_identity(seed::Integer, steps::Integer)
    st = cached_init(seed); l = st.life; pred = st.pred
    ru = AM.rand_u64_stream(seed, steps); n = 0
    for s in 0:steps-1
        AM._empty_body(l) && break
        g = parent_drive(s)
        ast = AM.AUEATabLMemState(l, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        b1 = AM._Box(AM.NOREC); b2 = AM._Box(AM.NOREC)
        n1 = live922(H922(AM._make_draw(b1, AD8, ast, ru[s+1]), true, 0.0), l, g)
        n2 = Base.invokelatest(AM._live_s91b, AM._make_draw(b2, AD8, ast, ru[s+1]), l, g, 0.02, 0.004, 0.002, :bin3, true, true, false)
        chk(AM.onelife_encode(n1) == AM.onelife_encode(n2), "GS-4: _live_s92_2 differs from _live_s91b at step $s")
        r = b1.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        l = n1; n += 1
    end
    return n
end

function gate_gs4()
    # (a) single germination; a failed germination does not consume the spore
    life = synth_life(line7(), STD22); x = try_emit_structural_spore!(life, 0)
    reg = SporeRegistry(); register_spore!(reg, x.rec)
    chk(throws_prefix(() -> germinate_structural_spore!(reg, x.rec.parent_id, 1, 1; inj = Inj922(no_carrier = true)), "GERM-CARRIER"),
        "GS-4: the carrier-less germination was not rejected")
    cl = germinate_structural_spore!(reg, x.rec.parent_id, 1, 1)
    chk(throws_prefix(() -> germinate_structural_spore!(reg, x.rec.parent_id, 1, 1), "REGISTRY"), "GS-4: a second germination was accepted")
    chk(throws_prefix(() -> germinate_structural_spore!(reg, x.rec.parent_id, 2, 1), "REGISTRY"), "GS-4: an unregistered spore germinated")
    # (a') the registry keeps its own copy: a change to the caller's record after registration does not reach the child
    lr = synth_life(line7(), STD22); B0r = copy(lr.w.B); xr = try_emit_structural_spore!(lr, 0)
    regr = SporeRegistry(); register_spore!(regr, xr.rec)
    cb0 = copy(xr.rec.cell_B)
    xr.rec.cell_B[1] += 1.0
    wr = germinate_structural_spore!(regr, xr.rec.parent_id, 1, 1).w
    setprecision(BigFloat, BIGPREC922) do
        chk(sum(BigFloat.(wr.B)) == exsum(cb0) && exsum(cb0) == exsum(B0r[xr.rec.sites]) && exsum(cb0) != exsum(xr.rec.cell_B),
            "GS-4: (a') the child's matter $(Float64(sum(BigFloat.(wr.B)))) differs from the settled carrier $(Float64(exsum(cb0)))")
    end
    # (b) right after germination (before exp_step 0) no re-emission
    chk(try_emit_structural_spore!(cl, 0).status === :no_patch, "GS-4: a fresh child could settle")
    z = run_life(cl, AM.TabL(), s -> (0, 0), UInt64[], 0)
    chk(z.ncut == 0 && isempty(z.emits) && z.nexec == 0, "GS-4: a 0-step run attempted a cut")
    # (c) the death paths, separately: (a) dead = true: returned as it is; (b) dead = false with an empty body: the detection only
    st = AM.TabL(); base = arm_parent(929201, STD22)[1]
    deadl = AM._detect(base)
    emptyl = deepcopy(base); emptyl.w.C .= 0x00
    (deadl.dead && !AM._empty_body(deadl) && !emptyl.dead && AM._empty_body(emptyl)) || error("GS-4: death fixtures malformed")
    function counted(l)
        d0 = NDETECT922[]; l0 = NLIVE922[]; c0 = NCUT922[]
        y = run_life(l, st, parent_drive, AM.rand_u64_stream(929201, 50), 50)
        return (y, NDETECT922[] - d0, NLIVE922[] - l0, NCUT922[] - c0)
    end
    ya, da, la, ca = counted(deadl)
    chk(da == 0 && la == 0 && ca == 0 && ya.nexec == 0 && ya.ndet == 0 && ya.life === deadl, "GS-4: (a) dead: _detect $da, _live $la, cuts $ca")
    yb, db, lb, cb = counted(emptyl)
    chk(db == 1 && lb == 0 && cb == 0 && yb.ndet == 1 && yb.dead && yb.death == 0 && yb.life.dead && yb.life.death == yb.life.t,
        "GS-4: (b) empty body: _detect $db, _live $lb, cuts $cb")
    # (d) division: DIV born >= 1, NODIV born == 0 (929201, STD_22 parent)
    rs = smoke_pairs()
    div = pair_of(rs, :STD_22, 929201).P.born
    nod = run_pair(:STD_22, 929201; allow_div = false, child = false).P.born
    chk(div >= 1 && nod == 0, "GS-4: born_during_exp DIV $div (>= 1) / NODIV $nod (== 0)")
    # (e) the STD_22 test parents emit
    pe = [(s, pair_of(rs, :STD_22, s).parent_emitted) for s in TEST_SEEDS922]
    chk(sum(p[2] for p in pe) >= 1, "GS-4: no STD_22 test parent emitted a spore (review before run)")
    ne = engine_identity(929201, 50)
    chk(ne == 50, "GS-4: engine identity covered $ne steps")
    return (death_a = (detect = da, live = la, cut = ca), death_b = (detect = db, live = lb, cut = cb), div_born = div, nodiv_born = nod,
            std22_parent_emitted = pe, engine_identity_steps = ne)
end

function gate_gs5()
    Threads.nthreads() >= 2 || error("GS-5: needs julia -t >= 2 (nthreads = $(Threads.nthreads()))")
    js = smoke_jobs()
    th = smoke_pairs()
    se = reverse([run_pair(j[1], j[2]) for j in reverse(js)])
    for (a, b) in zip(th, se)
        chk(a.digest == b.digest && a.records_digest == b.records_digest && a.P.final_digest == b.P.final_digest &&
            (a.C === nothing) == (b.C === nothing) && (a.C === nothing || a.C.final_digest == b.C.final_digest),
            "GS-5: $(a.arm) $(a.seed) threaded vs single-thread differ")
    end
    return (pairs = length(js), nthreads = Threads.nthreads())
end

# ================================================================ NC record, prechecks and the 5-way gate (spec §4.4)
const NC_IDS922 = ("NC-S1", "NC-S2", "NC-S3", "NC-S4", "NC-S5", "NC-S6", "NC-S7", "NC-S8")
const NC_PATH922 = joinpath(OUT922, "neg_controls.out")
const SCRIPTS922 = ("experiments/s92_2_structural_spore/s92_2_run.jl", "experiments/s92_2_structural_spore/neg_controls.jl")
script_sha_line(; sha = filesha) = "script_sha256 run=$(sha(SCRIPTS922[1])) nc=$(sha(SCRIPTS922[2]))"
# The NC log: exactly 1 script_sha256 line, equal to the current one (missing / duplicate / extra / wrong: INVALID); then a confirmed
# ACCEPTED_UNEXPECTEDLY of a known id: STOP_REDESIGN (before any check of the other lines' form); then exactly the 8 ids once each, all REJECTED_AS_EXPECTED (else INVALID).
function nc_log_status(ls::Vector{String}; want_sha::String)
    sh = [l for l in ls if startswith(l, "script_sha256")]
    length(sh) == 1 || return (status = :INVALID, msg = "$(length(sh)) script_sha256 lines (exactly 1 required)")
    sh[1] == want_sha || return (status = :INVALID, msg = "script_sha256 line $(repr(sh[1])) != current $(repr(want_sha))")
    nl = [split(l) for l in ls if startswith(l, "NC-")]
    acc = unique([String(t[1]) for t in nl if length(t) >= 2 && t[2] == "ACCEPTED_UNEXPECTEDLY" && String(t[1]) in NC_IDS922])
    isempty(acc) || return (status = :STOP_REDESIGN, msg = "unexpected acceptance confirmed: $(acc)")
    all(t -> length(t) >= 2, nl) || return (status = :INVALID, msg = "a malformed NC line")
    ids = [String(t[1]) for t in nl]
    unknown = setdiff(ids, NC_IDS922)
    isempty(unknown) || return (status = :INVALID, msg = "unknown NC ids $(unknown)")
    dup = [i for i in unique(ids) if count(==(i), ids) > 1]
    isempty(dup) || return (status = :INVALID, msg = "duplicate NC ids $(dup)")
    miss = setdiff(collect(NC_IDS922), ids)
    isempty(miss) || return (status = :INVALID, msg = "missing NC ids $(miss)")
    bad = [String(t[1]) for t in nl if t[2] != "REJECTED_AS_EXPECTED"]
    isempty(bad) || return (status = :INVALID, msg = "NC ids not REJECTED_AS_EXPECTED: $(bad)")
    return (status = :OK, msg = "8 NC ids REJECTED_AS_EXPECTED, 1 script_sha256 line OK")
end

function smoke_gates()
    return (gs1 = gate_gs1(), gs2 = gate_gs2(), gs3 = gate_gs3(), gs4 = gate_gs4(), gs5 = gate_gs5(), gs6 = gate_gs6())
end
# E0's required checks of run, every file read inside try; never throws. On a failure the reasons, "E0: MISS" and the gate
# (STOP_REDESIGN on a confirmed unexpected NC acceptance, else INVALID) are said and ok = false is returned.
function run_prechecks(say; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha,
                       read_nc = () -> readlines(NC_PATH922), gates = smoke_gates)
    fails = String[]; nc = :UNKNOWN
    try
        frozen92_2(; read_lines = read_lines, read_text = read_text, sha = sha); say("frozen92_2: OK")
    catch e
        push!(fails, "frozen92_2: $(emsg(e))")
    end
    try
        for (p, h) in UNCHANGED922
            (x = sha(p)) == h || error("SHA-256 of $p is $x, expected $h (unchanged reference)")
        end
        say("code hash: $(compute_code_hash(; sha = sha)[1:16])... (7 unchanged references)")
    catch e
        push!(fails, "code hash: $(emsg(e))")
    end
    try
        want = script_sha_line(; sha = sha)
        r = nc_log_status(read_nc(); want_sha = want); nc = r.status
        r.status === :OK ? say("neg_controls.out: $(r.msg)") : push!(fails, "neg_controls.out: $(r.msg)")
    catch e
        nc = :INVALID; push!(fails, "neg_controls.out: $(emsg(e))")
    end
    if isempty(fails)
        try
            g = gates(); say("smoke gates GS-1..GS-6: PASS $(g)")
        catch e
            push!(fails, "smoke gates: $(emsg(e))")
        end
    end
    isempty(fails) && return (ok = true, gate = "", fails = fails)
    gate = nc === :STOP_REDESIGN ? "STOP_REDESIGN" : "INVALID"
    try
        for f in fails; say("E0 required check failed: $f"); end
        say("E0: MISS; stage2_gate: $gate")
    catch
    end
    return (ok = false, gate = gate, fails = fails)
end

# The 5-way gate in its priority order (spec §4.4).
function stage2_gate(; nc_status::Symbol, e0::Bool, pe_std::Int, pe_empty::Int, cr_empty::Int, cr_std::Int, cr_std_same::Int,
                     cr_std_indep::Int, cr_shuf::Int)
    nc_status === :STOP_REDESIGN && return (gate = "STOP_REDESIGN", hold_reason = "")
    e0 || return (gate = "INVALID", hold_reason = "")
    cr_empty >= 1 && return (gate = "HOLD_NO_WIRE_EFFECT", hold_reason = "")
    (pe_empty >= 12 && cr_std >= 12 && cr_std_same >= 6 && cr_std_indep >= 6 && cr_std > cr_shuf) &&
        return (gate = "PROCEED_STAGE3", hold_reason = "")
    rs = String[]
    pe_std < 12 && push!(rs, "parent_emitted_std_lt_12")
    pe_empty < 12 && push!(rs, "parent_emitted_empty_lt_12")
    (cr_std < 12 || cr_std_same < 6 || cr_std_indep < 6) && push!(rs, "std_repro_below_threshold")
    cr_std > cr_shuf || push!(rs, "std_not_gt_shuf")
    isempty(rs) && error("stage2_gate: HOLD without a reason")
    return (gate = "HOLD", hold_reason = join(rs, ","))
end

function gate_gs6()
    good_sha = script_sha_line()
    good = ["# synthetic NC log (GS-6 only)"; good_sha; ["$id REJECTED_AS_EXPECTED X :: synthetic" for id in NC_IDS922]]
    chk(nc_log_status(good; want_sha = good_sha).status === :OK, "GS-6: the synthetic valid NC log was rejected")
    stubgates() = (stub = true,)
    function rec(; read_nc = () -> good, read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha, gates = stubgates)
        io = IOBuffer(); say(x...) = println(io, string(x...))
        pc = try
            run_prechecks(say; read_nc = read_nc, read_lines = read_lines, read_text = read_text, sha = sha, gates = gates)
        catch e
            error("GS-6: run_prechecks threw $(emsg(e))")
        end
        return (pc, String(take!(io)))
    end
    pc0, _ = rec(); chk(pc0.ok, "GS-6: the valid prechecks failed: $(pc0.fails)")
    i1 = findfirst(==(good_sha), good)
    wrong = "script_sha256 run=$(repeat('0', 64)) nc=$(repeat('0', 64))"
    without(id) = [l for l in good if !startswith(l, id * " ")]
    cases = [
        ("NC log missing", (read_nc = () -> throw(SystemError("opening file $(NC_PATH922)", 2)),)),
        ("NC log read I/O error", (read_nc = () -> throw(SystemError("opening file $(NC_PATH922)", 13)),)),
        ("script_sha256 missing", (read_nc = () -> [good[1:i1-1]; good[i1+1:end]],)),
        ("script_sha256 duplicate", (read_nc = () -> [good[1:i1]; good_sha; good[i1+1:end]],)),
        ("script_sha256 extra", (read_nc = () -> [good; wrong],)),
        ("script_sha256 mismatch", (read_nc = () -> [good[1:i1-1]; wrong; good[i1+1:end]],)),
        ("NC id missing", (read_nc = () -> without("NC-S5"),)),
        ("NC id duplicate", (read_nc = () -> [good; "NC-S3 REJECTED_AS_EXPECTED X :: dup"],)),
        ("NC id unknown", (read_nc = () -> [good; "NC-S9 REJECTED_AS_EXPECTED X :: unknown"],)),
        ("NC not rejected", (read_nc = () -> [without("NC-S2"); "NC-S2 NOT_RUN X :: synthetic"],)),
        ("freeze file missing", (read_lines = p -> throw(SystemError("opening file $p", 2)),)),
        ("freeze file malformed", (read_lines = p -> [read_lines_lab(p); ""],)),
        ("predictions unreadable", (read_text = p -> throw(SystemError("opening file $p", 13)),)),
        ("spec SHA-256 mismatch", (sha = p -> p == FROZEN922[2][1] ? repeat('0', 64) : filesha(p),)),
        ("gate failure", (gates = () -> error("GS-2: synthetic gate failure"),)),
    ]
    for (tag, kw) in cases
        pc, txt = rec(; kw...)
        chk(!pc.ok && pc.gate == "INVALID" && occursin("E0: MISS", txt) && occursin("stage2_gate: INVALID", txt),
            "GS-6: case '$tag' not recorded as E0: MISS / stage2_gate: INVALID ($(pc.gate)): $txt")
    end
    acc = [without("NC-S4"); "NC-S4 ACCEPTED_UNEXPECTEDLY X :: synthetic"]
    for (tag, kw) in (("NC accepted", (read_nc = () -> acc,)), ("NC accepted + freeze missing", (read_nc = () -> acc, read_lines = p -> throw(SystemError("x", 2)))))
        pc, txt = rec(; kw...)
        chk(!pc.ok && pc.gate == "STOP_REDESIGN" && occursin("E0: MISS", txt) && occursin("stage2_gate: STOP_REDESIGN", txt),
            "GS-6: case '$tag' not recorded as STOP_REDESIGN: $txt")
    end
    # an unexpected acceptance next to a malformed line: STOP_REDESIGN first
    accm = [without("NC-S1"); "NC-S1 ACCEPTED_UNEXPECTEDLY X :: synthetic"]
    accm = [l for l in accm if !startswith(l, "NC-S2 ")]; push!(accm, "NC-S2")
    chk(nc_log_status(accm; want_sha = good_sha).status === :STOP_REDESIGN, "GS-6: NC-S1 accepted + malformed NC-S2 was not STOP_REDESIGN")
    pcm, txtm = rec(; read_nc = () -> accm)
    chk(!pcm.ok && pcm.gate == "STOP_REDESIGN" && occursin("stage2_gate: STOP_REDESIGN", txtm),
        "GS-6: NC-S1 accepted + malformed NC-S2 not recorded as STOP_REDESIGN: $txtm")
    # real CLI start from an isolated copy lacking the adapter (I-R P4): the bootstrap guard records both verdicts, no evaluation
    iso = mktempdir("/tmp"; cleanup = false)
    isrc = joinpath(iso, "experiments", "s92_2_structural_spore"); mkpath(isrc)
    cp(@__FILE__, joinpath(isrc, "s92_2_run.jl"))
    chk(!isfile(joinpath(iso, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl")), "GS-6: the isolated copy has the adapter")
    cmd = `$(Base.julia_cmd()) --project=$(LAB922) $(joinpath(isrc, "s92_2_run.jl")) run`
    cout = IOBuffer()
    pr = run(pipeline(ignorestatus(cmd); stdout = cout, stderr = cout))
    ctxt = String(take!(cout)); f = joinpath(isrc, "out", "s92_2.out")
    ftxt = isfile(f) ? read(f, String) : ""
    for (w, t) in (("stdout", ctxt), ("out/s92_2.out", ftxt))
        chk(occursin("E0: MISS", t) && occursin("stage2_gate: INVALID", t) && occursin("bootstrap:", t),
            "GS-6: isolated CLI: $w lacks E0: MISS / stage2_gate: INVALID: $t")
        chk(!occursin("primary", t) && !occursin("EVAL_ALLOWED", t) && !occursin("frozen92_2: OK", t),
            "GS-6: isolated CLI: $w shows an evaluation start: $t")
    end
    chk(pr.exitcode == 0, "GS-6: isolated CLI exit code $(pr.exitcode)")
    # an I/O error while hashing the unchanged references: run_prechecks and main_run return E0: MISS / INVALID without throwing
    badsha(p) = any(u -> u[1] == p, UNCHANGED922) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    pch, txth = rec(; sha = badsha)
    chk(!pch.ok && pch.gate == "INVALID" && occursin("E0: MISS", txth) && occursin("stage2_gate: INVALID", txth) &&
        occursin("code hash:", txth), "GS-6: the code-hash I/O error not recorded as E0: MISS / INVALID: $txth")
    tmp = tempname()
    mr = try
        main_run(; outpath = tmp, echo = false, sha = badsha, gates = () -> error("GS-6: the gates must not be reached"))
    catch e
        error("GS-6: main_run threw $(emsg(e))")
    end
    txtr = read(tmp, String)             # the temporary file is left to the OS (no deletion)
    chk(mr === false && !EVAL_ALLOWED[] && occursin("E0: MISS", txtr) && occursin("stage2_gate: INVALID", txtr),
        "GS-6: main_run under the code-hash I/O error: $mr, $txtr")
    # the 5-way gate in its priority order
    base = (nc_status = :OK, e0 = true, pe_std = 24, pe_empty = 24, cr_empty = 0, cr_std = 14, cr_std_same = 7, cr_std_indep = 7, cr_shuf = 3)
    g(; kw...) = stage2_gate(; merge(base, values(kw))...)
    chk(g(; nc_status = :STOP_REDESIGN, e0 = false, cr_empty = 3).gate == "STOP_REDESIGN", "GS-6: gate priority 1")
    chk(g(; e0 = false, cr_empty = 3).gate == "INVALID", "GS-6: gate priority 2")
    chk(g(; cr_empty = 1).gate == "HOLD_NO_WIRE_EFFECT", "GS-6: gate priority 3")
    chk(g().gate == "PROCEED_STAGE3", "GS-6: gate priority 4")
    h = [g(; pe_empty = 11), g(; cr_std = 11), g(; cr_std_indep = 5), g(; cr_shuf = 14), g(; pe_std = 11, cr_std = 11)]
    chk(all(x -> x.gate == "HOLD" && !isempty(x.hold_reason), h), "GS-6: gate priority 5 / hold_reason")
    chk(h[1].hold_reason == "parent_emitted_empty_lt_12" && h[4].hold_reason == "std_not_gt_shuf", "GS-6: hold_reason values")
    return (invalid_cases = length(cases) + 2, stop_redesign_cases = 3, gate_cases = 4 + length(h))
end

# ================================================================ metrics (spec §4.4)
g6(x) = @sprintf("%.6g", x)
function fsum(v)
    s = 0.0
    for x in v
        xf = Float64(x); isfinite(xf) || error("non-finite metric term $x")
        s = s + xf
    end
    isfinite(s) || error("non-finite metric sum")
    return s
end
function reach_stats(v::Vector{Int})
    isempty(v) && return "NA"
    srt = sort(v); n = length(srt)
    med = isodd(n) ? Float64(srt[(n + 1) ÷ 2]) : (srt[n ÷ 2] + srt[n ÷ 2 + 1]) / 2
    return "median=$(g6(med)) mean=$(g6(fsum(srt) / n)) min=$(srt[1]) max=$(srt[end])"
end
function arm_line(rs)
    n = length(rs); pe = count(r -> r.parent_emitted >= 1, rs); germ = count(r -> r.germinated, rs); cr = count(r -> r.child_reproduced, rs)
    rate = germ == 0 ? "NA" : "$(cr)/$(germ)=$(g6(cr / germ))"
    return (n = n, pe = pe, germ = germ, cr = cr,
            text = "parent_emitted=$pe parent_unemitted=$(n - pe) germinated=$germ child_reproduced=$cr reach_rate=$rate " *
                   "reach_steps=$(reach_stats([r.reach for r in rs if r.child_reproduced])) " *
                   "child_dead_unreproduced=$(count(r -> r.child_dead, rs)) child_alive_unreproduced=$(count(r -> r.child_alive, rs)) " *
                   "child_first_step_emit=$(count(r -> r.first_step, rs)) port_boundary_deferred=$(sum(r.deferred_total for r in rs; init = 0)) " *
                   "max_consecutive_deferred=$(maximum((r.deferred_max_run for r in rs); init = 0)) deferred_unreleased_at_end=$(sum(r.deferred_final for r in rs; init = 0)) " *
                   "external_reservoir_supplied=$(g6(fsum([CHILD_RESERVOIR for r in rs if r.germinated])))")
end

# The precheck readers (pckw) and echo are for GS-6 only; production calls main_run() with the defaults.
function main_run(; outpath::AbstractString = joinpath(OUT922, "s92_2.out"), echo::Bool = true, pckw...)
    io = IOBuffer()
    say(x...) = (s = string(x...); echo && (println(s); flush(stdout)); println(io, s))
    t0 = time()
    say("S92-2 run (spec r2). phenomenal_claim = :not_certified; nthreads $(Threads.nthreads())")
    pc = run_prechecks(say; pckw...)
    if !pc.ok
        write(outpath, take!(io)); return false
    end
    EVAL_ALLOWED[] = true
    one(j) = try
        r = run_pair(j[1], j[2]); r.finite || error("non-finite value in $(j)"); (valid = true, r = r, msg = "")
    catch e
        (valid = false, r = nothing, msg = emsg(e))
    end
    seeds = collect(EVAL_SEEDS)
    pj = [(a, s) for a in PRIMARY for s in seeds]
    dj = vcat([(DIAG_ALT, s) for s in seeds], [(a, s) for a in DIAG_MULTI for s in SAME_SEEDS])
    (length(pj) == 72 && length(dj) == 48) || error("run: job counts $(length(pj)) / $(length(dj))")
    res = [o[2] for o in tmap_try922(one, vcat(pj, dj))]
    say(@sprintf("threaded runs done (%d jobs, %.1f s; BO_CUR states computed %d)", length(pj) + length(dj), time() - t0, NINIT922[]))
    rer = reverse([one(j) for j in reverse(pj)])
    say(@sprintf("single-thread reverse-order rerun of the 72 primary pairs done (%.1f s)", time() - t0))
    pres = res[1:72]; dres = res[73:end]
    nvalid = count(x -> x.valid, pres); ndvalid = count(x -> x.valid, dres)
    ndet = count(i -> pres[i].valid && rer[i].valid && pres[i].r.digest == rer[i].r.digest && pres[i].r.records_digest == rer[i].r.records_digest, 1:72)
    say("\n# E0 checks")
    say("primary pairs valid & finite $(nvalid)/72; diagnostics valid & finite $(ndvalid)/48; determinism (threaded vs single-thread reverse) $(ndet)/72")
    for (j, x) in zip(vcat(pj, dj), res); x.valid || say("  invalid: $(j[1]) $(j[2]) :: $(x.msg)"); end
    e0 = nvalid == 72 && ndvalid == 48 && ndet == 72
    if nvalid < 72
        say("E0: MISS (invalid primary pairs); E1-E3 not computed; stage2_gate: INVALID")
        write(outpath, take!(io)); return false
    end
    R = Dict((x.r.arm, x.r.seed) => x.r for x in pres)
    blk(arm, ss) = [R[(arm, s)] for s in ss]
    say("\n# per arm and block (spec §4.4)")
    L = Dict{Tuple{Symbol,Symbol},Any}()
    for a in PRIMARY, (bn, ss) in ((:same_env, SAME_SEEDS), (:indep_env, INDEP_SEEDS), (:all, EVAL_SEEDS))
        L[(a, bn)] = arm_line(blk(a, ss))
        say("$(rpad(a, 8)) $(rpad(bn, 9)) $(L[(a, bn)].text)")
    end
    say("\n# SHUF_22 composition per seed (C->C, C->M, R->M, R->C, M->C, M->M, ->R)")
    for s in seeds; c = R[(:SHUF_22, s)].comp; say("  $s CC=$(c.CC) CM=$(c.CM) RM=$(c.RM) RC=$(c.RC) MC=$(c.MC) MM=$(c.MM) toR=$(c.to_R)"); end
    say("\n# per seed (arm seed parent_emitted parent_emit_step germinated child_reproduced reach child_dead)")
    for a in PRIMARY, s in seeds
        r = R[(a, s)]
        say("  $a $s $(r.parent_emitted) $(isempty(r.P.emits) ? -1 : r.P.emits[1].emitted_step) $(r.germinated) $(r.child_reproduced) $(r.reach) $(r.child_dead)")
    end
    # diagnostics
    say("\n# diagnostics (not part of the gate)")
    if ndvalid == 48
        D = Dict((x.r.arm, x.r.seed) => x.r for x in dres)
        for (bn, ss) in ((:same_env, SAME_SEEDS), (:indep_env, INDEP_SEEDS), (:all, EVAL_SEEDS))
            say("STD_22_ALT_PATCH $(rpad(bn, 9)) $(arm_line([D[(DIAG_ALT, s)] for s in ss]).text)")
        end
        da = arm_line([D[(DIAG_ALT, s)] for s in seeds]); ds = L[(:STD_22, :all)]
        say("ALT_PATCH vs STD_22: child_reproduced $(da.cr) vs $(ds.cr) (difference $(da.cr - ds.cr))")
        dv = [D[(:PARENT_MULTI_DIV, s)].parent_emitted for s in SAME_SEEDS]; nv = [D[(:PARENT_MULTI_NODIV, s)].parent_emitted for s in SAME_SEEDS]
        say("PARENT_MULTI parent settlements per seed (same_env): DIV $(dv) NODIV $(nv); totals DIV $(sum(dv)) NODIV $(sum(nv)); " *
            "means DIV $(g6(fsum(dv) / 12)) NODIV $(g6(fsum(nv) / 12))")
        say("PARENT_MULTI born_during_exp per seed: DIV $([D[(:PARENT_MULTI_DIV, s)].P.born for s in SAME_SEEDS]) NODIV $([D[(:PARENT_MULTI_NODIV, s)].P.born for s in SAME_SEEDS])")
    else
        say("diagnostics incomplete ($(ndvalid)/48 valid): not summarized")
    end
    # predictions and the gate
    pe_std = L[(:STD_22, :all)].pe; pe_empty = L[(:EMPTY_0, :all)].pe; cr_empty = L[(:EMPTY_0, :all)].cr
    cr_std = L[(:STD_22, :all)].cr; cr_same = L[(:STD_22, :same_env)].cr; cr_indep = L[(:STD_22, :indep_env)].cr; cr_shuf = L[(:SHUF_22, :all)].cr
    say("\n# predictions (frozen r2)")
    say("E0: $(e0 ? "HIT" : "MISS") (GS-1..GS-6 PASS, NC-S1..NC-S8 rejected, primary $(nvalid)/72, diagnostics $(ndvalid)/48 valid & finite, determinism $(ndet)/72)")
    say("E1: $(pe_empty >= 12 && cr_empty == 0 ? "HIT" : "MISS") (EMPTY_0 parent_emitted $pe_empty >= 12 and child_reproduced $cr_empty == 0)")
    say("E2: $(cr_std >= 12 && cr_same >= 6 && cr_indep >= 6 ? "HIT" : "MISS") (STD_22 child_reproduced $cr_std >= 12, same_env $cr_same >= 6, indep_env $cr_indep >= 6)")
    say("E3: $(cr_std > cr_shuf ? "HIT" : "MISS") (STD_22 child_reproduced $cr_std > SHUF_22 $cr_shuf)")
    gt = stage2_gate(; nc_status = :OK, e0 = e0, pe_std = pe_std, pe_empty = pe_empty, cr_empty = cr_empty, cr_std = cr_std,
                     cr_std_same = cr_same, cr_std_indep = cr_indep, cr_shuf = cr_shuf)
    say("stage2_gate: $(gt.gate)$(isempty(gt.hold_reason) ? "" : " hold_reason=$(gt.hold_reason)")")
    say("\n# pair digests (arm seed digest records_digest)")
    for (j, x) in zip(vcat(pj, dj), res); x.valid && say("$(j[1]) $(j[2]) $(x.r.digest) $(x.r.records_digest)"); end
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t0, Threads.nthreads()))
    write(outpath, take!(io))
    return true
end

function main_smoke()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    frozen92_2()
    say("S92-2 smoke (spec r2, test seeds 929201..929204 only). phenomenal_claim = :not_certified")
    say("frozen92_2: OK (freeze-s92-2.txt 2 lines, 2 frozen + 7 unchanged SHA-256, predictions.toml constants)")
    t = time(); failed = String[]
    for (name, f) in (("GS-1", gate_gs1), ("GS-2", gate_gs2), ("GS-3", gate_gs3), ("GS-4", gate_gs4), ("GS-5", gate_gs5), ("GS-6", gate_gs6))
        t1 = time()
        try
            x = f(); say("$name PASS $(x) ($(@sprintf("%.1f", time() - t1)) s)")
        catch e
            push!(failed, name); say("$name FAIL :: $(emsg(e))")
        end
    end
    rs = try; smoke_pairs(); catch e; say("smoke pairs: FAIL :: $(emsg(e))"); []; end
    say("smoke pairs (arm seed parent_emitted parent_emit_step germinated child_reproduced reach child_dead deferred digest):")
    for r in rs
        say("  $(r.arm) $(r.seed) $(r.parent_emitted) $(isempty(r.P.emits) ? -1 : r.P.emits[1].emitted_step) $(r.germinated) " *
            "$(r.child_reproduced) $(r.reach) $(r.child_dead) $(r.deferred_total) $(r.digest)")
    end
    say("BO_CUR states computed: $(NINIT922[]) (cache key (seed, $(code_hash922()[1:16])...))")
    say(script_sha_line())
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t, Threads.nthreads()))
    say(isempty(failed) ? "smoke: GS-1..GS-6 PASS" : "smoke: FAIL $(failed)")
    write(joinpath(OUT922, "smoke.out"), take!(io))
    isempty(failed) || error("smoke failed: $(failed)")
end

if abspath(PROGRAM_FILE) == @__FILE__
    mode = isempty(ARGS) ? "smoke" : ARGS[1]
    if mode == "smoke"
        main_smoke()
    elseif mode == "run"
        main_run() || exit(1)
    else
        error("usage: s92_2_run.jl [smoke|run]")
    end
end
