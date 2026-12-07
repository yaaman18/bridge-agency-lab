# S95-2b dev check (D-S95-2b-LIFETIME-PLASTICITY.md r2.1 §3, §4.5 NC-P21 / NC-P22 parts; dev_predictions.toml).
#   julia --project=. experiments/s95_2b_lifetime_plasticity/dev_check.jl --mode gs_inplace   synthetic seed 959995 only
#   julia --project=. experiments/s95_2b_lifetime_plasticity/dev_check.jl --mode run          once, after experiments/freeze-s95-2b-dev.txt
# Seeds: GS 959995; dev 959301..959304 (only under --mode run, behind the freeze check); the evaluation seeds 953001..953024,
# the reserves 959305..959308 / 959994 and every earlier experiment's seeds are refused by guard_seed in every mode.

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s95_2b_core.jl"))
using .S952bCore
import .S952bCore: SC, S952Core
const PC = S952bCore
using SHA
using TOML
using Printf

const GS_SEED = 959995
const DEV_SEEDS = [959301, 959302, 959303, 959304]
const REFUSED = [
    (953001:953024, "S95-2b evaluation / margin seed"), (959305:959308, "S95-2b reserve test seed"),
    (959994:959994, "S95-2b synthetic reserve seed"),
    (1600:1617, "unused main-series seed"), (2860:2899, "unused main-series seed"),
    (920001:920024, "S92-0 seed"), (921001:921024, "S92-1 seed"), (921101:921148, "S92-1 seed"), (922001:922024, "S92-2 seed"),
    (923001:923024, "S92-3 seed"), (924001:924024, "S92-4 seed"), (925001:925024, "S92-5 seed"), (926001:926024, "S92-6 seed"),
    (929101:929608, "S92 seed"), (950001:950024, "S95-0 seed"), (959001:959008, "S95-0 seed"), (959999:959999, "S95-0 seed"),
    (951001:951024, "S95-1 seed"), (959101:959108, "S95-1 seed"), (959998:959998, "S95-1 seed"),
    (952001:952024, "S95-2 seed"), (959201:959208, "S95-2 seed"), (959996:959997, "S95-2 seed")]
const PREDICTIONS = joinpath(HERE, "dev_predictions.toml")
const FREEZE = joinpath(LAB, "experiments", "freeze-s95-2b-dev.txt")
const OUT_DIR = joinpath(HERE, "out")
const DEV_OUT = joinpath(OUT_DIR, "dev_check.out")
const GS_OUT = joinpath(OUT_DIR, "gs_inplace.out")
const PLAST_REL = "experiments/s95_2b_lifetime_plasticity/species_aue_2d_p2b_plast.toml"
const FREEZE_REQUIRED = ["experiments/s95_2b_lifetime_plasticity/dev_predictions.toml", PLAST_REL,
                         "experiments/s95_2b_lifetime_plasticity/s95_2b_core.jl", "experiments/s95_2b_lifetime_plasticity/dev_check.jl"]
const NOCTL_ARM = SC.Arm("NOCTL_C4", SC.CIRCUIT_NOCTL, :live)
const NC8 = N_COST_PLAST

function guard_seed(seed::Integer, mode::Symbol)
    for (r, why) in REFUSED; seed in r && error("SEED-GUARD: seed $seed ($why) is never run by dev_check.jl"); end
    mode === :gs && seed != GS_SEED && error("SEED-GUARD: --mode gs_inplace runs only $GS_SEED (got $seed)")
    mode === :dev && !(seed in DEV_SEEDS) && error("SEED-GUARD: --mode run runs only $(DEV_SEEDS) (got $seed)")
    return seed
end

const LOG = IOBuffer()
say(xs...) = (s = string(xs...); println(s); println(LOG, s); nothing)
sha_file(p) = bytes2hex(open(sha256, p))
caught(f, pat) = try; f(); false; catch e; occursin(pat, sprint(showerror, e)); end
all_inputs() = [Tuple((k >> (b - 1)) & 1 for b in 1:5)::NTuple{5,Int} for k in 0:31]

function config_from_toml()
    pr = TOML.parsefile(PREDICTIONS)
    r = pr["representation"]; g = pr["gates"]; s = pr["seeds"]; u = pr["unchanged_refs"]; m = pr["meta"]
    ok = r["organ_type"] == "spatial_cont_lin30_plast3f" && r["n_params"] == 30 && r["q_scale"] == 256 && r["w_max"] == 1024 &&
         r["n_cost_plast"] == N_COST_PLAST && r["n_cost_noctl"] == N_COST_NOCTL && r["k_half"] == K_HALF && r["k_pair"] == K_PAIR &&
         r["n_pairs"] == N_PAIRS && r["a_pert"] == A_PERT && r["m_qscale"] == M_QSCALE && r["m_deadband"] == M_DEADBAND &&
         r["eta_step"] == ETA_STEP && r["fade_num"] == FADE_NUM && r["fade_den"] == FADE_DEN && length(r) == 15 &&
         g["max_cons_err"] == 1e-9 && g["min_zero_c8_off_nonempty_seeds"] == 4 && g["min_zero_c8_live_nonempty_seeds"] == 4 &&
         g["require_s_ref_positive"] == true && g["require_t_ref_positive"] == true && g["headroom_num"] == 7 && g["headroom_den"] == 10 &&
         s["dev_seeds"] == DEV_SEEDS && s["reserve_dev_seeds_unused"] == collect(959305:959308) &&
         s["gs_inplace_synthetic_seed"] == GS_SEED && s["gs_reserve_synthetic_seed"] == 959994 &&
         u["core_matter_jl"] == PC.SHA_CORE_MATTER && u["core_jsmath_jl"] == PC.SHA_CORE_JSMATH && u["s95_0_core_jl"] == PC.SHA_S95_0_CORE &&
         u["port_mapping_contract_toml"] == PC.SHA_PORT_CONTRACT && u["species_aue_2d_toml"] == PC.SHA_SPECIES_V1 &&
         u["s95_2_core_jl"] == PC.SHA_S95_2_CORE && u["species_aue_2d_p2b_toml"] == PC.SHA_SPECIES_P2B && length(u) == 7 &&
         m["species_id"] == PC.SPECIES_ID_PLAST && m["phenomenal_claim"] == "not_certified" && m["eval_seeds_untouched"] == "953001..953016" &&
         OPS_STEP_PLAST <= OPS_PER_STEP
    ok || error("CONFIG: dev_predictions.toml differs from the code constants")
    return pr
end

