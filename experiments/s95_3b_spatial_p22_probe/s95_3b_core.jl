# S95-3b (Phase 2 P2-2 conserved main-component translation x pure continuous evolution CONT_LIN30, n_cost = 6, no
# plasticity) core: a thin wrapper over the frozen s95_3a_core.jl (included unchanged, sha256 checked below) with the
# "S95-3b:" tags (donor environment, yoked shift, mutation), the 2-axis independent spatial-swap probe E2c' (X: E<->W,
# Y: S<->N) with its exact Rational{BigInt} aggregation and per-axis exclusive reasons, the single-individual 32-input
# synth_32_pass and the NC random weights (tag "S95-3b:nc_rand").
# Spec: discussion/specs/S95-3b-draft-spatial-p22-probe.md (r1) §2.4, §4.2, §5.1; predictions: predictions.toml (r1).
#
# Interpretation points fixed here (to be reviewed in I-R):
#   (b1) the input order is the controller's (s_E, s_W, s_S, s_N, s_intero); X swaps inp[1] <-> inp[2], Y swaps inp[3] <-> inp[4].
#   (b2) dsum_act_a sums dir_a = sign(align_a) over T_act_a; flip / delta are nflip_act_a / N_a and dsum_act_a / N_a.
#   (b3) the per-direction breakdown of axis x is (E = inp[1] == 1, W = inp[2] == 1), of axis y (S = inp[3] == 1, N = inp[4] == 1).
#   (b4) synth_32_pass enumerates s_intero in 0:1 (outer) and the 16 vision patterns v in 0:15 with inp[k] = (v >> (k-1)) & 1.
#   (b5) draw_rand_lin30_3b(seed, idx): component c in 1:30 draws u = derive_u32("S95-3b:nc_rand", seed, idx, c, attempt),
#        attempt = 0, 1, ...; accepts u < U257_LIMIT = 4294967295 (= 257 * 16711935); W[c] = Int16(u % 257) - 128.

module S953bCore

using SHA

include(joinpath(@__DIR__, "..", "s95_3a_spatial_p22_evo", "s95_3a_core.jl"))   # unchanged (sha256 checked below)
import .S953aCore
import .S953aCore: S953Core, C3, SC, S952Core, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, ctl_to_vel, P22Result,
                   P22Buf, run_p22_episode!, run_p22_deepcopy_ref, make_env_p22, shifted_vel, N_COST_CONT, N_COST_NOCTL,
                   proj_dir, unique_vis_dir, probe_step_p22, probe_heads_p22, aggregate_probe_p22
const A3 = S953aCore

export S953aCore, A3, S953Core, C3, SC, S952Core, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, ctl_to_vel, P22Result,
       P22Buf, run_p22_episode!, run_p22_deepcopy_ref, make_env_p22, shifted_vel, N_COST_CONT, N_COST_NOCTL,
       proj_dir, unique_vis_dir, probe_step_p22, probe_heads_p22, aggregate_probe_p22,
       TAG_3B, TAGS_3B, NC_RAND_TAG, U257_LIMIT, verify_contracts!, donor_patch_dirs_3b, make_donor_env_p22_3b,
       build_vision_donor_p22_3b, build_self_move_donor_p22_3b, yoked_shift_3b, mutate_lin30_3b,
       AxisStats, AxesProbe, probe_step_p22_axes, probe_heads_p22_axes, aggregate_probe_axis, aggregate_probe_axes_p22,
       PROBE_AXIS_MIN_STEPS, PROBE_AXIS_MIN_CONTRIB, PROBE_FLIP_Q, PROBE_DELTA_Q, axis_reason, lineage_class_3b,
       lineage_pass_3b, synth_32_inputs, synth_32_axes, synth_32_pass, draw_rand_lin30_3b

# ================================================================ constants (§2.4; == predictions.toml)
const TAG_3B = "S95-3b"
const TAG_DONOR_DIR_3B = "S95-3b:donor_patch_dir"
const TAG_YOKED_SHIFT_3B = "S95-3b:yoked_shift"
const NC_RAND_TAG = "S95-3b:nc_rand"
const TAGS_3B = ("S95-3b:donor_patch_dir", "S95-3b:yoked_shift", "S95-3b:mut_gate", "S95-3b:mut_row", "S95-3b:mut_val",
                 "S95-3b:pick", "S95-3b:reeval_pick")
