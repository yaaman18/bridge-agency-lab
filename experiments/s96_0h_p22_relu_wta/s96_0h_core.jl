# S96-0h (Phase 3 entry organ structural revision after the S96-0f / S96-0g GS_PRECHECK_FAILs: P22-DELAYED-CUE (案 H-A) inherited
# unchanged x the nonnegative ReLU lateral-inhibition / dark-WTA memory organ CONT_LIN30_S4_RELU) core: s96_0g_core.jl included
# unchanged (sha256 checked; S960eCore / S960fCore through it), the 26 unchanged files and the 2 new ReLU contracts, the 28 existing
# freezes (93 entries), the isolated evaluator eval_lin90_s4_relu (+ the matrix reference), REF_MEM_S4_RELU (existing REF_MEM_S4_*
# untouched), the 11 independent "S96-0h:*" tags on the S96-0e delayed-cue schedule, the ReLU-aware in-place / deepcopy engines,
# the full-delay first-hungry-step E_mem' under the ReLU evaluator and the per-trial descriptive diagnostics (relu_trial_diag).
# Spec: discussion/notes/D-S96-0h-RELU-WTA-MEM.md (r1.1) §1 P1..P4; contracts: port_mapping_contract_p22_delayed_cue_relu.toml,
# species_aue_2d_p22_mem_s4_relu.toml; predictions: gs_precheck_predictions.toml, dev_predictions.toml.
#
# Interpretation points fixed here (to be reviewed before freeze-s96-0h-gs-precheck.txt):
#   (r1) eval_lin90_s4_relu takes the row sums from the frozen S960bCore.lin90_u_s4 (the same Int64 expression), ctl_1..4 = [u >= 0],
#        ctl_5 = [u > 0], h'_d = Int16(clamp(div(u_{5+d}, 256), state_min, 1024)); state_min in {0, -1024} only and every h_prev[m]
#        in state_min..1024 (else LIN90). With state_min = -1024 it is S960bCore.eval_lin90_s4 by definition. The reference is an
#        independent 9 x 10 matrix product with fld-based toward-zero rounding.
#   (r2) The environment is S96-0e's P22-DELAYED-CUE (S960eCore.CueEnv, light_at_cue, the patch generator) with the S96-0h tags; the
#        new mapping's light schedule is rebuilt and compared with S960eCore.LIGHT_REF_CUE. The engines are S960eCore's
#        run_p22_cue_episode! / run_p22_cue_deepcopy_ref with the ReLU evaluator (state_min = 0) and h_yoked entries in 0..1024. A
#        plain SC.Env runs unmasked (NOMASK).
#   (r3) E_mem': the S96-0f windows (S960fCore.probe_segments_cue_hungry, the same schedule) replayed by replay_h_relu and evaluated
#        by dark_vel_relu. :reset: h_eval === H0, y == y_swap and flip == 0 on both axes of every window, else PROBE-NULL-REJECT.
#   (r4) relu_trial_diag = S960eCore.cue_trial_diag + wta_dir_match (wta_margin(h_end, d_k) >= 256), the run-level h_at_s40
#        (r.h_in[41] when steps >= 41), dark_diagonal_cmds (dark heads with vel_cmd[1] != 0 && vel_cmd[2] != 0) and, per reached
#        trial with t1 = t0 + lag defined, the redepart heads t in t1 + 1 .. last(D) with vel_cmd != (0, 0) (the superset of the
#        two readings of §1 P2), each with the pre-update r.h_in[t + 1] signed WTA margins of all 4 directions, any_margin_ge256,
#        h_carry = maximum(h_in) and misdirected = (vel_cmd != SC.DIRS[d_k]).

module S960hCore

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s96_0g_p22_cue_fade", "s96_0g_core.jl"))   # unchanged (sha256 checked below)
import .S960gCore
const KG = S960gCore
const KF = KG.KF
const KE = KG.KE
const KD = KG.KD
const KC = KG.KC
import .S960gCore: B, SC, H0, HState, Lin90, lin90_idx, MemResult, opp_dir, perp_dirs
const C3 = B.C3

