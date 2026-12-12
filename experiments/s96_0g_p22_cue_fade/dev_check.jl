# S96-0g check (D-S96-0g-CUE-FADE-HOLD.md r1.1 §1 P1..P4; gs_precheck_predictions.toml, dev_predictions.toml): environment
# P22-DELAYED-CUE-FADE (2 new fade contracts, the 11 "S96-0g:*" tags) x reference policy REF_MEM_S4_CUE3 x the full-delay
# first-hungry-step E_mem' over the 112 dark steps (first_hungry_phase :feed / :off, descriptive). Written from
# experiments/s96_0f_p22_cue_hold/dev_check.jl (unchanged, not included).
#   julia --project=. experiments/s96_0g_p22_cue_fade/dev_check.jl --mode unit     no episode, no seed (before the freezes)
#   julia --project=. experiments/s96_0g_p22_cue_fade/dev_check.jl --mode gs       once, after freeze-s96-0g-gs-precheck.txt;
#                                                         synthetic seed 969993 only -> out/gs_precheck.out
#   julia --project=. -t 12 experiments/s96_0g_p22_cue_fade/dev_check.jl --mode dev
#                                                         once, after GS_PRECHECK_PASS and freeze-s96-0g-dev.txt -> out/dev_check.out
# Seeds: GS 969993; dev 969005..969008; the consumed S96-0 seeds 969001..969004 / 969999, S96-0b 969998, S96-0c 969997,
# S96-0d 969996, S96-0e 969995 and S96-0f 969994, the evaluation seeds 960001..960024 and every earlier experiment's seeds are
# refused. --mode unit refuses every episode seed; its pure-function draws use key 0.
#
# Interpretation points of the gates (to be reviewed before freeze-s96-0g-gs-precheck.txt):
#   (g1) S = spores paid in one 1000-step episode on make_env_p22_fade(seed, 0) ("NOMASK": make_env_p22(seed, 0), the fade engine
#        unmasked and always fed); a seed win is strict >. GS-PRECHECK uses seed 969993 alone (gates, all required, as S96-0f: (0)
#        W90_ZERO_C8 >= 1 and W90_ZERO_C6 >= 1, else STOP before the 14 remaining baselines; (1) S_mem > 0 and 10 S_mem >= 13 S_b
#        for all 18 b; (2) n_dir_match >= 6 of 8; (3) E_mem' (probe_mem_run_fade_hungry) on MEM_RESET_C8 flip == 0 on both axes,
#        else PROBE-NULL-REJECT (checked before the D1 branch); (4) n_dark_target_arrivals >= 6 and > that of MEM_RESET_C8;
#        (5) intact E_mem' (pl.x[2] + pl.y[2]) >= 1 and (pl.x[3] + pl.y[3]) >= 1).
#   (g2) MEM_YOKED_SELF: REF_MEM_S4_CUE3's own donor run on make_donor_env_p22_s96g(seed, 0), h_yoked = shifted_h_self_s96g(h_rec,
#        seed, 0, 1) (the source step keeps the light and the FEED / OFF phase).
#   (g3) D3 lineage as S96-0f with the "S96-0g:*" tags on make_env_p22_fade(seed, g); re-evaluation on (seed, G_dev);
#        D3.2 per-seed means (exact rationals); S_ref_mem_sum of D3.2 is REF_MEM_S4_CUE3 on the re-evaluation environment.
#   (g4) the E_mem' null: GS MEM_RESET_C8 on its trajectory, and in D3 every MEM_RESET_EVAL run, must give flip == 0 on both axes
#        (probe_mem_run_fade_hungry, :reset); one flip > 0 stops the run with PROBE-NULL-REJECT (a wiring sanity check, not evidence).
#   (g5) OFF zero supply (port.inflow unchanged on every OFF step of the masked GS trajectories) and the dark-end bounds
#        |h(dark step 96)| <= 134, |h(dark step 112)| <= 91 on every completed dark window of the REF_MEM_S4_CUE3 :live masked runs
#        (REF_MEM_S4_CUE3_C8, OFF_C8; a contract consequence, NOMASK outside it) are semantics checks of GS-INPLACE.
#   (g6) the descriptive diagnostics (s96_0g_core.jl h3: trial 1 vs trials 2..8, sk_opp_on, both_on_count, off_phase_survived,
#        early_redepart_before_96, post_arrival_h_ge_256_steps; first_hungry_rel / first_hungry_phase, live h_at_first_hungry,
#        replay_h_eval_dk, n_eligible_windows, n_live_match) and the 10 prediction HIT / MISS lines enter no gate.

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s96_0g_core.jl"))
using .S960gCore
const KG = S960gCore
const KD = S960gCore.KD
const KC = S960gCore.KC
const K = S960gCore.KC.S960bCore
import .S960gCore.S960fCore.S960eCore.S960dCore.S960cCore.S960bCore.S953Core: MoveRec, same_move
using SHA
using TOML
using Printf

