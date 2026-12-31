# latency_audit_e4c.jl — 凍結済み run_e4c.jl（無改変）に対する単独 GC 有効遅延監査（使い捨て帯 991101..991110 のみ・CAL/TEST 非参照）
# 目的: 本走で並走負荷により発生した単発 26.02 ms スパイクを切り分け、凍結バイナリ自体の実時間性能（>= 1,000,000 歩・全 5 経路 0 bytes・GC 有効 max <= 2.0 ms）を独立検証する。
# phenomenal_claim = :not_certified 固定。
using Printf, Statistics

include(joinpath(@__DIR__, "run_e4c.jl"))

function run_isolated_latency_audit()
    verify_freeze()
    p_cal = Params(2.0, Int64(540), 3.0, 30)
    unit_seeds = collect(Int(CFG["seeds"]["unit_first"]):Int(CFG["seeds"]["unit_last"]))
    bundles = [make_seed_bundle(s) for s in unit_seeds]

    # JIT ウォームアップ（全経路）
    for arm in (E4C, NO_LIQ, NO_STM)
        run_episode(arm, bundles[1].streams[2][ENV_ALIAS], BB_TIGHT, p_cal; audit_alloc = false)
        run_episode(arm, bundles[1].streams[2][ENV_COIN], BB_LOOSE, p_cal; audit_alloc = false)
    end
    GC.gc()

    # 1,080,000 歩の E4C 直接計測（10 seeds x 2 rhos x 6 env-timing x 3 reps x 3000 steps）＋ NO_LIQ/NO_STM で全 5 経路 0x1f 網羅
    COMBOS = ((ENV_ALIAS, BB_TIGHT), (ENV_ALIAS, BB_LOOSE), (ENV_MIXED, BB_TIGHT),
              (ENV_USELESS, BB_TIGHT), (ENV_COIN, BB_TIGHT), (ENV_SIMPLE, BB_TIGHT))

    tot_steps = 0; max_b = 0; max_ms = 0.0; seen = UInt8(0); viol = 0
    ep_max_ms = Float64[]

    # まず NO_LIQ / NO_STM で P_DEAD / P_PRUNE を含む全経路 0x1f を網羅監査
    for (arm, e, bb) in ((NO_LIQ, ENV_ALIAS, BB_TIGHT), (NO_STM, ENV_COIN, BB_LOOSE))
        r = run_episode(arm, bundles[1].streams[2][e], bb, p_cal; audit_alloc = true)
        tot_steps += T
        r.max_b > max_b && (max_b = r.max_b)
        r.max_ms > max_ms && (max_ms = r.max_ms)
        seen |= r.seen
        viol += r.viol + r.ovf + r.rev + r.nf
        push!(ep_max_ms, r.max_ms)
    end

    # E4C 1,080,000 歩直接計測（GC 有効）
    for rep in 1:3, b in bundles, ri in 1:NR, (e, bb) in COMBOS
        r = run_episode(E4C, b.streams[ri][e], bb, p_cal; audit_alloc = true)
        tot_steps += T
        r.max_b > max_b && (max_b = r.max_b)
        r.max_ms > max_ms && (max_ms = r.max_ms)
        seen |= r.seen
        viol += r.viol + r.ovf + r.rev + r.nf
        push!(ep_max_ms, r.max_ms)
    end

    neg_ctrl_b = @allocated zeros(Float64, 64)
    sort!(ep_max_ms)
    p50 = ep_max_ms[clamp(round(Int, 0.50 * length(ep_max_ms)), 1, length(ep_max_ms))]
    p95 = ep_max_ms[clamp(round(Int, 0.95 * length(ep_max_ms)), 1, length(ep_max_ms))]
    p99 = ep_max_ms[clamp(round(Int, 0.99 * length(ep_max_ms)), 1, length(ep_max_ms))]
    pass = (tot_steps >= 1_000_000 && seen == P_ALL && max_b == 0 && max_ms <= Float64(CFG["gates"]["max_step_ms"]) && viol == 0 && neg_ctrl_b > 0)

    println("=== E4c Isolated GC-Enabled Latency Audit (unmodified frozen run_e4c.jl, disposable band 991101..991110) ===")
    @printf("  audited_steps : %d (>= 1,000,000)\n", tot_steps)
    @printf("  paths_seen    : 0x%02x (expected 0x%02x)\n", seen, P_ALL)
    @printf("  max_bytes     : %d (neg_ctrl=%d B)\n", max_b, neg_ctrl_b)
    @printf("  violations    : %d\n", viol)
    @printf("  ep_max_ms     : median=%.4f ms, p95=%.4f ms, p99=%.4f ms, max=%.4f ms (<= %.1f ms)\n",
            p50, p95, p99, max_ms, Float64(CFG["gates"]["max_step_ms"]))
    println("LATENCY AUDIT VERDICT: ", pass ? "PASS" : "FAIL")
    pass || exit(1)
end

run_isolated_latency_audit()
