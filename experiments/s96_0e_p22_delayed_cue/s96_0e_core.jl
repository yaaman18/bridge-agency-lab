# S96-0e (Phase 3 entry redesign after the S96-0c / S96-0d GS_PRECHECK_FAILs: the delayed-cue spatial working-memory environment
# P22-DELAYED-CUE x CONT_LIN30_S4 inherited unchanged) core: s96_0d_core.jl included unchanged (sha256 checked), the 21 unchanged
# files and the 2 new delayed-cue contracts, the 25 existing freezes (77 entries), the environment (home 40 + 8 trials x [16 light
# cue at P_{k-1} + 4 d_k, 104 dark at P_{k-1} + 11 d_k]), the 11 independent "S96-0e:*" tags, the phase-preserving self-yoked
# memory, REF_MEM_S4_CUE (+192 / -192 / 0 vision, +250 own state), the CueEnv-aware in-place / deepcopy engines with the per-head
# body records, the 16-step-window E_mem' probe and the per-trial descriptive diagnostics.
# Spec: discussion/notes/D-S96-0e-DELAYED-CUE-MEMORY.md (r1.2) §1 P1..P4; contracts: port_mapping_contract_p22_delayed_cue.toml,
# species_aue_2d_p22_mem_s4_delayed_cue.toml; predictions: gs_precheck_predictions.toml, dev_predictions.toml.
#
# Interpretation points fixed here (to be reviewed before freeze-s96-0e-gs-precheck.txt):
#   (e1) S960bCore.run_p22_mem_episode! reads S960bCore.light_at (200-step cycle) and accepts only an OccEnv, so this file holds
#        run_p22_cue_episode! / run_p22_cue_deepcopy_ref: the same step order and the same frozen calls (eval_lin90_s4, ctl_to_vel,
#        SC.step! NOCTL, move_main_comp_conserved!, kc_upkeep!, try_spore!; the reference: ref_* / ref_move / ref_spore and the
#        light rebuilt from the contract phase lengths), the light from light_at_cue. A plain SC.Env runs unmasked (NOMASK_*).
#   (e2) collect_diag records at every step head (the World before SC.step!, i.e. the body whose vision and s_intero are fed) the
#        main component (largest 4-connected, ties to the smaller minimum site): its anchor (minimum site) and whether it overlaps
#        prev_sites / cue_sites / target_sites of the head's trial (all false for s < 40). In-place: C3.find_main_component; the
#        reference: an independent coordinate BFS. The records are compared by result_eq (diag field).
#   (e3) cue_trial_diag reads trial k only when its light end s_k + 15 was reached (else reached = false, every field nothing).
#        Light fields on s_k..s_k + 15; dark fields on the reached dark heads s_k + 16 .. min(s_k + 119, steps - 1). t0 = the first
#        dark head whose body overlaps target_sites[k]; s_intero lag = first t >= t0 (dark) with s_intero == 0, minus t0;
#        overshoot = max over dark heads t >= t0 of max(0, axis_rel(anchor, P_target, d_k)); redepartures = dark heads t > t1
#        (t1 = t0 + lag) with h_in[d_k] >= 256 and vel_cmd != (0, 0); dark_end_h_dk = h_cur[d_k] at s_k + 119 when reached.
#        max_dark_end_h_dk is over the trials whose dark end was reached.
#   (e4) E_mem': each dark window start s0 (light(s0 - 1) == 1, light(s0) == 0) replays its <= 16 preceding light heads (trial 1:
#        the last 16 of the 56 light heads) through S960bCore.probe_mem_history_axes (accepts <= 40).

module S960eCore

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s96_0d_p22_memory_fastlight", "s96_0d_core.jl"))   # unchanged (sha256 checked below)
using .S960dCore
import .S960dCore: S960cCore, S960bCore, KC, B, SC, H0, HState, Lin90, lin90_idx, MemResult, opp_dir, perp_dirs
const KD = S960dCore
const C3 = B.C3

for n in names(S960dCore)
    n === :S960dCore || @eval export $n
