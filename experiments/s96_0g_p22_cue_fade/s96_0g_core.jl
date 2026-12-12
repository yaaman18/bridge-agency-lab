# S96-0g (Phase 3 entry structural revision after the S96-0f GS_PRECHECK_FAIL: the short-flash delayed-cue environment with a
# dark-end natural fade P22-DELAYED-CUE-FADE x CONT_LIN30_S4 inherited unchanged) core: s96_0f_core.jl included unchanged (sha256
# checked), the 25 unchanged files and the 2 new fade contracts, the 27 existing freezes (87 entries), the environment (home 40 FEED +
# 8 trials x [8 light cue at P_{k-1} + 5 d_k, 96 dark FEED at P_{k-1} + 10 d_k, 16 dark OFF with zero supply]), the 11 independent
# "S96-0g:*" tags, the phase-preserving self-yoked memory, REF_MEM_S4_CUE3 (+224 / -224 / 0 vision, +251 own state; REF_MEM_S4_CUE
# and REF_MEM_S4_CUE2 untouched), the CueFadeEnv-aware in-place / deepcopy engines, the full-delay first-hungry-step E_mem' over the
# 112 dark steps with the descriptive first_hungry_phase label and the per-trial descriptive diagnostics (trial 1 vs trials 2..8).
# Spec: discussion/notes/D-S96-0g-CUE-FADE-HOLD.md (r1.1) §1 P1..P4; contracts: port_mapping_contract_p22_delayed_cue_fade.toml,
# species_aue_2d_p22_mem_s4_delayed_cue_fade.toml; predictions: gs_precheck_predictions.toml, dev_predictions.toml.
#
# Interpretation points fixed here (to be reviewed before freeze-s96-0g-gs-precheck.txt):
#   (h1) OFF (s in s_k + 104 .. s_k + 119): core/matter.jl step! iterates its sources, so the engines pass an empty collection (the
#        in-place engine (), the reference Tuple{Int,Float64}[]): no port_take!, port.inflow unchanged, the conservation check as
#        on every step. env.centers / env.sites keep P_target(k) on OFF (16 jumps; the head records and the metrics read them);
#        only the supply is gated, by feed_at_fade (in-place) / the contract-rebuilt FEED_REF_FADE (reference). A plain SC.Env
#        (NOMASK) is always fed from env.sites, as the frozen S953Core / S960bCore engines.
#   (h2) E_mem' window k: s_k = trial_start(k), s0 = s_k + T_CUE, s_end = min(length(r.intero) - 1, s_k + T_TRIAL - 1) (== s0 + 111);
#        s_h = the first s in s0..s_end with r.intero[s + 1] == 1 (none -> not eligible); history s_k..s_h - 1 (8 + delta steps,
#        delta = s_h - s0 in 0..111, <= 119) replayed by S960fCore.probe_mem_history_axes_hungry (accepts 1..119) unchanged;
#        first_hungry_phase = delta < T_DARK_FEED ? :feed : :off (descriptive only).
#   (h3) fade_trial_diag reads trial k only when its light end s_k + 7 was reached (else every field nothing). Light fields on
#        s_k..s_k + 7 (both_on_count over the 8 light heads, early_both_on_0_3 over s_k..s_k + 3, sk_opp_on at s_k); dark fields on
#        the reached dark heads D = s_k + 8 .. min(s_k + 119, steps - 1); t0 = the first dark head overlapping target_sites[k];
#        redeparture_count_while_h_ge_256 as S96-0e (after t1 = t0 + lag, the whole dark incl. OFF); early_redepart_before_96 =
#        heads t0 + 1 .. min(s_k + 103, last(D)) with h_in[d_k] >= 256 and vel_cmd != (0, 0); post_arrival_h_ge_256_steps = heads
#        t0 + 1 .. last(D) with h_in[d_k] >= 256; off_phase_survived = s_k + 119 < steps; dark96_h_abs_max / dark112_h_abs_max =
#        max_m |h_cur[m]| at s_k + 103 / s_k + 119 when reached. Trial 1 (no prior OFF) and trials 2..8 are summarised separately.

module S960gCore

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s96_0f_p22_cue_hold", "s96_0f_core.jl"))   # unchanged (sha256 checked below)
import .S960fCore
const KF = S960fCore
const KE = KF.S960eCore
const KD = KE.S960dCore
const KC = KD.S960cCore
import .S960fCore: B, SC, H0, HState, Lin90, lin90_idx, MemResult, opp_dir, perp_dirs
const C3 = B.C3

export S960fCore, KF, KE, KD, KC, C3, B, SC, H0, HState, Lin90, lin90_idx, MemResult, opp_dir, perp_dirs, TAG_EXPERIMENT_S96G, SPECIES_ID_FADE, REF_POLICY_CUE3, SHA_S96_0F_CORE, PATH_S96_0F_CORE,
       SHA_MAPPING_FADE, SHA_SPECIES_FADE, PATH_MAPPING_FADE, PATH_SPECIES_FADE, UNCHANGED_25, NEW_CONTRACTS_2_FADE,
       verify_contracts_s96g!, check_fade_mapping_fields, check_fade_species_fields, OCC_KEYS_FADE, OCC_CHANGED_KEYS_FADE,
       OCC_NEW_KEYS_FADE, EXISTING_FREEZES_27, N_EXISTING_FREEZE_FILES_S96G, N_EXISTING_FREEZE_ENTRIES_S96G,
       verify_existing_freezes_s96g!, T_START, N_TRIALS, T_TRIAL, T_CUE, T_DARK, T_DARK_FEED, T_DARK_OFF, D_CUE, D_DARK, D_TOTAL,
       HOME_CENTER, LIGHT_SUM_FADE, DARK_SUM_FADE, DARK_FEED_SUM_FADE, DARK_OFF_SUM_FADE, N_JUMPS_FADE, LIGHT_END_STEPS_FADE,
       DARK_FEED_END_STEPS_FADE, DARK_END_STEPS_FADE, TAGS_S96G, STEP_HEAD_ORDER_FADE, PATCH_CENTER_RULE_FADE, light_at_fade,
       feed_at_fade, light_from_contract_fade, feed_from_contract_fade, LIGHT_REF_FADE, FEED_REF_FADE, verify_light_schedule_fade,
       verify_feed_schedule_fade, trial_start, trial_of, trial_patch_dirs_s96g, step_mod, patch_centers_p22_fade, n_jumps,
       CueFadeEnv, make_env_p22_fade, make_donor_env_p22_s96g, base_env_fade, trial_dir_at, supply_sites_fade, yoked_mem_k_s96g,
       yoked_mem_src_idx_fade, verify_yoked_mem_phase_fade, shifted_h_self_s96g, build_self_mem_donor_s96g, mutate_lin90_s96g,
       REF_MEM_S4_CUE3, head_rec_fade, run_p22_fade_episode!, run_p22_fade_deepcopy_ref, probe_segments_fade_hungry,
       probe_mem_run_fade_hungry, fade_hungry_diag, fade_trial_diag, trial_group_summary, DARK96_BOUND, DARK112_BOUND

