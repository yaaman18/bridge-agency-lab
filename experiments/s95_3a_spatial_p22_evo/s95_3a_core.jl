# S95-3a (Phase 2 P2-2 conserved main-component translation x pure continuous evolution CONT_LIN30, n_cost = 6, no
# plasticity) core: the 13-file + 18-freeze startup check, the self-contained donor environment (tag
# "S95-3a:donor_patch_dir"), the vision donor and the self-policy move donor, the p_mut = 1/4 mutation, and the P2-2
# axis-aligned 1-bit vision flip probe with its exact Rational{BigInt} aggregation.
# Spec: discussion/notes/D-S95-3a-SPATIAL-P22-EVO.md (r1.1) §1, §2, §3, §4.3; predictions: dev_predictions.toml.
# Physics and engines: experiments/s95_3_spatial_p22/s95_3_core.jl, included unchanged (sha256 checked below).
#
# Interpretation points fixed here (to be reviewed before freeze-s95-3a-dev.txt):
#   (k1) the donor environment differs from make_env_p22 only in the patch direction tag; the donor body is the engine's
#        standard 3-cell Gen 0 body on the donor env's d_0 (reset_world!(buf, env.dirs[1])), restarted the same way on death.
#   (k2) the self-policy move donor records the commanded (vx, vy) of each head (P22Result.vel_cmd), as build_p22_donor_seq.
#   (k3) the probe reads the head input actually fed to the controller (vision after pick_vis, own s_intero) and the
#        deterministic command (plasticity :off); a head enters T_unique iff exactly one of the 4 vision bits is 1.
#   (k4) aggregate_probe_p22 returns nothing for a quotient whose denominator is 0 (N_k == 0 or n_contrib_ind == 0).

module S953aCore

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s95_3_spatial_p22", "s95_3_core.jl"))   # unchanged (sha256 checked below)
import .S953Core
import .S953Core: SC, S952Core, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, N_PARAMS, N_OUT, N_IN, W_MAX,
                  ctl_to_vel, P22Result, P22Buf, run_p22_episode!, run_p22_deepcopy_ref, make_env_p22, shifted_vel
const C3 = S953Core

export S953Core, C3, SC, S952Core, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, ctl_to_vel, P22Result, P22Buf,
       run_p22_episode!, run_p22_deepcopy_ref, make_env_p22, shifted_vel,
       TAG_3A, ORGAN_TYPE_3A, N_COST_CONT, N_COST_NOCTL, P_MUT_SHIFT, TAGS_3A, verify_contracts!, verify_existing_freezes!,
       donor_patch_dirs, make_donor_env_p22, build_vision_donor_p22, build_self_move_donor_p22, yoked_shift_3a,
       mutate_lin30_3a, proj_dir, unique_vis_dir, probe_step_p22, probe_heads_p22, aggregate_probe_p22

# ================================================================ constants (§1, §2.2; == dev_predictions.toml)
const TAG_3A = "S95-3a"
const ORGAN_TYPE_3A = "spatial_p22_cont_lin30"
const N_COST_CONT = 6
const N_COST_NOCTL = 4
const P_MUT_SHIFT = 30                     # mutate iff (u_gate >> 30) == 0: exactly 2^30 / 2^32 = 1/4
const TAG_DONOR_DIR = "S95-3a:donor_patch_dir"
const TAG_YOKED_SHIFT = "S95-3a:yoked_shift"
const TAGS_3A = ("S95-3a:donor_patch_dir", "S95-3a:yoked_shift", "S95-3a:mut_gate", "S95-3a:mut_row", "S95-3a:mut_val",
                 "S95-3a:pick", "S95-3a:reeval_pick", "S95-3a:dev_diag")
N_COST_CONT == C3.N_COST_CONT && N_COST_NOCTL == C3.N_COST_NOCTL || error("S95-3a: n_cost constants differ from s95_3_core.jl")

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
const EXP = joinpath(LAB, "experiments")
const SHA_LEAN = "50bc5e572f75937d144ecb195402dad8f268a30e5aadefa8a3a148ee3f234bca"
const SHA_S95_3_CORE = "3cfd250ac1383398a6d053f24b560e14c33a1ea2ce84f7cfb217d081129a3108"
const PATH_LEAN = joinpath(LAB, "formal", "SpatialMoveConserved.lean")
const PATH_S95_3_CORE = joinpath(EXP, "s95_3_spatial_p22", "s95_3_core.jl")
# The 13 unchanged files: the 9 of s95_3_core.jl, the Lean file, the two P22 contracts and s95_3_core.jl itself.
const UNCHANGED_13 = (C3.UNCHANGED..., (PATH_LEAN, SHA_LEAN), (C3.PATH_MAPPING_P22, C3.SHA_MAPPING_P22),
                      (C3.PATH_SPECIES_P22, C3.SHA_SPECIES_P22), (PATH_S95_3_CORE, SHA_S95_3_CORE))
