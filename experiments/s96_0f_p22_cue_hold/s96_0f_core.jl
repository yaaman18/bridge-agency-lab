# S96-0f (Phase 3 entry minimal revision after the S96-0e GS_PRECHECK_FAIL: P22-DELAYED-CUE, both S96-0e contracts,
# s96_0e_core.jl and the 11 "S96-0e:*" tags inherited unchanged) core: s96_0e_core.jl included unchanged (sha256 checked), the 24
# unchanged files, the 26 existing freezes (83 entries), the independent reference REF_MEM_S4_CUE2 (+224 / -224 / 0 vision, +253 own
# state; REF_MEM_S4_CUE untouched) and the full-delay first-hungry-step E_mem' probe.
# Spec: discussion/notes/D-S96-0f-CUE-HOLD-PROBE.md (r1.1) §1 P1..P4; predictions: gs_precheck_predictions.toml, dev_predictions.toml.
# No new contract TOML (the S96-0e contracts are the contracts).
#
# Interpretation points fixed here (to be reviewed before freeze-s96-0f-gs-precheck.txt):
#   (f1) dark window k: s_k = trial_start(k), s0 = s_k + T_CUE, s_end = min(length(r.intero) - 1, s_k + T_TRIAL - 1) (== s0 + 103);
#        s0 > s_end -> skipped; s_h = the first 0-based s in s0..s_end with r.intero[s + 1] == 1, none -> not eligible (excluded).
#   (f2) history = the observed (vis_obs, intero) on s_k..s_h - 1 (16 + delta steps, delta = s_h - s0, <= 119); the axis swap acts on
#        the vision only (identity on the dark vis (0,0,0,0)); replay from H0 by S960bCore.replay_h, evaluation at s_h with the observed
#        r.intero[s_h + 1] (== 1) by S960bCore.dark_vel. :reset resets h to H0 on every replayed step and on s_h itself, so y == y_swap
#        for every delta (including 0). The x / y fields have the shape of S960bCore.probe_mem_history_axes.
#   (f3) live_match = (the unswapped replay output y == r.vel_cmd[s_h + 1]); h_at_first_hungry = Int(r.h_in[s_h + 1][d_k]) (the live
#        trajectory); replay_h_eval_dk = Int(h_eval[d_k]) is reported only. meta_stop_triggered reads the live values only.

module S960fCore

using SHA

include(joinpath(@__DIR__, "..", "s96_0e_p22_delayed_cue", "s96_0e_core.jl"))   # unchanged (sha256 checked below)
using .S960eCore
import .S960eCore: S960dCore, KD, KC, B, SC, H0, HState, Lin90, lin90_idx, MemResult, opp_dir, perp_dirs
const KE = S960eCore

for n in names(S960eCore)
    n === :S960eCore || @eval export $n
end
export S960eCore, KE, SPECIES_ID_CUE2, REF_POLICY_CUE2, SHA_S96_0E_CORE, PATH_S96_0E_CORE, UNCHANGED_24, EXISTING_FREEZES_26,
       N_EXISTING_FREEZE_FILES_S96F, N_EXISTING_FREEZE_ENTRIES_S96F, verify_contracts_s96f!, verify_existing_freezes_s96f!,
       REF_MEM_S4_CUE2, probe_mem_history_axes_hungry, probe_segments_cue_hungry, probe_mem_run_cue_hungry, cue_hungry_diag,
       meta_stop_triggered, META_MAX_FIRST_HUNGRY_REL, META_MIN_H_AT_FIRST_HUNGRY