# ================================================================ constants (§1 P1, P2; == the 2 contracts and the 2 prediction files)
const TAG_EXPERIMENT_S96G = "S96-0g"
const SPECIES_ID_FADE = "AUE-2D-Spatial-P22-MoveConserved-MemS4-DelayedCueFade"
const REF_POLICY_CUE3 = "REF_MEM_S4_CUE3"
const T_START = 40
const N_TRIALS = 8
const T_TRIAL = 120
const T_CUE = 8
const T_DARK = 112
const T_DARK_FEED = 96
const T_DARK_OFF = 16
const D_CUE = 5
const D_DARK = 5
const D_TOTAL = 10
const HOME_CENTER = (12, 12)
const LIGHT_SUM_FADE = 104
const DARK_SUM_FADE = 896
const DARK_FEED_SUM_FADE = 768
const DARK_OFF_SUM_FADE = 128
const N_JUMPS_FADE = 16
const LIGHT_END_STEPS_FADE = (47, 167, 287, 407, 527, 647, 767, 887)
const DARK_FEED_END_STEPS_FADE = (143, 263, 383, 503, 623, 743, 863, 983)
const DARK_END_STEPS_FADE = (159, 279, 399, 519, 639, 759, 879, 999)
const DARK96_BOUND = 134                # |h_d| after 96 zero-vision updates from |h| <= 1024 (decay_1024_96)
const DARK112_BOUND = 91                # |h_d| after 112 zero-vision updates (decay_1024_112)
const TAG_PATCH_DIR_G = "S96-0g:patch_dir"
const TAG_DONOR_DIR_G = "S96-0g:donor_patch_dir"
const TAG_YOKED_K_G = "S96-0g:yoked_k"
const TAGS_S96G = (TAG_PATCH_DIR_G, TAG_DONOR_DIR_G, TAG_YOKED_K_G, "S96-0g:mut_act_gate", "S96-0g:mut_act_row",
                   "S96-0g:mut_act_val", "S96-0g:mut_mem_gate", "S96-0g:mut_mem_row", "S96-0g:mut_mem_val", "S96-0g:pick",
                   "S96-0g:reeval_pick")
(T_START + N_TRIALS * T_TRIAL == SC.T_GEN && T_CUE + T_DARK == T_TRIAL && T_DARK_FEED + T_DARK_OFF == T_DARK &&
 D_CUE + D_DARK == D_TOTAL && T_START + N_TRIALS * T_CUE == LIGHT_SUM_FADE && N_TRIALS * T_DARK == DARK_SUM_FADE &&
 N_TRIALS * T_DARK_FEED == DARK_FEED_SUM_FADE && N_TRIALS * T_DARK_OFF == DARK_OFF_SUM_FADE && N_JUMPS_FADE == 2 * N_TRIALS &&
 LIGHT_END_STEPS_FADE == ntuple(k -> T_START + T_TRIAL * (k - 1) + T_CUE - 1, N_TRIALS) &&
 DARK_FEED_END_STEPS_FADE == ntuple(k -> T_START + T_TRIAL * (k - 1) + T_CUE + T_DARK_FEED - 1, N_TRIALS) &&
 DARK_END_STEPS_FADE == ntuple(k -> T_START + T_TRIAL * k - 1, N_TRIALS)) || error("S96-0g: schedule constants")

const SHA_S96_0F_CORE = "105474322a49bd4b3be94f606e43f3142246510eed92252c6faa458e78134910"
const SHA_MAPPING_FADE = "a8251953e61d1b2d214e888a85b86fd798a546032ac545f31be1582269e979f7"
const SHA_SPECIES_FADE = "4a77ccd67a61d3958eed52aaa915ab8b22473f63afd94d798a70b67dd6ceb9a4"
const PATH_S96_0F_CORE = joinpath(B.EXP, "s96_0f_p22_cue_hold", "s96_0f_core.jl")
const PATH_MAPPING_FADE = joinpath(@__DIR__, "port_mapping_contract_p22_delayed_cue_fade.toml")
const PATH_SPECIES_FADE = joinpath(@__DIR__, "species_aue_2d_p22_mem_s4_delayed_cue_fade.toml")
const UNCHANGED_25 = (KF.UNCHANGED_24..., (PATH_S96_0F_CORE, SHA_S96_0F_CORE))
const NEW_CONTRACTS_2_FADE = ((PATH_MAPPING_FADE, SHA_MAPPING_FADE), (PATH_SPECIES_FADE, SHA_SPECIES_FADE))
const EXISTING_FREEZES_27 = [KF.EXISTING_FREEZES_26..., "freeze-s96-0f-gs-precheck.txt"]
const N_EXISTING_FREEZE_FILES_S96G = 27
const N_EXISTING_FREEZE_ENTRIES_S96G = 87
(length(UNCHANGED_25) == 25 && length(EXISTING_FREEZES_27) == N_EXISTING_FREEZE_FILES_S96G) || error("S96-0g: ref / freeze counts")

# ================================================================ the startup checks (§1 P3)
sha_file(p) = bytes2hex(open(sha256, p))
const STEP_HEAD_ORDER_FADE = ["set_patch_from_delayed_cue_fade_schedule", KE.STEP_HEAD_ORDER_CUE[2:end]...]
const PATCH_CENTER_RULE_FADE = "s < 40: P_0=(12,12) FEED; trial k in 1..8 (s_k=40+120*(k-1)): s in s_k..s_k+7 -> P_cue(k)=mod(P_{k-1}+5*d_k,24) FEED; s in s_k+8..s_k+103 -> P_target(k)=mod(P_{k-1}+10*d_k,24) FEED; s in s_k+104..s_k+119 -> OFF (empty patch_sites, zero supply); P_k=P_target(k)"
const OCC_NEW_KEYS_FADE = Set(["t_dark_feed", "t_dark_off", "dark_feed_sum_1000", "dark_off_sum_1000"])
const OCC_CHANGED_KEYS_FADE = Set(["mode", "t_cue", "t_dark", "d_cue", "d_dark", "d_total", "light_formula", "light_sum_1000",
                                   "dark_sum_1000", "patch_dir_tag", "patch_center_rule", "step_head_order"])
