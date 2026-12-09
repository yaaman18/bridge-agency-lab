# S96-0b (Phase 3 entry redesign: P2-2 conserved move x the 5-cycle long-dark occlusion P22-OCCLUDE-LONG x the paid continuous
# 4-state memory CONT_LIN30_S4, n_cost = 8) core: the 14 + 2 contract check and the 22 existing freezes, the 5-segment patch
# environment and light_at, the phase-preserving self-yoked memory map, the 90-weight organ Lin90 with the Int16 q8 state
# (REF_MEM_S4, the 18 listed memoryless baselines), the independent action / memory 1-row mutation, the in-place and deepcopy
# memory engines with the dark-pursuit diagnostics, the self-memory donor, and the history-swap probe E_mem'.
# Spec: discussion/notes/D-S96-0b-MEMORY-ENV-REDESIGN.md (r2.1) §1 P1..P4; contracts: port_mapping_contract_p22_occ_long.toml,
# species_aue_2d_p22_mem_s4.toml; predictions: gs_precheck_predictions.toml, dev_predictions.toml.
# Physics and move: experiments/s95_3a_spatial_p22_evo/s95_3a_core.jl, included unchanged (sha256 checked). Written from
# experiments/s96_0_p22_memory/s96_0_core.jl (unchanged, not included).
#
# Interpretation points fixed here (to be reviewed before freeze-s96-0b-gs-precheck.txt):
#   (m1) as S96-0: the memoryless baselines see only vis_obs; "dark" means vis_obs == (0,0,0,0), so an accidental all-zero vision
#        in a light step also triggers the dark action (the same input table as REF_MEM_S4, which does not read light either).
#   (m2) as S96-0: the self-memory donor records h_in (h_0 = H0, reset to H0 on a donor restart) on
#        make_env_p22_occ_long(seed, g; tag = "S96-0b:donor_patch_dir"); MEM_YOKED_SELF feeds h_yoked[s + 1] = h_rec[src_idx(s) + 1].
#   (m3) E_mem' as S96-0 with the Int16 state: for each dark window (s0 = 40, 240, ...) the receiver reached, its 40 preceding
#        light heads (vis_obs, s_intero) are replayed from H0 and the command is read on (0,0,0,0, s_intero(s0)).
#   (m4) SC.Env holds 4 directions: an occ-long environment is OccEnv(env, seg_dirs) with env.dirs = seg_dirs[1:4] (env.dirs[1] = d_0
#        orients the Gen-0 body as in make_env_p22) and env.centers / env.sites carrying the 5-segment patch. SC.metrics_head!
#        still segments by T_SEG = 250; its seg_proj / rear_frac / seg_moves are descriptive only and enter no S96-0b gate.
#   (m5) diagnostics (collect_diag, occ-long only): the anchor is the minimum site of the main 4-connected component, read after
#        step! (just before the agent move) and after the move (before upkeep); the patch centre is env.centers[s + 1]; along
#        d_k = seg_dirs[div(s, 200) + 1], rel = mod(sign * (anchor - centre on the d_k axis) + 11, 24) - 11 in -11..12. A dark
#        step with an empty main component before or after the move is not counted for rel. dark_satiated_idle_steps counts dark
#        heads with s_intero == 0 and vel_cmd == (0, 0). light_end_h / dark_end_h_dk are the h_next of those heads (nothing when
#        the run ended earlier); n_dir_match counts light ends with a unique argmax_d h_d == d_k and h_{d_k} >= 256.

module S960bCore

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s95_3a_spatial_p22_evo", "s95_3a_core.jl"))   # unchanged (sha256 checked below)
import .S953aCore
import .S953aCore: S953Core, C3, SC, S952Core, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, ctl_to_vel, P22Buf,
                   run_p22_episode!, run_p22_deepcopy_ref, make_env_p22
const A3 = S953aCore

export S953aCore, A3, S953Core, C3, SC, S952Core, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, ctl_to_vel, P22Buf,
       run_p22_episode!, run_p22_deepcopy_ref, make_env_p22,
       TAG, ORGAN_TYPE_MEM, ORGAN_TYPE_NOMEM, N_COST_MEM, N_COST_NOMEM, N_COST_NOCTL, H0, HState, TAGS_S96B, verify_contracts!,
       verify_existing_freezes!, light_at, light_from_contract, LIGHT_REF, verify_light_schedule, seg_patch_dirs_s96b,
       patch_centers_p22_occ_long, OccEnv, make_env_p22_occ_long, base_env, seg_dir_at, move_counts, yoked_mem_k,
       yoked_mem_src_idx, verify_yoked_mem_phase, Lin90, lin90_idx, W90_ZERO, REF_MEM_S4, validate_lin90, lin90_u_s4,
       eval_lin90_s4, eval_lin90_s4_ref, embed_lin30, LISTED_NOMEM_18, make_listed_nomem, listed_dark_ctl, mutate_lin90_s96b,
       make_donor_env_p22_s96b, MemResult, run_p22_mem_episode!, run_p22_mem_deepcopy_ref, build_self_mem_donor_s96b,
       shifted_h_self, dir_match_h, axis_rel, dark_move_intero_log, swap_x, swap_y, probe_mem_history_axes, probe_segments,
       probe_mem_run, aggregate_mem_probe

# ================================================================ constants (§1; == gs_precheck_predictions.toml, dev_predictions.toml)
const TAG = "S96-0b"
const ORGAN_TYPE_MEM = "spatial_p22_cont_lin30_s4"
const ORGAN_TYPE_NOMEM = "spatial_p22_cont_lin30"
const SPECIES_ID_MEM = "AUE-2D-Spatial-P22-MoveConserved-MemS4"
const N_COST_MEM = 8
const N_COST_NOMEM = 6
const N_COST_NOCTL = 4
const STATE_DIM = 4
const H_MIN = -1024
const H_MAX = 1024
const Q_SCALE = 256
const N90 = 90
const N_ROWS = 9
const N_COLS = 10
const W_MAX90 = 1024
const N_SEG = 5
const T_SEG_L = 200
const T_ON = 40
const T_OFF = 160
const T_MOVE_L = 10
const LIGHT_SUM = 200
const DARK_SUM = 800
const N_MOVES = 99
const N_MOVES_SEG0_LIGHT = 3
const N_MOVES_LIGHT_EACH = 4
const N_MOVES_DARK_EACH = 16
const DIR_MATCH_MIN_H = 256
const LIGHT_END_STEPS = (39, 239, 439, 639, 839)
const DARK_END_STEPS = (199, 399, 599, 799, 999)
const P_MUT_SHIFT = 30                     # mutate iff (u_gate >> 30) == 0: exactly 1/4 (action and memory gates alike)
const HState = NTuple{4,Int16}
const H0 = (Int16(0), Int16(0), Int16(0), Int16(0))
const TAG_PATCH_DIR = "S96-0b:patch_dir"
const TAG_DONOR_DIR = "S96-0b:donor_patch_dir"
const TAG_YOKED_K = "S96-0b:yoked_k"
const TAGS_S96B = (TAG_PATCH_DIR, TAG_DONOR_DIR, TAG_YOKED_K, "S96-0b:mut_act_gate", "S96-0b:mut_act_row", "S96-0b:mut_act_val",
                   "S96-0b:mut_mem_gate", "S96-0b:mut_mem_row", "S96-0b:mut_mem_val", "S96-0b:pick", "S96-0b:reeval_pick")
