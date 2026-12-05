# S92-5 run (discussion/specs/S92-5-draft-depl-intero.md r2; predictions frozen in predictions.toml / experiments/freeze-s92-5.txt).
# Stage 5: de novo evolution under depletion stress x interoceptive wiring. 4 arms INTERO_LIVE_MUT / INTERO_OFF_MUT /
# INTERO_YOKED_MUT / INTERO_LIVE_NOMUT, G = 32, T_GEN = 1000, N_POP = 12, p_mut = 0.40, under the 3-phase drive of (seed, g)
# (supply env_stat -> 400-step env_depl -> recovery env_stat; t_depl_start 250..450), shared by every arm and re-evaluation condition.
# The circuit has 14 fixed nodes: newborn(false)'s r1..r8, c1, c2, m1, m2, the body receptor rb (13: kind R, feat -1, read through
# step_s91b!'s body_flag) and the division motor md (14: kind M, theta 1, patch 5: never a patch act, never a candidate). Gen 0 is
# standing_22 from U_48 (no rb / md edge) shared by the 4 arms; the mutation ADD opens U_65 (src 1..13 x dst {c1, c2, m1, m2, md}).
# body_flag (B-1): min_B_pre < 0.65 over the live cells at the step head, before the matter step and step_s91b! (bf_source :self_live),
# false (:off_zero) or the conditionally independent donor sequence (:yoked_donor, pre-generated per (seed, g, slot) by ORACLE_BODY
# donors with their own keys, read through the circular offset yoked_off). The division gate: may_divide = !circuit.active[md] (:normal),
# true (:forced_div), false (:no_div), !nw_no_rb[md] (:md_rb_off, the counterfactual rb ~> md cut), !(min_B_pre < 0.65) (donors only).
# Upkeep: KC (nk_active + n_md) in every arm and condition (md in-edges never hold q / sg: no double count).
# Every settlement: the unified C_req = (n, n + 1) / (65,) precheck before the one mutation draw and the independent 9-item 2400-bit gate
# verify_spore_settlement_s92_5!; every germination: SporeRegistry per (seed, arm) and _build_and_verify_germinated_life.
# Re-evaluation (spec §3.3): W_live_final (INTERO_LIVE_MUT g_final dominant wiring) under the 8 main conditions and W_nomut_final under
# REEVAL_NOMUT_REF, at g = 32, NOMUT, N_REEVAL = 12, keys reeval_noise / reeval_tabl.
# smoke: frozen92_5 + GS-1..GS-7 on the test seeds 929501..929504 only (G = 4, re-evaluation of g_final = 3; -t 12 in process vs a real
# -t 1 subprocess in reverse order); out/smoke.out and out/smoke.fingerprint are written after every gate passed.
# run: run_prechecks (frozen92_5, the 12 unchanged references, out/neg_controls.out, GS-1..GS-5 and GS-7 every time, GS-6 reused only
# under an exactly matching out/smoke.fingerprint; every read inside try), the donor sequences, 64 lineage runs, 144 re-evaluations, the
# reverse-order single-thread rerun of the representative seeds 925001, 925002 (8/64 lineages, 18/144 re-evaluations), E0-E3d and the
# 6-way stage5_gate to out/s92_5.out. run is not executed before the independent I-R ACCEPT; evaluation seeds are driven by run only.
# Engine: core/one_life.jl's _live copied from its source text with LabCore.step_s91b! (the S91b draw hook, body_flag, explore) and
# step!(w, (), Ctl(may_divide = _ -> hx.allow_div)); insertions: read-only meters, the step-head body flag, the KC count nk_active + n_md
# and the division gate; no in-place optimization. core/, rust/, formal/ and earlier experiments are not changed.
# Negative-control flags (Inj925) default to off; production never sets them. phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 12 experiments/s92_5_depl_intero/s92_5_run.jl [smoke|run]

using SHA
using Printf
using TOML

const S925 = @__DIR__
const LAB925 = normpath(joinpath(S925, "..", ".."))
const OUT925 = joinpath(S925, "out")
# bootstrap guard: a load failure of the unchanged references read at top level (the adapter include, core/one_life.jl, the out/
# directory) or any uncaught error of run is recorded under run as E0: MISS before (or instead of) any evaluation, then exit 0. Even then
# out/neg_controls.out is read (inside try, SHA only): a confirmed unexpected acceptance of a required id under the current script_sha256
# gives stage5_gate: STOP_REDESIGN (priority 1), anything else INVALID. A failed write of out/s92_5.out is noted on stdout with the verdict.
const RUN_MODE925 = abspath(PROGRAM_FILE) == abspath(@__FILE__) && !isempty(ARGS) && ARGS[1] == "run"
const NC_IDS925 = ["NC-E1a", "NC-E1b_bal", "NC-E1b_port", "NC-E1c", "NC-E2a", "NC-E2b", "NC-E2c", "NC-E3a", "NC-E3b",
                   "NC-E4a", "NC-E4b", "NC-E4c", "NC-E4d", "NC-E4e", "NC-E5a", "NC-E5b", "NC-E5c", "NC-E6a", "NC-E6b", "NC-E6c", "NC-E6d",
                   "NC-I1", "NC-I2", "NC-I3", "NC-I4", "NC-I5", "NC-I6", "NC-I7", "NC-I8", "NC-I9", "NC-I10", "NC-I11"]
const SCRIPTS925 = ("experiments/s92_5_depl_intero/s92_5_run.jl", "experiments/s92_5_depl_intero/neg_controls.jl")
const NC_PATH925 = joinpath(OUT925, "neg_controls.out")
script_sha_line925() = "script_sha256 run=$(bytes2hex(open(sha256, joinpath(LAB925, SCRIPTS925[1])))) nc=$(bytes2hex(open(sha256, joinpath(LAB925, SCRIPTS925[2]))))"
# The required ids recorded ACCEPTED_UNEXPECTEDLY, read only when the log has exactly 1 script_sha256 line equal to want_sha.
function nc_accepted925(ls::Vector{String}; want_sha::String)
    sh = [l for l in ls if startswith(l, "script_sha256")]
    (length(sh) == 1 && sh[1] == want_sha) || return String[]
    acc = String[]
    for l in ls
        startswith(l, "NC-") || continue
        i = findfirst(':', l); i === nothing && continue
        id = String(l[1:i-1]); t = split(l[i+1:end])
        (!isempty(t) && !occursin(' ', id) && t[1] == "ACCEPTED_UNEXPECTEDLY" && id in NC_IDS925 && !(id in acc)) && push!(acc, id)
    end
    return acc
end
# Never throws: (stop = true, msg) on a confirmed acceptance under the current script_sha256 of the two scripts on disk, else stop = false.
function nc_stop_check925(; read_nc = () -> readlines(NC_PATH925), want = script_sha_line925)
    try
        acc = nc_accepted925(read_nc(); want_sha = want())
        return isempty(acc) ? (stop = false, msg = "no confirmed unexpected acceptance") : (stop = true, msg = "unexpected acceptance confirmed: $(acc)")
    catch e
        return (stop = false, msg = "neg_controls.out not confirmed: $(first(replace(sprint(showerror, e), '\n' => ' '), 200))")
    end
end
verdict925(txt) = join([l for l in split(txt, '\n') if startswith(l, "E0:") || startswith(l, "stage5_gate:")], "\n")
# Never throws: out/s92_5.out written, or the failure and the verdict lines said on `io` (stdout) and flushed.
function write_out925(path::AbstractString, txt::AbstractString; io::IO = stdout)
    try
        write(path, txt); return true
    catch e
        try
            print(io, "s92_5.out write failed: $(path): $(first(replace(sprint(showerror, e), '\n' => ' '), 300))\n$(verdict925(txt))\n"); flush(io)
        catch
        end
        return false
    end
end
function bootstrap_fail925(e, what)
    RUN_MODE925 || rethrow(e)
    m = first(replace(sprint(showerror, e), '\n' => ' '), 400)
    nc = nc_stop_check925()
    txt = "E0 required check failed: bootstrap: $what: $m\n" * (nc.stop ? "neg_controls.out: $(nc.msg)\n" : "") *
          "E0: MISS; stage5_gate: $(nc.stop ? "STOP_REDESIGN" : "INVALID")\n"
    try; print(stdout, txt); flush(stdout); catch; end
    try; mkpath(OUT925); catch; end
    write_out925(joinpath(OUT925, "s92_5.out"), txt)
    exit(0)
end
try
    include(joinpath(LAB925, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl"))   # Main: LabCore, AUESeamBed
catch e
    bootstrap_fail925(e, "experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl")
end
using .AUESeamBed
import .AdapterAUEATabLMem as AM
const MC = AM.S90MemCore
try; mkpath(OUT925); catch e; bootstrap_fail925(e, "mkpath out/"); end
const OneLife2 = AM.OneLife{AM.LawL2}

chk(c::Bool, msg) = c || error(msg)
emsg(e) = first(replace(sprint(showerror, e), '\n' => ' '), 400)
throws_prefix(f, pre::AbstractString) = try; f(); false; catch e; startswith(emsg(e), pre); end

# ================================================================ frozen inputs (spec §1)
const FREEZE925 = "experiments/freeze-s92-5.txt"
const FROZEN925 = [
    ("experiments/s92_5_depl_intero/predictions.toml", "050e984c24486c58729061cc99aa4ed8f6cb0fe801c7f7bd3b551ee563377cd6"),
    ("discussion/specs/S92-5-draft-depl-intero.md", "715c8d862051adbaa60693edab6294003f570ca59cc28eaa99af0e34c60e48cd"),
]
# the unchanged references: the whole runtime include closure (spec §1, 12 files; = predictions.toml [unchanged_refs])
const UNCHANGED925 = [
    ("core/LabCore.jl", "2a687291b52d9d158bdb971e4feb333377fb4a918937bfe67b9d5d0748ade21c"),
    ("core/jsmath.jl", "65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1"),
    ("core/circuit.jl", "295a6e17b4d99f90a67961187911ca36270d199b5806a9acbe4be4d8a20d1473"),
    ("core/life.jl", "b2673155459badb225c5e8666a95f223bb00ca47c3b5fa4e934de95e64037011"),
    ("core/matter.jl", "00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca"),
    ("core/evo.jl", "f0f1fbd98c00218e5d4acb0f4d80ebe0db94caef67cdde3d4f7ab5dc58360e38"),
    ("core/body_org.jl", "022e3699e91b19eea24d93d94df061036b1bc4f50a07aeec90ab0bb7e595e942"),
    ("core/dc.jl", "05eb8b60c1640f87fe65172f5630945166bc1760a782a66a14e298b16af946a0"),
    ("core/one_life.jl", "c61c5a2152e47c9bb8555e4ed91e815255ebbf2560bf456d6faa1f9943fb6044"),
    ("experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl", "a35f87830c4ca41330e9276cfc3bd9bc5b2fc4fea1339225b89efb16eda576f5"),
    ("experiments/s91_aue_memory/bed_mem.jl", "ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a"),
    ("experiments/s90_l2l_trm/mem_core.jl", "e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08"),
]
length(UNCHANGED925) == 12 || error("S92-5: UNCHANGED925 must list the 12 runtime dependencies")
filesha(p) = bytes2hex(open(sha256, joinpath(LAB925, p)))
read_lines_lab(p) = readlines(joinpath(LAB925, p))
read_text_lab(p) = read(joinpath(LAB925, p), String)

# ================================================================ world constants (spec §2), seeds and RNG tags (spec §1)
const MDEF = LabCore.MATTER_DEF
const THETA_EXIST = MDEF.THETA_EXIST
const THETA_DIV = MDEF.THETA_DIV
const K_CELLS = 3
const K_REM_MIN = K_CELLS + 1
const P_EDGE = 1.0 / 128.0
const T_GEN = 1000
const DEPL_LEN = 400
const DEPL_START_MIN = 250
const DEPL_START_MAX = 450
const N_POP = 12
const N_REEVAL = 12
const G_GENS = 32
const LATE_START_GEN = 24
const G_SMOKE = 4
const REEVAL_GEN = 32                  # the unused phase index g = 32 (spec §1)
const INIT_EDGES = 22
const NU48 = 48
const NU65 = 65
const NNODE = 14
const RB_NODE = 13
const MD_NODE = 14
const MD_PATCH = 5
const MD_THETA = 1
const EDGE_W = 1
const BODY_FLAG_THRESH = 0.65
const CHILD_RESERVOIR = 300.0
const BIGPREC925 = 2400
const P_MUT = 0.40
const P_DEL = 0.20
const P_ADD = 0.20
const P_NONE = 0.60
const U_LIFE = 0.02
const MCOST_LIFE = 0.004
const KC_LIFE = 0.002
const E1_LE = 5
const E2_WINS = 12
const E3_WINS = 12
const HOLM_WINS = 13
(P_EDGE === 2.0^-7 && MDEF.W == 24 && MDEF.H == 24 && THETA_EXIST == 0.2 && THETA_DIV == 0.8 && MDEF.CAP == 1.0 && MDEF.METAB == 0.004 &&
 MDEF.TURNOVER == 0.02 && MDEF.BIND == 0.25 && MDEF.EROSION == 0.002 && P_DEL + P_ADD == P_MUT && P_MUT + P_NONE == 1.0) ||
    error("S92-5: the world constants differ from spec §2")

const EVAL_SEEDS = 925001:925016
const MARGIN_SEEDS = 925017:925024
const REP_SEEDS = [925001, 925002]
const TEST_SEEDS925 = 929501:929504
const SPARE_SEEDS925 = 929505:929508
const FOUNDER_SEED = 929501
const FOUNDER_SHA925 = "b6ba529a84f37473a91df148350d08ca1ed92f1ac518a0a0221be2c749c77fbc"   # spec §2 / dev_log.md, frozen
const EVAL_ALLOWED = Ref(false)   # set by main_run only, after run_prechecks passed
# every exit of f (normal, early return, throw) closes EVAL_ALLOWED[] back to false
function with_eval_allowed(f)
    EVAL_ALLOWED[] = true
    try
        return f()
    finally
        EVAL_ALLOWED[] = false
    end
end
function check_seed(seed::Integer)
    seed in TEST_SEEDS925 && return Int(seed)
    (seed in EVAL_SEEDS && EVAL_ALLOWED[]) && return Int(seed)
    error("seed $seed: only the test seeds 929501..929504 outside run (evaluation seeds are driven by run only; margin and spares unused)")
end

const TAG_FOUNDER = "S92-5:founder_tabl"
const TAG_DSTART = "S92-5:depl_start"
const TAG_DPHASE = "S92-5:depl_phase"
const TAG_GEN0 = "S92-5:gen0_wires"
const TAG_NOISE = "S92-5:life_noise"
const TAG_TABL = "S92-5:tabl_draw"
const TAG_MUT = "S92-5:mut"
const TAG_TRANSFER = "S92-5:transfer"
const TAG_YWIRES = "S92-5:yoked_wires"
const TAG_YNOISE = "S92-5:yoked_noise"
const TAG_YTABL = "S92-5:yoked_tabl"
const TAG_YOFF = "S92-5:yoked_off"
const TAG_RNOISE = "S92-5:reeval_noise"
const TAG_RTABL = "S92-5:reeval_tabl"
const TAG_RDROP = "S92-5:reeval_drop_nonrb"
# derive_u32 (spec §1): the first 4 bytes of SHA-256("<tag>:<part1>:<part2>...") as a little-endian UInt32, given to Mulberry as Int64.
function derive_u32(tag::AbstractString, parts...)::UInt32
    h = sha256("$(tag):" * join(string.(parts), ":"))
    return UInt32(h[1]) | (UInt32(h[2]) << 8) | (UInt32(h[3]) << 16) | (UInt32(h[4]) << 24)
end
mrng(tag, parts...) = LabCore.Mulberry(Int64(derive_u32(tag, parts...)))
noise_state(seed, g, slot) = LabCore.state_int32(mrng(TAG_NOISE, seed, g, slot))
tabl_stream(seed, g, slot, steps) = AM.rand_u64_stream(Int(derive_u32(TAG_TABL, seed, g, slot)), steps)
reeval_noise_state(seed, slot) = LabCore.state_int32(mrng(TAG_RNOISE, seed, slot))
reeval_tabl_stream(seed, slot, steps) = AM.rand_u64_stream(Int(derive_u32(TAG_RTABL, seed, slot)), steps)
yoked_noise_state(seed, g, slot, di) = LabCore.state_int32(mrng(TAG_YNOISE, seed, g, slot, di))
yoked_tabl_stream(seed, g, slot, di, steps) = AM.rand_u64_stream(Int(derive_u32(TAG_YTABL, seed, g, slot, di)), steps)
yoked_off(seed, g, slot) = Int(derive_u32(TAG_YOFF, seed, g, slot) % T_GEN)

# ================================================================ the 3-phase drive (spec §1), shared by every arm and condition
const PS_BASE = 925000
const PS_MS = 173
const PS_MG = 271
const PS_MOD = 999
const PS_OFF = 1
const ENV_STAT_PERIOD = 1000
const ENV_DEPL_PERIOD = 200
const DEPL_START_SPAN = 201
const REEVAL_MIN_CIRC = 16
const PRECHECK_DSTART_OVERLAPS = 4
const PRECHECK_DPHASE_OVERLAPS = 6
const PRECHECK_JOINT_OVERLAPS = 0
shift_stat(seed, g) = ((seed - PS_BASE) * PS_MS + g * PS_MG) % PS_MOD + PS_OFF
t_depl_start(seed, g) = DEPL_START_MIN + Int(derive_u32(TAG_DSTART, seed, g) % DEPL_START_SPAN)
shift_depl(seed, g) = Int(derive_u32(TAG_DPHASE, seed, g) % ENV_DEPL_PERIOD)
# the drive of step s (0-based) of generation g (g = 32: the re-evaluation)
function drive_at(t0::Int, ss::Int, sd::Int, s::Integer)
    s < t0 && return AM.env_drive(:env_stat, s + ss)
    s <= t0 + DEPL_LEN - 1 && return AM.env_drive(:env_depl, (s - t0) + sd)
    return AM.env_drive(:env_stat, s + ss)
end
gen_drive(seed, g, s) = drive_at(t_depl_start(seed, g), shift_stat(seed, g), shift_depl(seed, g), s)
# the whole 1000-step table of (seed, g) (computed once per generation; equal to gen_drive step by step, GS-5)
function drive_table(seed::Integer, g::Integer)
    t0 = t_depl_start(seed, g); ss = shift_stat(seed, g); sd = shift_depl(seed, g)
    return [drive_at(t0, ss, sd, s) for s in 0:T_GEN-1]
end
# the phase of step s: 1 supply, 2 depletion, 3 recovery
phase_of(t0::Integer, s::Integer) = s < t0 ? 1 : s <= t0 + DEPL_LEN - 1 ? 2 : 3
depl_end(seed, g) = t_depl_start(seed, g) + DEPL_LEN - 1
circ1000(a, b) = (d = mod(a - b, 1000); min(d, 1000 - d))
const PHASES = ("supply", "depl", "recov")

# ================================================================ arms (spec §4.1) and re-evaluation conditions (spec §3.3)
struct ArmCfg
    name::String
    is_mut::Bool
    bf_source::Symbol        # :self_live | :off_zero | :yoked_donor
end
const ARM_LIVE = ArmCfg("INTERO_LIVE_MUT", true, :self_live)
const ARM_OFF = ArmCfg("INTERO_OFF_MUT", true, :off_zero)
const ARM_YOKED = ArmCfg("INTERO_YOKED_MUT", true, :yoked_donor)
const ARM_NOMUT = ArmCfg("INTERO_LIVE_NOMUT", false, :self_live)
const ARMS = [ARM_LIVE, ARM_OFF, ARM_YOKED, ARM_NOMUT]
const MUT3 = [ARM_LIVE, ARM_OFF, ARM_YOKED]
const ARM_BY_NAME = Dict(a.name => a for a in ARMS)
const FOUNDER_ARM = ArmCfg("FOUNDER", false, :off_zero)          # the founder-patch run only (NOMUT settlement rule, no registry)
const DONOR_ARM = ArmCfg("YOKED_DONOR", false, :off_zero)        # the YOKED donors (ORACLE_BODY, NOMUT settlement, no registry)
const REEVAL_ARM_NAME = "REEVAL_NOMUT"                            # the re-evaluation settlement owner (NOMUT, its own registry per run)
mut_tag(a::ArmCfg) = a.is_mut ? "MUT" : "NOMUT"
transfer_key(a::ArmCfg, g::Integer) = g == 0 ? mut_tag(a) : a.name
struct ReevalCond
    name::String
    bf_source::Symbol
    div_mode::Symbol         # :normal | :forced_div | :no_div | :md_rb_off
end
const RC_LIVE = ReevalCond("REEVAL_LIVE", :self_live, :normal)
const RC_OFF = ReevalCond("REEVAL_OFF", :off_zero, :normal)
const RC_YOKED = ReevalCond("REEVAL_YOKED", :yoked_donor, :normal)
const RC_FORCED = ReevalCond("REEVAL_FORCED_DIV", :self_live, :forced_div)
const RC_MDRBOFF = ReevalCond("REEVAL_MD_RB_OFF", :self_live, :md_rb_off)
const RC_DROPRB = ReevalCond("REEVAL_DROP_RB", :self_live, :normal)
const RC_DROPNON = ReevalCond("REEVAL_DROP_NONRB", :self_live, :normal)
const RC_NODIV = ReevalCond("REEVAL_NO_DIV", :self_live, :no_div)
const RC_NOMUTREF = ReevalCond("REEVAL_NOMUT_REF", :self_live, :normal)
const RC_MAIN = [RC_LIVE, RC_OFF, RC_YOKED, RC_FORCED, RC_MDRBOFF, RC_DROPRB, RC_DROPNON, RC_NODIV]
const RC_ALL = vcat(RC_MAIN, [RC_NOMUTREF])
const RC_GATE = [RC_OFF, RC_YOKED, RC_FORCED, RC_MDRBOFF]
const RC_DESC = [RC_DROPRB, RC_DROPNON, RC_NODIV, RC_NOMUTREF]
const RC_BY_NAME = Dict(c.name => c for c in RC_ALL)

# The frozen inputs: experiments/freeze-s92-5.txt is exactly the 2 lines "<sha256>  <path>" of FROZEN925 in order, the frozen files
# and the unchanged references match, and every field of predictions.toml matches the code (texts by key and type; their bytes are
# pinned by the frozen SHA-256), [unchanged_refs] included. Every read goes through the given readers (run_prechecks calls this in try).
function freeze_lines_check(lines)
    length(lines) == length(FROZEN925) || return "freeze-s92-5.txt has $(length(lines)) lines, expected exactly $(length(FROZEN925))"
    for (j, (l, (p, h))) in enumerate(zip(lines, FROZEN925))
        l == "$h  $p" || return "freeze-s92-5.txt line $j $(repr(l)) != the code constant for $p"
    end
    return nothing
end
const TEXT = :text
const REEVAL_MISSING_RULE = "both_alive_diff_gt_0_win; live_only_missing_nonwin; nomut_only_missing_live_gt_0_win_and_report_nomut_extinct_wins; both_missing_nonwin"
const PARTIAL_LABELS = ["COUPLED_UNSEPARATED", "E3_INCOMPLETE"]
const TOML_EXPECTED = Dict{String,Any}(
    "meta" => Dict{String,Any}(
        "experiment" => "S92-5", "stage" => "stage5_depl_intero_denovo", "status" => "frozen_r2", "g_gens" => G_GENS,
        "late_start_gen" => LATE_START_GEN, "late_end_gen" => G_GENS - 1, "smoke_g_gens" => G_SMOKE, "smoke_reeval_source_gen" => G_SMOKE - 1,
        "t_gen" => T_GEN, "depl_len" => DEPL_LEN, "depl_start_min" => DEPL_START_MIN, "depl_start_max" => DEPL_START_MAX,
        "n_pop" => N_POP, "n_reeval" => N_REEVAL, "init_edges" => INIT_EDGES, "gen0_universe_edges" => NU48,
        "mutation_universe_edges" => NU65, "node_count" => NNODE, "rb_node_index" => RB_NODE, "md_node_index" => MD_NODE,
        "md_patch" => MD_PATCH, "md_theta" => MD_THETA, "md_q0" => 0, "edge_weight" => EDGE_W, "body_flag_thresh" => BODY_FLAG_THRESH,
        "body_flag_rule" => "min_B_pre_strictly_lt_0_65_eq_false_before_matter_step",
        "universe_rule" => "src_in_1_to_13_dst_in_CM_md_zero_R_dst_zero_md_src_weight_1",
        "gen0_rule" => "standing_22_u48_shared_across_4_arms_u65_open_on_add_only",
        "kc_md_rule" => "conservative_always_charge_kc_times_nk_active_plus_n_md_all_arms",
        "k_cells" => K_CELLS, "k_rem_min" => K_REM_MIN, "p_edge" => P_EDGE, "bigprec" => BIGPREC925, "p_mut" => P_MUT, "p_del" => P_DEL,
        "p_add" => P_ADD, "p_none" => P_NONE, "expected_direct_rb_md_add_attempts_ref_n22" => 1.73,
        "child_reservoir" => CHILD_RESERVOIR, "child_spontaneous" => false, "explore_required" => true,
        "engine_rule" => "unmodified_one_life_live_copy_with_body_flag_n_md_kc_and_may_divide_no_inplace_opt",
        "precheck_creq_rule" => "unified_all_4_arms_lt65_pair_n_nplus1_eq65_singleton_65_before_mutation_draw",
        "billing_rule" => "max_parent_child_edges_exact_2400bit_paid_only_ge_1_zero_cost_separate",
        "gen0_zero_spore_bank_equiv_rule" => "gen0_init_22_edges_implies_billed_ge_21_so_paid0_equiv_empty_bank0",
        "transfer_key_rule" => "g0_shared_mut_tag_g1plus_arm_name",
        "gen0_match_scope" => "founder_patch_plus_slot_1_to_12_u48_wires_zero_rb_md_plus_mut3_bank0_bit_match",
        "spore_id_rule" => "tuple_emitted_gen_parent_slot_emit_seq_lex_asc", "registry_scope" => "per_seed_arm_independent_owner",
        "founder_patch_seed" => FOUNDER_SEED, "founder_patch_sha256" => FOUNDER_SHA925, "unchanged_ref_count" => 12,
        "zero_denom_rate_rule" => "NA", "empty_empty_jaccard" => 1.0,
        "novel_wireset_rule" => "exact_65bit_wireset_not_in_gen0_set",
        "dominant_wireset_tiebreak" => "lexicographically_smallest_canonical_edge_list",
        "yoked_rule" => "cond_indep_given_env_seed_g_oracle_body_live_fragments_nomut_emit_circular_offset_3series_audit",
        "reeval_rule" => "unused_env_stat_phase_g32_shared_reeval_noise_tabl_nomut_n12_founder_patch_8_main_plus_1_nomut_ref",
        "reeval_md_rb_off_scope" => "circuit_propagation_rb_to_md_only_st_pre_and_pred_pre_snapshot_old_prev_no_rb_counterfactual_step_indexed_ru",
        "reeval_no_div_note" => "descriptive_reference_only_outside_gate_report_spores_and_survival_counts_steps",
        "transgressive_missing_rule" => REEVAL_MISSING_RULE,
        "rb_flip_rep_step_rule" => "reeval_live_slots_1_to_12_asc_first_5_steps_per_slot_with_body_flag_false_and_divisible_cell_max_60_per_lineage",
        "late_reversal_note_rule" => "mandatory_per_comparison_E2a_E2b_E2c_when_comparison_wins_ge_12_and_median_delta_cum_le_0",
        "gs6_reuse_rule" => "full_env_fingerprint_all_12_runtime_deps_and_smoke_out_sha256_exact_match_only",
        "predicted_gate" => "STAGE5_INTERO_PASS", "phenomenal_claim" => "not_certified", "seed_reuse_policy" => TEXT),
    "unchanged_refs" => Dict{String,Any}(p => h for (p, h) in UNCHANGED925),
    "phase_shift" => Dict{String,Any}(
        "env_stat_period" => ENV_STAT_PERIOD, "env_depl_period" => ENV_DEPL_PERIOD, "base_seed" => PS_BASE, "mul_seed" => PS_MS,
        "mul_gen" => PS_MG, "modulo" => PS_MOD, "offset" => PS_OFF, "depl_phase_mod" => ENV_DEPL_PERIOD, "depl_start_span" => DEPL_START_SPAN,
        "reeval_gen_index" => REEVAL_GEN, "min_reeval_circular_distance_mod1000_ge" => REEVAL_MIN_CIRC,
        "prechecked_20seeds_min_circular_distance" => REEVAL_MIN_CIRC, "prechecked_20seeds_depl_start_overlaps" => PRECHECK_DSTART_OVERLAPS,
        "prechecked_20seeds_depl_phase_overlaps" => PRECHECK_DPHASE_OVERLAPS, "prechecked_20seeds_joint_overlaps" => PRECHECK_JOINT_OVERLAPS),
    "rng_tags" => Dict{String,Any}(
        "founder_tabl" => TAG_FOUNDER, "founder_tabl_parts" => "(929501)", "depl_start" => TAG_DSTART, "depl_start_parts" => "(seed, gen)",
        "depl_phase" => TAG_DPHASE, "depl_phase_parts" => "(seed, gen)", "gen0_wires" => TAG_GEN0, "gen0_wires_parts" => "(seed, slot)",
        "life_noise" => TAG_NOISE, "life_noise_parts" => "(seed, gen, slot)", "tabl_draw" => TAG_TABL, "tabl_draw_parts" => "(seed, gen, slot)",
        "mut" => TAG_MUT, "mut_parts" => "(seed, gen, slot, emit_seq)",
        "transfer" => TAG_TRANSFER, "transfer_parts" => "g==0:(seed, mut_tag, 0); g>=1:(seed, arm_name, g)",
        "yoked_wires" => TAG_YWIRES, "yoked_wires_parts" => "(seed, gen, slot, donor_idx)",
        "yoked_noise" => TAG_YNOISE, "yoked_noise_parts" => "(seed, gen, slot, donor_idx)",
        "yoked_tabl" => TAG_YTABL, "yoked_tabl_parts" => "(seed, gen, slot, donor_idx)",
        "yoked_off" => TAG_YOFF, "yoked_off_parts" => "(seed, gen, slot)",
        "reeval_noise" => TAG_RNOISE, "reeval_noise_parts" => "(seed, slot)", "reeval_tabl" => TAG_RTABL, "reeval_tabl_parts" => "(seed, slot)",
        "reeval_drop_nonrb" => TAG_RDROP, "reeval_drop_nonrb_parts" => "(seed)"),
    "seeds" => Dict{String,Any}(
        "evaluation" => Dict{String,Any}("eval_lineages" => [first(EVAL_SEEDS), last(EVAL_SEEDS)],
                                         "eval_margin_unused" => [first(MARGIN_SEEDS), last(MARGIN_SEEDS)], "determinism_rep" => REP_SEEDS),
        "test_fixtures" => Dict{String,Any}("dev_smoke_nc" => [first(TEST_SEEDS925), last(TEST_SEEDS925)],
                                            "spare_unused" => [first(SPARE_SEEDS925), last(SPARE_SEEDS925)], "existing_repo_intersection" => 0)),
    "arms" => Dict{String,Any}("all" => [a.name for a in ARMS], "primary_arm" => ARM_LIVE.name,
                               "iut_baselines" => [ARM_OFF.name, ARM_YOKED.name, ARM_NOMUT.name]),
    "reeval" => Dict{String,Any}("main_conditions" => [c.name for c in RC_MAIN], "extra_descriptive_conditions" => [RC_NOMUTREF.name],
                                 "gate_baselines" => [c.name for c in RC_GATE], "descriptive_conditions" => [c.name for c in RC_DESC]),
    "negative_controls" => Dict{String,Any}("required_count" => 32, "exact_once_per_id" => true, "required_ids" => NC_IDS925),
    "predictions" => Dict{String,Any}(
        "E0" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "required_lineage_runs" => 64,
                                 "required_reeval_main_runs" => 128, "required_reeval_nomut_ref_runs" => 16, "required_reeval_total_runs" => 144,
                                 "required_nc_count" => 32, "required_det_rep_runs" => 8, "required_det_rep_reeval_runs" => 18,
                                 "determinism_check" => "smoke_full_t1_vs_t12_plus_rep_8_of_64_and_18_of_144_reevals_reverse_single_thread_match"),
        "E1" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "arm" => ARM_LIVE.name, "gen0_zero_spore_le" => E1_LE),
        "E2a" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "arm" => ARM_LIVE.name, "baseline" => ARM_OFF.name,
                                  "window_start_gen" => LATE_START_GEN, "window_end_gen" => G_GENS - 1, "wins_ge" => E2_WINS, "holm_reference_wins_ge" => HOLM_WINS),
        "E2b" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "arm" => ARM_LIVE.name, "baseline" => ARM_YOKED.name,
                                  "window_start_gen" => LATE_START_GEN, "window_end_gen" => G_GENS - 1, "wins_ge" => E2_WINS, "holm_reference_wins_ge" => HOLM_WINS),
        "E2c" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "arm" => ARM_LIVE.name, "baseline" => ARM_NOMUT.name,
                                  "window_start_gen" => LATE_START_GEN, "window_end_gen" => G_GENS - 1, "wins_ge" => E2_WINS, "holm_reference_wins_ge" => HOLM_WINS),
        "E3a" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "condition" => RC_LIVE.name, "baseline" => RC_OFF.name, "wins_ge" => E3_WINS),
        "E3b" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "condition" => RC_LIVE.name, "baseline" => RC_YOKED.name, "wins_ge" => E3_WINS),
        "E3c" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "condition" => RC_LIVE.name, "baseline" => RC_FORCED.name, "wins_ge" => E3_WINS),
        "E3d" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "condition" => RC_LIVE.name, "baseline" => RC_MDRBOFF.name, "wins_ge" => E3_WINS)),
    "stage5_gate" => Dict{String,Any}("description" => TEXT, "priority_1_stop_redesign" => TEXT, "priority_2_invalid" => TEXT,
                                      "priority_3_hold_gen0_collapse" => TEXT, "priority_4_stage5_intero_pass" => TEXT,
                                      "priority_5_stage5_partial_hold" => TEXT, "priority_6_hold_no_intero_gain" => TEXT,
                                      "partial_hold_labels" => PARTIAL_LABELS, "partial_hold_fields" => ["partial_label", "e3_missing"],
                                      "e2_components" => ["E2a", "E2b", "E2c"], "e3_components" => ["E3a", "E3b", "E3c", "E3d"]))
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
function frozen92_5(; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha)
    r = freeze_lines_check(read_lines(FREEZE925)); r === nothing || error("frozen92_5: $r")
    for (p, h) in FROZEN925
        (x = sha(p)) == h || error("frozen92_5: SHA-256 of $p is $x, frozen $h")
    end
    for (p, h) in UNCHANGED925
        (x = sha(p)) == h || error("frozen92_5: SHA-256 of $p is $x, expected $h (unchanged reference)")
    end
    toml_check(read_text(FROZEN925[1][1]))
    # [unchanged_refs] of the TOML equals the code list and the disk (toml_check compared the TOML with the code list above)
    t = TOML.parse(read_text(FROZEN925[1][1]))["unchanged_refs"]
    for (p, h) in t
        (x = sha(p)) == h || error("frozen92_5: [unchanged_refs] $p = $h, disk $x")
    end
    return true