const OCC_KEYS_FADE = union(KE.OCC_KEYS_CUE, OCC_NEW_KEYS_FADE)
# old: the parsed S96-0e delayed-cue mapping (checked by S960eCore.verify_contracts_s96e!); every top-level entry but schema /
# species_id / [occlusion_schedule] equals it; [occlusion_schedule] holds the S96-0e keys + the 4 fade keys, the values that differ
# from S96-0e are exactly OCC_CHANGED_KEYS_FADE and every value is the fade value (type included).
function check_fade_mapping_fields(t::AbstractDict, old::AbstractDict)
    o = "occlusion_schedule"
    f(sec, k) = (haskey(t, sec) && haskey(t[sec], k)) ? t[sec][k] : error("CONTRACT: fade mapping [$sec] $k missing")
    (get(t, "schema", "") == "aue_2d_port_mapping_p22_delayed_cue_fade_v1" && get(t, "species_id", "") == SPECIES_ID_FADE &&
     get(t, "derived_from_mapping", "") == "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml" &&
     get(t, "derived_from_mapping_sha256", "") == C3.SHA_MAPPING_P22 && get(t, "phenomenal_claim", "") == "not_certified" &&
     get(t, "read_timing", "") == "step_head_before_matter_step") || error("CONTRACT: fade mapping header")
    Set(keys(t)) == Set(keys(old)) || error("CONTRACT: fade mapping top-level keys $(sort(collect(keys(t))))")
    for k in keys(old)
        k in ("schema", "species_id", o) && continue
        t[k] == old[k] || error("CONTRACT: fade mapping [$k] != the S96-0e delayed-cue mapping")
    end
    (t[o] isa AbstractDict && Set(keys(t[o])) == OCC_KEYS_FADE) || error("CONTRACT: fade mapping [$o] keys")
    Set(k for k in keys(old[o]) if t[o][k] != old[o][k]) == OCC_CHANGED_KEYS_FADE ||
        error("CONTRACT: fade mapping [$o] differs from S96-0e in $(sort([k for k in keys(old[o]) if t[o][k] != old[o][k]]))")
    (f(o, "mode") == "deterministic_home40_8trial_delayed_cue_fade_vision_mask" && f(o, "t_gen") === SC.T_GEN &&
     f(o, "t_start") === T_START && f(o, "n_trials") === N_TRIALS && f(o, "t_trial") === T_TRIAL && f(o, "t_cue") === T_CUE &&
     f(o, "t_dark") === T_DARK && f(o, "t_dark_feed") === T_DARK_FEED && f(o, "t_dark_off") === T_DARK_OFF &&
     f(o, "d_cue") === D_CUE && f(o, "d_dark") === D_DARK && f(o, "d_total") === D_TOTAL &&
     f(o, "home_center") == collect(HOME_CENTER) && eltype(f(o, "home_center")) == Int64 &&
     f(o, "light_formula") == "s < 40 ? 1 : (((s - 40) % 120) < 8 ? 1 : 0)" && f(o, "light_sum_1000") === LIGHT_SUM_FADE &&
     f(o, "dark_sum_1000") === DARK_SUM_FADE && f(o, "dark_feed_sum_1000") === DARK_FEED_SUM_FADE &&
     f(o, "dark_off_sum_1000") === DARK_OFF_SUM_FADE && f(o, "patch_dir_tag") == TAG_PATCH_DIR_G &&
     f(o, "patch_dir_rule") == old[o]["patch_dir_rule"] && f(o, "patch_center_rule") == PATCH_CENTER_RULE_FADE &&
     f(o, "patch_jump_count_total") === N_JUMPS_FADE && f(o, "masked_inputs") == ["s_E", "s_W", "s_S", "s_N"] &&
     f(o, "unmasked_inputs") == ["s_intero"] && f(o, "masked_value") === 0 && f(o, "step_head_order") == STEP_HEAD_ORDER_FADE &&
     f(o, "step_head_order")[2:end] == old[o]["step_head_order"][2:end]) || error("CONTRACT: fade mapping [$o]")
    lc = light_from_contract_fade(t); fc = feed_from_contract_fade(t)
    (lc == [light_at_fade(s) for s in 0:SC.T_GEN-1] && sum(lc) == f(o, "light_sum_1000") && count(==(0), lc) == f(o, "dark_sum_1000")) ||
        error("CONTRACT: fade light / dark schedule != the rebuilt schedule")
    (fc == [feed_at_fade(s) for s in 0:SC.T_GEN-1] && count(==(0), fc) == f(o, "dark_off_sum_1000") &&
     count(s -> lc[s] == 0 && fc[s] == 1, 1:SC.T_GEN) == f(o, "dark_feed_sum_1000") && all(s -> lc[s] == 0 || fc[s] == 1, 1:SC.T_GEN)) ||
        error("CONTRACT: fade FEED / OFF schedule != the rebuilt schedule")
    n_jumps(patch_centers_p22_fade((1, 3, 2, 4, 1, 2, 4, 3))) == f(o, "patch_jump_count_total") ||
        error("CONTRACT: fade patch jump count != the generator")
    return true
end
# old: the parsed S96-0e delayed-cue species; everything but species_id / spec_version / mapping_spec_hash must equal it.
function check_fade_species_fields(t::AbstractDict, old::AbstractDict; mapping_sha::String = SHA_MAPPING_FADE)
    (get(t, "species_id", "") == SPECIES_ID_FADE && get(t, "spec_version", "") == "0.5.4" &&
     get(t, "mapping_spec_hash", "") == mapping_sha && mapping_sha == SHA_MAPPING_FADE &&
     get(t, "phenomenal_claim", "") == "not_certified") || error("CONTRACT: fade species header")
    Set(keys(t)) == Set(keys(old)) || error("CONTRACT: fade species keys $(sort(collect(keys(t))))")
    for k in keys(old)
        k in ("species_id", "spec_version", "mapping_spec_hash") && continue
        t[k] == old[k] || error("CONTRACT: fade species $k != the S96-0e delayed-cue species")
    end
    return true
end
# refs / new_refs (tests only) replace the 25 unchanged and the 2 new (path, sha256) pairs; occ / species (tests only) replace the
# parsed new contracts. Then the S96-0f check (24, S96-0e 21 + 2, S96-0d, S96-0c, S96-0b) and the fade fields.
function verify_contracts_s96g!(; refs = UNCHANGED_25, new_refs = NEW_CONTRACTS_2_FADE, occ = nothing, species = nothing)
    length(refs) == 25 || error("CONTRACT: $(length(refs)) unchanged refs, expected 25")
    length(new_refs) == 2 || error("CONTRACT: $(length(new_refs)) new contract refs, expected 2")
    for (p, h) in (refs..., new_refs...)
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, B.LAB))) != $h")
    end
    KF.verify_contracts_s96f!()
    check_fade_mapping_fields(occ === nothing ? TOML.parsefile(PATH_MAPPING_FADE) : occ, TOML.parsefile(KE.PATH_MAPPING_CUE))
    check_fade_species_fields(species === nothing ? TOML.parsefile(PATH_SPECIES_FADE) : species, TOML.parsefile(KE.PATH_SPECIES_CUE);
                              mapping_sha = sha_file(PATH_MAPPING_FADE))
    return true
end
# The 26 S96-0f existing freezes + freeze-s96-0f-gs-precheck.txt: 27 files, 87 entries (read_fn: tests only).
verify_existing_freezes_s96g!(; files = EXISTING_FREEZES_27, read_fn = f -> read(joinpath(B.EXP, f), String),
                              n_files = N_EXISTING_FREEZE_FILES_S96G, n_entries = N_EXISTING_FREEZE_ENTRIES_S96G) =
    KF.verify_existing_freezes_s96f!(; files = files, read_fn = read_fn, n_files = n_files, n_entries = n_entries)

# ================================================================ P22-DELAYED-CUE-FADE (§1 P1)
function light_at_fade(s::Integer)::Int
    0 <= s < SC.T_GEN || error("LIGHT: step $s outside 0..$(SC.T_GEN - 1)")
    return s < T_START ? 1 : (((s - T_START) % T_TRIAL) < T_CUE ? 1 : 0)
end
# 1 = the patch is fed (home, cue, dark FEED), 0 = OFF (s_k + 104 .. s_k + 119).
function feed_at_fade(s::Integer)::Int
    0 <= s < SC.T_GEN || error("FEED: step $s outside 0..$(SC.T_GEN - 1)")
    return s < T_START ? 1 : (((s - T_START) % T_TRIAL) < T_CUE + T_DARK_FEED ? 1 : 0)
