# S96-0h check (D-S96-0h-RELU-WTA-MEM.md r1.1 §1 P1..P4; gs_precheck_predictions.toml, dev_predictions.toml): environment
# P22-DELAYED-CUE (案 H-A, the S96-0e schedule unchanged; 2 new ReLU contracts, the 11 "S96-0h:*" tags) x the nonnegative ReLU organ
# CONT_LIN30_S4_RELU (eval_lin90_s4_relu, state_min = 0) x reference policy REF_MEM_S4_RELU x the full-delay first-hungry-step E_mem'
# under the ReLU evaluator. Written from experiments/s96_0f_p22_cue_hold/dev_check.jl (unchanged, not included) with the S96-0g
# contract / 6-line freeze / find_witness_step / jh-guard parts (experiments/s96_0g_p22_cue_fade/dev_check.jl, unchanged).
#   julia --project=. experiments/s96_0h_p22_relu_wta/dev_check.jl --mode unit     no episode, no seed (before the freezes)
#   julia --project=. experiments/s96_0h_p22_relu_wta/dev_check.jl --mode gs       once, after freeze-s96-0h-gs-precheck.txt;
#                                                         synthetic seed 969992 only -> out/gs_precheck.out
#   julia --project=. -t 12 experiments/s96_0h_p22_relu_wta/dev_check.jl --mode dev
#                                                         once, after GS_PRECHECK_PASS and freeze-s96-0h-dev.txt -> out/dev_check.out
# Seeds: GS 969992; dev 969005..969008; the consumed S96-0 seeds 969001..969004 / 969999, S96-0b 969998, S96-0c 969997,
# S96-0d 969996, S96-0e 969995, S96-0f 969994 and S96-0g 969993, the evaluation seeds 960001..960024 and every earlier experiment's
# seeds are refused. --mode unit refuses every episode seed; its pure-function draws use key 0.
#
# Interpretation points of the gates (to be reviewed before freeze-s96-0h-gs-precheck.txt):
#   (g1) S = spores paid in one 1000-step episode on make_env_p22_s96h(seed, 0) under run_p22_relu_episode! ("NOMASK":
#        make_env_p22(seed, 0), the relu engine unmasked); a seed win is strict >. GS-PRECHECK uses seed 969992 alone (gates, all
#        required, as S96-0f / S96-0g: (0) W90_ZERO_C8 >= 1 and W90_ZERO_C6 >= 1, else STOP before the 14 remaining baselines;
#        (1) S_mem > 0 and 10 S_mem >= 13 S_b for all 18 b; (2) n_dir_match >= 6 of 8 (S960bCore.dir_match_h; wta_dir_match is
#        co-reported); (3) E_mem' (probe_mem_run_relu_hungry) on MEM_RESET_C8 flip == 0 on both axes, else PROBE-NULL-REJECT
#        (checked before the D1 branch); (4) n_dark_target_arrivals >= 6 and > that of MEM_RESET_C8; (5) intact E_mem'
#        (pl.x[2] + pl.y[2]) >= 1 and (pl.x[3] + pl.y[3]) >= 1).
#   (g2) MEM_YOKED_SELF: REF_MEM_S4_RELU's own donor run on make_donor_env_p22_s96h(seed, 0), h_yoked = shifted_h_self_s96h(h_rec,
#        seed, 0, 1).
#   (g3) D3 lineage as S96-0f with the "S96-0h:*" tags on make_env_p22_s96h(seed, g) under the ReLU engine; re-evaluation on
#        (seed, G_dev); D3.2 per-seed means (exact rationals); S_ref_mem_sum of D3.2 is REF_MEM_S4_RELU on the re-evaluation env.
#   (g4) the E_mem' null: GS MEM_RESET_C8 on its trajectory, and in D3 every MEM_RESET_EVAL run, must give flip == 0 on both axes
#        (probe_mem_run_relu_hungry, :reset, h_eval === H0, y == y_swap); a violation stops the run with PROBE-NULL-REJECT.
#   (g5) the nonnegative trajectory (0 <= h_d <= 1024 on every h_in / h_cur of every GS run, assert_nonneg_trajectory!) is a
#        semantics check of GS-INPLACE.
#   (g6) the descriptive diagnostics (s96_0h_core.jl r4: h_at_s40, dark_diagonal_cmds, the redepart 4-direction WTA margins / h_carry /
#        misdirected; first_hungry_rel, live h_at_first_hungry, replay_h_eval_dk, n_eligible_windows, n_live_match) and the 8
#        prediction HIT / MISS lines enter no gate.

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s96_0h_core.jl"))
using .S960hCore
const KH = S960hCore
const K = S960hCore.KC.S960bCore
import .S960hCore.S960gCore.S960fCore.S960eCore.S960dCore.S960cCore.S960bCore.S953Core: MoveRec, same_move
using SHA
using TOML
using Printf

const GS_SEED = 969992
const DEV_SEEDS = [969005, 969006, 969007, 969008]
const KEY = 0                      # the key of the pure-function draws in --mode unit (no episode is run with it)
const G_DEV = 24
const N_POP = 24
const N_REEVAL = 24
const REFUSED = [
    (969001:969004, "S96-0 dev seed (consumed)"), (969999:969999, "S96-0 GS seed (consumed)"),
    (969998:969998, "S96-0b GS seed (consumed)"), (969997:969997, "S96-0c GS seed (consumed)"),
    (969996:969996, "S96-0d GS seed (consumed)"), (969995:969995, "S96-0e GS seed (consumed)"),
    (969994:969994, "S96-0f GS seed (consumed)"), (969993:969993, "S96-0g GS seed (consumed)"),
    (960001:960024, "S96-0h evaluation / margin seed"),
    (957001:957024, "S95-3b seed"), (959701:959708, "S95-3b reserve"), (959986:959987, "S95-3b smoke seed"),
    (956001:956024, "S95-3a seed"), (959601:959608, "S95-3 / S95-3a dev seed"), (959988:959989, "S95-3 / S95-3a synthetic seed"),
    (1600:1617, "unused main-series seed"), (2860:2899, "unused main-series seed"),
    (920001:920024, "S92-0 seed"), (921001:921024, "S92-1 seed"), (921101:921148, "S92-1 seed"), (922001:922024, "S92-2 seed"),
    (923001:923024, "S92-3 seed"), (924001:924024, "S92-4 seed"), (925001:925024, "S92-5 seed"), (926001:926024, "S92-6 seed"),
    (929101:929608, "S92 seed"), (950001:950024, "S95-0 seed"), (959001:959008, "S95-0 seed"), (959999:959999, "S95-0 seed"),
    (951001:951024, "S95-1 seed"), (959101:959108, "S95-1 seed"), (959998:959998, "S95-1 seed"),
    (952001:952024, "S95-2 seed"), (959201:959208, "S95-2 seed"), (959996:959997, "S95-2 seed"),
    (953001:953024, "S95-2b seed"), (959301:959308, "S95-2b seed"), (959994:959995, "S95-2b seed")]
const PRED_GS = joinpath(HERE, "gs_precheck_predictions.toml")
const PRED_DEV = joinpath(HERE, "dev_predictions.toml")
const DESIGN_DOC = joinpath(LAB, "discussion", "notes", "D-S96-0h-RELU-WTA-MEM.md")
const SHA_DESIGN_DOC = "14bdda0af202bf9d85b615365eaf81d310297af6b12af5e893281ab5ff07583a"
const LEAN_THEOREMS = ["torus_shift_bijective", "two_pass_allocation_valid", "move_step_conserves_total_matter",
                       "move_step_preserves_support_and_exist", "noctl_and_brake_identity"]
const FREEZE_GS = joinpath(LAB, "experiments", "freeze-s96-0h-gs-precheck.txt")
const FREEZE_DEV = joinpath(LAB, "experiments", "freeze-s96-0h-dev.txt")
const COMMON_5 = ["experiments/s96_0h_p22_relu_wta/s96_0h_core.jl", "experiments/s96_0h_p22_relu_wta/dev_check.jl",
                  "experiments/s96_0h_p22_relu_wta/port_mapping_contract_p22_delayed_cue_relu.toml",
                  "experiments/s96_0h_p22_relu_wta/species_aue_2d_p22_mem_s4_relu.toml",
                  "discussion/notes/D-S96-0h-RELU-WTA-MEM.md"]     # the 2 new ReLU contracts are frozen with the code (§1 P3)
const FREEZE_GS_REQUIRED = ["experiments/s96_0h_p22_relu_wta/gs_precheck_predictions.toml", COMMON_5...]
const FREEZE_DEV_REQUIRED = ["experiments/s96_0h_p22_relu_wta/dev_predictions.toml", COMMON_5...]
const N_FREEZE_LINES = 6
const OUT_DIR = joinpath(HERE, "out")
const DEV_OUT = joinpath(OUT_DIR, "dev_check.out")
const GS_OUT = joinpath(OUT_DIR, "gs_precheck.out")
const C8 = K.N_COST_MEM
const C6 = K.N_COST_NOMEM
const C4 = K.N_COST_NOCTL
const W_REF90 = embed_lin30(W_REF_TRACK_P22)

function guard_seed(seed::Integer, mode::Symbol)
    mode in (:unit, :gs, :dev) || error("SEED-GUARD: mode $mode")
    mode === :unit && error("SEED-GUARD: --mode unit runs no episode seed (got $seed)")
    for (r, why) in REFUSED; seed in r && error("SEED-GUARD: seed $seed ($why) is never run by dev_check.jl"); end
    mode === :gs && seed != GS_SEED && error("SEED-GUARD: --mode gs runs only $GS_SEED (got $seed)")
    mode === :dev && !(seed in DEV_SEEDS) && error("SEED-GUARD: --mode dev runs only $(DEV_SEEDS) (got $seed)")
    return Int(seed)
end

const LOG = IOBuffer()
say(xs...) = (s = string(xs...); println(s); println(LOG, s); nothing)
sha_file(p) = bytes2hex(open(sha256, p))
caught(f, pat) = try; f(); false; catch e; occursin(pat, sprint(showerror, e)); end
all_inputs() = [Tuple((k >> (b - 1)) & 1 for b in 1:5)::NTuple{5,Int} for k in 0:31]
ext_states() = [Tuple(Int16(((k >> (b - 1)) & 1) == 1 ? 1024 : -1024) for b in 1:4)::HState for k in 0:15]
mid_states() = [Tuple(Int16(v[mod(k * b, 8)+1]) for b in 1:4)::HState for k in 0:63
                for v in ((-1024, -257, -1, 0, 1, 255, 256, 1024),)]
ext0_states() = [Tuple(Int16(((k >> (b - 1)) & 1) == 1 ? 1024 : 0) for b in 1:4)::HState for k in 0:15]   # {0, 1024}^4
mid0_states() = [Tuple(Int16(v[mod(k * b, 8)+1]) for b in 1:4)::HState for k in 0:63
                 for v in ((0, 1, 127, 255, 256, 257, 511, 1024),)]                                      # within [0, 1024]
vis4(x::NTuple{5,Int}) = (x[1], x[2], x[3], x[4])

# ================================================================ the prediction files == code constants
const UREF_ORDER = ["core_matter_jl", "core_jsmath_jl", "s95_0_core_jl", "port_mapping_contract_toml", "species_aue_2d_toml",
                    "s95_2_core_jl", "species_aue_2d_p2b_toml", "s95_2b_core_jl", "species_aue_2d_p2b_plast_toml",
                    "formal_spatial_move_conserved_lean", "port_mapping_contract_p22_toml", "species_aue_2d_p22_toml", "s95_3_core_jl",
                    "s95_3a_core_jl", "port_mapping_contract_p22_occ_long_toml", "species_aue_2d_p22_mem_s4_toml", "s96_0b_core_jl",
                    "s96_0c_core_jl", "port_mapping_contract_p22_occ_fastlight_toml", "species_aue_2d_p22_mem_s4_fastlight_toml",
                    "s96_0d_core_jl", "port_mapping_contract_p22_delayed_cue_toml", "species_aue_2d_p22_mem_s4_delayed_cue_toml",
                    "s96_0e_core_jl", "s96_0f_core_jl", "s96_0g_core_jl"]
const UREFS_26 = UNCHANGED_26                                  # == UREF_ORDER (the S96-0g 25 + s96_0g_core.jl)
const NEWC_ORDER = ["port_mapping_contract_p22_delayed_cue_relu_toml", "species_aue_2d_p22_mem_s4_relu_toml"]
const CONSUMED_S96 = [969001, 969002, 969003, 969004, 969999, 969998, 969997, 969996, 969995, 969994, 969993]
const SEED_CHAIN = [969999, 969998, 969997, 969996, 969995, 969994, 969993, 969992]
const T = TAGS_S96H
const DARK_ARRIVAL_DEFINITION = "In trial k (1..8), dark window s in (40+120*(k-1)+16)..(40+120*(k-1)+119), dark_target_arrival is true iff on at least one dark step the agent main component overlaps patch_sites(P_target(k))."
const EMEM_EVAL_DEFINITION = "For each dark window k in 1..8 (s0 = 56+120*(k-1), s_end = min(steps-1, s0+103)), find the first 0-based step s_h in s0..s_end with r.intero[s_h+1] == 1; replay actual (vis_obs, intero) on s_k..s_h-1 from H0 under eval_lin90_s4_relu and evaluate at s_h with actual r.intero[s_h+1] == 1; under :reset, reset h to H0 on every dark step including s_h."
const REDEPART_HAZARD_DEFINITION = "Pre-declared hazard: dark-entry state can retain WTA margin h_d - sum_{m!=d} h_m >= 256 at redeparture (including after interrupted cue sequences like 4E,Z,E). Every reached redepart step logs pre-update r.h_in[s+1] signed WTA margins for all 4 directions and h_carry."
const META_COMMON = Dict("design_doc" => "discussion/notes/D-S96-0h-RELU-WTA-MEM.md (r1.1)", "design_doc_sha256" => SHA_DESIGN_DOC,
                         "approval_id" => "decisions-log #110 (S96-0h-1..S96-0h-5)", "species_id" => SPECIES_ID_RELU,
                         "ref_policy" => REF_POLICY_RELU,
                         "organ_type" => ORGAN_TYPE_RELU, "phenomenal_claim" => "not_certified", "eval_seeds_untouched" => "960001..960016")
# The D-S96-0h r1.1 §1 P1 exact integer table: recomputed by s4_table_relu() and compared entry by entry (40 entries, Int64).
const PRED_DIAG_KEYS = ["predicted_min_dir_match", "predicted_min_dark_target_arrivals", "predicted_max_reset_dark_arrivals",
                        "predicted_max_dark_diagonal_cmds", "predicted_max_misdirected_redepartures", "predicted_max_dark_end_h_dk",
                        "predicted_min_h_at_first_hungry", "predicted_full_survival_steps"]
expected_gs() = Dict(
    "meta" => merge(META_COMMON, Dict("experiment" => "S96-0h-gs-precheck", "synthetic_seed" => GS_SEED, "synthetic_seed_chain_index" => 8,
                                      "synthetic_seed_chain" => SEED_CHAIN, "consumed_s96_refused" => CONSUMED_S96,
                                      "dev_reserve_untouched_in_step1" => DEV_SEEDS)),
    "contracts" => Dict(NEWC_ORDER[1] => SHA_MAPPING_RELU, NEWC_ORDER[2] => SHA_SPECIES_RELU, "s96_0g_core_jl" => SHA_S96_0G_CORE),
    "exact_integer_table" => s4_table_relu().tab,
    "precheck_gates" => Dict("max_cons_err" => 1e-9, "unchanged_ref_files" => 26, "new_contract_files" => 2,
                             "existing_freeze_files" => N_EXISTING_FREEZE_FILES_S96H,
                             "existing_freeze_entries" => N_EXISTING_FREEZE_ENTRIES_S96H, "step1_freeze_entries" => N_FREEZE_LINES,
                             "require_d1_zero_nonempty" => true, "n_listed_nomem_baselines" => 18,
                             "headroom_num" => 13, "headroom_den" => 10, "min_dir_match_trials" => 6,
                             "require_emem_null_flip_zero" => true, "min_dark_target_arrivals" => 6, "require_dark_arrivals_gt_reset" => true,
                             "min_intact_emem_nflip" => 1, "min_intact_emem_dsum" => 1, "total_trials" => N_TRIALS,
                             "light_end_steps" => collect(LIGHT_END_STEPS_RELU), "dark_end_steps" => collect(DARK_END_STEPS_RELU)),
    "diagnostics_definition" => Dict("dark_arrival_definition" => DARK_ARRIVAL_DEFINITION, "emem_eval_definition" => EMEM_EVAL_DEFINITION,
                                     "redepart_hazard_definition" => REDEPART_HAZARD_DEFINITION, "report_h_at_s40" => true,
                                     "report_dark_diagonal_commands" => true, "report_redepart_wta_margins_all_4_dirs" => true,
                                     "report_emem_eligible_and_live_match" => true),
    "predicted_verdict" => Dict("gs_inplace" => "PASS", "gs_precheck_d1_zero" => "PASS", "gs_precheck_headroom_18" => "PASS",
                                "gs_precheck_dir_match" => "PASS", "gs_precheck_emem_null_zero" => "PASS",
                                "gs_precheck_dark_arrivals" => "PASS", "gs_precheck_intact_emem" => "PASS",
                                "predicted_min_dir_match" => 6, "predicted_min_dark_target_arrivals" => 6,
                                "predicted_max_reset_dark_arrivals" => 1, "predicted_max_dark_diagonal_cmds" => 0,
                                "predicted_max_misdirected_redepartures" => 0, "predicted_max_dark_end_h_dk" => 271,
                                "predicted_min_h_at_first_hungry" => 280, "predicted_full_survival_steps" => SC.T_GEN,
                                "verdict" => "GS_PRECHECK_PASS"))
expected_dev() = Dict(
    "meta" => merge(META_COMMON, Dict("experiment" => "S96-0h-dev",
                                      "blueprint" => "discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md (r2.1)")),
    "unchanged_refs" => Dict(UREF_ORDER[k] => UREFS_26[k][2] for k in 1:26),
    "new_contracts" => Dict(NEWC_ORDER[k] => NEW_CONTRACTS_2_RELU[k][2] for k in 1:2),
    "seeds" => Dict("dev_seeds" => DEV_SEEDS, "gs_synthetic_seed" => GS_SEED, "synthetic_seed_chain" => SEED_CHAIN,
                    "consumed_s96_refused" => CONSUMED_S96, "eval_seeds_untouched" => collect(960001:960016)),
    "p22_delayed_cue_relu_mem_params" => Dict(
        "erosion_p22" => C3.EROSION_P22, "move_cost_cell_num" => C3.MOVE_COST_NUM, "move_cost_cell_den" => C3.MOVE_COST_DEN,
        "t_gen" => SC.T_GEN, "t_start" => T_START, "n_trials" => N_TRIALS, "t_trial" => T_TRIAL, "t_cue" => T_CUE,
        "t_dark" => T_DARK, "d_cue" => D_CUE, "d_dark" => D_DARK, "d_total" => D_TOTAL, "light_sum_1000" => LIGHT_SUM_RELU,
        "dark_sum_1000" => DARK_SUM_RELU, "patch_jump_count_total" => N_JUMPS_RELU,
        "ref_w_vis" => Int(REF_MEM_S4_RELU[lin90_idx(6, 1)]), "ref_w_self" => Int(REF_MEM_S4_RELU[lin90_idx(6, 7)]),
        "ref_w_lat" => Int(REF_MEM_S4_RELU[lin90_idx(6, 8)]), "ref_w_act_self" => Int(REF_MEM_S4_RELU[lin90_idx(1, 7)]),
        "ref_w_act_other" => Int(REF_MEM_S4_RELU[lin90_idx(1, 8)]), "state_dim" => K.STATE_DIM,
        "state_min" => STATE_MIN_RELU, "state_max" => STATE_MAX_RELU, "q_scale" => K.Q_SCALE, "n_params" => K.N90, "n_action_rows" => 5,
        "n_state_rows" => 4, "n_cols" => K.N_COLS, "w_max" => K.W_MAX90, "n_cost_mem" => C8, "n_cost_nomem" => C6,
        "n_cost_noctl" => C4, "p_mut_num" => 1, "p_mut_den" => 4, "p_mut_mem_num" => 1, "p_mut_mem_den" => 4,
        "p_mut_shift_bits" => K.P_MUT_SHIFT, "g_main" => 64, "g_dev" => G_DEV, "n_pop_dev" => N_POP, "n_reeval_dev" => N_REEVAL,
        "yoked_k_min" => 1, "yoked_k_max" => 7, "patch_dir_tag" => T[1], "donor_patch_dir_tag" => T[2], "yoked_k_tag" => T[3],
        "mut_act_gate_tag" => T[4], "mut_act_row_tag" => T[5], "mut_act_val_tag" => T[6], "mut_mem_gate_tag" => T[7],
        "mut_mem_row_tag" => T[8], "mut_mem_val_tag" => T[9], "pick_tag" => T[10], "reeval_pick_tag" => T[11]),
    "gates" => Dict("max_cons_err" => 1e-9, "unchanged_ref_files" => 26, "new_contract_files" => 2,
                    "existing_freeze_files" => N_EXISTING_FREEZE_FILES_S96H,
                    "existing_freeze_entries" => N_EXISTING_FREEZE_ENTRIES_S96H, "step1_freeze_entries" => N_FREEZE_LINES,
                    "step2_freeze_entries" => N_FREEZE_LINES, "min_zero_nonempty_seeds" => 4,
                    "n_listed_nomem_baselines" => 18, "require_s_mem_positive" => true, "mem_headroom_num" => 13,
                    "mem_headroom_den" => 10, "min_seed_wins" => 4, "nomask_noninf_num" => 9, "nomask_noninf_den" => 10,
                    "d3_min_pass_lineages" => 1, "d3_reset_ceiling_num" => 13, "d3_reset_ceiling_den" => 10,
                    "require_emem_null_flip_zero" => true),
    "predicted_verdict" => Dict("d0_contracts_freezes_and_tables" => "PASS", "d1_zero_c8_and_c6_nonempty" => "PASS",
                                "d2_mem_headroom_18_and_noninterference" => "PASS",
                                "d3_short_evo_mem_emergence_and_reset_ceiling" => "PASS", "verdict" => "PROCEED_SPEC",
                                "d3_predicted_min_lineages" => 1))
function config_check(pr::AbstractDict, ex::AbstractDict)
    sort(collect(keys(pr))) == sort(collect(keys(ex))) || error("CONFIG: sections $(sort(collect(keys(pr))))")
    for (sec, d) in ex
        sort(collect(keys(pr[sec]))) == sort(collect(keys(d))) || error("CONFIG: keys of [$sec]")
        for (k, v) in d
            (pr[sec][k] == v && typeof(pr[sec][k]) == typeof(v isa Vector ? collect(Int64, v) : v)) ||
                error("CONFIG: [$sec] $k = $(repr(pr[sec][k])) != $(repr(v))")
        end
    end
    sha_file(DESIGN_DOC) == SHA_DESIGN_DOC || error("CONFIG: sha256(design doc) != $SHA_DESIGN_DOC")
    return true
end
function config_from_toml()
    pg = TOML.parsefile(PRED_GS); pd = TOML.parsefile(PRED_DEV)
    length(pg["exact_integer_table"]) == 40 || error("CONFIG: [exact_integer_table] has $(length(pg["exact_integer_table"])) entries, expected 40")
    config_check(pg, expected_gs()); config_check(pd, expected_dev())
    2^(32 - K.P_MUT_SHIFT) == pd["p22_delayed_cue_relu_mem_params"]["p_mut_den"] || error("CONFIG: p_mut shift")
    return (gs = pg, dev = pd)
end
function lean_check(; path = A3.PATH_LEAN, expected = A3.SHA_LEAN)
    sha_file(path) == expected || error("LEAN: sha256(SpatialMoveConserved.lean) != $expected")
    src = replace(replace(read(path, String), r"/-.*?-/"s => ""), r"--[^\n]*" => "")
    for t in LEAN_THEOREMS; occursin(Regex("\\btheorem\\s+$t\\b"), src) || error("LEAN: theorem $t missing"); end
    occursin(r"\bsorry\b", src) && error("LEAN: sorry present")
    occursin(r"\badmit\b", src) && error("LEAN: admit present")
    occursin(r"^\s*axiom\b"m, src) && error("LEAN: axiom declared")
    return true
end

# ================================================================ in-place vs deepcopy reference
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && reinterpret(UInt64, a) == reinterpret(UInt64, b)
snap(s, w, inp, out, sp, mv, hs) = (s, copy(w.A), copy(w.B), copy(w.C), (w.port.reservoir, w.port.inflow, w.port.outflow),
                                    (w.t, w.born, w.died), inp, out, sp, mv, hs)
function snap_eq(x, y)
    x[1] == y[1] || return false
    (bits_eq(x[2], y[2]) && bits_eq(x[3], y[3]) && x[4] == y[4]) || return false
    all(k -> x[5][k] === y[5][k], 1:3) || return false
    (x[6] == y[6] && x[7] == y[7] && x[8] == y[8]) || return false
    (x[9] === nothing) == (y[9] === nothing) || return false
    (x[9] === nothing || SC.same_rec(x[9], y[9])) || return false
    same_move(x[10], y[10]) || return false
    return x[11] === y[11]
end
function fields_eq(a, b)
    for f in fieldnames(typeof(a))
        x = getfield(a, f); y = getfield(b, f)
        if x isa Vector{Float64}; bits_eq(x, y) || return false
        elseif x isa Float64; x === y || return false
        else; x == y || return false
        end
    end
    return true
end
ep_eq(a::SC.EpResult, b::SC.EpResult) =
    a.steps == b.steps && length(a.spores) == length(b.spores) && all(SC.same_rec(x, y) for (x, y) in zip(a.spores, b.spores)) &&
    a.deferred == b.deferred && a.vis_rec == b.vis_rec && a.max_cons_err === b.max_cons_err && fields_eq(a.metrics, b.metrics) &&
    a.final_digest == b.final_digest && a.restarts == b.restarts