const GS_SEED = 969993
const DEV_SEEDS = [969005, 969006, 969007, 969008]
const KEY = 0                      # the key of the pure-function draws in --mode unit (no episode is run with it)
const G_DEV = 24
const N_POP = 24
const N_REEVAL = 24
const REFUSED = [
    (969001:969004, "S96-0 dev seed (consumed)"), (969999:969999, "S96-0 GS seed (consumed)"),
    (969998:969998, "S96-0b GS seed (consumed)"), (969997:969997, "S96-0c GS seed (consumed)"),
    (969996:969996, "S96-0d GS seed (consumed)"), (969995:969995, "S96-0e GS seed (consumed)"),
    (969994:969994, "S96-0f GS seed (consumed)"), (960001:960024, "S96-0g evaluation / margin seed"),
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
const DESIGN_DOC = joinpath(LAB, "discussion", "notes", "D-S96-0g-CUE-FADE-HOLD.md")
const SHA_DESIGN_DOC = "22e0bb1ad667e02c5210be47ea396256d870138420ef0a78de1979b633b4963f"
const LEAN_THEOREMS = ["torus_shift_bijective", "two_pass_allocation_valid", "move_step_conserves_total_matter",
                       "move_step_preserves_support_and_exist", "noctl_and_brake_identity"]
const FREEZE_GS = joinpath(LAB, "experiments", "freeze-s96-0g-gs-precheck.txt")
const FREEZE_DEV = joinpath(LAB, "experiments", "freeze-s96-0g-dev.txt")
const COMMON_5 = ["experiments/s96_0g_p22_cue_fade/s96_0g_core.jl", "experiments/s96_0g_p22_cue_fade/dev_check.jl",
                  "experiments/s96_0g_p22_cue_fade/port_mapping_contract_p22_delayed_cue_fade.toml",
                  "experiments/s96_0g_p22_cue_fade/species_aue_2d_p22_mem_s4_delayed_cue_fade.toml",
                  "discussion/notes/D-S96-0g-CUE-FADE-HOLD.md"]     # the 2 new fade contracts are frozen with the code (§1 P3)
const FREEZE_GS_REQUIRED = ["experiments/s96_0g_p22_cue_fade/gs_precheck_predictions.toml", COMMON_5...]
const FREEZE_DEV_REQUIRED = ["experiments/s96_0g_p22_cue_fade/dev_predictions.toml", COMMON_5...]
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
vis4(x::NTuple{5,Int}) = (x[1], x[2], x[3], x[4])

# ================================================================ the prediction files == code constants
const UREF_ORDER = ["core_matter_jl", "core_jsmath_jl", "s95_0_core_jl", "port_mapping_contract_toml", "species_aue_2d_toml",
                    "s95_2_core_jl", "species_aue_2d_p2b_toml", "s95_2b_core_jl", "species_aue_2d_p2b_plast_toml",
                    "formal_spatial_move_conserved_lean", "port_mapping_contract_p22_toml", "species_aue_2d_p22_toml", "s95_3_core_jl",
                    "s95_3a_core_jl", "port_mapping_contract_p22_occ_long_toml", "species_aue_2d_p22_mem_s4_toml", "s96_0b_core_jl",
                    "s96_0c_core_jl", "port_mapping_contract_p22_occ_fastlight_toml", "species_aue_2d_p22_mem_s4_fastlight_toml",
                    "s96_0d_core_jl", "port_mapping_contract_p22_delayed_cue_toml", "species_aue_2d_p22_mem_s4_delayed_cue_toml",
                    "s96_0e_core_jl", "s96_0f_core_jl"]
const UREFS_25 = UNCHANGED_25                                  # == UREF_ORDER (the S96-0f 24 + s96_0f_core.jl)
const NEWC_ORDER = ["port_mapping_contract_p22_delayed_cue_fade_toml", "species_aue_2d_p22_mem_s4_delayed_cue_fade_toml"]
const CONSUMED_S96 = [969001, 969002, 969003, 969004, 969999, 969998, 969997, 969996, 969995, 969994]
const SEED_CHAIN = [969999, 969998, 969997, 969996, 969995, 969994, 969993]
const T = TAGS_S96G
const DARK_ARRIVAL_DEFINITION = "In trial k (1..8), dark window s in (40+120*(k-1)+8)..(40+120*(k-1)+119), dark_target_arrival is true iff on at least one dark step the agent main component overlaps patch_sites(P_target(k))."
const EMEM_EVAL_DEFINITION = "For each dark window k in 1..8 (s0 = 48+120*(k-1), s_end = min(steps-1, s0+111)), find the first 0-based step s_h in s0..s_end with r.intero[s_h+1] == 1; replay actual (vis_obs, intero) on s_k..s_h-1 from H0 and evaluate at s_h with actual r.intero[s_h+1] == 1; under :reset, reset h to H0 on every dark step including s_h; co-report descriptive first_hungry_phase in {:feed (0..95), :off (96..111)}."
const TRIAL1_VS_2_8_DEFINITION = "Trial 1 (k=1) has no preceding OFF interval (its own trailing OFF s_1+104..s_1+119 precedes trial 2). Trials 1 and 2..8 are reported separately as descriptive comparison only (confounded by initial state)."
const DARK_END_BOUND_QUALIFICATION = "Contract-guaranteed |h_d(@96)| <= 134 and |h_d(@112)| <= 91 apply to complete masked dark trajectories (vis_obs == (0,0,0,0) on all 112 dark steps); NOMASK is outside this guarantee."
const META_COMMON = Dict("design_doc" => "discussion/notes/D-S96-0g-CUE-FADE-HOLD.md (r1.1)", "design_doc_sha256" => SHA_DESIGN_DOC,
                         "approval_id" => "decisions-log #109 (S96-0g-1..S96-0g-5)", "species_id" => SPECIES_ID_FADE,
                         "ref_policy" => REF_POLICY_CUE3,
                         "organ_type" => K.ORGAN_TYPE_MEM, "phenomenal_claim" => "not_certified", "eval_seeds_untouched" => "960001..960016")
# The D-S96-0g r1.1 §1 P2 exact integer table: recomputed by s4_table_cue3() and compared entry by entry in lin90_tests.
expected_gs() = Dict(
    "meta" => merge(META_COMMON, Dict("experiment" => "S96-0g-gs-precheck", "synthetic_seed" => GS_SEED, "synthetic_seed_chain_index" => 7,
                                      "synthetic_seed_chain" => SEED_CHAIN, "consumed_s96_refused" => CONSUMED_S96,
                                      "dev_reserve_untouched_in_step1" => DEV_SEEDS)),
    "contracts" => Dict(NEWC_ORDER[1] => SHA_MAPPING_FADE, NEWC_ORDER[2] => SHA_SPECIES_FADE, "s96_0f_core_jl" => SHA_S96_0F_CORE),
    "exact_integer_table" => s4_table_cue3().tab,
    "precheck_gates" => Dict("max_cons_err" => 1e-9, "unchanged_ref_files" => 25, "new_contract_files" => 2,
                             "existing_freeze_files" => N_EXISTING_FREEZE_FILES_S96G,
                             "existing_freeze_entries" => N_EXISTING_FREEZE_ENTRIES_S96G, "step1_freeze_entries" => N_FREEZE_LINES,
                             "require_d1_zero_nonempty" => true, "n_listed_nomem_baselines" => 18,
                             "headroom_num" => 13, "headroom_den" => 10, "min_dir_match_trials" => 6,
                             "require_emem_null_flip_zero" => true, "min_dark_target_arrivals" => 6, "require_dark_arrivals_gt_reset" => true,
                             "min_intact_emem_nflip" => 1, "min_intact_emem_dsum" => 1, "total_trials" => N_TRIALS,
                             "light_end_steps" => collect(LIGHT_END_STEPS_FADE), "dark_feed_end_steps" => collect(DARK_FEED_END_STEPS_FADE),
                             "dark_end_steps" => collect(DARK_END_STEPS_FADE)),
    "diagnostics_definition" => Dict("dark_arrival_definition" => DARK_ARRIVAL_DEFINITION, "emem_eval_definition" => EMEM_EVAL_DEFINITION,
                                     "trial1_vs_2_8_definition" => TRIAL1_VS_2_8_DEFINITION,
                                     "dark_end_bound_qualification" => DARK_END_BOUND_QUALIFICATION,
                                     "report_trial1_and_2_8_separately" => true, "report_sk_opp_vis_and_both_on" => true,
                                     "report_dark_off_survival_and_early_redepart" => true, "report_first_hungry_phase_feed_or_off" => true,
                                     "report_emem_eligible_and_live_match" => true),
    "predicted_verdict" => Dict("gs_inplace" => "PASS", "gs_precheck_d1_zero" => "PASS", "gs_precheck_headroom_18" => "PASS",
                                "gs_precheck_dir_match" => "PASS", "gs_precheck_emem_null_zero" => "PASS",
                                "gs_precheck_dark_arrivals" => "PASS", "gs_precheck_intact_emem" => "PASS",
                                "predicted_min_dir_match" => 6, "predicted_min_dark_target_arrivals" => 6,
                                "predicted_max_reset_dark_arrivals" => 1, "predicted_max_redeparture_count" => 0,
                                "predicted_max_dark_end_h_dk" => DARK112_BOUND, "predicted_max_first_hungry_rel" => 35,
                                "predicted_min_h_at_first_hungry" => 280, "predicted_full_survival_steps" => SC.T_GEN,
                                "predicted_min_off_phase_survivals" => 6, "predicted_max_trial2_8_sk_opp_on" => 2,
                                "verdict" => "GS_PRECHECK_PASS"))
expected_dev() = Dict(
    "meta" => merge(META_COMMON, Dict("experiment" => "S96-0g-dev",
                                      "blueprint" => "discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md (r2.1)")),
    "unchanged_refs" => Dict(UREF_ORDER[k] => UREFS_25[k][2] for k in 1:25),
    "new_contracts" => Dict(NEWC_ORDER[k] => NEW_CONTRACTS_2_FADE[k][2] for k in 1:2),
    "seeds" => Dict("dev_seeds" => DEV_SEEDS, "gs_synthetic_seed" => GS_SEED, "synthetic_seed_chain" => SEED_CHAIN,
                    "consumed_s96_refused" => CONSUMED_S96, "eval_seeds_untouched" => collect(960001:960016)),
    "p22_delayed_cue_fade_mem_params" => Dict(
        "erosion_p22" => C3.EROSION_P22, "move_cost_cell_num" => C3.MOVE_COST_NUM, "move_cost_cell_den" => C3.MOVE_COST_DEN,
        "t_gen" => SC.T_GEN, "t_start" => T_START, "n_trials" => N_TRIALS, "t_trial" => T_TRIAL, "t_cue" => T_CUE,
        "t_dark" => T_DARK, "t_dark_feed" => T_DARK_FEED, "t_dark_off" => T_DARK_OFF, "d_cue" => D_CUE, "d_dark" => D_DARK,
        "d_total" => D_TOTAL, "light_sum_1000" => LIGHT_SUM_FADE, "dark_sum_1000" => DARK_SUM_FADE,
        "dark_feed_sum_1000" => DARK_FEED_SUM_FADE, "dark_off_sum_1000" => DARK_OFF_SUM_FADE, "patch_jump_count_total" => N_JUMPS_FADE,
        "ref_w_vis" => Int(REF_MEM_S4_CUE3[lin90_idx(6, 1)]), "ref_w_self" => Int(REF_MEM_S4_CUE3[lin90_idx(6, 7)]),
        "state_dim" => K.STATE_DIM,
        "state_min" => K.H_MIN, "state_max" => K.H_MAX, "q_scale" => K.Q_SCALE, "n_params" => K.N90, "n_action_rows" => 5,
        "n_state_rows" => 4, "n_cols" => K.N_COLS, "w_max" => K.W_MAX90, "n_cost_mem" => C8, "n_cost_nomem" => C6,
        "n_cost_noctl" => C4, "p_mut_num" => 1, "p_mut_den" => 4, "p_mut_mem_num" => 1, "p_mut_mem_den" => 4,
        "p_mut_shift_bits" => K.P_MUT_SHIFT, "g_main" => 64, "g_dev" => G_DEV, "n_pop_dev" => N_POP, "n_reeval_dev" => N_REEVAL,
        "yoked_k_min" => 1, "yoked_k_max" => 7, "patch_dir_tag" => T[1], "donor_patch_dir_tag" => T[2], "yoked_k_tag" => T[3],
        "mut_act_gate_tag" => T[4], "mut_act_row_tag" => T[5], "mut_act_val_tag" => T[6], "mut_mem_gate_tag" => T[7],
        "mut_mem_row_tag" => T[8], "mut_mem_val_tag" => T[9], "pick_tag" => T[10], "reeval_pick_tag" => T[11]),
    "gates" => Dict("max_cons_err" => 1e-9, "unchanged_ref_files" => 25, "new_contract_files" => 2,
                    "existing_freeze_files" => N_EXISTING_FREEZE_FILES_S96G,
                    "existing_freeze_entries" => N_EXISTING_FREEZE_ENTRIES_S96G, "step1_freeze_entries" => N_FREEZE_LINES,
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
    config_check(pg, expected_gs()); config_check(pd, expected_dev())
    2^(32 - K.P_MUT_SHIFT) == pd["p22_delayed_cue_fade_mem_params"]["p_mut_den"] || error("CONFIG: p_mut shift")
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
run_case(buf, c; obs = nothing) = run_p22_fade_episode!(buf, c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
run_case_ref(c; obs = nothing) = run_p22_fade_deepcopy_ref(c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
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
    verify_contracts_s96g!()
    for (p, h) in (UREFS_25..., NEW_CONTRACTS_2_FADE...); say("  OK  $h  $(relpath(p, LAB))"); end
    fz = verify_existing_freezes_s96g!()
    say("  existing freezes: $(fz.files) files, $(fz.entries) entries OK")
    U25 = collect(UREFS_25); N2 = collect(NEW_CONTRACTS_2_FADE); F27 = EXISTING_FREEZES_27
    t("25 unchanged files (S96-0f 24 + s96_0f_core.jl, sha256 $(SHA_S96_0F_CORE[1:16])...), 2 new fade contracts (mapping $(SHA_MAPPING_FADE[1:16])..., species $(SHA_SPECIES_FADE[1:16])...); 27 freezes / 87 entries (S96-0f 26 + freeze-s96-0f-gs-precheck.txt); S960gCore.verify_contracts_s96g! / verify_existing_freezes_s96g!",
      length(U25) == length(UREF_ORDER) == 25 && Tuple(U25[1:24]) == KF.UNCHANGED_24 && U25[25] == (PATH_S96_0F_CORE, SHA_S96_0F_CORE) &&
      PATH_S96_0F_CORE == joinpath(LAB, "experiments", "s96_0f_p22_cue_hold", "s96_0f_core.jl") &&
      sha_file(PATH_S96_0F_CORE) == SHA_S96_0F_CORE == "105474322a49bd4b3be94f606e43f3142246510eed92252c6faa458e78134910" &&
      N2 == [(PATH_MAPPING_FADE, SHA_MAPPING_FADE), (PATH_SPECIES_FADE, SHA_SPECIES_FADE)] &&
      PATH_MAPPING_FADE == joinpath(HERE, "port_mapping_contract_p22_delayed_cue_fade.toml") &&
      PATH_SPECIES_FADE == joinpath(HERE, "species_aue_2d_p22_mem_s4_delayed_cue_fade.toml") &&
      SHA_MAPPING_FADE == "a8251953e61d1b2d214e888a85b86fd798a546032ac545f31be1582269e979f7" &&
      SHA_SPECIES_FADE == "4a77ccd67a61d3958eed52aaa915ab8b22473f63afd94d798a70b67dd6ceb9a4" &&
      fz == (files = 27, entries = 87) && length(F27) == 27 && F27[1:26] == KF.EXISTING_FREEZES_26 &&
      F27[27] == "freeze-s96-0f-gs-precheck.txt" && !any(f -> occursin("s96-0g", f), F27))
    rd(f) = read(joinpath(LAB, "experiments", f), String)
    function flip_hex(txt)
        l = first(l for l in split(txt, '\n') if occursin(r"^[0-9a-f]{64}  ", l))
        return replace(txt, l => (l[1] == '0' ? "1" : "0") * l[2:end]; count = 1)
    end
    firstl(f) = first(l for l in split(rd(f), '\n') if occursin(r"^[0-9a-f]{64}  ", l))
    lastf = "freeze-s96-0f-gs-precheck.txt"
    t("tamper (S96-0g): each of the 25 unchanged and the 2 new-contract expected sha256 replaced by 0^64 -> CONTRACT (27/27); 24 / 26 refs, 1 / 3 new refs -> CONTRACT; each of the 27 freezes with its first sha flipped -> FREEZE (27/27); 26 / 28 files, an extra entry (88), an entry dropped (86), n_entries 83 -> FREEZE; untouched OK",
      all(i -> caught(() -> verify_contracts_s96g!(; refs = Tuple(k == i ? (U25[k][1], "0"^64) : U25[k] for k in 1:25)), "CONTRACT"), 1:25) &&
      all(i -> caught(() -> verify_contracts_s96g!(; new_refs = Tuple(k == i ? (N2[k][1], "0"^64) : N2[k] for k in 1:2)), "CONTRACT"), 1:2) &&
      caught(() -> verify_contracts_s96g!(; refs = Tuple(U25[1:24])), "CONTRACT") && caught(() -> verify_contracts_s96g!(; refs = (U25..., U25[1])), "CONTRACT") &&
      caught(() -> verify_contracts_s96g!(; new_refs = (N2[1],)), "CONTRACT") && caught(() -> verify_contracts_s96g!(; new_refs = (N2..., N2[1])), "CONTRACT") &&
      all(g -> caught(() -> verify_existing_freezes_s96g!(; read_fn = f -> f == g ? flip_hex(rd(f)) : rd(f)), "FREEZE"), F27) &&
      caught(() -> verify_existing_freezes_s96g!(; files = F27[1:26]), "FREEZE") && caught(() -> verify_existing_freezes_s96g!(; files = [F27; F27[1]]), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96g!(; read_fn = f -> f == lastf ? rd(f) * "\n" * firstl(f) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96g!(; read_fn = f -> f == lastf ? replace(rd(f), firstl(f) => ""; count = 1) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96g!(; n_entries = 83), "FREEZE") && verify_existing_freezes_s96g!(; read_fn = rd) == fz &&
      verify_contracts_s96g!())
    U24 = collect(KF.UNCHANGED_24)
    t("inherited (read only): S960fCore.verify_contracts_s96f! (24 = S96-0e 21 + 2 delayed-cue contracts + s96_0e_core.jl, then S96-0e / 0d / 0c / 0b), each of its 24 expected sha256 replaced by 0^64 -> CONTRACT (24/24); S96-0f freezes 26 / 83, S96-0e 25 / 77",
      KF.verify_contracts_s96f!() && all(i -> caught(() -> KF.verify_contracts_s96f!(; refs = Tuple(k == i ? (U24[k][1], "0"^64) : U24[k] for k in 1:24)), "CONTRACT"), 1:24) &&
      KF.verify_existing_freezes_s96f!() == (files = 26, entries = 83) && KE.verify_existing_freezes_s96e!() == (files = 25, entries = 77) &&
      length(KF.EXISTING_FREEZES_26) == 26 && KF.EXISTING_FREEZES_26[end] == "freeze-s96-0e-gs-precheck.txt")
    pr = config_from_toml()
    t("config: gs_precheck_predictions.toml (6 sections, $(length(pr.gs["exact_integer_table"])) table entries) and dev_predictions.toml (7 sections, 25 unchanged refs + 2 new contracts), exact keys, values and types == code constants; design doc sha256 $(SHA_DESIGN_DOC[1:16])...",
      length(pr.gs) == 6 && length(pr.dev) == 7 && length(pr.gs["exact_integer_table"]) == 53 && length(pr.dev["unchanged_refs"]) == 25 &&
      length(pr.dev["new_contracts"]) == 2)
    t("lean: formal/SpatialMoveConserved.lean sha256 + 5 theorems, no sorry / admit / axiom", lean_check())
    occ = TOML.parsefile(PATH_MAPPING_FADE); spm = TOML.parsefile(PATH_SPECIES_FADE)
    old = TOML.parsefile(KE.PATH_MAPPING_CUE); olds = TOML.parsefile(KE.PATH_SPECIES_CUE)
    oc = "occlusion_schedule"; st = "internal_state_s4"
    t("fade contracts vs the S96-0e delayed-cue contracts (read only): the mapping differs exactly in schema / species_id / [occlusion_schedule]; [occlusion_schedule] values differ exactly in the 12 keys $(join(sort(collect(OCC_CHANGED_KEYS_FADE)), " / ")), adds exactly t_dark_feed / t_dark_off / dark_feed_sum_1000 / dark_off_sum_1000 and drops none; the species differs exactly in species_id / spec_version / mapping_spec_hash; check_fade_mapping_fields / check_fade_species_fields OK",
      Set(keys(occ)) == Set(keys(old)) && Set(k for k in keys(old) if occ[k] != old[k]) == Set(["schema", "species_id", oc]) &&
      Set(k for k in keys(old[oc]) if occ[oc][k] != old[oc][k]) == OCC_CHANGED_KEYS_FADE && length(OCC_CHANGED_KEYS_FADE) == 12 &&
      setdiff(Set(keys(occ[oc])), Set(keys(old[oc]))) == OCC_NEW_KEYS_FADE && isempty(setdiff(Set(keys(old[oc])), Set(keys(occ[oc])))) &&
      Set(keys(spm)) == Set(keys(olds)) && Set(k for k in keys(olds) if spm[k] != olds[k]) == Set(["species_id", "spec_version", "mapping_spec_hash"]) &&
      check_fade_mapping_fields(occ, old) && check_fade_species_fields(spm, olds) && spm["mapping_spec_hash"] == sha_file(PATH_MAPPING_FADE))
    to(f) = (o = deepcopy(occ); f(o); caught(() -> verify_contracts_s96g!(; occ = o), "CONTRACT"))
    ts(f) = (o = deepcopy(spm); f(o); caught(() -> verify_contracts_s96g!(; species = o), "CONTRACT"))
    t("tamper: fade contract t_start 41 / n_trials 7 / t_trial 119 / t_cue 7 / t_cue \"8\" / t_cue 16 (S96-0e) / t_dark 104 (S96-0e) / t_dark_feed 95 / t_dark_feed 112 / t_dark_off 17 / t_dark_off 0 / d_cue 4 / d_dark 7 / d_total 11 / home_center [12,11] / light_sum 168 / dark_sum 832 / dark_feed_sum 767 / dark_off_sum 129 / jump count 15 / patch_dir_tag S96-0e / patch_dir_rule edited / patch_center_rule (S96-0e) / patch_center_rule edited / mode (S96-0e) / light_formula (S96-0e) / step_head_order[1] (S96-0e) / step_head_order[2] edited / masked_value 1 / t_dark_off removed / dark_feed_sum removed / extra key -> CONTRACT; untouched OK",
      to(o -> o[oc]["t_start"] = 41) && to(o -> o[oc]["n_trials"] = 7) && to(o -> o[oc]["t_trial"] = 119) && to(o -> o[oc]["t_cue"] = 7) &&
      to(o -> o[oc]["t_cue"] = "8") && to(o -> o[oc]["t_cue"] = 16) && to(o -> o[oc]["t_dark"] = 104) && to(o -> o[oc]["t_dark_feed"] = 95) &&
      to(o -> o[oc]["t_dark_feed"] = 112) && to(o -> o[oc]["t_dark_off"] = 17) && to(o -> o[oc]["t_dark_off"] = 0) &&
      to(o -> o[oc]["d_cue"] = 4) && to(o -> o[oc]["d_dark"] = 7) && to(o -> o[oc]["d_total"] = 11) && to(o -> o[oc]["home_center"] = [12, 11]) &&
      to(o -> o[oc]["light_sum_1000"] = 168) && to(o -> o[oc]["dark_sum_1000"] = 832) && to(o -> o[oc]["dark_feed_sum_1000"] = 767) &&
      to(o -> o[oc]["dark_off_sum_1000"] = 129) && to(o -> o[oc]["patch_jump_count_total"] = 15) &&
      to(o -> o[oc]["patch_dir_tag"] = "S96-0e:patch_dir") && to(o -> o[oc]["patch_dir_rule"] *= " ") &&
      to(o -> o[oc]["patch_center_rule"] = old[oc]["patch_center_rule"]) && to(o -> o[oc]["patch_center_rule"] *= " ") &&
      to(o -> o[oc]["mode"] = old[oc]["mode"]) && to(o -> o[oc]["light_formula"] = old[oc]["light_formula"]) &&
      to(o -> o[oc]["step_head_order"][1] = old[oc]["step_head_order"][1]) && to(o -> o[oc]["step_head_order"][2] = "compute_raw_vision") &&
      to(o -> o[oc]["masked_value"] = 1) && to(o -> delete!(o[oc], "t_dark_off")) && to(o -> delete!(o[oc], "dark_feed_sum_1000")) &&
      to(o -> o[oc]["t_move_light"] = 2) && !to(o -> nothing))
    t("tamper: fade contract schema (S96-0e) / species_id (S96-0e) / derived_from_mapping_sha256 / extra top-level key / sector4_tie_break edited or removed / extra [inputs] key / n_cost_mem 6 / h_init [1,0,0,0] / state_row_update (fld) / q_scale 128 / index_s_E 2 / ctl move_cost_den 255 / outputs edited -> CONTRACT",
      to(o -> o["schema"] = old["schema"]) && to(o -> o["species_id"] = KE.SPECIES_ID_CUE) &&
      to(o -> o["derived_from_mapping_sha256"] = "0"^64) && to(o -> o["extra"] = 1) &&
      to(o -> o["inputs"]["sector4_tie_break"] = "abs(dx) > abs(dy) ? (dx > 0 ? 1 : 2) : (dy > 0 ? 3 : 4)") &&
      to(o -> delete!(o["inputs"], "sector4_tie_break")) && to(o -> o["inputs"]["extra"] = 1) && to(o -> o[st]["n_cost_mem"] = 6) &&
      to(o -> o[st]["h_init"] = [1, 0, 0, 0]) && to(o -> o[st]["state_row_update"] = replace(o[st]["state_row_update"], "div(" => "fld(")) &&
      to(o -> o[st]["q_scale"] = 128) && to(o -> o["inputs"]["index_s_E"] = 2) &&
      to(o -> o["ctl_mapping_p22"]["move_cost_cell_per_l1_den"] = 255) && to(o -> o["outputs"]["extra"] = 1))
    t("tamper: fade species id (S96-0e) / spec_version 0.5.3 / mapping_spec_hash (S96-0e mapping) / derived_from_sha256 / allowed_organ_types / ports / budget / dormancy / extra key -> CONTRACT; untouched OK",
      ts(o -> o["species_id"] = KE.SPECIES_ID_CUE) && ts(o -> o["spec_version"] = "0.5.3") &&
      ts(o -> o["mapping_spec_hash"] = KE.SHA_MAPPING_CUE) && ts(o -> o["derived_from_sha256"] = "0"^64) &&
      ts(o -> o["allowed_organ_types"] = ["spatial_p22_cont_lin30"]) && ts(o -> o["ports"]["inputs"] = ["s_E"]) &&
      ts(o -> o["budget"]["ops_per_step"] = 10001) && ts(o -> o["dormancy"]["max_slots"] = 5) && ts(o -> o["extra"] = "x") && !ts(o -> nothing))
    tg(f) = (p = deepcopy(pr.gs); f(p); caught(() -> config_check(p, expected_gs()), "CONFIG"))
    td(f) = (p = deepcopy(pr.dev); f(p); caught(() -> config_check(p, expected_dev()), "CONFIG"))
    xt = "exact_integer_table"; pg = "precheck_gates"; pv = "predicted_verdict"; dd = "diagnostics_definition"; mt = "meta"
    t("tamper: gs_precheck copies with buildup step2 444 / cue4_neut4 h_end 803 / hold 55 / cue5_neut3 @96 126 / cue3_neut5 @112 45 / delay2_4p_2n hold 57 / rev_m91_4p_4n h_end 724 / rev_m91_delay2_3p_3n @112 40 / aligned_p91 313 -> 312 / aligned hold 10 / h0_280 h4 255 / h5 252 / decay @96 135 / @112 92 / @120 76 / first_lt256 68 / threshold 255 / a table entry removed / an extra entry / headroom 12 / min_dir_match 5 / min_dark_arrivals 5 / intact nflip 0 / dsum 0 / synthetic_seed 969994 / chain index 6 / chain edited / 969994 not consumed / dev reserve edited / 4 definitions edited / 5 report flags false / extra contracts key / s96_0f_core sha / fade mapping sha (S96-0e) / species sha / unchanged 24 / new contracts 0 / freezes 26 / entries 83 / step1 entries 4 / d1 / emem / arrivals-gt-reset false / light_end / dark_feed_end / dark_end steps edited / 1e-9 as \"1e-9\" / ref_policy CUE2 / species_id (S96-0e) / design doc sha / approval / 10 predictions edited / verdict / section renamed -> CONFIG",
      tg(p -> p[xt]["buildup_0_step2"] = 444) && tg(p -> p[xt]["cue4_neut4_h_end"] = 803) && tg(p -> p[xt]["cue4_neut4_hold"] = 55) &&
      tg(p -> p[xt]["cue5_neut3_at96"] = 126) && tg(p -> p[xt]["cue3_neut5_at112"] = 45) && tg(p -> p[xt]["delay2_4p_2n_hold"] = 57) &&
      tg(p -> p[xt]["rev_m91_4p_4n_h_end"] = 724) && tg(p -> p[xt]["rev_m91_delay2_3p_3n_at112"] = 40) &&
      tg(p -> p[xt]["aligned_p91_1p_val"] = 312) && tg(p -> p[xt]["aligned_p91_1p_hold"] = 10) && tg(p -> p[xt]["h0_280_5th_move_h4"] = 255) &&
      tg(p -> p[xt]["h0_280_6th_input_h5"] = 252) && tg(p -> p[xt]["decay_1024_96"] = 135) && tg(p -> p[xt]["decay_1024_112"] = 92) &&
      tg(p -> p[xt]["decay_1024_120"] = 76) && tg(p -> p[xt]["decay_1024_first_lt256_step"] = 68) && tg(p -> p[xt]["dark_pursuit_threshold"] = 255) &&
      tg(p -> delete!(p[xt], "cue6_neut2_at112")) && tg(p -> p[xt]["buildup_0_step5"] = 1024) &&
      tg(p -> p[pg]["headroom_num"] = 12) && tg(p -> p[pg]["min_dir_match_trials"] = 5) && tg(p -> p[pg]["min_dark_target_arrivals"] = 5) &&
      tg(p -> p[pg]["min_intact_emem_nflip"] = 0) && tg(p -> p[pg]["min_intact_emem_dsum"] = 0) && tg(p -> p[mt]["synthetic_seed"] = 969994) &&
      tg(p -> p[mt]["synthetic_seed_chain_index"] = 6) && tg(p -> p[mt]["synthetic_seed_chain"] = SEED_CHAIN[1:6]) &&
      tg(p -> p[mt]["consumed_s96_refused"] = CONSUMED_S96[1:9]) && tg(p -> p[mt]["dev_reserve_untouched_in_step1"] = [969005, 969006, 969007, 969009]) &&
      tg(p -> p[dd]["dark_arrival_definition"] *= " ") && tg(p -> p[dd]["emem_eval_definition"] *= " ") &&
      tg(p -> p[dd]["trial1_vs_2_8_definition"] *= " ") && tg(p -> p[dd]["dark_end_bound_qualification"] *= " ") &&
      tg(p -> p[dd]["report_trial1_and_2_8_separately"] = false) && tg(p -> p[dd]["report_sk_opp_vis_and_both_on"] = false) &&
      tg(p -> p[dd]["report_dark_off_survival_and_early_redepart"] = false) && tg(p -> p[dd]["report_first_hungry_phase_feed_or_off"] = false) &&
      tg(p -> p[dd]["report_emem_eligible_and_live_match"] = false) && tg(p -> p["contracts"]["extra"] = "x") &&
      tg(p -> p["contracts"]["s96_0f_core_jl"] = "0"^64) && tg(p -> p["contracts"][NEWC_ORDER[1]] = KE.SHA_MAPPING_CUE) &&
      tg(p -> p["contracts"][NEWC_ORDER[2]] = KE.SHA_SPECIES_CUE) && tg(p -> p[pg]["unchanged_ref_files"] = 24) &&
      tg(p -> p[pg]["new_contract_files"] = 0) && tg(p -> p[pg]["existing_freeze_files"] = 26) && tg(p -> p[pg]["existing_freeze_entries"] = 83) &&
      tg(p -> p[pg]["step1_freeze_entries"] = 4) && tg(p -> p[pg]["require_d1_zero_nonempty"] = false) &&
      tg(p -> p[pg]["require_emem_null_flip_zero"] = false) && tg(p -> p[pg]["require_dark_arrivals_gt_reset"] = false) &&
      tg(p -> p[pg]["light_end_steps"][8] = 888) && tg(p -> p[pg]["dark_feed_end_steps"][1] = 144) && tg(p -> p[pg]["dark_end_steps"][8] = 998) &&
      tg(p -> p[pg]["max_cons_err"] = "1e-9") && tg(p -> p[mt]["ref_policy"] = "REF_MEM_S4_CUE2") &&
      tg(p -> p[mt]["species_id"] = KE.SPECIES_ID_CUE) && tg(p -> p[mt]["design_doc_sha256"] = "0"^64) &&
      tg(p -> p[mt]["approval_id"] = "decisions-log #108 (S96-0f-1..S96-0f-5)") &&
      tg(p -> p[pv]["predicted_min_dir_match"] = 5) && tg(p -> p[pv]["predicted_min_dark_target_arrivals"] = 5) &&
      tg(p -> p[pv]["predicted_max_reset_dark_arrivals"] = 2) && tg(p -> p[pv]["predicted_max_redeparture_count"] = 1) &&
      tg(p -> p[pv]["predicted_max_dark_end_h_dk"] = 92) && tg(p -> p[pv]["predicted_max_first_hungry_rel"] = 36) &&
      tg(p -> p[pv]["predicted_min_h_at_first_hungry"] = 279) && tg(p -> p[pv]["predicted_full_survival_steps"] = 999) &&
      tg(p -> p[pv]["predicted_min_off_phase_survivals"] = 5) && tg(p -> p[pv]["predicted_max_trial2_8_sk_opp_on"] = 3) &&
      tg(p -> p[pv]["verdict"] = "GS_PRECHECK_FAIL") && tg(p -> (p["inherited_s96f"] = pop!(p, "contracts"))) && !tg(p -> nothing))
    fp = "p22_delayed_cue_fade_mem_params"
    t("tamper: dev_predictions copies with n_cost_mem 6 / light_sum 168 / t_cue 16 / t_dark 104 / t_dark_feed 95 / t_dark_off 15 / dark_off_sum 127 / dark_feed_sum 769 / d_cue 4 / d_dark 7 / jump count 15 / ref_w_vis 223 / ref_w_self 253 / patch_dir_tag S96-0e / pick_tag S96-0f / yoked_k_max 4 / mem_headroom 12 / extra key / dev seed / ref sha / s96_0f_core sha / s96_0f_core removed / new-contract sha (S96-0e) / new contract removed / chain / 969994 not consumed / step2 entries 4 / freezes 26 / entries 83 / unchanged 24 / new contracts 0 / emem flag false / ref_policy CUE2 / section renamed -> CONFIG",
      td(p -> p[fp]["n_cost_mem"] = 6) && td(p -> p[fp]["light_sum_1000"] = 168) && td(p -> p[fp]["t_cue"] = 16) &&
      td(p -> p[fp]["t_dark"] = 104) && td(p -> p[fp]["t_dark_feed"] = 95) && td(p -> p[fp]["t_dark_off"] = 15) &&
      td(p -> p[fp]["dark_off_sum_1000"] = 127) && td(p -> p[fp]["dark_feed_sum_1000"] = 769) && td(p -> p[fp]["d_cue"] = 4) &&
      td(p -> p[fp]["d_dark"] = 7) && td(p -> p[fp]["patch_jump_count_total"] = 15) &&
      td(p -> p[fp]["ref_w_vis"] = 223) && td(p -> p[fp]["ref_w_self"] = 253) &&
      td(p -> p[fp]["patch_dir_tag"] = "S96-0e:patch_dir") && td(p -> p[fp]["pick_tag"] = "S96-0f:pick") && td(p -> p[fp]["yoked_k_max"] = 4) &&
      td(p -> p["gates"]["mem_headroom_num"] = 12) && td(p -> p["gates"]["extra"] = 1) &&
      td(p -> p["seeds"]["dev_seeds"] = [969005, 969006, 969007, 969009]) && td(p -> p["unchanged_refs"]["s95_3a_core_jl"] = "0"^64) &&
      td(p -> p["unchanged_refs"]["s96_0f_core_jl"] = "0"^64) && td(p -> delete!(p["unchanged_refs"], "s96_0f_core_jl")) &&
      td(p -> p["new_contracts"][NEWC_ORDER[1]] = KE.SHA_MAPPING_CUE) && td(p -> delete!(p["new_contracts"], NEWC_ORDER[2])) &&
      td(p -> p["seeds"]["synthetic_seed_chain"] = SEED_CHAIN[1:6]) && td(p -> p["seeds"]["consumed_s96_refused"] = CONSUMED_S96[1:9]) &&
      td(p -> p["gates"]["step2_freeze_entries"] = 4) && td(p -> p["gates"]["existing_freeze_files"] = 26) &&
      td(p -> p["gates"]["existing_freeze_entries"] = 83) && td(p -> p["gates"]["unchanged_ref_files"] = 24) &&
      td(p -> p["gates"]["new_contract_files"] = 0) && td(p -> p["gates"]["require_emem_null_flip_zero"] = false) &&
      td(p -> p["meta"]["ref_policy"] = "REF_MEM_S4_CUE2") && td(p -> (p["p22_delayed_cue_mem_params"] = pop!(p, fp))) && !td(p -> nothing))
    t("tamper: Lean with a wrong expected sha -> LEAN", caught(() -> lean_check(; expected = "0"^64), "LEAN"))
    return pr
end

function schedule_tests(t)
    L = [light_at_fade(s) for s in 0:999]; F = [feed_at_fade(s) for s in 0:999]
    t("light_at_fade: sum 104, dark 896; home 0..39 light; trial k: s_k..s_k + 7 light, s_k + 8..s_k + 119 dark; == contract-rebuilt LIGHT_REF_FADE; light / dark ends 47 + 120 j / 159 + 120 j",
      sum(L) == 104 && count(==(0), L) == 896 && verify_light_schedule_fade(light_at_fade) && collect(LIGHT_REF_FADE) == L &&
      L[1:40] == ones(Int, 40) && all(L[41+120j:48+120j] == ones(Int, 8) && L[49+120j:160+120j] == zeros(Int, 112) for j in 0:7) &&
      collect(LIGHT_END_STEPS_FADE) == [s for s in 0:998 if L[s+1] == 1 && L[s+2] == 0] &&
      collect(DARK_END_STEPS_FADE) == [s for s in 0:999 if L[s+1] == 0 && (s == 999 || L[s+2] == 1)] &&
      caught(() -> light_at_fade(1000), "LIGHT") && caught(() -> light_at_fade(-1), "LIGHT"))
    t("feed_at_fade (1 FEED / 0 OFF): OFF 128 = 8 x 16, dark FEED 768 = 8 x 96, every light step FEED (104), home 0..39 FEED; trial 1: s_1..s_1 + 103 (40..143) FEED, s_1 + 104..s_1 + 119 (144..159) OFF; every trial OFF exactly on s_k + 104..s_k + 119; dark FEED ends 143 + 120 j; == contract-rebuilt FEED_REF_FADE",
      count(==(0), F) == 128 && count(s -> L[s] == 0 && F[s] == 1, 1:1000) == 768 && all(s -> L[s] == 0 || F[s] == 1, 1:1000) &&
      F[1:40] == ones(Int, 40) && F[41:144] == ones(Int, 104) && F[145:160] == zeros(Int, 16) &&
      all(F[41+120j:144+120j] == ones(Int, 104) && F[145+120j:160+120j] == zeros(Int, 16) for j in 0:7) &&
      collect(DARK_FEED_END_STEPS_FADE) == [s for s in 0:998 if F[s+1] == 1 && F[s+2] == 0] && verify_feed_schedule_fade(feed_at_fade) &&
      collect(FEED_REF_FADE) == F && caught(() -> feed_at_fade(1000), "FEED") && caught(() -> feed_at_fade(-1), "FEED"))
    cyc = s -> light_at_fade(mod(s + 1, 1000)); cyc2 = s -> light_at_fade(mod(s - 1, 1000))
    lin = s -> s == 0 ? 1 : light_at_fade(s - 1); lin2 = s -> s == 999 ? 0 : light_at_fade(s + 1)
    t("NC: 1-step shifted light schedules (cyclic +-1, delayed, advanced) -> LIGHT (4/4); the S96-0e light_at_cue (16 cue), the S96-0b 200-cycle light_at, t_cue 9 / 7, t_start 41 -> LIGHT",
      caught(() -> verify_light_schedule_fade(cyc), "LIGHT") && caught(() -> verify_light_schedule_fade(cyc2), "LIGHT") &&
      caught(() -> verify_light_schedule_fade(lin), "LIGHT") && caught(() -> verify_light_schedule_fade(lin2), "LIGHT") &&
      caught(() -> verify_light_schedule_fade(KE.light_at_cue), "LIGHT") && caught(() -> verify_light_schedule_fade(K.light_at), "LIGHT") &&
      caught(() -> verify_light_schedule_fade(s -> s < 40 ? 1 : (((s - 40) % 120) < 9 ? 1 : 0)), "LIGHT") &&
      caught(() -> verify_light_schedule_fade(s -> s < 40 ? 1 : (((s - 40) % 120) < 7 ? 1 : 0)), "LIGHT") &&
      caught(() -> verify_light_schedule_fade(s -> s < 41 ? 1 : (((s - 41) % 120) < 8 ? 1 : 0)), "LIGHT"))
    fsh(o) = s -> s < 40 ? 1 : (((s - 40) % 120) < o ? 1 : 0)
    t("NC: FEED / OFF schedules shifted +-1 (OFF from s_k + 103 / s_k + 105), OFF 15 / 17 steps, no OFF (always fed), OFF at the dark start (s_k + 8..s_k + 23), the light schedule as the supply, OFF after the home phase only -> FEED",
      caught(() -> verify_feed_schedule_fade(fsh(103)), "FEED") && caught(() -> verify_feed_schedule_fade(fsh(105)), "FEED") &&
      caught(() -> verify_feed_schedule_fade(s -> s < 40 ? 1 : (((s - 40) % 120) < 104 || ((s - 40) % 120) == 119 ? 1 : 0)), "FEED") &&
      caught(() -> verify_feed_schedule_fade(s -> s < 40 ? 1 : (((s - 40) % 120) < 103 ? 1 : 0)), "FEED") &&
      caught(() -> verify_feed_schedule_fade(s -> 1), "FEED") &&
      caught(() -> verify_feed_schedule_fade(s -> s < 40 ? 1 : (8 <= ((s - 40) % 120) < 24 ? 0 : 1)), "FEED") &&
      caught(() -> verify_feed_schedule_fade(light_at_fade), "FEED") && caught(() -> verify_feed_schedule_fade(s -> s < 40 ? 0 : 1), "FEED"))
    t("trial_start / trial_of: s_k = 40 + 120 (k - 1); trial_of 0 / 39 / 40 / 159 / 160 / 999 == 0 / 0 / 1 / 1 / 2 / 8; k 0 / 9, s 1000 -> TRIAL",
      [trial_start(k) for k in 1:8] == collect(40:120:880) && [trial_of(s) for s in (0, 39, 40, 159, 160, 999)] == [0, 0, 1, 1, 2, 8] &&
      caught(() -> trial_start(0), "TRIAL") && caught(() -> trial_start(9), "TRIAL") && caught(() -> trial_of(1000), "TRIAL"))
    hand(seed, g, tag) = begin
        d = zeros(Int, 8); d[1] = Int(SC.derive_u32(tag, seed, g, 0) % 4) + 1
        for k in 2:8; r = [x for x in 1:4 if x != d[k-1]]; d[k] = r[Int(SC.derive_u32(tag, seed, g, k - 1) % 3) + 1]; end
        Tuple(d)
    end
    ds = [trial_patch_dirs_s96g(KEY, g) for g in 0:199]; dd = [make_donor_env_p22_s96g(KEY, g).trial_dirs for g in 0:199]
    pairs = Set((d[k], d[k+1]) for d in ds for k in 1:7)
    t("trial_patch_dirs_s96g (key $KEY, g 0..199) == hand (d_1 = U4 + 1, d_k = the (U3 + 1)-th of the 3 others ascending, k = 2..8) for both S96-0g tags; d_k != d_{k-1}; d_1 hist $(join([count(d -> d[1] == v, ds) for v in 1:4], "/")); all 12 ordered pairs seen; donor differs in $(count(ds .!= dd))/200",
      all(ds[g+1] == hand(KEY, g, "S96-0g:patch_dir") && dd[g+1] == hand(KEY, g, "S96-0g:donor_patch_dir") for g in 0:199) &&
      all(d[k+1] != d[k] for d in ds for k in 1:7) && all(v -> any(d -> d[1] == v, ds), 1:4) && length(pairs) == 12 &&
      count(ds .!= dd) >= 190)
    de = [KE.trial_patch_dirs_s96e(KEY, g) for g in 0:199]
    tw = [(SC.derive_u32(TAGS_S96G[i], KEY, g, 1, 1), SC.derive_u32(KE.TAGS_S96E[i], KEY, g, 1, 1), SC.derive_u32(KD.TAGS_S96D[i], KEY, g, 1, 1),
           SC.derive_u32(K.TAGS_S96B[i], KEY, g, 1, 1)) for i in 1:11 for g in 0:63]
    t("tag independence: the 11 S96-0g tags (all distinct, prefix S96-0g:, suffix == the S96-0e / S96-0d / S96-0b tag's) draw different words from their S96-0e, S96-0d and S96-0b twins ($(count(x -> x[1] in x[2:4], tw)) / $(length(tw)) equal); trial dirs differ from the S96-0e trial dirs in $(count(ds .!= de))/200",
      length(unique(TAGS_S96G)) == 11 && all(startswith(x, "S96-0g:") for x in TAGS_S96G) &&
      [x[8:end] for x in TAGS_S96G] == [x[8:end] for x in KE.TAGS_S96E] == [x[8:end] for x in KD.TAGS_S96D] &&
      isempty(intersect(TAGS_S96G, KE.TAGS_S96E)) && count(x -> x[1] in x[2:4], tw) == 0 && count(ds .!= de) >= 190)
    okc = true; nseq = 0; mind = typemax(Int)
    tor(a, b) = (dx = mod(a[1] - b[1], 24); dy = mod(a[2] - b[2], 24); (min(dx, 24 - dx), min(dy, 24 - dy)))
    for d1 in 1:4, rr in Iterators.product(ntuple(_ -> 1:3, 7)...)
        d = [d1]; for r in rr; x = [y for y in 1:4 if y != d[end]]; push!(d, x[r]); end
        dirs = Tuple(d)::NTuple{8,Int}; cs = patch_centers_p22_fade(dirs); nseq += 1
        okc &= all(==(HOME_CENTER), cs[1:40]) && n_jumps(cs) == 16
        p = HOME_CENTER
        for k in 1:8
            sk = 40 + 120 * (k - 1); dx, dy = SC.DIRS[dirs[k]]
            pc = (mod(p[1] + 5dx, 24), mod(p[2] + 5dy, 24)); pt = (mod(p[1] + 10dx, 24), mod(p[2] + 10dy, 24))
            okc &= all(==(pc), cs[sk+1:sk+8]) && all(==(pt), cs[sk+9:sk+120])
            mind = min(mind, sum(tor(pc, pt)))
            p = pt
        end
        okc &= [s for s in 1:999 if cs[s+1] != cs[s]] == sort([40:120:880; 48:120:888])
    end
    t("patch_centers_p22_fade over all $nseq valid direction sequences: P_0 = (12, 12) on 0..39; trial k: P_cue = P_{k-1} + 5 d_k on s_k..s_k + 7, P_target = P_{k-1} + 10 d_k on s_k + 8..s_k + 119 incl. the OFF steps (mod 24); exactly 16 jumps at s_k and s_k + 8; |P_target - P_cue|_1 (torus) min $mind == 5",
      okc && nseq == 4 * 3^7 && mind == 5 &&
      (T_START, N_TRIALS, T_TRIAL, T_CUE, T_DARK, T_DARK_FEED, T_DARK_OFF, D_CUE, D_DARK, D_TOTAL) == (40, 8, 120, 8, 112, 96, 16, 5, 5, 10))
    cs0 = patch_centers_p22_fade((1, 3, 2, 4, 1, 2, 4, 3))
    t("NC: direction sequences with a repeat / 0 / 5 -> PATCH; a centre list with one jump removed has 15 jumps (n_jumps)",
      caught(() -> patch_centers_p22_fade((1, 1, 2, 3, 4, 1, 2, 3)), "PATCH") && caught(() -> patch_centers_p22_fade((0, 1, 2, 3, 4, 1, 2, 3)), "PATCH") &&
      caught(() -> patch_centers_p22_fade((1, 2, 3, 4, 1, 2, 3, 5)), "PATCH") &&
      n_jumps([cs0[1:40]; fill(cs0[40], 8); cs0[49:1000]]) == 15)
    e = make_env_p22_fade(KEY, 3); ed = make_donor_env_p22_s96g(KEY, 3)
    t("make_env_p22_fade (key $KEY, g 3): env.dirs == trial_dirs[1:4], centers == patch_centers_p22_fade, sites == patch_sites; p_prev / p_cue / p_target chained (P_k = P_target(k)), their 9 sites; trial_dir_at 0 / 40 / 159 / 160 / 999 == d_1 / d_1 / d_1 / d_2 / d_8; donor env from the donor tag; base_env_fade",
      e.env.dirs == e.trial_dirs[1:4] && e.env.centers == patch_centers_p22_fade(e.trial_dirs) &&
      e.env.sites == [SC.patch_sites(c) for c in e.env.centers] && e.env.seed == KEY && e.env.g == 3 &&
      e.p_prev[1] == HOME_CENTER && all(e.p_prev[k+1] == e.p_target[k] for k in 1:7) &&
      all(e.env.centers[trial_start(k)+1] == e.p_cue[k] && e.env.centers[trial_start(k)+T_TRIAL] == e.p_target[k] for k in 1:8) &&
      e.prev_sites == [SC.patch_sites(c) for c in e.p_prev] && e.cue_sites == [SC.patch_sites(c) for c in e.p_cue] &&
      e.target_sites == [SC.patch_sites(c) for c in e.p_target] &&
      [trial_dir_at(e, s) for s in (0, 40, 159, 160, 999)] == [e.trial_dirs[1], e.trial_dirs[1], e.trial_dirs[1], e.trial_dirs[2], e.trial_dirs[8]] &&
      ed.trial_dirs == trial_patch_dirs_s96g(KEY, 3; tag = "S96-0g:donor_patch_dir") && base_env_fade(e) === e.env && base_env_fade(e.env) === e.env)
    off = [s for s in 0:999 if supply_sites_fade(e, s) == ()]
    t("supply_sites_fade (h1): () on exactly the 128 OFF steps (s_k + 104..s_k + 119, == feed_at_fade 0), env.sites[s + 1] (9 sites) on the 872 FEED steps; the centre on every OFF step stays P_target(k) (sites == target_sites[k]); a plain SC.Env is always fed",
      off == [s for s in 0:999 if F[s+1] == 0] && length(off) == 128 && off[1:16] == collect(144:159) &&
      all(s -> supply_sites_fade(e, s) === e.env.sites[s+1], [s for s in 0:999 if F[s+1] == 1]) &&
      all(s -> e.env.centers[s+1] == e.p_target[trial_of(s)] && e.env.sites[s+1] == e.target_sites[trial_of(s)], off) &&
      all(s -> supply_sites_fade(e.env, s) === e.env.sites[s+1], 0:999))
    # OFF zero supply on the frozen matter step (core/matter.jl unchanged): one fresh P22 World, no episode, no seed
    w0 = C3.ref_fresh_p22(e.env.dirs[1]); feed9 = [(i, SC.PATCH_AMT) for i in e.env.sites[41]]
    wf = deepcopy(w0); for _ in 1:5; SC.step!(wf, feed9, SC.NOCTL); end         # a fed World (A > 0 on the patch)
    wa = deepcopy(wf); wb = deepcopy(wf); wc = deepcopy(wf)
    in0 = wf.port.inflow; tot0 = SC.total(wf); okoff = true
    for _ in 1:T_DARK_OFF
        SC.step!(wa, (), SC.NOCTL); SC.step!(wb, Tuple{Int,Float64}[], SC.NOCTL)
        okoff &= wa.port.inflow - in0 === 0.0 && wa.port.inflow === in0 && abs(SC.total(wa) - tot0) < 1e-9
    end
    SC.step!(wc, feed9, SC.NOCTL)
    say(@sprintf("  OFF zero supply: 16 steps with () -> port.inflow increment %.1f, |total - total0| %.3e; one FEED step inflow +%.6f; sum(A) on the patch %.6f -> %.6f after OFF",
                 wa.port.inflow - in0, abs(SC.total(wa) - tot0), wc.port.inflow - in0, sum(wf.A[i] for (i, _) in feed9), sum(wa.A[i] for (i, _) in feed9)))
    t("OFF zero supply on core/matter.jl step! (unchanged): 16 steps with () -> port.inflow increment exactly 0.0 on every step, total conserved (< 1e-9), bit-identical to an empty Vector (the reference engine's form); one FEED step takes inflow > 0; the patch A only decays on OFF",
      okoff && wa.A == wb.A && wa.B == wb.B && wa.C == wb.C && wa.port.reservoir === wb.port.reservoir && wa.port.outflow === wb.port.outflow &&
      wc.port.inflow > in0 && sum(wa.A[i] for (i, _) in feed9) < sum(wf.A[i] for (i, _) in feed9))
    ks = [yoked_mem_k_s96g(KEY, g, sl) for g in 0:64 for sl in 1:24]
    t("yoked_mem_k_s96g == derive_u32(S96-0g:yoked_k) % 7 + 1, in 1..7, all 7 values seen ($(join([count(==(k), ks) for k in 1:7], "/")))",
      all(k -> 1 <= k <= 7, ks) && all(k -> k in ks, 1:7) &&
      yoked_mem_k_s96g(KEY, 3, 7) == Int(SC.derive_u32("S96-0g:yoked_k", KEY, 3, 7) % 7) + 1)
    ok = true
    for k in 1:7
        f = s -> yoked_mem_src_idx_fade(s, k)
        ok &= verify_yoked_mem_phase_fade(f)
        ok &= [f(s) for s in 0:999] == [s < 40 ? s : 40 + (s - 40 + 120k) % 960 for s in 0:999] && sort([f(s) for s in 0:999]) == collect(0:999) &&
              all(f(s) != s for s in 40:999) && all(f(s) == s for s in 0:39) && all(trial_of(f(s)) != trial_of(s) for s in 40:999) &&
              all(s -> feed_at_fade(f(s)) == feed_at_fade(s) && light_at_fade(f(s)) == light_at_fade(s), 0:999)
    end
    t("src_idx (k 1..7) == s (s < 40), 40 + ((s - 40) + 120 k) % 960: a bijection of 0..999, no fixed point on 40..999 (another trial, same phase); light and FEED / OFF of src(s) == those of s on all 1000; k 0 / 8 and s 1000 -> YOKED-MEM",
      ok && caught(() -> yoked_mem_src_idx_fade(1000, 1), "YOKED-MEM") && caught(() -> yoked_mem_src_idx_fade(5, 0), "YOKED-MEM") &&
      caught(() -> yoked_mem_src_idx_fade(5, 8), "YOKED-MEM"))
    nc = true
    swp(k) = s -> s < 40 ? s : (r = (s - 40) % 120; r2 = r >= 104 ? r - 16 : (88 <= r < 104 ? r + 16 : r); 40 + ((s - 40 - r + r2) + 120k) % 960)
    for k in 1:7
        f = s -> yoked_mem_src_idx_fade(s, k)
        nc &= caught(() -> verify_yoked_mem_phase_fade(s -> mod(f(s) + 1, 1000)), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase_fade(s -> mod(f(s) - 1, 1000)), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase_fade(s -> s < 40 ? s : 40 + (s - 40 + 120k + 60) % 960), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase_fade(s -> f(s) + 1000), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase_fade(swp(k)), "feed(src_idx")
    end
    nc &= caught(() -> verify_yoked_mem_phase_fade(identity), "YOKED-MEM") &&
          caught(() -> verify_yoked_mem_phase_fade(s -> (v = yoked_mem_src_idx_fade(s, 1); v == 40 ? 41 : v)), "YOKED-MEM")
    t("NC: src_idx shifted +1 / -1 / half a trial (+60) / out of range (k 1..7) -> YOKED-MEM; a light-preserving map that swaps the OFF steps with dark FEED steps -> YOKED-MEM (feed); identity (fixed points) and a non-injective map -> YOKED-MEM", nc)
    h = HState[(Int16(s % 7), Int16(-(s % 5)), Int16(s % 1024), Int16(-(s % 1024))) for s in 0:999]
    hy = shifted_h_self_s96g(h, KEY, 0, 1); k1 = yoked_mem_k_s96g(KEY, 0, 1)
    t("shifted_h_self_s96g == h_rec[src_idx(s, k = $k1) + 1] on all 1000 steps (k from (key, 0, 1)); length 999 refused",
      hy == [h[yoked_mem_src_idx_fade(s, k1)+1] for s in 0:999] && caught(() -> shifted_h_self_s96g(h[1:999], KEY, 0, 1), "YOKED-MEM"))
end

# The exact integer table of REF_MEM_S4_CUE (state row E driven by the vision column only; D-S96-0e r1.2 §1 P2): 27 entries.
function s4_table_cue()
    R = REF_MEM_S4_CUE
    stE(h, v) = eval_lin90_s4(R, (v[1], v[2], v[3], v[4], 0), h)[2]
    seq(h0, vs) = (h = (Int16(h0), Int16(0), Int16(0), Int16(0)); out = Int[]; for v in vs; h = stE(h, v); push!(out, Int(h[1])); end; out)
    P = (1, 0, 0, 0); M = (0, 1, 0, 0); Z = (0, 0, 0, 0)
    bu = seq(0, fill(P, 40)); c4 = seq(0, [fill(P, 4); fill(Z, 12)]); d4 = seq(c4[end], fill(Z, 104))
    c3 = seq(0, [fill(P, 3); fill(Z, 13)]); d3 = seq(c3[end], fill(Z, 104)); dec = seq(1024, fill(Z, 104))
    r69 = seq(-69, fill(P, 40)); rp = seq(-1024, fill(P, 40)); rm = seq(1024, fill(M, 40))
    sat = findfirst(==(1024), bu); lt = findfirst(<(256), dec); t69 = findfirst(>=(256), r69); fl = findfirst(>(0), rp); th = findfirst(>=(256), rp)
    flm = findfirst(<(0), rm); thm = findfirst(<=(-256), rm)
    thr = findfirst(hd -> eval_lin90_s4(R, (0, 0, 0, 0, 1), (Int16(hd), Int16(0), Int16(0), Int16(0)))[1][1] == 1, -1024:1024)
    run_ge(v) = (i = findfirst(<(256), v); i === nothing ? length(v) : i - 1)
    return (tab = Dict("buildup_0_step1" => bu[1], "buildup_0_step2" => bu[2], "buildup_0_step3" => bu[3], "buildup_0_step4" => bu[4],
                       "buildup_0_step5" => bu[5], "buildup_0_sat_step" => sat, "buildup_0_sat_val" => bu[sat],
                       "cue4_neut12_h_end" => c4[end], "cue4_neut12_dark_ge256_steps" => run_ge(d4), "cue4_neut12_dark_end_104" => d4[104],
                       "cue3_neut13_h_end" => c3[end], "cue3_neut13_dark_ge256_steps" => run_ge(d3), "cue3_neut13_dark_end_104" => d3[104],
                       "decay_1024_last_ge256_step" => findlast(>=(256), dec), "decay_1024_first_lt256_step" => lt,
                       "decay_1024_first_lt256_val" => dec[lt], "decay_1024_104" => dec[104], "rev_m69_step1" => r69[1],
                       "rev_m69_thresh_step" => t69, "rev_m69_thresh_val" => r69[t69], "rev_m69_sat_step" => findfirst(==(1024), r69),
                       "rev_m1024_sign_flip_step" => fl, "rev_m1024_sign_flip_val" => rp[fl], "rev_m1024_thresh_step" => th,
                       "rev_m1024_thresh_val" => rp[th], "rev_m1024_sat_step" => findfirst(==(1024), rp),
                       "dark_pursuit_threshold" => (-1024:1024)[thr]),
            sym = (flm, rm[flm], thm, rm[thm]), bu = bu, c4 = c4, d4 = d4, dec = dec, r69 = r69, rp = rp)
end
# The exact integer table of REF_MEM_S4_CUE2 (S96-0f, inherited untouched; D-S96-0f r1.1 §1 P2): 37 entries, compared read only with the S96-0f file.
function s4_table_cue2()
    R = KF.REF_MEM_S4_CUE2
    stE(h, v) = eval_lin90_s4(R, (v[1], v[2], v[3], v[4], 0), h)[2]
    seq(h0, vs) = (h = (Int16(h0), Int16(0), Int16(0), Int16(0)); out = Int[]; for v in vs; h = stE(h, v); push!(out, Int(h[1])); end; out)
    P = (1, 0, 0, 0); M = (0, 1, 0, 0); Z = (0, 0, 0, 0)
    bu = seq(0, fill(P, 40)); c4 = seq(0, [fill(P, 4); fill(Z, 12)]); d4 = seq(c4[end], fill(Z, 120))
    c3 = seq(0, [fill(P, 3); fill(Z, 13)]); d3 = seq(c3[end], fill(Z, 120)); dec = seq(1024, fill(Z, 160))
    r271 = seq(-271, fill(P, 40)); c271 = seq(-271, [fill(P, 4); fill(Z, 12)]); d271 = seq(c271[end], fill(Z, 104))
    rp = seq(-1024, fill(P, 40)); rm = seq(1024, fill(M, 40)); h280 = seq(280, fill(Z, 7))
    sat = findfirst(==(1024), bu); lt = findfirst(<(256), dec); t271 = findfirst(>=(256), r271); fl = findfirst(>(0), rp); th = findfirst(>=(256), rp)
    flm = findfirst(<(0), rm); thm = findfirst(<=(-256), rm)
    thr = findfirst(hd -> eval_lin90_s4(R, (0, 0, 0, 0, 1), (Int16(hd), Int16(0), Int16(0), Int16(0)))[1][1] == 1, -1024:1024)
    run_ge(v) = (i = findfirst(<(256), v); i === nothing ? length(v) : i - 1)
    return (tab = Dict("buildup_0_step1" => bu[1], "buildup_0_step2" => bu[2], "buildup_0_step3" => bu[3], "buildup_0_step4" => bu[4],
                       "buildup_0_sat_step" => sat, "buildup_0_sat_val" => bu[sat],
                       "cue4_neut12_h_end" => c4[end], "cue4_neut12_dark_ge256_steps" => run_ge(d4), "cue4_neut12_dark_end_104" => d4[104],
                       "cue4_neut12_next_dark_120" => d4[120],
                       "cue3_neut13_h_end" => c3[end], "cue3_neut13_dark_ge256_steps" => run_ge(d3), "cue3_neut13_dark_end_104" => d3[104],
                       "cue3_neut13_next_dark_120" => d3[120],
                       "decay_1024_last_ge256_step" => findlast(>=(256), dec), "decay_1024_first_lt256_step" => lt,
                       "decay_1024_first_lt256_val" => dec[lt], "decay_1024_104" => dec[104], "decay_1024_120" => dec[120],
                       "decay_1024_160" => dec[160],
                       "rev_m271_step1" => r271[1], "rev_m271_step2" => r271[2], "rev_m271_thresh_step" => t271,
                       "rev_m271_thresh_val" => r271[t271], "rev_m271_step4" => r271[4], "rev_m271_sat_step" => findfirst(==(1024), r271),
                       "rev_m271_cue4_neut12_h_end" => c271[end], "rev_m271_cue4_neut12_dark_ge256_steps" => run_ge(d271),
                       "rev_m271_cue4_neut12_dark_end_104" => d271[104],
                       "rev_m1024_sign_flip_step" => fl, "rev_m1024_sign_flip_val" => rp[fl], "rev_m1024_thresh_step" => th,
                       "rev_m1024_thresh_val" => rp[th], "rev_m1024_sat_step" => findfirst(==(1024), rp),
                       "h0_280_7th_move_h6" => h280[6], "h0_280_8th_input_h7" => h280[7],
                       "dark_pursuit_threshold" => (-1024:1024)[thr]),
            sym = (flm, rm[flm], thm, rm[thm]), bu = bu, c4 = c4, d4 = d4, dec = dec, r271 = r271, c271 = c271, rp = rp,
            reads280 = [280; h280[1:6]], h280 = h280)
end
# The exact integer table of REF_MEM_S4_CUE3 (+224 / -224 / 0, +251; D-S96-0g r1.1 §1 P2): 53 entries, computed on eval_lin90_s4.
# Scenario s (8 light heads from h_0) then T_DARK = 112 zero-vision heads: h_end = h after the 8 light heads, hold = the dark heads
# with h >= 256 before the first h < 256, @96 / @112 = h after 96 / 112 dark updates.
function s4_table_cue3()
    R = REF_MEM_S4_CUE3
    stE(h, v) = eval_lin90_s4(R, (v[1], v[2], v[3], v[4], 0), h)[2]
    seq(h0, vs) = (h = (Int16(h0), Int16(0), Int16(0), Int16(0)); out = Int[]; for v in vs; h = stE(h, v); push!(out, Int(h[1])); end; out)
    P = (1, 0, 0, 0); Z = (0, 0, 0, 0)
    run_ge(v) = (i = findfirst(<(256), v); i === nothing ? length(v) : i - 1)
    bu = seq(0, fill(P, 40)); dec = seq(1024, fill(Z, 120)); sat = findfirst(==(1024), bu); lt = findfirst(<(256), dec)
    tab = Dict{String,Int}("buildup_0_step1" => bu[1], "buildup_0_step2" => bu[2], "buildup_0_step3" => bu[3], "buildup_0_step4" => bu[4],
                           "buildup_0_sat_step" => sat, "buildup_0_sat_val" => bu[sat],
                           "decay_1024_last_ge256_step" => findlast(>=(256), dec), "decay_1024_first_lt256_step" => lt,
                           "decay_1024_first_lt256_val" => dec[lt], "decay_1024_96" => dec[96], "decay_1024_112" => dec[112],
                           "decay_1024_120" => dec[120])
    sc = Dict{String,Any}()
    for (nm, h0, vs) in (("cue4_neut4", 0, [fill(P, 4); fill(Z, 4)]), ("cue5_neut3", 0, [fill(P, 5); fill(Z, 3)]),
                         ("cue6_neut2", 0, [fill(P, 6); fill(Z, 2)]), ("cue3_neut5", 0, [fill(P, 3); fill(Z, 5)]),
                         ("delay2_3p_3n", 0, [Z, Z, P, P, P, Z, Z, Z]), ("delay2_4p_2n", 0, [Z, Z, P, P, P, P, Z, Z]),
                         ("rev_m91_4p_4n", -91, [fill(P, 4); fill(Z, 4)]), ("rev_m91_delay2_3p_3n", -91, [Z, Z, P, P, P, Z, Z, Z]),
                         ("rev_m91_delay2_4p_2n", -91, [Z, Z, P, P, P, P, Z, Z]))
        length(vs) == T_CUE || error("TABLE: scenario $nm is not $T_CUE light heads")
        c = seq(h0, vs); d = seq(c[end], fill(Z, T_DARK))
        tab[nm*"_h_end"] = c[end]; tab[nm*"_hold"] = run_ge(d); tab[nm*"_at96"] = d[T_DARK_FEED]; tab[nm*"_at112"] = d[T_DARK]
        sc[nm] = (c = c, d = d)
    end
    a91 = seq(91, [P]); d91 = seq(a91[1], fill(Z, T_DARK))
    tab["aligned_p91_1p_val"] = a91[1]; tab["aligned_p91_1p_hold"] = run_ge(d91)
    h280 = seq(280, fill(Z, 5)); tab["h0_280_5th_move_h4"] = h280[4]; tab["h0_280_6th_input_h5"] = h280[5]
    thr = findfirst(hd -> eval_lin90_s4(R, (0, 0, 0, 0, 1), (Int16(hd), Int16(0), Int16(0), Int16(0)))[1][1] == 1, -1024:1024)
    tab["dark_pursuit_threshold"] = (-1024:1024)[thr]
    one0 = seq(0, [P])[1]
    return (tab = tab, bu = bu, dec = dec, sc = sc, reads280 = [280; h280[1:4]], h280 = h280, a91 = a91, d91 = d91, one0 = one0)
end
prg_w_vis() = TOML.parsefile(PRED_DEV)["p22_delayed_cue_fade_mem_params"]["ref_w_vis"]
prg_w_self() = TOML.parsefile(PRED_DEV)["p22_delayed_cue_fade_mem_params"]["ref_w_self"]


function lin90_tests(t, prg)
    ins = all_inputs(); ext = ext_states(); mids = mid_states()
    # REF_MEM_S4_CUE (S96-0e) is inherited untouched: its 40 weights and its 27-entry table == the S96-0e prediction file (read only).
    RC = REF_MEM_S4_CUE; R = REF_MEM_S4_CUE3; O = KC.REF_MEM_S4_ORTH0
    wantw(wv, ws) = (w = Set{Tuple{Int,Int,Int}}();
                     for d in 1:4
                         for j in 1:4; push!(w, (d, j, j == d ? 1024 : -128)); end
                         push!(w, (5 + d, d, wv)); push!(w, (5 + d, KC.opp_dir(d), -wv))
                         push!(w, (5 + d, 6 + d, ws)); push!(w, (d, 5, 192)); push!(w, (d, 6, -224)); push!(w, (d, 6 + d, 32))
                     end; w)
    nzc = [(r, j, Int(RC[lin90_idx(r, j)])) for r in 1:9 for j in 1:10 if RC[lin90_idx(r, j)] != 0]
    tc0 = TOML.parsefile(joinpath(LAB, "experiments", "s96_0e_p22_delayed_cue", "gs_precheck_predictions.toml"))["exact_integer_table"]
    tbc = s4_table_cue().tab
    t("REF_MEM_S4_CUE untouched: 40 non-zero weights == S96-0e r1.2 (+192 / -192 / 0, +250; action rows == ORTH0), (w_vis, w_self) = (192, 250), its 27-entry table == the S96-0e gs_precheck_predictions.toml (read only); REF_MEM_S4_CUE3 !== REF_MEM_S4_CUE, the 2 differ exactly at the 12 own / opposite / self state entries",
      length(nzc) == 40 && Set(nzc) == wantw(192, 250) && (Int(RC[lin90_idx(6, 1)]), Int(RC[lin90_idx(6, 7)])) == (192, 250) &&
      length(tc0) == 27 && Set(keys(tbc)) == Set(keys(tc0)) && all(tbc[k] == tc0[k] for k in keys(tc0)) && RC === KE.REF_MEM_S4_CUE &&
      R != RC && Set(i for i in 1:90 if R[i] != RC[i]) == Set(lin90_idx(5 + d, j) for d in 1:4 for j in (d, KC.opp_dir(d), 6 + d)))
    nz = [(r, j, Int(R[lin90_idx(r, j)])) for r in 1:9 for j in 1:10 if R[lin90_idx(r, j)] != 0]
    want = wantw(224, 251)
    t("REF_MEM_S4_CUE3: the 40 non-zero weights are exactly r1.1 §1 P2 (rows 6..9: +224 own / -224 opposite / 0 the 2 orthogonal / 0 intero / 0 bias / +251 own state / 0 other states; +1024/-128/+192/-224/+32 rows 1..4; row 5 zero); Int16 within +-1024; (w_vis, w_self) == dev_predictions.toml",
      length(nz) == 40 && Set(nz) == want && all(R[lin90_idx(5, j)] == 0 for j in 1:10) && validate_lin90(R) &&
      all(R[lin90_idx(5 + d, j)] == 0 for d in 1:4 for j in KC.perp_dirs(d)) && all(R[lin90_idx(5 + d, j)] == 0 for d in 1:4 for j in (5, 6)) &&
      all(R[lin90_idx(5 + d, 6 + m)] == 0 for d in 1:4 for m in 1:4 if m != d) && R isa K.Lin90 &&
      (Int(R[lin90_idx(6, 1)]), Int(R[lin90_idx(6, 7)])) == (prg_w_vis(), prg_w_self()))
    t("REF_MEM_S4_CUE3 action rows 1..5 == REF_MEM_S4_ORTH0 == REF_MEM_S4_CUE action rows 1..5 (50 weights); state rows differ from REF_MEM_S4_ORTH0 exactly at the 12 own / opposite / self entries (128 -> 224, -128 -> -224, 255 -> 251)",
      all(R[i] == O[i] == RC[i] for i in 1:50) &&
      Set(i for i in 51:90 if R[i] != O[i]) == Set(lin90_idx(5 + d, j) for d in 1:4 for j in (d, KC.opp_dir(d), 6 + d)) &&
      all(O[lin90_idx(5 + d, d)] == 128 && O[lin90_idx(5 + d, KC.opp_dir(d))] == -128 && O[lin90_idx(5 + d, 6 + d)] == 255 for d in 1:4))
    tb = s4_table_cue3(); pt = prg["exact_integer_table"]
    for k in sort(collect(keys(pt))); say(@sprintf("  %-30s computed %6d  predicted %6d", k, tb.tab[k], pt[k])); end
    say("  buildup from 0 (+224/step) steps 1..6: $(tb.bu[1:6]); decay from 1024: $(tb.dec[1:4])..$(tb.dec[65:68])..@96 $(tb.dec[96]) @112 $(tb.dec[112]) @120 $(tb.dec[120]); cue4_neut4 light $(tb.sc["cue4_neut4"].c) dark $(tb.sc["cue4_neut4"].d[53:56]); aligned +91 then 1 pulse $(tb.a91[1]) then $(tb.d91[1:10]); reads from 280: $(tb.reads280), h_5 $(tb.h280[5])")
    # the dark-end bounds (§1 P2): from every h_0 in -1024..1024, 96 / 112 zero-vision updates (any s_intero, the state rows read no intero)
    stE(h, si) = eval_lin90_s4(R, (0, 0, 0, 0, si), h)[2]
    function dark_run(h0, n)
        h = (Int16(h0), Int16(-h0), Int16(0), Int16(0)); a96 = 0
        for j in 1:n; h = stE(h, j % 3 == 0 ? 0 : 1); j == T_DARK_FEED && (a96 = Int(h[1])); end
        return a96, Int(h[1]), h
    end
    bnd = [dark_run(h0, T_DARK) for h0 in -1024:1024]
    t("exact integer table: all $(length(pt)) entries of [exact_integer_table] (the request text says 51; the frozen file holds 53) == the computed values (div toward zero, +224 / -224 / +251, light 8 heads then 112 dark); decay from 1024 monotone, >= 256 on steps 1..66, 254 at 67, @96 134, @112 91, @120 75; one +224 step from h = 0 stays < 256 (single-step noise refused only from 0), from the aligned residual +91 one step gives 313 (held 9 dark steps); the 5 pre-update reads from h_0 = 280 == [280, 274, 268, 262, 256] (all >= 256, D_DARK = 5 moves), h_5 = 251; dark pursuit threshold 256",
      length(pt) == 53 && Set(keys(tb.tab)) == Set(keys(pt)) && all(tb.tab[k] == pt[k] for k in keys(pt)) &&
      issorted(tb.dec; rev = true) && all(>=(256), tb.dec[1:66]) && tb.dec[67] == 254 && (tb.dec[96], tb.dec[112], tb.dec[120]) == (134, 91, 75) &&
      tb.one0 == 224 < 256 && tb.a91[1] == 313 && tb.tab["aligned_p91_1p_hold"] == 9 && tb.bu[1:5] == [224, 443, 658, 869, 1024] &&
      tb.reads280 == [280, 274, 268, 262, 256] && all(>=(256), tb.reads280) && tb.h280[5] == 251 && tb.tab["dark_pursuit_threshold"] == 256)
    t("dark-end bounds (contract-guaranteed on complete masked dark trajectories): from every h_0 in -1024..1024 (h = (h_0, -h_0, 0, 0)), 112 zero-vision updates with s_intero 0 / 1 mixed -> |h(@96)| <= 134 and |h(@112)| <= 91 (attained from +-1024; 134 from 6 starting values next to +-1024), the orthogonal axis stays 0; the state update ignores s_intero",
      all(x -> abs(x[1]) <= DARK96_BOUND && abs(x[2]) <= DARK112_BOUND && x[3][3] == 0 && x[3][4] == 0 && x[3][2] == -x[3][1], bnd) &&
      (bnd[1][1], bnd[1][2], bnd[end][1], bnd[end][2]) == (-134, -91, 134, 91) && count(x -> abs(x[1]) == 134, bnd) == 6 && count(x -> abs(x[2]) == 91, bnd) >= 2 &&
      all(stE(h, 0) == stE(h, 1) for h in [ext_states(); mid_states()]))
    R2 = KF.REF_MEM_S4_CUE2; tc2 = TOML.parsefile(joinpath(LAB, "experiments", "s96_0f_p22_cue_hold", "gs_precheck_predictions.toml"))["exact_integer_table"]
    tb2 = s4_table_cue2().tab
    t("REF_MEM_S4_CUE2 untouched (S96-0f): 40 non-zero weights == +224 / -224 / 0, +253 (action rows == ORTH0), its 37-entry table == the S96-0f gs_precheck_predictions.toml (read only); REF_MEM_S4_CUE3 !== REF_MEM_S4_CUE2, the 2 differ exactly at the 4 own-state entries (253 -> 251)",
      Set((r, j, Int(R2[lin90_idx(r, j)])) for r in 1:9 for j in 1:10 if R2[lin90_idx(r, j)] != 0) == wantw(224, 253) &&
      length(tc2) == 37 && Set(keys(tb2)) == Set(keys(tc2)) && all(tb2[k] == tc2[k] for k in keys(tc2)) &&
      R != R2 && Set(i for i in 1:90 if R[i] != R2[i]) == Set(lin90_idx(5 + d, 6 + d) for d in 1:4) &&
      all(R2[lin90_idx(5 + d, 6 + d)] == 253 && R[lin90_idx(5 + d, 6 + d)] == 251 for d in 1:4))
    lo = typemax(Int); hi_o = typemin(Int); hi_s = typemin(Int); okh = true; oksem = true
    for x in ins, h in ext
        u = lin90_u_s4(R, x, h); c, _ = eval_lin90_s4(R, x, h); v = vis4(x)
        for d in 1:4
            u[d] % 256 == 0 || (okh = false)
            q = Int(div(u[d], 256))
            if v[d] == 1; lo = min(lo, q)
            elseif v != (0, 0, 0, 0); hi_o = max(hi_o, q)
            elseif x[5] == 0; hi_s = max(hi_s, q)
            else; okh &= q == -32 + Int(h[d]) ÷ 8
            end
            oksem &= c[d] == (v != (0, 0, 0, 0) ? v[d] : (x[5] == 1 && h[d] >= 256 ? 1 : 0))
        end
        oksem &= c[5] == 0
    end
    say("  action bounds (q8 = u / 256) over 32 inputs x {-1024, +1024}^4: light own min $lo, light other max $hi_o, dark sated max $hi_s")
    t("REF_MEM_S4_CUE3 action rows on all 512 (32 inputs x extremal h): light s_d = 1 min +288, light s_d = 0 max -32, dark sated max -96, dark hungry == -32 + h_d/8; ctl = vis (vis != 0), [h_d >= 256] (dark, hungry), 0 (dark, sated); brake 0",
      lo == 288 && hi_o == -32 && hi_s == -96 && okh && oksem)
    okd = all(begin
                  hh = ntuple(m -> Int16(m == d ? hd : 0), 4)
                  c1 = eval_lin90_s4(R, (0, 0, 0, 0, 1), hh)[1]; c0 = eval_lin90_s4(R, (0, 0, 0, 0, 0), hh)[1]
                  c1 == ntuple(m -> m == d && hd >= 256 ? 1 : 0, 5) && c0 == (0, 0, 0, 0, 0)
              end for d in 1:4 for hd in -1024:1024)
    t("REF_MEM_S4_CUE3 dark pursuit on every h_d in -1024..1024 (d = 1..4, others 0): hungry ctl_d == [h_d >= 256], sated (0,0,0,0,0)", okd)
    st_ok = all(begin
                    u = lin90_u_s4(R, x, h); _, hn = eval_lin90_s4(R, x, h); v = vis4(x)
                    all(Int(hn[d]) == clamp(div(256 * (224 * v[d] - 224 * v[KC.opp_dir(d)]) + 251 * Int(h[d]), 256), -1024, 1024) &&
                        u[5+d] == 256 * (224 * v[d] - 224 * v[KC.opp_dir(d)]) + 251 * Int(h[d]) for d in 1:4)
                end for x in ins for h in [ext; mids])
    t("REF_MEM_S4_CUE3 state rows on 32 inputs x 80 states: u = 256 (224 s_d - 224 s_opp(d)) + 251 h_d, h' = clamp(div(u, 256))", st_ok)
    Ws = [REF_MEM_S4_CUE3, REF_MEM_S4_CUE, KC.REF_MEM_S4_ORTH0, REF_MEM_S4, W90_ZERO, W_REF90, (make_listed_nomem(b) for b in LISTED_NOMEM_18)...,
          (mutate_lin90_s96g(REF_MEM_S4_CUE, KEY, 0, 1, k; force_act = true, force_mem = true)[1] for k in 1:10)...,
          ntuple(i -> Int16(i % 2 == 0 ? 1024 : -1024), 90), ntuple(i -> Int16(((i * 37) % 2049) - 1024), 90)]
    t("eval_lin90_s4 == the 9 x 10 matrix reference (fld-based toward-zero rounding) on 32 inputs x 80 states x $(length(Ws)) weight sets",
      all(eval_lin90_s4(W, x, h) == eval_lin90_s4_ref(W, x, h) for W in Ws for x in ins for h in [ext; mids]))
    t("W90_ZERO: ctl (1,1,1,1,0) -> (0,0), h' = H0 on 32 x 80; Int16 clamp at +-1024 (all-1024 weights, h = +1024)",
      all(eval_lin90_s4(W90_ZERO, x, h) == ((1, 1, 1, 1, 0), K.H0) for x in ins for h in [ext; mids]) &&
      eval_lin90_s4(ntuple(_ -> Int16(1024), 90), (1, 1, 1, 1, 1), ext[16])[2] == (Int16(1024), Int16(1024), Int16(1024), Int16(1024)) &&
      eval_lin90_s4(ntuple(_ -> Int16(-1024), 90), (1, 1, 1, 1, 1), ext[16])[2] == (Int16(-1024), Int16(-1024), Int16(-1024), Int16(-1024)))
    t("embed_lin30: eval_lin90_s4(embed(W)) == (eval_lin30(W), H0) for W_REF_TRACK_P22, W_ZERO and 40 S95-2 mutants on 32 x 80",
      all(eval_lin90_s4(embed_lin30(W), x, h) == (eval_lin30(W, x), K.H0)
          for W in (W_REF_TRACK_P22, W_ZERO, (S952Core.mutate_lin30(W_REF_TRACK_P22, KEY, 0, 1, k; force = true)[1] for k in 1:40)...)
          for x in ins for h in [ext; mids]))
    okb = true; nchk = 0
    for b in LISTED_NOMEM_18
        W = make_listed_nomem(b)
        okb &= all(W[lin90_idx(r, j)] == 0 for r in 6:9 for j in 1:10) && all(W[lin90_idx(r, j)] == 0 for r in 1:5 for j in 7:10)
        for x in ins, h in [ext; mids]
            c, hn = eval_lin90_s4(W, x, h); nchk += 1
            okb &= hn == K.H0 && (vis4(x) != (0, 0, 0, 0) ? c == eval_lin30(W_REF_TRACK_P22, x) : c == listed_dark_ctl(b, x[5]))
        end
    end
    vel = Dict(b => (ctl_to_vel(listed_dark_ctl(b, 1)), ctl_to_vel(listed_dark_ctl(b, 0))) for b in LISTED_NOMEM_18)
    say("  dark (vx, vy) hungry / sated: ", join(["$b $(vel[b][1])/$(vel[b][2])" for b in LISTED_NOMEM_18], ", "))
    wantv = Dict(:idle => ((0, 0), (0, 0)), :brake => ((0, 0), (0, 0)), :E => ((1, 0), (1, 0)), :W => ((-1, 0), (-1, 0)),
                 :S => ((0, 1), (0, 1)), :N => ((0, -1), (0, -1)), :NE => ((1, -1), (1, -1)), :NW => ((-1, -1), (-1, -1)),
                 :SE => ((1, 1), (1, 1)), :SW => ((-1, 1), (-1, 1)), :intero_E => ((1, 0), (0, 0)), :intero_W => ((-1, 0), (0, 0)),
                 :intero_S => ((0, 1), (0, 0)), :intero_N => ((0, -1), (0, 0)), :intero_NE => ((1, -1), (0, 0)),
                 :intero_NW => ((-1, -1), (0, 0)), :intero_SE => ((1, 1), (0, 0)), :intero_SW => ((-1, 1), (0, 0)))
    t("LISTED_NOMEM_18 ($nchk evaluations): vis != 0 -> ctl == W_REF_TRACK_P22 exactly; vis == 0 -> the intended ctl (brake ctl_5 = 1; intero_* move iff s_intero == 1); h' = H0; no memory weights; dark velocities as named",
      okb && length(LISTED_NOMEM_18) == 18 && allunique(LISTED_NOMEM_18) && all(vel[b] == wantv[b] for b in LISTED_NOMEM_18) &&
      listed_dark_ctl(:brake, 1) == (0, 0, 0, 0, 1) && caught(() -> make_listed_nomem(:EE), "LIN90"))
    bad = Base.setindex(W90_ZERO, Int16(1025), 13)
    t("refusals: input 2 / state 1025 / state -1025 / Int state tuple -> LIN90; a 1025 weight -> LIN90 (validate, mutate); Lin30 as Lin90 -> LIN90",
      caught(() -> eval_lin90_s4(REF_MEM_S4_CUE, (2, 0, 0, 0, 0), K.H0), "LIN90") &&
      caught(() -> eval_lin90_s4(REF_MEM_S4_CUE, (0, 0, 0, 0, 0), (Int16(0), Int16(1025), Int16(0), Int16(0))), "LIN90") &&
      caught(() -> eval_lin90_s4(REF_MEM_S4_CUE, (0, 0, 0, 0, 0), (Int16(-1025), Int16(0), Int16(0), Int16(0))), "LIN90") &&
      caught(() -> eval_lin90_s4(REF_MEM_S4_CUE, (0, 0, 0, 0, 0), (0, 0, 0, 0)), "LIN90") && caught(() -> validate_lin90(bad), "LIN90") &&
      caught(() -> mutate_lin90_s96g(bad, KEY, 0, 1, 1), "LIN90") && caught(() -> validate_lin90(W_ZERO), "LIN90") &&
      caught(() -> lin90_idx(10, 1), "LIN90") && caught(() -> lin90_idx(1, 11), "LIN90"))
end

function mutation_tests(t)
    P = REF_MEM_S4_CUE
    ga(k) = SC.derive_u32("S96-0g:mut_act_gate", KEY, 0, 1, k); gm(k) = SC.derive_u32("S96-0g:mut_mem_gate", KEY, 0, 1, k)
    na = 0; nmm = 0; nb = 0; eqv = true; rows_ok = true; alg = true; os = zeros(Int, 5); rs = zeros(Int, 4)
    for k in 1:1000
        Wc, i = mutate_lin90_s96g(P, KEY, 0, 1, k)
        eqv &= i.act == ((ga(k) >> 30) == 0) && i.mem == ((gm(k) >> 30) == 0)
        na += i.act; nmm += i.mem; nb += i.act && i.mem
        if i.act
            os[i.o] += 1
            alg &= i.o == S952Core.draw_row_from(att -> SC.derive_u32("S96-0g:mut_act_row", KEY, 0, 1, k, att))[1]
        else
            alg &= i.o == 0
        end
        if i.mem
            rs[i.r-5] += 1
            alg &= i.r == 6 + Int(SC.derive_u32("S96-0g:mut_mem_row", KEY, 0, 1, k) % 4)
        else
            alg &= i.r == 0
        end
        (i.act || i.mem) || (alg &= Wc === P)
        rows_ok &= all(Wc[lin90_idx(r, j)] == P[lin90_idx(r, j)] for r in 1:9 if r != i.o && r != i.r for j in 1:10) &&
                   (i.o == 0 || 1 <= i.o <= 5) && (i.r == 0 || 6 <= i.r <= 9)
    end
    t("gates: act == ((u_act >> 30) == 0), mem == ((u_mem >> 30) == 0) on 1000 trials; act $na, mem $nmm (in [190, 310]), both $nb (independent, in [30, 100])",
      eqv && 190 <= na <= 310 && 190 <= nmm <= 310 && 30 <= nb <= 100)
    t("rows: action row o == S952Core.draw_row_from(S96-0e:mut_act_row) in 1..5 ($(join(os, "/"))); memory row r == 6 + u % 4 in 6..9 ($(join(rs, "/"))); others unchanged",
      alg && rows_ok && all(>(0), os) && all(>(0), rs))
    u4 = [Int(SC.derive_u32("S96-0g:mut_mem_row", KEY, 1, 2, k) % 4) for k in 1:4000]
    t("U4: 2^32 % 4 == 0 (no rejection needed); 4000 draws per value $(join([count(==(v), u4) for v in 0:3], "/")) (in [900, 1100])",
      UInt64(2)^32 % 4 == 0 && all(900 <= count(==(v), u4) <= 1100 for v in 0:3))
    # hand recomputation of one forced child (both rows)
    Wc, i = mutate_lin90_s96g(W90_ZERO, KEY, 2, 3, 4; force_act = true, force_mem = true)
    ihd(tag, r, j) = sum(S952Core.draw_u33_from(att -> SC.derive_u32(tag, KEY, 2, 3, 4, r, j, m, att))[1] for m in 1:4)
    t("forced child == hand Irwin-Hall (IH_K 4, U33 - 16) on its action row $(i.o) (S96-0e:mut_act_val) and memory row $(i.r) (S96-0e:mut_mem_val)",
      i.act && i.mem && all(Wc[lin90_idx(i.o, j)] == ihd("S96-0g:mut_act_val", i.o, j) for j in 1:10) &&
      all(Wc[lin90_idx(i.r, j)] == ihd("S96-0g:mut_mem_val", i.r, j) for j in 1:10) &&
      all(abs(Wc[lin90_idx(r, j)]) <= 64 for r in (i.o, i.r) for j in 1:10))
    cl = true
    for k in 1:30, v in (Int16(1024), Int16(-1024))
        W0c, i0 = mutate_lin90_s96g(W90_ZERO, KEY, 3, 2, k; force_act = true, force_mem = true)
        Wc, i1 = mutate_lin90_s96g(ntuple(_ -> v, 90), KEY, 3, 2, k; force_act = true, force_mem = true)
        cl &= i0 == i1 && all(-1024 <= x <= 1024 for x in Wc) &&
              all(Wc[lin90_idx(r, j)] == clamp(Int(v) + Int(W0c[lin90_idx(r, j)]), -1024, 1024) for r in (i1.o, i1.r) for j in 1:10)
    end
    t("+-1024 clamp: all-1024 / all-(-1024) parents stay in range, mutated rows == clamp(W + d)", cl)
    fa = all(mutate_lin90_s96g(P, KEY, 0, 1, k; force_act = true)[2].act for k in 1:50)
    fm = all(mutate_lin90_s96g(P, KEY, 0, 1, k; force_mem = true)[2].mem for k in 1:50)
    t("force_act / force_mem always mutate their part", fa && fm)
    g9 = [ga(k) for k in 1:200]; g3 = [SC.derive_u32("S95-3a:mut_gate", KEY, 0, 1, k) for k in 1:200]
    gb = [SC.derive_u32("S96-0b:mut_act_gate", KEY, 0, 1, k) for k in 1:200]; gd = [SC.derive_u32("S96-0d:mut_act_gate", KEY, 0, 1, k) for k in 1:200]
    ge = [SC.derive_u32("S96-0e:mut_act_gate", KEY, 0, 1, k) for k in 1:200]
    ndd = count(k -> mutate_lin90_s96g(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1] !=
                     KD.mutate_lin90_s96d(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1], 1:100)
    nde = count(k -> mutate_lin90_s96g(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1] !=
                     KE.mutate_lin90_s96e(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1], 1:100)
    ndiff = count(k -> mutate_lin90_s96g(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1] !=
                       K.mutate_lin90_s96b(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1], 1:100)
    t("tag independence: S96-0g:mut_act_gate vs S96-0g:mut_mem_gate vs S95-3a:mut_gate vs S96-0b / S96-0d / S96-0e:mut_act_gate words differ (200 draws); forced children of mutate_lin90_s96g != mutate_lin90_s96b ($ndiff/100), != mutate_lin90_s96d ($ndd/100) and != mutate_lin90_s96e ($nde/100); 11 distinct S96-0g tags",
      count(g9 .== [gm(k) for k in 1:200]) == 0 && count(g9 .== g3) == 0 && count(g9 .== gb) == 0 && count(g9 .== gd) == 0 && count(g9 .== ge) == 0 &&
      ndiff == 100 && ndd == 100 && nde == 100 &&
      length(unique(TAGS_S96G)) == 11 && all(startswith(x, "S96-0g:") for x in TAGS_S96G))
end

function probe_tests(t)
    Q = Rational{BigInt}
    E = (1, 0, 0, 0); Wd = (0, 1, 0, 0); S = (0, 0, 1, 0); N = (0, 0, 0, 1); Z = (0, 0, 0, 0)
    R = REF_MEM_S4_CUE
    p1 = probe_mem_history_axes(R, [(E, 0) for _ in 1:2], 1)
    p0 = probe_mem_history_axes(R, [(E, 0) for _ in 1:1], 1)
    p2 = probe_mem_history_axes(R, [(E, 0) for _ in 1:2], 0)
    p3 = probe_mem_history_axes(R, [(S, 1), (S, 1), (Z, 1)], 1)
    p4 = probe_mem_history_axes(R, [(E, 0), (Wd, 0)], 1)
    p5 = probe_mem_history_axes(R, [((1, 0, 1, 0), 0) for _ in 1:2], 1)
    p6 = probe_mem_history_axes(R, [[(N, 0) for _ in 1:4]; [(E, 0) for _ in 1:12]], 1)
    say("  hand table REF_MEM_S4_CUE: [E x2] si1 -> y $(p1.x.y) swapX $(p1.x.y_swap); [E x1] -> y $(p0.x.y); [S x2, 0] si1 -> y $(p3.y.y) swapY $(p3.y.y_swap); [N x4, E x12] -> y $(p6.x.y) X $(p6.x.y_swap) Y $(p6.y.y_swap)")
    t("E_mem' hand: REF_MEM_S4_CUE [E x2] si 1 (h_E 379) -> y (1,0), swapX (-1,0): x flip 1 dir +1 equiv 1, y-axis excluded (bias 0)",
      p1.bias == (2, 0) && p1.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 0), y_swap = (-1, 0)) && !p1.y.included)
    t("E_mem' hand: [E x1] si 1 (h_E 192 < 256, single-step noise refused) -> y = y_swap = (0,0): flip 0 dir 0; [E x2] si 0 (sated) -> (0,0): flip 0 dir 0",
      p0.x == (included = true, flip = 0, dir = 0, equiv = 1, y = (0, 0), y_swap = (0, 0)) &&
      p2.x == (included = true, flip = 0, dir = 0, equiv = 1, y = (0, 0), y_swap = (0, 0)))
    t("E_mem' hand: [S x2, 0] si 1 (h_S 379 -> 370 through the zero head) -> y (0,1), swapY (0,-1): y flip 1 dir +1 equiv 1; x excluded",
      p3.y == (included = true, flip = 1, dir = 1, equiv = 1, y = (0, 1), y_swap = (0, -1)) && !p3.x.included &&
      h_series(R, [(S, 1), (S, 1), (Z, 1)])[3] == hst(0, 0, 370, -370))
    t("E_mem' hand: symmetric [E, W] -> both axes excluded; [E+S x2] (h_E = h_S = 379, no cross-axis cancel) -> y (1,1), swapX (-1,1), swapY (1,-1): both axes flip 1 dir +1 equiv 1",
      !p4.x.included && !p4.y.included && p4.bias == (0, 0) &&
      p5.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 1), y_swap = (-1, 1)) &&
      p5.y == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 1), y_swap = (1, -1)))
    t("E_mem' hand: 16-step [N x4, E x12] (h_N 740 decays over 12 heads but stays >= 256, h_E saturates) -> y (1,-1); swapX (-1,-1) flip 1 dir +1 equiv 1; swapY [S x4, E x12] -> (1,1) flip 1 dir +1 equiv 1",
      p6.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, -1), y_swap = (-1, -1)) &&
      p6.y == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, -1), y_swap = (1, 1)))
    anti = collect(R)
    for d in 1:4; opp = isodd(d) ? d + 1 : d - 1; anti[lin90_idx(d, 6 + d)] = 0; anti[lin90_idx(d, 6 + opp)] = 32; end
    WA = Tuple(anti)::K.Lin90
    pa = probe_mem_history_axes(WA, [(E, 0) for _ in 1:2], 1)
    t("E_mem' hand: anti-memory W (reads the opposite state) [E x2] si 1 -> y (-1,0), swapX (1,0): flip 1 dir -1 equiv 1",
      pa.x == (included = true, flip = 1, dir = -1, equiv = 1, y = (-1, 0), y_swap = (1, 0)))
    hists = [([(E, 0) for _ in 1:3], 1), ([(S, 1), (S, 1), (S, 1), (Z, 1)], 1), ([((1, 0, 1, 0), 0) for _ in 1:3], 1),
             ([(Wd, 1), (Wd, 0), (S, 0), (S, 1), (S, 0)], 1)]
    rz = all(begin
                 p = probe_mem_history_axes(W, h, si; mem_mode = mm)
                 p.x.flip == 0 && p.y.flip == 0 && p.x.dir == 0 && p.y.dir == 0
             end for (W, mm) in ((R, :reset), (WA, :reset), (W90_ZERO, :live), (make_listed_nomem(:E), :live),
                                 (make_listed_nomem(:intero_NE), :live)) for (h, si) in hists)
    pe = probe_mem_history_axes(make_listed_nomem(:E), [(E, 0) for _ in 1:3], 1)
    t("E_mem' hand: MEM_RESET (REF_MEM_S4_CUE, anti) / W90_ZERO / listed :E / :intero_NE -> flip 0, dir 0 on 4 histories; listed :E y (1,0) not equivariant",
      rz && pe.x.y == (1, 0) && pe.x.equiv == 0)
    t("E_mem' refusals (S960bCore.probe_mem_history_axes accepts <= 40, so the 16-step windows pass): 41-step history, mem_mode :yoked, s_intero 2 -> PROBE",
      caught(() -> probe_mem_history_axes(R, [(E, 0) for _ in 1:41], 1), "PROBE") &&
      caught(() -> probe_mem_history_axes(R, [(E, 0)], 1; mem_mode = :yoked), "PROBE") &&
      caught(() -> probe_mem_history_axes(R, [(E, 0)], 2), "PROBE"))
    a = aggregate_mem_probe([(4, 2, 1, 3), (0, 0, 0, 0), (6, 6, -3, 6)]); a0 = aggregate_mem_probe(NTuple{4,Int}[])
    t("aggregate_mem_probe: [(4,2,1,3), (0,0,0,0), (6,6,-3,6)] -> n 10, flip 4/5, delta -1/5, equiv 9/10 (Rational{BigInt}); empty -> nothing; malformed -> PROBE",
      a.n == 10 && a.flip_q == Q(4, 5) && a.delta_q == Q(-1, 5) && a.equiv_q == Q(9, 10) && a.flip_q isa Q &&
      a0.n == 0 && a0.flip_q === nothing && caught(() -> aggregate_mem_probe([(2, 3, 0, 0)]), "PROBE") &&
      caught(() -> aggregate_mem_probe([(3, 1, 2, 0)]), "PROBE"))
    # the dark-pursuit diagnostics helpers (pure functions)
    c0 = (5, 7)
    t("diagnostics helpers: axis_rel in -11..12 (E/W/S/N signs, torus wrap +12 / -11), dir_match_h (unique argmax == d_k and >= 256)",
      K.axis_rel(SC.site(6, 7), c0, 1) == 1 && K.axis_rel(SC.site(6, 7), c0, 2) == -1 && K.axis_rel(SC.site(5, 9), c0, 3) == 2 &&
      K.axis_rel(SC.site(5, 9), c0, 4) == -2 && K.axis_rel(SC.site(17, 7), c0, 1) == 12 && K.axis_rel(SC.site(18, 7), c0, 1) == -11 &&
      K.axis_rel(SC.site(5, 7), c0, 4) == 0 &&
      dir_match_h((Int16(300), Int16(0), Int16(0), Int16(0)), 1) && !dir_match_h((Int16(255), Int16(0), Int16(0), Int16(0)), 1) &&
      !dir_match_h((Int16(300), Int16(300), Int16(0), Int16(0)), 1) && !dir_match_h((Int16(300), Int16(400), Int16(0), Int16(0)), 1) &&
      dir_match_h((Int16(-5), Int16(0), Int16(0), Int16(256)), 4))