end
# The schedules rebuilt from the contract's phase lengths (not from the formula).
function light_from_contract_fade(t::AbstractDict)::Vector{Int}
    o = t["occlusion_schedule"]; v = fill(1, o["t_start"])
    for _ in 1:o["n_trials"]; append!(v, fill(1, o["t_cue"])); append!(v, fill(0, o["t_dark"])); end
    length(v) == o["t_gen"] || error("LIGHT: rebuilt schedule has $(length(v)) steps, expected $(o["t_gen"])")
    return v
end
function feed_from_contract_fade(t::AbstractDict)::Vector{Int}
    o = t["occlusion_schedule"]; v = fill(1, o["t_start"])
    o["t_dark_feed"] + o["t_dark_off"] == o["t_dark"] || error("FEED: t_dark_feed + t_dark_off != t_dark")
    for _ in 1:o["n_trials"]; append!(v, fill(1, o["t_cue"] + o["t_dark_feed"])); append!(v, fill(0, o["t_dark_off"])); end
    length(v) == o["t_gen"] || error("FEED: rebuilt schedule has $(length(v)) steps, expected $(o["t_gen"])")
    return v
end
const LIGHT_REF_FADE = Tuple(light_from_contract_fade(TOML.parsefile(PATH_MAPPING_FADE)))
const FEED_REF_FADE = Tuple(feed_from_contract_fade(TOML.parsefile(PATH_MAPPING_FADE)))
(length(LIGHT_REF_FADE) == SC.T_GEN && length(FEED_REF_FADE) == SC.T_GEN) || error("LIGHT / FEED: rebuilt schedule length")
function verify_light_schedule_fade(fn; ref = LIGHT_REF_FADE)
    v = [fn(s) for s in 0:SC.T_GEN-1]
    all(x -> x == 0 || x == 1, v) || error("LIGHT: non-binary value")
    sum(v) == LIGHT_SUM_FADE || error("LIGHT: sum(light) = $(sum(v)) != $LIGHT_SUM_FADE")
    count(==(0), v) == DARK_SUM_FADE || error("LIGHT: dark steps $(count(==(0), v)) != $DARK_SUM_FADE")
    k = findfirst(s -> v[s+1] != ref[s+1], 0:SC.T_GEN-1)
    k === nothing || error("LIGHT: schedule differs from the contract at step $(k - 1)")
    return true
end
function verify_feed_schedule_fade(fn; ref = FEED_REF_FADE)
    v = [fn(s) for s in 0:SC.T_GEN-1]
    all(x -> x == 0 || x == 1, v) || error("FEED: non-binary value")
    count(==(0), v) == DARK_OFF_SUM_FADE || error("FEED: OFF steps $(count(==(0), v)) != $DARK_OFF_SUM_FADE")
    count(s -> LIGHT_REF_FADE[s+1] == 0 && v[s+1] == 1, 0:SC.T_GEN-1) == DARK_FEED_SUM_FADE || error("FEED: dark FEED steps != $DARK_FEED_SUM_FADE")
    k = findfirst(s -> v[s+1] != ref[s+1], 0:SC.T_GEN-1)
    k === nothing || error("FEED: schedule differs from the contract at step $(k - 1)")
    return true
end
for s in 0:SC.T_GEN-1
    (light_at_fade(s) == LIGHT_REF_FADE[s+1] && feed_at_fade(s) == FEED_REF_FADE[s+1]) || error("LIGHT / FEED: != contract at $s")
end
(sum(LIGHT_REF_FADE) == LIGHT_SUM_FADE && count(==(0), LIGHT_REF_FADE) == DARK_SUM_FADE && count(==(0), FEED_REF_FADE) == DARK_OFF_SUM_FADE) ||
    error("LIGHT / FEED: 104 / 896 / 128")
trial_start(k::Integer)::Int = (1 <= k <= N_TRIALS) ? T_START + T_TRIAL * (k - 1) : error("TRIAL: k = $k")
trial_of(s::Integer)::Int = (0 <= s < SC.T_GEN) ? (s < T_START ? 0 : div(s - T_START, T_TRIAL) + 1) : error("TRIAL: step $s")
# d_1 = U4 + 1; d_k (k = 2..8) = the (U3 + 1)-th of the 3 directions != d_{k-1} in ascending order (1 = E, 2 = W, 3 = S, 4 = N).
function trial_patch_dirs_s96g(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR_G)::NTuple{8,Int}
    d = zeros(Int, N_TRIALS)
    d[1] = Int(SC.derive_u32(tag, seed, g, 0) % 4) + 1
    for k in 2:N_TRIALS
        r = [x for x in 1:4 if x != d[k-1]]
        d[k] = r[Int(SC.derive_u32(tag, seed, g, k - 1) % 3) + 1]
    end
    return Tuple(d)
end
n_jumps(cs::Vector{NTuple{2,Int}}) = count(s -> cs[s+1] != cs[s], 1:SC.T_GEN-1)
step_mod(p::NTuple{2,Int}, d::Integer, n::Integer) = (mod(p[1] + n * SC.DIRS[d][1], SC.WW), mod(p[2] + n * SC.DIRS[d][2], SC.HH))
# centers[s + 1] at step s: P_0 for s < 40; trial k: P_cue(k) on s_k..s_k + 7, P_target(k) on s_k + 8..s_k + 119 (OFF keeps the
# centre, only the supply stops; 16 jumps).
function patch_centers_p22_fade(dirs::NTuple{8,Int})::Vector{NTuple{2,Int}}
    (all(d -> 1 <= d <= 4, dirs) && all(dirs[k+1] != dirs[k] for k in 1:N_TRIALS-1)) || error("PATCH: trial directions $dirs")
    cs = Vector{NTuple{2,Int}}(undef, SC.T_GEN); p = HOME_CENTER
    for s in 0:T_START-1; cs[s+1] = p; end
    for k in 1:N_TRIALS
        sk = trial_start(k); pc = step_mod(p, dirs[k], D_CUE); pt = step_mod(p, dirs[k], D_TOTAL)
        for s in sk:sk+T_CUE-1; cs[s+1] = pc; end
        for s in sk+T_CUE:sk+T_TRIAL-1; cs[s+1] = pt; end
        p = pt
    end
    n_jumps(cs) == N_JUMPS_FADE || error("PATCH: $(n_jumps(cs)) jumps, expected $N_JUMPS_FADE")
    return cs
end
struct CueFadeEnv
    env::SC.Env                         # dirs = trial_dirs[1:4]; centers / sites keep P_target(k) on OFF
    trial_dirs::NTuple{8,Int}
    p_prev::Vector{NTuple{2,Int}}       # P_{k-1}
    p_cue::Vector{NTuple{2,Int}}
    p_target::Vector{NTuple{2,Int}}
    prev_sites::Vector{NTuple{9,Int}}
    cue_sites::Vector{NTuple{9,Int}}
    target_sites::Vector{NTuple{9,Int}}