result_eq(a::MemResult, b::MemResult) = ep_eq(a.ep, b.ep) && fields_eq(a.ms, b.ms) && a.vel_cmd == b.vel_cmd && a.vis_obs == b.vis_obs &&
    a.intero == b.intero && a.h_in == b.h_in && a.h_cur == b.h_cur && a.ctl == b.ctl && a.restarts == b.restarts &&
    isequal(a.diag, b.diag)

# A case: (name, W, n_cost, vision_mode, mem_mode, keyword arguments, env)
run_case(buf, c; obs = nothing) = run_p22_relu_episode!(buf, c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
run_case_ref(c; obs = nothing) = run_p22_relu_deepcopy_ref(c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
function compare_inplace(buf, c, snaps)
    k = Ref(0); bad = Ref(0); first_bad = Ref(-1)
    r = run_case(buf, c; obs = (s, w, inp, out, sp, mv, hs) -> begin
        k[] += 1
        ok = k[] <= length(snaps) && snap_eq(snap(s, w, inp, out, sp, mv, hs), snaps[k[]])
        ok || (bad[] += 1; first_bad[] < 0 && (first_bad[] = s))
    end)
    return (r = r, steps_ok = k[] == length(snaps), bad = bad[], first_bad = first_bad[])
end
function bit_eq_check(buf, c)
    snaps = Any[]
    rr = run_case_ref(c; obs = (s, w, inp, out, sp, mv, hs) -> push!(snaps, snap(s, w, inp, out, sp, mv, hs)))
    cc = compare_inplace(buf, c, snaps)
    return (eq = cc.steps_ok && cc.bad == 0 && result_eq(cc.r, rr), ref = rr, inpl = cc.r, snaps = snaps, bad = cc.bad,
            first_bad = cc.first_bad)
end
function digest_move!(ctx, mv::MoveRec)
    SHA.update!(ctx, Vector{UInt8}(string(mv.status)))
    SHA.update!(ctx, reinterpret(UInt8, Int64[mv.vel..., mv.ncomp, mv.need, length(mv.comp), mv.comp..., mv.u...]))
end
function step_digest(f)
    ctx = SHA.SHA256_CTX()
    r = f((s, w, inp, out, sp, mv, hs) -> (SC.digest_step!(ctx, s, w, inp, out, sp); digest_move!(ctx, mv);
                                           SHA.update!(ctx, reinterpret(UInt8, Int64[hs[1]..., hs[2]..., hs[3]...]))))
    return (bytes2hex(SHA.digest!(ctx)), r.ep.steps, length(r.ep.spores), r.ep.final_digest, r.ms.moves)
end
nspores(r::MemResult) = length(r.ep.spores)

# ================================================================ unit tests (no episode)
function contract_tests(t)
    verify_contracts_s96h!()
    for lst in (UREFS_26, NEW_CONTRACTS_2_RELU), (p, h) in lst; say("  OK  $h  $(relpath(p, LAB))"); end
    fz = verify_existing_freezes_s96h!()
    say("  existing freezes: $(fz.files) files, $(fz.entries) entries OK")
    U26 = collect(UREFS_26); N2 = collect(NEW_CONTRACTS_2_RELU); F28 = EXISTING_FREEZES_28
    t("26 unchanged files (S96-0g 25 + s96_0g_core.jl, sha256 $(SHA_S96_0G_CORE[1:16])...), 2 new ReLU contracts (mapping $(SHA_MAPPING_RELU[1:16])..., species $(SHA_SPECIES_RELU[1:16])...); 28 freezes / 93 entries (S96-0g 27 + freeze-s96-0g-gs-precheck.txt); S960hCore.verify_contracts_s96h! / verify_existing_freezes_s96h!",
      length(U26) == length(UREF_ORDER) == 26 && Tuple(U26[1:25]) == KG.UNCHANGED_25 && U26[26] == (PATH_S96_0G_CORE, SHA_S96_0G_CORE) &&
      PATH_S96_0G_CORE == joinpath(LAB, "experiments", "s96_0g_p22_cue_fade", "s96_0g_core.jl") &&
      sha_file(PATH_S96_0G_CORE) == SHA_S96_0G_CORE == "d34f1e2d180be73b168123b36654671df71dce12b64d07f0c3202678b908b799" &&
      N2 == [(PATH_MAPPING_RELU, SHA_MAPPING_RELU), (PATH_SPECIES_RELU, SHA_SPECIES_RELU)] &&
      PATH_MAPPING_RELU == joinpath(HERE, "port_mapping_contract_p22_delayed_cue_relu.toml") &&
      PATH_SPECIES_RELU == joinpath(HERE, "species_aue_2d_p22_mem_s4_relu.toml") &&
      SHA_MAPPING_RELU == "c3527b722ff8aa2568c7edc5b8576e33c86dc2faa54f9f09dc994484934de843" &&
      SHA_SPECIES_RELU == "e0645180ebd37dfed6339935952396578d7476e45907c2c35a080aba693c7d38" &&
      !any(p -> occursin("_fade.toml", p), first.(U26)) &&
      fz == (files = 28, entries = 93) && length(F28) == 28 && F28[1:27] == KG.EXISTING_FREEZES_27 &&
      F28[28] == "freeze-s96-0g-gs-precheck.txt" && !any(f -> occursin("s96-0h", f), F28))
    rd(f) = read(joinpath(LAB, "experiments", f), String)
    function flip_hex(txt)
        l = first(l for l in split(txt, '\n') if occursin(r"^[0-9a-f]{64}  ", l))
        return replace(txt, l => (l[1] == '0' ? "1" : "0") * l[2:end]; count = 1)
    end
    firstl(f) = first(l for l in split(rd(f), '\n') if occursin(r"^[0-9a-f]{64}  ", l))
    lastf = "freeze-s96-0g-gs-precheck.txt"
    t("tamper (S96-0h): each of the 26 unchanged and the 2 new-contract expected sha256 replaced by 0^64 -> CONTRACT (28/28); 25 / 27 refs, 1 / 3 new refs -> CONTRACT; each of the 28 freezes with its first sha flipped -> FREEZE (28/28); 27 / 29 files, an extra entry (94), an entry dropped (92), n_entries 87 -> FREEZE; untouched OK",
      all(i -> caught(() -> verify_contracts_s96h!(; refs = Tuple(k == i ? (U26[k][1], "0"^64) : U26[k] for k in 1:26)), "CONTRACT"), 1:26) &&
      all(i -> caught(() -> verify_contracts_s96h!(; new_refs = Tuple(k == i ? (N2[k][1], "0"^64) : N2[k] for k in 1:2)), "CONTRACT"), 1:2) &&
      caught(() -> verify_contracts_s96h!(; refs = Tuple(U26[1:25])), "CONTRACT") && caught(() -> verify_contracts_s96h!(; refs = (U26..., U26[1])), "CONTRACT") &&
      caught(() -> verify_contracts_s96h!(; new_refs = (N2[1],)), "CONTRACT") && caught(() -> verify_contracts_s96h!(; new_refs = (N2..., N2[1])), "CONTRACT") &&
      all(g -> caught(() -> verify_existing_freezes_s96h!(; read_fn = f -> f == g ? flip_hex(rd(f)) : rd(f)), "FREEZE"), F28) &&
      caught(() -> verify_existing_freezes_s96h!(; files = F28[1:27]), "FREEZE") && caught(() -> verify_existing_freezes_s96h!(; files = [F28; F28[1]]), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96h!(; read_fn = f -> f == lastf ? rd(f) * "\n" * firstl(f) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96h!(; read_fn = f -> f == lastf ? replace(rd(f), firstl(f) => ""; count = 1) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96h!(; n_entries = 87), "FREEZE") && verify_existing_freezes_s96h!(; read_fn = rd) == fz &&
      verify_contracts_s96h!())
    U25 = collect(KG.UNCHANGED_25)
    t("inherited (read only): S960gCore.verify_contracts_s96g! (25 + 2 fade contracts, then S96-0f / 0e / 0d / 0c / 0b), each of its 25 expected sha256 replaced by 0^64 -> CONTRACT (25/25); S96-0g freezes 27 / 87, S96-0f 26 / 83, S96-0e 25 / 77",
      KG.verify_contracts_s96g!() && all(i -> caught(() -> KG.verify_contracts_s96g!(; refs = Tuple(k == i ? (U25[k][1], "0"^64) : U25[k] for k in 1:25)), "CONTRACT"), 1:25) &&
      KG.verify_existing_freezes_s96g!() == (files = 27, entries = 87) && KF.verify_existing_freezes_s96f!() == (files = 26, entries = 83) &&
      KE.verify_existing_freezes_s96e!() == (files = 25, entries = 77) && KG.EXISTING_FREEZES_27[end] == "freeze-s96-0f-gs-precheck.txt")
    pr = config_from_toml()
    t("config: gs_precheck_predictions.toml (6 sections, $(length(pr.gs["exact_integer_table"])) table entries recomputed by s4_table_relu()) and dev_predictions.toml (7 sections, 26 unchanged refs + 2 new contracts), exact keys, values and types == code constants; design doc sha256 $(SHA_DESIGN_DOC[1:16])...",
      length(pr.gs) == 6 && length(pr.dev) == 7 && length(pr.gs["exact_integer_table"]) == 40 && length(pr.dev["unchanged_refs"]) == 26 &&
      length(pr.dev["new_contracts"]) == 2 && all(v -> v isa Int64, values(pr.gs["exact_integer_table"])))
    t("lean: formal/SpatialMoveConserved.lean sha256 + 5 theorems, no sorry / admit / axiom", lean_check())
    occ = TOML.parsefile(PATH_MAPPING_RELU); spm = TOML.parsefile(PATH_SPECIES_RELU)
    old = TOML.parsefile(KE.PATH_MAPPING_CUE); olds = TOML.parsefile(KE.PATH_SPECIES_CUE)
    oc = "occlusion_schedule"; st = "internal_state_s4"
    t("ReLU contracts vs the S96-0e delayed-cue contracts (read only): the mapping differs exactly in schema / species_id / [occlusion_schedule] / [internal_state_s4]; [occlusion_schedule] differs exactly in patch_dir_tag (S96-0h:patch_dir) and step_head_order (its 5th element only); [internal_state_s4] differs exactly in state_type / state_min (-1024 -> 0) / state_row_update; the species differs exactly in species_id / spec_version / allowed_organ_types / mapping_spec_hash; check_relu_mapping_fields / check_relu_species_fields OK",
      Set(keys(occ)) == Set(keys(old)) && Set(k for k in keys(old) if occ[k] != old[k]) == Set(["schema", "species_id", oc, st]) &&
      Set(k for k in keys(old[oc]) if occ[oc][k] != old[oc][k]) == OCC_CHANGED_KEYS_RELU && Set(keys(occ[oc])) == Set(keys(old[oc])) &&
      [i for i in 1:9 if occ[oc]["step_head_order"][i] != old[oc]["step_head_order"][i]] == [5] &&
      Set(k for k in keys(old[st]) if occ[st][k] != old[st][k]) == S4_CHANGED_KEYS_RELU && Set(keys(occ[st])) == Set(keys(old[st])) &&
      (old[st]["state_min"], occ[st]["state_min"]) === (-1024, 0) &&
      Set(keys(spm)) == Set(keys(olds)) && Set(k for k in keys(olds) if spm[k] != olds[k]) == SPECIES_CHANGED_KEYS_RELU &&
      check_relu_mapping_fields(occ, old) && check_relu_species_fields(spm, olds) && spm["mapping_spec_hash"] == sha_file(PATH_MAPPING_RELU))
    to(f) = (o = deepcopy(occ); f(o); caught(() -> verify_contracts_s96h!(; occ = o), "CONTRACT"))
    ts(f) = (o = deepcopy(spm); f(o); caught(() -> verify_contracts_s96h!(; species = o), "CONTRACT"))
    t("tamper: ReLU contract state_min -1024 (S96-0e) / -1 / 1 / \"0\" / 0.0 / state_max 1023 / state_type Int16_q8 (S96-0e) / state_row_update (S96-0e) / state_row_update (fld) / h_init [1,0,0,0] / n_cost_mem 6 / q_scale 128 / step_head_order[5] (S96-0e) / step_head_order[6] edited / step_head_order[1] edited / patch_dir_tag S96-0e / S96-0g / t_cue 15 / t_dark 105 / d_cue 3 / d_total 12 / light_sum 169 / light_formula edited / patch_center_rule edited / jump count 15 / masked_value 1 / t_cue removed / extra [occlusion_schedule] / [internal_state_s4] key -> CONTRACT; untouched OK",
      to(o -> o[st]["state_min"] = -1024) && to(o -> o[st]["state_min"] = -1) && to(o -> o[st]["state_min"] = 1) &&
      to(o -> o[st]["state_min"] = "0") && to(o -> o[st]["state_min"] = 0.0) && to(o -> o[st]["state_max"] = 1023) &&
      to(o -> o[st]["state_type"] = old[st]["state_type"]) && to(o -> o[st]["state_row_update"] = old[st]["state_row_update"]) &&
      to(o -> o[st]["state_row_update"] = replace(o[st]["state_row_update"], "div(" => "fld(")) && to(o -> o[st]["h_init"] = [1, 0, 0, 0]) &&
      to(o -> o[st]["n_cost_mem"] = 6) && to(o -> o[st]["q_scale"] = 128) &&
      to(o -> o[oc]["step_head_order"][5] = old[oc]["step_head_order"][5]) && to(o -> o[oc]["step_head_order"][6] = "matter_step") &&
      to(o -> o[oc]["step_head_order"][1] = "set_patch_from_delayed_cue_fade_schedule") &&
      to(o -> o[oc]["patch_dir_tag"] = "S96-0e:patch_dir") && to(o -> o[oc]["patch_dir_tag"] = "S96-0g:patch_dir") &&
      to(o -> o[oc]["t_cue"] = 15) && to(o -> o[oc]["t_dark"] = 105) && to(o -> o[oc]["d_cue"] = 3) && to(o -> o[oc]["d_total"] = 12) &&
      to(o -> o[oc]["light_sum_1000"] = 169) && to(o -> o[oc]["light_formula"] *= " ") && to(o -> o[oc]["patch_center_rule"] *= " ") &&
      to(o -> o[oc]["patch_jump_count_total"] = 15) && to(o -> o[oc]["masked_value"] = 1) && to(o -> delete!(o[oc], "t_cue")) &&
      to(o -> o[oc]["extra"] = 1) && to(o -> o[st]["extra"] = 1) && !to(o -> nothing))
    t("tamper: ReLU contract schema (S96-0e) / species_id (S96-0e) / derived_from_mapping_sha256 / extra top-level key / sector4_tie_break edited / extra [inputs] key / index_s_E 2 / ctl move_cost_den 255 / outputs edited / read_timing edited -> CONTRACT",
      to(o -> o["schema"] = old["schema"]) && to(o -> o["species_id"] = KE.SPECIES_ID_CUE) &&
      to(o -> o["derived_from_mapping_sha256"] = "0"^64) && to(o -> o["extra"] = 1) &&
      to(o -> o["inputs"]["sector4_tie_break"] = "abs(dx) > abs(dy) ? (dx > 0 ? 1 : 2) : (dy > 0 ? 3 : 4)") &&
      to(o -> o["inputs"]["extra"] = 1) && to(o -> o["inputs"]["index_s_E"] = 2) &&
      to(o -> o["ctl_mapping_p22"]["move_cost_cell_per_l1_den"] = 255) && to(o -> o["outputs"]["extra"] = 1) &&
      to(o -> o["read_timing"] = "after_matter_step"))
    t("tamper: ReLU species id (S96-0e) / spec_version 0.5.3 / 0.5.4 / mapping_spec_hash (S96-0e mapping) / allowed_organ_types (S96-0e s4) / [lin30] only / derived_from_sha256 / ports / budget / dormancy / extra key -> CONTRACT; untouched OK",
      ts(o -> o["species_id"] = KE.SPECIES_ID_CUE) && ts(o -> o["spec_version"] = "0.5.3") && ts(o -> o["spec_version"] = "0.5.4") &&
      ts(o -> o["mapping_spec_hash"] = KE.SHA_MAPPING_CUE) && ts(o -> o["allowed_organ_types"] = olds["allowed_organ_types"]) &&
      ts(o -> o["allowed_organ_types"] = ["spatial_p22_cont_lin30"]) && ts(o -> o["derived_from_sha256"] = "0"^64) &&
      ts(o -> o["ports"]["inputs"] = ["s_E"]) && ts(o -> o["budget"]["ops_per_step"] = 10001) && ts(o -> o["dormancy"]["max_slots"] = 5) &&
      ts(o -> o["extra"] = "x") && !ts(o -> nothing))
    tg(f) = (p = deepcopy(pr.gs); f(p); caught(() -> config_check(p, expected_gs()), "CONFIG"))
    td(f) = (p = deepcopy(pr.dev); f(p); caught(() -> config_check(p, expected_dev()), "CONFIG"))
    xt = "exact_integer_table"; pg = "precheck_gates"; pv = "predicted_verdict"; dd = "diagnostics_definition"; mt = "meta"
    xkeys = sort(collect(keys(pr.gs[xt])))
    t("tamper: gs_precheck copies with each of the 40 table entries +1 (40/40) / -1 (40/40) / as Float64 (40/40) / removed (40/40) / an extra entry -> CONFIG",
      all(k -> tg(p -> p[xt][k] += 1), xkeys) && all(k -> tg(p -> p[xt][k] -= 1), xkeys) &&
      all(k -> tg(p -> p[xt][k] = Float64(p[xt][k])), xkeys) && all(k -> tg(p -> delete!(p[xt], k)), xkeys) &&
      tg(p -> p[xt]["buildup_0_step5"] = 1024) && length(xkeys) == 40)
    t("tamper: gs_precheck copies with headroom 12 / min_dir_match 5 / min_dark_arrivals 5 / intact nflip 0 / dsum 0 / synthetic_seed 969993 / chain index 7 / chain edited / 969993 not consumed / dev reserve edited / 3 definitions edited / 4 report flags false / extra contracts key / s96_0g_core sha / relu mapping sha (S96-0e) / species sha / unchanged 25 / new contracts 0 / freezes 27 / entries 87 / step1 entries 4 / d1 / emem / arrivals-gt-reset false / light_end / dark_end steps edited / 1e-9 as \"1e-9\" / ref_policy CUE2 / species_id (S96-0e) / organ_type (S96-0e s4) / design doc sha / approval / the 8 diagnostic predictions edited / verdict / section renamed -> CONFIG",
      tg(p -> p[pg]["headroom_num"] = 12) && tg(p -> p[pg]["min_dir_match_trials"] = 5) && tg(p -> p[pg]["min_dark_target_arrivals"] = 5) &&
      tg(p -> p[pg]["min_intact_emem_nflip"] = 0) && tg(p -> p[pg]["min_intact_emem_dsum"] = 0) && tg(p -> p[mt]["synthetic_seed"] = 969993) &&
      tg(p -> p[mt]["synthetic_seed_chain_index"] = 7) && tg(p -> p[mt]["synthetic_seed_chain"] = SEED_CHAIN[1:7]) &&
      tg(p -> p[mt]["consumed_s96_refused"] = CONSUMED_S96[1:10]) && tg(p -> p[mt]["dev_reserve_untouched_in_step1"] = [969005, 969006, 969007, 969009]) &&
      tg(p -> p[dd]["dark_arrival_definition"] *= " ") && tg(p -> p[dd]["emem_eval_definition"] *= " ") &&
      tg(p -> p[dd]["redepart_hazard_definition"] *= " ") && tg(p -> p[dd]["report_h_at_s40"] = false) &&
      tg(p -> p[dd]["report_dark_diagonal_commands"] = false) && tg(p -> p[dd]["report_redepart_wta_margins_all_4_dirs"] = false) &&
      tg(p -> p[dd]["report_emem_eligible_and_live_match"] = false) && tg(p -> p["contracts"]["extra"] = "x") &&
      tg(p -> p["contracts"]["s96_0g_core_jl"] = "0"^64) && tg(p -> p["contracts"][NEWC_ORDER[1]] = KE.SHA_MAPPING_CUE) &&
      tg(p -> p["contracts"][NEWC_ORDER[2]] = KE.SHA_SPECIES_CUE) && tg(p -> p[pg]["unchanged_ref_files"] = 25) &&
      tg(p -> p[pg]["new_contract_files"] = 0) && tg(p -> p[pg]["existing_freeze_files"] = 27) && tg(p -> p[pg]["existing_freeze_entries"] = 87) &&
      tg(p -> p[pg]["step1_freeze_entries"] = 4) && tg(p -> p[pg]["require_d1_zero_nonempty"] = false) &&
      tg(p -> p[pg]["require_emem_null_flip_zero"] = false) && tg(p -> p[pg]["require_dark_arrivals_gt_reset"] = false) &&
      tg(p -> p[pg]["light_end_steps"][8] = 896) && tg(p -> p[pg]["dark_end_steps"][8] = 998) &&
      tg(p -> p[pg]["max_cons_err"] = "1e-9") && tg(p -> p[mt]["ref_policy"] = "REF_MEM_S4_CUE2") &&
      tg(p -> p[mt]["species_id"] = KE.SPECIES_ID_CUE) && tg(p -> p[mt]["organ_type"] = K.ORGAN_TYPE_MEM) &&
      tg(p -> p[mt]["design_doc_sha256"] = "0"^64) && tg(p -> p[mt]["approval_id"] = "decisions-log #109 (S96-0g-1..S96-0g-5)") &&
      all(k -> tg(p -> p[pv][k] += 1), PRED_DIAG_KEYS) && all(k -> tg(p -> p[pv][k] -= 1), PRED_DIAG_KEYS) &&
      tg(p -> p[pv]["verdict"] = "GS_PRECHECK_FAIL") && tg(p -> p[pv]["gs_inplace"] = "FAIL") &&
      tg(p -> (p["inherited_s96g"] = pop!(p, "contracts"))) && !tg(p -> nothing))
    fp = "p22_delayed_cue_relu_mem_params"
    t("tamper: dev_predictions copies with state_min -1024 / 1 / state_max 1023 / ref_w_vis 223 / ref_w_self 252 / ref_w_lat -15 / 0 / ref_w_act_self 31 / ref_w_act_other -31 / n_cost_mem 6 / light_sum 169 / t_cue 8 / t_dark 112 / d_cue 5 / d_dark 5 / jump count 15 / patch_dir_tag S96-0g / pick_tag S96-0g / yoked_k_max 4 / mem_headroom 12 / extra key / dev seed / ref sha / s96_0g_core sha / s96_0g_core removed / new-contract sha (S96-0e) / new contract removed / chain / 969993 not consumed / step2 entries 4 / freezes 27 / entries 93 -> 92 / unchanged 25 / new contracts 0 / emem flag false / ref_policy CUE3 / organ_type (S96-0e s4) / section renamed -> CONFIG",
      td(p -> p[fp]["state_min"] = -1024) && td(p -> p[fp]["state_min"] = 1) && td(p -> p[fp]["state_max"] = 1023) &&
      td(p -> p[fp]["ref_w_vis"] = 223) && td(p -> p[fp]["ref_w_self"] = 252) && td(p -> p[fp]["ref_w_lat"] = -15) &&
      td(p -> p[fp]["ref_w_lat"] = 0) && td(p -> p[fp]["ref_w_act_self"] = 31) && td(p -> p[fp]["ref_w_act_other"] = -31) &&
      td(p -> p[fp]["n_cost_mem"] = 6) && td(p -> p[fp]["light_sum_1000"] = 169) && td(p -> p[fp]["t_cue"] = 8) &&
      td(p -> p[fp]["t_dark"] = 112) && td(p -> p[fp]["d_cue"] = 5) && td(p -> p[fp]["d_dark"] = 5) &&
      td(p -> p[fp]["patch_jump_count_total"] = 15) && td(p -> p[fp]["patch_dir_tag"] = "S96-0g:patch_dir") &&
      td(p -> p[fp]["pick_tag"] = "S96-0g:pick") && td(p -> p[fp]["yoked_k_max"] = 4) &&
      td(p -> p["gates"]["mem_headroom_num"] = 12) && td(p -> p["gates"]["extra"] = 1) &&
      td(p -> p["seeds"]["dev_seeds"] = [969005, 969006, 969007, 969009]) && td(p -> p["unchanged_refs"]["s95_3a_core_jl"] = "0"^64) &&
      td(p -> p["unchanged_refs"]["s96_0g_core_jl"] = "0"^64) && td(p -> delete!(p["unchanged_refs"], "s96_0g_core_jl")) &&
      td(p -> p["new_contracts"][NEWC_ORDER[1]] = KE.SHA_MAPPING_CUE) && td(p -> delete!(p["new_contracts"], NEWC_ORDER[2])) &&
      td(p -> p["seeds"]["synthetic_seed_chain"] = SEED_CHAIN[1:7]) && td(p -> p["seeds"]["consumed_s96_refused"] = CONSUMED_S96[1:10]) &&
      td(p -> p["gates"]["step2_freeze_entries"] = 4) && td(p -> p["gates"]["existing_freeze_files"] = 27) &&
      td(p -> p["gates"]["existing_freeze_entries"] = 92) && td(p -> p["gates"]["unchanged_ref_files"] = 25) &&
      td(p -> p["gates"]["new_contract_files"] = 0) && td(p -> p["gates"]["require_emem_null_flip_zero"] = false) &&
      td(p -> p["meta"]["ref_policy"] = "REF_MEM_S4_CUE3") && td(p -> p["meta"]["organ_type"] = K.ORGAN_TYPE_MEM) &&
      td(p -> (p["p22_delayed_cue_mem_params"] = pop!(p, fp))) && !td(p -> nothing))
    t("tamper: Lean with a wrong expected sha -> LEAN", caught(() -> lean_check(; expected = "0"^64), "LEAN"))
    return pr
end

function schedule_tests(t)
    L = [light_at_relu(s) for s in 0:999]
    t("light_at_relu (案 H-A == S960eCore.light_at_cue): sum 168, dark 832; home 0..39 light; trial k: s_k..s_k + 15 light, s_k + 16..s_k + 119 dark; == the relu-contract-rebuilt LIGHT_REF_RELU == S960eCore.LIGHT_REF_CUE; light / dark ends 55 + 120 j / 159 + 120 j",
      light_at_relu === KE.light_at_cue && sum(L) == 168 && count(==(0), L) == 832 && KE.verify_light_schedule_cue(light_at_relu; ref = LIGHT_REF_RELU) &&
      collect(LIGHT_REF_RELU) == L && LIGHT_REF_RELU == KE.LIGHT_REF_CUE &&
      L[1:40] == ones(Int, 40) && all(L[41+120j:56+120j] == ones(Int, 16) && L[57+120j:160+120j] == zeros(Int, 104) for j in 0:7) &&
      collect(LIGHT_END_STEPS_RELU) == [s for s in 0:998 if L[s+1] == 1 && L[s+2] == 0] &&
      collect(DARK_END_STEPS_RELU) == [s for s in 0:999 if L[s+1] == 0 && (s == 999 || L[s+2] == 1)] &&
      caught(() -> light_at_relu(1000), "LIGHT") && caught(() -> light_at_relu(-1), "LIGHT"))
    cyc = s -> light_at_relu(mod(s + 1, 1000)); lin = s -> s == 0 ? 1 : light_at_relu(s - 1)
    t("NC: 1-step shifted schedules (cyclic +1, delayed), the S96-0g fade light (t_cue 8), t_cue 17 -> LIGHT against LIGHT_REF_RELU",
      caught(() -> KE.verify_light_schedule_cue(cyc; ref = LIGHT_REF_RELU), "LIGHT") &&
      caught(() -> KE.verify_light_schedule_cue(lin; ref = LIGHT_REF_RELU), "LIGHT") &&
      caught(() -> KE.verify_light_schedule_cue(KG.light_at_fade; ref = LIGHT_REF_RELU), "LIGHT") &&
      caught(() -> KE.verify_light_schedule_cue(s -> s < 40 ? 1 : (((s - 40) % 120) < 17 ? 1 : 0); ref = LIGHT_REF_RELU), "LIGHT"))
    t("trial_start / trial_of (S960eCore's): s_k = 40 + 120 (k - 1); trial_of 0 / 39 / 40 / 159 / 160 / 999 == 0 / 0 / 1 / 1 / 2 / 8; k 0 / 9, s 1000 -> TRIAL",
      [trial_start(k) for k in 1:8] == collect(40:120:880) && [trial_of(s) for s in (0, 39, 40, 159, 160, 999)] == [0, 0, 1, 1, 2, 8] &&
      caught(() -> trial_start(0), "TRIAL") && caught(() -> trial_start(9), "TRIAL") && caught(() -> trial_of(1000), "TRIAL"))
    hand(seed, g, tag) = begin
        d = zeros(Int, 8); d[1] = Int(SC.derive_u32(tag, seed, g, 0) % 4) + 1
        for k in 2:8; r = [x for x in 1:4 if x != d[k-1]]; d[k] = r[Int(SC.derive_u32(tag, seed, g, k - 1) % 3) + 1]; end
        Tuple(d)
    end
    ds = [trial_patch_dirs_s96h(KEY, g) for g in 0:199]; dd = [make_donor_env_p22_s96h(KEY, g).trial_dirs for g in 0:199]
    de = [KE.trial_patch_dirs_s96e(KEY, g) for g in 0:199]; dg = [KG.trial_patch_dirs_s96g(KEY, g) for g in 0:199]
    pairs = Set((d[k], d[k+1]) for d in ds for k in 1:7)
    t("trial_patch_dirs_s96h (key $KEY, g 0..199) == hand (d_1 = U4 + 1, d_k = the (U3 + 1)-th of the 3 others ascending) for S96-0h:patch_dir / S96-0h:donor_patch_dir; d_k != d_{k-1}; d_1 hist $(join([count(d -> d[1] == v, ds) for v in 1:4], "/")); all 12 ordered pairs; donor differs in $(count(ds .!= dd))/200, S96-0e in $(count(ds .!= de))/200, S96-0g in $(count(ds .!= dg))/200",
      all(ds[g+1] == hand(KEY, g, "S96-0h:patch_dir") && dd[g+1] == hand(KEY, g, "S96-0h:donor_patch_dir") for g in 0:199) &&
      all(d[k+1] != d[k] for d in ds for k in 1:7) && all(v -> any(d -> d[1] == v, ds), 1:4) && length(pairs) == 12 &&
      count(ds .!= dd) >= 190 && count(ds .!= de) >= 190 && count(ds .!= dg) >= 190)
    tw = [(SC.derive_u32(TAGS_S96H[i], KEY, g, 1, 1), SC.derive_u32(KE.TAGS_S96E[i], KEY, g, 1, 1), SC.derive_u32(KG.TAGS_S96G[i], KEY, g, 1, 1))
          for i in 1:11 for g in 0:63]
    t("tag independence: the 11 S96-0h tags (all distinct, prefix S96-0h:, suffix == the S96-0e / S96-0g tag's) draw different words from their S96-0e and S96-0g twins ($(count(x -> x[1] == x[2] || x[1] == x[3], tw)) / $(length(tw)) equal)",
      length(unique(TAGS_S96H)) == 11 && all(startswith(x, "S96-0h:") for x in TAGS_S96H) &&
      [x[8:end] for x in TAGS_S96H] == [x[8:end] for x in KE.TAGS_S96E] == [x[8:end] for x in KG.TAGS_S96G] &&
      isempty(intersect(TAGS_S96H, KE.TAGS_S96E)) && isempty(intersect(TAGS_S96H, KG.TAGS_S96G)) &&
      count(x -> x[1] == x[2] || x[1] == x[3], tw) == 0)
    e = make_env_p22_s96h(KEY, 3); ed = make_donor_env_p22_s96h(KEY, 3)
    t("make_env_p22_s96h (key $KEY, g 3) == S960eCore.make_env_p22_delayed_cue(key, 3; tag = S96-0h:patch_dir) field by field (a CueEnv); centers == patch_centers_p22_delayed_cue(trial_dirs) (16 jumps); p_prev / p_cue / p_target chained; donor env from S96-0h:donor_patch_dir; base_env_cue",
      e isa CueEnv && e isa KE.CueEnv && e.trial_dirs == trial_patch_dirs_s96h(KEY, 3) &&
      all(getfield(e, f) == getfield(KE.make_env_p22_delayed_cue(KEY, 3; tag = "S96-0h:patch_dir"), f) for f in (:trial_dirs, :p_prev, :p_cue, :p_target, :prev_sites, :cue_sites, :target_sites)) &&
      e.env.dirs == e.trial_dirs[1:4] && e.env.centers == KE.patch_centers_p22_delayed_cue(e.trial_dirs) &&
      e.env.sites == [SC.patch_sites(c) for c in e.env.centers] && e.env.seed == KEY && e.env.g == 3 && KE.n_jumps(e.env.centers) == 16 &&
      e.p_prev[1] == HOME_CENTER && all(e.p_prev[k+1] == e.p_target[k] for k in 1:7) &&
      all(e.env.centers[trial_start(k)+1] == e.p_cue[k] && e.env.centers[trial_start(k)+T_TRIAL] == e.p_target[k] for k in 1:8) &&
      ed.trial_dirs == trial_patch_dirs_s96h(KEY, 3; tag = "S96-0h:donor_patch_dir") && KE.base_env_cue(e) === e.env)
    ks = [yoked_mem_k_s96h(KEY, g, sl) for g in 0:64 for sl in 1:24]
    t("yoked_mem_k_s96h == derive_u32(S96-0h:yoked_k) % 7 + 1, in 1..7, all 7 values seen ($(join([count(==(k), ks) for k in 1:7], "/"))); differs from the S96-0e draw somewhere",
      all(k -> 1 <= k <= 7, ks) && all(k -> k in ks, 1:7) &&
      yoked_mem_k_s96h(KEY, 3, 7) == Int(SC.derive_u32("S96-0h:yoked_k", KEY, 3, 7) % 7) + 1 &&
      any(yoked_mem_k_s96h(KEY, g, 1) != KE.yoked_mem_k_s96e(KEY, g, 1) for g in 0:64))
    h = HState[(Int16(s % 7), Int16(s % 5), Int16(s % 1024), Int16((3s) % 1024)) for s in 0:999]
    hy = shifted_h_self_s96h(h, KEY, 0, 1); k1 = yoked_mem_k_s96h(KEY, 0, 1)
    t("shifted_h_self_s96h == h_rec[S960eCore.yoked_mem_src_idx_cue(s, k = $k1) + 1] on all 1000 steps (light phase kept); length 999 refused",
      hy == [h[KE.yoked_mem_src_idx_cue(s, k1)+1] for s in 0:999] && all(light_at_relu(KE.yoked_mem_src_idx_cue(s, k1)) == light_at_relu(s) for s in 0:999) &&
      caught(() -> shifted_h_self_s96h(h[1:999], KEY, 0, 1), "YOKED-MEM"))
end

# The D-S96-0h r1.1 §1 P1 exact integer table of REF_MEM_S4_RELU (all 4 states, eval_lin90_s4_relu, s_intero 0): 40 entries.
function s4_table_relu()
    R = REF_MEM_S4_RELU
    hs(a...) = Tuple(Int16.(a))::HState
    st(h, v) = eval_lin90_s4_relu(R, (v[1], v[2], v[3], v[4], 0), h)[2]
    seq(h0, vs) = (h = h0; out = HState[]; for v in vs; h = st(h, v); push!(out, h); end; out)
    P = (1, 0, 0, 0); Z = (0, 0, 0, 0); cue(n) = [fill(P, n); fill(Z, 16 - n)]
    e1(v) = [Int(x[1]) for x in v]
    run_ge(v) = (i = findfirst(<(256), v); i === nothing ? length(v) : i - 1)
    bu = e1(seq(H0, fill(P, 40))); dec = e1(seq(hs(1024, 0, 0, 0), fill(Z, 160)))
    c4 = seq(H0, cue(4)); d4 = e1(seq(c4[end], fill(Z, 104)))
    c3 = seq(H0, cue(3)); d3 = e1(seq(c3[end], fill(Z, 104)))
    cn = seq(hs(0, 0, 0, 432), cue(4)); dn = e1(seq(cn[end], fill(Z, 104)))
    cw = seq(hs(0, 271, 0, 0), cue(4)); dw = e1(seq(cw[end], fill(Z, 104)))
    co = seq(hs(0, 0, 0, 271), cue(4)); dor = e1(seq(co[end], fill(Z, 104)))
    bs = seq(hs(1024, 1024, 0, 0), [Z])[1]; h280 = e1(seq(hs(280, 0, 0, 0), fill(Z, 7)))
    sat = findfirst(==(1024), bu); lt = findfirst(<(256), dec)
    thr = findfirst(hd -> eval_lin90_s4_relu(R, (0, 0, 0, 0, 1), hs(hd, 0, 0, 0))[1][1] == 1, 0:1024)
    return (tab = Dict("buildup_0_step1" => bu[1], "buildup_0_step2" => bu[2], "buildup_0_step3" => bu[3], "buildup_0_step4" => bu[4],
                       "buildup_0_sat_step" => sat, "buildup_0_sat_val" => bu[sat],
                       "decay_1024_last_ge256_step" => findlast(>=(256), dec), "decay_1024_first_lt256_step" => lt,
                       "decay_1024_first_lt256_val" => dec[lt], "decay_1024_104" => dec[104],
                       "cue4_neut12_h_end_e" => Int(c4[end][1]), "cue4_neut12_hold" => run_ge(d4), "cue4_neut12_at104_e" => d4[104],
                       "cue3_neut13_h_end_e" => Int(c3[end][1]), "cue3_neut13_hold" => run_ge(d3), "cue3_neut13_at104_e" => d3[104],
                       "contam432_step1_e" => Int(cn[1][1]), "contam432_step1_n" => Int(cn[1][4]),
                       "contam432_step2_e" => Int(cn[2][1]), "contam432_step2_n" => Int(cn[2][4]),
                       "contam432_step3_e" => Int(cn[3][1]), "contam432_step3_n" => Int(cn[3][4]),
                       "contam432_step4_e" => Int(cn[4][1]), "contam432_step4_n" => Int(cn[4][4]),
                       "contam432_4e12z_h_end_e" => Int(cn[end][1]), "contam432_4e12z_h_end_n" => Int(cn[end][4]),
                       "contam432_4e12z_hold" => run_ge(dn), "contam432_4e12z_at104_e" => dn[104],
                       "rev_w271_4e12z_h_end_e" => Int(cw[end][1]), "rev_w271_4e12z_h_end_w" => Int(cw[end][2]),
                       "rev_w271_4e12z_hold" => run_ge(dw), "rev_w271_4e12z_at104_e" => dw[104],
                       "orth_n271_4e12z_h_end_e" => Int(co[end][1]), "orth_n271_4e12z_h_end_n" => Int(co[end][4]),
                       "orth_n271_4e12z_hold" => run_ge(dor), "orth_n271_4e12z_at104_e" => dor[104],
                       "both_sat_1024_1z" => Int(bs[1]), "h0_280_7th_move_h6" => h280[6], "h0_280_8th_input_h7" => h280[7],
                       "dark_pursuit_threshold" => (0:1024)[thr]),
            bu = bu, dec = dec, c4 = c4, d4 = d4, c3 = c3, cn = cn, dn = dn, cw = cw, co = co, bs = bs,
            reads280 = [280; h280[1:6]], h280 = h280,
            off_axis_zero = all(h -> h[2] == h[3] == h[4] == 0, [seq(H0, fill(P, 40)); c4; c3; seq(hs(1024, 0, 0, 0), fill(Z, 160))]))
end
prg_param(k) = TOML.parsefile(PRED_DEV)["p22_delayed_cue_relu_mem_params"][k]

# REF_MEM_S4_RELU as written in D-S96-0h r1.1 §1 P1 (independent of s96_0h_core.jl): (row, col, value) of the 64 non-zero weights.
function relu_want()
    w = Set{Tuple{Int,Int,Int}}()
    for d in 1:4
        for j in 1:4; push!(w, (d, j, j == d ? 1024 : -128)); end
        push!(w, (d, 5, 192)); push!(w, (d, 6, -224))
        for m in 1:4; push!(w, (d, 6 + m, m == d ? 32 : -32)); end
        push!(w, (5 + d, d, 224)); push!(w, (5 + d, KC.opp_dir(d), -224))
        for m in 1:4; push!(w, (5 + d, 6 + m, m == d ? 253 : -16)); end
    end
    return w
end
# The existing references rebuilt independently: (action rows of REF_MEM_S4 / ORTH0) + state rows (w_vis own, -w_vis other or opposite, w_self).
function old_ref(wv, ws; orth::Bool = true)
    w = Set{Tuple{Int,Int,Int}}()
    for d in 1:4
        for j in 1:4; push!(w, (d, j, j == d ? 1024 : -128)); end
        push!(w, (d, 5, 192)); push!(w, (d, 6, -224)); push!(w, (d, 6 + d, 32)); push!(w, (5 + d, 6 + d, ws))
        if orth; push!(w, (5 + d, d, wv)); push!(w, (5 + d, KC.opp_dir(d), -wv))
        else; for j in 1:4; push!(w, (5 + d, j, j == d ? wv : -wv)); end
        end
    end
    return w
end
nzset(W) = Set((r, j, Int(W[lin90_idx(r, j)])) for r in 1:9 for j in 1:10 if W[lin90_idx(r, j)] != 0)
rand_states0(n) = [Tuple(Int16(Int(SC.derive_u32("S96-0h:unit_h0", KEY, i, b) % UInt32(1025))) for b in 1:4)::HState for i in 1:n]
swx(h::HState) = (h[2], h[1], h[3], h[4]); swy(h::HState) = (h[1], h[2], h[4], h[3])
swxi(x::NTuple{5,Int}) = (x[2], x[1], x[3], x[4], x[5]); swyi(x::NTuple{5,Int}) = (x[1], x[2], x[4], x[3], x[5])
swxc(c::NTuple{5,Int}) = (c[2], c[1], c[3], c[4], c[5]); swyc(c::NTuple{5,Int}) = (c[1], c[2], c[4], c[3], c[5])

function lin90_tests(t, prg)
    ins = all_inputs(); ext = ext_states(); mids = mid_states(); ext0 = ext0_states(); mid0 = mid0_states(); rnd = rand_states0(2000)
    R = REF_MEM_S4_RELU; O = KC.REF_MEM_S4_ORTH0
    t("REF_MEM_S4_RELU: the 64 non-zero weights are exactly D-S96-0h r1.1 §1 P1 (rows 1..4: +1024 / -128 x 3 vision, +192 intero, -224 bias, +32 own / -32 other 3 states; row 5 zero; rows 6..9: +224 own / -224 opposite / 0 orthogonal vision, 0 intero / bias, +253 own / -16 other 3 states); 40 in the action rows + 24 in the state rows (the §1 P1 split \"36 + 28\" does not add up to these rows; the total 64 does); Int16 within +-1024; == dev_predictions.toml ref_w_*",
      nzset(R) == relu_want() && length(nzset(R)) == 64 && count(i -> R[i] != 0, 1:50) == 40 && count(i -> R[i] != 0, 51:90) == 24 &&
      all(R[lin90_idx(5, j)] == 0 for j in 1:10) && validate_lin90(R) && R isa K.Lin90 &&
      (Int(R[lin90_idx(6, 1)]), Int(R[lin90_idx(6, 7)]), Int(R[lin90_idx(6, 8)]), Int(R[lin90_idx(1, 7)]), Int(R[lin90_idx(1, 8)])) ==
      (prg_param("ref_w_vis"), prg_param("ref_w_self"), prg_param("ref_w_lat"), prg_param("ref_w_act_self"), prg_param("ref_w_act_other")) ==
      (224, 253, -16, 32, -32))
    t("REF_MEM_S4_RELU vs REF_MEM_S4_ORTH0: vision / intero / bias columns of rows 1..5 identical (30 weights), the 4 x 4 action state block differs exactly at the 12 off-diagonal entries (0 -> -32); existing references untouched: REF_MEM_S4 (40, +-128 / 255), ORTH0 (40, +-128 / 0 / 255), CUE (192 / 250), CUE2 (224 / 253), CUE3 (224 / 251) == their independent rebuilds; REF_MEM_S4_RELU differs from each",
      all(R[lin90_idx(o, j)] == O[lin90_idx(o, j)] for o in 1:5 for j in 1:6) &&
      Set((o, m) for o in 1:4 for m in 1:4 if R[lin90_idx(o, 6 + m)] != O[lin90_idx(o, 6 + m)]) == Set((o, m) for o in 1:4 for m in 1:4 if o != m) &&
      nzset(K.REF_MEM_S4) == old_ref(128, 255; orth = false) && nzset(O) == old_ref(128, 255) && nzset(KE.REF_MEM_S4_CUE) == old_ref(192, 250) &&
      nzset(KF.REF_MEM_S4_CUE2) == old_ref(224, 253) && nzset(KG.REF_MEM_S4_CUE3) == old_ref(224, 251) &&
      all(W -> W != R, (K.REF_MEM_S4, O, KE.REF_MEM_S4_CUE, KF.REF_MEM_S4_CUE2, KG.REF_MEM_S4_CUE3)))
    tb = s4_table_relu(); pt = prg["exact_integer_table"]
    for k in sort(collect(keys(pt))); say(@sprintf("  %-30s computed %6d  predicted %6d", k, tb.tab[k], pt[k])); end
    say("  buildup from H0 steps 1..6: $(tb.bu[1:6]); 4E + 12Z h_end $(tb.c4[end]) then dark $(tb.d4[1:4])..$(tb.d4[104]); contam N=432 4 steps $(tb.cn[1:4]) -> 16-step end $(tb.cn[end]); rev W=271 end $(tb.cw[end]); orth N=271 end $(tb.co[end]); both 1024 + 1Z $(tb.bs); reads from 280: $(tb.reads280), h_7 $(tb.h280[7])")
    t("exact integer table: all 40 entries of [exact_integer_table] == s4_table_relu() (eval_lin90_s4_relu, div toward zero, all 4 states) incl. (0,0,0,432) 4E: (197,426) -> (392,408) -> (585,378) -> (778,337) and the 16-step end (594,0,0,0); decay monotone, >= 256 on steps 1..107, 255 at 108; the 7 pre-update reads from 280 == [280, 276, 272, 268, 264, 260, 256], h_7 = 253; dark pursuit threshold 256; single-axis runs keep the 3 other states at 0",
      length(pt) == 40 && Set(keys(tb.tab)) == Set(keys(pt)) && all(tb.tab[k] == pt[k] && typeof(tb.tab[k]) == typeof(pt[k]) for k in keys(pt)) &&
      [(Int(h[1]), Int(h[4])) for h in tb.cn[1:4]] == [(197, 426), (392, 408), (585, 378), (778, 337)] &&
      tb.cn[end] == (Int16(594), Int16(0), Int16(0), Int16(0)) && all(h -> h[2] == 0 && h[3] == 0, tb.cn) &&
      issorted(tb.dec; rev = true) && all(>=(256), tb.dec[1:107]) && tb.dec[108] == 255 && tb.off_axis_zero &&
      tb.reads280 == [280, 276, 272, 268, 264, 260, 256] && tb.h280[7] == 253 && tb.tab["dark_pursuit_threshold"] == 256 &&
      tb.bs == (Int16(948), Int16(948), Int16(0), Int16(0)))
    # §1 P1 properties 1..4 on all 512 = 32 inputs x {0, 1024}^4.
    lo = typemax(Int); hi_o = typemin(Int); hi_s = typemin(Int); okh = true; oksem = true; okq = true
    for x in ins, h in ext0
        u = lin90_u_s4(R, x, h); c, _ = eval_lin90_s4_relu(R, x, h); v = vis4(x)
        for d in 1:4
            u[d] % 256 == 0 || (okq = false)
            q = Int(div(u[d], 256))
            if v[d] == 1; lo = min(lo, q)
            elseif v != (0, 0, 0, 0); hi_o = max(hi_o, q)
            elseif x[5] == 0; hi_s = max(hi_s, q)
            else; okh &= u[d] == -8192 + 32 * wta_margin(h, d)
            end
            oksem &= c[d] == (v != (0, 0, 0, 0) ? v[d] : (x[5] == 1 && wta_margin(h, d) >= 256 ? 1 : 0))
        end
        oksem &= c[5] == 0
    end
    say("  action bounds (q8 = u / 256) over 32 inputs x {0, 1024}^4: light own min $lo, light other max $hi_o, dark sated max $hi_s")
    t("REF_MEM_S4_RELU action rows on all 512 (32 inputs x {0, 1024}^4): light s_d = 1 min +32, light s_d = 0 (other vision on) max -32, dark sated max -96 (ctl (0,0,0,0,0)), dark hungry u_d == -8192 + 32 wta_margin(h, d); ctl = vis (vis != 0), [wta_margin >= 256] (dark, hungry), 0 (dark, sated); brake 0",
      lo == 32 && hi_o == -32 && hi_s == -96 && okh && oksem && okq)
    states0 = [ext0; mid0; rnd]
    nd2 = 0; okw = true; nfire = 0
    for h in states0
        c = eval_lin90_s4_relu(R, (0, 0, 0, 0, 1), h)[1]; nf = count(d -> c[d] == 1, 1:4)
        nd2 += nf >= 2; nfire += nf == 1
        okw &= all(c[d] == Int(wta_margin(h, d) >= 256) for d in 1:4) && c[5] == 0 &&
               eval_lin90_s4_relu(R, (0, 0, 0, 0, 0), h)[1] == (0, 0, 0, 0, 0)
    end
    t("REF_MEM_S4_RELU dark hungry strict WTA on $(length(states0)) states in [0, 1024]^4 ({0,1024}^4, 512 mid, 2000 pseudo-random): ctl_d == [wta_margin(h, d) >= 256], 2 directions at once $nd2 times (single direction $nfire), sated (0,0,0,0,0)",
      okw && nd2 == 0 && nfire > 0)
    okeq = all(begin
                   c, hn = eval_lin90_s4_relu(R, x, h); cx, hx = eval_lin90_s4_relu(R, swxi(x), swx(h)); cy, hy = eval_lin90_s4_relu(R, swyi(x), swy(h))
                   cx == swxc(c) && hx == swx(hn) && cy == swyc(c) && hy == swy(hn)
               end for x in ins for h in states0)
    t("REF_MEM_S4_RELU swap_x (E <-> W) / swap_y (S <-> N) equivariance on 32 inputs x $(length(states0)) states: eval(swap inp, swap h) == swap(eval(inp, h)) for ctl and h'", okeq)
    st_ok = all(begin
                    u = lin90_u_s4(R, x, h); _, hn = eval_lin90_s4_relu(R, x, h); v = vis4(x)
                    all(begin
                            ur = 256 * (224 * v[d] - 224 * v[KC.opp_dir(d)]) + 253 * Int(h[d]) - 16 * sum(Int(h[m]) for m in 1:4 if m != d)
                            u[5+d] == ur && Int(hn[d]) == clamp(div(ur, 256), 0, 1024)
                        end for d in 1:4)
                end for x in ins for h in states0)
    t("REF_MEM_S4_RELU state rows on 32 inputs x $(length(states0)) states: u = 256 (224 s_d - 224 s_opp(d)) + 253 h_d - 16 sum_{m != d} h_m, h' = clamp(div(u, 256), 0, 1024)", st_ok)
    # §1 P3.1 backward compatibility (state_min = -1024 == the frozen S960bCore.eval_lin90_s4) and the evaluator reference.
    Ws = [R, O, W90_ZERO, REF_MEM_S4, KE.REF_MEM_S4_CUE, KF.REF_MEM_S4_CUE2, W_REF90, (make_listed_nomem(b) for b in LISTED_NOMEM_18)...,
          (mutate_lin90_s96h(R, KEY, 0, 1, k; force_act = true, force_mem = true)[1] for k in 1:20)...,
          (mutate_lin90_s96h(O, KEY, 1, 2, k; force_act = true, force_mem = true)[1] for k in 1:10)...,
          ntuple(i -> Int16(i % 2 == 0 ? 1024 : -1024), 90), ntuple(i -> Int16(((i * 37) % 2049) - 1024), 90)]
    sgn = [ext; mids; [Tuple(Int16(2x - 1024) for x in h)::HState for h in rnd[1:200]]]
    t("backward compatibility: eval_lin90_s4_relu(...; state_min = -1024) === S960bCore.eval_lin90_s4 (ctl and h' bit for bit) on $(length(Ws)) weight sets (REF_MEM_S4_RELU, ORTH0, W90_ZERO, REF_MEM_S4, CUE, CUE2, W_REF90, 18 listed, 30 S96-0h mutants, 2 extremal) x 32 inputs x $(length(sgn)) signed states",
      all(eval_lin90_s4_relu(W, x, h; state_min = -1024) === eval_lin90_s4(W, x, h) for W in Ws for x in ins for h in sgn))
    t("eval_lin90_s4_relu == eval_lin90_s4_relu_ref (independent 9 x 10 matrix product, fld-based toward-zero rounding) for state_min 0 ($(length(states0)) nonnegative states) and -1024 ($(length(sgn)) signed states) on the $(length(Ws)) weight sets x 32 inputs",
      all(eval_lin90_s4_relu(W, x, h) === eval_lin90_s4_relu_ref(W, x, h) for W in Ws for x in ins for h in [ext0; mid0; rnd[1:200]]) &&
      all(eval_lin90_s4_relu(W, x, h; state_min = -1024) === eval_lin90_s4_relu_ref(W, x, h; state_min = -1024) for W in Ws for x in ins for h in sgn))
    t("ReLU == signed max(0, .): on nonnegative states h'_relu == max.(0, h'_signed) and ctl identical for the $(length(Ws)) weight sets x 32 inputs x $(length(states0)) states",
      all(begin
              c1, h1 = eval_lin90_s4_relu(W, x, h); c2, h2 = eval_lin90_s4(W, x, h)
              c1 == c2 && h1 == ntuple(d -> max(Int16(0), h2[d]), 4)
          end for W in Ws for x in ins for h in [ext0; mid0; rnd[1:200]]))
    # Boundaries: action rows u_o = 0 (rows 1..4 -> 1, row 5 -> 0) and +-1 around it; state rows u_r in {-257, ..., 256} (div toward 0).
    bW(o, a, w) = B.mk90(v -> (v[lin90_idx(o, 1)] = a; v[lin90_idx(o, 7)] = w))     # u_o = 256 a x_1 + w h_1
    hE(c) = (Int16(c), Int16(0), Int16(0), Int16(0))
    okb = true; bl = String[]
    for o in 1:5, (c, want) in ((256, 0), (255, 1), (257, -1))           # u_o = 256 - c with a = 1, w = -1
        W = bW(o, 1, -1)
        for sm in (0, -1024)
            cr = eval_lin90_s4_relu(W, (1, 0, 0, 0, 0), hE(c); state_min = sm)[1]
            cf = eval_lin90_s4(W, (1, 0, 0, 0, 0), hE(c))[1]
            ex = o <= 4 ? Int(want >= 0) : Int(want > 0)
            okb &= cr[o] == ex && cr == cf && lin90_u_s4(W, (1, 0, 0, 0, 0), hE(c))[o] == want
        end
    end
    push!(bl, "action u_o in {-1, 0, +1}: rows 1..4 -> 0/1/1, row 5 -> 0/0/1")
    okd = true; tgt = Dict(-257 => -1, -256 => -1, -255 => 0, -1 => 0, 0 => 0, 1 => 0, 255 => 0, 256 => 1)
    for (u, q) in tgt, d in 1:4
        W1 = B.mk90(v -> (v[lin90_idx(5 + d, 7)] = 1))                       # u_{5+d} = h_1 (signed fixture, h_1 = u)
        hs1 = (Int16(u), Int16(0), Int16(0), Int16(0))
        r1 = eval_lin90_s4_relu(W1, (0, 0, 0, 0, 0), hs1; state_min = -1024); f1 = eval_lin90_s4(W1, (0, 0, 0, 0, 0), hs1)
        # the nonnegative fixture: u = 256 b + w c with c >= 0 (b in {-1, 0, 1}, w = +-1 or 255)
        b, w, c = u == -257 ? (-1, -1, 1) : u == -256 ? (-1, 0, 0) : u == -255 ? (-1, 1, 1) : u == -1 ? (0, -1, 1) :
                  u == 0 ? (0, 0, 0) : u == 1 ? (0, 1, 1) : u == 255 ? (0, 255, 1) : (1, 0, 0)
        W2 = B.mk90(v -> (v[lin90_idx(5 + d, 6)] = b; v[lin90_idx(5 + d, 7)] = w))
        hs2 = (Int16(c), Int16(0), Int16(0), Int16(0))
        r2 = eval_lin90_s4_relu(W2, (0, 0, 0, 0, 0), hs2); f2 = eval_lin90_s4(W2, (0, 0, 0, 0, 0), hs2)
        okd &= lin90_u_s4(W1, (0, 0, 0, 0, 0), hs1)[5+d] == u && lin90_u_s4(W2, (0, 0, 0, 0, 0), hs2)[5+d] == u &&
               r1 === f1 && Int(r1[2][d]) == q && Int(f2[2][d]) == q && Int(r2[2][d]) == max(0, q) && r2[1] == f2[1] &&
               r2 === eval_lin90_s4_relu_ref(W2, (0, 0, 0, 0, 0), hs2)
    end
    t("boundaries (state_min -1024 == frozen, state_min 0 == max(0, .)): action rows u_o = -1 / 0 / +1 -> rows 1..4 ctl 0 / 1 / 1 and row 5 ctl 0 / 0 / 1 (o = 1..5, both state_min); state rows u_r in {-257, -256, -255, -1, 0, 1, 255, 256} -> div toward zero {-1, -1, 0, 0, 0, 0, 0, 1} (signed, bit-equal to eval_lin90_s4) and {0, 0, 0, 0, 0, 0, 0, 1} under the ReLU clamp (d = 1..4)",
      okb && okd)
    t("W90_ZERO under ReLU: ctl (1,1,1,1,0) -> (0,0), h' = H0 on 32 inputs x $(length(states0)) nonnegative states; Int16 clamp at 1024 / 0 (all-1024 weights h = 1024 -> 1024; all -1024 weights -> 0, not -1024)",
      all(eval_lin90_s4_relu(W90_ZERO, x, h) == ((1, 1, 1, 1, 0), K.H0) for x in ins for h in states0) &&
      eval_lin90_s4_relu(ntuple(_ -> Int16(1024), 90), (1, 1, 1, 1, 1), ext0[16])[2] == (Int16(1024), Int16(1024), Int16(1024), Int16(1024)) &&
      eval_lin90_s4_relu(ntuple(_ -> Int16(-1024), 90), (1, 1, 1, 1, 1), ext0[16])[2] == K.H0 &&
      eval_lin90_s4_relu(ntuple(_ -> Int16(-1024), 90), (1, 1, 1, 1, 1), ext0[16]; state_min = -1024)[2] == (Int16(-1024), Int16(-1024), Int16(-1024), Int16(-1024)))
    okl = true; nchk = 0
    for b in LISTED_NOMEM_18
        W = make_listed_nomem(b)
        okl &= all(W[lin90_idx(r, j)] == 0 for r in 6:9 for j in 1:10) && all(W[lin90_idx(r, j)] == 0 for r in 1:5 for j in 7:10)
        for x in ins, h in [ext0; mid0]
            c, hn = eval_lin90_s4_relu(W, x, h); nchk += 1
            okl &= hn == K.H0 && (vis4(x) != (0, 0, 0, 0) ? c == eval_lin30(W_REF_TRACK_P22, x) : c == listed_dark_ctl(b, x[5]))
        end
    end
    t("LISTED_NOMEM_18 under eval_lin90_s4_relu ($nchk evaluations): vis != 0 -> ctl == W_REF_TRACK_P22 exactly; vis == 0 -> the intended dark ctl; h' = H0; no memory weights",
      okl && length(LISTED_NOMEM_18) == 18 && allunique(LISTED_NOMEM_18))
    t("embed_lin30: eval_lin90_s4_relu(embed(W)) == (eval_lin30(W), H0) for W_REF_TRACK_P22, W_ZERO and 40 S95-2 mutants on 32 x $(length(ext0) + length(mid0))",
      all(eval_lin90_s4_relu(embed_lin30(W), x, h) == (eval_lin30(W, x), K.H0)
          for W in (W_REF_TRACK_P22, W_ZERO, (S952Core.mutate_lin30(W_REF_TRACK_P22, KEY, 0, 1, k; force = true)[1] for k in 1:40)...)
          for x in ins for h in [ext0; mid0]))
    bad = Base.setindex(W90_ZERO, Int16(1025), 13)
    hm1 = (Int16(0), Int16(-1), Int16(0), Int16(0)); h1025 = (Int16(0), Int16(1025), Int16(0), Int16(0))
    t("refusals (both evaluators): state_min 1 / -1 / 1024 / -1025 / 0.0 -> LIN90; h_prev -1 under state_min 0 -> LIN90 (accepted under -1024); 1025 / -1025 -> LIN90; input 2 -> LIN90; Int state tuple -> LIN90; a 1025 weight -> LIN90 (validate, mutate_lin90_s96h); Lin30 as Lin90 -> LIN90",
      all(f -> all(sm -> caught(() -> f(R, (0, 0, 0, 0, 0), K.H0; state_min = sm), "LIN90"), (1, -1, 1024, -1025, 0.0)) &&
               caught(() -> f(R, (0, 0, 0, 0, 0), hm1), "LIN90") && f(R, (0, 0, 0, 0, 0), hm1; state_min = -1024) isa Tuple &&
               caught(() -> f(R, (0, 0, 0, 0, 0), h1025), "LIN90") && caught(() -> f(R, (0, 0, 0, 0, 0), h1025; state_min = -1024), "LIN90") &&
               caught(() -> f(R, (0, 0, 0, 0, 0), (Int16(-1025), Int16(0), Int16(0), Int16(0)); state_min = -1024), "LIN90") &&
               caught(() -> f(R, (2, 0, 0, 0, 0), K.H0), "LIN90") && caught(() -> f(R, (0, 0, 0, 0, 0), (0, 0, 0, 0)), "LIN90"),
          (eval_lin90_s4_relu, eval_lin90_s4_relu_ref)) &&
      caught(() -> validate_lin90(bad), "LIN90") && caught(() -> mutate_lin90_s96h(bad, KEY, 0, 1, 1), "LIN90") &&
      caught(() -> validate_lin90(W_ZERO), "LIN90"))
    t("wta_margin(h, d) == h_d - sum_{m != d} h_m (e.g. (778,0,0,337): E 441, W -1115, S -1115, N -441); assert_nonneg_trajectory! accepts [0, 1024] and refuses -1 / 1025 in h_in or h_cur -> RELU",
      ntuple(d -> wta_margin((Int16(778), Int16(0), Int16(0), Int16(337)), d), 4) == (441, -1115, -1115, -441) &&
      all(wta_margin(h, d) == Int(h[d]) - sum(Int(h[m]) for m in 1:4 if m != d) for h in states0 for d in 1:4) &&
      relu_nonneg_fixture_ok())
end
# assert_nonneg_trajectory! on synthetic MemResults (no episode).
function relu_nonneg_fixture_ok()
    mk(hin, hcur) = MemResult(SC.EpResult("FIX", length(hin), SC.SporeRec[], 0, NTuple{4,Int}[], 0.0, SC.Metrics(), "", 0), C3.MoveStats(),
                              NTuple{2,Int}[], NTuple{4,Int}[], Int[], hin, hcur, NTuple{5,Int}[], 0, nothing)
    good = HState[(Int16(0), Int16(1024), Int16(5), Int16(0)) for _ in 1:3]
    neg = copy(good); neg[2] = (Int16(0), Int16(-1), Int16(0), Int16(0))
    big = copy(good); big[3] = (Int16(1025), Int16(0), Int16(0), Int16(0))
    return assert_nonneg_trajectory!(mk(good, good)) && caught(() -> assert_nonneg_trajectory!(mk(neg, good)), "RELU") &&
           caught(() -> assert_nonneg_trajectory!(mk(good, neg)), "RELU") && caught(() -> assert_nonneg_trajectory!(mk(big, good)), "RELU") &&
           caught(() -> assert_nonneg_trajectory!(mk(good, big)), "RELU")
end

function mutation_tests(t)
    P = REF_MEM_S4_RELU
    ga(k) = SC.derive_u32("S96-0h:mut_act_gate", KEY, 0, 1, k); gm(k) = SC.derive_u32("S96-0h:mut_mem_gate", KEY, 0, 1, k)
    na = 0; nmm = 0; nb = 0; eqv = true; rows_ok = true; alg = true; os = zeros(Int, 5); rs = zeros(Int, 4)
    for k in 1:1000
        Wc, i = mutate_lin90_s96h(P, KEY, 0, 1, k)
        eqv &= i.act == ((ga(k) >> 30) == 0) && i.mem == ((gm(k) >> 30) == 0)
        na += i.act; nmm += i.mem; nb += i.act && i.mem
        if i.act
            os[i.o] += 1
            alg &= i.o == S952Core.draw_row_from(att -> SC.derive_u32("S96-0h:mut_act_row", KEY, 0, 1, k, att))[1]
        else
            alg &= i.o == 0
        end
        if i.mem
            rs[i.r-5] += 1
            alg &= i.r == 6 + Int(SC.derive_u32("S96-0h:mut_mem_row", KEY, 0, 1, k) % 4)
        else
            alg &= i.r == 0
        end
        (i.act || i.mem) || (alg &= Wc === P)
        rows_ok &= all(Wc[lin90_idx(r, j)] == P[lin90_idx(r, j)] for r in 1:9 if r != i.o && r != i.r for j in 1:10) &&
                   (i.o == 0 || 1 <= i.o <= 5) && (i.r == 0 || 6 <= i.r <= 9)
    end
    t("gates: act == ((u_act >> 30) == 0), mem == ((u_mem >> 30) == 0) on 1000 trials; act $na, mem $nmm (in [190, 310]), both $nb (independent, in [30, 100])",
      eqv && 190 <= na <= 310 && 190 <= nmm <= 310 && 30 <= nb <= 100)
    t("rows: action row o == S952Core.draw_row_from(S96-0h:mut_act_row) in 1..5 ($(join(os, "/"))); memory row r == 6 + u % 4 in 6..9 ($(join(rs, "/"))); others unchanged",
      alg && rows_ok && all(>(0), os) && all(>(0), rs))
    u4 = [Int(SC.derive_u32("S96-0h:mut_mem_row", KEY, 1, 2, k) % 4) for k in 1:4000]
    t("U4: 2^32 % 4 == 0 (no rejection needed); 4000 draws per value $(join([count(==(v), u4) for v in 0:3], "/")) (in [900, 1100])",
      UInt64(2)^32 % 4 == 0 && all(900 <= count(==(v), u4) <= 1100 for v in 0:3))
    Wc, i = mutate_lin90_s96h(W90_ZERO, KEY, 2, 3, 4; force_act = true, force_mem = true)
    ihd(tag, r, j) = sum(S952Core.draw_u33_from(att -> SC.derive_u32(tag, KEY, 2, 3, 4, r, j, m, att))[1] for m in 1:4)
    t("forced child == hand Irwin-Hall (IH_K 4, U33 - 16) on its action row $(i.o) (S96-0h:mut_act_val) and memory row $(i.r) (S96-0h:mut_mem_val)",
      i.act && i.mem && all(Wc[lin90_idx(i.o, j)] == ihd("S96-0h:mut_act_val", i.o, j) for j in 1:10) &&
      all(Wc[lin90_idx(i.r, j)] == ihd("S96-0h:mut_mem_val", i.r, j) for j in 1:10) &&
      all(abs(Wc[lin90_idx(r, j)]) <= 64 for r in (i.o, i.r) for j in 1:10))
    cl = true
    for k in 1:30, v in (Int16(1024), Int16(-1024))
        W0c, i0 = mutate_lin90_s96h(W90_ZERO, KEY, 3, 2, k; force_act = true, force_mem = true)
        Wc, i1 = mutate_lin90_s96h(ntuple(_ -> v, 90), KEY, 3, 2, k; force_act = true, force_mem = true)
        cl &= i0 == i1 && all(-1024 <= x <= 1024 for x in Wc) &&
              all(Wc[lin90_idx(r, j)] == clamp(Int(v) + Int(W0c[lin90_idx(r, j)]), -1024, 1024) for r in (i1.o, i1.r) for j in 1:10)
    end
    t("+-1024 clamp: all-1024 / all-(-1024) parents stay in range, mutated rows == clamp(W + d)", cl)
    fa = all(mutate_lin90_s96h(P, KEY, 0, 1, k; force_act = true)[2].act for k in 1:50)
    fm = all(mutate_lin90_s96h(P, KEY, 0, 1, k; force_mem = true)[2].mem for k in 1:50)
    t("force_act / force_mem always mutate their part", fa && fm)
    g9 = [ga(k) for k in 1:200]; g3 = [SC.derive_u32("S95-3a:mut_gate", KEY, 0, 1, k) for k in 1:200]
    gb = [SC.derive_u32("S96-0b:mut_act_gate", KEY, 0, 1, k) for k in 1:200]; ge = [SC.derive_u32("S96-0e:mut_act_gate", KEY, 0, 1, k) for k in 1:200]
    gg = [SC.derive_u32("S96-0g:mut_act_gate", KEY, 0, 1, k) for k in 1:200]
    nde = count(k -> mutate_lin90_s96h(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1] !=
                     KE.mutate_lin90_s96e(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1], 1:100)
    ndg = count(k -> mutate_lin90_s96h(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1] !=
                     KG.mutate_lin90_s96g(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1], 1:100)
    ndiff = count(k -> mutate_lin90_s96h(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1] !=
                       K.mutate_lin90_s96b(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1], 1:100)
    t("tag independence: S96-0h:mut_act_gate vs S96-0h:mut_mem_gate vs S95-3a:mut_gate vs S96-0b / S96-0e / S96-0g:mut_act_gate words differ (200 draws); forced children of mutate_lin90_s96h != mutate_lin90_s96b ($ndiff/100), != mutate_lin90_s96e ($nde/100), != mutate_lin90_s96g ($ndg/100); 11 distinct S96-0h tags",
      count(g9 .== [gm(k) for k in 1:200]) == 0 && count(g9 .== g3) == 0 && count(g9 .== gb) == 0 && count(g9 .== ge) == 0 &&
      count(g9 .== gg) == 0 && ndiff == 100 && nde == 100 && ndg == 100 &&
      length(unique(TAGS_S96H)) == 11 && all(startswith(x, "S96-0h:") for x in TAGS_S96H))
end

function probe_tests(t)
    Q = Rational{BigInt}
    a = aggregate_mem_probe([(4, 2, 1, 3), (0, 0, 0, 0), (6, 6, -3, 6)]); a0 = aggregate_mem_probe(NTuple{4,Int}[])
    t("aggregate_mem_probe: [(4,2,1,3), (0,0,0,0), (6,6,-3,6)] -> n 10, flip 4/5, delta -1/5, equiv 9/10 (Rational{BigInt}); empty -> nothing; malformed -> PROBE",
      a.n == 10 && a.flip_q == Q(4, 5) && a.delta_q == Q(-1, 5) && a.equiv_q == Q(9, 10) && a.flip_q isa Q &&
      a0.n == 0 && a0.flip_q === nothing && caught(() -> aggregate_mem_probe([(2, 3, 0, 0)]), "PROBE") &&
      caught(() -> aggregate_mem_probe([(3, 1, 2, 0)]), "PROBE"))
    c0 = (5, 7)
    t("diagnostics helpers: axis_rel in -11..12 (E/W/S/N signs, torus wrap +12 / -11), dir_match_h (unique argmax == d_k and >= 256)",
      K.axis_rel(SC.site(6, 7), c0, 1) == 1 && K.axis_rel(SC.site(6, 7), c0, 2) == -1 && K.axis_rel(SC.site(5, 9), c0, 3) == 2 &&
      K.axis_rel(SC.site(5, 9), c0, 4) == -2 && K.axis_rel(SC.site(17, 7), c0, 1) == 12 && K.axis_rel(SC.site(18, 7), c0, 1) == -11 &&
      K.axis_rel(SC.site(5, 7), c0, 4) == 0 &&
      dir_match_h((Int16(300), Int16(0), Int16(0), Int16(0)), 1) && !dir_match_h((Int16(255), Int16(0), Int16(0), Int16(0)), 1) &&
      !dir_match_h((Int16(300), Int16(300), Int16(0), Int16(0)), 1) && !dir_match_h((Int16(300), Int16(400), Int16(0), Int16(0)), 1) &&
      dir_match_h((Int16(-5), Int16(0), Int16(0), Int16(256)), 4))
    R = REF_MEM_S4_RELU; E = (1, 0, 0, 0); Wd = (0, 1, 0, 0); S = (0, 0, 1, 0); Z = ZV
    p1 = probe_mem_history_axes_relu_hungry(R, [(E, 0) for _ in 1:2], 1)
    p0 = probe_mem_history_axes_relu_hungry(R, [(E, 0)], 1)
    p2 = probe_mem_history_axes_relu_hungry(R, [(E, 0) for _ in 1:2], 0)
    p4 = probe_mem_history_axes_relu_hungry(R, [(E, 0), (Wd, 0)], 1)
    say("  hand REF_MEM_S4_RELU: [E x2] si1 -> h_eval $(Int.(p1.h_eval)) y $(p1.x.y) swapX $(p1.x.y_swap); [E x1] -> y $(p0.x.y); [E, W] -> h_eval $(Int.(p4.h_eval)) y $(p4.vel)")
    t("E_mem' hand (ReLU): [E x2] si 1 (h = (445,0,0,0), margin 445 >= 256) -> y (1,0), swapX (-1,0): x flip 1 dir +1 equiv 1, y excluded; [E x1] (224 < 256) -> (0,0) flip 0; [E x2] sated -> (0,0); [E, W] -> h_eval (0,210,0,0) (the W cue erases E), both axes excluded (bias 0)",
      p1.h_eval == hst(445, 0, 0, 0) && p1.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 0), y_swap = (-1, 0)) && !p1.y.included &&
      p0.x == (included = true, flip = 0, dir = 0, equiv = 1, y = (0, 0), y_swap = (0, 0)) &&
      p2.x == (included = true, flip = 0, dir = 0, equiv = 1, y = (0, 0), y_swap = (0, 0)) &&
      !p4.x.included && !p4.y.included && p4.bias == (0, 0) && p4.h_eval == hst(0, 210, 0, 0))
end

# ================================================================ REF_MEM_S4_RELU on the real command path (§1 P1)
hst(a...) = Tuple(Int16.(a))::HState
# State trajectory of W from H0 over (vision, s_intero) heads under the ReLU evaluator (pure function, no episode).
function h_series(W, seq)
    h = K.H0; out = HState[]
    for (v, si) in seq; _, h = eval_lin90_s4_relu(W, (v..., si), h); push!(out, h); end
    return out
end
spore_at(st) = SC.SporeRec(st, (1, 1, 1), ((0, 0), (0, 1), (1, 0)), (0.5, 0.5, 0.5), 1, 0.25)
# A synthetic MemResult on a CueEnv (pure eval_lin90_s4_relu rollout, no World, no episode): light heads see vis_fn(s, d), d the
# head's trial direction (d_1 for s < 40); s_intero si_fn(s); head records heads_fn(s); spores (records only) at the given steps.
function synth_relu(W, e, vis_fn; steps = SC.T_GEN, si_fn = s -> 1, heads_fn = s -> (0, false, false, false), spores = Int[])
    vis = NTuple{4,Int}[]; hin = HState[]; hcur = HState[]; ctl = NTuple{5,Int}[]; vel = NTuple{2,Int}[]; itr = Int[]; h = K.H0
    for s in 0:steps-1
        v = light_at_relu(s) == 1 ? vis_fn(s, KE.trial_dir_at(e, s)) : (0, 0, 0, 0); si = si_fn(s)
        c, hn = eval_lin90_s4_relu(W, (v..., si), h)
        push!(vis, v); push!(itr, si); push!(hin, h); push!(hcur, hn); push!(ctl, c); push!(vel, ctl_to_vel(c)); h = hn
    end
    ep = SC.EpResult("SYNTH", steps, [spore_at(x) for x in spores if x < steps], 0, vis, 0.0, SC.Metrics(), "", 0)
    return MemResult(ep, C3.MoveStats(), vel, vis, itr, hin, hcur, ctl, 0, (heads = Tuple{Int,Bool,Bool,Bool}[heads_fn(s) for s in 0:steps-1],))
end
with_h(r::MemResult, field::Symbol, s::Int, h::HState) =
    (v = copy(getfield(r, field)); v[s+1] = h;
     MemResult(r.ep, r.ms, r.vel_cmd, r.vis_obs, r.intero, field === :h_in ? v : r.h_in, field === :h_cur ? v : r.h_cur, r.ctl, r.restarts, r.diag))
onehot(ds...) = Tuple(Int(d in ds) for d in 1:4)::NTuple{4,Int}
const ZV = (0, 0, 0, 0)

function relu_ref_tests(t)
    R = REF_MEM_S4_RELU; ins = all_inputs(); H0 = K.H0
    one(v) = eval_lin90_s4_relu(R, (v..., 0), H0)[2]
    m5 = [one(onehot(1)), one(onehot(1, 4)), one(onehot(1, 2)), one(onehot(1, 2, 4)), one(onehot(1, 2, 3, 4))]
    say("  from H0 one step: E $(Int.(m5[1])), E+N $(Int.(m5[2])), E+W $(Int.(m5[3])), E+W+N $(Int.(m5[4])), E+W+S+N $(Int.(m5[5]))")
    t("multi-direction ON from H0 (1 step, ReLU): E -> (224,0,0,0), E+N -> (224,0,0,224), E+W -> 0, E+W+N -> (0,0,0,224), all 4 -> 0; all 32 inputs: h'_d == max(0, 224 (s_d - s_opp(d)))",
      m5 == [hst(224, 0, 0, 0), hst(224, 0, 0, 224), hst(0, 0, 0, 0), hst(0, 0, 0, 224), hst(0, 0, 0, 0)] &&
      all(eval_lin90_s4_relu(R, x, H0)[2] == ntuple(d -> Int16(max(0, 224 * (x[d] - x[KC.opp_dir(d)]))), 4) for x in ins))
    t("opp_dir / perp_dirs: E<->W, S<->N; E/W -> (S, N), S/N -> (E, W); 0 / 5 -> DIR",
      [KC.opp_dir(d) for d in 1:4] == [2, 1, 4, 3] && [KC.perp_dirs(d) for d in 1:4] == [(3, 4), (3, 4), (1, 2), (1, 2)] &&
      caught(() -> KC.opp_dir(0), "DIR") && caught(() -> KC.perp_dirs(5), "DIR"))
    vals = (0, 1, 127, 128, 255, 256, 700, 1024)
    okb = true; nb = 0
    for d in 1:4, hd in (248, 255, 256, 257, 512, 1024), a in vals, b in (0, 255, 1024), c in (0, 1, 384)
        hv = zeros(Int, 4); hv[d] = hd; (p1, p2) = KC.perp_dirs(d); hv[KC.opp_dir(d)] = c; hv[p1] = a; hv[p2] = b
        h = Tuple(Int16.(hv))::HState
        c1 = eval_lin90_s4_relu(R, (0, 0, 0, 0, 1), h); c1r = eval_lin90_s4_relu_ref(R, (0, 0, 0, 0, 1), h)
        u = lin90_u_s4(R, (0, 0, 0, 0, 1), h)
        okb &= c1 == c1r && all(c1[1][m] == Int(wta_margin(h, m) >= 256) && u[m] == -8192 + 32 * wta_margin(h, m) for m in 1:4) &&
               count(m -> c1[1][m] == 1, 1:4) <= 1 && eval_lin90_s4_relu(R, (0, 0, 0, 0, 0), h)[1] == (0, 0, 0, 0, 0); nb += 1
    end
    t("dark hungry WTA boundary on eval_lin90_s4_relu and its reference ($nb cases: d = 1..4, h_d in {248, 255, 256, 257, 512, 1024}, the 3 others from small grids): u_m == -8192 + 32 wta_margin(h, m), ctl_m == [margin >= 256] for all 4 m, at most 1 direction; sated 0",
      okb)
    e = make_env_p22_s96h(KEY, 3)
    rpar = synth_relu(R, e, (s, dk) -> s < T_START ? ZV : onehot(dk))
    rdual = synth_relu(R, e, (s, dk) -> onehot(dk, KC.perp_dirs(dk)[1]))
    rcut = synth_relu(R, e, (s, dk) -> onehot(dk); steps = 500)
    t("assert_nonneg_trajectory!: synthetic REF_MEM_S4_RELU runs (1000 / 500 heads) pass; one component of h_cur / h_in edited to -1 -> RELU",
      assert_nonneg_trajectory!(rpar) && assert_nonneg_trajectory!(rdual) && assert_nonneg_trajectory!(rcut) &&
      caught(() -> assert_nonneg_trajectory!(with_h(rpar, :h_cur, 517, hst(0, -1, 0, 0))), "RELU") &&
      caught(() -> assert_nonneg_trajectory!(with_h(rpar, :h_in, 3, hst(0, 0, -1, 0))), "RELU"))
    nd = count(s -> light_at_relu(s) == 0 && rdual.vel_cmd[s+1][1] != 0 && rdual.vel_cmd[s+1][2] != 0, 0:999)
    nl = count(s -> light_at_relu(s) == 1 && rdual.vel_cmd[s+1][1] != 0 && rdual.vel_cmd[s+1][2] != 0, 0:999)
    t("2-direction cue d_k + perp (synthetic, hungry everywhere): light heads move diagonally ($nl, visual priority), dark heads never ($nd): the WTA blocks the 45-degree dark runaway",
      nd == 0 && nl > 0)
    okm = true; nmc = 0
    for k in 1:200
        w = C3.make_world_p22()
        for i in 1:SC.NS
            (SC.derive_u32("S96-0h-unit:comp_pattern", KEY, k, i) % 8) < (k % 5 + 1) && (w.C[i] = 0x01)
        end
        a = C3.find_main_component(w)[1]; b = KE.ref_main_comp(w); okm &= a == b; nmc += length(a)
    end
    w0 = C3.make_world_p22()
    sk = trial_start(1); tc = collect(e.target_sites[1]); cc = collect(e.cue_sites[1]); pc = collect(e.prev_sites[1])
    hr = KE.head_rec
    t("ref_main_comp (coordinate BFS) == C3.find_main_component on 200 synthetic C patterns ($nmc sites); empty -> []; head_rec on make_env_p22_s96h: s < 40 all false, trial 1 prev / cue / target overlaps and anchor == min site",
      okm && isempty(KE.ref_main_comp(w0)) && isempty(C3.find_main_component(w0)[1]) &&
      hr(e, 10, pc) == (minimum(pc), false, false, false) && hr(e, sk, pc) == (minimum(pc), true, false, false) &&
      hr(e, sk + 3, cc) == (minimum(cc), false, true, false) && hr(e, sk + 20, tc) == (minimum(tc), false, false, true) &&
      hr(e, sk + 20, Int[]) == (0, false, false, false))
end

# relu_trial_diag on synthetic MemResults over the CueEnv (pure eval_lin90_s4_relu rollouts, no World, no episode).
function relu_diag_tests(t)
    R = REF_MEM_S4_RELU; e = make_env_p22_s96h(KEY, 3); D = e.trial_dirs; tb = s4_table_relu()
    rel(s) = s - trial_start(trial_of(s))
    hA(s) = (k = trial_of(s); k == 0 ? (0, false, false, false) :
             ((rel(s) >= 30 ? SC.site(KE.step_mod(e.p_target[k], D[k], 1)...) : SC.site(e.p_target[k]...)), rel(s) == 0, 5 <= rel(s) < 16, rel(s) >= 26))
    siA(s) = trial_of(s) >= 1 && 28 <= rel(s) < 40 ? 0 : 1
    par = (s, dk) -> s < T_START ? ZV : onehot(dk)
    sps = [30, 57, 60, 100, 160, 161, 999]
    ra = synth_relu(R, e, par; si_fn = siA, heads_fn = hA, spores = sps); ca = relu_trial_diag(ra, e); c0 = KE.cue_trial_diag(ra, e)
    scan(r, k, dk) = (sk = trial_start(k); [s for s in sk+29:min(sk+119, length(r.vel_cmd)-1) if r.vel_cmd[s+1] != (0, 0)])
    say("  synthetic par-only (key $KEY, g 3, dirs $(join(SC.DIR_NAMES[d] for d in D))): h_end $(join([hfmt(x.h_end) for x in ca.trials], " ")), redeparts $(join([x.n_redeparts for x in ca.trials], "/")), misdirected $(ca.total_misdirected_redepartures), dark_end_h_dk $(join([x.dark_end_h_dk for x in ca.trials], "/")), diagonal $(ca.dark_diagonal_cmds), h_at_s40 $(hfmt(ca.h_at_s40))")
    inherited = (:k, :d_k, :reached, :on_prev_at_start, :vis_par_pos, :vis_par_neg, :net_par, :one_sided_pos_count, :cue_start_delay,
                 :early_both_on_0_3, :p_cue_arrival_rel, :h_end, :dir_match, :dark_target_arrival_rel, :dark_target_arrived,
                 :s_intero_lag_after_entry, :dark_target_overshoot_cells, :redeparture_count_while_h_ge_256, :dark_harvest_spores, :dark_end_h_dk)
    t("relu_trial_diag (synthetic par-only REF_MEM_S4_RELU, heads: prev +0, cue +5..+15, target from +26, s_intero 0 on +28..+39): every S960eCore.cue_trial_diag field and summary identical; h_end == (1024 at d_k, 0 else) in all 8 trials (lateral inhibition clears the previous direction within the cue), dir_match / wta_dir_match 8/8; dark_end_h_dk 271 (== decay_1024_104); redeparts == an independent scan of t1 + 1 .. s_k + 119 (+40..+119, 80 per trial), each with margins (h_d, -h_d, -h_d, -h_d) at d_k, h_carry == h_in[d_k] >= 256, misdirected 0; dark_diagonal_cmds 0; h_at_s40 == r.h_in[41] == H0",
      all(i -> all(getfield(ca.trials[i], f) == getfield(c0.trials[i], f) for f in inherited), 1:8) &&
      all(f -> getfield(ca, f) == getfield(c0, f), (:n_reached, :n_dir_match, :n_on_prev, :n_dir_match_given_on_prev, :n_dark_target_arrivals, :total_redepartures, :max_dark_end_h_dk)) &&
      all(x -> x.h_end == ntuple(m -> Int16(m == x.d_k ? 1024 : 0), 4) && x.dir_match && x.wta_dir_match && x.dark_end_h_dk == tb.tab["decay_1024_104"] == 271 &&
               [y.s for y in x.redeparts] == scan(ra, x.k, x.d_k) && x.n_redeparts == 80 &&
               all(y -> y.wta_margins == ntuple(m -> m == x.d_k ? Int(y.h_in[x.d_k]) : -Int(y.h_in[x.d_k]), 4) && y.h_carry == Int(y.h_in[x.d_k]) >= 256 &&
                        y.any_margin_ge256 && !y.misdirected && y.vel_cmd == SC.DIRS[x.d_k] && y.h_in == ra.h_in[y.s+1], x.redeparts) &&
               x.misdirected_redepartures == 0 && x.max_redepart_h_carry == maximum(y.h_carry for y in x.redeparts), ca.trials) &&
      ca.n_wta_dir_match == 8 && ca.total_redepart_steps == 640 && ca.total_misdirected_redepartures == 0 && ca.dark_diagonal_cmds == 0 &&
      ca.h_at_s40 == ra.h_in[41] == K.H0)
    rneg = synth_relu(R, e, (s, dk) -> s < T_START ? ZV : onehot(KC.opp_dir(dk)); si_fn = siA, heads_fn = hA); cn = relu_trial_diag(rneg, e)
    t("relu_trial_diag misdirection: opposite-only cue (arrival forced by the head records) -> every redepart moves opp(d_k): misdirected == redeparts > 0, margins at opp(d_k) >= 256, dir_match / wta_dir_match 0/8",
      all(x -> x.n_redeparts > 0 && x.misdirected_redepartures == x.n_redeparts && all(y -> y.vel_cmd == SC.DIRS[KC.opp_dir(x.d_k)] && y.wta_margins[KC.opp_dir(x.d_k)] >= 256, x.redeparts) &&
               !x.dir_match && !x.wta_dir_match, cn.trials) &&
      cn.total_misdirected_redepartures == cn.total_redepart_steps > 0 && cn.n_wta_dir_match == 0)
    WNE = make_listed_nomem(:intero_NE); rd = synth_relu(WNE, e, par; si_fn = siA, heads_fn = hA); cdg = relu_trial_diag(rd, e)
    want_d = count(s -> light_at_relu(s) == 0 && rd.intero[s+1] == 1, 0:999)
    t("dark_diagonal_cmds counts the dark heads with both velocity components != 0: listed :intero_NE (dark hungry (1,-1)) -> $(cdg.dark_diagonal_cmds) == the dark hungry heads $want_d; redeparts of a moving run with no WTA margin (h = H0) carry any_margin_ge256 false, h_carry 0",
      cdg.dark_diagonal_cmds == want_d > 0 && all(x -> all(y -> !y.any_margin_ge256 && y.h_carry == 0 && y.wta_margins == (0, 0, 0, 0), x.redeparts) && x.n_redeparts > 0, cdg.trials))
    rh = synth_relu(R, e, (s, dk) -> onehot(dk); si_fn = siA, heads_fn = hA); ch = relu_trial_diag(rh, e)
    rcut = synth_relu(R, e, par; si_fn = siA, heads_fn = hA, steps = 500); cc = relu_trial_diag(rcut, e)
    r40 = synth_relu(R, e, par; steps = 40); c40 = relu_trial_diag(r40, e); r41 = synth_relu(R, e, par; steps = 41)
    t("h_at_s40: home-phase vision d_1 -> r.h_in[41] == $(hfmt(ch.h_at_s40)) (saturated d_1); 41 heads -> r.h_in[41]; 40 heads -> nothing (0 reached); cut 500 heads -> trials 1..4 reached, 5..8 new fields nothing; no head records -> DIAG",
      ch.h_at_s40 == rh.h_in[41] && ch.h_at_s40[D[1]] == 1024 && relu_trial_diag(r41, e).h_at_s40 == r41.h_in[41] && c40.h_at_s40 === nothing &&
      c40.n_reached == 0 && c40.total_redepart_steps == 0 &&
      [x.reached for x in cc.trials] == [true, true, true, true, false, false, false, false] && cc.trials[5].redeparts === nothing &&
      cc.trials[6].wta_dir_match === nothing && cc.trials[4].n_redeparts == length(scan(rcut, 4, D[4])) == 60 &&
      caught(() -> relu_trial_diag(MemResult(ra.ep, ra.ms, ra.vel_cmd, ra.vis_obs, ra.intero, ra.h_in, ra.h_cur, ra.ctl, 0, nothing), e), "DIAG"))
    withsp(r, v, n) = MemResult(SC.EpResult("SYNTH", n, v, 0, r.ep.vis_rec[1:n], 0.0, SC.Metrics(), "", 0), r.ms, r.vel_cmd[1:n],
                                r.vis_obs[1:n], r.intero[1:n], r.h_in[1:n], r.h_cur[1:n], r.ctl[1:n], 0, nothing)
    t("wzero_survival_info: no spore -> (1000, 0, -1); spores at 137 and 512 in a run of 731 heads -> (731, 2, 137)",
      KD.wzero_survival_info(rneg) == (steps = 1000, spores = 0, first_spore_step = -1) &&
      KD.wzero_survival_info(withsp(rneg, [spore_at(137), spore_at(512)], 731)) == (steps = 731, spores = 2, first_spore_step = 137))
end

# The full-delay first-hungry-step E_mem' under the ReLU evaluator (D-S96-0h r1.1 §1 P3; r3) on hand histories and synthetic
# MemResults over the CueEnv (pure eval_lin90_s4_relu rollouts, no World, no episode).
function hungry_probe_tests(t)
    R = REF_MEM_S4_RELU; e = make_env_p22_s96h(KEY, 3); D = e.trial_dirs; tb = s4_table_relu(); H0 = K.H0
    E = (1, 0, 0, 0); EN = onehot(1, 4); Z = ZV
    rel(s) = s - trial_start(trial_of(s))
    hE(dl) = dl == 0 ? 1024 : tb.dec[dl]                 # h_d at s_h after a saturating 16-step cue and dl sated dark steps
    h119 = [[(E, 1) for _ in 1:16]; [(Z, 0) for _ in 1:103]]
    t("probe_mem_history_axes_relu_hungry: history lengths 1 and 119 accepted (:live and :reset), 0 and 120 -> PROBE; mem_mode :yoked -> PROBE; s_intero 2 / -1 -> PROBE",
      all(mm -> (probe_mem_history_axes_relu_hungry(R, [(E, 0)], 1; mem_mode = mm); probe_mem_history_axes_relu_hungry(R, h119, 1; mem_mode = mm); true), (:live, :reset)) &&
      caught(() -> probe_mem_history_axes_relu_hungry(R, Tuple{NTuple{4,Int},Int}[], 1), "PROBE") &&
      caught(() -> probe_mem_history_axes_relu_hungry(R, [h119; [(Z, 0)]], 1), "PROBE") &&
      caught(() -> probe_mem_history_axes_relu_hungry(R, [(E, 0)], 1; mem_mode = :yoked), "PROBE") &&
      caught(() -> probe_mem_history_axes_relu_hungry(R, [(E, 0)], 2), "PROBE") && caught(() -> probe_mem_history_axes_relu_hungry(R, [(E, 0)], -1), "PROBE"))
    hh(v, dl) = [[(v, 1) for _ in 1:16]; [(Z, 0) for _ in 1:dl]]
    dls = (0, 44, 60, 83)
    pl = Dict(dl => probe_mem_history_axes_relu_hungry(R, hh(E, dl), 1) for dl in dls)
    pz = Dict(dl => probe_mem_history_axes_relu_hungry(R, hh(E, dl), 1; mem_mode = :reset) for dl in dls)
    p2 = Dict(dl => probe_mem_history_axes_relu_hungry(R, hh(EN, dl), 1) for dl in dls)
    say("  hand E x16 + delta sated, hungry at s_h: h_E(s_h) ", join(["d$dl $(Int(pl[dl].h_eval[1]))" for dl in dls], ", "), "; E+N x16 h_eval ", join(["d$dl $(hfmt(p2[dl].h_eval))" for dl in dls], ", "))
    t("hand (:live): E x16 + delta in {0, 44, 60, 83} sated dark steps, hungry s_h -> h_eval == (h, 0, 0, 0), h = 1024 / the ReLU decay table (>= 256); y (1,0), swapX (-1,0): x flip 1 dir +1 equiv 1, y excluded; replay == h_series",
      all(dl -> pl[dl].h_eval == hst(hE(dl), 0, 0, 0) && hE(dl) >= 256 && pl[dl].vel == (1, 0) && pl[dl].bias == (16, 0) &&
                pl[dl].x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 0), y_swap = (-1, 0)) && !pl[dl].y.included &&
                pl[dl].h_eval == h_series(R, hh(E, dl))[end], dls))
    t("hand (:live) WTA: E+N x16 (both states saturate, equal) + delta -> h_E == h_N, margin 0 < 256 -> y (0,0), swapX / swapY (0,0): both axes flip 0 (no diagonal from a 2-direction cue)",
      all(dl -> p2[dl].h_eval[1] == p2[dl].h_eval[4] && p2[dl].vel == (0, 0) && p2[dl].x.flip == 0 && p2[dl].y.flip == 0 &&
                p2[dl].x.included && p2[dl].y.included, dls))
    t("hand (:reset, MEM_RESET): every delta in {0, 44, 60, 83} (delta 0 included) -> h_eval === H0, y == y_swap == (0,0), x flip 0 dir 0; E+N under :reset both axes flip 0",
      all(dl -> pz[dl].h_eval === H0 && pz[dl].vel == (0, 0) && pz[dl].x.flip == 0 && pz[dl].x.dir == 0 && pz[dl].x.y == pz[dl].x.y_swap == (0, 0) &&
                (q = probe_mem_history_axes_relu_hungry(R, hh(EN, dl), 1; mem_mode = :reset); q.x.flip == 0 && q.y.flip == 0 && q.h_eval === H0), dls))
    DS = [0, 44, 60, 83, 80, 30, 104, 7]
    siH(ds) = s -> (k = trial_of(s); k >= 1 && T_CUE <= rel(s) < T_CUE + ds[k] ? 0 : 1)
    par = (s, dk) -> s < T_START ? ZV : onehot(dk)
    rH = synth_relu(R, e, par; si_fn = siH(DS))
    sg = probe_segments_relu_hungry(rH); ql = probe_mem_run_relu_hungry(R, rH); qz = probe_mem_run_relu_hungry(R, rH; mem_mode = :reset)
    el = [1, 2, 3, 4, 5, 6, 8]
    say("  synthetic RELU par, sated spans $(DS): eligible k $([x.k for x in sg]), s_h $([x.s_h for x in sg]); live x $(ql.x) y $(ql.y), n_live_match $(ql.n_live_match); reset x $(qz.x) y $(qz.y)")
    t("probe_segments_relu_hungry (== S960fCore.probe_segments_cue_hungry on the same schedule): eligible windows k 1..6, 8 (k 7 sated on the whole window); s0 = 56 + 120 (k - 1), s_h = s0 + delta_k, history == the observed (vis_obs, intero) on s_k..s_h - 1, r.intero[s_h + 1] == 1 and 0 on s0..s_h - 1; live records at s_h",
      [x.k for x in sg] == el && all(x -> x.s0 == 56 + 120 * (x.k - 1) && x.s_k == x.s0 - T_CUE && x.delta == DS[x.k] && x.s_h == x.s0 + DS[x.k] &&
                                         length(x.hist) == T_CUE + DS[x.k] && x.hist == [(rH.vis_obs[u+1], rH.intero[u+1]) for u in x.s_k:x.s_h-1] &&
                                         x.si == 1 == rH.intero[x.s_h+1] && all(u -> rH.intero[u+1] == 0, x.s0:x.s_h-1) &&
                                         x.live_vel == rH.vel_cmd[x.s_h+1] && x.live_h_in == rH.h_in[x.s_h+1], sg))
    t("probe_mem_run_relu_hungry (:live): n_eligible 7, every window on its axis flips (n 7, nflip 7, dsum +7, nequiv 7), h_eval[d_k] == live h_in[d_k] == the ReLU decay table, n_live_match 7/7",
      ql.n_eligible == 7 && ql.x[1] + ql.y[1] == 7 && ql.x[2] + ql.y[2] == 7 && ql.x[3] + ql.y[3] == 7 && ql.x[4] + ql.y[4] == 7 &&
      ql.x[1] == count(k -> D[k] in (1, 2), el) && ql.n_live_match == 7 &&
      all(w -> Int(w.h_eval[D[w.k]]) == Int(w.live_h_in[D[w.k]]) == hE(w.delta) && w.live_match, ql.windows))
    t("probe_mem_run_relu_hungry (:reset): n_eligible 7, flip 0 and dsum 0 on both axes (delta 0 window included), every h_eval === H0, y == y_swap on both axes, replay vel (0,0) -> n_live_match 0; assert_reset_null! passes",
      qz.n_eligible == 7 && qz.x[2] == qz.y[2] == 0 && qz.x[3] == qz.y[3] == 0 && qz.x[1] + qz.y[1] == 7 &&
      all(w -> w.h_eval === H0 && w.replay_vel == (0, 0) && w.x.y == w.x.y_swap && w.y.y == w.y.y_swap, qz.windows) &&
      qz.n_live_match == 0 && any(w -> w.delta == 0, qz.windows) && assert_reset_null!(qz))
    # :reset rejection (r3): fabricated violations of the null are refused (the real :reset path cannot produce them).
    w1 = qz.windows[1]
    mkpr(ws; x = qz.x, y = qz.y) = (x = x, y = y, n_eligible = length(ws), n_live_match = 0, windows = ws)
    fl1 = merge(w1, (x = merge(w1.x, (flip = 1, y_swap = (-1, 0))),))
    hb = merge(w1, (h_eval = hst(1, 0, 0, 0),)); yb = merge(w1, (y = merge(w1.y, (y_swap = (0, 1),)),))
    t("assert_reset_null!: a fabricated :reset window with flip 1 / h_eval (1,0,0,0) / y != y_swap, or run totals with a flip -> PROBE-NULL-REJECT; the true :reset result -> true",
      caught(() -> assert_reset_null!(mkpr([fl1; qz.windows[2:end]])), "PROBE-NULL-REJECT") &&
      caught(() -> assert_reset_null!(mkpr([hb; qz.windows[2:end]])), "PROBE-NULL-REJECT") &&
      caught(() -> assert_reset_null!(mkpr([yb; qz.windows[2:end]])), "PROBE-NULL-REJECT") &&
      caught(() -> assert_reset_null!(mkpr(qz.windows; x = (7, 1, 0, 7))), "PROBE-NULL-REJECT") &&
      caught(() -> assert_reset_null!(mkpr(qz.windows; y = (0, 1, 0, 0))), "PROBE-NULL-REJECT") && assert_reset_null!(qz))
    # §1 P3.2 empty-PASS guard: negative controls (no state rows / NOMEM baselines) vs the positive :live control on the same trajectory.
    W0S = Tuple(i > 50 ? Int16(0) : R[i] for i in 1:90)::K.Lin90
    nz = probe_mem_run_relu_hungry(W0S, rH); ne_ = probe_mem_run_relu_hungry(make_listed_nomem(:E), rH)
    nn = probe_mem_run_relu_hungry(make_listed_nomem(:intero_NE), rH)
    say("  empty-PASS guard on the synthetic trajectory: state rows 0 x $(nz.x) y $(nz.y); NOMEM :E x $(ne_.x) y $(ne_.y); :intero_NE x $(nn.x) y $(nn.y); positive REF_MEM_S4_RELU x $(ql.x) y $(ql.y)")
    t("empty-PASS guard (§1 P3.2): REF_MEM_S4_RELU with its state rows zeroed (action rows kept), NOMEM :E and :intero_NE -> E_mem' nflip 0 and dsum 0 on both axes over the same 7 windows (every h_eval == H0 for the 3), while the positive control REF_MEM_S4_RELU :live flips 7 with dsum +7",
      all(q -> q.n_eligible == 7 && q.x[2] == q.y[2] == 0 && q.x[3] == q.y[3] == 0 && all(w -> w.h_eval == H0, q.windows), (nz, ne_, nn)) &&
      ql.x[2] + ql.y[2] == 7 > 0 && ql.x[3] + ql.y[3] == 7 && all(i -> W0S[i] == R[i], 1:50) && all(i -> W0S[i] == 0, 51:90))
    cd = relu_hungry_diag(R, rH, e); cz = relu_hungry_diag(R, rH, e; mem_mode = :reset)
    t("relu_hungry_diag: rows k 1..6, 8 with first_hungry_rel == delta_k, h_at_first_hungry == Int(r.h_in[s_h + 1][d_k]) (live), replay_h_eval_dk == Int(h_eval[d_k]); max_first_hungry_rel 83, min live h == decay(83) = $(hE(83)); :reset -> replay_h_eval_dk all 0, live h unchanged",
      [x.k for x in cd.rows] == el && all(x -> x.first_hungry_rel == DS[x.k] && x.d_k == D[x.k] && x.h_at_first_hungry == Int(rH.h_in[x.s_h+1][D[x.k]]) &&
                                               x.replay_h_eval_dk == hE(DS[x.k]) && x.live_match, cd.rows) &&
      cd.n_eligible == 7 && cd.n_live_match == 7 && cd.max_first_hungry_rel == 83 && cd.min_live_h_at_first_hungry == hE(83) &&
      [x.h_at_first_hungry for x in cz.rows] == [x.h_at_first_hungry for x in cd.rows] && all(x -> x.replay_h_eval_dk == 0, cz.rows) &&
      cz.min_replay_h_eval_dk == 0 && cz.n_live_match == 0)
    nel(n) = probe_mem_run_relu_hungry(R, synth_relu(R, e, par; si_fn = siH(DS), steps = n)).n_eligible
    t("cut runs: 500 heads -> 4 eligible (trial 4 s_h = 499), 450 -> 3, 420 -> 3 (s0 416 in, sated to the end), 400 -> 3 (s0 > s_end); 40 heads -> 0 (diag maxima nothing)",
      nel(500) == 4 && nel(450) == 3 && nel(420) == 3 && nel(400) == 3 && nel(40) == 0 &&
      (c40 = relu_hungry_diag(R, synth_relu(R, e, par; steps = 40), e); c40.n_eligible == 0 && c40.max_first_hungry_rel === nothing && c40.min_live_h_at_first_hungry === nothing))
    ds_ = D[2]
    rM = synth_relu(R, e, (s, dk) -> s < T_START ? ZV : trial_of(s) == 1 || rel(s) == 0 ? onehot(ds_) : ZV)
    qm = probe_mem_run_relu_hungry(R, rM); cm = relu_hungry_diag(R, rM, e); w2 = qm.windows[2]; vstar = ctl_to_vel((onehot(ds_)..., 0))
    say("  residual case (d* = $(SC.DIR_NAMES[ds_])): live h_in[d*] at s_h $([Int(w.live_h_in[ds_]) for w in qm.windows]); H0 replay $([Int(w.h_eval[ds_]) for w in qm.windows]); n_live_match $(qm.n_live_match)/$(qm.n_eligible)")
    t("live vs H0 replay (residual state): trial 1 live == replay, trial 2 live h_in[d*] $(Int(w2.live_h_in[ds_])) >= 256 commands $vstar while the H0 replay h $(Int(w2.h_eval[ds_])) < 256 gives (0,0) -> live_match false; diag row 2 live h != replay h",
      qm.windows[1].live_match && !w2.live_match && w2.live_h_in[ds_] >= 256 && w2.h_eval[ds_] < 256 && w2.live_vel == vstar && w2.replay_vel == (0, 0) &&
      qm.n_live_match == count(w -> w.live_match, qm.windows) < qm.n_eligible == 8 &&
      cm.rows[2].h_at_first_hungry == Int(w2.live_h_in[ds_]) != cm.rows[2].replay_h_eval_dk == Int(w2.h_eval[ds_]))