end

# ================================================================ REF_MEM_S4_CUE: 2-axis antisymmetry, boundary, main component (§1 P2)
hst(a...) = Tuple(Int16.(a))::HState
# State trajectory of W from H0 over (vision, s_intero) heads (pure function, no episode).
function h_series(W, seq)
    h = K.H0; out = HState[]
    for (v, si) in seq; _, h = eval_lin90_s4(W, (v..., si), h); push!(out, h); end
    return out
end
spore_at(st) = SC.SporeRec(st, (1, 1, 1), ((0, 0), (0, 1), (1, 0)), (0.5, 0.5, 0.5), 1, 0.25)
# A synthetic MemResult on a CueEnv (pure eval_lin90_s4 rollout, no World, no episode): light heads see vis_fn(s, d), d the head's
# trial direction (d_1 for s < 40); s_intero si_fn(s); head records heads_fn(s); spores (records only) at the given steps.
function synth_cue(W, e, vis_fn; steps = SC.T_GEN, si_fn = s -> 1, heads_fn = s -> (0, false, false, false), spores = Int[])
    vis = NTuple{4,Int}[]; hin = HState[]; hcur = HState[]; ctl = NTuple{5,Int}[]; vel = NTuple{2,Int}[]; itr = Int[]; h = K.H0
    for s in 0:steps-1
        v = light_at_fade(s) == 1 ? vis_fn(s, trial_dir_at(e, s)) : (0, 0, 0, 0); si = si_fn(s)
        c, hn = eval_lin90_s4(W, (v..., si), h)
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