end

# ================================================================ wiring (spec §2): 14 fixed nodes, U_48 (Gen 0), U_65 (mutation)
const STD_B12 = LabCore.newborn(false)
STD_B12.names == vcat(["r$i" for i in 1:8], ["c1", "c2", "m1", "m2"]) || error("newborn(false) nodes differ from spec §2")
const NAMES14 = vcat(STD_B12.names, ["rb", "md"])
const KIND14 = vcat(STD_B12.kind, ['R', 'M'])
const FEAT14 = vcat(STD_B12.feat, [-1, 0])
const THETA14 = vcat(STD_B12.theta, [0, MD_THETA])
const PATCH14 = vcat(STD_B12.patch, [0, MD_PATCH])
const INITIAL14 = [n[1] == 'c' for n in NAMES14]
(INITIAL14[RB_NODE] == false && INITIAL14[MD_NODE] == false && count(INITIAL14) == 2) || error("14-node initial vector")
const KIND = KIND14
const PERM17 = collect(1:length(LabCore.FEATURES))
const WireList = Vector{Tuple{Int,Int}}
const RNODES = 1:8
const DSTS65 = (9, 10, 11, 12, MD_NODE)
const U48 = WireList([(a, c) for a in 1:12 for c in 9:12])
const U65 = WireList(sort([(a, c) for a in 1:RB_NODE for c in DSTS65]))
(length(U48) == NU48 && issorted(U48) && all(e -> KIND[e[2]] in ('C', 'M'), U48)) || error("U_48 malformed")
(length(U65) == NU65 && issorted(U65) && all(e -> e in U65, U48) && all(e -> e[1] != MD_NODE && !(e[2] in RNODES) && e[2] != RB_NODE, U65)) ||
    error("U_65 malformed")

# The canonical form: every edge within the 14 nodes and in U_65 (dst not in R, i.e. not r1..r8 or rb; src not md), sorted ascending;
# a duplicate edge is rejected.
function canon_wires(ws)::WireList
    v = Tuple{Int,Int}[(Int(e[1]), Int(e[2])) for e in ws]
    for (a, c) in v
        (1 <= a <= NNODE && 1 <= c <= NNODE) || error("WIRES-NODE: edge ($a, $c) outside the 14 fixed nodes")
        (c in RNODES || c == RB_NODE) && error("WIRES-U65: edge ($a, $c) has dst in R (r1..r8, rb have no input edge; not in U_65)")
        a == MD_NODE && error("WIRES-U65: edge ($a, $c) has src md (md has no output edge; not in U_65)")
    end
    s = sort(v)
    for k in 2:length(s)
        s[k] == s[k-1] && error("WIRES-DUP: duplicate edge $(s[k]) (multi-edges are rejected)")
    end
    return s
end
is_canonical(ws) = try; canon_wires(ws) == ws; catch; false; end
in_u48(ws) = all(e -> e in U48, ws)
q0_rule(a, c) = (KIND[a] == 'C' && KIND[c] == 'C') ? 4 : 0
# The circuit has the edges of `ws` only (an empty set gives no edge; nothing is filled in); weight 1, q0 by q0_rule.
function build_circuit_from_wires(ws)
    s = canon_wires(ws)
    b = LabCore.Circuit(copy(NAMES14), copy(KIND14), copy(FEAT14), copy(THETA14), copy(PATCH14),
                        NTuple{3,Int}[(a, c, EDGE_W) for (a, c) in s], Int[q0_rule(a, c) for (a, c) in s],
                        copy(INITIAL14), copy(PERM17), Vector{Int}[])
    LabCore.reindex!(b)
    length(b.edges) == length(s) || error("WIRES: the circuit has $(length(b.edges)) edges for $(length(s)) wires")
    return b
end
# The real edge set of a circuit (the parent's wires for the copy cost and the spore).
function canonical_wires(b::LabCore.Circuit)::WireList
    (b.names == NAMES14 && b.kind == KIND14 && b.feat == FEAT14 && b.theta == THETA14 && b.patch == PATCH14) ||
        error("WIRES: the node set differs from the 14 fixed nodes")
    all(e -> e[3] == EDGE_W, b.edges) || error("WIRES: an edge weight is not 1")
    return canon_wires([(e[1], e[2]) for e in b.edges])
end
const STD22 = canon_wires([(e[1], e[2]) for e in STD_B12.edges])
(length(STD22) == 22 && all(e -> e in U48, STD22)) || error("STD_22 has $(length(STD22)) edges / an edge outside U_48")
all(k -> STD_B12.q0[k] == q0_rule(STD_B12.edges[k][1], STD_B12.edges[k][2]), eachindex(STD_B12.edges)) || error("q0 rule != newborn(false)")
const EMPTY0 = Tuple{Int,Int}[]
function wire_comp(ws)
    k(x, y) = count(e -> KIND[e[1]] == x && KIND[e[2]] == y, ws)
    return (n = length(ws), CC = k('C', 'C'), CM = k('C', 'M'), RM = k('R', 'M'), RC = k('R', 'C'), MC = k('M', 'C'), MM = k('M', 'M'),
            n_md = count(e -> e[2] == MD_NODE, ws), k_rb = count(e -> e[1] == RB_NODE, ws))
end
function wires_sha(ws)
    io = IOBuffer(); write(io, htol(Int64(length(ws))))
    for (a, c) in ws; write(io, htol(Int64(a)), htol(Int64(c))); end
    return bytes2hex(sha256(take!(io)))
end
# Directed reachability over the edges (the audit's rb ~> md directed path).
function reach_from(ws, src::Int; couple::Bool = false)
    adj = [Int[] for _ in 1:NNODE]
    for (a, c) in ws; push!(adj[a], c); end
    if couple   # the competition among the candidate patch motors (m1, m2) couples them (cand / rank / draw)
        push!(adj[11], 12); push!(adj[12], 11)
    end
    seen = falses(NNODE); seen[src] = true; q = [src]
    while !isempty(q)
        u = pop!(q)
        for v in adj[u]; seen[v] || (seen[v] = true; push!(q, v)); end
    end
    return seen
end
# The path classes of a wiring (spec §5.1 3): rb -> md direct, rb -> C -> md (2 steps), rb ~> md (directed path), r1..r8 -> md,
# clock3 (r6) -> md, C -> md.
function path_classes(ws)
    s = Set(ws)
    return (direct = (RB_NODE, MD_NODE) in s, two_step = any(c -> (RB_NODE, c) in s && (c, MD_NODE) in s, (9, 10)),
            path = reach_from(ws, RB_NODE)[MD_NODE], ext_md = any(a -> (a, MD_NODE) in s, 1:8), clock3_md = (6, MD_NODE) in s,
            c_md = any(c -> (c, MD_NODE) in s, (9, 10)))
end
const PATH_CLASS_NAMES = (:direct, :two_step, :path, :ext_md, :clock3_md, :c_md)
# The propagation route of rb to md in one circuit step (edges, plus the m1 / m2 competition coupling): without it, the counterfactual
# nw_no_rb[md] equals nw_live[md] at every step (spec §3.3 (5); checked at every :md_rb_off step).
rb_md_route(ws) = reach_from(ws, RB_NODE; couple = true)[MD_NODE]

# Partial Fisher-Yates without replacement on a list (spec §1): for i in 1:k, j = i + floor(u (n - i + 1)), swap; the first k.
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
gen0_set(seed::Integer; npop::Integer = N_POP) = [gen0_wires(seed, slot) for slot in 1:npop]
yoked_wires(seed::Integer, g::Integer, slot::Integer, di::Integer) = canon_wires(fy_sample(mrng(TAG_YWIRES, seed, g, slot, di), U48, INIT_EDGES))
transfer_order(seed::Integer, arm::ArmCfg, g::Integer, nbank::Integer; npop::Integer = N_POP) =
    fy_sample(mrng(TAG_TRANSFER, seed, transfer_key(arm, g), g), 1:nbank, min(npop, nbank))

# ================================================================ the patch (S92-4 §2.2 layer 1, unchanged)
const WW = MDEF.W
const HH = MDEF.H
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
bf(x) = BigFloat(x; precision = BIGPREC925)
function prec_ok(xs::BigFloat...)
    precision(BigFloat) == BIGPREC925 || error("PREC: default BigFloat precision $(precision(BigFloat)) != $BIGPREC925")
    for x in xs; precision(x) == BIGPREC925 || error("PREC: a value with precision $(precision(x)) != $BIGPREC925"); end
    return true
end
function exsum(xs)
    s = bf(0)
    for x in xs; s += bf(x); end
    prec_ok(s); return s
end
function q_units(B::Float64)::Int
    setprecision(BigFloat, BIGPREC925) do
        d = bf(B) - bf(THETA_EXIST); prec_ok(d)
        q = d <= 0 ? 0 : Int(floor(BigInt, d / bf(P_EDGE)))
        if q > 0 && (B - Float64(q) * P_EDGE < THETA_EXIST || bf(B - Float64(q) * P_EDGE) < bf(THETA_EXIST))
            q -= 1
        end
        return q
    end
end
creq(n::Integer) = n < NU65 ? (Int(n), Int(n) + 1) : (NU65,)
port_exact(r::Float64, m::Integer) = setprecision(BigFloat, BIGPREC925) do
    d = bf(r + Float64(m) * P_EDGE) - bf(r); prec_ok(d)
    d == BigInt(m) * bf(P_EDGE)
end
function rem_sorted(w, S)
    inS = Set(S)
    body_rem = [i for i in eachindex(w.C) if w.C[i] != 0 && !(i in inS)]
    sort!(body_rem; lt = (i, j) -> w.B[i] != w.B[j] ? w.B[i] > w.B[j] : i < j)
    return body_rem
end

# ================================================================ negative-control injections (spec §4.2); NOINJ925 in production
Base.@kwdef struct Inj925
    # NC-E1a..NC-E6d (the S92-4 subcases)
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
    restore_std::Bool = false          # NC-E5c: a 0-wire spore given the standard 22 edges
    germ_case::Symbol = :none          # NC-E3a :independent (an independent same-size rewiring) / NC-E3b :parent_n (the parent's wires)
    reg_case::Symbol = :none           # NC-E4a..e :double / :unknown / :old_gen / :same_gen / :other_owner
    wires_case::Symbol = :none         # NC-E5a/b, NC-I7: :germ_dup / :build_dup / :germ_rdst / :build_rdst / :germ_rbdst / :germ_mdsrc /
                                       #   :build_rbdst / :build_mdsrc
    # NC-I1..NC-I11 (S92-5)
    off_case::Symbol = :none           # NC-I1: :self_source (the OFF arm reads its own body) / :true_value (body_flag true in OFF)
    yoked_case::Symbol = :none         # NC-I2: :self_source / :self_ref (tagged yoked, reads its own body); NC-I3: :live_record
    future_bf::Bool = false            # NC-I4: body_flag from the matter-updated (future) state
    normal_nodiv::Bool = false         # NC-I5: allow_div = false in :normal while md is off
    md_side::Symbol = :none            # NC-I6: :mcost (md charged as a patch act) / :kc_on_fire (md upkeep only when md fires)
    free_md::Bool = false              # NC-I8: the md in-edges exempt from KC
    bill_skew::Symbol = :none          # NC-I9: :md (one arm drops KC n_md) / :surcharge (one arm counts one unit more) for bill_skew_arm
    bill_skew_arm::String = ""
    explore_off::Bool = false          # NC-I10: explore = false (md silently dead)
    cf_over::Bool = false              # NC-I11 (a): MD_RB_OFF blocks md whenever rb was on (over-blocking, wiring-independent)
    cf_shortcircuit::Bool = false      # NC-I11 (b): nw_no_rb[md] := nw_live[md] (always LIVE)
end
const NOINJ925 = Inj925()

# ================================================================ mutation (spec §3.1): ADD from U_65 \ parent, DEL from the parent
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
        n == NU65 && return (:NONE, copy(parent))
        rem = [e for e in U65 if !(e in parent)]          # ascending complement in U_65
        idx = 1 + floor(Int, cr() * length(rem))
        return (:ADD, sort(vcat(parent, [rem[idx]])))
    end
    return (:NONE, copy(parent))
end
function draw_mutation_s92_5(parent_wires::WireList, is_mut::Bool, seed::Integer, gen::Integer, slot::Integer, next_seq::Integer)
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
    wires::WireList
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
# the record with another owner arm (the Gen 0 MUT 3-arm comparison: equal but for the owner)
rec_as(r::SporeRecord, arm::String) = SporeRecord(r.spore_id, r.owner_seed, arm, (getfield(r, f) for f in fieldnames(SporeRecord)[4:end])...)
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

# The independent 9-item gate (spec §3.1, S92-4 §3.1.3 with U_65).
function verify_spore_settlement_s92_5!(w_pre, w_cand, parent_b::LabCore.Circuit, ctx::EmitCtx, S::Vector{Int}, body_rem::Vector{Int},
                                        cell_B::Vector{Float64}, cell_rel, charged_cost::Float64, billed::Int, op::Symbol,
                                        child::WireList, dc::Int, rc::Int)
    setprecision(BigFloat, BIGPREC925) do
        prec_ok()
        parent_wires = canonical_wires(parent_b)
        n = length(parent_wires); C = creq(n)
        exp = draw_mutation_s92_5(parent_wires, ctx.is_mut, ctx.seed, ctx.gen, ctx.slot, ctx.emit_seq + 1)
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
        (is_canonical(parent_wires) && is_canonical(child)) || error("SETTLE-2: a wire set is not canonical in U_65")
        (op === exp.op && child == exp.child_wires) ||
            error("SETTLE-2: (op $op, $(length(child)) child wires) differs from the frozen key's ($(exp.op), $(length(exp.child_wires)) wires)")
        add = setdiff(child, parent_wires); del = setdiff(parent_wires, child)
        ok2 = op === :NONE ? (isempty(add) && isempty(del)) : op === :ADD ? (length(add) == 1 && isempty(del)) :
              op === :DEL ? (isempty(add) && length(del) == 1) : false
        ok2 || error("SETTLE-2: the symmetric difference ($(length(add)) added, $(length(del)) deleted) does not match op $op")
        S == S_ref || error("SETTLE-3: the sites $(S) differ from the independent lex-min patch $(S_ref)")
        rc3 = rel_coords(S)
        (length(cell_B) == K_CELLS && length(cell_rel) == K_CELLS) || error("SETTLE-3: $(length(cell_B)) carrier values")
        for m in 1:K_CELLS
            (cell_B[m] === w_pre.B[S[m]] && cell_rel[m] == rc3[m]) ||
                error("SETTLE-3: carrier $m ($(cell_B[m]) at $(cell_rel[m])) != the pre-state site $(S[m]) ($(w_pre.B[S[m]]) at $(rc3[m]))")
        end
        sort(body_rem) == sort(rem_ref) || error("SETTLE-0: the debited cells differ from the parent's remaining live cells")
        expected = BigInt(max(n, length(child))) * bf(P_EDGE); prec_ok(expected)
        (bf(charged_cost) == expected && billed == max(n, length(child))) ||
            error("SETTLE-4: charged $(charged_cost) ($billed units) != $(Float64(expected)) = max($n, $(length(child))) P_EDGE")
        for i in rem_ref
            (w_cand.C[i] != 0 && w_cand.B[i] >= THETA_EXIST && bf(w_cand.B[i]) >= bf(THETA_EXIST)) ||
                error("SETTLE-5: remaining cell $i at $(w_cand.B[i]) < THETA_EXIST")
        end
        debit = bf(0)
        for i in rem_ref; debit += bf(w_pre.B[i]) - bf(w_cand.B[i]); end
        prec_ok(debit)
        debit == expected || error("SETTLE-6: exact debit $(Float64(debit)) != expected $(Float64(expected))")
        inc = bf(w_cand.port.reservoir) - bf(w_pre.port.reservoir); prec_ok(inc)
        inc == expected || error("SETTLE-7: port increase $(Float64(inc)) != expected $(Float64(expected)) (exact difference $(Float64(inc - expected)))")
        w_cand.port.outflow === (w_pre.port.outflow + Float64(expected)) ||
            error("SETTLE-8: outflow $(w_cand.port.outflow) !== $(w_pre.port.outflow) + $(Float64(expected))")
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

# The precheck (S92-4 §3.1.1 (a)-(d)) on the pre-state, nothing written (C_req with the U_65 bound).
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

const NCUT925 = Threads.Atomic{Int}(0)
world_snap(w) = (copy(w.B), copy(w.A), copy(w.C), w.port.reservoir, w.port.outflow, w.port.inflow)
world_same(w, s) = bits_eq(w.B, s[1]) && bits_eq(w.A, s[2]) && w.C == s[3] && w.port.reservoir === s[4] && w.port.outflow === s[5] &&
                   w.port.inflow === s[6]
# The atomic settlement attempt at the end of a living step (spec §3.1; S92-4 try_emit_s92_4! with U_65).
function try_emit_s92_5!(life::OneLife2, ctx::EmitCtx; inj::Inj925 = NOINJ925, fast::Bool = true)
    Threads.atomic_add!(NCUT925, 1)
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
            d = draw_mutation_s92_5(parent_wires, ctx.is_mut, ctx.seed, ctx.gen, ctx.slot, next_seq); dc += 1; rc += d.rng_calls
        end
        if !(inj.skip_precheck && S !== nothing)
            (dc == 0 && rc == 0) ||
                error("SETTLE-1c: the precheck failed ($(pc.status)) but $dc decision(s) / $rc RNG call(s) were made (no draw before the precheck passes)")
            world_same(w_pre, snap) || error("SETTLE-0: the parent's world changed during a failed precheck")
            return (status = pc.status, life = life, rec = nothing, decision_calls = 0, rng_calls = 0)
        end
    end
    cr = CountRng(mrng(TAG_MUT, ctx.seed, ctx.gen, ctx.slot, next_seq), 0)
    op, child = draw_core(parent_wires, ctx.is_mut, cr); dc = 1
    if inj.redraw                                                               # NC-E2a only
        op, child = draw_core(parent_wires, ctx.is_mut, cr); dc = 2
    end
    rc = cr.n
    if inj.child_swap_none && op === :NONE && n >= 1                            # NC-E2b only
        child = sort(vcat(parent_wires[2:end], [first(e for e in U65 if !(e in parent_wires))]))
    end
    if inj.child_add_other && op === :ADD                                       # NC-E2c only
        added = only(setdiff(child, parent_wires))
        child = sort(vcat(parent_wires, [first(e for e in U65 if !(e in parent_wires) && e != added)]))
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
    verify_spore_settlement_s92_5!(w_pre, w_cand, life.b, ctx, S, body_rem, cell_B, cell_rel, charged_cost, billed, op, child, dc, rc)
    left == 0 || error("SETTLE-0: $left units left undebited")
    world_same(w_pre, snap) || error("SETTLE-0: the parent's world changed during the attempt")
    rec = SporeRecord((ctx.gen, ctx.slot, next_seq), ctx.seed, ctx.arm, ctx.gen, ctx.slot, next_seq, ctx.step, op, dc, rc,
                      copy(parent_wires), n, child, nc, wires_sha(child), billed, charged_cost, copy(S), cell_rel, cell_B)
    return (status = :emitted, life = OneLife2(life.circuit, life.b, life.perm, life.noise, w_cand, life.pool, life.t, false, nothing),
            rec = rec, decision_calls = dc, rng_calls = rc)
end

# ================================================================ registry and germination (spec §3.1)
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
        reg.records[rec.spore_id] = deepcopy(rec)
    end
end

# The shared germination helper: carrier, the child world (reservoir 300.0, spontaneous = false, anchor (12, 12)), the site-by-site
# 0-bit check, the 2400-bit germination conservation and the 14-node circuit built from germ_wires only.
function _build_and_verify_germinated_life(cell_rel, cell_B, germ_wires, noise::Integer; inj::Inj925 = NOINJ925)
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
    setprecision(BigFloat, BIGPREC925) do
        (exsum(wc.B) == exsum(cB) && bf(wc.port.reservoir) == bf(CHILD_RESERVOIR) && exsum(wc.A) == 0 &&
         wc.spontaneous === false && LabCore.nconstituents(wc) == K_CELLS) ||
            error("GERM-CONSERVE: the child world is not exactly the carrier + reservoir $(CHILD_RESERVOIR) with spontaneous = false " *
                  "(A sum $(Float64(exsum(wc.A))), spontaneous $(wc.spontaneous), cells $(LabCore.nconstituents(wc)))")
    end
    ws = canon_wires(germ_wires)
    b = (inj.restore_std && isempty(ws)) ? build_circuit_from_wires(STD22) : build_circuit_from_wires(ws)   # NC-E5c only: STD_22
    (length(b.edges) == length(ws) && canonical_wires(b) == ws) ||
        error("GERM-WIRES: the child circuit has $(length(b.edges)) edges for $(length(ws)) germination wires")
    return OneLife2(LabCore.init(b), b, copy(PERM17), Int(noise), wc, [0.0, 0.0], 0, false, nothing)
end

founder_ser(cell_rel, cell_B) = join(["$(dx),$(dy),$(bytes2hex(reinterpret(UInt8, [htol(b)])))" for ((dx, dy), b) in zip(cell_rel, cell_B)], ";")
founder_sha_of(cell_rel, cell_B) = bytes2hex(sha256(founder_ser(cell_rel, cell_B)))
founder_ok(fp) = founder_sha_of(fp.cell_rel, fp.cell_B) == fp.sha && fp.sha == founder_patch().sha && fp.sha == FOUNDER_SHA925

# Gen 0 germination: slot 1..N_POP once per registry, the founder patch's canonical hash, canonical 22 wires in U_48 (no rb / md edge).
function germinate_founder_s92_5!(reg::SporeRegistry, slot::Integer, fp, gen0_ws; allow_empty::Bool = false, inj::Inj925 = NOINJ925)
    lock(reg.lk) do
        1 <= slot <= N_POP || error("FOUNDER-SLOT: slot $slot outside 1..$N_POP")
        slot in reg.founder_slots_used && error("FOUNDER-SLOT: slot $slot already germinated (Gen 0 germinates once per slot)")
        founder_ok(fp) || error("FOUNDER-SHA: the founder patch's canonical SHA-256 differs (frozen $FOUNDER_SHA925)")
        ws = gen0_ws
        (is_canonical(ws) && in_u48(ws)) || error("FOUNDER-WIRES: the Gen 0 wires are not canonical in U_48")
        (length(ws) == INIT_EDGES || (allow_empty && isempty(ws))) || error("FOUNDER-WIRES: $(length(ws)) Gen 0 wires, need $INIT_EDGES")
        life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, ws, noise_state(reg.owner_seed, 0, slot); inj = inj)
        push!(reg.founder_slots_used, Int(slot))
        return life
    end
end
# The re-evaluation germination: FOUNDER_PATCH + the given canonical wires (any subset of U_65), slot 1..N_REEVAL once per registry,
# the re-evaluation noise key (seed, slot) shared by every condition.
function germinate_reeval_s92_5!(reg::SporeRegistry, slot::Integer, fp, ws)
    lock(reg.lk) do
        reg.owner_arm == REEVAL_ARM_NAME || error("REEVAL-REGISTRY: registry of $(reg.owner_arm)")
        1 <= slot <= N_REEVAL || error("REEVAL-SLOT: slot $slot outside 1..$N_REEVAL")
        slot in reg.founder_slots_used && error("REEVAL-SLOT: slot $slot already germinated")
        founder_ok(fp) || error("FOUNDER-SHA: the founder patch's canonical SHA-256 differs (frozen $FOUNDER_SHA925)")
        is_canonical(ws) || error("REEVAL-WIRES: the re-evaluation wires are not canonical in U_65")
        life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, ws, reeval_noise_state(reg.owner_seed, slot))
        push!(reg.founder_slots_used, Int(slot))
        return life
    end
end
# The germination wires (spec §3.1: every S92-5 arm inherits the spore's wires). NC-E3a / NC-E3b inject the S92-4 no-inheritance faults:
# an independent same-size rewiring (:independent) and the parent's wires (:parent_n).
function germ_wires_for(rec::SporeRecord, seed::Integer, gen::Integer, slot::Integer; inj::Inj925 = NOINJ925)
    if inj.germ_case === :independent                                            # NC-E3a only
        return canon_wires(fy_sample(mrng("S92-5:nc_independent", seed, gen, slot), U65, rec.child_n_edges))
    end
    inj.germ_case === :parent_n && return copy(rec.parent_wires)                # NC-E3b only
    return copy(rec.wires)
end
# G1..G31 germination: every check before the consumption mark; a failure leaves the spore unconsumed.
function germinate_structural_spore_s92_5!(reg::SporeRegistry, spore::SporeRecord, target_gen::Integer, target_slot::Integer,
                                           germ_wires; inj::Inj925 = NOINJ925)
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
        wc = inj.wires_case
        ws = wc === :germ_dup ? [(9, 9), (9, 9)] : wc === :germ_rdst ? [(9, 1)] : wc === :germ_rbdst ? [(9, RB_NODE)] :
             wc === :germ_mdsrc ? [(MD_NODE, 9)] : germ_wires                                                  # NC-E5a/b, NC-I7 only
        canon_wires(ws) == ws || error("WIRES-ORDER: the germination wires are not in canonical order")
        length(ws) == sp.child_n_edges || error("GERM-NEDGES: $(length(ws)) germination wires, the spore's child_n_edges is $(sp.child_n_edges)")
        (ws == sp.wires && wires_sha(ws) == sp.wires_sha256) || error("GERM-INHERIT: the germination wires differ from the spore's wires")
        life = _build_and_verify_germinated_life(sp.cell_rel, sp.cell_B, ws, noise_state(reg.owner_seed, target_gen, target_slot); inj = inj)
        push!(reg.consumed, id)
        return life
    end
end

# ================================================================ the engine (spec §2): _live_s92_5 (source copy of one_life.jl _live)
const AD8 = AM.AUEATabLMemAdapter(:C0_B8)
const SELF_REF = :self_body          # the reference of the individual's own body (bf_source :self_live)
# The YOKED input of (seed, g, slot) (spec §3.2): the donor flags before the circular offset, the offset, the read sequence, the
# number of donors, the donor read at each step head, and the origin metadata (only make_yoked_input builds it).
struct YokedInput
    origin_arm::String
    origin::NTuple{3,Int}
    flags::Vector{Bool}
    off::Int
    seq::Vector{Bool}
    n_donors::Int
    donor_at::Vector{Int}
    digest::String
end
function yoked_digest(origin_arm, origin, flags, off, n_donors, donor_at)
    io = IOBuffer(); write(io, codeunits(origin_arm)); for v in origin; write(io, htol(Int64(v))); end
    write(io, UInt8.(flags)); write(io, htol(Int64(off)), htol(Int64(n_donors))); for v in donor_at; write(io, htol(Int64(v))); end
    return bytes2hex(sha256(take!(io)))
end
# One run configuration: the settlement owner, the body-flag source, the division mode and the donor input (YOKED only).
struct RunCfg
    arm::String
    is_mut::Bool
    bf_source::Symbol        # :self_live | :off_zero | :yoked_donor
    div_mode::Symbol         # :normal | :forced_div | :no_div | :md_rb_off | :oracle_body (donors)
    donor::Union{Nothing,YokedInput}
end
cfg_arm(a::ArmCfg; donor = nothing) = RunCfg(a.name, a.is_mut, a.bf_source, :normal, donor)
cfg_reeval(c::ReevalCond; donor = nothing) = RunCfg(REEVAL_ARM_NAME, false, c.bf_source, c.div_mode, donor)
const CFG_FOUNDER = RunCfg(FOUNDER_ARM.name, false, :off_zero, :normal, nothing)
const CFG_DONOR = RunCfg(DONOR_ARM.name, false, :off_zero, :oracle_body, nothing)
# the counterfactual state of :md_rb_off (old_no_rb, prev_no_rb; rb ~> md route of the wiring)
mutable struct CFState
    old::Vector{Bool}
    prev::Vector{Bool}
    route::Bool
end
mutable struct H925
    draw::Any
    s::Int
    arm::String
    bf_source::Symbol
    donor::Any
    explore::Bool
    div_mode::Symbol
    inj::Inj925
    flip::Bool
    min_B_pre::Float64
    divisible::Bool
    bf_step::Bool
    bf_used::Symbol
    bf_ref::Any
    allow_div::Bool
    harvest::Float64
    kc::Float64
    mcost::Float64
    nk_active::Int
    n_md::Int
    nk::Int
    acting::Vector{Int}
    d::Vector{Float64}
    ndiv::Int
    ndq::Int
    st_pre::Any
    pred_pre::Any
    life_pre::Any
    ru_s::UInt64
    cf::Any
    nw_no_rb::Vector{Bool}
end
H925(draw, s::Integer, cfg::RunCfg; inj::Inj925 = NOINJ925, flip::Bool = false) =
    H925(draw, Int(s), cfg.arm, cfg.bf_source, cfg.donor, !inj.explore_off, cfg.div_mode, inj, flip, NaN, false, false, :none, nothing,
         true, 0.0, 0.0, 0.0, 0, 0, 0, Int[], Float64[], 0, 0, nothing, nothing, nothing, UInt64(0), nothing, Bool[])

# The step head (inserted after `body` of _live, before step_s91b! and the matter step): explore asserted, min_B_pre over the live cells,
# the divisible-cell flag, the body flag read from its source (the source and the reference recorded), and the st_pre snapshot.
function s925_head!(hx::H925, circuit, w, body)
    hx.explore === true || error("INTERO-EXPLORE: explore = $(hx.explore) (md is driven only through its stale in-edges; explore = true is required)")
    if hx.inj.future_bf                                                             # NC-I4 only: the matter-updated (future) state
        wf = deepcopy(w); LabCore.step!(wf, ())
        fb = [wf.B[i] for i in eachindex(wf.C) if wf.C[i] != 0]
        hx.min_B_pre = isempty(fb) ? Inf : minimum(fb)
    else
        hx.min_B_pre = minimum(w.B[i] for i in body)
    end
    hx.divisible = any(i -> w.C[i] != 0 && w.B[i] >= THETA_DIV, eachindex(w.C))
    inj = hx.inj; src = hx.bf_source
    src === :off_zero && inj.off_case === :self_source && (src = :self_live)          # NC-I1 only
    src === :yoked_donor && inj.yoked_case === :self_source && (src = :self_live)     # NC-I2 only
    self = hx.min_B_pre < BODY_FLAG_THRESH
    if src === :self_live
        v = self; used = :self_live; ref = SELF_REF
    elseif src === :off_zero
        v = inj.off_case === :true_value; used = :off_zero; ref = nothing             # NC-I1 :true_value only gives true
    elseif src === :yoked_donor
        if inj.yoked_case === :self_ref                                               # NC-I2 only: tagged yoked, reads its own body
            v = self; used = :yoked_donor; ref = SELF_REF
        else
            v = hx.donor.seq[hx.s+1]; used = :yoked_donor; ref = hx.donor
        end
    else
        error("INTERO-SOURCE: unknown body-flag source $src")
    end
    hx.flip && (v = true)        # the 1-bit rb flip diagnosis (spec §5.1 3) and the unit tests: the body flag set on this step only
    hx.bf_step = v; hx.bf_used = used; hx.bf_ref = ref
    if hx.div_mode === :md_rb_off
        hx.st_pre = (q = copy(circuit.q), sg = copy(circuit.sg), h = copy(circuit.h), lastM = circuit.lastM === nothing ? nothing : copy(circuit.lastM),
                     t = circuit.t, active = copy(circuit.active), prev = circuit.prev === nothing ? nothing : copy(circuit.prev))
    end
    return nothing
end
# After the patch acts of _live (read-only record; NC-I6 :mcost charges md as a patch act).
function s925_after_acting!(hx::H925, b, out, acting)
    if hx.inj.md_side === :mcost                                                      # NC-I6 only
        for m in out.acting; (b.kind[m] == 'M' && b.patch[m] == MD_PATCH) && push!(acting, 1); end
    end
    hx.acting = copy(acting); hx.d = copy(out.d)
    return nothing
end
# The upkeep count: nk = nk_active + n_md (spec §2, every arm and condition).
function s925_nk!(hx::H925, b, circuit, nk_active::Int)
    n_md = count(e -> e[2] == MD_NODE, b.edges)
    hx.nk_active = nk_active; hx.n_md = n_md
    inj = hx.inj
    nk = nk_active + n_md
    inj.free_md && (nk = nk_active)                                                       # NC-I8 only
    inj.md_side === :kc_on_fire && (nk = nk_active + (circuit.active[MD_NODE] ? n_md : 0))  # NC-I6 only
    if inj.bill_skew !== :none && hx.arm == inj.bill_skew_arm                              # NC-I9 only
        nk = inj.bill_skew === :md ? nk_active : nk_active + n_md + 1
    end
    hx.nk = nk
    return nk
end
# The draw hook of the counterfactual: pred_pre (saved before the step), the step-fixed ru[s + 1], exp_step = s; a fresh box (read only).
cf_draw(hx::H925) = AM._make_draw(AM._Box(AM.NOREC), AD8,
                                  AM.AUEATabLMemState(hx.life_pre, hx.pred_pre, MC.MemoryState(), AD8.cfg, hx.s, AM.NOPENDING, AM.NOREC), hx.ru_s)