# ================================================================ unit tests (primitives, NC-P21, NC-P22 decision layer)
function unit_tests()
    res = Pair{String,Bool}[]
    t(name, ok) = (push!(res, name => ok); say(@sprintf("  %-78s %s", name, ok ? "PASS" : "FAIL")))
    ins = all_inputs()
    Wpat = ntuple(k -> Int16(((k * 37) % 61 - 30) * 7), 30)
    t("eval_lin30_vec == S952Core.eval_lin30 (W_ZERO, W_REF_TRACK, pattern W; 32 inputs; Vector and Tuple)",
      all(eval_lin30_vec(W, x)[2] == eval_lin30(W, x) && eval_lin30_vec(collect(W), x)[2] == eval_lin30(W, x)
          for W in (W_ZERO, W_REF_TRACK, Wpat) for x in ins))
    t("W_ZERO: z = 0, c_det = (1,1,1,1,0) on all 32 inputs",
      all(eval_lin30_vec(W_ZERO, x) == ((0, 0, 0, 0, 0), (1, 1, 1, 1, 0)) for x in ins))
    # z boundary under the perturbation: row 1..4 fires at z' >= 0, row 5 at z' > 0
    zb = true
    for o in 1:5, (bias, pert, exp_c) in ((-64, 64, o <= 4 ? 1 : 0), (-65, 64, 0), (-63, 64, 1), (64, -64, o <= 4 ? 1 : 0),
                                           (65, -64, 1), (63, -64, 0), (-1, 0, 0), (0, 0, o <= 4 ? 1 : 0), (1, 0, 1))
        v = zeros(Int16, 30); v[lin_idx(o, 6)] = Int16(bias)
        c, dc = eval_lin30_pert(Tuple(v), (0, 0, 0, 0, 0), o, pert)
        cd = eval_lin30_vec(Tuple(v), (0, 0, 0, 0, 0))[2]
        zb &= c[o] == exp_c && dc == c[o] - cd[o] && all(c[k] == cd[k] for k in 1:5 if k != o)
    end
    t("eval_lin30_pert: z' = -1, 0, +1 boundaries on all 5 rows, only row o_star changes", zb)
    t("eval_lin30_pert rejects o_star 0 / 6 and input 2",
      caught(() -> eval_lin30_pert(W_ZERO, (0, 0, 0, 0, 0), 0, 64), "PLAST") &&
      caught(() -> eval_lin30_pert(W_ZERO, (0, 0, 0, 0, 0), 6, 64), "PLAST") && caught(() -> eval_lin30_vec(W_ZERO, (2, 0, 0, 0, 0)), "LIN30"))
    t("quantize_dm: 1.0 -> 65536, +-100 -> +-64*65536 (clamp), 1.5/2^16 -> 2, 2.5/2^16 -> 2 (ties even), -1.5/2^16 -> -2",
      quantize_dm(1.0) == 65536 && quantize_dm(100.0) == 64 * 65536 && quantize_dm(-100.0) == -64 * 65536 &&
      quantize_dm(1.5 / 65536) == 2 && quantize_dm(2.5 / 65536) == 2 && quantize_dm(-1.5 / 65536) == -2 && quantize_dm(0.0) == 0)
    t("mod_from_diff: +-1024 -> 0 (deadband), +1025 -> +1, -1025 -> -1, 0 -> 0",
      mod_from_diff(Int64(1024)) == 0 && mod_from_diff(Int64(-1024)) == 0 && mod_from_diff(Int64(1025)) == 1 &&
      mod_from_diff(Int64(-1025)) == -1 && mod_from_diff(Int64(0)) == 0)
    # div toward zero: sign symmetry of the update and of the fade
    sym = true
    for m in -1:1, x in 0:1, d1 in -9:9, d2 in -9:9
        dw = pair_update_delta(m, x, d1, d2)
        sym &= dw == -pair_update_delta(-m, x, d1, d2) && dw == -pair_update_delta(m, x, d2, d1) &&
               dw == clamp(2 * m * x * (d1 - d2), -18, 18) && abs(dw) <= 18
    end
    t("pair_update_delta: odd in mod_sign and in (d1 - d2), == clamp(2 m x (d1 - d2), +-18)", sym)
    t("fade 7/8 toward W_gen, div toward zero: 7 -> 6, -7 -> -6, +-1 -> 0, 1024/-1024 -> 768, -1024/1024 -> -768",
      PC.fade1(7, 0) == 6 && PC.fade1(-7, 0) == -6 && PC.fade1(1, 0) == 0 && PC.fade1(-1, 0) == 0 &&
      PC.fade1(1024, -1024) == 768 && PC.fade1(-1024, 1024) == -768 && PC.fade1(100, 100) == 100 &&
      all(PC.fade1(a, b) - b == -(PC.fade1(2b - a, b) - b) for a in -50:50 for b in -20:20))
    fv = collect(Wpat); fade_toward_gen!(fv, W_REF_TRACK)
    t("fade_toward_gen! (in place) == fade_toward_gen (tuple), stays in [-1024, 1024]",
      Tuple(fv) == fade_toward_gen(Wpat, W_REF_TRACK) && all(abs(x) <= 1024 for x in fv))
    t("update clamp at the bounds: 1020 + 18 -> 1024, -1020 - 18 -> -1024",
      Int16(clamp(1020 + pair_update_delta(1, 1, 9, 0), -1024, 1024)) == 1024 &&
      Int16(clamp(-1020 + pair_update_delta(-1, 1, 9, 0), -1024, 1024)) == -1024)
    # NC-P21 (1): pair-start-fixed Antithetic zero drift on W = 0 under the extreme input trend h1: x = 1, h2: x = 0
    zd = true; old_nonzero = false; d1d2_ok = true
    for o in 1:5, m in (1, -1)
        sum_new = zeros(Int, 6); sum_old = zeros(Int, 6)
        for sigma in (1, -1)
            d1 = 0; d2 = 0; e_old = zeros(Int, 6)
            x0 = (1, 1, 1, 1, 1, 1)
            for k in 0:K_PAIR-1
                ph = k < K_HALF ? 1 : 2
                inp = ph == 1 ? (1, 1, 1, 1, 1) : (0, 0, 0, 0, 0)
                _, dc = eval_lin30_pert(W_ZERO, inp, o, (ph == 1 ? sigma : -sigma) * A_PERT)
                ph == 1 ? (d1 += dc) : (d2 += dc)
                x = (inp..., 1)
                for j in 1:6; e_old[j] += (ph == 1 ? 1 : -1) * dc * x[j]; end
            end
            d1d2_ok &= d1 - d2 == 9 * sigma
            for j in 1:6
                sum_new[j] += pair_update_delta(m, x0[j], d1, d2)
                sum_old[j] += clamp(div(m * 18 * e_old[j], 9), -18, 18)
            end
        end
        zd &= all(==(0), sum_new); old_nonzero |= any(!=(0), sum_old)
    end
    t("NC-P21(1) W = 0: d1 - d2 == 9 sigma for sigma = +1 / -1 on all 5 rows (h1 x = 1, h2 x = 0)", d1d2_ok)
    t("NC-P21(1) W = 0, trend h1 x = 1 / h2 x = 0, mod_sign = +1 / -1: sum over sigma of updates == 0", zd)
    t("NC-P21(1) control: the old per-step trace sum_s dc(s) x_j(s) drifts (nonzero sum over sigma)", old_nonzero)
    # 2400-bit upkeep boundary and the head_c2.rs priority
    thr = SC.bf(SC.KC_LIFE * NC8)
    below = SC.sub_d!(SC.bf(SC.KC_LIFE * NC8), 2.0^-1000)
    t("upkeep_paid_full_exact: B = KC_LIFE*8 paid, B = KC_LIFE*8 - 2^-1000 short (Float64 cannot see it)",
      upkeep_paid_full_exact(thr, NC8) && !upkeep_paid_full_exact(below, NC8) && Float64(below) == SC.KC_LIFE * NC8 &&
      precision(below) == SC.BIGPREC)
    t("classify_post: death > shortfall > budget > updated; :off never fades nor skips",
      classify_post(false, true, false, false) === :frozen_on_death && classify_post(true, true, false, false) === :faded_on_upkeep_shortfall &&
      classify_post(true, true, false, true) === :faded_on_upkeep_shortfall && classify_post(true, true, true, false) === :skipped_on_budget &&
      classify_post(true, true, true, true) === :updated && classify_post(true, false, false, false) === :updated &&
      classify_post(false, false, true, true) === :frozen_on_death)
    # NC-P22 (2) on a synthetic world: B_pre_kc >= 0.016 with an edge cell dying in kc_upkeep! -> no fade
    bw = SC.SimBuf(); w = SC.reset_world!(bw, 1); body = findall(!=(0x00), w.C)
    w.A[body[1]] += w.B[body[1]] - 0.2005; w.B[body[1]] = 0.2005
    bk = exsum_live_B(w); d0 = w.died; SC.kc_upkeep!(w, NC8)
    kd = w.died - d0; alive = any(!=(0x00), w.C)
    t("NC-P22(2) synthetic: B_pre_kc = 1.4005 >= 0.016, edge cell dies (kc_deaths 1), class :updated (no fade)",
      kd == 1 && alive && upkeep_paid_full_exact(bk, NC8) && classify_post(alive, true, upkeep_paid_full_exact(bk, NC8), true) === :updated)
    w = SC.reset_world!(bw, 1)
    for i in body; w.A[i] += w.B[i] - 0.005; w.B[i] = 0.005; end
    bk = exsum_live_B(w); SC.kc_upkeep!(w, NC8); alive = any(!=(0x00), w.C)
    t("NC-P22(1)/(4) synthetic: B_pre_kc = 0.015 < 0.016 kills every cell -> FrozenOnDeath outranks the shortfall",
      !upkeep_paid_full_exact(bk, NC8) && !alive && classify_post(alive, true, false, true) === :frozen_on_death)
    # samplers
    dp = true; sig = 0; rows = zeros(Int, 5)
    for p in 0:999
        o, sg = draw_plast_pair(GS_SEED, 0, 1, p)
        o2, _ = S952Core.draw_row_from(att -> SC.derive_u32("S95-2b:plast_row", GS_SEED, 0, 1, p, att))
        u = SC.derive_u32("S95-2b:plast_sign", GS_SEED, 0, 1, p)
        dp &= o == o2 && sg == ((u >> 31) == 0 ? 1 : -1); sig += sg; rows[o] += 1
    end
    t("draw_plast_pair: hand recompute (1000 pairs), all rows reached, sigma balance |sum| <= 100", dp && all(>(0), rows) && abs(sig) <= 100)
    say("    rows $(rows), sum sigma $sig")
    sh = [yoked_mod_shift(GS_SEED, 0, k) for k in 1:2000]
    t("yoked_mod_shift in 1..54 (2000 slots), hand recompute, never 0",
      all(1 .<= sh .<= 54) && all(sh[k] == 1 + Int(SC.derive_u32("S95-2b:yoked_mod_shift", GS_SEED, 0, k) % UInt32(54)) for k in 1:2000))
    say("    distinct shifts $(length(unique(sh))) / 54")
    t("draw_plast_pair: tag_prefix separates the streams",
      [draw_plast_pair(GS_SEED, 0, 1, p) for p in 0:20] != [draw_plast_pair(GS_SEED, 0, 1, p; tag_prefix = "S95-2b:x") for p in 0:20])
    t("row_flippable_counts: W_ZERO -> (32,32,32,32,32); |bias| = 100 rows -> 0",
      row_flippable_counts(W_ZERO) == (32, 32, 32, 32, 32) &&
      row_flippable_counts(ntuple(k -> (k - 1) % 6 + 1 == 6 ? Int16(100) : Int16(0), 30)) == (0, 0, 0, 0, 0))
    return res