const U257_LIMIT = UInt32(4294967295)      # 2^32 mod 257 = 1
const MAX_ATTEMPTS = 64
const PROBE_AXIS_MIN_STEPS = 100
const PROBE_AXIS_MIN_CONTRIB = 12
const PROBE_FLIP_Q = big(1) // big(4)
const PROBE_DELTA_Q = big(1) // big(5)

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
const PATH_S95_3A_CORE = joinpath(LAB, "experiments", "s95_3a_spatial_p22_evo", "s95_3a_core.jl")
const SHA_S95_3A_CORE = "8fff35c3752bfdd80bc6720a45adc68408af96b8bb34651a5c98824f0961f8be"

# ================================================================ the 4 seam contracts (§2.2)
sha_file(p) = bytes2hex(open(sha256, p))
function verify_contracts!(; core3a = (PATH_S95_3A_CORE, SHA_S95_3A_CORE))
    A3.verify_contracts!()
    sha_file(core3a[1]) == core3a[2] || error("CONTRACT: sha256(s95_3a_core.jl) != $(core3a[2])")
    return true
end

# ================================================================ the self-contained donor environment (tag "S95-3b:donor_patch_dir")
# The draw structure of A3.donor_patch_dirs (SC.patch_dirs) under the S95-3b tag.
function donor_patch_dirs_3b(seed::Integer, g::Integer)::NTuple{4,Int}
    d = zeros(Int, 4)
    d[1] = Int(SC.derive_u32(TAG_DONOR_DIR_3B, seed, g, 0) % 4) + 1
    for k in 1:3
        rest = [x for x in 1:4 if x != d[k]]
        d[k+1] = rest[Int(SC.derive_u32(TAG_DONOR_DIR_3B, seed, g, k) % 3) + 1]
    end
    return (d[1], d[2], d[3], d[4])
end
function make_donor_env_p22_3b(seed::Integer, g::Integer)
    dirs = donor_patch_dirs_3b(seed, g); cs = C3.patch_centers_p22(dirs)
    return SC.Env(Int(seed), Int(g), dirs, cs, [SC.patch_sites(c) for c in cs])
end
function run_donor_3b(env, name, W::Lin30, n_cost::Int, buf)
    r = buf === nothing ? run_p22_deepcopy_ref(env, name, W, n_cost, :live, :off; donor = true) :
                          run_p22_episode!(buf, env, name, W, n_cost, :live, :off; donor = true)
    (length(r.pr.ep.vis_rec) == SC.T_GEN && length(r.vel_cmd) == SC.T_GEN) || error("DONOR: $(length(r.vel_cmd)) heads")
    return r
end
function build_vision_donor_p22_3b(seed::Integer, g::Integer; buf::Union{Nothing,SC.SimBuf} = nothing)
    r = run_donor_3b(make_donor_env_p22_3b(seed, g), "VISION_DONOR", W_REF_TRACK_P22, N_COST_CONT, buf)
    return (vis = r.pr.ep.vis_rec, vel = r.vel_cmd, restarts = r.restarts, res = r)
end
function build_self_move_donor_p22_3b(seed::Integer, g::Integer, W::Lin30; n_cost::Int = N_COST_CONT,
                                      buf::Union{Nothing,SC.SimBuf} = nothing)
    r = run_donor_3b(make_donor_env_p22_3b(seed, g), "SELF_MOVE_DONOR", W, n_cost, buf)
    return (vel = r.vel_cmd, vis = r.pr.ep.vis_rec, restarts = r.restarts, res = r)
end
yoked_shift_3b(seed::Integer, g::Integer, slot::Integer) = 250 + Int(SC.derive_u32(TAG_YOKED_SHIFT_3B, seed, g, slot) % 501)
mutate_lin30_3b(W::Lin30, seed, g, slot, emit_seq; force::Bool = false) =
    A3.mutate_lin30_3a(W, seed, g, slot, emit_seq; force = force, tag_prefix = TAG_3B)