# The circuit step of core/circuit.jl:122-170 up to nw (contrast :bin3, explore, memory, orient, idle_first, core_gate on; sil empty;
# rest_off off), from a snapshot sp of (q, sg, h, lastM, t) and the given old / prev vectors; receptors (kind R) take recv[u], the body
# receptor (feat -1) rb_val; the candidate competition with rank (pv from old), idle_first (sp.lastM, zeros when nothing) and the draw.
function nw_replica(b::LabCore.Circuit, sp, old::AbstractVector{Bool}, prev::AbstractVector{Bool}, recv::AbstractVector{Bool}, rb_val::Bool,
                    drawf, y3)
    n = length(b.names); ne = length(b.edges); now = sp.t + 1; FORGET = LabCore.FORGET
    onset = [b.kind[u] == 'R' && old[u] && !prev[u] for u in 1:n]
    idle(u) = b.kind[u] == 'M' && b.patch[u] <= 2 && sp.lastM !== nothing && now - sp.lastM[u] > FORGET
    stale = [b.kind[u] != 'R' && !isempty(b.ins[u]) && (idle(u) || all(k -> sp.q[k] == 0 && sp.sg[k] == 0, b.ins[u])) for u in 1:n]
    total = zeros(Int, n); conf = zeros(Int, n); habit = zeros(Int, n); drove = falses(ne)
    for (k, (a, c, w)) in enumerate(b.edges)
        if (sp.q[k] >= 1 || sp.sg[k] >= 1 || stale[c] || (onset[a] && sp.q[k] == 0 && sp.sg[k] == 0 && sp.h[k] == 0)) && old[a]
            total[c] += w
            if sp.q[k] >= 1; conf[c] += w; elseif sp.sg[k] >= 1; habit[c] += w; end
            drove[k] = true
        end
    end
    nw = Vector{Bool}(undef, n)
    for u in 1:n
        nw[u] = b.kind[u] == 'R' ? (b.feat[u] == -1 ? rb_val : recv[u]) : total[u] >= b.theta[u]
    end
    for u in 1:n
        (b.kind[u] == 'M' && (b.patch[u] <= 2 || b.patch[u] == 4) && nw[u]) || continue
        any(k -> drove[k] && b.kind[b.edges[k][1]] == 'C', b.ins[u]) || (nw[u] = false)
    end
    motors = [u for u in 1:n if b.kind[u] == 'M']
    cand = [m for m in motors if nw[m] && (b.patch[m] <= 2 || b.patch[m] == 4)]
    lastM = sp.lastM === nothing ? zeros(Int, n) : sp.lastM
    win = 0
    if length(cand) > 1
        key(m) = conf[m] * 1_000_000 + habit[m] * 1_000 + total[m]
        function rank(cs)
            best = maximum(key, cs); tied = [m for m in cs if key(m) == best]; pv = [m for m in tied if old[m]]
            pool = isempty(pv) ? tied : pv
            return pool[argmin([b.patch[m] for m in pool])]
        end
        win = rank(cand)
        idl = [m for m in cand if now - lastM[m] > FORGET]
        isempty(idl) || (win = rank(idl))
        dcs = isempty(idl) ? cand : idl
        win = drawf(cand, dcs, win, key, b, conf, habit, total, y3, old)
        for m in cand; m != win && (nw[m] = false); end
    end
    return (nw = nw, win = win, cand = cand)
end
# The division gate (inserted before step!(w, ...) of _live, after the KC / MCOST / pools; spec §2).
function s925_gate!(hx::H925, circuit, b, y)
    m = hx.div_mode
    m === :normal && return (hx.inj.normal_nodiv ? false : !circuit.active[MD_NODE])    # NC-I5 only: false while md is off
    m === :forced_div && return true
    m === :no_div && return false
    m === :oracle_body && return !(hx.min_B_pre < BODY_FLAG_THRESH)
    m === :md_rb_off || error("DIV-GATE: unknown division mode $m")
    sp = hx.st_pre; cf = hx.cf; y3 = [y[1], y[2], 0.0]
    nwl = circuit.active
    # the replica of the live step (the same inputs give circuit.active bit for bit; checked every step)
    rep = nw_replica(b, sp, sp.active, sp.prev === nothing ? sp.active : sp.prev, nwl, hx.bf_step, cf_draw(hx), y3)
    rep.nw == nwl || error("MDRBOFF-REPLICA: the replica of the live circuit step differs from circuit.active at step $(hx.s)")
    # the counterfactual: rb fixed false, old_no_rb / prev_no_rb, st_pre, pred_pre and the step-fixed ru[s + 1]
    c = nw_replica(b, sp, cf.old, cf.prev, nwl, false, cf_draw(hx), y3)
    nwn = c.nw
    hx.inj.cf_shortcircuit && (nwn[MD_NODE] = nwl[MD_NODE])                            # NC-I11 (b) only
    hx.inj.cf_over && (nwn[MD_NODE] = nwl[MD_NODE] && !sp.active[RB_NODE])             # NC-I11 (a) only
    (cf.route || nwn[MD_NODE] === nwl[MD_NODE]) ||
        error("MDRBOFF-COUNTER: the wiring has no rb ~> md route but nw_no_rb[md] = $(nwn[MD_NODE]) != nw_live[md] = $(nwl[MD_NODE]) at step $(hx.s)")
    cf.prev = cf.old; cf.old = nwn; hx.nw_no_rb = copy(nwn)
    return !nwn[MD_NODE]
end
# the division decision (matter.jl step!): may_divide is asked once per live cell with B >= THETA_DIV after the metabolism (a read-only
# count of the decision-time divisible cells)
s925_may!(hx::H925) = (hx.ndq += 1; hx.allow_div)
function rep1(f, anchor, new)
    n = length(findall(anchor, f)); n == 1 || error("anchor occurs $n times: $anchor")
    return replace(f, anchor => new)
end
function _s92_5_live_source()
    src = read(joinpath(LAB925, "core", "one_life.jl"), String)
    i = findfirst("function _live(s::OneLife{L}, g,", src); i === nothing && error("anchor: _live")
    j = findnext("\nend\n", src, i[1]); f = src[i[1]:j[end]]
    f = rep1(f, "function _live(s::OneLife{L}, g,", "function _live_s92_5(hx, s::OneLife{L}, g,")
    a = "    body = [i for i in eachindex(w.C) if w.C[i] != 0]\n"
    f = rep1(f, a, a * "    s925_head!(hx, circuit, w, body)\n")
    f = rep1(f, "out = step!(circuit, b, [y[1], y[2], 0.0]; noise = noise,",
                "out = LabCore.step_s91b!(circuit, b, [y[1], y[2], 0.0]; draw = hx.draw, body_flag = hx.bf_step, explore = hx.explore, noise = noise,")
    a = "    acting = [b.patch[m] for m in out.acting if b.patch[m] <= 2]; d = out.d\n"
    f = rep1(f, a, a * "    s925_after_acting!(hx, b, out, acting)\n")
    f = rep1(f, "    nk = count(k -> circuit.q[k] >= 1 || circuit.sg[k] >= 1, eachindex(circuit.q))\n",
                "    nk = s925_nk!(hx, b, circuit, count(k -> circuit.q[k] >= 1 || circuit.sg[k] >= 1, eachindex(circuit.q)))\n")
    t = "                take = min(pool[k], d[k] * U); pool[k] -= take\n"
    f = rep1(f, t, t * "                hx.harvest += take\n")
    f = rep1(f, "    port_give!(w.port, paid)\n    if !isempty(acting)\n", "    port_give!(w.port, paid)\n    hx.kc += paid\n    if !isempty(acting)\n")
    f = rep1(f, "        port_give!(w.port, paid)\n    end\n", "        port_give!(w.port, paid)\n        hx.mcost += paid\n    end\n")
    f = rep1(f, "    step!(w, ())\n", "    hx.allow_div = s925_gate!(hx, circuit, b, y)\n    born0 = w.born\n" *
                                    "    step!(w, (), LabCore.Ctl(may_divide = _ -> s925_may!(hx)))\n    hx.ndiv = w.born - born0\n")
    return f
end
const S925_LIVE_SRC = try; _s92_5_live_source(); catch e; bootstrap_fail925(e, "core/one_life.jl"); end
module S925Live
import Main.LabCore
import Main.LabCore: Mulberry, step!, port_give!, port_take!, state_int32
import Main.AdapterAUEATabLMem: OneLife
import Main: s925_head!, s925_after_acting!, s925_nk!, s925_gate!, s925_may!
end
try; Core.eval(S925Live, Meta.parse(S925_LIVE_SRC)); catch e; bootstrap_fail925(e, "core/one_life.jl (_live source copy)"); end

const NLIVE925 = Threads.Atomic{Int}(0)
const NDETECT925 = Threads.Atomic{Int}(0)
live925(hx, life, g) = (Threads.atomic_add!(NLIVE925, 1);
                        Base.invokelatest(S925Live._live_s92_5, hx, life, g, U_LIFE, MCOST_LIFE, KC_LIFE, :bin3, true, true, false))
detect925(life) = (Threads.atomic_add!(NDETECT925, 1); AM._detect(life))
life_digest925(l, pred::AM.TabL) = bytes2hex(sha256(vcat(AM.onelife_encode(l), AM.pred_bytes(pred))))
body_cells(w) = [i for i in eachindex(w.C) if w.C[i] != 0]

# ---------------------------------------------------------------- the per-step guards (every living step of run_individual)
# The body flag: its source and reference are the configuration's (I1 / I2 / I3), min_B_pre equals the independent minimum of the
# step-head life (causal order, I4), and its value is false (off), the donor sequence's (yoked) or min_B_pre < 0.65 (self).
function check_bf!(hx::H925, cfg::RunCfg, life_head::OneLife2, s::Integer; flip_at::Integer = -1)
    want = cfg.bf_source
    tag = want === :off_zero ? "INTERO-OFF" : want === :yoked_donor ? "INTERO-YOKED" : "INTERO-SELF"
    hx.bf_used === want || error("$tag: the body flag was read from $(hx.bf_used); the source of $(cfg.arm) is $want (step $s)")
    if want === :yoked_donor
        hx.bf_ref === cfg.donor || error("$tag: the body flag reference is not the donor sequence of $(cfg.arm) ($(hx.bf_ref === SELF_REF ? "own body" : typeof(hx.bf_ref))) at step $s")
    elseif want === :self_live
        hx.bf_ref === SELF_REF || error("$tag: the body flag reference is not the own body at step $s")
    else
        hx.bf_ref === nothing || error("$tag: the off source holds a reference at step $s")
    end
    w = life_head.w
    mb = minimum(w.B[i] for i in body_cells(w))
    hx.min_B_pre === mb || error("INTERO-CAUSAL: min_B_pre $(hx.min_B_pre) != the step-head minimum $mb (computed after the matter step?) at step $s")
    ev = s == flip_at ? true : want === :off_zero ? false : want === :yoked_donor ? cfg.donor.seq[s+1] : mb < BODY_FLAG_THRESH
    hx.bf_step === ev || error("$tag: body flag $(hx.bf_step) != the expected $ev at step $s")
    return nothing
end
# The division gate against the mode (I5).
function check_div!(hx::H925, cfg::RunCfg, nl::OneLife2, s::Integer)
    m = cfg.div_mode
    hx.div_mode === m || error("DIV-GATE: the step ran in mode $(hx.div_mode), the configuration is $m")
    ev = m === :normal ? !nl.circuit.active[MD_NODE] : m === :forced_div ? true : m === :no_div ? false :
         m === :oracle_body ? !(hx.min_B_pre < BODY_FLAG_THRESH) : m === :md_rb_off ? !hx.nw_no_rb[MD_NODE] : error("DIV-GATE: mode $m")
    hx.allow_div === ev || error("DIV-GATE: allow_div $(hx.allow_div) in mode $m, the gate gives $ev (md active $(nl.circuit.active[MD_NODE])) at step $s")
    return nothing
end
# The upkeep (I8): nk_active from the circuit after the step, n_md from the wiring, md in-edges hold no q / sg (no double count),
# and the KC paid equals the independent replay of _live's payment loop on the step-head balances with KC (nk_active + n_md).
function check_kc!(hx::H925, life_head::OneLife2, nl::OneLife2, s::Integer)
    c = nl.circuit; b = life_head.b
    nka = count(k -> c.q[k] >= 1 || c.sg[k] >= 1, eachindex(c.q))
    nmd = count(e -> e[2] == MD_NODE, b.edges)
    (hx.nk_active == nka && hx.n_md == nmd) || error("KC-MD: recorded (nk_active $(hx.nk_active), n_md $(hx.n_md)) != ($nka, $nmd) at step $s")
    all(k -> b.edges[k][2] != MD_NODE || (c.q[k] == 0 && c.sg[k] == 0), eachindex(b.edges)) || error("KC-MD: an md in-edge holds q / sg at step $s")
    w = life_head.w; body = body_cells(w)
    cost = KC_LIFE * (nka + nmd); paid = 0.0
    for i in body; m = min(w.B[i], cost / length(body)); paid += m; end
    hx.kc === paid || error("KC-MD: KC paid $(hx.kc) != KC x (nk_active $nka + n_md $nmd) replayed $paid at step $s")
    return nothing
end
# The YOKED input of a run (I3): the donor metadata (origin arm YOKED_DONOR, (seed, g, slot)), the offset key, the circular read and the digest.
function check_donor(cfg::RunCfg, seed::Integer, g::Integer, slot::Integer)
    d = cfg.donor
    d isa YokedInput || error("YOKED-ORIGIN: $(cfg.arm) has no donor sequence")
    (d.origin_arm == DONOR_ARM.name && d.origin == (Int(seed), Int(g), Int(slot))) ||
        error("YOKED-ORIGIN: the donor sequence of ($seed, $g, $slot) comes from $(d.origin_arm) $(d.origin) (only YOKED_DONOR of the same (seed, g, slot))")
    (d.off == yoked_off(seed, g, slot) && length(d.flags) == T_GEN && length(d.seq) == T_GEN && length(d.donor_at) == T_GEN &&
     all(s -> d.seq[s+1] === d.flags[(s+d.off)%T_GEN+1], 0:T_GEN-1) && all(x -> 1 <= x <= d.n_donors, d.donor_at) && d.n_donors <= T_GEN &&
     yoked_digest(d.origin_arm, d.origin, d.flags, d.off, d.n_donors, d.donor_at) == d.digest) ||
        error("YOKED-ORIGIN: the donor sequence of ($seed, $g, $slot) is not the circular read of its donor flags")
    return nothing
end

# One individual for `steps` steps from s0 (S48 §3.2 order): (1) dead: returned as it is; (2) alive flag with an empty body: the detection
# only; (3) the living step (_live_s92_5 + the TabL update on drawn steps) with the guards; a step that leaves the body empty is the dying
# step: no cut, the detection follows at once; (4) otherwise the settlement attempt at the step end (settle = true).
# Meters per phase (supply / depl / recov): steps with a divisible cell at the step head, of those with allow_div = false (suppression),
# body-flag ON steps and living steps. heads > 0: the step heads with body_flag false and a divisible cell (rb flip diagnosis), at most
# `heads`. trace: per step (s, body flag, active c1 / md, nw_no_rb c1 / md, allow_div, divisions).
function run_individual(life::OneLife2, seed::Integer, g::Integer, slot::Integer, cfg::RunCfg, reg; steps::Integer = T_GEN,
                        ru::Vector{UInt64} = tabl_stream(seed, g, slot, steps), drive = s -> gen_drive(seed, g, s),
                        t0::Integer = t_depl_start(seed, g), s0::Integer = 0, pred0 = AM.TabL(), max_emits::Integer = typemax(Int),
                        inj::Inj925 = NOINJ925, fast::Bool = true, capture_pre::Bool = false, flip_at::Integer = -1,
                        heads::Integer = 0, trace::Bool = false, settle::Bool = true)
    length(ru) >= s0 + steps || error("run_individual: rand_u64 stream shorter than $(s0 + steps)")
    cfg.bf_source === :yoked_donor && check_donor(cfg, seed, g, slot)
    pred = pred0
    emits = SporeRecord[]; preB_ok = true; prelife = nothing
    emit_seq = 0; nexec = 0; ndet = 0; ncut = 0; death = -1; deferred = 0; harvest = 0.0; kc = 0.0; kc_md = 0.0; kc_md_nom = 0.0; mcost = 0.0
    dv = zeros(Int, 3); sp = zeros(Int, 3); dq = zeros(Int, 3); spq = zeros(Int, 3); bfon = zeros(Int, 3); alv = zeros(Int, 3); md_on = 0; ndiv = 0
    probe = t0 + DEPL_LEN - 1; depl_alive = false
    cfs = cfg.div_mode === :md_rb_off ? CFState(copy(life.b.initial), copy(life.b.initial), rb_md_route(canonical_wires(life.b))) : nothing
    hs = Any[]; tr = Any[]; divbits = UInt8[]
    for s in s0:s0+steps-1
        life.dead && break
        if AM._empty_body(life)
            life = detect925(life); ndet += 1; death = s; break
        end
        gd = drive(s)
        AM._drive_ok(gd) || error("run_individual: drive $gd outside {0..5}^2 at step $s")
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        hx = H925(AM._make_draw(box, AD8, ast, ru[s+1]), s, cfg; inj = inj, flip = s == flip_at)
        if cfs !== nothing
            hx.pred_pre = deepcopy(pred); hx.life_pre = life; hx.ru_s = ru[s+1]; hx.cf = cfs
        end
        lh = life
        nl = live925(hx, life, gd); nexec += 1
        check_bf!(hx, cfg, lh, s; flip_at = flip_at)
        check_div!(hx, cfg, nl, s)
        check_kc!(hx, lh, nl, s)
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        harvest = harvest + hx.harvest; kc = kc + hx.kc; mcost = mcost + hx.mcost
        kc_md = kc_md + (hx.nk > 0 ? hx.kc * hx.n_md / hx.nk : 0.0); kc_md_nom = kc_md_nom + KC_LIFE * hx.n_md
        ph = phase_of(t0, s)
        alv[ph] += 1; bfon[ph] += hx.bf_step
        if hx.divisible
            dv[ph] += 1; hx.allow_div || (sp[ph] += 1)
        end
        if hx.ndq > 0
            dq[ph] += 1; hx.allow_div || (spq[ph] += 1)
        end
        md_on += nl.circuit.active[MD_NODE]; ndiv += hx.ndiv
        push!(divbits, UInt8(hx.allow_div))
        (heads > 0 && length(hs) < heads && !hx.bf_step && hx.divisible) && push!(hs, (s = s, life = lh, pred = ast.pred))
        trace && push!(tr, (s = s, bf = hx.bf_step, c1 = nl.circuit.active[9], md = nl.circuit.active[MD_NODE],
                            c1_no_rb = isempty(hx.nw_no_rb) ? nothing : hx.nw_no_rb[9], md_no_rb = isempty(hx.nw_no_rb) ? nothing : hx.nw_no_rb[MD_NODE],
                            allow_div = hx.allow_div, ndiv = hx.ndiv, acting = copy(hx.acting), active = copy(nl.circuit.active),
                            nw_no_rb = copy(hx.nw_no_rb), drawn = box.rec.drawn))
        life = nl
        if AM._empty_body(life)
            settle && inj.post_death_cut && try_emit_s92_5!(life, EmitCtx(seed, cfg.arm, cfg.is_mut, g, slot, emit_seq, s))   # NC-E6c only
            life = detect925(life); ndet += 1; death = s; break
        end
        if settle
            ncut += 1
            res = try_emit_s92_5!(life, EmitCtx(seed, cfg.arm, cfg.is_mut, g, slot, emit_seq, s); inj = inj, fast = fast)
            if res.status === :emitted
                preB_ok &= bits_eq(res.rec.cell_B, [life.w.B[i] for i in res.rec.sites])
                capture_pre && prelife === nothing && (prelife = life)
                reg === nothing || register_spore!(reg, res.rec)
                push!(emits, res.rec); life = res.life; emit_seq = res.rec.emit_seq
                s == probe && (depl_alive = !life.dead && !AM._empty_body(life))
                length(emits) >= max_emits && break
            elseif res.status === :port_boundary_deferred
                deferred += 1
            end
        end
        s == probe && (depl_alive = !life.dead && !AM._empty_body(life))
    end
    alive_end = !life.dead && !AM._empty_body(life)
    finite = all(isfinite, life.w.A) && all(isfinite, life.w.B) && isfinite(life.w.port.reservoir) && isfinite(life.w.port.outflow) &&
             all(isfinite, life.pool) && isfinite(harvest) && isfinite(kc) && isfinite(mcost) && isfinite(kc_md) &&
             all(r -> isfinite(r.charged_cost) && all(isfinite, r.cell_B), emits)
    return (life = life, pred = pred, emits = emits, nexec = nexec, ndet = ndet, ncut = ncut, dead = life.dead, death = death,
            deferred = deferred, harvest = harvest, kc = kc, kc_md = kc_md, kc_md_nom = kc_md_nom, mcost = mcost,
            paid = count(r -> r.billed_edges >= 1, emits), zero_cost = count(r -> r.billed_edges == 0, emits), preB_ok = preB_ok,
            n_pre = length(emits), prelife = prelife, final_digest = life_digest925(life, pred), finite = finite,
            dv = dv, sp = sp, dq = dq, spq = spq, bfon = bfon, alv = alv, md_on = md_on, ndiv = ndiv, depl_alive = depl_alive, alive_end = alive_end,
            heads = hs, trace = tr, div_digest = bytes2hex(sha256(divbits)))
end

# ================================================================ FOUNDER_PATCH (spec §2), computed once (lazily, no file read)
const FOUNDER_CACHE = Ref{Any}(nothing)
const FOUNDER_LOCK = ReentrantLock()
function compute_founder()
    st = AM.make_s91b_initial_state(FOUNDER_SEED, AD8)
    l = st.life
    l.w.spontaneous === false || error("FOUNDER: the initial world of $FOUNDER_SEED has spontaneous = $(l.w.spontaneous)")
    b = build_circuit_from_wires(STD22)
    life = OneLife2(LabCore.init(b), b, l.perm, l.noise, l.w, l.pool, l.t, l.dead, l.death)
    ru = AM.rand_u64_stream(Int(derive_u32(TAG_FOUNDER, FOUNDER_SEED)), T_GEN)
    x = run_individual(life, FOUNDER_SEED, 0, 0, CFG_FOUNDER, nothing; steps = T_GEN, ru = ru, drive = s -> AM.env_drive(:env_stat, s),
                       t0 = T_GEN, max_emits = 1, capture_pre = true)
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

# ================================================================ the YOKED donor sequences (spec §3.2)
# make_yoked_input takes (seed, g, slot) only: no lineage, arm or individual of the evaluation is an argument. Donors: FOUNDER_PATCH +
# a uniform 22-edge U_48 wiring (yoked_wires), yoked_noise, a new TabL and yoked_tabl (indexed by the donor's own step t_d), the shared
# drive of (seed, g), ORACLE_BODY division (allow_div = !(min_B_pre < 0.65)), body_flag false, NOMUT settlement (no registry); a dead
# donor is replaced by the next one (donor_idx += 1) at the next step head, so every step's flag comes from a live donor (no zero fill).
function make_yoked_input(seed::Integer, g::Integer, slot::Integer)
    seed = check_seed(seed)
    fp = founder_patch()
    dvt = drive_table(seed, g)
    flags = Vector{Bool}(undef, T_GEN); donor_at = zeros(Int, T_GEN)
    di = 0; life = nothing; pred = AM.TabL(); ru = UInt64[]; td = 0; emit_seq = 0
    for s in 0:T_GEN-1
        if life === nothing || life.dead || AM._empty_body(life)
            di += 1
            di <= T_GEN || error("YOKED-DONOR: donor_idx $di > T_GEN")
            life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, yoked_wires(seed, g, slot, di), yoked_noise_state(seed, g, slot, di))
            pred = AM.TabL(); ru = yoked_tabl_stream(seed, g, slot, di, T_GEN); td = 0; emit_seq = 0
        end
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, td, AM.NOPENDING, AM.NOREC)
        hx = H925(AM._make_draw(box, AD8, ast, ru[td+1]), td, CFG_DONOR)
        lh = life
        nl = live925(hx, life, dvt[s+1])
        check_bf!(hx, CFG_DONOR, lh, td); check_div!(hx, CFG_DONOR, nl, td); check_kc!(hx, lh, nl, td)
        flags[s+1] = hx.min_B_pre < BODY_FLAG_THRESH
        donor_at[s+1] = di
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        life = nl; td += 1
        if AM._empty_body(life)
            life = detect925(life); continue
        end
        res = try_emit_s92_5!(life, EmitCtx(seed, DONOR_ARM.name, false, g, slot, emit_seq, s))
        res.status === :emitted && (life = res.life; emit_seq = res.rec.emit_seq)
    end
    off = yoked_off(seed, g, slot)
    seq = [flags[(s+off)%T_GEN+1] for s in 0:T_GEN-1]
    return YokedInput(DONOR_ARM.name, (Int(seed), Int(g), Int(slot)), flags, off, seq, di, donor_at,
                      yoked_digest(DONOR_ARM.name, (Int(seed), Int(g), Int(slot)), flags, off, di, donor_at))
end
donor_line(d::YokedInput) = "DONOR $(d.origin[1]) $(d.origin[2]) $(d.origin[3]) $(d.n_donors) $(d.digest)"

# ================================================================ one lineage run (spec §4.1)
jaccard(a, b) = (isempty(a) && isempty(b)) ? 1.0 : length(intersect(a, b)) / length(union(a, b))
function ind_bytes(io, x)
    write(io, codeunits(x.final_digest))
    for v in (x.nexec, x.ndet, x.ncut, Int(x.dead), x.death, x.deferred, length(x.emits), x.paid, x.zero_cost, x.md_on, x.ndiv,
              Int(x.depl_alive), Int(x.alive_end), x.dv..., x.sp..., x.dq..., x.spq..., x.bfon..., x.alv...)
        write(io, htol(Int64(v)))
    end
    write(io, htol(x.harvest), htol(x.kc), htol(x.kc_md), htol(x.kc_md_nom), htol(x.mcost)); write(io, codeunits(x.div_digest))
end
strip_ind(x) = (nexec = x.nexec, ndet = x.ndet, ncut = x.ncut, dead = x.dead, death = x.death, deferred = x.deferred, harvest = x.harvest,
                kc = x.kc, kc_md = x.kc_md, kc_md_nom = x.kc_md_nom, mcost = x.mcost, n_emits = length(x.emits), paid = x.paid,
                zero_cost = x.zero_cost, preB_ok = x.preB_ok, n_pre = x.n_pre, final_digest = x.final_digest, finite = x.finite,
                dv = x.dv, sp = x.sp, dq = x.dq, spq = x.spq, bfon = x.bfon, alv = x.alv, md_on = x.md_on, ndiv = x.ndiv, depl_alive = x.depl_alive,
                alive_end = x.alive_end)
# The emergence audit of one generation's bank (spec §5.1 3 (a)): every mutation draw of a MUT settlement is a draw; the theoretical
# expectation adds 0.20 / (65 - n) for each draw whose parent lacks rb -> md (n < 65), and 0.20 x (#complement edges completing an
# rb ~> md directed path) / (65 - n) for each draw whose parent lacks a path; observed: ADD draws that created the edge / a path.
function emergence_audit(bank, is_mut::Bool)
    nd = 0; ed = 0.0; od = 0; ep = 0.0; op = 0
    is_mut || return (draws = 0, exp_direct = 0.0, obs_direct = 0, exp_path = 0.0, obs_path = 0)
    for r in bank
        nd += 1; pw = r.parent_wires; n = length(pw)
        n < NU65 || continue
        hd = (RB_NODE, MD_NODE) in pw; hp = reach_from(pw, RB_NODE)[MD_NODE]
        hd || (ed += P_ADD / (NU65 - n))
        if !hp
            cnt = count(e -> !(e in pw) && reach_from(vcat(pw, [e]), RB_NODE)[MD_NODE], U65)
            ep += P_ADD * cnt / (NU65 - n)
        end
        if r.op === :ADD
            (!hd && (RB_NODE, MD_NODE) in r.wires) && (od += 1)
            (!hp && reach_from(r.wires, RB_NODE)[MD_NODE]) && (op += 1)
        end
    end
    return (draws = nd, exp_direct = ed, obs_direct = od, exp_path = ep, obs_path = op)
end
# One (seed, arm) lineage (spec §4.1). keep_bank = false (run) keeps only the bank summary per generation; the digests are the same
# either way. donors: (seed, g, slot) -> YokedInput (the YOKED arm). muts: the cumulative ADD / DEL germinations along each ancestry.
function run_lineage(seed::Integer, arm::ArmCfg; G::Integer = G_GENS, steps::Integer = T_GEN, npop::Integer = N_POP,
                     inj::Inj925 = NOINJ925, gen0::Symbol = :random, fast::Bool = true, keep_bank::Bool = true, donors = nothing)
    seed = check_seed(seed)
    gen0 in (:random, :empty) || error("run_lineage: gen0 $gen0")
    (arm.bf_source === :yoked_donor) == (donors !== nothing) || error("run_lineage: donors are given to the YOKED arm only")
    fp = founder_patch()
    reg = SporeRegistry(seed, arm.name)
    g0w = gen0 === :empty ? [WireList() for _ in 1:npop] : gen0_set(seed; npop = npop)
    g0d = gen0_digest_of(fp.sha, g0w)
    ext = 0.0; ngerm = 0
    lives = OneLife2[]
    for slot in 1:npop
        push!(lives, germinate_founder_s92_5!(reg, slot, fp, g0w[slot]; allow_empty = gen0 === :empty, inj = inj))
        ext += CHILD_RESERVOIR; ngerm += 1
    end
    wires = copy.(g0w); src = Any[nothing for _ in 1:npop]; muts = zeros(Int, npop)
    gens = Any[]; extinct_at = -1
    dio = IOBuffer(); rio = IOBuffer()
    write(dio, codeunits(arm.name)); write(dio, htol(Int64(seed)), htol(Int64(G)), htol(Int64(steps)), htol(Int64(npop))); write(dio, codeunits(g0d))
    for g in 0:G-1
        dvt = drive_table(seed, g); t0 = t_depl_start(seed, g)
        inds = Any[]
        idig = [bytes2hex(sha256(AM.onelife_encode(l))) for l in lives]
        for k in eachindex(lives)
            d = donors === nothing ? nothing : donors[(seed, g, k)]
            d === nothing || write(dio, codeunits(d.digest))
            push!(inds, run_individual(lives[k], seed, g, k, cfg_arm(arm; donor = d), reg; steps = steps, drive = s -> dvt[s+1], t0 = t0,
                                       inj = inj, fast = fast))
        end
        bank = sort(SporeRecord[r for x in inds for r in x.emits]; by = r -> r.spore_id)
        aud = emergence_audit(bank, arm.is_mut)
        sel = Int[]; nl = OneLife2[]; nw = WireList[]; ns = Any[]; nm = Int[]
        if isempty(bank)
            extinct_at < 0 && (extinct_at = g)
        elseif g < G - 1
            sel = transfer_order(seed, arm, g, length(bank); npop = npop)
            for (j, bi) in enumerate(sel)
                rec = bank[bi]
                gw = germ_wires_for(rec, seed, g + 1, j; inj = inj)
                push!(nl, germinate_structural_spore_s92_5!(reg, rec, g + 1, j, gw; inj = inj))
                ext += CHILD_RESERVOIR; ngerm += 1
                push!(nw, gw); push!(ns, (id = rec.spore_id, op = rec.op, parent_wires = rec.parent_wires, spore_wires = rec.wires,
                                          billed = rec.billed_edges))
                push!(nm, muts[rec.parent_slot] + (rec.op === :NONE ? 0 : 1))
            end
        end
        write(dio, htol(Int64(g)), htol(Int64(length(lives))), htol(Int64(length(bank))), htol(Int64(length(sel))))
        for x in inds; ind_bytes(dio, x); end
        for i in sel; write(dio, htol(Int64(i))); end
        for ws in nw; wbytes(dio, ws); end
        for r in bank; rec_bytes(rio, r); end
        push!(gens, (g = g, N = length(lives), t0 = t0, idig = idig, wires = wires, src = src, muts = muts, inds = [strip_ind(x) for x in inds],
                     bank = keep_bank ? bank : SporeRecord[], nbank = length(bank), aud = aud,
                     blite = [(parent_slot = r.parent_slot, charged_cost = r.charged_cost, billed = r.billed_edges, op = r.op) for r in bank],
                     sel = sel))
        lives = nl; wires = nw; src = ns; muts = nm
    end
    write(dio, htol(ext), htol(Int64(ngerm)))
    sp = [sum((x.paid for x in gs.inds); init = 0) for gs in gens]
    Ng = [gs.N for gs in gens]
    terms = [log((1 + sp[k]) / (1 + Ng[k])) for k in eachindex(sp)]
    act = [terms[k] for k in eachindex(sp) if Ng[k] > 0]
    finite = all(gs -> all(x -> x.finite, gs.inds), gens) && isfinite(ext) && all(isfinite, terms)
    return (seed = seed, arm = arm.name, G = Int(G), npop = Int(npop), gens = gens, spores_g = sp, N_g = Ng,
            g0_wires = g0w, zc_g = [sum((x.zero_cost for x in gs.inds); init = 0) for gs in gens], bank_g = [gs.nbank for gs in gens],
            alive_g = [sum((x.nexec for x in gs.inds); init = 0) for gs in gens], dead_g = [count(x -> x.dead, gs.inds) for gs in gens],
            trunc_g = [count(x -> !x.dead, gs.inds) for gs in gens], deferred_g = [sum((x.deferred for x in gs.inds); init = 0) for gs in gens],
            cum_spores = sum(sp), zero_cost = sum(sum((x.zero_cost for x in gs.inds); init = 0) for gs in gens),
            extinct = extinct_at >= 0, extinct_at = extinct_at, ext_capital = ext, germinated_total = ngerm, gen0_digest = g0d,
            founder_sha = fp.sha, L_growth = sum(terms) / G, L_active = isempty(act) ? nothing : sum(act) / length(act),
            log1p_cum = log1p(sum(sp)), records_digest = bytes2hex(sha256(take!(rio))), digest = bytes2hex(sha256(take!(dio))),
            steps_total = sum(sum((x.nexec for x in gs.inds); init = 0) for gs in gens), finite = finite)