end

# ================================================================ in-place vs deepcopy reference
snap(s, w, inp, out, sp, ps) = (s, copy(w.A), copy(w.B), copy(w.C), (w.port.reservoir, w.port.inflow, w.port.outflow),
                                (w.t, w.born, w.died), inp, out, sp, ps)
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && reinterpret(UInt64, a) == reinterpret(UInt64, b)
function snap_eq(x, y)
    x[1] == y[1] || return false
    (bits_eq(x[2], y[2]) && bits_eq(x[3], y[3]) && x[4] == y[4]) || return false
    all(k -> x[5][k] === y[5][k], 1:3) || return false
    (x[6] == y[6] && x[7] == y[7] && x[8] == y[8]) || return false
    (x[9] === nothing) == (y[9] === nothing) || return false
    (x[9] === nothing || SC.same_rec(x[9], y[9])) || return false
    return x[10] === y[10]
end
function metrics_eq(a::SC.Metrics, b::SC.Metrics)
    for f in fieldnames(SC.Metrics)
        x = getfield(a, f); y = getfield(b, f)
        if x isa Vector{Float64}; bits_eq(x, y) || return false
        elseif x isa Float64; x === y || return false
        else; x == y || return false
        end
    end
    return true
end
ep_eq(a::SC.EpResult, b::SC.EpResult) =
    a.steps == b.steps && length(a.spores) == length(b.spores) && all(SC.same_rec(x, y) for (x, y) in zip(a.spores, b.spores)) &&
    a.deferred == b.deferred && a.vis_rec == b.vis_rec && a.max_cons_err === b.max_cons_err && metrics_eq(a.metrics, b.metrics) &&
    a.final_digest == b.final_digest
result_eq(a::PlastEpResult, b::PlastEpResult) =
    ep_eq(a.ep, b.ep) && all(getfield(a, f) == getfield(b, f) for f in fieldnames(PlastEpResult) if f !== :ep)

# A case: (name, W_gen, vision_mode, plast_mode, keyword arguments)
run_case(buf, env, c; obs = nothing) = run_plast_episode!(buf, env, c[1], c[2], NC8, c[3], c[4]; c[5]..., obs = obs)
run_case_ref(env, c; obs = nothing) = run_plast_deepcopy_ref(env, c[1], c[2], NC8, c[3], c[4]; c[5]..., obs = obs)
function compare_inplace(buf, env, c, snaps)
    k = Ref(0); bad = Ref(0); first_bad = Ref(-1)
    r = run_case(buf, env, c; obs = (s, w, inp, out, sp, ps) -> begin
        k[] += 1
        ok = k[] <= length(snaps) && snap_eq(snap(s, w, inp, out, sp, ps), snaps[k[]])
        ok || (bad[] += 1; first_bad[] < 0 && (first_bad[] = s))
    end)
    return (r = r, steps_ok = k[] == length(snaps), bad = bad[], first_bad = first_bad[])
end
function bit_eq_check(buf, env, c)
    snaps = Any[]
    rr = run_case_ref(env, c; obs = (s, w, inp, out, sp, ps) -> push!(snaps, snap(s, w, inp, out, sp, ps)))
    cc = compare_inplace(buf, env, c, snaps)
    return (eq = cc.steps_ok && cc.bad == 0 && result_eq(cc.r, rr), ref = rr, inpl = cc.r, snaps = snaps, bad = cc.bad,
            first_bad = cc.first_bad)