N_COST_NOMEM == A3.N_COST_CONT && N_COST_NOCTL == A3.N_COST_NOCTL && N_COST_MEM == C3.N_COST_PLAST ||
    error("S96-0b: n_cost constants differ from s95_3a_core.jl")
UInt64(2)^32 % 4 == 0 || error("S96-0b: U4 not exact")
N_SEG * T_SEG_L == SC.T_GEN && T_ON + T_OFF == T_SEG_L || error("S96-0b: segment lengths")

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
const EXP = joinpath(LAB, "experiments")
const SHA_S95_3A_CORE = "8fff35c3752bfdd80bc6720a45adc68408af96b8bb34651a5c98824f0961f8be"
const SHA_MAPPING_OCC = "f7350d3ee952d8ae2a99af81014c467f8031fba02afc81333696c64a4f66cdd3"
const SHA_SPECIES_MEM = "fbf94575f13f86a8915deb969f6fae6aee00ffe3e4d97b06c901ad6c7482e42e"
const PATH_S95_3A_CORE = joinpath(EXP, "s95_3a_spatial_p22_evo", "s95_3a_core.jl")
const PATH_MAPPING_OCC = joinpath(@__DIR__, "port_mapping_contract_p22_occ_long.toml")
const PATH_SPECIES_MEM = joinpath(@__DIR__, "species_aue_2d_p22_mem_s4.toml")
# The 14 unchanged files (the 13 of s95_3a_core.jl and s95_3a_core.jl itself) and the 2 new S96-0b contracts.
const UNCHANGED_14 = (A3.UNCHANGED_13..., (PATH_S95_3A_CORE, SHA_S95_3A_CORE))
const NEW_CONTRACTS_2 = ((PATH_MAPPING_OCC, SHA_MAPPING_OCC), (PATH_SPECIES_MEM, SHA_SPECIES_MEM))
const EXISTING_FREEZES = [A3.EXISTING_FREEZES..., "freeze-s95-3a-dev.txt", "freeze-s95-3a.txt", "freeze-s95-3b.txt",
                          "freeze-s96-0-dev.txt"]
const N_EXISTING_FREEZE_FILES = 22
const N_EXISTING_FREEZE_ENTRIES = 61

# ================================================================ the startup checks (§1 P1, P4)
sha_file(p) = bytes2hex(open(sha256, p))
const STEP_HEAD_ORDER = ["move_patch_if_s_ge_1_and_s_mod_10_eq_0_using_seg_dir", "compute_raw_vision_from_world_A",
                         "apply_light_mask_to_vis_only_keep_s_intero_live", "assemble_6d_binary_x_and_4d_int16_h_prev",
                         "eval_q16_int64_ctl_1_to_5_and_int16_h_next", "matter_step_NOCTL", "move_main_comp_conserved_2400bit",
                         "kc_upkeep_paid", "try_spore_2400bit"]