function cue_ref_tests(t)
    R = REF_MEM_S4_CUE; ins = all_inputs(); H0 = K.H0
    # (1) multi-direction simultaneous ON from H0, one step
    one(v) = eval_lin90_s4(R, (v..., 0), H0)[2]
    m5 = [one(onehot(1)), one(onehot(1, 4)), one(onehot(1, 2)), one(onehot(1, 2, 4)), one(onehot(1, 2, 3, 4))]
    say("  from H0 one step: E $(Int.(m5[1])), E+N $(Int.(m5[2])), E+W $(Int.(m5[3])), E+W+N $(Int.(m5[4])), E+W+S+N $(Int.(m5[5]))")
    t("multi-direction ON from H0 (1 step): E -> (+192,-192,0,0), E+N -> (+192,-192,-192,+192), E+W -> 0, E+W+N -> (0,0,-192,+192), E+W+S+N -> 0; all 32 inputs: h' == 192 (s_E - s_W, s_W - s_E, s_S - s_N, s_N - s_S)",
      m5 == [hst(192, -192, 0, 0), hst(192, -192, -192, 192), hst(0, 0, 0, 0), hst(0, 0, -192, 192), hst(0, 0, 0, 0)] &&
      all(eval_lin90_s4(R, x, H0)[2] == hst(192 * (x[1] - x[2]), 192 * (x[2] - x[1]), 192 * (x[3] - x[4]), 192 * (x[4] - x[3])) for x in ins))
    t("opp_dir / perp_dirs: E<->W, S<->N; E/W -> (S, N), S/N -> (E, W); 0 / 5 -> DIR",
      [KC.opp_dir(d) for d in 1:4] == [2, 1, 4, 3] && [KC.perp_dirs(d) for d in 1:4] == [(3, 4), (3, 4), (1, 2), (1, 2)] &&
      caught(() -> KC.opp_dir(0), "DIR") && caught(() -> KC.perp_dirs(5), "DIR"))
    # (2) the dark hungry boundary on the real command path
    others = (0, 255, -255, 256, -256, 1024, -1024)
    okb = true; nb = 0
    for d in 1:4, hd in (248, 249, 255, 256), ho in (0, -hd), a in others, b in others
        hv = zeros(Int, 4); hv[d] = hd; hv[KC.opp_dir(d)] = ho; (p1, p2) = KC.perp_dirs(d); hv[p1] = a; hv[p2] = b
        h = Tuple(Int16.(hv))::HState
        for W in (R, KC.REF_MEM_S4_ORTH0, REF_MEM_S4_CUE3)
            c1 = eval_lin90_s4(W, (0, 0, 0, 0, 1), h); c1r = eval_lin90_s4_ref(W, (0, 0, 0, 0, 1), h)
            c0 = eval_lin90_s4(W, (0, 0, 0, 0, 0), h)
            u = lin90_u_s4(W, (0, 0, 0, 0, 1), h)
            okb &= c1 == c1r && c1[1][d] == Int(hd >= 256) && u[d] == -8192 + 32 * hd && c0[1][d] == 0; nb += 1
        end
    end
    t("dark hungry boundary on eval_lin90_s4 and eval_lin90_s4_ref ($nb cases: d = 1..4, h_d in {248, 249, 255, 256}, h_opp in {0, -h_d}, orthogonal pairs from {0, +-255, +-256, +-1024}, CUE and ORTH0): u_d == -8192 + 32 h_d; ctl_d == 0 for 248/249/255, 1 for 256; sated 0 (CUE, ORTH0 and CUE2)",
      okb && K.DIR_MATCH_MIN_H == 256)
    # (3) the 2 evaluation paths bit for bit over negative u and +-1024 saturation
    hv = (-1024, -1023, -700, -513, -257, -255, -129, -1, 0, 1, 129, 255, 256, 700, 1023, 1024)
    st = [Tuple(Int16.((a, b, c, d)))::HState for a in hv for b in hv[1:3:end] for c in hv for d in hv[2:3:end]]
    nneg = 0; nsat = 0; okp = true
    for x in ins, h in st
        a = eval_lin90_s4(R, x, h); okp &= a == eval_lin90_s4_ref(R, x, h) && eval_lin90_s4(REF_MEM_S4_CUE3, x, h) == eval_lin90_s4_ref(REF_MEM_S4_CUE3, x, h)
        u = lin90_u_s4(R, x, h)
        for r in 6:9
            (u[r] < 0 && u[r] % 256 != 0) && (nneg += 1)
            abs(div(u[r], 256)) > 1024 && (nsat += 1)
        end
    end
    t("eval_lin90_s4 == eval_lin90_s4_ref bit for bit on $(32 * length(st)) evaluations (CUE and CUE2) incl. $nneg state rows with negative non-multiple-of-256 u and $nsat beyond +-1024 (clamped); H0 == (0,0,0,0)",
      okp && nneg > 0 && nsat > 0 && H0 === hst(0, 0, 0, 0))
    # (4) E_mem' 2-axis independence and orthogonal saturation
    EN = onehot(1, 4); WN = onehot(2, 4); Wo = onehot(2)
    seq = [[(EN, 0) for _ in 1:10]; [(WN, 0) for _ in 1:12]; [(Wo, 0) for _ in 1:12]]
    hs = h_series(R, seq)
    xs(hh) = [(h[1], h[2]) for h in hh]; ys(hh) = [(h[3], h[4]) for h in hh]
    ymod = [(v[1] == 1 ? onehot(1, 3) : v[2] == 1 && v[4] == 1 ? onehot(2) : onehot(2, 3), si) for (v, si) in seq]
    xmod = [(v[4] == 1 ? onehot(4) : onehot(1), si) for (v, si) in seq]
    say("  E_mem' orth saturation [E+N x10, W+N x12, W x12]: h at 6 $(Int.(hs[6])), at 22 $(Int.(hs[22])), at 34 $(Int.(hs[34]))")
    pa = probe_mem_history_axes(R, seq, 1)
    say("  probe_mem_history_axes(CUE, seq, 1): bias $(pa.bias), y $(pa.x.y), swapX $(pa.x.y_swap), swapY $(pa.y.y_swap)")
    t("E_mem' 2-axis: E+N x6 saturates both axes (+1024,-1024,-1024,+1024); (i) h_W === -h_E and h_N === -h_S on all 34 steps; (ii) Y inputs changed -> X series identical, X inputs changed -> Y series identical; (iii) probe x and y: flip 1, dir +1, equiv 1",
      hs[6] == hst(1024, -1024, -1024, 1024) && hs[5] != hs[6] && hs[10] == hs[6] && all(KC.is_antisym_h, hs) &&
      xs(h_series(R, ymod)) == xs(hs) && ys(h_series(R, xmod)) == ys(hs) && ys(h_series(R, ymod)) != ys(hs) && xs(h_series(R, xmod)) != xs(hs) &&
      pa.x.included && pa.y.included && pa.x.flip == 1 && pa.y.flip == 1 && pa.x.dir == 1 && pa.y.dir == 1 && pa.x.equiv == 1 && pa.y.equiv == 1)
    # (5) assert_antisym_trajectory! on synthetic cue runs (no episode)
    e = make_env_p22_fade(KEY, 3)
    rpar = synth_cue(R, e, (s, dk) -> s < T_START ? ZV : onehot(dk))
    rdual = synth_cue(R, e, (s, dk) -> onehot(dk, KC.perp_dirs(dk)[1]))
    rcut = synth_cue(R, e, (s, dk) -> onehot(dk); steps = 500)
    t("assert_antisym_trajectory!: synthetic CUE runs (1000 / 500 heads) pass; one component of h_cur or h_in edited -> ANTISYM",
      KC.assert_antisym_trajectory!(rpar) && KC.assert_antisym_trajectory!(rdual) && KC.assert_antisym_trajectory!(rcut) &&
      caught(() -> KC.assert_antisym_trajectory!(with_h(rpar, :h_cur, 517, (rpar.h_cur[518][1], rpar.h_cur[518][2] + Int16(1), rpar.h_cur[518][3], rpar.h_cur[518][4]))), "ANTISYM") &&
      caught(() -> KC.assert_antisym_trajectory!(with_h(rpar, :h_in, 0, hst(0, 0, 1, 0))), "ANTISYM"))
    # (5b) REF_MEM_S4_CUE3: 2-axis antisymmetry / independence on the same sequence, synthetic runs, probe flips
    R2 = REF_MEM_S4_CUE3; hs2 = h_series(R2, seq)
    pa2 = probe_mem_history_axes(R2, seq, 1)
    r2par = synth_cue(R2, e, (s, dk) -> s < T_START ? ZV : onehot(dk)); r2dual = synth_cue(R2, e, (s, dk) -> onehot(dk, KC.perp_dirs(dk)[1]))
    say("  REF_MEM_S4_CUE3 [E+N x10, W+N x12, W x12]: h at 5 $(Int.(hs2[5])), at 22 $(Int.(hs2[22])), at 34 $(Int.(hs2[34]))")
    t("REF_MEM_S4_CUE3 2-axis: from H0 one step == 224 (s_E - s_W, s_W - s_E, s_S - s_N, s_N - s_S) on 32 inputs; E+N x5 saturates (+1024,-1024,-1024,+1024); h_W === -h_E, h_N === -h_S on all 34 steps; Y inputs changed -> X series identical and vice versa; probe x / y flip 1 dir +1 equiv 1; synthetic CUE2 runs pass assert_antisym_trajectory!, an edited h_cur -> ANTISYM",
      all(eval_lin90_s4(R2, x, H0)[2] == hst(224 * (x[1] - x[2]), 224 * (x[2] - x[1]), 224 * (x[3] - x[4]), 224 * (x[4] - x[3])) for x in ins) &&
      hs2[5] == hst(1024, -1024, -1024, 1024) && hs2[4] != hs2[5] && all(KC.is_antisym_h, hs2) &&
      xs(h_series(R2, ymod)) == xs(hs2) && ys(h_series(R2, xmod)) == ys(hs2) &&
      pa2.x.flip == 1 && pa2.y.flip == 1 && pa2.x.dir == 1 && pa2.y.dir == 1 && pa2.x.equiv == 1 && pa2.y.equiv == 1 &&
      KC.assert_antisym_trajectory!(r2par) && KC.assert_antisym_trajectory!(r2dual) &&
      caught(() -> KC.assert_antisym_trajectory!(with_h(r2par, :h_cur, 517, (r2par.h_cur[518][1], r2par.h_cur[518][2] + Int16(1), r2par.h_cur[518][3], r2par.h_cur[518][4]))), "ANTISYM"))
    # (6) the main component of the reference engine == the frozen C3.find_main_component; the head record
    okm = true; nmc = 0
    for k in 1:200
        w = C3.make_world_p22()
        for i in 1:SC.NS
            (SC.derive_u32("S96-0e-unit:comp_pattern", KEY, k, i) % 8) < (k % 5 + 1) && (w.C[i] = 0x01)
        end
        a = C3.find_main_component(w)[1]; b = ref_main_comp(w); okm &= a == b; nmc += length(a)
    end
    w0 = C3.make_world_p22()
    sk = trial_start(1); tc = collect(e.target_sites[1]); cc = collect(e.cue_sites[1]); pc = collect(e.prev_sites[1])
    hr = head_rec_fade
    t("ref_main_comp (coordinate BFS) == C3.find_main_component (sorted sites, largest, ties to the smaller minimum) on 200 synthetic C patterns ($nmc sites); empty -> []; head_rec: s < 40 all false, trial 1 prev / cue / target overlaps and anchor == min site",
      okm && isempty(ref_main_comp(w0)) && isempty(C3.find_main_component(w0)[1]) &&
      hr(e, 10, pc) == (minimum(pc), false, false, false) && hr(e, sk, pc) == (minimum(pc), true, false, false) &&
      hr(e, sk + 3, cc) == (minimum(cc), false, true, false) && hr(e, sk + 20, tc) == (minimum(tc), false, false, true) &&
      hr(e, sk + 20, Int[]) == (0, false, false, false) && hr(e, sk + 20, [tc[9]]) == (tc[9], false, false, true))