end

function freeze_format_tests(t)
    fl(ps) = join(["$(sha_file(joinpath(LAB, q)))  $q" for q in ps], "\n") * "\n"
    vf(req, txt) = verify_freeze("(in memory)", req; src = txt, quiet = true)
    okf(req, txt) = caught(() -> vf(req, txt), "FREEZE")
    g = FREEZE_GS_REQUIRED; d = FREEZE_DEV_REQUIRED; good = fl(g)
    flip = replace(good, r"^." => c -> c == "0" ? "1" : "0"; count = 1)
    c0 = "experiments/s96_0g_p22_cue_fade/s96_0g_core.jl"; c1 = "experiments/s96_0e_p22_delayed_cue/port_mapping_contract_p22_delayed_cue.toml"
    t("verify_freeze (in memory, no file written): the exact 6 gs / 6 dev lines [predictions, s96_0h_core.jl, dev_check.jl, the 2 ReLU contract TOMLs, D-S96-0h-RELU-WTA-MEM.md] -> OK (comments / blank lines ignored); 7 lines (extra s96_0g_core.jl / an S96-0e contract / a duplicate) / 5 lines (each of the 6 dropped) / a wrong path / a duplicated path / a flipped sha / gs lines as dev / malformed -> FREEZE",
      length(vf(g, good)) == 6 && length(vf(d, fl(d))) == 6 && length(vf(g, "# c\n\n" * good)) == 6 &&
      okf(g, good * fl([c0])) && okf(g, good * fl([c1])) && okf(g, good * fl(g[1:1])) && all(i -> okf(g, fl(g[setdiff(1:6, i)])), 1:6) &&
      okf(g, fl([g[1:5]; c0])) && okf(g, fl([g[1:5]; g[1]])) && okf(g, flip) &&
      okf(d, good) && okf(g, fl(d)) && okf(g, replace(good, "  " => " "; count = 1)) && length(g) == 6 == length(d) == N_FREEZE_LINES &&
      g[2:6] == d[2:6] && length(unique(g)) == 6 && length(unique(d)) == 6 && g[1] == "experiments/s96_0h_p22_relu_wta/gs_precheck_predictions.toml" &&
      d[1] == "experiments/s96_0h_p22_relu_wta/dev_predictions.toml" && g[2:6] == ["experiments/s96_0h_p22_relu_wta/s96_0h_core.jl",
      "experiments/s96_0h_p22_relu_wta/dev_check.jl", "experiments/s96_0h_p22_relu_wta/port_mapping_contract_p22_delayed_cue_relu.toml",
      "experiments/s96_0h_p22_relu_wta/species_aue_2d_p22_mem_s4_relu.toml", "discussion/notes/D-S96-0h-RELU-WTA-MEM.md"])
