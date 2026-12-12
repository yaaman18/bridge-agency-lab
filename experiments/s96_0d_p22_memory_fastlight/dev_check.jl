# S96-0d check (D-S96-0d-MEMORY-REDESIGN.md r2.1 §1 P1..P4; gs_precheck_predictions.toml, dev_predictions.toml): environment
# P22-OCCLUDE-FASTLIGHT x reference policy REF_MEM_S4_ORTH0. Written from experiments/s96_0c_p22_memory_orth0/dev_check.jl
# (unchanged, not included).
#   julia --project=. experiments/s96_0d_p22_memory_fastlight/dev_check.jl --mode unit     no episode, no seed (before the freezes)
#   julia --project=. experiments/s96_0d_p22_memory_fastlight/dev_check.jl --mode gs       once, after freeze-s96-0d-gs-precheck.txt;
#                                                         synthetic seed 969996 only -> out/gs_precheck.out
#   julia --project=. -t 12 experiments/s96_0d_p22_memory_fastlight/dev_check.jl --mode dev
#                                                         once, after GS_PRECHECK_PASS and freeze-s96-0d-dev.txt -> out/dev_check.out
# Seeds: GS 969996; dev 969005..969008; the consumed S96-0 seeds 969001..969004 / 969999, S96-0b 969998 and S96-0c 969997, the
# evaluation seeds 960001..960024 and
# every earlier experiment's seeds are refused. --mode unit refuses every episode seed; its pure-function draws use key 0.
#
# Interpretation points of the gates (to be reviewed before freeze-s96-0d-gs-precheck.txt):
#   (d1) S = spores paid in one 1000-step episode on make_env_p22_occ_fastlight(seed, 0) ("NOMASK": make_env_p22(seed, 0);
#        NOMASK_FASTLIGHT_REF_C6: make_env_p22_fastlight_unmasked(seed, 0), descriptive only); a seed win is strict >. GS-PRECHECK
#        uses seed 969996 alone (gates, all required: W90_ZERO_C8 >= 1 and W90_ZERO_C6 >= 1; S_mem > 0 and 10 S_mem >= 13 S_b for
#        all 18 b; n_dir_match >= 3; E_mem' on MEM_RESET_C8 flip == 0 on both axes, else PROBE-NULL-REJECT).
#   (d2) MEM_YOKED_SELF: REF_MEM_S4_ORTH0's own donor run on make_donor_env_p22_s96d(seed, 0), h_yoked = shifted_h_self_s96d(h_rec, seed, 0, 1).
#   (d3) D3 lineage (both arms, the same tags, so the arms are paired): g = 0 is N_POP copies of W90_ZERO; children are
#        mutate_lin90_s96d(W, seed, g, slot, emit_seq) of every settled spore; g >= 1 picks N_POP spores of bank_{g-1} (sorted by
#        (g, slot, seq)) without replacement by derive_u32("S96-0d:pick", seed, g, slot) % length; each generation runs on
#        make_env_p22_occ_fastlight(seed, g) with mem :live (P22_MEM_LIVE_MUT) or :reset (P22_MEM_RESET_MUT), n_cost 8. The
#        re-evaluation picks N_REEVAL of bank_{G_dev - 1} by "S96-0d:reeval_pick" (seed, G_dev, slot) and runs them on
#        make_env_p22_occ_fastlight(seed, G_dev): the LIVE picks with :live and :reset (D3.1: some picked W has a non-zero weight in rows
#        6..9 and in columns 7..10 of rows 1..5, and S(MEM_LIVE) > S(MEM_RESET_EVAL)); the RESET picks with :reset.
#   (d4) D3.2 uses the per-seed means of the RESET re-evaluation, 10 S_ref_mem_sum >= 13 sum_i (S_i / n_i) (exact rationals; equal to
#        10 N_REEVAL S_ref_mem_sum >= 13 S_evolved_reset_total when every n_i == N_REEVAL; a seed with n_i == 0 has mean 0).
#   (d5) S_ref_mem_sum of D3.2 is REF_MEM_S4_ORTH0 (n_cost 8) on make_env_p22_occ_fastlight(seed, G_dev), the re-evaluation environment; the
#        D2 sum on make_env_p22_occ_fastlight(seed, 0) is disclosed beside it.
#   (d6) the E_mem' null: GS MEM_RESET_C8 on its trajectory, and in D3 every MEM_RESET_EVAL run, must give flip == 0 on both axes;
#        one flip > 0 stops the run with PROBE-NULL-REJECT (the probe itself is rejected, not a gate failure).

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s96_0d_core.jl"))
using .S960dCore
const KD = S960dCore
const KC = S960dCore.S960cCore
const K = S960dCore.S960cCore.S960bCore
import .S960dCore.S960cCore.S960bCore.S953Core: MoveRec, same_move
using SHA
using TOML
using Printf

const GS_SEED = 969996
const DEV_SEEDS = [969005, 969006, 969007, 969008]
const KEY = 0                      # the key of the pure-function draws in --mode unit (no episode is run with it)
const G_DEV = 24
const N_POP = 24
const N_REEVAL = 24
const REFUSED = [
    (969001:969004, "S96-0 dev seed (consumed)"), (969999:969999, "S96-0 GS seed (consumed)"),
    (969998:969998, "S96-0b GS seed (consumed)"), (969997:969997, "S96-0c GS seed (consumed)"),
    (960001:960024, "S96-0d evaluation / margin seed"),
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
const DESIGN_DOC = joinpath(LAB, "discussion", "notes", "D-S96-0d-MEMORY-REDESIGN.md")
const SHA_DESIGN_DOC = "339c170662548dc44ccd745fcff184319dce39709ca1cef0cb12e8dd815d3a42"
const LEAN_THEOREMS = ["torus_shift_bijective", "two_pass_allocation_valid", "move_step_conserves_total_matter",
                       "move_step_preserves_support_and_exist", "noctl_and_brake_identity"]
const FREEZE_GS = joinpath(LAB, "experiments", "freeze-s96-0d-gs-precheck.txt")
const FREEZE_DEV = joinpath(LAB, "experiments", "freeze-s96-0d-dev.txt")
const COMMON_5 = ["experiments/s96_0d_p22_memory_fastlight/s96_0d_core.jl", "experiments/s96_0d_p22_memory_fastlight/dev_check.jl",
                  "experiments/s96_0d_p22_memory_fastlight/port_mapping_contract_p22_occ_fastlight.toml",
                  "experiments/s96_0d_p22_memory_fastlight/species_aue_2d_p22_mem_s4_fastlight.toml",
                  "discussion/notes/D-S96-0d-MEMORY-REDESIGN.md"]
const FREEZE_GS_REQUIRED = ["experiments/s96_0d_p22_memory_fastlight/gs_precheck_predictions.toml", COMMON_5...]
const FREEZE_DEV_REQUIRED = ["experiments/s96_0d_p22_memory_fastlight/dev_predictions.toml", COMMON_5...]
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
                    "s96_0c_core_jl", "port_mapping_contract_p22_occ_fastlight_toml", "species_aue_2d_p22_mem_s4_fastlight_toml"]
const UREFS_20 = (UNCHANGED_18..., NEW_CONTRACTS_2_FL...)     # == UREF_ORDER (18 unchanged + the 2 new contracts)
const CONSUMED_S96 = [969001, 969002, 969003, 969004, 969999, 969998, 969997]
const T = KD.TAGS_S96D
const DARK_OVERSHOOT_DEFINITION = "In dark steps (light(s) == 0), along segment patch direction d_k (E:+x, W:-x, S:+y, N:-y), let rel in -11..+12 be the signed torus offset of agent main-component anchor (min site index) minus patch centre along axis d_k. dark_overshoot_count counts dark steps where rel transitions from <= 0 before agent move to > 0 after agent move; dark_ahead_steps counts dark steps with rel > 0 after move."
# The D-S96-0d r2.1 §1 P2 exact integer table (Julia div toward zero, w_self = +255): 22 entries.
const EXACT_TABLE = Dict("decay_1024_160" => 490, "decay_1024_last_ge256_step" => 277, "decay_1024_first_lt256_step" => 278,
                         "decay_1024_first_lt256_val" => 255, "decay_768_160" => 362, "decay_512_160" => 224,
                         "rev_m490_sign_flip_step" => 4, "rev_m490_sign_flip_val" => 27, "rev_m490_thresh_step" => 6,
                         "rev_m490_thresh_val" => 281, "rev_m490_sat_step" => 12, "rev_m1024_step5" => -368,
                         "rev_m1024_sign_flip_step" => 8, "rev_m1024_sign_flip_val" => 19, "rev_m1024_thresh_step" => 10,
                         "rev_m1024_thresh_val" => 273, "rev_m1024_sat_step" => 17, "buildup_0_step2" => 255, "buildup_0_step3" => 382,
                         "buildup_0_sat_step" => 9, "buildup_0_sat_val" => 1024, "dark_pursuit_threshold" => K.DIR_MATCH_MIN_H)
const META_COMMON = Dict("design_doc" => "discussion/notes/D-S96-0d-MEMORY-REDESIGN.md (r2.1)", "design_doc_sha256" => SHA_DESIGN_DOC,
                         "approval_id" => "decisions-log #106 (S96-0d-1..S96-0d-5)", "species_id" => KD.SPECIES_ID_FL,
                         "ref_policy" => KC.REF_POLICY,
                         "organ_type" => K.ORGAN_TYPE_MEM, "phenomenal_claim" => "not_certified", "eval_seeds_untouched" => "960001..960016")
expected_gs() = Dict(
    "meta" => merge(META_COMMON, Dict("experiment" => "S96-0d-gs-precheck", "synthetic_seed" => GS_SEED,
                                      "consumed_s96_refused" => CONSUMED_S96, "dev_reserve_untouched_in_step1" => DEV_SEEDS)),
    "contracts" => Dict(UREF_ORDER[17+k] => UREFS_20[17+k][2] for k in 1:3),
    "exact_integer_table" => EXACT_TABLE,
    "precheck_gates" => Dict("max_cons_err" => 1e-9, "unchanged_ref_files" => 18, "new_contract_files" => 2,
                             "existing_freeze_files" => KD.N_EXISTING_FREEZE_FILES_S96D,
                             "existing_freeze_entries" => KD.N_EXISTING_FREEZE_ENTRIES_S96D, "step1_freeze_entries" => N_FREEZE_LINES,
                             "require_d1_zero_nonempty" => true, "n_listed_nomem_baselines" => 18,
                             "headroom_num" => 13, "headroom_den" => 10, "min_dir_match_segments" => 3,
                             "require_emem_null_flip_zero" => true, "total_segments" => K.N_SEG,
                             "light_end_steps" => collect(K.LIGHT_END_STEPS), "dark_end_steps" => collect(K.DARK_END_STEPS)),
    "diagnostics_definition" => Dict("dark_overshoot_definition" => DARK_OVERSHOOT_DEFINITION,
                                     "report_dark_satiated_idle_steps" => true, "report_dark_end_h_dk" => true,
                                     "report_vis_net_par_perp" => true, "report_orth_dual_ge_256" => true,
                                     "report_dark_cmd_breakdown" => true, "report_failure_taxonomy_abcd" => true,
                                     "report_one_sided_vis_metrics" => true, "report_dark_move_ratio_and_cum_disp" => true,
                                     "report_nomask_fastlight_net_par" => true, "report_wzero_survival" => true),
    "predicted_verdict" => Dict("gs_inplace" => "PASS", "gs_precheck_d1_zero" => "PASS", "gs_precheck_headroom_18" => "PASS",
                                "gs_precheck_dir_match" => "PASS", "gs_precheck_emem_null_zero" => "PASS",
                                "predicted_min_dir_match" => 3, "predicted_net_par_pos_segments" => 4, "predicted_orth_dual_max" => 2,
                                "predicted_min_h_dk_ge_768_segments" => 3, "predicted_nomask_fastlight_net_par_ge10_segments" => 3,
                                "verdict" => "GS_PRECHECK_PASS"))