const PATCH_DIR_RULE = "d_0 uniform in 1..4; for k in 1..4, d_k uniform in {1..4} \\ {d_{k-1}}"
const LINEAR_SUM_FORMULA = "u_r = sum_{j=1..6} 256*W[r,j]*x[j] + sum_{m=1..4} W[r,6+m]*h_prev[m] (Int64 exact)"
const ACTION_ROW_THRESHOLD = "o in 1..4: u_o >= 0 ? 1 : 0; o == 5: u_5 > 0 ? 1 : 0"
const STATE_ROW_UPDATE = "r in 6..9 (d=r-5): Int16(clamp(div(u_r, 256), -1024, 1024)) (Julia div toward zero)"
function check_occ_mapping_fields(t::AbstractDict, old::AbstractDict)
    f(sec, k) = (haskey(t, sec) && haskey(t[sec], k)) ? t[sec][k] : error("CONTRACT: occ-long mapping [$sec] $k missing")
    (get(t, "schema", "") == "aue_2d_port_mapping_p22_occ_long_v1" && get(t, "species_id", "") == SPECIES_ID_MEM &&
     get(t, "derived_from_mapping", "") == "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml" &&
     get(t, "derived_from_mapping_sha256", "") == C3.SHA_MAPPING_P22 && get(t, "phenomenal_claim", "") == "not_certified" &&
     get(t, "read_timing", "") == "step_head_before_matter_step") || error("CONTRACT: occ-long mapping header")
    for sec in ("inputs", "outputs", "ctl_mapping_p22")
        t[sec] == old[sec] || error("CONTRACT: occ-long mapping [$sec] != the P22 mapping")
    end
    f("ctl_mapping_p22", "settlement_precision_bits") == 2400 && f("ctl_mapping_p22", "matter_step_ctl") == "SC.NOCTL" &&
        f("ctl_mapping_p22", "move_cost_cell_per_l1_num") == C3.MOVE_COST_NUM &&
        f("ctl_mapping_p22", "move_cost_cell_per_l1_den") == C3.MOVE_COST_DEN || error("CONTRACT: occ-long mapping [ctl_mapping_p22]")
    o = "occlusion_schedule"
    (f(o, "mode") == "deterministic_5cycle_long_dark_vision_mask" && f(o, "t_gen") == SC.T_GEN && f(o, "n_segments") == N_SEG &&
     f(o, "t_seg") == T_SEG_L && f(o, "t_on") == T_ON && f(o, "t_off") == T_OFF && f(o, "t_on") + f(o, "t_off") == f(o, "t_seg") &&
     f(o, "n_segments") * f(o, "t_seg") == f(o, "t_gen") && f(o, "t_move") == T_MOVE_L &&
     f(o, "light_formula") == "(s % 200) < 40 ? 1 : 0" && f(o, "light_sum_1000") == LIGHT_SUM && f(o, "dark_sum_1000") == DARK_SUM &&
     f(o, "patch_dir_tag") == TAG_PATCH_DIR && f(o, "patch_dir_rule") == PATCH_DIR_RULE &&
     f(o, "patch_move_condition") == "s >= 1 && (s % 10 == 0)" && f(o, "patch_move_dir_formula") == "d[div(s, 200) + 1]" &&
     f(o, "patch_move_count_total") == N_MOVES && f(o, "patch_move_count_seg0_light") == N_MOVES_SEG0_LIGHT &&
     f(o, "patch_move_count_seg1_to_4_light_each") == N_MOVES_LIGHT_EACH && f(o, "patch_move_count_dark_each") == N_MOVES_DARK_EACH &&
     f(o, "masked_inputs") == ["s_E", "s_W", "s_S", "s_N"] && f(o, "unmasked_inputs") == ["s_intero"] && f(o, "masked_value") == 0 &&
     f(o, "step_head_order") == STEP_HEAD_ORDER) || error("CONTRACT: occ-long mapping [occlusion_schedule]")
    lc = light_from_contract(t)
    (sum(lc) == f(o, "light_sum_1000") && count(==(0), lc) == f(o, "dark_sum_1000")) ||
        error("CONTRACT: light / dark sums != the rebuilt schedule")
    sum(light_at(s) for s in 0:SC.T_GEN-1) == f(o, "light_sum_1000") || error("CONTRACT: light_sum_1000 != sum(light_at)")
    mc = move_counts(patch_centers_p22_occ_long((1, 3, 2, 4, 1)))
    (mc.total == f(o, "patch_move_count_total") && mc.light[1] == f(o, "patch_move_count_seg0_light") &&
     all(==(f(o, "patch_move_count_seg1_to_4_light_each")), mc.light[2:5]) && all(==(f(o, "patch_move_count_dark_each")), mc.dark)) ||
        error("CONTRACT: patch move counts != the generator ($(mc))")
    h = "internal_state_s4"
    (f(h, "state_dim") == STATE_DIM && f(h, "state_type") == "Int16_q8" && f(h, "state_min") == H_MIN && f(h, "state_max") == H_MAX &&
     f(h, "h_init") == collect(Int.(H0)) && f(h, "n_params") == N90 && f(h, "n_action_rows") == 5 && f(h, "n_state_rows") == 4 &&
     f(h, "n_cols") == N_COLS && f(h, "w_min") == -W_MAX90 && f(h, "w_max") == W_MAX90 && f(h, "q_scale") == Q_SCALE &&
     f(h, "linear_sum_formula") == LINEAR_SUM_FORMULA && f(h, "action_row_threshold") == ACTION_ROW_THRESHOLD &&
     f(h, "state_row_update") == STATE_ROW_UPDATE && f(h, "n_cost_mem") == N_COST_MEM && f(h, "n_cost_nomem") == N_COST_NOMEM &&
     f(h, "n_cost_noctl") == N_COST_NOCTL) || error("CONTRACT: occ-long mapping [internal_state_s4]")
    return true
end
function check_mem_species_fields(t::AbstractDict, old::AbstractDict; mapping_sha::String = SHA_MAPPING_OCC)
    (get(t, "species_id", "") == SPECIES_ID_MEM && get(t, "derived_from", "") == C3.SPECIES_ID_P22 &&
     get(t, "derived_from_sha256", "") == C3.SHA_SPECIES_P22 && get(t, "mapping_spec_hash", "") == mapping_sha &&
     get(t, "phenomenal_claim", "") == "not_certified" && get(t, "substrate", "") == get(old, "substrate", nothing) &&
     get(t, "individual_boundary", "") == get(old, "individual_boundary", nothing)) || error("CONTRACT: mem species header")
    ORGAN_TYPE_MEM in get(t, "allowed_organ_types", String[]) && ORGAN_TYPE_NOMEM in get(t, "allowed_organ_types", String[]) ||
        error("CONTRACT: mem species allowed_organ_types")
    for sec in ("ports", "budget", "dormancy")
        get(t, sec, nothing) == get(old, sec, missing) || error("CONTRACT: mem species [$sec] != the P22 species")
    end
    return true
end
# refs / new_refs (tests only) replace the 14 unchanged and the 2 new (path, sha256) pairs; occ / species (tests only) replace the
# parsed new contracts.
function verify_contracts!(; refs = UNCHANGED_14, new_refs = NEW_CONTRACTS_2, occ = nothing, species = nothing)
    length(refs) == 14 || error("CONTRACT: $(length(refs)) unchanged refs, expected 14")
    length(new_refs) == 2 || error("CONTRACT: $(length(new_refs)) new contract refs, expected 2")
    for (p, h) in (refs..., new_refs...)
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, LAB))) != $h")
    end
    A3.verify_contracts!()
    check_occ_mapping_fields(occ === nothing ? TOML.parsefile(PATH_MAPPING_OCC) : occ, TOML.parsefile(C3.PATH_MAPPING_P22))
    check_mem_species_fields(species === nothing ? TOML.parsefile(PATH_SPECIES_MEM) : species, TOML.parsefile(C3.PATH_SPECIES_P22);
                             mapping_sha = sha_file(PATH_MAPPING_OCC))
    return true
end
# Every "<sha256>  <path>" line of the 22 existing freeze files, checked against the file it names (read_fn: tests only).
function verify_existing_freezes!(; files = EXISTING_FREEZES, read_fn = f -> read(joinpath(EXP, f), String),
                                  n_files = N_EXISTING_FREEZE_FILES, n_entries = N_EXISTING_FREEZE_ENTRIES)
    nf = 0; ne = 0
    for f in files
        txt = read_fn(f); nf += 1
        for l in split(txt, '\n')
            m = match(r"^([0-9a-f]{64})  (\S+)$", l); m === nothing && continue
            p = joinpath(LAB, m[2]); isfile(p) || error("FREEZE: $f: $(m[2]) missing")
            sha_file(p) == m[1] || error("FREEZE: $f: $(m[2]) changed")
            ne += 1
        end
    end
    (nf == n_files && ne == n_entries) || error("FREEZE: expected $n_files freeze files ($n_entries entries), got $nf ($ne)")
    return (files = nf, entries = ne)
end

# ================================================================ the occlusion schedule and the 5-segment patch (§1 P1; m4)
function light_at(s::Integer)::Int
    0 <= s < SC.T_GEN || error("LIGHT: step $s outside 0..$(SC.T_GEN - 1)")
    return (s % T_SEG_L) < T_ON ? 1 : 0