const EXISTING_FREEZES = ["freeze-s90.txt", "freeze-s91a.txt", "freeze-s91b.txt",
                          "freeze-s92-0.txt", "freeze-s92-1.txt", "freeze-s92-2.txt", "freeze-s92-3.txt",
                          "freeze-s92-4.txt", "freeze-s92-5.txt", "freeze-s92-6.txt", "freeze-s92-common.txt",
                          "freeze-s95-0-dev.txt", "freeze-s95-0.txt", "freeze-s95-1.txt",
                          "freeze-s95-2-dev.txt", "freeze-s95-2.txt", "freeze-s95-2b-dev.txt", "freeze-s95-3-dev.txt"]
const N_EXISTING_FREEZE_FILES = 18
const N_EXISTING_FREEZE_ENTRIES = 48

# ================================================================ the startup checks (§2.1)
sha_file(p) = bytes2hex(open(sha256, p))
check_organ_type(t::AbstractDict) =
    (ORGAN_TYPE_3A in get(t, "allowed_organ_types", String[]) || error("CONTRACT: $ORGAN_TYPE_3A not in allowed_organ_types"); true)
# refs (tests only) replaces the 13 (path, sha256) pairs.
function verify_contracts!(; refs = UNCHANGED_13)
    length(refs) == 13 || error("CONTRACT: $(length(refs)) unchanged refs, expected 13")
    for (p, h) in refs
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, LAB))) != $h")
    end
    C3.verify_contracts!()
    check_organ_type(TOML.parsefile(C3.PATH_SPECIES_P22))
    return true
end
# Every "<sha256>  <path>" line of the 18 existing freeze files (read from disk), checked against the file it names.
# read_fn (tests only) maps a freeze file name to its text.
function verify_existing_freezes!(; files = EXISTING_FREEZES, read_fn = f -> read(joinpath(EXP, f), String))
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
    (nf == N_EXISTING_FREEZE_FILES && ne == N_EXISTING_FREEZE_ENTRIES) ||
        error("FREEZE: expected $N_EXISTING_FREEZE_FILES existing freeze files ($N_EXISTING_FREEZE_ENTRIES entries), got $nf ($ne)")
    return (files = nf, entries = ne)
end

# ================================================================ the self-contained donor environment (§2.3)
# SC.patch_dirs with the tag "S95-3a:donor_patch_dir": d_0 by % 4, then d_k from the 3 directions other than d_{k-1}
# (ascending) by % 3.
function donor_patch_dirs(seed::Integer, g::Integer)::NTuple{4,Int}
    d = zeros(Int, 4)
    d[1] = Int(SC.derive_u32(TAG_DONOR_DIR, seed, g, 0) % 4) + 1
    for k in 1:3
        rest = [x for x in 1:4 if x != d[k]]
        d[k+1] = rest[Int(SC.derive_u32(TAG_DONOR_DIR, seed, g, k) % 3) + 1]
    end
    return (d[1], d[2], d[3], d[4])
end
function make_donor_env_p22(seed::Integer, g::Integer)
    dirs = donor_patch_dirs(seed, g); cs = C3.patch_centers_p22(dirs)
    return SC.Env(Int(seed), Int(g), dirs, cs, [SC.patch_sites(c) for c in cs])
end
function run_donor(env, name, W::Lin30, n_cost::Int, buf)
    r = buf === nothing ? run_p22_deepcopy_ref(env, name, W, n_cost, :live, :off; donor = true) :
                          run_p22_episode!(buf, env, name, W, n_cost, :live, :off; donor = true)
    (length(r.pr.ep.vis_rec) == SC.T_GEN && length(r.vel_cmd) == SC.T_GEN) || error("DONOR: $(length(r.vel_cmd)) heads")
    return r
end
# YOKED-2D vision donor: W_REF_TRACK_P22, n_cost 6, own vision, plasticity off, 1000 heads with restarts (k1).
function build_vision_donor_p22(seed::Integer, g::Integer; buf::Union{Nothing,SC.SimBuf} = nothing)
    r = run_donor(make_donor_env_p22(seed, g), "VISION_DONOR", W_REF_TRACK_P22, N_COST_CONT, buf)
    return (vis = r.pr.ep.vis_rec, vel = r.vel_cmd, restarts = r.restarts, res = r)