end
export S960dCore, KD, TAG_EXPERIMENT_S96E, SPECIES_ID_CUE, REF_POLICY_CUE, SHA_S96_0D_CORE, PATH_S96_0D_CORE, SHA_MAPPING_CUE,
       SHA_SPECIES_CUE, PATH_MAPPING_CUE, PATH_SPECIES_CUE, UNCHANGED_21, NEW_CONTRACTS_2_CUE, verify_contracts_s96e!,
       check_cue_mapping_fields, check_cue_species_fields, EXISTING_FREEZES_25, N_EXISTING_FREEZE_FILES_S96E,
       N_EXISTING_FREEZE_ENTRIES_S96E, verify_existing_freezes_s96e!, T_START, N_TRIALS, T_TRIAL, T_CUE, T_DARK, D_CUE, D_DARK,
       D_TOTAL, HOME_CENTER, LIGHT_SUM_CUE, DARK_SUM_CUE, N_JUMPS_CUE, LIGHT_END_STEPS_CUE, DARK_END_STEPS_CUE, TAGS_S96E,
       STEP_HEAD_ORDER_CUE, light_at_cue, light_from_contract_cue, LIGHT_REF_CUE, verify_light_schedule_cue, trial_start,
       trial_of, trial_patch_dirs_s96e, patch_centers_p22_delayed_cue, n_jumps, CueEnv, make_env_p22_delayed_cue,
       make_donor_env_p22_s96e, trial_dir_at, yoked_mem_k_s96e, yoked_mem_src_idx_cue, verify_yoked_mem_phase_cue,
       shifted_h_self_s96e, build_self_mem_donor_s96e, mutate_lin90_s96e, REF_MEM_S4_CUE, run_p22_cue_episode!,
       run_p22_cue_deepcopy_ref, ref_main_comp, base_env_cue, probe_segments_cue, probe_mem_run_cue, cue_trial_diag

# ================================================================ constants (§1 P1; == the 2 contracts and the 2 prediction files)
const TAG_EXPERIMENT_S96E = "S96-0e"
const SPECIES_ID_CUE = "AUE-2D-Spatial-P22-MoveConserved-MemS4-DelayedCue"
const REF_POLICY_CUE = "REF_MEM_S4_CUE"
const T_START = 40
const N_TRIALS = 8
const T_TRIAL = 120
const T_CUE = 16
const T_DARK = 104
const D_CUE = 4
const D_DARK = 7
const D_TOTAL = 11
const HOME_CENTER = (12, 12)
const LIGHT_SUM_CUE = 168
const DARK_SUM_CUE = 832
const N_JUMPS_CUE = 16
const LIGHT_END_STEPS_CUE = (55, 175, 295, 415, 535, 655, 775, 895)
const DARK_END_STEPS_CUE = (159, 279, 399, 519, 639, 759, 879, 999)
const TAG_PATCH_DIR_E = "S96-0e:patch_dir"
const TAG_DONOR_DIR_E = "S96-0e:donor_patch_dir"
const TAG_YOKED_K_E = "S96-0e:yoked_k"
const TAGS_S96E = (TAG_PATCH_DIR_E, TAG_DONOR_DIR_E, TAG_YOKED_K_E, "S96-0e:mut_act_gate", "S96-0e:mut_act_row",
                   "S96-0e:mut_act_val", "S96-0e:mut_mem_gate", "S96-0e:mut_mem_row", "S96-0e:mut_mem_val", "S96-0e:pick",
                   "S96-0e:reeval_pick")
(T_START + N_TRIALS * T_TRIAL == SC.T_GEN && T_CUE + T_DARK == T_TRIAL && D_CUE + D_DARK == D_TOTAL &&
 T_START + N_TRIALS * T_CUE == LIGHT_SUM_CUE && N_TRIALS * T_DARK == DARK_SUM_CUE && N_JUMPS_CUE == 2 * N_TRIALS &&
 LIGHT_END_STEPS_CUE == ntuple(k -> T_START + T_TRIAL * (k - 1) + T_CUE - 1, N_TRIALS) &&
 DARK_END_STEPS_CUE == ntuple(k -> T_START + T_TRIAL * k - 1, N_TRIALS)) || error("S96-0e: schedule constants")

const SHA_S96_0D_CORE = "9545a5ff2edf09a5ced9ac17ac9f51cd888a2af681705a8cad1998dd94920fe8"
const SHA_MAPPING_CUE = "99d3f711445126746eca68e00cf68b3b4ed2bb74238564dece92a162ead69f43"
const SHA_SPECIES_CUE = "b0aebf6110698dac8ea9026ee03b0af709325d8b30efa7424fb8c479bc2c30d1"
const PATH_S96_0D_CORE = joinpath(B.EXP, "s96_0d_p22_memory_fastlight", "s96_0d_core.jl")
const PATH_MAPPING_CUE = joinpath(@__DIR__, "port_mapping_contract_p22_delayed_cue.toml")
const PATH_SPECIES_CUE = joinpath(@__DIR__, "species_aue_2d_p22_mem_s4_delayed_cue.toml")
const UNCHANGED_21 = (KD.UNCHANGED_18..., KD.NEW_CONTRACTS_2_FL..., (PATH_S96_0D_CORE, SHA_S96_0D_CORE))
const NEW_CONTRACTS_2_CUE = ((PATH_MAPPING_CUE, SHA_MAPPING_CUE), (PATH_SPECIES_CUE, SHA_SPECIES_CUE))
const EXISTING_FREEZES_25 = [KD.EXISTING_FREEZES_24..., "freeze-s96-0d-gs-precheck.txt"]
const N_EXISTING_FREEZE_FILES_S96E = 25
const N_EXISTING_FREEZE_ENTRIES_S96E = 77