end
# The schedule rebuilt from the contract's phase lengths (not from the formula): n_segments x [t_on ones, t_off zeros].
function light_from_contract(t::AbstractDict)::Vector{Int}
    o = t["occlusion_schedule"]; v = Int[]
    for _ in 1:o["n_segments"]; append!(v, fill(1, o["t_on"])); append!(v, fill(0, o["t_off"])); end
    length(v) == o["t_gen"] || error("LIGHT: rebuilt schedule has $(length(v)) steps, expected $(o["t_gen"])")
    return v
end
const LIGHT_REF = Tuple(light_from_contract(TOML.parsefile(PATH_MAPPING_OCC)))
length(LIGHT_REF) == SC.T_GEN || error("LIGHT: rebuilt schedule length")
function verify_light_schedule(fn; ref = LIGHT_REF)
    v = [fn(s) for s in 0:SC.T_GEN-1]
    all(x -> x == 0 || x == 1, v) || error("LIGHT: non-binary value")
    sum(v) == LIGHT_SUM || error("LIGHT: sum(light) = $(sum(v)) != $LIGHT_SUM")
    count(==(0), v) == DARK_SUM || error("LIGHT: dark steps $(count(==(0), v)) != $DARK_SUM")
    k = findfirst(s -> v[s+1] != ref[s+1], 0:SC.T_GEN-1)
    k === nothing || error("LIGHT: schedule differs from the contract at step $(k - 1)")
    return true
end
# d_0 = U4 + 1; d_k (k = 1..4) = r + (r >= d_{k-1}), r = U3 + 1: uniform over the 3 directions != d_{k-1} (1 = E, 2 = W, 3 = S, 4 = N).
function seg_patch_dirs_s96b(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR)::NTuple{5,Int}
    d = zeros(Int, N_SEG)
    d[1] = Int(SC.derive_u32(tag, seed, g, 0) % 4) + 1
    for k in 1:N_SEG-1
        r = Int(SC.derive_u32(tag, seed, g, k) % 3) + 1
        d[k+1] = r >= d[k] ? r + 1 : r
    end
    return Tuple(d)
end
# centers[s + 1] at step s after its step-head move: INIT_OFFSET_P22 along d_0, then 1 cell along d[div(s, 200) + 1] when
# s >= 1 and s % 10 == 0 (99 moves; the boundary heads 200, 400, 600, 800 already move along the new segment's direction).
function patch_centers_p22_occ_long(dirs::NTuple{5,Int})::Vector{NTuple{2,Int}}
    (all(d -> 1 <= d <= 4, dirs) && all(dirs[k+1] != dirs[k] for k in 1:N_SEG-1)) || error("PATCH: segment directions $dirs")
    dx0, dy0 = SC.DIRS[dirs[1]]
    px = mod(12 + C3.INIT_OFFSET_P22 * dx0, SC.WW); py = mod(12 + C3.INIT_OFFSET_P22 * dy0, SC.HH)
    cs = Vector{NTuple{2,Int}}(undef, SC.T_GEN); cs[1] = (px, py); moves = 0
    for s in 1:SC.T_GEN-1
        if s % T_MOVE_L == 0
            dx, dy = SC.DIRS[dirs[div(s, T_SEG_L) + 1]]
            px = mod(px + dx, SC.WW); py = mod(py + dy, SC.HH); moves += 1
        end
        cs[s+1] = (px, py)
    end
    moves == N_MOVES || error("PATCH: $moves moves, expected $N_MOVES")
    return cs
end
# Per-window patch moves of a centre sequence: total, light windows 0..4 (s = 200k..200k+39), dark windows 0..4.
function move_counts(cs::Vector{NTuple{2,Int}})
    mv = [s >= 1 && cs[s+1] != cs[s] for s in 0:SC.T_GEN-1]
    return (total = count(mv), light = [count(mv[T_SEG_L*k+1:T_SEG_L*k+T_ON]) for k in 0:N_SEG-1],
            dark = [count(mv[T_SEG_L*k+T_ON+1:T_SEG_L*(k+1)]) for k in 0:N_SEG-1])
end
struct OccEnv
    env::SC.Env                 # dirs = seg_dirs[1:4] (m4)
    seg_dirs::NTuple{5,Int}
end
function make_env_p22_occ_long(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR)::OccEnv
    d = seg_patch_dirs_s96b(seed, g; tag = tag); cs = patch_centers_p22_occ_long(d)
    return OccEnv(SC.Env(Int(seed), Int(g), (d[1], d[2], d[3], d[4]), cs, [SC.patch_sites(c) for c in cs]), d)
end
make_donor_env_p22_s96b(seed::Integer, g::Integer) = make_env_p22_occ_long(seed, g; tag = TAG_DONOR_DIR)
base_env(e::OccEnv) = e.env
base_env(e::SC.Env) = e
seg_dir_at(e::OccEnv, s::Integer) = e.seg_dirs[div(s, T_SEG_L) + 1]

# ================================================================ the phase-preserving self-yoked memory map (§1 P3.1)
yoked_mem_k(seed::Integer, g::Integer, slot::Integer) = Int(SC.derive_u32(TAG_YOKED_K, seed, g, slot) % 4) + 1
function yoked_mem_src_idx(s::Integer, k::Integer)::Int
    0 <= s < SC.T_GEN || error("YOKED-MEM: step $s")
    1 <= k <= 4 || error("YOKED-MEM: k = $k outside 1..4")
    return Int((s + T_SEG_L * k) % SC.T_GEN)
end
function verify_yoked_mem_phase(src_fn, light_fn = light_at)
    for s in 0:SC.T_GEN-1
        j = src_fn(s)
        0 <= j < SC.T_GEN || error("YOKED-MEM: src_idx($s) = $j outside 0..999")
        light_fn(j) === light_fn(s) || error("YOKED-MEM: light(src_idx($s) = $j) != light($s)")
    end
    return true
end

# ================================================================ the paid continuous 4-state memory organ CONT_LIN30_S4 (§1 P2)
const Lin90 = NTuple{90,Int16}
function lin90_idx(r::Integer, j::Integer)::Int
    (1 <= r <= N_ROWS && 1 <= j <= N_COLS) || error("LIN90: index ($r, $j)")
    return (r - 1) * N_COLS + j
