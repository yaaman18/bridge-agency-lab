# S96-0 (Phase 3 entry: P2-2 conserved move x periodic vision occlusion P22-OCCLUDE x paid generic 4-bit memory CONT_LIN30_H4,
# n_cost = 8) core: the 14 + 2 contract check and the 21 existing freezes, the occlusion schedule light_at, the phase-preserving
# self-yoked memory map, the 90-weight organ Lin90 (REF_MEM, the fixed-dark and intero-dark memoryless baselines), the independent
# action / memory 1-row mutation, the in-place and deepcopy memory engines, the self-memory donor, and the history-swap probe E_mem'.
# Spec: discussion/notes/D-S96-0-PHASE3-MEMORY-ENTRY.md (r2.1) §2 P1..P5; contracts: port_mapping_contract_p22_occ.toml,
# species_aue_2d_p22_mem.toml; predictions: dev_predictions.toml.
# Physics, move and donors' environment: experiments/s95_3a_spatial_p22_evo/s95_3a_core.jl, included unchanged (sha256 checked).
#
# Interpretation points fixed here (to be reviewed before freeze-s96-0-dev.txt):
#   (m1) the memoryless baselines see only vis_obs: "dark" means vis_obs == (0,0,0,0), so an accidental all-zero vision in a light
#        step also triggers the fixed dark action (the same input table as REF_MEM, which does not read light either).
#   (m2) the self-memory donor records h_in (the state fed to the controller at each head, h_0 = 0, reset to 0 on a donor restart);
#        MEM_YOKED_SELF feeds h_yoked[s + 1] = h_rec[src_idx(s) + 1].
#   (m3) E_mem' replays, for each dark window (light(s0) == 0, light(s0 - 1) == 1 or s0 == 0) the receiver actually reached, the last
#        <= 40 light heads before s0 as (vis_obs, s_intero) from h = 0, then reads the command on the dark input (0,0,0,0, s_intero(s0)).
#        An axis is included iff its pure history bias (sum s_E - s_W, resp. sum s_S - s_N) is non-zero; dir = sign(bias * (y - y_swap)).
#   (m4) light_at is the contract formula; verify_light_schedule also compares it pointwise with the schedule rebuilt from the
#        contract's t_init_light / t_off / t_on (a cyclic 1-step shift keeps sum == 360 and is refused only by the pointwise check).
#   (m5) dark_move_intero_log: for each dark head s >= 1 at which the patch centre changed, (s, s_intero(s), the first k >= 0 with
#        s_intero(s + k) == 1, the first k after that with s_intero == 0 again); -1 when not reached before the dark window ends.

module S960Core

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s95_3a_spatial_p22_evo", "s95_3a_core.jl"))   # unchanged (sha256 checked below)
import .S953aCore
import .S953aCore: S953Core, C3, SC, S952Core, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, ctl_to_vel, P22Buf,
                   run_p22_episode!, run_p22_deepcopy_ref, make_env_p22
const A3 = S953aCore

export S953aCore, A3, S953Core, C3, SC, S952Core, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, ctl_to_vel, P22Buf,
       run_p22_episode!, run_p22_deepcopy_ref, make_env_p22,
       TAG, ORGAN_TYPE_MEM, ORGAN_TYPE_NOMEM, N_COST_MEM, N_COST_NOMEM, N_COST_NOCTL, H0, TAGS_S96, verify_contracts!,
       verify_existing_freezes!, light_at, light_from_contract, LIGHT_REF, verify_light_schedule, yoked_mem_k, yoked_mem_src_idx,
       verify_yoked_mem_phase, Lin90, lin90_idx, W90_ZERO, REF_MEM, validate_lin90, eval_lin90, embed_lin30, make_fixed_dark_nomem,
       make_intero_dark_nomem, FIXED_DARK_MODES, INTERO_DARK_DIRS, mutate_lin90_s96, donor_patch_dirs_s96, make_donor_env_p22_s96,
       MemResult, run_p22_mem_episode!, run_p22_mem_deepcopy_ref, build_self_mem_donor_s96, shifted_h_self, dark_move_intero_log,
       swap_x, swap_y, probe_mem_history_axes, probe_segments, probe_mem_run, aggregate_mem_probe