# ================================================================ the startup checks (§1 P1, P4)
sha_file(p) = bytes2hex(open(sha256, p))
const STEP_HEAD_ORDER_CUE = ["set_patch_from_delayed_cue_schedule", B.STEP_HEAD_ORDER[2:end]...]
const SECTOR4_TIE_BREAK = "abs(dx) >= abs(dy) ? (dx > 0 ? 1 : 2) : (dy > 0 ? 3 : 4)"
const PATCH_DIR_RULE_CUE = "d_1 uniform in 1..4; for k in 2..8, d_k uniform in {1..4} \\ {d_{k-1}}"
const PATCH_CENTER_RULE_CUE = "s < 40: P_0=(12,12); trial k in 1..8 (s_k=40+120*(k-1)): s in s_k..s_k+15 -> P_cue(k)=mod(P_{k-1}+4*d_k,24); s in s_k+16..s_k+119 -> P_target(k)=mod(P_{k-1}+11*d_k,24); P_k=P_target(k)"
const OCC_KEYS_CUE = Set(["mode", "t_gen", "t_start", "n_trials", "t_trial", "t_cue", "t_dark", "d_cue", "d_dark", "d_total",
                          "home_center", "light_formula", "light_sum_1000", "dark_sum_1000", "patch_dir_tag", "patch_dir_rule",
                          "patch_center_rule", "patch_jump_count_total", "masked_inputs", "unmasked_inputs", "masked_value",
                          "step_head_order"])
# old: the parsed S96-0d fast-light mapping (checked by S960dCore.verify_contracts_s96d!); [outputs], [ctl_mapping_p22],
# [internal_state_s4] equal it, [inputs] equals it plus sector4_tie_break, [occlusion_schedule] holds exactly the delayed-cue keys.
function check_cue_mapping_fields(t::AbstractDict, old::AbstractDict)
    f(sec, k) = (haskey(t, sec) && haskey(t[sec], k)) ? t[sec][k] : error("CONTRACT: delayed-cue mapping [$sec] $k missing")
    (get(t, "schema", "") == "aue_2d_port_mapping_p22_delayed_cue_v1" && get(t, "species_id", "") == SPECIES_ID_CUE &&
     get(t, "derived_from_mapping", "") == "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml" &&
     get(t, "derived_from_mapping_sha256", "") == C3.SHA_MAPPING_P22 && get(t, "phenomenal_claim", "") == "not_certified" &&
     get(t, "read_timing", "") == "step_head_before_matter_step") || error("CONTRACT: delayed-cue mapping header")
    Set(keys(t)) == Set(keys(old)) || error("CONTRACT: delayed-cue mapping top-level keys $(sort(collect(keys(t))))")
    for sec in ("outputs", "ctl_mapping_p22", "internal_state_s4")
        t[sec] == old[sec] || error("CONTRACT: delayed-cue mapping [$sec] != the S96-0d fast-light mapping")
    end
    (t["inputs"] isa AbstractDict && Set(keys(t["inputs"])) == union(Set(keys(old["inputs"])), Set(["sector4_tie_break"])) &&
     all(t["inputs"][k] == old["inputs"][k] for k in keys(old["inputs"])) && t["inputs"]["sector4_tie_break"] == SECTOR4_TIE_BREAK) ||
        error("CONTRACT: delayed-cue mapping [inputs]")
    o = "occlusion_schedule"
    Set(keys(t[o])) == OCC_KEYS_CUE || error("CONTRACT: delayed-cue mapping [$o] keys $(sort(collect(keys(t[o]))))")
    (f(o, "mode") == "deterministic_home40_8trial_delayed_cue_vision_mask" && f(o, "t_gen") === SC.T_GEN &&
     f(o, "t_start") === T_START && f(o, "n_trials") === N_TRIALS && f(o, "t_trial") === T_TRIAL && f(o, "t_cue") === T_CUE &&
     f(o, "t_dark") === T_DARK && f(o, "d_cue") === D_CUE && f(o, "d_dark") === D_DARK && f(o, "d_total") === D_TOTAL &&
     f(o, "home_center") == collect(HOME_CENTER) && eltype(f(o, "home_center")) == Int64 &&
     f(o, "light_formula") == "s < 40 ? 1 : (((s - 40) % 120) < 16 ? 1 : 0)" && f(o, "light_sum_1000") === LIGHT_SUM_CUE &&
     f(o, "dark_sum_1000") === DARK_SUM_CUE && f(o, "patch_dir_tag") == TAG_PATCH_DIR_E && f(o, "patch_dir_rule") == PATCH_DIR_RULE_CUE &&
     f(o, "patch_center_rule") == PATCH_CENTER_RULE_CUE && f(o, "patch_jump_count_total") === N_JUMPS_CUE &&
     f(o, "masked_inputs") == ["s_E", "s_W", "s_S", "s_N"] && f(o, "unmasked_inputs") == ["s_intero"] && f(o, "masked_value") === 0 &&
     f(o, "step_head_order") == STEP_HEAD_ORDER_CUE) || error("CONTRACT: delayed-cue mapping [occlusion_schedule]")
    lc = light_from_contract_cue(t)
    (lc == [light_at_cue(s) for s in 0:SC.T_GEN-1] && sum(lc) == f(o, "light_sum_1000") && count(==(0), lc) == f(o, "dark_sum_1000")) ||
        error("CONTRACT: delayed-cue light / dark schedule != the rebuilt schedule")
    n_jumps(patch_centers_p22_delayed_cue((1, 3, 2, 4, 1, 2, 4, 3))) == f(o, "patch_jump_count_total") ||
        error("CONTRACT: delayed-cue patch jump count != the generator")
    return true
