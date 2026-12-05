# S92-6 run (discussion/specs/S92-6-draft-intero-signal.md r2; predictions frozen in predictions.toml / experiments/freeze-s92-6.txt).
# Stage 6: de novo evolution of free-matter interoception under the early-depletion 3-phase environment. 4 arms INTERO_LIVE_MUT /
# INTERO_OFF_MUT / INTERO_YOKED_MUT / INTERO_LIVE_NOMUT, G = 32, T_GEN = 1000, N_POP = 12, p_mut = 0.40, under the drive of (seed, g)
# (supply env_stat -> 200-step env_depl from t_depl_start in 100..200 -> recovery env_stat), shared by every arm and re-evaluation.
# body_flag: mean_A_pre < 0.09 (strict; 0.09 is false) over the individual's own live cells at the step head, before the matter step
# and step_s91b! (bf_source :self_live), false (:off_zero) or the conditionally independent donor sequence (:yoked_donor; donors divide
# under allow_div = !(mean_A_pre < 0.09)). An empty body is never evaluated (no division by zero). The engine, the settlement, the
# registry, the donors and the re-evaluation are the common bed experiments/s92_common/{spore_bed_common.jl, nc_common.jl} (first cut
# here) with the S92-6 configuration BED6; GS-0 runs the same common bed under the S92-5 settings GS0_S92_5_CFG on the consumed test
# seed 929501 and requires every 929501 line of the SHA-256-checked experiments/s92_5_depl_intero/out/smoke.out bit for bit.
# Re-evaluation (spec §3.3): W_live_final under the 8 main conditions, W_nomut_final under REEVAL_NOMUT_REF and W_live_final under
# REEVAL_TIME_GATE (allow_div = false on steps 150..349 only), at g = 32, NOMUT, N_REEVAL = 12.
# smoke: frozen92_6 + GS-0..GS-7 on the test seeds 929601..929604 (and 929501 for GS-0 only); out/smoke.out (exactly 1 script_sha256
# line with the 4 values) is closed, then out/smoke.fingerprint is written from its file SHA-256.
# run: run_prechecks (frozen92_6, the 12 unchanged references, out/common_sha.txt, out/neg_controls.out, GS-0..GS-5 and GS-7 every time,
# GS-6 reused only under an exactly matching out/smoke.fingerprint), the donor sequences, 64 lineage runs, 160 re-evaluations, the
# reverse-order single-thread rerun of the representative seeds 926001, 926002 (8/64 lineages, 20/160 re-evaluations), E0-E3d and the
# 6-way stage6_gate to out/s92_6.out. run is not executed before the independent I-R ACCEPT; evaluation seeds are driven by run only.
# core/, rust/, formal/ and earlier experiments are not changed. Negative-control flags (Inj) default to off; production never sets them.
# phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 12 experiments/s92_6_intero_signal/s92_6_run.jl [smoke|run]

using SHA
using Printf
using TOML

const S926 = @__DIR__
const LAB926 = normpath(joinpath(S926, "..", ".."))
const OUT926 = joinpath(S926, "out")
const RUN_MODE926 = abspath(PROGRAM_FILE) == abspath(@__FILE__) && !isempty(ARGS) && ARGS[1] == "run"
const NC_IDS926 = ["NC-E1a", "NC-E1b_bal", "NC-E1b_port", "NC-E1c", "NC-E2a", "NC-E2b", "NC-E2c", "NC-E3a", "NC-E3b",
                   "NC-E4a", "NC-E4b", "NC-E4c", "NC-E4d", "NC-E4e", "NC-E5a", "NC-E5b", "NC-E5c", "NC-E6a", "NC-E6b", "NC-E6c", "NC-E6d",
                   "NC-I1", "NC-I2", "NC-I3", "NC-I4", "NC-I5", "NC-I6", "NC-I7", "NC-I8", "NC-I9", "NC-I10", "NC-I11"]
const SCRIPT_FIELDS = ["run", "nc", "common_bed", "common_nc"]
const SCRIPTS926 = [("run", "experiments/s92_6_intero_signal/s92_6_run.jl"), ("nc", "experiments/s92_6_intero_signal/neg_controls.jl"),
                    ("common_bed", "experiments/s92_common/spore_bed_common.jl"), ("common_nc", "experiments/s92_common/nc_common.jl")]
const BED_BOOT = (run_mode = RUN_MODE926, lab = LAB926, out_dir = OUT926, out_name = "s92_6.out", nc_path = joinpath(OUT926, "neg_controls.out"),
                  scripts = SCRIPTS926, nc_ids = NC_IDS926, gate = "stage6_gate")
# The last-resort guard when s92_common itself cannot be loaded (its own guard helpers undefined): the same record as bed_bootstrap_fail.
function boot_last_resort926(e)
    RUN_MODE926 || rethrow(e)
    m = first(replace(sprint(showerror, e), '\n' => ' '), 400)
    stop = false
    try
        want = "script_sha256 " * join(["$(f)=$(bytes2hex(open(sha256, joinpath(LAB926, p))))" for (f, p) in SCRIPTS926], " ")
        ls = readlines(BED_BOOT.nc_path); sh = [l for l in ls if startswith(l, "script_sha256")]
        stop = length(sh) == 1 && sh[1] == want &&
               any(l -> (i = findfirst(':', l); i !== nothing && String(l[1:i-1]) in NC_IDS926 &&
                         (t = split(l[i+1:end]); !isempty(t) && t[1] == "ACCEPTED_UNEXPECTEDLY")), ls)
    catch
    end
    txt = "E0 required check failed: bootstrap: experiments/s92_common: $m\nE0: MISS; stage6_gate: $(stop ? "STOP_REDESIGN" : "INVALID")\n"
    try; print(stdout, txt); flush(stdout); catch; end
    try; mkpath(OUT926); write(joinpath(OUT926, "s92_6.out"), txt); catch e2
        try; print(stdout, "s92_6.out write failed: $(first(sprint(showerror, e2), 200))\n"); flush(stdout); catch; end
    end
    exit(0)
end
try
    include(joinpath(LAB926, "experiments", "s92_common", "spore_bed_common.jl"))
    include(joinpath(LAB926, "experiments", "s92_common", "nc_common.jl"))
catch e
    isdefined(Main, :bed_bootstrap_fail) ? bed_bootstrap_fail(BED_BOOT, e, "experiments/s92_common") : boot_last_resort926(e)
end