# ================================================================ constants (§2; == dev_predictions.toml)
const TAG = "S96-0"
const ORGAN_TYPE_MEM = "spatial_p22_cont_lin30_h4"
const ORGAN_TYPE_NOMEM = "spatial_p22_cont_lin30"
const SPECIES_ID_MEM = "AUE-2D-Spatial-P22-MoveConserved-MemH4"
const N_COST_MEM = 8
const N_COST_NOMEM = 6
const N_COST_NOCTL = 4
const H_BITS = 4
const N90 = 90
const N_ROWS = 9
const N_COLS = 10
const W_MAX90 = 1024
const T_INIT_LIGHT = 80
const T_OCC = 120
const T_OFF = 80
const T_ON = 40
const LIGHT_SUM = 360
const DARK_SUM = 640
const P_MUT_SHIFT = 30                     # mutate iff (u_gate >> 30) == 0: exactly 1/4 (action and memory gates alike)
const H0 = (0, 0, 0, 0)
const TAG_DONOR_DIR = "S96-0:donor_patch_dir"
const TAG_YOKED_K = "S96-0:yoked_k"
const TAGS_S96 = ("S96-0:donor_patch_dir", "S96-0:yoked_k", "S96-0:mut_act_gate", "S96-0:mut_act_row", "S96-0:mut_act_val",
                  "S96-0:mut_mem_gate", "S96-0:mut_mem_row", "S96-0:mut_mem_val", "S96-0:pick", "S96-0:reeval_pick")
N_COST_NOMEM == A3.N_COST_CONT && N_COST_NOCTL == A3.N_COST_NOCTL && N_COST_MEM == C3.N_COST_PLAST ||
    error("S96-0: n_cost constants differ from s95_3a_core.jl")
UInt64(2)^32 % 4 == 0 || error("S96-0: U4 not exact")

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
const EXP = joinpath(LAB, "experiments")
const SHA_S95_3A_CORE = "8fff35c3752bfdd80bc6720a45adc68408af96b8bb34651a5c98824f0961f8be"
const SHA_MAPPING_OCC = "28f09b68666a4be3539d727d9a044da104d8d15847f031d25821eefd6aabb7ae"
const SHA_SPECIES_MEM = "740cba562217bd7d2513e8e8e842767b0cc899c15d9191ba19f5d6b98fa9c5b5"
const PATH_S95_3A_CORE = joinpath(EXP, "s95_3a_spatial_p22_evo", "s95_3a_core.jl")
const PATH_MAPPING_OCC = joinpath(@__DIR__, "port_mapping_contract_p22_occ.toml")
const PATH_SPECIES_MEM = joinpath(@__DIR__, "species_aue_2d_p22_mem.toml")
# The 14 unchanged files (the 13 of s95_3a_core.jl and s95_3a_core.jl itself) and the 2 new S96-0 contracts.
const UNCHANGED_14 = (A3.UNCHANGED_13..., (PATH_S95_3A_CORE, SHA_S95_3A_CORE))
const NEW_CONTRACTS_2 = ((PATH_MAPPING_OCC, SHA_MAPPING_OCC), (PATH_SPECIES_MEM, SHA_SPECIES_MEM))
const EXISTING_FREEZES = [A3.EXISTING_FREEZES..., "freeze-s95-3a-dev.txt", "freeze-s95-3a.txt", "freeze-s95-3b.txt"]
const N_EXISTING_FREEZE_FILES = 21
const N_EXISTING_FREEZE_ENTRIES = 55

# ================================================================ the startup checks (§2 P5)
sha_file(p) = bytes2hex(open(sha256, p))
const STEP_HEAD_ORDER = ["compute_raw_vision_from_world_A", "apply_light_mask_to_vis_only_keep_s_intero_live",
                         "assemble_10d_input_vis_obs_s_intero_bias1_h_prev", "eval_ctl_1_to_5_and_h_next", "matter_step_NOCTL",
                         "move_main_comp_conserved_2400bit", "kc_upkeep_paid", "try_spore_2400bit"]