end

function seed_guard_tests(t)
    unit_refused = [GS_SEED, 969993, 969994, 969995, 969996, 969997, 969998, DEV_SEEDS..., 960001, 969001, 969999, 0, 1, 12345]
    gs_refused = [969993, 969994, 969995, 969996, 969997, 969998, 960001, 960016, 960024, 969001, 969004, 969999, 969005, 969008, 957001, 956001, 959605, 959988, 959987, 959999, 1600, 2899]
    dev_refused = [969993, 969994, 969995, 969996, 969997, 969998, 960001, 969001, 969004, 969999, GS_SEED, 957001, 969009]
    t("seed guard: --mode unit refuses every seed (969992..969998, 969005..8, 960001, 0, ...); gs refuses all but 969992 (consumed S96-0 969001..4 / 969999, S96-0b..0g 969998..969993, eval 960001..24, dev reserve, earlier, main-series); dev refuses all but 969005..969008 (969992..969998 refused); the 11 consumed_s96_refused all refused",
      all(s -> caught(() -> guard_seed(s, :unit), "SEED-GUARD"), unit_refused) &&
      all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD"), gs_refused) &&
      all(s -> caught(() -> guard_seed(s, :dev), "SEED-GUARD"), dev_refused) &&
      guard_seed(GS_SEED, :gs) == GS_SEED == 969992 && all(s -> guard_seed(s, :dev) == s, DEV_SEEDS) && caught(() -> guard_seed(GS_SEED, :x), "SEED-GUARD") &&
      caught(() -> guard_seed(969993, :gs), "S96-0g GS seed") && caught(() -> guard_seed(969993, :dev), "S96-0g GS seed") &&
      caught(() -> guard_seed(969994, :gs), "S96-0f GS seed") && caught(() -> guard_seed(969995, :gs), "S96-0e GS seed") &&
      sort(CONSUMED_S96) == sort([969001, 969002, 969003, 969004, 969999, 969998, 969997, 969996, 969995, 969994, 969993]) && length(CONSUMED_S96) == 11 &&
      SEED_CHAIN[end] == GS_SEED && SEED_CHAIN[1:7] == [969999, 969998, 969997, 969996, 969995, 969994, 969993] &&
      !any(r -> GS_SEED in r[1], REFUSED) && !any(r -> any(s -> s in r[1], DEV_SEEDS), REFUSED) &&
      all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD") && caught(() -> guard_seed(s, :dev), "SEED-GUARD"), CONSUMED_S96))
end

# The verdicts: a run whose try block did not complete never passes.
gs_verdict_pass(gs_ok, inplace, pre, nfail) = gs_ok && inplace && pre && nfail == 0
dev_verdict_failed(dev_ok, gates) = [[g for g in ("D0", "D1", "D2", "D3") if !gates[g]]; dev_ok ? String[] : ["ERROR"]]
# Donor h chain: h_in[s+1] == H0 on step 0 and on every restart step (dead_after[s], the death flag after step s-1), == h_cur[s] on
# every other step; the number of deaths after steps 0..T_GEN-2 must equal restarts.
function donor_chain_ok(h_in::Vector{HState}, h_cur::Vector{HState}, dead_after::AbstractVector{Bool}, restarts::Int)::Bool
    n = SC.T_GEN
    (length(h_in) == n && length(h_cur) == n && length(dead_after) == n) || return false
    count(dead_after[1:n-1]) == restarts || return false
    return all(s -> h_in[s+1] == ((s == 0 || dead_after[s]) ? K.H0 : h_cur[s]), 0:n-1)
end

# GS-PRECHECK (3) null gate, checked before the D1 pre-gate branch: a reset flip > 0 raises PROBE-NULL-REJECT
# whatever okz is; with both flips 0 it returns okz unchanged (okz == false keeps the D1 stop).
function check_emem_null_before_d1(pr0, okz::Bool)
    (pr0.x[2] == 0 && pr0.y[2] == 0) ||
        error("PROBE-NULL-REJECT: E_mem' on MEM_RESET_C8 flips x $(pr0.x[2]) / y $(pr0.y[2]) (must be 0 on both axes); the probe is rejected")
    return okz
end

# Negative-control witness lookup: the first step s >= 1 in 0:n-1 whose post-step record snaps[s+1] satisfies pred;
# with none, one failed check is recorded (no exception) and nothing is returned, so the run goes on to the gates.
function find_witness_step(t, snaps, n, pred, label)
    s = findfirst(s -> s >= 1 && s + 1 <= length(snaps) && pred(snaps[s+1]), 0:n-1)
    s === nothing && (t("NC: no $label witness at step >= 1 in the reference trajectory (the 2400-bit tamper check cannot run)", false); return nothing)
    return s - 1
end
# Spore replay and 2400-bit SETTLE- tamper check. If the replay does not reproduce the reference record
# (rec === nothing, deferred, or a different record), one failed check is recorded (no exception) and the
# tamper part is skipped, so the run goes on to the gates.
function check_spore_replay_tamper!(t, ss, rec, dfr, ref_rec, b2, pre_port, w2, C8)
    ok_rec = rec !== nothing && !dfr && SC.same_rec(rec, ref_rec)
    ok_rec || (t("NC: the replayed spore at step $ss != the recorded one (rec $(rec === nothing ? "nothing" : "differs"), deferred $dfr); the 2400-bit settlement tamper check cannot run", false); return false)
    vs(r, w) = SC.verify_settlement(b2.preA, b2.preB, b2.preC, pre_port, w, r, C8)
    badB = SC.SporeRec(rec.step, rec.S, rec.cell_rel, (nextfloat(rec.cell_B[1]), rec.cell_B[2], rec.cell_B[3]), rec.billed, rec.charged)
    badC = SC.SporeRec(rec.step, rec.S, rec.cell_rel, rec.cell_B, rec.billed, rec.charged + 1 / 256)
    w3 = deepcopy(w2); w3.B[findfirst(!=(0x00), w3.C)] += 1 / 256
    ok = (vs(rec, w2); true) && caught(() -> vs(badB, w2), "SETTLE-") && caught(() -> vs(badC, w2), "SETTLE-") &&
         caught(() -> vs(rec, w3), "SETTLE-")
    t("NC: the replayed spore at step $ss == the recorded one, its settlement verifies; tampered cell_B / charge / World -> SETTLE- (2400-bit gate)", ok)
    return ok
end
move_witness(r) = r[10].status === :moved && length(r[10].comp) >= 2
spore_witness(r) = r[9] !== nothing

function verdict_tests(t)
    p00 = (x = (5, 0, 0, 5), y = (5, 0, 0, 5)); px1 = (x = (5, 1, 0, 4), y = (5, 0, 0, 5)); py1 = (x = (5, 0, 0, 5), y = (5, 1, 0, 4))
    t("check_emem_null_before_d1: synthetic D1 fail (okz false) with reset flip x 1 or y 1 -> PROBE-NULL-REJECT; okz false with flips 0/0 -> false (D1 stop kept); okz true with 0/0 -> true, with flip x 1 -> PROBE-NULL-REJECT",
      caught(() -> check_emem_null_before_d1(px1, false), "PROBE-NULL-REJECT") && caught(() -> check_emem_null_before_d1(py1, false), "PROBE-NULL-REJECT") &&
      check_emem_null_before_d1(p00, false) === false && check_emem_null_before_d1(p00, true) === true &&
      caught(() -> check_emem_null_before_d1(px1, true), "PROBE-NULL-REJECT"))
    fl = Bool[]; ft(name, ok) = (push!(fl, ok); ok)
    stay = [(0, 0, 0, 0, 0, 0, 0, 0, nothing, (status = :stayed, comp = Int[])) for _ in 1:5]
    wm0 = caught(() -> find_witness_step(ft, stay, 5, move_witness, "move"), "")
    fl = Bool[]; nm = find_witness_step(ft, stay, 5, move_witness, "move"); ns = find_witness_step(ft, stay, 5, spore_witness, "spore")
    t("find_witness_step: empty move / spore fixtures -> no exception, nothing returned, one failed check each (inplace false); then reset flip x 1 -> PROBE-NULL-REJECT, flips 0/0 -> false (reaches the prediction report)",
      !wm0 && nm === nothing && ns === nothing && fl == [false, false] && !all(fl) &&
      caught(() -> check_emem_null_before_d1(px1, all(fl)), "PROBE-NULL-REJECT") && check_emem_null_before_d1(p00, all(fl)) === false)
    fl = Bool[]; sref = :ref_rec
    rn = caught(() -> check_spore_replay_tamper!(ft, 7, nothing, false, sref, nothing, nothing, nothing, nothing), "")
    fl = Bool[]; r1 = check_spore_replay_tamper!(ft, 7, nothing, false, sref, nothing, nothing, nothing, nothing); f1 = copy(fl)
    fl = Bool[]; r2 = check_spore_replay_tamper!(ft, 7, nothing, true, sref, nothing, nothing, nothing, nothing)
    t("check_spore_replay_tamper!: ref_rec present but replay rec === nothing (or deferred) -> no exception, false, one failed check (inplace false); then reset flip x 1 -> PROBE-NULL-REJECT, flips 0/0 -> false",
      !rn && r1 === false && r2 === false && f1 == [false] && fl == [false] && !all(fl) &&
      caught(() -> check_emem_null_before_d1(px1, all(fl)), "PROBE-NULL-REJECT") && check_emem_null_before_d1(p00, all(fl)) === false)
    mv = Any[stay...]; mv[3] = (0, 0, 0, 0, 0, 0, 0, 0, :rec, (status = :moved, comp = [1, 2])); fl = Bool[]
    t("find_witness_step: a witness at step 2 is found (move and spore), no check recorded",
      find_witness_step(ft, mv, 5, move_witness, "move") == 2 && find_witness_step(ft, mv, 5, spore_witness, "spore") == 2 && isempty(fl))
    sn = [(s, 0) for s in 0:100]; sn2 = [(s, 0) for s in 0:150]
    t("jh guard: a reference record without a step > 100 (101 heads) -> findfirst nothing (the h_in tamper NC is recorded as failed, no exception); with 151 heads -> step 101",
      findfirst(x -> x[1] > 100, sn) === nothing && sn2[findfirst(x -> x[1] > 100, sn2)][1] == 101)
    hc = HState[hst(s % 7 + 1, s % 5, s % 1024, 3) for s in 0:SC.T_GEN-1]; da = falses(SC.T_GEN); da[500] = true
    hi = HState[(s == 0 || da[s]) ? K.H0 : hc[s] for s in 0:SC.T_GEN-1]
    bad_n = copy(hi); bad_n[301] = hst(9, 9, 9, 9)
    bad_r = copy(hi); bad_r[501] = hc[500]
    t("donor_chain_ok: synthetic restarts == 1 chain -> true; a broken normal step, a non-H0 restart step, restarts mismatch, a wrong length -> false",
      donor_chain_ok(hi, hc, da, 1) && !donor_chain_ok(bad_n, hc, da, 1) && !donor_chain_ok(bad_r, hc, da, 1) &&
      !donor_chain_ok(hi, hc, da, 0) && !donor_chain_ok(hi, hc, da, 2) && !donor_chain_ok(hi[1:end-1], hc, da, 1))
    allg = Dict(g => true for g in ("D0", "D1", "D2", "D3"))
    t("verdicts: gs_ok = false -> GS FAIL and dev_ok = false -> STOP_REDESIGN [ERROR] even with every other input passing; completed runs pass; a failed gate is listed",
      gs_verdict_pass(true, true, true, 0) && !gs_verdict_pass(false, true, true, 0) && !gs_verdict_pass(true, true, true, 1) &&
      isempty(dev_verdict_failed(true, allg)) && dev_verdict_failed(false, allg) == ["ERROR"] &&
      dev_verdict_failed(true, merge(allg, Dict("D2" => false))) == ["D2"])
end

# Every unit check (no episode is run); returns the parsed prediction files.
function unit_checks(t)
    say("-- 1. 26 unchanged files (S96-0g 25 + s96_0g_core.jl), 2 new ReLU contracts, 28 existing freezes (93), the 2 prediction files (40-entry table), Lean, tamper tests")
    pr = contract_tests(t)
    say("-- 2. P22-DELAYED-CUE (案 H-A) with the 11 S96-0h tags: light, CueEnv, the S96-0h patch directions, the phase-preserving self-yoked map")
    schedule_tests(t)
    say("-- 3. CONT_LIN30_S4_RELU: REF_MEM_S4_RELU (64), existing REF_MEM_S4_* untouched, exact integer table (40), §1 P1 properties, backward compatibility (state_min -1024 == eval_lin90_s4), boundaries, refusals")
    lin90_tests(t, pr.gs)
    say("-- 4. mutate_lin90_s96h (independent action / memory 1-row, p = 1/4 each, S96-0h tags)")
    mutation_tests(t)
    say("-- 5. aggregate_mem_probe, the diagnostics helpers, the ReLU E_mem' hand table")
    probe_tests(t)
    say("-- 6. REF_MEM_S4_RELU on the command path: multi-direction ON, dark WTA boundary, nonnegative trajectories, no dark diagonal; main-component helpers")
    relu_ref_tests(t)
    say("-- 7. relu_trial_diag (S960eCore.cue_trial_diag + wta_dir_match, h_at_s40, dark_diagonal_cmds, redepart WTA margins / h_carry / misdirected), wzero_survival_info (synthetic, no episode)")
    relu_diag_tests(t)
    say("-- 8. full-delay first-hungry-step E_mem' under the ReLU evaluator: probe_mem_history_axes_relu_hungry, probe_segments_relu_hungry, probe_mem_run_relu_hungry (:reset null, assert_reset_null!), the empty-PASS guard, relu_hungry_diag (synthetic, no episode)")
    hungry_probe_tests(t)
    say("-- 9. seed guard, strict 6-line freeze check (in memory), verdict guards, find_witness_step, jh guard")
    seed_guard_tests(t)
    freeze_format_tests(t)
    verdict_tests(t)
    return pr
end
function new_checks()
    chk = Pair{String,Bool}[]
    t(name, ok) = (push!(chk, name => ok); say(ok ? "PASS " : "FAIL ", name); ok)
    return chk, t
end

function run_unit()
    say("== S96-0h --mode unit (P22-DELAYED-CUE x CONT_LIN30_S4_RELU x REF_MEM_S4_RELU x full-delay first-hungry-step E_mem'; no episode, no seed), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    chk, t = new_checks()
    ok = try
        unit_checks(t); true
    catch e
        say("ERROR: ", sprint(showerror, e)); false
    end
    nfail = count(x -> !last(x), chk)
    say("checks: $(length(chk)) total, $(length(chk) - nfail) PASS, $nfail FAIL")
    pass = ok && nfail == 0
    say(pass ? "UNIT_PASS" : "UNIT_FAIL")
    return pass
end

# Replays the in-place engine up to the head of step s_target and returns a copy of the World at that head (tamper tests).
function world_at_head(buf, c, s_target)
    s_target >= 1 || error("world_at_head: step 0 not supported")
    w0 = Ref{Any}(nothing)
    run_case(buf, c; obs = (s, w, args...) -> (s == s_target - 1 && (w0[] = deepcopy(w)); nothing))
    return w0[]
end
# The step pipeline of the engine up to (and including) step!, on a copy of the World at the head of step s.
function head_and_step!(w, c, s, h_in)
    W = c[2]; mask = get(c[6], :mask_vision, true); env = KE.base_env_cue(c[7])
    cx, cy = SC.torus_centroid(w); raw = SC.vision(w.A, cx, cy)
    vo = (c[4] === :off || (mask && light_at_relu(s) == 0)) ? (0, 0, 0, 0) : raw
    ctl, _ = eval_lin90_s4_relu(W, (vo..., SC.intero(w)), h_in)
    SC.step!(w, [(i, SC.PATCH_AMT) for i in env.sites[s+1]], SC.NOCTL)
    return ctl_to_vel(ctl)
end

# ================================================================ the freeze files
# src (tests only): the freeze text in memory instead of the file at path.
function verify_freeze(path::String, required::Vector{String}; src::Union{Nothing,String} = nothing, quiet::Bool = false)
    src === nothing && !isfile(path) && error("FREEZE: $path missing")
    lines = filter(l -> !isempty(strip(l)) && !startswith(strip(l), "#"), src === nothing ? readlines(path) : split(src, '\n'))
    length(lines) == N_FREEZE_LINES || error("FREEZE: $(basename(path)): $(length(lines)) lines, expected exactly $N_FREEZE_LINES")
    seen = Dict{String,String}()
    for l in lines
        m = match(r"^([0-9a-f]{64})  (\S+)$", l); m === nothing && error("FREEZE: malformed line $(repr(l))")
        p = joinpath(LAB, m[2]); isfile(p) || error("FREEZE: $(m[2]) missing")
        sha_file(p) == m[1] || error("FREEZE: sha256 of $(m[2]) differs from the frozen $(m[1])")
        quiet || say("FREEZE OK  $(m[2])"); seen[m[2]] = m[1]
    end
    (length(seen) == N_FREEZE_LINES && sort(collect(keys(seen))) == sort(required)) ||
        error("FREEZE: the $N_FREEZE_LINES frozen paths of $(basename(path)) differ from $(required)")
    return seen
end

# ================================================================ --mode gs (once, after freeze-s96-0h-gs-precheck.txt)
nomem_name(b::Symbol) = "NOMEM_$(b)_C6"
hfmt(h) = h === nothing ? "-" : "(" * join(Int.(h), ",") * ")"
nfmt(x) = x === nothing ? "-" : string(x isa Bool ? Int(x) : x)
# The per-trial descriptive diagnostics (e3) of one run.
function show_cue(label, cd)
    for x in cd.trials
        x.reached || (say("  $label trial $(x.k) ($(SC.DIR_NAMES[x.d_k])): not reached"); continue)
        say("  $label trial $(x.k) ($(SC.DIR_NAMES[x.d_k])): on_prev $(Int(x.on_prev_at_start)); light vis_par +$(x.vis_par_pos)/-$(x.vis_par_neg) net $(x.net_par) one_sided $(x.one_sided_pos_count) cue_start_delay $(x.cue_start_delay) early_both_0_3 $(x.early_both_on_0_3) p_cue_arrival $(x.p_cue_arrival_rel) h_end $(hfmt(x.h_end)) dir_match $(Int(x.dir_match)); dark target arrival $(x.dark_target_arrival_rel) intero_lag $(x.s_intero_lag_after_entry) overshoot $(x.dark_target_overshoot_cells) redepart $(x.redeparture_count_while_h_ge_256) harvest $(x.dark_harvest_spores) dark_end_h_dk $(nfmt(x.dark_end_h_dk))")
    end
    say("  $label: reached $(cd.n_reached)/8, n_dir_match $(cd.n_dir_match), n_wta_dir_match $(cd.n_wta_dir_match), n_on_prev $(cd.n_on_prev), n_dir_match_given_on_prev $(cd.n_dir_match_given_on_prev), n_dark_target_arrivals $(cd.n_dark_target_arrivals), total_redepartures (h_in[d_k] >= 256) $(cd.total_redepartures), max_dark_end_h_dk $(nfmt(cd.max_dark_end_h_dk))")
    say("  $label: h_at_s40 (r.h_in[41]) $(hfmt(cd.h_at_s40)); dark_diagonal_cmds $(cd.dark_diagonal_cmds); redepart steps $(cd.total_redepart_steps), misdirected $(cd.total_misdirected_redepartures)")
end
# The redepart heads of every reached trial (s96_0h_core.jl r4): pre-update h_in, the 4 signed WTA margins, h_carry, misdirected.
function show_redepart(label, cd)
    for x in cd.trials
        x.reached || continue
        say("  $label trial $(x.k) ($(SC.DIR_NAMES[x.d_k])): wta_dir_match $(Int(x.wta_dir_match)) (margin at h_end $(wta_margin(x.h_end, x.d_k))); redeparts $(x.n_redeparts) misdirected $(x.misdirected_redepartures) max h_carry $(nfmt(x.max_redepart_h_carry))")
        for y in x.redeparts
            say("    s $(y.s) vel $(y.vel_cmd) h_in $(hfmt(y.h_in)) margins (E,W,S,N) $(y.wta_margins) any>=256 $(Int(y.any_margin_ge256)) h_carry $(y.h_carry) misdirected $(Int(y.misdirected))")
        end
    end
end
# The per-window full-delay first-hungry-step E_mem' diagnostics (S960fCore f3) of one run.
function show_hungry(label, hd)
    for x in hd.rows
        say("  $label E_mem' trial $(x.k) ($(SC.DIR_NAMES[x.d_k])): s0 $(x.s0) s_h $(x.s_h) first_hungry_rel $(x.first_hungry_rel) h_at_first_hungry (live r.h_in[s_h+1][d_k]) $(x.h_at_first_hungry) replay_h_eval_dk (H0 replay) $(x.replay_h_eval_dk) live_match $(Int(x.live_match))")
    end
    say("  $label: n_eligible_windows $(hd.n_eligible) (not eligible / not reached: k $(setdiff(1:N_TRIALS, [x.k for x in hd.rows]))), n_live_match $(hd.n_live_match)/$(hd.n_eligible), max_first_hungry_rel $(nfmt(hd.max_first_hungry_rel)), min live h_at_first_hungry $(nfmt(hd.min_live_h_at_first_hungry)), min replay_h_eval_dk $(nfmt(hd.min_replay_h_eval_dk))")
end
function show_summary(label, r, cd)
    w = KD.wzero_survival_info(r)
    say(@sprintf("  %-24s steps %4d spores %3d first spore %4d; dark target arrivals %d/8; dark harvest spores %s (total %d)", label, w.steps,
                 w.spores, w.first_spore_step, cd.n_dark_target_arrivals,
                 join([x.reached ? string(x.dark_harvest_spores) : "-" for x in cd.trials], "/"),
                 sum((x.dark_harvest_spores for x in cd.trials if x.reached); init = 0)))
end
function gs_run()
    isfile(GS_OUT) && error("GS-ONCE: $GS_OUT exists; the synthetic seed is run once only")
    say("== S96-0h GS (GS-INPLACE + GS-PRECHECK, P22-DELAYED-CUE x reference policy REF_MEM_S4_RELU, synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    chk, t = new_checks()
    inplace = false; pre = false; gs_ok = false; hdm = nothing
    try
        say("-- 0. freeze-s96-0h-gs-precheck.txt ($N_FREEZE_LINES lines)")
        verify_freeze(FREEZE_GS, FREEZE_GS_REQUIRED)
        t("freeze-s96-0h-gs-precheck.txt: $N_FREEZE_LINES/$N_FREEZE_LINES sha256 OK, paths == the required $N_FREEZE_LINES", true)
        pr = unit_checks(t)
        G = pr.gs["precheck_gates"]
        seed = guard_seed(GS_SEED, :gs)
        say("-- 10. in-place vs deepcopy reference on seed $seed (all steps, World, move / spore records, h_in / h_next / raw vision, head records)")
        env = make_env_p22_s96h(seed, 0); envn = make_env_p22(seed, 0)
        t("env: make_env_p22_s96h($seed, 0) trial_dirs == trial_patch_dirs_s96h (S96-0h:patch_dir), centres == patch_centers_p22_delayed_cue, 16 jumps; P_cue / P_target / sites from P_{k-1}",
          env.trial_dirs == trial_patch_dirs_s96h(seed, 0) && env.env.centers == KE.patch_centers_p22_delayed_cue(env.trial_dirs) &&
          KE.n_jumps(env.env.centers) == 16 && env.env.dirs == env.trial_dirs[1:4] &&
          all(env.env.centers[trial_start(k)+1] == env.p_cue[k] && env.env.centers[trial_start(k)+T_CUE+1] == env.p_target[k] for k in 1:8))
        say("  env (P22-DELAYED-CUE): trial_dirs $(join(SC.DIR_NAMES[d] for d in env.trial_dirs)); P_target $(join(env.p_target, " ")); donor trial_dirs $(join(SC.DIR_NAMES[d] for d in make_donor_env_p22_s96h(seed, 0).trial_dirs)); unmasked P22 dirs $(join(SC.DIR_NAMES[d] for d in envn.dirs))")
        buf = P22Buf()
        dn_i = build_self_mem_donor_s96h(seed, 0, REF_MEM_S4_RELU, C8; buf = buf); dn_r = build_self_mem_donor_s96h(seed, 0, REF_MEM_S4_RELU, C8)
        dz_i = build_self_mem_donor_s96h(seed, 0, W90_ZERO, C8; buf = buf); dz_r = build_self_mem_donor_s96h(seed, 0, W90_ZERO, C8)
        for (n, a, b) in (("SELF_MEM_DONOR (REF_MEM_S4_RELU, C8)", dn_i, dn_r), ("SELF_MEM_DONOR (W90_ZERO, C8)", dz_i, dz_r))
            say(@sprintf("  %-34s restarts %d heads %4d spores %3d moves %3d  in-place == ref %s", n, a.restarts, length(a.h_rec),
                         nspores(a.res), a.res.ms.moves, a.h_rec == b.h_rec && result_eq(a.res, b.res)))
        end
        dead_after = falses(SC.T_GEN)
        dn_obs = run_p22_relu_episode!(buf, make_donor_env_p22_s96h(seed, 0), "SELF_MEM_DONOR", REF_MEM_S4_RELU, C8, :live, :live; donor = true,
                                      obs = (s, w, args...) -> (dead_after[s+1] = all(==(0x00), w.C); nothing))
        rs_chain = result_eq(dn_obs, dn_i.res) && donor_chain_ok(dn_i.res.h_in, dn_i.res.h_cur, dead_after, dn_i.restarts)
        t("2 self-memory donors in-place == deepcopy (1000 heads); donor h_rec == its h_in; observed donor rerun == donor; h_in[s] == H0 on step 0 / restart steps, == h_next[s-1] on every other step, deaths == restarts ($(dn_i.restarts))",
          dn_i.h_rec == dn_r.h_rec && result_eq(dn_i.res, dn_r.res) && dz_i.h_rec == dz_r.h_rec && result_eq(dz_i.res, dz_r.res) &&
          dn_i.h_rec == dn_i.res.h_in && rs_chain && all(==(K.H0), dz_i.h_rec))
        hy = shifted_h_self_s96h(dn_i.h_rec, seed, 0, 1); ky = yoked_mem_k_s96h(seed, 0, 1)
        say("  MEM_YOKED_SELF: k = $ky, donor restarts $(dn_i.restarts), distinct h states fed $(length(unique(hy)))")
        Wm, im = mutate_lin90_s96h(REF_MEM_S4_RELU, seed, 0, 1, 1; force_act = true, force_mem = true)
        say("  MUT1_C8: mutate_lin90_s96h(REF_MEM_S4_RELU, $seed, 0, 1, 1; force both) rows $(im.o), $(im.r)")
        dg = (; collect_diag = true)
        reps = (:E, :brake, :NE, :intero_SW)
        tab = Dict(
            "REF_MEM_S4_RELU_C8" => ("REF_MEM_S4_RELU_C8", REF_MEM_S4_RELU, C8, :live, :live, dg, env),
            "W90_ZERO_C8" => ("W90_ZERO_C8", W90_ZERO, C8, :live, :live, dg, env),
            "W90_ZERO_C6" => ("W90_ZERO_C6", W90_ZERO, C6, :live, :live, dg, env),
            "MEM_RESET_C8" => ("MEM_RESET_C8", REF_MEM_S4_RELU, C8, :live, :reset, dg, env),
            "MEM_YOKED_SELF_C8" => ("MEM_YOKED_SELF_C8", REF_MEM_S4_RELU, C8, :live, :yoked, (; h_yoked = hy, collect_diag = true), env),
            "OFF_C8" => ("OFF_C8", REF_MEM_S4_RELU, C8, :off, :live, dg, env),
            "NOCTL_C4" => ("NOCTL_C4", W90_ZERO, C4, :live, :live, dg, env),
            "NOMASK_MEM_C8" => ("NOMASK_MEM_C8", REF_MEM_S4_RELU, C8, :live, :live, (; mask_vision = false), envn),
            "NOMASK_REF_C6" => ("NOMASK_REF_C6", W_REF90, C6, :live, :live, (; mask_vision = false), envn),
            "MUT1_C8" => ("MUT1_C8", Wm, C8, :live, :live, dg, env))
        for b in reps; tab[nomem_name(b)] = (nomem_name(b), make_listed_nomem(b), C6, :live, :live, dg, env); end
        names = ["REF_MEM_S4_RELU_C8", "W90_ZERO_C8", "W90_ZERO_C6", "MEM_RESET_C8", "MEM_YOKED_SELF_C8", "OFF_C8", "NOCTL_C4", "NOMASK_MEM_C8",
                 "NOMASK_REF_C6", (nomem_name(b) for b in reps)..., "MUT1_C8"]
        length(names) == 14 || error("GS: $(length(names)) conditions, expected 14")
        res = Dict{String,Any}()
        for n in names
            r = bit_eq_check(buf, tab[n]); res[n] = r
            p = r.ref; ms = p.ms
            say(@sprintf("  %-22s steps %4d spores %3d track %4d moves %3d cmd %3d coll %2d en %3d port %d  bit_eq %s%s",
                         n, p.ep.steps, nspores(p), p.ep.metrics.track, ms.moves, ms.cmd, ms.blocked_collision, ms.blocked_energy,
                         ms.blocked_port, r.eq, r.eq ? "" : "  (first mismatch at step $(r.first_bad), $(r.bad) steps)"))
        end
        nsettle = sum(nspores(res[n].ref) for n in names) + nspores(dn_i.res) + nspores(dz_i.res)
        nmoves = sum(res[n].ref.ms.moves for n in names) + dn_i.res.ms.moves + dz_i.res.ms.moves
        t("bit_eq: $(length(names)) conditions + 2 donors, in-place == deepcopy on every step incl. the head records ($nsettle spore / $nmoves move 2400-bit settlements incl. donors)",
          all(res[n].eq for n in names))

        say("-- semantics on the trajectories")
        rm = res["REF_MEM_S4_RELU_C8"].ref; n = rm.ep.steps
        for x in names; assert_nonneg_trajectory!(res[x].ref); assert_nonneg_trajectory!(res[x].inpl); end
        for d in (dn_i, dn_r, dz_i, dz_r); assert_nonneg_trajectory!(d.res); end
        t("nonnegative trajectory (g5): 0 <= h_d <= 1024 on every head (h_in and h_next) of all $(length(names)) conditions (in-place and reference) and the 2 donors", true)
        t("occlusion: vis_obs == 0 on every dark head, == raw vision on every light head (REF_MEM_S4_RELU_C8, MUT1_C8); NOMASK vis_obs == raw; OFF all 0",
          all(r -> all(s -> r.vis_obs[s+1] == (light_at_relu(s) == 0 ? (0, 0, 0, 0) : r.ep.vis_rec[s+1]), 0:r.ep.steps-1),
              (rm, res["MUT1_C8"].ref)) &&
          res["NOMASK_MEM_C8"].ref.vis_obs == res["NOMASK_MEM_C8"].ref.ep.vis_rec && all(==((0, 0, 0, 0)), res["OFF_C8"].ref.vis_obs))
        ndi = count(s -> light_at_relu(s) == 0 && rm.intero[s+1] == 1, 0:n-1)
        say("  REF_MEM_S4_RELU_C8: dark heads with s_intero = 1: $ndi / $(count(s -> light_at_relu(s) == 0, 0:n-1)); dark heads with a non-zero command: $(count(s -> light_at_relu(s) == 0 && rm.vel_cmd[s+1] != (0, 0), 0:n-1))")
        t("s_intero is never masked (dark heads with s_intero = 1 exist: $ndi) and equals the engine-independent ref_intero (bit_eq)", ndi >= 1)
        okc = all(begin
                      r = res[nm].ref; W = tab[nm][2]
                      all(s -> (r.ctl[s+1], r.h_cur[s+1]) == eval_lin90_s4_relu(W, (r.vis_obs[s+1]..., r.intero[s+1]), r.h_in[s+1]) &&
                               r.vel_cmd[s+1] == ctl_to_vel(r.ctl[s+1]), 0:r.ep.steps-1)
                  end for nm in names)
        t("every head: (ctl, h_next) == eval_lin90_s4_relu(W, (vis_obs, s_intero), h_in) and vel_cmd == ctl_to_vel(ctl) ($(length(names)) conditions)", okc)
        t("memory modes: live h_in[s] == h_next[s-1] (h_0 = H0); MEM_RESET h_in all H0; MEM_YOKED_SELF h_in[s] == h_yoked[s] (== donor h_in[src(s)])",
          all(s -> rm.h_in[s+1] == (s == 0 ? K.H0 : rm.h_cur[s]), 0:n-1) && all(==(K.H0), res["MEM_RESET_C8"].ref.h_in) &&
          (ry = res["MEM_YOKED_SELF_C8"].ref; all(s -> ry.h_in[s+1] == hy[s+1] == dn_i.h_rec[KE.yoked_mem_src_idx_cue(s, ky)+1], 0:ry.ep.steps-1)))
        t("REF_MEM_S4_RELU on its trajectory: vis_obs != 0 -> ctl_1..4 == vis_obs; vis_obs == 0 -> ctl_d == [s_intero == 1 and wta_margin(h_in, d) >= 256] (at most 1 direction); brake 0",
          all(s -> begin
                  v = rm.vis_obs[s+1]; c = rm.ctl[s+1]; h = rm.h_in[s+1]
                  (c[1], c[2], c[3], c[4]) == (v != (0, 0, 0, 0) ? v : Tuple(Int(rm.intero[s+1] == 1 && wta_margin(h, d) >= 256) for d in 1:4)) && c[5] == 0
              end, 0:n-1))
        ri = res[nomem_name(:intero_SW)].ref; re = res[nomem_name(:E)].ref
        t("W90_ZERO_C8 / W90_ZERO_C6 / NOCTL_C4 / OFF_C8 never move; NOMEM_E commands (1,0) and NOMEM_intero_SW (-1,1) iff s_intero 1 on every dark head",
          all(res[x].ref.ms.moves == 0 for x in ("W90_ZERO_C8", "W90_ZERO_C6", "NOCTL_C4", "OFF_C8")) &&
          all(s -> re.vis_obs[s+1] != (0, 0, 0, 0) || re.vel_cmd[s+1] == (1, 0), 0:re.ep.steps-1) &&
          all(s -> ri.vis_obs[s+1] != (0, 0, 0, 0) || ri.vel_cmd[s+1] == (ri.intero[s+1] == 1 ? (-1, 1) : (0, 0)), 0:ri.ep.steps-1))
        s3 = run_p22_episode!(buf, envn, "S953_REF_C6", W_REF_TRACK_P22, C6, :live, :off); q = res["NOMASK_REF_C6"].ref
        t("the ReLU engine with embed(W_REF_TRACK_P22) (state rows 0), n_cost 6, unmasked == the frozen S953Core.run_p22_episode! (spores, digest, vis, vel, moves)",
          q.ep.final_digest == s3.pr.ep.final_digest && length(q.ep.spores) == length(s3.pr.ep.spores) &&
          all(SC.same_rec(x, y) for (x, y) in zip(q.ep.spores, s3.pr.ep.spores)) && q.ep.vis_rec == s3.pr.ep.vis_rec &&
          q.vel_cmd == s3.vel_cmd && fields_eq(q.ms, s3.ms) && q.ep.max_cons_err === s3.pr.ep.max_cons_err)
        b0m = K.run_p22_mem_episode!(buf, envn, "NOMASK_REF_C6", W_REF90, C6, :live, :live; mask_vision = false)
        t("unmasked: the ReLU engine on NOMASK_REF_C6 == the frozen S960bCore.run_p22_mem_episode! on make_env_p22 (embed(W_REF_TRACK_P22), n_cost 6; all fields; REF_MEM_S4_RELU is not compared with the signed engine)",
          result_eq(q, b0m))
        cdm = relu_trial_diag(rm, env); cdr = relu_trial_diag(res["MEM_RESET_C8"].ref, env)
        hd = rm.diag.heads
        t("head records: one per step ($(length(hd)) == $n); s < 40 all false; trial overlaps only within the head's trial; relu_trial_diag light fields == hand counts on vis_obs / h_cur, wta_dir_match == [wta_margin(h_end, d_k) >= 256]",
          length(hd) == n && all(s -> !hd[s+1][2] && !hd[s+1][3] && !hd[s+1][4], 0:min(n, T_START)-1) &&
          all(x -> !x.reached || (x.h_end == rm.h_cur[trial_start(x.k)+T_CUE] && x.vis_par_pos == count(s -> rm.vis_obs[s+1][x.d_k] == 1, trial_start(x.k):trial_start(x.k)+T_CUE-1) &&
                                  x.dir_match == dir_match_h(x.h_end, x.d_k) && x.wta_dir_match == (wta_margin(x.h_end, x.d_k) >= 256)), cdm.trials) &&
          cdr.n_dir_match == 0)
        segs = probe_segments_relu_hungry(rm); rz = res["MEM_RESET_C8"].ref
        pl = probe_mem_run_relu_hungry(REF_MEM_S4_RELU, rm); pr0 = probe_mem_run_relu_hungry(REF_MEM_S4_RELU, rz; mem_mode = :reset)
        hdm = relu_hungry_diag(REF_MEM_S4_RELU, rm, env); hdr = relu_hungry_diag(REF_MEM_S4_RELU, rz, env; mem_mode = :reset)
        nwin = count(s0 -> light_at_relu(s0) == 0 && light_at_relu(s0 - 1) == 1, 1:n-1)
        say("  E_mem' (full delay, first hungry dark step s_h) on trajectories: REF_MEM_S4_RELU live x $(pl.x) y $(pl.y) n_eligible_windows $(pl.n_eligible) n_live_match $(pl.n_live_match); MEM_RESET (:reset) x $(pr0.x) y $(pr0.y) n_eligible_windows $(pr0.n_eligible) n_live_match $(pr0.n_live_match)  (n, nflip, dsum, nequiv)")
        t("E_mem' windows: $(length(segs)) eligible of $nwin reached dark windows (s0 = 56 + 120 j, s_h the first step with s_intero 1, s_intero 0 on s0..s_h - 1, history 16 + delta); MEM_RESET on its trajectory dsum 0 and every h_eval === H0",
          all(x -> (x.s0 - 56) % 120 == 0 && length(x.hist) == T_CUE + x.delta && rm.intero[x.s_h+1] == 1 && all(u -> rm.intero[u+1] == 0, x.s0:x.s_h-1), segs) &&
          length(segs) <= nwin && pl.n_eligible == hdm.n_eligible == length(segs) && pr0.x[3] == 0 && pr0.y[3] == 0 &&
          all(w -> w.h_eval === K.H0, pr0.windows))

    say("-- arm order reversal on one shared buffer")
    shb = P22Buf()
    dig(order) = Dict(x => step_digest(obs -> run_case(shb, tab[x]; obs = obs)) for x in order)
    dfwd = dig(names); drev = dig(reverse(names))
    t("arm order reversal: $(length(names)) runs forward vs reverse on one buffer, step digests identical", all(dfwd[x] == drev[x] for x in names))

        say("-- negative controls")
        cref = tab["REF_MEM_S4_RELU_C8"]
        sn = deepcopy(res["REF_MEM_S4_RELU_C8"].snaps); j = cld(length(sn), 2)
        sn[j][3][findfirst(!=(0x00), sn[j][4])] = nextfloat(sn[j][3][findfirst(!=(0x00), sn[j][4])])
        cc = compare_inplace(buf, cref, sn)
        t("NC: one ulp of B in the reference at step $(sn[j][1]) found at exactly that step", cc.bad == 1 && cc.first_bad == sn[j][1])
        sn = deepcopy(res["REF_MEM_S4_RELU_C8"].snaps); jh = findfirst(x -> x[1] > 100, sn)
        if jh === nothing
            t("NC: no reference record past step 100 (the h_in tamper check cannot run)", false)
        else
        hs = sn[jh][11]; sn[jh] = (sn[jh][1:10]..., ((hs[1][1] + Int16(1), hs[1][2], hs[1][3], hs[1][4]), hs[2], hs[3]))
        cc = compare_inplace(buf, cref, sn)
        t("NC: one h_in value +1 in the reference record at step $(sn[jh][1]) found at that step", cc.bad == 1 && cc.first_bad == sn[jh][1])
        end
        rdg = deepcopy(res["REF_MEM_S4_RELU_C8"].ref)
        hb = copy(rdg.diag.heads); jb = cld(length(hb), 2); hb[jb] = (hb[jb][1], hb[jb][2], hb[jb][3], !hb[jb][4])
        bad_diag = MemResult(rdg.ep, rdg.ms, rdg.vel_cmd, rdg.vis_obs, rdg.intero, rdg.h_in, rdg.h_cur, rdg.ctl, rdg.restarts, (heads = hb,))
        t("NC: a head record with its target overlap flipped != the in-place result (result_eq compares diag)",
          !result_eq(bad_diag, res["REF_MEM_S4_RELU_C8"].inpl) && result_eq(rdg, res["REF_MEM_S4_RELU_C8"].inpl))
        # 2400-bit move and spore settlement tamper on the real trajectory
        sm = find_witness_step(t, res["REF_MEM_S4_RELU_C8"].snaps, n, move_witness, "move")
        if sm !== nothing
        wm = world_at_head(buf, cref, sm); w1 = deepcopy(wm)
        v = head_and_step!(w1, cref, sm, rm.h_in[sm+1])
        mv_ok = C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2])
        t1 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.B[findfirst(!=(0x00), w.C)] += 1 / 256)), "MOVE-")
        t2 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.port.reservoir += 1 / 256)), "MOVE-")
        t3 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.A[1] = nextfloat(w.A[1]))), "MOVE-")
        t("NC: the replayed move at step $sm == the recorded one; tampered B (+1/256) / port / one ulp of A after the move -> MOVE- (2400-bit gate)",
          same_move(mv_ok, res["REF_MEM_S4_RELU_C8"].snaps[sm+1][10]) && t1 && t2 && t3)
        end
        ss = find_witness_step(t, res["REF_MEM_S4_RELU_C8"].snaps, n, spore_witness, "spore")
        if ss !== nothing
        w2 = deepcopy(world_at_head(buf, cref, ss))
        v = head_and_step!(w2, cref, ss, rm.h_in[ss+1])
        C3.move_main_comp_conserved!(w2, v[1], v[2]); SC.kc_upkeep!(w2, C8)
        b2 = P22Buf(); pre_port = (w2.port.reservoir, w2.port.outflow, w2.port.inflow)
        rec, dfr = SC.try_spore!(b2, w2, C8, ss)
        check_spore_replay_tamper!(t, ss, rec, dfr, res["REF_MEM_S4_RELU_C8"].snaps[ss+1][9], b2, pre_port, w2, C8)
        end
        hyI = [(Int(h[1]), Int(h[2]), Int(h[3]), Int(h[4])) for h in hy]
        hyN = copy(hy); hyN[500] = (Int16(0), Int16(-1), Int16(0), Int16(0))
        t("NC: engine argument refusals (h_yoked without :yoked, :yoked without h_yoked, 999-step / Int-typed / negative-entry h_yoked, :reset donor, vision :yoked, mask_vision / env mismatch, diag unmasked); the reference engine refuses a negative h_yoked too",
          caught(() -> run_p22_relu_episode!(buf, env, "x", REF_MEM_S4_RELU, C8, :live, :yoked; h_yoked = hyN), "ENGINE") &&
          caught(() -> run_p22_relu_deepcopy_ref(env, "x", REF_MEM_S4_RELU, C8, :live, :yoked; h_yoked = hyN), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, env, "x", REF_MEM_S4_RELU, C8, :live, :live; h_yoked = hy), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, env, "x", REF_MEM_S4_RELU, C8, :live, :yoked), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, env, "x", REF_MEM_S4_RELU, C8, :live, :yoked; h_yoked = hy[1:999]), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, env, "x", REF_MEM_S4_RELU, C8, :live, :yoked; h_yoked = hyI), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, env, "x", REF_MEM_S4_RELU, C8, :live, :reset; donor = true), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, env, "x", REF_MEM_S4_RELU, C8, :yoked, :live), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, env, "x", REF_MEM_S4_RELU, C8, :live, :live; mask_vision = false), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, envn, "x", REF_MEM_S4_RELU, C8, :live, :live), "ENGINE") &&
          caught(() -> run_p22_relu_episode!(buf, envn, "x", REF_MEM_S4_RELU, C8, :live, :live; mask_vision = false, collect_diag = true), "ENGINE"))
        maxerr = max(maximum(res[x].ref.ep.max_cons_err for x in names), dn_i.res.ep.max_cons_err, dz_i.res.ep.max_cons_err)
        say(@sprintf("max conservation error %.3e (< 1e-9)", maxerr))
        t("conservation: max |total + exported - total0| < 1e-9 over all runs", maxerr < G["max_cons_err"])
        inplace = all(last, chk)
        say("GS-INPLACE: ", inplace ? "PASS" : "FAIL")

        say("== GS-PRECHECK (seed $seed, make_env_p22_s96h(seed, 0), ReLU engine; S = spores paid)")
        S = Dict{String,Int}(n => nspores(res[n].ref) for n in names)
        smem = S["REF_MEM_S4_RELU_C8"]; Hn = G["headroom_num"]; Hd = G["headroom_den"]
        (G["require_d1_zero_nonempty"] && G["require_emem_null_flip_zero"] && G["require_dark_arrivals_gt_reset"]) ||
            error("CONFIG: the D1 pre-gate, the E_mem' null gate and the arrivals-vs-reset gate are required")
        okz = S["W90_ZERO_C8"] >= 1 && S["W90_ZERO_C6"] >= 1
        t("GS-PRECHECK (0) D1 pre-gate: W90_ZERO_C8 = $(S["W90_ZERO_C8"]) >= 1 and W90_ZERO_C6 = $(S["W90_ZERO_C6"]) >= 1", okz)
        okh = false; okd = false; oke = false; oka = false; okp = false
        check_emem_null_before_d1(pr0, okz)
        if okz
            for b in LISTED_NOMEM_18
                nm = nomem_name(b); haskey(S, nm) && continue
                S[nm] = nspores(run_p22_relu_episode!(buf, env, nm, make_listed_nomem(b), C6, :live, :live))
            end
            say(@sprintf("  %-24s %6s  %s", "condition", "S", "10*S_mem >= 13*S"))
            say(@sprintf("  %-24s %6d", "REF_MEM_S4_RELU_C8", smem))
            okh = smem > 0
            for b in LISTED_NOMEM_18
                sb = S[nomem_name(b)]; ok = Hd * smem >= Hn * sb; okh &= ok
                say(@sprintf("  %-24s %6d  %d >= %d %s", nomem_name(b), sb, Hd * smem, Hn * sb, ok))
            end
            okd = cdm.n_dir_match >= G["min_dir_match_trials"]
            oke = true
            oka = cdm.n_dark_target_arrivals >= G["min_dark_target_arrivals"] && cdm.n_dark_target_arrivals > cdr.n_dark_target_arrivals
            okp = (pl.x[2] + pl.y[2]) >= G["min_intact_emem_nflip"] && (pl.x[3] + pl.y[3]) >= G["min_intact_emem_dsum"]
            t("GS-PRECHECK (1): S_mem = $smem > 0 and 10*S_mem >= 13*S_b for all 18 listed memoryless baselines (best $(maximum(S[nomem_name(b)] for b in LISTED_NOMEM_18)))", okh)
            t("GS-PRECHECK (2): light-end direction match n_dir_match = $(cdm.n_dir_match) >= $(G["min_dir_match_trials"]) of 8 (predicted >= $(pr.gs["predicted_verdict"]["predicted_min_dir_match"]))", okd)
            t("GS-PRECHECK (3): E_mem' (probe_mem_run_relu_hungry, :reset) null on MEM_RESET_C8 flip x $(pr0.x[2]) y $(pr0.y[2]) == 0 (a flip > 0 stops earlier with PROBE-NULL-REJECT)", oke)
            t("GS-PRECHECK (4): dark target arrivals REF_MEM_S4_RELU_C8 $(cdm.n_dark_target_arrivals) >= $(G["min_dark_target_arrivals"]) of 8 and > MEM_RESET_C8 $(cdr.n_dark_target_arrivals)", oka)
            t("GS-PRECHECK (5): intact E_mem' (probe_mem_run_relu_hungry, $(pl.n_eligible) eligible windows) non-degenerate: nflip x+y = $(pl.x[2] + pl.y[2]) >= $(G["min_intact_emem_nflip"]) and dsum x+y = $(pl.x[3] + pl.y[3]) >= $(G["min_intact_emem_dsum"])", okp)
        else
            say("GS-PRECHECK (0) D1 pre-gate FAIL -> STOP: the 14 remaining listed baselines are not run and gates (1)..(5) are not evaluated (W90_ZERO starves on the delayed-cue environment)")
        end
        for c in ("MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8", "W90_ZERO_C8", "W90_ZERO_C6", "NOMASK_MEM_C8", "NOMASK_REF_C6", "MUT1_C8")
            say(@sprintf("  %-24s %6d  (reference, not gated)", c, S[c]))
        end
        pre = okz && okh && okd && oke && oka && okp
        pv = pr.gs["predicted_verdict"]
        say("-- descriptive diagnostics (not gated; D-S96-0h §1 P2)")
        show_cue("REF_MEM_S4_RELU_C8", cdm)
        cdy = relu_trial_diag(res["MEM_YOKED_SELF_C8"].ref, env)
        show_cue("MEM_RESET_C8 (reference)", cdr); show_cue("MEM_YOKED_SELF_C8 (reference)", cdy)
        for (c, cd) in (("REF_MEM_S4_RELU_C8", cdm), ("MEM_RESET_C8", cdr), ("MEM_YOKED_SELF_C8", cdy),
                        ("W90_ZERO_C8", relu_trial_diag(res["W90_ZERO_C8"].ref, env)), ("W90_ZERO_C6", relu_trial_diag(res["W90_ZERO_C6"].ref, env)))
            show_summary(c, res[c].ref, cd)
        end
        show_redepart("REF_MEM_S4_RELU_C8", cdm)
        show_hungry("REF_MEM_S4_RELU_C8", hdm); show_hungry("MEM_RESET_C8 (reference, :reset)", hdr)
        say("  normal P2-2 non-interference (descriptive here, gated in dev D2.3): NOMASK_MEM_C8 $(S["NOMASK_MEM_C8"]) vs NOMASK_REF_C6 $(S["NOMASK_REF_C6"])")
        hits = Bool[]; hm(ok) = (push!(hits, ok); ok ? "HIT" : "MISS"); miss(why) = (push!(hits, false); "MISS ($why)")
        say("  predicted_min_dir_match $(pv["predicted_min_dir_match"]) vs observed n_dir_match $(cdm.n_dir_match): ", hm(cdm.n_dir_match >= pv["predicted_min_dir_match"]))
        say("  predicted_min_dark_target_arrivals $(pv["predicted_min_dark_target_arrivals"]) vs observed $(cdm.n_dark_target_arrivals): ", hm(cdm.n_dark_target_arrivals >= pv["predicted_min_dark_target_arrivals"]))
        say("  predicted_max_reset_dark_arrivals $(pv["predicted_max_reset_dark_arrivals"]) vs observed MEM_RESET $(cdr.n_dark_target_arrivals): ", hm(cdr.n_dark_target_arrivals <= pv["predicted_max_reset_dark_arrivals"]))
        say("  predicted_max_dark_diagonal_cmds $(pv["predicted_max_dark_diagonal_cmds"]) vs observed REF_MEM_S4_RELU_C8 $(cdm.dark_diagonal_cmds): ", hm(cdm.dark_diagonal_cmds <= pv["predicted_max_dark_diagonal_cmds"]))
        say("  predicted_max_misdirected_redepartures $(pv["predicted_max_misdirected_redepartures"]) vs observed $(cdm.total_misdirected_redepartures) (of $(cdm.total_redepart_steps) redepart steps): ", hm(cdm.total_misdirected_redepartures <= pv["predicted_max_misdirected_redepartures"]))
        say("  predicted_max_dark_end_h_dk $(pv["predicted_max_dark_end_h_dk"]) vs observed $(nfmt(cdm.max_dark_end_h_dk)): ",
            cdm.max_dark_end_h_dk === nothing ? miss("no dark end reached") : hm(cdm.max_dark_end_h_dk <= pv["predicted_max_dark_end_h_dk"]))
        say("  predicted_min_h_at_first_hungry $(pv["predicted_min_h_at_first_hungry"]) vs observed (live) $(nfmt(hdm.min_live_h_at_first_hungry)): ",
            hdm.n_eligible == 0 ? miss("no eligible window") : hm(hdm.min_live_h_at_first_hungry >= pv["predicted_min_h_at_first_hungry"]))
        say("  predicted_full_survival_steps $(pv["predicted_full_survival_steps"]) vs observed REF_MEM_S4_RELU_C8 steps $(rm.ep.steps): ", hm(rm.ep.steps >= pv["predicted_full_survival_steps"]))
        length(hits) == length(PRED_DIAG_KEYS) == 8 || error("GS: $(length(hits)) descriptive predictions reported, expected 8")
        say("  pre-registered descriptive predictions: $(count(hits))/$(length(hits)) HIT (not gated)")
        mis = [y for x in cdm.trials if x.reached for y in x.redeparts if y.misdirected]
        say("  HAZARD (§1 P2, descriptive): misdirected redepartures with h_carry >= 256: $(count(y -> y.h_carry >= 256, mis)), with h_carry < 256: $(count(y -> y.h_carry < 256, mis)); the H-B switch applies only to a failed Step 1 with h_carry >= 256 misdirected redepartures (a separate S)")
        say("  scope: this GS-PRECHECK speaks only for {the ReLU clamp state_min = 0 + REF_MEM_S4_RELU} on the synthetic seed $GS_SEED (the S96-0b..0g GS seeds 969998..969993 are consumed and not reused).")
        gs_ok = true
    catch e
        say("ERROR: ", sprint(showerror, e))
    end
    nfail = count(x -> !last(x), chk)
    say("checks: $(length(chk)) total, $(length(chk) - nfail) PASS, $nfail FAIL")
    pass = gs_verdict_pass(gs_ok, inplace, pre, nfail)
    say("VERDICT: ", pass ? "GS_PRECHECK_PASS" : "GS_PRECHECK_FAIL [STOP_REDESIGN]")
    mkpath(OUT_DIR); write(GS_OUT, String(take!(LOG)))
    return pass