# ================================================================ the 2-axis independent spatial-swap probe E2c' (§4.2)
function probe_step_p22_axes(W::Lin30, inp::NTuple{5,Int})
    for k in 1:5; (inp[k] == 0 || inp[k] == 1) || error("PROBE: input $k = $(inp[k]) not in {0, 1}"); end
    y = ctl_to_vel(eval_lin30(W, inp))
    asym_x = inp[1] != inp[2]
    inp_x = (inp[2], inp[1], inp[3], inp[4], inp[5])
    y_x = ctl_to_vel(eval_lin30(W, inp_x))
    act_x = asym_x && (y != (0, 0) || y_x != (0, 0))
    flip_x = asym_x ? Int(y_x != y) : 0
    align_x = asym_x ? (inp[1] - inp[2]) * (y[1] - y_x[1]) : 0
    asym_y = inp[3] != inp[4]
    inp_y = (inp[1], inp[2], inp[4], inp[3], inp[5])
    y_y = ctl_to_vel(eval_lin30(W, inp_y))
    act_y = asym_y && (y != (0, 0) || y_y != (0, 0))
    flip_y = asym_y ? Int(y_y != y) : 0
    align_y = asym_y ? (inp[3] - inp[4]) * (y[2] - y_y[2]) : 0
    return (y = y, asym_x = asym_x, y_x = y_x, act_x = act_x, flip_x = flip_x, align_x = align_x, dir_x = sign(align_x),
            asym_y = asym_y, y_y = y_y, act_y = act_y, flip_y = flip_y, align_y = align_y, dir_y = sign(align_y))
end

# One axis of one individual. *_i: per s_intero = 0, 1 (over T_act); *_d: per side (x: E, W; y: S, N) (over T_act).
mutable struct AxisStats
    asym::Int                 # |T_asym_a|
    act::Int                  # |T_act_a| = n_a
    nflip_act::Int
    dsum_act::Int
    ndnz_act::Int             # T_act heads with dir_a != 0
    nflip_asym::Int           # descriptive: over T_asym_a
    dsum_asym::Int
    act_i::Vector{Int}
    nflip_i::Vector{Int}
    dsum_i::Vector{Int}
    asym_d::Vector{Int}
    act_d::Vector{Int}
    nflip_d::Vector{Int}
    dsum_d::Vector{Int}
end
AxisStats() = AxisStats(0, 0, 0, 0, 0, 0, 0, zeros(Int, 2), zeros(Int, 2), zeros(Int, 2), zeros(Int, 2), zeros(Int, 2),
                        zeros(Int, 2), zeros(Int, 2))
mutable struct AxesProbe
    n_all::Int                # every living head
    n_mismatch::Int           # living heads with probe y != the engine's commanded velocity
    x::AxisStats
    y::AxisStats
end
AxesProbe() = AxesProbe(0, 0, AxisStats(), AxisStats())
function axis_add!(a::AxisStats, asym::Bool, act::Bool, flip::Int, dir::Int, i::Int, side::Int)
    asym || return a
    a.asym += 1; a.nflip_asym += flip; a.dsum_asym += dir; a.asym_d[side] += 1
    act || return a
    a.act += 1; a.nflip_act += flip; a.dsum_act += dir; dir != 0 && (a.ndnz_act += 1)
    a.act_i[i] += 1; a.nflip_i[i] += flip; a.dsum_i[i] += dir
    a.act_d[side] += 1; a.nflip_d[side] += flip; a.dsum_d[side] += dir
    return a
end
# heads = [(s, inp, vel_cmd)] of the living heads of one individual.
function probe_heads_p22_axes(W::Lin30, heads)
    p = AxesProbe()
    for (_, inp, vc) in heads
        q = probe_step_p22_axes(W, inp)
        p.n_all += 1; q.y == vc || (p.n_mismatch += 1)
        axis_add!(p.x, q.asym_x, q.act_x, q.flip_x, q.dir_x, inp[5] + 1, inp[1] == 1 ? 1 : 2)
        axis_add!(p.y, q.asym_y, q.act_y, q.flip_y, q.dir_y, inp[5] + 1, inp[3] == 1 ? 1 : 2)
    end
    for a in (p.x, p.y)
        (sum(a.act_i) == a.act && sum(a.nflip_i) == a.nflip_act && sum(a.dsum_i) == a.dsum_act && sum(a.act_d) == a.act &&
         sum(a.asym_d) == a.asym && a.act <= a.asym && abs(a.dsum_act) <= a.nflip_act) || error("PROBE: axis breakdown")
    end
    return p
end
# ind_stats = [(A_j, n_j, nflip_j, dsum_j)] of one axis over the expected_len(k) selected individuals.
function aggregate_probe_axis(ind_stats)
    Q = Rational{BigInt}
    A = big(0); N = big(0); F = big(0); D = big(0); nc = 0; fi = zero(Q); di = zero(Q)
    for (a, n, nf, ds) in ind_stats
        (0 <= n <= a && 0 <= nf <= n && abs(ds) <= nf) || error("PROBE: bad axis stats ($a, $n, $nf, $ds)")
        A += a; N += n; F += nf; D += ds
        n >= 1 || continue
        nc += 1; fi += Q(nf, n); di += Q(ds, n)
    end
    return (A = Int(A), N = Int(N), n_contrib = nc,
            flip_pooled_q = N == 0 ? nothing : Q(F, N), delta_pooled_q = N == 0 ? nothing : Q(D, N),
            flip_ind_q = nc == 0 ? nothing : fi / nc, delta_ind_q = nc == 0 ? nothing : di / nc)