end
function digest_plast_step!(ctx, ps::PlastStep)
    SHA.update!(ctx, Vector{UInt8}(string(ps.action)))
    SHA.update!(ctx, reinterpret(UInt8, collect(ps.W_soma)))
    SHA.update!(ctx, reinterpret(UInt8, Int64[ps.p, ps.phase, ps.o_star, ps.sigma, ps.x0..., ps.d1, ps.d2, ps.M_1, ps.M_2, ps.dc,
                                               ps.dm_q, ps.c_det..., ps.upkeep_ok, ps.budget_ok, ps.pair_upkeep_ok, ps.pair_budget_ok,
                                               ps.kc_death_step, ps.mod_sign, ps.pair_end, ps.updated_now, ps.fade_count,
                                               ps.skip_budget_count, ps.update_count, ps.applied_pairs, ps.kc_deaths]))
    return ctx
end
function step_digest(f)
    ctx = SHA.SHA256_CTX()
    r = f((s, w, inp, out, sp, ps...) -> (SC.digest_step!(ctx, s, w, inp, out, sp); isempty(ps) || digest_plast_step!(ctx, ps[1])))
    ep = r isa PlastEpResult ? r.ep : r
    return (bytes2hex(SHA.digest!(ctx)), ep.steps, length(ep.spores), ep.final_digest, r isa PlastEpResult ? r.plast_digest : "")
end
const ORDER = ["W_ZERO_C8_OFF", "W_ZERO_C8_LIVE", "W_ZERO_C8_PERT_ONLY", "W_REF_TRACK_C8_OFF", "W_REF_TRACK_C8_LIVE", "NOCTL_C4"]
function run_named(buf, env, name, obs)
    name == "NOCTL_C4" && return SC.run_episode!(buf, env, NOCTL_ARM; obs = obs)
    W = startswith(name, "W_ZERO") ? W_ZERO : W_REF_TRACK
    pm = endswith(name, "_OFF") ? :off : endswith(name, "_PERT_ONLY") ? :pert_only : :live
    return run_plast_episode!(buf, env, name, W, NC8, :live, pm; obs = obs)
end
arm_digests(env, order, buf) = Dict(n => step_digest(obs -> run_named(buf, env, n, obs)) for n in order)
collect_steps(f) = (v = Tuple{Int,NTuple{7,Int},PlastStep,Bool}[]; r = f((s, w, inp, out, sp, ps) -> push!(v, (s, out, ps, sp !== nothing))); (r, v))