end

# ================================================================ --mode dev (once, after GS_PRECHECK_PASS and freeze-s96-0h-dev.txt)
# Runs f(buf, j) for j in 1:n in parallel tasks with a fresh P22Buf each; results in slot order.
function run_par(f, n::Int)
    tasks = [Threads.@spawn f(P22Buf(), j) for j in 1:n]
    return [fetch(x) for x in tasks]
end

struct BankEntry
    g::Int
    slot::Int
    seq::Int
    W::K.Lin90
end
function pick_bank(bank::Vector{BankEntry}, n::Int, tagf)
    rem = sort(bank; by = e -> (e.g, e.slot, e.seq)); out = BankEntry[]
    for slot in 1:min(n, length(rem))
        k = Int(tagf(slot) % UInt32(length(rem))) + 1
        push!(out, rem[k]); deleteat!(rem, k)
    end
    return out
end
mem_struct(W) = any(W[lin90_idx(r, j)] != 0 for r in 6:9 for j in 1:10) && any(W[lin90_idx(o, j)] != 0 for o in 1:5 for j in 7:10)
# One arm of D3 (d3): mem_evo :live (P22_MEM_LIVE_MUT) or :reset (P22_MEM_RESET_MUT); returns the re-evaluation picks.
function d3_evolve(seed::Int, mem_evo::Symbol)
    bank = BankEntry[]; paid = Int[]; maxerr = 0.0
    arm = mem_evo === :live ? "P22_MEM_LIVE_MUT" : "P22_MEM_RESET_MUT"
    for g in 0:G_DEV-1
        env = make_env_p22_s96h(guard_seed(seed, :dev), g)
        Ws = g == 0 ? [W90_ZERO for _ in 1:N_POP] : [e.W for e in pick_bank(bank, N_POP, sl -> SC.derive_u32("S96-0h:pick", seed, g, sl))]
        if isempty(Ws)
            push!(paid, 0); bank = BankEntry[]; continue
        end
        rs = run_par((b, j) -> run_p22_relu_episode!(b, env, arm, Ws[j], C8, :live, mem_evo), length(Ws))
        nb = BankEntry[]
        for (slot, r) in enumerate(rs)
            maxerr = max(maxerr, r.ep.max_cons_err)
            for q in 1:nspores(r)
                push!(nb, BankEntry(g, slot, q, mutate_lin90_s96h(Ws[slot], seed, g, slot, q)[1]))
            end
        end
        push!(paid, sum(nspores, rs)); bank = nb
    end
    picks = pick_bank(bank, N_REEVAL, sl -> SC.derive_u32("S96-0h:reeval_pick", seed, G_DEV, sl))
    return (paid = paid, Ws = [e.W for e in picks], maxerr = maxerr)