end
const W90_ZERO = ntuple(_ -> Int16(0), N90)::Lin90
mk90(f) = (v = zeros(Int16, N90); f(v); Tuple(v)::Lin90)
# REF_MEM_S4 (r2.1 §1 P2): state rows r = 5 + d: +128 own vision, -128 other vision, +255 own state; action rows o = d:
# +1024 own vision, -128 other vision, +192 intero, -224 bias, +32 own state; the brake row 0.
const REF_MEM_S4 = mk90(v -> for d in 1:4
    for j in 1:4; v[lin90_idx(5 + d, j)] = j == d ? 128 : -128; v[lin90_idx(d, j)] = j == d ? 1024 : -128; end
    v[lin90_idx(5 + d, 6 + d)] = 255
    v[lin90_idx(d, 5)] = 192; v[lin90_idx(d, 6)] = -224; v[lin90_idx(d, 6 + d)] = 32
end)
function validate_lin90(W::Lin90)
    for k in 1:N90; -W_MAX90 <= W[k] <= W_MAX90 || error("LIN90: W[$k] = $(W[k]) outside [-1024, 1024]"); end
    return true
end
validate_lin90(W) = error("LIN90: expected NTuple{90,Int16}, got $(typeof(W))")
function check_io(inp::NTuple{5,Int}, h::HState)
    for k in 1:5; (inp[k] == 0 || inp[k] == 1) || error("LIN90: input $k = $(inp[k]) not in {0, 1}"); end
    for k in 1:4; H_MIN <= h[k] <= H_MAX || error("LIN90: state $k = $(h[k]) outside [-1024, 1024]"); end
end
# u_r = sum_{j=1..6} 256 W[r,j] x6[j] + sum_{m=1..4} W[r,6+m] h_prev[m], x6 = (inp..., 1); exact Int64.
function lin90_u_s4(W::Lin90, inp::NTuple{5,Int}, h::HState)::NTuple{9,Int64}
    check_io(inp, h)
    x6 = (inp[1], inp[2], inp[3], inp[4], inp[5], 1)
    return ntuple(r -> begin
                      acc = Int64(0)
                      for j in 1:6; acc += Int64(Q_SCALE) * Int64(W[(r - 1) * N_COLS + j]) * Int64(x6[j]); end
                      for m in 1:4; acc += Int64(W[(r - 1) * N_COLS + 6 + m]) * Int64(h[m]); end
                      acc
                  end, N_ROWS)
end
# ctl_1..4 = Int(u >= 0), ctl_5 = Int(u > 0); h_next_d = Int16(clamp(div(u_{5+d}, 256), -1024, 1024)) (div toward zero).
function eval_lin90_s4(W::Lin90, inp::NTuple{5,Int}, h::HState)
    u = lin90_u_s4(W, inp, h)
    ctl = (Int(u[1] >= 0), Int(u[2] >= 0), Int(u[3] >= 0), Int(u[4] >= 0), Int(u[5] > 0))
    return (ctl, ntuple(d -> Int16(clamp(div(u[5+d], Int64(Q_SCALE)), H_MIN, H_MAX)), 4)::HState)
end
eval_lin90_s4(W::Lin90, inp::NTuple{5,Int}, h) = error("LIN90: state must be NTuple{4,Int16}, got $(typeof(h))")
# The reference: the organ as a 9 x 10 matrix on (256 x6..., h...).
function eval_lin90_s4_ref(W::Lin90, inp::NTuple{5,Int}, h::HState)
    check_io(inp, h)
    M = permutedims(reshape(Int64.(collect(W)), N_COLS, N_ROWS))           # M[r, j] == W[(r - 1) * 10 + j]
    z = M * Int64[256 * inp[1], 256 * inp[2], 256 * inp[3], 256 * inp[4], 256 * inp[5], 256, h...]
    return (Tuple(Int(r <= 4 ? z[r] >= 0 : z[r] > 0) for r in 1:5)::NTuple{5,Int},
            Tuple(Int16(clamp(fld(z[r], 256) + (z[r] < 0 && z[r] % 256 != 0 ? 1 : 0), -1024, 1024)) for r in 6:9)::HState)
end
# A Lin30 as a Lin90: rows 1..5, columns 1..6 copied, memory columns and rows 0 (the memoryless organ on the memory engine).
embed_lin30(W::Lin30)::Lin90 = mk90(v -> for o in 1:5, j in 1:6; v[lin90_idx(o, j)] = W[lin_idx(o, j)]; end)

# ================================================================ the 18 listed memoryless baselines LISTED_NOMEM_18 (§1 P3.1)
const LISTED_NOMEM_18 = (:idle, :brake, :E, :W, :S, :N, :NE, :NW, :SE, :SW,
                         :intero_E, :intero_W, :intero_S, :intero_N, :intero_NE, :intero_NW, :intero_SE, :intero_SW)
dir_index(c::Char) = c == 'E' ? 1 : c == 'W' ? 2 : c == 'S' ? 3 : c == 'N' ? 4 : error("LIN90: direction $c")
# (kind, intero-gated, the action rows driven in the dark)
function listed_spec(b::Symbol)
    b in LISTED_NOMEM_18 || error("LIN90: listed baseline $b")
    b === :idle && return (:idle, false, Int[])
    b === :brake && return (:brake, false, Int[])
    s = string(b); gated = startswith(s, "intero_")
    rows = [dir_index(c) for c in (gated ? s[8:end] : s)]
    return (:move, gated, rows)
end
# vis_obs != 0: the commands of W_REF_TRACK_P22 (ctl_d = vis_d, no brake); vis_obs == 0 (m1): idle (0,0), brake ctl_5, or the
# ctl of the 1 axis / 2 diagonal rows (always, or iff s_intero == 1 for intero_*). Rows driven: +512 own / -128 other vision,
# fixed: intero 0 bias 0; gated: intero +128 bias -128. Brake: -128 vision, +64 bias. Memory rows and columns 0.
function make_listed_nomem(b::Symbol)::Lin90
    kind, gated, rows = listed_spec(b)
    W = collect(embed_lin30(W_REF_TRACK_P22))
    if kind === :brake
        for j in 1:4; W[lin90_idx(5, j)] = -128; end
        W[lin90_idx(5, 6)] = 64
    end
    for d in rows
        for j in 1:4; W[lin90_idx(d, j)] = j == d ? 512 : -128; end
        W[lin90_idx(d, 5)] = gated ? 128 : 0; W[lin90_idx(d, 6)] = gated ? -128 : 0
    end
    return Tuple(W)::Lin90
end
# The intended command on a dark (vis_obs == 0) head.
function listed_dark_ctl(b::Symbol, si::Integer)::NTuple{5,Int}
    kind, gated, rows = listed_spec(b)
    kind === :brake && return (0, 0, 0, 0, 1)
    (kind === :idle || (gated && si == 0)) && return (0, 0, 0, 0, 0)
    return (Int(1 in rows), Int(2 in rows), Int(3 in rows), Int(4 in rows), 0)
end