end
function make_env_p22_fade(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR_G)::CueFadeEnv
    d = trial_patch_dirs_s96g(seed, g; tag = tag); cs = patch_centers_p22_fade(d)
    pp = NTuple{2,Int}[]; pc = NTuple{2,Int}[]; pt = NTuple{2,Int}[]; p = HOME_CENTER
    for k in 1:N_TRIALS
        push!(pp, p); push!(pc, step_mod(p, d[k], D_CUE)); push!(pt, step_mod(p, d[k], D_TOTAL)); p = pt[end]
    end
    env = SC.Env(Int(seed), Int(g), (d[1], d[2], d[3], d[4]), cs, [SC.patch_sites(c) for c in cs])
    return CueFadeEnv(env, d, pp, pc, pt, [SC.patch_sites(c) for c in pp], [SC.patch_sites(c) for c in pc], [SC.patch_sites(c) for c in pt])
end
make_donor_env_p22_s96g(seed::Integer, g::Integer) = make_env_p22_fade(seed, g; tag = TAG_DONOR_DIR_G)
base_env_fade(e::CueFadeEnv) = e.env
base_env_fade(e::SC.Env) = e
trial_dir_at(e::CueFadeEnv, s::Integer) = (k = trial_of(s); k == 0 ? e.trial_dirs[1] : e.trial_dirs[k])
# The supply of step s (h1): the 9 patch sites, () on OFF; a plain SC.Env (NOMASK) is always fed.
supply_sites_fade(e::CueFadeEnv, s::Integer) = feed_at_fade(s) == 1 ? e.env.sites[s+1] : ()
supply_sites_fade(e::SC.Env, s::Integer) = e.sites[s+1]

# ================================================================ self-yoked memory (phase-preserving), the donor, the mutation
yoked_mem_k_s96g(seed::Integer, g::Integer, slot::Integer) = Int(SC.derive_u32(TAG_YOKED_K_G, seed, g, slot) % 7) + 1
function yoked_mem_src_idx_fade(s::Integer, k::Integer)::Int
    0 <= s < SC.T_GEN || error("YOKED-MEM: step $s")
    1 <= k <= 7 || error("YOKED-MEM: k = $k outside 1..7")
    return s < T_START ? Int(s) : T_START + Int(((s - T_START) + T_TRIAL * k) % (N_TRIALS * T_TRIAL))
end
function verify_yoked_mem_phase_fade(src_fn, light_fn = light_at_fade, feed_fn = feed_at_fade)
    seen = falses(SC.T_GEN)
    for s in 0:SC.T_GEN-1
        j = src_fn(s)
        0 <= j < SC.T_GEN || error("YOKED-MEM: src_idx($s) = $j outside 0..999")
        seen[j+1] && error("YOKED-MEM: src_idx not injective at $s")
        seen[j+1] = true
        light_fn(j) === light_fn(s) || error("YOKED-MEM: light(src_idx($s) = $j) != light($s)")
        feed_fn(j) === feed_fn(s) || error("YOKED-MEM: feed(src_idx($s) = $j) != feed($s)")
        s >= T_START && j == s && error("YOKED-MEM: fixed point at $s")
    end
    return true
end
function shifted_h_self_s96g(h_rec::Vector{HState}, seed::Integer, g::Integer, slot::Integer)
    length(h_rec) == SC.T_GEN || error("YOKED-MEM: h_rec has $(length(h_rec)) entries")
    k = yoked_mem_k_s96g(seed, g, slot)
    src = s -> yoked_mem_src_idx_fade(s, k)
    verify_yoked_mem_phase_fade(src)
    return HState[h_rec[src(s)+1] for s in 0:SC.T_GEN-1]
end
function build_self_mem_donor_s96g(seed::Integer, g::Integer, W::Lin90, n_cost::Int; buf::Union{Nothing,SC.SimBuf} = nothing)
    env = make_donor_env_p22_s96g(seed, g)
    r = buf === nothing ? run_p22_fade_deepcopy_ref(env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true) :
                          run_p22_fade_episode!(buf, env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true)
    (r.ep.steps == SC.T_GEN && length(r.h_in) == SC.T_GEN) || error("DONOR: $(length(r.h_in)) heads")
    return (h_rec = r.h_in, restarts = r.restarts, res = r)
end
# mutate_lin90_s96b's algorithm under the S96-0g:mut_* tags.
function mutate_lin90_s96g(W::Lin90, seed, g, slot, emit_seq; force_act::Bool = false, force_mem::Bool = false)
    B.validate_lin90(W)
    act = force_act || (SC.derive_u32("S96-0g:mut_act_gate", seed, g, slot, emit_seq) >> B.P_MUT_SHIFT) == 0
    mem = force_mem || (SC.derive_u32("S96-0g:mut_mem_gate", seed, g, slot, emit_seq) >> B.P_MUT_SHIFT) == 0
    (act || mem) || return (W, (act = false, o = 0, mem = false, r = 0))
    v = collect(W); o = 0; r = 0
    if act
        o, _ = B.S952Core.draw_row_from(att -> SC.derive_u32("S96-0g:mut_act_row", seed, g, slot, emit_seq, att))
        B.ih_row!(v, W, o, "S96-0g:mut_act_val", seed, g, slot, emit_seq)
    end
    if mem
        r = 6 + Int(SC.derive_u32("S96-0g:mut_mem_row", seed, g, slot, emit_seq) % UInt32(4))
        B.ih_row!(v, W, r, "S96-0g:mut_mem_val", seed, g, slot, emit_seq)
    end
    child = Tuple(v)::Lin90
    B.validate_lin90(child)
    for rr in 1:B.N_ROWS, j in 1:B.N_COLS
        (rr == o || rr == r) || child[lin90_idx(rr, j)] == W[lin90_idx(rr, j)] || error("MUTATE: unselected row $rr changed")
    end
    return (child, (act = act, o = o, mem = mem, r = r))
end

# ================================================================ REF_MEM_S4_CUE3 (§1 P2)
# Action rows 1..5 == REF_MEM_S4_ORTH0; state rows r = 5 + d: +224 own vision, -224 opposite vision, 0 the 2 orthogonal, +251 own state.
const REF_MEM_S4_CUE3 = B.mk90(v -> begin
    for i in 1:50; v[i] = KC.REF_MEM_S4_ORTH0[i]; end
    for d in 1:4
        v[lin90_idx(5 + d, d)] = 224; v[lin90_idx(5 + d, opp_dir(d))] = -224; v[lin90_idx(5 + d, 6 + d)] = 251
    end
end)

# ================================================================ the CueFadeEnv-aware engines (§1 P1 step-head order; h1)
function check_args_fade(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env, mask_vision, collect_diag)
    B.validate_lin90(W); B.S952Core.check_cost(n_cost)
    vision_mode in B.VISION_MODES || error("ENGINE: vision_mode $vision_mode")
    mem_mode in B.MEM_MODES || error("ENGINE: mem_mode $mem_mode")
    (mem_mode === :yoked) == (h_yoked !== nothing) || error("ENGINE: h_yoked iff mem_mode === :yoked")
    if h_yoked !== nothing
        (h_yoked isa Vector{HState} && length(h_yoked) == SC.T_GEN) || error("ENGINE: h_yoked must be 1000 NTuple{4,Int16}")
        all(h -> all(x -> B.H_MIN <= x <= B.H_MAX, h), h_yoked) || error("ENGINE: h_yoked entries outside [-1024, 1024]")
    end
    donor && mem_mode !== :live && error("ENGINE: donor only with mem_mode :live")
    (env isa CueFadeEnv || env isa SC.Env) || error("ENGINE: env must be a CueFadeEnv or a plain SC.Env")
    mask_vision == (env isa CueFadeEnv) ||
        error("ENGINE: mask_vision = true needs a CueFadeEnv (P22-DELAYED-CUE-FADE), false a plain SC.Env (unmasked P22)")
    collect_diag && !mask_vision && error("ENGINE: collect_diag needs the fade environment")
    return true