export S960gCore, KG, KF, KE, KD, KC, C3, B, SC, H0, HState, Lin90, lin90_idx, MemResult, opp_dir, perp_dirs,
       TAG_EXPERIMENT_S96H, SPECIES_ID_RELU, REF_POLICY_RELU, ORGAN_TYPE_RELU, SHA_S96_0G_CORE, PATH_S96_0G_CORE, SHA_MAPPING_RELU,
       SHA_SPECIES_RELU, PATH_MAPPING_RELU, PATH_SPECIES_RELU, UNCHANGED_26, NEW_CONTRACTS_2_RELU, verify_contracts_s96h!,
       check_relu_mapping_fields, check_relu_species_fields, OCC_CHANGED_KEYS_RELU, S4_CHANGED_KEYS_RELU, SPECIES_CHANGED_KEYS_RELU,
       STEP_HEAD_ORDER_RELU, STATE_ROW_UPDATE_RELU, EXISTING_FREEZES_28, N_EXISTING_FREEZE_FILES_S96H, N_EXISTING_FREEZE_ENTRIES_S96H,
       verify_existing_freezes_s96h!, T_START, N_TRIALS, T_TRIAL, T_CUE, T_DARK, D_CUE, D_DARK, D_TOTAL, HOME_CENTER, LIGHT_SUM_RELU,
       DARK_SUM_RELU, N_JUMPS_RELU, LIGHT_END_STEPS_RELU, DARK_END_STEPS_RELU, TAGS_S96H, LIGHT_REF_RELU, light_at_relu,
       trial_start, trial_of, CueEnv, trial_patch_dirs_s96h, make_env_p22_s96h, make_donor_env_p22_s96h, yoked_mem_k_s96h,
       shifted_h_self_s96h, build_self_mem_donor_s96h, mutate_lin90_s96h, STATE_MIN_RELU, STATE_MAX_RELU, eval_lin90_s4_relu,
       eval_lin90_s4_relu_ref, wta_margin, assert_nonneg_trajectory!, REF_MEM_S4_RELU, run_p22_relu_episode!,
       run_p22_relu_deepcopy_ref, replay_h_relu, dark_vel_relu, probe_mem_history_axes_relu_hungry, probe_segments_relu_hungry,
       probe_mem_run_relu_hungry, assert_reset_null!, relu_hungry_diag, relu_trial_diag, WTA_MIN

# ================================================================ constants (§1 P1, P2; == the 2 contracts and the 2 prediction files)
const TAG_EXPERIMENT_S96H = "S96-0h"
const SPECIES_ID_RELU = "AUE-2D-Spatial-P22-MoveConserved-MemS4Relu-DelayedCue"
const REF_POLICY_RELU = "REF_MEM_S4_RELU"
const ORGAN_TYPE_RELU = "spatial_p22_cont_lin30_s4_relu"
const T_START = 40
const N_TRIALS = 8
const T_TRIAL = 120
const T_CUE = 16
const T_DARK = 104
const D_CUE = 4
const D_DARK = 7
const D_TOTAL = 11
const HOME_CENTER = (12, 12)
const LIGHT_SUM_RELU = 168
const DARK_SUM_RELU = 832
const N_JUMPS_RELU = 16
const LIGHT_END_STEPS_RELU = (55, 175, 295, 415, 535, 655, 775, 895)
const DARK_END_STEPS_RELU = (159, 279, 399, 519, 639, 759, 879, 999)
const STATE_MIN_RELU = 0
const STATE_MAX_RELU = 1024
const WTA_MIN = 256                     # dark hungry ctl_d == 1 <=> wta_margin(h, d) >= 256 under REF_MEM_S4_RELU
const TAG_PATCH_DIR_H = "S96-0h:patch_dir"
const TAG_DONOR_DIR_H = "S96-0h:donor_patch_dir"
const TAG_YOKED_K_H = "S96-0h:yoked_k"
const TAGS_S96H = (TAG_PATCH_DIR_H, TAG_DONOR_DIR_H, TAG_YOKED_K_H, "S96-0h:mut_act_gate", "S96-0h:mut_act_row",
                   "S96-0h:mut_act_val", "S96-0h:mut_mem_gate", "S96-0h:mut_mem_row", "S96-0h:mut_mem_val", "S96-0h:pick",
                   "S96-0h:reeval_pick")
# 案 H-A: the S96-0e schedule unchanged (every constant == S960eCore's).
((T_START, N_TRIALS, T_TRIAL, T_CUE, T_DARK, D_CUE, D_DARK, D_TOTAL, HOME_CENTER) ==
 (KE.T_START, KE.N_TRIALS, KE.T_TRIAL, KE.T_CUE, KE.T_DARK, KE.D_CUE, KE.D_DARK, KE.D_TOTAL, KE.HOME_CENTER) &&
 (LIGHT_SUM_RELU, DARK_SUM_RELU, N_JUMPS_RELU, LIGHT_END_STEPS_RELU, DARK_END_STEPS_RELU) ==
 (KE.LIGHT_SUM_CUE, KE.DARK_SUM_CUE, KE.N_JUMPS_CUE, KE.LIGHT_END_STEPS_CUE, KE.DARK_END_STEPS_CUE) &&
 length(TAGS_S96H) == 11 && allunique(TAGS_S96H) && all(t -> startswith(t, "S96-0h:"), TAGS_S96H) &&
 all(i -> TAGS_S96H[i][8:end] == KE.TAGS_S96E[i][8:end], 1:11)) || error("S96-0h: schedule constants / tags")