end
function d3_lineage(seed::Int)
    envr = make_env_p22_s96h(guard_seed(seed, :dev), G_DEV)
    Lv = d3_evolve(seed, :live); Lr = d3_evolve(seed, :reset)
    Ws = Lv.Ws; Wr = Lr.Ws
    live = run_par((b, j) -> run_p22_relu_episode!(b, envr, "MEM_LIVE", Ws[j], C8, :live, :live), length(Ws))
    rst = run_par((b, j) -> run_p22_relu_episode!(b, envr, "MEM_RESET_EVAL", Ws[j], C8, :live, :reset), length(Ws))
    rarm = run_par((b, j) -> run_p22_relu_episode!(b, envr, "EVOLVED_RESET", Wr[j], C8, :live, :reset), length(Wr))
    rref = run_p22_relu_episode!(P22Buf(), envr, "REF_MEM_S4_RELU_C8_G24", REF_MEM_S4_RELU, C8, :live, :live)
    maxerr = max(Lv.maxerr, Lr.maxerr, rref.ep.max_cons_err, maximum((r.ep.max_cons_err for r in [live; rst; rarm]); init = 0.0))
    s_live = sum(nspores, live; init = 0); s_reset = sum(nspores, rst; init = 0); s_rarm = sum(nspores, rarm; init = 0)
    n_struct = count(mem_struct, Ws)
    dl = [relu_hungry_diag(Ws[j], live[j], envr) for j in eachindex(Ws)]
    dz = [relu_hungry_diag(Ws[j], rst[j], envr; mem_mode = :reset) for j in eachindex(Ws)]
    pl = [d.probe for d in dl]; pz = [d.probe for d in dz]      # probe_mem_run_relu_hungry (full delay, first hungry dark step)
    for (j, p) in enumerate(pz)
        (p.x[2] == 0 && p.y[2] == 0) ||
            error("PROBE-NULL-REJECT: seed $seed, MEM_RESET_EVAL pick $j: E_mem' flips x $(p.x[2]) / y $(p.y[2]) (must be 0); the probe is rejected")
    end
    return (paid = Lv.paid, paid_reset = Lr.paid, n_reeval = length(Ws), n_reeval_reset = length(Wr), s_live = s_live, s_reset = s_reset,
            s_rarm = s_rarm, s_ref = nspores(rref), n_struct = n_struct, pass = n_struct >= 1 && s_live > s_reset,
            ex = aggregate_mem_probe([p.x for p in pl]), ey = aggregate_mem_probe([p.y for p in pl]),
            zx = aggregate_mem_probe([p.x for p in pz]), zy = aggregate_mem_probe([p.y for p in pz]), maxerr = maxerr, dl = dl, dz = dz)