# ================================================================ --mode gs_inplace
const FADE_STEPS = (201, 202, 205, 410)       # synthetic B_pre_kc = KC_LIFE*8 - 2^-1000 (NC-P22 (1))
const FADE_EDGE = 300                         # synthetic B_pre_kc = KC_LIFE*8 exactly: paid, no fade
const BUDGET_STEPS = 150:160                  # synthetic !has_budget (NC-P22 (3))
function gs_inplace(; expected_plast_sha = nothing)
    say("== S95-2b GS-INPLACE (synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    verify_contracts!(; expected_plast_sha = expected_plast_sha)
    say("contracts: core/matter.jl, core/jsmath.jl, s95_0_core.jl, port_mapping_contract.toml, species_aue_2d.toml, s95_2_core.jl, species_aue_2d_p2b.toml sha256 match")
    say("  species_aue_2d_p2b_plast.toml sha256 ", sha_file(PC.PATH_SPECIES_PLAST), expected_plast_sha === nothing ? " (fields checked)" : " (== frozen, fields checked)")
    config_from_toml()
    say("config: dev_predictions.toml [representation] / [gates] / [seeds] / [unchanged_refs] / [meta] match the code constants")
    v1 = TOML.parsefile(PC.PATH_SPECIES_V1); t0 = TOML.parsefile(PC.PATH_SPECIES_PLAST)
    tam(f) = (t = deepcopy(t0); f(t); caught(() -> check_plast_fields(t, v1), "CONTRACT"))
    contract_nc = caught(() -> verify_contracts!(; expected_plast_sha = "0"^64), "CONTRACT") &&
                  caught(() -> verify_contracts!(; plast_path = PC.PATH_SPECIES_P2B), "CONTRACT") &&
                  tam(t -> t["species_id"] = "AUE-2D-Spatial-P21-ContLin30") && tam(t -> t["spec_version"] = "0.2.0") &&
                  tam(t -> t["derived_from"] = "AUE-2D-Spatial-P21") && tam(t -> t["derived_from_sha256"] = "0"^64) &&
                  tam(t -> t["mapping_spec_hash"] = "0"^64) && tam(t -> t["allowed_organ_types"] = ["spatial_cont_lin30"]) &&
                  tam(t -> t["phenomenal_claim"] = "certified") && tam(t -> t["ports"]["inputs"] = ["s_E"]) &&
                  tam(t -> t["budget"]["ops_per_step"] = 50) && tam(t -> t["dormancy"]["max_slots"] = 5) &&
                  tam(t -> t["substrate"] = "x") && tam(t -> delete!(t, "individual_boundary")) && length(PC.UNCHANGED) == 7 &&
                  !tam(t -> nothing)
    verify_contracts!(; expected_plast_sha = expected_plast_sha)
    say("  NC: wrong plast sha256, wrong species file and 12 single-field tampers refused, the untouched copy accepted: $contract_nc")
    say("-- unit tests")
    ut = unit_tests()
    ut_ok = all(last, ut)
    env = SC.make_env(guard_seed(GS_SEED, :gs), 0)
    say("env: d = $(join(SC.DIR_NAMES[d] for d in env.dirs)), center(0) = $(env.centers[1]), init body $(SC.init_body_sites(env.dirs[1]))")
    buf = SC.SimBuf()
    donor = SC.make_donor(env; buf = buf)
    yk = SC.YokedInput(donor.vis_rec, SC.yoked_shift(env.seed, env.g, 1))
    live0 = run_plast_episode!(buf, env, "W_ZERO_C8_LIVE", W_ZERO, NC8, :live, :live)
    shift = yoked_mod_shift(GS_SEED, 0, 1)
    replay = [live0.mod_seq[mod(p + shift, N_PAIRS)+1] for p in 0:N_PAIRS-1]
    lowb(w) = (i = SC.init_body_sites(env.dirs[1])[2]; w.A[i] += w.B[i] - 0.25; w.B[i] = 0.25; w)
    b020(w) = (for i in SC.init_body_sites(env.dirs[1]); w.A[i] += w.B[i] - 0.2; w.B[i] = 0.2; end; w)
    ovr(s, b) = s in FADE_STEPS ? SC.sub_d!(SC.bf(SC.KC_LIFE * NC8), 2.0^-1000) : s == FADE_EDGE ? SC.bf(SC.KC_LIFE * NC8) : b
    nobud(s) = !(s in BUDGET_STEPS)
    cases = [("W_ZERO_C8_OFF", W_ZERO, :live, :off, (;)), ("W_ZERO_C8_LIVE", W_ZERO, :live, :live, (;)),
             ("W_ZERO_C8_PERT_ONLY", W_ZERO, :live, :pert_only, (;)), ("W_ZERO_C8_YOKED_MOD", W_ZERO, :live, :yoked_mod, (; mod_replay = replay)),
             ("W_REF_TRACK_C8_OFF", W_REF_TRACK, :live, :off, (;)), ("W_REF_TRACK_C8_LIVE", W_REF_TRACK, :live, :live, (;)),
             ("W_REF_TRACK_C8_LIVE/YOKEDVIS", W_REF_TRACK, :yoked, :live, (; yoked = yk)),
             ("LOWB_INIT_C8_LIVE", W_ZERO, :live, :live, (; force_init_body_fn = lowb)),
             ("FADE_INJECT_C8_LIVE", W_ZERO, :live, :live, (; upkeep_override_fn = ovr)),
             ("BUDGET_INJECT_C8_LIVE", W_ZERO, :live, :live, (; has_budget_fn = nobud)),
             ("B020_INIT_C8_LIVE", W_ZERO, :live, :live, (; force_init_body_fn = b020))]
    say("-- in-place vs deepcopy reference (all steps, full physical + plasticity state, every spore record)")
    say("   YOKED_MOD replay = W_ZERO_C8_LIVE mod_seq shifted by yoked_mod_shift = $shift")
    res = Dict{String,Any}()
    for c in cases
        r = bit_eq_check(buf, env, c); res[c[1]] = r
        p = r.ref
        say(@sprintf("  %-28s steps %4d spores %3d track %4d applied %2d upd %2d fade %d skip %2d kcd %2d mod(+,0,-) %s  bit_eq %s%s",
                     c[1], p.ep.steps, length(p.ep.spores), p.ep.metrics.track, p.applied_pairs, p.update_count, p.fade_count,
                     p.skip_budget_count, p.kc_deaths, string((count(==(1), p.mod_seq), count(==(0), p.mod_seq), count(==(-1), p.mod_seq))),
                     r.eq, r.eq ? "" : "  (first mismatch at step $(r.first_bad), $(r.bad) steps)"))
    end
    all_eq = all(r.eq for r in values(res))
    nsettle = sum(length(r.ref.ep.spores) for r in values(res))
    say("bit_eq all $(length(cases)) cases = $all_eq; settlements verified at 2400 bits in both engines: $nsettle")

    say("-- plasticity semantics on the in-place trajectories")
    chk = Pair{String,Bool}[]
    t(name, ok) = (push!(chk, name => ok); say(@sprintf("  %-86s %s", name, ok ? "PASS" : "FAIL")))
    # :off == the frozen S95-2 engine bit for bit, and never touches the pair state
    xo = step_digest(obs -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :off; obs = (s, w, i, o, sp, ps) -> obs(s, w, i, o, sp)))
    xc = step_digest(obs -> S952Core.run_cont_episode!(buf, env, "x", W_ZERO, NC8, :live; obs = obs))
    xro = step_digest(obs -> run_plast_episode!(buf, env, "x", W_REF_TRACK, NC8, :live, :off; obs = (s, w, i, o, sp, ps) -> obs(s, w, i, o, sp)))
    xrc = step_digest(obs -> S952Core.run_cont_episode!(buf, env, "x", W_REF_TRACK, NC8, :live; obs = obs))
    t("identity: :off (W_ZERO, W_REF_TRACK; n_cost 8) == frozen S952Core.run_cont_episode! step digests", xo[1:4] == xc[1:4] && xro[1:4] == xrc[1:4])
    _, vo = collect_steps(obs -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :off; obs = obs))
    t(":off: pair state never touched (p = -1, phase 0, d1 = d2 = M = 0, no pair end, W_soma == W_gen)",
      all(ps.p == -1 && ps.phase == 0 && ps.d1 == 0 && ps.d2 == 0 && ps.M_1 == 0 && ps.M_2 == 0 && !ps.pair_end && ps.dc == 0 &&
          ps.dm_q == 0 && ps.W_soma == W_ZERO && ps.action in (:updated, :frozen_on_death) for (_, _, ps, _) in vo) &&
      res["W_ZERO_C8_OFF"].ref.applied_pairs == 0)
    # :pert_only: W fixed, same (o*, sigma) as :live, and the engine-level d1 - d2 == 9 sigma on W = 0 (NC-P21 (1))
    rp, vp = collect_steps(obs -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :pert_only; obs = obs))
    rl = res["W_ZERO_C8_LIVE"].inpl
    both = [p for p in 1:N_PAIRS if rp.pair_ostar[p] != 0 && rl.pair_ostar[p] != 0]
    t(":pert_only: W_soma == W_gen, 0 updates, mod_seq all 0; (o*, sigma) == :live on the $(length(both)) shared pairs",
      rp.W_soma_final == W_ZERO && rp.update_count == 0 && all(==(0), rp.mod_seq) && !isempty(both) &&
      all(rp.pair_ostar[p] == rl.pair_ostar[p] && rp.pair_sigma[p] == rl.pair_sigma[p] for p in both))
    pe = [(ps.d1 - ps.d2, ps.sigma) for (_, _, ps, _) in vp if ps.pair_end]
    t("NC-P21(1) engine, W = 0 :pert_only: every pair end has d1 - d2 == 9 sigma ($(length(pe)) pairs)",
      length(pe) == rp.applied_pairs > 0 && all(d == 9sg for (d, sg) in pe))
    # s >= 990: c == c_det, dc == 0, no perturbation and no update (on every run alive past 990)
    tail_ok = true; n_tail = 0
    for (nm, W, pm) in (("PO", W_ZERO, :pert_only), ("LIVE", W_ZERO, :live), ("RT", W_REF_TRACK, :live), ("RTO", W_REF_TRACK, :off))
        _, v = collect_steps(obs -> run_plast_episode!(buf, env, nm, W, NC8, :live, pm; obs = obs))
        w989 = nothing
        for (s, out, ps, _) in v
            s == 989 && (w989 = ps.W_soma)
            if s >= 990
                n_tail += 1
                tail_ok &= ps.phase == 0 && ps.dc == 0 && out[1:5] == ps.c_det && ps.p == -1 && !ps.pair_end && ps.W_soma == w989 &&
                           ps.dm_q == 0
            end
        end
    end
    t("NC-P21(3) s = 990..999: c == c_det, dc == 0, dm not accumulated, W_soma unchanged ($n_tail tail steps)", tail_ok && n_tail >= 10)
    # the 3-factor update recomputed by hand on the live runs; mod_sign from M_1 - M_2 with the deadband
    upd_ok = true; n_upd = 0; nz_pert = 0
    for (nm, W) in (("L0", W_ZERO), ("LR", W_REF_TRACK))
        _, v = collect_steps(obs -> run_plast_episode!(buf, env, nm, W, NC8, :live, :live; obs = obs))
        prev = W
        for (s, out, ps, _) in v
            ps.dc != 0 && (nz_pert += 1)
            if ps.pair_end
                upd_ok &= ps.mod_sign == mod_from_diff(ps.M_1 - ps.M_2) && ps.x0[6] == 1
                if ps.updated_now
                    n_upd += 1
                    exp = ntuple(k -> begin
                                     o = (k - 1) ÷ 6 + 1; j = (k - 1) % 6 + 1
                                     o == ps.o_star ? Int16(clamp(Int(prev[k]) + pair_update_delta(ps.mod_sign, ps.x0[j], ps.d1, ps.d2), -1024, 1024)) : prev[k]
                                 end, 30)
                    upd_ok &= ps.W_soma == exp && ps.mod_sign != 0
                else
                    upd_ok &= ps.W_soma == prev
                end
            else
                upd_ok &= ps.W_soma == prev
            end
            prev = ps.W_soma
        end
    end
    t("live update == hand recompute on row o* only (x0 fixed at the pair start); W unchanged off pair ends ($n_upd updates)",
      upd_ok && n_upd > 0)
    # YOKED_MOD: replayed signs applied, never its own M_1 - M_2
    ry = res["W_ZERO_C8_YOKED_MOD"].inpl
    t("YOKED_MOD: recorded mod_seq == replay on every reached pair, 0 elsewhere",
      all(ry.mod_seq[p] == (ry.pair_ostar[p] != 0 && p <= ry.applied_pairs ? replay[p] : 0) for p in 1:N_PAIRS) && ry.applied_pairs > 0)
    # NC-P22 (1) fade, (3) budget, (2) natural kc deaths without fade, (4) death
    rf, vf = collect_steps(obs -> run_plast_episode!(buf, env, "F", W_ZERO, NC8, :live, :live; upkeep_override_fn = ovr, obs = obs))
    prev = W_ZERO; fade_ok = true; nf = 0; changed = 0; fade_pairs = Set{Int}()
    for (s, out, ps, _) in vf
        if s in FADE_STEPS
            nf += 1; push!(fade_pairs, ps.p)
            exp = fade_toward_gen(prev, W_ZERO)
            fade_ok &= ps.action === :faded_on_upkeep_shortfall && !ps.upkeep_ok && !ps.pair_upkeep_ok && ps.W_soma == exp && !ps.updated_now
            exp != prev && (changed += 1)
        elseif s == FADE_EDGE
            fade_ok &= ps.action === :updated && ps.upkeep_ok
        else
            fade_ok &= ps.action === :updated || (ps.action === :frozen_on_death && s == vf[end][1])
        end
        ps.pair_end && ps.p in fade_pairs && (fade_ok &= !ps.updated_now && !ps.pair_upkeep_ok)
        prev = ps.W_soma
    end
    t("NC-P22(1) B_pre_kc = 0.016 - 2^-1000: FadedOnUpkeepShortfall, 7/8 fade, pair-end update skipped; 0.016 exactly: paid",
      fade_ok && nf == length(FADE_STEPS) && rf.fade_count == nf && changed >= 1)
    say("    fade steps $(collect(FADE_STEPS)) all alive: $(nf == length(FADE_STEPS)); fades that moved W_soma: $changed")
    rb, vb = collect_steps(obs -> run_plast_episode!(buf, env, "B", W_ZERO, NC8, :live, :live; has_budget_fn = nobud, obs = obs))
    prev = W_ZERO; bud_ok = true; nb = 0; bpairs = Set{Int}()
    for (s, out, ps, _) in vb
        if s in BUDGET_STEPS
            nb += 1; push!(bpairs, ps.p)
            bud_ok &= ps.action === :skipped_on_budget && !ps.pair_budget_ok && ps.W_soma == prev && ps.fade_count == 0
        end
        ps.pair_end && ps.p in bpairs && (bud_ok &= !ps.updated_now)
        prev = ps.W_soma
    end
    t("NC-P22(3) !has_budget: SkippedOnBudget, no fade, no update, pair-end update skipped ($nb steps)",
      bud_ok && nb == length(BUDGET_STEPS) && rb.skip_budget_count == nb && rb.fade_count == 0)
    nkd = 0; kd_ok = true
    for c in cases
        c[1] in ("FADE_INJECT_C8_LIVE",) && continue
        _, v = collect_steps(obs -> run_case(buf, env, c; obs = obs))
        for (s, out, ps, _) in v
            if ps.kc_death_step > 0 && ps.action !== :frozen_on_death
                nkd += 1; kd_ok &= ps.upkeep_ok && ps.action !== :faded_on_upkeep_shortfall
            end
        end
    end
    t("NC-P22(2) natural: steps with kc_upkeep! deaths and a live body never fade ($nkd steps)", kd_ok && nkd > 0)
    # every run that dies: the last step is FrozenOnDeath, W_soma / counters as at the previous step, no spore, no pair end
    dth_ok = true; ndth = 0
    for c in cases
        rr, v = collect_steps(obs -> run_case(buf, env, c; obs = obs))
        rr.ep.steps < SC.T_GEN || continue
        ndth += 1
        s, _, ps, hassp = v[end]; pv = length(v) >= 2 ? v[end-1][3] : nothing
        pW = pv === nothing ? c[2] : pv.W_soma
        dth_ok &= ps.action === :frozen_on_death && ps.W_soma == pW && !hassp && !ps.pair_end && !ps.updated_now &&
                  (pv === nothing || (ps.fade_count == pv.fade_count && ps.update_count == pv.update_count &&
                                      ps.skip_budget_count == pv.skip_budget_count)) &&
                  count(x -> x[3].action === :frozen_on_death, v) == 1 && rr.W_soma_final == pW && length(v) == rr.ep.steps
    end
    t("NC-P22(4) !alive_post: FrozenOnDeath only at the last step, no fade / update / spore ($ndth dying runs)", dth_ok && ndth >= 3)
    sem_ok = all(last, chk)

    say("-- arm order reversal on one shared buffer: $(ORDER) vs reverse")
    sh = SC.SimBuf()
    dfwd = arm_digests(env, ORDER, sh); drev = arm_digests(env, reverse(ORDER), sh)
    rev_eq = all(dfwd[n] == drev[n] for n in ORDER)
    distinct = length(unique(first(dfwd[n]) for n in ORDER)) == length(ORDER)
    for n in ORDER
        say(@sprintf("  %-22s %s  steps %4d spores %3d  fwd==rev %s", n, dfwd[n][1][1:16], dfwd[n][2], dfwd[n][3], dfwd[n] == drev[n]))
    end
    say("arm_order_reversal_eq = $rev_eq  ($(length(ORDER)) arm digests distinct: $distinct)")

    say("-- negative controls")
    c_live = cases[2]
    sn = deepcopy(res["W_ZERO_C8_LIVE"].snaps); j = cld(length(sn), 2)
    sn[j][2][1] = reinterpret(Float64, reinterpret(UInt64, sn[j][2][1]) ⊻ 0x1)
    cc = compare_inplace(buf, env, c_live, sn)
    nc1 = cc.bad == 1 && cc.first_bad == sn[j][1]
    say("  NC: one flipped bit of A in the reference at step $(sn[j][1]) found at exactly that step: $nc1")
    sn = deepcopy(res["W_ZERO_C8_LIVE"].snaps); j2 = cld(length(sn), 3); ps = sn[j2][10]
    Wt = collect(ps.W_soma); Wt[7] = Wt[7] ⊻ Int16(1)
    sn[j2] = (sn[j2][1:9]..., PlastStep(ps.action, Tuple(Wt), (getfield(ps, f) for f in fieldnames(PlastStep)[3:end])...))
    cc = compare_inplace(buf, env, c_live, sn)
    nc1b = cc.first_bad == sn[j2][1] && cc.bad >= 1
    say("  NC: one flipped bit of W_soma in the reference at step $(sn[j2][1]) found at that step: $nc1b")
    gs_refused = [959301, 959304, 953001, 953016, 953024, 959305, 959308, 959994, 959997, 959201, 952001, 951001, 950001, 959999, 1600]
    nc2 = all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD"), gs_refused) &&
          all(s -> caught(() -> guard_seed(s, :dev), "SEED-GUARD"), [953001, 959305, 959994, GS_SEED]) &&
          guard_seed(GS_SEED, :gs) == GS_SEED
    say("  NC: seed guard refuses $(gs_refused) in gs mode and eval / reserve / GS seeds in dev mode: $nc2")
    e(f) = caught(f, "ENGINE") || caught(f, "LIN30")
    rp55 = zeros(Int, N_PAIRS)
    nc3 = e(() -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :foo)) &&
          e(() -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :yoked_mod)) &&
          e(() -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :live; mod_replay = rp55)) &&
          e(() -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :yoked_mod; mod_replay = zeros(Int, 54))) &&
          e(() -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :yoked_mod; mod_replay = setindex!(copy(rp55), 2, 9))) &&
          e(() -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :yoked_mod; mod_replay = Int8.(rp55))) &&
          e(() -> run_plast_episode!(buf, env, "x", W_ZERO, 0, :live, :live)) &&
          e(() -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :yoked, :live)) &&
          e(() -> run_plast_episode!(buf, env, "x", W_ZERO, NC8, :live, :live; yoked = yk)) &&
          e(() -> run_plast_episode!(buf, env, "x", Tuple(setindex!(zeros(Int16, 30), Int16(1025), 3)), NC8, :live, :live)) &&
          e(() -> run_plast_deepcopy_ref(env, "x", W_ZERO, NC8, :live, :yoked_mod)) &&
          caught(() -> run_plast_episode!(buf, env, "x", collect(W_ZERO), NC8, :live, :live), "MethodError")
    say("  NC: engines refuse a bad plast_mode, :yoked_mod without / with a bad replay, replay without :yoked_mod, n_cost 0, vision mismatch, |W| 1025, non-tuple W: $nc3")
    maxerr = maximum(r.ref.ep.max_cons_err for r in values(res))
    pass = contract_nc && ut_ok && all_eq && sem_ok && rev_eq && distinct && nc1 && nc1b && nc2 && nc3 && maxerr < 1e-9
    say(@sprintf("max conservation error %.3e (< 1e-9)", maxerr))
    say("GS-INPLACE: ", pass ? "PASS" : "FAIL")
    return (pass = pass, nsettle = nsettle)