const SHA_S96_0G_CORE = "d34f1e2d180be73b168123b36654671df71dce12b64d07f0c3202678b908b799"
const SHA_MAPPING_RELU = "c3527b722ff8aa2568c7edc5b8576e33c86dc2faa54f9f09dc994484934de843"
const SHA_SPECIES_RELU = "e0645180ebd37dfed6339935952396578d7476e45907c2c35a080aba693c7d38"
const PATH_S96_0G_CORE = joinpath(B.EXP, "s96_0g_p22_cue_fade", "s96_0g_core.jl")
const PATH_MAPPING_RELU = joinpath(@__DIR__, "port_mapping_contract_p22_delayed_cue_relu.toml")
const PATH_SPECIES_RELU = joinpath(@__DIR__, "species_aue_2d_p22_mem_s4_relu.toml")
const UNCHANGED_26 = (KG.UNCHANGED_25..., (PATH_S96_0G_CORE, SHA_S96_0G_CORE))
const NEW_CONTRACTS_2_RELU = ((PATH_MAPPING_RELU, SHA_MAPPING_RELU), (PATH_SPECIES_RELU, SHA_SPECIES_RELU))
const EXISTING_FREEZES_28 = [KG.EXISTING_FREEZES_27..., "freeze-s96-0g-gs-precheck.txt"]
const N_EXISTING_FREEZE_FILES_S96H = 28
const N_EXISTING_FREEZE_ENTRIES_S96H = 93
(length(UNCHANGED_26) == 26 && allunique(first.(UNCHANGED_26)) && length(EXISTING_FREEZES_28) == N_EXISTING_FREEZE_FILES_S96H &&
 allunique(EXISTING_FREEZES_28)) || error("S96-0h: ref / freeze counts")

# ================================================================ the startup checks (§1 P3)
sha_file(p) = bytes2hex(open(sha256, p))
const STEP_HEAD_ORDER_RELU = [KE.STEP_HEAD_ORDER_CUE[1:4]..., "eval_q16_int64_ctl_1_to_5_and_int16_relu_h_next",
                              KE.STEP_HEAD_ORDER_CUE[6:end]...]
const STATE_ROW_UPDATE_RELU = "r in 6..9 (d=r-5): Int16(clamp(div(u_r, 256), 0, 1024)) (Julia div toward zero, nonnegative ReLU clamp)"
const OCC_CHANGED_KEYS_RELU = Set(["patch_dir_tag", "step_head_order"])
const S4_CHANGED_KEYS_RELU = Set(["state_type", "state_min", "state_row_update"])
const SPECIES_CHANGED_KEYS_RELU = Set(["species_id", "spec_version", "allowed_organ_types", "mapping_spec_hash"])
differing(a::AbstractDict, b::AbstractDict) = Set(k for k in keys(b) if a[k] != b[k] || typeof(a[k]) != typeof(b[k]))
# old: the parsed S96-0e delayed-cue mapping (checked by S960eCore.verify_contracts_s96e!). Same top-level keys; every entry but
# schema / species_id / [occlusion_schedule] / [internal_state_s4] equals it; [occlusion_schedule] differs exactly at patch_dir_tag
# and step_head_order (only its 5th element); [internal_state_s4] differs exactly at state_type / state_min / state_row_update.
function check_relu_mapping_fields(t::AbstractDict, old::AbstractDict)
    o = "occlusion_schedule"; s4 = "internal_state_s4"
    (get(t, "schema", "") == "aue_2d_port_mapping_p22_delayed_cue_relu_v1" && get(t, "species_id", "") == SPECIES_ID_RELU &&
     get(t, "derived_from_mapping", "") == "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml" &&
     get(t, "derived_from_mapping_sha256", "") == C3.SHA_MAPPING_P22 && get(t, "phenomenal_claim", "") == "not_certified" &&
     get(t, "read_timing", "") == "step_head_before_matter_step") || error("CONTRACT: relu mapping header")
    Set(keys(t)) == Set(keys(old)) || error("CONTRACT: relu mapping top-level keys $(sort(collect(keys(t))))")
    for k in keys(old)
        k in ("schema", "species_id", o, s4) && continue
        (t[k] == old[k] && typeof(t[k]) == typeof(old[k])) || error("CONTRACT: relu mapping [$k] != the S96-0e delayed-cue mapping")
    end
    (t[o] isa AbstractDict && Set(keys(t[o])) == Set(keys(old[o]))) || error("CONTRACT: relu mapping [$o] keys")
    differing(t[o], old[o]) == OCC_CHANGED_KEYS_RELU ||
        error("CONTRACT: relu mapping [$o] differs from S96-0e in $(sort(collect(differing(t[o], old[o]))))")
    sh = t[o]["step_head_order"]; sho = old[o]["step_head_order"]
    (t[o]["patch_dir_tag"] == TAG_PATCH_DIR_H && sh isa Vector && length(sh) == length(sho) == 9 &&
     Set(i for i in 1:9 if sh[i] != sho[i]) == Set([5]) && sh == STEP_HEAD_ORDER_RELU && sho == KE.STEP_HEAD_ORDER_CUE) ||
        error("CONTRACT: relu mapping [$o] patch_dir_tag / step_head_order")
    (t[s4] isa AbstractDict && Set(keys(t[s4])) == Set(keys(old[s4]))) || error("CONTRACT: relu mapping [$s4] keys")
    differing(t[s4], old[s4]) == S4_CHANGED_KEYS_RELU ||
        error("CONTRACT: relu mapping [$s4] differs from S96-0e in $(sort(collect(differing(t[s4], old[s4]))))")
    (t[s4]["state_type"] == "Int16_q8_relu" && t[s4]["state_min"] === STATE_MIN_RELU && t[s4]["state_max"] === STATE_MAX_RELU &&
     t[s4]["state_row_update"] == STATE_ROW_UPDATE_RELU && old[s4]["state_min"] === B.H_MIN) ||
        error("CONTRACT: relu mapping [$s4] state_type / state_min / state_row_update")
    lc = KE.light_from_contract_cue(t)
    (lc == collect(KE.LIGHT_REF_CUE) && sum(lc) == LIGHT_SUM_RELU && count(==(0), lc) == DARK_SUM_RELU) ||
        error("CONTRACT: relu light / dark schedule != the S96-0e schedule")
    return true
