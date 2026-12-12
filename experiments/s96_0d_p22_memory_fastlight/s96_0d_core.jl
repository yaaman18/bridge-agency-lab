# S96-0d (Phase 3 entry, environment speed-ratio redesign after S96-0c GS_PRECHECK_FAIL [type (b)]) core: s96_0c_core.jl included
# unchanged (sha256 checked; CONT_LIN30_S4 and REF_MEM_S4_ORTH0 as is), the 18 unchanged files, the 2 new fast-light contracts and
# the 24 existing freezes (71 entries), the environment P22-OCCLUDE-FASTLIGHT (light: 1 cell / 2 steps, dark: 1 cell / 10 steps,
# 179 moves), the 11 independent "S96-0d:*" tags (patch, donor, yoked k, mutation, picks), and the new descriptive diagnostics
# (one-sided light vision, dark move ratio and cumulative patch displacement, unmasked fast-light net_par, W_ZERO survival).
# Spec: discussion/notes/D-S96-0d-MEMORY-REDESIGN.md (r2.1) §1 P1..P4; contracts: port_mapping_contract_p22_occ_fastlight.toml,
# species_aue_2d_p22_mem_s4_fastlight.toml; predictions: gs_precheck_predictions.toml, dev_predictions.toml.
#
# Interpretation points fixed here (to be reviewed before freeze-s96-0d-gs-precheck.txt):
#   (f1) a fast-light environment is an S960bCore.OccEnv (env.dirs = seg_dirs[1:4], env.centers / env.sites the 179-move patch), so
#        the frozen engines run_p22_mem_episode! / run_p22_mem_deepcopy_ref, dark_diag, orth0_ext_diag and the E_mem' probe run on it
#        unchanged; light_at (40 light / 160 dark per 200-step segment) is S960bCore.light_at.
#   (f2) fastlight_diag reads a segment only when its light end s_end = 200 (k - 1) + 39 was reached (s_end < steps), on vis_obs (the
#        vision fed to the controller) and h_cur (h_next): one_sided = vis[d_k] == 1 && vis[opp(d_k)] == 0; first_seen_rel /
#        h_ge_256_rel are offsets from s0 (-1 when never). Patch moves and displacements are read from env.centers (the environment,
#        reached or not); cum_dx / cum_dy are the unwrapped sums of the move vectors from step 0 to the segment's last head;
#        max_same_dir_run is the longest run of consecutive patch moves along one direction over the whole episode schedule.
#   (f3) dark_move_ratio = dark_cmd_moves / dark_patch_moves over the reached heads 0..steps-1 (a command != (0, 0) on a dark head
#        counts, whether the move was then executed or blocked); 0.0 when no dark patch move was reached.
#   (f4) nomask_fastlight_net_par reads an unmasked run (NOMASK_FASTLIGHT_REF_C6 on base_env of the fast-light environment) with the
#        segment directions of the OccEnv; net_par = sum over the 40 light heads of vis[d_k] - vis[opp(d_k)].

module S960dCore

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s96_0c_p22_memory_orth0", "s96_0c_core.jl"))   # unchanged (sha256 checked below)
using .S960cCore
import .S960cCore: S960bCore, B, SC, H0, HState, Lin90, lin90_idx, MemResult, OccEnv, light_at, seg_dir_at, opp_dir
const KC = S960cCore

for n in names(S960cCore)
    n === :S960cCore || @eval export $n
end
export S960cCore, KC, TAG_EXPERIMENT_S96D, SPECIES_ID_FL, SHA_S96_0C_CORE, PATH_S96_0C_CORE, SHA_MAPPING_FL, SHA_SPECIES_FL,
       PATH_MAPPING_FL, PATH_SPECIES_FL, UNCHANGED_18, NEW_CONTRACTS_2_FL, verify_contracts_s96d!, check_fl_mapping_fields,
       check_fl_species_fields, EXISTING_FREEZES_24, N_EXISTING_FREEZE_FILES_S96D, N_EXISTING_FREEZE_ENTRIES_S96D,
       verify_existing_freezes_s96d!, T_MOVE_LIGHT, T_MOVE_DARK, N_MOVES_FL, N_MOVES_SEG0_LIGHT_FL, N_MOVES_LIGHT_EACH_FL,
       N_MOVES_DARK_EACH_FL, TAGS_S96D, STEP_HEAD_ORDER_FL, seg_patch_dirs_s96d, patch_centers_p22_occ_fastlight,
       make_env_p22_occ_fastlight, make_donor_env_p22_s96d, make_env_p22_fastlight_unmasked, yoked_mem_k_s96d,
       shifted_h_self_s96d, build_self_mem_donor_s96d, mutate_lin90_s96d, fastlight_diag, nomask_fastlight_net_par,
       wzero_survival_info