end
ledger_ok(r) = r.ext_capital === r.germinated_total * CHILD_RESERVOIR

# ================================================================ re-evaluation (spec §3.3)
# The dominant wiring of a generation's germinated individuals: the most frequent wire set, ties to the lexicographically smallest
# canonical edge list; nothing when no individual germinated.
function dominant_wireset(wl)
    isempty(wl) && return nothing
    c = Dict{WireList,Int}()
    for w in wl; is_canonical(w) || error("DOMINANT: a wire set is not canonical"); c[w] = get(c, w, 0) + 1; end
    m = maximum(values(c))
    return copy(minimum([w for (w, n) in c if n == m]))
end
final_wires(r) = r.gens[r.G].wires
# W_live_final (INTERO_LIVE_MUT) and W_nomut_final (INTERO_LIVE_NOMUT) of a seed at g_final = G - 1.
function reeval_sources(R, seed::Integer)
    rl = R[(ARM_LIVE.name, seed)]; rn = R[(ARM_NOMUT.name, seed)]
    rl.G == rn.G || error("REEVAL-TARGET: generation counts differ")
    return (W_live = dominant_wireset(final_wires(rl)), W_nomut = dominant_wireset(final_wires(rn)))
end
# The wiring of a condition (spec §3.3): DROP_RB removes every rb-source edge; DROP_NONRB removes min(k_rb, n_nonrb) non-rb edges drawn
# uniformly without replacement by reeval_drop_nonrb(seed); NOMUT_REF uses W_nomut_final; the others W_live_final.
function cond_wires(c::ReevalCond, W_live, W_nomut, seed::Integer)
    c === RC_NOMUTREF && return W_nomut
    W_live === nothing && return nothing
    c === RC_DROPRB && return WireList([e for e in W_live if e[1] != RB_NODE])
    if c === RC_DROPNON
        nonrb = [e for e in W_live if e[1] != RB_NODE]; krb = count(e -> e[1] == RB_NODE, W_live)
        drop = fy_sample(mrng(TAG_RDROP, seed), nonrb, min(krb, length(nonrb)))
        return canon_wires([e for e in W_live if !(e in drop)])
    end
    return copy(W_live)
end
reeval_jobs_of(seed, src) = [(seed, c.name, cond_wires(c, src.W_live, src.W_nomut, seed)) for c in RC_ALL]
const REEVAL_NONE = (paid_spores = 0, valid = true, missing_source = true, digest = "NONE", wires_sha = "NONE", n_edges = -1, alive_steps = 0,
                     zero_cost = 0, alive_end = 0, depl_alive = 0, finite = true, dv = [0, 0, 0], sp = [0, 0, 0], dq = [0, 0, 0], spq = [0, 0, 0], bfon = [0, 0, 0],
                     alv = [0, 0, 0], md_on = 0, ndiv = 0, div_digest = "NONE", flip = nothing, kc_md_nom = 0.0, germinated = 0, ext_capital = 0.0)
# The external capital ledger of a re-evaluation: ext_capital == germinated x CHILD_RESERVOIR exactly; a missing source germinates none.
reeval_ledger_ok(x) = x.ext_capital === x.germinated * CHILD_RESERVOIR && (x.missing_source ? x.germinated == 0 : x.germinated >= 1)
# The 1-bit rb flip diagnosis (spec §5.1 3) on one representative step head (s, life, pred) of REEVAL_LIVE: two branches of 4 steps
# s..s+3 (or fewer before T_GEN), the same state, drive, clock, noise, TabL draws and settlement; the flipped branch has body_flag true on
# step s only. Returned: md at s + 1 (direct), md at s + 1..s + 3 (indirect), divisions at s + 1 alone (div1) and over s + 1..s + 3 (div),
# per branch (base, flip).
flip_divs(tr, s) = (t1 = sum((e.ndiv for e in tr if e.s == s + 1); init = 0), t13 = sum((e.ndiv for e in tr if s + 1 <= e.s <= s + 3); init = 0))
function flip_branches(h, seed::Integer, slot::Integer, ru, dvt, t0)
    n = min(4, T_GEN - h.s)
    cfg = cfg_reeval(RC_LIVE)
    br(fa) = run_individual(h.life, seed, REEVAL_GEN, slot, cfg, nothing; steps = n, ru = ru, drive = s -> dvt[s+1], t0 = t0, s0 = h.s,
                            pred0 = h.pred, flip_at = fa, trace = true)
    a = br(-1); b = br(h.s)
    md(x, t) = (i = findfirst(e -> e.s == t, x.trace); i === nothing ? false : x.trace[i].md)
    da = flip_divs(a.trace, h.s); db = flip_divs(b.trace, h.s)
    return (direct = (md(a, h.s + 1), md(b, h.s + 1)), indirect = ([md(a, t) for t in h.s+1:h.s+3], [md(b, t) for t in h.s+1:h.s+3]),
            div1 = (da.t1, db.t1), div = (da.t13, db.t13))
end
function flip_summary(fl)
    isempty(fl) && return (heads = 0, direct_diff = 0, indirect_diff = 0, md_flip_on = 0, md_base_on = 0, div_base = 0, div_flip = 0,
                           div1_base = 0, div1_flip = 0)
    return (heads = length(fl), direct_diff = count(f -> f.direct[1] != f.direct[2], fl),
            indirect_diff = count(f -> f.indirect[1] != f.indirect[2], fl), md_flip_on = count(f -> f.direct[2], fl),
            md_base_on = count(f -> f.direct[1], fl), div_base = sum(f.div[1] for f in fl), div_flip = sum(f.div[2] for f in fl),
            div1_base = sum(f.div1[1] for f in fl), div1_flip = sum(f.div1[2] for f in fl))
end
# run_reeval (spec §3.3): FOUNDER_PATCH + wires in N_REEVAL slots, T_GEN steps, NOMUT (REEVAL_NOMUT, its own registry), the drive of
# (seed, 32), noise reeval_noise (seed, slot), TabL draws reeval_tabl (seed, slot); every condition shares every key. The digest covers
# the trajectory (not the condition's name), so equal dynamics give equal digests. wires === nothing: REEVAL_NONE.
function run_reeval(seed::Integer, cond::ReevalCond, wires; donors32 = nothing, steps::Integer = T_GEN, npop::Integer = N_REEVAL,
                    inj::Inj925 = NOINJ925)
    seed = check_seed(seed)
    wires === nothing && return REEVAL_NONE
    ws = canon_wires(wires)
    (cond.bf_source === :yoked_donor) == (donors32 !== nothing) || error("run_reeval: donors are given to REEVAL_YOKED only")
    fp = founder_patch()
    reg = SporeRegistry(seed, REEVAL_ARM_NAME)
    dvt = drive_table(seed, REEVAL_GEN); t0 = t_depl_start(seed, REEVAL_GEN)
    dio = IOBuffer()
    write(dio, htol(Int64(seed)), htol(Int64(shift_stat(seed, REEVAL_GEN))), htol(Int64(t0)), htol(Int64(shift_depl(seed, REEVAL_GEN))),
          htol(Int64(steps)), htol(Int64(npop)))
    write(dio, codeunits(fp.sha)); wbytes(dio, ws)
    paid = 0; zc = 0; st = 0; alive = 0; dal = 0; fin = true; dv = zeros(Int, 3); spv = zeros(Int, 3); dqv = zeros(Int, 3); spqv = zeros(Int, 3); bfon = zeros(Int, 3); alv = zeros(Int, 3)
    md_on = 0; ndiv = 0; dd = IOBuffer(); fl = Any[]; kmd = 0.0; ext = 0.0; ngerm = 0
    for slot in 1:npop
        life = germinate_reeval_s92_5!(reg, slot, fp, ws)
        ext += CHILD_RESERVOIR; ngerm += 1
        ru = reeval_tabl_stream(seed, slot, steps)
        d = donors32 === nothing ? nothing : donors32[slot]
        x = run_individual(life, seed, REEVAL_GEN, slot, cfg_reeval(cond; donor = d), reg; steps = steps, ru = ru, drive = s -> dvt[s+1],
                           t0 = t0, inj = inj, heads = cond === RC_LIVE ? 5 : 0)
        all(r -> r.op === :NONE && r.rng_calls == 0 && r.wires == ws && r.parent_wires == ws, x.emits) ||
            error("REEVAL-NOMUT: a re-evaluation settlement changed the wires or drew a mutation")
        ind_bytes(dio, x); for r in x.emits; rec_bytes(dio, r); end
        paid += x.paid; zc += x.zero_cost; st += x.nexec; alive += x.alive_end; dal += x.depl_alive; fin &= x.finite
        dv .+= x.dv; spv .+= x.sp; dqv .+= x.dq; spqv .+= x.spq; bfon .+= x.bfon; alv .+= x.alv; md_on += x.md_on; ndiv += x.ndiv; kmd += x.kc_md_nom
        write(dd, codeunits(x.div_digest))
        if cond === RC_LIVE
            for h in x.heads; push!(fl, flip_branches(h, seed, slot, ru, dvt, t0)); end
        end
    end
    length(reg.founder_slots_used) == npop == ngerm || error("REEVAL-SLOT: $(length(reg.founder_slots_used)) slots germinated")
    return (paid_spores = paid, valid = true, missing_source = false, digest = bytes2hex(sha256(take!(dio))), wires_sha = wires_sha(ws),
            n_edges = length(ws), alive_steps = st, zero_cost = zc, alive_end = alive, depl_alive = dal, finite = fin && isfinite(kmd),
            dv = dv, sp = spv, dq = dqv, spq = spqv, bfon = bfon, alv = alv, md_on = md_on, ndiv = ndiv, div_digest = bytes2hex(sha256(take!(dd))),
            flip = cond === RC_LIVE ? flip_summary(fl) : nothing, kc_md_nom = kmd, germinated = ngerm, ext_capital = ext)
end
# The re-evaluation ledger by condition (spec §4.1): pairs (condition name, result); executed / missing runs, real germinations, external
# capital and the per-run ledger check, per condition in RC_ALL order and in total.
function reeval_ledger_lines(pairs)
    ls = String[]
    tot = (exec = 0, miss = 0, germ = 0, ext = 0.0, ok = 0, n = 0)
    for c in RC_ALL
        xs = [x for (nm, x) in pairs if nm == c.name]
        ne = count(x -> !x.missing_source, xs); nm = count(x -> x.missing_source, xs)
        ng = sum((x.germinated for x in xs); init = 0); ex = sum((x.ext_capital for x in xs); init = 0.0); nok = count(reeval_ledger_ok, xs)
        push!(ls, "  $(rpad(c.name, 18)) executed=$ne missing=$nm germinated=$ng ext_capital=$(fmtv(ex)) (= germinated x $(CHILD_RESERVOIR): " *
                  "$(ex === ng * CHILD_RESERVOIR)) ledger_ok=$nok/$(length(xs)) per-run germinated=$([x.germinated for x in xs])")
        tot = (exec = tot.exec + ne, miss = tot.miss + nm, germ = tot.germ + ng, ext = tot.ext + ex, ok = tot.ok + nok, n = tot.n + length(xs))
    end
    pushfirst!(ls, "re-evaluation ledger: executed $(tot.exec)/$(tot.n), missing $(tot.miss)/$(tot.n), total germinated $(tot.germ), " *
                   "total ext_capital $(fmtv(tot.ext)) (= total germinated x $(CHILD_RESERVOIR): $(tot.ext === tot.germ * CHILD_RESERVOIR)), ledger_ok $(tot.ok)/$(tot.n)")
    return (lines = ls, tot = tot)
end
# The 4-case rule of Delta_transgressive (spec §3.3): m = reeval(W_live_final, REEVAL_LIVE), c = reeval(W_nomut_final, REEVAL_NOMUT_REF).
function reeval_delta(m, c)
    if !m.missing_source && !c.missing_source
        d = m.paid_spores - c.paid_spores
        return (case = :both_alive, delta = d, win = d > 0, nomut_extinct_win = false)
    elseif m.missing_source && !c.missing_source
        return (case = :live_missing, delta = 0 - c.paid_spores, win = false, nomut_extinct_win = false)
    elseif !m.missing_source && c.missing_source
        d = m.paid_spores - 0
        return (case = :nomut_missing, delta = d, win = d > 0, nomut_extinct_win = d > 0)
    end
    return (case = :both_missing, delta = 0, win = false, nomut_extinct_win = false)
end
flip_text(f) = f === nothing ? "" : " flip[$(f.heads) $(f.direct_diff) $(f.indirect_diff) $(f.md_base_on) $(f.md_flip_on) $(f.div_base) $(f.div_flip) $(f.div1_base) $(f.div1_flip)]"
reeval_line(seed, which, wires, x) = "REEVAL $seed $which $(wires === nothing ? "NONE" : wires_sha(canon_wires(wires))) $(x.paid_spores) $(x.alive_steps) " *
                                     "$(x.alive_end) $(x.depl_alive) $(x.digest) $(x.div_digest)$(flip_text(x.flip))"

# Dynamic worker pool (a Channel of job indices, nthreads tasks); results in job order; a job's error is rethrown unwrapped, the first
# failing index first (deterministic).
function tmap925(f, xs)
    out = tmap_try925(f, xs)
    for o in out; o[1] || throw(o[2]); end
    return [o[2] for o in out]
end
function tmap_try925(f, xs)
    n = length(xs); out = Vector{Any}(undef, n)
    ch = Channel{Int}(n); for i in 1:n; put!(ch, i); end; close(ch)
    @sync for _ in 1:max(1, min(Threads.nthreads(), n))
        Threads.@spawn for i in ch
            out[i] = try; (true, f(xs[i])); catch e; (false, e); end
        end
    end
    return out
end
# The donor sequences of seeds x gens x slots 1..12 (threaded by (seed, g); a Dict (seed, g, slot) -> YokedInput).
function make_donors(seeds, gens; threaded::Bool = true, reverse_order::Bool = false)
    jobs = [(s, g) for s in seeds for g in gens]
    f(j) = [make_yoked_input(j[1], j[2], slot) for slot in 1:N_POP]
    res = threaded ? tmap925(f, jobs) : (reverse_order ? reverse([f(j) for j in reverse(jobs)]) : [f(j) for j in jobs])
    D = Dict{NTuple{3,Int},YokedInput}()
    for (j, v) in zip(jobs, res), (slot, d) in enumerate(v); D[(j[1], j[2], slot)] = d; end
    return D
end
donors_for_lineage(D, seed) = Dict(k => v for (k, v) in D if k[1] == seed && k[2] < REEVAL_GEN)
donors32_of(D, seed) = Dict(slot => D[(seed, REEVAL_GEN, slot)] for slot in 1:N_REEVAL)

# ================================================================ fixtures (test seed 929501 only)
const TS = 929501
function synth_world(cells; reservoir = 300.0)
    w = LabCore.make_world(; reservoir = reservoir, spontaneous = false)
    for (x, y, b) in cells; i = site(x, y); w.B[i] = Float64(b); w.C[i] = 0x01; end
    return w
end
function synth_life(w, wires; noise_seed = TS)
    b = build_circuit_from_wires(wires)
    return OneLife2(LabCore.init(b), b, copy(PERM17), LabCore.state_int32(LabCore.Mulberry(noise_seed)), w, [0.0, 0.0], 0, false, nothing)
end
const DISTINCT7 = [0.61, 0.62, 0.63, 0.6, 0.6, 0.6, 0.6]
line7(; reservoir = 300.0, vals = fill(0.6, 7)) = synth_world([(x, 8, vals[x-3]) for x in 4:10]; reservoir = reservoir)
mkctx(arm::ArmCfg; seed = TS, gen = 0, slot = 1, emit_seq = 0, step = 0) = EmitCtx(seed, arm.name, arm.is_mut, gen, slot, emit_seq, step)
first_u(seed, gen, slot, next_seq) = mrng(TAG_MUT, seed, gen, slot, next_seq)()
function find_seq(pred; seed = TS, gen = 0, slot = 1)
    for es in 0:100_000
        pred(first_u(seed, gen, slot, es + 1)) && return es
    end
    error("find_seq: no key")
end
seq_del(; kw...) = find_seq(u -> u < P_DEL; kw...)
seq_add(; kw...) = find_seq(u -> P_DEL <= u < P_MUT; kw...)
seq_none(; kw...) = find_seq(u -> u >= P_MUT; kw...)
function synth_spore(arm::ArmCfg, wires; gen = 0, slot = 1, emit_seq = 0, vals = DISTINCT7, seed = TS)
    x = try_emit_s92_5!(synth_life(line7(; vals = vals), wires), mkctx(arm; seed = seed, gen = gen, slot = slot, emit_seq = emit_seq))
    x.status === :emitted || error("NC-SCENARIO: synthetic spore not emitted ($(x.status))")
    return x.rec
end
with_id(r::SporeRecord, id::SporeId) = SporeRecord(id, r.owner_seed, r.owner_arm, id[1], id[2], id[3], r.emitted_step, r.op, r.decision_calls,
                                                   r.rng_calls, copy(r.parent_wires), r.parent_n_edges, copy(r.wires), r.child_n_edges,
                                                   r.wires_sha256, r.billed_edges, r.charged_cost, copy(r.sites), copy(r.cell_rel), copy(r.cell_B))
function guarded(f, life)
    snap = world_snap(life.w)
    try
        return f()
    catch
        world_same(life.w, snap) || error("NC-POST: the parent's world changed after the rejected settlement")
        rethrow()
    end
end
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
# the interoceptive fixtures: FOUNDER_PATCH + wires, noise of (929501, 0, slot), the drive of (929501, 0)
const W_I = canon_wires(vcat(STD22, [(RB_NODE, MD_NODE), (RB_NODE, 9), (6, MD_NODE)]))   # rb -> md, rb -> c1, clock3 -> md
const W_CE = canon_wires([(RB_NODE, 11), (6, MD_NODE)])                                  # the counterexample {rb -> m1, clock3 -> md}
const W_2STEP = canon_wires([(RB_NODE, 9), (9, MD_NODE)])                                # the 2-step route {rb -> c1, c1 -> md}
ilife(wires; slot = 1) = (fp = founder_patch(); _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, wires, noise_state(TS, 0, slot)))
const DRV0 = Ref{Any}(nothing)
drv0() = (DRV0[] === nothing && (DRV0[] = drive_table(TS, 0)); DRV0[])
irun(life, cfg; steps = 300, inj = NOINJ925, kw...) = run_individual(life, TS, 0, 1, cfg, nothing; steps = steps, drive = s -> drv0()[s+1],
                                                                       t0 = t_depl_start(TS, 0), inj = inj, kw...)
const DONOR_CACHE = Dict{NTuple{3,Int},YokedInput}()
const DONOR_LOCK = ReentrantLock()
cached_donor(seed, g, slot) = lock(DONOR_LOCK) do
    get!(() -> make_yoked_input(seed, g, slot), DONOR_CACHE, (Int(seed), Int(g), Int(slot)))
end
const CFG_TEST_OFF = RunCfg("TEST", false, :off_zero, :normal, nothing)

# ================================================================ negative-control scenarios (spec §4.2; NOINJ925 must pass)
# --- NC-E1a..NC-E6d (S92-4 §4.2, test seed 929501, U_65)
function sc_settle_nomut(; inj::Inj925 = NOINJ925)
    fp = founder_patch()
    out = []
    for (tag, life, ctx) in (("line7", synth_life(line7(; vals = DISTINCT7), STD22), mkctx(ARM_NOMUT)),
                             ("founder pre-state 929501", fp.pre_life, EmitCtx(FOUNDER_SEED, FOUNDER_ARM.name, false, 0, 0, 0, fp.emitted_step)))
        x = guarded(() -> try_emit_s92_5!(life, ctx; inj = inj), life)
        chk(x.status === :emitted && x.rec.op === :NONE && x.rec.billed_edges == 22 && x.decision_calls == 1 && x.rng_calls == 0,
            "NC-SCENARIO: $tag NOMUT settlement $(x.status)")
        chk(length(unique(x.rec.cell_B)) >= 2, "NC-SCENARIO: $tag carrier values all equal (the swap would be vacuous)")
        push!(out, (tag, x.rec.billed_edges))
    end
    return out
end
function sc_settle_add(; inj::Inj925 = NOINJ925)
    es = seq_add()
    life = synth_life(line7(; vals = DISTINCT7), STD22)
    x = guarded(() -> try_emit_s92_5!(life, mkctx(ARM_LIVE; emit_seq = es); inj = inj), life)
    chk(x.status === :emitted && x.rec.op === :ADD && x.rec.billed_edges == 23 && x.rec.child_n_edges == 23 && x.rng_calls == 2 &&
        x.decision_calls == 1, "NC-SCENARIO: ADD settlement $(x.status) $(x.status === :emitted ? x.rec.op : :none)")
    return (emit_seq = es, op = x.rec.op, billed = x.rec.billed_edges)
end
bal22_world() = synth_world([(4, 8, 0.6), (5, 8, 0.6), (6, 8, 0.6), (7, 8, 0.375), (8, 8, 0.2), (9, 8, 0.2), (10, 8, 0.2)])
function sc_bal_short(; inj::Inj925 = NOINJ925)
    chk(q_units(0.375) == 22 && q_units(0.2) == 0, "NC-SCENARIO: bal22 fixture q")
    out = []
    for arm in (ARM_LIVE, ARM_NOMUT)
        life = synth_life(bal22_world(), STD22)
        x = guarded(() -> try_emit_s92_5!(life, mkctx(arm); inj = inj), life)
        chk(x.status === :insufficient && x.decision_calls == 0 && x.rng_calls == 0 && x.life === life,
            "NC-SCENARIO: bal22 $(arm.name) gave $(x.status) ($(x.decision_calls) / $(x.rng_calls))")
        push!(out, (arm.name, x.status))
    end
    return out
end
const R_CROSS23 = 256.0 - 23.0 / 128.0 + 2.0^-45
function sc_port_cross(; inj::Inj925 = NOINJ925)
    chk(port_exact(R_CROSS23, 22) && !port_exact(R_CROSS23, 23), "NC-SCENARIO: the port-cross fixture is not a 23-unit boundary")
    out = []
    for arm in (ARM_NOMUT, ARM_LIVE)
        life = synth_life(line7(; reservoir = R_CROSS23), STD22)
        x = guarded(() -> try_emit_s92_5!(life, mkctx(arm); inj = inj), life)
        chk(x.status === :port_boundary_deferred && x.decision_calls == 0 && x.rng_calls == 0 && x.life === life,
            "NC-SCENARIO: port-cross $(arm.name) gave $(x.status)")
        push!(out, (arm.name, x.status))
    end
    return out
end
# germination inheritance (the S92-4 no-inheritance subcases adapted; every S92-5 arm inherits): a NONE spore (slot 1) and an ADD spore
# (slot 2) of INTERO_LIVE_MUT, germinated at generation 1
function sc_inherit_germ(; inj::Inj925 = NOINJ925)
    reg = SporeRegistry(TS, ARM_LIVE.name)
    ra = synth_spore(ARM_LIVE, STD22; slot = 1, emit_seq = seq_none(; slot = 1))
    rb = synth_spore(ARM_LIVE, STD22; slot = 2, emit_seq = seq_add(; slot = 2))
    chk(ra.op === :NONE && rb.op === :ADD && rb.parent_n_edges != rb.child_n_edges, "NC-SCENARIO: inheritance fixture ops")
    register_spore!(reg, ra); register_spore!(reg, rb)
    kids = []
    for (j, r) in enumerate((ra, rb))
        l = unconsumed(reg => [x.spore_id for x in (ra, rb)[j:end]]) do
            germinate_structural_spore_s92_5!(reg, r, 1, j, germ_wires_for(r, TS, 1, j; inj = inj); inj = inj)
        end
        cw = canonical_wires(l.b)
        chk(cw == r.wires && length(cw) == r.child_n_edges, "NC-SCENARIO: inherited child wires")
        push!(kids, length(cw))
    end
    return kids
end
function sc_registry(; inj::Inj925 = NOINJ925)
    rA = SporeRegistry(TS, ARM_LIVE.name); rB = SporeRegistry(TS, ARM_OFF.name)
    s0 = synth_spore(ARM_LIVE, STD22; gen = 0, emit_seq = seq_none(; gen = 0))
    s1 = synth_spore(ARM_LIVE, STD22; gen = 1, emit_seq = seq_none(; gen = 1))
    s2 = synth_spore(ARM_LIVE, STD22; gen = 2, emit_seq = seq_none(; gen = 2))
    sb = synth_spore(ARM_OFF, STD22; gen = 1, emit_seq = seq_none(; gen = 1))
    for r in (s0, s1, s2); register_spore!(rA, r); end
    register_spore!(rB, sb)
    ids = [s0.spore_id, s1.spore_id, s2.spore_id]
    germ(reg, r) = germinate_structural_spore_s92_5!(reg, r, 2, 1, germ_wires_for(r, TS, 2, 1))
    c = inj.reg_case
    c === :unknown && unconsumed(() -> germ(rA, with_id(s1, (1, 5, 1))), rA => ids)
    c === :old_gen && unconsumed(() -> germ(rA, s0), rA => ids)
    c === :same_gen && unconsumed(() -> germ(rA, s2), rA => ids)
    c === :other_owner && unconsumed(() -> germ(rA, sb), rA => ids, rB => [sb.spore_id])
    l = germ(rA, s1)
    chk(rA.consumed == Set([s1.spore_id]) && isempty(rB.consumed) && canonical_wires(l.b) == s1.wires, "NC-SCENARIO: registry state")
    c === :double && unconsumed(() -> germ(rA, s1), rA => [s0.spore_id, s2.spore_id])
    chk(rA.consumed == Set([s1.spore_id]), "NC-SCENARIO: registry consumed set changed")
    return (consumed = collect(rA.consumed), registered = length(rA.records))
end
# wires: a 22-wire spore (slot 1) and a 0-wire (zero-cost) spore (slot 2) of INTERO_LIVE_MUT, germinated at generation 1; the
# construction injections (NC-E5a/b, NC-I7) build a circuit from an illegal wire set
function sc_wires(; inj::Inj925 = NOINJ925)
    reg = SporeRegistry(TS, ARM_LIVE.name)
    r1 = synth_spore(ARM_LIVE, STD22; slot = 1, emit_seq = seq_none(; slot = 1))
    r0 = synth_spore(ARM_LIVE, EMPTY0; slot = 2, emit_seq = seq_none(; slot = 2))
    chk(r0.child_n_edges == 0 && r0.billed_edges == 0 && r1.child_n_edges == 22, "NC-SCENARIO: wires fixture")
    register_spore!(reg, r1); register_spore!(reg, r0)
    ids = [r1.spore_id, r0.spore_id]
    wc = inj.wires_case
    wc === :build_dup && build_circuit_from_wires([(9, 9), (9, 9)])             # NC-E5a only
    wc === :build_rdst && build_circuit_from_wires([(9, 1)])                    # NC-E5b only
    wc === :build_rbdst && build_circuit_from_wires([(9, RB_NODE)])             # NC-I7 only
    wc === :build_mdsrc && build_circuit_from_wires([(MD_NODE, 9)])             # NC-I7 only
    l1 = unconsumed(() -> germinate_structural_spore_s92_5!(reg, r1, 1, 1, germ_wires_for(r1, TS, 1, 1); inj = inj), reg => ids)
    l0 = unconsumed(() -> germinate_structural_spore_s92_5!(reg, r0, 1, 2, germ_wires_for(r0, TS, 1, 2); inj = inj), reg => [r0.spore_id])
    chk(length(l1.b.edges) == 22 && isempty(l0.b.edges), "NC-SCENARIO: wires germination edges")
    chk(!any(e -> e[2] == RB_NODE || e[1] == MD_NODE || e[2] in RNODES, U65) && all(e -> e in U65, [(RB_NODE, MD_NODE), (RB_NODE, 9), (6, MD_NODE)]),
        "NC-SCENARIO: U_65 membership")
    return (edges = (length(l1.b.edges), length(l0.b.edges)),)
end
function sc_germ_carrier(; inj::Inj925 = NOINJ925)
    reg = SporeRegistry(TS, ARM_LIVE.name)
    r = synth_spore(ARM_LIVE, STD22; emit_seq = seq_none())
    chk(length(unique(r.cell_B)) == K_CELLS, "NC-SCENARIO: carrier values not distinct")
    register_spore!(reg, r)
    l = unconsumed(() -> germinate_structural_spore_s92_5!(reg, r, 1, 1, germ_wires_for(r, TS, 1, 1); inj = inj), reg => [r.spore_id])
    chk(all(m -> l.w.B[site(12 + r.cell_rel[m][1], 12 + r.cell_rel[m][2])] === r.cell_B[m], 1:K_CELLS), "NC-SCENARIO: carrier sites")
    regf = SporeRegistry(TS, ARM_LIVE.name)
    lf = unconsumed(() -> germinate_founder_s92_5!(regf, 1, founder_patch(), gen0_wires(TS, 1); inj = inj), regf => [1])
    chk(LabCore.nconstituents(lf.w) == K_CELLS && regf.founder_slots_used == Set([1]), "NC-SCENARIO: founder germination")
    return (g1 = LabCore.nconstituents(l.w), founder = LabCore.nconstituents(lf.w))
end
function sc_death(; inj::Inj925 = NOINJ925)
    cl = _build_and_verify_germinated_life([(0, 0), (1, 0), (2, 0)], [0.25, 0.25, 0.25], EMPTY0, noise_state(TS, 0, 1))
    x = run_individual(cl, TS, 0, 1, cfg_arm(ARM_LIVE), nothing; inj = inj)
    chk(x.dead && x.death >= 0 && x.ndet == 1, "NC-SCENARIO: the death fixture did not die within $T_GEN steps (vacuous)")
    chk(x.ncut == x.nexec - 1, "NC-SCENARIO: $(x.ncut) cut attempts for $(x.nexec) living steps (the dying step must have none)")
    chk(throws_prefix(() -> try_emit_s92_5!(x.life, mkctx(ARM_LIVE; step = x.death + 1)), "DEATH-GATE"), "NC-SCENARIO: a cut on a dead life was not rejected")
    e = deepcopy(cl); e.w.C .= 0x00
    chk(throws_prefix(() -> try_emit_s92_5!(e, mkctx(ARM_LIVE)), "DEATH-GATE"), "NC-SCENARIO: a cut on an empty body was not rejected")
    return (died_at = x.death, living_steps = x.nexec, cut_attempts = x.ncut)
end

# --- NC-I1..NC-I11 (S92-5)
# NC-I1: INTERO_OFF_MUT reads nothing: source :off_zero, value false at every step
function sc_off_arm(; inj::Inj925 = NOINJ925)
    x = irun(ilife(W_I), cfg_arm(ARM_OFF); inj = inj)
    chk(x.nexec >= 50 && sum(x.bfon) == 0, "NC-SCENARIO: OFF fixture ($(x.nexec) steps, ON $(sum(x.bfon)))")
    s = irun(ilife(W_I), cfg_arm(ARM_LIVE))
    chk(sum(s.bfon) >= 1, "NC-SCENARIO: the own body flag is never on (the OFF leak would be vacuous)")
    return (steps = x.nexec, live_on = sum(s.bfon))
end
# a donor-like input made from the INTERO_LIVE_MUT record of the same (seed, g, slot) (NC-I3 only)
function live_record_input()
    x = irun(ilife(W_I), cfg_arm(ARM_LIVE); steps = T_GEN, trace = true)
    flags = fill(false, T_GEN); for e in x.trace; flags[e.s+1] = e.bf; end
    off = yoked_off(TS, 0, 1); seq = [flags[(s+off)%T_GEN+1] for s in 0:T_GEN-1]; at = ones(Int, T_GEN)
    return YokedInput(ARM_LIVE.name, (TS, 0, 1), flags, off, seq, 1, at, yoked_digest(ARM_LIVE.name, (TS, 0, 1), flags, off, 1, at))
end
# NC-I2 / NC-I3: INTERO_YOKED_MUT reads its donor sequence (YOKED_DONOR of (929501, 0, 1)) by reference, never its own body
function sc_yoked_arm(; inj::Inj925 = NOINJ925)
    d = inj.yoked_case === :live_record ? live_record_input() : cached_donor(TS, 0, 1)
    x = irun(ilife(W_I), cfg_arm(ARM_YOKED; donor = d); inj = inj, trace = true)
    chk(x.nexec >= 50 && all(e -> e.bf === d.seq[e.s+1], x.trace), "NC-SCENARIO: YOKED fixture")
    s = irun(ilife(W_I), cfg_arm(ARM_LIVE); trace = true)
    nd = count(k -> k <= length(x.trace) && x.trace[k].bf != s.trace[k].bf, 1:length(s.trace))
    return (steps = x.nexec, on = sum(x.bfon), own_vs_donor_differ = nd)
end
# NC-I4: INTERO_LIVE_MUT's body flag from the step-head state
function sc_live_arm(; inj::Inj925 = NOINJ925)
    x = irun(ilife(W_I), cfg_arm(ARM_LIVE); inj = inj)
    chk(x.nexec >= 50, "NC-SCENARIO: LIVE fixture")
    return (steps = x.nexec, on = sum(x.bfon))
end
# NC-I5: the gate of every mode; the legitimate :no_div (allow_div = false fixed) first, then :normal with md off on some steps
function sc_div_modes(; inj::Inj925 = NOINJ925)
    a = irun(ilife(W_I), RunCfg(REEVAL_ARM_NAME, false, :self_live, :no_div, nothing); inj = inj)
    f = irun(ilife(W_I), RunCfg(REEVAL_ARM_NAME, false, :self_live, :forced_div, nothing); inj = inj)
    x = irun(ilife(W_I), cfg_arm(ARM_LIVE); inj = inj)
    chk(a.ndiv == 0 && x.md_on < x.nexec && x.md_on >= 1, "NC-SCENARIO: div-mode fixture (no_div divisions $(a.ndiv), md on $(x.md_on)/$(x.nexec))")
    return (no_div_steps = a.nexec, forced_steps = f.nexec, normal_md_off = x.nexec - x.md_on)