end
# The head record: (anchor, overlaps prev / cue / target sites of the head's trial).
function head_rec_fade(e::CueFadeEnv, s::Int, comp::Vector{Int})
    k = trial_of(s); a = isempty(comp) ? 0 : comp[1]
    k == 0 && return (a, false, false, false)
    ov(st) = any(i -> insorted(i, comp), st)
    return (a, ov(e.prev_sites[k]), ov(e.cue_sites[k]), ov(e.target_sites[k]))
end

function run_p22_fade_episode!(buf::SC.SimBuf, env_in::Union{SC.Env,CueFadeEnv}, name::String, W::Lin90, n_cost::Int,
                               vision_mode::Symbol, mem_mode::Symbol; mask_vision::Bool = true, h_yoked = nothing,
                               donor::Bool = false, collect_diag::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_fade(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env_in, mask_vision, collect_diag)
    env = base_env_fade(env_in); fade = env_in isa CueFadeEnv
    buf.w.p.EROSION == C3.EROSION_P22 || error("ENGINE: the buffer World is not a P22 World (use P22Buf())")
    w = SC.reset_world!(buf, env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = C3.MoveStats(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    vel_cmd = NTuple{2,Int}[]; vis_obs = NTuple{4,Int}[]; intero = Int[]; h_in_rec = HState[]; h_rec = HState[]
    ctl_rec = NTuple{5,Int}[]; heads = Tuple{Int,Bool,Bool,Bool}[]
    steps = 0; h_cur = H0
    for s in 0:SC.T_GEN-1
        nb = 0
        for i in 1:SC.NS; w.C[i] != 0 && (nb += 1); end
        if nb == 0
            donor || break
            w = SC.reset_world!(buf, env.dirs[1]); total0 = SC.total(w); exported = 0.0; restarts += 1; h_cur = H0
        end
        collect_diag && push!(heads, head_rec_fade(env_in, s, C3.find_main_component(w)[1]))
        cx, cy = SC.torus_centroid(w)
        raw = SC.vision(w.A, cx, cy)
        push!(vis_rec, raw)
        vo = B.masked_vis(vision_mode, mask_vision, light_at_fade(s), raw)
        si = SC.intero(w)
        inp = (vo[1], vo[2], vo[3], vo[4], si)
        hi = B.pick_h(mem_mode, h_yoked, h_cur, s)
        c, hn = B.eval_lin90_s4(W, inp, hi)
        h_cur = hn
        B.S952Core.check_head(inp, c)
        vc = B.ctl_to_vel(c)
        push!(vel_cmd, vc); push!(vis_obs, vo); push!(intero, si); push!(h_in_rec, hi); push!(h_rec, hn); push!(ctl_rec, c)
        out = (c[1], c[2], c[3], c[4], c[5], 1, nb == 0 ? count(!=(0x00), w.C) : nb)
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        if fade && feed_at_fade(s) == 0
            SC.step!(w, (), SC.NOCTL)                       # OFF: zero supply (h1)
        else
            ps = env.sites[s+1]
            for k in 1:9; buf.sources[k] = (ps[k], SC.PATCH_AMT); end
            SC.step!(w, buf.sources, SC.NOCTL)
        end
        mv = C3.move_main_comp_conserved!(w, vc[1], vc[2])
        SC.kc_upkeep!(w, n_cost)
        sp = nothing
        if any(!=(0x00), w.C)
            sp, dfr = SC.try_spore!(buf, w, n_cost, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($name)")
        SC.metrics_post!(m, w)
        C3.movestats!(ms, env, s, c, mv)
        obs === nothing || obs(s, w, inp, out, sp, mv, (hi, hn, raw))
    end
    ep = SC.EpResult(name, steps, spores, deferred, vis_rec, maxerr, m, SC.world_digest(w), restarts)
    dg = collect_diag ? (heads = heads,) : nothing
    return MemResult(ep, ms, vel_cmd, vis_obs, intero, h_in_rec, h_rec, ctl_rec, restarts, dg)
end

# The reference: a fresh deepcopy of the World every step, the body by findall, ref_* vision / intero / kc / spore, the move by
# ref_move, the light and the supply from the contract-rebuilt LIGHT_REF_FADE / FEED_REF_FADE, the organ as a 9 x 10 matrix
# product, the body by S960eCore.ref_main_comp.
function run_p22_fade_deepcopy_ref(env_in::Union{SC.Env,CueFadeEnv}, name::String, W::Lin90, n_cost::Int, vision_mode::Symbol,
                                   mem_mode::Symbol; mask_vision::Bool = true, h_yoked = nothing, donor::Bool = false,
                                   collect_diag::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_fade(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env_in, mask_vision, collect_diag)
    env = base_env_fade(env_in)
    w = C3.ref_fresh_p22(env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = C3.MoveStats(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    vel_cmd = NTuple{2,Int}[]; vis_obs = NTuple{4,Int}[]; intero = Int[]; h_in_rec = HState[]; h_rec = HState[]
    ctl_rec = NTuple{5,Int}[]; heads = Tuple{Int,Bool,Bool,Bool}[]
    steps = 0; hc = H0
    for s in 0:SC.T_GEN-1
        body = findall(!=(0x00), w.C)
        if isempty(body)
            donor || break
            w = C3.ref_fresh_p22(env.dirs[1]); total0 = SC.total(w); exported = 0.0; restarts += 1; hc = H0
            body = findall(!=(0x00), w.C)
        end
        collect_diag && push!(heads, head_rec_fade(env_in, s, KE.ref_main_comp(w)))
        cx, cy = SC.ref_centroid(w, body)
        raw = SC.ref_vision(w, cx, cy)
        push!(vis_rec, raw)
        dark = mask_vision && LIGHT_REF_FADE[s+1] == 0
        vo = (vision_mode === :off || dark) ? (0, 0, 0, 0) : raw
        si = SC.ref_intero(w, body)
        inp = (vo[1], vo[2], vo[3], vo[4], si)
        hi = mem_mode === :reset ? H0 : mem_mode === :yoked ? h_yoked[s+1] : hc
        c, hn = B.eval_lin90_s4_ref(W, inp, hi)
        hc = hn
        B.S952Core.check_head(inp, c)
        vc = c[5] == 1 ? (0, 0) : (c[1] - c[2], c[3] - c[4])
        push!(vel_cmd, vc); push!(vis_obs, vo); push!(intero, si); push!(h_in_rec, hi); push!(h_rec, hn); push!(ctl_rec, c)
        out = (c[1], c[2], c[3], c[4], c[5], 1, length(body))
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        off = mask_vision && FEED_REF_FADE[s+1] == 0
        sources = off ? Tuple{Int,Float64}[] : [(i, SC.PATCH_AMT) for i in env.sites[s+1]]
        w = deepcopy(w)
        SC.step!(w, sources, SC.NOCTL)
        w, mv = C3.ref_move(w, vc[1], vc[2])
        SC.ref_kc!(w, n_cost)
        sp = nothing
        if !isempty(findall(!=(0x00), w.C))
            w, sp, dfr = SC.ref_spore(w, n_cost, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($name, ref)")
        SC.metrics_post!(m, w)
        C3.movestats!(ms, env, s, c, mv)
        obs === nothing || obs(s, w, inp, out, sp, mv, (hi, hn, raw))
    end
    ep = SC.EpResult(name, steps, spores, deferred, vis_rec, maxerr, m, SC.world_digest(w), restarts)
    dg = collect_diag ? (heads = heads,) : nothing
    return MemResult(ep, ms, vel_cmd, vis_obs, intero, h_in_rec, h_rec, ctl_rec, restarts, dg)
end
run_p22_fade_deepcopy_ref(::SC.SimBuf, env, args...; kw...) = run_p22_fade_deepcopy_ref(env, args...; kw...)

# ================================================================ the full-delay first-hungry-step E_mem' (§1 P3; h2)
function probe_segments_fade_hungry(r::MemResult)
    n = length(r.intero); segs = Any[]
    for k in 1:N_TRIALS
        sk = trial_start(k); s0 = sk + T_CUE; s_end = min(n - 1, sk + T_TRIAL - 1)
        s0 > s_end && continue
        i = findfirst(s -> r.intero[s+1] == 1, s0:s_end)
        i === nothing && continue
        s_h = s0 + i - 1; dl = s_h - s0
        push!(segs, (k = k, s_k = sk, s0 = s0, s_h = s_h, delta = dl, first_hungry_phase = dl < T_DARK_FEED ? :feed : :off,
                     hist = [(r.vis_obs[t+1], r.intero[t+1]) for t in sk:s_h-1], si = r.intero[s_h+1],
                     live_vel = r.vel_cmd[s_h+1], live_h_in = r.h_in[s_h+1]))
    end
    return segs
end
# Per axis (n included, nflip, dsum, nequiv) over the eligible windows of one run, plus n_eligible / n_live_match / the phase counts.
function probe_mem_run_fade_hungry(W::Lin90, r::MemResult; mem_mode::Symbol = :live)
    st = Dict(:x => [0, 0, 0, 0], :y => [0, 0, 0, 0]); ws = Any[]
    for sg in probe_segments_fade_hungry(r)
        p = KF.probe_mem_history_axes_hungry(W, sg.hist, sg.si; mem_mode = mem_mode)
        for (a, q) in ((:x, p.x), (:y, p.y))
            q.included || continue
            st[a] .+= (1, q.flip, q.dir, q.equiv)
        end
        push!(ws, (k = sg.k, s0 = sg.s0, s_h = sg.s_h, delta = sg.delta, first_hungry_phase = sg.first_hungry_phase,
                   live_h_in = sg.live_h_in, h_eval = p.h_eval, live_vel = sg.live_vel, replay_vel = p.vel,
                   live_match = p.vel == sg.live_vel, x = p.x, y = p.y))
    end
    return (x = Tuple(st[:x])::NTuple{4,Int}, y = Tuple(st[:y])::NTuple{4,Int}, n_eligible = length(ws),
            n_live_match = count(w -> w.live_match, ws), n_feed = count(w -> w.first_hungry_phase === :feed, ws),
            n_off = count(w -> w.first_hungry_phase === :off, ws), windows = ws)
end
function fade_hungry_diag(W::Lin90, r::MemResult, e::CueFadeEnv; mem_mode::Symbol = :live)
    pr = probe_mem_run_fade_hungry(W, r; mem_mode = mem_mode)
    rows = [(k = w.k, d_k = e.trial_dirs[w.k], s0 = w.s0, s_h = w.s_h, first_hungry_rel = w.delta,
             first_hungry_phase = w.first_hungry_phase, h_at_first_hungry = Int(w.live_h_in[e.trial_dirs[w.k]]),
             replay_h_eval_dk = Int(w.h_eval[e.trial_dirs[w.k]]), live_match = w.live_match) for w in pr.windows]
    ne = length(rows)
    return (rows = rows, n_eligible = ne, n_live_match = pr.n_live_match, n_feed = pr.n_feed, n_off = pr.n_off,
            max_first_hungry_rel = ne == 0 ? nothing : maximum(x.first_hungry_rel for x in rows),
            min_live_h_at_first_hungry = ne == 0 ? nothing : minimum(x.h_at_first_hungry for x in rows),
            min_replay_h_eval_dk = ne == 0 ? nothing : minimum(x.replay_h_eval_dk for x in rows), probe = pr)
end

# ================================================================ the per-trial descriptive diagnostics (§1 P1; h3)
const TRIAL_FIELDS_FADE = (:on_prev_at_start, :sk_opp_on, :vis_par_pos, :vis_par_neg, :net_par, :one_sided_pos_count,
                           :both_on_count, :cue_start_delay, :early_both_on_0_3, :p_cue_arrival_rel, :h_end, :dir_match,
                           :dark_target_arrival_rel, :dark_target_arrived, :s_intero_lag_after_entry, :dark_target_overshoot_cells,
                           :redeparture_count_while_h_ge_256, :early_redepart_before_96, :post_arrival_h_ge_256_steps,
                           :dark_harvest_spores, :off_phase_survived, :dark96_h_abs_max, :dark112_h_abs_max, :dark_end_h_dk)
habs(h) = maximum(abs(Int(x)) for x in h)
function fade_trial_diag(r::MemResult, e::CueFadeEnv)
    n = r.ep.steps
    r.diag === nothing && error("DIAG: fade_trial_diag needs a collect_diag run")
    hd = r.diag.heads; length(hd) == n || error("DIAG: $(length(hd)) head records != $n steps")
    sp_steps = [x.step for x in r.ep.spores]
    trials = Any[]
    for k in 1:N_TRIALS
        sk = trial_start(k); se = sk + T_CUE - 1; dk = e.trial_dirs[k]; dop = opp_dir(dk); dv = SC.DIRS[dk]
        if !(se < n)
            push!(trials, merge((k = k, d_k = dk, reached = false), NamedTuple{TRIAL_FIELDS_FADE}(ntuple(_ -> nothing, length(TRIAL_FIELDS_FADE)))))
            continue
        end
        L = sk:se
        vpp = sum(r.vis_obs[s+1][dk] for s in L); vpn = sum(r.vis_obs[s+1][dop] for s in L)
        os = count(s -> r.vis_obs[s+1][dk] == 1 && r.vis_obs[s+1][dop] == 0, L)
        bo = count(s -> r.vis_obs[s+1][dk] == 1 && r.vis_obs[s+1][dop] == 1, L)
        csd = findfirst(s -> r.vel_cmd[s+1][1] * dv[1] + r.vel_cmd[s+1][2] * dv[2] > 0, L)
        eb = count(s -> r.vis_obs[s+1][dk] == 1 && r.vis_obs[s+1][dop] == 1, sk:sk+3)
        pca = findfirst(s -> hd[s+1][3], L)
        h_end = r.h_cur[se+1]
        D = (se + 1):min(sk + T_TRIAL - 1, n - 1)
        fe = sk + T_CUE + T_DARK_FEED - 1                    # the last dark FEED head (dark step 96 is its update)
        i0 = findfirst(s -> hd[s+1][4], D)
        if i0 === nothing
            arr = -1; lag = -1; over = -1; red = 0; ered = 0; pah = 0
        else
            t0 = D[i0]; arr = t0 - (se + 1)
            DT = t0:last(D)
            j = findfirst(s -> r.intero[s+1] == 0, DT)
            lag = j === nothing ? -1 : j - 1
            over = maximum(max(0, B.axis_rel(hd[s+1][1], e.p_target[k], dk)) for s in DT)
            red = j === nothing ? 0 : count(s -> r.h_in[s+1][dk] >= B.DIR_MATCH_MIN_H && r.vel_cmd[s+1] != (0, 0), (t0 + lag + 1):last(D))
            ered = count(s -> r.h_in[s+1][dk] >= B.DIR_MATCH_MIN_H && r.vel_cmd[s+1] != (0, 0), (t0 + 1):min(fe, last(D)))
            pah = count(s -> r.h_in[s+1][dk] >= B.DIR_MATCH_MIN_H, (t0 + 1):last(D))
        end
        de = sk + T_TRIAL - 1
        push!(trials, (k = k, d_k = dk, reached = true, on_prev_at_start = hd[sk+1][2], sk_opp_on = r.vis_obs[sk+1][dop] == 1,
                       vis_par_pos = vpp, vis_par_neg = vpn, net_par = vpp - vpn, one_sided_pos_count = os, both_on_count = bo,
                       cue_start_delay = csd === nothing ? -1 : csd - 1, early_both_on_0_3 = eb,
                       p_cue_arrival_rel = pca === nothing ? -1 : pca - 1, h_end = h_end, dir_match = B.dir_match_h(h_end, dk),
                       dark_target_arrival_rel = arr, dark_target_arrived = arr >= 0, s_intero_lag_after_entry = lag,
                       dark_target_overshoot_cells = over, redeparture_count_while_h_ge_256 = red, early_redepart_before_96 = ered,
                       post_arrival_h_ge_256_steps = pah, dark_harvest_spores = count(t -> sk + T_CUE <= t <= de, sp_steps),
                       off_phase_survived = de < n, dark96_h_abs_max = fe < n ? habs(r.h_cur[fe+1]) : nothing,
                       dark112_h_abs_max = de < n ? habs(r.h_cur[de+1]) : nothing,
                       dark_end_h_dk = de < n ? Int(r.h_cur[de+1][dk]) : nothing))
    end
    rs = [t for t in trials if t.reached]
    deh = [t.dark_end_h_dk for t in rs if t.dark_end_h_dk !== nothing]
    d96 = [t.dark96_h_abs_max for t in rs if t.dark96_h_abs_max !== nothing]
    d112 = [t.dark112_h_abs_max for t in rs if t.dark112_h_abs_max !== nothing]
    return (trials = trials, n_reached = length(rs), n_dir_match = count(t -> t.dir_match, rs), n_on_prev = count(t -> t.on_prev_at_start, rs),
            n_dir_match_given_on_prev = count(t -> t.dir_match && t.on_prev_at_start, rs),
            n_dark_target_arrivals = count(t -> t.dark_target_arrived, rs),
            total_redepartures = sum((t.redeparture_count_while_h_ge_256 for t in rs); init = 0),
            total_early_redepart_before_96 = sum((t.early_redepart_before_96 for t in rs); init = 0),
            n_off_phase_survived = count(t -> t.off_phase_survived, rs),
            max_dark_end_h_dk = isempty(deh) ? nothing : maximum(deh),
            max_dark96_h_abs = isempty(d96) ? nothing : maximum(d96), max_dark112_h_abs = isempty(d112) ? nothing : maximum(d112),
            trial1 = trial_group_summary(trials, 1:1), trial2_8 = trial_group_summary(trials, 2:N_TRIALS))
end
# Trial 1 (no prior OFF) vs trials 2..8 (a prior OFF): descriptive only (confounded by the initial state).
function trial_group_summary(trials, ks)
    rs = [t for t in trials if t.k in ks && t.reached]
    deh = [t.dark_end_h_dk for t in rs if t.dark_end_h_dk !== nothing]
    return (ks = collect(ks), n_reached = length(rs), n_dir_match = count(t -> t.dir_match, rs),
            n_dark_target_arrivals = count(t -> t.dark_target_arrived, rs), n_sk_opp_on = count(t -> t.sk_opp_on, rs),
            total_both_on = sum((t.both_on_count for t in rs); init = 0), n_cue_start_delay_0 = count(t -> t.cue_start_delay == 0, rs),
            n_p_cue_arrived = count(t -> t.p_cue_arrival_rel >= 0, rs), n_off_phase_survived = count(t -> t.off_phase_survived, rs),
            total_early_redepart_before_96 = sum((t.early_redepart_before_96 for t in rs); init = 0),
            total_redepartures = sum((t.redeparture_count_while_h_ge_256 for t in rs); init = 0),
            total_post_arrival_h_ge_256_steps = sum((t.post_arrival_h_ge_256_steps for t in rs); init = 0),
            total_dark_harvest_spores = sum((t.dark_harvest_spores for t in rs); init = 0),
            max_dark_end_h_dk = isempty(deh) ? nothing : maximum(deh))
end

# ================================================================ re-export of the inherited names (the S96-0e / S96-0f cue-env
# names are not re-exported: an unrenamed caller fails instead of silently running the S96-0e schedule; reach them by KE. / KF.)
const NOT_REEXPORTED = Set([:LIGHT_SUM_CUE, :DARK_SUM_CUE, :N_JUMPS_CUE, :LIGHT_END_STEPS_CUE, :DARK_END_STEPS_CUE, :TAGS_S96E,
    :STEP_HEAD_ORDER_CUE, :light_at_cue, :light_from_contract_cue, :LIGHT_REF_CUE, :verify_light_schedule_cue,
    :trial_patch_dirs_s96e, :patch_centers_p22_delayed_cue, :CueEnv, :make_env_p22_delayed_cue, :make_donor_env_p22_s96e,
    :yoked_mem_k_s96e, :yoked_mem_src_idx_cue, :verify_yoked_mem_phase_cue, :shifted_h_self_s96e, :build_self_mem_donor_s96e,
    :mutate_lin90_s96e, :run_p22_cue_episode!, :run_p22_cue_deepcopy_ref, :base_env_cue, :probe_segments_cue, :probe_mem_run_cue,
    :cue_trial_diag, :probe_segments_cue_hungry, :probe_mem_run_cue_hungry, :cue_hungry_diag, :meta_stop_triggered,
    :META_MAX_FIRST_HUNGRY_REL, :META_MIN_H_AT_FIRST_HUNGRY, :REF_POLICY_CUE2, :SPECIES_ID_CUE2])
for n in names(S960fCore)
    (n === :S960fCore || n in NOT_REEXPORTED || isdefined(@__MODULE__, n)) && continue
    @eval import .S960fCore: $n
    @eval export $n
end

end # module