end
# old: the parsed S96-0d fast-light species; everything but species_id / spec_version / mapping_spec_hash must equal it.
function check_cue_species_fields(t::AbstractDict, old::AbstractDict; mapping_sha::String = SHA_MAPPING_CUE)
    (get(t, "species_id", "") == SPECIES_ID_CUE && get(t, "spec_version", "") == "0.5.3" &&
     get(t, "mapping_spec_hash", "") == mapping_sha && mapping_sha == SHA_MAPPING_CUE &&
     get(t, "phenomenal_claim", "") == "not_certified") || error("CONTRACT: delayed-cue species header")
    Set(keys(t)) == Set(keys(old)) || error("CONTRACT: delayed-cue species keys $(sort(collect(keys(t))))")
    for k in keys(old)
        k in ("species_id", "spec_version", "mapping_spec_hash") && continue
        t[k] == old[k] || error("CONTRACT: delayed-cue species $k != the S96-0d fast-light species")
    end
    return true
end
# refs / new_refs (tests only) replace the 21 unchanged and the 2 new (path, sha256) pairs; occ / species (tests only) replace the
# parsed new contracts. Then the S96-0d check (18 + 2, fast-light fields, S96-0c, S96-0b).
function verify_contracts_s96e!(; refs = UNCHANGED_21, new_refs = NEW_CONTRACTS_2_CUE, occ = nothing, species = nothing)
    length(refs) == 21 || error("CONTRACT: $(length(refs)) unchanged refs, expected 21")
    length(new_refs) == 2 || error("CONTRACT: $(length(new_refs)) new contract refs, expected 2")
    for (p, h) in (refs..., new_refs...)
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, B.LAB))) != $h")
    end
    KD.verify_contracts_s96d!()
    check_cue_mapping_fields(occ === nothing ? TOML.parsefile(PATH_MAPPING_CUE) : occ, TOML.parsefile(KD.PATH_MAPPING_FL))
    check_cue_species_fields(species === nothing ? TOML.parsefile(PATH_SPECIES_CUE) : species, TOML.parsefile(KD.PATH_SPECIES_FL);
                             mapping_sha = sha_file(PATH_MAPPING_CUE))
    return true
end
# The 24 S96-0d existing freezes + freeze-s96-0d-gs-precheck.txt: 25 files, 77 entries (read_fn: tests only).
verify_existing_freezes_s96e!(; files = EXISTING_FREEZES_25, read_fn = f -> read(joinpath(B.EXP, f), String),
                              n_files = N_EXISTING_FREEZE_FILES_S96E, n_entries = N_EXISTING_FREEZE_ENTRIES_S96E) =
    KD.verify_existing_freezes_s96d!(; files = files, read_fn = read_fn, n_files = n_files, n_entries = n_entries)

# ================================================================ P22-DELAYED-CUE (§1 P1)
function light_at_cue(s::Integer)::Int
    0 <= s < SC.T_GEN || error("LIGHT: step $s outside 0..$(SC.T_GEN - 1)")
    return s < T_START ? 1 : (((s - T_START) % T_TRIAL) < T_CUE ? 1 : 0)
end
# The schedule rebuilt from the contract's phase lengths (not from the formula): t_start ones, n_trials x [t_cue ones, t_dark zeros].
function light_from_contract_cue(t::AbstractDict)::Vector{Int}
    o = t["occlusion_schedule"]; v = fill(1, o["t_start"])
    for _ in 1:o["n_trials"]; append!(v, fill(1, o["t_cue"])); append!(v, fill(0, o["t_dark"])); end
    length(v) == o["t_gen"] || error("LIGHT: rebuilt schedule has $(length(v)) steps, expected $(o["t_gen"])")
    return v