# ================================================================ the independent action / memory 1-row mutation (§1 P2)
# Returns (W_child, (act = mutated, o = action row or 0, mem = mutated, r = memory row 6..9 or 0)). The action draw is
# S952Core's (row by U5 rejection, 10 x Irwin-Hall IH_K = 4 of U33 - 16) under the S96-0b:mut_act_* tags; the memory row is
# 6 + (u % 4) (2^32 % 4 == 0, exact) under S96-0b:mut_mem_row, its values the same Irwin-Hall under S96-0b:mut_mem_val.
function ih_row!(v::Vector{Int16}, W::Lin90, r::Int, valtag::String, seed, g, slot, emit_seq)
    for j in 1:N_COLS
        d = 0
        for m in 1:S952Core.IH_K
            u, _ = S952Core.draw_u33_from(att -> SC.derive_u32(valtag, seed, g, slot, emit_seq, r, j, m, att))
            d += u
        end
        v[lin90_idx(r, j)] = Int16(clamp(Int(W[lin90_idx(r, j)]) + d, -W_MAX90, W_MAX90))
    end
end
function mutate_lin90_s96b(W::Lin90, seed, g, slot, emit_seq; force_act::Bool = false, force_mem::Bool = false)
    validate_lin90(W)
    act = force_act || (SC.derive_u32("S96-0b:mut_act_gate", seed, g, slot, emit_seq) >> P_MUT_SHIFT) == 0
    mem = force_mem || (SC.derive_u32("S96-0b:mut_mem_gate", seed, g, slot, emit_seq) >> P_MUT_SHIFT) == 0
    (act || mem) || return (W, (act = false, o = 0, mem = false, r = 0))
    v = collect(W); o = 0; r = 0
    if act
        o, _ = S952Core.draw_row_from(att -> SC.derive_u32("S96-0b:mut_act_row", seed, g, slot, emit_seq, att))
        ih_row!(v, W, o, "S96-0b:mut_act_val", seed, g, slot, emit_seq)
    end
    if mem
        r = 6 + Int(SC.derive_u32("S96-0b:mut_mem_row", seed, g, slot, emit_seq) % UInt32(4))
        ih_row!(v, W, r, "S96-0b:mut_mem_val", seed, g, slot, emit_seq)
    end
    child = Tuple(v)::Lin90
    validate_lin90(child)
    for rr in 1:N_ROWS, j in 1:N_COLS
        (rr == o || rr == r) || child[lin90_idx(rr, j)] == W[lin90_idx(rr, j)] || error("MUTATE: unselected row $rr changed")
    end
    return (child, (act = act, o = o, mem = mem, r = r))
end

# ================================================================ engines (§1 P1 step-head order of the occ-long contract)
struct MemResult
    ep::SC.EpResult
    ms::C3.MoveStats
    vel_cmd::Vector{NTuple{2,Int}}
    vis_obs::Vector{NTuple{4,Int}}       # vision fed to the controller (after the mask / :off)
    intero::Vector{Int}                  # s_intero fed (never masked)
    h_in::Vector{HState}                 # state fed at the head (h_{t-1}; reset -> H0; yoked -> h_yoked[s + 1])
    h_cur::Vector{HState}                # h_next computed at the head
    ctl::Vector{NTuple{5,Int}}
    restarts::Int
    diag::Any                            # nothing, or the dark-pursuit diagnostics (m5)
end
const VISION_MODES = (:live, :off)
const MEM_MODES = (:live, :reset, :yoked)
function check_args_mem(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env, mask_vision, collect_diag)
    validate_lin90(W); S952Core.check_cost(n_cost)
    vision_mode in VISION_MODES || error("ENGINE: vision_mode $vision_mode")
    mem_mode in MEM_MODES || error("ENGINE: mem_mode $mem_mode")
    (mem_mode === :yoked) == (h_yoked !== nothing) || error("ENGINE: h_yoked iff mem_mode === :yoked")
    if h_yoked !== nothing
        (h_yoked isa Vector{HState} && length(h_yoked) == SC.T_GEN) || error("ENGINE: h_yoked must be 1000 NTuple{4,Int16}")
        all(h -> all(x -> H_MIN <= x <= H_MAX, h), h_yoked) || error("ENGINE: h_yoked entries outside [-1024, 1024]")
    end
    donor && mem_mode !== :live && error("ENGINE: donor only with mem_mode :live")
    mask_vision == (env isa OccEnv) ||
        error("ENGINE: mask_vision = true needs an OccEnv (P22-OCCLUDE-LONG), false a plain SC.Env (unmasked P22)")
    collect_diag && !mask_vision && error("ENGINE: collect_diag needs the occ-long environment")
    return true
end
@inline masked_vis(vision_mode, mask_vision, lt, raw) = (vision_mode === :off || (mask_vision && lt == 0)) ? (0, 0, 0, 0) : raw
@inline pick_h(mem_mode, h_yoked, h_cur, s) = mem_mode === :reset ? H0 : mem_mode === :yoked ? h_yoked[s+1] : h_cur

# The anchor (m5): the minimum site of the main component (0 when empty).
main_anchor(w::SC.World) = (c = C3.find_main_component(w)[1]; isempty(c) ? 0 : c[1])
# An independent anchor for the reference engine: 4-connected components by coordinates, largest, ties to the smaller minimum.
function ref_main_anchor(w::SC.World)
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
    return isempty(best) ? 0 : minimum(best)
end
# rel in -11..12: the signed torus offset of the anchor minus the centre along d (E: +x, W: -x, S: +y, N: -y).
function axis_rel(anchor::Integer, centre::NTuple{2,Int}, d::Integer)::Int
    ax, ay = SC.xy(anchor); dx, dy = SC.DIRS[d]
    return mod((dx != 0 ? dx * (ax - centre[1]) : dy * (ay - centre[2])) + 11, 24) - 11
end
function dir_match_h(h::HState, dk::Integer)::Bool
    m = maximum(h)
    return count(==(m), h) == 1 && h[dk] == m && h[dk] >= DIR_MATCH_MIN_H