end
# NC-I6 (GS-2): md firing has no immediate side effect. From each of the first 200 step heads of a run (wiring STD_22 + rb -> md, OFF
# source), two copies differing only in the previous rb activity (so only md's firing differs) run one living step with the same drive,
# noise and TabL draw; acting, d, MCOST, harvest, q, sg, the pools and the KC paid must be bit-equal (before the matter step's division).
function md_side_effect_check(; inj::Inj925 = NOINJ925, nsteps::Int = 200)
    life = ilife(canon_wires(vcat(STD22, [(RB_NODE, MD_NODE)]))); pred = AM.TabL()
    ru = tabl_stream(TS, 0, 1, T_GEN); nact = 0; ndif = 0
    for s in 0:nsteps-1
        (life.dead || AM._empty_body(life)) && break
        gd = drv0()[s+1]
        outs = []
        for v in (true, false)
            l2 = deepcopy(life); l2.circuit.active[RB_NODE] = v
            box = AM._Box(AM.NOREC)
            hx = H925(AM._make_draw(box, AD8, AM.AUEATabLMemState(l2, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]),
                      s, CFG_TEST_OFF; inj = inj)
            nl = live925(hx, l2, gd)
            push!(outs, (md = nl.circuit.active[MD_NODE], acting = hx.acting, d = hx.d, mcost = hx.mcost, harvest = hx.harvest, kc = hx.kc,
                         q = copy(nl.circuit.q), sg = copy(nl.circuit.sg), pool = copy(nl.pool)))
        end
        a, b = outs
        (a.md && !b.md) || error("NC-SCENARIO: the md firing does not differ at step $s (vacuous)")
        (a.acting == b.acting && bits_eq(a.d, b.d) && a.mcost === b.mcost && a.harvest === b.harvest && a.kc === b.kc && a.q == b.q &&
         a.sg == b.sg && bits_eq(a.pool, b.pool)) ||
            error("MD-SIDE: md firing changed an immediate side effect at step $s (acting $(a.acting)/$(b.acting), MCOST $(a.mcost)/$(b.mcost), KC $(a.kc)/$(b.kc))")
        isempty(a.acting) || (nact += 1); ndif += 1
        box = AM._Box(AM.NOREC)
        hx = H925(AM._make_draw(box, AD8, AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]), s, CFG_TEST_OFF)
        life = live925(hx, life, gd); r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
    end
    nact >= 1 || error("NC-SCENARIO: no step with a patch act (MCOST / harvest comparison vacuous)")
    return (pairs = ndif, with_patch_act = nact)
end
sc_md_side(; inj::Inj925 = NOINJ925) = md_side_effect_check(; inj = inj)
# NC-I8: KC (nk_active + n_md) every step (W_I has n_md = 2)
function sc_kc_md(; inj::Inj925 = NOINJ925)
    x = irun(ilife(W_I), cfg_arm(ARM_LIVE); inj = inj, steps = 200)
    chk(count(e -> e[2] == MD_NODE, W_I) == 2 && x.kc_md_nom > 0 && x.nexec >= 50, "NC-SCENARIO: KC fixture")
    return (steps = x.nexec, kc = x.kc, kc_md_nominal = x.kc_md_nom)
end
# NC-I9 (GS-2): billing parity. From each of the first 100 step heads (wiring STD_22 + rb -> md, clock3 -> md, c1 -> md; md in-edges
# never feed q / sg), one living step per arm and re-evaluation condition: n_md, KC n_md, the (q, sg) after the step and the total KC paid
# are equal across them; and the spore charge P_EDGE x billed_edges = P_EDGE x max(n, n_child) for every arm.
function billing_parity_check(; inj::Inj925 = NOINJ925, nsteps::Int = 100)
    W = canon_wires(vcat(STD22, [(RB_NODE, MD_NODE), (6, MD_NODE), (9, MD_NODE)]))
    life = ilife(W); pred = AM.TabL(); ru = tabl_stream(TS, 0, 1, T_GEN); d = cached_donor(TS, 0, 1)
    cfgs = vcat([cfg_arm(a; donor = a === ARM_YOKED ? d : nothing) for a in ARMS], [cfg_reeval(c; donor = c === RC_YOKED ? d : nothing) for c in RC_ALL])
    nchk = 0
    for s in 0:nsteps-1
        (life.dead || AM._empty_body(life)) && break
        gd = drv0()[s+1]
        outs = []
        for cfg in cfgs
            box = AM._Box(AM.NOREC)
            ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
            hx = H925(AM._make_draw(box, AD8, ast, ru[s+1]), s, cfg; inj = inj)
            if cfg.div_mode === :md_rb_off
                hx.pred_pre = deepcopy(pred); hx.life_pre = life; hx.ru_s = ru[s+1]
                hx.cf = CFState(copy(life.circuit.active), copy(life.circuit.prev === nothing ? life.circuit.active : life.circuit.prev), true)
            end
            nl = live925(hx, life, gd)
            push!(outs, (arm = cfg.arm, n_md = hx.n_md, kcmd = KC_LIFE * hx.n_md, kc = hx.kc, q = copy(nl.circuit.q), sg = copy(nl.circuit.sg)))
        end
        o1 = outs[1]
        all(o -> o.q == o1.q && o.sg == o1.sg, outs) || error("NC-SCENARIO: (q, sg) differ across arms at step $s (the fixture must keep them equal)")
        for o in outs
            (o.n_md == o1.n_md == 3 && o.kcmd === o1.kcmd) || error("BILL-PARITY: KC n_md of $(o.arm) $(o.kcmd) != $(o1.kcmd) at step $s")
            o.kc === o1.kc || error("BILL-PARITY: total KC of $(o.arm) $(o.kc) != $(o1.arm) $(o1.kc) at the same wiring and (q, sg), step $s")
        end
        nchk += 1
        box = AM._Box(AM.NOREC)
        hx = H925(AM._make_draw(box, AD8, AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]), s, CFG_TEST_OFF)
        life = live925(hx, life, gd); r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
    end
    nchk >= 20 || error("NC-SCENARIO: $nchk parity steps")
    bl = Int[]
    for a in vcat(ARMS, [ArmCfg(REEVAL_ARM_NAME, false, :self_live)])
        x = try_emit_s92_5!(synth_life(line7(; vals = DISTINCT7), W), mkctx(a; emit_seq = seq_add()))
        (x.status === :emitted && x.rec.charged_cost === Float64(x.rec.billed_edges) * P_EDGE &&
         x.rec.billed_edges == max(length(W), x.rec.child_n_edges)) || error("BILL-PARITY: the spore charge of $(a.name)")
        push!(bl, x.rec.billed_edges)
    end
    (bl[1] == bl[2] == bl[3] && bl[4] == bl[5] == length(W)) || error("BILL-PARITY: spore billing differs across arms $(bl)")
    return (steps = nchk, configs = length(cfgs), spore_billed = bl)
end
sc_bill_parity(; inj::Inj925 = NOINJ925) = billing_parity_check(; inj = inj)
# NC-I10: explore = true (the md route clock3 -> md fires)
function sc_explore(; inj::Inj925 = NOINJ925)
    x = irun(ilife(canon_wires(vcat(STD22, [(6, MD_NODE)]))), cfg_arm(ARM_LIVE); inj = inj, steps = 100)
    chk(x.md_on >= 1, "NC-SCENARIO: md never fired (vacuous)")
    return (steps = x.nexec, md_on = x.md_on)
end
# NC-I11 (a) (GS-3 (c)): the counterexample {rb -> m1, clock3 -> md} gives REEVAL_LIVE == REEVAL_MD_RB_OFF bit for bit
function counterexample_check(; inj::Inj925 = NOINJ925, npop::Int = 2)
    a = run_reeval(TS, RC_LIVE, W_CE; npop = npop)
    b = run_reeval(TS, RC_MDRBOFF, W_CE; npop = npop, inj = inj)
    (a.md_on >= 1 && sum(a.bfon) >= 1 && !rb_md_route(W_CE)) || error("NC-SCENARIO: counterexample vacuous (md on $(a.md_on), rb on $(sum(a.bfon)))")
    (a.digest == b.digest && a.div_digest == b.div_digest && a.paid_spores == b.paid_spores) ||
        error("MDRBOFF-COUNTER: REEVAL_LIVE and REEVAL_MD_RB_OFF differ on the counterexample {rb -> m1, clock3 -> md}")
    return (md_on = a.md_on, rb_on = sum(a.bfon), paid = a.paid_spores, alive_steps = a.alive_steps)
end
sc_mdrboff_counter(; inj::Inj925 = NOINJ925) = counterexample_check(; inj = inj)
# NC-I11 (b) (GS-3 (d)): the 2-step route {rb -> c1, c1 -> md} with rb on at step 3 only (OFF source + the flip):
# LIVE c1(4) = md(5) = true; MD_RB_OFF c1_no_rb(4) = md_no_rb(5) = false; every other step as the delays give (md(0) from c1's initial on).
function positive_path_check(; inj::Inj925 = NOINJ925)
    x = irun(ilife(W_2STEP), RunCfg("TEST", false, :off_zero, :md_rb_off, nothing); steps = 8, inj = inj, flip_at = 3, trace = true)
    length(x.trace) == 8 || error("NC-SCENARIO: the 2-step fixture died")
    c1 = [e.c1 for e in x.trace]; md = [e.md for e in x.trace]; c1n = [e.c1_no_rb for e in x.trace]; mdn = [e.md_no_rb for e in x.trace]
    (c1 == [false, false, false, false, true, false, false, false] && md == [true, false, false, false, false, true, false, false]) ||
        error("NC-SCENARIO: LIVE 2-step delays c1 $(Int.(c1)) md $(Int.(md))")
    (c1n == fill(false, 8) && mdn == [true, false, false, false, false, false, false, false]) ||
        error("MDRBOFF-POSITIVE: the cut of rb(3) -> c1(4) -> md(5) failed: c1_no_rb $(Int.(c1n)) md_no_rb $(Int.(mdn))")
    return (live_c1 = Int.(c1), live_md = Int.(md), no_rb_md = Int.(mdn))
end
sc_mdrboff_positive(; inj::Inj925 = NOINJ925) = positive_path_check(; inj = inj)
# GS-3 (b): the competition m1 / m2 drawn at step 0 with u = 0.55 (fresh TabL: pis = (0.5, 0.5) -> m2); after the step's TabL update
# (a = 2, Y = false) the same ru gives m1. The counterfactual uses pred_pre and selects m2.
function pred_reversal_check()
    W = canon_wires([(9, 9), (10, 10), (9, 10), (10, 9), (9, 11), (10, 11), (9, 12), (10, 12)])
    life = ilife(W); ru0 = UInt64(round(Int, 0.55 * 2.0^53)) << 11
    x = irun(life, RunCfg("TEST", false, :off_zero, :md_rb_off, nothing); steps = 1, ru = [ru0], trace = true)
    e = x.trace[1]
    e.drawn || error("GS-3: the reversal fixture did not draw")
    wl = e.active[11] ? 11 : e.active[12] ? 12 : 0; wc = e.nw_no_rb[11] ? 11 : e.nw_no_rb[12] ? 12 : 0
    sp = (q = copy(life.circuit.q), sg = copy(life.circuit.sg), h = copy(life.circuit.h), lastM = nothing, t = 0)
    hx2 = H925(nothing, 0, CFG_TEST_OFF); hx2.life_pre = life; hx2.pred_pre = x.pred; hx2.ru_s = ru0
    post = nw_replica(life.b, sp, copy(life.b.initial), copy(life.b.initial), e.active, false, cf_draw(hx2), [0.0, 0.0, 0.0])
    (wl == 12 && wc == 12 && post.win == 11 && post.nw[11] && !post.nw[12] && pred_bytes_differ(x.pred)) ||
        error("GS-3: pred_pre / pred update reversal: live $wl, counterfactual $wc, post-update pred $(post.win)")
    return (winner_pred_pre = wc, winner_post_update = post.win)
end
pred_bytes_differ(p) = AM.pred_bytes(p) != AM.pred_bytes(AM.TabL())

# ================================================================ smoke batch (test seeds x 4 arms, G = 4, + the g = 3 re-evaluations), cached
smoke_jobs() = [(a, s) for s in TEST_SEEDS925 for a in ARMS]
smoke_donor_gens() = vcat(collect(0:G_SMOKE-1), [REEVAL_GEN])
lin_job(j, D; G = G_SMOKE, kw...) = run_lineage(j[2], j[1]; G = G, donors = j[1] === ARM_YOKED ? donors_for_lineage(D, j[2]) : nothing, kw...)
function reeval_job_list(R, seeds)
    out = Any[]
    for s in seeds
        src = reeval_sources(R, s)
        append!(out, reeval_jobs_of(s, src))
    end
    return out
end
reeval_run(j, D) = run_reeval(j[1], RC_BY_NAME[j[2]], j[3]; donors32 = j[2] == RC_YOKED.name ? donors32_of(D, j[1]) : nothing)
const SMOKE_BATCH = Ref{Any}(nothing)
function smoke_batch()
    if SMOKE_BATCH[] === nothing
        founder_patch()
        t = time()
        D = make_donors(TEST_SEEDS925, smoke_donor_gens())
        dw = time() - t; t = time()
        rs = tmap925(j -> lin_job(j, D), smoke_jobs())
        wl = time() - t
        R = Dict((r.arm, r.seed) => r for r in rs)
        rj = reeval_job_list(R, TEST_SEEDS925)
        t2 = time()
        rv = tmap925(j -> reeval_run(j, D), rj)
        SMOKE_BATCH[] = (D = D, dwall = dw, dsteps = length(D) * T_GEN, rs = rs, wall = wl, steps = sum(r.steps_total for r in rs),
                         nthreads = Threads.nthreads(), rjobs = rj, rv = rv, rwall = time() - t2, rsteps = sum(x.alive_steps for x in rv))
    end
    return SMOKE_BATCH[]
end
smoke_reeval_lines(sb) = [reeval_line(j[1], j[2], j[3], x) for (j, x) in zip(sb.rjobs, sb.rv)]
smoke_donor_lines(D) = [donor_line(D[k]) for k in sort(collect(keys(D)))]
lin_of(rs, arm::ArmCfg, seed) = only([r for r in rs if r.arm == arm.name && r.seed == seed])
dig_line(r) = "DIG $(r.arm) $(r.seed) $(r.digest) $(r.records_digest) $(r.gen0_digest)"
smoke_all_lines(sb) = vcat(smoke_donor_lines(sb.D), [dig_line(r) for r in sb.rs], smoke_reeval_lines(sb))

# ================================================================ gates GS-1..GS-7 (spec §4.3); each throws "GS-<n>: ..." on failure
const EMPTY_LINEAGE = Ref{Any}(nothing)
empty_lineage() = (EMPTY_LINEAGE[] === nothing && (EMPTY_LINEAGE[] = run_lineage(TS, ARM_LIVE; G = G_SMOKE, gen0 = :empty)); EMPTY_LINEAGE[])
function gate_gs1()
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
    life = synth_life(w, STD22); B0 = copy(w.B); S = collect(cands[1])
    x = try_emit_s92_5!(life, mkctx(ARM_NOMUT))
    chk(x.status === :emitted && x.rec.sites == S && all(m -> x.rec.cell_B[m] === B0[S[m]], 1:K_CELLS), "GS-1: cell_B not bit-identical site by site")
    chk(bits_eq(life.w.B, B0) && all(i -> x.life.w.C[i] == 0 && x.life.w.B[i] === 0.0, S), "GS-1: parent world written / patch not cleared")
    chk(x.rec.cell_rel == rel_coords(S) && x.rec.cell_rel[1] == (0, 0), "GS-1: relative coordinates")
    reg = SporeRegistry(TS, ARM_NOMUT.name)
    xr = try_emit_s92_5!(synth_life(w, STD22), mkctx(ARM_NOMUT; gen = 0, slot = 1)); register_spore!(reg, xr.rec)
    lc = germinate_structural_spore_s92_5!(reg, xr.rec, 1, 1, copy(xr.rec.wires))
    chk(all(m -> lc.w.B[site(12 + xr.rec.cell_rel[m][1], 12 + xr.rec.cell_rel[m][2])] === xr.rec.cell_B[m], 1:K_CELLS), "GS-1: germination sites")
    chk(rel_coords(sort([site(0, 3), site(23, 3), site(22, 3)])) == [(0, 0), (-2, 0), (-1, 0)], "GS-1: x wrap")
    chk(rel_coords([site(5, 0), site(5, 23)]) == [(0, 0), (0, -1)], "GS-1: y wrap")
    sb = smoke_batch()
    npre = sum(x.n_pre for r in sb.rs for gs in r.gens for x in gs.inds)
    chk(npre >= 1 && all(x -> x.preB_ok, (x for r in sb.rs for gs in r.gens for x in gs.inds)), "GS-1: a test-seed cell_B differs from the parent values ($npre checked)")
    for (a, s) in ((ARM_LIVE, 929501), (ARM_OFF, 929503))
        rf = run_lineage(s, a; G = G_SMOKE, fast = false); rr = lin_of(sb.rs, a, s)
        chk(rf.digest == rr.digest && rf.records_digest == rr.records_digest, "GS-1: fast vs full precheck differ for $(a.name) $s")
    end
    re = empty_lineage()
    chk(re.spores_g[1] == 0 && re.bank_g[1] == 0 && re.extinct && re.extinct_at == 0 && all(==(0), re.N_g[2:end]) &&
        all(==(0), re.alive_g[2:end]) && re.germinated_total == N_POP, "GS-1: EMPTY_0 Gen 0 lineage $(re.spores_g) $(re.N_g)")
    iso7 = synth_world([(2 * k, 3, THETA_EXIST) for k in 0:6]); line0 = line7(; vals = fill(THETA_EXIST, 7))
    chk(length(components(iso7)) == 7, "GS-1: isolated 7-cell fixture")
    for (wq, want) in ((iso7, :no_patch), (line0, :insufficient))
        pf = presettle(wq, INIT_EDGES; fast = true); pr = presettle(wq, INIT_EDGES; fast = false)
        chk(pf.status === want && pr.status === want && pf.S == pr.S && pf.body_rem == pr.body_rem && pf.creq == pr.creq,
            "GS-1: presettle fast $(pf.status) / full $(pr.status), expected $want")
        for fast in (true, false)
            lq = synth_life(deepcopy(wq), STD22); sq = world_snap(lq.w)
            y = try_emit_s92_5!(lq, mkctx(ARM_LIVE); fast = fast)
            chk(y.status === want && y.rec === nothing && y.decision_calls == 0 && y.rng_calls == 0 && y.life === lq && world_same(lq.w, sq),
                "GS-1: try_emit_s92_5! fast = $fast gave $(y.status) (expected $want, no draw, no settlement)")
        end
    end
    return (bridge_candidates = length(cands), settlements_checked = npre, fast_vs_full = 2, empty0 = (re.spores_g, re.N_g),
            isolated7 = :no_patch, line7_theta = :insufficient)
end

function gate_gs2()
    chk(q_units(0.95) == 95 && q_units(0.6) == 51 && q_units(THETA_EXIST) == 0 && q_units(0.19) == 0 && q_units(1.0) == 102, "GS-2: q_units")
    life = synth_life(line7(), STD22); w0 = deepcopy(life.w)
    x = try_emit_s92_5!(life, mkctx(ARM_NOMUT))
    chk(x.status === :emitted && x.rec.sites == [site(4, 8), site(5, 8), site(6, 8)] && x.decision_calls == 1 && x.rng_calls == 0, "GS-2: 7-cell NOMUT")
    wc = x.life.w; nsucc = 1
    setprecision(BigFloat, BIGPREC925) do
        exp22 = BigInt(22) * bf(P_EDGE); rem = [site(x, 8) for x in 7:10]
        chk(exsum(w0.B[rem]) - exsum(wc.B[rem]) == exp22 && bf(x.rec.charged_cost) == exp22, "GS-2: debit / charge")
        chk(bf(wc.B[site(7, 8)]) == bf(0.6) - exp22 && all(i -> wc.B[i] === 0.6, rem[2:end]), "GS-2: debit order (B desc, index asc)")
        chk(bf(wc.port.reservoir) - bf(w0.port.reservoir) == exp22 && wc.port.outflow === w0.port.outflow + Float64(exp22), "GS-2: port")
        chk(exsum(wc.A) + exsum(wc.B) + bf(wc.port.reservoir) + exsum(x.rec.cell_B) == exsum(w0.A) + exsum(w0.B) + bf(w0.port.reservoir), "GS-2: total")
    end
    ops = []
    for (tag, arm, ws, es, op, nc, billed, rcx) in (
            ("MUT ADD", ARM_LIVE, STD22, seq_add(), :ADD, 23, 23, 2), ("MUT DEL", ARM_LIVE, STD22, seq_del(), :DEL, 21, 22, 2),
            ("MUT NONE", ARM_LIVE, STD22, seq_none(), :NONE, 22, 22, 1), ("NOMUT", ARM_NOMUT, STD22, seq_add(), :NONE, 22, 22, 0),
            ("MUT DEL n=0", ARM_LIVE, EMPTY0, seq_del(), :NONE, 0, 0, 1), ("MUT ADD n=65", ARM_LIVE, U65, seq_add(), :NONE, 65, 65, 1),
            ("MUT ADD n=0", ARM_LIVE, EMPTY0, seq_add(), :ADD, 1, 1, 2), ("MUT DEL n=65", ARM_LIVE, U65, seq_del(), :DEL, 64, 65, 2))
        lx = synth_life(line7(; vals = fill(0.95, 7)), ws)
        y = try_emit_s92_5!(lx, mkctx(arm; emit_seq = es))
        d = draw_mutation_s92_5(WireList(ws), arm.is_mut, TS, 0, 1, es + 1)
        chk(y.status === :emitted && y.rec.op === op && y.rec.child_n_edges == nc && y.rec.billed_edges == billed && y.decision_calls == 1 &&
            y.rng_calls == rcx && d.op === op && d.rng_calls == rcx && y.rec.emit_seq == es + 1 && y.rec.spore_id == (0, 1, es + 1),
            "GS-2: $tag gave $(y.status) $(y.status === :emitted ? (y.rec.op, y.rec.child_n_edges, y.rec.billed_edges, y.rng_calls) : ())")
        op === :ADD && chk(only(setdiff(y.rec.wires, ws)) in U65, "GS-2: $tag added an edge outside U_65")
        push!(ops, (tag, op, billed, rcx)); nsucc += 1
    end
    # ADD reaches the rb / md edges: the complement of U_48 in U_65 is exactly the 17 rb-source / md-destination edges
    chk(sort(setdiff(U65, U48)) == sort(vcat([(RB_NODE, c) for c in DSTS65], [(a, MD_NODE) for a in 1:12])), "GS-2: U_65 \\ U_48")
    for arm in (ARM_NOMUT, ARM_LIVE)
        lb = synth_life(line7(; reservoir = prevfloat(256.0)), STD22); wb = world_snap(lb.w)
        xb = try_emit_s92_5!(lb, mkctx(arm))
        chk(xb.status === :port_boundary_deferred && xb.life === lb && xb.decision_calls == 0 && xb.rng_calls == 0 && world_same(lb.w, wb),
            "GS-2: prevfloat(256.0) $(arm.name) gave $(xb.status)")
    end
    for r in (255.5, 300.0)
        chk(try_emit_s92_5!(synth_life(line7(; reservoir = r), STD22), mkctx(ARM_LIVE)).status === :emitted, "GS-2: reservoir $r")
        nsucc += 1
    end
    chk(sc_bal_short()[2] == (ARM_NOMUT.name, :insufficient), "GS-2: NOMUT not refused at balance n")
    w23 = bal22_world(); w23.B[site(8, 8)] = 0.2 + 1.5 / 128
    chk(q_units(w23.B[site(8, 8)]) == 1 && try_emit_s92_5!(synth_life(w23, STD22), mkctx(ARM_NOMUT)).status === :emitted, "GS-2: balance n + 1")
    chk(creq(65) == (65,) && creq(64) == (64, 65) && creq(48) == (48, 49) && creq(0) == (0, 1), "GS-2: creq")
    w65 = synth_world([(4, 8, 0.6), (5, 8, 0.6), (6, 8, 0.6), (7, 8, 0.2 + 65.5 / 128), (8, 8, 0.2), (9, 8, 0.2), (10, 8, 0.2)])
    chk(try_emit_s92_5!(synth_life(w65, U65), mkctx(ARM_LIVE; emit_seq = seq_add())).status === :emitted, "GS-2: n = 65, 65 units")
    w65.B[site(7, 8)] = 0.2 + 64.5 / 128
    chk(try_emit_s92_5!(synth_life(w65, U65), mkctx(ARM_LIVE)).status === :insufficient, "GS-2: n = 65, 64 units")
    sb = smoke_batch(); np = sum(r.cum_spores for r in sb.rs)
    chk(np >= 1, "GS-2: no paid settlement on the test seeds")
    # KC x n_md: the same step head with and without 3 md in-edges: nk_active equal, nk = nk_active + 3, the KC difference = KC x 3
    Wm = canon_wires(vcat(STD22, [(RB_NODE, MD_NODE), (6, MD_NODE), (9, MD_NODE)]))
    hs = []
    for ws in (Wm, STD22)
        l = ilife(ws); box = AM._Box(AM.NOREC)
        hx = H925(AM._make_draw(box, AD8, AM.AUEATabLMemState(l, AM.TabL(), MC.MemoryState(), AD8.cfg, 0, AM.NOPENDING, AM.NOREC), UInt64(0)), 0, CFG_TEST_OFF)
        nl = live925(hx, l, drv0()[1]); check_kc!(hx, l, nl, 0); push!(hs, hx)
    end
    chk(hs[1].n_md == 3 && hs[2].n_md == 0 && hs[1].nk_active == hs[2].nk_active && hs[1].nk == hs[1].nk_active + 3 &&
        isapprox(hs[1].kc - hs[2].kc, KC_LIFE * 3; atol = 1e-12), "GS-2: KC x n_md ($(hs[1].kc) - $(hs[2].kc), nk $(hs[1].nk) / $(hs[2].nk))")
    km = sc_kc_md()
    # the 1-step delay rb(t) -> md(t + 1) (rb on at step 3 only): md on at step 4 only, allow_div = !md every step
    x1 = irun(ilife([(RB_NODE, MD_NODE)]), RunCfg("TEST", false, :off_zero, :normal, nothing); steps = 8, flip_at = 3, trace = true)
    chk([e.md for e in x1.trace] == [false, false, false, false, true, false, false, false] && all(e -> e.allow_div == !e.md, x1.trace),
        "GS-2: rb(t) -> md(t + 1) delay $(Int.([e.md for e in x1.trace]))")
    # zero-cost spores: a 0-wire NOMUT individual settles 0-unit spores, counted apart from the paid ones (late_spores counts paid only)
    xz = run_individual(synth_life(line7(; vals = fill(0.95, 7)), EMPTY0), TS, 1, 1, cfg_arm(ARM_NOMUT), nothing; steps = 20)
    chk(xz.zero_cost >= 1 && xz.paid == 0 && xz.paid + xz.zero_cost == length(xz.emits) && all(r -> r.billed_edges == 0 && r.charged_cost === 0.0, xz.emits),
        "GS-2: zero-cost spores ($(xz.zero_cost) zero-cost, $(xz.paid) paid)")
    rz = SporeRegistry(TS, ARM_NOMUT.name); r0 = with_id(xz.emits[1], (0, 1, 1)); register_spore!(rz, r0)
    lz = germinate_structural_spore_s92_5!(rz, r0, 1, 1, copy(r0.wires))
    chk(isempty(lz.b.edges), "GS-2: a zero-cost spore did not germinate as a 0-edge individual")
    rfake = (spores_g = [3, 0, 2, 5], zc_g = [0, 7, 1, 0], G = 4)
    chk(late_spores(rfake, 2) == 7, "GS-2: late_spores counts paid spores only")
    # Gen 0: paid 0 <=> bank_0 empty; no zero-cost spore in Gen 0
    chk(all(r -> (r.spores_g[1] == 0) == (r.bank_g[1] == 0) && r.zc_g[1] == 0, sb.rs), "GS-2: Gen 0 paid-0 / empty-bank equivalence")
    md = md_side_effect_check(); bp = billing_parity_check()
    return (settlements_ok = nsucc, ops = ops, q_095 = q_units(0.95), boundary = :port_boundary_deferred, test_paid = np,
            kc_md = (hs[1].kc, hs[2].kc), kc_md_run = km, delay1 = Int.([e.md for e in x1.trace]), zero_cost = xz.zero_cost,
            md_side = md, billing_parity = bp)
end