end
const LIGHT_REF_CUE = Tuple(light_from_contract_cue(TOML.parsefile(PATH_MAPPING_CUE)))
length(LIGHT_REF_CUE) == SC.T_GEN || error("LIGHT: rebuilt schedule length")
function verify_light_schedule_cue(fn; ref = LIGHT_REF_CUE)
    v = [fn(s) for s in 0:SC.T_GEN-1]
    all(x -> x == 0 || x == 1, v) || error("LIGHT: non-binary value")
    sum(v) == LIGHT_SUM_CUE || error("LIGHT: sum(light) = $(sum(v)) != $LIGHT_SUM_CUE")
    count(==(0), v) == DARK_SUM_CUE || error("LIGHT: dark steps $(count(==(0), v)) != $DARK_SUM_CUE")
    k = findfirst(s -> v[s+1] != ref[s+1], 0:SC.T_GEN-1)
    k === nothing || error("LIGHT: schedule differs from the contract at step $(k - 1)")
    return true
end
for s in 0:SC.T_GEN-1; light_at_cue(s) == LIGHT_REF_CUE[s+1] || error("LIGHT: light_at_cue != contract at $s"); end
(sum(LIGHT_REF_CUE) == LIGHT_SUM_CUE && count(==(0), LIGHT_REF_CUE) == DARK_SUM_CUE) || error("LIGHT: 168 / 832")
trial_start(k::Integer)::Int = (1 <= k <= N_TRIALS) ? T_START + T_TRIAL * (k - 1) : error("TRIAL: k = $k")
trial_of(s::Integer)::Int = (0 <= s < SC.T_GEN) ? (s < T_START ? 0 : div(s - T_START, T_TRIAL) + 1) : error("TRIAL: step $s")
# d_1 = U4 + 1; d_k (k = 2..8) = the (U3 + 1)-th of the 3 directions != d_{k-1} in ascending order (1 = E, 2 = W, 3 = S, 4 = N).
function trial_patch_dirs_s96e(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR_E)::NTuple{8,Int}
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
# centers[s + 1] at step s: P_0 for s < 40; trial k: P_cue(k) on s_k..s_k + 15, P_target(k) on s_k + 16..s_k + 119 (16 jumps).
function patch_centers_p22_delayed_cue(dirs::NTuple{8,Int})::Vector{NTuple{2,Int}}
    (all(d -> 1 <= d <= 4, dirs) && all(dirs[k+1] != dirs[k] for k in 1:N_TRIALS-1)) || error("PATCH: trial directions $dirs")
    cs = Vector{NTuple{2,Int}}(undef, SC.T_GEN); p = HOME_CENTER
    for s in 0:T_START-1; cs[s+1] = p; end
    for k in 1:N_TRIALS
        sk = trial_start(k); pc = step_mod(p, dirs[k], D_CUE); pt = step_mod(p, dirs[k], D_TOTAL)
        for s in sk:sk+T_CUE-1; cs[s+1] = pc; end
        for s in sk+T_CUE:sk+T_TRIAL-1; cs[s+1] = pt; end
        p = pt
    end
    n_jumps(cs) == N_JUMPS_CUE || error("PATCH: $(n_jumps(cs)) jumps, expected $N_JUMPS_CUE")
    return cs
end
struct CueEnv
    env::SC.Env                         # dirs = trial_dirs[1:4]
    trial_dirs::NTuple{8,Int}
    p_prev::Vector{NTuple{2,Int}}       # P_{k-1}
    p_cue::Vector{NTuple{2,Int}}
    p_target::Vector{NTuple{2,Int}}
    prev_sites::Vector{NTuple{9,Int}}
    cue_sites::Vector{NTuple{9,Int}}
    target_sites::Vector{NTuple{9,Int}}
end
function make_env_p22_delayed_cue(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR_E)::CueEnv
    d = trial_patch_dirs_s96e(seed, g; tag = tag); cs = patch_centers_p22_delayed_cue(d)
    pp = NTuple{2,Int}[]; pc = NTuple{2,Int}[]; pt = NTuple{2,Int}[]; p = HOME_CENTER
    for k in 1:N_TRIALS
        push!(pp, p); push!(pc, step_mod(p, d[k], D_CUE)); push!(pt, step_mod(p, d[k], D_TOTAL)); p = pt[end]
    end
    env = SC.Env(Int(seed), Int(g), (d[1], d[2], d[3], d[4]), cs, [SC.patch_sites(c) for c in cs])
    return CueEnv(env, d, pp, pc, pt, [SC.patch_sites(c) for c in pp], [SC.patch_sites(c) for c in pc], [SC.patch_sites(c) for c in pt])
end
make_donor_env_p22_s96e(seed::Integer, g::Integer) = make_env_p22_delayed_cue(seed, g; tag = TAG_DONOR_DIR_E)
base_env_cue(e::CueEnv) = e.env
base_env_cue(e::SC.Env) = e
trial_dir_at(e::CueEnv, s::Integer) = (k = trial_of(s); k == 0 ? e.trial_dirs[1] : e.trial_dirs[k])

# ================================================================ self-yoked memory (phase-preserving), the donor, the mutation
yoked_mem_k_s96e(seed::Integer, g::Integer, slot::Integer) = Int(SC.derive_u32(TAG_YOKED_K_E, seed, g, slot) % 7) + 1
function yoked_mem_src_idx_cue(s::Integer, k::Integer)::Int
    0 <= s < SC.T_GEN || error("YOKED-MEM: step $s")
    1 <= k <= 7 || error("YOKED-MEM: k = $k outside 1..7")
    return s < T_START ? Int(s) : T_START + Int(((s - T_START) + T_TRIAL * k) % (N_TRIALS * T_TRIAL))