end

# The S96-0g per-trial diagnostics (s96_0g_core.jl h3) on synthetic MemResults over the CueFadeEnv (pure eval_lin90_s4 rollouts,
# no World, no episode).
function fade_diag_tests(t)
    R = REF_MEM_S4_CUE3; e = make_env_p22_fade(KEY, 3); D = e.trial_dirs; tb = s4_table_cue3()
    rel(s) = s - trial_start(trial_of(s))
    hA(s) = (k = trial_of(s); k == 0 ? (0, false, false, false) :
             ((rel(s) >= 30 ? SC.site(step_mod(e.p_target[k], D[k], 1)...) : SC.site(e.p_target[k]...)), rel(s) == 0, 3 <= rel(s) < 8, rel(s) >= 18))
    siA(s) = trial_of(s) >= 1 && 20 <= rel(s) < 40 ? 0 : 1
    par = (s, dk) -> s < T_START ? ZV : onehot(dk)
    sps = [30, 49, 60, 100, 160, 161, 999]
    ra = synth_cue(R, e, par; si_fn = siA, heads_fn = hA, spores = sps); ca = fade_trial_diag(ra, e)
    cnt(r, k, a, b, f) = (sk = trial_start(k); count(s -> f(r, s, D[k]), sk+a:sk+b))
    mv(r, s, d) = r.h_in[s+1][d] >= 256 && r.vel_cmd[s+1] != (0, 0); hg(r, s, d) = r.h_in[s+1][d] >= 256
    say("  synthetic par-only (key $KEY, g 3, dirs $(join(SC.DIR_NAMES[d] for d in D))): redepartures $(join([x.redeparture_count_while_h_ge_256 for x in ca.trials], "/")), early_redepart_before_96 $(join([x.early_redepart_before_96 for x in ca.trials], "/")), post_arrival_h_ge_256 $(join([x.post_arrival_h_ge_256_steps for x in ca.trials], "/")), dark96 / dark112 |h| $(ca.max_dark96_h_abs) / $(ca.max_dark112_h_abs), harvest $(join([x.dark_harvest_spores for x in ca.trials], "/"))")
    t("fade_trial_diag (synthetic par-only, heads: prev at +0, cue +3..+7, target from +18 with anchor +1 along d_k from +30, s_intero 0 on +20..+39, spores at 30/49/60/100/160/161/999): all 8 reached, on_prev, sk_opp_on 0, vis_par 8/0, net 8, one-sided 8, both_on 0, cue_start_delay 0, early_both 0, p_cue +3, h_end[d_k] 1024 dir_match 8/8, dark arrival +10, intero lag 2, overshoot 1, redepartures == an independent scan (+21..+119) == 35, early_redepart_before_96 == scan (+19..+103) == 36, post_arrival_h_ge_256 == scan (+19..+119) == 56, harvest 3/0/0/0/0/0/0/1, off_phase_survived 8/8, dark_end_h_dk 91 == decay(112), |h| @96 134 / @112 91 (the bounds)",
      ca.n_reached == 8 && ca.n_dir_match == 8 && ca.n_on_prev == 8 && ca.n_dir_match_given_on_prev == 8 && ca.n_dark_target_arrivals == 8 &&
      all(x -> x.reached && x.on_prev_at_start && !x.sk_opp_on && x.vis_par_pos == 8 && x.vis_par_neg == 0 && x.net_par == 8 &&
               x.one_sided_pos_count == 8 && x.both_on_count == 0 && x.cue_start_delay == 0 && x.early_both_on_0_3 == 0 && x.p_cue_arrival_rel == 3 &&
               x.h_end[x.d_k] == 1024 && x.dir_match && x.dark_target_arrival_rel == 10 && x.dark_target_arrived && x.s_intero_lag_after_entry == 2 &&
               x.dark_target_overshoot_cells == 1 && x.redeparture_count_while_h_ge_256 == cnt(ra, x.k, 21, 119, mv) == 35 &&
               x.early_redepart_before_96 == cnt(ra, x.k, 19, 103, mv) == 36 && x.post_arrival_h_ge_256_steps == cnt(ra, x.k, 19, 119, hg) == 56 &&
               x.off_phase_survived && x.dark_end_h_dk == tb.dec[112] == 91 && x.dark_end_h_dk == ra.h_cur[trial_start(x.k)+T_TRIAL][x.d_k] &&
               x.dark96_h_abs_max == 134 == tb.dec[96] && x.dark112_h_abs_max == 91, ca.trials) &&
      [x.d_k for x in ca.trials] == collect(D) && [x.dark_harvest_spores for x in ca.trials] == [3, 0, 0, 0, 0, 0, 0, 1] &&
      ca.total_redepartures == 8 * 35 && ca.total_early_redepart_before_96 == 8 * 36 && ca.n_off_phase_survived == 8 && ca.max_dark_end_h_dk == 91 &&
      ca.max_dark96_h_abs == DARK96_BOUND && ca.max_dark112_h_abs == DARK112_BOUND)
    g1 = ca.trial1; g2 = ca.trial2_8
    t("trial_group_summary: trial 1 (no prior OFF) vs trials 2..8 (a prior OFF) on the par-only run: ks [1] / [2..8], reached 1 / 7, dir_match 1 / 7, arrivals 1 / 7, sk_opp_on 0 / 0, both_on 0 / 0, cue_start_delay 0 in 1 / 7, p_cue arrived 1 / 7, OFF survived 1 / 7, early redepart 36 / 252, harvest 3 / 1, dark_end 91 / 91",
      g1.ks == [1] && g2.ks == collect(2:8) && (g1.n_reached, g2.n_reached) == (1, 7) && (g1.n_dir_match, g2.n_dir_match) == (1, 7) &&
      (g1.n_dark_target_arrivals, g2.n_dark_target_arrivals) == (1, 7) && (g1.n_sk_opp_on, g2.n_sk_opp_on) == (0, 0) &&
      (g1.total_both_on, g2.total_both_on) == (0, 0) && (g1.n_cue_start_delay_0, g2.n_cue_start_delay_0) == (1, 7) &&
      (g1.n_p_cue_arrived, g2.n_p_cue_arrived) == (1, 7) && (g1.n_off_phase_survived, g2.n_off_phase_survived) == (1, 7) &&
      (g1.total_early_redepart_before_96, g2.total_early_redepart_before_96) == (36, 252) &&
      (g1.total_redepartures, g2.total_redepartures) == (35, 245) && (g1.total_post_arrival_h_ge_256_steps, g2.total_post_arrival_h_ge_256_steps) == (56, 392) &&
      (g1.total_dark_harvest_spores, g2.total_dark_harvest_spores) == (3, 1) && g1.max_dark_end_h_dk == g2.max_dark_end_h_dk == 91)
    rmix = synth_cue(R, e, (s, dk) -> s < T_START ? ZV : rel(s) < 4 ? onehot(dk, KC.opp_dir(dk)) : onehot(dk)); cm = fade_trial_diag(rmix, e)
    rneg = synth_cue(R, e, (s, dk) -> s < T_START ? ZV : onehot(KC.opp_dir(dk))); cn = fade_trial_diag(rneg, e)
    rsi = synth_cue(R, e, par; heads_fn = hA); cs = fade_trial_diag(rsi, e)
    t("fade_trial_diag: both d_k and opp on +0..+3 -> sk_opp_on 8/8 (trial 1: 1, trials 2..8: 7), vis_par 8/4, net 4, one-sided 4, both_on 4, early_both 4, cue_start_delay 4; opposite-only -> sk_opp_on, net -8, cue_start_delay -1, dir_match 0/8, no overlaps (p_cue -1, arrival -1, lag -1, overshoot -1, redepartures / early / post-arrival 0, arrivals 0); arrival with s_intero never 0 -> lag -1, redepartures 0, early_redepart_before_96 == post_arrival == 56 (+19..+74)",
      all(x -> x.sk_opp_on && x.vis_par_pos == 8 && x.vis_par_neg == 4 && x.net_par == 4 && x.one_sided_pos_count == 4 && x.both_on_count == 4 &&
               x.early_both_on_0_3 == 4 && x.cue_start_delay == 4, cm.trials) && cm.trial1.n_sk_opp_on == 1 && cm.trial2_8.n_sk_opp_on == 7 &&
      cm.trial2_8.total_both_on == 28 &&
      all(x -> x.sk_opp_on && x.net_par == -8 && x.cue_start_delay == -1 && !x.dir_match && !x.on_prev_at_start && x.p_cue_arrival_rel == -1 &&
               x.dark_target_arrival_rel == -1 && !x.dark_target_arrived && x.s_intero_lag_after_entry == -1 && x.dark_target_overshoot_cells == -1 &&
               x.redeparture_count_while_h_ge_256 == 0 && x.early_redepart_before_96 == 0 && x.post_arrival_h_ge_256_steps == 0 &&
               x.dark_harvest_spores == 0, cn.trials) &&
      cn.n_dir_match == 0 && cn.n_dark_target_arrivals == 0 && cn.total_redepartures == 0 && cn.total_early_redepart_before_96 == 0 &&
      all(x -> x.dark_target_arrival_rel == 10 && x.s_intero_lag_after_entry == -1 && x.redeparture_count_while_h_ge_256 == 0 &&
               x.early_redepart_before_96 == cnt(rsi, x.k, 19, 103, mv) == 56 && x.post_arrival_h_ge_256_steps == 56, cs.trials))
    rcut = synth_cue(R, e, par; si_fn = siA, heads_fn = hA, steps = 500); cc = fade_trial_diag(rcut, e)
    r40 = synth_cue(R, e, par; steps = 40); c40 = fade_trial_diag(r40, e)
    t("fade_trial_diag on cut runs: 500 heads -> trials 1..4 reached (trial 4 dark heads 408..499: arrival +10, OFF not survived, @96 / @112 / dark_end nothing), 5..8 every field nothing, max_dark_end_h_dk 91 and OFF survived 3 over trials 1..3; 40 heads -> 0 reached, maxima nothing; a run without head records / with 999 records -> DIAG",
      [x.reached for x in cc.trials] == [true, true, true, true, false, false, false, false] && cc.trials[4].dark_end_h_dk === nothing &&
      cc.trials[4].dark_target_arrival_rel == 10 && !cc.trials[4].off_phase_survived && cc.trials[4].dark96_h_abs_max === nothing &&
      cc.trials[4].dark112_h_abs_max === nothing && cc.trials[3].off_phase_survived &&
      all(x -> all(f -> getfield(x, f) === nothing, KG.TRIAL_FIELDS_FADE), cc.trials[5:8]) &&
      cc.n_reached == 4 && cc.max_dark_end_h_dk == 91 && cc.n_off_phase_survived == 3 && cc.trial2_8.n_reached == 3 &&
      c40.n_reached == 0 && c40.max_dark_end_h_dk === nothing && c40.max_dark96_h_abs === nothing && c40.total_redepartures == 0 &&
      c40.trial1.n_reached == 0 &&
      caught(() -> fade_trial_diag(MemResult(ra.ep, ra.ms, ra.vel_cmd, ra.vis_obs, ra.intero, ra.h_in, ra.h_cur, ra.ctl, 0, nothing), e), "DIAG") &&
      caught(() -> fade_trial_diag(MemResult(ra.ep, ra.ms, ra.vel_cmd, ra.vis_obs, ra.intero, ra.h_in, ra.h_cur, ra.ctl, 0, (heads = ra.diag.heads[1:999],)), e), "DIAG"))
    withsp(r, v, n) = MemResult(SC.EpResult("SYNTH", n, v, 0, r.ep.vis_rec[1:n], 0.0, SC.Metrics(), "", 0), r.ms, r.vel_cmd[1:n],
                                r.vis_obs[1:n], r.intero[1:n], r.h_in[1:n], r.h_cur[1:n], r.ctl[1:n], 0, nothing)
    t("wzero_survival_info: no spore -> (1000, 0, -1); spores at 137 and 512 in a run of 731 heads -> (731, 2, 137)",
      KD.wzero_survival_info(rneg) == (steps = 1000, spores = 0, first_spore_step = -1) &&
      KD.wzero_survival_info(withsp(rneg, [spore_at(137), spore_at(512)], 731)) == (steps = 731, spores = 2, first_spore_step = 137))