expected_dev() = Dict(
    "meta" => merge(META_COMMON, Dict("experiment" => "S96-0d-dev",
                                      "blueprint" => "discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md (r2.1)")),
    "unchanged_refs" => Dict(UREF_ORDER[k] => UREFS_20[k][2] for k in 1:20),
    "seeds" => Dict("dev_seeds" => DEV_SEEDS, "gs_synthetic_seed" => GS_SEED, "consumed_s96_refused" => CONSUMED_S96,
                    "eval_seeds_untouched" => collect(960001:960016)),
    "p22_occ_fastlight_mem_params" => Dict(
        "erosion_p22" => C3.EROSION_P22, "init_offset_p22" => C3.INIT_OFFSET_P22, "move_cost_cell_num" => C3.MOVE_COST_NUM,
        "move_cost_cell_den" => C3.MOVE_COST_DEN, "t_gen" => SC.T_GEN, "n_segments" => K.N_SEG, "t_seg" => K.T_SEG_L, "t_on" => K.T_ON,
        "t_off" => K.T_OFF, "t_move_light" => KD.T_MOVE_LIGHT, "t_move_dark" => KD.T_MOVE_DARK, "light_sum_1000" => K.LIGHT_SUM,
        "dark_sum_1000" => K.DARK_SUM, "patch_move_count_total" => KD.N_MOVES_FL,
        "patch_move_count_seg0_light" => KD.N_MOVES_SEG0_LIGHT_FL,
        "patch_move_count_seg1_to_4_light_each" => KD.N_MOVES_LIGHT_EACH_FL, "patch_move_count_dark_each" => KD.N_MOVES_DARK_EACH_FL,
        "state_dim" => K.STATE_DIM,
        "state_min" => K.H_MIN, "state_max" => K.H_MAX, "q_scale" => K.Q_SCALE, "n_params" => K.N90, "n_action_rows" => 5,
        "n_state_rows" => 4, "n_cols" => K.N_COLS, "w_max" => K.W_MAX90, "n_cost_mem" => C8, "n_cost_nomem" => C6,
        "n_cost_noctl" => C4, "p_mut_num" => 1, "p_mut_den" => 4, "p_mut_mem_num" => 1, "p_mut_mem_den" => 4,
        "p_mut_shift_bits" => K.P_MUT_SHIFT, "g_main" => 64, "g_dev" => G_DEV, "n_pop_dev" => N_POP, "n_reeval_dev" => N_REEVAL,
        "yoked_k_min" => 1, "yoked_k_max" => 4, "patch_dir_tag" => T[1], "donor_patch_dir_tag" => T[2], "yoked_k_tag" => T[3],
        "mut_act_gate_tag" => T[4], "mut_act_row_tag" => T[5], "mut_act_val_tag" => T[6], "mut_mem_gate_tag" => T[7],
        "mut_mem_row_tag" => T[8], "mut_mem_val_tag" => T[9], "pick_tag" => T[10], "reeval_pick_tag" => T[11]),
    "gates" => Dict("max_cons_err" => 1e-9, "unchanged_ref_files" => 18, "new_contract_files" => 2,
                    "existing_freeze_files" => KD.N_EXISTING_FREEZE_FILES_S96D,
                    "existing_freeze_entries" => KD.N_EXISTING_FREEZE_ENTRIES_S96D, "step1_freeze_entries" => N_FREEZE_LINES,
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
    2^(32 - K.P_MUT_SHIFT) == pd["p22_occ_fastlight_mem_params"]["p_mut_den"] || error("CONFIG: p_mut shift")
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
run_case(buf, c; obs = nothing) = run_p22_mem_episode!(buf, c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
run_case_ref(c; obs = nothing) = run_p22_mem_deepcopy_ref(c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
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
    verify_contracts_s96d!()
    for (p, h) in UREFS_20; say("  OK  $h  $(relpath(p, LAB))"); end
    fz = verify_existing_freezes_s96d!()
    say("  existing freezes: $(fz.files) files, $(fz.entries) entries OK")
    t("18 unchanged files (S96-0c 17 + s96_0c_core.jl) and 2 new fast-light contracts sha256, S960cCore.verify_contracts_s96c! (17 + S960bCore 14 + 2), fast-light mapping / species fields; 24 freezes / 71 entries",
      length(UNCHANGED_18) == 18 && length(NEW_CONTRACTS_2_FL) == 2 && UNCHANGED_18[18] == (KD.PATH_S96_0C_CORE, KD.SHA_S96_0C_CORE) &&
      UNCHANGED_18[1:17] == KC.UNCHANGED_17 && length(UREFS_20) == length(UREF_ORDER) == 20 && fz == (files = 24, entries = 71) &&
      length(KD.EXISTING_FREEZES_24) == 24 && KD.EXISTING_FREEZES_24[end] == "freeze-s96-0c-gs-precheck.txt" &&
      KD.EXISTING_FREEZES_24[1:23] == KC.EXISTING_FREEZES_23 && verify_existing_freezes_s96c!() == (files = 23, entries = 67))
    pr = config_from_toml()
    t("config: gs_precheck_predictions.toml (6 sections) and dev_predictions.toml (6 sections), exact keys, values and types == code constants; design doc sha256 $(SHA_DESIGN_DOC[1:16])...", true)
    t("lean: formal/SpatialMoveConserved.lean sha256 + 5 theorems, no sorry / admit / axiom", lean_check())
    U18 = collect(UNCHANGED_18); N2F = collect(NEW_CONTRACTS_2_FL)
    t("tamper: each of the 18 unchanged and the 2 new-contract expected sha256 replaced by 0^64 -> CONTRACT (20/20); 17 / 19 refs, 1 / 3 new refs -> CONTRACT",
      all(i -> caught(() -> verify_contracts_s96d!(; refs = Tuple(k == i ? (U18[k][1], "0"^64) : U18[k] for k in 1:18)), "CONTRACT"), 1:18) &&
      all(i -> caught(() -> verify_contracts_s96d!(; new_refs = Tuple(k == i ? (N2F[k][1], "0"^64) : N2F[k] for k in 1:2)), "CONTRACT"), 1:2) &&
      caught(() -> verify_contracts_s96d!(; refs = Tuple(U18[1:17])), "CONTRACT") &&
      caught(() -> verify_contracts_s96d!(; refs = (U18..., U18[1])), "CONTRACT") &&
      caught(() -> verify_contracts_s96d!(; new_refs = (N2F[1],)), "CONTRACT") &&
      caught(() -> verify_contracts_s96d!(; new_refs = (N2F..., N2F[1])), "CONTRACT"))
    U17 = collect(KC.UNCHANGED_17)
    t("tamper (inherited S960cCore check): each of the 17 expected sha256 replaced by 0^64 -> CONTRACT (17/17); 16 refs / 18 refs -> CONTRACT",
      all(i -> caught(() -> verify_contracts_s96c!(; refs = Tuple(k == i ? (U17[k][1], "0"^64) : U17[k] for k in 1:17)), "CONTRACT"), 1:17) &&
      caught(() -> verify_contracts_s96c!(; refs = Tuple(U17[1:16])), "CONTRACT") &&
      caught(() -> verify_contracts_s96c!(; refs = (U17..., U17[1])), "CONTRACT"))
    U = collect(K.UNCHANGED_14); N2 = collect(K.NEW_CONTRACTS_2)
    t("tamper (inherited S960bCore check): each of the 14 + 2 expected sha256 replaced by 0^64 -> CONTRACT (16/16); 13 refs / 1 new ref -> CONTRACT",
      all(i -> caught(() -> verify_contracts!(; refs = Tuple(k == i ? (U[k][1], "0"^64) : U[k] for k in 1:14)), "CONTRACT"), 1:14) &&
      all(i -> caught(() -> verify_contracts!(; new_refs = Tuple(k == i ? (N2[k][1], "0"^64) : N2[k] for k in 1:2)), "CONTRACT"), 1:2) &&
      caught(() -> verify_contracts!(; refs = Tuple(U[1:13])), "CONTRACT") && caught(() -> verify_contracts!(; new_refs = (N2[1],)), "CONTRACT"))
    occ = TOML.parsefile(KD.PATH_MAPPING_FL); spm = TOML.parsefile(KD.PATH_SPECIES_FL)
    to(f) = (o = deepcopy(occ); f(o); caught(() -> verify_contracts_s96d!(; occ = o), "CONTRACT"))
    ts(f) = (o = deepcopy(spm); f(o); caught(() -> verify_contracts_s96d!(; species = o), "CONTRACT"))
    oc = "occlusion_schedule"; st = "internal_state_s4"
    t("tamper: fast-light contract t_move_light 3 / \"2\" / t_move_dark 9 / move total 178 / seg0 light 20 / seg1..4 light 19 / dark each 15 / patch_dir_tag S96-0b / move condition (S96-0b) / mode (long) / step_head_order[1] (S96-0b) / light_sum 201 / t_on 41 / t_move_light removed / t_move 10 added -> CONTRACT",
      to(o -> o[oc]["t_move_light"] = 3) && to(o -> o[oc]["t_move_light"] = "2") && to(o -> o[oc]["t_move_dark"] = 9) &&
      to(o -> o[oc]["patch_move_count_total"] = 178) && to(o -> o[oc]["patch_move_count_seg0_light"] = 20) &&
      to(o -> o[oc]["patch_move_count_seg1_to_4_light_each"] = 19) && to(o -> o[oc]["patch_move_count_dark_each"] = 15) &&
      to(o -> o[oc]["patch_dir_tag"] = "S96-0b:patch_dir") && to(o -> o[oc]["patch_move_condition"] = "s >= 1 && (s % 10 == 0)") &&
      to(o -> o[oc]["mode"] = "deterministic_5cycle_long_dark_vision_mask") &&
      to(o -> o[oc]["step_head_order"][1] = "move_patch_if_s_ge_1_and_s_mod_10_eq_0_using_seg_dir") &&
      to(o -> o[oc]["light_sum_1000"] = 201) && to(o -> o[oc]["t_on"] = 41) && to(o -> delete!(o[oc], "t_move_light")) &&
      to(o -> o[oc]["t_move"] = 10) && !to(o -> nothing))
    t("tamper: fast-light contract schema / species_id (S96-0b) / derived_from_mapping_sha256 / extra top-level key / n_cost_mem 6 / h_init [1,0,0,0] / state_row_update (fld) / q_scale 128 / index_s_E 2 / ctl move_cost_den 255 -> CONTRACT",
      to(o -> o["schema"] = "aue_2d_port_mapping_p22_occ_long_v1") && to(o -> o["species_id"] = K.SPECIES_ID_MEM) &&
      to(o -> o["derived_from_mapping_sha256"] = "0"^64) && to(o -> o["extra"] = 1) && to(o -> o[st]["n_cost_mem"] = 6) &&
      to(o -> o[st]["h_init"] = [1, 0, 0, 0]) && to(o -> o[st]["state_row_update"] = replace(o[st]["state_row_update"], "div(" => "fld(")) &&
      to(o -> o[st]["q_scale"] = 128) && to(o -> o["inputs"]["index_s_E"] = 2) &&
      to(o -> o["ctl_mapping_p22"]["move_cost_cell_per_l1_den"] = 255))
    t("tamper: fast-light species id (S96-0b) / spec_version 0.5.1 / mapping_spec_hash (S96-0b mapping) / derived_from_sha256 / allowed_organ_types / ports / budget / extra key -> CONTRACT; untouched OK",
      ts(o -> o["species_id"] = K.SPECIES_ID_MEM) && ts(o -> o["spec_version"] = "0.5.1") &&
      ts(o -> o["mapping_spec_hash"] = K.SHA_MAPPING_OCC) && ts(o -> o["derived_from_sha256"] = "0"^64) &&
      ts(o -> o["allowed_organ_types"] = ["spatial_p22_cont_lin30"]) && ts(o -> o["ports"]["inputs"] = ["s_E"]) &&
      ts(o -> o["budget"]["ops_per_step"] = 10001) && ts(o -> o["extra"] = "x") && !ts(o -> nothing))
    rd(f) = read(joinpath(LAB, "experiments", f), String)
    function flip_hex(txt)
        l = first(l for l in split(txt, '\n') if occursin(r"^[0-9a-f]{64}  ", l))
        return replace(txt, l => (l[1] == '0' ? "1" : "0") * l[2:end]; count = 1)
    end
    F24 = KD.EXISTING_FREEZES_24; lastf = "freeze-s96-0c-gs-precheck.txt"
    firstl(f) = first(l for l in split(rd(f), '\n') if occursin(r"^[0-9a-f]{64}  ", l))
    t("tamper: each of the 24 freezes with its first sha flipped -> FREEZE (24/24); 23 files / 25 files -> FREEZE; an extra entry (72) -> FREEZE; an entry dropped (70) -> FREEZE; n_entries 67 -> FREEZE; untouched OK",
      all(g -> caught(() -> verify_existing_freezes_s96d!(; read_fn = f -> f == g ? flip_hex(rd(f)) : rd(f)), "FREEZE"), F24) &&
      caught(() -> verify_existing_freezes_s96d!(; files = F24[1:23]), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96d!(; files = [F24; F24[1]]), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96d!(; read_fn = f -> f == lastf ? rd(f) * "\n" * firstl(f) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96d!(; read_fn = f -> f == lastf ? replace(rd(f), firstl(f) => ""; count = 1) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes_s96d!(; n_entries = 67), "FREEZE") &&
      verify_existing_freezes_s96d!(; read_fn = rd) == fz)
    tg(f) = (p = deepcopy(pr.gs); f(p); caught(() -> config_check(p, expected_gs()), "CONFIG"))
    td(f) = (p = deepcopy(pr.dev); f(p); caught(() -> config_check(p, expected_dev()), "CONFIG"))
    xt = "exact_integer_table"; pg = "precheck_gates"; pv = "predicted_verdict"; dd = "diagnostics_definition"
    t("tamper: gs_precheck copies with decay_1024_160 491 / last_ge256 276 / first_lt256_val 256 / rev_m490_sat 13 / rev_m1024_sat 16 / headroom_num 12 / min_dir_match 2 / synthetic_seed 969997 / 969997 not consumed / definition edited / extra key / 1.0e-9 as \"1e-9\" / ref_policy / net_par_pos 3 / h768 2 / nomask_ge10 2 / s96_0c_core sha / fast-light mapping sha / step1 entries 4 / d1 / emem / wzero flags false / section renamed -> CONFIG",
      tg(p -> p[xt]["decay_1024_160"] = 491) && tg(p -> p[xt]["decay_1024_last_ge256_step"] = 276) &&
      tg(p -> p[xt]["decay_1024_first_lt256_val"] = 256) && tg(p -> p[xt]["rev_m490_sat_step"] = 13) &&
      tg(p -> p[xt]["rev_m1024_sat_step"] = 16) && tg(p -> p[pg]["headroom_num"] = 12) &&
      tg(p -> p[pg]["min_dir_match_segments"] = 2) && tg(p -> p["meta"]["synthetic_seed"] = 969997) &&
      tg(p -> p["meta"]["consumed_s96_refused"] = CONSUMED_S96[1:6]) &&
      tg(p -> p[dd]["dark_overshoot_definition"] *= " ") && tg(p -> p["contracts"]["extra"] = "x") &&
      tg(p -> p["meta"]["ref_policy"] = "REF_MEM_S4") && tg(p -> p[pv]["predicted_net_par_pos_segments"] = 3) &&
      tg(p -> p[pv]["predicted_min_h_dk_ge_768_segments"] = 2) && tg(p -> p[pv]["predicted_nomask_fastlight_net_par_ge10_segments"] = 2) &&
      tg(p -> p["contracts"]["s96_0c_core_jl"] = "0"^64) && tg(p -> p["contracts"]["port_mapping_contract_p22_occ_fastlight_toml"] = K.SHA_MAPPING_OCC) &&
      tg(p -> p[pg]["step1_freeze_entries"] = 4) && tg(p -> p[pg]["require_d1_zero_nonempty"] = false) &&
      tg(p -> p[pg]["require_emem_null_flip_zero"] = false) && tg(p -> p[dd]["report_wzero_survival"] = false) &&
      tg(p -> p[pg]["max_cons_err"] = "1e-9") && tg(p -> (p["inherited_s96b"] = pop!(p, "contracts"))) && !tg(p -> nothing))
    fp = "p22_occ_fastlight_mem_params"
    t("tamper: dev_predictions copies with n_cost_mem 6 / light_sum 201 / t_move_light 1 / t_move_dark 9 / move total 99 / patch_dir_tag S96-0b / pick_tag S96-0c / mem_headroom_num 12 / extra key / dev seed / ref sha / d3 ceiling 12 / yoked_k_min 2 / s96_0c_core sha / fast-light species sha / 969997 not consumed / step2 entries 4 / existing freezes 23 / unchanged 17 / emem flag false -> CONFIG",
      td(p -> p[fp]["n_cost_mem"] = 6) && td(p -> p[fp]["light_sum_1000"] = 201) && td(p -> p[fp]["t_move_light"] = 1) &&
      td(p -> p[fp]["t_move_dark"] = 9) && td(p -> p[fp]["patch_move_count_total"] = 99) &&
      td(p -> p[fp]["patch_dir_tag"] = "S96-0b:patch_dir") && td(p -> p[fp]["pick_tag"] = "S96-0c:pick") &&
      td(p -> p["gates"]["mem_headroom_num"] = 12) && td(p -> p["gates"]["extra"] = 1) &&
      td(p -> p["seeds"]["dev_seeds"] = [969005, 969006, 969007, 969009]) && td(p -> p["unchanged_refs"]["s95_3a_core_jl"] = "0"^64) &&
      td(p -> p["gates"]["d3_reset_ceiling_num"] = 12) && td(p -> p[fp]["yoked_k_min"] = 2) &&
      td(p -> p["unchanged_refs"]["s96_0c_core_jl"] = "0"^64) &&
      td(p -> p["unchanged_refs"]["species_aue_2d_p22_mem_s4_fastlight_toml"] = K.SHA_SPECIES_MEM) &&
      td(p -> p["seeds"]["consumed_s96_refused"] = CONSUMED_S96[1:6]) && td(p -> p["gates"]["step2_freeze_entries"] = 4) &&
      td(p -> p["gates"]["existing_freeze_files"] = 23) && td(p -> p["gates"]["unchanged_ref_files"] = 17) &&
      td(p -> p["gates"]["require_emem_null_flip_zero"] = false) && !td(p -> nothing))
    t("tamper: Lean with a wrong expected sha -> LEAN", caught(() -> lean_check(; expected = "0"^64), "LEAN"))
    return pr
end

function schedule_tests(t)
    L = [light_at(s) for s in 0:999]
    t("light_at: sum 200, dark 800; 5 light windows 200k..200k+39 and 5 dark windows 200k+40..200k+199; == contract-rebuilt LIGHT_REF",
      sum(L) == 200 && count(==(0), L) == 800 && verify_light_schedule(light_at) && collect(K.LIGHT_REF) == L &&
      all(L[200k+1:200k+40] == ones(Int, 40) && L[200k+41:200k+200] == zeros(Int, 160) for k in 0:4) &&
      caught(() -> light_at(1000), "LIGHT") && caught(() -> light_at(-1), "LIGHT"))
    cyc = s -> light_at(mod(s + 1, 1000)); cyc2 = s -> light_at(mod(s - 1, 1000))
    lin = s -> s == 0 ? 1 : light_at(s - 1); lin2 = s -> s == 999 ? 0 : light_at(s + 1)
    say("  1-step shifts: cyclic +1 sum $(sum(cyc(s) for s in 0:999)), cyclic -1 sum $(sum(cyc2(s) for s in 0:999)), delayed sum $(sum(lin(s) for s in 0:999)), advanced sum $(sum(lin2(s) for s in 0:999))")
    t("NC: 1-step shifted schedules (cyclic +-1: sum kept 200, refused pointwise; delayed / advanced) -> LIGHT (4/4); t_on 41 / t_on 39 -> LIGHT",
      caught(() -> verify_light_schedule(cyc), "LIGHT") && caught(() -> verify_light_schedule(cyc2), "LIGHT") &&
      caught(() -> verify_light_schedule(lin), "LIGHT") && caught(() -> verify_light_schedule(lin2), "LIGHT") &&
      caught(() -> verify_light_schedule(s -> (s % 200) < 41 ? 1 : 0), "LIGHT") &&
      caught(() -> verify_light_schedule(s -> (s % 200) < 39 ? 1 : 0), "LIGHT"))
    hand(seed, g, tag) = begin
        d = zeros(Int, 5); d[1] = Int(SC.derive_u32(tag, seed, g, 0) % 4) + 1
        for k in 1:4; r = [x for x in 1:4 if x != d[k]]; d[k+1] = r[Int(SC.derive_u32(tag, seed, g, k) % 3) + 1]; end
        Tuple(d)
    end
    ds = [seg_patch_dirs_s96d(KEY, g) for g in 0:199]; dd = [make_donor_env_p22_s96d(KEY, g).seg_dirs for g in 0:199]
    pairs = Set((d[k], d[k+1]) for d in ds for k in 1:4)
    t("seg_patch_dirs_s96d (key $KEY, g 0..199) == hand (d_0 = U4 + 1, d_k = the (U3 + 1)-th of the 3 others ascending) for both tags; d_k != d_{k-1}; d_0 hist $(join([count(d -> d[1] == v, ds) for v in 1:4], "/")); all 12 ordered pairs seen; donor differs in $(count(ds .!= dd))/200",
      all(ds[g+1] == hand(KEY, g, "S96-0d:patch_dir") && dd[g+1] == hand(KEY, g, "S96-0d:donor_patch_dir") for g in 0:199) &&
      all(d[k+1] != d[k] for d in ds for k in 1:4) && all(v -> any(d -> d[1] == v, ds), 1:4) && length(pairs) == 12 &&
      count(ds .!= dd) >= 100 && all(SC.derive_u32("S96-0d:patch_dir", KEY, g, 0) != SC.derive_u32("S95-0:patch_dir", KEY, g, 0) for g in 0:64))
    db = [K.seg_patch_dirs_s96b(KEY, g) for g in 0:199]; dbd = [K.make_donor_env_p22_s96b(KEY, g).seg_dirs for g in 0:199]
    tw = [(SC.derive_u32(KD.TAGS_S96D[i], KEY, g, 1, 1), SC.derive_u32(K.TAGS_S96B[i], KEY, g, 1, 1)) for i in 1:11 for g in 0:63]
    t("tag independence: the 11 S96-0d tags (all distinct, prefix S96-0d:, suffix == the S96-0b tag's) draw different words from their S96-0b twins ($(count(x -> x[1] == x[2], tw)) / $(length(tw)) equal); patch dirs differ from S96-0b in $(count(ds .!= db))/200, donor dirs in $(count(dd .!= dbd))/200",
      length(unique(KD.TAGS_S96D)) == 11 && all(startswith(x, "S96-0d:") for x in KD.TAGS_S96D) &&
      [x[8:end] for x in KD.TAGS_S96D] == [x[8:end] for x in K.TAGS_S96B] && isempty(intersect(KD.TAGS_S96D, K.TAGS_S96B)) &&
      count(x -> x[1] == x[2], tw) == 0 && count(ds .!= db) >= 100 && count(dd .!= dbd) >= 100)
    okc = true; nseq = 0
    for d0 in 1:4, r1 in 1:3, r2 in 1:3, r3 in 1:3, r4 in 1:3
        d = [d0]; for r in (r1, r2, r3, r4); push!(d, r >= d[end] ? r + 1 : r); end
        dirs = Tuple(d)::NTuple{5,Int}; cs = patch_centers_p22_occ_fastlight(dirs); mc = move_counts(cs); nseq += 1
        dx0, dy0 = SC.DIRS[dirs[1]]
        okc &= mc.total == 179 && mc.light == [19, 20, 20, 20, 20] && mc.dark == fill(16, 5) && cs[1] == (mod(12 + dx0, 24), mod(12 + dy0, 24))
        okc &= [s for s in 0:39 if s >= 1 && cs[s+1] != cs[s]] == collect(2:2:38)
        okc &= all([s for s in 200k:200k+39 if cs[s+1] != cs[s]] == collect(200k:2:200k+38) for k in 1:4)
        okc &= all([s for s in 200k+40:200k+199 if cs[s+1] != cs[s]] == collect(200k+40:10:200k+190) for k in 0:4)
        for s in 1:999
            mv = cs[s+1] != cs[s]
            okc &= mv == ((s % 200) < 40 ? s % 2 == 0 : s % 10 == 0)
            mv && (okc &= cs[s+1] == (mod(cs[s][1] + SC.DIRS[dirs[div(s, 200)+1]][1], 24), mod(cs[s][2] + SC.DIRS[dirs[div(s, 200)+1]][2], 24)))
        end
    end
    t("patch_centers_p22_occ_fastlight over all $nseq valid direction sequences: 179 moves (seg 0 light 19 at s = 2, 4, ..., 38; light 20 x 4 at 200k, ..., 200k + 38; dark 16 x 5 at 200k + 40, ..., 200k + 190), INIT_OFFSET 1 along d_0, each move 1 cell along d[div(s, 200) + 1] (heads 200, 400, 600, 800 along d_1..d_4); every step's move condition checked",
      okc && nseq == 324 && (KD.T_MOVE_LIGHT, KD.T_MOVE_DARK, KD.N_MOVES_FL) == (2, 10, 179))
    cl = patch_centers_p22_occ_fastlight((1, 3, 2, 4, 1)); cb = K.patch_centers_p22_occ_long((1, 3, 2, 4, 1))
    t("NC: the S96-0b occ-long schedule (99 moves) differs from the fast-light one for the same dirs; move counts of a centre list with one move removed != 179",
      move_counts(cb).total == 99 && cl != cb && cl[1] == cb[1] &&
      move_counts([cl[1:990]; fill(cl[990], 10)]).total == 178)
    t("NC: direction sequences with a repeat / 0 / 5 -> PATCH",
      caught(() -> patch_centers_p22_occ_fastlight((1, 1, 2, 3, 4)), "PATCH") && caught(() -> patch_centers_p22_occ_fastlight((0, 1, 2, 3, 4)), "PATCH") &&
      caught(() -> patch_centers_p22_occ_fastlight((1, 2, 3, 4, 5)), "PATCH"))
    e = make_env_p22_occ_fastlight(KEY, 3); ed = make_donor_env_p22_s96d(KEY, 3)
    t("make_env_p22_occ_fastlight (key $KEY, g 3): env.dirs == seg_dirs[1:4], centers == patch_centers_p22_occ_fastlight, sites == patch_sites; seg_dir_at 0/199/200/999 == d_0/d_0/d_1/d_4; donor env from the donor tag; base_env",
      e.env.dirs == e.seg_dirs[1:4] && e.env.centers == patch_centers_p22_occ_fastlight(e.seg_dirs) &&
      e.env.sites == [SC.patch_sites(c) for c in e.env.centers] && e.env.seed == KEY && e.env.g == 3 &&
      (seg_dir_at(e, 0), seg_dir_at(e, 199), seg_dir_at(e, 200), seg_dir_at(e, 999)) == (e.seg_dirs[1], e.seg_dirs[1], e.seg_dirs[2], e.seg_dirs[5]) &&
      ed.seg_dirs == seg_patch_dirs_s96d(KEY, 3; tag = "S96-0d:donor_patch_dir") && base_env(e) === e.env && base_env(e.env) === e.env)
    eu = make_env_p22_fastlight_unmasked(KEY, 3)
    t("make_env_p22_fastlight_unmasked (key $KEY, g 3) is a plain SC.Env with the fast-light centres / sites / dirs (== base_env of the OccEnv)",
      eu isa SC.Env && !(eu isa OccEnv) && eu.centers == e.env.centers && eu.sites == e.env.sites && eu.dirs == e.env.dirs &&
      eu.seed == KEY && eu.g == 3)
    ks = [yoked_mem_k_s96d(KEY, g, sl) for g in 0:64 for sl in 1:24]
    t("yoked_mem_k == derive_u32(S96-0d:yoked_k) % 4 + 1, in 1..4, all 4 values seen ($(join([count(==(k), ks) for k in 1:4], "/")))",
      all(k -> 1 <= k <= 4, ks) && all(k -> k in ks, 1:4) &&
      yoked_mem_k_s96d(KEY, 3, 7) == Int(SC.derive_u32("S96-0d:yoked_k", KEY, 3, 7) % 4) + 1 &&
      count(((g, sl),) -> yoked_mem_k_s96d(KEY, g, sl) != K.yoked_mem_k(KEY, g, sl), [(g, sl) for g in 0:64 for sl in 1:24]) >= 900)
    ok = true
    for k in 1:4
        f = s -> yoked_mem_src_idx(s, k)
        ok &= verify_yoked_mem_phase(f, light_at)
        ok &= [f(s) for s in 0:999] == [(s + 200k) % 1000 for s in 0:999] && sort([f(s) for s in 0:999]) == collect(0:999) &&
              all(f(s) != s for s in 0:999)
    end
    t("src_idx (k 1..4) == (s + 200 k) % 1000: a bijection of 0..999 without fixed point; light(src(s)) === light(s) on all 1000; k 0 / 5 and s 1000 -> YOKED-MEM",
      ok && caught(() -> yoked_mem_src_idx(1000, 1), "YOKED-MEM") && caught(() -> yoked_mem_src_idx(5, 0), "YOKED-MEM") &&
      caught(() -> yoked_mem_src_idx(5, 5), "YOKED-MEM"))
    nc = true
    for k in 1:4
        f = s -> yoked_mem_src_idx(s, k)
        nc &= caught(() -> verify_yoked_mem_phase(s -> mod(f(s) + 1, 1000)), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase(s -> mod(f(s) - 1, 1000)), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase(s -> mod(f(s) + 100, 1000)), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase(s -> f(s) + 1000), "YOKED-MEM")
    end
    t("NC: src_idx shifted +1 / -1 / half a period (+100) and out of range (k 1..4) -> YOKED-MEM", nc)
    h = HState[(Int16(s % 7), Int16(-(s % 5)), Int16(s % 1024), Int16(-(s % 1024))) for s in 0:999]
    hy = shifted_h_self_s96d(h, KEY, 0, 1); k1 = yoked_mem_k_s96d(KEY, 0, 1)
    t("shifted_h_self == h_rec[src_idx(s, k = $k1) + 1] on all 1000 steps (k from (key, 0, 1)); length 999 refused",
      hy == [h[yoked_mem_src_idx(s, k1)+1] for s in 0:999] && caught(() -> shifted_h_self_s96d(h[1:999], KEY, 0, 1), "YOKED-MEM"))
end

# The exact integer table of REF_MEM_S4_ORTH0 (state row E driven by the vision column only).
function s4_table()
    stE(h, v) = eval_lin90_s4(REF_MEM_S4_ORTH0, (v[1], v[2], v[3], v[4], 0), h)[2]
    seq(h0, v, n) = (h = (Int16(h0), Int16(0), Int16(0), Int16(0)); out = Int[]; for _ in 1:n; h = stE(h, v); push!(out, Int(h[1])); end; out)
    rp = seq(-1024, (1, 0, 0, 0), 40); rm = seq(1024, (0, 1, 0, 0), 40); bu = seq(0, (1, 0, 0, 0), 40)
    r4 = seq(-490, (1, 0, 0, 0), 40); dec = seq(1024, (0, 0, 0, 0), 400)
    fl = findfirst(>(0), rp); th = findfirst(>=(256), rp); sat = findfirst(==(1024), bu)
    f4 = findfirst(>(0), r4); t4 = findfirst(>=(256), r4); lt = findfirst(<(256), dec)
    flm = findfirst(<(0), rm); thm = findfirst(<=(-256), rm)
    thr = findfirst(hd -> eval_lin90_s4(REF_MEM_S4_ORTH0, (0, 0, 0, 0, 1), (Int16(hd), Int16(0), Int16(0), Int16(0)))[1][1] == 1, -1024:1024)
    return (tab = Dict("decay_1024_160" => dec[160], "decay_1024_last_ge256_step" => findlast(>=(256), dec),
                       "decay_1024_first_lt256_step" => lt, "decay_1024_first_lt256_val" => dec[lt],
                       "rev_m490_sign_flip_step" => f4, "rev_m490_sign_flip_val" => r4[f4], "rev_m490_thresh_step" => t4,
                       "rev_m490_thresh_val" => r4[t4], "rev_m490_sat_step" => findfirst(==(1024), r4),
                       "rev_m1024_sat_step" => findfirst(==(1024), rp), "decay_768_160" => seq(768, (0, 0, 0, 0), 160)[end],
                       "decay_512_160" => seq(512, (0, 0, 0, 0), 160)[end], "rev_m1024_step5" => rp[5], "rev_m1024_sign_flip_step" => fl,
                       "rev_m1024_sign_flip_val" => rp[fl], "rev_m1024_thresh_step" => th, "rev_m1024_thresh_val" => rp[th],
                       "buildup_0_step2" => bu[2], "buildup_0_step3" => bu[3], "buildup_0_sat_step" => sat, "buildup_0_sat_val" => bu[sat],
                       "dark_pursuit_threshold" => (-1024:1024)[thr]),
            sym = (flm, rm[flm], thm, rm[thm]), rp = rp, bu = bu, r4 = r4, dec = dec)
end

function lin90_tests(t, prg)
    ins = all_inputs(); ext = ext_states(); mids = mid_states()
    nz = [(r, j, Int(REF_MEM_S4_ORTH0[lin90_idx(r, j)])) for r in 1:9 for j in 1:10 if REF_MEM_S4_ORTH0[lin90_idx(r, j)] != 0]
    want = Set{Tuple{Int,Int,Int}}()
    for d in 1:4
        for j in 1:4; push!(want, (d, j, j == d ? 1024 : -128)); end
        push!(want, (5 + d, d, 128)); push!(want, (5 + d, KC.opp_dir(d), -128))
        push!(want, (5 + d, 6 + d, 255)); push!(want, (d, 5, 192)); push!(want, (d, 6, -224)); push!(want, (d, 6 + d, 32))
    end
    t("REF_MEM_S4_ORTH0: the 40 non-zero weights are exactly r1.1 §1 P2 (rows 6..9: +128 own / -128 opposite / 0 the 2 orthogonal / +255 own state; +1024/-128/+192/-224/+32 rows 1..4; row 5 zero)",
      length(nz) == 40 && Set(nz) == want && all(REF_MEM_S4_ORTH0[lin90_idx(5, j)] == 0 for j in 1:10) && validate_lin90(REF_MEM_S4_ORTH0) &&
      all(REF_MEM_S4_ORTH0[lin90_idx(5 + d, j)] == 0 for d in 1:4 for j in KC.perp_dirs(d)))
    t("REF_MEM_S4_ORTH0 action rows 1..5 == REF_MEM_S4 action rows 1..5 (50 weights); state rows differ from REF_MEM_S4 exactly at the 8 orthogonal entries (-128 -> 0)",
      all(REF_MEM_S4_ORTH0[i] == REF_MEM_S4[i] for i in 1:50) &&
      Set(i for i in 51:90 if REF_MEM_S4_ORTH0[i] != REF_MEM_S4[i]) == Set(lin90_idx(5 + d, j) for d in 1:4 for j in KC.perp_dirs(d)) &&
      all(REF_MEM_S4[lin90_idx(5 + d, j)] == -128 for d in 1:4 for j in KC.perp_dirs(d)))
    tb = s4_table(); pt = prg["exact_integer_table"]
    for k in sort(collect(keys(pt))); say(@sprintf("  %-26s computed %6d  predicted %6d", k, tb.tab[k], pt[k])); end
    say("  reversal from -1024 (+128/step) steps 1..10: $(tb.rp[1:10]); buildup from 0 steps 1..9: $(tb.bu[1:9]); from +1024 (-128/step): sign flip step $(tb.sym[1]) ($(tb.sym[2])), threshold step $(tb.sym[3]) ($(tb.sym[4]))")
    say("  reversal from -490 (+128/step) steps 1..12: $(tb.r4[1:12]); 1024 dark decay: step 160 $(tb.dec[160]), step 277 $(tb.dec[277]), step 278 $(tb.dec[278])")
    t("exact integer table: all $(length(pt)) entries of [exact_integer_table] == the computed values (div toward zero); +1024 with -128/step symmetric (step 8: -19, step 10: -273)",
      all(tb.tab[k] == pt[k] for k in keys(pt)) && length(pt) == 22 && Set(keys(tb.tab)) == Set(keys(pt)) &&
      tb.sym == (8, -19, 10, -273) && issorted(tb.dec; rev = true) && tb.dec[278] == 255 && all(>=(256), tb.dec[1:277]))
    lo = typemax(Int); hi_o = typemin(Int); hi_s = typemin(Int); okh = true; oksem = true
    for x in ins, h in ext
        u = lin90_u_s4(REF_MEM_S4_ORTH0, x, h); c, _ = eval_lin90_s4(REF_MEM_S4_ORTH0, x, h); v = vis4(x)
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
    t("REF_MEM_S4_ORTH0 action rows on all 512 (32 inputs x extremal h): light s_d = 1 min +288, light s_d = 0 max -32, dark sated max -96, dark hungry == -32 + h_d/8; ctl = vis (vis != 0), [h_d >= 256] (dark, hungry), 0 (dark, sated); brake 0",
      lo == 288 && hi_o == -32 && hi_s == -96 && okh && oksem)
    okd = all(begin
                  hh = ntuple(m -> Int16(m == d ? hd : 0), 4)
                  c1 = eval_lin90_s4(REF_MEM_S4_ORTH0, (0, 0, 0, 0, 1), hh)[1]; c0 = eval_lin90_s4(REF_MEM_S4_ORTH0, (0, 0, 0, 0, 0), hh)[1]
                  c1 == ntuple(m -> m == d && hd >= 256 ? 1 : 0, 5) && c0 == (0, 0, 0, 0, 0)
              end for d in 1:4 for hd in -1024:1024)
    t("REF_MEM_S4_ORTH0 dark pursuit on every h_d in -1024..1024 (d = 1..4, others 0): hungry ctl_d == [h_d >= 256], sated (0,0,0,0,0)", okd)
    st_ok = all(begin
                    u = lin90_u_s4(REF_MEM_S4_ORTH0, x, h); _, hn = eval_lin90_s4(REF_MEM_S4_ORTH0, x, h); v = vis4(x)
                    all(Int(hn[d]) == clamp(div(256 * (128 * v[d] - 128 * v[KC.opp_dir(d)]) + 255 * Int(h[d]), 256), -1024, 1024) &&
                        u[5+d] == 256 * (128 * v[d] - 128 * v[KC.opp_dir(d)]) + 255 * Int(h[d]) for d in 1:4)
                end for x in ins for h in [ext; mids])
    t("REF_MEM_S4_ORTH0 state rows on 32 inputs x 80 states: u = 256 (128 s_d - 128 s_opp(d)) + 255 h_d, h' = clamp(div(u, 256))", st_ok)
    Ws = [REF_MEM_S4_ORTH0, REF_MEM_S4, W90_ZERO, W_REF90, (make_listed_nomem(b) for b in LISTED_NOMEM_18)...,
          (mutate_lin90_s96d(REF_MEM_S4_ORTH0, KEY, 0, 1, k; force_act = true, force_mem = true)[1] for k in 1:10)...,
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
      caught(() -> eval_lin90_s4(REF_MEM_S4_ORTH0, (2, 0, 0, 0, 0), K.H0), "LIN90") &&
      caught(() -> eval_lin90_s4(REF_MEM_S4_ORTH0, (0, 0, 0, 0, 0), (Int16(0), Int16(1025), Int16(0), Int16(0))), "LIN90") &&
      caught(() -> eval_lin90_s4(REF_MEM_S4_ORTH0, (0, 0, 0, 0, 0), (Int16(-1025), Int16(0), Int16(0), Int16(0))), "LIN90") &&
      caught(() -> eval_lin90_s4(REF_MEM_S4_ORTH0, (0, 0, 0, 0, 0), (0, 0, 0, 0)), "LIN90") && caught(() -> validate_lin90(bad), "LIN90") &&
      caught(() -> mutate_lin90_s96d(bad, KEY, 0, 1, 1), "LIN90") && caught(() -> validate_lin90(W_ZERO), "LIN90") &&
      caught(() -> lin90_idx(10, 1), "LIN90") && caught(() -> lin90_idx(1, 11), "LIN90"))
end

function mutation_tests(t)
    P = REF_MEM_S4_ORTH0
    ga(k) = SC.derive_u32("S96-0d:mut_act_gate", KEY, 0, 1, k); gm(k) = SC.derive_u32("S96-0d:mut_mem_gate", KEY, 0, 1, k)
    na = 0; nmm = 0; nb = 0; eqv = true; rows_ok = true; alg = true; os = zeros(Int, 5); rs = zeros(Int, 4)
    for k in 1:1000
        Wc, i = mutate_lin90_s96d(P, KEY, 0, 1, k)
        eqv &= i.act == ((ga(k) >> 30) == 0) && i.mem == ((gm(k) >> 30) == 0)
        na += i.act; nmm += i.mem; nb += i.act && i.mem
        if i.act
            os[i.o] += 1
            alg &= i.o == S952Core.draw_row_from(att -> SC.derive_u32("S96-0d:mut_act_row", KEY, 0, 1, k, att))[1]
        else
            alg &= i.o == 0
        end
        if i.mem
            rs[i.r-5] += 1
            alg &= i.r == 6 + Int(SC.derive_u32("S96-0d:mut_mem_row", KEY, 0, 1, k) % 4)
        else
            alg &= i.r == 0
        end
        (i.act || i.mem) || (alg &= Wc === P)
        rows_ok &= all(Wc[lin90_idx(r, j)] == P[lin90_idx(r, j)] for r in 1:9 if r != i.o && r != i.r for j in 1:10) &&
                   (i.o == 0 || 1 <= i.o <= 5) && (i.r == 0 || 6 <= i.r <= 9)
    end
    t("gates: act == ((u_act >> 30) == 0), mem == ((u_mem >> 30) == 0) on 1000 trials; act $na, mem $nmm (in [190, 310]), both $nb (independent, in [30, 100])",
      eqv && 190 <= na <= 310 && 190 <= nmm <= 310 && 30 <= nb <= 100)
    t("rows: action row o == S952Core.draw_row_from(S96-0d:mut_act_row) in 1..5 ($(join(os, "/"))); memory row r == 6 + u % 4 in 6..9 ($(join(rs, "/"))); others unchanged",
      alg && rows_ok && all(>(0), os) && all(>(0), rs))
    u4 = [Int(SC.derive_u32("S96-0d:mut_mem_row", KEY, 1, 2, k) % 4) for k in 1:4000]
    t("U4: 2^32 % 4 == 0 (no rejection needed); 4000 draws per value $(join([count(==(v), u4) for v in 0:3], "/")) (in [900, 1100])",
      UInt64(2)^32 % 4 == 0 && all(900 <= count(==(v), u4) <= 1100 for v in 0:3))
    # hand recomputation of one forced child (both rows)
    Wc, i = mutate_lin90_s96d(W90_ZERO, KEY, 2, 3, 4; force_act = true, force_mem = true)
    ihd(tag, r, j) = sum(S952Core.draw_u33_from(att -> SC.derive_u32(tag, KEY, 2, 3, 4, r, j, m, att))[1] for m in 1:4)
    t("forced child == hand Irwin-Hall (IH_K 4, U33 - 16) on its action row $(i.o) (S96-0d:mut_act_val) and memory row $(i.r) (S96-0d:mut_mem_val)",
      i.act && i.mem && all(Wc[lin90_idx(i.o, j)] == ihd("S96-0d:mut_act_val", i.o, j) for j in 1:10) &&
      all(Wc[lin90_idx(i.r, j)] == ihd("S96-0d:mut_mem_val", i.r, j) for j in 1:10) &&
      all(abs(Wc[lin90_idx(r, j)]) <= 64 for r in (i.o, i.r) for j in 1:10))
    cl = true
    for k in 1:30, v in (Int16(1024), Int16(-1024))
        W0c, i0 = mutate_lin90_s96d(W90_ZERO, KEY, 3, 2, k; force_act = true, force_mem = true)
        Wc, i1 = mutate_lin90_s96d(ntuple(_ -> v, 90), KEY, 3, 2, k; force_act = true, force_mem = true)
        cl &= i0 == i1 && all(-1024 <= x <= 1024 for x in Wc) &&
              all(Wc[lin90_idx(r, j)] == clamp(Int(v) + Int(W0c[lin90_idx(r, j)]), -1024, 1024) for r in (i1.o, i1.r) for j in 1:10)
    end
    t("+-1024 clamp: all-1024 / all-(-1024) parents stay in range, mutated rows == clamp(W + d)", cl)
    fa = all(mutate_lin90_s96d(P, KEY, 0, 1, k; force_act = true)[2].act for k in 1:50)
    fm = all(mutate_lin90_s96d(P, KEY, 0, 1, k; force_mem = true)[2].mem for k in 1:50)
    t("force_act / force_mem always mutate their part", fa && fm)
    g9 = [ga(k) for k in 1:200]; g3 = [SC.derive_u32("S95-3a:mut_gate", KEY, 0, 1, k) for k in 1:200]
    gb = [SC.derive_u32("S96-0b:mut_act_gate", KEY, 0, 1, k) for k in 1:200]
    ndiff = count(k -> mutate_lin90_s96d(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1] !=
                       K.mutate_lin90_s96b(P, KEY, 0, 1, k; force_act = true, force_mem = true)[1], 1:100)
    t("tag independence: S96-0d:mut_act_gate vs S96-0d:mut_mem_gate vs S95-3a:mut_gate vs S96-0b:mut_act_gate words differ (200 draws); forced children of mutate_lin90_s96d != mutate_lin90_s96b ($ndiff/100); 11 distinct S96-0d tags",
      count(g9 .== [gm(k) for k in 1:200]) == 0 && count(g9 .== g3) == 0 && count(g9 .== gb) == 0 && ndiff == 100 &&
      length(unique(KD.TAGS_S96D)) == 11 && all(startswith(x, "S96-0d:") for x in KD.TAGS_S96D))
end

function probe_tests(t)
    Q = Rational{BigInt}
    E = (1, 0, 0, 0); Wd = (0, 1, 0, 0); S = (0, 0, 1, 0); N = (0, 0, 0, 1); Z = (0, 0, 0, 0)
    R = REF_MEM_S4_ORTH0
    p1 = probe_mem_history_axes(R, [(E, 0) for _ in 1:3], 1)
    p0 = probe_mem_history_axes(R, [(E, 0) for _ in 1:2], 1)
    p2 = probe_mem_history_axes(R, [(E, 0) for _ in 1:3], 0)
    p3 = probe_mem_history_axes(R, [(S, 1), (S, 1), (S, 1), (Z, 1)], 1)
    p4 = probe_mem_history_axes(R, [(E, 0), (Wd, 0)], 1)
    p5 = probe_mem_history_axes(R, [((1, 0, 1, 0), 0) for _ in 1:3], 1)
    p6 = probe_mem_history_axes(R, [[(N, 0) for _ in 1:9]; [(E, 0) for _ in 1:31]], 1)
    say("  hand table REF_MEM_S4_ORTH0: [E x3] si1 -> y $(p1.x.y) swapX $(p1.x.y_swap); [E x2] -> y $(p0.x.y); [S x3, 0] si1 -> y $(p3.y.y) swapY $(p3.y.y_swap); [N x9, E x31] -> y $(p6.x.y) X $(p6.x.y_swap) Y $(p6.y.y_swap)")
    t("E_mem' hand: REF_MEM_S4_ORTH0 [E x3] si 1 (h_E 382): y (1,0), swapX (-1,0): x flip 1 dir +1 equiv 1, y-axis excluded (bias 0)",
      p1.bias == (3, 0) && p1.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 0), y_swap = (-1, 0)) && !p1.y.included)
    t("E_mem' hand: [E x2] si 1 (h_E 255 < 256) -> y = y_swap = (0,0): flip 0 dir 0; [E x3] si 0 (sated) -> (0,0): flip 0 dir 0",
      p0.x == (included = true, flip = 0, dir = 0, equiv = 1, y = (0, 0), y_swap = (0, 0)) &&
      p2.x == (included = true, flip = 0, dir = 0, equiv = 1, y = (0, 0), y_swap = (0, 0)))
    t("E_mem' hand: [S x3, 0] si 1 (h_S 382 -> 380 through the zero head) -> y (0,1), swapY (0,-1): y flip 1 dir +1 equiv 1; x excluded",
      p3.y == (included = true, flip = 1, dir = 1, equiv = 1, y = (0, 1), y_swap = (0, -1)) && !p3.x.included)
    t("E_mem' hand: symmetric [E, W] -> both axes excluded; [E+S x3] (ORTH0: h_E = h_S = 382, no cross-axis cancel) -> y (1,1), swapX (-1,1), swapY (1,-1): both axes flip 1 dir +1 equiv 1",
      !p4.x.included && !p4.y.included && p4.bias == (0, 0) &&
      p5.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 1), y_swap = (-1, 1)) &&
      p5.y == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 1), y_swap = (1, -1)))
    t("E_mem' hand: 40-step [N x9, E x31] (ORTH0: h_N decays from 1024 but stays >= 256, h_E saturates) -> y (1,-1); swapX (-1,-1) flip 1 dir +1 equiv 1; swapY [S x9, E x31] -> (1,1) flip 1 dir +1 equiv 1",
      p6.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, -1), y_swap = (-1, -1)) &&
      p6.y == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, -1), y_swap = (1, 1)))
    anti = collect(R)
    for d in 1:4; opp = isodd(d) ? d + 1 : d - 1; anti[lin90_idx(d, 6 + d)] = 0; anti[lin90_idx(d, 6 + opp)] = 32; end
    WA = Tuple(anti)::K.Lin90
    pa = probe_mem_history_axes(WA, [(E, 0) for _ in 1:3], 1)
    t("E_mem' hand: anti-memory W (reads the opposite state) [E x3] si 1 -> y (-1,0), swapX (1,0): flip 1 dir -1 equiv 1",
      pa.x == (included = true, flip = 1, dir = -1, equiv = 1, y = (-1, 0), y_swap = (1, 0)))
    hists = [([(E, 0) for _ in 1:3], 1), ([(S, 1), (S, 1), (S, 1), (Z, 1)], 1), ([((1, 0, 1, 0), 0) for _ in 1:3], 1),
             ([(Wd, 1), (Wd, 0), (S, 0), (S, 1), (S, 0)], 1)]
    rz = all(begin
                 p = probe_mem_history_axes(W, h, si; mem_mode = mm)
                 p.x.flip == 0 && p.y.flip == 0 && p.x.dir == 0 && p.y.dir == 0
             end for (W, mm) in ((R, :reset), (WA, :reset), (W90_ZERO, :live), (make_listed_nomem(:E), :live),
                                 (make_listed_nomem(:intero_NE), :live)) for (h, si) in hists)
    pe = probe_mem_history_axes(make_listed_nomem(:E), [(E, 0) for _ in 1:3], 1)
    t("E_mem' hand: MEM_RESET (REF_MEM_S4_ORTH0, anti) / W90_ZERO / listed :E / :intero_NE -> flip 0, dir 0 on 4 histories; listed :E y (1,0) not equivariant",
      rz && pe.x.y == (1, 0) && pe.x.equiv == 0)
    t("E_mem' refusals: 41-step history, mem_mode :yoked, s_intero 2 -> PROBE",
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

# ================================================================ REF_MEM_S4_ORTH0: 2-axis antisymmetry, boundary, diagnostics (§1 P2, P3)
hst(a...) = Tuple(Int16.(a))::HState
# State trajectory of W from H0 over (vision, s_intero) heads (pure function, no episode).
function h_series(W, seq)
    h = K.H0; out = HState[]
    for (v, si) in seq; _, h = eval_lin90_s4(W, (v..., si), h); push!(out, h); end
    return out
end
# A synthetic 1000-head MemResult on an OccEnv (pure eval_lin90_s4 rollout, no World, no episode): light heads see vis_fn(s, d_k).
function synth_result(W, e, vis_fn; steps = SC.T_GEN, si = 1)
    vis = NTuple{4,Int}[]; hin = HState[]; hcur = HState[]; ctl = NTuple{5,Int}[]; vel = NTuple{2,Int}[]; h = K.H0
    for s in 0:steps-1
        v = light_at(s) == 1 ? vis_fn(s, seg_dir_at(e, s)) : (0, 0, 0, 0)
        c, hn = eval_lin90_s4(W, (v..., si), h)
        push!(vis, v); push!(hin, h); push!(hcur, hn); push!(ctl, c); push!(vel, ctl_to_vel(c)); h = hn
    end
    ep = SC.EpResult("SYNTH", steps, SC.SporeRec[], 0, vis, 0.0, SC.Metrics(), "", 0)
    return MemResult(ep, C3.MoveStats(), vel, vis, fill(si, steps), hin, hcur, ctl, 0, nothing)
end
with_h(r::MemResult, field::Symbol, s::Int, h::HState) =
    (v = copy(getfield(r, field)); v[s+1] = h;
     MemResult(r.ep, r.ms, r.vel_cmd, r.vis_obs, r.intero, field === :h_in ? v : r.h_in, field === :h_cur ? v : r.h_cur, r.ctl, r.restarts, r.diag))
onehot(ds...) = Tuple(Int(d in ds) for d in 1:4)::NTuple{4,Int}
# An independent dark command count over the heads in rng: Dict class => count (written apart from orth0_ext_diag).
function dark_counts(r::MemResult, e, rng)
    cnt = Dict(:diag => 0, :pos => 0, :neg => 0, :perp => 0, :zero => 0)
    for s in rng
        (s < r.ep.steps && light_at(s) == 0) || continue
        dk = seg_dir_at(e, s); vc = r.vel_cmd[s+1]
        cls = vc == (0, 0) ? :zero : (vc[1] != 0 && vc[2] != 0) ? :diag : vc == SC.DIRS[dk] ? :pos : vc == SC.DIRS[KC.opp_dir(dk)] ? :neg : :perp
        cnt[cls] += 1
    end
    return cnt
end
dc_tuple(x) = (x.dark_diag_cmd_steps, x.dark_par_pos_cmd_steps, x.dark_par_neg_cmd_steps, x.dark_perp_only_cmd_steps, x.dark_zero_cmd_steps)
dc_tuple(c::Dict) = (c[:diag], c[:pos], c[:neg], c[:perp], c[:zero])

function orth0_tests(t)
    R = REF_MEM_S4_ORTH0; ins = all_inputs(); H0 = K.H0
    # (1) multi-direction simultaneous ON from H0, one step
    one(v) = eval_lin90_s4(R, (v..., 0), H0)[2]
    m5 = [one(onehot(1)), one(onehot(1, 4)), one(onehot(1, 2)), one(onehot(1, 2, 4)), one(onehot(1, 2, 3, 4))]
    say("  from H0 one step: E $(Int.(m5[1])), E+N $(Int.(m5[2])), E+W $(Int.(m5[3])), E+W+N $(Int.(m5[4])), E+W+S+N $(Int.(m5[5]))")
    t("multi-direction ON from H0 (1 step): E -> (+128,-128,0,0), E+N -> (+128,-128,-128,+128), E+W -> 0, E+W+N -> (0,0,-128,+128), E+W+S+N -> 0; all 32 inputs: h' == 128 (s_E - s_W, s_W - s_E, s_S - s_N, s_N - s_S) (symmetric versions)",
      m5 == [hst(128, -128, 0, 0), hst(128, -128, -128, 128), hst(0, 0, 0, 0), hst(0, 0, -128, 128), hst(0, 0, 0, 0)] &&
      all(eval_lin90_s4(R, x, H0)[2] == hst(128 * (x[1] - x[2]), 128 * (x[2] - x[1]), 128 * (x[3] - x[4]), 128 * (x[4] - x[3])) for x in ins) &&
      all(one(onehot(d)) == Tuple(Int16(j == d ? 128 : j == KC.opp_dir(d) ? -128 : 0) for j in 1:4) for d in 1:4) &&
      all(one(onehot(d, p)) == Tuple(Int16(j == d || j == p ? 128 : j == KC.opp_dir(d) || j == KC.opp_dir(p) ? -128 : 0) for j in 1:4)
          for d in 1:4 for p in KC.perp_dirs(d)))
    t("opp_dir / perp_dirs: E<->W, S<->N; E/W -> (S, N), S/N -> (E, W); 0 / 5 -> DIR",
      [KC.opp_dir(d) for d in 1:4] == [2, 1, 4, 3] && [KC.perp_dirs(d) for d in 1:4] == [(3, 4), (3, 4), (1, 2), (1, 2)] &&
      caught(() -> KC.opp_dir(0), "DIR") && caught(() -> KC.perp_dirs(5), "DIR"))
    # (2) the dark hungry boundary on the real command path
    others = (0, 255, -255, 256, -256, 1024, -1024)
    okb = true; nb = 0
    for d in 1:4, hd in (248, 249, 255, 256), ho in (0, -hd), a in others, b in others
        hv = zeros(Int, 4); hv[d] = hd; hv[KC.opp_dir(d)] = ho; (p1, p2) = KC.perp_dirs(d); hv[p1] = a; hv[p2] = b
        h = Tuple(Int16.(hv))::HState
        for W in (R, REF_MEM_S4)
            c1 = eval_lin90_s4(W, (0, 0, 0, 0, 1), h); c1r = eval_lin90_s4_ref(W, (0, 0, 0, 0, 1), h)
            c0 = eval_lin90_s4(W, (0, 0, 0, 0, 0), h)
            u = lin90_u_s4(W, (0, 0, 0, 0, 1), h)
            okb &= c1 == c1r && c1[1][d] == Int(hd >= 256) && u[d] == -8192 + 32 * hd && c0[1][d] == 0; nb += 1
        end
    end
    t("dark hungry boundary on eval_lin90_s4 and eval_lin90_s4_ref ($nb cases: d = 1..4, h_d in {248, 249, 255, 256}, h_opp in {0, -h_d}, orthogonal pairs from {0, +-255, +-256, +-1024}, ORTH0 and S4): u_d == -8192 + 32 h_d; ctl_d == 0 for 248/249/255, 1 for 256 (== DIR_MATCH_MIN_H); sated 0",
      okb && K.DIR_MATCH_MIN_H == 256)
    # (3) the 2 evaluation paths bit for bit over negative u and +-1024 saturation
    hv = (-1024, -1023, -700, -513, -257, -255, -129, -1, 0, 1, 129, 255, 256, 700, 1023, 1024)
    st = [Tuple(Int16.((a, b, c, d)))::HState for a in hv for b in hv[1:3:end] for c in hv for d in hv[2:3:end]]
    nneg = 0; nsat = 0; okp = true
    for W in (R, REF_MEM_S4), x in ins, h in st
        a = eval_lin90_s4(W, x, h); okp &= a == eval_lin90_s4_ref(W, x, h)
        u = lin90_u_s4(W, x, h)
        for r in 6:9
            (u[r] < 0 && u[r] % 256 != 0) && (nneg += 1)
            abs(div(u[r], 256)) > 1024 && (nsat += 1)
        end
    end
    t("eval_lin90_s4 == eval_lin90_s4_ref bit for bit on $(2 * 32 * length(st)) evaluations (ORTH0, S4) incl. $nneg state rows with negative non-multiple-of-256 u and $nsat beyond +-1024 (clamped); H0 == (0,0,0,0)",
      okp && nneg > 0 && nsat > 0 && H0 === hst(0, 0, 0, 0))
    # (4) E_mem' 2-axis independence and orthogonal saturation
    EN = onehot(1, 4); WN = onehot(2, 4); Wo = onehot(2)
    seq = [[(EN, 0) for _ in 1:10]; [(WN, 0) for _ in 1:12]; [(Wo, 0) for _ in 1:12]]
    hs = h_series(R, seq)
    xs(hh) = [(h[1], h[2]) for h in hh]; ys(hh) = [(h[3], h[4]) for h in hh]
    ymod = [(v[1] == 1 ? onehot(1, 3) : v[2] == 1 && v[4] == 1 ? onehot(2) : onehot(2, 3), si) for (v, si) in seq]  # Y inputs changed
    xmod = [(v[4] == 1 ? onehot(4) : onehot(1), si) for (v, si) in seq]                                              # X inputs changed
    say("  E_mem' orth saturation [E+N x10, W+N x12, W x12]: h at 9 $(Int.(hs[9])), at 22 $(Int.(hs[22])), at 34 $(Int.(hs[34]))")
    pa = probe_mem_history_axes(R, seq, 1)
    say("  probe_mem_history_axes(ORTH0, seq, 1): bias $(pa.bias), y $(pa.x.y), swapX $(pa.x.y_swap), swapY $(pa.y.y_swap)")
    t("E_mem' 2-axis: E+N x9 saturates both axes (+1024,-1024,-1024,+1024); (i) h_W === -h_E and h_N === -h_S on all 34 steps; (ii) Y inputs changed -> X series identical, X inputs changed -> Y series identical; (iii) probe x and y: flip 1, dir +1, equiv 1",
      hs[9] == hst(1024, -1024, -1024, 1024) && hs[10] == hs[9] && all(KC.is_antisym_h, hs) &&
      all(h -> h[1] === -h[2] && h[4] === -h[3], hs) &&
      xs(h_series(R, ymod)) == xs(hs) && ys(h_series(R, xmod)) == ys(hs) && ys(h_series(R, ymod)) != ys(hs) && xs(h_series(R, xmod)) != xs(hs) &&
      pa.x.included && pa.y.included && pa.x.flip == 1 && pa.y.flip == 1 && pa.x.dir == 1 && pa.y.dir == 1 && pa.x.equiv == 1 && pa.y.equiv == 1)
    hs4 = h_series(REF_MEM_S4, seq)
    say("  (reference, not gated) REF_MEM_S4 on the same sequence: h at 9 $(Int.(hs4[9])), at 34 $(Int.(hs4[34])); antisymmetric on all steps: $(all(KC.is_antisym_h, hs4))")
    # (5) assert_antisym_trajectory! and orth0_ext_diag on synthetic MemResults (no episode)
    e = make_env_p22_occ_fastlight(KEY, 3)
    rpar = synth_result(R, e, (s, dk) -> onehot(dk))
    rdual = synth_result(R, e, (s, dk) -> onehot(dk, KC.perp_dirs(dk)[1]))
    rcut = synth_result(R, e, (s, dk) -> onehot(dk); steps = 500)
    t("assert_antisym_trajectory!: synthetic ORTH0 runs (1000 / 500 heads) pass; one component of h_cur or h_in edited -> ANTISYM; is_antisym_h hand cases",
      KC.assert_antisym_trajectory!(rpar) && KC.assert_antisym_trajectory!(rdual) && KC.assert_antisym_trajectory!(rcut) &&
      caught(() -> KC.assert_antisym_trajectory!(with_h(rpar, :h_cur, 517, (rpar.h_cur[518][1], rpar.h_cur[518][2] + Int16(1), rpar.h_cur[518][3], rpar.h_cur[518][4]))), "ANTISYM") &&
      caught(() -> KC.assert_antisym_trajectory!(with_h(rpar, :h_in, 0, hst(0, 0, 1, 0))), "ANTISYM") &&
      caught(() -> KC.assert_antisym_trajectory!(with_h(rpar, :h_cur, 999, hst(5, -5, 7, 7))), "ANTISYM") &&
      KC.is_antisym_h(hst(1024, -1024, -3, 3)) && !KC.is_antisym_h(hst(1, 1, 0, 0)) && !KC.is_antisym_h(hst(0, 0, 2, -1)))
    xp = KC.orth0_ext_diag(rpar, e); xd = KC.orth0_ext_diag(rdual, e); xc = KC.orth0_ext_diag(rcut, e)
    hand_ok = all(begin
                      sg = x.segs[k]; s0 = 200 * (k - 1); dk = e.seg_dirs[k]; (p1, p2) = KC.perp_dirs(dk)
                      vv = r.vis_obs[s0+1:s0+40]
                      sg.reached && sg.d_k == dk && sg.vis_par_pos == count(v -> v[dk] == 1, vv) &&
                          sg.vis_par_neg == count(v -> v[KC.opp_dir(dk)] == 1, vv) && sg.net_par == sg.vis_par_pos - sg.vis_par_neg &&
                          sg.net_perp == count(v -> v[p1] == 1, vv) - count(v -> v[p2] == 1, vv) && sg.h_end == r.h_cur[s0+40] &&
                          sg.dir_match == dir_match_h(r.h_cur[s0+40], dk)
                  end for (x, r) in ((xp, rpar), (xd, rdual)) for k in 1:5)
    say("  synthetic par-only: segs net_par $(join([sg.net_par for sg in xp.segs], "/")), dir_match $(xp.n_dir_match), dark diag/pos/neg/perp/zero $(xp.dark_diag_cmd_steps)/$(xp.dark_par_pos_cmd_steps)/$(xp.dark_par_neg_cmd_steps)/$(xp.dark_perp_only_cmd_steps)/$(xp.dark_zero_cmd_steps)")
    say("  synthetic par+perp: net_perp $(join([sg.net_perp for sg in xd.segs], "/")), orth_dual $(xd.n_orth_dual), dir_match $(xd.n_dir_match), dark diag/pos/neg/perp/zero $(xd.dark_diag_cmd_steps)/$(xd.dark_par_pos_cmd_steps)/$(xd.dark_par_neg_cmd_steps)/$(xd.dark_perp_only_cmd_steps)/$(xd.dark_zero_cmd_steps)")
    s1(r) = dc_tuple(dark_counts(r, e, 40:199))
    t("orth0_ext_diag (synthetic): per-segment vis_par_pos / neg / net_par / net_perp / h_end / dir_match == hand counts; dark classes == an independent count; par-only: net_par 40, net_perp 0, 5/5 dir_match, segment 1 (from H0) orth_dual false and 160 dark par_pos; par+perp: net_perp +-40, segment 1 orth_dual true, 160 dark diag; 5 classes sum to the dark heads",
      hand_ok && all(sg -> sg.net_par == 40 && sg.net_perp == 0, xp.segs) && xp.n_dir_match == 5 && xp.n_net_par_pos == 5 &&
      !xp.segs[1].orth_dual_ge_256 && xp.segs[1].h_end == Tuple(Int16(j == e.seg_dirs[1] ? 1024 : j == KC.opp_dir(e.seg_dirs[1]) ? -1024 : 0) for j in 1:4) &&
      s1(rpar) == (0, 160, 0, 0, 0) && xp.dark_steps_reached == 800 &&
      all(sg -> abs(sg.net_perp) == 40, xd.segs) && xd.segs[1].orth_dual_ge_256 && s1(rdual) == (160, 0, 0, 0, 0) &&
      all(((x, r),) -> dc_tuple(x) == dc_tuple(dark_counts(r, e, 0:999)), ((xp, rpar), (xd, rdual), (xc, rcut))) &&
      all(x -> sum(dc_tuple(x)) == x.dark_steps_reached, (xp, xd, xc)))
    rneg = synth_result(R, e, (s, dk) -> onehot(KC.opp_dir(dk))); xn = KC.orth0_ext_diag(rneg, e)
    rsat = synth_result(R, e, (s, dk) -> onehot(dk); si = 0); xs0 = KC.orth0_ext_diag(rsat, e)
    rprp = synth_result(R, e, (s, dk) -> onehot(KC.perp_dirs(dk)[2])); xpp = KC.orth0_ext_diag(rprp, e)
    say("  synthetic opposite-only / sated / perp-only: dark diag/pos/neg/perp/zero $(dc_tuple(xn)) / $(dc_tuple(xs0)) / $(dc_tuple(xpp))")
    bad = with_h(rpar, :h_cur, 39, (rpar.h_cur[40][1], rpar.h_cur[40][2], Int16(300), Int16(-299)))
    t("orth0_ext_diag: opposite-only -> net_par -40, segment 1 160 par_neg; sated -> 800 zero; perp-only -> segment 1 160 perp_only; classes == independent count; run cut at 500 heads -> segments 4, 5 unreached (nothing), 380 dark heads (0..499); orth abs mismatch at a light end -> ANTISYM (assert_orth_abs = false: no error)",
      all(sg -> sg.net_par == -40, xn.segs) && s1(rneg) == (0, 0, 160, 0, 0) && xn.n_net_par_pos == 0 && xs0.dark_zero_cmd_steps == 800 &&
      s1(rprp) == (0, 0, 0, 160, 0) && all(((x, r),) -> dc_tuple(x) == dc_tuple(dark_counts(r, e, 0:999)), ((xn, rneg), (xs0, rsat), (xpp, rprp))) &&
      [sg.reached for sg in xc.segs] == [true, true, true, false, false] && xc.segs[4].h_end === nothing && xc.n_reached == 3 &&
      xc.dark_steps_reached == count(s -> light_at(s) == 0, 0:499) == 380 &&
      caught(() -> KC.orth0_ext_diag(bad, e), "ANTISYM") && KC.orth0_ext_diag(bad, e; assert_orth_abs = false).n_reached == 5)
    # (6) the descriptive failure taxonomy (a)..(d)
    sg(np, hd, od; dk = 1, reached = true) = (reached = reached, d_k = dk, net_par = np,
                                              h_end = reached ? hst(hd, -hd, od ? 300 : 0, od ? -300 : 0) : nothing,
                                              orth_dual_ge_256 = reached ? (hd >= 256 && od) : nothing)
    ex(v) = (segs = v,)
    A = ex([sg(40, 1024, true) for _ in 1:5])
    Bx = ex([sg(40, 0, false) for _ in 1:5])
    Bn = ex([sg(-3, 300, false), sg(0, 300, false), sg(-1, 300, false), sg(5, 300, false), sg(5, 300, false)])
    Dmix = ex([sg(40, 1024, true), sg(40, 1024, true), sg(40, 0, false), sg(-1, 0, false), sg(-1, 0, false)])
    Dnone = ex([sg(40, 1024, false) for _ in 1:5])
    Dfew = ex([sg(40, 1024, true), sg(40, 1024, true), sg(0, 0, false; reached = false), sg(0, 0, false; reached = false), sg(0, 0, false; reached = false)])
    cls = KC.classify_failure_taxonomy
    t("classify_failure_taxonomy: PASS (okh, 3 matches); (c) memory ok action fail (3 matches, !okh); (a) orth leakage; (b) h_{d_k} < 256 majority / net_par <= 0 majority; (d) mixed (a and b), neither, < 3 reached segments; synthetic par-only with !okh -> (c), opposite-only with 0 matches -> (b)",
      cls(A, 3, true) === :PASS && cls(A, 5, false) === :type_c_memory_ok_action_fail && cls(A, 2, true) === :type_a_orth_leakage &&
      cls(Bx, 0, false) === :type_b_par_integration_shortfall && cls(Bn, 2, false) === :type_b_par_integration_shortfall &&
      cls(Dmix, 2, false) === :type_d_undetermined && cls(Dnone, 2, false) === :type_d_undetermined &&
      cls(Dfew, 2, false) === :type_d_undetermined && cls(xp, xp.n_dir_match, false) === :type_c_memory_ok_action_fail &&
      cls(xn, 0, false) === :type_b_par_integration_shortfall && cls(xc, 0, false) === cls(ex(xc.segs), 0, false) && Set(KC.TAXONOMY_CLASSES) == Set([cls(A, 3, true), cls(A, 3, false), cls(A, 0, true), cls(Bx, 0, true), cls(Dfew, 0, true)]))
end

# The S96-0d diagnostics on synthetic MemResults over the fast-light OccEnv (pure eval_lin90_s4 rollouts, no World, no episode).
function fastlight_tests(t)
    R = REF_MEM_S4_ORTH0; e = make_env_p22_occ_fastlight(KEY, 3); D = e.seg_dirs
    rpar = synth_result(R, e, (s, dk) -> onehot(dk)); fp = fastlight_diag(rpar, e)
    cumx = cumsum([n * SC.DIRS[D[k]][1] for (k, n) in enumerate((35, 36, 36, 36, 36))])
    cumy = cumsum([n * SC.DIRS[D[k]][2] for (k, n) in enumerate((35, 36, 36, 36, 36))])
    say("  fast-light env (key $KEY, g 3) dirs $(join(SC.DIR_NAMES[d] for d in D)); synthetic par-only: one-sided $(join([sg.one_sided_pos_count for sg in fp.segs], "/")), h>=256 at +$(join([sg.h_ge_256_rel for sg in fp.segs], "/")), cum ($(join([(sg.cum_dx, sg.cum_dy) for sg in fp.segs], " "))), dark ratio $(fp.dark_move_ratio), max same-dir run $(fp.max_same_dir_run)")
    hand_rel(r, k) = (s0 = 200 * (k - 1); i = 0; while i < 40 && r.h_cur[s0+i+1][D[k]] < 256; i += 1; end; i == 40 ? -1 : i)
    t("fastlight_diag (synthetic par-only, 1000 heads): one-sided 40/40 (frac 1.0), first seen +0, max consecutive 40 on all 5; h_{d_k} >= 256 at +2 on segment 1 (0 -> 128 -> 255 -> 382) and == an independent scan on all; h_end >= 768 on 5/5; patch moves light 19/20/20/20/20, dark 16 x 5, per segment 35/36/36/36/36, total 179; cum (dx, dy) == the unwrapped sums of the segment moves; max same-direction run 36; dark patch moves 80, dark commands 800, ratio 10.0",
      all(sg -> sg.reached && sg.one_sided_pos_count == 40 && sg.one_sided_pos_frac == 1.0 && sg.first_seen_rel == 0 &&
                sg.max_consec_one_sided == 40 && sg.h_end_ge_768, fp.segs) &&
      fp.segs[1].h_ge_256_rel == 2 && all(k -> fp.segs[k].h_ge_256_rel == hand_rel(rpar, k), 1:5) && fp.n_h_end_ge_768 == 5 &&
      [sg.light_patch_moves for sg in fp.segs] == [19, 20, 20, 20, 20] && all(sg -> sg.dark_patch_moves == 16, fp.segs) &&
      [sg.seg_patch_moves for sg in fp.segs] == [35, 36, 36, 36, 36] && fp.total_patch_moves == 179 &&
      [sg.cum_dx for sg in fp.segs] == cumx && [sg.cum_dy for sg in fp.segs] == cumy &&
      [sg.d_k for sg in fp.segs] == collect(D) && fp.max_same_dir_run == 36 && fp.n_reached == 5 &&
      fp.dark_patch_moves == 80 && fp.dark_cmd_moves == 800 && fp.dark_move_ratio == 10.0)
    rneg = synth_result(R, e, (s, dk) -> onehot(KC.opp_dir(dk))); fn = fastlight_diag(rneg, e)
    rmix = synth_result(R, e, (s, dk) -> (s % 200) < 10 ? onehot(dk, KC.opp_dir(dk)) : onehot(dk)); fm = fastlight_diag(rmix, e)
    rgap = synth_result(R, e, (s, dk) -> (s % 200) in (5, 20) ? onehot(KC.perp_dirs(dk)[1]) : onehot(dk)); fg = fastlight_diag(rgap, e)
    rlate = synth_result(R, e, (s, dk) -> (s % 200) < 7 ? (0, 0, 0, 0) : onehot(dk); si = 0); fl = fastlight_diag(rlate, e)
    t("fastlight_diag: opposite-only -> one-sided 0, first seen -1, max 0, segment 1 h >= 256 never (-1; later segments == an independent scan, +0 where the previous opposite drive left h_{d_k} >= 256), h_end >= 768 0/5; both d_k and opp on the first 10 heads -> one-sided 30, first seen +0, max 30, segment 1 h >= 256 at +12; d_k off at +5 and +20 -> 38, max 19; vision from +7 on, sated -> first seen +7, segment 1 h >= 256 at +9, 0 dark commands, ratio 0.0",
      all(sg -> sg.one_sided_pos_count == 0 && sg.first_seen_rel == -1 && sg.max_consec_one_sided == 0 && !sg.h_end_ge_768, fn.segs) &&
      fn.segs[1].h_ge_256_rel == -1 && all(k -> fn.segs[k].h_ge_256_rel == hand_rel(rneg, k), 1:5) && fn.n_h_end_ge_768 == 0 &&
      all(sg -> sg.one_sided_pos_count == 30 && sg.one_sided_pos_frac == 0.75 && sg.first_seen_rel == 0 && sg.max_consec_one_sided == 30, fm.segs) &&
      fm.segs[1].h_ge_256_rel == 12 &&
      all(sg -> sg.one_sided_pos_count == 38 && sg.max_consec_one_sided == 19 && sg.first_seen_rel == 0, fg.segs) &&
      all(sg -> sg.first_seen_rel == 7 && sg.one_sided_pos_count == 33 && sg.max_consec_one_sided == 33, fl.segs) &&
      fl.segs[1].h_ge_256_rel == 9 && fl.dark_cmd_moves == 0 && fl.dark_patch_moves == 80 && fl.dark_move_ratio == 0.0)
    rcut = synth_result(R, e, (s, dk) -> onehot(dk); steps = 500); fc = fastlight_diag(rcut, e)
    r40 = synth_result(R, e, (s, dk) -> onehot(dk); steps = 40); f40 = fastlight_diag(r40, e)
    t("fastlight_diag on cut runs: 500 heads -> segments 4, 5 unreached (nothing; patch moves / cum still from env), 3 reached, dark patch moves 16 + 16 + 6 = 38, dark commands 380 (every dark head of 0..499); 40 heads -> 1 reached, 0 dark patch moves, ratio 0.0",
      [sg.reached for sg in fc.segs] == [true, true, true, false, false] && fc.segs[4].one_sided_pos_count === nothing &&
      fc.segs[5].h_end_ge_768 === nothing && fc.segs[5].seg_patch_moves == 36 && fc.segs[5].cum_dx == cumx[5] && fc.n_reached == 3 &&
      fc.n_h_end_ge_768 == 3 && fc.dark_patch_moves == 38 && fc.dark_cmd_moves == 380 && fc.dark_move_ratio == 10.0 &&
      f40.n_reached == 1 && f40.dark_patch_moves == 0 && f40.dark_cmd_moves == 0 && f40.dark_move_ratio == 0.0)
    nm(f) = nomask_fastlight_net_par(synth_result(R, e, f), e)
    np = nomask_fastlight_net_par(rpar, e); nn = nomask_fastlight_net_par(rneg, e)
    n10 = nm((s, dk) -> (s % 200) < 25 ? onehot(dk) : onehot(KC.opp_dir(dk)))
    n8 = nm((s, dk) -> (s % 200) < 24 ? onehot(dk) : onehot(KC.opp_dir(dk)))
    nc = nomask_fastlight_net_par(rcut, e)
    t("nomask_fastlight_net_par (synthetic): par-only net_par 40 x 5 (ge10 5/5); opposite-only -40 (0/5); 25 vs 15 -> +10 (boundary, 5/5); 24 vs 16 -> +8 (0/5); 500 heads -> 3 reached, segments 4, 5 nothing",
      all(sg -> sg.net_par == 40, np.segs) && np.n_ge10 == 5 && all(sg -> sg.net_par == -40, nn.segs) && nn.n_ge10 == 0 &&
      all(sg -> sg.net_par == 10, n10.segs) && n10.n_ge10 == 5 && all(sg -> sg.net_par == 8, n8.segs) && n8.n_ge10 == 0 &&
      nc.n_reached == 3 && nc.segs[4].net_par === nothing && nc.n_ge10 == 3 && [sg.d_k for sg in np.segs] == collect(D))
    sp(st) = SC.SporeRec(st, (1, 1, 1), ((0, 0), (0, 1), (1, 0)), (0.5, 0.5, 0.5), 1, 0.25)
    withsp(r, v, n) = MemResult(SC.EpResult("SYNTH", n, v, 0, r.ep.vis_rec[1:n], 0.0, SC.Metrics(), "", 0), r.ms, r.vel_cmd[1:n],
                                r.vis_obs[1:n], r.intero[1:n], r.h_in[1:n], r.h_cur[1:n], r.ctl[1:n], 0, nothing)
    t("wzero_survival_info: no spore -> (1000, 0, -1); spores at 137 and 512 in a run of 731 heads -> (731, 2, 137)",
      wzero_survival_info(rpar) == (steps = 1000, spores = 0, first_spore_step = -1) &&
      wzero_survival_info(withsp(rpar, [sp(137), sp(512)], 731)) == (steps = 731, spores = 2, first_spore_step = 137))
end

function freeze_format_tests(t)
    fl(ps) = join(["$(sha_file(joinpath(LAB, q)))  $q" for q in ps], "\n") * "\n"
    vf(req, txt) = verify_freeze("(in memory)", req; src = txt, quiet = true)
    okf(req, txt) = caught(() -> vf(req, txt), "FREEZE")
    g = FREEZE_GS_REQUIRED; d = FREEZE_DEV_REQUIRED; good = fl(g)
    flip = replace(good, r"^." => c -> c == "0" ? "1" : "0"; count = 1)
    c0 = "experiments/s96_0c_p22_memory_orth0/s96_0c_core.jl"
    t("verify_freeze (in memory, no file written): the exact 6 gs / 6 dev lines -> OK (with comments / blank lines ignored); 7 lines (extra s96_0c_core.jl or a duplicate) / 5 lines (each of the 6 dropped) / a wrong path / a duplicated path / a flipped sha / gs lines as dev / malformed -> FREEZE",
      length(vf(g, good)) == 6 && length(vf(d, fl(d))) == 6 && length(vf(g, "# c\n\n" * good)) == 6 &&
      okf(g, good * fl([c0])) && okf(g, good * fl(g[1:1])) && all(i -> okf(g, fl(g[setdiff(1:6, i)])), 1:6) &&
      okf(g, fl([g[1:5]; c0])) && okf(g, fl([g[1:5]; g[1]])) && okf(g, flip) &&
      okf(d, good) && okf(g, fl(d)) && okf(g, replace(good, "  " => " "; count = 1)) && length(g) == 6 == length(d) == N_FREEZE_LINES &&
      g[2:6] == d[2:6] && length(unique(g)) == 6 && length(unique(d)) == 6 && endswith(g[1], "/gs_precheck_predictions.toml") &&
      endswith(d[1], "/dev_predictions.toml"))
end

function seed_guard_tests(t)
    unit_refused = [GS_SEED, 969997, 969998, DEV_SEEDS..., 960001, 969001, 969999, 0, 1, 12345]
    gs_refused = [969997, 969998, 960001, 960016, 960024, 969001, 969004, 969999, 969005, 969008, 957001, 956001, 959605, 959988, 959987, 959999, 1600, 2899, 969995]
    dev_refused = [969997, 969998, 960001, 969001, 969004, 969999, GS_SEED, 957001, 969009, 969004]
    t("seed guard: --mode unit refuses every seed (969996, 969997, 969998, 969005..8, 960001, 0, ...); gs refuses all but 969996 (consumed S96-0 969001..4 / 969999, S96-0b 969998, S96-0c 969997, eval 960001..24, dev reserve, earlier, main-series); dev refuses all but 969005..969008 (969996, 969997, 969998 refused)",
      all(s -> caught(() -> guard_seed(s, :unit), "SEED-GUARD"), unit_refused) &&
      all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD"), gs_refused) &&
      all(s -> caught(() -> guard_seed(s, :dev), "SEED-GUARD"), dev_refused) &&
      guard_seed(GS_SEED, :gs) == GS_SEED == 969996 && all(s -> guard_seed(s, :dev) == s, DEV_SEEDS) && caught(() -> guard_seed(GS_SEED, :x), "SEED-GUARD") &&
      caught(() -> guard_seed(969997, :gs), "S96-0c GS seed"))
end

# The verdicts: a run whose try block did not complete never passes.
gs_verdict_pass(gs_ok, inplace, pre, nfail) = gs_ok && inplace && pre && nfail == 0
dev_verdict_failed(dev_ok, gates) = [[g for g in ("D0", "D1", "D2", "D3") if !gates[g]]; dev_ok ? String[] : ["ERROR"]]
function verdict_tests(t)
    allg = Dict(g => true for g in ("D0", "D1", "D2", "D3"))
    t("verdicts: gs_ok = false -> GS FAIL and dev_ok = false -> STOP_REDESIGN [ERROR] even with every other input passing; completed runs pass; a failed gate is listed",
      gs_verdict_pass(true, true, true, 0) && !gs_verdict_pass(false, true, true, 0) && !gs_verdict_pass(true, true, true, 1) &&
      isempty(dev_verdict_failed(true, allg)) && dev_verdict_failed(false, allg) == ["ERROR"] &&
      dev_verdict_failed(true, merge(allg, Dict("D2" => false))) == ["D2"])
end

# Every unit check (no episode is run); returns the parsed prediction files.
function unit_checks(t)
    say("-- 1. 18 unchanged files (S96-0c 17 + s96_0c_core.jl), 2 new fast-light contracts, 24 existing freezes (71), the 2 prediction files, Lean, tamper tests")
    pr = contract_tests(t)
    say("-- 2. P22-OCCLUDE-FASTLIGHT: light_at, the 5-segment 179-move patch, the 11 S96-0d tags, the phase-preserving self-yoked map")
    schedule_tests(t)
    say("-- 3. CONT_LIN30_S4 (Lin90, Int16 q8): REF_MEM_S4_ORTH0 exact table, action bounds, LISTED_NOMEM_18, evaluator agreement")
    lin90_tests(t, pr.gs)
    say("-- 4. mutate_lin90_s96d (independent action / memory 1-row, p = 1/4 each)")
    mutation_tests(t)
    say("-- 5. E_mem' history-swap probe (hand table, MEM_RESET exact 0) and the diagnostics helpers")
    probe_tests(t)
    say("-- 6. REF_MEM_S4_ORTH0: multi-direction ON, dark boundary, 2-path bit equality, 2-axis E_mem', antisymmetry, extended diagnostics, taxonomy")
    orth0_tests(t)
    say("-- 7. S96-0d diagnostics: fastlight_diag, nomask_fastlight_net_par, wzero_survival_info (synthetic, no episode)")
    fastlight_tests(t)
    say("-- 8. seed guard, strict 6-line freeze check (in memory), verdict guards")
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
    say("== S96-0d --mode unit (P22-OCCLUDE-FASTLIGHT x reference policy REF_MEM_S4_ORTH0; no episode, no seed), julia $(VERSION)")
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
    W = c[2]; mask = get(c[6], :mask_vision, true); env = base_env(c[7])
    cx, cy = SC.torus_centroid(w); raw = SC.vision(w.A, cx, cy)
    vo = (c[4] === :off || (mask && light_at(s) == 0)) ? (0, 0, 0, 0) : raw
    ctl, _ = eval_lin90_s4(W, (vo..., SC.intero(w)), h_in)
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

# ================================================================ --mode gs (once, after freeze-s96-0d-gs-precheck.txt)
nomem_name(b::Symbol) = "NOMEM_$(b)_C6"
hfmt(h) = h === nothing ? "-" : "(" * join(Int.(h), ",") * ")"
function show_diag(label, dg)
    say("  $label: seg_dirs $(join(SC.DIR_NAMES[d] for d in dg.seg_dirs)); light-end h ", join(hfmt.(dg.light_end_h), " "),
        "; dir match ", join(Int.(dg.dir_match), ""), " (n_dir_match $(dg.n_dir_match)/5)")
    say("  $label: dark-end h_{d_k} ", join([x === nothing ? "-" : string(x) for x in dg.dark_end_h_dk], " "),
        "; dark_overshoot_count $(dg.dark_overshoot_count), dark_ahead_steps $(dg.dark_ahead_steps), dark_satiated_idle_steps $(dg.dark_satiated_idle_steps)")
end
# The S96-0d diagnostics (f2, f3): one-sided light vision, h_{d_k} timing, patch moves / displacement, the dark move ratio.
function show_fastlight(label, f)
    for sg in f.segs
        mv = "patch moves light $(sg.light_patch_moves) dark $(sg.dark_patch_moves) seg $(sg.seg_patch_moves), cum (dx, dy) ($(sg.cum_dx), $(sg.cum_dy))"
        sg.reached || (say("  $label seg $(sg.k) ($(SC.DIR_NAMES[sg.d_k])): not reached; $mv"); continue)
        say("  $label seg $(sg.k) ($(SC.DIR_NAMES[sg.d_k])): one_sided $(sg.one_sided_pos_count)/40 ($(sg.one_sided_pos_frac)), first_seen +$(sg.first_seen_rel), max_consec $(sg.max_consec_one_sided), h>=256 at +$(sg.h_ge_256_rel), h_end>=768 $(Int(sg.h_end_ge_768)); $mv")
    end
    say("  $label: n_h_end_ge_768 $(f.n_h_end_ge_768)/$(f.n_reached); dark patch moves $(f.dark_patch_moves), dark commands $(f.dark_cmd_moves), dark_move_ratio $(round(f.dark_move_ratio; digits = 3)); total patch moves $(f.total_patch_moves), max same-direction run $(f.max_same_dir_run)")
end
# The S96-0c extended diagnostics (o1, o2): light vision per segment, light-end h, orth_dual, the dark command breakdown.
function show_ext(label, x)
    for sg in x.segs
        sg.reached || (say("  $label seg $(sg.k) ($(SC.DIR_NAMES[sg.d_k])): not reached"); continue)
        say("  $label seg $(sg.k) ($(SC.DIR_NAMES[sg.d_k])): vis_par_pos $(sg.vis_par_pos) vis_par_neg $(sg.vis_par_neg) net_par $(sg.net_par) net_perp $(sg.net_perp); h_end $(hfmt(sg.h_end)) dir_match $(Int(sg.dir_match)) orth_dual_ge_256 $(Int(sg.orth_dual_ge_256))")
    end
    say("  $label: reached segments $(x.n_reached), n_dir_match $(x.n_dir_match), net_par > 0 on $(x.n_net_par_pos), orth_dual_ge_256 on $(x.n_orth_dual); dark heads $(x.dark_steps_reached): diag $(x.dark_diag_cmd_steps), par_pos $(x.dark_par_pos_cmd_steps), par_neg $(x.dark_par_neg_cmd_steps), perp_only $(x.dark_perp_only_cmd_steps), zero $(x.dark_zero_cmd_steps)")
end
function gs_run()
    isfile(GS_OUT) && error("GS-ONCE: $GS_OUT exists; the synthetic seed is run once only")
    say("== S96-0d GS (GS-INPLACE + GS-PRECHECK, P22-OCCLUDE-FASTLIGHT x reference policy REF_MEM_S4_ORTH0, synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    chk, t = new_checks()
    inplace = false; pre = false; gs_ok = false
    try
        say("-- 0. freeze-s96-0d-gs-precheck.txt ($N_FREEZE_LINES lines)")
        verify_freeze(FREEZE_GS, FREEZE_GS_REQUIRED)
        t("freeze-s96-0d-gs-precheck.txt: $N_FREEZE_LINES/$N_FREEZE_LINES sha256 OK, paths == the required $N_FREEZE_LINES", true)
        pr = unit_checks(t)
        G = pr.gs["precheck_gates"]
        seed = guard_seed(GS_SEED, :gs)
        say("-- 8. in-place vs deepcopy reference on seed $seed (all steps, World, move / spore records, h_in / h_next / raw vision, diagnostics)")
        env = make_env_p22_occ_fastlight(seed, 0); envn = make_env_p22(seed, 0); envfu = make_env_p22_fastlight_unmasked(seed, 0)
        mcg = move_counts(env.env.centers)
        t("env: make_env_p22_occ_fastlight($seed, 0) seg_dirs == seg_patch_dirs_s96d (S96-0d:patch_dir), centres == patch_centers_p22_occ_fastlight, 179 moves (light $(mcg.light), dark $(mcg.dark)); the unmasked fast-light env has the same centres",
          env.seg_dirs == seg_patch_dirs_s96d(seed, 0) && env.env.centers == patch_centers_p22_occ_fastlight(env.seg_dirs) &&
          mcg.total == 179 && mcg.light == [19, 20, 20, 20, 20] && mcg.dark == fill(16, 5) && envfu.centers == env.env.centers &&
          envfu.sites == env.env.sites)
        say("  env (P22-OCCLUDE-FASTLIGHT): seg_dirs $(join(SC.DIR_NAMES[d] for d in env.seg_dirs)); donor seg_dirs $(join(SC.DIR_NAMES[d] for d in make_donor_env_p22_s96d(seed, 0).seg_dirs)); unmasked P22 dirs $(join(SC.DIR_NAMES[d] for d in envn.dirs))")
        buf = P22Buf()
        dn_i = build_self_mem_donor_s96d(seed, 0, REF_MEM_S4_ORTH0, C8; buf = buf); dn_r = build_self_mem_donor_s96d(seed, 0, REF_MEM_S4_ORTH0, C8)
        dz_i = build_self_mem_donor_s96d(seed, 0, W90_ZERO, C8; buf = buf); dz_r = build_self_mem_donor_s96d(seed, 0, W90_ZERO, C8)
        for (n, a, b) in (("SELF_MEM_DONOR (REF_MEM_S4_ORTH0, C8)", dn_i, dn_r), ("SELF_MEM_DONOR (W90_ZERO, C8)", dz_i, dz_r))
            say(@sprintf("  %-32s restarts %d heads %4d spores %3d moves %3d  in-place == ref %s", n, a.restarts, length(a.h_rec),
                         nspores(a.res), a.res.ms.moves, a.h_rec == b.h_rec && result_eq(a.res, b.res)))
        end
        rs_chain = all(s -> dn_i.res.h_in[s+1] == (s == 0 ? K.H0 : dn_i.res.h_cur[s]), 0:999) || dn_i.restarts > 0
        t("2 self-memory donors in-place == deepcopy (1000 heads); donor h_rec == its h_in; h_in[s] == h_next[s-1] (no restart) or restarts > 0",
          dn_i.h_rec == dn_r.h_rec && result_eq(dn_i.res, dn_r.res) && dz_i.h_rec == dz_r.h_rec && result_eq(dz_i.res, dz_r.res) &&
          dn_i.h_rec == dn_i.res.h_in && rs_chain && all(==(K.H0), dz_i.h_rec))
        hy = shifted_h_self_s96d(dn_i.h_rec, seed, 0, 1); ky = yoked_mem_k_s96d(seed, 0, 1)
        say("  MEM_YOKED_SELF: k = $ky, donor restarts $(dn_i.restarts), distinct h states fed $(length(unique(hy)))")
        Wm, im = mutate_lin90_s96d(REF_MEM_S4_ORTH0, seed, 0, 1, 1; force_act = true, force_mem = true)
        say("  MUT1_C8: mutate_lin90_s96d(REF_MEM_S4_ORTH0, $seed, 0, 1, 1; force both) rows $(im.o), $(im.r)")
        dg = (; collect_diag = true)
        reps = (:E, :brake, :NE, :intero_SW)
        tab = Dict(
            "REF_MEM_S4_ORTH0_C8" => ("REF_MEM_S4_ORTH0_C8", REF_MEM_S4_ORTH0, C8, :live, :live, dg, env),
            "W90_ZERO_C8" => ("W90_ZERO_C8", W90_ZERO, C8, :live, :live, (;), env),
            "W90_ZERO_C6" => ("W90_ZERO_C6", W90_ZERO, C6, :live, :live, (;), env),
            "MEM_RESET_C8" => ("MEM_RESET_C8", REF_MEM_S4_ORTH0, C8, :live, :reset, dg, env),
            "MEM_YOKED_SELF_C8" => ("MEM_YOKED_SELF_C8", REF_MEM_S4_ORTH0, C8, :live, :yoked, (; h_yoked = hy), env),
            "OFF_C8" => ("OFF_C8", REF_MEM_S4_ORTH0, C8, :off, :live, (;), env),
            "NOCTL_C4" => ("NOCTL_C4", W90_ZERO, C4, :live, :live, (;), env),
            "NOMASK_MEM_C8" => ("NOMASK_MEM_C8", REF_MEM_S4_ORTH0, C8, :live, :live, (; mask_vision = false), envn),
            "NOMASK_REF_C6" => ("NOMASK_REF_C6", W_REF90, C6, :live, :live, (; mask_vision = false), envn),
            "NOMASK_FASTLIGHT_REF_C6" => ("NOMASK_FASTLIGHT_REF_C6", W_REF90, C6, :live, :live, (; mask_vision = false), envfu),
            "MUT1_C8" => ("MUT1_C8", Wm, C8, :live, :live, dg, env))
        for b in reps; tab[nomem_name(b)] = (nomem_name(b), make_listed_nomem(b), C6, :live, :live, b === :intero_SW ? dg : (;), env); end
        names = ["REF_MEM_S4_ORTH0_C8", "W90_ZERO_C8", "W90_ZERO_C6", "MEM_RESET_C8", "MEM_YOKED_SELF_C8", "OFF_C8", "NOCTL_C4", "NOMASK_MEM_C8",
                 "NOMASK_REF_C6", "NOMASK_FASTLIGHT_REF_C6", (nomem_name(b) for b in reps)..., "MUT1_C8"]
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
        t("bit_eq: $(length(names)) conditions, in-place == deepcopy on every step incl. diagnostics ($nsettle spore / $nmoves move 2400-bit settlements incl. donors)",
          all(res[n].eq for n in names))

        say("-- semantics on the trajectories")
        rm = res["REF_MEM_S4_ORTH0_C8"].ref; n = rm.ep.steps
        KC.assert_antisym_trajectory!(rm); KC.assert_antisym_trajectory!(res["REF_MEM_S4_ORTH0_C8"].inpl)
        t("antisymmetry: h_W == -h_E and h_N == -h_S on every head (h_in and h_next, $n steps) of REF_MEM_S4_ORTH0_C8 (:live), in-place and reference", true)
        t("occlusion: vis_obs == 0 on every dark head, == raw vision on every light head (REF_MEM_S4_ORTH0_C8, MUT1_C8); NOMASK / NOMASK_FASTLIGHT vis_obs == raw; OFF all 0",
          all(r -> all(s -> r.vis_obs[s+1] == (light_at(s) == 0 ? (0, 0, 0, 0) : r.ep.vis_rec[s+1]), 0:r.ep.steps-1),
              (rm, res["MUT1_C8"].ref)) &&
          res["NOMASK_MEM_C8"].ref.vis_obs == res["NOMASK_MEM_C8"].ref.ep.vis_rec &&
          res["NOMASK_FASTLIGHT_REF_C6"].ref.vis_obs == res["NOMASK_FASTLIGHT_REF_C6"].ref.ep.vis_rec && all(==((0, 0, 0, 0)), res["OFF_C8"].ref.vis_obs))
        ndi = count(s -> light_at(s) == 0 && rm.intero[s+1] == 1, 0:n-1)
        say("  REF_MEM_S4_ORTH0_C8: dark heads with s_intero = 1: $ndi / $(count(s -> light_at(s) == 0, 0:n-1)); dark heads with a non-zero command: $(count(s -> light_at(s) == 0 && rm.vel_cmd[s+1] != (0, 0), 0:n-1))")
        t("s_intero is never masked (dark heads with s_intero = 1 exist: $ndi) and equals the engine-independent ref_intero (bit_eq)", ndi >= 1)
        okc = all(begin
                      r = res[nm].ref; W = tab[nm][2]
                      all(s -> (r.ctl[s+1], r.h_cur[s+1]) == eval_lin90_s4(W, (r.vis_obs[s+1]..., r.intero[s+1]), r.h_in[s+1]) &&
                               r.vel_cmd[s+1] == ctl_to_vel(r.ctl[s+1]), 0:r.ep.steps-1)
                  end for nm in names)
        t("every head: (ctl, h_next) == eval_lin90_s4(W, (vis_obs, s_intero), h_in) and vel_cmd == ctl_to_vel(ctl) ($(length(names)) conditions)", okc)
        t("memory modes: live h_in[s] == h_next[s-1] (h_0 = H0); MEM_RESET h_in all H0; MEM_YOKED_SELF h_in[s] == h_yoked[s] (== donor h_in[src(s)])",
          all(s -> rm.h_in[s+1] == (s == 0 ? K.H0 : rm.h_cur[s]), 0:n-1) && all(==(K.H0), res["MEM_RESET_C8"].ref.h_in) &&
          (ry = res["MEM_YOKED_SELF_C8"].ref; all(s -> ry.h_in[s+1] == hy[s+1] == dn_i.h_rec[yoked_mem_src_idx(s, ky)+1], 0:ry.ep.steps-1)))
        t("REF_MEM_S4_ORTH0 on its trajectory: vis_obs != 0 -> ctl_1..4 == vis_obs; vis_obs == 0 -> ctl_d == [s_intero == 1 and h_in_d >= 256]; brake 0",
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
        t("the memory engine with embed(W_REF_TRACK_P22), n_cost 6, unmasked == the frozen S953Core.run_p22_episode! (spores, digest, vis, vel, moves)",
          q.ep.final_digest == s3.pr.ep.final_digest && length(q.ep.spores) == length(s3.pr.ep.spores) &&
          all(SC.same_rec(x, y) for (x, y) in zip(q.ep.spores, s3.pr.ep.spores)) && q.ep.vis_rec == s3.pr.ep.vis_rec &&
          q.vel_cmd == s3.vel_cmd && fields_eq(q.ms, s3.ms) && q.ep.max_cons_err === s3.pr.ep.max_cons_err)
        dm = rm.diag; dr = res["MEM_RESET_C8"].ref.diag
        t("diagnostics: seg_dirs == env; light-end h == h_next at 39/239/439/639/839 (when reached); n_dir_match == count(dir_match_h); MEM_RESET n_dir_match 0 (|h| <= 128 from H0); satiated idle counted on dark heads only",
          dm.seg_dirs == env.seg_dirs && all(k -> K.LIGHT_END_STEPS[k] >= n ? dm.light_end_h[k] === nothing : dm.light_end_h[k] == rm.h_cur[K.LIGHT_END_STEPS[k]+1], 1:5) &&
          dm.n_dir_match == count(k -> dm.light_end_h[k] !== nothing && dir_match_h(dm.light_end_h[k], env.seg_dirs[k]), 1:5) &&
          dr.n_dir_match == 0 && dm.dark_satiated_idle_steps == count(s -> light_at(s) == 0 && rm.intero[s+1] == 0 && rm.vel_cmd[s+1] == (0, 0), 0:n-1) &&
          0 <= dm.dark_overshoot_count <= dm.dark_ahead_steps && dm.dark_ahead_steps <= count(s -> light_at(s) == 0, 0:n-1))
        segs = K.probe_segments(rm)
        pl = K.probe_mem_run(REF_MEM_S4_ORTH0, rm); pr0 = K.probe_mem_run(REF_MEM_S4_ORTH0, res["MEM_RESET_C8"].ref; mem_mode = :reset)
        say("  E_mem' on trajectories: REF_MEM_S4_ORTH0 live x $(pl.x) y $(pl.y); MEM_RESET x $(pr0.x) y $(pr0.y)  (n, nflip, dsum, nequiv)")
        t("E_mem' segments: $(length(segs)) dark windows reached, 40 light heads each; MEM_RESET on its trajectory flip 0 dsum 0 exactly",
          length(segs) == count(s0 -> light_at(s0) == 0 && light_at(s0 - 1) == 1, 1:n-1) && all(length(x[2]) == 40 for x in segs) &&
          pr0.x[2] == 0 && pr0.x[3] == 0 && pr0.y[2] == 0 && pr0.y[3] == 0)
        dl = dark_move_intero_log(rm, env)
        say("  dark-window patch moves (REF_MEM_S4_ORTH0_C8, first 6): ", join(["s $(x.s) si $(x.intero) hungry+$(x.hungry_after) recontact+$(x.recontact_after)" for x in dl[1:min(6, end)]], "; "))
        t("dark_move_intero_log: one entry per dark head with a patch move ($(length(dl))), latencies within the dark window",
          length(dl) == count(s -> light_at(s) == 0 && env.env.centers[s+1] != env.env.centers[s], 1:n-1) &&
          all(x -> -1 <= x.hungry_after < 160 && -1 <= x.recontact_after < 160, dl))

    say("-- arm order reversal on one shared buffer")
    shb = P22Buf()
    dig(order) = Dict(x => step_digest(obs -> run_case(shb, tab[x]; obs = obs)) for x in order)
    dfwd = dig(names); drev = dig(reverse(names))
    t("arm order reversal: $(length(names)) runs forward vs reverse on one buffer, step digests identical", all(dfwd[x] == drev[x] for x in names))


        say("-- negative controls")
        cref = tab["REF_MEM_S4_ORTH0_C8"]
        sn = deepcopy(res["REF_MEM_S4_ORTH0_C8"].snaps); j = cld(length(sn), 2)
        sn[j][3][findfirst(!=(0x00), sn[j][4])] = nextfloat(sn[j][3][findfirst(!=(0x00), sn[j][4])])
        cc = compare_inplace(buf, cref, sn)
        t("NC: one ulp of B in the reference at step $(sn[j][1]) found at exactly that step", cc.bad == 1 && cc.first_bad == sn[j][1])
        sn = deepcopy(res["REF_MEM_S4_ORTH0_C8"].snaps); jh = findfirst(x -> x[1] > 100, sn)
        hs = sn[jh][11]; sn[jh] = (sn[jh][1:10]..., ((hs[1][1] + Int16(1), hs[1][2], hs[1][3], hs[1][4]), hs[2], hs[3]))
        cc = compare_inplace(buf, cref, sn)
        t("NC: one h_in value +1 in the reference record at step $(sn[jh][1]) found at that step", cc.bad == 1 && cc.first_bad == sn[jh][1])
        rdg = deepcopy(res["REF_MEM_S4_ORTH0_C8"].ref)
        bad_diag = MemResult(rdg.ep, rdg.ms, rdg.vel_cmd, rdg.vis_obs, rdg.intero, rdg.h_in, rdg.h_cur, rdg.ctl, rdg.restarts,
                             merge(rdg.diag, (dark_overshoot_count = rdg.diag.dark_overshoot_count + 1,)))
        t("NC: a diagnostics record with dark_overshoot_count + 1 != the in-place result (result_eq compares diag)",
          !result_eq(bad_diag, res["REF_MEM_S4_ORTH0_C8"].inpl) && result_eq(rdg, res["REF_MEM_S4_ORTH0_C8"].inpl))
        # 2400-bit move and spore settlement tamper on the real trajectory
        sm = findfirst(s -> s >= 1 && res["REF_MEM_S4_ORTH0_C8"].snaps[s+1][10].status === :moved && length(res["REF_MEM_S4_ORTH0_C8"].snaps[s+1][10].comp) >= 2, 0:n-1) - 1
        wm = world_at_head(buf, cref, sm); w1 = deepcopy(wm)
        v = head_and_step!(w1, cref, sm, rm.h_in[sm+1])
        mv_ok = C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2])
        t1 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.B[findfirst(!=(0x00), w.C)] += 1 / 256)), "MOVE-")
        t2 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.port.reservoir += 1 / 256)), "MOVE-")
        t3 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.A[1] = nextfloat(w.A[1]))), "MOVE-")
        t("NC: the replayed move at step $sm == the recorded one; tampered B (+1/256) / port / one ulp of A after the move -> MOVE- (2400-bit gate)",
          same_move(mv_ok, res["REF_MEM_S4_ORTH0_C8"].snaps[sm+1][10]) && t1 && t2 && t3)
        ss = findfirst(s -> s >= 1 && res["REF_MEM_S4_ORTH0_C8"].snaps[s+1][9] !== nothing, 0:n-1) - 1
        w2 = deepcopy(world_at_head(buf, cref, ss))
        v = head_and_step!(w2, cref, ss, rm.h_in[ss+1])
        C3.move_main_comp_conserved!(w2, v[1], v[2]); SC.kc_upkeep!(w2, C8)
        b2 = P22Buf(); pre_port = (w2.port.reservoir, w2.port.outflow, w2.port.inflow)
        rec, dfr = SC.try_spore!(b2, w2, C8, ss)
        ok_rec = rec !== nothing && !dfr && SC.same_rec(rec, res["REF_MEM_S4_ORTH0_C8"].snaps[ss+1][9])
        vs(r, w) = SC.verify_settlement(b2.preA, b2.preB, b2.preC, pre_port, w, r, C8)
        badB = SC.SporeRec(rec.step, rec.S, rec.cell_rel, (nextfloat(rec.cell_B[1]), rec.cell_B[2], rec.cell_B[3]), rec.billed, rec.charged)
        badC = SC.SporeRec(rec.step, rec.S, rec.cell_rel, rec.cell_B, rec.billed, rec.charged + 1 / 256)
        w3 = deepcopy(w2); w3.B[findfirst(!=(0x00), w3.C)] += 1 / 256
        t("NC: the replayed spore at step $ss == the recorded one, its settlement verifies; tampered cell_B / charge / World -> SETTLE- (2400-bit gate)",
          ok_rec && (vs(rec, w2); true) && caught(() -> vs(badB, w2), "SETTLE-") && caught(() -> vs(badC, w2), "SETTLE-") &&
          caught(() -> vs(rec, w3), "SETTLE-"))
        hyI = [(Int(h[1]), Int(h[2]), Int(h[3]), Int(h[4])) for h in hy]
        t("NC: engine argument refusals (h_yoked without :yoked, :yoked without h_yoked, 999-step / Int-typed h_yoked, :reset donor, vision :yoked, mask_vision / env mismatch, diag unmasked)",
          caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM_S4_ORTH0, C8, :live, :live; h_yoked = hy), "ENGINE") &&
          caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM_S4_ORTH0, C8, :live, :yoked), "ENGINE") &&
          caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM_S4_ORTH0, C8, :live, :yoked; h_yoked = hy[1:999]), "ENGINE") &&
          caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM_S4_ORTH0, C8, :live, :yoked; h_yoked = hyI), "ENGINE") &&
          caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM_S4_ORTH0, C8, :live, :reset; donor = true), "ENGINE") &&
          caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM_S4_ORTH0, C8, :yoked, :live), "ENGINE") &&
          caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM_S4_ORTH0, C8, :live, :live; mask_vision = false), "ENGINE") &&
          caught(() -> run_p22_mem_episode!(buf, envn, "x", REF_MEM_S4_ORTH0, C8, :live, :live), "ENGINE") &&
          caught(() -> run_p22_mem_episode!(buf, envn, "x", REF_MEM_S4_ORTH0, C8, :live, :live; mask_vision = false, collect_diag = true), "ENGINE"))
        maxerr = max(maximum(res[x].ref.ep.max_cons_err for x in names), dn_i.res.ep.max_cons_err, dz_i.res.ep.max_cons_err)
        say(@sprintf("max conservation error %.3e (< 1e-9)", maxerr))
        t("conservation: max |total + exported - total0| < 1e-9 over all runs", maxerr < G["max_cons_err"])
        inplace = all(last, chk)
        say("GS-INPLACE: ", inplace ? "PASS" : "FAIL")

        say("== GS-PRECHECK (seed $seed, make_env_p22_occ_fastlight(seed, 0); S = spores paid)")
        S = Dict{String,Int}(n => nspores(res[n].ref) for n in names)
        smem = S["REF_MEM_S4_ORTH0_C8"]; Hn = G["headroom_num"]; Hd = G["headroom_den"]
        G["require_d1_zero_nonempty"] && G["require_emem_null_flip_zero"] || error("CONFIG: the D1 pre-gate and the E_mem' null gate are required")
        okz = S["W90_ZERO_C8"] >= 1 && S["W90_ZERO_C6"] >= 1
        t("GS-PRECHECK (0) D1 pre-gate: W90_ZERO_C8 = $(S["W90_ZERO_C8"]) >= 1 and W90_ZERO_C6 = $(S["W90_ZERO_C6"]) >= 1", okz)
        okh = false; okd = false; oke = false
        if okz
            for b in LISTED_NOMEM_18
                nm = nomem_name(b); haskey(S, nm) && continue
                S[nm] = nspores(run_p22_mem_episode!(buf, env, nm, make_listed_nomem(b), C6, :live, :live))
            end
            say(@sprintf("  %-24s %6s  %s", "condition", "S", "10*S_mem >= 13*S"))
            say(@sprintf("  %-24s %6d", "REF_MEM_S4_ORTH0_C8", smem))
            okh = smem > 0
            for b in LISTED_NOMEM_18
                sb = S[nomem_name(b)]; ok = Hd * smem >= Hn * sb; okh &= ok
                say(@sprintf("  %-24s %6d  %d >= %d %s", nomem_name(b), sb, Hd * smem, Hn * sb, ok))
            end
            okd = dm.n_dir_match >= G["min_dir_match_segments"]
            (pr0.x[2] == 0 && pr0.y[2] == 0) ||
                error("PROBE-NULL-REJECT: E_mem' on MEM_RESET_C8 flips x $(pr0.x[2]) / y $(pr0.y[2]) (must be 0 on both axes); the probe is rejected")
            oke = true
            t("GS-PRECHECK (1): S_mem = $smem > 0 and 10*S_mem >= 13*S_b for all 18 listed memoryless baselines (best $(maximum(S[nomem_name(b)] for b in LISTED_NOMEM_18)))", okh)
            t("GS-PRECHECK (2): light-end direction match n_dir_match = $(dm.n_dir_match) >= $(G["min_dir_match_segments"]) of 5 (predicted >= $(pr.gs["predicted_verdict"]["predicted_min_dir_match"]))", okd)
            t("GS-PRECHECK (3): E_mem' null on MEM_RESET_C8 flip x $(pr0.x[2]) y $(pr0.y[2]) == 0 (a flip > 0 stops earlier with PROBE-NULL-REJECT)", oke)
        else
            say("GS-PRECHECK (0) D1 pre-gate FAIL -> STOP: the 14 remaining listed baselines are not run and gates (1)..(3) are not evaluated (W90_ZERO starves on the fast-light environment)")
        end
        for c in ("MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8", "W90_ZERO_C8", "W90_ZERO_C6", "NOMASK_MEM_C8", "NOMASK_REF_C6",
                  "NOMASK_FASTLIGHT_REF_C6", "MUT1_C8")
            say(@sprintf("  %-24s %6d  (reference, not gated)", c, S[c]))
        end
        show_diag("REF_MEM_S4_ORTH0_C8", dm); show_diag("MEM_RESET_C8 (reference)", dr)
        show_diag("NOMEM_intero_SW_C6 (reference)", res[nomem_name(:intero_SW)].ref.diag)
        xg = KC.orth0_ext_diag(rm, env); show_ext("REF_MEM_S4_ORTH0_C8", xg)
        xg.n_dir_match == dm.n_dir_match || error("DIAG: orth0_ext_diag n_dir_match $(xg.n_dir_match) != dark_diag $(dm.n_dir_match)")
        pre = okz && okh && okd && oke
        pv = pr.gs["predicted_verdict"]
        say("-- descriptive diagnostics (not gated; D-S96-0d §1 P3)")
        say("  taxonomy: ", okz ? KC.classify_failure_taxonomy(xg, dm.n_dir_match, okh) : :d1_zero_starvation)
        say("  predicted_min_dir_match $(pv["predicted_min_dir_match"]) vs observed n_dir_match $(dm.n_dir_match): ", dm.n_dir_match >= pv["predicted_min_dir_match"] ? "HIT" : "MISS")
        say("  predicted_net_par_pos_segments $(pv["predicted_net_par_pos_segments"]) vs observed $(xg.n_net_par_pos): ", xg.n_net_par_pos >= pv["predicted_net_par_pos_segments"] ? "HIT" : "MISS")
        say("  predicted_orth_dual_max $(pv["predicted_orth_dual_max"]) vs observed $(xg.n_orth_dual): ", xg.n_orth_dual <= pv["predicted_orth_dual_max"] ? "HIT" : "MISS")
        fd = fastlight_diag(rm, env); show_fastlight("REF_MEM_S4_ORTH0_C8", fd)
        nf = nomask_fastlight_net_par(res["NOMASK_FASTLIGHT_REF_C6"].ref, env)
        say("  NOMASK_FASTLIGHT_REF_C6 light net_par per segment: ", join([sg.reached ? string(sg.net_par) : "-" for sg in nf.segs], " "),
            " (>= 10 on $(nf.n_ge10)/$(nf.n_reached) reached); normal P2-2 non-interference NOMASK_MEM_C8 $(S["NOMASK_MEM_C8"]) vs NOMASK_REF_C6 $(S["NOMASK_REF_C6"])")
        for c in ("W90_ZERO_C8", "W90_ZERO_C6")
            w = wzero_survival_info(res[c].ref)
            say("  $c survival: steps $(w.steps), spores $(w.spores), first spore step $(w.first_spore_step)")
        end
        say("  predicted_min_h_dk_ge_768_segments $(pv["predicted_min_h_dk_ge_768_segments"]) vs observed $(fd.n_h_end_ge_768): ", fd.n_h_end_ge_768 >= pv["predicted_min_h_dk_ge_768_segments"] ? "HIT" : "MISS")
        say("  predicted_nomask_fastlight_net_par_ge10_segments $(pv["predicted_nomask_fastlight_net_par_ge10_segments"]) vs observed $(nf.n_ge10): ", nf.n_ge10 >= pv["predicted_nomask_fastlight_net_par_ge10_segments"] ? "HIT" : "MISS")
        say("  scope: this GS-PRECHECK speaks only for REF_MEM_S4_ORTH0 on the synthetic seed $GS_SEED; S96-0b failed on 969998 and S96-0c on 969997 (both consumed, not reused), so the environment revision effect is confounded with the seed difference. net_par drops input order, decay and saturation (the taxonomy is descriptive only).")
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