end
function verify_yoked_mem_phase_cue(src_fn, light_fn = light_at_cue)
    seen = falses(SC.T_GEN)
    for s in 0:SC.T_GEN-1
        j = src_fn(s)
        0 <= j < SC.T_GEN || error("YOKED-MEM: src_idx($s) = $j outside 0..999")
        seen[j+1] && error("YOKED-MEM: src_idx not injective at $s")
        seen[j+1] = true
        light_fn(j) === light_fn(s) || error("YOKED-MEM: light(src_idx($s) = $j) != light($s)")
        s >= T_START && j == s && error("YOKED-MEM: fixed point at $s")
    end
    return true
end
function shifted_h_self_s96e(h_rec::Vector{HState}, seed::Integer, g::Integer, slot::Integer)
    length(h_rec) == SC.T_GEN || error("YOKED-MEM: h_rec has $(length(h_rec)) entries")
    k = yoked_mem_k_s96e(seed, g, slot)
    src = s -> yoked_mem_src_idx_cue(s, k)
    verify_yoked_mem_phase_cue(src, light_at_cue)
    return HState[h_rec[src(s)+1] for s in 0:SC.T_GEN-1]
end
function build_self_mem_donor_s96e(seed::Integer, g::Integer, W::Lin90, n_cost::Int; buf::Union{Nothing,SC.SimBuf} = nothing)
    env = make_donor_env_p22_s96e(seed, g)
    r = buf === nothing ? run_p22_cue_deepcopy_ref(env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true) :
                          run_p22_cue_episode!(buf, env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true)
    (r.ep.steps == SC.T_GEN && length(r.h_in) == SC.T_GEN) || error("DONOR: $(length(r.h_in)) heads")
    return (h_rec = r.h_in, restarts = r.restarts, res = r)
end
# mutate_lin90_s96b's algorithm under the S96-0e:mut_* tags.
function mutate_lin90_s96e(W::Lin90, seed, g, slot, emit_seq; force_act::Bool = false, force_mem::Bool = false)
    B.validate_lin90(W)
    act = force_act || (SC.derive_u32("S96-0e:mut_act_gate", seed, g, slot, emit_seq) >> B.P_MUT_SHIFT) == 0
    mem = force_mem || (SC.derive_u32("S96-0e:mut_mem_gate", seed, g, slot, emit_seq) >> B.P_MUT_SHIFT) == 0
    (act || mem) || return (W, (act = false, o = 0, mem = false, r = 0))
    v = collect(W); o = 0; r = 0
    if act
        o, _ = B.S952Core.draw_row_from(att -> SC.derive_u32("S96-0e:mut_act_row", seed, g, slot, emit_seq, att))
        B.ih_row!(v, W, o, "S96-0e:mut_act_val", seed, g, slot, emit_seq)
    end
    if mem
        r = 6 + Int(SC.derive_u32("S96-0e:mut_mem_row", seed, g, slot, emit_seq) % UInt32(4))
        B.ih_row!(v, W, r, "S96-0e:mut_mem_val", seed, g, slot, emit_seq)
    end
    child = Tuple(v)::Lin90
    B.validate_lin90(child)
    for rr in 1:B.N_ROWS, j in 1:B.N_COLS
        (rr == o || rr == r) || child[lin90_idx(rr, j)] == W[lin90_idx(rr, j)] || error("MUTATE: unselected row $rr changed")
    end
    return (child, (act = act, o = o, mem = mem, r = r))
end

# ================================================================ REF_MEM_S4_CUE (§1 P2)
# Action rows 1..5 == REF_MEM_S4_ORTH0; state rows r = 5 + d: +192 own vision, -192 opposite vision, 0 the 2 orthogonal, +250 own state.
const REF_MEM_S4_CUE = B.mk90(v -> begin
    for i in 1:50; v[i] = KC.REF_MEM_S4_ORTH0[i]; end
    for d in 1:4
        v[lin90_idx(5 + d, d)] = 192; v[lin90_idx(5 + d, opp_dir(d))] = -192; v[lin90_idx(5 + d, 6 + d)] = 250
    end
end)