function check_occ_mapping_fields(t::AbstractDict, old::AbstractDict)
    f(sec, k) = (haskey(t, sec) && haskey(t[sec], k)) ? t[sec][k] : error("CONTRACT: occ mapping [$sec] $k missing")
    (get(t, "schema", "") == "aue_2d_port_mapping_p22_occ_v1" && get(t, "species_id", "") == SPECIES_ID_MEM &&
     get(t, "derived_from_mapping", "") == "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml" &&
     get(t, "derived_from_mapping_sha256", "") == C3.SHA_MAPPING_P22 && get(t, "phenomenal_claim", "") == "not_certified" &&
     get(t, "read_timing", "") == "step_head_before_matter_step") || error("CONTRACT: occ mapping header")
    for sec in ("inputs", "outputs", "ctl_mapping_p22")
        t[sec] == old[sec] || error("CONTRACT: occ mapping [$sec] != the P22 mapping")
    end
    f("ctl_mapping_p22", "settlement_precision_bits") == 2400 && f("ctl_mapping_p22", "matter_step_ctl") == "SC.NOCTL" &&
        f("ctl_mapping_p22", "move_cost_cell_per_l1_num") == C3.MOVE_COST_NUM &&
        f("ctl_mapping_p22", "move_cost_cell_per_l1_den") == C3.MOVE_COST_DEN || error("CONTRACT: occ mapping [ctl_mapping_p22]")
    o = "occlusion_schedule"
    (f(o, "mode") == "deterministic_periodic_vision_mask" && f(o, "t_gen") == SC.T_GEN && f(o, "t_init_light") == T_INIT_LIGHT &&
     f(o, "t_occ") == T_OCC && f(o, "t_off") == T_OFF && f(o, "t_on") == T_ON && f(o, "t_off") + f(o, "t_on") == f(o, "t_occ") &&
     f(o, "light_sum_1000") == LIGHT_SUM && f(o, "dark_sum_1000") == DARK_SUM &&
     f(o, "light_formula") == "s < 80 ? 1 : (((s - 80) % 120) < 80 ? 0 : 1)" &&
     f(o, "masked_inputs") == ["s_E", "s_W", "s_S", "s_N"] && f(o, "unmasked_inputs") == ["s_intero"] && f(o, "masked_value") == 0 &&
     f(o, "step_head_order") == STEP_HEAD_ORDER) || error("CONTRACT: occ mapping [occlusion_schedule]")
    sum(light_from_contract(t)) == f(o, "light_sum_1000") || error("CONTRACT: light_sum_1000 != the rebuilt schedule")
    sum(light_at(s) for s in 0:SC.T_GEN-1) == f(o, "light_sum_1000") || error("CONTRACT: light_sum_1000 != sum(light_at)")
    h = "internal_state_h4"
    (f(h, "h_bits") == H_BITS && f(h, "h_domain") == "binary_0_1" && f(h, "h_init") == collect(H0) && f(h, "n_params") == N90 &&
     f(h, "n_action_rows") == 5 && f(h, "n_state_rows") == 4 && f(h, "n_cols") == N_COLS &&
     f(h, "action_row_threshold") == "o in 1..4: z >= 0 ? 1 : 0; o == 5: z > 0 ? 1 : 0" &&
     f(h, "state_row_threshold") == "r in 6..9: z > 0 ? 1 : 0" && f(h, "n_cost_mem") == N_COST_MEM &&
     f(h, "n_cost_nomem") == N_COST_NOMEM && f(h, "n_cost_noctl") == N_COST_NOCTL) || error("CONTRACT: occ mapping [internal_state_h4]")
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
# Every "<sha256>  <path>" line of the 21 existing freeze files, checked against the file it names (read_fn: tests only).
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

# ================================================================ the occlusion schedule (§2 P1; m4)
function light_at(s::Integer)::Int
    0 <= s < SC.T_GEN || error("LIGHT: step $s outside 0..$(SC.T_GEN - 1)")
    return s < 80 ? 1 : (((s - 80) % 120) < 80 ? 0 : 1)
end
# The schedule rebuilt from the contract's phase lengths (not from the formula): t_init_light ones, then [t_off zeros, t_on ones]...
function light_from_contract(t::AbstractDict)::Vector{Int}
    o = t["occlusion_schedule"]; n = o["t_gen"]
    v = fill(1, o["t_init_light"])
    while length(v) < n; append!(v, fill(0, o["t_off"])); append!(v, fill(1, o["t_on"])); end
    return v[1:n]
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

# ================================================================ the phase-preserving self-yoked memory map (§2 P3 M3)
yoked_mem_k(seed::Integer, g::Integer, slot::Integer) = 2 + Int(SC.derive_u32(TAG_YOKED_K, seed, g, slot) % 4)
function yoked_mem_src_idx(s::Integer, k::Integer)::Int
    0 <= s < SC.T_GEN || error("YOKED-MEM: step $s")
    s < 80 && return Int(s)
    s < 920 && return 80 + ((s - 80 + 120 * k) % 840)
    return 80 + 120 * ((k + 1) % 7) + (s - 920)