# ================================================================ --mode dev (once, after GS_PRECHECK_PASS and freeze-s96-0d-dev.txt)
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
        env = make_env_p22_occ_fastlight(guard_seed(seed, :dev), g)
        Ws = g == 0 ? [W90_ZERO for _ in 1:N_POP] : [e.W for e in pick_bank(bank, N_POP, sl -> SC.derive_u32("S96-0d:pick", seed, g, sl))]
        if isempty(Ws)
            push!(paid, 0); bank = BankEntry[]; continue
        end
        rs = run_par((b, j) -> run_p22_mem_episode!(b, env, arm, Ws[j], C8, :live, mem_evo), length(Ws))
        nb = BankEntry[]
        for (slot, r) in enumerate(rs)
            maxerr = max(maxerr, r.ep.max_cons_err)
            for q in 1:nspores(r)
                push!(nb, BankEntry(g, slot, q, mutate_lin90_s96d(Ws[slot], seed, g, slot, q)[1]))
            end
        end
        push!(paid, sum(nspores, rs)); bank = nb
    end
    picks = pick_bank(bank, N_REEVAL, sl -> SC.derive_u32("S96-0d:reeval_pick", seed, G_DEV, sl))
    return (paid = paid, Ws = [e.W for e in picks], maxerr = maxerr)