end

# ================================================================ --mode run (once, after the freeze)
function verify_freeze()
    isfile(FREEZE) || error("FREEZE: $FREEZE missing")
    lines = filter(l -> !isempty(strip(l)) && !startswith(strip(l), "#"), readlines(FREEZE))
    seen = Dict{String,String}()
    for l in lines
        m = match(r"^([0-9a-f]{64})  (\S+)$", l); m === nothing && error("FREEZE: malformed line $(repr(l))")
        p = joinpath(LAB, m[2]); isfile(p) || error("FREEZE: $(m[2]) missing")
        sha_file(p) == m[1] || error("FREEZE: sha256 of $(m[2]) differs from the frozen $(m[1])")
        say("FREEZE OK  $(m[2])"); seen[m[2]] = m[1]
    end
    for r in FREEZE_REQUIRED; haskey(seen, r) || error("FREEZE: $r not frozen"); end
    return seen[PLAST_REL]
end
summ(r::SC.EpResult) = (spores = length(r.spores), track = r.metrics.track, steps = r.steps, err = r.max_cons_err,
                        digest = r.final_digest, deferred = r.deferred)
summ(r::PlastEpResult) = summ(r.ep)
const DEV_ORDER = ["W_ZERO_C8_OFF", "W_ZERO_C8_LIVE", "W_REF_TRACK_C8", "NOCTL_C4"]
function run_dev()
    isfile(DEV_OUT) && error("DEV-ONCE: $DEV_OUT exists; the dev seeds are run once only")
    say("== S95-2b dev (CONT_LIN30 + Antithetic 3-factor lifetime plasticity), seeds $(DEV_SEEDS), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    d0_pass = false; d1_pass = false; d2_pass = false; reasons = String[]
    pr = nothing
    try
        plast_sha = verify_freeze()
        pr = config_from_toml()
        gs = gs_inplace(; expected_plast_sha = plast_sha)
        gs.pass || error("GS-INPLACE failed")
        for s in DEV_SEEDS; guard_seed(s, :dev); end
        buf = SC.SimBuf(); tab = Dict{Tuple{Int,String},Any}()
        for seed in DEV_SEEDS
            env = SC.make_env(seed, 0)
            tab[(seed, "W_ZERO_C8_OFF")] = summ(run_plast_episode!(buf, env, "W_ZERO_C8_OFF", W_ZERO, NC8, :live, :off))
            tab[(seed, "W_ZERO_C8_LIVE")] = summ(run_plast_episode!(buf, env, "W_ZERO_C8_LIVE", W_ZERO, NC8, :live, :live))
            tab[(seed, "W_REF_TRACK_C8")] = summ(run_plast_episode!(buf, env, "W_REF_TRACK_C8", W_REF_TRACK, NC8, :live, :off))
            tab[(seed, "NOCTL_C4")] = summ(SC.run_episode!(buf, env, NOCTL_ARM))
        end
        say("\n== per seed x policy (Gen 0, 1 individual, 1000 steps)")
        for seed in DEV_SEEDS, n in DEV_ORDER
            x = tab[(seed, n)]
            say(@sprintf("%d %-15s spores_paid %3d  track_steps %4d  steps %4d  deferred %d  max_cons_err %.3e  final_digest %s",
                         seed, n, x.spores, x.track, x.steps, x.deferred, x.err, x.digest))
        end
        S(n) = sum(tab[(s, n)].spores for s in DEV_SEEDS); T(n) = sum(tab[(s, n)].track for s in DEV_SEEDS)
        say("\n== 4-seed totals")
        for n in DEV_ORDER
            say(@sprintf("%-15s spores_paid %4d  track_steps %5d  max_cons_err %.3e", n, S(n), T(n), maximum(tab[(s, n)].err for s in DEV_SEEDS)))
        end
        maxerr = maximum(x.err for x in values(tab))
        d0_pass = gs.pass && maxerr < pr["gates"]["max_cons_err"]
        zo = [tab[(s, "W_ZERO_C8_OFF")].spores for s in DEV_SEEDS]; zl = [tab[(s, "W_ZERO_C8_LIVE")].spores for s in DEV_SEEDS]
        d1_pass = count(>=(1), zo) >= pr["gates"]["min_zero_c8_off_nonempty_seeds"] &&
                  count(>=(1), zl) >= pr["gates"]["min_zero_c8_live_nonempty_seeds"]
        S_ref = S("W_REF_TRACK_C8"); T_ref = T("W_REF_TRACK_C8"); S_noctl = S("NOCTL_C4"); T_noctl = T("NOCTL_C4")
        hn = pr["gates"]["headroom_num"]; hd = pr["gates"]["headroom_den"]
        d2_pass = (S_ref > 0) && (T_ref > 0) && (hd * S_noctl < hn * S_ref) && (hd * T_noctl < hn * T_ref)
        say(@sprintf("\nD0 (GS-INPLACE, contracts, conservation %.3e < 1e-9): %s", maxerr, d0_pass ? "PASS" : "FAIL"))
        say("D1 (spores_paid >= 1 on 4/4 seeds; W_ZERO_C8_OFF $(zo), W_ZERO_C8_LIVE $(zl)): ", d1_pass ? "PASS" : "FAIL")
        say("D2 (S_ref $S_ref > 0, T_ref $T_ref > 0, 10*S_noctl $(10S_noctl) < 7*S_ref $(7S_ref), 10*T_noctl $(10T_noctl) < 7*T_ref $(7T_ref)): ",
            d2_pass ? "PASS" : "FAIL")
        S_ref > 0 && say(@sprintf("    descriptive: S_noctl / S_ref = %.4f, T_noctl / T_ref = %s", S_noctl / S_ref,
                                  T_ref > 0 ? @sprintf("%.4f", T_noctl / T_ref) : "undefined"))
        d1_pass || push!(reasons, "D1: W_ZERO_C8 (:off or :live) empty on some seed")
        d2_pass || push!(reasons, "D2: headroom inequality not met")
        d0_pass || push!(reasons, "D0")
    catch e
        push!(reasons, "exception: " * sprint(showerror, e)); d0_pass = false
    end
    if d0_pass                                   # D3 runs after the gate is decided and never changes it
        try; diag(pr); catch e; say("D3 not completed: ", sprint(showerror, e)); end
    end
    verdict = (d0_pass && d1_pass && d2_pass) ? "PROCEED_SPEC" : "STOP_REDESIGN"
    say("\nverdict = $verdict", isempty(reasons) ? "" : "  [" * join(reasons, "; ") * "]")
    mkpath(OUT_DIR); write(DEV_OUT, String(take!(copy(LOG))))
    say("written $DEV_OUT")
end

# Fisher-Yates over the 55 pair slots with a seed-fixed exact-rejection draw (tag "S95-2b:dev_shuf").
function shuffle_mod(seq::Vector{Int}, seed)
    v = copy(seq)
    for i in N_PAIRS:-1:2
        j = 0
        for att in 0:63
            u = SC.derive_u32("S95-2b:dev_shuf", seed, i, att)
            r = (UInt64(1) << 32) % UInt64(i)                     # reject the top r values: u < 2^32 - r is unbiased
            UInt64(u) < (UInt64(1) << 32) - r && (j = Int(UInt64(u) % UInt64(i)) + 1; break)
        end
        j == 0 && error("SHUF: 64 rejections in a row")
        v[i], v[j] = v[j], v[i]
    end
    sort(v) == sort(seq) || error("SHUF: not a permutation")
    return v
end
wstats(W::Lin30) = (diag = sum(Int(W[lin_idx(d, d)]) for d in 1:4) / 4, bias = sum(Int(W[lin_idx(d, 6)]) for d in 1:4) / 4,
                    retract = Int(W[lin_idx(5, 6)]))

# D3: descriptive only, does not enter the verdict; no constant is tuned on it.
function diag(pr)
    say("\n== D3 descriptive: single generation, W_0 = 0, n_cost 8, seeds $(DEV_SEEDS)")
    buf = SC.SimBuf(); arms = ["LIVE_PLAST", "SHUF_MOD_PLAST", "PERT_ONLY", "ZERO_C8"]
    R = Dict{Tuple{Int,String},PlastEpResult}()
    for seed in DEV_SEEDS
        env = SC.make_env(guard_seed(seed, :dev), 0)
        live = run_plast_episode!(buf, env, "LIVE_PLAST", W_ZERO, NC8, :live, :live)
        R[(seed, "LIVE_PLAST")] = live
        R[(seed, "SHUF_MOD_PLAST")] = run_plast_episode!(buf, env, "SHUF_MOD_PLAST", W_ZERO, NC8, :live, :yoked_mod;
                                                         mod_replay = shuffle_mod(live.mod_seq, seed))
        R[(seed, "PERT_ONLY")] = run_plast_episode!(buf, env, "PERT_ONLY", W_ZERO, NC8, :live, :pert_only)
        R[(seed, "ZERO_C8")] = run_plast_episode!(buf, env, "ZERO_C8", W_ZERO, NC8, :live, :off)
    end
    for seed in DEV_SEEDS, a in arms
        r = R[(seed, a)]; ws = wstats(r.W_soma_final)
        say(@sprintf("%d %-15s spores %3d track %4d steps %4d applied %2d upd %2d elig_nz %2d mod(+,0,-) %s diag %+.2f bias %+.2f retract %+d flippable %s last_update_pair %s",
                     seed, a, length(r.ep.spores), r.ep.metrics.track, r.ep.steps, r.applied_pairs, r.update_count, count(r.pair_elig_nz),
                     string((count(==(1), r.mod_seq), count(==(0), r.mod_seq), count(==(-1), r.mod_seq))), ws.diag, ws.bias, ws.retract,
                     string(row_flippable_counts(r.W_soma_final)), string(r.last_update_pair)))
        say("    W_soma_final = ", string(Int.(collect(r.W_soma_final))), "  kc_deaths $(r.kc_deaths)  fade $(r.fade_count)  skip $(r.skip_budget_count)")
    end
    tot = N_PAIRS * length(DEV_SEEDS)
    elig = sum(count(R[(s, "LIVE_PLAST")].pair_elig_nz) for s in DEV_SEEDS)
    nzm = sum(count(!=(0), R[(s, "LIVE_PLAST")].mod_seq) for s in DEV_SEEDS)
    app = sum(R[(s, "LIVE_PLAST")].applied_pairs for s in DEV_SEEDS)
    sp(a) = sum(length(R[(s, a)].ep.spores) for s in DEV_SEEDS)
    md(a) = sum(wstats(R[(s, a)].W_soma_final).diag for s in DEV_SEEDS) / length(DEV_SEEDS)
    pv = pr["predicted_verdict"]
    say(@sprintf("D3 4-seed totals: spores LIVE %d SHUF %d PERT_ONLY %d ZERO_C8 %d; mean diag LIVE %+.3f SHUF %+.3f",
                 sp("LIVE_PLAST"), sp("SHUF_MOD_PLAST"), sp("PERT_ONLY"), sp("ZERO_C8"), md("LIVE_PLAST"), md("SHUF_MOD_PLAST")))
    say(@sprintf("D3 nonzero_elig_pair_frac = %d/%d = %.4f (predicted >= %.2f: %s); over reached pairs %d/%d",
                 elig, tot, elig / tot, pv["d3_nonzero_elig_pair_frac_min"], elig / tot >= pv["d3_nonzero_elig_pair_frac_min"], elig, app))
    say(@sprintf("D3 nonzero_mod_pair_frac = %d/%d = %.4f (predicted >= %.2f: %s); over reached pairs %d/%d",
                 nzm, tot, nzm / tot, pv["d3_nonzero_mod_pair_frac_min"], nzm / tot >= pv["d3_nonzero_mod_pair_frac_min"], nzm, app))
    say("D3 live_mean_diag_gt_shuf = $(md("LIVE_PLAST") > md("SHUF_MOD_PLAST")) (predicted $(pv["d3_live_mean_diag_gt_shuf"]))")
    say("D3 live_spores_ge_shuf = $(sp("LIVE_PLAST") >= sp("SHUF_MOD_PLAST")) (predicted $(pv["d3_live_spores_ge_shuf"]))")
end

# ================================================================ main
if abspath(PROGRAM_FILE) == @__FILE__
    mode = length(ARGS) == 2 && ARGS[1] == "--mode" ? ARGS[2] : ""
    if mode == "gs_inplace"
        r = gs_inplace()
        mkpath(OUT_DIR); write(GS_OUT, String(take!(copy(LOG))))
        println("written $GS_OUT")
        r.pass || exit(1)
    elseif mode == "run"
        run_dev()
    else
        println(stderr, "usage: julia --project=. dev_check.jl --mode gs_inplace | --mode run"); exit(2)
    end
end