end
qs(x) = x === nothing ? "n/a" : string(numerator(x), "/", denominator(x))
function gs_passed()
    isfile(GS_OUT) || return false
    ls = filter(!isempty, strip.(readlines(GS_OUT)))
    return !isempty(ls) && ls[end] == "VERDICT: GS_PRECHECK_PASS"
end

function run_dev()
    isfile(DEV_OUT) && error("DEV-ONCE: $DEV_OUT exists; the dev seeds are run once only")
    say("== S96-0h dev (P22-DELAYED-CUE [home 40 + 8 x (16 cue / 104 dark)] x CONT_LIN30_S4_RELU n_cost 8, reference policy REF_MEM_S4_RELU), seeds $(DEV_SEEDS), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    gates = Dict("D0" => false, "D1" => false, "D2" => false, "D3" => false); dev_ok = false
    try
        say("-- freeze-s96-0h-gs-precheck.txt and freeze-s96-0h-dev.txt ($N_FREEZE_LINES lines each)")
        verify_freeze(FREEZE_GS, FREEZE_GS_REQUIRED); verify_freeze(FREEZE_DEV, FREEZE_DEV_REQUIRED)
        gs_passed() || error("GS-PRECHECK: $(relpath(GS_OUT, LAB)) missing or its last line is not VERDICT: GS_PRECHECK_PASS")
        say("GS-PRECHECK OK  $(relpath(GS_OUT, LAB)) ends with VERDICT: GS_PRECHECK_PASS")
        chk, t = new_checks()
        pr = unit_checks(t)
        all(last, chk) || error("D0: $(count(x -> !last(x), chk)) unit checks failed")
        G = pr.dev["gates"]
        maxerr = 0.0
        for s in DEV_SEEDS; guard_seed(s, :dev); end
        gates["D0"] = true
        say("== D1 / D2 (one episode per condition on make_env_p22_s96h(seed, 0); NOMASK on make_env_p22(seed, 0); S = spores paid)")
        bl = [nomem_name(b) for b in LISTED_NOMEM_18]
        conds = ["REF_MEM_S4_RELU_C8", "MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8", "W90_ZERO_C8", "W_ZERO_C6", bl...,
                 "NOMASK_MEM_C8", "NOMASK_REF_C6"]
        S = Dict{Tuple{Int,String},Int}(); logs = Dict{Int,Any}()
        for seed in DEV_SEEDS
            env = make_env_p22_s96h(guard_seed(seed, :dev), 0); envn = make_env_p22(seed, 0)
            dn = build_self_mem_donor_s96h(seed, 0, REF_MEM_S4_RELU, C8; buf = P22Buf())
            hy = shifted_h_self_s96h(dn.h_rec, seed, 0, 1)
            spec = Dict(
                "REF_MEM_S4_RELU_C8" => (REF_MEM_S4_RELU, C8, :live, :live, (; collect_diag = true), env),
                "MEM_RESET_C8" => (REF_MEM_S4_RELU, C8, :live, :reset, (;), env),
                "MEM_YOKED_SELF_C8" => (REF_MEM_S4_RELU, C8, :live, :yoked, (; h_yoked = hy), env),
                "NOCTL_C4" => (W90_ZERO, C4, :live, :live, (;), env), "OFF_C8" => (REF_MEM_S4_RELU, C8, :off, :live, (;), env),
                "W90_ZERO_C8" => (W90_ZERO, C8, :live, :live, (;), env), "W_ZERO_C6" => (W90_ZERO, C6, :live, :live, (;), env),
                "NOMASK_MEM_C8" => (REF_MEM_S4_RELU, C8, :live, :live, (; mask_vision = false), envn),
                "NOMASK_REF_C6" => (W_REF90, C6, :live, :live, (; mask_vision = false), envn))
            for (b, nm) in zip(LISTED_NOMEM_18, bl); spec[nm] = (make_listed_nomem(b), C6, :live, :live, (;), env); end
            rs = run_par((b, j) -> (c = spec[conds[j]]; run_p22_relu_episode!(b, c[6], conds[j], c[1], c[2], c[3], c[4]; c[5]...)), length(conds))
            for (j, nm) in enumerate(conds); S[(seed, nm)] = nspores(rs[j]); maxerr = max(maxerr, rs[j].ep.max_cons_err); end
            maxerr = max(maxerr, dn.res.ep.max_cons_err)
            for r in rs; assert_nonneg_trajectory!(r); end; assert_nonneg_trajectory!(dn.res)
            logs[seed] = (restarts = dn.restarts, k = yoked_mem_k_s96h(seed, 0, 1), ref = rs[1], cd = relu_trial_diag(rs[1], env),
                          hd = relu_hungry_diag(REF_MEM_S4_RELU, rs[1], env))
        end
        say(@sprintf("  %-24s %s  %s", "condition", join([@sprintf("%7d", s) for s in DEV_SEEDS]), "    sum"))
        for nm in conds
            say(@sprintf("  %-24s %s  %7d", nm, join([@sprintf("%7d", S[(s, nm)]) for s in DEV_SEEDS]), sum(S[(s, nm)] for s in DEV_SEEDS)))
        end
        sumc(nm) = sum(S[(s, nm)] for s in DEV_SEEDS)
        wins(a, b) = count(s -> S[(s, a)] > S[(s, b)], DEV_SEEDS)
        # D1
        d1 = all(S[(s, "W90_ZERO_C8")] >= 1 && S[(s, "W_ZERO_C6")] >= 1 for s in DEV_SEEDS)
        say("D1: W90_ZERO_C8 non-empty $(count(s -> S[(s, "W90_ZERO_C8")] >= 1, DEV_SEEDS))/4, W_ZERO_C6 non-empty $(count(s -> S[(s, "W_ZERO_C6")] >= 1, DEV_SEEDS))/4 -> ", d1 ? "PASS" : "FAIL")
        gates["D1"] = d1
        # D2
        Hn = G["mem_headroom_num"]; Hd = G["mem_headroom_den"]; Wn = G["min_seed_wins"]
        smem = sumc("REF_MEM_S4_RELU_C8")
        bstar = bl[argmax([sumc(f) for f in bl])]
        sref_a = sumc(bstar); wa = wins("REF_MEM_S4_RELU_C8", bstar)
        perseed = Dict(s => maximum(S[(s, f)] for f in bl) for s in DEV_SEEDS)
        sref_b = sum(perseed[s] for s in DEV_SEEDS); wb = count(s -> S[(s, "REF_MEM_S4_RELU_C8")] > perseed[s], DEV_SEEDS)
        d2a = smem > 0 && Hd * smem >= Hn * sref_a && wa >= Wn
        d2b = smem > 0 && Hd * smem >= Hn * sref_b && wb >= Wn
        say("D2.1(a) S_mem $smem vs b* = $bstar (sum $sref_a): $Hd*S_mem = $(Hd * smem) >= $Hn*S_b* = $(Hn * sref_a) $(Hd * smem >= Hn * sref_a); wins $wa/4 -> ", d2a ? "PASS" : "FAIL")
        say("D2.1(b) S_mem $smem vs sum M_i $sref_b ($(join([perseed[s] for s in DEV_SEEDS], "/"))): $(Hd * smem) >= $(Hn * sref_b) $(Hd * smem >= Hn * sref_b); wins $wb/4 -> ", d2b ? "PASS" : "FAIL")
        d2c = true
        for c in ("MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8")
            w = wins("REF_MEM_S4_RELU_C8", c); d2c &= w >= Wn
            say("D2.2 REF_MEM_S4_RELU_C8 vs $c: wins $w/4 (sum $smem vs $(sumc(c))) -> ", w >= Wn ? "PASS" : "FAIL")
        end
        nm8 = sumc("NOMASK_MEM_C8"); nr6 = sumc("NOMASK_REF_C6")
        d2d = G["nomask_noninf_den"] * nm8 >= G["nomask_noninf_num"] * nr6
        say("D2.3 unmasked: 10*S_nomask_mem = $(10 * nm8) >= 9*S_nomask_nomem = $(9 * nr6) -> ", d2d ? "PASS" : "FAIL")
        for s in DEV_SEEDS
            L = logs[s]; r = L.ref
            say("  seed $s: donor restarts $(L.restarts), yoked k $(L.k); REF_MEM_S4_RELU dark heads with s_intero 1: $(count(t -> light_at_relu(t) == 0 && r.intero[t+1] == 1, 0:r.ep.steps-1))")
            show_cue("    seed $s REF_MEM_S4_RELU_C8", L.cd); show_hungry("    seed $s REF_MEM_S4_RELU_C8", L.hd)
        end
        gates["D2"] = d2a && d2b && d2c && d2d
        say("D2 -> ", gates["D2"] ? "PASS" : "FAIL")
        # D3
        say("== D3 (W_0 = 0, G_dev = $G_DEV, N_POP = $N_POP, re-evaluation on make_env_p22_s96h(seed, $G_DEV), N_REEVAL = $N_REEVAL, n_cost 8)")
        npass = 0; sref3 = 0; mean_reset = Rational{BigInt}(0); s_rtot = 0; nfull = true
        for seed in DEV_SEEDS
            L = d3_lineage(seed); maxerr = max(maxerr, L.maxerr); npass += L.pass
            sref3 += L.s_ref; s_rtot += L.s_rarm; nfull &= L.n_reeval_reset == N_REEVAL
            mean_reset += L.n_reeval_reset == 0 ? 0 : Rational{BigInt}(L.s_rarm, L.n_reeval_reset)
            say("  seed $seed: LIVE paid per g $(L.paid); reeval n $(L.n_reeval), mem-structured W $(L.n_struct), S(MEM_LIVE) $(L.s_live) vs S(MEM_RESET_EVAL) $(L.s_reset) -> ", L.pass ? "pass" : "no")
            say("    RESET arm paid per g $(L.paid_reset); reeval n $(L.n_reeval_reset), S(EVOLVED_RESET) $(L.s_rarm); REF_MEM_S4_RELU on the g = $G_DEV env $(L.s_ref)")
            for (arm, ds) in (("MEM_LIVE", L.dl), ("MEM_RESET_EVAL", L.dz)), (j, d) in enumerate(ds)
                say("    $arm pick $j: n_eligible_windows $(d.n_eligible) n_live_match $(d.n_live_match); first_hungry_rel $([x.first_hungry_rel for x in d.rows]) h_at_first_hungry (live) $([x.h_at_first_hungry for x in d.rows]) replay_h_eval_dk $([x.replay_h_eval_dk for x in d.rows])")
            end
            say("    E_mem' (full delay) n_eligible_windows MEM_LIVE $(sum((d.n_eligible for d in L.dl); init = 0)) / MEM_RESET_EVAL $(sum((d.n_eligible for d in L.dz); init = 0)), n_live_match MEM_LIVE $(sum((d.n_live_match for d in L.dl); init = 0)) / MEM_RESET_EVAL $(sum((d.n_live_match for d in L.dz); init = 0))")
            say("    E_mem' live: x n $(L.ex.n) flip $(qs(L.ex.flip_q)) delta $(qs(L.ex.delta_q)) equiv $(qs(L.ex.equiv_q)); y n $(L.ey.n) flip $(qs(L.ey.flip_q)) delta $(qs(L.ey.delta_q)) equiv $(qs(L.ey.equiv_q)); reset flip x $(qs(L.zx.flip_q)) y $(qs(L.zy.flip_q))")
        end
        d31 = npass >= G["d3_min_pass_lineages"]
        say("D3 E_mem' (probe_mem_run_relu_hungry) null: every MEM_RESET_EVAL run flip 0 on both axes (asserted per run, PROBE-NULL-REJECT otherwise; require_emem_null_flip_zero = $(G["require_emem_null_flip_zero"]))")
        say("D3.1: $npass/4 lineages (gate >= $(G["d3_min_pass_lineages"]), predicted >= $(pr.dev["predicted_verdict"]["d3_predicted_min_lineages"])) -> ", d31 ? "PASS" : "FAIL")
        Cn = G["d3_reset_ceiling_num"]; Cd = G["d3_reset_ceiling_den"]
        d32 = Cd * sref3 >= Cn * mean_reset
        say("D3.2 (d4, d5): $Cd*S_ref_mem_sum(g = $G_DEV env) = $(Cd * sref3) >= $Cn*sum_i mean_i(EVOLVED_RESET) = $(qs(Cn * mean_reset)) -> ", d32 ? "PASS" : "FAIL")
        say("     integer form 10*N_REEVAL*S_ref_mem_sum = $(Cd * N_REEVAL * sref3) >= 13*S_evolved_reset_total = $(Cn * s_rtot): $(Cd * N_REEVAL * sref3 >= Cn * s_rtot) (all n_i == N_REEVAL: $nfull); D2 S_mem sum (g = 0 env) $smem: $(Cd * N_REEVAL * smem >= Cn * s_rtot) (disclosed)")
        gates["D3"] = d31 && d32
        say("D3 -> ", gates["D3"] ? "PASS" : "FAIL")
        say(@sprintf("max conservation error over the dev runs %.3e (< 1e-9)", maxerr))
        maxerr < G["max_cons_err"] || (gates["D0"] = false)
        dev_ok = true
    catch e
        say("ERROR: ", sprint(showerror, e))
    end
    failed = dev_verdict_failed(dev_ok, gates)
    say("VERDICT: ", isempty(failed) ? "PROCEED_SPEC" : "STOP_REDESIGN [$(join(failed, ", "))]")
    mkpath(OUT_DIR); write(DEV_OUT, String(take!(LOG)))
    return isempty(failed)
end

function main(args)
    mode = length(args) == 2 && args[1] == "--mode" ? args[2] : error("usage: dev_check.jl --mode unit|gs|dev")
    if mode == "unit"
        exit(run_unit() ? 0 : 1)
    elseif mode == "gs"
        exit(gs_run() ? 0 : 1)
    elseif mode == "dev"
        exit(run_dev() ? 0 : 1)
    else
        error("usage: dev_check.jl --mode unit|gs|dev")
    end
end
abspath(PROGRAM_FILE) == (@__FILE__) && main(ARGS)