# ================================================================ constants (§1 P1, P4)
const SPECIES_ID_CUE2 = KE.SPECIES_ID_CUE
const REF_POLICY_CUE2 = "REF_MEM_S4_CUE2"
const SHA_S96_0E_CORE = "9281a0a16c5b47f9ef78f5b9328e864f4141a182d7f9e909b971a03b69159b46"
const PATH_S96_0E_CORE = joinpath(B.EXP, "s96_0e_p22_delayed_cue", "s96_0e_core.jl")
const UNCHANGED_24 = (KE.UNCHANGED_21..., KE.NEW_CONTRACTS_2_CUE..., (PATH_S96_0E_CORE, SHA_S96_0E_CORE))
const EXISTING_FREEZES_26 = [KE.EXISTING_FREEZES_25..., "freeze-s96-0e-gs-precheck.txt"]
const N_EXISTING_FREEZE_FILES_S96F = 26
const N_EXISTING_FREEZE_ENTRIES_S96F = 83
const META_MAX_FIRST_HUNGRY_REL = 48
const META_MIN_H_AT_FIRST_HUNGRY = 280
(length(UNCHANGED_24) == 24 && length(EXISTING_FREEZES_26) == N_EXISTING_FREEZE_FILES_S96F) || error("S96-0f: ref / freeze counts")

# ================================================================ the startup checks (§1 P1, P4)
sha_file(p) = bytes2hex(open(sha256, p))
# The 24 unchanged files by sha256, then the S96-0e check (21 + 2, delayed-cue fields, S96-0d, S96-0c, S96-0b).
function verify_contracts_s96f!(; refs = UNCHANGED_24)
    length(refs) == 24 || error("CONTRACT: $(length(refs)) unchanged refs, expected 24")
    for (p, h) in refs
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, B.LAB))) != $h")
    end
    KE.verify_contracts_s96e!()
    return true
end
# The 25 S96-0e existing freezes + freeze-s96-0e-gs-precheck.txt: 26 files, 83 entries (read_fn: tests only).
verify_existing_freezes_s96f!(; files = EXISTING_FREEZES_26, read_fn = f -> read(joinpath(B.EXP, f), String),
                              n_files = N_EXISTING_FREEZE_FILES_S96F, n_entries = N_EXISTING_FREEZE_ENTRIES_S96F) =
    KE.verify_existing_freezes_s96e!(; files = files, read_fn = read_fn, n_files = n_files, n_entries = n_entries)

# ================================================================ REF_MEM_S4_CUE2 (§1 P2)
# Action rows 1..5 == REF_MEM_S4_ORTH0; state rows r = 5 + d: +224 own vision, -224 opposite vision, 0 the 2 orthogonal, +253 own state.
const REF_MEM_S4_CUE2 = B.mk90(v -> begin
    for i in 1:50; v[i] = KC.REF_MEM_S4_ORTH0[i]; end
    for d in 1:4
        v[lin90_idx(5 + d, d)] = 224; v[lin90_idx(5 + d, opp_dir(d))] = -224; v[lin90_idx(5 + d, 6 + d)] = 253
    end
end)

# ================================================================ the full-delay first-hungry-step E_mem' (§1 P3.1; f1..f3)
# hist: 1..119 (vis, s_intero) pairs (s_k..s_h - 1); si_dark: the s_intero of the evaluated head s_h.
function probe_mem_history_axes_hungry(W::Lin90, hist, si_dark::Int; mem_mode::Symbol = :live)
    mem_mode in (:live, :reset) || error("PROBE: mem_mode $mem_mode")
    1 <= length(hist) <= KE.T_TRIAL - 1 || error("PROBE: history of $(length(hist)) steps outside 1..$(KE.T_TRIAL - 1)")
    (si_dark == 0 || si_dark == 1) || error("PROBE: s_intero $si_dark")
    bx = sum((v[1] - v[2] for (v, _) in hist); init = 0); by = sum((v[3] - v[4] for (v, _) in hist); init = 0)
    h_eval = mem_mode === :reset ? H0 : B.replay_h(W, hist, mem_mode)   # (f2) :reset: the input state at s_h is H0
    y = B.dark_vel(W, h_eval, si_dark, mem_mode)
    yx = B.dark_vel(W, B.replay_h(W, [(B.swap_x(v), si) for (v, si) in hist], mem_mode), si_dark, mem_mode)
    yy = B.dark_vel(W, B.replay_h(W, [(B.swap_y(v), si) for (v, si) in hist], mem_mode), si_dark, mem_mode)
    ax(b, ys, dpos, eq) = b == 0 ? (included = false, flip = 0, dir = 0, equiv = 0, y = y, y_swap = ys) :
        (included = true, flip = Int(ys != y), dir = sign(b * (y[dpos] - ys[dpos])), equiv = Int(eq), y = y, y_swap = ys)
    return (bias = (bx, by), h_eval = h_eval, vel = y, x = ax(bx, yx, 1, yx == (-y[1], y[2])), y = ax(by, yy, 2, yy == (y[1], -y[2])))