# ================================================================ the CueEnv-aware engines (§1 P1 step-head order; e1, e2)
function check_args_cue(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env, mask_vision, collect_diag)
    B.validate_lin90(W); B.S952Core.check_cost(n_cost)
    vision_mode in B.VISION_MODES || error("ENGINE: vision_mode $vision_mode")
    mem_mode in B.MEM_MODES || error("ENGINE: mem_mode $mem_mode")
    (mem_mode === :yoked) == (h_yoked !== nothing) || error("ENGINE: h_yoked iff mem_mode === :yoked")
    if h_yoked !== nothing
        (h_yoked isa Vector{HState} && length(h_yoked) == SC.T_GEN) || error("ENGINE: h_yoked must be 1000 NTuple{4,Int16}")
        all(h -> all(x -> B.H_MIN <= x <= B.H_MAX, h), h_yoked) || error("ENGINE: h_yoked entries outside [-1024, 1024]")
    end
    donor && mem_mode !== :live && error("ENGINE: donor only with mem_mode :live")
    (env isa CueEnv || env isa SC.Env) || error("ENGINE: env must be a CueEnv or a plain SC.Env")
    mask_vision == (env isa CueEnv) ||
        error("ENGINE: mask_vision = true needs a CueEnv (P22-DELAYED-CUE), false a plain SC.Env (unmasked P22)")
    collect_diag && !mask_vision && error("ENGINE: collect_diag needs the delayed-cue environment")
    return true
end
# The head record (e2): (anchor, overlaps prev / cue / target sites of the head's trial).
function head_rec(e::CueEnv, s::Int, comp::Vector{Int})
    k = trial_of(s); a = isempty(comp) ? 0 : comp[1]
    k == 0 && return (a, false, false, false)
    ov(st) = any(i -> insorted(i, comp), st)
    return (a, ov(e.prev_sites[k]), ov(e.cue_sites[k]), ov(e.target_sites[k]))
end
# The reference main component: 4-connected components by coordinates, largest, ties to the smaller minimum; sorted sites.
function ref_main_comp(w::SC.World)::Vector{Int}
    body = Set(findall(!=(0x00), w.C)); seen = Set{Int}(); best = Int[]
    for i in sort(collect(body))
        i in seen && continue
        comp = [i]; push!(seen, i); k = 1
        while k <= length(comp)
            x, y = SC.xy(comp[k]); k += 1
            for (dx, dy) in SC.DIRS
                j = SC.site(x + dx, y + dy)
                (j in body && !(j in seen)) && (push!(seen, j); push!(comp, j))
            end
        end
        length(comp) > length(best) && (best = comp)
    end
    return sort(best)
end