end
function verify_yoked_mem_phase(src_fn, light_fn = light_at)
    for s in 0:SC.T_GEN-1
        j = src_fn(s)
        0 <= j < SC.T_GEN || error("YOKED-MEM: src_idx($s) = $j outside 0..999")
        light_fn(j) === light_fn(s) || error("YOKED-MEM: light(src_idx($s) = $j) != light($s)")
    end
    return true
end

# ================================================================ the generic 4-bit paid memory organ CONT_LIN30_H4 (§2 P2)
const Lin90 = NTuple{90,Int16}
function lin90_idx(r::Integer, j::Integer)::Int
    (1 <= r <= N_ROWS && 1 <= j <= N_COLS) || error("LIN90: index ($r, $j)")
    return (r - 1) * N_COLS + j
end
const W90_ZERO = ntuple(_ -> Int16(0), N90)::Lin90
mk90(f) = (v = zeros(Int16, N90); f(v); Tuple(v)::Lin90)
# REF_MEM (r2.1 §2 P2): memory rows r = 5 + d: +512 own vision, -128 other vision, +128 own state, -64 bias; action rows o = d:
# +640 own vision, -128 other vision, +128 intero, -192 bias, +128 own state; the brake row 0.
const REF_MEM = mk90(v -> for d in 1:4
    for j in 1:4; v[lin90_idx(5 + d, j)] = j == d ? 512 : -128; v[lin90_idx(d, j)] = j == d ? 640 : -128; end
    v[lin90_idx(5 + d, 6 + d)] = 128; v[lin90_idx(5 + d, 6)] = -64
    v[lin90_idx(d, 5)] = 128; v[lin90_idx(d, 6)] = -192; v[lin90_idx(d, 6 + d)] = 128
end)
function validate_lin90(W::Lin90)
    for k in 1:N90; -W_MAX90 <= W[k] <= W_MAX90 || error("LIN90: W[$k] = $(W[k]) outside [-1024, 1024]"); end
    return true
end
validate_lin90(W) = error("LIN90: expected NTuple{90,Int16}, got $(typeof(W))")
# x = (inp..., 1, h...); ctl_1..4 = Int(z >= 0), ctl_5 = Int(z > 0), h_next_r = Int(z_{5+r} > 0); exact Int64.
function eval_lin90(W::Lin90, inp::NTuple{5,Int}, h::NTuple{4,Int})
    for k in 1:5; (inp[k] == 0 || inp[k] == 1) || error("LIN90: input $k = $(inp[k]) not in {0, 1}"); end
    for k in 1:4; (h[k] == 0 || h[k] == 1) || error("LIN90: state $k = $(h[k]) not in {0, 1}"); end
    x = (inp[1], inp[2], inp[3], inp[4], inp[5], 1, h[1], h[2], h[3], h[4])
    z = ntuple(r -> begin
                   acc = Int64(0)
                   for j in 1:N_COLS; acc += Int64(W[(r - 1) * N_COLS + j]) * Int64(x[j]); end
                   acc
               end, N_ROWS)
    ctl = (Int(z[1] >= 0), Int(z[2] >= 0), Int(z[3] >= 0), Int(z[4] >= 0), Int(z[5] > 0))
    return (ctl, (Int(z[6] > 0), Int(z[7] > 0), Int(z[8] > 0), Int(z[9] > 0)))
end
# A Lin30 as a Lin90: rows 1..5, columns 1..6 copied, memory columns and rows 0 (the memoryless organ on the memory engine).
embed_lin30(W::Lin30)::Lin90 = mk90(v -> for o in 1:5, j in 1:6; v[lin90_idx(o, j)] = W[lin_idx(o, j)]; end)
const FIXED_DARK_MODES = (:idle, :brake, :E, :W, :S, :N)
const INTERO_DARK_DIRS = (:E, :W, :S, :N)
dir_index(d::Symbol) = d === :E ? 1 : d === :W ? 2 : d === :S ? 3 : d === :N ? 4 : error("LIN90: direction $d")
# vis_obs != 0: the commands of W_REF_TRACK_P22; vis_obs == 0 (m1): the fixed action (idle (0,0), brake ctl_5, or ctl_d); h rows 0.
function make_fixed_dark_nomem(mode::Symbol)::Lin90
    mode in FIXED_DARK_MODES || error("LIN90: fixed dark mode $mode")
    W = collect(embed_lin30(W_REF_TRACK_P22))
    if mode === :brake
        for j in 1:4; W[lin90_idx(5, j)] = -128; end
        W[lin90_idx(5, 6)] = 64
    elseif mode !== :idle
        d = dir_index(mode)
        for j in 1:4; W[lin90_idx(d, j)] = j == d ? 512 : -128; end
        W[lin90_idx(d, 6)] = 0
    end
    return Tuple(W)::Lin90