end
# old: the parsed S96-0e delayed-cue species; the keys that differ are exactly species_id / spec_version / allowed_organ_types /
# mapping_spec_hash.
function check_relu_species_fields(t::AbstractDict, old::AbstractDict; mapping_sha::String = SHA_MAPPING_RELU)
    (get(t, "species_id", "") == SPECIES_ID_RELU && get(t, "spec_version", "") == "0.5.5" &&
     get(t, "mapping_spec_hash", "") == mapping_sha && mapping_sha == SHA_MAPPING_RELU &&
     get(t, "allowed_organ_types", nothing) == ["spatial_p22_cont_lin30", ORGAN_TYPE_RELU] &&
     get(t, "phenomenal_claim", "") == "not_certified") || error("CONTRACT: relu species header")
    Set(keys(t)) == Set(keys(old)) || error("CONTRACT: relu species keys $(sort(collect(keys(t))))")
    differing(t, old) == SPECIES_CHANGED_KEYS_RELU ||
        error("CONTRACT: relu species differs from S96-0e in $(sort(collect(differing(t, old))))")
    return true
end
# refs / new_refs (tests only) replace the 26 unchanged and the 2 new (path, sha256) pairs; occ / species (tests only) replace the
# parsed new contracts. Then the S96-0g check (25 + 2, S96-0f, S96-0e, S96-0d, S96-0c, S96-0b) and the ReLU fields.
function verify_contracts_s96h!(; refs = UNCHANGED_26, new_refs = NEW_CONTRACTS_2_RELU, occ = nothing, species = nothing)
    length(refs) == 26 || error("CONTRACT: $(length(refs)) unchanged refs, expected 26")
    length(new_refs) == 2 || error("CONTRACT: $(length(new_refs)) new contract refs, expected 2")
    for lst in (refs, new_refs), (p, h) in lst
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, B.LAB))) != $h")
    end
    KG.verify_contracts_s96g!()
    check_relu_mapping_fields(occ === nothing ? TOML.parsefile(PATH_MAPPING_RELU) : occ, TOML.parsefile(KE.PATH_MAPPING_CUE))
    check_relu_species_fields(species === nothing ? TOML.parsefile(PATH_SPECIES_RELU) : species, TOML.parsefile(KE.PATH_SPECIES_CUE);
                              mapping_sha = sha_file(PATH_MAPPING_RELU))
    return true
end
# The 27 S96-0g existing freezes + freeze-s96-0g-gs-precheck.txt: 28 files, 93 entries (read_fn: tests only).
verify_existing_freezes_s96h!(; files = EXISTING_FREEZES_28, read_fn = f -> read(joinpath(B.EXP, f), String),
                              n_files = N_EXISTING_FREEZE_FILES_S96H, n_entries = N_EXISTING_FREEZE_ENTRIES_S96H) =
    KG.verify_existing_freezes_s96g!(; files = files, read_fn = read_fn, n_files = n_files, n_entries = n_entries)

# ================================================================ P22-DELAYED-CUE with the S96-0h tags (§1 P2, 案 H-A; r2)
const CueEnv = KE.CueEnv
const trial_start = KE.trial_start
const trial_of = KE.trial_of
const light_at_relu = KE.light_at_cue
const LIGHT_REF_RELU = Tuple(KE.light_from_contract_cue(TOML.parsefile(PATH_MAPPING_RELU)))
LIGHT_REF_RELU == KE.LIGHT_REF_CUE || error("LIGHT: the relu contract schedule != the S96-0e schedule")
trial_patch_dirs_s96h(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR_H)::NTuple{8,Int} =
    KE.trial_patch_dirs_s96e(seed, g; tag = tag)
make_env_p22_s96h(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR_H)::CueEnv =
    KE.make_env_p22_delayed_cue(seed, g; tag = tag)
make_donor_env_p22_s96h(seed::Integer, g::Integer) = make_env_p22_s96h(seed, g; tag = TAG_DONOR_DIR_H)

# ================================================================ self-yoked memory (phase-preserving), the donor, the mutation
yoked_mem_k_s96h(seed::Integer, g::Integer, slot::Integer) = Int(SC.derive_u32(TAG_YOKED_K_H, seed, g, slot) % 7) + 1
function shifted_h_self_s96h(h_rec::Vector{HState}, seed::Integer, g::Integer, slot::Integer)
    length(h_rec) == SC.T_GEN || error("YOKED-MEM: h_rec has $(length(h_rec)) entries")
    k = yoked_mem_k_s96h(seed, g, slot)
    src = s -> KE.yoked_mem_src_idx_cue(s, k)
    KE.verify_yoked_mem_phase_cue(src, light_at_relu)
    return HState[h_rec[src(s)+1] for s in 0:SC.T_GEN-1]