end
# REEVAL_YOKED_MOVE self-policy donor: the individual W itself on the donor environment (k1, k2).
function build_self_move_donor_p22(seed::Integer, g::Integer, W::Lin30; n_cost::Int = N_COST_CONT,
                                   buf::Union{Nothing,SC.SimBuf} = nothing)
    r = run_donor(make_donor_env_p22(seed, g), "SELF_MOVE_DONOR", W, n_cost, buf)
    return (vel = r.vel_cmd, vis = r.pr.ep.vis_rec, restarts = r.restarts, res = r)
end
yoked_shift_3a(seed::Integer, g::Integer, slot::Integer) = 250 + Int(SC.derive_u32(TAG_YOKED_SHIFT, seed, g, slot) % 501)

# ================================================================ the p_mut = 1/4 mutation (§2.2)
# Returns (W_child, mutated, o); the mutation itself is S952Core.mutate_lin30 (forced) under tag_prefix.
function mutate_lin30_3a(W::Lin30, seed, g, slot, emit_seq; force::Bool = false, tag_prefix::String = TAG_3A)
    S952Core.validate_lin30(W)
    if !force
        u_gate = SC.derive_u32("$(tag_prefix):mut_gate", seed, g, slot, emit_seq)
        (u_gate >> P_MUT_SHIFT) != 0 && return (W, false, 0)
    end
    return S952Core.mutate_lin30(W, seed, g, slot, emit_seq; force = true, tag_prefix = tag_prefix)
end

# ================================================================ the P2-2 1-bit vision flip probe (§4.3)
function proj_dir(d::Int, v::NTuple{2,Int})::Int
    d == 1 && return v[1]
    d == 2 && return -v[1]
    d == 3 && return v[2]
    d == 4 && return -v[2]
    error("PROBE: direction $d")
end
function unique_vis_dir(inp::NTuple{5,Int})::Int
    for k in 1:5; (inp[k] == 0 || inp[k] == 1) || error("PROBE: input $k = $(inp[k]) not in {0, 1}"); end
    inp[1] + inp[2] + inp[3] + inp[4] == 1 || return 0
    return findfirst(k -> inp[k] == 1, 1:4)
end
function probe_step_p22(W::Lin30, inp::NTuple{5,Int})
    d = unique_vis_dir(inp)
    d == 0 && return (unique = false, d = 0, flip = 0, dir_score = 0, y = (0, 0), y_flip = (0, 0))
    inp_flip = ntuple(k -> k == d ? 0 : inp[k], 5)
    y = ctl_to_vel(eval_lin30(W, inp)); yf = ctl_to_vel(eval_lin30(W, inp_flip))
    db = inp_flip[d] - inp[d]                                     # == -1
    dp = proj_dir(d, yf) - proj_dir(d, y)
    return (unique = true, d = d, flip = Int(yf != y), dir_score = sign(db * dp), y = y, y_flip = yf)
end
# One individual: heads = [(s, inp, vel_cmd)] of the heads it lived through (k3). n_cmp / n_mismatch compare the probe's y
# with the engine's commanded velocity on the T_unique heads (NC_PROBE_LIVE_EQ_BASE reads them).
function probe_heads_p22(W::Lin30, heads)
    n = 0; nflip = 0; dsum = 0; n_mismatch = 0
    for (_, inp, vc) in heads
        p = probe_step_p22(W, inp)
        p.unique || continue
        n += 1; nflip += p.flip; dsum += p.dir_score
        p.y == vc || (n_mismatch += 1)
    end
    return (n = n, nflip = nflip, dsum = dsum, n_cmp = n, n_mismatch = n_mismatch)
end
# ind_stats = [(n_j, nflip_j, dsum_j)] over the re-evaluated individuals; the denominators include every T_unique head.
function aggregate_probe_p22(ind_stats)
    Q = Rational{BigInt}
    N = big(0); F = big(0); D = big(0); nc = 0; fi = zero(Q); di = zero(Q)
    for (n, nf, ds) in ind_stats
        (n >= 0 && 0 <= nf <= n && abs(ds) <= nf) || error("PROBE: bad individual stats ($n, $nf, $ds)")
        N += n; F += nf; D += ds
        n >= 1 || continue
        nc += 1; fi += Q(nf, n); di += Q(ds, n)
    end
    return (N_k = Int(N), n_contrib_ind = nc,
            flip_pooled_q = N == 0 ? nothing : Q(F, N), delta_pooled_q = N == 0 ? nothing : Q(D, N),
            flip_ind_mean_q = nc == 0 ? nothing : fi / nc, delta_ind_mean_q = nc == 0 ? nothing : di / nc)
end

end # module