end
axis_tuple(a::AxisStats) = (a.asym, a.act, a.nflip_act, a.dsum_act)
aggregate_probe_axes_p22(ps::AbstractVector{AxesProbe}) =
    (x = aggregate_probe_axis([axis_tuple(p.x) for p in ps]), y = aggregate_probe_axis([axis_tuple(p.y) for p in ps]))

# The exclusive first-match reason of one axis of a surviving lineage (§4.2): :sym_policy, :inactive_policy, :low_contrib,
# :threshold_fail, :pass.
function axis_reason(ag)
    ag.A < PROBE_AXIS_MIN_STEPS && return :sym_policy
    ag.N < PROBE_AXIS_MIN_STEPS && return :inactive_policy
    ag.n_contrib < PROBE_AXIS_MIN_CONTRIB && return :low_contrib
    (ag.flip_pooled_q >= PROBE_FLIP_Q && ag.delta_pooled_q >= PROBE_DELTA_Q && ag.flip_ind_q >= PROBE_FLIP_Q &&
     ag.delta_ind_q >= PROBE_DELTA_Q) || return :threshold_fail
    return :pass
end
# The upper exclusive class of one REEVAL_LIVE lineage: :extinct, :env_probe_shortfall (same-axis shortfall in LIVE and in the
# fixed REEVAL_ZERO_C6), :valid_env. zero_A = (A_x(ZERO), A_y(ZERO)).
function lineage_class_3b(expected_len::Integer, live, zero_A::NTuple{2,Int})
    expected_len == 0 && return :extinct
    ((live.x.A < PROBE_AXIS_MIN_STEPS && zero_A[1] < PROBE_AXIS_MIN_STEPS) ||
     (live.y.A < PROBE_AXIS_MIN_STEPS && zero_A[2] < PROBE_AXIS_MIN_STEPS)) && return :env_probe_shortfall
    return :valid_env
end
lineage_pass_3b(expected_len::Integer, ag) = expected_len >= 1 && axis_reason(ag.x) === :pass && axis_reason(ag.y) === :pass

# ================================================================ the single-individual 32-input test (§5.1 NC-P22-4)
const SYNTH_32 = [((v >> 0) & 1, (v >> 1) & 1, (v >> 2) & 1, (v >> 3) & 1, i) for i in 0:1 for v in 0:15]
synth_32_inputs() = SYNTH_32
function synth_32_axes(W::Lin30)
    Q = Rational{BigInt}
    nx = 0; fx = 0; dx = 0; ny = 0; fy = 0; dy = 0
    for inp in SYNTH_32
        q = probe_step_p22_axes(W, inp)
        q.act_x && (nx += 1; fx += q.flip_x; dx += q.dir_x)
        q.act_y && (ny += 1; fy += q.flip_y; dy += q.dir_y)
    end
    return (n_x = nx, n_y = ny, flip_x = nx == 0 ? nothing : Q(fx, nx), delta_x = nx == 0 ? nothing : Q(dx, nx),
            flip_y = ny == 0 ? nothing : Q(fy, ny), delta_y = ny == 0 ? nothing : Q(dy, ny))
end
function synth_32_pass(W::Lin30)
    s = synth_32_axes(W)
    return s.n_x >= 1 && s.n_y >= 1 && s.flip_x >= PROBE_FLIP_Q && s.delta_x >= PROBE_DELTA_Q &&
           s.flip_y >= PROBE_FLIP_Q && s.delta_y >= PROBE_DELTA_Q
end

# ================================================================ the NC random weights (tag "S95-3b:nc_rand", NC only)
function draw_rand_lin30_3b(seed::Integer, idx::Integer)::Lin30
    v = zeros(Int16, length(W_ZERO))
    for c in eachindex(v)
        ok = false
        for attempt in 0:MAX_ATTEMPTS-1
            u = SC.derive_u32(NC_RAND_TAG, seed, idx, c, attempt)
            u < U257_LIMIT || continue
            v[c] = Int16(Int(u % UInt32(257)) - 128); ok = true; break
        end
        ok || error("SAMPLER: $MAX_ATTEMPTS rejections in a row (nc_rand)")
    end
    return Tuple(v)::Lin30
end

end # module