end
# vis_obs != 0: W_REF_TRACK_P22; vis_obs == 0 and s_intero == 1: ctl_d; vis_obs == 0 and s_intero == 0: idle (descriptive only).
function make_intero_dark_nomem(dir::Symbol)::Lin90
    d = dir_index(dir)
    W = collect(embed_lin30(W_REF_TRACK_P22))
    for j in 1:4; W[lin90_idx(d, j)] = j == d ? 512 : -128; end
    W[lin90_idx(d, 5)] = 128; W[lin90_idx(d, 6)] = -128
    return Tuple(W)::Lin90
end

# ================================================================ the independent action / memory 1-row mutation (§2 P2)
# Returns (W_child, (act = mutated, o = action row or 0, mem = mutated, r = memory row 6..9 or 0)). The action draw is
# S952Core's (row by U5 rejection, 10 x Irwin-Hall IH_K = 4 of U33 - 16) under the S96-0:mut_act_* tags; the memory row is
# 6 + (u % 4) (2^32 % 4 == 0, exact) under S96-0:mut_mem_row, its values the same Irwin-Hall under S96-0:mut_mem_val.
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
function mutate_lin90_s96(W::Lin90, seed, g, slot, emit_seq; force_act::Bool = false, force_mem::Bool = false)
    validate_lin90(W)
    act = force_act || (SC.derive_u32("S96-0:mut_act_gate", seed, g, slot, emit_seq) >> P_MUT_SHIFT) == 0
    mem = force_mem || (SC.derive_u32("S96-0:mut_mem_gate", seed, g, slot, emit_seq) >> P_MUT_SHIFT) == 0
    (act || mem) || return (W, (act = false, o = 0, mem = false, r = 0))
    v = collect(W); o = 0; r = 0
    if act
        o, _ = S952Core.draw_row_from(att -> SC.derive_u32("S96-0:mut_act_row", seed, g, slot, emit_seq, att))
        ih_row!(v, W, o, "S96-0:mut_act_val", seed, g, slot, emit_seq)
    end
    if mem
        r = 6 + Int(SC.derive_u32("S96-0:mut_mem_row", seed, g, slot, emit_seq) % UInt32(4))
        ih_row!(v, W, r, "S96-0:mut_mem_val", seed, g, slot, emit_seq)
    end
    child = Tuple(v)::Lin90
    validate_lin90(child)
    for rr in 1:N_ROWS, j in 1:N_COLS
        (rr == o || rr == r) || child[lin90_idx(rr, j)] == W[lin90_idx(rr, j)] || error("MUTATE: unselected row $rr changed")
    end
    return (child, (act = act, o = o, mem = mem, r = r))
end

# ================================================================ the self-contained donor environment (tag S96-0:donor_patch_dir)
function donor_patch_dirs_s96(seed::Integer, g::Integer)::NTuple{4,Int}
    d = zeros(Int, 4)
    d[1] = Int(SC.derive_u32(TAG_DONOR_DIR, seed, g, 0) % 4) + 1
    for k in 1:3
        rest = [x for x in 1:4 if x != d[k]]
        d[k+1] = rest[Int(SC.derive_u32(TAG_DONOR_DIR, seed, g, k) % 3) + 1]
    end
    return (d[1], d[2], d[3], d[4])
end
function make_donor_env_p22_s96(seed::Integer, g::Integer)
    dirs = donor_patch_dirs_s96(seed, g); cs = C3.patch_centers_p22(dirs)
    return SC.Env(Int(seed), Int(g), dirs, cs, [SC.patch_sites(c) for c in cs])
end