end
function build_self_mem_donor_s96h(seed::Integer, g::Integer, W::Lin90, n_cost::Int; buf::Union{Nothing,SC.SimBuf} = nothing)
    env = make_donor_env_p22_s96h(seed, g)
    r = buf === nothing ? run_p22_relu_deepcopy_ref(env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true) :
                          run_p22_relu_episode!(buf, env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true)
    (r.ep.steps == SC.T_GEN && length(r.h_in) == SC.T_GEN) || error("DONOR: $(length(r.h_in)) heads")
    return (h_rec = r.h_in, restarts = r.restarts, res = r)
end
# mutate_lin90_s96b's algorithm under the S96-0h:mut_* tags.
function mutate_lin90_s96h(W::Lin90, seed, g, slot, emit_seq; force_act::Bool = false, force_mem::Bool = false)
    B.validate_lin90(W)
    act = force_act || (SC.derive_u32("S96-0h:mut_act_gate", seed, g, slot, emit_seq) >> B.P_MUT_SHIFT) == 0
    mem = force_mem || (SC.derive_u32("S96-0h:mut_mem_gate", seed, g, slot, emit_seq) >> B.P_MUT_SHIFT) == 0
    (act || mem) || return (W, (act = false, o = 0, mem = false, r = 0))
    v = collect(W); o = 0; r = 0
    if act
        o, _ = B.S952Core.draw_row_from(att -> SC.derive_u32("S96-0h:mut_act_row", seed, g, slot, emit_seq, att))
        B.ih_row!(v, W, o, "S96-0h:mut_act_val", seed, g, slot, emit_seq)
    end
    if mem
        r = 6 + Int(SC.derive_u32("S96-0h:mut_mem_row", seed, g, slot, emit_seq) % UInt32(4))
        B.ih_row!(v, W, r, "S96-0h:mut_mem_val", seed, g, slot, emit_seq)
    end
    child = Tuple(v)::Lin90
    B.validate_lin90(child)
    for rr in 1:B.N_ROWS, j in 1:B.N_COLS
        (rr == o || rr == r) || child[lin90_idx(rr, j)] == W[lin90_idx(rr, j)] || error("MUTATE: unselected row $rr changed")
    end
    return (child, (act = act, o = o, mem = mem, r = r))
end

# ================================================================ the isolated ReLU evaluator CONT_LIN30_S4_RELU (§1 P1; r1)
function check_relu_io(inp::NTuple{5,Int}, h::HState, state_min)
    (state_min isa Integer && !(state_min isa Bool) && (state_min == STATE_MIN_RELU || state_min == B.H_MIN)) ||
        error("LIN90: state_min = $state_min not in {0, -1024}")
    for k in 1:5; (inp[k] == 0 || inp[k] == 1) || error("LIN90: input $k = $(inp[k]) not in {0, 1}"); end
    for k in 1:4; state_min <= h[k] <= STATE_MAX_RELU || error("LIN90: state $k = $(h[k]) outside [$state_min, 1024]"); end
    return Int(state_min)
end
function eval_lin90_s4_relu(W::Lin90, inp::NTuple{5,Int}, h_prev::HState; state_min = STATE_MIN_RELU)
    lo = check_relu_io(inp, h_prev, state_min)
    u = B.lin90_u_s4(W, inp, h_prev)                                   # the frozen Int64 row sums (no division)
    ctl = (Int(u[1] >= 0), Int(u[2] >= 0), Int(u[3] >= 0), Int(u[4] >= 0), Int(u[5] > 0))
    return (ctl, ntuple(d -> Int16(clamp(div(u[5+d], Int64(B.Q_SCALE)), lo, STATE_MAX_RELU)), 4)::HState)
end
eval_lin90_s4_relu(W::Lin90, inp::NTuple{5,Int}, h; kw...) = error("LIN90: state must be NTuple{4,Int16}, got $(typeof(h))")
# The reference: the organ as a 9 x 10 matrix on (256 x6..., h...), toward-zero rounding by fld.
function eval_lin90_s4_relu_ref(W::Lin90, inp::NTuple{5,Int}, h_prev::HState; state_min = STATE_MIN_RELU)
    lo = check_relu_io(inp, h_prev, state_min)
    M = permutedims(reshape(Int64.(collect(W)), B.N_COLS, B.N_ROWS))   # M[r, j] == W[(r - 1) * 10 + j]
    z = M * Int64[256 * inp[1], 256 * inp[2], 256 * inp[3], 256 * inp[4], 256 * inp[5], 256, h_prev...]
    return (Tuple(Int(r <= 4 ? z[r] >= 0 : z[r] > 0) for r in 1:5)::NTuple{5,Int},
            Tuple(Int16(clamp(fld(z[r], 256) + (z[r] < 0 && z[r] % 256 != 0 ? 1 : 0), lo, 1024)) for r in 6:9)::HState)
end
eval_lin90_s4_relu_ref(W::Lin90, inp::NTuple{5,Int}, h; kw...) = error("LIN90: state must be NTuple{4,Int16}, got $(typeof(h))")
# The signed WTA margin h_d - sum_{m != d} h_m.
wta_margin(h::HState, d::Integer)::Int = Int(h[d]) - sum(Int(h[m]) for m in 1:4 if m != d)
function assert_nonneg_trajectory!(r::MemResult)
    for (nm, hs) in (("h_in", r.h_in), ("h_cur", r.h_cur)), (i, h) in enumerate(hs)
        all(x -> STATE_MIN_RELU <= x <= STATE_MAX_RELU, h) || error("RELU: $nm at step $(i - 1) = $h outside [0, 1024]")
    end
    return true