end
# The eligible dark windows (f1) with their histories (f2) and the live records at s_h.
function probe_segments_cue_hungry(r::MemResult)
    n = length(r.intero); segs = Any[]
    for k in 1:KE.N_TRIALS
        sk = KE.trial_start(k); s0 = sk + KE.T_CUE; s_end = min(n - 1, sk + KE.T_TRIAL - 1)
        s0 > s_end && continue
        i = findfirst(s -> r.intero[s+1] == 1, s0:s_end)
        i === nothing && continue
        s_h = s0 + i - 1
        push!(segs, (k = k, s_k = sk, s0 = s0, s_h = s_h, delta = s_h - s0,
                     hist = [(r.vis_obs[t+1], r.intero[t+1]) for t in sk:s_h-1], si = r.intero[s_h+1],
                     live_vel = r.vel_cmd[s_h+1], live_h_in = r.h_in[s_h+1]))
    end
    return segs
end
# Per axis (n included, nflip, dsum, nequiv) over the eligible windows of one run, plus n_eligible / n_live_match and the windows.
function probe_mem_run_cue_hungry(W::Lin90, r::MemResult; mem_mode::Symbol = :live)
    st = Dict(:x => [0, 0, 0, 0], :y => [0, 0, 0, 0]); ws = Any[]
    for sg in probe_segments_cue_hungry(r)
        p = probe_mem_history_axes_hungry(W, sg.hist, sg.si; mem_mode = mem_mode)
        for (a, q) in ((:x, p.x), (:y, p.y))
            q.included || continue
            st[a] .+= (1, q.flip, q.dir, q.equiv)
        end
        push!(ws, (k = sg.k, s0 = sg.s0, s_h = sg.s_h, delta = sg.delta, live_h_in = sg.live_h_in, h_eval = p.h_eval,
                   live_vel = sg.live_vel, replay_vel = p.vel, live_match = p.vel == sg.live_vel, x = p.x, y = p.y))
    end
    return (x = Tuple(st[:x])::NTuple{4,Int}, y = Tuple(st[:y])::NTuple{4,Int}, n_eligible = length(ws),
            n_live_match = count(w -> w.live_match, ws), windows = ws)
end
# The per-window first_hungry_rel / live h_at_first_hungry / replay h_eval_dk and their extremes (f3; descriptive + meta-stop).
function cue_hungry_diag(W::Lin90, r::MemResult, e::KE.CueEnv; mem_mode::Symbol = :live)
    pr = probe_mem_run_cue_hungry(W, r; mem_mode = mem_mode)
    rows = [(k = w.k, d_k = e.trial_dirs[w.k], s0 = w.s0, s_h = w.s_h, first_hungry_rel = w.delta,
             h_at_first_hungry = Int(w.live_h_in[e.trial_dirs[w.k]]), replay_h_eval_dk = Int(w.h_eval[e.trial_dirs[w.k]]),
             live_match = w.live_match) for w in pr.windows]
    ne = length(rows)
    return (rows = rows, n_eligible = ne, n_live_match = pr.n_live_match,
            max_first_hungry_rel = ne == 0 ? nothing : maximum(x.first_hungry_rel for x in rows),
            min_live_h_at_first_hungry = ne == 0 ? nothing : minimum(x.h_at_first_hungry for x in rows),
            min_replay_h_eval_dk = ne == 0 ? nothing : minimum(x.replay_h_eval_dk for x in rows), probe = pr)
end
# §1 P3.2 meta-stop: a failed Step 1 with >= 1 evaluated window, max delta <= 48 and min live h_d >= 280.
meta_stop_triggered(gs_pass::Bool, hd) =
    !gs_pass && hd.n_eligible >= 1 && hd.max_first_hungry_rel <= META_MAX_FIRST_HUNGRY_REL &&
    hd.min_live_h_at_first_hungry >= META_MIN_H_AT_FIRST_HUNGRY

end # module