function gate_gs3()
    sb = smoke_batch(); rs = sb.rs
    reg = SporeRegistry(TS, ARM_LIVE.name)
    r = synth_spore(ARM_LIVE, STD22; emit_seq = seq_none())
    register_spore!(reg, r)
    d0 = rec_digest(reg.records[r.spore_id])
    r.cell_B[1] += 1.0; r.wires[1] = (12, 12); r.sites[1] = 0
    chk(rec_digest(reg.records[r.spore_id]) == d0, "GS-3: the registry copy changed with the caller's arrays")
    chk(throws_prefix(() -> germinate_structural_spore_s92_5!(reg, r, 1, 1, copy(r.wires)), "REGISTRY-MISMATCH") && isempty(reg.consumed),
        "GS-3: a changed caller record was not rejected / was consumed")
    orig = reg.records[r.spore_id]
    chk(throws_prefix(() -> germinate_structural_spore_s92_5!(reg, orig, 1, 1, copy(orig.wires); inj = Inj925(no_carrier = true)), "GERM-CARRIER") &&
        isempty(reg.consumed), "GS-3: a failed germination consumed the spore")
    l = germinate_structural_spore_s92_5!(reg, orig, 1, 1, copy(orig.wires))
    chk(reg.consumed == Set([orig.spore_id]) && throws_prefix(() -> germinate_structural_spore_s92_5!(reg, orig, 1, 2, copy(orig.wires)), "REGISTRY-CONSUMED"),
        "GS-3: second germination")
    chk(throws_prefix(() -> germinate_founder_s92_5!(SporeRegistry(TS, ARM_LIVE.name), 13, founder_patch(), gen0_wires(TS, 1)), "FOUNDER-SLOT"),
        "GS-3: founder slot 13 accepted")
    chk(throws_prefix(() -> germinate_founder_s92_5!(SporeRegistry(TS, ARM_LIVE.name), 1, founder_patch(), canon_wires(vcat(STD22[1:21], [(RB_NODE, MD_NODE)]))), "FOUNDER-WIRES"),
        "GS-3: a Gen 0 wiring with an rb / md edge accepted")
    rf = SporeRegistry(TS, ARM_LIVE.name); germinate_founder_s92_5!(rf, 1, founder_patch(), gen0_wires(TS, 1))
    chk(throws_prefix(() -> germinate_founder_s92_5!(rf, 1, founder_patch(), gen0_wires(TS, 1)), "FOUNDER-SLOT"), "GS-3: founder slot twice")
    rg = SporeRegistry(TS, ARM_LIVE.name); s1 = synth_spore(ARM_LIVE, STD22; gen = 1, emit_seq = seq_none(; gen = 1)); register_spore!(rg, s1)
    chk(all(tg -> throws_prefix(() -> germinate_structural_spore_s92_5!(rg, s1, tg, 1, copy(s1.wires)), "REGISTRY-GEN"), (0, 1, 3, 4)) &&
        isempty(rg.consumed), "GS-3: a generation mismatch was accepted")
    # transfer keys: g = 0 shared by the MUT arms (MUT tag), g >= 1 per arm name
    for s in TEST_SEEDS925
        chk(transfer_order(s, ARM_LIVE, 0, 40) == transfer_order(s, ARM_OFF, 0, 40) == transfer_order(s, ARM_YOKED, 0, 40) != transfer_order(s, ARM_NOMUT, 0, 40),
            "GS-3: g = 0 mut_tag keys")
        chk(length(unique([transfer_order(s, a, 1, 40) for a in ARMS])) == 4, "GS-3: g = 1 arm keys not distinct for $s")
    end
    for r in rs, (k, gs) in enumerate(r.gens)
        if k >= 2
            chk(gs.N == min(N_POP, r.bank_g[k-1]) && gs.N == length(r.gens[k-1].sel), "GS-3: $(r.arm) $(r.seed) N_$(k-1)")
        end
        chk(allunique(gs.sel) && all(i -> 1 <= i <= length(gs.bank), gs.sel) && issorted([x.spore_id for x in gs.bank]), "GS-3: selection / bank order")
        chk(all(x -> x.emitted_gen == k - 1 && x.owner_seed == r.seed && x.owner_arm == r.arm, gs.bank), "GS-3: bank ownership")
        chk(all(w -> is_canonical(w), gs.wires), "GS-3: a germinated wiring is not canonical in U_65")
    end
    re = empty_lineage()
    for r in vcat(rs, [re])
        chk(ledger_ok(r) && r.germinated_total == sum(r.N_g), "GS-3: external capital ledger $(r.arm) $(r.seed)")
        if r.extinct
            e = r.extinct_at + 2
            chk(all(k -> r.N_g[k] == 0 && r.spores_g[k] == 0 && r.alive_g[k] == 0 && r.bank_g[k] == 0, e:r.G), "GS-3: residual generations after extinction")
        end
    end
    # re-evaluation: the dominant wiring rule, the smoke sources at g_final = G_SMOKE - 1, the 8 + 1 conditions, determinism, NOMUT
    A = WireList([(1, 9), (2, 9)]); B = WireList([(1, 9), (3, 9)]); C = WireList([(1, 10)])
    chk(A < B < C && dominant_wireset([B, A, B, A, C]) == A && dominant_wireset([C, B, C]) == C && dominant_wireset([C, A, B]) == A &&
        dominant_wireset(WireList[]) === nothing && dominant_wireset([EMPTY0, A, EMPTY0]) == EMPTY0, "GS-3: dominant wiring / tie-break")
    R = Dict((r.arm, r.seed) => r for r in rs)
    for s in TEST_SEEDS925
        src = reeval_sources(R, s)
        chk(src.W_live == dominant_wireset(R[(ARM_LIVE.name, s)].gens[G_SMOKE].wires) && R[(ARM_LIVE.name, s)].gens[G_SMOKE].g == G_SMOKE - 1 &&
            src.W_nomut == dominant_wireset(R[(ARM_NOMUT.name, s)].gens[G_SMOKE].wires), "GS-3: reeval sources of $s")
    end
    chk(length(sb.rjobs) == 9 * length(TEST_SEEDS925) && all(x -> x.valid && x.finite, sb.rv), "GS-3: smoke re-evaluations $(length(sb.rjobs))")
    chk([j[2] for j in sb.rjobs[1:9]] == [c.name for c in RC_ALL], "GS-3: re-evaluation condition order")
    # the condition wirings: DROP_RB, DROP_NONRB (min(k_rb, n_nonrb) by the frozen key), missing source
    Wt = canon_wires([(RB_NODE, MD_NODE), (RB_NODE, 9), (9, MD_NODE), (1, 11), (2, 12), (9, 9)])
    dr = cond_wires(RC_DROPRB, Wt, nothing, TS); dn = cond_wires(RC_DROPNON, Wt, nothing, TS)
    exp_drop = fy_sample(mrng(TAG_RDROP, TS), [e for e in Wt if e[1] != RB_NODE], 2)
    chk(dr == [e for e in Wt if e[1] != RB_NODE] && length(dn) == 4 && count(e -> e[1] == RB_NODE, dn) == 2 && dn == canon_wires([e for e in Wt if !(e in exp_drop)]),
        "GS-3: DROP_RB / DROP_NONRB wirings")
    chk(cond_wires(RC_DROPNON, STD22, nothing, TS) == STD22 && all(c -> cond_wires(c, nothing, STD22, TS) === nothing, RC_MAIN) &&
        cond_wires(RC_NOMUTREF, nothing, STD22, TS) == STD22, "GS-3: k_rb = 0 / missing W_live_final")
    chk(run_reeval(TS, RC_LIVE, nothing) === REEVAL_NONE && REEVAL_NONE.paid_spores == 0 && REEVAL_NONE.missing_source && REEVAL_NONE.digest == "NONE",
        "GS-3: a missing wiring")
    # determinism of every condition on W_I (2 slots; twice), NOMUT (checked inside run_reeval), and the same-wiring identities
    D1 = Dict(slot => cached_donor(TS, REEVAL_GEN, slot) for slot in 1:2)
    rr = Dict{String,Any}()
    for c in RC_ALL
        ws = cond_wires(c, W_I, STD22, TS)
        x1 = run_reeval(TS, c, ws; npop = 2, donors32 = c === RC_YOKED ? D1 : nothing)
        x2 = run_reeval(TS, c, copy(ws); npop = 2, donors32 = c === RC_YOKED ? D1 : nothing)
        chk(x1.digest == x2.digest && x1.div_digest == x2.div_digest && x1.paid_spores == x2.paid_spores && x1.valid && x1.finite,
            "GS-3: re-evaluation $(c.name) not deterministic")
        rr[c.name] = x1
    end
    chk(rr["REEVAL_NO_DIV"].ndiv == 0 && rr["REEVAL_NO_DIV"].paid_spores == 0, "GS-3: NO_DIV divided")
    chk(rr["REEVAL_LIVE"].flip !== nothing && rr["REEVAL_LIVE"].flip.heads <= 2 * 5, "GS-3: flip diagnosis heads")
    chk(rr["REEVAL_MD_RB_OFF"].alive_steps >= 1, "GS-3: MD_RB_OFF ran no step (the per-step replica check active == nw vacuous)")
    # the re-evaluation external capital ledger (spec §4.1): missing (nothing) germinates 0 / 0.0, valid; executed N_REEVAL = 12 / 3600.0
    xm = run_reeval(TS, RC_LIVE, nothing)
    chk(xm.valid && xm.missing_source && xm.germinated === 0 && xm.ext_capital === 0.0 && reeval_ledger_ok(xm), "GS-3: missing re-evaluation ledger $(xm.germinated) / $(xm.ext_capital)")
    sfull = [x for x in sb.rv if !x.missing_source]
    chk(!isempty(sfull) && all(x -> x.valid && x.germinated === N_REEVAL && x.ext_capital === 3600.0 && reeval_ledger_ok(x), sfull) &&
        all(x -> x.germinated === 0 && x.ext_capital === 0.0 && reeval_ledger_ok(x), (x for x in sb.rv if x.missing_source)),
        "GS-3: smoke re-evaluation ledger (executed 12 / 3600.0, missing 0 / 0.0)")
    chk(all(x -> x.germinated === 2 && x.ext_capital === 600.0 && reeval_ledger_ok(x), values(rr)), "GS-3: npop = 2 re-evaluation ledger")
    chk(!reeval_ledger_ok(merge(sfull[1], (ext_capital = 3300.0,))) && !reeval_ledger_ok(merge(xm, (germinated = 12, ext_capital = 3600.0,))),
        "GS-3: a broken re-evaluation ledger was accepted")
    led = (missing = (germinated = xm.germinated, ext_capital = xm.ext_capital, valid = xm.valid),
           executed = (runs = length(sfull), germinated = sfull[1].germinated, ext_capital = sfull[1].ext_capital, valid = sfull[1].valid),
           smoke_missing_runs = count(x -> x.missing_source, sb.rv))
    # the 1-bit rb flip: divisions at t+1 alone vs over t+1..t+3 (spec §5.1 3). (i) a synthetic trace pair where the two differ in sign;
    # (ii) one real head of W_I (rb -> md direct) slot 1: div1 / div equal the recount from both branch traces, and div1 <= div
    tb = [(s = 10, ndiv = 1), (s = 11, ndiv = 2), (s = 12, ndiv = 0), (s = 13, ndiv = 3), (s = 14, ndiv = 9)]
    tf = [(s = 10, ndiv = 1), (s = 11, ndiv = 0), (s = 12, ndiv = 4), (s = 13, ndiv = 3), (s = 14, ndiv = 9)]
    fb = flip_divs(tb, 10); ff = flip_divs(tf, 10)
    chk(fb == (t1 = 2, t13 = 5) && ff == (t1 = 0, t13 = 7) && ff.t1 - fb.t1 == -2 && ff.t13 - fb.t13 == 2, "GS-3: flip divisions t+1 / t+1..t+3 (synthetic) $fb $ff")
    syn = [(direct = (false, true), indirect = ([false], [true]), div1 = (fb.t1, ff.t1), div = (fb.t13, ff.t13)),
           (direct = (true, true), indirect = ([true], [true]), div1 = (1, 1), div = (1, 4))]
    fs = flip_summary(syn)
    chk(fs.div1_base == 3 && fs.div1_flip == 1 && fs.div_base == 6 && fs.div_flip == 11 && occursin(" 6 11 3 1]", flip_text(fs)), "GS-3: flip_summary t+1 / t+1..t+3 $fs")
    fp3 = founder_patch(); reg3 = SporeRegistry(TS, REEVAL_ARM_NAME); dvt3 = drive_table(TS, REEVAL_GEN); t03 = t_depl_start(TS, REEVAL_GEN)
    ru3 = reeval_tabl_stream(TS, 1, T_GEN)
    x3 = run_individual(germinate_reeval_s92_5!(reg3, 1, fp3, W_I), TS, REEVAL_GEN, 1, cfg_reeval(RC_LIVE), reg3; steps = T_GEN, ru = ru3,
                        drive = s -> dvt3[s+1], t0 = t03, heads = 5)
    chk(!isempty(x3.heads), "GS-3: no representative step head on W_I slot 1")
    h3 = x3.heads[1]; f3 = flip_branches(h3, TS, 1, ru3, dvt3, t03)
    br3(fa) = run_individual(h3.life, TS, REEVAL_GEN, 1, cfg_reeval(RC_LIVE), nothing; steps = min(4, T_GEN - h3.s), ru = ru3, drive = s -> dvt3[s+1],
                             t0 = t03, s0 = h3.s, pred0 = h3.pred, flip_at = fa, trace = true)
    a3 = br3(-1); b3 = br3(h3.s)
    n1(x) = sum((e.ndiv for e in x.trace if e.s == h3.s + 1); init = 0); n13(x) = sum((e.ndiv for e in x.trace if e.s in h3.s+1:h3.s+3); init = 0)
    chk(f3.div1 == (n1(a3), n1(b3)) && f3.div == (n13(a3), n13(b3)) && f3.div1[1] <= f3.div[1] && f3.div1[2] <= f3.div[2],
        "GS-3: flip divisions on W_I slot 1 head $(h3.s): $(f3.div1) / $(f3.div)")
    flipdiv = (synthetic = (div1_diff = ff.t1 - fb.t1, div13_diff = ff.t13 - fb.t13),
               W_I_head = (s = h3.s, md_t1 = f3.direct, div1 = f3.div1, div1_diff = f3.div1[2] - f3.div1[1], div13 = f3.div, div13_diff = f3.div[2] - f3.div[1]))
    # (a) active == nw: the per-step replica of :md_rb_off (MDRBOFF-REPLICA) ran on W_I and on every smoke MD_RB_OFF re-evaluation
    nrep = rr["REEVAL_MD_RB_OFF"].alive_steps + sum((x.alive_steps for (j, x) in zip(sb.rjobs, sb.rv) if j[2] == RC_MDRBOFF.name); init = 0)
    pr = pred_reversal_check()                 # (b)
    ce = counterexample_check()                # (c)
    pp = positive_path_check()                 # (d)
    rv(p) = (paid_spores = p, missing_source = false); MISS = REEVAL_NONE
    cases4 = [(rv(5), rv(3), :both_alive, 2, true, false), (rv(3), rv(3), :both_alive, 0, false, false), (rv(2), rv(4), :both_alive, -2, false, false),
              (MISS, rv(4), :live_missing, -4, false, false), (MISS, rv(0), :live_missing, 0, false, false),
              (rv(4), MISS, :nomut_missing, 4, true, true), (rv(0), MISS, :nomut_missing, 0, false, false), (MISS, MISS, :both_missing, 0, false, false)]
    for (m, c, cs, d, w, cw) in cases4
        y = reeval_delta(m, c)
        chk(y.case === cs && y.delta == d && y.win == w && y.nomut_extinct_win == cw, "GS-3: 4-case rule $(cs) gave $y")
    end
    for s in TEST_SEEDS925
        chk(all(t -> drive_table(s, REEVAL_GEN)[t+1] == gen_drive(s, REEVAL_GEN, t), 0:T_GEN-1), "GS-3: the re-evaluation drive of $s")
    end
    return (extinct_smoke = count(r -> r.extinct, rs), ledger_runs = length(rs) + 1, child_edges = length(l.b.edges), reevals = length(sb.rv),
            reeval_paid = [x.paid_spores for x in sb.rv], replica_steps = nrep, pred_reversal = pr, counterexample = ce, two_step = pp,
            four_cases = length(cases4), conditions_deterministic = length(RC_ALL), reeval_ledger = led, flip_divisions = flipdiv)
end

# The engine copy against the S91b adapter's _live_s91b (12-node newborn(false), :off_zero, :forced_div is the unchanged physics), and the
# 14-node circuit without rb / md edges against the 12-node one (:normal: md has no input, allow_div = true): worlds bit-equal.
function engine_identity(seed::Integer, steps::Integer)
    st = AM.make_s91b_initial_state(seed, AD8); l = st.life; pred = st.pred
    ru = AM.rand_u64_stream(seed, steps); n = 0
    for s in 0:steps-1
        AM._empty_body(l) && break
        g = AM.env_drive(:env_stat, s)
        ast = AM.AUEATabLMemState(l, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        b1 = AM._Box(AM.NOREC); b2 = AM._Box(AM.NOREC)
        n1 = live925(H925(AM._make_draw(b1, AD8, ast, ru[s+1]), s, RunCfg("TEST", false, :off_zero, :forced_div, nothing)), l, g)
        n2 = Base.invokelatest(AM._live_s91b, AM._make_draw(b2, AD8, ast, ru[s+1]), l, g, 0.02, 0.004, 0.002, :bin3, true, true, false)
        chk(AM.onelife_encode(n1) == AM.onelife_encode(n2), "GS-4: _live_s92_5 differs from _live_s91b at step $s")
        r = b1.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        l = n1; n += 1
    end
    return (steps = n,)
end
function engine_identity_14(steps::Integer)
    fp = founder_patch(); ws = gen0_wires(TS, 1)
    b12 = LabCore.newborn(false); b12.edges = NTuple{3,Int}[(a, c, 1) for (a, c) in ws]; b12.q0 = Int[q0_rule(a, c) for (a, c) in ws]; LabCore.reindex!(b12)
    l14 = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, ws, noise_state(TS, 0, 1))
    l12 = OneLife2(LabCore.init(b12), b12, copy(PERM17), l14.noise, deepcopy(l14.w), copy(l14.pool), 0, false, nothing)
    p14 = AM.TabL(); p12 = AM.TabL(); ru = tabl_stream(TS, 0, 1, T_GEN); n = 0
    for s in 0:steps-1
        (AM._empty_body(l14) || AM._empty_body(l12)) && break
        g = drv0()[s+1]
        b1 = AM._Box(AM.NOREC); b2 = AM._Box(AM.NOREC)
        n14 = live925(H925(AM._make_draw(b1, AD8, AM.AUEATabLMemState(l14, p14, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]), s,
                           RunCfg("TEST", false, :self_live, :normal, nothing)), l14, g)
        n12 = live925(H925(AM._make_draw(b2, AD8, AM.AUEATabLMemState(l12, p12, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]), s,
                           RunCfg("TEST", false, :off_zero, :forced_div, nothing)), l12, g)
        (bits_eq(n14.w.B, n12.w.B) && bits_eq(n14.w.A, n12.w.A) && n14.w.C == n12.w.C && n14.w.port.reservoir === n12.w.port.reservoir &&
         bits_eq(n14.pool, n12.pool) && n14.noise == n12.noise && n14.circuit.q == n12.circuit.q && n14.circuit.active[1:12] == n12.circuit.active) ||
            error("GS-4: the 14-node circuit without rb / md edges differs from the 12-node one at step $s")
        p14 = b1.rec.drawn ? AM.update_c(p14, b1.rec.k, b1.rec.a_draw, b1.rec.Y_t, AM.OpCount()) : p14
        p12 = b2.rec.drawn ? AM.update_c(p12, b2.rec.k, b2.rec.a_draw, b2.rec.Y_t, AM.OpCount()) : p12
        l14 = n14; l12 = n12; n += 1
    end
    return n
end
function gate_gs4()
    sb = smoke_batch(); rs = sb.rs; fp = founder_patch()
    base = germinate_founder_s92_5!(SporeRegistry(TS, ARM_LIVE.name), 1, fp, gen0_wires(TS, 1))
    deadl = AM._detect(base)
    emptyl = deepcopy(base); emptyl.w.C .= 0x00
    (deadl.dead && !AM._empty_body(deadl) && !emptyl.dead && AM._empty_body(emptyl)) || error("GS-4: death fixtures malformed")
    function counted(l)
        d0 = NDETECT925[]; l0 = NLIVE925[]; c0 = NCUT925[]
        y = run_individual(l, TS, 0, 1, cfg_arm(ARM_LIVE), nothing; steps = 50)
        return (y, NDETECT925[] - d0, NLIVE925[] - l0, NCUT925[] - c0)
    end
    ya, da, la, ca = counted(deadl)
    chk(da == 0 && la == 0 && ca == 0 && ya.nexec == 0 && ya.ndet == 0 && ya.life === deadl && isempty(ya.emits), "GS-4: (a) dead: _detect $da, _live $la, cuts $ca")
    yb, db, lb, cb = counted(emptyl)
    chk(db == 1 && lb == 0 && cb == 0 && yb.ndet == 1 && yb.dead && yb.death == 0 && yb.life.dead && isempty(yb.emits),
        "GS-4: (b) empty body: _detect $db, _live $lb, cuts $cb")
    chk(throws_prefix(() -> try_emit_s92_5!(deadl, mkctx(ARM_LIVE)), "DEATH-GATE") && throws_prefix(() -> try_emit_s92_5!(emptyl, mkctx(ARM_LIVE)), "DEATH-GATE"),
        "GS-4: death gate")
    # FOUNDER_PATCH: the frozen canonical hash, reproduced by a fresh computation
    chk(fp.sha == FOUNDER_SHA925, "GS-4: founder_patch_sha256 $(fp.sha) != the frozen $FOUNDER_SHA925")
    chk(length(fp.cell_B) == K_CELLS && all(b -> b >= THETA_EXIST, fp.cell_B) && fp.cell_rel == rel_coords(fp.sites) &&
        fp.sha == founder_sha_of(fp.cell_rel, fp.cell_B), "GS-4: founder patch")
    f2 = compute_founder()
    chk(f2.sha == fp.sha == FOUNDER_SHA925 && bits_eq(f2.cell_B, fp.cell_B) && f2.emitted_step == fp.emitted_step == 0, "GS-4: founder patch not reproduced")
    # Gen 0: the 4 arms share the founder patch and the 12 U_48 22-edge wirings (no rb / md edge) and the germinated states
    ng = 0
    for s in TEST_SEEDS925
        w0 = gen0_set(s); L = [lin_of(rs, a, s) for a in ARMS]
        chk(all(w -> length(w) == INIT_EDGES && is_canonical(w) && in_u48(w) && wire_comp(w).n_md == 0 && wire_comp(w).k_rb == 0, w0) &&
            length(unique(w0)) >= 2, "GS-4: Gen 0 wires of $s")
        chk(all(r -> r.g0_wires == w0 && r.gen0_digest == gen0_digest_of(FOUNDER_SHA925, w0), L) && length(unique([r.gen0_digest for r in L])) == 1,
            "GS-4: Gen 0 digests differ for $s")
        chk(length(unique([r.gens[1].idig for r in L])) == 1, "GS-4: Gen 0 germinated states differ across the 4 arms for $s")
        # the MUT 3 arms: bank_0 records equal but for the owner, the same selection and bit-equal g = 1 germinated states
        M = [lin_of(rs, a, s) for a in MUT3]
        b1 = M[1].gens[1]
        for r in M[2:end]
            g1 = r.gens[1]
            chk(length(g1.bank) == length(b1.bank) && all(k -> rec_digest(rec_as(g1.bank[k], M[1].arm)) == rec_digest(b1.bank[k]), eachindex(b1.bank)) &&
                g1.sel == b1.sel, "GS-4: bank_0 of $(r.arm) differs from $(M[1].arm) for $s")
            chk(r.G < 2 || r.gens[2].idig == M[1].gens[2].idig, "GS-4: g = 1 germinated states of $(r.arm) differ for $s")
        end
        ng += 1
    end
    ei = engine_identity(TS, 50); e14 = engine_identity_14(200)
    chk(ei.steps == 50 && e14 >= 50, "GS-4: engine identity covered $(ei.steps) / $e14 steps")
    return (death_a = (da, la, ca), death_b = (db, lb, cb), founder_sha = fp.sha, founder_frozen_match = fp.sha == FOUNDER_SHA925,
            founder_step = fp.emitted_step, gen0_seeds = ng, bank0_mut3 = [length(lin_of(rs, ARM_LIVE, s).gens[1].bank) for s in TEST_SEEDS925],
            engine_identity_steps = ei.steps, engine_identity_14_vs_12 = e14)
end

# GS-5: every evaluation and test seed (20): shift_stat(seed, 0..32) 33 distinct in 1..999, the g = 32 circular distance >= 16, t_depl_start
# in 250..450, shift_depl in 0..199, the drive equal to the formula, the overlap counts of g = 32 with g = 0..31 (= the prechecked 4 / 6 / 0);
# the donors: make_yoked_input takes (seed, g, slot) only, every step read from a live donor, donor_idx <= T_GEN.
function gate_gs5()
    rows = []
    for s in vcat(collect(EVAL_SEEDS), collect(TEST_SEEDS925))
        shs = [shift_stat(s, g) for g in 0:REEVAL_GEN]
        chk(length(shs) == 33 && all(x -> 1 <= x <= 999, shs) && allunique(shs), "GS-5: $s shift_stat $(shs)")
        d = minimum(circ1000(shs[33], x) for x in shs[1:32])
        chk(d >= REEVAL_MIN_CIRC, "GS-5: $s re-evaluation phase at circular distance $d < $REEVAL_MIN_CIRC")
        ds = [t_depl_start(s, g) for g in 0:REEVAL_GEN]; dp = [shift_depl(s, g) for g in 0:REEVAL_GEN]
        chk(all(x -> DEPL_START_MIN <= x <= DEPL_START_MAX, ds) && all(x -> 0 <= x <= ENV_DEPL_PERIOD - 1, dp), "GS-5: $s depletion schedule")
        push!(rows, (seed = s, min_cd = d, ov_start = ds[33] in ds[1:32], ov_phase = dp[33] in dp[1:32],
                     ov_joint = (ds[33], dp[33]) in collect(zip(ds[1:32], dp[1:32]))))
    end
    for s in TEST_SEEDS925, g in (0, 3, REEVAL_GEN)
        t0 = t_depl_start(s, g); ss = shift_stat(s, g); sd = shift_depl(s, g); dt = drive_table(s, g)
        chk(all(t -> dt[t+1] == gen_drive(s, g, t) == (t < t0 ? AM.env_drive(:env_stat, t + ss) : t < t0 + DEPL_LEN ?
                AM.env_drive(:env_depl, t - t0 + sd) : AM.env_drive(:env_stat, t + ss)), 0:T_GEN-1), "GS-5: drive of ($s, $g)")
        chk(count(t -> phase_of(t0, t) == 2, 0:T_GEN-1) == DEPL_LEN, "GS-5: depletion length of ($s, $g)")
    end
    chk(all(t -> AM.env_drive(:env_stat, t) == AM.env_drive(:env_stat, t + ENV_STAT_PERIOD), 0:1999) &&
        all(t -> AM.env_drive(:env_depl, t) == AM.env_drive(:env_depl, t + ENV_DEPL_PERIOD), 0:1999), "GS-5: env periods 1000 / 200")
    o1 = count(r -> r.ov_start, rows); o2 = count(r -> r.ov_phase, rows); o3 = count(r -> r.ov_joint, rows); mcd = minimum(r.min_cd for r in rows)
    chk(length(rows) == 20 && mcd >= REEVAL_MIN_CIRC && (o1, o2, o3) == (PRECHECK_DSTART_OVERLAPS, PRECHECK_DPHASE_OVERLAPS, PRECHECK_JOINT_OVERLAPS),
        "GS-5: overlaps $o1 / $o2 / $o3 (prechecked 4 / 6 / 0), min circular distance $mcd")
    # donors
    m = only(methods(make_yoked_input))
    chk(m.sig == Tuple{typeof(make_yoked_input),Integer,Integer,Integer}, "GS-5: make_yoked_input signature $(m.sig)")
    D = smoke_batch().D
    chk(length(D) == length(TEST_SEEDS925) * length(smoke_donor_gens()) * N_POP, "GS-5: $(length(D)) donor sequences")
    for (k, d) in D
        chk(d.origin == k && d.origin_arm == DONOR_ARM.name && 1 <= d.n_donors <= T_GEN && all(x -> 1 <= x <= d.n_donors, d.donor_at) &&
            issorted(d.donor_at) && d.donor_at[1] == 1 && d.donor_at[end] == d.n_donors, "GS-5: donor $(k)")
        check_donor(RunCfg("X", true, :yoked_donor, :normal, d), k...)
    end
    d1 = make_yoked_input(TS, 0, 1)
    chk(d1.digest == D[(TS, 0, 1)].digest, "GS-5: donor sequence not reproduced")
    chk(D[(TS, 0, 1)].digest != D[(TS, 0, 2)].digest && D[(TS, 0, 1)].digest != D[(TS, 1, 1)].digest, "GS-5: donor keys not distinct")
    return (lineages = length(rows), min_reeval_circ = mcd, depl_start_overlaps = "$o1/20", depl_phase_overlaps = "$o2/20", joint_overlaps = "$o3/20",
            per_seed_min_cd = [r.seed => r.min_cd for r in rows], donors = length(D), max_donors = maximum(d.n_donors for d in values(D)),
            mean_donors = sum(d.n_donors for d in values(D)) / length(D))
end

function gate_gs6()
    Threads.nthreads() >= 2 || error("GS-6: needs julia -t >= 2 (nthreads = $(Threads.nthreads()))")
    sb = smoke_batch()
    cmd = `$(Base.julia_cmd()) --project=$(LAB925) -t 1 $(@__FILE__) smoke_t1`
    cout = IOBuffer(); cerr = IOBuffer()
    pr = run(pipeline(ignorestatus(cmd); stdout = cout, stderr = cerr))
    txt = String(take!(cout))
    chk(pr.exitcode == 0, "GS-6: the -t 1 subprocess exit code $(pr.exitcode): $(first(String(take!(cerr)), 600))")
    ls = split(txt, '\n')
    for (pre, mine) in (("DONOR ", smoke_donor_lines(sb.D)), ("DIG ", [dig_line(r) for r in sb.rs]), ("REEVAL ", smoke_reeval_lines(sb)))
        got = Set([String(l) for l in ls if startswith(l, pre)])
        chk(length(got) == length(mine) && got == Set(mine), "GS-6: -t 1 vs -t $(Threads.nthreads()) $pre lines differ ($(length(setdiff(Set(mine), got))) of $(length(mine)))")
    end
    nt = only([l for l in ls if startswith(l, "NTHREADS ")]); chk(nt == "NTHREADS 1", "GS-6: subprocess $nt")
    num(k) = parse(Float64, split(only([l for l in ls if startswith(l, k * " ")]))[2])
    t1 = num("SECONDS"); st1 = Int(num("STEPS")); rt1 = num("REEVAL_SECONDS"); rs1 = Int(num("REEVAL_STEPS")); dt1 = num("DONOR_SECONDS")
    chk(st1 == sb.steps && rs1 == sb.rsteps, "GS-6: step counts differ ($st1 / $(sb.steps), re-evaluation $rs1 / $(sb.rsteps))")
    rate12 = (sb.steps + sb.rsteps + sb.dsteps) / (sb.wall + sb.rwall + sb.dwall); rate1 = (st1 + rs1 + sb.dsteps) / (t1 + rt1 + dt1)
    per_lg = sb.steps / (length(sb.rs) * G_SMOKE)
    nrv = count(x -> !x.missing_source, sb.rv)
    per_rv = nrv == 0 ? Float64(N_REEVAL * T_GEN) : sb.rsteps / nrv
    est_steps = per_lg * 64 * G_GENS + per_rv * 144 + 16 * 33 * N_POP * T_GEN
    est_main = est_steps / rate12
    est_rep = (per_lg * 8 * G_GENS + per_rv * 18 + 2 * 33 * N_POP * T_GEN) / rate1
    return (lineage_runs = length(sb.rs), reevals = length(sb.rv), donors = length(sb.D), nthreads = Threads.nthreads(), living_steps = sb.steps,
            reeval_steps = sb.rsteps, donor_steps = sb.dsteps, wall_t12 = sb.wall, wall_t1 = t1, reeval_wall_t12 = sb.rwall, reeval_wall_t1 = rt1,
            donor_wall_t12 = sb.dwall, donor_wall_t1 = dt1, rate_t12 = rate12, rate_t1 = rate1, per_lineage_gen = per_lg, per_reeval = per_rv,
            est_steps = est_steps, est_main_s = est_main, est_rep_s = est_rep)
end

# ================================================================ GS-6 reuse contract (spec §4.3): out/smoke.fingerprint
const SMOKE_PATH925 = joinpath(OUT925, "smoke.out")
const FP_PATH925 = joinpath(OUT925, "smoke.fingerprint")
const SMOKE_PASS_LINE = "smoke: GS-1..GS-7: PASS"
const FP_KEYS = vcat(["julia_version", "os_arch", "nthreads", "project_toml_sha256", "manifest_toml_sha256", "run_script_sha256", "nc_script_sha256",
                      "predictions_toml_sha256", "spec_md_sha256"], ["sha256:$(p)" for (p, _) in UNCHANGED925], ["smoke_out_sha256"])
function fingerprint_env(; sha = filesha)
    d = Dict{String,String}("julia_version" => string(VERSION), "os_arch" => "$(Sys.MACHINE) $(Sys.KERNEL) $(Sys.ARCH)",
                            "nthreads" => string(Threads.nthreads()), "project_toml_sha256" => sha("Project.toml"),
                            "manifest_toml_sha256" => sha("Manifest.toml"), "run_script_sha256" => sha(SCRIPTS925[1]),
                            "nc_script_sha256" => sha(SCRIPTS925[2]), "predictions_toml_sha256" => sha(FROZEN925[1][1]),
                            "spec_md_sha256" => sha(FROZEN925[2][1]))
    for (p, _) in UNCHANGED925; d["sha256:$(p)"] = sha(p); end
    return d
end
fingerprint_text(d::Dict) = join(["$(k)=$(d[k])" for k in FP_KEYS], "\n") * "\n"
function parse_fingerprint(txt::AbstractString)
    d = Dict{String,String}()
    for l in split(txt, '\n')
        isempty(l) && continue
        i = findfirst('=', l); i === nothing && error("FINGERPRINT: malformed line $(repr(l))")
        k = String(l[1:i-1]); haskey(d, k) && error("FINGERPRINT: duplicate key $k")
        d[k] = String(l[i+1:end])
    end
    return d
end
# Never throws: (ok, reason). ok only when every fingerprint item is present (no extra), equal to the current environment and disk,
# smoke_out_sha256 equals the SHA-256 of out/smoke.out as read, out/smoke.out is a legitimate pass and, if given, contains every donor /
# lineage / re-evaluation line of this process.
function gs6_reuse_check(fp_txt::AbstractString, smoke_txt::AbstractString, now::Dict, smoke_sha::AbstractString; batch_lines = nothing,
                         want_script = nothing)
    try
        st = parse_fingerprint(fp_txt)
        Set(keys(st)) == Set(FP_KEYS) || return (ok = false, reason = "fingerprint keys differ (extra $(setdiff(keys(st), FP_KEYS)), missing $(setdiff(FP_KEYS, keys(st))))")
        for k in FP_KEYS
            k == "smoke_out_sha256" && continue
            (haskey(now, k) && st[k] == now[k]) || return (ok = false, reason = "fingerprint $k = $(st[k]) != current $(get(now, k, "<missing>"))")
        end
        st["smoke_out_sha256"] == smoke_sha || return (ok = false, reason = "smoke_out_sha256 $(st["smoke_out_sha256"]) != out/smoke.out $smoke_sha")
        ls = split(smoke_txt, '\n')
        SMOKE_PASS_LINE in ls || return (ok = false, reason = "out/smoke.out has no '$SMOKE_PASS_LINE' line")
        any(l -> occursin("FAIL", l), ls) && return (ok = false, reason = "out/smoke.out has a FAIL line")
        for k in 1:7
            count(l -> startswith(l, "GS-$k PASS"), ls) == 1 || return (ok = false, reason = "out/smoke.out lacks exactly one GS-$k PASS line")
        end
        ws = want_script === nothing ? "script_sha256 run=$(now["run_script_sha256"]) nc=$(now["nc_script_sha256"])" : want_script
        (want_script !== nothing || ws == script_sha_line925()) || return (ok = false, reason = "the current script_sha256 line differs from the scripts on disk")
        sl = [l for l in ls if startswith(l, "script_sha256")]
        length(sl) == 1 || return (ok = false, reason = "out/smoke.out has $(length(sl)) script_sha256 lines (exactly 1 required)")
        sl[1] == ws || return (ok = false, reason = "out/smoke.out lacks the current script_sha256 line")
        if batch_lines !== nothing
            miss = setdiff(Set(batch_lines), Set(String.(ls)))
            isempty(miss) || return (ok = false, reason = "$(length(miss)) donor / lineage / re-evaluation lines of this process are not in out/smoke.out")
        end
        return (ok = true, reason = "out/smoke.fingerprint ($(length(FP_KEYS)) items) and out/smoke.out match")
    catch e
        return (ok = false, reason = "fingerprint check: $(emsg(e))")
    end
end
function gs6_reuse_decision(; sha = filesha, read_fp = () -> read(FP_PATH925, String), read_smoke = () -> read(SMOKE_PATH925, String),
                            batch = () -> smoke_all_lines(smoke_batch()))
    try
        ftxt = read_fp(); stxt = read_smoke()
        return gs6_reuse_check(ftxt, stxt, fingerprint_env(; sha = sha), bytes2hex(sha256(stxt)); batch_lines = batch())
    catch e
        return (ok = false, reason = "out/smoke.fingerprint / out/smoke.out not read: $(emsg(e))")
    end
end
function gs6_reuse_or_run(; kw...)
    r = gs6_reuse_decision(; kw...)
    r.ok && return (reused = true, reason = r.reason)
    return (reused = false, refused = r.reason, rerun = gate_gs6())
end

# ================================================================ NC record, prechecks and the 6-way gate (spec §4.3 GS-7, §5.3)
script_sha_line(; sha = filesha) = "script_sha256 run=$(sha(SCRIPTS925[1])) nc=$(sha(SCRIPTS925[2]))"
function nc_parse(l::AbstractString)
    i = findfirst(':', l); i === nothing && return nothing
    id = String(l[1:i-1]); t = split(l[i+1:end])
    (isempty(t) || occursin(' ', id)) && return nothing
    return (id, String(t[1]))
end
# The NC log: exactly 1 script_sha256 line, equal to the current one (else INVALID); then a confirmed ACCEPTED_UNEXPECTEDLY of a required
# id: STOP_REDESIGN; then exactly the 32 ids once each, all REJECTED_AS_EXPECTED (else INVALID).
function nc_log_status(ls::Vector{String}; want_sha::String)
    sh = [l for l in ls if startswith(l, "script_sha256")]
    length(sh) == 1 || return (status = :INVALID, msg = "$(length(sh)) script_sha256 lines (exactly 1 required)")
    sh[1] == want_sha || return (status = :INVALID, msg = "script_sha256 line $(repr(sh[1])) != current $(repr(want_sha))")
    nl = [l for l in ls if startswith(l, "NC-")]
    ps = [nc_parse(l) for l in nl]
    acc = nc_accepted925(ls; want_sha = want_sha)
    isempty(acc) || return (status = :STOP_REDESIGN, msg = "unexpected acceptance confirmed: $(acc)")
    any(p -> p === nothing, ps) && return (status = :INVALID, msg = "a malformed NC line")
    ids = [p[1] for p in ps]
    unknown = setdiff(ids, NC_IDS925)
    isempty(unknown) || return (status = :INVALID, msg = "unknown NC ids $(unknown)")
    dup = [i for i in unique(ids) if count(==(i), ids) > 1]
    isempty(dup) || return (status = :INVALID, msg = "duplicate NC ids $(dup) ($(length(ids)) NC lines)")
    miss = setdiff(NC_IDS925, ids)
    isempty(miss) || return (status = :INVALID, msg = "missing NC ids $(miss)")
    bad = [p[1] for p in ps if p[2] != "REJECTED_AS_EXPECTED"]
    isempty(bad) || return (status = :INVALID, msg = "NC ids not REJECTED_AS_EXPECTED: $(bad)")
    length(ids) == 32 || return (status = :INVALID, msg = "$(length(ids)) NC lines")
    return (status = :OK, msg = "32 NC ids exactly once each, REJECTED_AS_EXPECTED, 1 script_sha256 line OK")