end

# The full-delay first-hungry-step E_mem' over the 112 dark steps (S960gCore h2; S960fCore.probe_mem_history_axes_hungry unchanged)
# on hand histories and synthetic MemResults over the CueFadeEnv (pure eval_lin90_s4 rollouts, no World, no episode).
function hungry_probe_tests(t)
    R = REF_MEM_S4_CUE3; e = make_env_p22_fade(KEY, 3); D = e.trial_dirs; tb = s4_table_cue3(); H0 = K.H0
    E = (1, 0, 0, 0); EN = onehot(1, 4); Z = ZV
    rel(s) = s - trial_start(trial_of(s))
    hE(dl) = dl == 0 ? 1024 : tb.dec[dl]                 # h_d at s_h after a saturating 8-step cue and dl sated dark steps
    # (1) the accepted history lengths 1..119 (8 + delta, delta 0..111), mode, s_intero
    h119 = [[(E, 1) for _ in 1:T_CUE]; [(Z, 0) for _ in 1:T_DARK-1]]
    t("probe_mem_history_axes_hungry (S960fCore, unchanged): history lengths 1 and 119 (= 8 + 111) accepted (:live and :reset), 0 and 120 -> PROBE; mem_mode :yoked -> PROBE; s_intero 2 / -1 -> PROBE",
      length(h119) == 119 &&
      all(mm -> (probe_mem_history_axes_hungry(R, [(E, 0)], 1; mem_mode = mm); probe_mem_history_axes_hungry(R, h119, 1; mem_mode = mm); true), (:live, :reset)) &&
      caught(() -> probe_mem_history_axes_hungry(R, Tuple{NTuple{4,Int},Int}[], 1), "PROBE") &&
      caught(() -> probe_mem_history_axes_hungry(R, [h119; [(Z, 0)]], 1), "PROBE") &&
      caught(() -> probe_mem_history_axes_hungry(R, [(E, 0)], 1; mem_mode = :yoked), "PROBE") &&
      caught(() -> probe_mem_history_axes_hungry(R, [(E, 0)], 2), "PROBE") && caught(() -> probe_mem_history_axes_hungry(R, [(E, 0)], -1), "PROBE"))
    # (2) hand histories: an 8-step cue then delta sated dark steps, evaluated hungry at s_h (delta 95 = the last FEED, 96 = the first OFF)
    hh(v, dl) = [[(v, 1) for _ in 1:T_CUE]; [(Z, 0) for _ in 1:dl]]
    dls = (0, 40, 95, 96, 111)
    pl = Dict(dl => probe_mem_history_axes_hungry(R, hh(E, dl), 1) for dl in dls)
    pz = Dict(dl => probe_mem_history_axes_hungry(R, hh(E, dl), 1; mem_mode = :reset) for dl in dls)
    p2 = Dict(dl => probe_mem_history_axes_hungry(R, hh(EN, dl), 1) for dl in dls)
    pb = K.probe_mem_history_axes(R, hh(E, 0), 1)
    say("  hand E x8 + delta sated, hungry at s_h: h_E(s_h) ", join(["d$dl $(Int(pl[dl].h_eval[1]))" for dl in dls], ", "))
    t("hand (:live): E x8 + delta in {0, 40} sated dark steps (h_E 1024 / $(hE(40)) >= 256) -> y (1,0), swapX (-1,0): x flip 1 dir +1 equiv 1, y excluded; delta in {95, 96, 111} (h_E $(hE(95)) / $(hE(96)) / $(hE(111)) < 256: memory below the pursuit threshold, the table's hold 66) -> y = y_swap = (0,0), flip 0, dir 0; h_eval == (h, -h, 0, 0), h = 1024 / the decay table; E+N x8 -> both axes flip 1 for delta 0 / 40; delta 0 == S960bCore.probe_mem_history_axes; the 48-step history (delta 40) -> S960bCore PROBE (> 40)",
      all(dl -> pl[dl].h_eval == hst(hE(dl), -hE(dl), 0, 0) && pl[dl].bias == (8, 0) && !pl[dl].y.included, dls) &&
      all(dl -> pl[dl].vel == (1, 0) && pl[dl].x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 0), y_swap = (-1, 0)), (0, 40)) &&
      all(dl -> pl[dl].vel == (0, 0) && pl[dl].x == (included = true, flip = 0, dir = 0, equiv = 1, y = (0, 0), y_swap = (0, 0)), (95, 96, 111)) &&
      all(dl -> p2[dl].x.flip == 1 && p2[dl].y.flip == 1 && p2[dl].x.dir == 1 && p2[dl].y.dir == 1 && p2[dl].vel == (1, -1), (0, 40)) &&
      pl[0].x == pb.x && pl[0].y == pb.y && caught(() -> K.probe_mem_history_axes(R, hh(E, 40), 1), "PROBE") &&
      hE(66) >= 256 > hE(67))
    t("hand (:reset, MEM_RESET): every delta in {0, 40, 95, 96, 111} (delta 0 and the FEED / OFF boundary included) -> h_eval === H0, y == y_swap == (0,0), x flip 0 dir 0; E+N under :reset both axes flip 0, h_eval === H0",
      all(dl -> pz[dl].h_eval === H0 && pz[dl].vel == (0, 0) && pz[dl].x.flip == 0 && pz[dl].x.dir == 0 && pz[dl].x.y == pz[dl].x.y_swap == (0, 0) &&
                (q = probe_mem_history_axes_hungry(R, hh(EN, dl), 1; mem_mode = :reset); q.x.flip == 0 && q.y.flip == 0 && q.h_eval === H0), dls))
    # (3) a synthetic run with per-trial sated spans delta_k after the cue (trial 7 sated on the whole 112-step window -> not eligible)
    DS = [0, 40, 95, 96, 111, 30, 112, 7]
    siH(ds) = s -> (k = trial_of(s); k >= 1 && T_CUE <= rel(s) < T_CUE + ds[k] ? 0 : 1)
    par = (s, dk) -> s < T_START ? ZV : onehot(dk)
    rH = synth_cue(R, e, par; si_fn = siH(DS))
    sg = probe_segments_fade_hungry(rH); ql = probe_mem_run_fade_hungry(R, rH); qz = probe_mem_run_fade_hungry(R, rH; mem_mode = :reset)
    el = [1, 2, 3, 4, 5, 6, 8]; ph(dl) = dl < T_DARK_FEED ? :feed : :off
    say("  synthetic CUE3 par, sated spans $(DS): eligible k $([x.k for x in sg]), s_h $([x.s_h for x in sg]), phase $([x.first_hungry_phase for x in sg]); live x $(ql.x) y $(ql.y), n_live_match $(ql.n_live_match); reset x $(qz.x) y $(qz.y), n_live_match $(qz.n_live_match)")
    t("probe_segments_fade_hungry (h2): eligible windows k 1..6, 8 (k 7 sated on all 112 dark steps -> excluded); s0 = 48 + 120 (k - 1), s_h = s0 + delta_k (delta 111 = s_end s_k + 119 included), history == the observed (vis_obs, intero) on s_k..s_h - 1 (8 + delta_k), r.intero[s_h + 1] == 1 and 0 on s0..s_h - 1; first_hungry_phase :feed for delta 0 / 40 / 95 / 30 / 7, :off for 96 / 111",
      [x.k for x in sg] == el && all(x -> x.s0 == 48 + 120 * (x.k - 1) && x.s_k == x.s0 - T_CUE && x.delta == DS[x.k] && x.s_h == x.s0 + DS[x.k] &&
                                         length(x.hist) == T_CUE + DS[x.k] && x.hist == [(rH.vis_obs[u+1], rH.intero[u+1]) for u in x.s_k:x.s_h-1] &&
                                         x.si == 1 == rH.intero[x.s_h+1] && all(u -> rH.intero[u+1] == 0, x.s0:x.s_h-1) &&
                                         x.live_vel == rH.vel_cmd[x.s_h+1] && x.live_h_in == rH.h_in[x.s_h+1] && x.first_hungry_phase === ph(x.delta), sg) &&
      [x.first_hungry_phase for x in sg] == [:feed, :feed, :feed, :off, :off, :feed, :feed] && sg[5].s_h == trial_start(5) + T_TRIAL - 1)
    t("probe_mem_run_fade_hungry (:live): n_eligible 7 (n_feed 5, n_off 2), every window included on its axis (n 7, nequiv 7); the 4 windows with h_d >= 256 at s_h (delta 0 / 40 / 30 / 7) flip (nflip 4, dsum +4), the 3 with delta 95 / 96 / 111 do not; h_eval[d_k] == live h_in[d_k] == the decay table, n_live_match 7/7",
      ql.n_eligible == 7 && ql.n_feed == 5 && ql.n_off == 2 && ql.x[1] + ql.y[1] == 7 && ql.x[2] + ql.y[2] == 4 && ql.x[3] + ql.y[3] == 4 &&
      ql.x[4] + ql.y[4] == 7 && ql.x[1] == count(k -> D[k] in (1, 2), el) && ql.n_live_match == 7 &&
      all(w -> Int(w.h_eval[D[w.k]]) == Int(w.live_h_in[D[w.k]]) == hE(w.delta) && w.live_match &&
               (w.delta <= 66 ? (w.x.flip + w.y.flip == 1) : (w.x.flip + w.y.flip == 0)), ql.windows))
    t("probe_mem_run_fade_hungry (:reset): n_eligible 7, flip 0 and dsum 0 on both axes (delta 0 and both :off windows included), every h_eval === H0, replay vel (0,0) -> live_match only where the live command is (0,0) (delta 95 / 96 / 111: 3)",
      qz.n_eligible == 7 && qz.x[2] == qz.y[2] == 0 && qz.x[3] == qz.y[3] == 0 && qz.x[1] + qz.y[1] == 7 &&
      all(w -> w.h_eval === H0 && w.replay_vel == (0, 0) && w.live_match == (w.live_vel == (0, 0)), qz.windows) && qz.n_live_match == 3 &&
      any(w -> w.delta == 0, qz.windows) && count(w -> w.first_hungry_phase === :off, qz.windows) == 2)
    cd = fade_hungry_diag(R, rH, e); cz = fade_hungry_diag(R, rH, e; mem_mode = :reset)
    t("fade_hungry_diag: rows k 1..6, 8 with first_hungry_rel == delta_k, first_hungry_phase, h_at_first_hungry == Int(r.h_in[s_h + 1][d_k]) (live), replay_h_eval_dk == Int(h_eval[d_k]); n_feed 5 / n_off 2, max_first_hungry_rel 111, min live h == decay(111) = $(hE(111)); :reset -> replay_h_eval_dk all 0, live h unchanged",
      [x.k for x in cd.rows] == el && all(x -> x.first_hungry_rel == DS[x.k] && x.d_k == D[x.k] && x.first_hungry_phase === ph(DS[x.k]) &&
                                               x.h_at_first_hungry == Int(rH.h_in[x.s_h+1][D[x.k]]) && x.replay_h_eval_dk == hE(DS[x.k]) && x.live_match, cd.rows) &&
      cd.n_eligible == 7 && cd.n_live_match == 7 && cd.n_feed == 5 && cd.n_off == 2 && cd.max_first_hungry_rel == 111 &&
      cd.min_live_h_at_first_hungry == hE(111) &&
      [x.h_at_first_hungry for x in cz.rows] == [x.h_at_first_hungry for x in cd.rows] && all(x -> x.replay_h_eval_dk == 0, cz.rows) &&
      cz.min_replay_h_eval_dk == 0 && cz.n_live_match == 3)
    # (4) cut runs: the windows the run reached (trial 4: s0 408, delta 96 -> s_h 504)
    nel(n) = probe_mem_run_fade_hungry(R, synth_cue(R, e, par; si_fn = siH(DS), steps = n)).n_eligible
    t("cut runs: 505 heads -> 4 eligible (trial 4 s_h = 504 <= 504), 504 -> 3 (s_end 503 < s_h), 500 -> 3 (s0 408 in, sated to the end), 400 -> 3 (s0 > s_end); 40 heads -> 0 (diag maxima nothing)",
      nel(505) == 4 && nel(504) == 3 && nel(500) == 3 && nel(400) == 3 && nel(40) == 0 &&
      (c40 = fade_hungry_diag(R, synth_cue(R, e, par; steps = 40), e); c40.n_eligible == 0 && c40.max_first_hungry_rel === nothing &&
       c40.min_live_h_at_first_hungry === nothing && c40.n_feed == 0 && c40.n_off == 0))
    # (5) residual live state vs the H0 replay: a full cue of d* = d_2 in trial 1, then one d* step per trial (the aligned +91 residual)
    ds_ = D[2]
    rM = synth_cue(R, e, (s, dk) -> s < T_START ? ZV : trial_of(s) == 1 || rel(s) == 0 ? onehot(ds_) : ZV)
    qm = probe_mem_run_fade_hungry(R, rM); cm = fade_hungry_diag(R, rM, e); w2 = qm.windows[2]; vstar = ctl_to_vel((onehot(ds_)..., 0))
    say("  residual case (d* = $(SC.DIR_NAMES[ds_])): live h_in[d*] at s_h $([Int(w.live_h_in[ds_]) for w in qm.windows]); H0 replay $([Int(w.h_eval[ds_]) for w in qm.windows]); n_live_match $(qm.n_live_match)/$(qm.n_eligible)")
    t("live vs H0 replay (residual state, aligned +91 then 1 pulse = 313 = aligned_p91_1p_val): trial 1 live == replay (from H0), trial 2 live h_in[d*] $(Int(w2.live_h_in[ds_])) >= 256 commands $vstar while the H0 replay h $(Int(w2.h_eval[ds_])) < 256 gives (0,0) -> live_match false; n_live_match == count < n_eligible == 8; diag row 2 h_at_first_hungry (live) != replay_h_eval_dk",
      rM.h_cur[trial_start(2)+1][ds_] == tb.tab["aligned_p91_1p_val"] && rM.h_in[trial_start(2)+1][ds_] == 91 &&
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
    c0 = "experiments/s96_0f_p22_cue_hold/s96_0f_core.jl"; c1 = "experiments/s96_0e_p22_delayed_cue/port_mapping_contract_p22_delayed_cue.toml"
    t("verify_freeze (in memory, no file written): the exact 6 gs / 6 dev lines [predictions, s96_0g_core.jl, dev_check.jl, port_mapping_contract_p22_delayed_cue_fade.toml, species_aue_2d_p22_mem_s4_delayed_cue_fade.toml, D-S96-0g-CUE-FADE-HOLD.md] -> OK (comments / blank lines ignored); 7 lines (extra s96_0f_core.jl / the S96-0e mapping / a duplicate) / 5 lines (each of the 6 dropped) / a fade contract replaced by the S96-0e mapping / a duplicated path / a flipped sha / gs lines as dev / dev lines as gs / malformed -> FREEZE",
      length(vf(g, good)) == 6 && length(vf(d, fl(d))) == 6 && length(vf(g, "# c\n\n" * good)) == 6 &&
      okf(g, good * fl([c0])) && okf(g, good * fl([c1])) && okf(g, good * fl(g[1:1])) && all(i -> okf(g, fl(g[setdiff(1:6, i)])), 1:6) &&
      okf(g, fl([g[1:3]; c1; g[5:6]])) && okf(g, fl([g[1:5]; g[1]])) && okf(g, flip) &&
      okf(d, good) && okf(g, fl(d)) && okf(g, replace(good, "  " => " "; count = 1)) && length(g) == 6 == length(d) == N_FREEZE_LINES &&
      g[2:6] == d[2:6] && allunique(g) && allunique(d) && g[1] == "experiments/s96_0g_p22_cue_fade/gs_precheck_predictions.toml" &&
      d[1] == "experiments/s96_0g_p22_cue_fade/dev_predictions.toml" && g[2:6] == ["experiments/s96_0g_p22_cue_fade/s96_0g_core.jl",
      "experiments/s96_0g_p22_cue_fade/dev_check.jl", "experiments/s96_0g_p22_cue_fade/port_mapping_contract_p22_delayed_cue_fade.toml",
      "experiments/s96_0g_p22_cue_fade/species_aue_2d_p22_mem_s4_delayed_cue_fade.toml", "discussion/notes/D-S96-0g-CUE-FADE-HOLD.md"] &&
      count(q -> endswith(q, ".toml") && !endswith(q, "predictions.toml"), g) == 2)
end

function seed_guard_tests(t)
    unit_refused = [GS_SEED, 969994, 969995, 969996, 969997, 969998, DEV_SEEDS..., 960001, 969001, 969999, 0, 1, 12345]
    gs_refused = [969994, 969995, 969996, 969997, 969998, 960001, 960016, 960024, 969001, 969004, 969999, 969005, 969008, 957001, 956001, 959605, 959988, 959987, 959999, 959994, 1600, 2899, 969992]
    dev_refused = [969994, 969995, 969996, 969997, 969998, 960001, 969001, 969004, 969999, GS_SEED, 957001, 969009]
    t("seed guard: --mode unit refuses every seed (969993, 969994..969998, 969005..8, 960001, 0, ...); gs refuses all but 969993 (consumed S96-0 969001..4 / 969999, S96-0b 969998, S96-0c 969997, S96-0d 969996, S96-0e 969995, S96-0f 969994, eval 960001..24, dev reserve, earlier, main-series); dev refuses all but 969005..969008 (969993..969998 refused); the 10 consumed_s96_refused seeds refused by gs and dev",
      all(s -> caught(() -> guard_seed(s, :unit), "SEED-GUARD"), unit_refused) &&
      all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD"), gs_refused) &&
      all(s -> caught(() -> guard_seed(s, :dev), "SEED-GUARD"), dev_refused) &&
      guard_seed(GS_SEED, :gs) == GS_SEED == 969993 && all(s -> guard_seed(s, :dev) == s, DEV_SEEDS) && caught(() -> guard_seed(GS_SEED, :x), "SEED-GUARD") &&
      caught(() -> guard_seed(969994, :gs), "S96-0f GS seed") && caught(() -> guard_seed(969994, :dev), "S96-0f GS seed") &&
      caught(() -> guard_seed(969995, :gs), "S96-0e GS seed") && caught(() -> guard_seed(969996, :gs), "S96-0d GS seed") &&
      caught(() -> guard_seed(969997, :gs), "S96-0c GS seed") &&
      sort(CONSUMED_S96) == sort([969001, 969002, 969003, 969004, 969999, 969998, 969997, 969996, 969995, 969994]) && length(CONSUMED_S96) == 10 &&
      SEED_CHAIN == [969999, 969998, 969997, 969996, 969995, 969994, GS_SEED] && SEED_CHAIN[1:6] ⊆ CONSUMED_S96 && !(GS_SEED in CONSUMED_S96) &&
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
    mv = Any[stay...]; mv[3] = (0, 0, 0, 0, 0, 0, 0, 0, :rec, (status = :moved, comp = [1, 2])); fl = Bool[]
    t("find_witness_step: a witness at step 2 is found (move and spore), no check recorded",
      find_witness_step(ft, mv, 5, move_witness, "move") == 2 && find_witness_step(ft, mv, 5, spore_witness, "spore") == 2 && isempty(fl))
    hc = HState[hst(s % 7 + 1, -(s % 5), s % 1024, 3) for s in 0:SC.T_GEN-1]; da = falses(SC.T_GEN); da[500] = true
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
    say("-- 1. 25 unchanged files (S96-0f 24 + s96_0f_core.jl), 2 new fade contracts (fields and the S96-0e diff), 27 existing freezes (87), the 2 prediction files, Lean, tamper tests")
    pr = contract_tests(t)
    say("-- 2. P22-DELAYED-CUE-FADE: light_at_fade, feed_at_fade (FEED / OFF), the 8-trial 16-jump patch, CueFadeEnv, OFF zero supply, the 11 S96-0g tags, the phase-preserving self-yoked map (k 1..7)")
    schedule_tests(t)
    say("-- 3. CONT_LIN30_S4 (Lin90, Int16 q8): REF_MEM_S4_CUE / REF_MEM_S4_CUE2 untouched, REF_MEM_S4_CUE3 weights, exact integer table (53), dark-end bounds, action bounds, LISTED_NOMEM_18, evaluator agreement")
    lin90_tests(t, pr.gs)
    say("-- 4. mutate_lin90_s96g (independent action / memory 1-row, p = 1/4 each)")
    mutation_tests(t)
    say("-- 5. E_mem' history-swap probe (hand table for REF_MEM_S4_CUE, MEM_RESET exact 0) and the diagnostics helpers")
    probe_tests(t)
    say("-- 6. REF_MEM_S4_CUE / REF_MEM_S4_CUE3: multi-direction ON, dark boundary, 2-path bit equality, 2-axis E_mem', antisymmetry; main-component helpers")
    cue_ref_tests(t)
    say("-- 7. S96-0g diagnostics: fade_trial_diag (sk_opp_on, both_on_count, early_redepart_before_96, OFF survival, |h| @96 / @112), trial 1 vs 2..8, wzero_survival_info (synthetic, no episode)")
    fade_diag_tests(t)
    say("-- 8. S96-0g full-delay first-hungry-step E_mem' over 112 dark steps: probe_mem_history_axes_hungry, probe_segments_fade_hungry, probe_mem_run_fade_hungry, fade_hungry_diag, first_hungry_phase (synthetic, no episode)")
    hungry_probe_tests(t)
    say("-- 9. seed guard, strict 6-line freeze check (in memory), verdict guards")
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
    say("== S96-0g --mode unit (P22-DELAYED-CUE-FADE x reference policy REF_MEM_S4_CUE3 x full-delay first-hungry-step E_mem'; no episode, no seed), julia $(VERSION)")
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
    W = c[2]; mask = get(c[6], :mask_vision, true); env = base_env_fade(c[7])
    cx, cy = SC.torus_centroid(w); raw = SC.vision(w.A, cx, cy)
    vo = (c[4] === :off || (mask && light_at_fade(s) == 0)) ? (0, 0, 0, 0) : raw
    ctl, _ = eval_lin90_s4(W, (vo..., SC.intero(w)), h_in)
    SC.step!(w, [(i, SC.PATCH_AMT) for i in supply_sites_fade(c[7], s)], SC.NOCTL)    # OFF: zero supply (h1)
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

# ================================================================ --mode gs (once, after freeze-s96-0g-gs-precheck.txt)
nomem_name(b::Symbol) = "NOMEM_$(b)_C6"
hfmt(h) = h === nothing ? "-" : "(" * join(Int.(h), ",") * ")"
nfmt(x) = x === nothing ? "-" : string(x isa Bool ? Int(x) : x)
# The per-trial descriptive diagnostics (s96_0g_core.jl h3) of one run.
function show_cue(label, cd)
    for x in cd.trials
        x.reached || (say("  $label trial $(x.k) ($(SC.DIR_NAMES[x.d_k])): not reached"); continue)
        say("  $label trial $(x.k) ($(SC.DIR_NAMES[x.d_k])): on_prev $(Int(x.on_prev_at_start)) sk_opp_on $(Int(x.sk_opp_on)); light vis_par +$(x.vis_par_pos)/-$(x.vis_par_neg) net $(x.net_par) one_sided $(x.one_sided_pos_count) both_on $(x.both_on_count) cue_start_delay $(x.cue_start_delay) early_both_0_3 $(x.early_both_on_0_3) p_cue_arrival $(x.p_cue_arrival_rel) h_end $(hfmt(x.h_end)) dir_match $(Int(x.dir_match)); dark target arrival $(x.dark_target_arrival_rel) intero_lag $(x.s_intero_lag_after_entry) overshoot $(x.dark_target_overshoot_cells) redepart $(x.redeparture_count_while_h_ge_256) early_redepart_before_96 $(x.early_redepart_before_96) post_arrival_h_ge_256 $(x.post_arrival_h_ge_256_steps) harvest $(x.dark_harvest_spores) OFF survived $(Int(x.off_phase_survived)) |h|@96 $(nfmt(x.dark96_h_abs_max)) |h|@112 $(nfmt(x.dark112_h_abs_max)) dark_end_h_dk $(nfmt(x.dark_end_h_dk))")
    end
    say("  $label: reached $(cd.n_reached)/8, n_dir_match $(cd.n_dir_match), n_on_prev $(cd.n_on_prev), n_dir_match_given_on_prev $(cd.n_dir_match_given_on_prev), n_dark_target_arrivals $(cd.n_dark_target_arrivals), total_redepartures $(cd.total_redepartures), total_early_redepart_before_96 $(cd.total_early_redepart_before_96), OFF survived $(cd.n_off_phase_survived), max |h|@96 $(nfmt(cd.max_dark96_h_abs)) @112 $(nfmt(cd.max_dark112_h_abs)), max_dark_end_h_dk $(nfmt(cd.max_dark_end_h_dk))")
    for (nm, g) in (("trial 1 (no prior OFF)", cd.trial1), ("trials 2..8 (prior OFF)", cd.trial2_8))
        say("  $label $nm: reached $(g.n_reached), dir_match $(g.n_dir_match), dark arrivals $(g.n_dark_target_arrivals), sk_opp_on $(g.n_sk_opp_on), both_on $(g.total_both_on), cue_start_delay 0 in $(g.n_cue_start_delay_0), p_cue arrived $(g.n_p_cue_arrived), OFF survived $(g.n_off_phase_survived), early_redepart_before_96 $(g.total_early_redepart_before_96), redepart $(g.total_redepartures), post_arrival_h_ge_256 $(g.total_post_arrival_h_ge_256_steps), dark harvest $(g.total_dark_harvest_spores), max dark_end_h_dk $(nfmt(g.max_dark_end_h_dk))  (descriptive; confounded by the initial state)")
    end
end
# The per-window full-delay first-hungry-step E_mem' diagnostics (S960gCore h2) of one run.
function show_hungry(label, hd)
    for x in hd.rows
        say("  $label E_mem' trial $(x.k) ($(SC.DIR_NAMES[x.d_k])): s0 $(x.s0) s_h $(x.s_h) first_hungry_rel $(x.first_hungry_rel) first_hungry_phase $(x.first_hungry_phase) h_at_first_hungry (live r.h_in[s_h+1][d_k]) $(x.h_at_first_hungry) replay_h_eval_dk (H0 replay) $(x.replay_h_eval_dk) live_match $(Int(x.live_match))")
    end
    say("  $label: n_eligible_windows $(hd.n_eligible) (:feed $(hd.n_feed), :off $(hd.n_off); not eligible / not reached: k $(setdiff(1:N_TRIALS, [x.k for x in hd.rows]))), n_live_match $(hd.n_live_match)/$(hd.n_eligible), max_first_hungry_rel $(nfmt(hd.max_first_hungry_rel)), min live h_at_first_hungry $(nfmt(hd.min_live_h_at_first_hungry)), min replay_h_eval_dk $(nfmt(hd.min_replay_h_eval_dk))")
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
    say("== S96-0g GS (GS-INPLACE + GS-PRECHECK, P22-DELAYED-CUE-FADE x reference policy REF_MEM_S4_CUE3, synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    chk, t = new_checks()
    inplace = false; pre = false; gs_ok = false; hdm = nothing
    try
        say("-- 0. freeze-s96-0g-gs-precheck.txt ($N_FREEZE_LINES lines)")
        verify_freeze(FREEZE_GS, FREEZE_GS_REQUIRED)
        t("freeze-s96-0g-gs-precheck.txt: $N_FREEZE_LINES/$N_FREEZE_LINES sha256 OK, paths == the required $N_FREEZE_LINES", true)
        pr = unit_checks(t)
        G = pr.gs["precheck_gates"]
        seed = guard_seed(GS_SEED, :gs)
        say("-- 10. in-place vs deepcopy reference on seed $seed (all steps, World, move / spore records, h_in / h_next / raw vision, head records)")
        env = make_env_p22_fade(seed, 0); envn = make_env_p22(seed, 0)
        t("env: make_env_p22_fade($seed, 0) trial_dirs == trial_patch_dirs_s96g (S96-0g:patch_dir), centres == patch_centers_p22_fade, 16 jumps; P_cue / P_target / sites from P_{k-1}; supply () on exactly the 128 OFF steps",
          env.trial_dirs == trial_patch_dirs_s96g(seed, 0) && env.env.centers == patch_centers_p22_fade(env.trial_dirs) &&
          n_jumps(env.env.centers) == 16 && env.env.dirs == env.trial_dirs[1:4] &&
          all(env.env.centers[trial_start(k)+1] == env.p_cue[k] && env.env.centers[trial_start(k)+T_CUE+1] == env.p_target[k] for k in 1:8) &&
          [s for s in 0:999 if supply_sites_fade(env, s) == ()] == [s for s in 0:999 if feed_at_fade(s) == 0])
        say("  env (P22-DELAYED-CUE-FADE): trial_dirs $(join(SC.DIR_NAMES[d] for d in env.trial_dirs)); P_target $(join(env.p_target, " ")); donor trial_dirs $(join(SC.DIR_NAMES[d] for d in make_donor_env_p22_s96g(seed, 0).trial_dirs)); unmasked P22 dirs $(join(SC.DIR_NAMES[d] for d in envn.dirs))")
        buf = P22Buf()
        dn_i = build_self_mem_donor_s96g(seed, 0, REF_MEM_S4_CUE3, C8; buf = buf); dn_r = build_self_mem_donor_s96g(seed, 0, REF_MEM_S4_CUE3, C8)
        dz_i = build_self_mem_donor_s96g(seed, 0, W90_ZERO, C8; buf = buf); dz_r = build_self_mem_donor_s96g(seed, 0, W90_ZERO, C8)
        for (n, a, b) in (("SELF_MEM_DONOR (REF_MEM_S4_CUE3, C8)", dn_i, dn_r), ("SELF_MEM_DONOR (W90_ZERO, C8)", dz_i, dz_r))
            say(@sprintf("  %-34s restarts %d heads %4d spores %3d moves %3d  in-place == ref %s", n, a.restarts, length(a.h_rec),
                         nspores(a.res), a.res.ms.moves, a.h_rec == b.h_rec && result_eq(a.res, b.res)))
        end
        dead_after = falses(SC.T_GEN)
        dn_obs = run_p22_fade_episode!(buf, make_donor_env_p22_s96g(seed, 0), "SELF_MEM_DONOR", REF_MEM_S4_CUE3, C8, :live, :live; donor = true,
                                      obs = (s, w, args...) -> (dead_after[s+1] = all(==(0x00), w.C); nothing))
        rs_chain = result_eq(dn_obs, dn_i.res) && donor_chain_ok(dn_i.res.h_in, dn_i.res.h_cur, dead_after, dn_i.restarts)
        t("2 self-memory donors in-place == deepcopy (1000 heads); donor h_rec == its h_in; observed donor rerun == donor; h_in[s] == H0 on step 0 / restart steps, == h_next[s-1] on every other step, deaths == restarts ($(dn_i.restarts))",
          dn_i.h_rec == dn_r.h_rec && result_eq(dn_i.res, dn_r.res) && dz_i.h_rec == dz_r.h_rec && result_eq(dz_i.res, dz_r.res) &&
          dn_i.h_rec == dn_i.res.h_in && rs_chain && all(==(K.H0), dz_i.h_rec))
        hy = shifted_h_self_s96g(dn_i.h_rec, seed, 0, 1); ky = yoked_mem_k_s96g(seed, 0, 1)
        say("  MEM_YOKED_SELF: k = $ky, donor restarts $(dn_i.restarts), distinct h states fed $(length(unique(hy)))")
        Wm, im = mutate_lin90_s96g(REF_MEM_S4_CUE3, seed, 0, 1, 1; force_act = true, force_mem = true)
        say("  MUT1_C8: mutate_lin90_s96g(REF_MEM_S4_CUE3, $seed, 0, 1, 1; force both) rows $(im.o), $(im.r)")
        dg = (; collect_diag = true)
        reps = (:E, :brake, :NE, :intero_SW)
        tab = Dict(
            "REF_MEM_S4_CUE3_C8" => ("REF_MEM_S4_CUE3_C8", REF_MEM_S4_CUE3, C8, :live, :live, dg, env),
            "W90_ZERO_C8" => ("W90_ZERO_C8", W90_ZERO, C8, :live, :live, dg, env),
            "W90_ZERO_C6" => ("W90_ZERO_C6", W90_ZERO, C6, :live, :live, dg, env),
            "MEM_RESET_C8" => ("MEM_RESET_C8", REF_MEM_S4_CUE3, C8, :live, :reset, dg, env),
            "MEM_YOKED_SELF_C8" => ("MEM_YOKED_SELF_C8", REF_MEM_S4_CUE3, C8, :live, :yoked, (; h_yoked = hy, collect_diag = true), env),
            "OFF_C8" => ("OFF_C8", REF_MEM_S4_CUE3, C8, :off, :live, dg, env),
            "NOCTL_C4" => ("NOCTL_C4", W90_ZERO, C4, :live, :live, dg, env),
            "NOMASK_MEM_C8" => ("NOMASK_MEM_C8", REF_MEM_S4_CUE3, C8, :live, :live, (; mask_vision = false), envn),
            "NOMASK_REF_C6" => ("NOMASK_REF_C6", W_REF90, C6, :live, :live, (; mask_vision = false), envn),
            "MUT1_C8" => ("MUT1_C8", Wm, C8, :live, :live, dg, env))
        for b in reps; tab[nomem_name(b)] = (nomem_name(b), make_listed_nomem(b), C6, :live, :live, dg, env); end
        names = ["REF_MEM_S4_CUE3_C8", "W90_ZERO_C8", "W90_ZERO_C6", "MEM_RESET_C8", "MEM_YOKED_SELF_C8", "OFF_C8", "NOCTL_C4", "NOMASK_MEM_C8",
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
        rm = res["REF_MEM_S4_CUE3_C8"].ref; n = rm.ep.steps
        KC.assert_antisym_trajectory!(rm); KC.assert_antisym_trajectory!(res["REF_MEM_S4_CUE3_C8"].inpl)
        t("antisymmetry: h_W == -h_E and h_N == -h_S on every head (h_in and h_next, $n steps) of REF_MEM_S4_CUE3_C8 (:live), in-place and reference", true)
        t("occlusion: vis_obs == 0 on every dark head, == raw vision on every light head (REF_MEM_S4_CUE3_C8, MUT1_C8); NOMASK vis_obs == raw; OFF all 0",
          all(r -> all(s -> r.vis_obs[s+1] == (light_at_fade(s) == 0 ? (0, 0, 0, 0) : r.ep.vis_rec[s+1]), 0:r.ep.steps-1),
              (rm, res["MUT1_C8"].ref)) &&
          res["NOMASK_MEM_C8"].ref.vis_obs == res["NOMASK_MEM_C8"].ref.ep.vis_rec && all(==((0, 0, 0, 0)), res["OFF_C8"].ref.vis_obs))
        ndi = count(s -> light_at_fade(s) == 0 && rm.intero[s+1] == 1, 0:n-1)
        say("  REF_MEM_S4_CUE3_C8: dark heads with s_intero = 1: $ndi / $(count(s -> light_at_fade(s) == 0, 0:n-1)); dark heads with a non-zero command: $(count(s -> light_at_fade(s) == 0 && rm.vel_cmd[s+1] != (0, 0), 0:n-1))")
        t("s_intero is never masked (dark heads with s_intero = 1 exist: $ndi) and equals the engine-independent ref_intero (bit_eq)", ndi >= 1)
        okc = all(begin
                      r = res[nm].ref; W = tab[nm][2]
                      all(s -> (r.ctl[s+1], r.h_cur[s+1]) == eval_lin90_s4(W, (r.vis_obs[s+1]..., r.intero[s+1]), r.h_in[s+1]) &&
                               r.vel_cmd[s+1] == ctl_to_vel(r.ctl[s+1]), 0:r.ep.steps-1)
                  end for nm in names)
        t("every head: (ctl, h_next) == eval_lin90_s4(W, (vis_obs, s_intero), h_in) and vel_cmd == ctl_to_vel(ctl) ($(length(names)) conditions)", okc)
        t("memory modes: live h_in[s] == h_next[s-1] (h_0 = H0); MEM_RESET h_in all H0; MEM_YOKED_SELF h_in[s] == h_yoked[s] (== donor h_in[src(s)])",
          all(s -> rm.h_in[s+1] == (s == 0 ? K.H0 : rm.h_cur[s]), 0:n-1) && all(==(K.H0), res["MEM_RESET_C8"].ref.h_in) &&
          (ry = res["MEM_YOKED_SELF_C8"].ref; all(s -> ry.h_in[s+1] == hy[s+1] == dn_i.h_rec[yoked_mem_src_idx_fade(s, ky)+1], 0:ry.ep.steps-1)))
        t("REF_MEM_S4_CUE3 on its trajectory: vis_obs != 0 -> ctl_1..4 == vis_obs; vis_obs == 0 -> ctl_d == [s_intero == 1 and h_in_d >= 256]; brake 0",
          all(s -> begin
                  v = rm.vis_obs[s+1]; c = rm.ctl[s+1]; h = rm.h_in[s+1]
                  (c[1], c[2], c[3], c[4]) == (v != (0, 0, 0, 0) ? v : Tuple(Int(rm.intero[s+1] == 1 && h[d] >= 256) for d in 1:4)) && c[5] == 0
              end, 0:n-1))
        ri = res[nomem_name(:intero_SW)].ref; re = res[nomem_name(:E)].ref
        t("W90_ZERO_C8 / W90_ZERO_C6 / NOCTL_C4 / OFF_C8 never move; NOMEM_E commands (1,0) and NOMEM_intero_SW (-1,1) iff s_intero 1 on every dark head",
          all(res[x].ref.ms.moves == 0 for x in ("W90_ZERO_C8", "W90_ZERO_C6", "NOCTL_C4", "OFF_C8")) &&
          all(s -> re.vis_obs[s+1] != (0, 0, 0, 0) || re.vel_cmd[s+1] == (1, 0), 0:re.ep.steps-1) &&
          all(s -> ri.vis_obs[s+1] != (0, 0, 0, 0) || ri.vel_cmd[s+1] == (ri.intero[s+1] == 1 ? (-1, 1) : (0, 0)), 0:ri.ep.steps-1))
        s3 = run_p22_episode!(buf, envn, "S953_REF_C6", W_REF_TRACK_P22, C6, :live, :off); q = res["NOMASK_REF_C6"].ref
        t("the cue engine with embed(W_REF_TRACK_P22), n_cost 6, unmasked == the frozen S953Core.run_p22_episode! (spores, digest, vis, vel, moves)",
          q.ep.final_digest == s3.pr.ep.final_digest && length(q.ep.spores) == length(s3.pr.ep.spores) &&
          all(SC.same_rec(x, y) for (x, y) in zip(q.ep.spores, s3.pr.ep.spores)) && q.ep.vis_rec == s3.pr.ep.vis_rec &&
          q.vel_cmd == s3.vel_cmd && fields_eq(q.ms, s3.ms) && q.ep.max_cons_err === s3.pr.ep.max_cons_err)
        qm = res["NOMASK_MEM_C8"].ref
        b0m = K.run_p22_mem_episode!(buf, envn, "NOMASK_MEM_C8", REF_MEM_S4_CUE3, C8, :live, :live; mask_vision = false)
        t("unmasked: the cue engine == the frozen S960bCore.run_p22_mem_episode! on make_env_p22 (REF_MEM_S4_CUE3, n_cost 8; all fields)",
          result_eq(qm, b0m))
        cdm = fade_trial_diag(rm, env); cdr = fade_trial_diag(res["MEM_RESET_C8"].ref, env)
        hd = rm.diag.heads
        t("head records: one per step ($(length(hd)) == $n); s < 40 all false; trial overlaps only within the head's trial; fade_trial_diag light fields == hand counts on vis_obs / h_cur",
          length(hd) == n && all(s -> !hd[s+1][2] && !hd[s+1][3] && !hd[s+1][4], 0:min(n, T_START)-1) &&
          all(x -> !x.reached || (x.h_end == rm.h_cur[trial_start(x.k)+T_CUE] && x.vis_par_pos == count(s -> rm.vis_obs[s+1][x.d_k] == 1, trial_start(x.k):trial_start(x.k)+T_CUE-1) &&
                                  x.dir_match == dir_match_h(x.h_end, x.d_k)), cdm.trials) &&
          cdr.n_dir_match == 0)
        # (g5) OFF zero supply on the trajectories (the reference snaps: port.inflow after each step) and the dark-end bounds
        masked = [x for x in names if !startswith(x, "NOMASK")]
        offok(sn) = all(j -> feed_at_fade(sn[j][1]) == 1 || sn[j][5][2] === sn[j-1][5][2], 2:length(sn))
        snr = res["REF_MEM_S4_CUE3_C8"].snaps
        noff = count(j -> feed_at_fade(snr[j][1]) == 0, 2:length(snr)); nfed = count(j -> feed_at_fade(snr[j][1]) == 1 && snr[j][5][2] > snr[j-1][5][2], 2:length(snr))
        nmoff = count(x -> light_at_fade(x) == 0 && feed_at_fade(x) == 0 && rm.vel_cmd[x+1] != (0, 0), 0:n-1)
        say("  OFF zero supply: REF_MEM_S4_CUE3_C8 OFF steps $noff (port.inflow unchanged on all), FEED steps with inflow > 0 $nfed; moves commanded on OFF heads $nmoff; NOMASK fed on every step")
        t("OFF zero supply on the trajectories (g5): port.inflow after every OFF step === the value after the step before, on all $(length(masked)) masked conditions (reference records, == in-place by bit_eq); NOMASK_MEM_C8 / NOMASK_REF_C6 take inflow on OFF-phase steps too (always fed)",
          all(x -> offok(res[x].snaps), masked) && noff >= 1 && nfed >= 1 &&
          (snn = res["NOMASK_REF_C6"].snaps; any(j -> feed_at_fade(snn[j][1]) == 0 && snn[j][5][2] > snn[j-1][5][2], 2:length(snn))))
        cdo = fade_trial_diag(res["OFF_C8"].ref, env)
        t("dark-end bounds (g5, contract): REF_MEM_S4_CUE3 :live masked runs REF_MEM_S4_CUE3_C8 / OFF_C8: every completed dark window |h(@96)| <= $DARK96_BOUND and |h(@112)| <= $DARK112_BOUND (observed max $(nfmt(cdm.max_dark96_h_abs)) / $(nfmt(cdm.max_dark112_h_abs)); OFF_C8 $(nfmt(cdo.max_dark96_h_abs)) / $(nfmt(cdo.max_dark112_h_abs)))",
          all(cd -> all(x -> !x.reached || ((x.dark96_h_abs_max === nothing || x.dark96_h_abs_max <= DARK96_BOUND) &&
                                            (x.dark112_h_abs_max === nothing || x.dark112_h_abs_max <= DARK112_BOUND)), cd.trials), (cdm, cdo)))
        segs = probe_segments_fade_hungry(rm); rz = res["MEM_RESET_C8"].ref
        pl = probe_mem_run_fade_hungry(REF_MEM_S4_CUE3, rm); pr0 = probe_mem_run_fade_hungry(REF_MEM_S4_CUE3, rz; mem_mode = :reset)
        hdm = fade_hungry_diag(REF_MEM_S4_CUE3, rm, env); hdr = fade_hungry_diag(REF_MEM_S4_CUE3, rz, env; mem_mode = :reset)
        nwin = count(s0 -> light_at_fade(s0) == 0 && light_at_fade(s0 - 1) == 1, 1:n-1)
        say("  E_mem' (full delay, first hungry dark step s_h) on trajectories: REF_MEM_S4_CUE3 live x $(pl.x) y $(pl.y) n_eligible_windows $(pl.n_eligible) n_live_match $(pl.n_live_match); MEM_RESET (:reset) x $(pr0.x) y $(pr0.y) n_eligible_windows $(pr0.n_eligible) n_live_match $(pr0.n_live_match)  (n, nflip, dsum, nequiv)")
        t("E_mem' windows: $(length(segs)) eligible of $nwin reached dark windows (s0 = 48 + 120 j, s_h the first step with s_intero 1 within the 112 dark steps, s_intero 0 on s0..s_h - 1, history 8 + delta, first_hungry_phase == (delta < 96 ? :feed : :off)); MEM_RESET on its trajectory dsum 0 and every h_eval === H0",
          all(x -> (x.s0 - 48) % 120 == 0 && length(x.hist) == T_CUE + x.delta && rm.intero[x.s_h+1] == 1 && all(u -> rm.intero[u+1] == 0, x.s0:x.s_h-1) &&
                   0 <= x.delta <= T_DARK - 1 && x.first_hungry_phase === (x.delta < T_DARK_FEED ? :feed : :off), segs) &&
          length(segs) <= nwin && pl.n_eligible == hdm.n_eligible == length(segs) && pr0.x[3] == 0 && pr0.y[3] == 0 &&
          all(w -> w.h_eval === K.H0, pr0.windows) && pl.n_feed + pl.n_off == pl.n_eligible)

    say("-- arm order reversal on one shared buffer")
    shb = P22Buf()
    dig(order) = Dict(x => step_digest(obs -> run_case(shb, tab[x]; obs = obs)) for x in order)
    dfwd = dig(names); drev = dig(reverse(names))
    t("arm order reversal: $(length(names)) runs forward vs reverse on one buffer, step digests identical", all(dfwd[x] == drev[x] for x in names))

        say("-- negative controls")
        cref = tab["REF_MEM_S4_CUE3_C8"]
        sn = deepcopy(res["REF_MEM_S4_CUE3_C8"].snaps); j = cld(length(sn), 2)
        sn[j][3][findfirst(!=(0x00), sn[j][4])] = nextfloat(sn[j][3][findfirst(!=(0x00), sn[j][4])])
        cc = compare_inplace(buf, cref, sn)
        t("NC: one ulp of B in the reference at step $(sn[j][1]) found at exactly that step", cc.bad == 1 && cc.first_bad == sn[j][1])
        sn = deepcopy(res["REF_MEM_S4_CUE3_C8"].snaps); jh = findfirst(x -> x[1] > 100, sn)
        if jh === nothing
            t("NC: no reference record past step 100 (the h_in tamper check cannot run)", false)
        else
        hs = sn[jh][11]; sn[jh] = (sn[jh][1:10]..., ((hs[1][1] + Int16(1), hs[1][2], hs[1][3], hs[1][4]), hs[2], hs[3]))
        cc = compare_inplace(buf, cref, sn)
        t("NC: one h_in value +1 in the reference record at step $(sn[jh][1]) found at that step", cc.bad == 1 && cc.first_bad == sn[jh][1])
        end
        rdg = deepcopy(res["REF_MEM_S4_CUE3_C8"].ref)
        hb = copy(rdg.diag.heads); jb = cld(length(hb), 2); hb[jb] = (hb[jb][1], hb[jb][2], hb[jb][3], !hb[jb][4])
        bad_diag = MemResult(rdg.ep, rdg.ms, rdg.vel_cmd, rdg.vis_obs, rdg.intero, rdg.h_in, rdg.h_cur, rdg.ctl, rdg.restarts, (heads = hb,))
        t("NC: a head record with its target overlap flipped != the in-place result (result_eq compares diag)",
          !result_eq(bad_diag, res["REF_MEM_S4_CUE3_C8"].inpl) && result_eq(rdg, res["REF_MEM_S4_CUE3_C8"].inpl))
        # 2400-bit move and spore settlement tamper on the real trajectory
        sm = find_witness_step(t, res["REF_MEM_S4_CUE3_C8"].snaps, n, move_witness, "move")
        if sm !== nothing
        wm = world_at_head(buf, cref, sm); w1 = deepcopy(wm)
        v = head_and_step!(w1, cref, sm, rm.h_in[sm+1])
        mv_ok = C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2])
        t1 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.B[findfirst(!=(0x00), w.C)] += 1 / 256)), "MOVE-")
        t2 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.port.reservoir += 1 / 256)), "MOVE-")
        t3 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.A[1] = nextfloat(w.A[1]))), "MOVE-")
        t("NC: the replayed move at step $sm == the recorded one; tampered B (+1/256) / port / one ulp of A after the move -> MOVE- (2400-bit gate)",
          same_move(mv_ok, res["REF_MEM_S4_CUE3_C8"].snaps[sm+1][10]) && t1 && t2 && t3)
        end
        ss = find_witness_step(t, res["REF_MEM_S4_CUE3_C8"].snaps, n, spore_witness, "spore")
        if ss !== nothing
        w2 = deepcopy(world_at_head(buf, cref, ss))
        v = head_and_step!(w2, cref, ss, rm.h_in[ss+1])
        C3.move_main_comp_conserved!(w2, v[1], v[2]); SC.kc_upkeep!(w2, C8)
        b2 = P22Buf(); pre_port = (w2.port.reservoir, w2.port.outflow, w2.port.inflow)
        rec, dfr = SC.try_spore!(b2, w2, C8, ss)
        ok_rec = rec !== nothing && !dfr && SC.same_rec(rec, res["REF_MEM_S4_CUE3_C8"].snaps[ss+1][9])
        vs(r, w) = SC.verify_settlement(b2.preA, b2.preB, b2.preC, pre_port, w, r, C8)
        badB = SC.SporeRec(rec.step, rec.S, rec.cell_rel, (nextfloat(rec.cell_B[1]), rec.cell_B[2], rec.cell_B[3]), rec.billed, rec.charged)
        badC = SC.SporeRec(rec.step, rec.S, rec.cell_rel, rec.cell_B, rec.billed, rec.charged + 1 / 256)
        w3 = deepcopy(w2); w3.B[findfirst(!=(0x00), w3.C)] += 1 / 256
        t("NC: the replayed spore at step $ss == the recorded one, its settlement verifies; tampered cell_B / charge / World -> SETTLE- (2400-bit gate)",
          ok_rec && (vs(rec, w2); true) && caught(() -> vs(badB, w2), "SETTLE-") && caught(() -> vs(badC, w2), "SETTLE-") &&
          caught(() -> vs(rec, w3), "SETTLE-"))
        end
        hyI = [(Int(h[1]), Int(h[2]), Int(h[3]), Int(h[4])) for h in hy]
        t("NC: engine argument refusals (h_yoked without :yoked, :yoked without h_yoked, 999-step / Int-typed h_yoked, :reset donor, vision :yoked, mask_vision / env mismatch, diag unmasked, an OccEnv)",
          caught(() -> run_p22_fade_episode!(buf, env, "x", REF_MEM_S4_CUE3, C8, :live, :live; h_yoked = hy), "ENGINE") &&
          caught(() -> run_p22_fade_episode!(buf, env, "x", REF_MEM_S4_CUE3, C8, :live, :yoked), "ENGINE") &&
          caught(() -> run_p22_fade_episode!(buf, env, "x", REF_MEM_S4_CUE3, C8, :live, :yoked; h_yoked = hy[1:999]), "ENGINE") &&
          caught(() -> run_p22_fade_episode!(buf, env, "x", REF_MEM_S4_CUE3, C8, :live, :yoked; h_yoked = hyI), "ENGINE") &&
          caught(() -> run_p22_fade_episode!(buf, env, "x", REF_MEM_S4_CUE3, C8, :live, :reset; donor = true), "ENGINE") &&
          caught(() -> run_p22_fade_episode!(buf, env, "x", REF_MEM_S4_CUE3, C8, :yoked, :live), "ENGINE") &&
          caught(() -> run_p22_fade_episode!(buf, env, "x", REF_MEM_S4_CUE3, C8, :live, :live; mask_vision = false), "ENGINE") &&
          caught(() -> run_p22_fade_episode!(buf, envn, "x", REF_MEM_S4_CUE3, C8, :live, :live), "ENGINE") &&
          caught(() -> run_p22_fade_episode!(buf, envn, "x", REF_MEM_S4_CUE3, C8, :live, :live; mask_vision = false, collect_diag = true), "ENGINE"))
        maxerr = max(maximum(res[x].ref.ep.max_cons_err for x in names), dn_i.res.ep.max_cons_err, dz_i.res.ep.max_cons_err)
        say(@sprintf("max conservation error %.3e (< 1e-9)", maxerr))
        t("conservation: max |total + exported - total0| < 1e-9 over all runs", maxerr < G["max_cons_err"])
        inplace = all(last, chk)
        say("GS-INPLACE: ", inplace ? "PASS" : "FAIL")

        say("== GS-PRECHECK (seed $seed, make_env_p22_fade(seed, 0); S = spores paid)")
        S = Dict{String,Int}(n => nspores(res[n].ref) for n in names)
        smem = S["REF_MEM_S4_CUE3_C8"]; Hn = G["headroom_num"]; Hd = G["headroom_den"]
        (G["require_d1_zero_nonempty"] && G["require_emem_null_flip_zero"] && G["require_dark_arrivals_gt_reset"]) ||
            error("CONFIG: the D1 pre-gate, the E_mem' null gate and the arrivals-vs-reset gate are required")
        okz = S["W90_ZERO_C8"] >= 1 && S["W90_ZERO_C6"] >= 1
        t("GS-PRECHECK (0) D1 pre-gate: W90_ZERO_C8 = $(S["W90_ZERO_C8"]) >= 1 and W90_ZERO_C6 = $(S["W90_ZERO_C6"]) >= 1", okz)
        okh = false; okd = false; oke = false; oka = false; okp = false
        check_emem_null_before_d1(pr0, okz)
        if okz
            for b in LISTED_NOMEM_18
                nm = nomem_name(b); haskey(S, nm) && continue
                S[nm] = nspores(run_p22_fade_episode!(buf, env, nm, make_listed_nomem(b), C6, :live, :live))
            end
            say(@sprintf("  %-24s %6s  %s", "condition", "S", "10*S_mem >= 13*S"))
            say(@sprintf("  %-24s %6d", "REF_MEM_S4_CUE3_C8", smem))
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
            t("GS-PRECHECK (3): E_mem' (probe_mem_run_fade_hungry, :reset) null on MEM_RESET_C8 flip x $(pr0.x[2]) y $(pr0.y[2]) == 0 (a flip > 0 stops earlier with PROBE-NULL-REJECT)", oke)
            t("GS-PRECHECK (4): dark target arrivals REF_MEM_S4_CUE3_C8 $(cdm.n_dark_target_arrivals) >= $(G["min_dark_target_arrivals"]) of 8 and > MEM_RESET_C8 $(cdr.n_dark_target_arrivals)", oka)
            t("GS-PRECHECK (5): intact E_mem' (probe_mem_run_fade_hungry, $(pl.n_eligible) eligible windows) non-degenerate: nflip x+y = $(pl.x[2] + pl.y[2]) >= $(G["min_intact_emem_nflip"]) and dsum x+y = $(pl.x[3] + pl.y[3]) >= $(G["min_intact_emem_dsum"])", okp)
        else
            say("GS-PRECHECK (0) D1 pre-gate FAIL -> STOP: the 14 remaining listed baselines are not run and gates (1)..(5) are not evaluated (W90_ZERO starves on the delayed-cue environment)")
        end
        for c in ("MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8", "W90_ZERO_C8", "W90_ZERO_C6", "NOMASK_MEM_C8", "NOMASK_REF_C6", "MUT1_C8")
            say(@sprintf("  %-24s %6d  (reference, not gated)", c, S[c]))
        end
        pre = okz && okh && okd && oke && oka && okp
        pv = pr.gs["predicted_verdict"]
        say("-- descriptive diagnostics (not gated; D-S96-0g §1 P3.2)")
        show_cue("REF_MEM_S4_CUE3_C8", cdm)
        cdy = fade_trial_diag(res["MEM_YOKED_SELF_C8"].ref, env)
        show_cue("MEM_RESET_C8 (reference)", cdr); show_cue("MEM_YOKED_SELF_C8 (reference)", cdy)
        for (c, cd) in (("REF_MEM_S4_CUE3_C8", cdm), ("MEM_RESET_C8", cdr), ("MEM_YOKED_SELF_C8", cdy),
                        ("W90_ZERO_C8", fade_trial_diag(res["W90_ZERO_C8"].ref, env)), ("W90_ZERO_C6", fade_trial_diag(res["W90_ZERO_C6"].ref, env)))
            show_summary(c, res[c].ref, cd)
        end
        show_hungry("REF_MEM_S4_CUE3_C8", hdm); show_hungry("MEM_RESET_C8 (reference, :reset)", hdr)
        say("  normal P2-2 non-interference (descriptive here, gated in dev D2.3): NOMASK_MEM_C8 $(S["NOMASK_MEM_C8"]) vs NOMASK_REF_C6 $(S["NOMASK_REF_C6"])")
        hits = Bool[]; hm(ok) = (push!(hits, ok); ok ? "HIT" : "MISS"); miss(why) = (push!(hits, false); "MISS ($why)")
        say("  predicted_min_dir_match $(pv["predicted_min_dir_match"]) vs observed n_dir_match $(cdm.n_dir_match): ", hm(cdm.n_dir_match >= pv["predicted_min_dir_match"]))
        say("  predicted_min_dark_target_arrivals $(pv["predicted_min_dark_target_arrivals"]) vs observed $(cdm.n_dark_target_arrivals): ", hm(cdm.n_dark_target_arrivals >= pv["predicted_min_dark_target_arrivals"]))
        say("  predicted_max_reset_dark_arrivals $(pv["predicted_max_reset_dark_arrivals"]) vs observed MEM_RESET $(cdr.n_dark_target_arrivals): ", hm(cdr.n_dark_target_arrivals <= pv["predicted_max_reset_dark_arrivals"]))
        say("  predicted_max_redeparture_count $(pv["predicted_max_redeparture_count"]) vs observed total $(cdm.total_redepartures): ", hm(cdm.total_redepartures <= pv["predicted_max_redeparture_count"]))
        say("  predicted_max_dark_end_h_dk $(pv["predicted_max_dark_end_h_dk"]) vs observed $(nfmt(cdm.max_dark_end_h_dk)): ",
            cdm.max_dark_end_h_dk === nothing ? miss("no dark end reached") : hm(cdm.max_dark_end_h_dk <= pv["predicted_max_dark_end_h_dk"]))
        say("  predicted_max_first_hungry_rel $(pv["predicted_max_first_hungry_rel"]) vs observed $(nfmt(hdm.max_first_hungry_rel)): ",
            hdm.n_eligible == 0 ? miss("no eligible window") : hm(hdm.max_first_hungry_rel <= pv["predicted_max_first_hungry_rel"]))
        say("  predicted_min_h_at_first_hungry $(pv["predicted_min_h_at_first_hungry"]) vs observed (live) $(nfmt(hdm.min_live_h_at_first_hungry)): ",
            hdm.n_eligible == 0 ? miss("no eligible window") : hm(hdm.min_live_h_at_first_hungry >= pv["predicted_min_h_at_first_hungry"]))
        say("  predicted_full_survival_steps $(pv["predicted_full_survival_steps"]) vs observed REF_MEM_S4_CUE3_C8 steps $(rm.ep.steps): ", hm(rm.ep.steps >= pv["predicted_full_survival_steps"]))
        say("  predicted_min_off_phase_survivals $(pv["predicted_min_off_phase_survivals"]) vs observed OFF survived $(cdm.n_off_phase_survived)/8: ", hm(cdm.n_off_phase_survived >= pv["predicted_min_off_phase_survivals"]))
        say("  predicted_max_trial2_8_sk_opp_on $(pv["predicted_max_trial2_8_sk_opp_on"]) vs observed trials 2..8 sk_opp_on $(cdm.trial2_8.n_sk_opp_on) (of $(cdm.trial2_8.n_reached) reached): ", hm(cdm.trial2_8.n_sk_opp_on <= pv["predicted_max_trial2_8_sk_opp_on"]))
        length(hits) == 10 || error("PREDICTIONS: $(length(hits)) HIT / MISS lines, expected the 10 pre-registered predictions")
        say("  pre-registered descriptive predictions: $(count(hits))/$(length(hits)) HIT (not gated)")
        say("  first_hungry_phase (descriptive, not gated): REF_MEM_S4_CUE3_C8 :feed $(hdm.n_feed) / :off $(hdm.n_off) of $(hdm.n_eligible) eligible windows; a window first hungry in OFF is not evidence of a FEED-phase move")
        say("  scope: this GS-PRECHECK speaks only for REF_MEM_S4_CUE3 on P22-DELAYED-CUE-FADE with the synthetic seed $GS_SEED (the S96-0b / 0c / 0d / 0e / 0f GS seeds 969998 / 969997 / 969996 / 969995 / 969994 are consumed and not reused).")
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

