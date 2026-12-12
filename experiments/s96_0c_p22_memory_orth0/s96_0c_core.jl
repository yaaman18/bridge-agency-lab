# S96-0c (Phase 3 entry, minimal revision after S96-0b GS_PRECHECK_FAIL: the state rows of the closed-form reference read only
# their own axis) core: s96_0b_core.jl included unchanged (sha256 checked; every "S96-0b:*" tag reused as is), the 17 unchanged
# files and the 23 existing freezes (67 entries), REF_MEM_S4_ORTH0 (40 non-zero weights), the per-step antisymmetry assertion,
# the extended light / dark diagnostics and the descriptive failure taxonomy (a)..(d).
# Spec: discussion/notes/D-S96-0c-ORTH0-REFMEM.md (r1.1) §1 P1..P4; predictions: gs_precheck_predictions.toml, dev_predictions.toml.
#
# Interpretation points fixed here (to be reviewed before freeze-s96-0c-gs-precheck.txt):
#   (o1) orth0_ext_diag reads the light heads s = 200 seg .. 200 seg + 39 of a segment only when its light end s_end = 200 seg + 39
#        was reached (s_end < steps); vis_obs is the vision fed to the controller (light heads: the raw vision). h_end is h_next at
#        s_end (h_cur[s_end + 1]), the same state as the S96-0b light_end_h.
#   (o2) the dark command breakdown counts every reached dark head (light_at(s) == 0, s < steps) against d_k = seg_dir_at(e, s):
#        diag (|vx| + |vy| == 2), par_pos (== DIRS[d_k]), par_neg (== DIRS[opp(d_k)]), perp_only (|vx| + |vy| == 1, neither),
#        zero ((0, 0)); the five classes partition the dark heads (asserted).
#   (o3) classify_failure_taxonomy is descriptive only (D-S96-0c §1 P3): it enters no gate.

module S960cCore

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s96_0b_p22_memory_long", "s96_0b_core.jl"))   # unchanged (sha256 checked below)
using .S960bCore
import .S960bCore: SC, H0, HState, Lin90, lin90_idx, MemResult, OccEnv, light_at, seg_dir_at, dir_match_h
const B = S960bCore

for n in names(S960bCore)
    n === :S960bCore || @eval export $n
end
export S960bCore, B, TAG_EXPERIMENT, REF_POLICY, SHA_S96_0B_CORE, PATH_S96_0B_CORE, UNCHANGED_17, verify_contracts_s96c!,
       EXISTING_FREEZES_23, N_EXISTING_FREEZE_FILES_S96C, N_EXISTING_FREEZE_ENTRIES_S96C, verify_existing_freezes_s96c!, opp_dir,
       perp_dirs, REF_MEM_S4_ORTH0, is_antisym_h, assert_antisym_trajectory!, orth0_ext_diag, classify_failure_taxonomy,
       TAXONOMY_CLASSES

# ================================================================ constants (§1 P1; == gs_precheck_predictions.toml, dev_predictions.toml)
const TAG_EXPERIMENT = "S96-0c"
const REF_POLICY = "REF_MEM_S4_ORTH0"
const DIR_MATCH_MIN_H = B.DIR_MATCH_MIN_H
const SHA_S96_0B_CORE = "9e3d09a3a3987fa689dd5500a07a31ab090b2879c6a12d9691d7af99b28104f6"
const PATH_S96_0B_CORE = joinpath(B.EXP, "s96_0b_p22_memory_long", "s96_0b_core.jl")
const UNCHANGED_17 = (B.UNCHANGED_14..., B.NEW_CONTRACTS_2..., (PATH_S96_0B_CORE, SHA_S96_0B_CORE))
const EXISTING_FREEZES_23 = [B.EXISTING_FREEZES..., "freeze-s96-0b-gs-precheck.txt"]
const N_EXISTING_FREEZE_FILES_S96C = 23
const N_EXISTING_FREEZE_ENTRIES_S96C = 67

sha_file(p) = bytes2hex(open(sha256, p))
# refs (tests only) replaces the 17 unchanged (path, sha256) pairs; then the S96-0b contract check (14 + 2, contract fields).
function verify_contracts_s96c!(; refs = UNCHANGED_17)
    length(refs) == 17 || error("CONTRACT: $(length(refs)) unchanged refs, expected 17")
    for (p, h) in refs
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, B.LAB))) != $h")
    end
    B.verify_contracts!()
    return true
end
# The 22 S96-0b existing freezes + freeze-s96-0b-gs-precheck.txt: 23 files, 67 entries (read_fn: tests only).
verify_existing_freezes_s96c!(; files = EXISTING_FREEZES_23, read_fn = f -> read(joinpath(B.EXP, f), String),
                              n_files = N_EXISTING_FREEZE_FILES_S96C, n_entries = N_EXISTING_FREEZE_ENTRIES_S96C) =
    B.verify_existing_freezes!(; files = files, read_fn = read_fn, n_files = n_files, n_entries = n_entries)

# ================================================================ REF_MEM_S4_ORTH0 (§1 P2)
# 1 = E, 2 = W, 3 = S, 4 = N.
opp_dir(d::Integer)::Int = d == 1 ? 2 : d == 2 ? 1 : d == 3 ? 4 : d == 4 ? 3 : error("DIR: $d")
perp_dirs(d::Integer)::NTuple{2,Int} = d in (1, 2) ? (3, 4) : d in (3, 4) ? (1, 2) : error("DIR: $d")
# State rows r = 5 + d: +128 own vision, -128 opposite vision, 0 the 2 orthogonal, +255 own state; action rows == REF_MEM_S4.
const REF_MEM_S4_ORTH0 = B.mk90(v -> for d in 1:4
    for j in 1:4; v[lin90_idx(d, j)] = j == d ? 1024 : -128; end
    v[lin90_idx(5 + d, d)] = 128; v[lin90_idx(5 + d, opp_dir(d))] = -128
    v[lin90_idx(5 + d, 6 + d)] = 255
    v[lin90_idx(d, 5)] = 192; v[lin90_idx(d, 6)] = -224; v[lin90_idx(d, 6 + d)] = 32
end)