# ================================================================ frozen inputs (spec §1)
const FREEZE926 = "experiments/freeze-s92-6.txt"
const FROZEN926 = [
    ("experiments/s92_6_intero_signal/predictions.toml", "6ae29575c35b7d9513593230d6d30a647d13d035f09ca9ae3cfee0201458692b"),
    ("discussion/specs/S92-6-draft-intero-signal.md", "3364803464f302c5ea9a0dca78fa1cac5bb377b65eb934275103df236b0c9bfe"),
]
# the unchanged references: the whole runtime include closure (spec §1, 12 files; = predictions.toml [unchanged_refs])
const UNCHANGED926 = [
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
length(UNCHANGED926) == 12 || error("S92-6: UNCHANGED926 must list the 12 runtime dependencies")
const COMMON_SHA_PATH = joinpath(OUT926, "common_sha.txt")
filesha(p) = file_sha256(LAB926, p)
read_lines_lab(p) = readlines(joinpath(LAB926, p))
read_text_lab(p) = read(joinpath(LAB926, p), String)
script_sha_line(; sha = filesha) = "script_sha256 " * join(["$(f)=$(sha(p))" for (f, p) in SCRIPTS926], " ")

# ================================================================ S92-6 constants (spec §2), seeds (spec §1)
const G_GENS = 32
const LATE_START_GEN = 24
const G_SMOKE = 4
const DEPL_LEN = 200
const DEPL_START_MIN = 100
const DEPL_START_MAX = 200
const DEPL_START_SPAN = DEPL_START_MAX - DEPL_START_MIN + 1
const DEPL_OVERLAP = (200, 299)              # depleted under every schedule (spec §0)
const TIME_GATE_START = 150
const TIME_GATE_END = 349
const THETA_A = 0.09
const PHASE_SEP_MIN = 0.15
const PHASE_SEP_MIN_RAT = Int128(3) // Int128(20)   # the exact threshold of the flags (= PHASE_SEP_MIN; the Float64 is display only)
const E1_LE = 5
const E2_WINS = 12
const E3_WINS = 12
const HOLM_WINS = 13
const PS_BASE = 926000
const REEVAL_MIN_CIRC = 16
const PRECHECK_DSTART_OVERLAPS = 6
const PRECHECK_DPHASE_OVERLAPS = 2
const PRECHECK_JOINT_OVERLAPS = 0
const EVAL_SEEDS = 926001:926016
const MARGIN_SEEDS = 926017:926024
const REP_SEEDS = [926001, 926002]
const TEST_SEEDS926 = 929601:929604
const SPARE_SEEDS926 = 929605:929608
const FOUNDER_SEED926 = 929601
const FOUNDER_SHA926 = "c0998b21d6279767ade16e918155aae9d5d7f8940d40b4d40cc800d471df2a60"   # spec §2 / dev_log.md, frozen
const TS = FOUNDER_SEED926
const GS0_SEED = 929501

# ================================================================ the body signal (spec §2): mean_A_pre on the own live cells
# mean_A_pre = sum(w.A[i] for i in body) / length(body) over body = the individual's live sites (not the 576 sites of the world);
# nothing on an empty body (never evaluated: no division by zero).
mean_A_pre(w, body) = isempty(body) ? nothing : sum(w.A[i] for i in body) / length(body)
function bf926(w, body)
    a = mean_A_pre(w, body)
    a === nothing && error("INTERO-EMPTY: mean_A_pre asked on an empty body")
    return (a, a < THETA_A)
end
# the YOKED donors' rules (spec §1 5), passed to the common bed: the donor flag is the same mean_A_pre < 0.09 on the donor's own live
# cells, the donor divides when that flag is off
const DONOR_BF926 = bf926
const DONOR_ALLOW926 = (bf_d, w, body) -> !bf_d
const RC_ALL6 = vcat(RC_MAIN, [RC_NOMUTREF, RC_TIMEGATE])
const RC_DESC6 = [RC_DROPRB, RC_DROPNON, RC_NODIV, RC_NOMUTREF, RC_TIMEGATE]
const BED6 = make_bed(; name = "S92-6", tag = "S92-6", signal = "mean_A_pre", body_flag_fn = bf926,
                      donor_body_flag_fn = DONOR_BF926, donor_allow_div_fn = DONOR_ALLOW926, depl_len = DEPL_LEN,
                      depl_start_min = DEPL_START_MIN, depl_start_max = DEPL_START_MAX, ps_base = PS_BASE, founder_seed = FOUNDER_SEED926,
                      founder_sha = FOUNDER_SHA926, test_seeds = collect(TEST_SEEDS926), eval_seeds = collect(EVAL_SEEDS),
                      time_gate = TIME_GATE_START:TIME_GATE_END, rc_all = RC_ALL6)

# ================================================================ GS-0: the S92-5 settings (spec §4.3 GS-0; = predictions.toml [gs0_s92_5_regression])
const GS0_S92_5_CFG = Dict{String,Any}(
    "source_of_truth" => "sha256_verified_reference_smoke_out_all_929501_arm_donor_reeval_rows_zero_missing_zero_dup_all_fields_exact_match",
    "config_block_name" => "GS0_S92_5_CFG",
    "reference_smoke_out" => "experiments/s92_5_depl_intero/out/smoke.out",
    "reference_smoke_out_sha256" => "d2692fa777f4004a25bcdce754286068114abb12369bcd99574547bd112a365f",
    "seed" => 929501,
    "founder_patch_sha256" => "b6ba529a84f37473a91df148350d08ca1ed92f1ac518a0a0221be2c749c77fbc",
    "g_smoke" => 4,
    "body_flag_rule" => "min_B_pre_lt_0_65",
    "body_flag_thresh" => 0.65,
    "depl_start_min" => 250,
    "depl_start_max" => 450,
    "depl_len" => 400,
    "base_seed" => 925000,
    "rng_prefix" => "S92-5",
    "required_arm_count" => 4,
    "required_donor_count" => 60,
    "required_reeval_count" => 9,
    "identical_digest_branch_note" => "On 929501 (G=4), W_live_final has 0 rb/md edges so FORCED_DIV/MD_RB_OFF/DROP_RB/DROP_NONRB share LIVE digest b4c46075...; counterfactual branch separation is independently verified by GS-3 and NC-I11.",
    "env_digest" => "6dbe89c51f313c402fc020e4563b654ff81a17a889c6e05e11ec087d388f9e04",
    "arm_live_mut_cum" => 185,
    "arm_live_mut_dig1" => "3f6790045f7d3a7ece4159d35aeec35d8917e20abdd5b27f58cb265bc3d3468c",
    "arm_live_mut_dig2" => "e8ea66fe14785f36db25c323a4d82efd6892dbc7cef235c26dbf10732b3b65b7",
    "arm_off_mut_cum" => 199,
    "arm_off_mut_dig1" => "3a347828ec1f721af2b886bc42b465eaebba71e2718493a28faa3274ae4eca4d",
    "arm_off_mut_dig2" => "4948319686b71afcd90a10db93cb7e8eb9d895891a604f4fe401a15ef2002f20",
    "arm_yoked_mut_cum" => 191,
    "arm_yoked_mut_dig1" => "26820f8e0b32825f81d5ba06238aafdf7f9d43976ae31b6665c7ec96c8ad5985",
    "arm_yoked_mut_dig2" => "aebaf0772f4b0c564430f799fd1ad45e98a75b93bc7f474f835b205b6c05027a",
    "arm_live_nomut_cum" => 226,
    "arm_live_nomut_dig1" => "43205e0fe85cc0aef51ecc1a2148616fc36a808e32e586fd689d16a0968e8813",
    "arm_live_nomut_dig2" => "7cd12a5e086e34a719c8d75cfa829a0b5b6a0c922e635e2d98998e998c911fdb",
    "reeval_live_wires_sha" => "3f3e3a6ee2b6b090c46529f3b50e9f45de74fd803ebb772d44d75d03e426b316",
    "reeval_live_spores" => 69,
    "reeval_live_digest" => "b4c460755967c7ca1f5e003e92be3c8620bd230c47be0f7e3ca8a730e0ad7d22",
    "reeval_live_env_digest" => "ab4853f238ed1b7c3d1d201c52468e190251e3bcf4c3de21336d48862387dd53",
    "reeval_off_digest" => "7e05f42d9f0093a646a464ad9396f3dfdf745596e972166ef2775c27fecec7d0",
    "reeval_yoked_digest" => "d0983f2f8c5659c9525e9a58fc747623d354a03310f41e83c886b5e33a273783",
    "reeval_forced_div_digest" => "b4c460755967c7ca1f5e003e92be3c8620bd230c47be0f7e3ca8a730e0ad7d22",
    "reeval_md_rb_off_digest" => "b4c460755967c7ca1f5e003e92be3c8620bd230c47be0f7e3ca8a730e0ad7d22",
    "reeval_drop_rb_digest" => "b4c460755967c7ca1f5e003e92be3c8620bd230c47be0f7e3ca8a730e0ad7d22",
    "reeval_drop_nonrb_digest" => "b4c460755967c7ca1f5e003e92be3c8620bd230c47be0f7e3ca8a730e0ad7d22",
    "reeval_no_div_spores" => 0,
    "reeval_no_div_alive_steps" => 8946,
    "reeval_no_div_end_alive" => 4,
    "reeval_no_div_depl_end_alive" => 4,
    "reeval_no_div_digest" => "c357f40d63125202d4a35d9f4489235b3efa7528baa0c7e9198c727a664ce5b4",
    "reeval_no_div_env_digest" => "2f055ddf9c71e2790a5842a78fb09191fd3207cac7c07d98d9874c08c010db1c",
    "reeval_nomut_ref_wires_sha" => "e3f78ade6e022c8ae47d2f17040eeea14fcb3ec4321efb17d652860d36da7254",
    "reeval_nomut_ref_spores" => 77,
    "reeval_nomut_ref_digest" => "2867ce11ae9acc468a719fb531d6dac93caeedf5305815175c5f920dbfbdd19b",
    "reeval_nomut_ref_env_digest" => "8debccf9d9c76d299179891ceed53076776c16c370aa530fb23b43c141f4e814",
)
# The S92-5 bed of GS-0, built from GS0_S92_5_CFG only (body flag min_B_pre < 0.65 over the live cells; 8 main + REEVAL_NOMUT_REF).
function gs0_bed(c::Dict = GS0_S92_5_CFG)
    thr = c["body_flag_thresh"]
    bf_minB = (w, body) -> (m = minimum(w.B[i] for i in body); (m, m < thr))
    # the S92-5 donors: the same min_B_pre < 0.65 flag on the donor's own live cells, division when it is off
    return make_bed(; name = "GS0-S92-5", tag = c["rng_prefix"], signal = "min_B_pre", body_flag_fn = bf_minB,
                    donor_body_flag_fn = bf_minB, donor_allow_div_fn = (bf_d, w, body) -> !bf_d, depl_len = c["depl_len"],
                    depl_start_min = c["depl_start_min"], depl_start_max = c["depl_start_max"], ps_base = c["base_seed"],
                    founder_seed = c["seed"], founder_sha = c["founder_patch_sha256"], test_seeds = [c["seed"]], eval_seeds = Int[],
                    rc_all = vcat(RC_MAIN, [RC_NOMUTREF]))
end

# ================================================================ predictions.toml (every field; spec §5.2)
const REEVAL_MISSING_RULE = "both_alive_diff_gt_0_win; live_only_missing_nonwin; nomut_only_missing_live_gt_0_win_and_report_nomut_extinct_wins; both_missing_nonwin"
const PARTIAL_LABELS = ["COUPLED_UNSEPARATED", "E3_INCOMPLETE"]
const TOML_EXPECTED = Dict{String,Any}(
    "meta" => Dict{String,Any}(
        "experiment" => "S92-6", "stage" => "stage6_intero_signal_denovo", "status" => "frozen_r2", "g_gens" => G_GENS,
        "late_start_gen" => LATE_START_GEN, "late_end_gen" => G_GENS - 1, "smoke_g_gens" => G_SMOKE, "smoke_reeval_source_gen" => G_SMOKE - 1,
        "t_gen" => T_GEN, "depl_len" => DEPL_LEN, "depl_start_min" => DEPL_START_MIN, "depl_start_max" => DEPL_START_MAX,
        "depl_overlap_window" => [DEPL_OVERLAP[1], DEPL_OVERLAP[2]], "time_gate_start" => TIME_GATE_START, "time_gate_end" => TIME_GATE_END,
        "n_pop" => N_POP, "n_reeval" => N_REEVAL, "init_edges" => INIT_EDGES, "gen0_universe_edges" => NU48,
        "mutation_universe_edges" => NU65, "node_count" => NNODE, "rb_node_index" => RB_NODE, "md_node_index" => MD_NODE,
        "md_patch" => MD_PATCH, "md_theta" => MD_THETA, "md_q0" => 0, "edge_weight" => EDGE_W, "theta_a" => THETA_A,
        "theta_a_provenance" => "posthoc_diag_on_consumed_s92_5_dev_seeds_929501_to_929504_only",
        "body_flag_rule" => "mean_A_pre_on_individual_live_body_strictly_lt_0_09_eq_false_empty_body_no_eval_before_matter_step",
        "phase_sep_diag_min_diff" => PHASE_SEP_MIN,
        "phase_sep_diag_rule" => "INTERO_LIVE_MUT_g0_to_31_all_slots_nonempty_body_steps_per_seed_diff_ON_depl_minus_ON_supply_zero_denom_NA_exact_0_15_not_flagged_aggregate_flag_on_median_lt_0_15_also_report_low_sep_seed_count_and_pooled_diff",
        "universe_rule" => "src_in_1_to_13_dst_in_CM_md_zero_R_dst_zero_md_src_weight_1",
        "gen0_rule" => "standing_22_u48_shared_across_4_arms_u65_open_on_add_only",
        "kc_md_rule" => "conservative_always_charge_kc_times_nk_active_plus_n_md_all_arms",
        "k_cells" => K_CELLS, "k_rem_min" => K_REM_MIN, "p_edge" => P_EDGE, "bigprec" => BIGPREC, "p_mut" => P_MUT, "p_del" => P_DEL,
        "p_add" => P_ADD, "p_none" => P_NONE, "expected_direct_rb_md_add_attempts_ref_n22" => 1.73,
        "child_reservoir" => CHILD_RESERVOIR, "child_spontaneous" => false, "explore_required" => true,
        "engine_rule" => "s92_common_unmodified_one_life_live_copy_with_body_flag_fn_n_md_kc_and_may_divide_no_inplace_opt",
        "precheck_creq_rule" => "unified_all_4_arms_lt65_pair_n_nplus1_eq65_singleton_65_before_mutation_draw",
        "billing_rule" => "max_parent_child_edges_exact_2400bit_paid_only_ge_1_zero_cost_separate",
        "gen0_zero_spore_bank_equiv_rule" => "gen0_init_22_edges_implies_billed_ge_21_so_paid0_equiv_empty_bank0",
        "transfer_key_rule" => "g0_shared_mut_tag_g1plus_arm_name",
        "gen0_match_scope" => "founder_patch_plus_slot_1_to_12_u48_wires_zero_rb_md_plus_mut3_bank0_bit_match",
        "spore_id_rule" => "tuple_emitted_gen_parent_slot_emit_seq_lex_asc", "registry_scope" => "per_seed_arm_independent_owner",
        "founder_patch_seed" => FOUNDER_SEED926, "founder_patch_sha256" => FOUNDER_SHA926, "unchanged_ref_count" => 12,
        "common_module_files" => [SCRIPTS926[3][2], SCRIPTS926[4][2]], "common_freeze_target" => "experiments/freeze-s92-common.txt",
        "script_sha_line_fields" => SCRIPT_FIELDS,
        "zero_denom_rate_rule" => "NA", "empty_empty_jaccard" => 1.0,
        "novel_wireset_rule" => "exact_65bit_wireset_not_in_gen0_set",
        "dominant_wireset_tiebreak" => "lexicographically_smallest_canonical_edge_list",
        "yoked_rule" => "cond_indep_given_env_seed_g_donor_allow_div_not_mean_A_pre_lt_0_09_empty_body_immediate_splice_nomut_emit_circular_offset_3series_audit",
        "reeval_rule" => "unused_env_stat_phase_g32_shared_reeval_noise_tabl_nomut_n12_founder_patch_8_main_plus_2_desc_nomut_ref_and_time_gate",
        "reeval_ledger_rule" => "actual_germinated_0_if_missing_source_12_if_executed_ext_capital_eq_germinated_times_300",
        "reeval_md_rb_off_scope" => "circuit_propagation_rb_to_md_only_st_pre_and_pred_pre_snapshot_old_prev_no_rb_counterfactual_step_indexed_ru",
        "reeval_no_div_note" => "descriptive_reference_only_outside_gate_report_spores_and_survival_counts_steps",
        "reeval_time_gate_note" => "descriptive_reference_only_outside_gate_fixed_clock_150_to_349_allow_div_false_compare_vs_live_and_forced_div_gain_ratio",
        "transgressive_missing_rule" => REEVAL_MISSING_RULE,
        "rb_flip_rep_step_rule" => "reeval_live_slots_1_to_12_asc_first_5_steps_per_slot_with_body_flag_false_and_divisible_cell_max_60_per_lineage_report_both_t1_and_t1_to_t3_real_div_diffs",
        "late_reversal_note_rule" => "mandatory_per_comparison_E2a_E2b_E2c_when_comparison_wins_ge_12_and_median_delta_cum_le_0",
        "gs6_reuse_rule" => "full_env_fingerprint_all_12_runtime_deps_4_script_shas_strictly_1_script_sha256_line_and_smoke_out_sha256_exact_match_only",
        "predicted_gate" => "STAGE6_INTERO_PASS", "phenomenal_claim" => "not_certified", "seed_reuse_policy" => TEXT),
    "unchanged_refs" => Dict{String,Any}(p => h for (p, h) in UNCHANGED926),
    "gs0_s92_5_regression" => GS0_S92_5_CFG,
    "phase_shift" => Dict{String,Any}(
        "env_stat_period" => ENV_STAT_PERIOD, "env_depl_period" => ENV_DEPL_PERIOD, "base_seed" => PS_BASE, "mul_seed" => PS_MS,
        "mul_gen" => PS_MG, "modulo" => PS_MOD, "offset" => PS_OFF, "depl_phase_mod" => ENV_DEPL_PERIOD, "depl_start_span" => DEPL_START_SPAN,
        "reeval_gen_index" => REEVAL_GEN, "min_reeval_circular_distance_mod1000_ge" => REEVAL_MIN_CIRC,
        "prechecked_20seeds_min_circular_distance" => REEVAL_MIN_CIRC, "prechecked_20seeds_depl_start_overlaps" => PRECHECK_DSTART_OVERLAPS,
        "prechecked_20seeds_depl_phase_overlaps" => PRECHECK_DPHASE_OVERLAPS, "prechecked_20seeds_joint_overlaps" => PRECHECK_JOINT_OVERLAPS),
    "rng_tags" => merge(Dict{String,Any}(k => tag_of(BED6, k) for k in RNG_TAG_KEYS), Dict{String,Any}(
        "founder_tabl_parts" => "($(FOUNDER_SEED926))", "depl_start_parts" => "(seed, gen)", "depl_phase_parts" => "(seed, gen)",
        "gen0_wires_parts" => "(seed, slot)", "life_noise_parts" => "(seed, gen, slot)", "tabl_draw_parts" => "(seed, gen, slot)",
        "mut_parts" => "(seed, gen, slot, emit_seq)", "transfer_parts" => "g==0:(seed, mut_tag, 0); g>=1:(seed, arm_name, g)",
        "yoked_wires_parts" => "(seed, gen, slot, donor_idx)", "yoked_noise_parts" => "(seed, gen, slot, donor_idx)",
        "yoked_tabl_parts" => "(seed, gen, slot, donor_idx)", "yoked_off_parts" => "(seed, gen, slot)", "reeval_noise_parts" => "(seed, slot)",
        "reeval_tabl_parts" => "(seed, slot)", "reeval_drop_nonrb_parts" => "(seed)")),
    "seeds" => Dict{String,Any}(
        "evaluation" => Dict{String,Any}("eval_lineages" => [first(EVAL_SEEDS), last(EVAL_SEEDS)],
                                         "eval_margin_unused" => [first(MARGIN_SEEDS), last(MARGIN_SEEDS)], "determinism_rep" => REP_SEEDS),
        "test_fixtures" => Dict{String,Any}("dev_smoke_nc" => [first(TEST_SEEDS926), last(TEST_SEEDS926)],
                                            "spare_unused" => [first(SPARE_SEEDS926), last(SPARE_SEEDS926)], "gs0_regression_only" => GS0_SEED,
                                            "existing_repo_intersection" => 0)),
    "arms" => Dict{String,Any}("all" => [a.name for a in ARMS], "primary_arm" => ARM_LIVE.name,
                               "iut_baselines" => [ARM_OFF.name, ARM_YOKED.name, ARM_NOMUT.name]),
    "reeval" => Dict{String,Any}("main_conditions" => [c.name for c in RC_MAIN], "extra_descriptive_conditions" => [RC_NOMUTREF.name, RC_TIMEGATE.name],
                                 "gate_baselines" => [c.name for c in RC_GATE], "descriptive_conditions" => [c.name for c in RC_DESC6]),
    "negative_controls" => Dict{String,Any}("required_count" => 32, "exact_once_per_id" => true, "required_ids" => NC_IDS926),
    "predictions" => Dict{String,Any}(
        "E0" => Dict{String,Any}("description" => TEXT, "expected_outcome" => "HIT", "required_lineage_runs" => 64,
                                 "required_reeval_main_runs" => 128, "required_reeval_nomut_ref_runs" => 16, "required_reeval_time_gate_runs" => 16,
                                 "required_reeval_total_runs" => 160, "required_nc_count" => 32, "required_det_rep_runs" => 8,
                                 "required_det_rep_reeval_runs" => 20,
                                 "determinism_check" => "smoke_full_t1_vs_t12_plus_rep_8_of_64_and_20_of_160_reevals_reverse_single_thread_match"),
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
    "stage6_gate" => Dict{String,Any}("description" => TEXT, "priority_1_stop_redesign" => TEXT, "priority_2_invalid" => TEXT,
                                      "priority_3_hold_gen0_collapse" => TEXT, "priority_4_stage6_intero_pass" => TEXT,
                                      "priority_5_stage6_partial_hold" => TEXT, "priority_6_hold_no_intero_gain" => TEXT,
                                      "partial_hold_labels" => PARTIAL_LABELS, "partial_hold_fields" => ["partial_label", "e3_missing"],
                                      "e2_components" => ["E2a", "E2b", "E2c"], "e3_components" => ["E3a", "E3b", "E3c", "E3d"]))
toml_check(txt::AbstractString) = toml_match(TOML.parse(txt), TOML_EXPECTED, "")
# The frozen inputs: experiments/freeze-s92-6.txt is exactly the 2 lines of FROZEN926 in order, the frozen files and the 12 unchanged
# references match, every field of predictions.toml matches the code ([unchanged_refs] and [gs0_s92_5_regression] = GS0_S92_5_CFG
# included). Every read goes through the given readers (run_prechecks calls this in try).
function frozen92_6(; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha)
    r = verify_freeze_file(read_lines(FREEZE926), FROZEN926, "freeze-s92-6.txt"); r === nothing || error("frozen92_6: $r")
    for (p, h) in FROZEN926
        (x = sha(p)) == h || error("frozen92_6: SHA-256 of $p is $x, frozen $h")
    end
    for (p, h) in UNCHANGED926
        (x = sha(p)) == h || error("frozen92_6: SHA-256 of $p is $x, expected $h (unchanged reference)")
    end
    txt = read_text(FROZEN926[1][1])
    toml_check(txt)
    verify_unchanged_refs_toml(TOML.parse(txt)["unchanged_refs"], UNCHANGED926, sha; label = "frozen92_6")
    return true
end
# out/common_sha.txt (written before the NC and smoke runs): exactly the 4 lines "<sha256>  <path>" of the scripts on disk, in order.
function common_sha_check(; read_lines = () -> readlines(COMMON_SHA_PATH), sha = filesha)
    r = verify_freeze_file(read_lines(), [(p, sha(p)) for (_, p) in SCRIPTS926], "out/common_sha.txt")
    r === nothing || error("common_sha: $r")
    return true
end


# ================================================================ interoceptive fixtures (spec §4.2; the bed's test seed = its founder seed)
# FOUNDER_PATCH + wires, noise of (ts, 0, slot), the drive of (ts, 0)
const W_I = canon_wires(vcat(STD22, [(RB_NODE, MD_NODE), (RB_NODE, 9), (6, MD_NODE)]))   # rb -> md, rb -> c1, clock3 -> md
const W_CE = canon_wires([(RB_NODE, 11), (6, MD_NODE)])                                  # the counterexample {rb -> m1, clock3 -> md}
const W_2STEP = canon_wires([(RB_NODE, 9), (9, MD_NODE)])                                # the 2-step route {rb -> c1, c1 -> md}
ilife(bed::BedCfg, wires; slot = 1) = (fp = founder_patch(bed); _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, wires, noise_state(bed, fx_ts(bed), 0, slot)))
const DRV0 = Dict{Tuple{String,Int},Any}()
const DRV0_LOCK = ReentrantLock()
drv0(bed::BedCfg) = lock(DRV0_LOCK) do
    get!(() -> drive_table(bed, fx_ts(bed), 0), DRV0, (bed.name, fx_ts(bed)))
end
function irun(bed::BedCfg, life, cfg; steps = 300, inj = NOINJ, kw...)
    dv = drv0(bed)
    return run_individual(bed, life, fx_ts(bed), 0, 1, cfg, nothing; steps = steps, drive = s -> dv[s+1], t0 = t_depl_start(bed, fx_ts(bed), 0), inj = inj, kw...)
end
const DONOR_CACHE = Dict{Tuple{String,Int,Int,Int},YokedInput}()
const DONOR_LOCK = ReentrantLock()
cached_donor(bed::BedCfg, seed, g, slot) = lock(DONOR_LOCK) do
    get!(() -> make_yoked_input(bed, seed, g, slot), DONOR_CACHE, (bed.name, Int(seed), Int(g), Int(slot)))
end
const CFG_TEST_OFF = RunCfg("TEST", false, :off_zero, :normal, nothing)


# ================================================================ negative-control scenarios NC-I1..NC-I11 (spec §4.2; NOINJ must pass)
# NC-I1: INTERO_OFF_MUT reads nothing: source :off_zero, value false at every step
function sc_off_arm(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    x = irun(bed, ilife(bed, W_I), cfg_arm(ARM_OFF); inj = inj)
    chk(x.nexec >= 50 && sum(x.bfon) == 0, "NC-SCENARIO: OFF fixture ($(x.nexec) steps, ON $(sum(x.bfon)))")
    s = irun(bed, ilife(bed, W_I), cfg_arm(ARM_LIVE))
    chk(sum(s.bfon) >= 1, "NC-SCENARIO: the own body flag is never on (the OFF leak would be vacuous)")
    return (steps = x.nexec, live_on = sum(s.bfon))
end
# a donor-like input made from the INTERO_LIVE_MUT record of the same (seed, g, slot) (NC-I3 only)
function live_record_input(bed::BedCfg)
    TS = fx_ts(bed)
    x = irun(bed, ilife(bed, W_I), cfg_arm(ARM_LIVE); steps = T_GEN, trace = true)
    flags = fill(false, T_GEN); for e in x.trace; flags[e.s+1] = e.bf; end
    off = yoked_off(bed, TS, 0, 1); seq = [flags[(s+off)%T_GEN+1] for s in 0:T_GEN-1]; at = ones(Int, T_GEN)
    return YokedInput(ARM_LIVE.name, (TS, 0, 1), flags, off, seq, 1, at, yoked_digest(ARM_LIVE.name, (TS, 0, 1), flags, off, 1, at))
end
# NC-I2 / NC-I3: INTERO_YOKED_MUT reads its donor sequence (YOKED_DONOR of (ts, 0, 1)) by reference, never its own body
function sc_yoked_arm(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    d = inj.yoked_case === :live_record ? live_record_input(bed) : cached_donor(bed, TS, 0, 1)
    x = irun(bed, ilife(bed, W_I), cfg_arm(ARM_YOKED; donor = d); inj = inj, trace = true)
    chk(x.nexec >= 50 && all(e -> e.bf === d.seq[e.s+1], x.trace), "NC-SCENARIO: YOKED fixture")
    s = irun(bed, ilife(bed, W_I), cfg_arm(ARM_LIVE); trace = true)
    nd = count(k -> k <= length(x.trace) && x.trace[k].bf != s.trace[k].bf, 1:length(s.trace))
    return (steps = x.nexec, on = sum(x.bfon), own_vs_donor_differ = nd)
end
# NC-I4: INTERO_LIVE_MUT's body flag from the step-head state
function sc_live_arm(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    x = irun(bed, ilife(bed, W_I), cfg_arm(ARM_LIVE); inj = inj)
    chk(x.nexec >= 50, "NC-SCENARIO: LIVE fixture")
    return (steps = x.nexec, on = sum(x.bfon))
end
# NC-I5: the gate of every mode; the legitimate :no_div (allow_div = false fixed) and :time_gate (allow_div = false on the time window
# only) first, then :normal with md off on some steps (the injection acts in :normal only)
function sc_div_modes(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    a = irun(bed, ilife(bed, W_I), RunCfg(REEVAL_ARM_NAME, false, :self_live, :no_div, nothing); inj = inj)
    tg = irun(bed, ilife(bed, W_I), RunCfg(REEVAL_ARM_NAME, false, :self_live, :time_gate, nothing); inj = inj, steps = T_GEN, trace = true)
    f = irun(bed, ilife(bed, W_I), RunCfg(REEVAL_ARM_NAME, false, :self_live, :forced_div, nothing); inj = inj)
    x = irun(bed, ilife(bed, W_I), cfg_arm(ARM_LIVE); inj = inj)
    chk(a.ndiv == 0 && x.md_on < x.nexec && x.md_on >= 1, "NC-SCENARIO: div-mode fixture (no_div divisions $(a.ndiv), md on $(x.md_on)/$(x.nexec))")
    ntg = count(e -> e.s in bed.time_gate, tg.trace)
    chk(ntg >= 1 && all(e -> e.allow_div == !(e.s in bed.time_gate), tg.trace),
        "NC-SCENARIO: time-gate fixture ($(ntg) living steps in the window $(bed.time_gate))")
    return (no_div_steps = a.nexec, time_gate_steps_in_window = ntg, forced_steps = f.nexec, normal_md_off = x.nexec - x.md_on)
end
# NC-I6 (GS-2): md firing has no immediate side effect. From each of the first 200 step heads of a run (wiring STD_22 + rb -> md, OFF
# source), two copies differing only in the previous rb activity (so only md's firing differs) run one living step with the same drive,
# noise and TabL draw; acting, d, MCOST, harvest, q, sg, the pools and the KC paid must be bit-equal (before the matter step's division).
function md_side_effect_check(bed::BedCfg; inj::Inj = NOINJ, nsteps::Int = 200)
    TS = fx_ts(bed)
    life = ilife(bed, canon_wires(vcat(STD22, [(RB_NODE, MD_NODE)]))); pred = AM.TabL()
    ru = tabl_stream(bed, TS, 0, 1, T_GEN); nact = 0; ndif = 0
    for s in 0:nsteps-1
        (life.dead || AM._empty_body(life)) && break
        gd = drv0(bed)[s+1]
        outs = []
        for v in (true, false)
            l2 = deepcopy(life); l2.circuit.active[RB_NODE] = v
            box = AM._Box(AM.NOREC)
            hx = HB(bed, AM._make_draw(box, AD8, AM.AUEATabLMemState(l2, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]),
                      s, CFG_TEST_OFF; inj = inj)
            nl = bed_live(hx, l2, gd)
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
        hx = HB(bed, AM._make_draw(box, AD8, AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]), s, CFG_TEST_OFF)
        life = bed_live(hx, life, gd); r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
    end
    nact >= 1 || error("NC-SCENARIO: no step with a patch act (MCOST / harvest comparison vacuous)")
    return (pairs = ndif, with_patch_act = nact)
end
sc_md_side(bed::BedCfg; inj::Inj = NOINJ) = md_side_effect_check(bed; inj = inj)
# NC-I8: KC (nk_active + n_md) every step (W_I has n_md = 2)
function sc_kc_md(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    x = irun(bed, ilife(bed, W_I), cfg_arm(ARM_LIVE); inj = inj, steps = 200)
    chk(count(e -> e[2] == MD_NODE, W_I) == 2 && x.kc_md_nom > 0 && x.nexec >= 50, "NC-SCENARIO: KC fixture")
    return (steps = x.nexec, kc = x.kc, kc_md_nominal = x.kc_md_nom)
end
# NC-I9 (GS-2): billing parity. From each of the first 100 step heads (wiring STD_22 + rb -> md, clock3 -> md, c1 -> md; md in-edges
# never feed q / sg), one living step per arm and re-evaluation condition: n_md, KC n_md, the (q, sg) after the step and the total KC paid
# are equal across them; and the spore charge P_EDGE x billed_edges = P_EDGE x max(n, n_child) for every arm.
function billing_parity_check(bed::BedCfg; inj::Inj = NOINJ, nsteps::Int = 100)
    TS = fx_ts(bed)
    W = canon_wires(vcat(STD22, [(RB_NODE, MD_NODE), (6, MD_NODE), (9, MD_NODE)]))
    life = ilife(bed, W); pred = AM.TabL(); ru = tabl_stream(bed, TS, 0, 1, T_GEN); d = cached_donor(bed, TS, 0, 1)
    cfgs = vcat([cfg_arm(a; donor = a === ARM_YOKED ? d : nothing) for a in ARMS], [cfg_reeval(c; donor = c === RC_YOKED ? d : nothing) for c in bed.rc_all])
    nchk = 0
    for s in 0:nsteps-1
        (life.dead || AM._empty_body(life)) && break
        gd = drv0(bed)[s+1]
        outs = []
        for cfg in cfgs
            box = AM._Box(AM.NOREC)
            ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
            hx = HB(bed, AM._make_draw(box, AD8, ast, ru[s+1]), s, cfg; inj = inj)
            if cfg.div_mode === :md_rb_off
                hx.pred_pre = deepcopy(pred); hx.life_pre = life; hx.ru_s = ru[s+1]
                hx.cf = CFState(copy(life.circuit.active), copy(life.circuit.prev === nothing ? life.circuit.active : life.circuit.prev), true)
            end
            nl = bed_live(hx, life, gd)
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
        hx = HB(bed, AM._make_draw(box, AD8, AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]), s, CFG_TEST_OFF)
        life = bed_live(hx, life, gd); r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
    end
    nchk >= 20 || error("NC-SCENARIO: $nchk parity steps")
    bl = Int[]
    for a in vcat(ARMS, [ArmCfg(REEVAL_ARM_NAME, false, :self_live)])
        x = try_emit!(bed, synth_life(bed, line7(; vals = DISTINCT7), W), mkctx(bed, a; emit_seq = seq_add(bed)))
        (x.status === :emitted && x.rec.charged_cost === Float64(x.rec.billed_edges) * P_EDGE &&
         x.rec.billed_edges == max(length(W), x.rec.child_n_edges)) || error("BILL-PARITY: the spore charge of $(a.name)")
        push!(bl, x.rec.billed_edges)
    end
    (bl[1] == bl[2] == bl[3] && bl[4] == bl[5] == length(W)) || error("BILL-PARITY: spore billing differs across arms $(bl)")
    return (steps = nchk, configs = length(cfgs), spore_billed = bl)
end
sc_bill_parity(bed::BedCfg; inj::Inj = NOINJ) = billing_parity_check(bed; inj = inj)
# NC-I10: explore = true (the md route clock3 -> md fires)
function sc_explore(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    x = irun(bed, ilife(bed, canon_wires(vcat(STD22, [(6, MD_NODE)]))), cfg_arm(ARM_LIVE); inj = inj, steps = 100)
    chk(x.md_on >= 1, "NC-SCENARIO: md never fired (vacuous)")
    return (steps = x.nexec, md_on = x.md_on)
end
# NC-I11 (a) (GS-3 (c)): the counterexample {rb -> m1, clock3 -> md} gives REEVAL_LIVE == REEVAL_MD_RB_OFF bit for bit
function counterexample_check(bed::BedCfg; inj::Inj = NOINJ, npop::Int = 2)
    TS = fx_ts(bed)
    a = run_reeval(bed, TS, RC_LIVE, W_CE; npop = npop)
    b = run_reeval(bed, TS, RC_MDRBOFF, W_CE; npop = npop, inj = inj)
    (a.md_on >= 1 && sum(a.bfon) >= 1 && !rb_md_route(W_CE)) || error("NC-SCENARIO: counterexample vacuous (md on $(a.md_on), rb on $(sum(a.bfon)))")
    (a.digest == b.digest && a.div_digest == b.div_digest && a.paid_spores == b.paid_spores) ||
        error("MDRBOFF-COUNTER: REEVAL_LIVE and REEVAL_MD_RB_OFF differ on the counterexample {rb -> m1, clock3 -> md}")
    return (md_on = a.md_on, rb_on = sum(a.bfon), paid = a.paid_spores, alive_steps = a.alive_steps)
end
sc_mdrboff_counter(bed::BedCfg; inj::Inj = NOINJ) = counterexample_check(bed; inj = inj)
# NC-I11 (b) (GS-3 (d)): the 2-step route {rb -> c1, c1 -> md} with rb on at step 3 only (OFF source + the flip):
# LIVE c1(4) = md(5) = true; MD_RB_OFF c1_no_rb(4) = md_no_rb(5) = false; every other step as the delays give (md(0) from c1's initial on).
function positive_path_check(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    x = irun(bed, ilife(bed, W_2STEP), RunCfg("TEST", false, :off_zero, :md_rb_off, nothing); steps = 8, inj = inj, flip_at = 3, trace = true)
    length(x.trace) == 8 || error("NC-SCENARIO: the 2-step fixture died")
    c1 = [e.c1 for e in x.trace]; md = [e.md for e in x.trace]; c1n = [e.c1_no_rb for e in x.trace]; mdn = [e.md_no_rb for e in x.trace]
    (c1 == [false, false, false, false, true, false, false, false] && md == [true, false, false, false, false, true, false, false]) ||
        error("NC-SCENARIO: LIVE 2-step delays c1 $(Int.(c1)) md $(Int.(md))")
    (c1n == fill(false, 8) && mdn == [true, false, false, false, false, false, false, false]) ||
        error("MDRBOFF-POSITIVE: the cut of rb(3) -> c1(4) -> md(5) failed: c1_no_rb $(Int.(c1n)) md_no_rb $(Int.(mdn))")
    return (live_c1 = Int.(c1), live_md = Int.(md), no_rb_md = Int.(mdn))
end
sc_mdrboff_positive(bed::BedCfg; inj::Inj = NOINJ) = positive_path_check(bed; inj = inj)
# GS-3 (b): the competition m1 / m2 drawn at step 0 with u = 0.55 (fresh TabL: pis = (0.5, 0.5) -> m2); after the step's TabL update
# (a = 2, Y = false) the same ru gives m1. The counterfactual uses pred_pre and selects m2.
function pred_reversal_check(bed::BedCfg)
    TS = fx_ts(bed)
    W = canon_wires([(9, 9), (10, 10), (9, 10), (10, 9), (9, 11), (10, 11), (9, 12), (10, 12)])
    life = ilife(bed, W); ru0 = UInt64(round(Int, 0.55 * 2.0^53)) << 11
    x = irun(bed, life, RunCfg("TEST", false, :off_zero, :md_rb_off, nothing); steps = 1, ru = [ru0], trace = true)
    e = x.trace[1]
    e.drawn || error("GS-3: the reversal fixture did not draw")
    wl = e.active[11] ? 11 : e.active[12] ? 12 : 0; wc = e.nw_no_rb[11] ? 11 : e.nw_no_rb[12] ? 12 : 0
    sp = (q = copy(life.circuit.q), sg = copy(life.circuit.sg), h = copy(life.circuit.h), lastM = nothing, t = 0)
    hx2 = HB(bed, nothing, 0, CFG_TEST_OFF); hx2.life_pre = life; hx2.pred_pre = x.pred; hx2.ru_s = ru0
    post = nw_replica(life.b, sp, copy(life.b.initial), copy(life.b.initial), e.active, false, cf_draw(hx2), [0.0, 0.0, 0.0])
    (wl == 12 && wc == 12 && post.win == 11 && post.nw[11] && !post.nw[12] && pred_bytes_differ(x.pred)) ||
        error("GS-3: pred_pre / pred update reversal: live $wl, counterfactual $wc, post-update pred $(post.win)")
    return (winner_pred_pre = wc, winner_post_update = post.win)
end
pred_bytes_differ(p) = AM.pred_bytes(p) != AM.pred_bytes(AM.TabL())

# ================================================================ gates GS-1..GS-7 (spec §4.3); each throws "GS-<n>: ..." on failure
const EMPTY_LINEAGE = Ref{Any}(nothing)
empty_lineage() = (EMPTY_LINEAGE[] === nothing && (EMPTY_LINEAGE[] = run_lineage(BED6, TS, ARM_LIVE; G = G_SMOKE, gen0 = :empty)); EMPTY_LINEAGE[])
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
    life = synth_life(BED6, w, STD22); B0 = copy(w.B); S = collect(cands[1])
    x = try_emit!(BED6, life, mkctx(BED6, ARM_NOMUT))
    chk(x.status === :emitted && x.rec.sites == S && all(m -> x.rec.cell_B[m] === B0[S[m]], 1:K_CELLS), "GS-1: cell_B not bit-identical site by site")
    chk(bits_eq(life.w.B, B0) && all(i -> x.life.w.C[i] == 0 && x.life.w.B[i] === 0.0, S), "GS-1: parent world written / patch not cleared")
    chk(x.rec.cell_rel == rel_coords(S) && x.rec.cell_rel[1] == (0, 0), "GS-1: relative coordinates")
    reg = SporeRegistry(TS, ARM_NOMUT.name)
    xr = try_emit!(BED6, synth_life(BED6, w, STD22), mkctx(BED6, ARM_NOMUT; gen = 0, slot = 1)); register_spore!(reg, xr.rec)
    lc = germinate_structural_spore!(BED6, reg, xr.rec, 1, 1, copy(xr.rec.wires))
    chk(all(m -> lc.w.B[site(12 + xr.rec.cell_rel[m][1], 12 + xr.rec.cell_rel[m][2])] === xr.rec.cell_B[m], 1:K_CELLS), "GS-1: germination sites")
    chk(rel_coords(sort([site(0, 3), site(23, 3), site(22, 3)])) == [(0, 0), (-2, 0), (-1, 0)], "GS-1: x wrap")
    chk(rel_coords([site(5, 0), site(5, 23)]) == [(0, 0), (0, -1)], "GS-1: y wrap")
    sb = smoke_batch()
    npre = sum(x.n_pre for r in sb.rs for gs in r.gens for x in gs.inds)
    chk(npre >= 1 && all(x -> x.preB_ok, (x for r in sb.rs for gs in r.gens for x in gs.inds)), "GS-1: a test-seed cell_B differs from the parent values ($npre checked)")
    for (a, s) in ((ARM_LIVE, 929601), (ARM_OFF, 929603))
        rf = run_lineage(BED6, s, a; G = G_SMOKE, fast = false); rr = lin_of(sb.rs, a, s)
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
            lq = synth_life(BED6, deepcopy(wq), STD22); sq = world_snap(lq.w)
            y = try_emit!(BED6, lq, mkctx(BED6, ARM_LIVE); fast = fast)
            chk(y.status === want && y.rec === nothing && y.decision_calls == 0 && y.rng_calls == 0 && y.life === lq && world_same(lq.w, sq),
                "GS-1: try_emit! fast = $fast gave $(y.status) (expected $want, no draw, no settlement)")
        end
    end
    return (bridge_candidates = length(cands), settlements_checked = npre, fast_vs_full = 2, empty0 = (re.spores_g, re.N_g),
            isolated7 = :no_patch, line7_theta = :insufficient)
end

function gate_gs2()
    chk(q_units(0.95) == 95 && q_units(0.6) == 51 && q_units(THETA_EXIST) == 0 && q_units(0.19) == 0 && q_units(1.0) == 102, "GS-2: q_units")
    life = synth_life(BED6, line7(), STD22); w0 = deepcopy(life.w)
    x = try_emit!(BED6, life, mkctx(BED6, ARM_NOMUT))
    chk(x.status === :emitted && x.rec.sites == [site(4, 8), site(5, 8), site(6, 8)] && x.decision_calls == 1 && x.rng_calls == 0, "GS-2: 7-cell NOMUT")
    wc = x.life.w; nsucc = 1
    setprecision(BigFloat, BIGPREC) do
        exp22 = BigInt(22) * bf(P_EDGE); rem = [site(x, 8) for x in 7:10]
        chk(exsum(w0.B[rem]) - exsum(wc.B[rem]) == exp22 && bf(x.rec.charged_cost) == exp22, "GS-2: debit / charge")
        chk(bf(wc.B[site(7, 8)]) == bf(0.6) - exp22 && all(i -> wc.B[i] === 0.6, rem[2:end]), "GS-2: debit order (B desc, index asc)")
        chk(bf(wc.port.reservoir) - bf(w0.port.reservoir) == exp22 && wc.port.outflow === w0.port.outflow + Float64(exp22), "GS-2: port")
        chk(exsum(wc.A) + exsum(wc.B) + bf(wc.port.reservoir) + exsum(x.rec.cell_B) == exsum(w0.A) + exsum(w0.B) + bf(w0.port.reservoir), "GS-2: total")
    end
    ops = []
    for (tag, arm, ws, es, op, nc, billed, rcx) in (
            ("MUT ADD", ARM_LIVE, STD22, seq_add(BED6), :ADD, 23, 23, 2), ("MUT DEL", ARM_LIVE, STD22, seq_del(BED6), :DEL, 21, 22, 2),
            ("MUT NONE", ARM_LIVE, STD22, seq_none(BED6), :NONE, 22, 22, 1), ("NOMUT", ARM_NOMUT, STD22, seq_add(BED6), :NONE, 22, 22, 0),
            ("MUT DEL n=0", ARM_LIVE, EMPTY0, seq_del(BED6), :NONE, 0, 0, 1), ("MUT ADD n=65", ARM_LIVE, U65, seq_add(BED6), :NONE, 65, 65, 1),
            ("MUT ADD n=0", ARM_LIVE, EMPTY0, seq_add(BED6), :ADD, 1, 1, 2), ("MUT DEL n=65", ARM_LIVE, U65, seq_del(BED6), :DEL, 64, 65, 2))
        lx = synth_life(BED6, line7(; vals = fill(0.95, 7)), ws)
        y = try_emit!(BED6, lx, mkctx(BED6, arm; emit_seq = es))
        d = draw_mutation(BED6, WireList(ws), arm.is_mut, TS, 0, 1, es + 1)
        chk(y.status === :emitted && y.rec.op === op && y.rec.child_n_edges == nc && y.rec.billed_edges == billed && y.decision_calls == 1 &&
            y.rng_calls == rcx && d.op === op && d.rng_calls == rcx && y.rec.emit_seq == es + 1 && y.rec.spore_id == (0, 1, es + 1),
            "GS-2: $tag gave $(y.status) $(y.status === :emitted ? (y.rec.op, y.rec.child_n_edges, y.rec.billed_edges, y.rng_calls) : ())")
        op === :ADD && chk(only(setdiff(y.rec.wires, ws)) in U65, "GS-2: $tag added an edge outside U_65")
        push!(ops, (tag, op, billed, rcx)); nsucc += 1
    end
    # ADD reaches the rb / md edges: the complement of U_48 in U_65 is exactly the 17 rb-source / md-destination edges
    chk(sort(setdiff(U65, U48)) == sort(vcat([(RB_NODE, c) for c in DSTS65], [(a, MD_NODE) for a in 1:12])), "GS-2: U_65 \\ U_48")
    for arm in (ARM_NOMUT, ARM_LIVE)
        lb = synth_life(BED6, line7(; reservoir = prevfloat(256.0)), STD22); wb = world_snap(lb.w)
        xb = try_emit!(BED6, lb, mkctx(BED6, arm))
        chk(xb.status === :port_boundary_deferred && xb.life === lb && xb.decision_calls == 0 && xb.rng_calls == 0 && world_same(lb.w, wb),
            "GS-2: prevfloat(256.0) $(arm.name) gave $(xb.status)")
    end
    for r in (255.5, 300.0)
        chk(try_emit!(BED6, synth_life(BED6, line7(; reservoir = r), STD22), mkctx(BED6, ARM_LIVE)).status === :emitted, "GS-2: reservoir $r")
        nsucc += 1
    end
    chk(sc_bal_short(BED6)[2] == (ARM_NOMUT.name, :insufficient), "GS-2: NOMUT not refused at balance n")
    w23 = bal22_world(); w23.B[site(8, 8)] = 0.2 + 1.5 / 128
    chk(q_units(w23.B[site(8, 8)]) == 1 && try_emit!(BED6, synth_life(BED6, w23, STD22), mkctx(BED6, ARM_NOMUT)).status === :emitted, "GS-2: balance n + 1")
    chk(creq(65) == (65,) && creq(64) == (64, 65) && creq(48) == (48, 49) && creq(0) == (0, 1), "GS-2: creq")
    w65 = synth_world([(4, 8, 0.6), (5, 8, 0.6), (6, 8, 0.6), (7, 8, 0.2 + 65.5 / 128), (8, 8, 0.2), (9, 8, 0.2), (10, 8, 0.2)])
    chk(try_emit!(BED6, synth_life(BED6, w65, U65), mkctx(BED6, ARM_LIVE; emit_seq = seq_add(BED6))).status === :emitted, "GS-2: n = 65, 65 units")
    w65.B[site(7, 8)] = 0.2 + 64.5 / 128
    chk(try_emit!(BED6, synth_life(BED6, w65, U65), mkctx(BED6, ARM_LIVE)).status === :insufficient, "GS-2: n = 65, 64 units")
    sb = smoke_batch(); np = sum(r.cum_spores for r in sb.rs)
    chk(np >= 1, "GS-2: no paid settlement on the test seeds")
    # KC x n_md: the same step head with and without 3 md in-edges: nk_active equal, nk = nk_active + 3, the KC difference = KC x 3
    Wm = canon_wires(vcat(STD22, [(RB_NODE, MD_NODE), (6, MD_NODE), (9, MD_NODE)]))
    hs = []
    for ws in (Wm, STD22)
        l = ilife(BED6, ws); box = AM._Box(AM.NOREC)
        hx = HB(BED6, AM._make_draw(box, AD8, AM.AUEATabLMemState(l, AM.TabL(), MC.MemoryState(), AD8.cfg, 0, AM.NOPENDING, AM.NOREC), UInt64(0)), 0, CFG_TEST_OFF)
        nl = bed_live(hx, l, drv0(BED6)[1]); check_kc!(hx, l, nl, 0); push!(hs, hx)
    end
    chk(hs[1].n_md == 3 && hs[2].n_md == 0 && hs[1].nk_active == hs[2].nk_active && hs[1].nk == hs[1].nk_active + 3 &&
        isapprox(hs[1].kc - hs[2].kc, KC_LIFE * 3; atol = 1e-12), "GS-2: KC x n_md ($(hs[1].kc) - $(hs[2].kc), nk $(hs[1].nk) / $(hs[2].nk))")
    km = sc_kc_md(BED6)
    # the 1-step delay rb(t) -> md(t + 1) (rb on at step 3 only): md on at step 4 only, allow_div = !md every step
    x1 = irun(BED6, ilife(BED6, [(RB_NODE, MD_NODE)]), RunCfg("TEST", false, :off_zero, :normal, nothing); steps = 8, flip_at = 3, trace = true)
    chk([e.md for e in x1.trace] == [false, false, false, false, true, false, false, false] && all(e -> e.allow_div == !e.md, x1.trace),
        "GS-2: rb(t) -> md(t + 1) delay $(Int.([e.md for e in x1.trace]))")
    # zero-cost spores: a 0-wire NOMUT individual settles 0-unit spores, counted apart from the paid ones (late_spores counts paid only)
    xz = run_individual(BED6, synth_life(BED6, line7(; vals = fill(0.95, 7)), EMPTY0), TS, 1, 1, cfg_arm(ARM_NOMUT), nothing; steps = 20)
    chk(xz.zero_cost >= 1 && xz.paid == 0 && xz.paid + xz.zero_cost == length(xz.emits) && all(r -> r.billed_edges == 0 && r.charged_cost === 0.0, xz.emits),
        "GS-2: zero-cost spores ($(xz.zero_cost) zero-cost, $(xz.paid) paid)")
    rz = SporeRegistry(TS, ARM_NOMUT.name); r0 = with_id(xz.emits[1], (0, 1, 1)); register_spore!(rz, r0)
    lz = germinate_structural_spore!(BED6, rz, r0, 1, 1, copy(r0.wires))
    chk(isempty(lz.b.edges), "GS-2: a zero-cost spore did not germinate as a 0-edge individual")
    rfake = (spores_g = [3, 0, 2, 5], zc_g = [0, 7, 1, 0], G = 4)
    chk(late_spores(rfake, 2) == 7, "GS-2: late_spores counts paid spores only")
    # Gen 0: paid 0 <=> bank_0 empty; no zero-cost spore in Gen 0
    chk(all(r -> (r.spores_g[1] == 0) == (r.bank_g[1] == 0) && r.zc_g[1] == 0, sb.rs), "GS-2: Gen 0 paid-0 / empty-bank equivalence")
    md = md_side_effect_check(BED6); bp = billing_parity_check(BED6)
    # mean_A_pre < 0.09 (spec §2): over the individual's own live cells only (A on the other sites leaves it unchanged), 0.09 itself
    # gives false, prevfloat(0.09) true, the mean of (0.0, 0.18) is 0.09 (false); an empty body is never evaluated (no division by zero)
    w1 = synth_world([(5, 5, 0.6)]); b1 = body_cells(w1); w1.A[b1[1]] = THETA_A
    chk(bf926(w1, b1) === (THETA_A, false) && own_flag(BED6, w1, b1) === (THETA_A, false), "GS-2: mean_A_pre = 0.09 must give false")
    w1.A[b1[1]] = prevfloat(THETA_A); chk(bf926(w1, b1)[2] === true, "GS-2: mean_A_pre = prevfloat(0.09) must give true")
    w2 = synth_world([(5, 5, 0.6), (6, 5, 0.6)]); b2 = body_cells(w2); w2.A[b2[1]] = 0.0; w2.A[b2[2]] = 0.18
    s2 = bf926(w2, b2)
    for i in eachindex(w2.A); w2.C[i] == 0 && (w2.A[i] = 5.0); end
    chk(s2 === (THETA_A, false) && bf926(w2, b2) === s2 && own_flag(BED6, w2, body_cells(w2)) === s2,
        "GS-2: mean_A_pre depends on non-live sites or the mean of (0.0, 0.18) is not 0.09 ($(s2))")
    chk(mean_A_pre(w2, Int[]) === nothing && throws_prefix(() -> bf926(w2, Int[]), "INTERO-EMPTY") &&
        throws_prefix(() -> own_flag(BED6, w2, Int[]), "INTERO-EMPTY"), "GS-2: an empty body was evaluated")
    le = ilife(BED6, STD22); le.w.C .= 0x00; l0 = NLIVE[]; d0 = NDETECT[]
    ye = run_individual(BED6, le, TS, 0, 1, cfg_arm(ARM_LIVE), nothing; steps = 5)
    chk(ye.nexec == 0 && ye.ndet == 1 && ye.dead && NLIVE[] == l0 && NDETECT[] == d0 + 1 && sum(ye.alv) == 0,
        "GS-2: an empty body ran a living step ($(ye.nexec)) instead of the detection only")
    xa = irun(BED6, ilife(BED6, STD22), cfg_arm(ARM_LIVE); steps = 300, trace = true)
    chk(xa.nexec >= 50 && sum(xa.bfon) >= 1 && sum(xa.bfon) < xa.nexec, "GS-2: the LIVE flag is constant on the fixture ($(sum(xa.bfon))/$(xa.nexec))")
    return (settlements_ok = nsucc, ops = ops, q_095 = q_units(0.95), boundary = :port_boundary_deferred, test_paid = np,
            kc_md = (hs[1].kc, hs[2].kc), kc_md_run = km, delay1 = Int.([e.md for e in x1.trace]), zero_cost = xz.zero_cost,
            md_side = md, billing_parity = bp, mean_A_eq_0_09 = false, mean_A_live_on = (sum(xa.bfon), xa.nexec))
end

function gate_gs3()
    sb = smoke_batch(); rs = sb.rs
    reg = SporeRegistry(TS, ARM_LIVE.name)
    r = synth_spore(BED6, ARM_LIVE, STD22; emit_seq = seq_none(BED6))
    register_spore!(reg, r)
    d0 = rec_digest(reg.records[r.spore_id])
    r.cell_B[1] += 1.0; r.wires[1] = (12, 12); r.sites[1] = 0
    chk(rec_digest(reg.records[r.spore_id]) == d0, "GS-3: the registry copy changed with the caller's arrays")
    chk(throws_prefix(() -> germinate_structural_spore!(BED6, reg, r, 1, 1, copy(r.wires)), "REGISTRY-MISMATCH") && isempty(reg.consumed),
        "GS-3: a changed caller record was not rejected / was consumed")
    orig = reg.records[r.spore_id]
    chk(throws_prefix(() -> germinate_structural_spore!(BED6, reg, orig, 1, 1, copy(orig.wires); inj = Inj(no_carrier = true)), "GERM-CARRIER") &&
        isempty(reg.consumed), "GS-3: a failed germination consumed the spore")
    l = germinate_structural_spore!(BED6, reg, orig, 1, 1, copy(orig.wires))
    chk(reg.consumed == Set([orig.spore_id]) && throws_prefix(() -> germinate_structural_spore!(BED6, reg, orig, 1, 2, copy(orig.wires)), "REGISTRY-CONSUMED"),
        "GS-3: second germination")
    chk(throws_prefix(() -> germinate_founder!(BED6, SporeRegistry(TS, ARM_LIVE.name), 13, founder_patch(BED6), gen0_wires(BED6, TS, 1)), "FOUNDER-SLOT"),
        "GS-3: founder slot 13 accepted")
    chk(throws_prefix(() -> germinate_founder!(BED6, SporeRegistry(TS, ARM_LIVE.name), 1, founder_patch(BED6), canon_wires(vcat(STD22[1:21], [(RB_NODE, MD_NODE)]))), "FOUNDER-WIRES"),
        "GS-3: a Gen 0 wiring with an rb / md edge accepted")
    rf = SporeRegistry(TS, ARM_LIVE.name); germinate_founder!(BED6, rf, 1, founder_patch(BED6), gen0_wires(BED6, TS, 1))
    chk(throws_prefix(() -> germinate_founder!(BED6, rf, 1, founder_patch(BED6), gen0_wires(BED6, TS, 1)), "FOUNDER-SLOT"), "GS-3: founder slot twice")
    rg = SporeRegistry(TS, ARM_LIVE.name); s1 = synth_spore(BED6, ARM_LIVE, STD22; gen = 1, emit_seq = seq_none(BED6; gen = 1)); register_spore!(rg, s1)
    chk(all(tg -> throws_prefix(() -> germinate_structural_spore!(BED6, rg, s1, tg, 1, copy(s1.wires)), "REGISTRY-GEN"), (0, 1, 3, 4)) &&
        isempty(rg.consumed), "GS-3: a generation mismatch was accepted")
    # transfer keys: g = 0 shared by the MUT arms (MUT tag), g >= 1 per arm name
    for s in TEST_SEEDS926
        chk(transfer_order(BED6, s, ARM_LIVE, 0, 40) == transfer_order(BED6, s, ARM_OFF, 0, 40) == transfer_order(BED6, s, ARM_YOKED, 0, 40) != transfer_order(BED6, s, ARM_NOMUT, 0, 40),
            "GS-3: g = 0 mut_tag keys")
        chk(length(unique([transfer_order(BED6, s, a, 1, 40) for a in ARMS])) == 4, "GS-3: g = 1 arm keys not distinct for $s")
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
    for s in TEST_SEEDS926
        src = reeval_sources(R, s)
        chk(src.W_live == dominant_wireset(R[(ARM_LIVE.name, s)].gens[G_SMOKE].wires) && R[(ARM_LIVE.name, s)].gens[G_SMOKE].g == G_SMOKE - 1 &&
            src.W_nomut == dominant_wireset(R[(ARM_NOMUT.name, s)].gens[G_SMOKE].wires), "GS-3: reeval sources of $s")
    end
    chk(length(sb.rjobs) == length(RC_ALL6) * length(TEST_SEEDS926) && all(x -> x.valid && x.finite, sb.rv), "GS-3: smoke re-evaluations $(length(sb.rjobs))")
    chk(length(RC_ALL6) == 10 && [j[2] for j in sb.rjobs[1:10]] == [c.name for c in BED6.rc_all], "GS-3: re-evaluation condition order")
    # the condition wirings: DROP_RB, DROP_NONRB (min(k_rb, n_nonrb) by the frozen key), missing source
    Wt = canon_wires([(RB_NODE, MD_NODE), (RB_NODE, 9), (9, MD_NODE), (1, 11), (2, 12), (9, 9)])
    dr = cond_wires(BED6, RC_DROPRB, Wt, nothing, TS); dn = cond_wires(BED6, RC_DROPNON, Wt, nothing, TS)
    exp_drop = fy_sample(mrng(tag_of(BED6, "reeval_drop_nonrb"), TS), [e for e in Wt if e[1] != RB_NODE], 2)
    chk(dr == [e for e in Wt if e[1] != RB_NODE] && length(dn) == 4 && count(e -> e[1] == RB_NODE, dn) == 2 && dn == canon_wires([e for e in Wt if !(e in exp_drop)]),
        "GS-3: DROP_RB / DROP_NONRB wirings")
    chk(cond_wires(BED6, RC_DROPNON, STD22, nothing, TS) == STD22 && all(c -> cond_wires(BED6, c, nothing, STD22, TS) === nothing, vcat(RC_MAIN, [RC_TIMEGATE])) &&
        cond_wires(BED6, RC_NOMUTREF, nothing, STD22, TS) == STD22, "GS-3: k_rb = 0 / missing W_live_final")
    chk(run_reeval(BED6, TS, RC_LIVE, nothing) === REEVAL_NONE && REEVAL_NONE.paid_spores == 0 && REEVAL_NONE.missing_source && REEVAL_NONE.digest == "NONE",
        "GS-3: a missing wiring")
    # determinism of every condition on W_I (2 slots; twice), NOMUT (checked inside run_reeval), and the same-wiring identities
    D1 = Dict(slot => cached_donor(BED6, TS, REEVAL_GEN, slot) for slot in 1:2)
    rr = Dict{String,Any}()
    for c in BED6.rc_all
        ws = cond_wires(BED6, c, W_I, STD22, TS)
        x1 = run_reeval(BED6, TS, c, ws; npop = 2, donors32 = c === RC_YOKED ? D1 : nothing)
        x2 = run_reeval(BED6, TS, c, copy(ws); npop = 2, donors32 = c === RC_YOKED ? D1 : nothing)
        chk(x1.digest == x2.digest && x1.div_digest == x2.div_digest && x1.paid_spores == x2.paid_spores && x1.valid && x1.finite,
            "GS-3: re-evaluation $(c.name) not deterministic")
        rr[c.name] = x1
    end
    chk(rr["REEVAL_NO_DIV"].ndiv == 0 && rr["REEVAL_NO_DIV"].paid_spores == 0, "GS-3: NO_DIV divided")
    chk(rr["REEVAL_LIVE"].flip !== nothing && rr["REEVAL_LIVE"].flip.heads <= 2 * 5, "GS-3: flip diagnosis heads")
    chk(rr["REEVAL_MD_RB_OFF"].alive_steps >= 1, "GS-3: MD_RB_OFF ran no step (the per-step replica check active == nw vacuous)")
    # the re-evaluation external capital ledger (spec §4.1): missing (nothing) germinates 0 / 0.0, valid; executed N_REEVAL = 12 / 3600.0
    xm = run_reeval(BED6, TS, RC_LIVE, nothing)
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
    fp3 = founder_patch(BED6); reg3 = SporeRegistry(TS, REEVAL_ARM_NAME); dvt3 = drive_table(BED6, TS, REEVAL_GEN); t03 = t_depl_start(BED6, TS, REEVAL_GEN)
    ru3 = reeval_tabl_stream(BED6, TS, 1, T_GEN)
    x3 = run_individual(BED6, germinate_reeval!(BED6, reg3, 1, fp3, W_I), TS, REEVAL_GEN, 1, cfg_reeval(RC_LIVE), reg3; steps = T_GEN, ru = ru3,
                        drive = s -> dvt3[s+1], t0 = t03, heads = 5)
    chk(!isempty(x3.heads), "GS-3: no representative step head on W_I slot 1")
    h3 = x3.heads[1]; f3 = flip_branches(BED6, h3, TS, 1, ru3, dvt3, t03)
    br3(fa) = run_individual(BED6, h3.life, TS, REEVAL_GEN, 1, cfg_reeval(RC_LIVE), nothing; steps = min(4, T_GEN - h3.s), ru = ru3, drive = s -> dvt3[s+1],
                             t0 = t03, s0 = h3.s, pred0 = h3.pred, flip_at = fa, trace = true)
    a3 = br3(-1); b3 = br3(h3.s)
    n1(x) = sum((e.ndiv for e in x.trace if e.s == h3.s + 1); init = 0); n13(x) = sum((e.ndiv for e in x.trace if e.s in h3.s+1:h3.s+3); init = 0)
    chk(f3.div1 == (n1(a3), n1(b3)) && f3.div == (n13(a3), n13(b3)) && f3.div1[1] <= f3.div[1] && f3.div1[2] <= f3.div[2],
        "GS-3: flip divisions on W_I slot 1 head $(h3.s): $(f3.div1) / $(f3.div)")
    # P3 (I-R r1): two representative heads with opposite real-division differences (+1 and -1 at t+1 and over t+1..t+3) sum to 0 in
    # the lineage summary, and the per-head FLIP_STEP lines still give back both heads' slot, t, d_div_t1 and d_div_t1_3 one by one.
    hp = (seed = TS, slot = 3, t = 41, direct = (false, true), indirect = ([false, false, true], [true, false, true]), div1 = (0, 1), div = (1, 2))
    hm = (seed = TS, slot = 7, t = 118, direct = (true, true), indirect = ([true, true, false], [true, true, false]), div1 = (2, 1), div = (3, 2))
    sm2 = flip_summary([hp, hm]); lp = flip_step_line(hp); lm = flip_step_line(hm); qp = parse_flip_step(lp); qm = parse_flip_step(lm)
    chk(sm2.div1_flip - sm2.div1_base == 0 && sm2.div_flip - sm2.div_base == 0 && lp != lm &&
        (qp.slot, qp.t, qp.d_div_t1, qp.d_div_t1_3, qp.div_t1, qp.div_t1_3) == (3, 41, 1, 1, (0, 1), (1, 2)) &&
        (qm.slot, qm.t, qm.d_div_t1, qm.d_div_t1_3, qm.div_t1, qm.div_t1_3) == (7, 118, -1, -1, (2, 1), (3, 2)) &&
        qp.d_md_t1 == 1 && qp.d_md_t1_3 == 1 && qm.d_md_t1 == 0 && qm.d_md_t1_3 == 0 && throws_prefix(() -> parse_flip_step("FLIP_STEP 1 2"), "FLIP_STEP"),
        "GS-3: P3 per-head flip lines $lp / $lm / summary $sm2")
    # every smoke REEVAL_LIVE and the W_I REEVAL_LIVE (npop = 2; real heads, the smoke wirings may have none): one FLIP_STEP line per
    # representative head (slot ascending, <= 5 per slot), their per-head values sum to the lineage flip[...] summary
    nfs = 0; wi = rr["REEVAL_LIVE"]
    chk(wi.flip.heads >= 2 && length(flip_step_lines(wi)) == wi.flip.heads, "GS-3: W_I REEVAL_LIVE FLIP_STEP lines $(wi.flip.heads)")
    nwi = length(flip_step_lines(wi))
    for (j, x) in vcat(collect(zip(sb.rjobs, sb.rv)), [((TS, RC_LIVE.name, W_I), wi)])
        ls3 = flip_step_lines(x)
        if j[2] != RC_LIVE.name || x.flip === nothing
            chk(isempty(ls3), "GS-3: FLIP_STEP lines outside REEVAL_LIVE ($(j[1]) $(j[2]))"); continue
        end
        q = parse_flip_step.(ls3); nfs += length(q)
        chk(length(q) == x.flip.heads && all(r -> r.seed == j[1], q) && issorted([(r.slot, r.t) for r in q]) && allunique([(r.slot, r.t) for r in q]) &&
            all(sl -> count(r -> r.slot == sl, q) <= 5, 1:N_REEVAL) && all(r -> r.d_div_t1 == r.div_t1[2] - r.div_t1[1] && r.d_div_t1_3 == r.div_t1_3[2] - r.div_t1_3[1], q) && sum((r.d_div_t1 for r in q); init = 0) == x.flip.div1_flip - x.flip.div1_base &&
            sum((r.d_div_t1_3 for r in q); init = 0) == x.flip.div_flip - x.flip.div_base &&
            count(r -> r.d_md_t1 != 0, q) == x.flip.direct_diff, "GS-3: FLIP_STEP lines of $(j[1]) do not reproduce flip[...]")
    end
    flipdiv = (per_head_opposite = (line_plus = lp, line_minus = lm, summary_div_t1_diff = sm2.div1_flip - sm2.div1_base,
                                    summary_div_t1_3_diff = sm2.div_flip - sm2.div_base, recovered = ((qp.slot, qp.t, qp.d_div_t1, qp.d_div_t1_3),
                                                                                                      (qm.slot, qm.t, qm.d_div_t1, qm.d_div_t1_3))),
               flip_step_lines = (smoke_and_W_I = nfs, W_I = nwi, W_I_first = flip_step_lines(wi)[1]),
               synthetic = (div1_diff = ff.t1 - fb.t1, div13_diff = ff.t13 - fb.t13),
               W_I_head = (s = h3.s, md_t1 = f3.direct, div1 = f3.div1, div1_diff = f3.div1[2] - f3.div1[1], div13 = f3.div, div13_diff = f3.div[2] - f3.div[1]))
    # (a) active == nw: the per-step replica of :md_rb_off (MDRBOFF-REPLICA) ran on W_I and on every smoke MD_RB_OFF re-evaluation
    nrep = rr["REEVAL_MD_RB_OFF"].alive_steps + sum((x.alive_steps for (j, x) in zip(sb.rjobs, sb.rv) if j[2] == RC_MDRBOFF.name); init = 0)
    pr = pred_reversal_check(BED6)                 # (b)
    ce = counterexample_check(BED6)                # (c)
    pp = positive_path_check(BED6)                 # (d)
    rv(p) = (paid_spores = p, missing_source = false); MISS = REEVAL_NONE
    cases4 = [(rv(5), rv(3), :both_alive, 2, true, false), (rv(3), rv(3), :both_alive, 0, false, false), (rv(2), rv(4), :both_alive, -2, false, false),
              (MISS, rv(4), :live_missing, -4, false, false), (MISS, rv(0), :live_missing, 0, false, false),
              (rv(4), MISS, :nomut_missing, 4, true, true), (rv(0), MISS, :nomut_missing, 0, false, false), (MISS, MISS, :both_missing, 0, false, false)]
    for (m, c, cs, d, w, cw) in cases4
        y = reeval_delta(m, c)
        chk(y.case === cs && y.delta == d && y.win == w && y.nomut_extinct_win == cw, "GS-3: 4-case rule $(cs) gave $y")
    end
    for s in TEST_SEEDS926
        chk(all(t -> drive_table(BED6, s, REEVAL_GEN)[t+1] == gen_drive(BED6, s, REEVAL_GEN, t), 0:T_GEN-1), "GS-3: the re-evaluation drive of $s")
    end
    # REEVAL_TIME_GATE (spec §2): allow_div = !(150 <= s <= 349); s = 149 true, 150 false, 349 false, 350 true (the gate and its guard)
    tgc = cfg_reeval(RC_TIMEGATE)
    tgb = [(s, (hx = HB(BED6, nothing, s, tgc); bed_gate!(hx, nothing, nothing, nothing))) for s in (0, 149, 150, 349, 350, 999)]
    chk(tgb == [(0, true), (149, true), (150, false), (349, false), (350, true), (999, true)], "GS-3: TIME_GATE boundaries $(tgb)")
    chk(BED6.time_gate == TIME_GATE_START:TIME_GATE_END && throws_prefix(() -> bed_gate!(HB(gs0_bed(), nothing, 0, tgc), nothing, nothing, nothing), "DIV-GATE"),
        "GS-3: TIME_GATE window / a bed without a window accepted :time_gate")
    xt = rr["REEVAL_TIME_GATE"]; xl = rr["REEVAL_LIVE"]; xf = rr["REEVAL_FORCED_DIV"]
    chk(xt.valid && xt.finite && reeval_ledger_ok(xt) && xt.germinated === 2 && xt.alive_steps >= 1, "GS-3: TIME_GATE re-evaluation")
    tg_full = [x for (j, x) in zip(sb.rjobs, sb.rv) if j[2] == RC_TIMEGATE.name]
    chk(length(tg_full) == length(TEST_SEEDS926) && all(x -> x.valid && x.finite && reeval_ledger_ok(x), tg_full), "GS-3: smoke TIME_GATE re-evaluations")
    tgate = (boundaries = tgb, W_I_paid = (live = xl.paid_spores, time_gate = xt.paid_spores, forced_div = xf.paid_spores),
             smoke_paid = [x.paid_spores for x in tg_full])
    return (extinct_smoke = count(r -> r.extinct, rs), ledger_runs = length(rs) + 1, child_edges = length(l.b.edges), reevals = length(sb.rv),
            reeval_paid = [x.paid_spores for x in sb.rv], replica_steps = nrep, pred_reversal = pr, counterexample = ce, two_step = pp,
            four_cases = length(cases4), conditions_deterministic = length(BED6.rc_all), reeval_ledger = led, flip_divisions = flipdiv, time_gate = tgate)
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
        n1 = bed_live(HB(BED6, AM._make_draw(b1, AD8, ast, ru[s+1]), s, RunCfg("TEST", false, :off_zero, :forced_div, nothing)), l, g)
        n2 = Base.invokelatest(AM._live_s91b, AM._make_draw(b2, AD8, ast, ru[s+1]), l, g, 0.02, 0.004, 0.002, :bin3, true, true, false)
        chk(AM.onelife_encode(n1) == AM.onelife_encode(n2), "GS-4: _live_common differs from _live_s91b at step $s")
        r = b1.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        l = n1; n += 1
    end
    return (steps = n,)
end
function engine_identity_14(steps::Integer)
    fp = founder_patch(BED6); ws = gen0_wires(BED6, TS, 1)
    b12 = LabCore.newborn(false); b12.edges = NTuple{3,Int}[(a, c, 1) for (a, c) in ws]; b12.q0 = Int[q0_rule(a, c) for (a, c) in ws]; LabCore.reindex!(b12)
    l14 = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, ws, noise_state(BED6, TS, 0, 1))
    l12 = OneLife2(LabCore.init(b12), b12, copy(PERM17), l14.noise, deepcopy(l14.w), copy(l14.pool), 0, false, nothing)
    p14 = AM.TabL(); p12 = AM.TabL(); ru = tabl_stream(BED6, TS, 0, 1, T_GEN); n = 0
    for s in 0:steps-1
        (AM._empty_body(l14) || AM._empty_body(l12)) && break
        g = drv0(BED6)[s+1]
        b1 = AM._Box(AM.NOREC); b2 = AM._Box(AM.NOREC)
        n14 = bed_live(HB(BED6, AM._make_draw(b1, AD8, AM.AUEATabLMemState(l14, p14, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]), s,
                           RunCfg("TEST", false, :self_live, :normal, nothing)), l14, g)
        n12 = bed_live(HB(BED6, AM._make_draw(b2, AD8, AM.AUEATabLMemState(l12, p12, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC), ru[s+1]), s,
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
    sb = smoke_batch(); rs = sb.rs; fp = founder_patch(BED6)
    base = germinate_founder!(BED6, SporeRegistry(TS, ARM_LIVE.name), 1, fp, gen0_wires(BED6, TS, 1))
    deadl = AM._detect(base)
    emptyl = deepcopy(base); emptyl.w.C .= 0x00
    (deadl.dead && !AM._empty_body(deadl) && !emptyl.dead && AM._empty_body(emptyl)) || error("GS-4: death fixtures malformed")
    function counted(l)
        d0 = NDETECT[]; l0 = NLIVE[]; c0 = NCUT[]
        y = run_individual(BED6, l, TS, 0, 1, cfg_arm(ARM_LIVE), nothing; steps = 50)
        return (y, NDETECT[] - d0, NLIVE[] - l0, NCUT[] - c0)
    end
    ya, da, la, ca = counted(deadl)
    chk(da == 0 && la == 0 && ca == 0 && ya.nexec == 0 && ya.ndet == 0 && ya.life === deadl && isempty(ya.emits), "GS-4: (a) dead: _detect $da, _live $la, cuts $ca")
    yb, db, lb, cb = counted(emptyl)
    chk(db == 1 && lb == 0 && cb == 0 && yb.ndet == 1 && yb.dead && yb.death == 0 && yb.life.dead && isempty(yb.emits),
        "GS-4: (b) empty body: _detect $db, _live $lb, cuts $cb")
    chk(throws_prefix(() -> try_emit!(BED6, deadl, mkctx(BED6, ARM_LIVE)), "DEATH-GATE") && throws_prefix(() -> try_emit!(BED6, emptyl, mkctx(BED6, ARM_LIVE)), "DEATH-GATE"),
        "GS-4: death gate")
    # FOUNDER_PATCH: the frozen canonical hash, reproduced by a fresh computation
    chk(fp.sha == FOUNDER_SHA926 && FOUNDER_SHA926 == FOUNDER_SHA926, "GS-4: founder_patch_sha256 $(fp.sha) != the frozen $(FOUNDER_SHA926)")
    chk(length(fp.cell_B) == K_CELLS && all(b -> b >= THETA_EXIST, fp.cell_B) && fp.cell_rel == rel_coords(fp.sites) &&
        fp.sha == founder_sha_of(fp.cell_rel, fp.cell_B), "GS-4: founder patch")
    f2 = compute_founder(BED6)
    chk(f2.sha == fp.sha == FOUNDER_SHA926 && bits_eq(f2.cell_B, fp.cell_B) && f2.emitted_step == fp.emitted_step == 0, "GS-4: founder patch not reproduced")
    # Gen 0: the 4 arms share the founder patch and the 12 U_48 22-edge wirings (no rb / md edge) and the germinated states
    ng = 0
    for s in TEST_SEEDS926
        w0 = gen0_set(BED6, s); L = [lin_of(rs, a, s) for a in ARMS]
        chk(all(w -> length(w) == INIT_EDGES && is_canonical(w) && in_u48(w) && wire_comp(w).n_md == 0 && wire_comp(w).k_rb == 0, w0) &&
            length(unique(w0)) >= 2, "GS-4: Gen 0 wires of $s")
        chk(all(r -> r.g0_wires == w0 && r.gen0_digest == gen0_digest_of(FOUNDER_SHA926, w0), L) && length(unique([r.gen0_digest for r in L])) == 1,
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
    return (death_a = (da, la, ca), death_b = (db, lb, cb), founder_sha = fp.sha, founder_frozen_match = fp.sha == FOUNDER_SHA926,
            founder_step = fp.emitted_step, gen0_seeds = ng, bank0_mut3 = [length(lin_of(rs, ARM_LIVE, s).gens[1].bank) for s in TEST_SEEDS926],
            engine_identity_steps = ei.steps, engine_identity_14_vs_12 = e14)
end

# GS-5: every evaluation and test seed (20): shift_stat(BED6, seed, 0..32) 33 distinct in 1..999, the g = 32 circular distance >= 16, t_depl_start
# in 100..200, shift_depl in 0..199, the drive equal to the formula, the overlap counts of g = 32 with g = 0..31 (= the prechecked 6 / 2 / 0);
# the donors: make_yoked_input takes (bed, seed, g, slot) only, every step read from a live donor, donor_idx <= T_GEN.
function gate_gs5()
    rows = []
    for s in vcat(collect(EVAL_SEEDS), collect(TEST_SEEDS926))
        shs = [shift_stat(BED6, s, g) for g in 0:REEVAL_GEN]
        chk(length(shs) == 33 && all(x -> 1 <= x <= 999, shs) && allunique(shs), "GS-5: $s shift_stat $(shs)")
        d = minimum(circ1000(shs[33], x) for x in shs[1:32])
        chk(d >= REEVAL_MIN_CIRC, "GS-5: $s re-evaluation phase at circular distance $d < $REEVAL_MIN_CIRC")
        ds = [t_depl_start(BED6, s, g) for g in 0:REEVAL_GEN]; dp = [shift_depl(BED6, s, g) for g in 0:REEVAL_GEN]
        chk(all(x -> DEPL_START_MIN <= x <= DEPL_START_MAX, ds) && all(x -> 0 <= x <= ENV_DEPL_PERIOD - 1, dp), "GS-5: $s depletion schedule")
        push!(rows, (seed = s, min_cd = d, ov_start = ds[33] in ds[1:32], ov_phase = dp[33] in dp[1:32],
                     ov_joint = (ds[33], dp[33]) in collect(zip(ds[1:32], dp[1:32]))))
    end
    for s in TEST_SEEDS926, g in (0, 3, REEVAL_GEN)
        t0 = t_depl_start(BED6, s, g); ss = shift_stat(BED6, s, g); sd = shift_depl(BED6, s, g); dt = drive_table(BED6, s, g)
        chk(all(t -> dt[t+1] == gen_drive(BED6, s, g, t) == (t < t0 ? AM.env_drive(:env_stat, t + ss) : t < t0 + BED6.depl_len ?
                AM.env_drive(:env_depl, t - t0 + sd) : AM.env_drive(:env_stat, t + ss)), 0:T_GEN-1), "GS-5: drive of ($s, $g)")
        chk(count(t -> phase_of(BED6, t0, t) == 2, 0:T_GEN-1) == BED6.depl_len, "GS-5: depletion length of ($s, $g)")
    end
    chk(all(t -> AM.env_drive(:env_stat, t) == AM.env_drive(:env_stat, t + ENV_STAT_PERIOD), 0:1999) &&
        all(t -> AM.env_drive(:env_depl, t) == AM.env_drive(:env_depl, t + ENV_DEPL_PERIOD), 0:1999), "GS-5: env periods 1000 / 200")
    o1 = count(r -> r.ov_start, rows); o2 = count(r -> r.ov_phase, rows); o3 = count(r -> r.ov_joint, rows); mcd = minimum(r.min_cd for r in rows)
    chk(length(rows) == 20 && mcd >= REEVAL_MIN_CIRC && (o1, o2, o3) == (PRECHECK_DSTART_OVERLAPS, PRECHECK_DPHASE_OVERLAPS, PRECHECK_JOINT_OVERLAPS),
        "GS-5: overlaps $o1 / $o2 / $o3 (prechecked 6 / 2 / 0), min circular distance $mcd")
    # donors
    m = only(methods(make_yoked_input))
    chk(m.sig == Tuple{typeof(make_yoked_input),BedCfg,Integer,Integer,Integer}, "GS-5: make_yoked_input signature $(m.sig)")
    D = smoke_batch().D
    chk(length(D) == length(TEST_SEEDS926) * length(batch_donor_gens(G_SMOKE)) * N_POP, "GS-5: $(length(D)) donor sequences")
    for (k, d) in D
        chk(d.origin == k && d.origin_arm == DONOR_ARM.name && 1 <= d.n_donors <= T_GEN && all(x -> 1 <= x <= d.n_donors, d.donor_at) &&
            issorted(d.donor_at) && d.donor_at[1] == 1 && d.donor_at[end] == d.n_donors, "GS-5: donor $(k)")
        check_donor(BED6, RunCfg("X", true, :yoked_donor, :normal, d), k...)
    end
    d1 = make_yoked_input(BED6, TS, 0, 1)
    chk(d1.digest == D[(TS, 0, 1)].digest, "GS-5: donor sequence not reproduced")
    chk(D[(TS, 0, 1)].digest != D[(TS, 0, 2)].digest && D[(TS, 0, 1)].digest != D[(TS, 1, 1)].digest, "GS-5: donor keys not distinct")
    # P1 (I-R r1): the donor rules come from the experiment's callbacks. BED6 and the GS-0 bed pass theirs; a bed differing only in
    # donor_body_flag_fn (always (0.0, true)) gives every donor flag true and a different digest, one differing only in donor_allow_div_fn
    # (always true) a different digest; the own-body rule body_flag_fn of the arms is untouched by either.
    b5 = gs0_bed()
    chk(BED6.donor_body_flag_fn === DONOR_BF926 && BED6.donor_allow_div_fn === DONOR_ALLOW926 && b5.donor_body_flag_fn === b5.body_flag_fn &&
        b5.donor_allow_div_fn(true, nothing, nothing) === false && b5.donor_allow_div_fn(false, nothing, nothing) === true, "GS-5: donor callbacks of BED6 / GS-0")
    alt(; kw...) = BedCfg((get(Dict{Symbol,Any}(kw), f, getfield(BED6, f)) for f in fieldnames(BedCfg))...)
    da = make_yoked_input(alt(; donor_body_flag_fn = (w, body) -> (0.0, true)), TS, 0, 1)
    db = make_yoked_input(alt(; donor_allow_div_fn = (bf_d, w, body) -> true), TS, 0, 1)
    chk(all(da.flags) && da.digest != d1.digest && db.digest != d1.digest && alt(; donor_allow_div_fn = (bf_d, w, body) -> true).body_flag_fn === bf926,
        "GS-5: the donor callbacks are not wired from the experiment ($(count(da.flags)) / $(da.digest == d1.digest) / $(db.digest == d1.digest))")
    return (lineages = length(rows), min_reeval_circ = mcd, depl_start_overlaps = "$o1/20", depl_phase_overlaps = "$o2/20", joint_overlaps = "$o3/20",
            per_seed_min_cd = [r.seed => r.min_cd for r in rows], donors = length(D), max_donors = maximum(d.n_donors for d in values(D)),
            mean_donors = sum(d.n_donors for d in values(D)) / length(D),
            donor_callbacks = (flag_always_true_digest_differs = da.digest != d1.digest, allow_always_true_digest_differs = db.digest != d1.digest))
end


# ================================================================ smoke batch (test seeds x 4 arms, G = 4, + the g = 3 re-evaluations), cached
const SMOKE_BATCH = Ref{Any}(nothing)
smoke_batch() = (SMOKE_BATCH[] === nothing && (SMOKE_BATCH[] = bed_batch(BED6, collect(TEST_SEEDS926), G_SMOKE)); SMOKE_BATCH[])

# ================================================================ GS-0 (spec §1 3, §4.3): the common bed under the S92-5 settings, bit for bit
# The key of a 929501 line of the S92-5 smoke output: the founder patch, the lineage line and the DIG line of each arm, DONOR (g, slot),
# REEVAL (condition); nothing for any other line.
function gs0_key(l::AbstractString, seed::Integer)
    startswith(l, "FOUNDER_PATCH: seed $seed ") && return ("FOUNDER",)
    m = match(r"^  (INTERO_[A-Z_]+) (\d+) ", l); (m !== nothing && parse(Int, m[2]) == seed) && return ("LIN", String(m[1]))
    m = match(r"^DIG (\S+) (\d+) ", l); (m !== nothing && parse(Int, m[2]) == seed) && return ("DIG", String(m[1]))
    m = match(r"^DONOR (\d+) (\d+) (\d+) ", l); (m !== nothing && parse(Int, m[1]) == seed) && return ("DONOR", parse(Int, m[2]), parse(Int, m[3]))
    m = match(r"^REEVAL (\d+) (\S+) ", l); (m !== nothing && parse(Int, m[1]) == seed) && return ("REEVAL", String(m[2]))
    return nothing
end
# key -> line; a duplicated key is an error
function gs0_index(lines, seed::Integer, what::AbstractString)
    d = Dict{Any,String}(); dup = Any[]
    for l in lines
        k = gs0_key(l, seed); k === nothing && continue
        haskey(d, k) ? push!(dup, k) : (d[k] = String(l))
    end
    isempty(dup) || error("GS-0: $what has duplicated keys $(dup[1:min(end, 5)])")
    return d
end
function gs0_first_diff(a::AbstractString, b::AbstractString)
    fa = split(a); fb = split(b)
    for i in 1:max(length(fa), length(fb))
        x = get(fa, i, "<none>"); y = get(fb, i, "<none>")
        x == y || return "field $i reference $(first(x, 70)) regenerated $(first(y, 70))"
    end
    return "whitespace"
end
# (1) GS0_S92_5_CFG = predictions.toml [gs0_s92_5_regression] item by item; (2) the reference smoke.out has its frozen SHA-256;
# (3) out/neg_controls.out: every required id (the 21 NC-E through s92_common and the 11 NC-I) REJECTED_AS_EXPECTED under the current
# 4-value script_sha256 line; (4) the common bed with GS0_S92_5_CFG on 929501 (G = 4) regenerates every keyed 929501 line of the
# reference (FOUNDER 1, the lineage and DIG lines of the 4 arms, 60 DONOR, 9 REEVAL with flip[...]): no key missing, none duplicated, no
# extra key, every line equal byte for byte; (5) the anchor values of the TOML block equal the regenerated fields.
function gate_gs0(; read_text = read_text_lab, read_ref = () -> read_text_lab(GS0_S92_5_CFG["reference_smoke_out"]),
                  read_nc = () -> readlines(BED_BOOT.nc_path))
    c = GS0_S92_5_CFG
    toml_match(TOML.parse(read_text(FROZEN926[1][1]))["gs0_s92_5_regression"], c, ".gs0_s92_5_regression") ||
        error("GS-0: [gs0_s92_5_regression] differs from GS0_S92_5_CFG")
    ref = read_ref(); rsha = bytes2hex(sha256(ref))
    rsha == c["reference_smoke_out_sha256"] || error("GS-0: SHA-256 of $(c["reference_smoke_out"]) is $rsha, frozen $(c["reference_smoke_out_sha256"])")
    st = nc_log_status(BED_BOOT, read_nc(); want_sha = script_sha_line())
    st.status === :OK || error("GS-0: out/neg_controls.out: $(st.msg)")
    b5 = gs0_bed(c); seed = c["seed"]
    (b5.tag == "S92-5" && b5.depl_len == 400 && b5.depl_start_min == 250 && b5.depl_start_span == 201 && b5.ps_base == 925000 &&
     b5.founder_seed == seed && b5.rc_all == vcat(RC_MAIN, [RC_NOMUTREF])) || error("GS-0: the S92-5 bed differs from GS0_S92_5_CFG")
    t = time()
    fp = founder_patch(b5)
    fp.sha == c["founder_patch_sha256"] || error("GS-0: FOUNDER_PATCH_$(seed) $(fp.sha) != $(c["founder_patch_sha256"])")
    sb = bed_batch(b5, [seed], c["g_smoke"])
    mine = vcat([founder_line(b5, fp)], [lineage_smoke_line(r) for r in sb.rs], batch_all_lines(sb))
    R = gs0_index(split(ref, '\n'), seed, "the reference smoke.out"); M = gs0_index(mine, seed, "the regenerated output")
    length(M) == length(mine) || error("GS-0: $(length(mine) - length(M)) regenerated lines have no key")
    cnt(d, k) = count(x -> x[1] == k, keys(d))
    na = c["required_arm_count"]
    for (k, n) in (("FOUNDER", 1), ("LIN", na), ("DIG", na), ("DONOR", c["required_donor_count"]), ("REEVAL", c["required_reeval_count"]))
        cnt(R, k) == n || error("GS-0: the reference has $(cnt(R, k)) $k lines of $seed, required $n")
        cnt(M, k) == n || error("GS-0: the regenerated output has $(cnt(M, k)) $k lines of $seed, required $n")
    end
    miss = setdiff(keys(R), keys(M)); extra = setdiff(keys(M), keys(R))
    (isempty(miss) && isempty(extra)) || error("GS-0: keys missing $(collect(miss)[1:min(end, 5)]) / extra $(collect(extra)[1:min(end, 5)])")
    for k in sort(collect(keys(R)); by = string)
        R[k] == M[k] || error("GS-0: $(k) differs from the reference: $(gs0_first_diff(R[k], M[k]))")
    end
    f(k) = split(M[k])
    chk(occursin("founder_patch_sha256 $(c["founder_patch_sha256"]) (frozen match)", M[("FOUNDER",)]), "GS-0: founder anchor")
    for (arm, key) in ((ARM_LIVE, "live_mut"), (ARM_OFF, "off_mut"), (ARM_YOKED, "yoked_mut"), (ARM_NOMUT, "live_nomut"))
        lin = f(("LIN", arm.name)); dg = f(("DIG", arm.name))
        (parse(Int, lin[3]) == c["arm_$(key)_cum"] && lin[end] == c["arm_$(key)_dig1"] && dg[4] == c["arm_$(key)_dig1"] &&
         dg[5] == c["arm_$(key)_dig2"] && dg[6] == c["env_digest"]) || error("GS-0: the anchors of $(arm.name) differ")
    end
    rv(cn) = f(("REEVAL", cn))
    l = rv(RC_LIVE.name)
    (l[4] == c["reeval_live_wires_sha"] && parse(Int, l[5]) == c["reeval_live_spores"] && l[9] == c["reeval_live_digest"] &&
     l[10] == c["reeval_live_env_digest"] && startswith(l[11], "flip[")) || error("GS-0: the REEVAL_LIVE anchors differ")
    for (cn, key) in ((RC_OFF.name, "off"), (RC_YOKED.name, "yoked"), (RC_FORCED.name, "forced_div"), (RC_MDRBOFF.name, "md_rb_off"),
                      (RC_DROPRB.name, "drop_rb"), (RC_DROPNON.name, "drop_nonrb"))
        rv(cn)[9] == c["reeval_$(key)_digest"] || error("GS-0: the $cn digest anchor differs")
    end
    n = rv(RC_NODIV.name)
    (parse(Int, n[5]) == c["reeval_no_div_spores"] && parse(Int, n[6]) == c["reeval_no_div_alive_steps"] && parse(Int, n[7]) == c["reeval_no_div_end_alive"] &&
     parse(Int, n[8]) == c["reeval_no_div_depl_end_alive"] && n[9] == c["reeval_no_div_digest"] && n[10] == c["reeval_no_div_env_digest"]) ||
        error("GS-0: the REEVAL_NO_DIV anchors differ")
    r = rv(RC_NOMUTREF.name)
    (r[4] == c["reeval_nomut_ref_wires_sha"] && parse(Int, r[5]) == c["reeval_nomut_ref_spores"] && r[9] == c["reeval_nomut_ref_digest"] &&
     r[10] == c["reeval_nomut_ref_env_digest"]) || error("GS-0: the REEVAL_NOMUT_REF anchors differ")
    return (reference_sha256 = rsha, nc_log = st.status, seed = seed, compared_lines = length(R),
            keys = (founder = cnt(R, "FOUNDER"), arms = cnt(R, "LIN"), dig = cnt(R, "DIG"), donors = cnt(R, "DONOR"), reevals = cnt(R, "REEVAL")),
            missing = 0, duplicated = 0, extra = 0, mismatched = 0, founder_sha = fp.sha, seconds = round(time() - t; digits = 1))
end


function gate_gs6()
    Threads.nthreads() >= 2 || error("GS-6: needs julia -t >= 2 (nthreads = $(Threads.nthreads()))")
    sb = smoke_batch()
    cmd = `$(Base.julia_cmd()) --project=$(LAB926) -t 1 $(@__FILE__) smoke_t1`
    cout = IOBuffer(); cerr = IOBuffer()
    pr = run(pipeline(ignorestatus(cmd); stdout = cout, stderr = cerr))
    txt = String(take!(cout))
    chk(pr.exitcode == 0, "GS-6: the -t 1 subprocess exit code $(pr.exitcode): $(first(String(take!(cerr)), 600))")
    ls = split(txt, '\n')
    for (pre, mine) in (("DONOR ", batch_donor_lines(sb.D)), ("DIG ", [dig_line(r) for r in sb.rs]), ("REEVAL ", batch_reeval_lines(sb)),
                        ("FLIP_STEP ", batch_flip_step_lines(sb)))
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
    est_steps = per_lg * 64 * G_GENS + per_rv * 160 + 16 * 33 * N_POP * T_GEN
    est_main = est_steps / rate12
    est_rep = (per_lg * 8 * G_GENS + per_rv * 20 + 2 * 33 * N_POP * T_GEN) / rate1
    return (lineage_runs = length(sb.rs), reevals = length(sb.rv), donors = length(sb.D), nthreads = Threads.nthreads(), living_steps = sb.steps,
            reeval_steps = sb.rsteps, donor_steps = sb.dsteps, wall_t12 = sb.wall, wall_t1 = t1, reeval_wall_t12 = sb.rwall, reeval_wall_t1 = rt1,
            donor_wall_t12 = sb.dwall, donor_wall_t1 = dt1, rate_t12 = rate12, rate_t1 = rate1, per_lineage_gen = per_lg, per_reeval = per_rv,
            est_steps = est_steps, est_main_s = est_main, est_rep_s = est_rep)
end

# ================================================================ GS-6 reuse contract (spec §4.3): out/smoke.fingerprint
const SMOKE_PATH926 = joinpath(OUT926, "smoke.out")
const FP_PATH926 = joinpath(OUT926, "smoke.fingerprint")
const GATE_IDS = ["GS-$k" for k in 0:7]
const SMOKE_PASS_LINE = "smoke: GS-0..GS-7: PASS"
const FP_KEYS = vcat(["julia_version", "os_arch", "nthreads", "project_toml_sha256", "manifest_toml_sha256"], ["script_sha256:$(f)" for f in SCRIPT_FIELDS],
                     ["predictions_toml_sha256", "spec_md_sha256"], ["sha256:$(p)" for (p, _) in UNCHANGED926], ["smoke_out_sha256"])
function fingerprint_env(; sha = filesha)
    d = Dict{String,String}("julia_version" => string(VERSION), "os_arch" => "$(Sys.MACHINE) $(Sys.KERNEL) $(Sys.ARCH)",
                            "nthreads" => string(Threads.nthreads()), "project_toml_sha256" => sha("Project.toml"),
                            "manifest_toml_sha256" => sha("Manifest.toml"), "predictions_toml_sha256" => sha(FROZEN926[1][1]),
                            "spec_md_sha256" => sha(FROZEN926[2][1]))
    for (f, p) in SCRIPTS926; d["script_sha256:$(f)"] = sha(p); end
    for (p, _) in UNCHANGED926; d["sha256:$(p)"] = sha(p); end
    return d
end
gs6_check(fp_txt, smoke_txt, now, smoke_sha; want_script = script_sha_line(), batch_lines = nothing) =
    gs6_reuse_check(fp_txt, smoke_txt, now, smoke_sha; fp_keys = FP_KEYS, fields = SCRIPT_FIELDS, gate_ids = GATE_IDS, pass_line = SMOKE_PASS_LINE,
                    want_script = want_script, batch_lines = batch_lines)
function gs6_reuse_decision(; sha = filesha, read_fp = () -> read(FP_PATH926, String), read_smoke = () -> read(SMOKE_PATH926, String),
                            batch = () -> batch_all_lines(smoke_batch()))
    try
        ftxt = read_fp(); stxt = read_smoke()
        return gs6_check(ftxt, stxt, fingerprint_env(; sha = sha), bytes2hex(sha256(stxt)); want_script = script_sha_line(; sha = sha), batch_lines = batch())
    catch e
        return (ok = false, reason = "out/smoke.fingerprint / out/smoke.out not read: $(emsg(e))")
    end
end
function gs6_reuse_or_run(; kw...)
    r = gs6_reuse_decision(; kw...)
    r.ok && return (reused = true, reason = r.reason)
    return (reused = false, refused = r.reason, rerun = gate_gs6())
end

# ================================================================ prechecks and the 6-way gate (spec §4.3 GS-7, §5.3)
smoke_gates() = (gs0 = gate_gs0(), gs1 = gate_gs1(), gs2 = gate_gs2(), gs3 = gate_gs3(), gs4 = gate_gs4(), gs5 = gate_gs5(), gs7 = gate_gs7(),
                 gs6 = gs6_reuse_or_run())
# E0's required checks of run, every file read inside try; never throws.
function run_prechecks(say; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha,
                       read_nc = () -> readlines(BED_BOOT.nc_path), read_common = () -> readlines(COMMON_SHA_PATH), gates = smoke_gates)
    fails = String[]; nc = :UNKNOWN
    try
        frozen92_6(; read_lines = read_lines, read_text = read_text, sha = sha); say("frozen92_6: OK")
    catch e
        push!(fails, "frozen92_6: $(emsg(e))")
    end
    try
        for (p, h) in UNCHANGED926
            (x = sha(p)) == h || error("SHA-256 of $p is $x, expected $h (unchanged reference)")
        end
        say("unchanged references: 12 SHA-256 OK (the runtime include closure)")
    catch e
        push!(fails, "unchanged references: $(emsg(e))")
    end
    try
        common_sha_check(; read_lines = read_common, sha = sha); say("out/common_sha.txt: the 4 script SHA-256 OK")
    catch e
        push!(fails, "out/common_sha.txt: $(emsg(e))")
    end
    try
        want = script_sha_line(; sha = sha)
        r = nc_log_status(BED_BOOT, read_nc(); want_sha = want); nc = r.status
        r.status === :OK ? say("neg_controls.out: $(r.msg)") : push!(fails, "neg_controls.out: $(r.msg)")
    catch e
        nc = :INVALID; push!(fails, "neg_controls.out: $(emsg(e))")
        x = bed_nc_stop_check(BED_BOOT; read_nc = read_nc)
        x.stop && (nc = :STOP_REDESIGN; push!(fails, "neg_controls.out: $(x.msg)"))
    end
    if isempty(fails)
        try
            g = gates(); say("smoke gates GS-0..GS-7: PASS $(g)")
        catch e
            push!(fails, "smoke gates: $(emsg(e))")
        end
    end
    isempty(fails) && return (ok = true, gate = "", fails = fails)
    gate = nc === :STOP_REDESIGN ? "STOP_REDESIGN" : "INVALID"
    try
        for f in fails; say("E0 required check failed: $f"); end
        say("E0: MISS; stage6_gate: $gate")
    catch
    end
    return (ok = false, gate = gate, fails = fails)
end
# The 6-way gate in its priority order (spec §5.3).
function stage6_gate(; nc_status::Symbol, e0::Bool, gen0_zero::Int, e2::NTuple{3,Int}, e3::NTuple{4,Int})
    nc_status === :STOP_REDESIGN && return (gate = "STOP_REDESIGN", partial_label = "", e3_missing = String[], e2_passed = String[])
    (nc_status === :OK && e0) || return (gate = "INVALID", partial_label = "", e3_missing = String[], e2_passed = String[])
    gen0_zero > E1_LE && return (gate = "HOLD_GEN0_COLLAPSE", partial_label = "", e3_missing = String[], e2_passed = String[])
    p2 = [w >= E2_WINS for w in e2]; p3 = [w >= E3_WINS for w in e3]
    e2p = ["E2a", "E2b", "E2c"][p2]
    all(p2) && all(p3) && return (gate = "STAGE6_INTERO_PASS", partial_label = "", e3_missing = String[], e2_passed = e2p)
    if all(p2)
        miss = ["E3a", "E3b", "E3c", "E3d"][.!p3]
        lab = (p3[1] && p3[2] && p3[3] && !p3[4]) ? PARTIAL_LABELS[1] : PARTIAL_LABELS[2]
        return (gate = "STAGE6_PARTIAL_HOLD", partial_label = lab, e3_missing = miss, e2_passed = e2p)
    end
    return (gate = "HOLD_NO_INTERO_GAIN", partial_label = "", e3_missing = String[], e2_passed = e2p)
end
gate_line(gt) = "stage6_gate: $(gt.gate)" * (isempty(gt.partial_label) ? "" : " partial_label=$(gt.partial_label) e3_missing=$(join(gt.e3_missing, ","))") *
                (gt.gate == "HOLD_NO_INTERO_GAIN" ? " e2_passed_components=$(isempty(gt.e2_passed) ? "none" : join(gt.e2_passed, ","))" : "")

# The consumed and reserved seeds of the repository (spec §1 / GS-7): S92-0..S92-5 (evaluation, margin, selection, test, child, spare)
# and the unused main-line seeds; S92-6's evaluation, margin, test and spare seeds intersect none of them nor each other.
const CONSUMED_SEEDS = vcat(collect(920001:920024), collect(929001:929004), collect(921001:921024), collect(921101:921148),
                            collect(929101:929104), collect(922001:922024), collect(929201:929204), collect(1422001:1422024),
                            collect(1429201:1429204), collect(923001:923024), collect(929301:929304), collect(924001:924024), collect(929401:929404),
                            collect(925001:925024), collect(929501:929508))
const UNUSED_MAIN_SEEDS = vcat(collect(1600:1617), collect(2860:2899))

function gate_gs7()
    good_sha = script_sha_line()
    flds = split(good_sha)
    chk(length(flds) == 5 && [split(x, '=')[1] for x in flds[2:end]] == SCRIPT_FIELDS && all(x -> length(split(x, '=')[2]) == 64, flds[2:end]),
        "GS-7: the script_sha256 line is not 'run= nc= common_bed= common_nc=' with 4 SHA-256 values: $good_sha")
    # the real out/neg_controls.out: exactly 1 script_sha256 line equal to the current 4 values, the 32 ids once each, all rejected
    rn = nc_log_status(BED_BOOT, readlines(BED_BOOT.nc_path); want_sha = good_sha)
    chk(rn.status === :OK, "GS-7: out/neg_controls.out: $(rn.msg)")
    good = ["# synthetic NC log (GS-7 only)"; good_sha; ["$id: REJECTED_AS_EXPECTED (gate=X, normal_control=PASS) :: synthetic" for id in NC_IDS926]]
    chk(nc_log_status(BED_BOOT, good; want_sha = good_sha).status === :OK, "GS-7: the synthetic valid NC log was rejected")
    stubgates() = (stub = true,)
    common_good = [l for l in readlines(COMMON_SHA_PATH)]
    function rec(; read_nc = () -> good, read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha, gates = stubgates,
                 read_common = () -> common_good)
        io = IOBuffer(); say(x...) = println(io, string(x...))
        pc = try
            run_prechecks(say; read_nc = read_nc, read_lines = read_lines, read_text = read_text, sha = sha, gates = gates, read_common = read_common)
        catch e
            error("GS-7: run_prechecks threw $(emsg(e))")
        end
        return (pc, String(take!(io)))
    end
    pc0, _ = rec(); chk(pc0.ok, "GS-7: the valid prechecks failed: $(pc0.fails)")
    i1 = findfirst(==(good_sha), good)
    wrong = "script_sha256 " * join(["$(f)=$(repeat('0', 64))" for f in SCRIPT_FIELDS], " ")
    old2 = "script_sha256 run=$(filesha(SCRIPTS926[1][2])) nc=$(filesha(SCRIPTS926[2][2]))"
    without(id) = [l for l in good if !startswith(l, id * ":")]
    line(id, st) = "$id: $st (gate=X, normal_control=PASS) :: synthetic"
    flip1(h) = (h[1] == '0' ? "1" : "0") * h[2:end]
    ptxt = read_text_lab(FROZEN926[1][1])
    jsh = only([h for (p, h) in UNCHANGED926 if p == "core/jsmath.jl"])
    chk(occursin(jsh, ptxt), "GS-7: [unchanged_refs] fixture")
    cbs = filesha(SCRIPTS926[3][2])
    cases = [
        ("NC log missing", (read_nc = () -> throw(SystemError("opening file $(BED_BOOT.nc_path)", 2)),)),
        ("NC log read I/O error", (read_nc = () -> throw(SystemError("opening file $(BED_BOOT.nc_path)", 13)),)),
        ("script_sha256 missing", (read_nc = () -> [good[1:i1-1]; good[i1+1:end]],)),
        ("script_sha256 duplicate", (read_nc = () -> [good[1:i1]; good_sha; good[i1+1:end]],)),
        ("script_sha256 extra", (read_nc = () -> [good; wrong],)),
        ("script_sha256 mismatch", (read_nc = () -> [good[1:i1-1]; wrong; good[i1+1:end]],)),
        ("script_sha256 with the 2 S92-5 fields only", (read_nc = () -> [good[1:i1-1]; old2; good[i1+1:end]],)),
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
        ("[gs0_s92_5_regression] 1 digit changed", (read_text = p -> replace(read_text_lab(p), "d2692fa777f4004a25bcdce754286068114abb12369bcd99574547bd112a365f" =>
                                                                             flip1("d2692fa777f4004a25bcdce754286068114abb12369bcd99574547bd112a365f")),)),
        ("spec SHA-256 mismatch", (sha = p -> p == FROZEN926[2][1] ? repeat('0', 64) : filesha(p),)),
        ("unchanged reference 1 digit (disk)", (sha = p -> p == "core/body_org.jl" ? flip1(filesha(p)) : filesha(p),)),
        ("unchanged reference I/O error", (sha = p -> p == UNCHANGED926[3][1] ? throw(SystemError("opening file $p", 5)) : filesha(p),)),
        ("out/common_sha.txt missing", (read_common = () -> throw(SystemError("opening file $(COMMON_SHA_PATH)", 2)),)),
        ("out/common_sha.txt 1 digit", (read_common = () -> [replace(l, cbs => flip1(cbs)) for l in common_good],)),
        ("s92_common 1 digit (disk)", (sha = p -> p == SCRIPTS926[3][2] ? flip1(filesha(p)) : filesha(p), read_nc = () -> good)),
        ("gate failure", (gates = () -> error("GS-2: synthetic gate failure"),)),
    ]
    for (tag, kw) in cases
        pc, txt = rec(; kw...)
        chk(!pc.ok && pc.gate == "INVALID" && occursin("E0: MISS", txt) && occursin("stage6_gate: INVALID", txt),
            "GS-7: case '$tag' not recorded as E0: MISS / stage6_gate: INVALID ($(pc.gate)): $txt")
    end
    # the TOML check alone rejects the 1-digit change of [unchanged_refs]
    chk(throws_prefix(() -> toml_check(replace(ptxt, jsh => flip1(jsh))), "predictions.toml .unchanged_refs"), "GS-7: [unchanged_refs] 1 digit not rejected by toml_check")
    acc = [without("NC-I6"); line("NC-I6", "ACCEPTED_UNEXPECTEDLY")]
    accm = [l for l in acc if !startswith(l, "NC-E2a:")]; push!(accm, "NC-E2a")
    accd = [acc; line("NC-E1c", "REJECTED_AS_EXPECTED")]
    uncio(p) = any(u -> u[1] == p, UNCHANGED926) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    refio(p) = p in [x[2] for x in SCRIPTS926] ? filesha(p) : throw(SystemError("opening file $p", 5))
    stops = (("NC accepted", (read_nc = () -> acc,)), ("NC accepted + freeze missing", (read_nc = () -> acc, read_lines = p -> throw(SystemError("x", 2)))),
             ("NC accepted + malformed line", (read_nc = () -> accm,)), ("NC accepted + duplicate id", (read_nc = () -> accd,)),
             ("NC accepted + unchanged reference I/O error", (read_nc = () -> acc, sha = uncio)),
             ("NC accepted + common_sha.txt missing", (read_nc = () -> acc, read_common = () -> throw(SystemError("x", 2)))),
             ("NC accepted + every reference unreadable", (read_nc = () -> acc, sha = refio, read_lines = p -> throw(SystemError("opening file $p", 5)),
                                                           read_text = p -> throw(SystemError("opening file $p", 5)))),
             ("NC accepted + script SHA read error (the shared SHA-only check)", (read_nc = () -> acc, sha = p -> throw(SystemError("opening file $p", 5)))))
    for (tag, kw) in stops
        pc, txt = rec(; kw...)
        chk(!pc.ok && pc.gate == "STOP_REDESIGN" && occursin("E0: MISS", txt) && occursin("stage6_gate: STOP_REDESIGN", txt),
            "GS-7: case '$tag' not recorded as STOP_REDESIGN: $txt")
    end
    # real CLI starts of isolated copies of the 4 scripts (run mode; the bootstrap guards stop before any evaluation, exit 0):
    # (i) the adapter missing: INVALID; (ii) the adapter corrupted: INVALID; (iii) + a confirmed NC acceptance under the current
    # script_sha256: STOP_REDESIGN; (iv) the same under a wrong script_sha256: INVALID; (v) out/s92_6.out unwritable: noted on stdout;
    # (vi) s92_common/spore_bed_common.jl missing (the last-resort guard): INVALID; (vii) the same + a confirmed NC acceptance: INVALID
    # (the 4-value line cannot be formed without the file)
    function isocli(; nc = nothing, outdir = false, adapter = :missing, common = true)
        d = mktempdir("/tmp"; cleanup = false)
        for (_, p) in SCRIPTS926
            q = joinpath(d, p); mkpath(dirname(q))
            (common || p != SCRIPTS926[3][2]) && cp(joinpath(LAB926, p), q)
        end
        src = joinpath(d, "experiments", "s92_6_intero_signal"); mkpath(joinpath(src, "out"))
        if adapter === :corrupt
            ad = joinpath(d, "experiments", "s91b_online_memory"); mkpath(ad)
            write(joinpath(ad, "adapter_aue_a_tabl_mem.jl"), "module Broken\n  this is not julia (\nend\n")
        end
        isfile(joinpath(d, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl")) == (adapter === :corrupt) || error("GS-7: isolated copy adapter state")
        nc === nothing || write(joinpath(src, "out", "neg_controls.out"), join(nc, "\n") * "\n")
        outdir && mkpath(joinpath(src, "out", "s92_6.out"))
        o = IOBuffer(); p = run(pipeline(ignorestatus(`$(Base.julia_cmd()) --project=$(LAB926) $(joinpath(src, "s92_6_run.jl")) run`); stdout = o, stderr = o))
        fo = joinpath(src, "out", "s92_6.out")
        return (code = p.exitcode, out = String(take!(o)), file = isfile(fo) ? read(fo, String) : "")
    end
    noeval(t) = !occursin("lineage runs", t) && !occursin("frozen92_6: OK", t) && !occursin("donor sequences", t)
    # the isolated copies are compared with the isolated script SHA (the same bytes as the 4 scripts here)
    for adapter in (:missing, :corrupt)
        c = isocli(; adapter = adapter)
        for (w, t) in (("stdout", c.out), ("out/s92_6.out", c.file))
            chk(occursin("E0: MISS", t) && occursin("stage6_gate: INVALID", t) && occursin("bootstrap:", t) && noeval(t),
                "GS-7: isolated CLI (adapter $adapter): $w lacks E0: MISS / stage6_gate: INVALID or shows an evaluation start: $t")
        end
        chk(c.code == 0, "GS-7: isolated CLI (adapter $adapter) exit code $(c.code)")
    end
    ci = isocli(; nc = acc)
    for (w, t) in (("stdout", ci.out), ("out/s92_6.out", ci.file))
        chk(occursin("E0: MISS", t) && occursin("stage6_gate: STOP_REDESIGN", t) && !occursin("stage6_gate: INVALID", t) && occursin("bootstrap:", t) &&
            occursin("NC-I6", t) && noeval(t), "GS-7: isolated CLI + NC accepted: $w lacks STOP_REDESIGN: $t")
    end
    cw = isocli(; nc = [l == good_sha ? wrong : l for l in acc])
    chk(cw.code == 0 && occursin("stage6_gate: INVALID", cw.out) && occursin("stage6_gate: INVALID", cw.file) && !occursin("STOP_REDESIGN", cw.out * cw.file),
        "GS-7: isolated CLI + NC accepted under a wrong script_sha256: $(cw.code) $(cw.out)")
    cf = isocli(; outdir = true)
    chk(cf.code == 0 && occursin("s92_6.out write failed", cf.out) && occursin("E0: MISS", cf.out) && occursin("stage6_gate: INVALID", cf.out) && cf.file == "",
        "GS-7: isolated CLI with an unwritable out/s92_6.out: $(cf.code) $(cf.out)")
    cm = isocli(; common = false)
    chk(cm.code == 0 && all(t -> occursin("E0: MISS", t) && occursin("stage6_gate: INVALID", t) && occursin("bootstrap: experiments/s92_common", t) && noeval(t),
                            (cm.out, cm.file)), "GS-7: isolated CLI without s92_common: $(cm.code) $(cm.out)")
    cma = isocli(; common = false, nc = acc)
    chk(cma.code == 0 && occursin("stage6_gate: INVALID", cma.file) && !occursin("STOP_REDESIGN", cma.out * cma.file),
        "GS-7: isolated CLI without s92_common + NC accepted: $(cma.code) $(cma.out)")
    chk(ci.code == 0, "GS-7: isolated CLI + NC accepted exit code $(ci.code)")
    # main_run under a reference I/O error: E0: MISS / INVALID written, no evaluation, no throw
    badsha(p) = any(u -> u[1] == p, UNCHANGED926) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    nogates = () -> error("GS-7: the gates must not be reached")
    tmp = tempname()
    mr = try; main_run(; outpath = tmp, echo = false, sha = badsha, gates = nogates); catch e; error("GS-7: main_run threw $(emsg(e))"); end
    txtr = read(tmp, String)
    chk(mr === false && !BED6.eval_allowed[] && occursin("E0: MISS", txtr) && occursin("stage6_gate: INVALID", txtr) && noeval(txtr), "GS-7: main_run under a reference I/O error: $mr, $txtr")
    tmp2 = tempname()
    m2 = try; main_run(; outpath = tmp2, echo = false, sha = badsha, read_nc = () -> acc, gates = nogates); catch e; error("GS-7: main_run threw $(emsg(e))"); end
    t2 = read(tmp2, String)
    chk(m2 === false && !BED6.eval_allowed[] && occursin("E0: MISS; stage6_gate: STOP_REDESIGN", t2), "GS-7: main_run reference I/O error + NC accepted: $m2, $t2")
    fb = IOBuffer(); dout = mktempdir("/tmp"; cleanup = false)
    m3 = try; main_run(; outpath = dout, echo = false, fallback = fb, sha = badsha, gates = nogates); catch e; error("GS-7: main_run threw on an unwritable out file: $(emsg(e))"); end
    t3 = String(take!(fb))
    chk(m3 === false && !BED6.eval_allowed[] && occursin("s92_6.out write failed", t3) && occursin("E0: MISS; stage6_gate: INVALID", t3),
        "GS-7: main_run with an unwritable out file: $m3, $t3")
    # check_seed: evaluation, margin, spare and the GS-0 seed refused outside run (lineages, donors, re-evaluations)
    chk(throws_prefix(() -> check_seed(BED6, 926001), "seed 926001") && throws_prefix(() -> run_lineage(BED6, 926002, ARM_LIVE; G = 1), "seed 926002") &&
        throws_prefix(() -> run_reeval(BED6, 926016, RC_LIVE, nothing), "seed 926016") && throws_prefix(() -> make_yoked_input(BED6, 926003, 0, 1), "seed 926003") &&
        throws_prefix(() -> check_seed(BED6, 926017), "seed 926017") && throws_prefix(() -> check_seed(BED6, 929605), "seed 929605") &&
        throws_prefix(() -> check_seed(BED6, GS0_SEED), "seed $(GS0_SEED)") && throws_prefix(() -> check_seed(gs0_bed(), 929502), "seed 929502"), "GS-7: check_seed")
    wa1 = with_eval_allowed(() -> BED6.eval_allowed[], BED6)
    wa2 = with_eval_allowed(BED6) do
        BED6.eval_allowed[] && return :early
        return :late
    end
    chk(wa1 === true && !BED6.eval_allowed[] && throws_prefix(() -> check_seed(BED6, 926001), "seed 926001"), "GS-7: with_eval_allowed normal exit")
    chk(wa2 === :early && !BED6.eval_allowed[] && throws_prefix(() -> check_seed(BED6, 926001), "seed 926001"), "GS-7: with_eval_allowed early return")
    chk(throws_prefix(() -> with_eval_allowed(() -> error("GS-7 synthetic throw"), BED6), "GS-7 synthetic throw") && !BED6.eval_allowed[] &&
        throws_prefix(() -> check_seed(BED6, 926001), "seed 926001"), "GS-7: with_eval_allowed throw")
    chk(throws_prefix(() -> with_eval_allowed(() -> check_seed(BED6, 926017), BED6), "seed 926017") &&
        throws_prefix(() -> with_eval_allowed(() -> check_seed(BED6, 929606), BED6), "seed 929606"), "GS-7: margin / spare refused even inside run")
    sets = [("evaluation", collect(EVAL_SEEDS)), ("margin", collect(MARGIN_SEEDS)), ("test", collect(TEST_SEEDS926)), ("spare", collect(SPARE_SEEDS926)),
            ("consumed S92-0..S92-5", CONSUMED_SEEDS), ("unused main", UNUSED_MAIN_SEEDS)]
    for i in eachindex(sets), j in i+1:length(sets)
        chk(isempty(intersect(sets[i][2], sets[j][2])), "GS-7: seeds $(sets[i][1]) and $(sets[j][1]) intersect")
    end
    chk(length(EVAL_SEEDS) == 16 && REP_SEEDS == [926001, 926002] && FOUNDER_SEED926 in TEST_SEEDS926 && GS0_SEED in CONSUMED_SEEDS, "GS-7: seed counts")
    chk(ratio(3, 0) === nothing && fmtv(nothing) == "NA" && fmtv(ratio(1, 4)) == "0.25" && throws_prefix(() -> fmtv(NaN), "NONFINITE") &&
        throws_prefix(() -> fmtv(Inf), "NONFINITE") && throws_prefix(() -> fsum([1.0, -Inf]), "NONFINITE"), "GS-7: NA / isfinite")
    chk(jaccard(EMPTY0, EMPTY0) == 1.0 && jaccard([(9, 9)], EMPTY0) == 0.0 && mean_run(Bool[]) === nothing && mean_run([true, true, false, true]) == 1.5,
        "GS-7: Jaccard of empty sets / mean ON run")
    # the phase-separation diagnosis (spec §5.1 3): NA on a zero denominator, exactly 0.15 is not low, the median flag
    ps = phase_sep_rows([(on = [5, 10, 0], den = [10, 10, 0]), (on = [0, 3, 0], den = [0, 4, 0]), (on = [2, 4, 1], den = [10, 10, 2]),
                         (on = [8, 9, 1], den = [10, 10, 1])])
    chk(ps.rows[1].diff == 0.5 && ps.rows[2].diff === nothing && ps.rows[3].diff == 0.2 && isapprox(ps.rows[4].diff, 0.1; atol = 1e-12) &&
        ps.low == 1 && ps.na == 1 && ps.median == 0.2 && !ps.insufficient && phase_sep_rows([(on = [0, 1, 0], den = [0, 1, 0])]).insufficient &&
        (e = phase_sep_rows([(on = [0, 3, 0], den = [20, 20, 0])]); e.rows[1].diff === 0.15 && e.rows[1].low === false && e.low == 0 && !e.insufficient),
        "GS-7: phase-separation diagnosis $(ps)")
    # P2 regression (I-R r1): supply 4/20, depletion 7/20 is exactly 3/20 (Float64 0.14999999999999997 < 0.15): not low, and 16 such seeds
    # are not insufficient; one step less (depletion 6/20, diff 1/10) is low and insufficient; the even median of 1/10 and 1/5 is exactly 3/20.
    r47 = (on = [4, 7, 0], den = [20, 20, 0]); r46 = (on = [4, 6, 0], den = [20, 20, 0])
    e47 = phase_sep_rows([r47]); e16 = phase_sep_rows(fill(r47, 16)); f16 = phase_sep_rows(fill(r46, 16))
    ev = phase_sep_rows([(on = [0, 2, 0], den = [20, 20, 0]), (on = [0, 4, 0], den = [20, 20, 0])])
    chk(PHASE_SEP_MIN_RAT == 3 // 20 && Float64(PHASE_SEP_MIN_RAT) === PHASE_SEP_MIN && e47.rows[1].diff === 7 / 20 - 4 / 20 && e47.rows[1].diff < PHASE_SEP_MIN &&
        e47.rows[1].diff_rat == 3 // 20 && e47.rows[1].low === false && e47.low == 0 && !e47.insufficient &&
        e16.median_rat == 3 // 20 && e16.low == 0 && e16.insufficient === false &&
        f16.rows[1].diff_rat == 1 // 10 && f16.rows[1].low === true && f16.low == 16 && f16.median_rat == 1 // 10 && f16.insufficient === true &&
        ev.median_rat == 3 // 20 && ev.low == 1 && ev.insufficient === false, "GS-7: P2 exact phase-separation regression $(e47) $(e16) $(f16) $(ev)")
    p2reg = (supply4_depl7 = (float_diff = e47.rows[1].diff, diff_rat = string(e47.rows[1].diff_rat), low_sep = e47.rows[1].low),
             all16_4_7 = (median_rat = string(e16.median_rat), low_sep_seed_count = e16.low, phase_sep_insufficient = e16.insufficient),
             all16_4_6 = (diff_rat = string(f16.rows[1].diff_rat), low_sep = f16.rows[1].low, low_sep_seed_count = f16.low,
                          phase_sep_insufficient = f16.insufficient),
             even_median_1_10_1_5 = (median_rat = string(ev.median_rat), phase_sep_insufficient = ev.insufficient))
    # the GS-6 reuse contract
    now = fingerprint_env()
    stxt = join(vcat(["$k PASS (synthetic)" for k in GATE_IDS], [script_sha_line(), SMOKE_PASS_LINE]), "\n") * "\n"
    ssha = bytes2hex(sha256(stxt))
    fgood = merge(now, Dict("smoke_out_sha256" => ssha))
    ftxt = fingerprint_text(fgood, FP_KEYS)
    chk(gs6_check(ftxt, stxt, now, ssha).ok, "GS-7: the legitimate fingerprint was refused: $(gs6_check(ftxt, stxt, now, ssha).reason)")
    fsh(t) = bytes2hex(sha256(t)); ftx(t) = fingerprint_text(merge(now, Dict("smoke_out_sha256" => fsh(t))), FP_KEYS)
    cbk = "script_sha256:common_bed"; cnk = "script_sha256:common_nc"
    now_cb = merge(now, Dict(cbk => flip1(now[cbk])))
    want_cb = script_line_of(now_cb, SCRIPT_FIELDS)
    refusals = [
        ("dependency core/jsmath.jl", gs6_check(ftxt, stxt, merge(now, Dict("sha256:core/jsmath.jl" => flip1(now["sha256:core/jsmath.jl"]))), ssha)),
        ("dependency core/body_org.jl", gs6_check(ftxt, stxt, merge(now, Dict("sha256:core/body_org.jl" => flip1(now["sha256:core/body_org.jl"]))), ssha)),
        ("dependency mem_core.jl", gs6_check(ftxt, stxt, merge(now, Dict("sha256:experiments/s90_l2l_trm/mem_core.jl" => flip1(now["sha256:experiments/s90_l2l_trm/mem_core.jl"]))), ssha)),
        ("stored dependency core/jsmath.jl", gs6_check(fingerprint_text(merge(fgood, Dict("sha256:core/jsmath.jl" => flip1(now["sha256:core/jsmath.jl"]))), FP_KEYS), stxt, now, ssha)),
        ("s92_common spore_bed_common.jl 1 digit (disk)", gs6_check(ftxt, stxt, now_cb, ssha; want_script = want_cb)),
        ("s92_common 1 digit, disk script line only", gs6_check(ftxt, stxt, now, ssha; want_script = want_cb)),
        ("stored s92_common nc_common.jl 1 digit", gs6_check(fingerprint_text(merge(fgood, Dict(cnk => flip1(now[cnk]))), FP_KEYS), stxt, now, ssha)),
        ("smoke_out_sha256", gs6_check(ftxt, stxt, now, flip1(ssha))),
        ("smoke.out changed", gs6_check(ftxt, stxt * "x\n", now, fsh(stxt * "x\n"))),
        ("nthreads", gs6_check(ftxt, stxt, merge(now, Dict("nthreads" => string(Threads.nthreads() + 1))), ssha)),
        ("stored nthreads", gs6_check(fingerprint_text(merge(fgood, Dict("nthreads" => "1")), FP_KEYS), stxt, merge(now, Dict("nthreads" => "12")), ssha)),
        ("run script", gs6_check(ftxt, stxt, merge(now, Dict("script_sha256:run" => flip1(now["script_sha256:run"]))), ssha)),
        ("manifest", gs6_check(ftxt, stxt, merge(now, Dict("manifest_toml_sha256" => flip1(now["manifest_toml_sha256"]))), ssha)),
        ("julia_version", gs6_check(ftxt, stxt, merge(now, Dict("julia_version" => "0.0.0")), ssha)),
        ("item missing", gs6_check(join([l for l in split(ftxt, '\n') if !startswith(l, "sha256:core/dc.jl=")], "\n"), stxt, now, ssha)),
        ("item extra", gs6_check(ftxt * "extra=1\n", stxt, now, ssha)),
        ("malformed", gs6_check(ftxt * "garbage\n", stxt, now, ssha)),
        ("no pass line", (t = replace(stxt, SMOKE_PASS_LINE * "\n" => ""); gs6_check(ftx(t), t, now, fsh(t)))),
        ("a FAIL line", (t = stxt * "GS-3 FAIL :: x\n"; gs6_check(ftx(t), t, now, fsh(t)))),
        ("GS-0 PASS line missing", (t = replace(stxt, "GS-0 PASS (synthetic)\n" => ""); gs6_check(ftx(t), t, now, fsh(t)))),
        ("script_sha256 line missing", (t = replace(stxt, script_sha_line() * "\n" => ""); gs6_check(ftx(t), t, now, fsh(t)))),
        ("batch line missing", gs6_check(ftxt, stxt, now, ssha; batch_lines = ["DIG INTERO_LIVE_MUT 929601 x y z"])),
    ]
    for (tag, r) in refusals
        chk(!r.ok, "GS-7: the GS-6 reuse was not refused under '$tag'")
    end
    # (S92-5 I-R lesson) the current script_sha256 line + a contradicting one (2 lines), smoke_out_sha256 matched to the altered smoke.out
    gl = script_sha_line(); chk(count(==(gl), split(stxt, '\n')) == 1, "GS-7: the synthetic smoke.out script_sha256 line")
    tdup = replace(stxt, gl * "\n" => gl * "\n" * want_cb * "\n")
    rdup = gs6_check(ftx(tdup), tdup, now, fsh(tdup))
    tdup2 = replace(stxt, gl * "\n" => gl * "\n" * gl * "\n")
    rdup2 = gs6_check(ftx(tdup2), tdup2, now, fsh(tdup2))
    chk(count(l -> startswith(l, "script_sha256"), split(tdup, '\n')) == 2 && !rdup.ok && occursin("2 script_sha256 lines", rdup.reason) &&
        !rdup2.ok && occursin("2 script_sha256 lines", rdup2.reason),
        "GS-7: a smoke.out with 2 script_sha256 lines was not refused: $(rdup.reason) / $(rdup2.reason)")
    nob = () -> String[]
    chk(gs6_reuse_decision(; read_fp = () -> ftxt, read_smoke = () -> stxt, batch = nob).ok == (fingerprint_env() == now) &&
        !gs6_reuse_decision(; read_fp = () -> throw(SystemError("opening file smoke.fingerprint", 2)), read_smoke = () -> stxt, batch = nob).ok &&
        !gs6_reuse_decision(; read_fp = () -> ftxt, read_smoke = () -> throw(SystemError("opening file smoke.out", 5)), batch = nob).ok &&
        !gs6_reuse_decision(; read_fp = () -> ftxt, read_smoke = () -> stxt, sha = p -> p == "core/body_org.jl" ? repeat('0', 64) : filesha(p), batch = nob).ok &&
        !gs6_reuse_decision(; read_fp = () -> ftxt, read_smoke = () -> stxt, sha = p -> p == SCRIPTS926[3][2] ? flip1(filesha(p)) : filesha(p), batch = nob).ok,
        "GS-7: the GS-6 reuse decision under missing / unreadable / changed files")
    # the 6-way gate in its priority order
    base = (nc_status = :OK, e0 = true, gen0_zero = 2, e2 = (12, 13, 14), e3 = (12, 12, 12, 12))
    g(; kw...) = stage6_gate(; merge(base, values(kw))...)
    chk(g(; nc_status = :STOP_REDESIGN, e0 = false, gen0_zero = 9).gate == "STOP_REDESIGN", "GS-7: gate priority 1")
    chk(g(; e0 = false, gen0_zero = 9).gate == "INVALID" && g(; nc_status = :INVALID, e0 = true).gate == "INVALID", "GS-7: gate priority 2")
    chk(g(; gen0_zero = 6).gate == "HOLD_GEN0_COLLAPSE" && g(; gen0_zero = 6, e2 = (0, 0, 0)).gate == "HOLD_GEN0_COLLAPSE", "GS-7: gate priority 3")
    chk(g().gate == "STAGE6_INTERO_PASS" && g(; gen0_zero = 5).gate == "STAGE6_INTERO_PASS", "GS-7: gate priority 4")
    p1 = g(; e3 = (12, 12, 12, 11)); p2 = g(; e3 = (11, 12, 12, 12)); p3 = g(; e3 = (12, 0, 12, 0))
    chk(p1.gate == "STAGE6_PARTIAL_HOLD" && p1.partial_label == "COUPLED_UNSEPARATED" && p1.e3_missing == ["E3d"] &&
        p2.partial_label == "E3_INCOMPLETE" && p2.e3_missing == ["E3a"] && p3.partial_label == "E3_INCOMPLETE" && p3.e3_missing == ["E3b", "E3d"] &&
        occursin("e3_missing=E3d", gate_line(p1)), "GS-7: gate priority 5 / partial_label / e3_missing")
    h = g(; e2 = (12, 11, 13), e3 = (0, 0, 0, 0)); h0 = g(; e2 = (0, 0, 0))
    chk(h.gate == "HOLD_NO_INTERO_GAIN" && h.e2_passed == ["E2a", "E2c"] && occursin("e2_passed_components=E2a,E2c", gate_line(h)) &&
        occursin("e2_passed_components=none", gate_line(h0)), "GS-7: gate priority 6 / e2_passed_components")
    return (invalid_cases = length(cases) + 1, stop_redesign_cases = length(stops) + 1, cli_exit = (ci.code, cw.code, cf.code, cm.code, cma.code),
            write_fail_cases = 2, gs6_reuse_refusals = length(refusals) + 2, gate_cases = 11, nc_log = rn.status,
            gs6_two_script_sha_lines = (refused = !rdup.ok && !rdup2.ok, reason = rdup.reason), p2_phase_sep_exact = p2reg)
end


# ================================================================ metrics and the summary (spec §5.1)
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
        d = D[(s, g, slot)]; t0 = t_depl_start(BED6, s, g)
        for t in 0:T_GEN-1
            p = phase_of(BED6, t0, t)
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
# The phase separation of the LIVE body flag (spec §5.1 3) from per-seed (on, den) by phase: ON rates (NA on a zero denominator), the
# per-seed diff = ON_depl - ON_supply (NA if either is NA), low = diff < 0.15 (exactly 0.15 is not low), the median of the valid diffs,
# the low / NA seed counts, the pooled rates and diff; insufficient = no valid seed or median < 0.15. The flags are decided exactly:
# diff_rat = on_depl // n_depl - on_supply // n_supply in Rational{Int128} from the integer counts, low = diff_rat < 3 // 20, the median
# of the valid diff_rat exact (odd: the middle one; even: the mean of the two middle ones), insufficient = none valid or median_rat < 3 // 20;
# the Float64 diff / median are for display only (4/20 vs 7/20 is 0.14999999999999997 in Float64, exactly 3/20 here).
function median_rat(v)
    isempty(v) && return nothing
    s = sort(v); n = length(s); m = n ÷ 2
    return isodd(n) ? s[m+1] : (s[m] + s[m+1]) // 2
end
function phase_sep_rows(rr)
    rows = []
    for x in rr
        on = [ratio(x.on[p], x.den[p]) for p in 1:3]
        d = (on[1] === nothing || on[2] === nothing) ? nothing : on[2] - on[1]
        dr = d === nothing ? nothing : Int128(x.on[2]) // Int128(x.den[2]) - Int128(x.on[1]) // Int128(x.den[1])
        push!(rows, (on = on, den = x.den, diff = d, diff_rat = dr, low = dr === nothing ? false : dr < PHASE_SEP_MIN_RAT))
    end
    mr = median_rat([r.diff_rat for r in rows if r.diff_rat !== nothing])
    med = mr === nothing ? nothing : Float64(mr)
    pon = sum((x.on for x in rr); init = [0, 0, 0]); pden = sum((x.den for x in rr); init = [0, 0, 0])
    po = [ratio(pon[p], pden[p]) for p in 1:3]
    pd = (po[1] === nothing || po[2] === nothing) ? nothing : po[2] - po[1]
    return (rows = rows, median = med, median_rat = mr, low = count(r -> r.low, rows), na = count(r -> r.diff === nothing, rows), pooled_on = po,
            pooled_diff = pd, insufficient = mr === nothing || mr < PHASE_SEP_MIN_RAT)
end
# REEVAL_TIME_GATE (spec §3.3 10, descriptive, outside the gate): LIVE vs TIME_GATE wins (both executed, LIVE strictly more paid spores),
# the median difference, and the gain ratio (median(LIVE) - median(FORCED_DIV)) / (median(TIME_GATE) - median(FORCED_DIV)) (NA when the
# denominator <= 0). Medians over every seed (a missing W_live_final counts 0 paid spores, as in the E3 differences).
function time_gate_lines(RV, seeds)
    pl = [RV[(s, RC_LIVE.name)][2] for s in seeds]; pt = [RV[(s, RC_TIMEGATE.name)][2] for s in seeds]; pf = [RV[(s, RC_FORCED.name)][2] for s in seeds]
    dl = [x.paid_spores - y.paid_spores for (x, y) in zip(pl, pt)]
    w = count(k -> !pl[k].missing_source && !pt[k].missing_source && dl[k] > 0, eachindex(dl))
    ml = quant([x.paid_spores for x in pl], 0.5); mt = quant([x.paid_spores for x in pt], 0.5); mf = quant([x.paid_spores for x in pf], 0.5)
    den = (mt === nothing || mf === nothing) ? nothing : mt - mf
    gr = (den === nothing || den <= 0) ? nothing : (ml - mf) / den
    ls = ["REEVAL_TIME_GATE (descriptive, outside the gate; allow_div = false on steps $(TIME_GATE_START)..$(TIME_GATE_END) only; steps $(DEPL_OVERLAP[1])..$(DEPL_OVERLAP[2]) are depleted under every schedule):",
          "  REEVAL_LIVE - REEVAL_TIME_GATE: Δ $(dl) wins=$w/$(length(seeds)) median=$(fmtv(quant(dl, 0.5)))",
          "  paid total LIVE=$(sum(x.paid_spores for x in pl)) TIME_GATE=$(sum(x.paid_spores for x in pt)) FORCED_DIV=$(sum(x.paid_spores for x in pf)); " *
          "depl_end_alive total TIME_GATE=$(sum(x.depl_alive for x in pt)) alive_1000 total TIME_GATE=$(sum(x.alive_end for x in pt))",
          "  median paid LIVE=$(fmtv(ml)) FORCED_DIV=$(fmtv(mf)) TIME_GATE=$(fmtv(mt)); gain ratio (median(LIVE) - median(FORCED_DIV)) / (median(TIME_GATE) - median(FORCED_DIV)) = $(fmtv(gr))"]
    return (lines = ls, wins = w, gain_ratio = gr)
end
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
    for (tag, c) in ((:E3a, RC_OFF), (:E3b, RC_YOKED), (:E3c, RC_FORCED), (:E3d, RC_MDRBOFF), (:DROP_RB, RC_DROPRB), (:DROP_NONRB, RC_DROPNON), (:NO_DIV, RC_NODIV), (:TIME_GATE, RC_TIMEGATE))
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
    for l in reeval_ledger_lines(BED6, [(c.name, RV[(s, c.name)][2]) for s in seeds for c in BED6.rc_all]).lines; say(l); end
    say("\n# per seed re-evaluation (condition: paid / depl_end_alive / alive_1000 / alive_steps)")
    for s in seeds
        say("  $s " * join(["$(c.name)=$(RV[(s, c.name)][2].paid_spores)/$(RV[(s, c.name)][2].depl_alive)/$(RV[(s, c.name)][2].alive_end)/$(RV[(s, c.name)][2].alive_steps)" for c in BED6.rc_all], " "))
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
    tgr = time_gate_lines(RV, seeds)
    for l in tgr.lines; say(l); end
    say("\n# phase separation of mean_A_pre < $(THETA_A) (spec §5.1 3; INTERO_LIVE_MUT, g = 0..$(G - 1), every slot, step heads with a non-empty body)")
    psd = phase_sep_rows([real_reads([R[(ARM_LIVE.name, s)]]) for s in seeds])
    for (s, r) in zip(seeds, psd.rows)
        say("  $s ON[supply=$(fmtv(r.on[1])),depl=$(fmtv(r.on[2])),recov=$(fmtv(r.on[3]))] (head steps $(r.den)) diff=$(fmtv(r.diff)) " *
            "diff_rat=$(r.diff_rat === nothing ? "NA" : string(r.diff_rat)) low_sep=$(r.diff === nothing ? "NA" : r.low)")
    end
    say("median_phase_sep_diff=$(fmtv(psd.median)) median_phase_sep_diff_rat=$(psd.median_rat === nothing ? "NA" : string(psd.median_rat)) low_sep_seed_count=$(psd.low)/$(length(seeds)) (NA seeds $(psd.na)) " *
        "pooled ON[supply=$(fmtv(psd.pooled_on[1])),depl=$(fmtv(psd.pooled_on[2])),recov=$(fmtv(psd.pooled_on[3]))] pooled_phase_sep_diff=$(fmtv(psd.pooled_diff)) " *
        "phase_sep_insufficient=$(psd.insufficient)")
    psd.insufficient && say("phase_sep_insufficient: sufficient phase separation was not obtained on the new evaluation seeds " *
                            "(median_phase_sep_diff $(fmtv(psd.median)) < $(PHASE_SEP_MIN) or no valid seed)")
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
    return (gen0_zero = gen0_zero, e2 = (out[:E2a].wins, out[:E2b].wins, out[:E2c].wins), e3 = (out[:E3a].wins, out[:E3b].wins, out[:E3c].wins, out[:E3d].wins), p = out,
            phase_sep = psd, time_gate = tgr)
end


# ================================================================ run (spec §4-§5)
# Gen 0 of a seed: the 4 arms share the wirings, the digest and the germinated states; the MUT 3 arms share bank_0 (but the owner),
# the selection and the g = 1 germinated states.
function gen0_ok(R, s)
    L = [R[(a.name, s)] for a in ARMS]; M = [R[(a.name, s)] for a in MUT3]; w0 = gen0_set(BED6, s)
    ok = all(r -> r.g0_wires == w0 && r.gen0_digest == gen0_digest_of(FOUNDER_SHA926, w0) && r.gens[1].idig == L[1].gens[1].idig, L) &&
         all(w -> in_u48(w) && length(w) == INIT_EDGES, w0)
    for r in M[2:end]
        ok &= r.gens[1].nbank == M[1].gens[1].nbank && r.gens[1].sel == M[1].gens[1].sel &&
              [(b.parent_slot, b.charged_cost, b.billed, b.op) for b in r.gens[1].blite] == [(b.parent_slot, b.charged_cost, b.billed, b.op) for b in M[1].gens[1].blite] &&
              (r.G < 2 || r.gens[2].idig == M[1].gens[2].idig)
    end
    return ok
end
const PROGRESS_LOCK = ReentrantLock()
function main_run(; outpath::AbstractString = joinpath(OUT926, "s92_6.out"), echo::Bool = true, fallback::IO = stdout, pckw...)
    io = IOBuffer()
    say(x...) = (s = string(x...); echo && (println(s); flush(stdout)); println(io, s))
    t0 = time()
    say("S92-6 run (spec r2). phenomenal_claim = :not_certified; nthreads $(Threads.nthreads())")
    pc = run_prechecks(say; pckw...)
    if !pc.ok
        bed_write_out(BED_BOOT, outpath, String(take!(io)); io = fallback); return false
    end
    fp = founder_patch(BED6)
    say(founder_line(BED6, fp))
    fail(msg) = (say(msg); bed_write_out(BED_BOOT, outpath, String(take!(io)); io = fallback); false)
    return with_eval_allowed(BED6) do
    seeds = collect(EVAL_SEEDS)
    # phase 1: the donor sequences (16 seeds x g = 0..32 x 12 slots)
    tp = time()
    say("donor sequences (16 seeds x 33 generations x 12 slots, donors divide under !(mean_A_pre < $(THETA_A))) started")
    D = try; make_donors(BED6, seeds, 0:REEVAL_GEN); catch e; return fail("donor generation failed: $(emsg(e))\nE0: MISS (donor sequences); stage6_gate: INVALID"); end
    t_don = time() - tp
    say(@sprintf("donor sequences done: %d (%.1f s)", length(D), t_don))
    # phase 2: 64 lineage runs
    tp = time(); ndone = Threads.Atomic{Int}(0)
    one(j, DD; progress = false) = try
        r = lin_job(BED6, j, DD; G = G_GENS, keep_bank = false); r.finite || error("NONFINITE: a non-finite value in $(j[1].name) $(j[2])")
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
    res = [o[2] for o in tmap_try(j -> one(j, D; progress = true), jobs)]
    t_lin = time() - tp
    say(@sprintf("threaded lineage runs done (%.1f s)", t_lin))
    nvalid = count(x -> x.valid, res)
    say("\n# E0 checks")
    for (j, x) in zip(jobs, res); x.valid || say("  invalid: $(j[1].name) $(j[2]) :: $(x.msg)"); end
    nvalid < 64 && return fail("lineage runs valid & finite & ledger $(nvalid)/64\nE0: MISS (invalid lineage runs); E1-E3d not computed; stage6_gate: INVALID")
    R = Dict((x.r.arm, x.r.seed) => x.r for x in res)
    # phase 3: 160 re-evaluations (16 x 8 main + 16 NOMUT_REF + 16 TIME_GATE)
    tp = time()
    rjobs = reeval_job_list(BED6, R, seeds)
    length(rjobs) == 160 || error("run: $(length(rjobs)) re-evaluation jobs")
    rone(j, DD) = try
        x = reeval_run(BED6, j, DD); x.finite || error("NONFINITE: re-evaluation $(j[1]) $(j[2])")
        reeval_ledger_ok(x) || error("LEDGER: re-evaluation $(j[1]) $(j[2]) ext_capital $(x.ext_capital) != $(x.germinated) x $(CHILD_RESERVOIR)")
        (valid = true, x = x, msg = "")
    catch e
        (valid = false, x = nothing, msg = emsg(e))
    end
    say("160 re-evaluations (16 x {8 main conditions + REEVAL_NOMUT_REF + REEVAL_TIME_GATE}; g = 32, NOMUT, N_REEVAL = $N_REEVAL) started")
    rres = [o[2] for o in tmap_try(j -> rone(j, D), rjobs)]
    t_rv = time() - tp
    say(@sprintf("threaded re-evaluations done (%.1f s)", t_rv))
    for (j, x) in zip(rjobs, rres); x.valid || say("  invalid re-evaluation: $(j[1]) $(j[2]) :: $(x.msg)"); end
    nrv = count(x -> x.valid, rres)
    nrv_main = count(k -> rres[k].valid && !(rjobs[k][2] in (RC_NOMUTREF.name, RC_TIMEGATE.name)), eachindex(rjobs))
    nrv_ref = count(k -> rres[k].valid && rjobs[k][2] == RC_NOMUTREF.name, eachindex(rjobs))
    nrv_tg = count(k -> rres[k].valid && rjobs[k][2] == RC_TIMEGATE.name, eachindex(rjobs))
    # phase 4: the representative determinism audit (926001, 926002): donors, 8 lineages and 20 re-evaluations, single thread, reverse order
    tp = time()
    Dr = try; make_donors(BED6, REP_SEEDS, 0:REEVAL_GEN; threaded = false, reverse_order = true); catch e; nothing; end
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
        rrj = reeval_job_list(BED6, Rr, REP_SEEDS)
        rrx = reverse([rone(j, Dr) for j in reverse(rrj)])
        ridx = Dict((j[1], j[2]) => k for (k, j) in enumerate(rjobs))
        nrdet = count(k -> (j = rrj[k]; o = ridx[(j[1], j[2])]; rres[o].valid && rrx[k].valid && rjobs[o][3] == j[3] &&
                            reeval_line(j[1], j[2], j[3], rrx[k].x) == reeval_line(rjobs[o][1], rjobs[o][2], rjobs[o][3], rres[o].x)), eachindex(rrj))
        length(rrj) == 20 || (nrdet = 0)
    end
    t_det = time() - tp
    say(@sprintf("single-thread reverse-order rerun of the 20 representative re-evaluations (16 main + 2 NOMUT_REF + 2 TIME_GATE): %d/20 (audit %.1f s)", nrdet, t_det))
    g0ok = count(s -> gen0_ok(R, s), seeds)
    nled = count(x -> ledger_ok(x.r), res)
    rl = reeval_ledger_lines(BED6, [(j[2], x.x) for (j, x) in zip(rjobs, rres) if x.valid])
    say("lineage runs valid & finite $(nvalid)/64; external capital ledger $(nled)/64; Gen 0 4-arm match + MUT 3-arm bank_0 / g = 1 match $(g0ok)/16; " *
        "re-evaluations valid & finite & ledger $(nrv)/160 (main $(nrv_main)/128, NOMUT_REF $(nrv_ref)/16, TIME_GATE $(nrv_tg)/16; executed $(rl.tot.exec), " *
        "missing $(rl.tot.miss), total germinated $(rl.tot.germ), total ext_capital $(fmtv(rl.tot.ext)) = $(rl.tot.germ) x $(CHILD_RESERVOIR): " *
        "$(rl.tot.ext === rl.tot.germ * CHILD_RESERVOIR), ledger_ok $(rl.tot.ok)/$(rl.tot.n)); " *
        "determinism (threaded vs single-thread reverse) lineages $(ndet)/8, re-evaluations $(nrdet)/20; donors $(ndon)/$(2 * 33 * N_POP) (descriptive)")
    for l in rl.lines; say(l); end
    e0 = nvalid == 64 && nled == 64 && g0ok == 16 && nrv == 160 && nrv_main == 128 && nrv_ref == 16 && nrv_tg == 16 && ndet == 8 && nrdet == 20 &&
         rl.tot.ext === rl.tot.germ * CHILD_RESERVOIR && rl.tot.ok == rl.tot.n
    nrv < 160 && return fail("E0: MISS (invalid re-evaluations); E1-E3d not computed; stage6_gate: INVALID")
    RV = Dict((j[1], j[2]) => (j[3], x.x) for (j, x) in zip(rjobs, rres))
    sm = try
        summarize(say, R, RV, D, seeds, G_GENS, LATE_START_GEN)
    catch e
        return fail("summary failed: $(emsg(e))\nE0: MISS (non-finite or undecidable output); stage6_gate: INVALID")
    end
    p = sm.p
    e1 = sm.gen0_zero <= E1_LE
    hit(b) = b ? "HIT" : "MISS"
    lr(x) = x.late_reversal ? " LATE_REVERSAL (median Δ_cum $(fmtv(x.med_cum)) <= 0)" : ""
    say("\n# predictions (frozen r2)")
    say("E0: $(hit(e0)) (GS-0..GS-7 PASS, 32 NC rejected, lineage runs $(nvalid)/64 valid & finite, ledger $(nled)/64, Gen 0 match $(g0ok)/16, " *
        "re-evaluations $(nrv)/160 [main $(nrv_main)/128 + NOMUT_REF $(nrv_ref)/16 + TIME_GATE $(nrv_tg)/16], representative determinism $(ndet)/8 [8/64] + $(nrdet)/20 [20/160])")
    say("E1: $(hit(e1)) (INTERO_LIVE_MUT Gen 0 zero-spore lineages $(sm.gen0_zero)/16 <= $E1_LE)")
    for (t, nm) in ((:E2a, ARM_OFF), (:E2b, ARM_YOKED), (:E2c, ARM_NOMUT))
        say("$t: $(hit(p[t].wins >= E2_WINS)) (INTERO_LIVE_MUT > $(nm.name) late_spores g=$(LATE_START_GEN)..$(G_GENS - 1) wins $(p[t].wins)/16 >= $E2_WINS; " *
            "Holm $(HOLM_WINS)/16 $(p[t].wins >= HOLM_WINS ? "met" : "not met")$(lr(p[t])))")
    end
    for (t, c) in ((:E3a, RC_OFF), (:E3b, RC_YOKED), (:E3c, RC_FORCED), (:E3d, RC_MDRBOFF))
        say("$t: $(hit(p[t].wins >= E3_WINS)) (REEVAL_LIVE > $(c.name) wins $(p[t].wins)/16 >= $E3_WINS)")
    end
    gt = stage6_gate(; nc_status = :OK, e0 = e0, gen0_zero = sm.gen0_zero, e2 = sm.e2, e3 = sm.e3)
    say(gate_line(gt))
    say("phase_sep_insufficient=$(sm.phase_sep.insufficient) median_phase_sep_diff=$(fmtv(sm.phase_sep.median)) low_sep_seed_count=$(sm.phase_sep.low)/16 " *
        "pooled_phase_sep_diff=$(fmtv(sm.phase_sep.pooled_diff)) (diagnosis, outside the gate)")
    say("zero_cost_spores (all lineage runs): $(sum(R[k].zero_cost for k in keys(R)))")
    say("\n# donor digests (DONOR seed g slot n_donors digest)")
    for k in sort(collect(keys(D))); say(donor_line(D[k])); end
    say("\n# lineage digests (arm seed digest records_digest gen0_digest)")
    for (j, x) in zip(jobs, res); say("$(j[1].name) $(j[2]) $(x.r.digest) $(x.r.records_digest) $(x.r.gen0_digest)"); end
    say("\n# re-evaluation lines (REEVAL seed condition wires_sha256 paid alive_steps alive_1000 depl_end_alive digest div_digest " *
        "[flip heads md(t+1)_diff md(t+1..t+3)_diff md_base md_flip div(t+1..t+3)_base div(t+1..t+3)_flip div(t+1)_base div(t+1)_flip])")
    for (j, x) in zip(rjobs, rres); say(reeval_line(j[1], j[2], j[3], x.x)); end
    say("\n# 1-bit rb flip per representative head (REEVAL_LIVE; FLIP_STEP seed slot t md_t1 base/flip d_md_t1 md_t1_3 base/flip d_md_t1_3 " *
        "div_t1 base/flip d_div_t1 div_t1_3 base/flip d_div_t1_3)")
    for (j, x) in zip(rjobs, rres); for l in flip_step_lines(x.x); say(l); end; end
    say(@sprintf("phase times: donors %.1f s, lineage runs %.1f s, re-evaluations %.1f s, determinism audit %.1f s, total %.1f s (nthreads %d)",
                 t_don, t_lin, t_rv, t_det, time() - t0, Threads.nthreads()))
    bed_write_out(BED_BOOT, outpath, String(take!(io)); io = fallback)
    return true
    end
end

function main_smoke()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    frozen92_6()
    common_sha_check()
    say("S92-6 smoke (spec r2, test seeds 929601..929604 only, G = $G_SMOKE, T_GEN = $T_GEN, N_POP = $N_POP, re-evaluation of g_final = $(G_SMOKE - 1) at g = 32; " *
        "GS-0 on the consumed S92-5 test seed $(GS0_SEED) under GS0_S92_5_CFG). phenomenal_claim = :not_certified")
    say("frozen92_6: OK (freeze-s92-6.txt 2 lines, 2 frozen + 12 unchanged SHA-256, every predictions.toml field incl. [unchanged_refs] and [gs0_s92_5_regression]); " *
        "out/common_sha.txt: the 4 script SHA-256 OK")
    t = time()
    failed = String[]; res = Dict{String,Any}()
    function gate!(name, f)
        t1 = time()
        try
            x = f(); res[name] = x; say("$name PASS $(x) ($(@sprintf("%.1f", time() - t1)) s)")
        catch e
            push!(failed, name); say("$name FAIL :: $(emsg(e))")
        end
    end
    # GS-0 first: a mismatch stops the smoke at once (the common bed is not adopted)
    gate!("GS-0", gate_gs0)
    if !isempty(failed)
        say(script_sha_line())
        say("smoke: FAIL $(failed) (stopped after GS-0)")
        write(SMOKE_PATH926, take!(io))
        error("smoke failed: GS-0")
    end
    fp = founder_patch(BED6)
    say(founder_line(BED6, fp))
    sb = smoke_batch()
    say(@sprintf("smoke batch: %d donor sequences (%.1f s); %d lineage runs, %d living individual steps, %.1f s; %d re-evaluations, %d steps, %.1f s (nthreads %d)",
                 length(sb.D), sb.dwall, length(sb.rs), sb.steps, sb.wall, length(sb.rv), sb.rsteps, sb.rwall, sb.nthreads))
    for (name, f) in (("GS-1", gate_gs1), ("GS-2", gate_gs2), ("GS-3", gate_gs3), ("GS-4", gate_gs4), ("GS-5", gate_gs5), ("GS-6", gate_gs6), ("GS-7", gate_gs7))
        gate!(name, f)
    end
    say("smoke lineages (arm seed cum_spores zero_cost spores_g N_g bank_g extinct_at steps digest):")
    for r in sb.rs; say(lineage_smoke_line(r)); end
    for l in batch_all_lines(sb); say(l); end
    say("# 1-bit rb flip per representative head (REEVAL_LIVE; FLIP_STEP seed slot t md_t1 base/flip d_md_t1 md_t1_3 base/flip d_md_t1_3 " *
        "div_t1 base/flip d_div_t1 div_t1_3 base/flip d_div_t1_3)")
    for l in batch_flip_step_lines(sb); say(l); end
    if haskey(res, "GS-6")
        x = res["GS-6"]
        say(@sprintf("speed: -t %d %.0f individual steps/s; -t 1 %.0f individual steps/s (lineages %.1f / %.1f s, re-evaluations %.1f / %.1f s, donors %.1f / %.1f s)",
                     x.nthreads, x.rate_t12, x.rate_t1, x.wall_t12, x.wall_t1, x.reeval_wall_t12, x.reeval_wall_t1, x.donor_wall_t12, x.donor_wall_t1))
        say(@sprintf("estimate for run: %.0f living steps per lineage-generation (smoke G = %d), %.0f per re-evaluation; 64 runs x G = %d + 160 re-evaluations + 16 x 33 x 12 donor sequences -> %.3g steps; threaded %.0f s + representative single-thread audit (2 seeds: donors, 8 lineages, 20 re-evaluations) %.0f s = %.0f s (%.1f min) + prechecks (this smoke) %.0f s",
                     x.per_lineage_gen, G_SMOKE, x.per_reeval, G_GENS, x.est_steps, x.est_main_s, x.est_rep_s, x.est_main_s + x.est_rep_s,
                     (x.est_main_s + x.est_rep_s) / 60, time() - t))
        say("  (the estimate scales the smoke's steps per lineage-generation; later generations with fuller or longer-lived populations run more steps)")
    end
    try
        R = Dict((r.arm, r.seed) => r for r in sb.rs)
        RV = Dict((j[1], j[2]) => (j[3], x) for (j, x) in zip(sb.rjobs, sb.rv))
        sio = IOBuffer(); ssay(x...) = println(sio, string(x...))
        summarize(ssay, R, RV, sb.D, collect(TEST_SEEDS926), G_SMOKE, G_SMOKE - 2)
        st = String(take!(sio))
        say("summary dry run (test seeds, G = $G_SMOKE, late window g = $(G_SMOKE - 2)..$(G_SMOKE - 1); code path check only, not an evaluation): OK, $(count(==('\n'), st)) lines, all values finite")
        for l in split(st, '\n')
            (startswith(l, "E2") || startswith(l, "E3") || startswith(l, "TIME_GATE") || startswith(l, "  (") || startswith(l, "transgressive_gain") ||
             startswith(l, "median_phase_sep_diff") || startswith(l, "  REEVAL_LIVE - REEVAL_TIME_GATE") || startswith(l, "  median paid")) && say("  dry run: $l")
        end
    catch e
        push!(failed, "summary"); say("summary dry run FAIL :: $(emsg(e))")
    end
    say(script_sha_line())
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t, Threads.nthreads()))
    say(isempty(failed) ? SMOKE_PASS_LINE : "smoke: FAIL $(failed)")
    bytes = take!(io)
    write(SMOKE_PATH926, bytes)
    isempty(failed) || error("smoke failed: $(failed)")
    # out/smoke.out is closed; its file SHA-256 and the environment go to out/smoke.fingerprint
    ssha = bytes2hex(sha256(read(SMOKE_PATH926)))
    ssha == bytes2hex(sha256(bytes)) || error("smoke.out read back differs")
    write_smoke_fingerprint(FP_PATH926, FP_KEYS, fingerprint_env(), ssha)
    chk(gs6_check(read(FP_PATH926, String), read(SMOKE_PATH926, String), fingerprint_env(), ssha; batch_lines = batch_all_lines(sb)).ok,
        "smoke: the written fingerprint is not reusable")
    println("smoke.out sha256 $ssha; smoke.fingerprint written ($(length(FP_KEYS)) items)")
end

# The -t 1 side of GS-6 (a subprocess): donors, lineages and re-evaluations sequentially in reverse order; lines to stdout.
function main_smoke_t1()
    Threads.nthreads() == 1 || error("smoke_t1: nthreads $(Threads.nthreads()) != 1")
    sb = bed_batch(BED6, collect(TEST_SEEDS926), G_SMOKE; threaded = false)
    println("NTHREADS $(Threads.nthreads())")
    for l in batch_donor_lines(sb.D); println(l); end
    for r in sb.rs; println(dig_line(r)); end
    for l in batch_reeval_lines(sb); println(l); end
    for l in batch_flip_step_lines(sb); println(l); end
    println("STEPS $(sb.steps)")
    println("SECONDS $(sb.wall)")
    println("REEVAL_STEPS $(sb.rsteps)")
    println("REEVAL_SECONDS $(sb.rwall)")
    println("DONOR_SECONDS $(sb.dwall)")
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
            bed_bootstrap_fail(BED_BOOT, e, "main_run (uncaught)")
        end
        exit(0)            # the verdict (including E0: MISS / INVALID) is in out/s92_6.out
    else
        error("usage: s92_6_run.jl [smoke|run]")
    end
end