# ================================================================ engines (§2 P1 step-head order of the occ contract)
struct MemResult
    ep::SC.EpResult
    ms::C3.MoveStats
    vel_cmd::Vector{NTuple{2,Int}}
    vis_obs::Vector{NTuple{4,Int}}       # vision fed to the controller (after the mask / :off)
    intero::Vector{Int}                  # s_intero fed (never masked)
    h_in::Vector{NTuple{4,Int}}          # state fed at the head (h_{t-1}; reset -> 0; yoked -> h_yoked[s + 1])
    h_cur::Vector{NTuple{4,Int}}         # h_next computed at the head
    ctl::Vector{NTuple{5,Int}}
    restarts::Int
end
const VISION_MODES = (:live, :off)
const MEM_MODES = (:live, :reset, :yoked)
function check_args_mem(W, n_cost, vision_mode, mem_mode, h_yoked, donor)
    validate_lin90(W); S952Core.check_cost(n_cost)
    vision_mode in VISION_MODES || error("ENGINE: vision_mode $vision_mode")
    mem_mode in MEM_MODES || error("ENGINE: mem_mode $mem_mode")
    (mem_mode === :yoked) == (h_yoked !== nothing) || error("ENGINE: h_yoked iff mem_mode === :yoked")
    if h_yoked !== nothing
        (h_yoked isa Vector{NTuple{4,Int}} && length(h_yoked) == SC.T_GEN) || error("ENGINE: h_yoked must be 1000 NTuple{4,Int}")
        all(h -> all(b -> b == 0 || b == 1, h), h_yoked) || error("ENGINE: h_yoked entries not binary")
    end
    donor && mem_mode !== :live && error("ENGINE: donor only with mem_mode :live")
    return true
end
@inline masked_vis(vision_mode, occluded, lt, raw) = (vision_mode === :off || (occluded && lt == 0)) ? H0 : raw
@inline pick_h(mem_mode, h_yoked, h_cur, s) = mem_mode === :reset ? H0 : mem_mode === :yoked ? h_yoked[s+1] : h_cur