# ================================================================ constants (§1 P1; == the 2 contracts and the 2 prediction files)
const TAG_EXPERIMENT_S96D = "S96-0d"
const SPECIES_ID_FL = "AUE-2D-Spatial-P22-MoveConserved-MemS4-FastLight"
const T_MOVE_LIGHT = 2
const T_MOVE_DARK = 10
const N_MOVES_FL = 179
const N_MOVES_SEG0_LIGHT_FL = 19
const N_MOVES_LIGHT_EACH_FL = 20
const N_MOVES_DARK_EACH_FL = 16
const TAG_PATCH_DIR_D = "S96-0d:patch_dir"
const TAG_DONOR_DIR_D = "S96-0d:donor_patch_dir"
const TAG_YOKED_K_D = "S96-0d:yoked_k"
const TAGS_S96D = (TAG_PATCH_DIR_D, TAG_DONOR_DIR_D, TAG_YOKED_K_D, "S96-0d:mut_act_gate", "S96-0d:mut_act_row",
                   "S96-0d:mut_act_val", "S96-0d:mut_mem_gate", "S96-0d:mut_mem_row", "S96-0d:mut_mem_val", "S96-0d:pick",
                   "S96-0d:reeval_pick")
N_MOVES_SEG0_LIGHT_FL + 4 * N_MOVES_LIGHT_EACH_FL + B.N_SEG * N_MOVES_DARK_EACH_FL == N_MOVES_FL || error("S96-0d: move counts")

const SHA_S96_0C_CORE = "75212add823c146e91741670217cb59be7d357b386cb4d53f61b333b134076bd"
const SHA_MAPPING_FL = "a3cf603cbb74e15ec03c657fe9111af158a6cdda5d8a60718897dc626715d1a1"
const SHA_SPECIES_FL = "e145889b5258259818b3b5f561ac4f43a81429795e5e03a678e25968ecffafde"
const PATH_S96_0C_CORE = joinpath(B.EXP, "s96_0c_p22_memory_orth0", "s96_0c_core.jl")
const PATH_MAPPING_FL = joinpath(@__DIR__, "port_mapping_contract_p22_occ_fastlight.toml")
const PATH_SPECIES_FL = joinpath(@__DIR__, "species_aue_2d_p22_mem_s4_fastlight.toml")
const UNCHANGED_18 = (KC.UNCHANGED_17..., (PATH_S96_0C_CORE, SHA_S96_0C_CORE))
const NEW_CONTRACTS_2_FL = ((PATH_MAPPING_FL, SHA_MAPPING_FL), (PATH_SPECIES_FL, SHA_SPECIES_FL))
const EXISTING_FREEZES_24 = [KC.EXISTING_FREEZES_23..., "freeze-s96-0c-gs-precheck.txt"]
const N_EXISTING_FREEZE_FILES_S96D = 24
const N_EXISTING_FREEZE_ENTRIES_S96D = 71

# ================================================================ the startup checks (§1 P1, P4)
sha_file(p) = bytes2hex(open(sha256, p))
const STEP_HEAD_ORDER_FL = ["move_patch_if_s_ge_1_and_fastlight_schedule_using_seg_dir", B.STEP_HEAD_ORDER[2:end]...]
const OCC_KEYS_FL = Set(["mode", "t_gen", "n_segments", "t_seg", "t_on", "t_off", "t_move_light", "t_move_dark", "light_formula",
                         "light_sum_1000", "dark_sum_1000", "patch_dir_tag", "patch_dir_rule", "patch_move_condition",
                         "patch_move_dir_formula", "patch_move_count_total", "patch_move_count_seg0_light",
                         "patch_move_count_seg1_to_4_light_each", "patch_move_count_dark_each", "masked_inputs", "unmasked_inputs",
                         "masked_value", "step_head_order"])