end
function d3_lineage(seed::Int)
    envr = make_env_p22_occ_fastlight(guard_seed(seed, :dev), G_DEV)
    Lv = d3_evolve(seed, :live); Lr = d3_evolve(seed, :reset)
    Ws = Lv.Ws; Wr = Lr.Ws
    live = run_par((b, j) -> run_p22_mem_episode!(b, envr, "MEM_LIVE", Ws[j], C8, :live, :live), length(Ws))
    rst = run_par((b, j) -> run_p22_mem_episode!(b, envr, "MEM_RESET_EVAL", Ws[j], C8, :live, :reset), length(Ws))
    rarm = run_par((b, j) -> run_p22_mem_episode!(b, envr, "EVOLVED_RESET", Wr[j], C8, :live, :reset), length(Wr))
    rref = run_p22_mem_episode!(P22Buf(), envr, "REF_MEM_S4_ORTH0_C8_G24", REF_MEM_S4_ORTH0, C8, :live, :live)
    maxerr = max(Lv.maxerr, Lr.maxerr, rref.ep.max_cons_err, maximum((r.ep.max_cons_err for r in [live; rst; rarm]); init = 0.0))
    s_live = sum(nspores, live; init = 0); s_reset = sum(nspores, rst; init = 0); s_rarm = sum(nspores, rarm; init = 0)
    n_struct = count(mem_struct, Ws)
    pl = [K.probe_mem_run(Ws[j], live[j]) for j in eachindex(Ws)]
    pz = [K.probe_mem_run(Ws[j], rst[j]; mem_mode = :reset) for j in eachindex(Ws)]
    for (j, p) in enumerate(pz)
        (p.x[2] == 0 && p.y[2] == 0) ||
            error("PROBE-NULL-REJECT: seed $seed, MEM_RESET_EVAL pick $j: E_mem' flips x $(p.x[2]) / y $(p.y[2]) (must be 0); the probe is rejected")
    end
    return (paid = Lv.paid, paid_reset = Lr.paid, n_reeval = length(Ws), n_reeval_reset = length(Wr), s_live = s_live, s_reset = s_reset,
            s_rarm = s_rarm, s_ref = nspores(rref), n_struct = n_struct, pass = n_struct >= 1 && s_live > s_reset,
            ex = aggregate_mem_probe([p.x for p in pl]), ey = aggregate_mem_probe([p.y for p in pl]),
            zx = aggregate_mem_probe([p.x for p in pz]), zy = aggregate_mem_probe([p.y for p in pz]), maxerr = maxerr)