function run_p22_mem_episode!(buf::SC.SimBuf, env::SC.Env, name::String, W::Lin90, n_cost::Int, vision_mode::Symbol,
                              mem_mode::Symbol; occluded::Bool = true, h_yoked = nothing, donor::Bool = false,
                              force_init_body_fn = nothing, obs = nothing)
    check_args_mem(W, n_cost, vision_mode, mem_mode, h_yoked, donor)
    buf.w.p.EROSION == C3.EROSION_P22 || error("ENGINE: the buffer World is not a P22 World (use P22Buf())")
    w = SC.reset_world!(buf, env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = C3.MoveStats(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    vel_cmd = NTuple{2,Int}[]; vis_obs = NTuple{4,Int}[]; intero = Int[]; h_in_rec = NTuple{4,Int}[]; h_rec = NTuple{4,Int}[]
    ctl_rec = NTuple{5,Int}[]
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
        vo = masked_vis(vision_mode, occluded, light_at(s), raw)
        si = SC.intero(w)
        inp = (vo[1], vo[2], vo[3], vo[4], si)
        hi = pick_h(mem_mode, h_yoked, h_cur, s)
        c, hn = eval_lin90(W, inp, hi)
        h_cur = hn
        S952Core.check_head(inp, c)
        vc = ctl_to_vel(c)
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
    return MemResult(ep, ms, vel_cmd, vis_obs, intero, h_in_rec, h_rec, ctl_rec, restarts)
end

# The reference: a fresh deepcopy of the World every step, the body by findall, ref_* vision / intero / kc / spore, the move by
# ref_move, the light from the contract-rebuilt LIGHT_REF, and the organ as a 9 x 10 matrix product.
function eval_lin90_ref(W::Lin90, inp::NTuple{5,Int}, h::NTuple{4,Int})
    M = permutedims(reshape(Int64.(collect(W)), N_COLS, N_ROWS))           # M[r, j] == W[(r - 1) * 10 + j]
    z = M * Int64[inp..., 1, h...]
    return (Tuple(Int(r <= 4 ? z[r] >= 0 : z[r] > 0) for r in 1:5)::NTuple{5,Int}, Tuple(Int(z[r] > 0) for r in 6:9)::NTuple{4,Int})
end
function run_p22_mem_deepcopy_ref(env::SC.Env, name::String, W::Lin90, n_cost::Int, vision_mode::Symbol, mem_mode::Symbol;
                                  occluded::Bool = true, h_yoked = nothing, donor::Bool = false, force_init_body_fn = nothing,
                                  obs = nothing)
    check_args_mem(W, n_cost, vision_mode, mem_mode, h_yoked, donor)
    w = C3.ref_fresh_p22(env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = C3.MoveStats(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    vel_cmd = NTuple{2,Int}[]; vis_obs = NTuple{4,Int}[]; intero = Int[]; h_in_rec = NTuple{4,Int}[]; h_rec = NTuple{4,Int}[]
    ctl_rec = NTuple{5,Int}[]
    steps = 0; hc = [0, 0, 0, 0]
    for s in 0:SC.T_GEN-1
        body = findall(!=(0x00), w.C)
        if isempty(body)
            donor || break
            w = C3.ref_fresh_p22(env.dirs[1]); total0 = SC.total(w); exported = 0.0; restarts += 1; hc = [0, 0, 0, 0]
            body = findall(!=(0x00), w.C)
        end
        cx, cy = SC.ref_centroid(w, body)
        raw = SC.ref_vision(w, cx, cy)
        push!(vis_rec, raw)
        dark = occluded && LIGHT_REF[s+1] == 0
        vo = (vision_mode === :off || dark) ? (0, 0, 0, 0) : raw
        si = SC.ref_intero(w, body)
        inp = (vo[1], vo[2], vo[3], vo[4], si)
        hi = mem_mode === :reset ? (0, 0, 0, 0) : mem_mode === :yoked ? h_yoked[s+1] : (hc[1], hc[2], hc[3], hc[4])
        c, hn = eval_lin90_ref(W, inp, hi)
        hc = collect(hn)
        S952Core.check_head(inp, c)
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
    return MemResult(ep, ms, vel_cmd, vis_obs, intero, h_in_rec, h_rec, ctl_rec, restarts)
end
run_p22_mem_deepcopy_ref(::SC.SimBuf, env::SC.Env, args...; kw...) = run_p22_mem_deepcopy_ref(env, args...; kw...)

# ================================================================ the self-memory donor and MEM_YOKED_SELF (§2 P3 M3; m2)
function build_self_mem_donor_s96(seed::Integer, g::Integer, W::Lin90, n_cost::Int; occluded::Bool = true,
                                  buf::Union{Nothing,SC.SimBuf} = nothing)
    env = make_donor_env_p22_s96(seed, g)
    r = buf === nothing ? run_p22_mem_deepcopy_ref(env, "SELF_MEM_DONOR", W, n_cost, :live, :live; occluded = occluded, donor = true) :
                          run_p22_mem_episode!(buf, env, "SELF_MEM_DONOR", W, n_cost, :live, :live; occluded = occluded, donor = true)
    (r.ep.steps == SC.T_GEN && length(r.h_in) == SC.T_GEN) || error("DONOR: $(length(r.h_in)) heads")
    return (h_rec = r.h_in, restarts = r.restarts, res = r)
end
function shifted_h_self(h_rec::Vector{NTuple{4,Int}}, seed::Integer, g::Integer, slot::Integer)
    length(h_rec) == SC.T_GEN || error("YOKED-MEM: h_rec has $(length(h_rec)) entries")
    k = yoked_mem_k(seed, g, slot)
    src = s -> yoked_mem_src_idx(s, k)
    verify_yoked_mem_phase(src, light_at)
    return NTuple{4,Int}[h_rec[src(s)+1] for s in 0:SC.T_GEN-1]
end

# ================================================================ descriptive: s_intero after dark-window patch moves (m5)
function dark_move_intero_log(r::MemResult, env::SC.Env)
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

# ================================================================ the history-swap probe E_mem' (§2 P3.2; m3)
swap_x(v::NTuple{4,Int}) = (v[2], v[1], v[3], v[4])
swap_y(v::NTuple{4,Int}) = (v[1], v[2], v[4], v[3])
function replay_h(W::Lin90, hist, mem_mode::Symbol)
    h = H0
    for (v, si) in hist
        _, h = eval_lin90(W, (v[1], v[2], v[3], v[4], si), mem_mode === :reset ? H0 : h)
    end
    return h
end
dark_vel(W::Lin90, h, si, mem_mode::Symbol) = ctl_to_vel(eval_lin90(W, (0, 0, 0, 0, si), mem_mode === :reset ? H0 : h)[1])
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