# ================================================================ the antisymmetry assertion (§1 P2.1, P2.7)
is_antisym_h(h::HState) = (h[2] == -h[1] && h[4] == -h[3])
function assert_antisym_trajectory!(r::MemResult)
    for (nm, hs) in (("h_in", r.h_in), ("h_cur", r.h_cur))
        for (i, h) in enumerate(hs)
            is_antisym_h(h) || error("ANTISYM: $nm at step $(i - 1) = $h (h_W != -h_E or h_N != -h_S)")
        end
    end
    return true
end

# ================================================================ the extended diagnostics (§1 P2; o1, o2)
function orth0_ext_diag(r::MemResult, e::OccEnv; assert_orth_abs::Bool = true)
    n = r.ep.steps
    segs = Any[]
    for k in 1:B.N_SEG
        seg = k - 1; s0 = B.T_SEG_L * seg; s_end = s0 + B.T_ON - 1
        d_k = e.seg_dirs[k]
        if !(s_end < n)
            push!(segs, (k = k, reached = false, d_k = d_k, vis_par_pos = nothing, vis_par_neg = nothing, net_par = nothing,
                         net_perp = nothing, h_end = nothing, dir_match = nothing, orth_dual_ge_256 = nothing))
            continue
        end
        d_opp = opp_dir(d_k); (p1, p2) = perp_dirs(d_k)
        vpp = sum(r.vis_obs[s+1][d_k] for s in s0:s_end); vpn = sum(r.vis_obs[s+1][d_opp] for s in s0:s_end)
        npp = sum(r.vis_obs[s+1][p1] - r.vis_obs[s+1][p2] for s in s0:s_end)
        h_end = r.h_cur[s_end+1]
        assert_orth_abs && (abs(Int(h_end[p1])) == abs(Int(h_end[p2])) || error("ANTISYM: orth abs mismatch at seg $k"))
        od = h_end[d_k] >= DIR_MATCH_MIN_H && max(abs(Int(h_end[p1])), abs(Int(h_end[p2]))) >= DIR_MATCH_MIN_H
        push!(segs, (k = k, reached = true, d_k = d_k, vis_par_pos = vpp, vis_par_neg = vpn, net_par = vpp - vpn, net_perp = npp,
                     h_end = h_end, dir_match = dir_match_h(h_end, d_k), orth_dual_ge_256 = od))
    end
    nd = 0; diag = 0; ppos = 0; pneg = 0; perp = 0; zero = 0
    for s in 0:n-1
        light_at(s) == 0 || continue
        nd += 1
        d_k = seg_dir_at(e, s); v_pos = SC.DIRS[d_k]; v_neg = SC.DIRS[opp_dir(d_k)]; vc = r.vel_cmd[s+1]
        m = abs(vc[1]) + abs(vc[2])
        if m == 2; diag += 1
        elseif vc == v_pos; ppos += 1
        elseif vc == v_neg; pneg += 1
        elseif m == 1; perp += 1
        elseif vc == (0, 0); zero += 1
        end
    end
    diag + ppos + pneg + perp + zero == nd || error("DIAG: dark command classes $(diag + ppos + pneg + perp + zero) != dark heads $nd")
    rs = [sg for sg in segs if sg.reached]
    return (segs = segs, n_reached = length(rs), n_dir_match = count(sg -> sg.dir_match, rs),
            n_net_par_pos = count(sg -> sg.net_par > 0, rs), n_orth_dual = count(sg -> sg.orth_dual_ge_256, rs),
            dark_steps_reached = nd, dark_diag_cmd_steps = diag, dark_par_pos_cmd_steps = ppos, dark_par_neg_cmd_steps = pneg,
            dark_perp_only_cmd_steps = perp, dark_zero_cmd_steps = zero)
end

# ================================================================ the descriptive failure taxonomy (§1 P3; o3)
const TAXONOMY_CLASSES = (:PASS, :type_a_orth_leakage, :type_b_par_integration_shortfall, :type_c_memory_ok_action_fail,
                          :type_d_undetermined)
function classify_failure_taxonomy(ext, n_dir_match::Int, okh::Bool)::Symbol
    okh && n_dir_match >= 3 && return :PASS
    n_dir_match >= 3 && return :type_c_memory_ok_action_fail
    reached_segs = [sg for sg in ext.segs if sg.reached]
    n_reached = length(reached_segs)
    n_reached < 3 && return :type_d_undetermined
    n_np_pos = count(sg -> sg.net_par > 0, reached_segs)
    n_np_le = count(sg -> sg.net_par <= 0, reached_segs)
    ge_segs = [sg for sg in reached_segs if sg.h_end[sg.d_k] >= DIR_MATCH_MIN_H]
    n_lt = count(sg -> sg.h_end[sg.d_k] < DIR_MATCH_MIN_H, reached_segs)
    n_dual = count(sg -> sg.orth_dual_ge_256, ge_segs)
    is_a = n_reached >= 3 && n_np_pos >= 3 && !isempty(ge_segs) && 2 * n_dual > length(ge_segs)
    is_b = 2 * n_lt > n_reached || 2 * n_np_le > n_reached
    is_a && !is_b && return :type_a_orth_leakage
    is_b && !is_a && return :type_b_par_integration_shortfall
    return :type_d_undetermined
end

end # module