# ================================================================ --mode dev (once, after GS_PRECHECK_PASS and freeze-s96-0g-dev.txt)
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
        env = make_env_p22_fade(guard_seed(seed, :dev), g)
        Ws = g == 0 ? [W90_ZERO for _ in 1:N_POP] : [e.W for e in pick_bank(bank, N_POP, sl -> SC.derive_u32("S96-0g:pick", seed, g, sl))]
        if isempty(Ws)
            push!(paid, 0); bank = BankEntry[]; continue
        end
        rs = run_par((b, j) -> run_p22_fade_episode!(b, env, arm, Ws[j], C8, :live, mem_evo), length(Ws))
        nb = BankEntry[]
        for (slot, r) in enumerate(rs)
            maxerr = max(maxerr, r.ep.max_cons_err)
            for q in 1:nspores(r)
                push!(nb, BankEntry(g, slot, q, mutate_lin90_s96g(Ws[slot], seed, g, slot, q)[1]))
            end
        end
        push!(paid, sum(nspores, rs)); bank = nb
    end
    picks = pick_bank(bank, N_REEVAL, sl -> SC.derive_u32("S96-0g:reeval_pick", seed, G_DEV, sl))
    return (paid = paid, Ws = [e.W for e in picks], maxerr = maxerr)
end
function d3_lineage(seed::Int)
    envr = make_env_p22_fade(guard_seed(seed, :dev), G_DEV)
    Lv = d3_evolve(seed, :live); Lr = d3_evolve(seed, :reset)
    Ws = Lv.Ws; Wr = Lr.Ws
    live = run_par((b, j) -> run_p22_fade_episode!(b, envr, "MEM_LIVE", Ws[j], C8, :live, :live), length(Ws))
    rst = run_par((b, j) -> run_p22_fade_episode!(b, envr, "MEM_RESET_EVAL", Ws[j], C8, :live, :reset), length(Ws))
    rarm = run_par((b, j) -> run_p22_fade_episode!(b, envr, "EVOLVED_RESET", Wr[j], C8, :live, :reset), length(Wr))
    rref = run_p22_fade_episode!(P22Buf(), envr, "REF_MEM_S4_CUE3_C8_G24", REF_MEM_S4_CUE3, C8, :live, :live)
    maxerr = max(Lv.maxerr, Lr.maxerr, rref.ep.max_cons_err, maximum((r.ep.max_cons_err for r in [live; rst; rarm]); init = 0.0))
    s_live = sum(nspores, live; init = 0); s_reset = sum(nspores, rst; init = 0); s_rarm = sum(nspores, rarm; init = 0)
    n_struct = count(mem_struct, Ws)
    dl = [fade_hungry_diag(Ws[j], live[j], envr) for j in eachindex(Ws)]
    dz = [fade_hungry_diag(Ws[j], rst[j], envr; mem_mode = :reset) for j in eachindex(Ws)]
    pl = [d.probe for d in dl]; pz = [d.probe for d in dz]      # probe_mem_run_fade_hungry (full delay, first hungry dark step)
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
    say("== S96-0g dev (P22-DELAYED-CUE-FADE [home 40 + 8 x (8 cue / 96 dark FEED / 16 dark OFF)] x CONT_LIN30_S4 n_cost 8, reference policy REF_MEM_S4_CUE3), seeds $(DEV_SEEDS), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    gates = Dict("D0" => false, "D1" => false, "D2" => false, "D3" => false); dev_ok = false
    try
        say("-- freeze-s96-0g-gs-precheck.txt and freeze-s96-0g-dev.txt ($N_FREEZE_LINES lines each)")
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
        say("== D1 / D2 (one episode per condition on make_env_p22_fade(seed, 0); NOMASK on make_env_p22(seed, 0); S = spores paid)")
        bl = [nomem_name(b) for b in LISTED_NOMEM_18]
        conds = ["REF_MEM_S4_CUE3_C8", "MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8", "W90_ZERO_C8", "W_ZERO_C6", bl...,
                 "NOMASK_MEM_C8", "NOMASK_REF_C6"]
        S = Dict{Tuple{Int,String},Int}(); logs = Dict{Int,Any}()
        for seed in DEV_SEEDS
            env = make_env_p22_fade(guard_seed(seed, :dev), 0); envn = make_env_p22(seed, 0)
            dn = build_self_mem_donor_s96g(seed, 0, REF_MEM_S4_CUE3, C8; buf = P22Buf())
            hy = shifted_h_self_s96g(dn.h_rec, seed, 0, 1)
            spec = Dict(
                "REF_MEM_S4_CUE3_C8" => (REF_MEM_S4_CUE3, C8, :live, :live, (; collect_diag = true), env),
                "MEM_RESET_C8" => (REF_MEM_S4_CUE3, C8, :live, :reset, (;), env),
                "MEM_YOKED_SELF_C8" => (REF_MEM_S4_CUE3, C8, :live, :yoked, (; h_yoked = hy), env),
                "NOCTL_C4" => (W90_ZERO, C4, :live, :live, (;), env), "OFF_C8" => (REF_MEM_S4_CUE3, C8, :off, :live, (;), env),
                "W90_ZERO_C8" => (W90_ZERO, C8, :live, :live, (;), env), "W_ZERO_C6" => (W90_ZERO, C6, :live, :live, (;), env),
                "NOMASK_MEM_C8" => (REF_MEM_S4_CUE3, C8, :live, :live, (; mask_vision = false), envn),
                "NOMASK_REF_C6" => (W_REF90, C6, :live, :live, (; mask_vision = false), envn))
            for (b, nm) in zip(LISTED_NOMEM_18, bl); spec[nm] = (make_listed_nomem(b), C6, :live, :live, (;), env); end
            rs = run_par((b, j) -> (c = spec[conds[j]]; run_p22_fade_episode!(b, c[6], conds[j], c[1], c[2], c[3], c[4]; c[5]...)), length(conds))
            for (j, nm) in enumerate(conds); S[(seed, nm)] = nspores(rs[j]); maxerr = max(maxerr, rs[j].ep.max_cons_err); end
            maxerr = max(maxerr, dn.res.ep.max_cons_err)
            KC.assert_antisym_trajectory!(rs[1])
            logs[seed] = (restarts = dn.restarts, k = yoked_mem_k_s96g(seed, 0, 1), ref = rs[1], cd = fade_trial_diag(rs[1], env),
                          hd = fade_hungry_diag(REF_MEM_S4_CUE3, rs[1], env))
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
        smem = sumc("REF_MEM_S4_CUE3_C8")
        bstar = bl[argmax([sumc(f) for f in bl])]
        sref_a = sumc(bstar); wa = wins("REF_MEM_S4_CUE3_C8", bstar)
        perseed = Dict(s => maximum(S[(s, f)] for f in bl) for s in DEV_SEEDS)
        sref_b = sum(perseed[s] for s in DEV_SEEDS); wb = count(s -> S[(s, "REF_MEM_S4_CUE3_C8")] > perseed[s], DEV_SEEDS)
        d2a = smem > 0 && Hd * smem >= Hn * sref_a && wa >= Wn
        d2b = smem > 0 && Hd * smem >= Hn * sref_b && wb >= Wn
        say("D2.1(a) S_mem $smem vs b* = $bstar (sum $sref_a): $Hd*S_mem = $(Hd * smem) >= $Hn*S_b* = $(Hn * sref_a) $(Hd * smem >= Hn * sref_a); wins $wa/4 -> ", d2a ? "PASS" : "FAIL")
        say("D2.1(b) S_mem $smem vs sum M_i $sref_b ($(join([perseed[s] for s in DEV_SEEDS], "/"))): $(Hd * smem) >= $(Hn * sref_b) $(Hd * smem >= Hn * sref_b); wins $wb/4 -> ", d2b ? "PASS" : "FAIL")
        d2c = true
        for c in ("MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8")
            w = wins("REF_MEM_S4_CUE3_C8", c); d2c &= w >= Wn
            say("D2.2 REF_MEM_S4_CUE3_C8 vs $c: wins $w/4 (sum $smem vs $(sumc(c))) -> ", w >= Wn ? "PASS" : "FAIL")
        end
        nm8 = sumc("NOMASK_MEM_C8"); nr6 = sumc("NOMASK_REF_C6")
        d2d = G["nomask_noninf_den"] * nm8 >= G["nomask_noninf_num"] * nr6
        say("D2.3 unmasked: 10*S_nomask_mem = $(10 * nm8) >= 9*S_nomask_nomem = $(9 * nr6) -> ", d2d ? "PASS" : "FAIL")
        for s in DEV_SEEDS
            L = logs[s]; r = L.ref
            say("  seed $s: donor restarts $(L.restarts), yoked k $(L.k); REF_MEM_S4_CUE3 dark heads with s_intero 1: $(count(t -> light_at_fade(t) == 0 && r.intero[t+1] == 1, 0:r.ep.steps-1))")
            show_cue("    seed $s REF_MEM_S4_CUE3_C8", L.cd); show_hungry("    seed $s REF_MEM_S4_CUE3_C8", L.hd)
        end
        gates["D2"] = d2a && d2b && d2c && d2d
        say("D2 -> ", gates["D2"] ? "PASS" : "FAIL")
        # D3
        say("== D3 (W_0 = 0, G_dev = $G_DEV, N_POP = $N_POP, re-evaluation on make_env_p22_fade(seed, $G_DEV), N_REEVAL = $N_REEVAL, n_cost 8)")
        npass = 0; sref3 = 0; mean_reset = Rational{BigInt}(0); s_rtot = 0; nfull = true
        for seed in DEV_SEEDS
            L = d3_lineage(seed); maxerr = max(maxerr, L.maxerr); npass += L.pass
            sref3 += L.s_ref; s_rtot += L.s_rarm; nfull &= L.n_reeval_reset == N_REEVAL
            mean_reset += L.n_reeval_reset == 0 ? 0 : Rational{BigInt}(L.s_rarm, L.n_reeval_reset)
            say("  seed $seed: LIVE paid per g $(L.paid); reeval n $(L.n_reeval), mem-structured W $(L.n_struct), S(MEM_LIVE) $(L.s_live) vs S(MEM_RESET_EVAL) $(L.s_reset) -> ", L.pass ? "pass" : "no")
            say("    RESET arm paid per g $(L.paid_reset); reeval n $(L.n_reeval_reset), S(EVOLVED_RESET) $(L.s_rarm); REF_MEM_S4_CUE3 on the g = $G_DEV env $(L.s_ref)")
            for (arm, ds) in (("MEM_LIVE", L.dl), ("MEM_RESET_EVAL", L.dz)), (j, d) in enumerate(ds)
                say("    $arm pick $j: n_eligible_windows $(d.n_eligible) n_live_match $(d.n_live_match); first_hungry_rel $([x.first_hungry_rel for x in d.rows]) first_hungry_phase $([x.first_hungry_phase for x in d.rows]) h_at_first_hungry (live) $([x.h_at_first_hungry for x in d.rows]) replay_h_eval_dk $([x.replay_h_eval_dk for x in d.rows])")
            end
            say("    E_mem' (full delay) n_eligible_windows MEM_LIVE $(sum((d.n_eligible for d in L.dl); init = 0)) / MEM_RESET_EVAL $(sum((d.n_eligible for d in L.dz); init = 0)), n_live_match MEM_LIVE $(sum((d.n_live_match for d in L.dl); init = 0)) / MEM_RESET_EVAL $(sum((d.n_live_match for d in L.dz); init = 0))")
            say("    E_mem' live: x n $(L.ex.n) flip $(qs(L.ex.flip_q)) delta $(qs(L.ex.delta_q)) equiv $(qs(L.ex.equiv_q)); y n $(L.ey.n) flip $(qs(L.ey.flip_q)) delta $(qs(L.ey.delta_q)) equiv $(qs(L.ey.equiv_q)); reset flip x $(qs(L.zx.flip_q)) y $(qs(L.zy.flip_q))")
        end
        d31 = npass >= G["d3_min_pass_lineages"]
        say("D3 E_mem' (probe_mem_run_fade_hungry) null: every MEM_RESET_EVAL run flip 0 on both axes (asserted per run, PROBE-NULL-REJECT otherwise; require_emem_null_flip_zero = $(G["require_emem_null_flip_zero"]))")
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
