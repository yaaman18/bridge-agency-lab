# S92-3 run (discussion/specs/S92-3-draft-multigen-topo.md r2; predictions frozen in predictions.toml / experiments/freeze-s92-3.txt).
# Stage 3: multi-generation batch transfer of the non-parametric structural spore (a connected k = 3 live-cell patch, values copied,
# + a duplicate-free subset of the 48-edge universe U_48, dst in {C, M}) with one point mutation (ADD / DEL, p_mut = 0.40) per paid
# settlement, against a same-cost no-inheritance control. 2x2 arms INHERIT_MUT / NO_INHERIT_MUT / INHERIT_NOMUT / NO_INHERIT_NOMUT;
# G = 8 generations of T_GEN = 1000 steps, N_POP = 12; Gen 0 = FOUNDER_PATCH + 22 uniform U_48 wires per slot, shared by the 4 arms.
# Every settlement: the unified C_req = (n, n + 1) / (48,) precheck (balance and the 2400-bit port boundary) before the one mutation
# draw, then the independent 9-item 2400-bit gate verify_spore_settlement_s92_3!; every germination: SporeRegistry per (seed, arm)
# (owner, single germination, emitted_gen == target_gen - 1) and the shared helper _build_and_verify_germinated_life.
# smoke: frozen92_3 + GS-1..GS-7 on the test seeds 929301..929304 only (G = 3; -t 12 in process vs a real -t 1 subprocess).
# run: run_prechecks (frozen92_3, the 7 unchanged references, out/neg_controls.out, GS-1..GS-7; every file read inside try: a failure
# records E0: MISS and stage3_gate: INVALID, or STOP_REDESIGN on a confirmed unexpected NC acceptance), then 96 lineage runs
# (24 seeds x 4 arms, dynamic worker pool), the reverse-order single-thread rerun of the 16 pre-fixed representative runs
# (923001, 923002, 923013, 923014 x 4 arms), E0-E3 and the 5-way stage3_gate to out/s92_3.out. run is not executed before the
# independent I-R ACCEPT; the evaluation seeds are driven by run only (check_seed).
# Engine: core/one_life.jl's _live copied from its source text with LabCore.step_s91b! (the S91b draw hook) and
# step!(w, (), Ctl(may_divide = _ -> true)); the only insertions are two read-only meters (harvest, KC paid). core/, rust/, formal/ and
# the earlier experiments are not changed. 2400-bit checks run under setprecision(BigFloat, 2400) (asserted).
# Negative-control flags (Inj923) default to off; production never sets them. phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 12 experiments/s92_3_multigen_topo/s92_3_run.jl [smoke|run]

using SHA
using Printf
using TOML

const S923 = @__DIR__
const LAB923 = normpath(joinpath(S923, "..", ".."))
const OUT923 = joinpath(S923, "out")
# bootstrap guard (I-R checklist (a)): a load failure of the unchanged references read at top level (the adapter include,
# core/one_life.jl, the out/ directory) is recorded under run as E0: MISS before any evaluation, then exits 0. Even then out/neg_controls.out
# is read (inside try, SHA only): a confirmed unexpected acceptance of a required id under the current script_sha256 gives
# stage3_gate: STOP_REDESIGN (priority 1), anything else INVALID. A failed write of out/s92_3.out is noted on stdout with the verdict.
const RUN_MODE923 = abspath(PROGRAM_FILE) == abspath(@__FILE__) && !isempty(ARGS) && ARGS[1] == "run"
const NC_IDS923 = ["NC-E1a", "NC-E1b_bal", "NC-E1b_port", "NC-E1c", "NC-E2a", "NC-E2b", "NC-E2c", "NC-E3a", "NC-E3b",
                   "NC-E4a", "NC-E4b", "NC-E4c", "NC-E4d", "NC-E4e", "NC-E5a", "NC-E5b", "NC-E5c", "NC-E6a", "NC-E6b", "NC-E6c", "NC-E6d"]
const SCRIPTS923 = ("experiments/s92_3_multigen_topo/s92_3_run.jl", "experiments/s92_3_multigen_topo/neg_controls.jl")
const NC_PATH923 = joinpath(OUT923, "neg_controls.out")
script_sha_line923() = "script_sha256 run=$(bytes2hex(open(sha256, joinpath(LAB923, SCRIPTS923[1])))) nc=$(bytes2hex(open(sha256, joinpath(LAB923, SCRIPTS923[2]))))"
# The required ids recorded ACCEPTED_UNEXPECTEDLY, read only when the log has exactly 1 script_sha256 line equal to want_sha.
function nc_accepted923(ls::Vector{String}; want_sha::String)
    sh = [l for l in ls if startswith(l, "script_sha256")]
    (length(sh) == 1 && sh[1] == want_sha) || return String[]
    acc = String[]
    for l in ls
        startswith(l, "NC-") || continue
        i = findfirst(':', l); i === nothing && continue
        id = String(l[1:i-1]); t = split(l[i+1:end])
        (!isempty(t) && !occursin(' ', id) && t[1] == "ACCEPTED_UNEXPECTEDLY" && id in NC_IDS923 && !(id in acc)) && push!(acc, id)
    end
    return acc
end
# Never throws: (stop = true, msg) on a confirmed acceptance under the current script_sha256 of the two scripts on disk, else stop = false.
function nc_stop_check923(; read_nc = () -> readlines(NC_PATH923))
    try
        acc = nc_accepted923(read_nc(); want_sha = script_sha_line923())
        return isempty(acc) ? (stop = false, msg = "no confirmed unexpected acceptance") : (stop = true, msg = "unexpected acceptance confirmed: $(acc)")
    catch e
        return (stop = false, msg = "neg_controls.out not confirmed: $(first(replace(sprint(showerror, e), '\n' => ' '), 200))")
    end
end
verdict923(txt) = join([l for l in split(txt, '\n') if startswith(l, "E0:") || startswith(l, "stage3_gate:")], "\n")
# Never throws: out/s92_3.out written, or the failure and the verdict lines said on `io` (stdout) and flushed.
function write_out923(path::AbstractString, txt::AbstractString; io::IO = stdout)
    try
        write(path, txt); return true
    catch e
        try
            print(io, "s92_3.out write failed: $(path): $(first(replace(sprint(showerror, e), '\n' => ' '), 300))\n$(verdict923(txt))\n"); flush(io)
        catch
        end
        return false
    end
end
function bootstrap_fail923(e, what)
    RUN_MODE923 || rethrow(e)
    m = first(replace(sprint(showerror, e), '\n' => ' '), 400)
    nc = nc_stop_check923()
    txt = "E0 required check failed: bootstrap: $what: $m\n" * (nc.stop ? "neg_controls.out: $(nc.msg)\n" : "") *
          "E0: MISS; stage3_gate: $(nc.stop ? "STOP_REDESIGN" : "INVALID")\n"
    print(stdout, txt); flush(stdout)
    try; mkpath(OUT923); catch; end
    write_out923(joinpath(OUT923, "s92_3.out"), txt)
    exit(0)