end

# ================================================================ REF_MEM_S4_RELU (§1 P1; 64 non-zero weights)
# Action rows 1..4: REF_MEM_S4_ORTH0's vision / intero / bias (+1024 / -128 x 3, +192, -224), state columns +32 own / -32 the other 3;
# row 5 zero. State rows r = 5 + d: +224 own vision, -224 opposite vision, 0 the 2 orthogonal, 0 intero / bias, +253 own state,
# -16 each of the other 3 states (lateral inhibition).
const REF_MEM_S4_RELU = B.mk90(v -> begin
    for d in 1:4
        for j in 1:6; v[lin90_idx(d, j)] = KC.REF_MEM_S4_ORTH0[lin90_idx(d, j)]; end
        for m in 1:4; v[lin90_idx(d, 6 + m)] = m == d ? 32 : -32; end
        v[lin90_idx(5 + d, d)] = 224; v[lin90_idx(5 + d, opp_dir(d))] = -224
        for m in 1:4; v[lin90_idx(5 + d, 6 + m)] = m == d ? 253 : -16; end
    end
end)

# ================================================================ the ReLU-aware engines (§1 P2 step-head order; r2)
function check_args_relu(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env, mask_vision, collect_diag)
    B.validate_lin90(W); B.S952Core.check_cost(n_cost)
    vision_mode in B.VISION_MODES || error("ENGINE: vision_mode $vision_mode")
    mem_mode in B.MEM_MODES || error("ENGINE: mem_mode $mem_mode")
    (mem_mode === :yoked) == (h_yoked !== nothing) || error("ENGINE: h_yoked iff mem_mode === :yoked")
    if h_yoked !== nothing
        (h_yoked isa Vector{HState} && length(h_yoked) == SC.T_GEN) || error("ENGINE: h_yoked must be 1000 NTuple{4,Int16}")
        all(h -> all(x -> STATE_MIN_RELU <= x <= STATE_MAX_RELU, h), h_yoked) || error("ENGINE: h_yoked entries outside [0, 1024]")
    end
    donor && mem_mode !== :live && error("ENGINE: donor only with mem_mode :live")
    (env isa CueEnv || env isa SC.Env) || error("ENGINE: env must be a CueEnv or a plain SC.Env")
    mask_vision == (env isa CueEnv) ||
        error("ENGINE: mask_vision = true needs a CueEnv (P22-DELAYED-CUE), false a plain SC.Env (unmasked P22)")
    collect_diag && !mask_vision && error("ENGINE: collect_diag needs the delayed-cue environment")
    return true
end