end
function dark_diag(e::OccEnv, steps::Int, h_cur, intero, vel_cmd, anc_pre, anc_post)
    leh = Union{Nothing,HState}[s < steps ? h_cur[s+1] : nothing for s in LIGHT_END_STEPS]
    dm = Tuple(h !== nothing && dir_match_h(h, e.seg_dirs[k]) for (k, h) in enumerate(leh))
    deh = Union{Nothing,Int}[s < steps ? Int(h_cur[s+1][e.seg_dirs[k]]) : nothing for (k, s) in enumerate(DARK_END_STEPS)]
    over = 0; ahead = 0; sat = 0
    for s in 0:steps-1
        light_at(s) == 0 || continue
        (intero[s+1] == 0 && vel_cmd[s+1] == (0, 0)) && (sat += 1)
        (anc_pre[s+1] == 0 || anc_post[s+1] == 0) && continue
        d = seg_dir_at(e, s); c = e.env.centers[s+1]
        rb = axis_rel(anc_pre[s+1], c, d); ra = axis_rel(anc_post[s+1], c, d)
        ra > 0 && (ahead += 1)
        (rb <= 0 && ra > 0) && (over += 1)
    end
    return (seg_dirs = e.seg_dirs, light_end_h = leh, dir_match = dm, n_dir_match = count(dm), dark_end_h_dk = deh,
            dark_overshoot_count = over, dark_ahead_steps = ahead, dark_satiated_idle_steps = sat)
end