end
smoke_gates() = (gs1 = gate_gs1(), gs2 = gate_gs2(), gs3 = gate_gs3(), gs4 = gate_gs4(), gs5 = gate_gs5(), gs7 = gate_gs7(), gs6 = gs6_reuse_or_run())
# E0's required checks of run, every file read inside try; never throws.
function run_prechecks(say; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha,
                       read_nc = () -> readlines(NC_PATH925), gates = smoke_gates)
    fails = String[]; nc = :UNKNOWN
    try
        frozen92_5(; read_lines = read_lines, read_text = read_text, sha = sha); say("frozen92_5: OK")
    catch e
        push!(fails, "frozen92_5: $(emsg(e))")
    end
    try
        for (p, h) in UNCHANGED925
            (x = sha(p)) == h || error("SHA-256 of $p is $x, expected $h (unchanged reference)")
        end
        say("unchanged references: 12 SHA-256 OK (the runtime include closure)")
    catch e
        push!(fails, "unchanged references: $(emsg(e))")
    end
    try
        want = script_sha_line(; sha = sha)
        r = nc_log_status(read_nc(); want_sha = want); nc = r.status
        r.status === :OK ? say("neg_controls.out: $(r.msg)") : push!(fails, "neg_controls.out: $(r.msg)")
    catch e
        nc = :INVALID; push!(fails, "neg_controls.out: $(emsg(e))")
        x = nc_stop_check925(; read_nc = read_nc)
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
        say("E0: MISS; stage5_gate: $gate")
    catch
    end
    return (ok = false, gate = gate, fails = fails)
end
# The 6-way gate in its priority order (spec §5.3).
function stage5_gate(; nc_status::Symbol, e0::Bool, gen0_zero::Int, e2::NTuple{3,Int}, e3::NTuple{4,Int})
    nc_status === :STOP_REDESIGN && return (gate = "STOP_REDESIGN", partial_label = "", e3_missing = String[], e2_passed = String[])
    (nc_status === :OK && e0) || return (gate = "INVALID", partial_label = "", e3_missing = String[], e2_passed = String[])
    gen0_zero > E1_LE && return (gate = "HOLD_GEN0_COLLAPSE", partial_label = "", e3_missing = String[], e2_passed = String[])
    p2 = [w >= E2_WINS for w in e2]; p3 = [w >= E3_WINS for w in e3]
    e2p = ["E2a", "E2b", "E2c"][p2]
    all(p2) && all(p3) && return (gate = "STAGE5_INTERO_PASS", partial_label = "", e3_missing = String[], e2_passed = e2p)
    if all(p2)
        miss = ["E3a", "E3b", "E3c", "E3d"][.!p3]
        lab = (p3[1] && p3[2] && p3[3] && !p3[4]) ? PARTIAL_LABELS[1] : PARTIAL_LABELS[2]
        return (gate = "STAGE5_PARTIAL_HOLD", partial_label = lab, e3_missing = miss, e2_passed = e2p)
    end
    return (gate = "HOLD_NO_INTERO_GAIN", partial_label = "", e3_missing = String[], e2_passed = e2p)
end
gate_line(gt) = "stage5_gate: $(gt.gate)" * (isempty(gt.partial_label) ? "" : " partial_label=$(gt.partial_label) e3_missing=$(join(gt.e3_missing, ","))") *
                (gt.gate == "HOLD_NO_INTERO_GAIN" ? " e2_passed_components=$(isempty(gt.e2_passed) ? "none" : join(gt.e2_passed, ","))" : "")

# The consumed and reserved seeds of the repository (spec §1 / GS-7): S92-0..S92-4 (evaluation, selection, test, child) and the unused
# main-line seeds; S92-5's evaluation, margin, test and spare seeds intersect none of them nor each other.
const CONSUMED_SEEDS = vcat(collect(920001:920024), collect(929001:929004), collect(921001:921024), collect(921101:921148),
                            collect(929101:929104), collect(922001:922024), collect(929201:929204), collect(1422001:1422024),
                            collect(1429201:1429204), collect(923001:923024), collect(929301:929304), collect(924001:924024), collect(929401:929404))
const UNUSED_MAIN_SEEDS = vcat(collect(1600:1617), collect(2860:2899))