# old: the parsed S96-0b occ-long mapping (checked by S960bCore.verify_contracts!); every section but the header and
# [occlusion_schedule] must equal it, and [occlusion_schedule] holds exactly the fast-light keys and values.
function check_fl_mapping_fields(t::AbstractDict, old::AbstractDict)
    f(sec, k) = (haskey(t, sec) && haskey(t[sec], k)) ? t[sec][k] : error("CONTRACT: fast-light mapping [$sec] $k missing")
    (get(t, "schema", "") == "aue_2d_port_mapping_p22_occ_fastlight_v1" && get(t, "species_id", "") == SPECIES_ID_FL &&
     get(t, "derived_from_mapping", "") == "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml" &&
     get(t, "derived_from_mapping_sha256", "") == B.C3.SHA_MAPPING_P22 && get(t, "phenomenal_claim", "") == "not_certified" &&
     get(t, "read_timing", "") == "step_head_before_matter_step") || error("CONTRACT: fast-light mapping header")
    Set(keys(t)) == Set(keys(old)) || error("CONTRACT: fast-light mapping top-level keys $(sort(collect(keys(t))))")
    for sec in ("inputs", "outputs", "ctl_mapping_p22", "internal_state_s4")
        t[sec] == old[sec] || error("CONTRACT: fast-light mapping [$sec] != the S96-0b occ-long mapping")
    end
    o = "occlusion_schedule"
    Set(keys(t[o])) == OCC_KEYS_FL || error("CONTRACT: fast-light mapping [$o] keys $(sort(collect(keys(t[o]))))")
    (f(o, "mode") == "deterministic_5cycle_fast_light_long_dark_vision_mask" && f(o, "t_gen") == SC.T_GEN &&
     f(o, "n_segments") == B.N_SEG && f(o, "t_seg") == B.T_SEG_L && f(o, "t_on") == B.T_ON && f(o, "t_off") == B.T_OFF &&
     f(o, "t_move_light") === T_MOVE_LIGHT && f(o, "t_move_dark") === T_MOVE_DARK &&
     f(o, "light_formula") == "(s % 200) < 40 ? 1 : 0" && f(o, "light_sum_1000") == B.LIGHT_SUM && f(o, "dark_sum_1000") == B.DARK_SUM &&
     f(o, "patch_dir_tag") == TAG_PATCH_DIR_D && f(o, "patch_dir_rule") == B.PATCH_DIR_RULE &&
     f(o, "patch_move_condition") == "s >= 1 && (light(s) == 1 ? (s % 2 == 0) : (s % 10 == 0))" &&
     f(o, "patch_move_dir_formula") == "d[div(s, 200) + 1]" && f(o, "patch_move_count_total") === N_MOVES_FL &&
     f(o, "patch_move_count_seg0_light") === N_MOVES_SEG0_LIGHT_FL &&
     f(o, "patch_move_count_seg1_to_4_light_each") === N_MOVES_LIGHT_EACH_FL &&
     f(o, "patch_move_count_dark_each") === N_MOVES_DARK_EACH_FL && f(o, "masked_inputs") == ["s_E", "s_W", "s_S", "s_N"] &&
     f(o, "unmasked_inputs") == ["s_intero"] && f(o, "masked_value") == 0 && f(o, "step_head_order") == STEP_HEAD_ORDER_FL) ||
        error("CONTRACT: fast-light mapping [occlusion_schedule]")
    lc = B.light_from_contract(t)
    (lc == collect(B.LIGHT_REF) && sum(lc) == f(o, "light_sum_1000") && count(==(0), lc) == f(o, "dark_sum_1000")) ||
        error("CONTRACT: fast-light light / dark schedule != the rebuilt schedule")
    mc = B.move_counts(patch_centers_p22_occ_fastlight((1, 3, 2, 4, 1)))
    (mc.total == f(o, "patch_move_count_total") && mc.light[1] == f(o, "patch_move_count_seg0_light") &&
     all(==(f(o, "patch_move_count_seg1_to_4_light_each")), mc.light[2:5]) && all(==(f(o, "patch_move_count_dark_each")), mc.dark)) ||
        error("CONTRACT: fast-light patch move counts != the generator ($(mc))")
    return true