function run_p22_mem_episode!(buf::SC.SimBuf, env_in::Union{SC.Env,OccEnv}, name::String, W::Lin90, n_cost::Int,
                              vision_mode::Symbol, mem_mode::Symbol; mask_vision::Bool = true, h_yoked = nothing,
                              donor::Bool = false, collect_diag::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_mem(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env_in, mask_vision, collect_diag)
    env = base_env(env_in)
    buf.w.p.EROSION == C3.EROSION_P22 || error("ENGINE: the buffer World is not a P22 World (use P22Buf())")
    w = SC.reset_world!(buf, env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = C3.MoveStats(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    vel_cmd = NTuple{2,Int}[]; vis_obs = NTuple{4,Int}[]; intero = Int[]; h_in_rec = HState[]; h_rec = HState[]
    ctl_rec = NTuple{5,Int}[]; anc_pre = Int[]; anc_post = Int[]
    steps = 0; h_cur = H0
    for s in 0:SC.T_GEN-1
        nb = 0
        for i in 1:SC.NS; w.C[i] != 0 && (nb += 1); end
        if nb == 0
            donor || break
            w = SC.reset_world!(buf, env.dirs[1]); total0 = SC.total(w); exported = 0.0; restarts += 1; h_cur = H0
        end
        cx, cy = SC.torus_centroid(w)
        raw = SC.vision(w.A, cx, cy)
        push!(vis_rec, raw)
        vo = masked_vis(vision_mode, mask_vision, light_at(s), raw)
        si = SC.intero(w)
        inp = (vo[1], vo[2], vo[3], vo[4], si)
        hi = pick_h(mem_mode, h_yoked, h_cur, s)
        c, hn = eval_lin90_s4(W, inp, hi)
        h_cur = hn
        S952Core.check_head(inp, c)
        vc = ctl_to_vel(c)
        push!(vel_cmd, vc); push!(vis_obs, vo); push!(intero, si); push!(h_in_rec, hi); push!(h_rec, hn); push!(ctl_rec, c)
        out = (c[1], c[2], c[3], c[4], c[5], 1, nb == 0 ? count(!=(0x00), w.C) : nb)
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        ps = env.sites[s+1]
        for k in 1:9; buf.sources[k] = (ps[k], SC.PATCH_AMT); end
        SC.step!(w, buf.sources, SC.NOCTL)
        collect_diag && push!(anc_pre, main_anchor(w))
        mv = C3.move_main_comp_conserved!(w, vc[1], vc[2])
        collect_diag && push!(anc_post, main_anchor(w))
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
    dg = collect_diag ? dark_diag(env_in, steps, h_rec, intero, vel_cmd, anc_pre, anc_post) : nothing
    return MemResult(ep, ms, vel_cmd, vis_obs, intero, h_in_rec, h_rec, ctl_rec, restarts, dg)
end

# The reference: a fresh deepcopy of the World every step, the body by findall, ref_* vision / intero / kc / spore, the move by
# ref_move, the light from the contract-rebuilt LIGHT_REF, the organ as a 9 x 10 matrix product, the anchor by ref_main_anchor.
function run_p22_mem_deepcopy_ref(env_in::Union{SC.Env,OccEnv}, name::String, W::Lin90, n_cost::Int, vision_mode::Symbol,
                                  mem_mode::Symbol; mask_vision::Bool = true, h_yoked = nothing, donor::Bool = false,
                                  collect_diag::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_mem(W, n_cost, vision_mode, mem_mode, h_yoked, donor, env_in, mask_vision, collect_diag)
    env = base_env(env_in)
    w = C3.ref_fresh_p22(env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = C3.MoveStats(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    vel_cmd = NTuple{2,Int}[]; vis_obs = NTuple{4,Int}[]; intero = Int[]; h_in_rec = HState[]; h_rec = HState[]
    ctl_rec = NTuple{5,Int}[]; anc_pre = Int[]; anc_post = Int[]
    steps = 0; hc = H0
    for s in 0:SC.T_GEN-1
        body = findall(!=(0x00), w.C)
        if isempty(body)
            donor || break
            w = C3.ref_fresh_p22(env.dirs[1]); total0 = SC.total(w); exported = 0.0; restarts += 1; hc = H0
            body = findall(!=(0x00), w.C)
        end
        cx, cy = SC.ref_centroid(w, body)
        raw = SC.ref_vision(w, cx, cy)
        push!(vis_rec, raw)
        dark = mask_vision && LIGHT_REF[s+1] == 0
        vo = (vision_mode === :off || dark) ? (0, 0, 0, 0) : raw
        si = SC.ref_intero(w, body)
        inp = (vo[1], vo[2], vo[3], vo[4], si)
        hi = mem_mode === :reset ? H0 : mem_mode === :yoked ? h_yoked[s+1] : hc
        c, hn = eval_lin90_s4_ref(W, inp, hi)
        hc = hn
        S952Core.check_head(inp, c)
        vc = c[5] == 1 ? (0, 0) : (c[1] - c[2], c[3] - c[4])
        push!(vel_cmd, vc); push!(vis_obs, vo); push!(intero, si); push!(h_in_rec, hi); push!(h_rec, hn); push!(ctl_rec, c)
        out = (c[1], c[2], c[3], c[4], c[5], 1, length(body))
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        sources = [(i, SC.PATCH_AMT) for i in env.sites[s+1]]
        w = deepcopy(w)
        SC.step!(w, sources, SC.NOCTL)
        collect_diag && push!(anc_pre, ref_main_anchor(w))
        w, mv = C3.ref_move(w, vc[1], vc[2])
        collect_diag && push!(anc_post, ref_main_anchor(w))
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
    dg = collect_diag ? dark_diag(env_in, steps, h_rec, intero, vel_cmd, anc_pre, anc_post) : nothing
    return MemResult(ep, ms, vel_cmd, vis_obs, intero, h_in_rec, h_rec, ctl_rec, restarts, dg)
end
run_p22_mem_deepcopy_ref(::SC.SimBuf, env, args...; kw...) = run_p22_mem_deepcopy_ref(env, args...; kw...)

# ================================================================ the self-memory donor and MEM_YOKED_SELF (§1 P3.1; m2)
function build_self_mem_donor_s96b(seed::Integer, g::Integer, W::Lin90, n_cost::Int; buf::Union{Nothing,SC.SimBuf} = nothing)
    env = make_donor_env_p22_s96b(seed, g)
    r = buf === nothing ? run_p22_mem_deepcopy_ref(env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true) :
                          run_p22_mem_episode!(buf, env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true)
    (r.ep.steps == SC.T_GEN && length(r.h_in) == SC.T_GEN) || error("DONOR: $(length(r.h_in)) heads")
    return (h_rec = r.h_in, restarts = r.restarts, res = r)
end
function shifted_h_self(h_rec::Vector{HState}, seed::Integer, g::Integer, slot::Integer)
    length(h_rec) == SC.T_GEN || error("YOKED-MEM: h_rec has $(length(h_rec)) entries")
    k = yoked_mem_k(seed, g, slot)
    src = s -> yoked_mem_src_idx(s, k)
    verify_yoked_mem_phase(src, light_at)
    return HState[h_rec[src(s)+1] for s in 0:SC.T_GEN-1]
end

# ================================================================ descriptive: s_intero after dark-window patch moves (m5)
function dark_move_intero_log(r::MemResult, env_in::Union{SC.Env,OccEnv})
    env = base_env(env_in)
    out = NamedTuple{(:s, :intero, :hungry_after, :recontact_after),NTuple{4,Int}}[]
    n = length(r.intero)
    for s in 1:n-1
        (light_at(s) == 0 && env.centers[s+1] != env.centers[s]) || continue
        k1 = -1; k2 = -1; t = s
        while t < n && light_at(t) == 0
            if k1 < 0
                r.intero[t+1] == 1 && (k1 = t - s)
            elseif r.intero[t+1] == 0
                k2 = t - s; break
            end
            t += 1
        end
        push!(out, (s = s, intero = r.intero[s+1], hungry_after = k1, recontact_after = k2))
    end
    return out
end

# ================================================================ the history-swap probe E_mem' (§1 P3.3; m3)
swap_x(v::NTuple{4,Int}) = (v[2], v[1], v[3], v[4])
swap_y(v::NTuple{4,Int}) = (v[1], v[2], v[4], v[3])
function replay_h(W::Lin90, hist, mem_mode::Symbol)
    h = H0
    for (v, si) in hist
        _, h = eval_lin90_s4(W, (v[1], v[2], v[3], v[4], si), mem_mode === :reset ? H0 : h)
    end
    return h
end
dark_vel(W::Lin90, h, si, mem_mode::Symbol) = ctl_to_vel(eval_lin90_s4(W, (0, 0, 0, 0, si), mem_mode === :reset ? H0 : h)[1])
# hist: <= 40 (vis, s_intero) pairs; si_dark: the s_intero of the dark head. Per axis: included (pure bias != 0), flip, dir, equiv.
function probe_mem_history_axes(W::Lin90, hist, si_dark::Int; mem_mode::Symbol = :live)
    mem_mode in (:live, :reset) || error("PROBE: mem_mode $mem_mode")
    length(hist) <= 40 || error("PROBE: history of $(length(hist)) > 40 steps")
    (si_dark == 0 || si_dark == 1) || error("PROBE: s_intero $si_dark")
    bx = sum((v[1] - v[2] for (v, _) in hist); init = 0); by = sum((v[3] - v[4] for (v, _) in hist); init = 0)
    y = dark_vel(W, replay_h(W, hist, mem_mode), si_dark, mem_mode)
    yx = dark_vel(W, replay_h(W, [(swap_x(v), si) for (v, si) in hist], mem_mode), si_dark, mem_mode)
    yy = dark_vel(W, replay_h(W, [(swap_y(v), si) for (v, si) in hist], mem_mode), si_dark, mem_mode)
    ax(b, ys, dpos, eq) = b == 0 ? (included = false, flip = 0, dir = 0, equiv = 0, y = y, y_swap = ys) :
        (included = true, flip = Int(ys != y), dir = sign(b * (y[dpos] - ys[dpos])), equiv = Int(eq), y = y, y_swap = ys)
    return (bias = (bx, by), x = ax(bx, yx, 1, yx == (-y[1], y[2])), y = ax(by, yy, 2, yy == (y[1], -y[2])))
end
# The dark windows the run reached and their <= 40 preceding light heads (m3).
function probe_segments(r::MemResult)
    n = length(r.intero); segs = Tuple{Int,Vector{Tuple{NTuple{4,Int},Int}},Int}[]
    for s0 in 1:n-1
        (light_at(s0) == 0 && light_at(s0 - 1) == 1) || continue
        lo = s0
        while lo > 0 && s0 - lo < 40 && light_at(lo - 1) == 1; lo -= 1; end
        push!(segs, (s0, [(r.vis_obs[t+1], r.intero[t+1]) for t in lo:s0-1], r.intero[s0+1]))
    end
    return segs
end
# Per axis (n included, nflip, dsum, nequiv) over the dark windows of one run.
function probe_mem_run(W::Lin90, r::MemResult; mem_mode::Symbol = :live)
    st = Dict(:x => [0, 0, 0, 0], :y => [0, 0, 0, 0])
    for (_, hist, si) in probe_segments(r)
        p = probe_mem_history_axes(W, hist, si; mem_mode = mem_mode)
        for (a, q) in ((:x, p.x), (:y, p.y))
            q.included || continue
            st[a] .+= (1, q.flip, q.dir, q.equiv)
        end
    end
    return (x = Tuple(st[:x])::NTuple{4,Int}, y = Tuple(st[:y])::NTuple{4,Int})
end
function aggregate_mem_probe(stats)
    Q = Rational{BigInt}
    N = big(0); F = big(0); D = big(0); E = big(0)
    for (n, nf, ds, ne) in stats
        (n >= 0 && 0 <= nf <= n && abs(ds) <= nf && 0 <= ne <= n) || error("PROBE: bad stats ($n, $nf, $ds, $ne)")
        N += n; F += nf; D += ds; E += ne
    end
    return (n = Int(N), flip_q = N == 0 ? nothing : Q(F, N), delta_q = N == 0 ? nothing : Q(D, N), equiv_q = N == 0 ? nothing : Q(E, N))
end

end # module