function gate_gs7()
    good_sha = script_sha_line()
    good = ["# synthetic NC log (GS-7 only)"; good_sha; ["$id: REJECTED_AS_EXPECTED (gate=X, normal_control=PASS) :: synthetic" for id in NC_IDS925]]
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
    flip1(h) = (h[1] == '0' ? "1" : "0") * h[2:end]
    ptxt = read_text_lab(FROZEN925[1][1])
    jsh = only([h for (p, h) in UNCHANGED925 if p == "core/jsmath.jl"])
    chk(occursin(jsh, ptxt), "GS-7: [unchanged_refs] fixture")
    cases = [
        ("NC log missing", (read_nc = () -> throw(SystemError("opening file $(NC_PATH925)", 2)),)),
        ("NC log read I/O error", (read_nc = () -> throw(SystemError("opening file $(NC_PATH925)", 13)),)),
        ("script_sha256 missing", (read_nc = () -> [good[1:i1-1]; good[i1+1:end]],)),
        ("script_sha256 duplicate", (read_nc = () -> [good[1:i1]; good_sha; good[i1+1:end]],)),
        ("script_sha256 extra", (read_nc = () -> [good; wrong],)),
        ("script_sha256 mismatch", (read_nc = () -> [good[1:i1-1]; wrong; good[i1+1:end]],)),
        ("NC id missing (31 lines)", (read_nc = () -> without("NC-I4"),)),
        ("NC id duplicate (33 lines)", (read_nc = () -> [good; line("NC-E2b", "REJECTED_AS_EXPECTED")],)),
        ("NC id unknown / extra", (read_nc = () -> [good; line("NC-I12", "REJECTED_AS_EXPECTED")],)),
        ("NC wrong reason", (read_nc = () -> [without("NC-I3"); line("NC-I3", "WRONG_REASON")],)),
        ("NC normal control failed", (read_nc = () -> [without("NC-E5b"); line("NC-E5b", "NORMAL_CONTROL_FAIL")],)),
        ("NC malformed line", (read_nc = () -> [without("NC-E6c"); "NC-E6c REJECTED_AS_EXPECTED"],)),
        ("NC accepted under a wrong script_sha256", (read_nc = () -> [[l == good_sha ? wrong : l for l in without("NC-I11")]; line("NC-I11", "ACCEPTED_UNEXPECTEDLY")],)),
        ("freeze file missing", (read_lines = p -> throw(SystemError("opening file $p", 2)),)),
        ("freeze file with an empty line", (read_lines = p -> [read_lines_lab(p); ""],)),
        ("freeze file with an extra line", (read_lines = p -> [read_lines_lab(p); read_lines_lab(p)[1]],)),
        ("predictions unreadable", (read_text = p -> throw(SystemError("opening file $p", 13)),)),
        ("predictions field changed", (read_text = p -> replace(read_text_lab(p), "late_start_gen = 24" => "late_start_gen = 23"),)),
        ("[unchanged_refs] 1 digit changed", (read_text = p -> replace(read_text_lab(p), jsh => flip1(jsh)),)),
        ("spec SHA-256 mismatch", (sha = p -> p == FROZEN925[2][1] ? repeat('0', 64) : filesha(p),)),
        ("unchanged reference 1 digit (disk)", (sha = p -> p == "core/body_org.jl" ? flip1(filesha(p)) : filesha(p),)),
        ("unchanged reference I/O error", (sha = p -> p == UNCHANGED925[3][1] ? throw(SystemError("opening file $p", 5)) : filesha(p),)),
        ("gate failure", (gates = () -> error("GS-2: synthetic gate failure"),)),
    ]
    for (tag, kw) in cases
        pc, txt = rec(; kw...)
        chk(!pc.ok && pc.gate == "INVALID" && occursin("E0: MISS", txt) && occursin("stage5_gate: INVALID", txt),
            "GS-7: case '$tag' not recorded as E0: MISS / stage5_gate: INVALID ($(pc.gate)): $txt")
    end
    # the TOML check alone rejects the 1-digit change of [unchanged_refs]
    chk(throws_prefix(() -> toml_check(replace(ptxt, jsh => flip1(jsh))), "predictions.toml .unchanged_refs"), "GS-7: [unchanged_refs] 1 digit not rejected by toml_check")
    acc = [without("NC-I6"); line("NC-I6", "ACCEPTED_UNEXPECTEDLY")]
    accm = [l for l in acc if !startswith(l, "NC-E2a:")]; push!(accm, "NC-E2a")
    accd = [acc; line("NC-E1c", "REJECTED_AS_EXPECTED")]
    uncio(p) = any(u -> u[1] == p, UNCHANGED925) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    refio(p) = p in SCRIPTS925 ? filesha(p) : throw(SystemError("opening file $p", 5))
    stops = (("NC accepted", (read_nc = () -> acc,)), ("NC accepted + freeze missing", (read_nc = () -> acc, read_lines = p -> throw(SystemError("x", 2)))),
             ("NC accepted + malformed line", (read_nc = () -> accm,)), ("NC accepted + duplicate id", (read_nc = () -> accd,)),
             ("NC accepted + unchanged reference I/O error", (read_nc = () -> acc, sha = uncio)),
             ("NC accepted + every reference unreadable", (read_nc = () -> acc, sha = refio, read_lines = p -> throw(SystemError("opening file $p", 5)),
                                                           read_text = p -> throw(SystemError("opening file $p", 5)))),
             ("NC accepted + script SHA read error (the shared SHA-only check)", (read_nc = () -> acc, sha = p -> throw(SystemError("opening file $p", 5)))))
    for (tag, kw) in stops
        pc, txt = rec(; kw...)
        chk(!pc.ok && pc.gate == "STOP_REDESIGN" && occursin("E0: MISS", txt) && occursin("stage5_gate: STOP_REDESIGN", txt),
            "GS-7: case '$tag' not recorded as STOP_REDESIGN: $txt")
    end
    # real CLI starts of isolated copies (run mode; the bootstrap guard stops before any evaluation, exit 0):
    # (i) the adapter missing: INVALID; (ii) the adapter corrupted: INVALID; (iii) + a confirmed NC acceptance under the current
    # script_sha256: STOP_REDESIGN; (iv) the same under a wrong script_sha256: INVALID; (v) out/s92_5.out unwritable: noted on stdout
    function isocli(; nc = nothing, outdir = false, adapter = :missing)
        d = mktempdir("/tmp"; cleanup = false); src = joinpath(d, "experiments", "s92_5_depl_intero"); mkpath(joinpath(src, "out"))
        cp(@__FILE__, joinpath(src, "s92_5_run.jl")); cp(joinpath(S925, "neg_controls.jl"), joinpath(src, "neg_controls.jl"))
        if adapter === :corrupt
            ad = joinpath(d, "experiments", "s91b_online_memory"); mkpath(ad)
            write(joinpath(ad, "adapter_aue_a_tabl_mem.jl"), "module Broken\n  this is not julia (\nend\n")
        end
        isfile(joinpath(d, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl")) == (adapter === :corrupt) || error("GS-7: isolated copy adapter state")
        nc === nothing || write(joinpath(src, "out", "neg_controls.out"), join(nc, "\n") * "\n")
        outdir && mkpath(joinpath(src, "out", "s92_5.out"))
        o = IOBuffer(); p = run(pipeline(ignorestatus(`$(Base.julia_cmd()) --project=$(LAB925) $(joinpath(src, "s92_5_run.jl")) run`); stdout = o, stderr = o))
        fo = joinpath(src, "out", "s92_5.out")
        return (code = p.exitcode, out = String(take!(o)), file = isfile(fo) ? read(fo, String) : "")
    end
    noeval(t) = !occursin("lineage runs", t) && !occursin("frozen92_5: OK", t) && !occursin("donor sequences", t)
    # the isolated copies are compared with the isolated script SHA (the same bytes as this script; nc = the copied neg_controls.jl)
    for adapter in (:missing, :corrupt)
        c = isocli(; adapter = adapter)
        for (w, t) in (("stdout", c.out), ("out/s92_5.out", c.file))
            chk(occursin("E0: MISS", t) && occursin("stage5_gate: INVALID", t) && occursin("bootstrap:", t) && noeval(t),
                "GS-7: isolated CLI (adapter $adapter): $w lacks E0: MISS / stage5_gate: INVALID or shows an evaluation start: $t")
        end
        chk(c.code == 0, "GS-7: isolated CLI (adapter $adapter) exit code $(c.code)")
    end
    ci = isocli(; nc = acc)
    for (w, t) in (("stdout", ci.out), ("out/s92_5.out", ci.file))
        chk(occursin("E0: MISS", t) && occursin("stage5_gate: STOP_REDESIGN", t) && !occursin("stage5_gate: INVALID", t) && occursin("bootstrap:", t) &&
            occursin("NC-I6", t) && noeval(t), "GS-7: isolated CLI + NC accepted: $w lacks STOP_REDESIGN: $t")
    end
    cw = isocli(; nc = [l == good_sha ? wrong : l for l in acc])
    chk(cw.code == 0 && occursin("stage5_gate: INVALID", cw.out) && occursin("stage5_gate: INVALID", cw.file) && !occursin("STOP_REDESIGN", cw.out * cw.file),
        "GS-7: isolated CLI + NC accepted under a wrong script_sha256: $(cw.code) $(cw.out)")
    cf = isocli(; outdir = true)
    chk(cf.code == 0 && occursin("s92_5.out write failed", cf.out) && occursin("E0: MISS", cf.out) && occursin("stage5_gate: INVALID", cf.out) && cf.file == "",
        "GS-7: isolated CLI with an unwritable out/s92_5.out: $(cf.code) $(cf.out)")
    chk(ci.code == 0, "GS-7: isolated CLI + NC accepted exit code $(ci.code)")
    # main_run under a reference I/O error: E0: MISS / INVALID written, no evaluation, no throw
    badsha(p) = any(u -> u[1] == p, UNCHANGED925) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    nogates = () -> error("GS-7: the gates must not be reached")
    tmp = tempname()
    mr = try; main_run(; outpath = tmp, echo = false, sha = badsha, gates = nogates); catch e; error("GS-7: main_run threw $(emsg(e))"); end
    txtr = read(tmp, String)
    chk(mr === false && !EVAL_ALLOWED[] && occursin("E0: MISS", txtr) && occursin("stage5_gate: INVALID", txtr) && noeval(txtr), "GS-7: main_run under a reference I/O error: $mr, $txtr")
    tmp2 = tempname()
    m2 = try; main_run(; outpath = tmp2, echo = false, sha = badsha, read_nc = () -> acc, gates = nogates); catch e; error("GS-7: main_run threw $(emsg(e))"); end
    t2 = read(tmp2, String)
    chk(m2 === false && !EVAL_ALLOWED[] && occursin("E0: MISS; stage5_gate: STOP_REDESIGN", t2), "GS-7: main_run reference I/O error + NC accepted: $m2, $t2")
    fb = IOBuffer(); dout = mktempdir("/tmp"; cleanup = false)
    m3 = try; main_run(; outpath = dout, echo = false, fallback = fb, sha = badsha, gates = nogates); catch e; error("GS-7: main_run threw on an unwritable out file: $(emsg(e))"); end
    t3 = String(take!(fb))
    chk(m3 === false && !EVAL_ALLOWED[] && occursin("s92_5.out write failed", t3) && occursin("E0: MISS; stage5_gate: INVALID", t3),
        "GS-7: main_run with an unwritable out file: $m3, $t3")
    # check_seed: evaluation, margin and spare seeds refused outside run (lineages, donors, re-evaluations)
    chk(throws_prefix(() -> check_seed(925001), "seed 925001") && throws_prefix(() -> run_lineage(925002, ARM_LIVE; G = 1), "seed 925002") &&
        throws_prefix(() -> run_reeval(925016, RC_LIVE, nothing), "seed 925016") && throws_prefix(() -> make_yoked_input(925003, 0, 1), "seed 925003") &&
        throws_prefix(() -> check_seed(925017), "seed 925017") && throws_prefix(() -> check_seed(929505), "seed 929505"), "GS-7: check_seed")
    wa1 = with_eval_allowed(() -> EVAL_ALLOWED[])
    wa2 = with_eval_allowed() do
        EVAL_ALLOWED[] && return :early
        return :late
    end
    chk(wa1 === true && !EVAL_ALLOWED[] && throws_prefix(() -> check_seed(925001), "seed 925001"), "GS-7: with_eval_allowed normal exit")
    chk(wa2 === :early && !EVAL_ALLOWED[] && throws_prefix(() -> check_seed(925001), "seed 925001"), "GS-7: with_eval_allowed early return")
    chk(throws_prefix(() -> with_eval_allowed(() -> error("GS-7 synthetic throw")), "GS-7 synthetic throw") && !EVAL_ALLOWED[] &&
        throws_prefix(() -> check_seed(925001), "seed 925001"), "GS-7: with_eval_allowed throw")
    chk(throws_prefix(() -> with_eval_allowed(() -> check_seed(925017)), "seed 925017") && throws_prefix(() -> with_eval_allowed(() -> check_seed(929506)), "seed 929506"),
        "GS-7: margin / spare refused even inside run")
    sets = [("evaluation", collect(EVAL_SEEDS)), ("margin", collect(MARGIN_SEEDS)), ("test", collect(TEST_SEEDS925)), ("spare", collect(SPARE_SEEDS925)),
            ("consumed S92-0..S92-4", CONSUMED_SEEDS), ("unused main", UNUSED_MAIN_SEEDS)]
    for i in eachindex(sets), j in i+1:length(sets)
        chk(isempty(intersect(sets[i][2], sets[j][2])), "GS-7: seeds $(sets[i][1]) and $(sets[j][1]) intersect")
    end
    chk(length(EVAL_SEEDS) == 16 && REP_SEEDS == [925001, 925002] && FOUNDER_SEED in TEST_SEEDS925, "GS-7: seed counts")
    chk(ratio(3, 0) === nothing && fmtv(nothing) == "NA" && fmtv(ratio(1, 4)) == "0.25" && throws_prefix(() -> fmtv(NaN), "NONFINITE") &&
        throws_prefix(() -> fmtv(Inf), "NONFINITE") && throws_prefix(() -> fsum([1.0, -Inf]), "NONFINITE"), "GS-7: NA / isfinite")
    chk(jaccard(EMPTY0, EMPTY0) == 1.0 && jaccard([(9, 9)], EMPTY0) == 0.0 && mean_run(Bool[]) === nothing && mean_run([true, true, false, true]) == 1.5,
        "GS-7: Jaccard of empty sets / mean ON run")
    # the GS-6 reuse contract
    now = fingerprint_env()
    stxt = join(vcat(["GS-$k PASS (synthetic)" for k in 1:7], [script_sha_line(), SMOKE_PASS_LINE]), "\n") * "\n"
    ssha = bytes2hex(sha256(stxt))
    fgood = merge(now, Dict("smoke_out_sha256" => ssha))
    ftxt = fingerprint_text(fgood)
    chk(gs6_reuse_check(ftxt, stxt, now, ssha).ok, "GS-7: the legitimate fingerprint was refused: $(gs6_reuse_check(ftxt, stxt, now, ssha).reason)")
    refusals = [
        ("dependency core/jsmath.jl", gs6_reuse_check(ftxt, stxt, merge(now, Dict("sha256:core/jsmath.jl" => flip1(now["sha256:core/jsmath.jl"]))), ssha)),
        ("dependency core/body_org.jl", gs6_reuse_check(ftxt, stxt, merge(now, Dict("sha256:core/body_org.jl" => flip1(now["sha256:core/body_org.jl"]))), ssha)),
        ("dependency mem_core.jl", gs6_reuse_check(ftxt, stxt, merge(now, Dict("sha256:experiments/s90_l2l_trm/mem_core.jl" => flip1(now["sha256:experiments/s90_l2l_trm/mem_core.jl"]))), ssha)),
        ("stored dependency core/jsmath.jl", gs6_reuse_check(fingerprint_text(merge(fgood, Dict("sha256:core/jsmath.jl" => flip1(now["sha256:core/jsmath.jl"])))), stxt, now, ssha)),
        ("smoke_out_sha256", gs6_reuse_check(ftxt, stxt, now, flip1(ssha))),
        ("smoke.out changed", gs6_reuse_check(ftxt, stxt * "x\n", now, bytes2hex(sha256(stxt * "x\n")))),
        ("nthreads", gs6_reuse_check(ftxt, stxt, merge(now, Dict("nthreads" => string(Threads.nthreads() + 1))), ssha)),
        ("stored nthreads", gs6_reuse_check(fingerprint_text(merge(fgood, Dict("nthreads" => "1"))), stxt, merge(now, Dict("nthreads" => "12")), ssha)),
        ("run script", gs6_reuse_check(ftxt, stxt, merge(now, Dict("run_script_sha256" => flip1(now["run_script_sha256"]))), ssha)),
        ("manifest", gs6_reuse_check(ftxt, stxt, merge(now, Dict("manifest_toml_sha256" => flip1(now["manifest_toml_sha256"]))), ssha)),
        ("julia_version", gs6_reuse_check(ftxt, stxt, merge(now, Dict("julia_version" => "0.0.0")), ssha)),
        ("item missing", gs6_reuse_check(join([l for l in split(ftxt, '\n') if !startswith(l, "sha256:core/dc.jl=")], "\n"), stxt, now, ssha)),
        ("item extra", gs6_reuse_check(ftxt * "extra=1\n", stxt, now, ssha)),
        ("malformed", gs6_reuse_check(ftxt * "garbage\n", stxt, now, ssha)),
        ("no pass line", (t = replace(stxt, SMOKE_PASS_LINE * "\n" => ""); gs6_reuse_check(fingerprint_text(merge(now, Dict("smoke_out_sha256" => bytes2hex(sha256(t))))), t, now, bytes2hex(sha256(t))))),
        ("a FAIL line", (t = stxt * "GS-3 FAIL :: x\n"; gs6_reuse_check(fingerprint_text(merge(now, Dict("smoke_out_sha256" => bytes2hex(sha256(t))))), t, now, bytes2hex(sha256(t))))),
        ("batch line missing", gs6_reuse_check(ftxt, stxt, now, ssha; batch_lines = ["DIG INTERO_LIVE_MUT 929501 x y z"])),
    ]
    for (tag, r) in refusals
        chk(!r.ok, "GS-7: the GS-6 reuse was not refused under '$tag'")
    end
    # the current script_sha256 line + a contradicting one (2 lines), smoke_out_sha256 matched to the altered smoke.out: refused
    gl = script_sha_line(); chk(gl == script_sha_line925() && count(==(gl), split(stxt, '\n')) == 1, "GS-7: the synthetic smoke.out script_sha256 line")
    tdup = replace(stxt, gl * "\n" => gl * "\n" * "script_sha256 run=$(flip1(now["run_script_sha256"])) nc=$(now["nc_script_sha256"])\n")
    rdup = gs6_reuse_check(fingerprint_text(merge(now, Dict("smoke_out_sha256" => bytes2hex(sha256(tdup))))), tdup, now, bytes2hex(sha256(tdup)))
    chk(count(l -> startswith(l, "script_sha256"), split(tdup, '\n')) == 2 && !rdup.ok && occursin("2 script_sha256 lines", rdup.reason),
        "GS-7: a smoke.out with the current + a contradicting script_sha256 line was not refused: $(rdup.reason)")
    nob = () -> String[]
    chk(gs6_reuse_decision(; read_fp = () -> ftxt, read_smoke = () -> stxt, batch = nob).ok == (fingerprint_env() == now) &&
        !gs6_reuse_decision(; read_fp = () -> throw(SystemError("opening file smoke.fingerprint", 2)), read_smoke = () -> stxt, batch = nob).ok &&
        !gs6_reuse_decision(; read_fp = () -> ftxt, read_smoke = () -> throw(SystemError("opening file smoke.out", 5)), batch = nob).ok &&
        !gs6_reuse_decision(; read_fp = () -> ftxt, read_smoke = () -> stxt, sha = p -> p == "core/body_org.jl" ? repeat('0', 64) : filesha(p), batch = nob).ok,
        "GS-7: the GS-6 reuse decision under missing / unreadable files")
    # the 6-way gate in its priority order
    base = (nc_status = :OK, e0 = true, gen0_zero = 2, e2 = (12, 13, 14), e3 = (12, 12, 12, 12))
    g(; kw...) = stage5_gate(; merge(base, values(kw))...)
    chk(g(; nc_status = :STOP_REDESIGN, e0 = false, gen0_zero = 9).gate == "STOP_REDESIGN", "GS-7: gate priority 1")
    chk(g(; e0 = false, gen0_zero = 9).gate == "INVALID" && g(; nc_status = :INVALID, e0 = true).gate == "INVALID", "GS-7: gate priority 2")
    chk(g(; gen0_zero = 6).gate == "HOLD_GEN0_COLLAPSE" && g(; gen0_zero = 6, e2 = (0, 0, 0)).gate == "HOLD_GEN0_COLLAPSE", "GS-7: gate priority 3")
    chk(g().gate == "STAGE5_INTERO_PASS" && g(; gen0_zero = 5).gate == "STAGE5_INTERO_PASS", "GS-7: gate priority 4")
    p1 = g(; e3 = (12, 12, 12, 11)); p2 = g(; e3 = (11, 12, 12, 12)); p3 = g(; e3 = (12, 0, 12, 0))
    chk(p1.gate == "STAGE5_PARTIAL_HOLD" && p1.partial_label == "COUPLED_UNSEPARATED" && p1.e3_missing == ["E3d"] &&
        p2.partial_label == "E3_INCOMPLETE" && p2.e3_missing == ["E3a"] && p3.partial_label == "E3_INCOMPLETE" && p3.e3_missing == ["E3b", "E3d"] &&
        occursin("e3_missing=E3d", gate_line(p1)), "GS-7: gate priority 5 / partial_label / e3_missing")
    h = g(; e2 = (12, 11, 13), e3 = (0, 0, 0, 0)); h0 = g(; e2 = (0, 0, 0))
    chk(h.gate == "HOLD_NO_INTERO_GAIN" && h.e2_passed == ["E2a", "E2c"] && occursin("e2_passed_components=E2a,E2c", gate_line(h)) &&
        occursin("e2_passed_components=none", gate_line(h0)), "GS-7: gate priority 6 / e2_passed_components")
    return (invalid_cases = length(cases) + 1, stop_redesign_cases = length(stops) + 1, cli_exit = (ci.code, cw.code, cf.code),
            write_fail_cases = 2, gs6_reuse_refusals = length(refusals) + 2, gate_cases = 11,
            gs6_two_script_sha_lines = (refused = !rdup.ok, reason = rdup.reason))
end

# ================================================================ metrics (spec §5.1)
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
function on_runs(v)
    out = Int[]; k = 0
    for x in v
        if x; k += 1; elseif k > 0; push!(out, k); k = 0; end
    end
    k > 0 && push!(out, k)
    return out
end
mean_run(v) = (r = on_runs(v); isempty(r) ? nothing : sum(r) / length(r))
late_spores(r, ls::Int) = sum(r.spores_g[ls+1:r.G]; init = 0)
gterms(r) = [log((1 + r.spores_g[k]) / (1 + r.N_g[k])) for k in 1:r.G]
phase_rates(on, den) = join(["$(PHASES[p])=$(fmtv(ratio(on[p], den[p])))" for p in 1:3], ",") * ",all=$(fmtv(ratio(sum(on), sum(den))))"
phase_diff(a_on, a_den, b_on, b_den) = join(["$(PHASES[p])=$(fdiff(ratio(a_on[p], a_den[p]), ratio(b_on[p], b_den[p])))" for p in 1:3], ",") *
                                        ",all=$(fdiff(ratio(sum(a_on), sum(a_den)), ratio(sum(b_on), sum(b_den))))"
fdiff(a, b) = (a === nothing || b === nothing) ? "NA" : fmtv(a - b)
function lineage_arm_line(rs, ls::Int)
    n = length(rs); cum = [r.cum_spores for r in rs]; late = [late_spores(r, ls) for r in rs]
    ext = count(r -> r.extinct, rs)
    fe = Dict{Int,Int}(); for r in rs; r.extinct && (fe[r.extinct_at] = get(fe, r.extinct_at, 0) + 1); end
    la = [r.L_active for r in rs if r.L_active !== nothing]
    inds = [x for r in rs for gs in r.gens for x in gs.inds]
    return "n=$n late_spores(g=$(ls)..$(rs[1].G - 1)) total=$(sum(late; init = 0)) $(dist(late)) cum_spores total=$(sum(cum; init = 0)) $(dist(cum)) " *
           "zero_cost_spores=$(sum((r.zero_cost for r in rs); init = 0)) extinct_by_final=$ext/$n rate=$(fmtv(ratio(ext, n))) first_extinct_gen=$(sort(collect(fe))) " *
           "alive_steps_total=$(sum((r.steps_total for r in rs); init = 0)) L_growth $(dist([r.L_growth for r in rs])) L_growth_active $(dist(la)) " *
           "(NA lineages $(n - length(la))) KC_paid=$(fmtv(fsum([x.kc for x in inds]))) KC_md_share=$(fmtv(fsum([x.kc_md for x in inds]))) " *
           "KC_md_nominal=$(fmtv(fsum([x.kc_md_nom for x in inds]))) MCOST_paid=$(fmtv(fsum([x.mcost for x in inds]))) " *
           "depl_end_alive=$(count(x -> x.depl_alive, inds))/$(length(inds)) alive_1000=$(count(x -> x.alive_end, inds))/$(length(inds)) " *
           "port_boundary_deferred=$(sum((sum(r.deferred_g) for r in rs); init = 0)) ext_capital_ledger_ok=$(count(ledger_ok, rs))/$n " *
           "germinated_total=$(sum((r.germinated_total for r in rs); init = 0))"
end
inv_simpson(cnt) = (t = sum(values(cnt)); t == 0 ? nothing : 1.0 / fsum([(c / t)^2 for c in values(cnt)]))
function gen_topology_line(rs, k)
    gss = [(r, r.gens[k]) for r in rs if length(r.gens) >= k]
    ws = [w for (_, gs) in gss for w in gs.wires]; inds = [x for (_, gs) in gss for x in gs.inds]; bl = [b for (_, gs) in gss for b in gs.blite]
    tot = sum((length(w) for w in ws); init = 0)
    comp = [sum((getfield(wire_comp(w), f) for w in ws); init = 0) for f in (:CC, :CM, :RM, :RC, :MC, :MM, :n_md, :k_rb)]
    fr = join(["$(n)=$(fmtv(ratio(c, tot)))" for (n, c) in zip(("CC", "CM", "RM", "RC", "MC", "MM", "md_in", "rb_out"), comp)], ",")
    uq = [length(unique(gs.wires)) for (_, gs) in gss if gs.N > 0]
    novel = [(g0 = Set(r.g0_wires); count(w -> !(w in g0), gs.wires) / gs.N) for (r, gs) in gss if gs.N > 0]
    js = Float64[]
    for (_, gs) in gss, (j, s) in enumerate(gs.src)
        s === nothing && continue
        push!(js, jaccard(s.parent_wires, gs.wires[j]))
    end
    mu = [m for (_, gs) in gss for m in gs.muts]
    return "g=$(k-1) N=$(sum((gs.N for (_, gs) in gss); init = 0)) paid_spores=$(sum((x.paid for x in inds); init = 0)) " *
           "zero_cost=$(sum((x.zero_cost for x in inds); init = 0)) bank_mean=$(fmtv(fmean([gs.nbank for (_, gs) in gss]))) " *
           "edges_mean=$(fmtv(fmean(length.(ws)))) copy_cost_mean=$(fmtv(fmean([b.charged_cost for b in bl]))) " *
           "kc_paid_mean=$(fmtv(fmean([x.kc for x in inds]))) kc_md_nominal_mean=$(fmtv(fmean([x.kc_md_nom for x in inds]))) comp[$fr] " *
           "unique_wiresets $(dist(uq)) novel_wireset_share $(dist(novel)) cum_mutations $(dist(mu)) jaccard_parent_child n=$(length(js)) $(dist(js))"
end
# MUT individuals of g = lo..hi (>= 1) split by the op of the spore they germinated from: paid spores per individual
function mutator_line(rs, lo::Int, hi::Int)
    mu = Int[]; nm = Int[]
    for r in rs, k in (lo+1):min(hi + 1, r.G)
        gs = r.gens[k]
        for (j, s) in enumerate(gs.src)
            s === nothing && continue
            push!(s.op === :NONE ? nm : mu, gs.inds[j].paid)
        end
    end
    mm = fmean(mu); mn = fmean(nm)
    return "mutants(ADD/DEL) n=$(length(mu)) $(dist(mu)) non_mutants(NONE) n=$(length(nm)) $(dist(nm)) ratio_mean=$(fmtv(mm === nothing || mn === nothing ? nothing : ratio(mm, mn)))"
end
# path occupancy and effective division suppression (spec §5.1 3): per path class of the individual's wiring, the share of germinated
# individuals and the suppression rate (allow_div false among steps with a divisible cell at the step head; decision-time: among steps
# where may_divide was asked), by phase
function path_suppression_lines(rs; gens = nothing)
    out = String[]
    sel(r) = gens === nothing ? r.gens : [gs for gs in r.gens if gs.g in gens]
    allx = [(gs.wires[j], x) for r in rs for gs in sel(r) for (j, x) in enumerate(gs.inds)]
    ntot = length(allx)
    for cls in vcat([:all], collect(PATH_CLASS_NAMES))
        xs = cls === :all ? [x for (_, x) in allx] : [x for (w, x) in allx if getfield(path_classes(w), cls)]
        dv = sum((x.dv for x in xs); init = [0, 0, 0]); sp = sum((x.sp for x in xs); init = [0, 0, 0])
        dq = sum((x.dq for x in xs); init = [0, 0, 0]); spq = sum((x.spq for x in xs); init = [0, 0, 0])
        push!(out, "$(rpad(string(cls), 9)) individuals=$(length(xs))/$ntot share=$(fmtv(ratio(length(xs), ntot))) " *
                   "suppression_head[$(phase_rates(sp, dv))] (divisible-head steps $(dv)) suppression_decision[$(phase_rates(spq, dq))] (decision steps $(dq))")
    end
    return out
end
# the 3-stage emergence audit (spec §5.1 3): (a) draws / expected / observed ADD creations, (b) germinations carrying the feature
# (newly created by the germinated spore's ADD), (c) lineages holding it at the final generation
function emergence_lines(rs)
    out = String[]
    aud = [gs.aud for r in rs for gs in r.gens]
    nd = sum((a.draws for a in aud); init = 0)
    push!(out, "(a) mutation draws=$nd rb->md direct: expected=$(fmtv(fsum([a.exp_direct for a in aud]))) observed_ADD=$(sum((a.obs_direct for a in aud); init = 0)); " *
               "rb~>md path: expected=$(fmtv(fsum([a.exp_path for a in aud]))) observed_ADD=$(sum((a.obs_path for a in aud); init = 0)) " *
               "(reference ~1.73 direct attempts per lineage at n = 22: $(fmtv(1.73 * length(rs))) for $(length(rs)) lineages)")
    for (nm, f) in (("direct", w -> (RB_NODE, MD_NODE) in w), ("path", w -> reach_from(w, RB_NODE)[MD_NODE]))
        carry = 0; newc = 0; germ = 0
        for r in rs, k in 2:r.G, (j, s) in enumerate(r.gens[k].src)
            s === nothing && continue
            germ += 1
            f(r.gens[k].wires[j]) && (carry += 1; (s.op === :ADD && !f(s.parent_wires)) && (newc += 1))
        end
        hold = count(r -> r.gens[r.G].N > 0 && any(f, r.gens[r.G].wires), rs)
        push!(out, "(b)/(c) $nm: germinations carrying=$carry/$germ (newly created by the spore's ADD $newc) final_gen_lineages_holding=$hold/$(length(rs))")
    end
    return out
end
# the YOKED 3-series audit (spec §3.2): (1) donor flags before the circular offset, (2) the read sequence after it, (3) the receivers'
# real reads (living steps); the LIVE real reads and the differences (real-read base and post-offset base)
function yoked_audit_lines(D, seeds, gens, yoked_real, live_real)
    out = String[]
    pre_on = zeros(Int, 3); pre_den = zeros(Int, 3); post_on = zeros(Int, 3); post_den = zeros(Int, 3); rpre = Int[]; rpost = Int[]; sw = Int[]
    for s in seeds, g in gens, slot in 1:N_POP
        d = D[(s, g, slot)]; t0 = t_depl_start(s, g)
        for t in 0:T_GEN-1
            p = phase_of(t0, t)
            pre_den[p] += 1; pre_on[p] += d.flags[t+1]; post_den[p] += 1; post_on[p] += d.seq[t+1]
        end
        append!(rpre, on_runs(d.flags)); append!(rpost, on_runs(d.seq)); push!(sw, d.n_donors - 1)
    end
    push!(out, "(1) before offset: ON[$(phase_rates(pre_on, pre_den))] mean_ON_run=$(fmtv(fmean(rpre))) donor switches mean=$(fmtv(fmean(sw))) max=$(isempty(sw) ? "NA" : maximum(sw))")
    push!(out, "(2) after offset: ON[$(phase_rates(post_on, post_den))] mean_ON_run=$(fmtv(fmean(rpost)))")
    push!(out, "(3) receiver real reads: ON[$(phase_rates(yoked_real.on, yoked_real.den))] (living steps $(yoked_real.den))")
    push!(out, "    LIVE real reads: ON[$(phase_rates(live_real.on, live_real.den))] (living steps $(live_real.den))")
    push!(out, "    ON-rate difference YOKED - LIVE: real-read base [$(phase_diff(yoked_real.on, yoked_real.den, live_real.on, live_real.den))]; " *
               "post-offset 1000-step base [$(phase_diff(post_on, post_den, live_real.on, live_real.den))]")
    return out
end
real_reads(rs) = (on = sum((x.bfon for r in rs for gs in r.gens for x in gs.inds); init = [0, 0, 0]),
                  den = sum((x.alv for r in rs for gs in r.gens for x in gs.inds); init = [0, 0, 0]))
# Per arm lines, per generation topology, pair comparisons, re-evaluations, audits (spec §5.1); returns the values E1-E3d read.
# R: (arm, seed) -> lineage; RV: (seed, condition) -> (wires, re-evaluation); D: donors; ls: the first late generation.
function summarize(say, R, RV, D, seeds::Vector{Int}, G::Int, ls::Int)
    say("\n# per arm (spec §5.1 1, 5)")
    for a in ARMS; say("$(rpad(a.name, 18)) $(lineage_arm_line([R[(a.name, s)] for s in seeds], ls))"); end
    say("\n# per generation, per arm (spec §5.1 5)")
    for a in ARMS, k in 1:G
        say("$(rpad(a.name, 18)) $(gen_topology_line([R[(a.name, s)] for s in seeds], k))")
    end
    say("\n# mutants vs non-mutants: paid spores per germinated individual (descriptive)")
    for a in ARMS, (wn, lo, hi) in (("all", 1, G - 1), ("early", 1, 15), ("mid", 16, 23), ("late", 24, 31))
        lo > G - 1 && continue
        say("$(rpad(a.name, 18)) $wn g=$(lo)..$(min(hi, G - 1)): $(mutator_line([R[(a.name, s)] for s in seeds], lo, min(hi, G - 1)))")
    end
    say("\n# per lineage (arm seed late_spores cum_spores zero_cost spores_g N_g bank_g extinct_at L_growth ext_capital germinated)")
    for a in ARMS, s in seeds
        r = R[(a.name, s)]
        say("  $(a.name) $s $(late_spores(r, ls)) $(r.cum_spores) $(r.zero_cost) $(r.spores_g) $(r.N_g) $(r.bank_g) $(r.extinct_at) $(fmtv(r.L_growth)) $(fmtv(r.ext_capital)) $(r.germinated_total)")
    end
    say("\n# pair comparisons late_spores g=$(ls)..$(G - 1) (same seed; extinct = 0; ties are not wins; >= $E2_WINS/16 gate, Holm $HOLM_WINS/16 reference)")
    out = Dict{Symbol,Any}()
    for (tag, b) in ((:E2a, ARM_OFF), (:E2b, ARM_YOKED), (:E2c, ARM_NOMUT))
        dl = [late_spores(R[(ARM_LIVE.name, s)], ls) - late_spores(R[(b.name, s)], ls) for s in seeds]
        dc = [R[(ARM_LIVE.name, s)].cum_spores - R[(b.name, s)].cum_spores for s in seeds]
        w = count(>(0), dl); mdc = quant(dc, 0.5)
        lr = w >= E2_WINS && mdc !== nothing && mdc <= 0
        say("$tag $(ARM_LIVE.name) - $(b.name): Δ_late $(dl) wins=$w/$(length(dl)) ties=$(count(==(0), dl)) median=$(fmtv(quant(dl, 0.5))) " *
            "holm_ref=$(w >= HOLM_WINS ? "met" : "not_met"); Δ_cum $(dc) wins=$(count(>(0), dc))/$(length(dc)) median=$(fmtv(mdc))" *
            (lr ? " LATE_REVERSAL (late wins >= $E2_WINS and median Δ_cum <= 0)" : ""))
        out[tag] = (wins = w, n = length(dl), late_reversal = lr, med_cum = mdc)
    end
    say("\n# re-evaluation at g = 32 (NOMUT, N_REEVAL = $N_REEVAL; W_live_final missing: every main condition non-win)")
    for (tag, c) in ((:E3a, RC_OFF), (:E3b, RC_YOKED), (:E3c, RC_FORCED), (:E3d, RC_MDRBOFF), (:DROP_RB, RC_DROPRB), (:DROP_NONRB, RC_DROPNON), (:NO_DIV, RC_NODIV))
        dl = Int[]; w = 0
        for s in seeds
            x = RV[(s, RC_LIVE.name)][2]; y = RV[(s, c.name)][2]
            d = x.paid_spores - y.paid_spores; push!(dl, d)
            (!x.missing_source && !y.missing_source && d > 0) && (w += 1)
        end
        say("$tag REEVAL_LIVE - $(c.name): Δ $(dl) wins=$w/$(length(seeds)) median=$(fmtv(quant(dl, 0.5)))" * (tag in (:E3a, :E3b, :E3c, :E3d) ? "" : " (descriptive, outside the gate)"))
        out[tag] = (wins = w, n = length(seeds))
    end
    krb0 = count(s -> (w = RV[(s, RC_LIVE.name)][1]; w !== nothing && count(e -> e[1] == RB_NODE, w) == 0), seeds)
    short = count(s -> (w = RV[(s, RC_LIVE.name)][1]; w !== nothing && count(e -> e[1] != RB_NODE, w) < count(e -> e[1] == RB_NODE, w)), seeds)
    nmiss = count(s -> RV[(s, RC_LIVE.name)][1] === nothing, seeds)
    say("W_live_final missing $nmiss/$(length(seeds)); k_rb = 0 (DROP_RB / DROP_NONRB identical, non-win) $krb0; n_nonrb < k_rb $short")
    for l in reeval_ledger_lines([(c.name, RV[(s, c.name)][2]) for s in seeds for c in RC_ALL]).lines; say(l); end
    say("\n# per seed re-evaluation (condition: paid / depl_end_alive / alive_1000 / alive_steps)")
    for s in seeds
        say("  $s " * join(["$(c.name)=$(RV[(s, c.name)][2].paid_spores)/$(RV[(s, c.name)][2].depl_alive)/$(RV[(s, c.name)][2].alive_end)/$(RV[(s, c.name)][2].alive_steps)" for c in RC_ALL], " "))
    end
    nd = [RV[(s, RC_NODIV.name)][2] for s in seeds]
    say("REEVAL_NO_DIV (reference, outside the gate): paid total=$(sum(x.paid_spores for x in nd)) depl_end_alive total=$(sum(x.depl_alive for x in nd)) " *
        "alive_1000 total=$(sum(x.alive_end for x in nd)) alive_steps total=$(sum(x.alive_steps for x in nd))")
    tw = 0; tne = 0; td = Int[]
    for s in seeds
        y = reeval_delta(RV[(s, RC_LIVE.name)][2], RV[(s, RC_NOMUTREF.name)][2]); tw += y.win; tne += y.nomut_extinct_win; push!(td, y.delta)
        say("  transgressive $s case=$(y.case) Δ=$(y.delta) win=$(y.win)")
    end
    say("transgressive_gain (descriptive): wins=$tw/$(length(seeds)) nomut_extinct_wins=$tne median Δ=$(fmtv(quant(td, 0.5)))")
    say("\n# path occupancy and effective division suppression (spec §5.1 3; head: any(C != 0 && B >= THETA_DIV) at the step head; decision: may_divide asked)")
    for a in ARMS
        for l in path_suppression_lines([R[(a.name, s)] for s in seeds]); say("$(rpad(a.name, 18)) all gens $l"); end
        for l in path_suppression_lines([R[(a.name, s)] for s in seeds]; gens = ls:G-1); say("$(rpad(a.name, 18)) late g=$(ls)..$(G - 1) $l"); end
    end
    for c in (RC_LIVE, RC_MDRBOFF, RC_FORCED, RC_NODIV)
        xs = [RV[(s, c.name)][2] for s in seeds]
        say("$(rpad(c.name, 18)) suppression_head[$(phase_rates(sum(x.sp for x in xs), sum(x.dv for x in xs)))] suppression_decision[$(phase_rates(sum(x.spq for x in xs), sum(x.dq for x in xs)))]")
    end
    say("\n# 3-stage emergence audit (spec §5.1 3)")
    for a in MUT3, l in emergence_lines([R[(a.name, s)] for s in seeds]); say("$(rpad(a.name, 18)) $l"); end
    say("\n# YOKED 3-series audit, g = 0..$(G - 1) (spec §3.2)")
    for l in yoked_audit_lines(D, seeds, 0:G-1, real_reads([R[(ARM_YOKED.name, s)] for s in seeds]), real_reads([R[(ARM_LIVE.name, s)] for s in seeds]))
        say("  $l")
    end
    say("# YOKED 3-series audit, g = 32 (REEVAL_YOKED vs REEVAL_LIVE)")
    ry = [RV[(s, RC_YOKED.name)][2] for s in seeds]; rl = [RV[(s, RC_LIVE.name)][2] for s in seeds]
    for l in yoked_audit_lines(D, seeds, [REEVAL_GEN], (on = sum(x.bfon for x in ry), den = sum(x.alv for x in ry)), (on = sum(x.bfon for x in rl), den = sum(x.alv for x in rl)))
        say("  $l")
    end
    say("\n# 1-bit rb flip diagnosis (REEVAL_LIVE, first <= 5 step heads per slot with body_flag false and a divisible cell; divisions at t+1 alone and over t+1..t+3, base / flip / flip - base)")
    for s in seeds
        f = RV[(s, RC_LIVE.name)][2].flip
        say("  $s " * (f === nothing ? "NA (W_live_final missing)" : f.heads == 0 ? "NA (no representative step)" :
            "heads=$(f.heads) md(t+1)_diff=$(f.direct_diff) md(t+1..t+3)_diff=$(f.indirect_diff) md_base=$(f.md_base_on) md_flip=$(f.md_flip_on) " *
            "divisions(t+1) base=$(f.div1_base) flip=$(f.div1_flip) diff=$(f.div1_flip - f.div1_base) " *
            "divisions(t+1..t+3) base=$(f.div_base) flip=$(f.div_flip) diff=$(f.div_flip - f.div_base)"))
    end
    gen0_zero = count(s -> R[(ARM_LIVE.name, s)].spores_g[1] == 0, seeds)
    return (gen0_zero = gen0_zero, e2 = (out[:E2a].wins, out[:E2b].wins, out[:E2c].wins), e3 = (out[:E3a].wins, out[:E3b].wins, out[:E3c].wins, out[:E3d].wins), p = out)
end

# ================================================================ run (spec §4-§5)
# Gen 0 of a seed: the 4 arms share the wirings, the digest and the germinated states; the MUT 3 arms share bank_0 (but the owner),
# the selection and the g = 1 germinated states.
function gen0_ok(R, s)
    L = [R[(a.name, s)] for a in ARMS]; M = [R[(a.name, s)] for a in MUT3]; w0 = gen0_set(s)
    ok = all(r -> r.g0_wires == w0 && r.gen0_digest == gen0_digest_of(FOUNDER_SHA925, w0) && r.gens[1].idig == L[1].gens[1].idig, L) &&
         all(w -> in_u48(w) && length(w) == INIT_EDGES, w0)
    for r in M[2:end]
        ok &= r.gens[1].nbank == M[1].gens[1].nbank && r.gens[1].sel == M[1].gens[1].sel &&
              [(b.parent_slot, b.charged_cost, b.billed, b.op) for b in r.gens[1].blite] == [(b.parent_slot, b.charged_cost, b.billed, b.op) for b in M[1].gens[1].blite] &&
              (r.G < 2 || r.gens[2].idig == M[1].gens[2].idig)
    end
    return ok
end
const PROGRESS_LOCK = ReentrantLock()
function main_run(; outpath::AbstractString = joinpath(OUT925, "s92_5.out"), echo::Bool = true, fallback::IO = stdout, pckw...)
    io = IOBuffer()
    say(x...) = (s = string(x...); echo && (println(s); flush(stdout)); println(io, s))
    t0 = time()
    say("S92-5 run (spec r2). phenomenal_claim = :not_certified; nthreads $(Threads.nthreads())")
    pc = run_prechecks(say; pckw...)
    if !pc.ok
        write_out925(outpath, String(take!(io)); io = fallback); return false
    end
    fp = founder_patch()
    say("FOUNDER_PATCH: seed $FOUNDER_SEED step $(fp.emitted_step) sites $(fp.sites) cell_rel $(fp.cell_rel) founder_patch_sha256 $(fp.sha) " *
        "(frozen $(fp.sha == FOUNDER_SHA925 ? "match" : "MISMATCH"))")
    fail(msg) = (say(msg); write_out925(outpath, String(take!(io)); io = fallback); false)
    return with_eval_allowed() do
    seeds = collect(EVAL_SEEDS)
    # phase 1: the donor sequences (16 seeds x g = 0..32 x 12 slots)
    tp = time()
    say("donor sequences (16 seeds x 33 generations x 12 slots, ORACLE_BODY donors) started")
    D = try; make_donors(seeds, 0:REEVAL_GEN); catch e; return fail("donor generation failed: $(emsg(e))\nE0: MISS (donor sequences); stage5_gate: INVALID"); end
    t_don = time() - tp
    say(@sprintf("donor sequences done: %d (%.1f s)", length(D), t_don))
    # phase 2: 64 lineage runs
    tp = time(); ndone = Threads.Atomic{Int}(0)
    one(j, DD; progress = false) = try
        r = lin_job(j, DD; G = G_GENS, keep_bank = false); r.finite || error("NONFINITE: a non-finite value in $(j[1].name) $(j[2])")
        ledger_ok(r) || error("LEDGER: ext_capital $(r.ext_capital) != $(r.germinated_total) x 300.0")
        if progress
            k = Threads.atomic_add!(ndone, 1) + 1
            lock(PROGRESS_LOCK) do; echo && (println(@sprintf("  lineage %d/64 done: %s %d (%.0f s)", k, j[1].name, j[2], time() - t0)); flush(stdout)); end
        end
        (valid = true, r = r, msg = "")
    catch e
        (valid = false, r = nothing, msg = emsg(e))
    end
    jobs = [(a, s) for s in seeds for a in ARMS]
    length(jobs) == 64 || error("run: $(length(jobs)) jobs")
    say("64 lineage runs (16 seeds x 4 arms, G = $G_GENS, T_GEN = $T_GEN, N_POP = $N_POP) started")
    res = [o[2] for o in tmap_try925(j -> one(j, D; progress = true), jobs)]
    t_lin = time() - tp
    say(@sprintf("threaded lineage runs done (%.1f s)", t_lin))
    nvalid = count(x -> x.valid, res)
    say("\n# E0 checks")
    for (j, x) in zip(jobs, res); x.valid || say("  invalid: $(j[1].name) $(j[2]) :: $(x.msg)"); end
    nvalid < 64 && return fail("lineage runs valid & finite & ledger $(nvalid)/64\nE0: MISS (invalid lineage runs); E1-E3d not computed; stage5_gate: INVALID")
    R = Dict((x.r.arm, x.r.seed) => x.r for x in res)
    # phase 3: 144 re-evaluations (16 x 8 main + 16 NOMUT_REF)
    tp = time()
    rjobs = reeval_job_list(R, seeds)
    length(rjobs) == 144 || error("run: $(length(rjobs)) re-evaluation jobs")
    rone(j, DD) = try
        x = reeval_run(j, DD); x.finite || error("NONFINITE: re-evaluation $(j[1]) $(j[2])")
        reeval_ledger_ok(x) || error("LEDGER: re-evaluation $(j[1]) $(j[2]) ext_capital $(x.ext_capital) != $(x.germinated) x $(CHILD_RESERVOIR)")
        (valid = true, x = x, msg = "")
    catch e
        (valid = false, x = nothing, msg = emsg(e))
    end
    say("144 re-evaluations (16 x {8 main conditions + REEVAL_NOMUT_REF}; g = 32, NOMUT, N_REEVAL = $N_REEVAL) started")
    rres = [o[2] for o in tmap_try925(j -> rone(j, D), rjobs)]
    t_rv = time() - tp
    say(@sprintf("threaded re-evaluations done (%.1f s)", t_rv))
    for (j, x) in zip(rjobs, rres); x.valid || say("  invalid re-evaluation: $(j[1]) $(j[2]) :: $(x.msg)"); end
    nrv = count(x -> x.valid, rres)
    nrv_main = count(k -> rres[k].valid && rjobs[k][2] != RC_NOMUTREF.name, eachindex(rjobs))
    nrv_ref = count(k -> rres[k].valid && rjobs[k][2] == RC_NOMUTREF.name, eachindex(rjobs))
    # phase 4: the representative determinism audit (925001, 925002): donors, 8 lineages and 18 re-evaluations, single thread, reverse order
    tp = time()
    Dr = try; make_donors(REP_SEEDS, 0:REEVAL_GEN; threaded = false, reverse_order = true); catch e; nothing; end
    ndon = Dr === nothing ? 0 : count(k -> D[k].digest == Dr[k].digest, collect(keys(Dr)))
    say(@sprintf("single-thread reverse-order donor rerun of the 2 representative seeds: %d/%d digests equal (%.1f s)", ndon, 2 * 33 * N_POP, time() - tp))
    repj = [(a, s) for s in REP_SEEDS for a in ARMS]
    rer = Dr === nothing ? [(valid = false, r = nothing, msg = "donors") for _ in repj] : reverse([one(j, Dr) for j in reverse(repj)])
    idx = Dict((j[1].name, j[2]) => i for (i, j) in enumerate(jobs))
    ndet = count(k -> (x = res[idx[(repj[k][1].name, repj[k][2])]]; y = rer[k];
                       x.valid && y.valid && x.r.digest == y.r.digest && x.r.records_digest == y.r.records_digest && x.r.gen0_digest == y.r.gen0_digest),
                 eachindex(repj))
    say(@sprintf("single-thread reverse-order rerun of the 8 representative lineage runs: %d/8 (%.1f s)", ndet, time() - tp))
    nrdet = 0
    if all(x -> x.valid, rer)
        Rr = Dict((x.r.arm, x.r.seed) => x.r for x in rer)
        rrj = reeval_job_list(Rr, REP_SEEDS)
        rrx = reverse([rone(j, Dr) for j in reverse(rrj)])
        ridx = Dict((j[1], j[2]) => k for (k, j) in enumerate(rjobs))
        nrdet = count(k -> (j = rrj[k]; o = ridx[(j[1], j[2])]; rres[o].valid && rrx[k].valid && rjobs[o][3] == j[3] &&
                            reeval_line(j[1], j[2], j[3], rrx[k].x) == reeval_line(rjobs[o][1], rjobs[o][2], rjobs[o][3], rres[o].x)), eachindex(rrj))
        length(rrj) == 18 || (nrdet = 0)
    end
    t_det = time() - tp
    say(@sprintf("single-thread reverse-order rerun of the 18 representative re-evaluations (16 main + 2 NOMUT_REF): %d/18 (audit %.1f s)", nrdet, t_det))
    g0ok = count(s -> gen0_ok(R, s), seeds)
    nled = count(x -> ledger_ok(x.r), res)
    rl = reeval_ledger_lines([(j[2], x.x) for (j, x) in zip(rjobs, rres) if x.valid])
    say("lineage runs valid & finite $(nvalid)/64; external capital ledger $(nled)/64; Gen 0 4-arm match + MUT 3-arm bank_0 / g = 1 match $(g0ok)/16; " *
        "re-evaluations valid & finite & ledger $(nrv)/144 (main $(nrv_main)/128, NOMUT_REF $(nrv_ref)/16; executed $(rl.tot.exec), missing $(rl.tot.miss), " *
        "total germinated $(rl.tot.germ), total ext_capital $(fmtv(rl.tot.ext)) = $(rl.tot.germ) x $(CHILD_RESERVOIR), ledger_ok $(rl.tot.ok)/$(rl.tot.n)); " *
        "determinism (threaded vs single-thread reverse) lineages $(ndet)/8, re-evaluations $(nrdet)/18; donors $(ndon)/$(2 * 33 * N_POP) (descriptive)")
    for l in rl.lines; say(l); end
    e0 = nvalid == 64 && nled == 64 && g0ok == 16 && nrv == 144 && nrv_main == 128 && nrv_ref == 16 && ndet == 8 && nrdet == 18
    nrv < 144 && return fail("E0: MISS (invalid re-evaluations); E1-E3d not computed; stage5_gate: INVALID")
    RV = Dict((j[1], j[2]) => (j[3], x.x) for (j, x) in zip(rjobs, rres))
    sm = try
        summarize(say, R, RV, D, seeds, G_GENS, LATE_START_GEN)
    catch e
        return fail("summary failed: $(emsg(e))\nE0: MISS (non-finite or undecidable output); stage5_gate: INVALID")
    end
    p = sm.p
    e1 = sm.gen0_zero <= E1_LE
    hit(b) = b ? "HIT" : "MISS"
    lr(x) = x.late_reversal ? " LATE_REVERSAL (median Δ_cum $(fmtv(x.med_cum)) <= 0)" : ""
    say("\n# predictions (frozen r2)")
    say("E0: $(hit(e0)) (GS-1..GS-7 PASS, 32 NC rejected, lineage runs $(nvalid)/64 valid & finite, ledger $(nled)/64, Gen 0 match $(g0ok)/16, " *
        "re-evaluations $(nrv)/144 [main $(nrv_main)/128 + NOMUT_REF $(nrv_ref)/16], representative determinism $(ndet)/8 [8/64] + $(nrdet)/18 [18/144])")
    say("E1: $(hit(e1)) (INTERO_LIVE_MUT Gen 0 zero-spore lineages $(sm.gen0_zero)/16 <= $E1_LE)")
    for (t, nm) in ((:E2a, ARM_OFF), (:E2b, ARM_YOKED), (:E2c, ARM_NOMUT))
        say("$t: $(hit(p[t].wins >= E2_WINS)) (INTERO_LIVE_MUT > $(nm.name) late_spores g=$(LATE_START_GEN)..$(G_GENS - 1) wins $(p[t].wins)/16 >= $E2_WINS; " *
            "Holm $(HOLM_WINS)/16 $(p[t].wins >= HOLM_WINS ? "met" : "not met")$(lr(p[t])))")
    end
    for (t, c) in ((:E3a, RC_OFF), (:E3b, RC_YOKED), (:E3c, RC_FORCED), (:E3d, RC_MDRBOFF))
        say("$t: $(hit(p[t].wins >= E3_WINS)) (REEVAL_LIVE > $(c.name) wins $(p[t].wins)/16 >= $E3_WINS)")
    end
    gt = stage5_gate(; nc_status = :OK, e0 = e0, gen0_zero = sm.gen0_zero, e2 = sm.e2, e3 = sm.e3)
    say(gate_line(gt))
    say("zero_cost_spores (all lineage runs): $(sum(R[k].zero_cost for k in keys(R)))")
    say("\n# donor digests (DONOR seed g slot n_donors digest)")
    for k in sort(collect(keys(D))); say(donor_line(D[k])); end
    say("\n# lineage digests (arm seed digest records_digest gen0_digest)")
    for (j, x) in zip(jobs, res); say("$(j[1].name) $(j[2]) $(x.r.digest) $(x.r.records_digest) $(x.r.gen0_digest)"); end
    say("\n# re-evaluation lines (REEVAL seed condition wires_sha256 paid alive_steps alive_1000 depl_end_alive digest div_digest " *
        "[flip heads md(t+1)_diff md(t+1..t+3)_diff md_base md_flip div(t+1..t+3)_base div(t+1..t+3)_flip div(t+1)_base div(t+1)_flip])")
    for (j, x) in zip(rjobs, rres); say(reeval_line(j[1], j[2], j[3], x.x)); end
    say(@sprintf("phase times: donors %.1f s, lineage runs %.1f s, re-evaluations %.1f s, determinism audit %.1f s, total %.1f s (nthreads %d)",
                 t_don, t_lin, t_rv, t_det, time() - t0, Threads.nthreads()))
    write_out925(outpath, String(take!(io)); io = fallback)
    return true
    end
end

function main_smoke()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    frozen92_5()
    say("S92-5 smoke (spec r2, test seeds 929501..929504 only, G = $G_SMOKE, T_GEN = $T_GEN, N_POP = $N_POP, re-evaluation of g_final = $(G_SMOKE - 1) at g = 32). phenomenal_claim = :not_certified")
    say("frozen92_5: OK (freeze-s92-5.txt 2 lines, 2 frozen + 12 unchanged SHA-256, every predictions.toml field incl. [unchanged_refs])")
    t = time()
    fp = founder_patch()
    say("FOUNDER_PATCH: seed $FOUNDER_SEED step $(fp.emitted_step) sites $(fp.sites) cell_rel $(fp.cell_rel) cell_B $(fp.cell_B) founder_patch_sha256 $(fp.sha) " *
        "(frozen $(fp.sha == FOUNDER_SHA925 ? "match" : "MISMATCH"))")
    sb = smoke_batch()
    say(@sprintf("smoke batch: %d donor sequences (%.1f s); %d lineage runs, %d living individual steps, %.1f s; %d re-evaluations, %d steps, %.1f s (nthreads %d)",
                 length(sb.D), sb.dwall, length(sb.rs), sb.steps, sb.wall, length(sb.rv), sb.rsteps, sb.rwall, sb.nthreads))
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
    for l in smoke_all_lines(sb); say(l); end
    if haskey(res, "GS-6")
        x = res["GS-6"]
        say(@sprintf("speed: -t %d %.0f individual steps/s; -t 1 %.0f individual steps/s (lineages %.1f / %.1f s, re-evaluations %.1f / %.1f s, donors %.1f / %.1f s)",
                     x.nthreads, x.rate_t12, x.rate_t1, x.wall_t12, x.wall_t1, x.reeval_wall_t12, x.reeval_wall_t1, x.donor_wall_t12, x.donor_wall_t1))
        say(@sprintf("estimate for run: %.0f living steps per lineage-generation (smoke G = %d), %.0f per re-evaluation; 64 runs x G = %d + 144 re-evaluations + 16 x 33 x 12 donor sequences -> %.3g steps; threaded %.0f s + representative single-thread audit (2 seeds: donors, 8 lineages, 18 re-evaluations) %.0f s = %.0f s (%.1f min) + prechecks (this smoke) %.0f s",
                     x.per_lineage_gen, G_SMOKE, x.per_reeval, G_GENS, x.est_steps, x.est_main_s, x.est_rep_s, x.est_main_s + x.est_rep_s,
                     (x.est_main_s + x.est_rep_s) / 60, time() - t))
        say("  (the estimate scales the smoke's steps per lineage-generation; later generations with fuller or longer-lived populations run more steps)")
    end
    try
        R = Dict((r.arm, r.seed) => r for r in sb.rs)
        RV = Dict((j[1], j[2]) => (j[3], x) for (j, x) in zip(sb.rjobs, sb.rv))
        sio = IOBuffer(); ssay(x...) = println(sio, string(x...))
        summarize(ssay, R, RV, sb.D, collect(TEST_SEEDS925), G_SMOKE, G_SMOKE - 2)
        st = String(take!(sio))
        say("summary dry run (test seeds, G = $G_SMOKE, late window g = $(G_SMOKE - 2)..$(G_SMOKE - 1); code path check only, not an evaluation): OK, $(count(==('\n'), st)) lines, all values finite")
        for l in split(st, '\n'); (startswith(l, "E2") || startswith(l, "E3") || startswith(l, "  (") || startswith(l, "transgressive_gain")) && say("  dry run: $l"); end
    catch e
        push!(failed, "summary"); say("summary dry run FAIL :: $(emsg(e))")
    end
    say(script_sha_line())
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t, Threads.nthreads()))
    say(isempty(failed) ? SMOKE_PASS_LINE : "smoke: FAIL $(failed)")
    bytes = take!(io)
    write(SMOKE_PATH925, bytes)
    isempty(failed) || error("smoke failed: $(failed)")
    ssha = bytes2hex(sha256(read(SMOKE_PATH925)))
    ssha == bytes2hex(sha256(bytes)) || error("smoke.out read back differs")
    write(FP_PATH925, fingerprint_text(merge(fingerprint_env(), Dict("smoke_out_sha256" => ssha))))
    chk(gs6_reuse_check(read(FP_PATH925, String), read(SMOKE_PATH925, String), fingerprint_env(), ssha; batch_lines = smoke_all_lines(sb)).ok,
        "smoke: the written fingerprint is not reusable")
    println("smoke.out sha256 $ssha; smoke.fingerprint written ($(length(FP_KEYS)) items)")
end

# The -t 1 side of GS-6 (a subprocess): donors, lineages and re-evaluations sequentially in reverse order; lines to stdout.
function main_smoke_t1()
    Threads.nthreads() == 1 || error("smoke_t1: nthreads $(Threads.nthreads()) != 1")
    founder_patch()
    t = time()
    D = make_donors(TEST_SEEDS925, smoke_donor_gens(); threaded = false, reverse_order = true)
    dd = time() - t; t = time()
    rs = reverse([lin_job(j, D) for j in reverse(smoke_jobs())])
    dt = time() - t
    R = Dict((r.arm, r.seed) => r for r in rs)
    rj = reeval_job_list(R, TEST_SEEDS925)
    t2 = time()
    rv = reverse([reeval_run(j, D) for j in reverse(rj)])
    dt2 = time() - t2
    println("NTHREADS $(Threads.nthreads())")
    for l in smoke_donor_lines(D); println(l); end
    for r in rs; println(dig_line(r)); end
    for (j, x) in zip(rj, rv); println(reeval_line(j[1], j[2], j[3], x)); end
    println("STEPS $(sum(r.steps_total for r in rs))")
    println("SECONDS $dt")
    println("REEVAL_STEPS $(sum(x.alive_steps for x in rv))")
    println("REEVAL_SECONDS $dt2")
    println("DONOR_SECONDS $dd")
end

if abspath(PROGRAM_FILE) == @__FILE__
    mode = isempty(ARGS) ? "smoke" : ARGS[1]
    if mode == "smoke"
        main_smoke()
    elseif mode == "smoke_t1"
        main_smoke_t1()
    elseif mode == "run"
        try
            main_run()
        catch e
            bootstrap_fail925(e, "main_run (uncaught)")
        end
        exit(0)            # the verdict (including E0: MISS / INVALID) is in out/s92_5.out
    else
        error("usage: s92_5_run.jl [smoke|run]")
    end
end