function run_p22_cue_episode!(buf::SC.SimBuf, env_in::Union{SC.Env,CueEnv}, name::String, W::Lin90, n_cost::Int,
                              vision_mode::Symbol, mem_mode::Symbol; mask_vision::Bool = true, h_yoked = nothing,
                              donor::Bool = false, collect_diag::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_cue(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env_in, mask_vision, collect_diag)
    env = base_env_cue(env_in)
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
        collect_diag && push!(heads, head_rec(env_in, s, C3.find_main_component(w)[1]))
        cx, cy = SC.torus_centroid(w)
        raw = SC.vision(w.A, cx, cy)
        push!(vis_rec, raw)
        vo = B.masked_vis(vision_mode, mask_vision, light_at_cue(s), raw)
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
# ref_move, the light from the contract-rebuilt LIGHT_REF_CUE, the organ as a 9 x 10 matrix product, the body by ref_main_comp.
function run_p22_cue_deepcopy_ref(env_in::Union{SC.Env,CueEnv}, name::String, W::Lin90, n_cost::Int, vision_mode::Symbol,
                                  mem_mode::Symbol; mask_vision::Bool = true, h_yoked = nothing, donor::Bool = false,
                                  collect_diag::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_cue(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env_in, mask_vision, collect_diag)
    env = base_env_cue(env_in)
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
        collect_diag && push!(heads, head_rec(env_in, s, ref_main_comp(w)))
        cx, cy = SC.ref_centroid(w, body)
        raw = SC.ref_vision(w, cx, cy)
        push!(vis_rec, raw)
        dark = mask_vision && LIGHT_REF_CUE[s+1] == 0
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
run_p22_cue_deepcopy_ref(::SC.SimBuf, env, args...; kw...) = run_p22_cue_deepcopy_ref(env, args...; kw...)

# ================================================================ the history-swap probe E_mem' (16-step light windows; e4)
function probe_segments_cue(r::MemResult)
    n = length(r.intero); segs = Tuple{Int,Vector{Tuple{NTuple{4,Int},Int}},Int}[]
    for s0 in 1:n-1
        (light_at_cue(s0) == 0 && light_at_cue(s0 - 1) == 1) || continue
        lo = s0
        while lo > 0 && s0 - lo < T_CUE && light_at_cue(lo - 1) == 1; lo -= 1; end
        push!(segs, (s0, [(r.vis_obs[t+1], r.intero[t+1]) for t in lo:s0-1], r.intero[s0+1]))
    end
    return segs
end
function probe_mem_run_cue(W::Lin90, r::MemResult; mem_mode::Symbol = :live)
    st = Dict(:x => [0, 0, 0, 0], :y => [0, 0, 0, 0])
    for (_, hist, si) in probe_segments_cue(r)
        p = B.probe_mem_history_axes(W, hist, si; mem_mode = mem_mode)
        for (a, q) in ((:x, p.x), (:y, p.y))
            q.included || continue
            st[a] .+= (1, q.flip, q.dir, q.equiv)
        end
    end
    return (x = Tuple(st[:x])::NTuple{4,Int}, y = Tuple(st[:y])::NTuple{4,Int})
end

# ================================================================ the per-trial descriptive diagnostics (§1 P3.3; e3)
function cue_trial_diag(r::MemResult, e::CueEnv)
    n = r.ep.steps
    r.diag === nothing && error("DIAG: cue_trial_diag needs a collect_diag run")
    hd = r.diag.heads; length(hd) == n || error("DIAG: $(length(hd)) head records != $n steps")
    sp_steps = [x.step for x in r.ep.spores]
    trials = Any[]
    for k in 1:N_TRIALS
        sk = trial_start(k); se = sk + T_CUE - 1; dk = e.trial_dirs[k]; dop = opp_dir(dk); dv = SC.DIRS[dk]
        if !(se < n)
            push!(trials, (k = k, d_k = dk, reached = false, on_prev_at_start = nothing, vis_par_pos = nothing, vis_par_neg = nothing,
                           net_par = nothing, one_sided_pos_count = nothing, cue_start_delay = nothing, early_both_on_0_3 = nothing,
                           p_cue_arrival_rel = nothing, h_end = nothing, dir_match = nothing, dark_target_arrival_rel = nothing,
                           dark_target_arrived = nothing, s_intero_lag_after_entry = nothing, dark_target_overshoot_cells = nothing,
                           redeparture_count_while_h_ge_256 = nothing, dark_harvest_spores = nothing, dark_end_h_dk = nothing))
            continue
        end
        L = sk:se
        vpp = sum(r.vis_obs[s+1][dk] for s in L); vpn = sum(r.vis_obs[s+1][dop] for s in L)
        os = count(s -> r.vis_obs[s+1][dk] == 1 && r.vis_obs[s+1][dop] == 0, L)
        csd = findfirst(s -> r.vel_cmd[s+1][1] * dv[1] + r.vel_cmd[s+1][2] * dv[2] > 0, L)
        eb = count(s -> r.vis_obs[s+1][dk] == 1 && r.vis_obs[s+1][dop] == 1, sk:sk+3)
        pca = findfirst(s -> hd[s+1][3], L)
        h_end = r.h_cur[se+1]
        D = (se + 1):min(sk + T_TRIAL - 1, n - 1)
        i0 = findfirst(s -> hd[s+1][4], D)
        if i0 === nothing
            arr = -1; lag = -1; over = -1; red = 0
        else
            t0 = D[i0]; arr = t0 - (se + 1)
            DT = t0:last(D)
            j = findfirst(s -> r.intero[s+1] == 0, DT)
            lag = j === nothing ? -1 : j - 1
            over = maximum(max(0, B.axis_rel(hd[s+1][1], e.p_target[k], dk)) for s in DT)
            red = j === nothing ? 0 : count(s -> r.h_in[s+1][dk] >= B.DIR_MATCH_MIN_H && r.vel_cmd[s+1] != (0, 0), (t0 + lag + 1):last(D))
        end
        de = sk + T_TRIAL - 1
        push!(trials, (k = k, d_k = dk, reached = true, on_prev_at_start = hd[sk+1][2], vis_par_pos = vpp, vis_par_neg = vpn,
                       net_par = vpp - vpn, one_sided_pos_count = os, cue_start_delay = csd === nothing ? -1 : csd - 1,
                       early_both_on_0_3 = eb, p_cue_arrival_rel = pca === nothing ? -1 : pca - 1, h_end = h_end,
                       dir_match = B.dir_match_h(h_end, dk), dark_target_arrival_rel = arr, dark_target_arrived = arr >= 0,
                       s_intero_lag_after_entry = lag, dark_target_overshoot_cells = over, redeparture_count_while_h_ge_256 = red,
                       dark_harvest_spores = count(t -> sk + T_CUE <= t <= de, sp_steps),
                       dark_end_h_dk = de < n ? Int(r.h_cur[de+1][dk]) : nothing))
    end
    rs = [t for t in trials if t.reached]
    deh = [t.dark_end_h_dk for t in rs if t.dark_end_h_dk !== nothing]
    return (trials = trials, n_reached = length(rs), n_dir_match = count(t -> t.dir_match, rs), n_on_prev = count(t -> t.on_prev_at_start, rs),
            n_dir_match_given_on_prev = count(t -> t.dir_match && t.on_prev_at_start, rs),
            n_dark_target_arrivals = count(t -> t.dark_target_arrived, rs),
            total_redepartures = sum((t.redeparture_count_while_h_ge_256 for t in rs); init = 0),
            max_dark_end_h_dk = isempty(deh) ? nothing : maximum(deh))
end

end # module