end
# old: the parsed S96-0b mem-s4 species; everything but species_id / spec_version / mapping_spec_hash must equal it.
function check_fl_species_fields(t::AbstractDict, old::AbstractDict; mapping_sha::String = SHA_MAPPING_FL)
    (get(t, "species_id", "") == SPECIES_ID_FL && get(t, "spec_version", "") == "0.5.2" &&
     get(t, "mapping_spec_hash", "") == mapping_sha && mapping_sha == SHA_MAPPING_FL &&
     get(t, "phenomenal_claim", "") == "not_certified") || error("CONTRACT: fast-light species header")
    Set(keys(t)) == Set(keys(old)) || error("CONTRACT: fast-light species keys $(sort(collect(keys(t))))")
    for k in keys(old)
        k in ("species_id", "spec_version", "mapping_spec_hash") && continue
        t[k] == old[k] || error("CONTRACT: fast-light species $k != the S96-0b mem-s4 species")
    end
    return true
end
# refs / new_refs (tests only) replace the 18 unchanged and the 2 new (path, sha256) pairs; occ / species (tests only) replace the
# parsed new contracts. Then the S96-0c check (17 + S96-0b 14 + 2, contract fields).
function verify_contracts_s96d!(; refs = UNCHANGED_18, new_refs = NEW_CONTRACTS_2_FL, occ = nothing, species = nothing)
    length(refs) == 18 || error("CONTRACT: $(length(refs)) unchanged refs, expected 18")
    length(new_refs) == 2 || error("CONTRACT: $(length(new_refs)) new contract refs, expected 2")
    for (p, h) in (refs..., new_refs...)
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, B.LAB))) != $h")
    end
    KC.verify_contracts_s96c!()
    check_fl_mapping_fields(occ === nothing ? TOML.parsefile(PATH_MAPPING_FL) : occ, TOML.parsefile(B.PATH_MAPPING_OCC))
    check_fl_species_fields(species === nothing ? TOML.parsefile(PATH_SPECIES_FL) : species, TOML.parsefile(B.PATH_SPECIES_MEM);
                            mapping_sha = sha_file(PATH_MAPPING_FL))
    return true
end
# The 23 S96-0c existing freezes + freeze-s96-0c-gs-precheck.txt: 24 files, 71 entries (read_fn: tests only).
verify_existing_freezes_s96d!(; files = EXISTING_FREEZES_24, read_fn = f -> read(joinpath(B.EXP, f), String),
                              n_files = N_EXISTING_FREEZE_FILES_S96D, n_entries = N_EXISTING_FREEZE_ENTRIES_S96D) =
    KC.verify_existing_freezes_s96c!(; files = files, read_fn = read_fn, n_files = n_files, n_entries = n_entries)

# ================================================================ P22-OCCLUDE-FASTLIGHT (§1 P1; f1)
seg_patch_dirs_s96d(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR_D)::NTuple{5,Int} =
    B.seg_patch_dirs_s96b(seed, g; tag = tag)
@inline patch_moves_at_fl(s::Integer)::Bool = s >= 1 && (light_at(s) == 1 ? s % T_MOVE_LIGHT == 0 : s % T_MOVE_DARK == 0)
# centers[s + 1] at step s after its step-head move: INIT_OFFSET_P22 along d_0, then 1 cell along d[div(s, 200) + 1] when s >= 1 and
# (light(s) == 1 ? s % 2 == 0 : s % 10 == 0) (179 moves; the boundary heads 200, 400, 600, 800 are light and move along the new d_k).
function patch_centers_p22_occ_fastlight(dirs::NTuple{5,Int})::Vector{NTuple{2,Int}}
    (all(d -> 1 <= d <= 4, dirs) && all(dirs[k+1] != dirs[k] for k in 1:B.N_SEG-1)) || error("PATCH: segment directions $dirs")
    dx0, dy0 = SC.DIRS[dirs[1]]
    px = mod(12 + B.C3.INIT_OFFSET_P22 * dx0, SC.WW); py = mod(12 + B.C3.INIT_OFFSET_P22 * dy0, SC.HH)
    cs = Vector{NTuple{2,Int}}(undef, SC.T_GEN); cs[1] = (px, py); moves = 0
    for s in 1:SC.T_GEN-1
        if patch_moves_at_fl(s)
            dx, dy = SC.DIRS[dirs[div(s, B.T_SEG_L) + 1]]
            px = mod(px + dx, SC.WW); py = mod(py + dy, SC.HH); moves += 1
        end
        cs[s+1] = (px, py)
    end
    moves == N_MOVES_FL || error("PATCH: $moves moves, expected $N_MOVES_FL")
    return cs