end
qs(x) = x === nothing ? "n/a" : string(numerator(x), "/", denominator(x))
function gs_passed()
    isfile(GS_OUT) || return false
    ls = filter(!isempty, strip.(readlines(GS_OUT)))
    return !isempty(ls) && ls[end] == "VERDICT: GS_PRECHECK_PASS"
end

function run_dev()
    isfile(DEV_OUT) && error("DEV-ONCE: $DEV_OUT exists; the dev seeds are run once only")
    say("== S96-0d dev (P22-OCCLUDE-FASTLIGHT [T_MOVE_LIGHT 2 / T_MOVE_DARK 10] x CONT_LIN30_S4 n_cost 8, reference policy REF_MEM_S4_ORTH0), seeds $(DEV_SEEDS), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    gates = Dict("D0" => false, "D1" => false, "D2" => false, "D3" => false); dev_ok = false
    try
        say("-- freeze-s96-0d-gs-precheck.txt and freeze-s96-0d-dev.txt ($N_FREEZE_LINES lines each)")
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
        say("== D1 / D2 (one episode per condition on make_env_p22_occ_fastlight(seed, 0); NOMASK on make_env_p22(seed, 0); S = spores paid)")
        bl = [nomem_name(b) for b in LISTED_NOMEM_18]
        conds = ["REF_MEM_S4_ORTH0_C8", "MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8", "W90_ZERO_C8", "W_ZERO_C6", bl...,
                 "NOMASK_MEM_C8", "NOMASK_REF_C6"]
        S = Dict{Tuple{Int,String},Int}(); logs = Dict{Int,Any}()
        for seed in DEV_SEEDS
            env = make_env_p22_occ_fastlight(guard_seed(seed, :dev), 0); envn = make_env_p22(seed, 0)
            dn = build_self_mem_donor_s96d(seed, 0, REF_MEM_S4_ORTH0, C8; buf = P22Buf())
            hy = shifted_h_self_s96d(dn.h_rec, seed, 0, 1)
            spec = Dict(
                "REF_MEM_S4_ORTH0_C8" => (REF_MEM_S4_ORTH0, C8, :live, :live, (; collect_diag = true), env),
                "MEM_RESET_C8" => (REF_MEM_S4_ORTH0, C8, :live, :reset, (;), env),
                "MEM_YOKED_SELF_C8" => (REF_MEM_S4_ORTH0, C8, :live, :yoked, (; h_yoked = hy), env),
                "NOCTL_C4" => (W90_ZERO, C4, :live, :live, (;), env), "OFF_C8" => (REF_MEM_S4_ORTH0, C8, :off, :live, (;), env),
                "W90_ZERO_C8" => (W90_ZERO, C8, :live, :live, (;), env), "W_ZERO_C6" => (W90_ZERO, C6, :live, :live, (;), env),
                "NOMASK_MEM_C8" => (REF_MEM_S4_ORTH0, C8, :live, :live, (; mask_vision = false), envn),
                "NOMASK_REF_C6" => (W_REF90, C6, :live, :live, (; mask_vision = false), envn))
            for (b, nm) in zip(LISTED_NOMEM_18, bl); spec[nm] = (make_listed_nomem(b), C6, :live, :live, (;), env); end
            rs = run_par((b, j) -> (c = spec[conds[j]]; run_p22_mem_episode!(b, c[6], conds[j], c[1], c[2], c[3], c[4]; c[5]...)), length(conds))
            for (j, nm) in enumerate(conds); S[(seed, nm)] = nspores(rs[j]); maxerr = max(maxerr, rs[j].ep.max_cons_err); end
            maxerr = max(maxerr, dn.res.ep.max_cons_err)
            KC.assert_antisym_trajectory!(rs[1])
            logs[seed] = (dl = dark_move_intero_log(rs[1], env), restarts = dn.restarts, k = yoked_mem_k_s96d(seed, 0, 1), ref = rs[1],
                          ext = KC.orth0_ext_diag(rs[1], env), fl = fastlight_diag(rs[1], env))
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
        smem = sumc("REF_MEM_S4_ORTH0_C8")
        bstar = bl[argmax([sumc(f) for f in bl])]
        sref_a = sumc(bstar); wa = wins("REF_MEM_S4_ORTH0_C8", bstar)
        perseed = Dict(s => maximum(S[(s, f)] for f in bl) for s in DEV_SEEDS)
        sref_b = sum(perseed[s] for s in DEV_SEEDS); wb = count(s -> S[(s, "REF_MEM_S4_ORTH0_C8")] > perseed[s], DEV_SEEDS)
        d2a = smem > 0 && Hd * smem >= Hn * sref_a && wa >= Wn
        d2b = smem > 0 && Hd * smem >= Hn * sref_b && wb >= Wn
        say("D2.1(a) S_mem $smem vs b* = $bstar (sum $sref_a): $Hd*S_mem = $(Hd * smem) >= $Hn*S_b* = $(Hn * sref_a) $(Hd * smem >= Hn * sref_a); wins $wa/4 -> ", d2a ? "PASS" : "FAIL")
        say("D2.1(b) S_mem $smem vs sum M_i $sref_b ($(join([perseed[s] for s in DEV_SEEDS], "/"))): $(Hd * smem) >= $(Hn * sref_b) $(Hd * smem >= Hn * sref_b); wins $wb/4 -> ", d2b ? "PASS" : "FAIL")
        d2c = true
        for c in ("MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8")
            w = wins("REF_MEM_S4_ORTH0_C8", c); d2c &= w >= Wn
            say("D2.2 REF_MEM_S4_ORTH0_C8 vs $c: wins $w/4 (sum $smem vs $(sumc(c))) -> ", w >= Wn ? "PASS" : "FAIL")
        end
        nm8 = sumc("NOMASK_MEM_C8"); nr6 = sumc("NOMASK_REF_C6")
        d2d = G["nomask_noninf_den"] * nm8 >= G["nomask_noninf_num"] * nr6
        say("D2.3 unmasked: 10*S_nomask_mem = $(10 * nm8) >= 9*S_nomask_nomem = $(9 * nr6) -> ", d2d ? "PASS" : "FAIL")
        for s in DEV_SEEDS
            L = logs[s]; r = L.ref
            say("  seed $s: donor restarts $(L.restarts), yoked k $(L.k); REF_MEM_S4_ORTH0 dark heads with s_intero 1: $(count(t -> light_at(t) == 0 && r.intero[t+1] == 1, 0:r.ep.steps-1))")
            show_diag("    seed $s REF_MEM_S4_ORTH0_C8", r.diag); show_ext("    seed $s REF_MEM_S4_ORTH0_C8", L.ext)
            show_fastlight("    seed $s REF_MEM_S4_ORTH0_C8", L.fl)
            say("    dark patch moves (s, s_intero, hungry+k, recontact+k): ", join(["($(x.s),$(x.intero),$(x.hungry_after),$(x.recontact_after))" for x in L.dl], " "))
        end
        gates["D2"] = d2a && d2b && d2c && d2d
        say("D2 -> ", gates["D2"] ? "PASS" : "FAIL")
        # D3
        say("== D3 (W_0 = 0, G_dev = $G_DEV, N_POP = $N_POP, re-evaluation on make_env_p22_occ_fastlight(seed, $G_DEV), N_REEVAL = $N_REEVAL, n_cost 8)")
        npass = 0; sref3 = 0; mean_reset = Rational{BigInt}(0); s_rtot = 0; nfull = true
        for seed in DEV_SEEDS
            L = d3_lineage(seed); maxerr = max(maxerr, L.maxerr); npass += L.pass
            sref3 += L.s_ref; s_rtot += L.s_rarm; nfull &= L.n_reeval_reset == N_REEVAL
            mean_reset += L.n_reeval_reset == 0 ? 0 : Rational{BigInt}(L.s_rarm, L.n_reeval_reset)
            say("  seed $seed: LIVE paid per g $(L.paid); reeval n $(L.n_reeval), mem-structured W $(L.n_struct), S(MEM_LIVE) $(L.s_live) vs S(MEM_RESET_EVAL) $(L.s_reset) -> ", L.pass ? "pass" : "no")
            say("    RESET arm paid per g $(L.paid_reset); reeval n $(L.n_reeval_reset), S(EVOLVED_RESET) $(L.s_rarm); REF_MEM_S4_ORTH0 on the g = $G_DEV env $(L.s_ref)")
            say("    E_mem' live: x n $(L.ex.n) flip $(qs(L.ex.flip_q)) delta $(qs(L.ex.delta_q)) equiv $(qs(L.ex.equiv_q)); y n $(L.ey.n) flip $(qs(L.ey.flip_q)) delta $(qs(L.ey.delta_q)) equiv $(qs(L.ey.equiv_q)); reset flip x $(qs(L.zx.flip_q)) y $(qs(L.zy.flip_q))")
        end
        d31 = npass >= G["d3_min_pass_lineages"]
        say("D3 E_mem' null: every MEM_RESET_EVAL run flip 0 on both axes (asserted per run, PROBE-NULL-REJECT otherwise; require_emem_null_flip_zero = $(G["require_emem_null_flip_zero"]))")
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