end
try
    include(joinpath(LAB923, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl"))   # Main: LabCore, AUESeamBed
catch e
    bootstrap_fail923(e, "experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl")
end
using .AUESeamBed
import .AdapterAUEATabLMem as AM
const MC = AM.S90MemCore
try; mkpath(OUT923); catch e; bootstrap_fail923(e, "mkpath out/"); end
const OneLife2 = AM.OneLife{AM.LawL2}

chk(c::Bool, msg) = c || error(msg)
emsg(e) = first(replace(sprint(showerror, e), '\n' => ' '), 400)
throws_prefix(f, pre::AbstractString) = try; f(); false; catch e; startswith(emsg(e), pre); end

# ================================================================ frozen inputs (spec §1)
const FREEZE923 = "experiments/freeze-s92-3.txt"
const FROZEN923 = [
    ("experiments/s92_3_multigen_topo/predictions.toml", "5d4097b4a29eac3ad93270f19e2b79b389d0796d1dad9124be9b469fef4e1413"),
    ("discussion/specs/S92-3-draft-multigen-topo.md", "1999a98c13fa96860353adefcd272dd22bf3ea885f1f0a427067af95f3359682"),
]
# the unchanged references (spec §1, the S92-2 baseline)
const UNCHANGED923 = [
    ("core/LabCore.jl", "2a687291b52d9d158bdb971e4feb333377fb4a918937bfe67b9d5d0748ade21c"),
    ("core/one_life.jl", "c61c5a2152e47c9bb8555e4ed91e815255ebbf2560bf456d6faa1f9943fb6044"),
    ("core/circuit.jl", "295a6e17b4d99f90a67961187911ca36270d199b5806a9acbe4be4d8a20d1473"),
    ("core/matter.jl", "00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca"),
    ("experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl", "a35f87830c4ca41330e9276cfc3bd9bc5b2fc4fea1339225b89efb16eda576f5"),
    ("experiments/s91_aue_memory/bed_mem.jl", "ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a"),
    ("experiments/s90_l2l_trm/mem_core.jl", "e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08"),
]
filesha(p) = bytes2hex(open(sha256, joinpath(LAB923, p)))
read_lines_lab(p) = readlines(joinpath(LAB923, p))
read_text_lab(p) = read(joinpath(LAB923, p), String)

# ================================================================ world constants (spec §2.1), seeds and RNG tags (spec §1)
const MD = LabCore.MATTER_DEF
const THETA_EXIST = MD.THETA_EXIST
const K_CELLS = 3
const K_REM_MIN = K_CELLS + 1
const P_EDGE = 1.0 / 128.0
const T_GEN = 1000
const N_POP = 12
const G_GENS = 8
const G_SMOKE = 3
const INIT_EDGES = 22
const NU = 48
const CHILD_RESERVOIR = 300.0
const BIGPREC923 = 2400
const P_MUT = 0.40
const P_DEL = 0.20
const P_ADD = 0.20
const P_NONE = 0.60
(P_EDGE === 2.0^-7 && MD.W == 24 && MD.H == 24 && THETA_EXIST == 0.2 && MD.THETA_DIV == 0.8 && MD.CAP == 1.0 && MD.METAB == 0.004 &&
 MD.TURNOVER == 0.02 && MD.BIND == 0.25 && MD.EROSION == 0.002 && P_DEL + P_ADD == P_MUT) ||
    error("S92-3: the world constants differ from spec §2.1")

const SAME_SEEDS = 923001:923012
const INDEP_SEEDS = 923013:923024
const EVAL_SEEDS = 923001:923024
const REP_SEEDS = [923001, 923002, 923013, 923014]
const TEST_SEEDS923 = 929301:929304
const FOUNDER_SEED = 929301
const EVAL_ALLOWED = Ref(false)   # set by main_run only, after run_prechecks passed
function check_seed(seed::Integer)
    seed in TEST_SEEDS923 && return Int(seed)
    (seed in EVAL_SEEDS && EVAL_ALLOWED[]) && return Int(seed)
    error("seed $seed: only the test seeds 929301..929304 outside run (evaluation seeds are driven by run only)")
end
# test seeds: 929301..929302 in the same_env block, 929303..929304 in the indep_env block (same phase formula)
block_of(seed) = (seed in SAME_SEEDS || seed in 929301:929302) ? :same_env :
                 (seed in INDEP_SEEDS || seed in 929303:929304) ? :indep_env : error("block_of: seed $seed")
const PS_BASE = 923012
const PS_MS = 173
const PS_MG = 271
const PS_MOD = 999
const PS_OFF = 1
phase_shift(seed, g) = block_of(seed) === :same_env ? 0 : ((seed - PS_BASE) * PS_MS + g * PS_MG) % PS_MOD + PS_OFF
gen_drive(seed, g, s) = AM.env_drive(:env_stat, s + phase_shift(seed, g))

const TAG_FOUNDER = "S92-3:founder_tabl"
const TAG_GEN0 = "S92-3:gen0_wires"
const TAG_NOISE = "S92-3:life_noise"
const TAG_TABL = "S92-3:tabl_draw"
const TAG_MUT = "S92-3:mut"
const TAG_TRANSFER = "S92-3:transfer"
const TAG_NOINH = "S92-3:noinherit_wires"
# derive_u32 (spec §1): the first 4 bytes of SHA-256("<tag>:<part1>:<part2>...") as a little-endian UInt32, given to Mulberry as Int64.
function derive_u32(tag::AbstractString, parts...)::UInt32
    h = sha256("$(tag):" * join(string.(parts), ":"))
    return UInt32(h[1]) | (UInt32(h[2]) << 8) | (UInt32(h[3]) << 16) | (UInt32(h[4]) << 24)
end
mrng(tag, parts...) = LabCore.Mulberry(Int64(derive_u32(tag, parts...)))
noise_state(seed, g, slot) = LabCore.state_int32(mrng(TAG_NOISE, seed, g, slot))
tabl_stream(seed, g, slot, steps) = AM.rand_u64_stream(Int(derive_u32(TAG_TABL, seed, g, slot)), steps)

# ================================================================ arms (spec §4.1)
struct ArmCfg
    name::String
    inherit::Bool
    is_mut::Bool
end
const ARM_IM = ArmCfg("INHERIT_MUT", true, true)
const ARM_NIM = ArmCfg("NO_INHERIT_MUT", false, true)
const ARM_INOM = ArmCfg("INHERIT_NOMUT", true, false)
const ARM_NINOM = ArmCfg("NO_INHERIT_NOMUT", false, false)
const ARMS = [ARM_IM, ARM_NIM, ARM_INOM, ARM_NINOM]
const ARM_BY_NAME = Dict(a.name => a for a in ARMS)
const FOUNDER_ARM = ArmCfg("FOUNDER", true, false)        # the founder-patch run only (NOMUT settlement rule, no registry)
mut_tag(a::ArmCfg) = a.is_mut ? "MUT" : "NOMUT"
transfer_key(a::ArmCfg, g::Integer) = g == 0 ? mut_tag(a) : a.name

# The frozen inputs: experiments/freeze-s92-3.txt is exactly the 2 lines "<sha256>  <path>" of FROZEN923 in order, the frozen files
# and the unchanged references match, and every field of predictions.toml matches the code (texts by key and type; their bytes are
# pinned by the frozen SHA-256). Every read goes through the given readers (run_prechecks calls this inside its try).
function freeze_lines_check(lines)
    length(lines) == length(FROZEN923) || return "freeze-s92-3.txt has $(length(lines)) lines, expected exactly $(length(FROZEN923))"
    for (j, (l, (p, h))) in enumerate(zip(lines, FROZEN923))
        l == "$h  $p" || return "freeze-s92-3.txt line $j $(repr(l)) != the code constant for $p"
    end
    return nothing
end
const TEXT = :text
const E1_LE = 5
const E2_WINS = 10
const E3_WINS = 18
const HOLD_REASONS = ["same_env_wins_below_10", "indep_env_wins_below_10", "same_env_median_le_0", "indep_env_median_le_0"]
const TOML_EXPECTED = Dict{String,Any}(
    "meta" => Dict{String,Any}(
        "experiment" => "S92-3", "stage" => "stage3_multigen_topo", "status" => "frozen_r2", "g_gens" => G_GENS, "smoke_g_gens" => G_SMOKE,
        "t_gen" => T_GEN, "n_pop" => N_POP, "init_edges" => INIT_EDGES, "universe_edges" => NU,
        "universe_rule" => "dst_in_CM_only_zero_R_dst_immutable_world_law", "k_cells" => K_CELLS, "k_rem_min" => K_REM_MIN,
        "p_edge" => P_EDGE, "bigprec" => BIGPREC923, "p_mut" => P_MUT, "p_del" => P_DEL, "p_add" => P_ADD, "p_none" => P_NONE,
        "child_reservoir" => CHILD_RESERVOIR, "child_spontaneous" => false,
        "precheck_creq_rule" => "unified_all_4_arms_n_and_min_n_plus_1_48_before_mutation_draw",
        "billing_rule" => "max_parent_child_edges_exact_2400bit_cum_spores_paid_only_ge_1",
        "transfer_key_rule" => "g0_shared_mut_tag_g1plus_arm_name", "gen0_match_scope" => "founder_patch_plus_slot_1_to_12_wires",
        "spore_id_rule" => "tuple_emitted_gen_parent_slot_emit_seq_lex_asc", "registry_scope" => "per_seed_arm_independent_owner",
        "founder_patch_seed" => FOUNDER_SEED, "zero_denom_rate_rule" => "NA", "empty_empty_jaccard" => 1.0,
        "phenomenal_claim" => "not_certified", "seed_reuse_policy" => TEXT),
    "phase_shift" => Dict{String,Any}("base_seed" => PS_BASE, "mul_seed" => PS_MS, "mul_gen" => PS_MG, "modulo" => PS_MOD, "offset" => PS_OFF),
    "rng_tags" => Dict{String,Any}("founder_tabl" => TAG_FOUNDER, "gen0_wires" => TAG_GEN0, "life_noise" => TAG_NOISE,
                                   "tabl_draw" => TAG_TABL, "mut" => TAG_MUT, "transfer" => TAG_TRANSFER, "noinherit_wires" => TAG_NOINH),
    "seeds" => Dict{String,Any}(
        "evaluation" => Dict{String,Any}("same_env" => [first(SAME_SEEDS), last(SAME_SEEDS)], "indep_env" => [first(INDEP_SEEDS), last(INDEP_SEEDS)],
                                         "determinism_rep_same" => REP_SEEDS[1:2], "determinism_rep_indep" => REP_SEEDS[3:4]),
        "test_fixtures" => Dict{String,Any}("smoke_nc" => [first(TEST_SEEDS923), last(TEST_SEEDS923)], "existing_repo_intersection" => 0)),
    "arms" => Dict{String,Any}("all" => [a.name for a in ARMS], "primary_pair" => [ARM_IM.name, ARM_NIM.name],
                               "secondary_pure_selection_pair" => [ARM_INOM.name, ARM_NINOM.name],
                               "secondary_mutation_pair" => [ARM_IM.name, ARM_INOM.name]),
    "negative_controls" => Dict{String,Any}("required_count" => 21, "exact_once_per_id" => true, "required_ids" => NC_IDS923),
    "predictions" => Dict{String,Any}(
        "E0" => Dict{String,Any}("description" => TEXT, "required_lineage_runs" => 96, "required_nc_count" => 21, "required_det_rep_runs" => 16,
                                 "determinism_check" => "smoke_full_t1_vs_t12_plus_rep_16_of_96_reverse_single_thread_match"),
        "E1" => Dict{String,Any}("description" => TEXT, "arm" => ARM_IM.name, "gen0_zero_spore_same_env_le" => E1_LE,
                                 "gen0_zero_spore_indep_env_le" => E1_LE),
        "E2" => Dict{String,Any}("description" => TEXT, "arm" => ARM_IM.name, "baseline" => ARM_NIM.name, "wins_same_env_ge" => E2_WINS,
                                 "wins_indep_env_ge" => E2_WINS, "median_diff_same_env_gt" => 0.0, "median_diff_indep_env_gt" => 0.0),
        "E3" => Dict{String,Any}("description" => TEXT, "arm" => ARM_INOM.name, "baseline" => ARM_NINOM.name, "wins_total_ge" => E3_WINS,
                                 "median_diff_total_gt" => 0.0)),
    "stage3_gate" => Dict{String,Any}("description" => TEXT, "priority_1_stop_redesign" => TEXT, "priority_2_invalid" => TEXT,
                                      "priority_3_hold_gen0_collapse" => TEXT, "priority_4_stage3_pass" => TEXT,
                                      "priority_5_hold_no_selection" => TEXT, "hold_reasons" => HOLD_REASONS))
function toml_match(got, want, path::String)
    if want isa Dict
        got isa Dict || error("predictions.toml $path is not a table")
        Set(keys(got)) == Set(keys(want)) ||
            error("predictions.toml $path keys differ (extra $(setdiff(keys(got), keys(want))), missing $(setdiff(keys(want), keys(got))))")
        for k in sort(collect(keys(want))); toml_match(got[k], want[k], "$path.$k"); end
    elseif want === TEXT
        (got isa String && !isempty(got)) || error("predictions.toml $path is not a non-empty text")
    else
        ((typeof(got) == typeof(want) || (got isa Vector && want isa Vector)) && got == want) ||
            error("predictions.toml $path = $(repr(got)) differs from the code ($(repr(want)))")
    end
    return true
end
toml_check(txt::AbstractString) = toml_match(TOML.parse(txt), TOML_EXPECTED, "")
function frozen92_3(; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha)
    r = freeze_lines_check(read_lines(FREEZE923)); r === nothing || error("frozen92_3: $r")
    for (p, h) in FROZEN923
        (x = sha(p)) == h || error("frozen92_3: SHA-256 of $p is $x, frozen $h")
    end
    for (p, h) in UNCHANGED923
        (x = sha(p)) == h || error("frozen92_3: SHA-256 of $p is $x, expected $h (unchanged reference)")
    end
    toml_check(read_text(FROZEN923[1][1]))
    return true
end

# ================================================================ wiring (spec §2.1-§2.2): 12 fixed nodes, U_48, duplicate-free unit wires
const STD_B = LabCore.newborn(false)
const NNODE = 12
STD_B.names == vcat(["r$i" for i in 1:8], ["c1", "c2", "m1", "m2"]) || error("newborn(false) nodes differ from spec §2.1")
const KIND = copy(STD_B.kind)
const PERM17 = collect(1:length(LabCore.FEATURES))
const WireList = Vector{Tuple{Int,Int}}
const RNODES = 1:8
const U48 = WireList([(a, c) for a in 1:NNODE for c in 9:NNODE])
(length(U48) == NU && issorted(U48) && all(e -> KIND[e[2]] in ('C', 'M'), U48)) || error("U_48 malformed")

# The canonical form: every edge within the 12 nodes and in U_48 (dst not in R), sorted ascending; a duplicate edge is rejected.
function canon_wires(ws)::WireList
    v = Tuple{Int,Int}[(Int(e[1]), Int(e[2])) for e in ws]
    for (a, c) in v
        (1 <= a <= NNODE && 1 <= c <= NNODE) || error("WIRES-NODE: edge ($a, $c) outside the 12 fixed nodes")
        c in RNODES && error("WIRES-U48: edge ($a, $c) has dst in R (not in the universe U_48: R has no input edge)")
    end
    s = sort(v)
    for k in 2:length(s)
        s[k] == s[k-1] && error("WIRES-DUP: duplicate edge $(s[k]) (multi-edges are rejected)")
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
(length(STD22) == 22 && all(e -> e in U48, STD22)) || error("STD_22 has $(length(STD22)) edges / an edge outside U_48")
all(k -> STD_B.q0[k] == q0_rule(STD_B.edges[k][1], STD_B.edges[k][2]), eachindex(STD_B.edges)) || error("q0 rule != newborn(false)")
const EMPTY0 = Tuple{Int,Int}[]
function wire_comp(ws)
    k(x, y) = count(e -> KIND[e[1]] == x && KIND[e[2]] == y, ws)
    return (n = length(ws), CC = k('C', 'C'), CM = k('C', 'M'), RM = k('R', 'M'), RC = k('R', 'C'), MC = k('M', 'C'), MM = k('M', 'M'))
end
function wires_sha(ws)
    io = IOBuffer(); write(io, htol(Int64(length(ws))))
    for (a, c) in ws; write(io, htol(Int64(a)), htol(Int64(c))); end
    return bytes2hex(sha256(take!(io)))
end

# Partial Fisher-Yates without replacement on a list (spec §1 / §4.2): for i in 1:k, j = i + floor(u (n - i + 1)), swap; the first k.
function fy_sample(rng, pool::AbstractVector, k::Integer)
    p = collect(pool); n = length(p)
    0 <= k <= n || error("fy_sample: k = $k outside 0..$n")
    for i in 1:k
        j = i + floor(Int, rng() * (n - i + 1))
        p[i], p[j] = p[j], p[i]
    end
    return p[1:k]
end
gen0_wires(seed::Integer, slot::Integer) = canon_wires(fy_sample(mrng(TAG_GEN0, seed, slot), U48, INIT_EDGES))
# NO_INHERIT_* rewiring (spec §3.2.4): no parent, sibling or bank wire set is an argument; the independent key and n_edges only.
function sample_noinherit_wires(n_edges::Int, seed::Int, arm_name::String, gen::Int, slot::Int)
    (0 <= n_edges <= NU && gen >= 1) || error("NOINHERIT: n_edges $n_edges / gen $gen")
    return canon_wires(fy_sample(mrng(TAG_NOINH, seed, arm_name, gen, slot), U48, n_edges))
end
transfer_order(seed::Integer, arm::ArmCfg, g::Integer, nbank::Integer; npop::Integer = N_POP) =
    fy_sample(mrng(TAG_TRANSFER, seed, transfer_key(arm, g), g), 1:nbank, min(npop, nbank))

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
function comp_triples(w, comp)
    cs = Set(comp); trip = Set{NTuple{3,Int}}()
    for a in comp, m in 1:4
        b = w.nb4[m, a]; b in cs || continue
        for x in (a, b), m2 in 1:4
            c = w.nb4[m2, x]
            (c in cs && c != a && c != b) || continue
            v = sort([a, b, c]); push!(trip, (v[1], v[2], v[3]))
        end
    end
    return trip
end
# The reference (S92-2): every valid sorted triple of every component of size >= 2 K_CELLS + 1, sorted; the lex-min one.
function patch_candidates(w)
    out = NTuple{3,Int}[]
    for comp in components(w)
        length(comp) >= 2 * K_CELLS + 1 || continue
        for t in comp_triples(w, comp); patch_check(w, comp, collect(t)) === nothing && push!(out, t); end
    end
    return sort(out)
end
function select_patch_full(w)
    cs = patch_candidates(w)
    return isempty(cs) ? nothing : collect(cs[1])
end
# The fast path (equal to select_patch_full): every connected triple sorted first, the first valid one returned.
function find_patch(w)
    cands = Tuple{NTuple{3,Int},Int}[]
    comps = components(w)
    for (ci, comp) in enumerate(comps)
        length(comp) >= 2 * K_CELLS + 1 || continue
        for t in comp_triples(w, comp); push!(cands, (t, ci)); end
    end
    sort!(cands; by = first)
    for (t, ci) in cands
        patch_check(w, comps[ci], collect(t)) === nothing && return collect(t)
    end
    return nothing
end

# ================================================================ 2400-bit arithmetic (spec §3.1)
bf(x) = BigFloat(x; precision = BIGPREC923)
function prec_ok(xs::BigFloat...)
    precision(BigFloat) == BIGPREC923 || error("PREC: default BigFloat precision $(precision(BigFloat)) != $BIGPREC923")
    for x in xs; precision(x) == BIGPREC923 || error("PREC: a value with precision $(precision(x)) != $BIGPREC923"); end
    return true
end
function exsum(xs)
    s = bf(0)
    for x in xs; s += bf(x); end
    prec_ok(s); return s
end
# q_i: the number of P_EDGE units cell B can pay while staying >= THETA_EXIST (2400-bit floor, then the Float64 / BigFloat check).
function q_units(B::Float64)::Int
    setprecision(BigFloat, BIGPREC923) do
        d = bf(B) - bf(THETA_EXIST); prec_ok(d)
        q = d <= 0 ? 0 : Int(floor(BigInt, d / bf(P_EDGE)))
        if q > 0 && (B - Float64(q) * P_EDGE < THETA_EXIST || bf(B - Float64(q) * P_EDGE) < bf(THETA_EXIST))
            q -= 1
        end
        return q
    end
end
creq(n::Integer) = n < NU ? (Int(n), Int(n) + 1) : (NU,)
# the 2400-bit exactness of the honest port addition of m units (spec §3.1 (d))
port_exact(r::Float64, m::Integer) = setprecision(BigFloat, BIGPREC923) do
    d = bf(r + Float64(m) * P_EDGE) - bf(r); prec_ok(d)
    d == BigInt(m) * bf(P_EDGE)
end
function rem_sorted(w, S)
    inS = Set(S)
    body_rem = [i for i in eachindex(w.C) if w.C[i] != 0 && !(i in inS)]
    sort!(body_rem; lt = (i, j) -> w.B[i] != w.B[j] ? w.B[i] > w.B[j] : i < j)
    return body_rem
end

# ================================================================ negative-control injections (spec §5.1); NOINJ923 in production
Base.@kwdef struct Inj923
    skip_precheck::Bool = false        # NC-E1b_bal / NC-E1b_port: the C_req precheck bypassed, the draw and the settlement made
    draw_on_fail::Bool = false         # NC-E2a: the mutation drawn although the precheck failed
    redraw::Bool = false               # NC-E2a: a second draw (re-drawing) after the first
    bill_parent_only::Bool = false     # NC-E1a: n units charged although the child has n + 1 wires
    free_copy::Bool = false            # NC-E1c: charge, debit and port credit all 0.0
    child_swap_none::Bool = false      # NC-E2b: op NONE with one edge swapped
    child_add_other::Bool = false      # NC-E2c: op ADD with another valid edge than the frozen key's
    port_delta::Float64 = 0.0          # NC-E6a: the port credited +-1e-6 beyond the debit
    swap_cells_settle::Bool = false    # NC-E6b: cell_B[1], cell_B[2] swapped at the settlement
    swap_cells_germ::Bool = false      # NC-E6b: the child sites written with cell_B[2], cell_B[1]
    post_death_cut::Bool = false       # NC-E6c: a cut on the dying step
    no_carrier::Bool = false           # NC-E6d: germination with no carrier cell
    spontaneous::Bool = false          # NC-E6d: the child world spontaneous = true with A injected
    restore_std::Bool = false          # NC-E5c: a 0-wire spore given newborn(false)'s 22 edges
    noinherit_case::Symbol = :none     # NC-E3a :copy_parent / NC-E3b :parent_n
    reg_case::Symbol = :none           # NC-E4a..e :double / :unknown / :old_gen / :same_gen / :other_owner
    wires_case::Symbol = :none         # NC-E5a/b :germ_dup / :build_dup / :germ_rdst / :build_rdst
end
const NOINJ923 = Inj923()

# ================================================================ mutation (spec §3.1.2)
mutable struct CountRng
    r::LabCore.Mulberry
    n::Int
end
(c::CountRng)() = (c.n += 1; c.r())
function draw_core(parent::WireList, is_mut::Bool, cr::CountRng)
    n = length(parent)
    is_mut || return (:NONE, copy(parent))
    u = cr()
    if u < P_DEL
        n == 0 && return (:NONE, copy(parent))
        idx = 1 + floor(Int, cr() * n)
        ch = copy(parent); deleteat!(ch, idx)
        return (:DEL, ch)
    elseif u < P_MUT
        n == NU && return (:NONE, copy(parent))
        rem = [e for e in U48 if !(e in parent)]          # ascending complement
        idx = 1 + floor(Int, cr() * length(rem))
        return (:ADD, sort(vcat(parent, [rem[idx]])))
    end
    return (:NONE, copy(parent))
end
# The pure one-shot draw from the frozen key (seed, gen, slot, next_seq): (op, child_wires, rng_calls).
function draw_mutation_s92_3(parent_wires::WireList, is_mut::Bool, seed::Integer, gen::Integer, slot::Integer, next_seq::Integer)
    cr = CountRng(mrng(TAG_MUT, seed, gen, slot, next_seq), 0)
    op, ch = draw_core(parent_wires, is_mut, cr)
    return (op = op, child_wires = ch, rng_calls = cr.n)
end

# ================================================================ spore record and settlement (spec §3.1)
const SporeId = NTuple{3,Int}                      # (emitted_gen, parent_slot, emit_seq), ascending lexicographic
struct SporeRecord
    spore_id::SporeId
    owner_seed::Int
    owner_arm::String
    emitted_gen::Int
    parent_slot::Int
    emit_seq::Int
    emitted_step::Int
    op::Symbol
    decision_calls::Int
    rng_calls::Int
    parent_wires::WireList
    parent_n_edges::Int
    wires::WireList                                # the child wires (after the one mutation draw)
    child_n_edges::Int
    wires_sha256::String
    billed_edges::Int
    charged_cost::Float64
    sites::Vector{Int}
    cell_rel::Vector{Tuple{Int,Int}}
    cell_B::Vector{Float64}
end
wbytes(io, ws) = (write(io, htol(Int64(length(ws)))); for (a, c) in ws; write(io, htol(Int64(a)), htol(Int64(c))); end)
function rec_bytes(io::IO, r::SporeRecord)
    for v in (r.spore_id..., r.owner_seed); write(io, htol(Int64(v))); end
    write(io, htol(Int64(ncodeunits(r.owner_arm)))); write(io, codeunits(r.owner_arm))
    for v in (r.emitted_gen, r.parent_slot, r.emit_seq, r.emitted_step); write(io, htol(Int64(v))); end
    s = String(r.op); write(io, htol(Int64(ncodeunits(s)))); write(io, codeunits(s))
    for v in (r.decision_calls, r.rng_calls, r.parent_n_edges, r.child_n_edges, r.billed_edges); write(io, htol(Int64(v))); end
    wbytes(io, r.parent_wires); wbytes(io, r.wires); write(io, codeunits(r.wires_sha256)); write(io, htol(r.charged_cost))
    write(io, htol(Int64(length(r.sites)))); for i in r.sites; write(io, htol(Int64(i))); end
    for (dx, dy) in r.cell_rel; write(io, htol(Int64(dx)), htol(Int64(dy))); end
    write(io, htol(Int64(length(r.cell_B)))); for b in r.cell_B; write(io, htol(b)); end
end
rec_digest(r::SporeRecord) = (io = IOBuffer(); rec_bytes(io, r); bytes2hex(sha256(take!(io))))
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && all(i -> a[i] === b[i], eachindex(a))

struct EmitCtx
    seed::Int
    arm::String
    is_mut::Bool
    gen::Int
    slot::Int
    emit_seq::Int          # the last committed emit_seq of the individual (the candidate is emit_seq + 1)
    step::Int
end

# The independent 9-item gate (spec §3.1.3). Recomputes the parent's wires, C_req, the lex-min patch, the remaining cells, q_i and
# the expected draw from the frozen key; any violation throws "SETTLE-<item>: ...". Returns :ok.
function verify_spore_settlement_s92_3!(w_pre, w_cand, parent_b::LabCore.Circuit, ctx::EmitCtx, S::Vector{Int}, body_rem::Vector{Int},
                                        cell_B::Vector{Float64}, cell_rel, charged_cost::Float64, billed::Int, op::Symbol,
                                        child::WireList, dc::Int, rc::Int)
    setprecision(BigFloat, BIGPREC923) do
        prec_ok()
        parent_wires = canonical_wires(parent_b)
        n = length(parent_wires); C = creq(n)
        exp = draw_mutation_s92_3(parent_wires, ctx.is_mut, ctx.seed, ctx.gen, ctx.slot, ctx.emit_seq + 1)
        # (1) the precheck on the pre-state, independent: the lex-min patch, the remaining cells, q_i; the port for every m in C_req;
        # one decision and the frozen key's number of RNG calls
        S_ref = select_patch_full(w_pre)
        S_ref === nothing && error("SETTLE-1a: the pre-state has no valid patch")
        rem_ref = rem_sorted(w_pre, S_ref)
        qs = sum((q_units(w_pre.B[i]) for i in rem_ref); init = 0)
        qs >= maximum(C) || error("SETTLE-1a: the remaining cells pay $qs units < max(C_req) = $(maximum(C)) (C_req $C, n = $n)")
        for m in C
            port_exact(w_pre.port.reservoir, m) ||
                error("SETTLE-1b: the port reservoir $(w_pre.port.reservoir) + $m P_EDGE is not exact (C_req $C; port boundary)")
        end
        (dc == 1 && rc == exp.rng_calls) ||
            error("SETTLE-1c: $dc decision(s) / $rc RNG call(s), the frozen key gives 1 / $(exp.rng_calls)")
        # (2) the frozen key's draw reproduced, both wire sets canonical in U_48, the symmetric difference of the op
        (is_canonical(parent_wires) && is_canonical(child)) || error("SETTLE-2: a wire set is not canonical in U_48")
        (op === exp.op && child == exp.child_wires) ||
            error("SETTLE-2: (op $op, $(length(child)) child wires) differs from the frozen key's ($(exp.op), $(length(exp.child_wires)) wires)")
        add = setdiff(child, parent_wires); del = setdiff(parent_wires, child)
        ok2 = op === :NONE ? (isempty(add) && isempty(del)) : op === :ADD ? (length(add) == 1 && isempty(del)) :
              op === :DEL ? (isempty(add) && length(del) == 1) : false
        ok2 || error("SETTLE-2: the symmetric difference ($(length(add)) added, $(length(del)) deleted) does not match op $op")
        # (3) the sites and the carrier values, site by site, 0 bit
        S == S_ref || error("SETTLE-3: the sites $(S) differ from the independent lex-min patch $(S_ref)")
        rc3 = rel_coords(S)
        (length(cell_B) == K_CELLS && length(cell_rel) == K_CELLS) || error("SETTLE-3: $(length(cell_B)) carrier values")
        for m in 1:K_CELLS
            (cell_B[m] === w_pre.B[S[m]] && cell_rel[m] == rc3[m]) ||
                error("SETTLE-3: carrier $m ($(cell_B[m]) at $(cell_rel[m])) != the pre-state site $(S[m]) ($(w_pre.B[S[m]]) at $(rc3[m]))")
        end
        sort(body_rem) == sort(rem_ref) || error("SETTLE-0: the debited cells differ from the parent's remaining live cells")
        # (4) the charge against the independent expected cost max(n, n_child) P_EDGE
        expected = BigInt(max(n, length(child))) * bf(P_EDGE); prec_ok(expected)
        (bf(charged_cost) == expected && billed == max(n, length(child))) ||
            error("SETTLE-4: charged $(charged_cost) ($billed units) != $(Float64(expected)) = max($n, $(length(child))) P_EDGE")
        # (5) every remaining cell alive and >= THETA_EXIST
        for i in rem_ref
            (w_cand.C[i] != 0 && w_cand.B[i] >= THETA_EXIST && bf(w_cand.B[i]) >= bf(THETA_EXIST)) ||
                error("SETTLE-5: remaining cell $i at $(w_cand.B[i]) < THETA_EXIST")
        end
        # (6) the exact debit
        debit = bf(0)
        for i in rem_ref; debit += bf(w_pre.B[i]) - bf(w_cand.B[i]); end
        prec_ok(debit)
        debit == expected || error("SETTLE-6: exact debit $(Float64(debit)) != expected $(Float64(expected))")
        # (7) the exact port credit
        inc = bf(w_cand.port.reservoir) - bf(w_pre.port.reservoir); prec_ok(inc)
        inc == expected || error("SETTLE-7: port increase $(Float64(inc)) != expected $(Float64(expected)) (exact difference $(Float64(inc - expected)))")
        # (8) the outflow counter, bit for bit with the plain Float64 addition
        w_cand.port.outflow === (w_pre.port.outflow + Float64(expected)) ||
            error("SETTLE-8: outflow $(w_cand.port.outflow) !== $(w_pre.port.outflow) + $(Float64(expected))")
        # (0) nothing else changed: A, C outside the patch, B of the empty sites, the inflow counter
        inS = Set(S)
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
        # (9) the total, 2400-bit exact, and the connected remainder >= K_REM_MIN
        lhs = exsum(w_cand.A) + exsum(w_cand.B) + bf(w_cand.port.reservoir) + exsum(cell_B)
        rhs = exsum(w_pre.A) + exsum(w_pre.B) + bf(w_pre.port.reservoir)
        prec_ok(lhs, rhs)
        lhs == rhs || error("SETTLE-9: total not conserved (exact difference $(Float64(lhs - rhs)))")
        comp = only([c for c in components(w_pre) if S[1] in c])
        all(i -> i in comp, S) || error("SETTLE-9: the patch spans components")
        rem = setdiff(comp, S)
        (length(rem) >= K_REM_MIN && all(i -> w_cand.C[i] != 0, rem) && connected_set(w_cand, rem) &&
         LabCore.nconstituents(w_cand) >= K_REM_MIN) || error("SETTLE-9: the remainder ($(length(rem)) cells) is not a connected body >= $K_REM_MIN")
        return :ok
    end
end

# The precheck (spec §3.1.1 (a)-(d)) on the pre-state, nothing written. The patch first: no connected patch S (find_patch, with the
# component size >= 7 check) is :no_patch; only after S is found, the balance: fast = true skips at once when a Float64 surplus bound
# of the live cells (+1 unit margin, an upper bound of the remainder's) is below max(C_req), else q_i is summed until max(C_req) is
# reached; short is :insufficient. fast = true: < 7 live cells is :no_patch at once, find_patch (= select_patch_full). The status
# and the result are equal to the full precheck's (GS-1 (e) checks the digests against fast = false, GS-1 (g) the isolated 7 cells).
function presettle(w, n::Integer; fast::Bool = true)
    C = creq(n); mx = maximum(C)
    nl = 0; ub = 0.0
    if fast
        for i in eachindex(w.C)
            w.C[i] == 0 && continue
            nl += 1; d = w.B[i] - THETA_EXIST; d > 0.0 && (ub += d)
        end
        nl < 2 * K_CELLS + 1 && return (status = :no_patch, S = nothing, body_rem = Int[], creq = C)
    end
    S = fast ? find_patch(w) : select_patch_full(w)
    S === nothing && return (status = :no_patch, S = nothing, body_rem = Int[], creq = C)
    (fast && ub * 128.0 + 1.0 < mx) && return (status = :insufficient, S = S, body_rem = rem_sorted(w, S), creq = C)
    body_rem = rem_sorted(w, S)
    qs = 0
    for i in body_rem
        qs += q_units(w.B[i])
        fast && qs >= mx && break
    end
    qs >= mx || return (status = :insufficient, S = S, body_rem = body_rem, creq = C)
    all(m -> port_exact(w.port.reservoir, m), C) || return (status = :port_boundary_deferred, S = S, body_rem = body_rem, creq = C)
    return (status = :eligible, S = S, body_rem = body_rem, creq = C)
end

const NCUT923 = Threads.Atomic{Int}(0)
world_snap(w) = (copy(w.B), copy(w.A), copy(w.C), w.port.reservoir, w.port.outflow, w.port.inflow)
world_same(w, s) = bits_eq(w.B, s[1]) && bits_eq(w.A, s[2]) && w.C == s[3] && w.port.reservoir === s[4] && w.port.outflow === s[5] &&
                   w.port.inflow === s[6]
# The atomic settlement attempt at the end of a living step (spec §3.1). Returns (status, life, rec, decision_calls, rng_calls);
# a failed precheck (:no_patch / :insufficient / :port_boundary_deferred) makes no draw and leaves the life as it is; every change
# is made on w_cand and committed only after the gate (a gate violation throws; the caller's emit_seq is not advanced).
function try_emit_s92_3!(life::OneLife2, ctx::EmitCtx; inj::Inj923 = NOINJ923, fast::Bool = true)
    Threads.atomic_add!(NCUT923, 1)
    (life.dead || AM._empty_body(life)) &&
        error("DEATH-GATE: cut requested on a $(life.dead ? "dead life" : "life with an empty body") at step $(ctx.step) (forbidden on the dying step and after death)")
    w_pre = life.w
    snap = world_snap(w_pre)
    parent_wires = canonical_wires(life.b)
    n = length(parent_wires)
    pc = presettle(w_pre, n; fast = fast && !inj.skip_precheck)
    next_seq = ctx.emit_seq + 1
    S = pc.S; body_rem = pc.body_rem
    if pc.status !== :eligible
        dc = 0; rc = 0
        if inj.draw_on_fail                                                     # NC-E2a only
            d = draw_mutation_s92_3(parent_wires, ctx.is_mut, ctx.seed, ctx.gen, ctx.slot, next_seq); dc += 1; rc += d.rng_calls
        end
        if !(inj.skip_precheck && S !== nothing)
            (dc == 0 && rc == 0) ||
                error("SETTLE-1c: the precheck failed ($(pc.status)) but $dc decision(s) / $rc RNG call(s) were made (no draw before the precheck passes)")
            world_same(w_pre, snap) || error("SETTLE-0: the parent's world changed during a failed precheck")
            return (status = pc.status, life = life, rec = nothing, decision_calls = 0, rng_calls = 0)
        end
    end
    # the one draw
    cr = CountRng(mrng(TAG_MUT, ctx.seed, ctx.gen, ctx.slot, next_seq), 0)
    op, child = draw_core(parent_wires, ctx.is_mut, cr); dc = 1
    if inj.redraw                                                               # NC-E2a only
        op, child = draw_core(parent_wires, ctx.is_mut, cr); dc = 2
    end
    rc = cr.n
    if inj.child_swap_none && op === :NONE && n >= 1                            # NC-E2b only
        child = sort(vcat(parent_wires[2:end], [first(e for e in U48 if !(e in parent_wires))]))
    end
    if inj.child_add_other && op === :ADD                                       # NC-E2c only
        added = only(setdiff(child, parent_wires))
        child = sort(vcat(parent_wires, [first(e for e in U48 if !(e in parent_wires) && e != added)]))
    end
    nc = length(child)
    billed = inj.free_copy ? 0 : inj.bill_parent_only ? n : max(n, nc)
    charged_cost = Float64(billed) * P_EDGE
    w_cand = deepcopy(w_pre)
    for i in S; w_cand.C[i] = 0x00; w_cand.B[i] = 0.0; end
    left = billed
    for i in body_rem
        left == 0 && break
        u = min(q_units(w_pre.B[i]), left); left -= u
        w_cand.B[i] -= Float64(u) * P_EDGE
    end
    LabCore.port_give!(w_cand.port, charged_cost)
    inj.port_delta != 0.0 && (w_cand.port.reservoir += inj.port_delta)       # NC-E6a only
    cell_B = [w_pre.B[i] for i in S]                                           # values copied, no arithmetic
    inj.swap_cells_settle && ((cell_B[1], cell_B[2]) = (cell_B[2], cell_B[1])) # NC-E6b only
    cell_rel = rel_coords(S)
    verify_spore_settlement_s92_3!(w_pre, w_cand, life.b, ctx, S, body_rem, cell_B, cell_rel, charged_cost, billed, op, child, dc, rc)
    left == 0 || error("SETTLE-0: $left units left undebited")
    world_same(w_pre, snap) || error("SETTLE-0: the parent's world changed during the attempt")
    rec = SporeRecord((ctx.gen, ctx.slot, next_seq), ctx.seed, ctx.arm, ctx.gen, ctx.slot, next_seq, ctx.step, op, dc, rc,
                      copy(parent_wires), n, child, nc, wires_sha(child), billed, charged_cost, copy(S), cell_rel, cell_B)
    return (status = :emitted, life = OneLife2(life.circuit, life.b, life.perm, life.noise, w_cand, life.pool, life.t, false, nothing),
            rec = rec, decision_calls = dc, rng_calls = rc)
end

# ================================================================ registry and germination (spec §3.2)
struct SporeRegistry
    owner_seed::Int
    owner_arm::String
    records::Dict{SporeId,SporeRecord}
    consumed::Set{SporeId}
    founder_slots_used::Set{Int}
    lk::ReentrantLock
end
SporeRegistry(seed::Integer, arm::AbstractString) =
    SporeRegistry(Int(seed), String(arm), Dict{SporeId,SporeRecord}(), Set{SporeId}(), Set{Int}(), ReentrantLock())
function register_spore!(reg::SporeRegistry, rec::SporeRecord)
    lock(reg.lk) do
        (rec.owner_seed == reg.owner_seed && rec.owner_arm == reg.owner_arm) ||
            error("REGISTRY-OWNER: spore of ($(rec.owner_seed), $(rec.owner_arm)) registered in ($(reg.owner_seed), $(reg.owner_arm))")
        rec.spore_id == (rec.emitted_gen, rec.parent_slot, rec.emit_seq) || error("REGISTRY-ID: spore_id $(rec.spore_id) malformed")
        canon_wires(rec.wires) == rec.wires || error("WIRES-ORDER: the spore wires are not in canonical order")
        haskey(reg.records, rec.spore_id) && error("REGISTRY-ID: spore $(rec.spore_id) registered twice")
        reg.records[rec.spore_id] = deepcopy(rec)   # an independent copy: a later change to the caller's arrays does not reach the registry
    end
end

# The shared germination helper (spec §3.2): carrier, the child world (reservoir 300.0, spontaneous = false, anchor (12, 12)), the
# site-by-site 0-bit check, the 2400-bit germination conservation and the circuit built from germ_wires only.
function _build_and_verify_germinated_life(cell_rel, cell_B, germ_wires, noise::Integer; inj::Inj923 = NOINJ923)
    cB = inj.no_carrier ? Float64[] : copy(cell_B)                              # NC-E6d only
    cr = inj.no_carrier ? Tuple{Int,Int}[] : copy(cell_rel)
    (length(cB) == K_CELLS && length(cr) == K_CELLS) ||
        error("GERM-CARRIER: $(length(cB)) carrier cells / $(length(cr)) coordinates, need $K_CELLS")
    all(b -> isfinite(b) && b >= THETA_EXIST, cB) || error("GERM-CARRIER: a carrier cell below THETA_EXIST")
    (cr[1] == (0, 0) && all(d -> -12 <= d[1] <= 11 && -12 <= d[2] <= 11, cr)) ||
        error("GERM-CARRIER: relative coordinates $(cr) not anchored in -12..11")
    wc = LabCore.make_world(; reservoir = CHILD_RESERVOIR, spontaneous = false)
    sites = [site(12 + dx, 12 + dy) for (dx, dy) in cr]
    length(unique(sites)) == K_CELLS || error("GERM-CARRIER: carrier cells overlap")
    connected_set(wc, sites) || error("GERM-CARRIER: the carrier cells are not 4-connected")
    for (m, i) in enumerate(sites)
        src = (inj.swap_cells_germ && m <= 2) ? 3 - m : m                       # NC-E6b only
        wc.B[i] = cB[src]; wc.C[i] = 0x01
    end
    if inj.spontaneous                                                          # NC-E6d only
        wc.spontaneous = true; wc.A[site(0, 0)] += 0.5
    end
    for (m, i) in enumerate(sites)
        (wc.B[i] === cB[m] && wc.C[i] === 0x01) ||
            error("GERM-SITE: child site $i holds $(wc.B[i]) (C $(wc.C[i])), the carrier value $m is $(cB[m])")
    end
    setprecision(BigFloat, BIGPREC923) do
        (exsum(wc.B) == exsum(cB) && bf(wc.port.reservoir) == bf(CHILD_RESERVOIR) && exsum(wc.A) == 0 &&
         wc.spontaneous === false && LabCore.nconstituents(wc) == K_CELLS) ||
            error("GERM-CONSERVE: the child world is not exactly the carrier + reservoir $(CHILD_RESERVOIR) with spontaneous = false " *
                  "(A sum $(Float64(exsum(wc.A))), spontaneous $(wc.spontaneous), cells $(LabCore.nconstituents(wc)))")
    end
    ws = canon_wires(germ_wires)
    b = (inj.restore_std && isempty(ws)) ? LabCore.newborn(false) : build_circuit_from_wires(ws)   # NC-E5c only: newborn
    (length(b.edges) == length(ws) && canonical_wires(b) == ws) ||
        error("GERM-WIRES: the child circuit has $(length(b.edges)) edges for $(length(ws)) germination wires")
    return OneLife2(LabCore.init(b), b, copy(PERM17), Int(noise), wc, [0.0, 0.0], 0, false, nothing)
end

# FOUNDER_PATCH (spec §2.2): the canonical serialization and its SHA-256
founder_ser(cell_rel, cell_B) = join(["$(dx),$(dy),$(bytes2hex(reinterpret(UInt8, [htol(b)])))" for ((dx, dy), b) in zip(cell_rel, cell_B)], ";")
founder_sha_of(cell_rel, cell_B) = bytes2hex(sha256(founder_ser(cell_rel, cell_B)))

# Gen 0 germination (spec §3.2): slot 1..N_POP once per registry, the founder patch's canonical hash, canonical 22 wires.
function germinate_founder_s92_3!(reg::SporeRegistry, slot::Integer, fp, gen0_ws; allow_empty::Bool = false, inj::Inj923 = NOINJ923)
    lock(reg.lk) do
        1 <= slot <= N_POP || error("FOUNDER-SLOT: slot $slot outside 1..$N_POP")
        slot in reg.founder_slots_used && error("FOUNDER-SLOT: slot $slot already germinated (Gen 0 germinates once per slot)")
        (founder_sha_of(fp.cell_rel, fp.cell_B) == fp.sha && fp.sha == founder_patch().sha) ||
            error("FOUNDER-SHA: the founder patch's canonical SHA-256 differs")
        ws = gen0_ws
        is_canonical(ws) || error("FOUNDER-WIRES: the Gen 0 wires are not canonical in U_48")
        (length(ws) == INIT_EDGES || (allow_empty && isempty(ws))) || error("FOUNDER-WIRES: $(length(ws)) Gen 0 wires, need $INIT_EDGES")
        life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, ws, noise_state(reg.owner_seed, 0, slot); inj = inj)
        push!(reg.founder_slots_used, Int(slot))
        return life
    end
end

# The germination wires of the caller (spec §3.2.4): the spore's wires (inherit) or the independent rewiring (no inheritance).
function germ_wires_for(arm::ArmCfg, rec::SporeRecord, seed::Integer, gen::Integer, slot::Integer; inj::Inj923 = NOINJ923)
    arm.inherit && return copy(rec.wires)
    inj.noinherit_case === :copy_parent && return copy(rec.parent_wires)                                        # NC-E3a only
    inj.noinherit_case === :parent_n && return sample_noinherit_wires(rec.parent_n_edges, Int(seed), arm.name, Int(gen), Int(slot))  # NC-E3b only
    return sample_noinherit_wires(rec.child_n_edges, Int(seed), arm.name, Int(gen), Int(slot))
end
# G1..G7 germination (spec §3.2): every check before the consumption mark; a failure leaves the spore unconsumed.
function germinate_structural_spore_s92_3!(reg::SporeRegistry, spore::SporeRecord, target_gen::Integer, target_slot::Integer,
                                           germ_wires; inj::Inj923 = NOINJ923)
    lock(reg.lk) do
        (spore.owner_seed == reg.owner_seed && spore.owner_arm == reg.owner_arm) ||
            error("REGISTRY-OWNER: spore $(spore.spore_id) of ($(spore.owner_seed), $(spore.owner_arm)) germinated in ($(reg.owner_seed), $(reg.owner_arm))")
        id = spore.spore_id
        haskey(reg.records, id) || error("REGISTRY-UNKNOWN: spore $id is not registered")
        sp = reg.records[id]
        rec_digest(sp) == rec_digest(spore) || error("REGISTRY-MISMATCH: spore $id differs from the registered copy")
        id in reg.consumed && error("REGISTRY-CONSUMED: spore $id has already germinated (a second germination is rejected)")
        (target_gen >= 1 && sp.emitted_gen == target_gen - 1) ||
            error("REGISTRY-GEN: spore $id emitted in generation $(sp.emitted_gen), germination in generation $target_gen (needs emitted_gen == target_gen - 1)")
        1 <= target_slot <= N_POP || error("REGISTRY-SLOT: target slot $target_slot outside 1..$N_POP")
        ws = inj.wires_case === :germ_dup ? [(9, 9), (9, 9)] : inj.wires_case === :germ_rdst ? [(9, 1)] : germ_wires   # NC-E5a/b only
        canon_wires(ws) == ws || error("WIRES-ORDER: the germination wires are not in canonical order")
        length(ws) == sp.child_n_edges || error("GERM-NEDGES: $(length(ws)) germination wires, the spore's child_n_edges is $(sp.child_n_edges)")
        arm = ARM_BY_NAME[reg.owner_arm]
        if arm.inherit
            (ws == sp.wires && wires_sha(ws) == sp.wires_sha256) || error("GERM-INHERIT: the germination wires differ from the spore's wires")
        else
            ws == sample_noinherit_wires(sp.child_n_edges, reg.owner_seed, reg.owner_arm, Int(target_gen), Int(target_slot)) ||
                error("GERM-NOINHERIT: the germination wires differ from the independent rewiring of ($(reg.owner_seed), $(reg.owner_arm), $target_gen, $target_slot)")
        end
        life = _build_and_verify_germinated_life(sp.cell_rel, sp.cell_B, ws, noise_state(reg.owner_seed, target_gen, target_slot); inj = inj)
        push!(reg.consumed, id)
        return life
    end
end

# ================================================================ the engine: _live_s92_3 (source copy of one_life.jl _live)
function rep1(f, anchor, new)
    n = length(findall(anchor, f)); n == 1 || error("anchor occurs $n times: $anchor")
    return replace(f, anchor => new)
end
function _s92_3_live_source()
    src = read(joinpath(LAB923, "core", "one_life.jl"), String)
    i = findfirst("function _live(s::OneLife{L}, g,", src); i === nothing && error("anchor: _live")
    j = findnext("\nend\n", src, i[1]); f = src[i[1]:j[end]]
    f = rep1(f, "function _live(s::OneLife{L}, g,", "function _live_s92_3(hx, s::OneLife{L}, g,")
    f = rep1(f, "out = step!(circuit, b, [y[1], y[2], 0.0]; noise = noise,",
                "out = LabCore.step_s91b!(circuit, b, [y[1], y[2], 0.0]; draw = hx.draw, noise = noise,")
    t = "                take = min(pool[k], d[k] * U); pool[k] -= take\n"
    f = rep1(f, t, t * "                hx.harvest += take\n")
    k = "    port_give!(w.port, paid)\n    if !isempty(acting)\n"
    f = rep1(f, k, "    port_give!(w.port, paid)\n    hx.kc += paid\n    if !isempty(acting)\n")
    f = rep1(f, "    step!(w, ())\n", "    step!(w, (), LabCore.Ctl(may_divide = _ -> hx.allow_div))\n")
    return f
end
const S923_LIVE_SRC = try; _s92_3_live_source(); catch e; bootstrap_fail923(e, "core/one_life.jl"); end
module S923Live
import Main.LabCore
import Main.LabCore: Mulberry, step!, port_give!, port_take!, state_int32
import Main.AdapterAUEATabLMem: OneLife
end
Core.eval(S923Live, Meta.parse(S923_LIVE_SRC))

mutable struct H923
    draw::Any
    allow_div::Bool
    harvest::Float64
    kc::Float64
end
const NLIVE923 = Threads.Atomic{Int}(0)
const NDETECT923 = Threads.Atomic{Int}(0)
live923(hx, life, g) = (Threads.atomic_add!(NLIVE923, 1);
                        Base.invokelatest(S923Live._live_s92_3, hx, life, g, 0.02, 0.004, 0.002, :bin3, true, true, false))
detect923(life) = (Threads.atomic_add!(NDETECT923, 1); AM._detect(life))

const AD8 = AM.AUEATabLMemAdapter(:C0_B8)
life_digest923(l, pred::AM.TabL) = bytes2hex(sha256(vcat(AM.onelife_encode(l), AM.pred_bytes(pred))))

# One individual for `steps` steps (S48 §3.2 order): (1) dead: returned as it is (no _detect, no _live, no cut); (2) alive flag
# with an empty body: the detection only; (3) the living step (_live_s92_3 + the TabL update on drawn steps); a step that leaves the
# body empty is the dying step: no cut, the detection follows at once; (4) otherwise the settlement attempt at the step end (every
# living step; the run stops once max_emits spores were emitted). emit_seq advances only on a committed settlement.
function run_individual(life::OneLife2, seed::Integer, g::Integer, slot::Integer, arm::ArmCfg, reg; steps::Integer = T_GEN,
                        ru::Vector{UInt64} = tabl_stream(seed, g, slot, steps), drive = s -> gen_drive(seed, g, s),
                        max_emits::Integer = typemax(Int), inj::Inj923 = NOINJ923, fast::Bool = true, capture_pre::Bool = false)
    length(ru) >= steps || error("run_individual: rand_u64 stream shorter than $steps")
    pred = AM.TabL()
    emits = SporeRecord[]; preB_ok = true; prelife = nothing
    emit_seq = 0; nexec = 0; ndet = 0; ncut = 0; death = -1; deferred = 0; harvest = 0.0; kc = 0.0
    for s in 0:steps-1
        life.dead && break
        if AM._empty_body(life)
            life = detect923(life); ndet += 1; death = s; break
        end
        gd = drive(s)
        AM._drive_ok(gd) || error("run_individual: drive $gd outside {0..5}^2 at step $s")
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        hx = H923(AM._make_draw(box, AD8, ast, ru[s+1]), true, 0.0, 0.0)
        nl = live923(hx, life, gd); nexec += 1
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        harvest = harvest + hx.harvest; kc = kc + hx.kc
        life = nl
        if AM._empty_body(life)
            inj.post_death_cut && try_emit_s92_3!(life, EmitCtx(seed, arm.name, arm.is_mut, g, slot, emit_seq, s))   # NC-E6c only
            life = detect923(life); ndet += 1; death = s; break
        end
        ncut += 1
        res = try_emit_s92_3!(life, EmitCtx(seed, arm.name, arm.is_mut, g, slot, emit_seq, s); inj = inj, fast = fast)
        if res.status === :emitted
            preB_ok &= bits_eq(res.rec.cell_B, [life.w.B[i] for i in res.rec.sites])   # independent read of the pre-settlement state
            capture_pre && prelife === nothing && (prelife = life)
            reg === nothing || register_spore!(reg, res.rec)
            push!(emits, res.rec); life = res.life; emit_seq = res.rec.emit_seq
            length(emits) >= max_emits && break                                 # the founder run only (max_emits = 1)
        elseif res.status === :port_boundary_deferred
            deferred += 1
        end
    end
    finite = all(isfinite, life.w.A) && all(isfinite, life.w.B) && isfinite(life.w.port.reservoir) && isfinite(life.w.port.outflow) &&
             all(isfinite, life.pool) && isfinite(harvest) && isfinite(kc) && all(r -> isfinite(r.charged_cost) && all(isfinite, r.cell_B), emits)
    return (life = life, pred = pred, emits = emits, nexec = nexec, ndet = ndet, ncut = ncut, dead = life.dead, death = death,
            deferred = deferred, harvest = harvest, kc = kc, paid = count(r -> r.billed_edges >= 1, emits),
            zero_cost = count(r -> r.billed_edges == 0, emits), preB_ok = preB_ok, n_pre = length(emits), prelife = prelife,
            final_digest = life_digest923(life, pred), finite = finite)
end

# ================================================================ FOUNDER_PATCH (spec §2.2), computed once (lazily, no file read)
const FOUNDER_CACHE = Ref{Any}(nothing)
const FOUNDER_LOCK = ReentrantLock()
function compute_founder()
    st = AM.make_s91b_initial_state(FOUNDER_SEED, AD8)
    l = st.life
    l.w.spontaneous === false || error("FOUNDER: the initial world of $FOUNDER_SEED has spontaneous = $(l.w.spontaneous)")
    b = build_circuit_from_wires(STD22)
    life = OneLife2(LabCore.init(b), b, l.perm, l.noise, l.w, l.pool, l.t, l.dead, l.death)
    ru = AM.rand_u64_stream(Int(derive_u32(TAG_FOUNDER, FOUNDER_SEED)), T_GEN)
    x = run_individual(life, FOUNDER_SEED, 0, 0, FOUNDER_ARM, nothing; steps = T_GEN, ru = ru, drive = s -> AM.env_drive(:env_stat, s),
                       max_emits = 1, capture_pre = true)
    isempty(x.emits) && error("FOUNDER: no settlement within $T_GEN steps (startup error)")
    r = x.emits[1]
    (r.op === :NONE && r.billed_edges == 22 && length(r.cell_B) == K_CELLS) || error("FOUNDER: malformed founder settlement")
    return (cell_rel = copy(r.cell_rel), cell_B = copy(r.cell_B), sha = founder_sha_of(r.cell_rel, r.cell_B), sites = copy(r.sites),
            emitted_step = r.emitted_step, rec = r, pre_life = x.prelife)
end
founder_patch() = lock(FOUNDER_LOCK) do
    FOUNDER_CACHE[] === nothing && (FOUNDER_CACHE[] = compute_founder())
    return FOUNDER_CACHE[]
end
function gen0_digest_of(fsha::AbstractString, wl)
    io = IOBuffer(); write(io, codeunits(fsha))
    for ws in wl; wbytes(io, ws); end
    return bytes2hex(sha256(take!(io)))
end

# ================================================================ one lineage run (spec §4.2)
jaccard(a, b) = (isempty(a) && isempty(b)) ? 1.0 : length(intersect(a, b)) / length(union(a, b))
function ind_bytes(io, x)
    write(io, codeunits(x.final_digest))
    for v in (x.nexec, x.ndet, x.ncut, Int(x.dead), x.death, x.deferred, length(x.emits), x.paid, x.zero_cost); write(io, htol(Int64(v))); end
    write(io, htol(x.harvest), htol(x.kc))
end
strip_ind(x) = (nexec = x.nexec, ndet = x.ndet, ncut = x.ncut, dead = x.dead, death = x.death, deferred = x.deferred, harvest = x.harvest,
                kc = x.kc, n_emits = length(x.emits), paid = x.paid, zero_cost = x.zero_cost, preB_ok = x.preB_ok, n_pre = x.n_pre,
                final_digest = x.final_digest, finite = x.finite)
function run_lineage(seed::Integer, arm::ArmCfg; G::Integer = G_GENS, steps::Integer = T_GEN, npop::Integer = N_POP,
                     inj::Inj923 = NOINJ923, gen0::Symbol = :random, fast::Bool = true)
    seed = check_seed(seed)
    gen0 in (:random, :empty) || error("run_lineage: gen0 $gen0")
    fp = founder_patch()
    reg = SporeRegistry(seed, arm.name)
    g0w = [gen0 === :empty ? WireList() : gen0_wires(seed, slot) for slot in 1:npop]
    g0d = gen0_digest_of(fp.sha, g0w)
    ext = 0.0; ngerm = 0
    lives = OneLife2[]
    for slot in 1:npop
        push!(lives, germinate_founder_s92_3!(reg, slot, fp, g0w[slot]; allow_empty = gen0 === :empty, inj = inj))
        ext += CHILD_RESERVOIR; ngerm += 1
    end
    wires = copy.(g0w); src = Any[nothing for _ in 1:npop]
    gens = Any[]; extinct_at = -1
    dio = IOBuffer(); rio = IOBuffer()
    write(dio, codeunits(arm.name)); write(dio, htol(Int64(seed)), htol(Int64(G)), htol(Int64(steps)), htol(Int64(npop))); write(dio, codeunits(g0d))
    for g in 0:G-1
        inds = [run_individual(lives[k], seed, g, k, arm, reg; steps = steps, inj = inj, fast = fast) for k in eachindex(lives)]
        bank = sort(SporeRecord[r for x in inds for r in x.emits]; by = r -> r.spore_id)
        sel = Int[]; nl = OneLife2[]; nw = WireList[]; ns = Any[]
        if isempty(bank)
            extinct_at < 0 && (extinct_at = g)
        elseif g < G - 1
            sel = transfer_order(seed, arm, g, length(bank); npop = npop)
            for (j, bi) in enumerate(sel)
                rec = bank[bi]
                gw = germ_wires_for(arm, rec, seed, g + 1, j; inj = inj)
                push!(nl, germinate_structural_spore_s92_3!(reg, rec, g + 1, j, gw; inj = inj))
                ext += CHILD_RESERVOIR; ngerm += 1
                push!(nw, gw); push!(ns, (id = rec.spore_id, parent_wires = rec.parent_wires, spore_wires = rec.wires))
            end
        end
        write(dio, htol(Int64(g)), htol(Int64(length(lives))), htol(Int64(length(bank))), htol(Int64(length(sel))))
        for x in inds; ind_bytes(dio, x); end
        for i in sel; write(dio, htol(Int64(i))); end
        for ws in nw; wbytes(dio, ws); end
        for r in bank; rec_bytes(rio, r); end
        push!(gens, (g = g, N = length(lives), wires = wires, src = src, inds = [strip_ind(x) for x in inds], bank = bank, sel = sel))
        lives = nl; wires = nw; src = ns
    end
    write(dio, htol(ext), htol(Int64(ngerm)))
    sp = [sum((x.paid for x in gs.inds); init = 0) for gs in gens]
    Ng = [gs.N for gs in gens]
    terms = [log((1 + sp[k]) / (1 + Ng[k])) for k in eachindex(sp)]
    act = [terms[k] for k in eachindex(sp) if Ng[k] > 0]
    finite = all(gs -> all(x -> x.finite, gs.inds), gens) && isfinite(ext) && all(isfinite, terms)
    return (seed = seed, arm = arm.name, block = block_of(seed), G = Int(G), npop = Int(npop), gens = gens, spores_g = sp, N_g = Ng,
            zc_g = [sum((x.zero_cost for x in gs.inds); init = 0) for gs in gens], bank_g = [length(gs.bank) for gs in gens],
            alive_g = [sum((x.nexec for x in gs.inds); init = 0) for gs in gens], dead_g = [count(x -> x.dead, gs.inds) for gs in gens],
            trunc_g = [count(x -> !x.dead, gs.inds) for gs in gens], deferred_g = [sum((x.deferred for x in gs.inds); init = 0) for gs in gens],
            cum_spores = sum(sp), zero_cost = sum(sum((x.zero_cost for x in gs.inds); init = 0) for gs in gens),
            extinct = extinct_at >= 0, extinct_at = extinct_at, ext_capital = ext, germinated_total = ngerm, gen0_digest = g0d,
            founder_sha = fp.sha, L_growth = sum(terms) / G, L_active = isempty(act) ? nothing : sum(act) / length(act),
            log1p_cum = log1p(sum(sp)), records_digest = bytes2hex(sha256(take!(rio))), digest = bytes2hex(sha256(take!(dio))),
            steps_total = sum(sum((x.nexec for x in gs.inds); init = 0) for gs in gens), finite = finite)
end
ledger_ok(r) = r.ext_capital === r.germinated_total * CHILD_RESERVOIR

# Dynamic worker pool (a Channel of job indices, nthreads tasks); results in job order; a job's error is rethrown unwrapped, the
# first failing index first (deterministic).
function tmap923(f, xs)
    out = tmap_try923(f, xs)
    for o in out; o[1] || throw(o[2]); end
    return [o[2] for o in out]
end
function tmap_try923(f, xs)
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
function synth_life(w, wires; noise_seed = 929301)
    b = build_circuit_from_wires(wires)
    return OneLife2(LabCore.init(b), b, copy(PERM17), LabCore.state_int32(LabCore.Mulberry(noise_seed)), w, [0.0, 0.0], 0, false, nothing)
end
const DISTINCT7 = [0.61, 0.62, 0.63, 0.6, 0.6, 0.6, 0.6]
line7(; reservoir = 300.0, vals = fill(0.6, 7)) = synth_world([(x, 8, vals[x-3]) for x in 4:10]; reservoir = reservoir)
mkctx(arm::ArmCfg; seed = 929301, gen = 0, slot = 1, emit_seq = 0, step = 0) = EmitCtx(seed, arm.name, arm.is_mut, gen, slot, emit_seq, step)
first_u(seed, gen, slot, next_seq) = mrng(TAG_MUT, seed, gen, slot, next_seq)()
# the first emit_seq (committed count) whose next draw's first u satisfies pred, for the frozen key (seed, gen, slot, emit_seq + 1)
function find_seq(pred; seed = 929301, gen = 0, slot = 1)
    for es in 0:100_000
        pred(first_u(seed, gen, slot, es + 1)) && return es
    end
    error("find_seq: no key")
end
seq_del(; kw...) = find_seq(u -> u < P_DEL; kw...)
seq_add(; kw...) = find_seq(u -> P_DEL <= u < P_MUT; kw...)
seq_none(; kw...) = find_seq(u -> u >= P_MUT; kw...)
# a spore emitted (honestly) by a synthetic 7-cell parent with the given wires, under (arm, gen, slot, emit_seq)
function synth_spore(arm::ArmCfg, wires; gen = 0, slot = 1, emit_seq = 0, vals = DISTINCT7, seed = 929301)
    x = try_emit_s92_3!(synth_life(line7(; vals = vals), wires), mkctx(arm; seed = seed, gen = gen, slot = slot, emit_seq = emit_seq))
    x.status === :emitted || error("NC-SCENARIO: synthetic spore not emitted ($(x.status))")
    return x.rec
end
with_id(r::SporeRecord, id::SporeId) = SporeRecord(id, r.owner_seed, r.owner_arm, id[1], id[2], id[3], r.emitted_step, r.op, r.decision_calls,
                                                   r.rng_calls, copy(r.parent_wires), r.parent_n_edges, copy(r.wires), r.child_n_edges,
                                                   r.wires_sha256, r.billed_edges, r.charged_cost, copy(r.sites), copy(r.cell_rel), copy(r.cell_B))
# f() must leave life's world unchanged when it throws (rollback); the error is rethrown
function guarded(f, life)
    snap = world_snap(life.w)
    try
        return f()
    catch
        world_same(life.w, snap) || error("NC-POST: the parent's world changed after the rejected settlement")
        rethrow()
    end
end
# f() must leave the given spore ids unconsumed (and founder slots unused) when it throws; the error is rethrown
function unconsumed(f, regs_ids...)
    try
        return f()
    catch
        for (reg, ids) in regs_ids
            for id in ids
                id isa Integer ? (id in reg.founder_slots_used && error("NC-POST: founder slot $id marked used after a failure")) :
                                 (id in reg.consumed && error("NC-POST: spore $id consumed after a failed germination"))
            end
        end
        rethrow()
    end
end

# ================================================================ negative-control scenarios (spec §5.1; NOINJ923 must pass)
# settlement, NOMUT (op NONE, 22 units): the synthetic 7-cell line (distinct patch values) and the real founder pre-state (929301)
function sc_settle_nomut(; inj::Inj923 = NOINJ923)
    fp = founder_patch()
    out = []
    for (tag, life, ctx) in (("line7", synth_life(line7(; vals = DISTINCT7), STD22), mkctx(ARM_INOM)),
                             ("founder pre-state 929301", fp.pre_life, EmitCtx(FOUNDER_SEED, FOUNDER_ARM.name, false, 0, 0, 0, fp.emitted_step)))
        x = guarded(() -> try_emit_s92_3!(life, ctx; inj = inj), life)
        chk(x.status === :emitted && x.rec.op === :NONE && x.rec.billed_edges == 22 && x.decision_calls == 1 && x.rng_calls == 0,
            "NC-SCENARIO: $tag NOMUT settlement $(x.status)")
        chk(length(unique(x.rec.cell_B)) >= 2, "NC-SCENARIO: $tag carrier values all equal (the swap would be vacuous)")
        push!(out, (tag, x.rec.billed_edges))
    end
    return out
end
# settlement, MUT, the frozen key gives ADD (23 units)
function sc_settle_add(; inj::Inj923 = NOINJ923)
    es = seq_add()
    life = synth_life(line7(; vals = DISTINCT7), STD22)
    x = guarded(() -> try_emit_s92_3!(life, mkctx(ARM_IM; emit_seq = es); inj = inj), life)
    chk(x.status === :emitted && x.rec.op === :ADD && x.rec.billed_edges == 23 && x.rec.child_n_edges == 23 && x.rng_calls == 2 &&
        x.decision_calls == 1, "NC-SCENARIO: ADD settlement $(x.status) $(x.status === :emitted ? x.rec.op : :none)")
    return (emit_seq = es, op = x.rec.op, billed = x.rec.billed_edges)
end
# balance exactly n = 22 units (the cell x = 7 at 0.375 pays 22, x = 8..10 at THETA_EXIST pay 0): C_req = (22, 23) fails for every arm
bal22_world() = synth_world([(4, 8, 0.6), (5, 8, 0.6), (6, 8, 0.6), (7, 8, 0.375), (8, 8, 0.2), (9, 8, 0.2), (10, 8, 0.2)])
function sc_bal_short(; inj::Inj923 = NOINJ923)
    chk(q_units(0.375) == 22 && q_units(0.2) == 0, "NC-SCENARIO: bal22 fixture q")
    out = []
    for arm in (ARM_IM, ARM_INOM)
        life = synth_life(bal22_world(), STD22)
        x = guarded(() -> try_emit_s92_3!(life, mkctx(arm); inj = inj), life)
        chk(x.status === :insufficient && x.decision_calls == 0 && x.rng_calls == 0 && x.life === life,
            "NC-SCENARIO: bal22 $(arm.name) gave $(x.status) ($(x.decision_calls) / $(x.rng_calls))")
        push!(out, (arm.name, x.status))
    end
    return out
end
# the port boundary at n + 1 = 23 units only: reservoir 256 - 23/128 + 2^-45 (22 units exact, 23 units cross 256 and round)
const R_CROSS23 = 256.0 - 23.0 / 128.0 + 2.0^-45
function sc_port_cross(; inj::Inj923 = NOINJ923)
    chk(port_exact(R_CROSS23, 22) && !port_exact(R_CROSS23, 23), "NC-SCENARIO: the port-cross fixture is not a 23-unit boundary")
    out = []
    for arm in (ARM_INOM, ARM_IM)
        life = synth_life(line7(; reservoir = R_CROSS23), STD22)
        x = guarded(() -> try_emit_s92_3!(life, mkctx(arm); inj = inj), life)
        chk(x.status === :port_boundary_deferred && x.decision_calls == 0 && x.rng_calls == 0 && x.life === life,
            "NC-SCENARIO: port-cross $(arm.name) gave $(x.status)")
        push!(out, (arm.name, x.status))
    end
    return out
end
# NO_INHERIT_MUT germination: a NONE spore (slot 1) and an ADD spore (slot 2), germinated at generation 1
function sc_noinherit(; inj::Inj923 = NOINJ923)
    reg = SporeRegistry(929301, ARM_NIM.name)
    ra = synth_spore(ARM_NIM, STD22; slot = 1, emit_seq = seq_none(; slot = 1))
    rb = synth_spore(ARM_NIM, STD22; slot = 2, emit_seq = seq_add(; slot = 2))
    chk(ra.op === :NONE && rb.op === :ADD && rb.parent_n_edges != rb.child_n_edges, "NC-SCENARIO: noinherit fixture ops")
    register_spore!(reg, ra); register_spore!(reg, rb)
    kids = []
    for (j, r) in enumerate((ra, rb))
        l = unconsumed(reg => [x.spore_id for x in (ra, rb)[j:end]]) do        # the spores not germinated yet
            germinate_structural_spore_s92_3!(reg, r, 1, j, germ_wires_for(ARM_NIM, r, 929301, 1, j; inj = inj); inj = inj)
        end
        cw = canonical_wires(l.b)
        chk(cw == sample_noinherit_wires(r.child_n_edges, 929301, ARM_NIM.name, 1, j) && cw != r.parent_wires && length(cw) == r.child_n_edges,
            "NC-SCENARIO: noinherit child wires")
        push!(kids, length(cw))
    end
    return kids
end
# registry: spores of INHERIT_MUT (929301) emitted in generations 0, 1, 2; another registry (NO_INHERIT_MUT) with a generation-1
# spore; the generation-1 spore germinated at generation 2
function sc_registry(; inj::Inj923 = NOINJ923)
    rA = SporeRegistry(929301, ARM_IM.name); rB = SporeRegistry(929301, ARM_NIM.name)
    s0 = synth_spore(ARM_IM, STD22; gen = 0, emit_seq = seq_none(; gen = 0))
    s1 = synth_spore(ARM_IM, STD22; gen = 1, emit_seq = seq_none(; gen = 1))
    s2 = synth_spore(ARM_IM, STD22; gen = 2, emit_seq = seq_none(; gen = 2))
    sb = synth_spore(ARM_NIM, STD22; gen = 1, emit_seq = seq_none(; gen = 1))
    for r in (s0, s1, s2); register_spore!(rA, r); end
    register_spore!(rB, sb)
    ids = [s0.spore_id, s1.spore_id, s2.spore_id]
    germ(reg, r, arm) = germinate_structural_spore_s92_3!(reg, r, 2, 1, germ_wires_for(arm, r, 929301, 2, 1))
    c = inj.reg_case
    c === :unknown && unconsumed(() -> germ(rA, with_id(s1, (1, 5, 1)), ARM_IM), rA => ids)
    c === :old_gen && unconsumed(() -> germ(rA, s0, ARM_IM), rA => ids)
    c === :same_gen && unconsumed(() -> germ(rA, s2, ARM_IM), rA => ids)
    c === :other_owner && unconsumed(() -> germ(rA, sb, ARM_NIM), rA => ids, rB => [sb.spore_id])
    l = germ(rA, s1, ARM_IM)
    chk(rA.consumed == Set([s1.spore_id]) && isempty(rB.consumed) && canonical_wires(l.b) == s1.wires, "NC-SCENARIO: registry state")
    c === :double && unconsumed(() -> germ(rA, s1, ARM_IM), rA => [s0.spore_id, s2.spore_id])
    chk(rA.consumed == Set([s1.spore_id]), "NC-SCENARIO: registry consumed set changed")
    return (consumed = collect(rA.consumed), registered = length(rA.records))
end
# wires: an INHERIT_MUT spore with 22 wires (slot 1) and a 0-wire (zero-cost) spore (slot 2), germinated at generation 1
function sc_wires(; inj::Inj923 = NOINJ923)
    reg = SporeRegistry(929301, ARM_IM.name)
    r1 = synth_spore(ARM_IM, STD22; slot = 1, emit_seq = seq_none(; slot = 1))
    r0 = synth_spore(ARM_IM, EMPTY0; slot = 2, emit_seq = seq_none(; slot = 2))
    chk(r0.child_n_edges == 0 && r0.billed_edges == 0 && r1.child_n_edges == 22, "NC-SCENARIO: wires fixture")
    register_spore!(reg, r1); register_spore!(reg, r0)
    ids = [r1.spore_id, r0.spore_id]
    inj.wires_case === :build_dup && build_circuit_from_wires([(9, 9), (9, 9)])     # NC-E5a only (circuit construction)
    inj.wires_case === :build_rdst && build_circuit_from_wires([(9, 1)])            # NC-E5b only (circuit construction)
    l1 = unconsumed(() -> germinate_structural_spore_s92_3!(reg, r1, 1, 1, germ_wires_for(ARM_IM, r1, 929301, 1, 1); inj = inj), reg => ids)
    l0 = unconsumed(() -> germinate_structural_spore_s92_3!(reg, r0, 1, 2, germ_wires_for(ARM_IM, r0, 929301, 1, 2); inj = inj), reg => [r0.spore_id])
    chk(length(l1.b.edges) == 22 && isempty(l0.b.edges), "NC-SCENARIO: wires germination edges")
    return (edges = (length(l1.b.edges), length(l0.b.edges)),)
end
# carrier: a G1 germination of a distinct-valued spore, then the founder germination of slot 1 (929301)
function sc_germ_carrier(; inj::Inj923 = NOINJ923)
    reg = SporeRegistry(929301, ARM_IM.name)
    r = synth_spore(ARM_IM, STD22; emit_seq = seq_none())
    chk(length(unique(r.cell_B)) == K_CELLS, "NC-SCENARIO: carrier values not distinct")
    register_spore!(reg, r)
    l = unconsumed(() -> germinate_structural_spore_s92_3!(reg, r, 1, 1, germ_wires_for(ARM_IM, r, 929301, 1, 1); inj = inj), reg => [r.spore_id])
    chk(all(m -> l.w.B[site(12 + r.cell_rel[m][1], 12 + r.cell_rel[m][2])] === r.cell_B[m], 1:K_CELLS), "NC-SCENARIO: carrier sites")
    regf = SporeRegistry(929301, ARM_IM.name)
    lf = unconsumed(() -> germinate_founder_s92_3!(regf, 1, founder_patch(), gen0_wires(929301, 1); inj = inj), regf => [1])
    chk(LabCore.nconstituents(lf.w) == K_CELLS && regf.founder_slots_used == Set([1]), "NC-SCENARIO: founder germination")
    return (g1 = LabCore.nconstituents(l.w), founder = LabCore.nconstituents(lf.w))
end
# death: a 3-cell no-wire child (B = 0.25) that dies; no cut on its dying step; a cut on the dead life and on an alive-flag empty
# body is rejected by the death gate
function sc_death(; inj::Inj923 = NOINJ923)
    cl = _build_and_verify_germinated_life([(0, 0), (1, 0), (2, 0)], [0.25, 0.25, 0.25], EMPTY0, noise_state(929301, 0, 1))
    x = run_individual(cl, 929301, 0, 1, ARM_IM, nothing; inj = inj)
    chk(x.dead && x.death >= 0 && x.ndet == 1, "NC-SCENARIO: the death fixture did not die within $T_GEN steps (vacuous)")
    chk(x.ncut == x.nexec - 1, "NC-SCENARIO: $(x.ncut) cut attempts for $(x.nexec) living steps (the dying step must have none)")
    chk(throws_prefix(() -> try_emit_s92_3!(x.life, mkctx(ARM_IM; step = x.death + 1)), "DEATH-GATE"), "NC-SCENARIO: a cut on a dead life was not rejected")
    e = deepcopy(cl); e.w.C .= 0x00
    chk(throws_prefix(() -> try_emit_s92_3!(e, mkctx(ARM_IM)), "DEATH-GATE"), "NC-SCENARIO: a cut on an empty body was not rejected")
    return (died_at = x.death, living_steps = x.nexec, cut_attempts = x.ncut)
end

# ================================================================ smoke batch (test seeds x 4 arms, G = 3), cached
smoke_jobs() = [(a, s) for s in TEST_SEEDS923 for a in ARMS]
const SMOKE_BATCH = Ref{Any}(nothing)
function smoke_batch()
    if SMOKE_BATCH[] === nothing
        founder_patch()
        t = time()
        rs = tmap923(j -> run_lineage(j[2], j[1]; G = G_SMOKE), smoke_jobs())
        SMOKE_BATCH[] = (rs = rs, wall = time() - t, steps = sum(r.steps_total for r in rs), nthreads = Threads.nthreads())
    end
    return SMOKE_BATCH[]
end
lin_of(rs, arm::ArmCfg, seed) = only([r for r in rs if r.arm == arm.name && r.seed == seed])
dig_line(r) = "DIG $(r.arm) $(r.seed) $(r.digest) $(r.records_digest) $(r.gen0_digest)"

# ================================================================ gates GS-1..GS-7 (spec §5.2); each throws "GS-<n>: ..." on failure
const EMPTY_LINEAGE = Ref{Any}(nothing)
empty_lineage() = (EMPTY_LINEAGE[] === nothing && (EMPTY_LINEAGE[] = run_lineage(929301, ARM_IM; G = G_SMOKE, gen0 = :empty)); EMPTY_LINEAGE[])
function gate_gs1()
    # (a) a known lattice with a bridge cell: blocks (5..6, 5..6) and (8..9, 5..6) joined by (7, 5)
    cells = [(5, 5), (6, 5), (5, 6), (6, 6), (7, 5), (8, 5), (9, 5), (8, 6), (9, 6)]
    vals = [0.61, prevfloat(0.7), 0.63, nextfloat(0.55), 0.65, 0.66, 0.67, 0.68, 0.69]
    w = synth_world([(c[1], c[2], v) for (c, v) in zip(cells, vals)])
    comps = components(w); chk(length(comps) == 1 && length(comps[1]) == 9, "GS-1: bridge lattice components $(length.(comps))")
    bridge = site(7, 5)
    cands = patch_candidates(w)
    chk(!isempty(cands) && all(t -> !(bridge in t), cands), "GS-1: no candidate / a candidate contains the bridge cell")
    r1 = patch_check(w, comps[1], sort([site(6, 5), bridge, site(8, 5)]))
    chk(r1 !== nothing && occursin("bridge", r1), "GS-1: the bridge-cutting patch was not rejected as such ($r1)")
    r2 = patch_check(w, comps[1], sort([site(5, 5), site(6, 6), site(9, 6)]))
    chk(r2 !== nothing && occursin("not 4-connected", r2), "GS-1: a disconnected patch was not rejected ($r2)")
    w2 = deepcopy(w); w2.B[site(5, 5)] = 0.19
    chk(all(t -> !(site(5, 5) in t), patch_candidates(w2)), "GS-1: a cell below THETA_EXIST was a patch candidate")
    chk(find_patch(w) == select_patch_full(w) == collect(cands[1]) && find_patch(w2) == select_patch_full(w2), "GS-1: find_patch != reference")
    # (b) site-by-site value copy on this lattice (NOMUT, STD_22)
    life = synth_life(w, STD22); B0 = copy(w.B); S = collect(cands[1])
    x = try_emit_s92_3!(life, mkctx(ARM_INOM))
    chk(x.status === :emitted && x.rec.sites == S && all(m -> x.rec.cell_B[m] === B0[S[m]], 1:K_CELLS), "GS-1: cell_B not bit-identical site by site")
    chk(bits_eq(life.w.B, B0) && all(i -> x.life.w.C[i] == 0 && x.life.w.B[i] === 0.0, S), "GS-1: parent world written / patch not cleared")
    chk(x.rec.cell_rel == rel_coords(S) && x.rec.cell_rel[1] == (0, 0), "GS-1: relative coordinates")
    # germination moves each value to its own site (0 bit)
    reg = SporeRegistry(929301, ARM_INOM.name)
    xr = try_emit_s92_3!(synth_life(w, STD22), mkctx(ARM_INOM; gen = 0, slot = 1)); register_spore!(reg, xr.rec)
    lc = germinate_structural_spore_s92_3!(reg, xr.rec, 1, 1, copy(xr.rec.wires))
    chk(all(m -> lc.w.B[site(12 + xr.rec.cell_rel[m][1], 12 + xr.rec.cell_rel[m][2])] === xr.rec.cell_B[m], 1:K_CELLS), "GS-1: germination sites")
    # (c) torus-shortest relative coordinates (known answers)
    chk(rel_coords(sort([site(0, 3), site(23, 3), site(22, 3)])) == [(0, 0), (-2, 0), (-1, 0)], "GS-1: x wrap")
    chk(rel_coords([site(5, 0), site(5, 23)]) == [(0, 0), (0, -1)], "GS-1: y wrap")
    # (d) every test-seed settlement: cell_B bit-identical to the independently read pre-settlement values
    sb = smoke_batch()
    npre = sum(x.n_pre for r in sb.rs for gs in r.gens for x in gs.inds)
    chk(npre >= 1 && all(x -> x.preB_ok, (x for r in sb.rs for gs in r.gens for x in gs.inds)), "GS-1: a test-seed cell_B differs from the parent values ($npre checked)")
    # (e) the fast precheck path against the full reference (fast = false) on 2 test lineages: bit-identical digests
    for (a, s) in ((ARM_IM, 929301), (ARM_NINOM, 929303))
        rf = run_lineage(s, a; G = G_SMOKE, fast = false); rr = lin_of(sb.rs, a, s)
        chk(rf.digest == rr.digest && rf.records_digest == rr.records_digest, "GS-1: fast vs full precheck differ for $(a.name) $s")
    end
    # (f) EMPTY_0 Gen 0 sanity: no wire, no settlement in G0, extinction at G1 (absorbing)
    re = empty_lineage()
    chk(re.spores_g[1] == 0 && re.bank_g[1] == 0 && re.extinct && re.extinct_at == 0 && re.N_g[2] == 0 && re.N_g[3] == 0 &&
        re.alive_g[2] == 0 && re.germinated_total == N_POP, "GS-1: EMPTY_0 Gen 0 lineage $(re.spores_g) $(re.N_g)")
    # (g) the status of the fast path equals the full precheck's: 7 isolated live cells (B = THETA_EXIST, parent STD_22) are :no_patch
    #     on both (no draw, no settlement, the world unchanged); the same 7 cells in a line (a patch, no surplus) are :insufficient on both
    iso7 = synth_world([(2 * k, 3, THETA_EXIST) for k in 0:6]); line0 = line7(; vals = fill(THETA_EXIST, 7))
    chk(length(components(iso7)) == 7 && length(canonical_wires(synth_life(iso7, STD22).b)) == INIT_EDGES, "GS-1: isolated 7-cell fixture")
    for (wq, want) in ((iso7, :no_patch), (line0, :insufficient))
        pf = presettle(wq, INIT_EDGES; fast = true); pr = presettle(wq, INIT_EDGES; fast = false)
        chk(pf.status === want && pr.status === want && pf.S == pr.S && pf.body_rem == pr.body_rem && pf.creq == pr.creq,
            "GS-1: presettle fast $(pf.status) / full $(pr.status), expected $want")
        for fast in (true, false)
            lq = synth_life(deepcopy(wq), STD22); sq = world_snap(lq.w)
            y = try_emit_s92_3!(lq, mkctx(ARM_IM); fast = fast)
            chk(y.status === want && y.rec === nothing && y.decision_calls == 0 && y.rng_calls == 0 && y.life === lq && world_same(lq.w, sq),
                "GS-1: try_emit_s92_3! fast = $fast gave $(y.status) (expected $want, no draw, no settlement)")
        end
    end
    return (bridge_candidates = length(cands), settlements_checked = npre, fast_vs_full = 2, empty0 = (re.spores_g, re.N_g),
            isolated7 = :no_patch, line7_theta = :insufficient)
end

function gate_gs2()
    # (a) q_i known values
    chk(q_units(0.95) == 95 && q_units(0.6) == 51 && q_units(THETA_EXIST) == 0 && q_units(0.19) == 0 && q_units(1.0) == 102, "GS-2: q_units")
    # (b) the 7-cell line + STD_22, NOMUT: every 2400-bit equality
    life = synth_life(line7(), STD22); w0 = deepcopy(life.w)
    x = try_emit_s92_3!(life, mkctx(ARM_INOM))
    chk(x.status === :emitted && x.rec.sites == [site(4, 8), site(5, 8), site(6, 8)] && x.decision_calls == 1 && x.rng_calls == 0, "GS-2: 7-cell NOMUT")
    wc = x.life.w; nsucc = 1
    setprecision(BigFloat, BIGPREC923) do
        exp22 = BigInt(22) * bf(P_EDGE); rem = [site(x, 8) for x in 7:10]
        chk(exsum(w0.B[rem]) - exsum(wc.B[rem]) == exp22 && bf(x.rec.charged_cost) == exp22, "GS-2: debit / charge")
        chk(bf(wc.B[site(7, 8)]) == bf(0.6) - exp22 && all(i -> wc.B[i] === 0.6, rem[2:end]), "GS-2: debit order (B desc, index asc)")
        chk(bf(wc.port.reservoir) - bf(w0.port.reservoir) == exp22 && wc.port.outflow === w0.port.outflow + Float64(exp22), "GS-2: port")
        chk(exsum(wc.A) + exsum(wc.B) + bf(wc.port.reservoir) + exsum(x.rec.cell_B) == exsum(w0.A) + exsum(w0.B) + bf(w0.port.reservoir), "GS-2: total")
    end
    # (c) the op / call counts from the frozen keys: ADD 2, DEL 2, NONE 1 (MUT), NONE 0 (NOMUT); boundaries n = 0 DEL and n = 48 ADD: NONE 1
    ops = []
    for (tag, arm, ws, es, op, nc, billed, rcx) in (
            ("MUT ADD", ARM_IM, STD22, seq_add(), :ADD, 23, 23, 2), ("MUT DEL", ARM_IM, STD22, seq_del(), :DEL, 21, 22, 2),
            ("MUT NONE", ARM_IM, STD22, seq_none(), :NONE, 22, 22, 1), ("NOMUT", ARM_INOM, STD22, seq_add(), :NONE, 22, 22, 0),
            ("MUT DEL n=0", ARM_IM, EMPTY0, seq_del(), :NONE, 0, 0, 1), ("MUT ADD n=48", ARM_IM, U48, seq_add(), :NONE, 48, 48, 1),
            ("MUT ADD n=0", ARM_IM, EMPTY0, seq_add(), :ADD, 1, 1, 2), ("MUT DEL n=48", ARM_IM, U48, seq_del(), :DEL, 47, 48, 2))
        lx = synth_life(line7(), ws)
        y = try_emit_s92_3!(lx, mkctx(arm; emit_seq = es))
        d = draw_mutation_s92_3(WireList(ws), arm.is_mut, 929301, 0, 1, es + 1)
        chk(y.status === :emitted && y.rec.op === op && y.rec.child_n_edges == nc && y.rec.billed_edges == billed && y.decision_calls == 1 &&
            y.rng_calls == rcx && d.op === op && d.rng_calls == rcx && y.rec.emit_seq == es + 1 && y.rec.spore_id == (0, 1, es + 1),
            "GS-2: $tag gave $(y.status) $(y.status === :emitted ? (y.rec.op, y.rec.child_n_edges, y.rec.billed_edges, y.rng_calls) : ())")
        push!(ops, (tag, op, billed, rcx)); nsucc += 1
    end
    # (d) the port boundary 2^8: reservoir prevfloat(256.0): deferred before any draw, the parent unchanged bit for bit (both arms)
    for arm in (ARM_INOM, ARM_IM)
        lb = synth_life(line7(; reservoir = prevfloat(256.0)), STD22); wb = world_snap(lb.w)
        xb = try_emit_s92_3!(lb, mkctx(arm))
        chk(xb.status === :port_boundary_deferred && xb.life === lb && xb.decision_calls == 0 && xb.rng_calls == 0 && world_same(lb.w, wb),
            "GS-2: prevfloat(256.0) $(arm.name) gave $(xb.status)")
    end
    for r in (255.5, 300.0)
        chk(try_emit_s92_3!(synth_life(line7(; reservoir = r), STD22), mkctx(ARM_IM)).status === :emitted, "GS-2: reservoir $r")
        nsucc += 1
    end
    # (e) the unified C_req: balance n = 22 exactly is refused for NOMUT too (n + 1 is required of every arm); n = 48: C_req = (48,)
    chk(sc_bal_short()[2] == (ARM_INOM.name, :insufficient), "GS-2: NOMUT not refused at balance n")
    w23 = bal22_world(); w23.B[site(8, 8)] = 0.2 + 1.5 / 128     # one more unit
    chk(q_units(w23.B[site(8, 8)]) == 1 && try_emit_s92_3!(synth_life(w23, STD22), mkctx(ARM_INOM)).status === :emitted, "GS-2: balance n + 1")
    chk(creq(48) == (48,) && creq(47) == (47, 48) && creq(0) == (0, 1), "GS-2: creq")
    w48 = synth_world([(4, 8, 0.6), (5, 8, 0.6), (6, 8, 0.6), (7, 8, 0.2 + 48.5 / 128), (8, 8, 0.2), (9, 8, 0.2), (10, 8, 0.2)])
    chk(try_emit_s92_3!(synth_life(w48, U48), mkctx(ARM_IM; emit_seq = seq_add())).status === :emitted, "GS-2: n = 48, 48 units")
    w48.B[site(7, 8)] = 0.2 + 47.5 / 128
    chk(try_emit_s92_3!(synth_life(w48, U48), mkctx(ARM_IM)).status === :insufficient, "GS-2: n = 48, 47 units")
    # (f) test-seed paid settlements >= 1
    sb = smoke_batch(); np = sum(r.cum_spores for r in sb.rs)
    chk(np >= 1, "GS-2: no paid settlement on the test seeds")
    return (settlements_ok = nsucc, ops = ops, q_095 = q_units(0.95), boundary = :port_boundary_deferred, test_paid = np)
end

function gate_gs3()
    sb = smoke_batch(); rs = sb.rs
    # (a) single germination; a failed germination does not consume; the registry keeps its own deepcopy (external change-proof)
    reg = SporeRegistry(929301, ARM_IM.name)
    r = synth_spore(ARM_IM, STD22; emit_seq = seq_none())
    register_spore!(reg, r)
    d0 = rec_digest(reg.records[r.spore_id])
    r.cell_B[1] += 1.0; r.wires[1] = (12, 12); r.sites[1] = 0          # the caller's arrays changed after registration
    chk(rec_digest(reg.records[r.spore_id]) == d0, "GS-3: the registry copy changed with the caller's arrays")
    chk(throws_prefix(() -> germinate_structural_spore_s92_3!(reg, r, 1, 1, copy(r.wires)), "REGISTRY-MISMATCH") && isempty(reg.consumed),
        "GS-3: a changed caller record was not rejected / was consumed")
    orig = reg.records[r.spore_id]
    chk(throws_prefix(() -> germinate_structural_spore_s92_3!(reg, orig, 1, 1, copy(orig.wires); inj = Inj923(no_carrier = true)), "GERM-CARRIER") &&
        isempty(reg.consumed), "GS-3: a failed germination consumed the spore")
    l = germinate_structural_spore_s92_3!(reg, orig, 1, 1, copy(orig.wires))
    chk(reg.consumed == Set([orig.spore_id]) && throws_prefix(() -> germinate_structural_spore_s92_3!(reg, orig, 1, 2, copy(orig.wires)), "REGISTRY-CONSUMED"),
        "GS-3: second germination")
    chk(throws_prefix(() -> germinate_founder_s92_3!(SporeRegistry(929301, ARM_IM.name), 13, founder_patch(), gen0_wires(929301, 1)), "FOUNDER-SLOT"),
        "GS-3: founder slot 13 accepted")
    rf = SporeRegistry(929301, ARM_IM.name); germinate_founder_s92_3!(rf, 1, founder_patch(), gen0_wires(929301, 1))
    chk(throws_prefix(() -> germinate_founder_s92_3!(rf, 1, founder_patch(), gen0_wires(929301, 1)), "FOUNDER-SLOT"), "GS-3: founder slot twice")
    # (b) generation match: emitted_gen == target_gen - 1 only
    rg = SporeRegistry(929301, ARM_IM.name); s1 = synth_spore(ARM_IM, STD22; gen = 1, emit_seq = seq_none(; gen = 1)); register_spore!(rg, s1)
    chk(all(tg -> throws_prefix(() -> germinate_structural_spore_s92_3!(rg, s1, tg, 1, copy(s1.wires)), "REGISTRY-GEN"), (0, 1, 3, 4)) &&
        isempty(rg.consumed), "GS-3: a generation mismatch was accepted")
    # (c) g = 0: the same-mutation pairs select the same spore ids in the same order; Gen 0 records equal but for the owner arm;
    # g >= 1: arm keys
    npair = 0
    for s in TEST_SEEDS923, (a, b) in ((ARM_IM, ARM_NIM), (ARM_INOM, ARM_NINOM))
        ra = lin_of(rs, a, s); rb = lin_of(rs, b, s)
        ga = ra.gens[1]; gb = rb.gens[1]
        chk([x.spore_id for x in ga.bank] == [x.spore_id for x in gb.bank] && ga.sel == gb.sel, "GS-3: g = 0 selection differs ($(a.name) / $(b.name) $s)")
        chk(all(k -> rec_digest(ga.bank[k]) == rec_digest(SporeRecord(ga.bank[k].spore_id, ga.bank[k].owner_seed, a.name, (getfield(gb.bank[k], f) for f in fieldnames(SporeRecord)[4:end])...)),
                eachindex(ga.bank)), "GS-3: g = 0 records differ beyond the owner arm ($(a.name) / $(b.name) $s)")
        chk(all(k -> ga.inds[k].final_digest == gb.inds[k].final_digest, eachindex(ga.inds)), "GS-3: g = 0 individuals differ")
        npair += 1
    end
    for s in TEST_SEEDS923
        chk(derive_u32(TAG_TRANSFER, s, "MUT", 0) == derive_u32(TAG_TRANSFER, s, transfer_key(ARM_NIM, 0), 0), "GS-3: g = 0 key")
        ks = [derive_u32(TAG_TRANSFER, s, transfer_key(a, 1), 1) for a in ARMS]
        os = [transfer_order(s, a, 1, 40) for a in ARMS]
        chk(length(unique(ks)) == 4 && length(unique(os)) == 4, "GS-3: g = 1 arm keys not distinct for $s")
        chk(transfer_order(s, ARM_IM, 0, 40) == transfer_order(s, ARM_NIM, 0, 40) != transfer_order(s, ARM_INOM, 0, 40), "GS-3: g = 0 mut_tag keys")
    end
    # (d) N_POP bound without replacement; (e) empty bank absorbing; (f) the external capital ledger
    for r in rs, (k, gs) in enumerate(r.gens)
        if k >= 2
            chk(gs.N == min(N_POP, r.bank_g[k-1]) && gs.N == length(r.gens[k-1].sel), "GS-3: $(r.arm) $(r.seed) N_$(k-1)")
        end
        chk(allunique(gs.sel) && all(i -> 1 <= i <= length(gs.bank), gs.sel) && issorted([x.spore_id for x in gs.bank]), "GS-3: selection / bank order")
        chk(all(x -> x.emitted_gen == k - 1 && x.owner_seed == r.seed && x.owner_arm == r.arm, gs.bank), "GS-3: bank ownership")
    end
    re = empty_lineage()
    for r in vcat(rs, [re])
        chk(ledger_ok(r) && r.germinated_total == sum(r.N_g), "GS-3: external capital ledger $(r.arm) $(r.seed)")
        if r.extinct
            e = r.extinct_at + 2
            chk(all(k -> r.N_g[k] == 0 && r.spores_g[k] == 0 && r.alive_g[k] == 0 && r.bank_g[k] == 0, e:r.G), "GS-3: residual generations after extinction")
        end
    end
    chk(re.extinct && re.N_g[2:end] == [0, 0], "GS-3: the empty-bank lineage did not stay extinct")
    return (pairs_g0 = npair, extinct_smoke = count(r -> r.extinct, rs), ledger_runs = length(rs) + 1, child_edges = length(l.b.edges))
end

# The engine copy against the S91b adapter's _live_s91b (allow_div = true is the unchanged physics), 50 steps from a raised state.
function engine_identity(seed::Integer, steps::Integer)
    st = AM.make_s91b_initial_state(seed, AD8); l = st.life; pred = st.pred
    ru = AM.rand_u64_stream(seed, steps); n = 0
    for s in 0:steps-1
        AM._empty_body(l) && break
        g = AM.env_drive(:env_stat, s)
        ast = AM.AUEATabLMemState(l, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        b1 = AM._Box(AM.NOREC); b2 = AM._Box(AM.NOREC)
        n1 = live923(H923(AM._make_draw(b1, AD8, ast, ru[s+1]), true, 0.0, 0.0), l, g)
        n2 = Base.invokelatest(AM._live_s91b, AM._make_draw(b2, AD8, ast, ru[s+1]), l, g, 0.02, 0.004, 0.002, :bin3, true, true, false)
        chk(AM.onelife_encode(n1) == AM.onelife_encode(n2), "GS-4: _live_s92_3 differs from _live_s91b at step $s")
        r = b1.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        l = n1; n += 1
    end
    return n
end
# an independent computation of the NO_INHERIT_* wires (a second implementation: index arrays over U_48 built by a filter)
function expected_noinherit_indep(n::Int, seed::Int, arm::String, gen::Int, slot::Int)
    h = sha256(string("S92-3:noinherit_wires", ":", seed, ":", arm, ":", gen, ":", slot))
    u = reinterpret(UInt32, h[1:4])[1]; u = ENDIAN_BOM == 0x04030201 ? u : bswap(u)
    rng = LabCore.Mulberry(Int64(u))
    univ = sort([(a, c) for a in 1:12 for c in 1:12 if c > 8])
    idx = collect(1:length(univ))
    for i in 1:n
        j = i + floor(Int, rng() * (length(univ) - i + 1)); idx[i], idx[j] = idx[j], idx[i]
    end
    return sort(univ[idx[1:n]])
end
function gate_gs4()
    sb = smoke_batch(); rs = sb.rs; fp = founder_patch()
    # (a) the death paths, separately: dead = true: returned as it is; dead = false with an empty body: the detection only
    base = germinate_founder_s92_3!(SporeRegistry(929301, ARM_IM.name), 1, fp, gen0_wires(929301, 1))
    deadl = AM._detect(base)
    emptyl = deepcopy(base); emptyl.w.C .= 0x00
    (deadl.dead && !AM._empty_body(deadl) && !emptyl.dead && AM._empty_body(emptyl)) || error("GS-4: death fixtures malformed")
    function counted(l)
        d0 = NDETECT923[]; l0 = NLIVE923[]; c0 = NCUT923[]
        y = run_individual(l, 929301, 0, 1, ARM_IM, nothing; steps = 50)
        return (y, NDETECT923[] - d0, NLIVE923[] - l0, NCUT923[] - c0)
    end
    ya, da, la, ca = counted(deadl)
    chk(da == 0 && la == 0 && ca == 0 && ya.nexec == 0 && ya.ndet == 0 && ya.life === deadl && isempty(ya.emits), "GS-4: (a) dead: _detect $da, _live $la, cuts $ca")
    yb, db, lb, cb = counted(emptyl)
    chk(db == 1 && lb == 0 && cb == 0 && yb.ndet == 1 && yb.dead && yb.death == 0 && yb.life.dead && isempty(yb.emits),
        "GS-4: (b) empty body: _detect $db, _live $lb, cuts $cb")
    chk(throws_prefix(() -> try_emit_s92_3!(deadl, mkctx(ARM_IM)), "DEATH-GATE") && throws_prefix(() -> try_emit_s92_3!(emptyl, mkctx(ARM_IM)), "DEATH-GATE"),
        "GS-4: death gate")
    # (b) Gen 0 digests: the 4 arms equal per test seed, and equal to an independent recomputation
    for s in TEST_SEEDS923
        ds = unique([lin_of(rs, a, s).gen0_digest for a in ARMS])
        chk(length(ds) == 1 && ds[1] == gen0_digest_of(fp.sha, [gen0_wires(s, k) for k in 1:N_POP]), "GS-4: Gen 0 digests differ for $s")
        chk(all(k -> length(gen0_wires(s, k)) == INIT_EDGES && is_canonical(gen0_wires(s, k)), 1:N_POP), "GS-4: Gen 0 wires $s")
    end
    # (c) FOUNDER_PATCH: 3 connected cells >= THETA_EXIST, the canonical hash, reproduced by a fresh computation
    chk(length(fp.cell_B) == K_CELLS && all(b -> b >= THETA_EXIST, fp.cell_B) && fp.cell_rel == rel_coords(fp.sites) &&
        fp.sha == founder_sha_of(fp.cell_rel, fp.cell_B) && fp.sha == bytes2hex(sha256(founder_ser(fp.cell_rel, fp.cell_B))), "GS-4: founder patch")
    f2 = compute_founder()
    chk(f2.sha == fp.sha && bits_eq(f2.cell_B, fp.cell_B) && f2.emitted_step == fp.emitted_step, "GS-4: founder patch not reproduced")
    # (d) NO_INHERIT_*: the child wires equal the independent computation for n in {1, 11, 22, 47}; changing the parent wires
    # (same n) changes no child bit; the sampler takes no wire set
    m = only(methods(sample_noinherit_wires))
    chk(m.sig == Tuple{typeof(sample_noinherit_wires),Int,Int,String,Int,Int}, "GS-4: sample_noinherit_wires signature $(m.sig)")
    nchk = 0
    for a in (ARM_NIM, ARM_NINOM), n in (1, 11, 22, 47)
        ws1 = U48[1:n]; ws2 = U48[end-n+1:end]
        kids = []
        for ws in (ws1, ws2)
            reg = SporeRegistry(929302, a.name)
            es = a.is_mut ? seq_none(; seed = 929302, gen = 2, slot = 3) : 0
            r = synth_spore(a, ws; seed = 929302, gen = 2, slot = 3, emit_seq = es)
            chk(r.child_n_edges == n, "GS-4: fixture n")
            register_spore!(reg, r)
            l = germinate_structural_spore_s92_3!(reg, r, 3, 5, germ_wires_for(a, r, 929302, 3, 5))
            push!(kids, canonical_wires(l.b))
        end
        exp = expected_noinherit_indep(n, 929302, a.name, 3, 5)
        chk(kids[1] == exp && kids[2] == exp && length(exp) == n, "GS-4: $(a.name) n = $n child wires differ from the independent computation")
        nchk += 1
    end
    # the smoke no-inheritance germinations equal the independent computation
    ng = 0
    for r in rs, (k, gs) in enumerate(r.gens)
        k >= 2 || continue
        a = ARM_BY_NAME[r.arm]
        for (j, ws) in enumerate(gs.wires)
            if a.inherit
                chk(ws == gs.src[j].spore_wires, "GS-4: inherit germination wires")
            else
                chk(ws == expected_noinherit_indep(length(gs.src[j].spore_wires), r.seed, r.arm, k - 1, j), "GS-4: smoke no-inherit wires")
            end
            ng += 1
        end
    end
    ne = engine_identity(929301, 50)
    chk(ne == 50, "GS-4: engine identity covered $ne steps")
    return (death_a = (da, la, ca), death_b = (db, lb, cb), founder_sha = fp.sha, founder_step = fp.emitted_step, noinherit_fixed = nchk,
            smoke_germinations_checked = ng, engine_identity_steps = ne)
end

function gate_gs5()
    seq(sh) = [AM.env_drive(:env_stat, s + sh) for s in 0:T_GEN-1]
    base = seq(0)
    seas = [count(==(g), base) for g in ((3, 2), (0, 5), (5, 0))]
    chk(seas == [300, 300, 400], "GS-5: the seasons of one 1000-step window $(seas)")
    chk(all(sh -> seq(sh) != base, 1:999), "GS-5: a phase 1..999 gives the shift-0 input sequence")
    n = 0
    for s in vcat(collect(INDEP_SEEDS), [929303, 929304])
        shs = [phase_shift(s, g) for g in 0:G_GENS-1]
        chk(all(x -> 1 <= x <= 999, shs) && all(g -> seq(shs[g]) != base, 1:G_GENS), "GS-5: indep $s phase $(shs)")
        chk(all(g -> seq(shs[g]) != seq(shs[g+1]), 1:G_GENS-1), "GS-5: indep $s consecutive generations share the input sequence")
        chk(all(g -> [gen_drive(s, g - 1, t) for t in 0:T_GEN-1] == seq(shs[g]), 1:G_GENS), "GS-5: gen_drive")
        n += 1
    end
    for s in vcat(collect(SAME_SEEDS), [929301, 929302])
        chk(all(g -> phase_shift(s, g) == 0, 0:G_GENS-1), "GS-5: same_env $s shift")
    end
    return (indep_lineages = n, seasons = seas)
end

function gate_gs6()
    Threads.nthreads() >= 2 || error("GS-6: needs julia -t >= 2 (nthreads = $(Threads.nthreads()))")
    sb = smoke_batch()
    cmd = `$(Base.julia_cmd()) --project=$(LAB923) -t 1 $(@__FILE__) smoke_t1`
    cout = IOBuffer(); cerr = IOBuffer()
    pr = run(pipeline(ignorestatus(cmd); stdout = cout, stderr = cerr))
    txt = String(take!(cout))
    chk(pr.exitcode == 0, "GS-6: the -t 1 subprocess exit code $(pr.exitcode): $(first(String(take!(cerr)), 600))")
    ls = split(txt, '\n')
    dl = Set([String(l) for l in ls if startswith(l, "DIG ")])
    mine = Set([dig_line(r) for r in sb.rs])
    chk(length(dl) == length(sb.rs) == 16 && dl == mine, "GS-6: -t 1 vs -t $(Threads.nthreads()) digests differ ($(length(setdiff(mine, dl))) of $(length(mine)))")
    nt = only([l for l in ls if startswith(l, "NTHREADS ")]); chk(nt == "NTHREADS 1", "GS-6: subprocess $nt")
    t1 = parse(Float64, split(only([l for l in ls if startswith(l, "SECONDS ")]))[2])
    st1 = parse(Int, split(only([l for l in ls if startswith(l, "STEPS ")]))[2])
    chk(st1 == sb.steps, "GS-6: step counts differ ($st1 / $(sb.steps))")
    rate12 = sb.steps / sb.wall; rate1 = st1 / t1
    per_lg = sb.steps / (length(sb.rs) * G_SMOKE)                      # living individual steps per lineage-generation (smoke)
    est_steps = per_lg * 96 * G_GENS
    est_main = est_steps / rate12
    est_rep = per_lg * 16 * G_GENS / rate1
    return (runs = length(sb.rs), nthreads = Threads.nthreads(), living_steps = sb.steps, wall_t12 = sb.wall, wall_t1 = t1,
            rate_t12 = rate12, rate_t1 = rate1, per_lineage_gen = per_lg, est_steps = est_steps, est_main_s = est_main, est_rep_s = est_rep)
end

# ================================================================ NC record, prechecks and the 5-way gate (spec §5.2 GS-7, §6.3)
script_sha_line(; sha = filesha) = "script_sha256 run=$(sha(SCRIPTS923[1])) nc=$(sha(SCRIPTS923[2]))"
# "NC-<id>: <STATUS> ..." -> (id, status) or nothing (malformed)
function nc_parse(l::AbstractString)
    i = findfirst(':', l); i === nothing && return nothing
    id = String(l[1:i-1]); t = split(l[i+1:end])
    (isempty(t) || occursin(' ', id)) && return nothing
    return (id, String(t[1]))
end
# The NC log: exactly 1 script_sha256 line, equal to the current one (missing / duplicate / extra / wrong: INVALID); then a confirmed
# ACCEPTED_UNEXPECTEDLY of a required id: STOP_REDESIGN (before any check of the other lines' form); then exactly the 21 ids once
# each (missing / duplicate / unknown: INVALID), all REJECTED_AS_EXPECTED (else INVALID).
function nc_log_status(ls::Vector{String}; want_sha::String)
    sh = [l for l in ls if startswith(l, "script_sha256")]
    length(sh) == 1 || return (status = :INVALID, msg = "$(length(sh)) script_sha256 lines (exactly 1 required)")
    sh[1] == want_sha || return (status = :INVALID, msg = "script_sha256 line $(repr(sh[1])) != current $(repr(want_sha))")
    nl = [l for l in ls if startswith(l, "NC-")]
    ps = [nc_parse(l) for l in nl]
    acc = nc_accepted923(ls; want_sha = want_sha)
    isempty(acc) || return (status = :STOP_REDESIGN, msg = "unexpected acceptance confirmed: $(acc)")
    any(p -> p === nothing, ps) && return (status = :INVALID, msg = "a malformed NC line")
    ids = [p[1] for p in ps]
    unknown = setdiff(ids, NC_IDS923)
    isempty(unknown) || return (status = :INVALID, msg = "unknown NC ids $(unknown)")
    dup = [i for i in unique(ids) if count(==(i), ids) > 1]
    isempty(dup) || return (status = :INVALID, msg = "duplicate NC ids $(dup) ($(length(ids)) NC lines)")
    miss = setdiff(NC_IDS923, ids)
    isempty(miss) || return (status = :INVALID, msg = "missing NC ids $(miss)")
    bad = [p[1] for p in ps if p[2] != "REJECTED_AS_EXPECTED"]
    isempty(bad) || return (status = :INVALID, msg = "NC ids not REJECTED_AS_EXPECTED: $(bad)")
    length(ids) == 21 || return (status = :INVALID, msg = "$(length(ids)) NC lines")
    return (status = :OK, msg = "21 NC ids exactly once each, REJECTED_AS_EXPECTED, 1 script_sha256 line OK")
end

function smoke_gates()
    return (gs1 = gate_gs1(), gs2 = gate_gs2(), gs3 = gate_gs3(), gs4 = gate_gs4(), gs5 = gate_gs5(), gs6 = gate_gs6(), gs7 = gate_gs7())
end
# E0's required checks of run, every file read inside try; never throws. On a failure the reasons, "E0: MISS" and the gate
# (STOP_REDESIGN on a confirmed unexpected NC acceptance, else INVALID) are said and ok = false is returned.
function run_prechecks(say; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha,
                       read_nc = () -> readlines(NC_PATH923), gates = smoke_gates)
    fails = String[]; nc = :UNKNOWN
    try
        frozen92_3(; read_lines = read_lines, read_text = read_text, sha = sha); say("frozen92_3: OK")
    catch e
        push!(fails, "frozen92_3: $(emsg(e))")
    end
    try
        for (p, h) in UNCHANGED923
            (x = sha(p)) == h || error("SHA-256 of $p is $x, expected $h (unchanged reference)")
        end
        say("unchanged references: 7 SHA-256 OK")
    catch e
        push!(fails, "unchanged references: $(emsg(e))")
    end
    try
        want = script_sha_line(; sha = sha)
        r = nc_log_status(read_nc(); want_sha = want); nc = r.status
        r.status === :OK ? say("neg_controls.out: $(r.msg)") : push!(fails, "neg_controls.out: $(r.msg)")
    catch e
        nc = :INVALID; push!(fails, "neg_controls.out: $(emsg(e))")
        x = nc_stop_check923(; read_nc = read_nc)                 # the shared SHA-only check (as bootstrap_fail923)
        x.stop && (nc = :STOP_REDESIGN; push!(fails, "neg_controls.out: $(x.msg)"))
    end
    if isempty(fails)
        try
            g = gates(); say("smoke gates GS-1..GS-7: PASS $(g)")
        catch e
            push!(fails, "smoke gates: $(emsg(e))")
        end
    end
    isempty(fails) && return (ok = true, gate = "", fails = fails)
    gate = nc === :STOP_REDESIGN ? "STOP_REDESIGN" : "INVALID"
    try
        for f in fails; say("E0 required check failed: $f"); end
        say("E0: MISS; stage3_gate: $gate")
    catch
    end
    return (ok = false, gate = gate, fails = fails)
end

# The 5-way gate in its priority order (spec §6.3).
function stage3_gate(; nc_status::Symbol, e0::Bool, gen0_zero_same::Int, gen0_zero_indep::Int, wins_same::Int, wins_indep::Int,
                     med_same::Float64, med_indep::Float64)
    nc_status === :STOP_REDESIGN && return (gate = "STOP_REDESIGN", hold_reason = "")
    e0 || return (gate = "INVALID", hold_reason = "")
    (gen0_zero_same > E1_LE || gen0_zero_indep > E1_LE) && return (gate = "HOLD_GEN0_COLLAPSE", hold_reason = "")
    (wins_same >= E2_WINS && wins_indep >= E2_WINS && med_same > 0 && med_indep > 0) && return (gate = "STAGE3_PASS", hold_reason = "")
    rs = String[]
    wins_same < E2_WINS && push!(rs, HOLD_REASONS[1])
    wins_indep < E2_WINS && push!(rs, HOLD_REASONS[2])
    med_same <= 0 && push!(rs, HOLD_REASONS[3])
    med_indep <= 0 && push!(rs, HOLD_REASONS[4])
    isempty(rs) && error("stage3_gate: HOLD without a reason")
    return (gate = "HOLD_NO_SELECTION", hold_reason = join(rs, ","))
end

# The consumed and reserved seeds of the repository (spec §1 / GS-7): S92-0/1/2 (evaluation, selection, test, child) and the unused
# main-line seeds; S92-3's evaluation and test seeds intersect none of them nor each other.
const CONSUMED_SEEDS = vcat(collect(920001:920024), collect(929001:929004), collect(921001:921024), collect(921101:921148),
                            collect(929101:929104), collect(922001:922024), collect(929201:929204), collect(1422001:1422024),
                            collect(1429201:1429204))
const UNUSED_MAIN_SEEDS = vcat(collect(1600:1617), collect(2860:2899))

function gate_gs7()
    good_sha = script_sha_line()
    good = ["# synthetic NC log (GS-7 only)"; good_sha; ["$id: REJECTED_AS_EXPECTED (gate=X, normal_control=PASS) :: synthetic" for id in NC_IDS923]]
    chk(nc_log_status(good; want_sha = good_sha).status === :OK, "GS-7: the synthetic valid NC log was rejected")
    stubgates() = (stub = true,)
    function rec(; read_nc = () -> good, read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha, gates = stubgates)
        io = IOBuffer(); say(x...) = println(io, string(x...))
        pc = try
            run_prechecks(say; read_nc = read_nc, read_lines = read_lines, read_text = read_text, sha = sha, gates = gates)
        catch e
            error("GS-7: run_prechecks threw $(emsg(e))")
        end
        return (pc, String(take!(io)))
    end
    pc0, _ = rec(); chk(pc0.ok, "GS-7: the valid prechecks failed: $(pc0.fails)")
    i1 = findfirst(==(good_sha), good)
    wrong = "script_sha256 run=$(repeat('0', 64)) nc=$(repeat('0', 64))"
    without(id) = [l for l in good if !startswith(l, id * ":")]
    line(id, st) = "$id: $st (gate=X, normal_control=PASS) :: synthetic"
    cases = [
        ("NC log missing", (read_nc = () -> throw(SystemError("opening file $(NC_PATH923)", 2)),)),
        ("NC log read I/O error", (read_nc = () -> throw(SystemError("opening file $(NC_PATH923)", 13)),)),
        ("script_sha256 missing", (read_nc = () -> [good[1:i1-1]; good[i1+1:end]],)),
        ("script_sha256 duplicate", (read_nc = () -> [good[1:i1]; good_sha; good[i1+1:end]],)),
        ("script_sha256 extra", (read_nc = () -> [good; wrong],)),
        ("script_sha256 mismatch", (read_nc = () -> [good[1:i1-1]; wrong; good[i1+1:end]],)),
        ("NC id missing (20 lines)", (read_nc = () -> without("NC-E4c"),)),
        ("NC id duplicate (22 lines)", (read_nc = () -> [good; line("NC-E2b", "REJECTED_AS_EXPECTED")],)),
        ("NC id unknown / extra", (read_nc = () -> [good; line("NC-E7a", "REJECTED_AS_EXPECTED")],)),
        ("NC wrong reason", (read_nc = () -> [without("NC-E3a"); line("NC-E3a", "WRONG_REASON")],)),
        ("NC normal control failed", (read_nc = () -> [without("NC-E5b"); line("NC-E5b", "NORMAL_CONTROL_FAIL")],)),
        ("NC malformed line", (read_nc = () -> [without("NC-E6c"); "NC-E6c REJECTED_AS_EXPECTED"],)),
        ("NC accepted under a wrong script_sha256", (read_nc = () -> [[l == good_sha ? wrong : l for l in without("NC-E1a")]; line("NC-E1a", "ACCEPTED_UNEXPECTEDLY")],)),
        ("freeze file missing", (read_lines = p -> throw(SystemError("opening file $p", 2)),)),
        ("freeze file malformed", (read_lines = p -> [read_lines_lab(p); ""],)),
        ("predictions unreadable", (read_text = p -> throw(SystemError("opening file $p", 13)),)),
        ("predictions field changed", (read_text = p -> replace(read_text_lab(p), "wins_total_ge = 18" => "wins_total_ge = 17"),)),
        ("spec SHA-256 mismatch", (sha = p -> p == FROZEN923[2][1] ? repeat('0', 64) : filesha(p),)),
        ("unchanged reference I/O error", (sha = p -> p == UNCHANGED923[3][1] ? throw(SystemError("opening file $p", 5)) : filesha(p),)),
        ("gate failure", (gates = () -> error("GS-2: synthetic gate failure"),)),
    ]
    for (tag, kw) in cases
        pc, txt = rec(; kw...)
        chk(!pc.ok && pc.gate == "INVALID" && occursin("E0: MISS", txt) && occursin("stage3_gate: INVALID", txt),
            "GS-7: case '$tag' not recorded as E0: MISS / stage3_gate: INVALID ($(pc.gate)): $txt")
    end
    acc = [without("NC-E4b"); line("NC-E4b", "ACCEPTED_UNEXPECTEDLY")]
    accm = [l for l in acc if !startswith(l, "NC-E2a:")]; push!(accm, "NC-E2a")            # + a malformed neighbour
    accd = [acc; line("NC-E1c", "REJECTED_AS_EXPECTED")]                                 # + a duplicate
    uncio(p) = any(u -> u[1] == p, UNCHANGED923) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    refio(p) = p in SCRIPTS923 ? filesha(p) : throw(SystemError("opening file $p", 5))
    stops = (("NC accepted", (read_nc = () -> acc,)), ("NC accepted + freeze missing", (read_nc = () -> acc, read_lines = p -> throw(SystemError("x", 2)))),
             ("NC accepted + malformed line", (read_nc = () -> accm,)), ("NC accepted + duplicate id", (read_nc = () -> accd,)),
             ("NC accepted + unchanged reference I/O error", (read_nc = () -> acc, sha = uncio)),
             ("NC accepted + every reference unreadable", (read_nc = () -> acc, sha = refio, read_lines = p -> throw(SystemError("opening file $p", 5)),
                                                           read_text = p -> throw(SystemError("opening file $p", 5)))),
             ("NC accepted + script SHA read error (the shared SHA-only check)", (read_nc = () -> acc, sha = p -> throw(SystemError("opening file $p", 5)))))
    for (tag, kw) in stops
        pc, txt = rec(; kw...)
        chk(!pc.ok && pc.gate == "STOP_REDESIGN" && occursin("E0: MISS", txt) && occursin("stage3_gate: STOP_REDESIGN", txt),
            "GS-7: case '$tag' not recorded as STOP_REDESIGN: $txt")
    end
    # real CLI start from an isolated copy lacking the adapter: the bootstrap guard records both verdicts, no evaluation, exit 0
    iso = mktempdir("/tmp"; cleanup = false)
    isrc = joinpath(iso, "experiments", "s92_3_multigen_topo"); mkpath(isrc)
    cp(@__FILE__, joinpath(isrc, "s92_3_run.jl"))
    chk(!isfile(joinpath(iso, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl")), "GS-7: the isolated copy has the adapter")
    cmd = `$(Base.julia_cmd()) --project=$(LAB923) $(joinpath(isrc, "s92_3_run.jl")) run`
    cout = IOBuffer()
    pr = run(pipeline(ignorestatus(cmd); stdout = cout, stderr = cout))
    ctxt = String(take!(cout)); f = joinpath(isrc, "out", "s92_3.out")
    ftxt = isfile(f) ? read(f, String) : ""
    for (w, t) in (("stdout", ctxt), ("out/s92_3.out", ftxt))
        chk(occursin("E0: MISS", t) && occursin("stage3_gate: INVALID", t) && occursin("bootstrap:", t),
            "GS-7: isolated CLI: $w lacks E0: MISS / stage3_gate: INVALID: $t")
        chk(!occursin("lineage runs", t) && !occursin("frozen92_3: OK", t), "GS-7: isolated CLI: $w shows an evaluation start: $t")
    end
    chk(pr.exitcode == 0, "GS-7: isolated CLI exit code $(pr.exitcode)")
    # isolated CLI starts lacking the adapter, with (i) a confirmed NC acceptance under the current script_sha256 (STOP_REDESIGN),
    # (ii) the same under a wrong script_sha256 (INVALID), (iii) out/s92_3.out an empty directory (the write fails: noted on stdout)
    function isocli(; nc = nothing, outdir = false)
        d = mktempdir("/tmp"; cleanup = false); src = joinpath(d, "experiments", "s92_3_multigen_topo"); mkpath(joinpath(src, "out"))
        cp(@__FILE__, joinpath(src, "s92_3_run.jl")); cp(joinpath(S923, "neg_controls.jl"), joinpath(src, "neg_controls.jl"))
        nc === nothing || write(joinpath(src, "out", "neg_controls.out"), join(nc, "\n") * "\n")
        outdir && mkpath(joinpath(src, "out", "s92_3.out"))
        o = IOBuffer(); p = run(pipeline(ignorestatus(`$(Base.julia_cmd()) --project=$(LAB923) $(joinpath(src, "s92_3_run.jl")) run`); stdout = o, stderr = o))
        fo = joinpath(src, "out", "s92_3.out")
        return (code = p.exitcode, out = String(take!(o)), file = isfile(fo) ? read(fo, String) : "")
    end
    ci = isocli(; nc = acc)
    for (w, t) in (("stdout", ci.out), ("out/s92_3.out", ci.file))
        chk(occursin("E0: MISS", t) && occursin("stage3_gate: STOP_REDESIGN", t) && !occursin("stage3_gate: INVALID", t) && occursin("bootstrap:", t) &&
            occursin("NC-E4b", t) && !occursin("lineage runs", t), "GS-7: isolated CLI + NC accepted: $w lacks STOP_REDESIGN: $t")
    end
    cw = isocli(; nc = [l == good_sha ? wrong : l for l in acc])
    chk(cw.code == 0 && occursin("stage3_gate: INVALID", cw.out) && occursin("stage3_gate: INVALID", cw.file) && !occursin("STOP_REDESIGN", cw.out * cw.file),
        "GS-7: isolated CLI + NC accepted under a wrong script_sha256: $(cw.code) $(cw.out)")
    cf = isocli(; outdir = true)
    chk(cf.code == 0 && occursin("s92_3.out write failed", cf.out) && occursin("E0: MISS", cf.out) && occursin("stage3_gate: INVALID", cf.out) && cf.file == "",
        "GS-7: isolated CLI with an unwritable out/s92_3.out: $(cf.code) $(cf.out)")
    chk(ci.code == 0, "GS-7: isolated CLI + NC accepted exit code $(ci.code)")
    # main_run under a reference I/O error: E0: MISS / INVALID written, no evaluation, no throw
    badsha(p) = any(u -> u[1] == p, UNCHANGED923) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    tmp = tempname()
    mr = try
        main_run(; outpath = tmp, echo = false, sha = badsha, gates = () -> error("GS-7: the gates must not be reached"))
    catch e
        error("GS-7: main_run threw $(emsg(e))")
    end
    txtr = read(tmp, String)             # the temporary file is left to the OS (no deletion)
    chk(mr === false && !EVAL_ALLOWED[] && occursin("E0: MISS", txtr) && occursin("stage3_gate: INVALID", txtr), "GS-7: main_run under a reference I/O error: $mr, $txtr")
    # main_run under a reference I/O error + a confirmed NC acceptance: STOP_REDESIGN; and an unwritable out file: noted, no throw
    tmp2 = tempname()
    m2 = try
        main_run(; outpath = tmp2, echo = false, sha = badsha, read_nc = () -> acc, gates = () -> error("GS-7: the gates must not be reached"))
    catch e
        error("GS-7: main_run threw $(emsg(e))")
    end
    t2 = read(tmp2, String)
    chk(m2 === false && !EVAL_ALLOWED[] && occursin("E0: MISS; stage3_gate: STOP_REDESIGN", t2), "GS-7: main_run reference I/O error + NC accepted: $m2, $t2")
    fb = IOBuffer(); dout = mktempdir("/tmp"; cleanup = false)          # outpath is a directory: the write fails
    m3 = try
        main_run(; outpath = dout, echo = false, fallback = fb, sha = badsha, gates = () -> error("GS-7: the gates must not be reached"))
    catch e
        error("GS-7: main_run threw on an unwritable out file: $(emsg(e))")
    end
    t3 = String(take!(fb))
    chk(m3 === false && !EVAL_ALLOWED[] && occursin("s92_3.out write failed", t3) && occursin("E0: MISS; stage3_gate: INVALID", t3),
        "GS-7: main_run with an unwritable out file: $m3, $t3")
    # check_seed: the evaluation seeds refused outside run
    chk(throws_prefix(() -> check_seed(923001), "seed 923001") && throws_prefix(() -> run_lineage(923013, ARM_IM; G = 1), "seed 923013"), "GS-7: check_seed")
    # seeds: evaluation, test, consumed, unused main line: pairwise disjoint
    sets = [("evaluation", collect(EVAL_SEEDS)), ("test", collect(TEST_SEEDS923)), ("consumed S92-0/1/2", CONSUMED_SEEDS), ("unused main", UNUSED_MAIN_SEEDS)]
    for i in eachindex(sets), j in i+1:length(sets)
        chk(isempty(intersect(sets[i][2], sets[j][2])), "GS-7: seeds $(sets[i][1]) and $(sets[j][1]) intersect")
    end
    chk(length(EVAL_SEEDS) == 24 && REP_SEEDS ⊆ EVAL_SEEDS && FOUNDER_SEED in TEST_SEEDS923, "GS-7: seed counts")
    # NA (zero denominators) and isfinite
    chk(ratio(3, 0) === nothing && fmtv(nothing) == "NA" && fmtv(ratio(1, 4)) == "0.25" && throws_prefix(() -> fmtv(NaN), "NONFINITE") &&
        throws_prefix(() -> fmtv(Inf), "NONFINITE") && throws_prefix(() -> fsum([1.0, -Inf]), "NONFINITE"), "GS-7: NA / isfinite")
    chk(jaccard(EMPTY0, EMPTY0) == 1.0 && jaccard([(9, 9)], EMPTY0) == 0.0, "GS-7: Jaccard of empty sets")
    # the 5-way gate in its priority order
    base = (nc_status = :OK, e0 = true, gen0_zero_same = 2, gen0_zero_indep = 3, wins_same = 11, wins_indep = 10, med_same = 2.0, med_indep = 0.5)
    g(; kw...) = stage3_gate(; merge(base, values(kw))...)
    chk(g(; nc_status = :STOP_REDESIGN, e0 = false, gen0_zero_same = 9).gate == "STOP_REDESIGN", "GS-7: gate priority 1")
    chk(g(; e0 = false, gen0_zero_same = 9).gate == "INVALID", "GS-7: gate priority 2")
    chk(g(; gen0_zero_indep = 6).gate == "HOLD_GEN0_COLLAPSE" && g(; gen0_zero_same = 6, wins_same = 0).gate == "HOLD_GEN0_COLLAPSE", "GS-7: gate priority 3")
    chk(g().gate == "STAGE3_PASS" && g(; gen0_zero_same = 5, gen0_zero_indep = 5).gate == "STAGE3_PASS", "GS-7: gate priority 4")
    h = [g(; wins_same = 9), g(; wins_indep = 9), g(; med_same = 0.0), g(; med_indep = -1.0), g(; wins_same = 3, med_indep = 0.0)]
    chk(all(x -> x.gate == "HOLD_NO_SELECTION", h) && [x.hold_reason for x in h] ==
        [HOLD_REASONS[1], HOLD_REASONS[2], HOLD_REASONS[3], HOLD_REASONS[4], "$(HOLD_REASONS[1]),$(HOLD_REASONS[4])"], "GS-7: gate priority 5 / hold_reason")
    return (invalid_cases = length(cases) + 1, stop_redesign_cases = length(stops) + 1, cli_exit = (pr.exitcode, ci.code, cw.code, cf.code),
            write_fail_cases = 2, gate_cases = 6 + length(h))
end

# ================================================================ metrics (spec §6.1)
g6(x) = @sprintf("%.6g", x)
ratio(a, b) = b == 0 ? nothing : a / b
function fmtv(x)
    x === nothing && return "NA"
    xf = Float64(x); isfinite(xf) || error("NONFINITE: output value $x")
    return g6(xf)
end
function fsum(v)
    s = 0.0
    for x in v
        xf = Float64(x); isfinite(xf) || error("NONFINITE: metric term $x")
        s = s + xf
    end
    isfinite(s) || error("NONFINITE: metric sum")
    return s
end
fmean(v) = isempty(v) ? nothing : fsum(v) / length(v)
function quant(v, p)
    isempty(v) && return nothing
    s = sort(Float64.(v)); n = length(s)
    h = (n - 1) * p + 1; lo = floor(Int, h); hi = min(lo + 1, n)
    return s[lo] + (h - lo) * (s[hi] - s[lo])
end
dist(v) = isempty(v) ? "NA" : "mean=$(fmtv(fmean(v))) median=$(fmtv(quant(v, 0.5))) IQR=[$(fmtv(quant(v, 0.25))),$(fmtv(quant(v, 0.75)))] min=$(fmtv(minimum(v))) max=$(fmtv(maximum(v)))"
function lineage_block_line(rs)
    n = length(rs); cum = [r.cum_spores for r in rs]
    ext = count(r -> r.extinct, rs)
    fe = Dict{Int,Int}(); for r in rs; r.extinct && (fe[r.extinct_at] = get(fe, r.extinct_at, 0) + 1); end
    la = [r.L_active for r in rs if r.L_active !== nothing]
    sat = [count(b -> b >= 4 * r.npop, r.bank_g) / r.G for r in rs]
    return "n=$n cum_spores total=$(sum(cum; init = 0)) $(dist(cum)) zero_cost_spores=$(sum((r.zero_cost for r in rs); init = 0)) " *
           "extinct=$ext/$n rate=$(fmtv(ratio(ext, n))) first_extinct_gen=$(sort(collect(fe))) " *
           "alive_steps_total=$(sum((r.steps_total for r in rs); init = 0)) truncated_alive=$(sum((sum(r.trunc_g) for r in rs); init = 0)) " *
           "physically_dead=$(sum((sum(r.dead_g) for r in rs); init = 0)) L_growth $(dist([r.L_growth for r in rs])) " *
           "log1p_cum $(dist([r.log1p_cum for r in rs])) L_growth_active $(dist(la)) (NA lineages $(n - length(la))) " *
           "port_boundary_deferred=$(sum((sum(r.deferred_g) for r in rs); init = 0)) bank_saturation_rate $(dist(sat)) " *
           "ext_capital_ledger_ok=$(count(ledger_ok, rs))/$n germinated_total=$(sum((r.germinated_total for r in rs); init = 0))"
end
function gen_topology_line(rs, k)
    gss = [r.gens[k] for r in rs if length(r.gens) >= k]
    ws = [w for gs in gss for w in gs.wires]; inds = [x for gs in gss for x in gs.inds]; bank = [b for gs in gss for b in gs.bank]
    tot = sum((length(w) for w in ws); init = 0)
    comp = [sum((getfield(wire_comp(w), f) for w in ws); init = 0) for f in (:CC, :CM, :RM, :RC, :MC, :MM)]
    fr = join(["$(n)=$(fmtv(ratio(c, tot)))" for (n, c) in zip(("CC", "CM", "RM", "RC", "MC", "MM"), comp)], ",")
    uq = [length(unique(gs.wires)) for gs in gss if gs.N > 0]
    shares = Float64[]
    for gs in gss
        isempty(gs.bank) && continue
        c = Dict{Int,Int}(); for b in gs.bank; c[b.parent_slot] = get(c, b.parent_slot, 0) + 1; end
        push!(shares, maximum(values(c)) / length(gs.bank))
    end
    js = Float64[]; ee = 0
    for gs in gss, (j, s) in enumerate(gs.src)
        s === nothing && continue
        jj = jaccard(s.parent_wires, gs.wires[j]); push!(js, jj)
        (isempty(s.parent_wires) && isempty(gs.wires[j])) && (ee += 1)
    end
    return "g=$(k-1) N=$(sum((gs.N for gs in gss); init = 0)) paid_spores=$(sum((x.paid for x in inds); init = 0)) bank_mean=$(fmtv(fmean([length(gs.bank) for gs in gss]))) " *
           "max_parent_share $(dist(shares)) edges_mean=$(fmtv(fmean(length.(ws)))) copy_cost_mean=$(fmtv(fmean([b.charged_cost for b in bank]))) " *
           "kc_paid_mean=$(fmtv(fmean([x.kc for x in inds]))) comp[$fr] unique_wiresets $(dist(uq)) " *
           "jaccard_parent_child(G1..G7) n=$(length(js)) $(dist(js)) empty_empty=$ee"
end
# germinated individuals of generation k: N (the Gen 0 founders included) and the spore germinations (G1..)
gen_counts(rs, k) = (N = sum((r.gens[k].N for r in rs if length(r.gens) >= k); init = 0),
                     germ = sum((count(!isnothing, r.gens[k].src) for r in rs if length(r.gens) >= k); init = 0))
# edge count n of the germinated spore -> (germinations, coincident with the spore's wires)
function replacement_counts(rs)
    c = Dict{Int,Tuple{Int,Int}}()
    for r in rs, gs in r.gens, (j, s) in enumerate(gs.src)
        s === nothing && continue
        n = length(s.spore_wires); a, b = get(c, n, (0, 0))
        c[n] = (a + 1, b + (gs.wires[j] == s.spore_wires ? 1 : 0))
    end
    return c
end
function replacement_line(c::Dict{Int,Tuple{Int,Int}})
    isempty(c) && return "none (no germination)"
    return join(["n=$n germ=$a coincident=$b coincident_rate=$(fmtv(ratio(b, a))) replaced_rate=$(fmtv(ratio(a - b, a)))" for (n, (a, b)) in sort(collect(c))], "; ")
end
# Per arm / block lines, the per-generation topology, the pair comparisons; returns the values E1-E3 read. R: (arm, seed) -> result.
# The per-generation and per-edge-count lines are given for same_env, indep_env and total; the germinations and the edge-count
# denominators are checked to add up (same_env + indep_env == total, SUMMARY-BLOCK on a mismatch).
function summarize(say, R, same::Vector{Int}, indep::Vector{Int}, G::Int)
    blocks = (("same_env", same), ("indep_env", indep), ("total", vcat(same, indep)))
    say("\n# per arm and block (spec §6.1 1-5)")
    for a in ARMS, (bn, ss) in blocks
        say("$(rpad(a.name, 16)) $(rpad(bn, 9)) $(lineage_block_line([R[(a.name, s)] for s in ss]))")
    end
    say("\n# per generation, per arm and block same_env / indep_env / total (spec §6.1 5-6)")
    for a in ARMS
        rb = [(bn, [R[(a.name, s)] for s in ss]) for (bn, ss) in blocks]
        for k in 1:G
            cs = [gen_counts(rs, k) for (_, rs) in rb]
            chk(cs[1].N + cs[2].N == cs[3].N && cs[1].germ + cs[2].germ == cs[3].germ,
                "SUMMARY-BLOCK: $(a.name) g=$(k-1) N / germinations same_env + indep_env != total ($(cs))")
            for ((bn, rs), c) in zip(rb, cs); say("$(rpad(a.name, 16)) $(rpad(bn, 9)) $(gen_topology_line(rs, k)) germinated=$(c.germ)"); end
        end
        rc = [replacement_counts(rs) for (_, rs) in rb]
        for n in sort(collect(union(keys(rc[1]), keys(rc[2]), keys(rc[3]))))
            x, y, z = (get(r, n, (0, 0)) for r in rc)
            chk(x[1] + y[1] == z[1] && x[2] + y[2] == z[2], "SUMMARY-BLOCK: $(a.name) edge count n=$n same_env $x + indep_env $y != total $z")
        end
        for ((bn, rs), r) in zip(rb, rc)
            ng = sum((gen_counts(rs, k).germ for k in 1:G); init = 0)
            chk(sum((v[1] for v in values(r)); init = 0) == ng, "SUMMARY-BLOCK: $(a.name) $bn edge-count denominators != germinations $ng")
            say("$(rpad(a.name, 16)) $(rpad(bn, 9)) replacement by edge count (G1..): $(replacement_line(r))")
        end
    end
    say("\n# per lineage (arm seed block cum_spores zero_cost spores_g N_g bank_g extinct_at L_growth ext_capital germinated)")
    for a in ARMS, s in vcat(same, indep)
        r = R[(a.name, s)]
        say("  $(a.name) $s $(r.block) $(r.cum_spores) $(r.zero_cost) $(r.spores_g) $(r.N_g) $(r.bank_g) $(r.extinct_at) $(fmtv(r.L_growth)) $(fmtv(r.ext_capital)) $(r.germinated_total)")
    end
    dif(a, b, ss) = [R[(a.name, s)].cum_spores - R[(b.name, s)].cum_spores for s in ss]
    say("\n# pair comparisons (same seed; ties are not wins)")
    out = Dict{Symbol,Any}()
    for (tag, a, b) in (("primary", ARM_IM, ARM_NIM), ("secondary_1", ARM_INOM, ARM_NINOM), ("secondary_2", ARM_IM, ARM_INOM))
        for (bn, ss) in blocks
            d = dif(a, b, ss); w = count(>(0), d); md = quant(d, 0.5)
            say("$tag $(a.name) - $(b.name) $bn: diffs $(d) wins=$w/$(length(d)) ties=$(count(==(0), d)) median=$(fmtv(md))")
            out[Symbol(tag, "_", bn)] = (wins = w, med = md === nothing ? 0.0 : md, n = length(d))
        end
    end
    ed(a, s) = (gs = R[(a.name, s)].gens[G]; gs.N == 0 ? nothing : fsum(length.(gs.wires)) / gs.N)
    fe = [(s, ed(ARM_IM, s), ed(ARM_INOM, s)) for s in vcat(same, indep)]
    say("secondary_2 final-generation mean edges (seed IM INOM diff): " *
        join(["$s $(fmtv(x)) $(fmtv(y)) $(x === nothing || y === nothing ? "NA" : fmtv(x - y))" for (s, x, y) in fe], "; "))
    g0z(ss) = count(s -> R[(ARM_IM.name, s)].bank_g[1] == 0, ss)
    return (gen0_zero_same = g0z(same), gen0_zero_indep = g0z(indep), p = out)
end

# The precheck readers (pckw), echo and fallback are for GS-7 only; production calls main_run() with the defaults. Every write of
# out/s92_3.out goes through write_out923 (a failed write: the note and the verdict on stdout, no throw; the CLI exits 0).
function main_run(; outpath::AbstractString = joinpath(OUT923, "s92_3.out"), echo::Bool = true, fallback::IO = stdout, pckw...)
    io = IOBuffer()
    say(x...) = (s = string(x...); echo && (println(s); flush(stdout)); println(io, s))
    t0 = time()
    say("S92-3 run (spec r2). phenomenal_claim = :not_certified; nthreads $(Threads.nthreads())")
    pc = run_prechecks(say; pckw...)
    if !pc.ok
        write_out923(outpath, String(take!(io)); io = fallback); return false
    end
    fp = founder_patch()
    say("FOUNDER_PATCH: seed $FOUNDER_SEED step $(fp.emitted_step) sites $(fp.sites) cell_rel $(fp.cell_rel) founder_patch_sha256 $(fp.sha)")
    EVAL_ALLOWED[] = true
    one(j) = try
        r = run_lineage(j[2], j[1]); r.finite || error("NONFINITE: a non-finite value in $(j[1].name) $(j[2])")
        ledger_ok(r) || error("LEDGER: ext_capital $(r.ext_capital) != $(r.germinated_total) x 300.0")
        (valid = true, r = r, msg = "")
    catch e
        (valid = false, r = nothing, msg = emsg(e))
    end
    jobs = [(a, s) for s in EVAL_SEEDS for a in ARMS]
    length(jobs) == 96 || error("run: $(length(jobs)) jobs")
    say("96 lineage runs (24 seeds x 4 arms, G = $G_GENS, T_GEN = $T_GEN, N_POP = $N_POP) started")
    res = [o[2] for o in tmap_try923(one, jobs)]
    say(@sprintf("threaded lineage runs done (%.1f s)", time() - t0))
    repj = [(a, s) for s in REP_SEEDS for a in ARMS]
    rer = reverse([one(j) for j in reverse(repj)])
    say(@sprintf("single-thread reverse-order rerun of the 16 representative runs done (%.1f s)", time() - t0))
    nvalid = count(x -> x.valid, res)
    idx = Dict((j[1].name, j[2]) => i for (i, j) in enumerate(jobs))
    ndet = count(k -> (x = res[idx[(repj[k][1].name, repj[k][2])]]; y = rer[k];
                       x.valid && y.valid && x.r.digest == y.r.digest && x.r.records_digest == y.r.records_digest && x.r.gen0_digest == y.r.gen0_digest),
                 eachindex(repj))
    say("\n# E0 checks")
    for (j, x) in zip(jobs, res); x.valid || say("  invalid: $(j[1].name) $(j[2]) :: $(x.msg)"); end
    if nvalid < 96
        say("lineage runs valid & finite & ledger $(nvalid)/96; determinism $(ndet)/16")
        say("E0: MISS (invalid lineage runs); E1-E3 not computed; stage3_gate: INVALID")
        write_out923(outpath, String(take!(io)); io = fallback); return false
    end
    R = Dict((x.r.arm, x.r.seed) => x.r for x in res)
    g0ok = count(s -> length(unique([R[(a.name, s)].gen0_digest for a in ARMS])) == 1 &&
                      R[(ARM_IM.name, s)].gen0_digest == gen0_digest_of(fp.sha, [gen0_wires(s, k) for k in 1:N_POP]), EVAL_SEEDS)
    nled = count(x -> ledger_ok(x.r), res)
    say("lineage runs valid & finite $(nvalid)/96; external capital ledger $(nled)/96; Gen 0 4-arm digest match $(g0ok)/24; " *
        "determinism (threaded vs single-thread reverse, representative 16/96) $(ndet)/16")
    e0 = nvalid == 96 && nled == 96 && g0ok == 24 && ndet == 16
    sm = try
        summarize(say, R, collect(SAME_SEEDS), collect(INDEP_SEEDS), G_GENS)
    catch e
        say("summary failed: $(emsg(e))"); say("E0: MISS (non-finite or undecidable output); stage3_gate: INVALID")
        write_out923(outpath, String(take!(io)); io = fallback); return false
    end
    p = sm.p
    ps, pq, pt = p[:primary_same_env], p[:primary_indep_env], p[:secondary_1_total]
    e1 = sm.gen0_zero_same <= E1_LE && sm.gen0_zero_indep <= E1_LE
    e2 = ps.wins >= E2_WINS && pq.wins >= E2_WINS && ps.med > 0 && pq.med > 0
    e3 = pt.wins >= E3_WINS && pt.med > 0
    say("\n# predictions (frozen r2)")
    say("E0: $(e0 ? "HIT" : "MISS") (GS-1..GS-7 PASS, NC-E1a..NC-E6d 21 rejected, lineage runs $(nvalid)/96 valid & finite, ledger $(nled)/96, " *
        "Gen 0 match $(g0ok)/24, representative determinism $(ndet)/16 [16/96 rerun])")
    say("E1: $(e1 ? "HIT" : "MISS") (INHERIT_MUT Gen 0 zero-spore lineages same_env $(sm.gen0_zero_same)/12 <= $E1_LE, indep_env $(sm.gen0_zero_indep)/12 <= $E1_LE)")
    say("E2: $(e2 ? "HIT" : "MISS") (INHERIT_MUT vs NO_INHERIT_MUT wins same_env $(ps.wins)/12 >= $E2_WINS median $(fmtv(ps.med)) > 0, " *
        "indep_env $(pq.wins)/12 >= $E2_WINS median $(fmtv(pq.med)) > 0)")
    say("E3: $(e3 ? "HIT" : "MISS") (INHERIT_NOMUT vs NO_INHERIT_NOMUT wins $(pt.wins)/24 >= $E3_WINS, median $(fmtv(pt.med)) > 0; not part of the gate)")
    gt = stage3_gate(; nc_status = :OK, e0 = e0, gen0_zero_same = sm.gen0_zero_same, gen0_zero_indep = sm.gen0_zero_indep,
                     wins_same = ps.wins, wins_indep = pq.wins, med_same = ps.med, med_indep = pq.med)
    say("stage3_gate: $(gt.gate)$(isempty(gt.hold_reason) ? "" : " hold_reason=$(gt.hold_reason)")")
    say("zero_cost_spores (all runs): $(sum(R[k].zero_cost for k in keys(R)))")
    say("\n# lineage digests (arm seed digest records_digest gen0_digest)")
    for (j, x) in zip(jobs, res); say("$(j[1].name) $(j[2]) $(x.r.digest) $(x.r.records_digest) $(x.r.gen0_digest)"); end
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t0, Threads.nthreads()))
    write_out923(outpath, String(take!(io)); io = fallback)
    return true
end

function main_smoke()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    frozen92_3()
    say("S92-3 smoke (spec r2, test seeds 929301..929304 only, G = $G_SMOKE, T_GEN = $T_GEN, N_POP = $N_POP). phenomenal_claim = :not_certified")
    say("frozen92_3: OK (freeze-s92-3.txt 2 lines, 2 frozen + 7 unchanged SHA-256, every predictions.toml field)")
    t = time()
    fp = founder_patch()
    say("FOUNDER_PATCH: seed $FOUNDER_SEED step $(fp.emitted_step) sites $(fp.sites) cell_rel $(fp.cell_rel) cell_B $(fp.cell_B) founder_patch_sha256 $(fp.sha)")
    sb = smoke_batch()
    say(@sprintf("smoke batch: %d lineage runs, %d living individual steps, %.1f s wall (nthreads %d, dynamic queue)", length(sb.rs), sb.steps, sb.wall, sb.nthreads))
    failed = String[]; res = Dict{String,Any}()
    for (name, f) in (("GS-1", gate_gs1), ("GS-2", gate_gs2), ("GS-3", gate_gs3), ("GS-4", gate_gs4), ("GS-5", gate_gs5), ("GS-6", gate_gs6), ("GS-7", gate_gs7))
        t1 = time()
        try
            x = f(); res[name] = x; say("$name PASS $(x) ($(@sprintf("%.1f", time() - t1)) s)")
        catch e
            push!(failed, name); say("$name FAIL :: $(emsg(e))")
        end
    end
    say("smoke lineages (arm seed cum_spores zero_cost spores_g N_g bank_g extinct_at steps digest):")
    for r in sb.rs
        say("  $(r.arm) $(r.seed) $(r.cum_spores) $(r.zero_cost) $(r.spores_g) $(r.N_g) $(r.bank_g) $(r.extinct_at) $(r.steps_total) $(r.digest)")
    end
    if haskey(res, "GS-6")
        x = res["GS-6"]
        say(@sprintf("speed: -t %d %.0f individual steps/s (%.1f s wall); -t 1 %.0f individual steps/s (%.1f s)", x.nthreads, x.rate_t12, x.wall_t12, x.rate_t1, x.wall_t1))
        say(@sprintf("estimate for run: %.0f living individual steps per lineage-generation (smoke G = %d); 96 runs x G = %d -> %.3g steps; threaded %.0f s + 16 reverse single-thread reruns %.0f s = %.0f s (%.1f min) + prechecks (this smoke) %.0f s",
                     x.per_lineage_gen, G_SMOKE, G_GENS, x.est_steps, x.est_main_s, x.est_rep_s, x.est_main_s + x.est_rep_s,
                     (x.est_main_s + x.est_rep_s) / 60, time() - t))
        say("  (the estimate scales the smoke's steps per lineage-generation; later generations with fuller populations run more steps)")
    end
    # the summary code path on the smoke lineages (test seeds; code path check only, no prediction is evaluated)
    try
        R = Dict((r.arm, r.seed) => r for r in sb.rs)
        sio = IOBuffer(); ssay(x...) = println(sio, string(x...))
        summarize(ssay, R, [929301, 929302], [929303, 929304], G_SMOKE)
        say("summary dry run (test seeds, G = $G_SMOKE; code path check only, not an evaluation): OK, $(count(==('\n'), String(take!(sio)))) lines, all values finite")
    catch e
        push!(failed, "summary"); say("summary dry run FAIL :: $(emsg(e))")
    end
    say(script_sha_line())
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t, Threads.nthreads()))
    say(isempty(failed) ? "smoke: GS-1..GS-7 PASS" : "smoke: FAIL $(failed)")
    write(joinpath(OUT923, "smoke.out"), take!(io))
    isempty(failed) || error("smoke failed: $(failed)")
end

# The -t 1 side of GS-6 (called by gate_gs6 as a subprocess): the smoke batch sequentially, in reverse job order; digests to stdout.
function main_smoke_t1()
    Threads.nthreads() == 1 || error("smoke_t1: nthreads $(Threads.nthreads()) != 1")
    founder_patch()
    t = time()
    rs = reverse([run_lineage(j[2], j[1]; G = G_SMOKE) for j in reverse(smoke_jobs())])
    dt = time() - t
    println("NTHREADS $(Threads.nthreads())")
    for r in rs; println(dig_line(r)); end
    println("STEPS $(sum(r.steps_total for r in rs))")
    println("SECONDS $dt")
end

if abspath(PROGRAM_FILE) == @__FILE__
    mode = isempty(ARGS) ? "smoke" : ARGS[1]
    if mode == "smoke"
        main_smoke()
    elseif mode == "smoke_t1"
        main_smoke_t1()
    elseif mode == "run"
        main_run()
        exit(0)            # the verdict (including E0: MISS / INVALID) is in out/s92_3.out
    else
        error("usage: s92_3_run.jl [smoke|run]")
    end
end