end
function make_env_p22_occ_fastlight(seed::Integer, g::Integer; tag::AbstractString = TAG_PATCH_DIR_D)::OccEnv
    d = seg_patch_dirs_s96d(seed, g; tag = tag); cs = patch_centers_p22_occ_fastlight(d)
    return OccEnv(SC.Env(Int(seed), Int(g), (d[1], d[2], d[3], d[4]), cs, [SC.patch_sites(c) for c in cs]), d)
end
make_donor_env_p22_s96d(seed::Integer, g::Integer) = make_env_p22_occ_fastlight(seed, g; tag = TAG_DONOR_DIR_D)
make_env_p22_fastlight_unmasked(seed::Integer, g::Integer)::SC.Env = B.base_env(make_env_p22_occ_fastlight(seed, g))

# ================================================================ self-yoked memory, the donor, the mutation under "S96-0d:*"
yoked_mem_k_s96d(seed::Integer, g::Integer, slot::Integer) = Int(SC.derive_u32(TAG_YOKED_K_D, seed, g, slot) % 4) + 1
function shifted_h_self_s96d(h_rec::Vector{HState}, seed::Integer, g::Integer, slot::Integer)
    length(h_rec) == SC.T_GEN || error("YOKED-MEM: h_rec has $(length(h_rec)) entries")
    k = yoked_mem_k_s96d(seed, g, slot)
    src = s -> B.yoked_mem_src_idx(s, k)
    B.verify_yoked_mem_phase(src, light_at)
    return HState[h_rec[src(s)+1] for s in 0:SC.T_GEN-1]
end
function build_self_mem_donor_s96d(seed::Integer, g::Integer, W::Lin90, n_cost::Int; buf::Union{Nothing,SC.SimBuf} = nothing)
    env = make_donor_env_p22_s96d(seed, g)
    r = buf === nothing ? B.run_p22_mem_deepcopy_ref(env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true) :
                          B.run_p22_mem_episode!(buf, env, "SELF_MEM_DONOR", W, n_cost, :live, :live; donor = true)
    (r.ep.steps == SC.T_GEN && length(r.h_in) == SC.T_GEN) || error("DONOR: $(length(r.h_in)) heads")
    return (h_rec = r.h_in, restarts = r.restarts, res = r)
end
# mutate_lin90_s96b's algorithm under the S96-0d:mut_* tags.
function mutate_lin90_s96d(W::Lin90, seed, g, slot, emit_seq; force_act::Bool = false, force_mem::Bool = false)
    B.validate_lin90(W)
    act = force_act || (SC.derive_u32("S96-0d:mut_act_gate", seed, g, slot, emit_seq) >> B.P_MUT_SHIFT) == 0
    mem = force_mem || (SC.derive_u32("S96-0d:mut_mem_gate", seed, g, slot, emit_seq) >> B.P_MUT_SHIFT) == 0
    (act || mem) || return (W, (act = false, o = 0, mem = false, r = 0))
    v = collect(W); o = 0; r = 0
    if act
        o, _ = B.S952Core.draw_row_from(att -> SC.derive_u32("S96-0d:mut_act_row", seed, g, slot, emit_seq, att))
        B.ih_row!(v, W, o, "S96-0d:mut_act_val", seed, g, slot, emit_seq)
    end
    if mem
        r = 6 + Int(SC.derive_u32("S96-0d:mut_mem_row", seed, g, slot, emit_seq) % UInt32(4))
        B.ih_row!(v, W, r, "S96-0d:mut_mem_val", seed, g, slot, emit_seq)
    end
    child = Tuple(v)::Lin90
    B.validate_lin90(child)
    for rr in 1:B.N_ROWS, j in 1:B.N_COLS
        (rr == o || rr == r) || child[lin90_idx(rr, j)] == W[lin90_idx(rr, j)] || error("MUTATE: unselected row $rr changed")
    end
    return (child, (act = act, o = o, mem = mem, r = r))
end