function run_p22_relu_episode!(buf::SC.SimBuf, env_in::Union{SC.Env,CueEnv}, name::String, W::Lin90, n_cost::Int,
                               vision_mode::Symbol, mem_mode::Symbol; mask_vision::Bool = true, h_yoked = nothing,
                               donor::Bool = false, collect_diag::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_relu(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env_in, mask_vision, collect_diag)
    env = KE.base_env_cue(env_in)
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
        collect_diag && push!(heads, KE.head_rec(env_in, s, C3.find_main_component(w)[1]))
        cx, cy = SC.torus_centroid(w)
        raw = SC.vision(w.A, cx, cy)
        push!(vis_rec, raw)
        vo = B.masked_vis(vision_mode, mask_vision, light_at_relu(s), raw)
        si = SC.intero(w)
        inp = (vo[1], vo[2], vo[3], vo[4], si)
        hi = B.pick_h(mem_mode, h_yoked, h_cur, s)
        c, hn = eval_lin90_s4_relu(W, inp, hi)
        h_cur = hn
        B.S952Core.check_head(inp, c)
        vc = B.ctl_to_vel(c)
        push!(vel_cmd, vc); push!(vis_obs, vo); push!(intero, si); push!(h_in_rec, hi); push!(h_rec, hn); push!(ctl_rec, c)
        out = (c[1], c[2], c[3], c[4], c[5], 1, nb == 0 ? count(!=(0x00), w.C) : nb)
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        ps = env.sites[s+1]
        for k in 1:9; buf.sources[k] = (ps[k], SC.PATCH_AMT); end
        SC.step!(w, buf.sources, SC.NOCTL)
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
# ref_move, the light from the relu-contract-rebuilt LIGHT_REF_RELU, the organ by eval_lin90_s4_relu_ref, the body by ref_main_comp.
function run_p22_relu_deepcopy_ref(env_in::Union{SC.Env,CueEnv}, name::String, W::Lin90, n_cost::Int, vision_mode::Symbol,
                                   mem_mode::Symbol; mask_vision::Bool = true, h_yoked = nothing, donor::Bool = false,
                                   collect_diag::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_relu(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env_in, mask_vision, collect_diag)
    env = KE.base_env_cue(env_in)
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
        collect_diag && push!(heads, KE.head_rec(env_in, s, KE.ref_main_comp(w)))
        cx, cy = SC.ref_centroid(w, body)
        raw = SC.ref_vision(w, cx, cy)
        push!(vis_rec, raw)
        dark = mask_vision && LIGHT_REF_RELU[s+1] == 0
        vo = (vision_mode === :off || dark) ? (0, 0, 0, 0) : raw
        si = SC.ref_intero(w, body)
        inp = (vo[1], vo[2], vo[3], vo[4], si)
        hi = mem_mode === :reset ? H0 : mem_mode === :yoked ? h_yoked[s+1] : hc
        c, hn = eval_lin90_s4_relu_ref(W, inp, hi)
        hc = hn
        B.S952Core.check_head(inp, c)
        vc = c[5] == 1 ? (0, 0) : (c[1] - c[2], c[3] - c[4])
        push!(vel_cmd, vc); push!(vis_obs, vo); push!(intero, si); push!(h_in_rec, hi); push!(h_rec, hn); push!(ctl_rec, c)
        out = (c[1], c[2], c[3], c[4], c[5], 1, length(body))
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        sources = [(i, SC.PATCH_AMT) for i in env.sites[s+1]]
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
run_p22_relu_deepcopy_ref(::SC.SimBuf, env, args...; kw...) = run_p22_relu_deepcopy_ref(env, args...; kw...)

# ================================================================ the full-delay first-hungry-step E_mem' under the ReLU evaluator (r3)
function replay_h_relu(W::Lin90, hist, mem_mode::Symbol)
    h = H0
    for (v, si) in hist
        _, h = eval_lin90_s4_relu(W, (v[1], v[2], v[3], v[4], si), mem_mode === :reset ? H0 : h)
    end
    return h
end
dark_vel_relu(W::Lin90, h, si, mem_mode::Symbol) =
    B.ctl_to_vel(eval_lin90_s4_relu(W, (0, 0, 0, 0, si), mem_mode === :reset ? H0 : h)[1])
# hist: 1..119 (vis, s_intero) pairs (s_k..s_h - 1); si_dark: the s_intero of the evaluated head s_h.
function probe_mem_history_axes_relu_hungry(W::Lin90, hist, si_dark::Int; mem_mode::Symbol = :live)
    mem_mode in (:live, :reset) || error("PROBE: mem_mode $mem_mode")
    1 <= length(hist) <= T_TRIAL - 1 || error("PROBE: history of $(length(hist)) steps outside 1..$(T_TRIAL - 1)")
    (si_dark == 0 || si_dark == 1) || error("PROBE: s_intero $si_dark")
    bx = sum((v[1] - v[2] for (v, _) in hist); init = 0); by = sum((v[3] - v[4] for (v, _) in hist); init = 0)
    h_eval = mem_mode === :reset ? H0 : replay_h_relu(W, hist, mem_mode)      # :reset: the input state at s_h is H0
    y = dark_vel_relu(W, h_eval, si_dark, mem_mode)
    yx = dark_vel_relu(W, replay_h_relu(W, [(B.swap_x(v), si) for (v, si) in hist], mem_mode), si_dark, mem_mode)
    yy = dark_vel_relu(W, replay_h_relu(W, [(B.swap_y(v), si) for (v, si) in hist], mem_mode), si_dark, mem_mode)
    ax(b, ys, dpos, eq) = b == 0 ? (included = false, flip = 0, dir = 0, equiv = 0, y = y, y_swap = ys) :
        (included = true, flip = Int(ys != y), dir = sign(b * (y[dpos] - ys[dpos])), equiv = Int(eq), y = y, y_swap = ys)
    return (bias = (bx, by), h_eval = h_eval, vel = y, x = ax(bx, yx, 1, yx == (-y[1], y[2])), y = ax(by, yy, 2, yy == (y[1], -y[2])))
end
# The eligible dark windows: the S96-0f rule on the same schedule (s0 = s_k + 16, s_end = min(steps - 1, s_k + 119)).
probe_segments_relu_hungry(r::MemResult) = KF.probe_segments_cue_hungry(r)
# :reset null (r3): every window h_eval === H0, y == y_swap and flip == 0 on both axes, totals 0; else PROBE-NULL-REJECT.
function assert_reset_null!(pr)
    for w in pr.windows
        (w.h_eval === H0 && w.x.y == w.x.y_swap && w.y.y == w.y.y_swap && w.x.flip == 0 && w.y.flip == 0) ||
            error("PROBE-NULL-REJECT: :reset window k = $(w.k) (s_h = $(w.s_h)): h_eval $(w.h_eval), x $(w.x.y)/$(w.x.y_swap), y $(w.y.y)/$(w.y.y_swap)")
    end
    (pr.x[2] == 0 && pr.y[2] == 0) || error("PROBE-NULL-REJECT: :reset flips x $(pr.x[2]), y $(pr.y[2])")
    return true
end
# Per axis (n included, nflip, dsum, nequiv) over the eligible windows of one run, plus n_eligible / n_live_match and the windows.
function probe_mem_run_relu_hungry(W::Lin90, r::MemResult; mem_mode::Symbol = :live)
    st = Dict(:x => [0, 0, 0, 0], :y => [0, 0, 0, 0]); ws = Any[]
    for sg in probe_segments_relu_hungry(r)
        p = probe_mem_history_axes_relu_hungry(W, sg.hist, sg.si; mem_mode = mem_mode)
        for (a, q) in ((:x, p.x), (:y, p.y))
            q.included || continue
            st[a] .+= (1, q.flip, q.dir, q.equiv)
        end
        push!(ws, (k = sg.k, s0 = sg.s0, s_h = sg.s_h, delta = sg.delta, live_h_in = sg.live_h_in, h_eval = p.h_eval,
                   live_vel = sg.live_vel, replay_vel = p.vel, live_match = p.vel == sg.live_vel, x = p.x, y = p.y))
    end
    pr = (x = Tuple(st[:x])::NTuple{4,Int}, y = Tuple(st[:y])::NTuple{4,Int}, n_eligible = length(ws),
          n_live_match = count(w -> w.live_match, ws), windows = ws)
    mem_mode === :reset && assert_reset_null!(pr)
    return pr
end
# The per-window first_hungry_rel / live h_at_first_hungry / replay h_eval_dk and their extremes (descriptive).
function relu_hungry_diag(W::Lin90, r::MemResult, e::CueEnv; mem_mode::Symbol = :live)
    pr = probe_mem_run_relu_hungry(W, r; mem_mode = mem_mode)
    rows = [(k = w.k, d_k = e.trial_dirs[w.k], s0 = w.s0, s_h = w.s_h, first_hungry_rel = w.delta,
             h_at_first_hungry = Int(w.live_h_in[e.trial_dirs[w.k]]), replay_h_eval_dk = Int(w.h_eval[e.trial_dirs[w.k]]),
             live_match = w.live_match) for w in pr.windows]
    ne = length(rows)
    return (rows = rows, n_eligible = ne, n_live_match = pr.n_live_match,
            max_first_hungry_rel = ne == 0 ? nothing : maximum(x.first_hungry_rel for x in rows),
            min_live_h_at_first_hungry = ne == 0 ? nothing : minimum(x.h_at_first_hungry for x in rows),
            min_replay_h_eval_dk = ne == 0 ? nothing : minimum(x.replay_h_eval_dk for x in rows), probe = pr)
end

# ================================================================ the per-trial descriptive diagnostics (§1 P1, P2; r4)
function relu_trial_diag(r::MemResult, e::CueEnv)
    n = r.ep.steps
    cd = KE.cue_trial_diag(r, e)                       # every S96-0e item (dir_match by S960bCore.dir_match_h)
    trials = Any[]; tot_mis = 0; tot_red = 0
    for t in cd.trials
        if !t.reached
            push!(trials, merge(t, (wta_dir_match = nothing, redeparts = nothing, n_redeparts = nothing, misdirected_redepartures = nothing,
                                    max_redepart_h_carry = nothing)))
            continue
        end
        k = t.k; dk = t.d_k; sk = trial_start(k); se = sk + T_CUE - 1; last_d = min(sk + T_TRIAL - 1, n - 1)
        reds = Any[]
        if t.dark_target_arrival_rel >= 0 && t.s_intero_lag_after_entry >= 0
            t1 = se + 1 + t.dark_target_arrival_rel + t.s_intero_lag_after_entry
            for s in (t1 + 1):last_d
                vc = r.vel_cmd[s+1]
                vc == (0, 0) && continue
                hi = r.h_in[s+1]; mg = ntuple(d -> wta_margin(hi, d), 4)
                push!(reds, (s = s, vel_cmd = vc, h_in = hi, wta_margins = mg, any_margin_ge256 = any(>=(WTA_MIN), mg),
                             h_carry = Int(maximum(hi)), misdirected = vc != SC.DIRS[dk]))
            end
        end
        nm = count(x -> x.misdirected, reds); tot_mis += nm; tot_red += length(reds)
        push!(trials, merge(t, (wta_dir_match = wta_margin(t.h_end, dk) >= WTA_MIN, redeparts = reds, n_redeparts = length(reds),
                                misdirected_redepartures = nm,
                                max_redepart_h_carry = isempty(reds) ? nothing : maximum(x.h_carry for x in reds))))
    end
    rs = [t for t in trials if t.reached]
    ddc = count(s -> light_at_relu(s) == 0 && r.vel_cmd[s+1][1] != 0 && r.vel_cmd[s+1][2] != 0, 0:n-1)
    return merge(cd, (trials = trials, n_wta_dir_match = count(t -> t.wta_dir_match, rs),
                      h_at_s40 = n >= 41 ? r.h_in[41] : nothing, dark_diagonal_cmds = ddc,
                      total_redepart_steps = tot_red, total_misdirected_redepartures = tot_mis))
end

# ================================================================ re-export of the inherited names (the S96-0g fade-env names are
# not re-exported: an unrenamed caller fails instead of silently running the fade schedule; reach them by KG.)
const NOT_REEXPORTED_H = Set([:probe_mem_history_axes_hungry])
is_fade_name(n::Symbol) = occursin(r"fade|FADE|s96g|S96G|CUE3|DARK96|DARK112|T_DARK_FEED|T_DARK_OFF", string(n))
for n in names(S960gCore)
    (n === :S960gCore || n in NOT_REEXPORTED_H || is_fade_name(n) || isdefined(@__MODULE__, n)) && continue
    @eval import .S960gCore: $n
    @eval export $n
end

end # module