# ================================================================ the new descriptive diagnostics (§1 P3; f2, f3, f4)
function fastlight_diag(r::MemResult, e::OccEnv)
    n = r.ep.steps; cs = e.env.centers
    mv = [s >= 1 && cs[s+1] != cs[s] for s in 0:SC.T_GEN-1]
    step_vec(s) = (d = cs[s+1] .- cs[s]; (mod(d[1] + 1, SC.WW) - 1, mod(d[2] + 1, SC.HH) - 1))
    cx = 0; cy = 0; run = 0; maxrun = 0; prev = (0, 0)
    cum = NTuple{2,Int}[]
    for s in 1:SC.T_GEN-1
        if mv[s+1]
            v = step_vec(s); abs(v[1]) + abs(v[2]) == 1 || error("DIAG: patch step $s moved $v")
            cx += v[1]; cy += v[2]; run = v == prev ? run + 1 : 1; prev = v; maxrun = max(maxrun, run)
        end
        (s + 1) % B.T_SEG_L == 0 && push!(cum, (cx, cy))
    end
    segs = Any[]
    for k in 1:B.N_SEG
        s0 = B.T_SEG_L * (k - 1); s_end = s0 + B.T_ON - 1; d_k = e.seg_dirs[k]
        nl = count(mv[s0+1:s0+B.T_ON]); nd = count(mv[s0+B.T_ON+1:s0+B.T_SEG_L])
        base = (k = k, d_k = d_k, light_patch_moves = nl, dark_patch_moves = nd, seg_patch_moves = nl + nd,
                cum_dx = cum[k][1], cum_dy = cum[k][2])
        if !(s_end < n)
            push!(segs, merge(base, (reached = false, one_sided_pos_count = nothing, one_sided_pos_frac = nothing,
                                     first_seen_rel = nothing, max_consec_one_sided = nothing, h_ge_256_rel = nothing,
                                     h_end_ge_768 = nothing)))
            continue
        end
        d_o = opp_dir(d_k)
        os(s) = r.vis_obs[s+1][d_k] == 1 && r.vis_obs[s+1][d_o] == 0
        c1 = count(os, s0:s_end)
        fs = findfirst(s -> r.vis_obs[s+1][d_k] == 1, s0:s_end)
        hg = findfirst(s -> r.h_cur[s+1][d_k] >= B.DIR_MATCH_MIN_H, s0:s_end)
        mc = 0; cur = 0
        for s in s0:s_end; cur = os(s) ? cur + 1 : 0; mc = max(mc, cur); end
        push!(segs, merge(base, (reached = true, one_sided_pos_count = c1, one_sided_pos_frac = c1 / B.T_ON,
                                 first_seen_rel = fs === nothing ? -1 : fs - 1, max_consec_one_sided = mc,
                                 h_ge_256_rel = hg === nothing ? -1 : hg - 1, h_end_ge_768 = r.h_cur[s_end+1][d_k] >= 768)))
    end
    dpm = count(s -> light_at(s) == 0 && s >= 1 && cs[s+1] != cs[s], 0:n-1)
    dcm = count(s -> light_at(s) == 0 && r.vel_cmd[s+1] != (0, 0), 0:n-1)
    return (segs = segs, n_reached = count(sg -> sg.reached, segs), n_h_end_ge_768 = count(sg -> sg.reached && sg.h_end_ge_768, segs),
            dark_patch_moves = dpm, dark_cmd_moves = dcm, dark_move_ratio = dpm == 0 ? 0.0 : dcm / dpm,
            total_patch_moves = count(mv), max_same_dir_run = maxrun)
end
function nomask_fastlight_net_par(r::MemResult, e::OccEnv)
    n = r.ep.steps; segs = Any[]
    for k in 1:B.N_SEG
        s0 = B.T_SEG_L * (k - 1); s_end = s0 + B.T_ON - 1; d_k = e.seg_dirs[k]
        if !(s_end < n)
            push!(segs, (k = k, d_k = d_k, reached = false, net_par = nothing)); continue
        end
        np = sum(r.vis_obs[s+1][d_k] - r.vis_obs[s+1][opp_dir(d_k)] for s in s0:s_end)
        push!(segs, (k = k, d_k = d_k, reached = true, net_par = np))
    end
    return (segs = segs, n_reached = count(sg -> sg.reached, segs), n_ge10 = count(sg -> sg.reached && sg.net_par >= 10, segs))
end
wzero_survival_info(r::MemResult) =
    (steps = r.ep.steps, spores = length(r.ep.spores), first_spore_step = isempty(r.ep.spores) ? -1 : r.ep.spores[1].step)

end # module
