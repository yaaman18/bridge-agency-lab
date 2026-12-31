# dp_audit_e4a.jl — Stage AT7 E4a r1.4 のシード非参照の厳密検算（仕様 §3.1 / §4 / §2.3）
#   1. 行動規則（n_min = 7, z_act = 2.10, p* = 0.60）の安全歩開放 k = 7
#   2. 公平 50/50 ハブの厳密吸収 DP（400 / 500 訪問で 1 回以上誤 ACT）: 単ハブ 4.2636%、独立 2 ハブ 8.3454%
#   3. NO_STM(2+2) の 2^8 = 256 全列挙: ΔL_val > 0 が 64/256 = 25.0%
#   4. FREE_SPLIT の参考値（MT(12345) の独立モンテカルロ、非ゲート）
#   5. 決定論的収支軌道（安全歩 A/B 交互・ハブ WAIT の FIXED_SMALL_S）: sum(b_base) = 15280、両タイミングで終値一致、
#      TIGHT の最低残高 < LOOSE の最低残高、Int64 保存誤差 0
# 実行: julia experiments/at7_e4a_state_splitting/dp_audit_e4a.jl（run_e4a.jl の U3 からも include して使う）
using Random, Printf, TOML

# run_e4a.jl から読まれたときは、その単一読込の CFG（CFG_RAW 由来）を使い、設定の二度読みをしない
const DP_CFG = isdefined(Main, :CFG_RAW) ? Main.CFG : TOML.parsefile(joinpath(@__DIR__, "e4a_config.toml"))

# 行動規則の独立な写し（run_e4a.jl の choose と U3 で全格子照合する）
function dp_act(k1::Int, k2::Int; cfg = DP_CFG)
    pr = cfg["predictor"]
    k = k1 + k2
    n1, n2 = k1 + 1, k2 + 1
    p = max(n1, n2) / (n1 + n2)
    k >= pr["n_min"] && p - pr["z_act"] * sqrt(p * (1 - p) / (k + 3)) > pr["p_star"]
end

# 訪問 i（1 始まり）はそれまでの i-1 件の観測の計数で ACT / WAIT を決め、WAIT でも y は開示される。初回 ACT で吸収。
function dp_absorb(N::Int)
    d = zeros(Float64, N + 2); d[1] = 1.0
    ab = 0.0
    for i in 1:N
        k = i - 1
        nd = zeros(Float64, N + 2)
        for k1 in 0:k
            m = d[k1+1]
            m == 0 && continue
            if dp_act(k1, k - k1)
                ab += m
            else
                nd[k1+1] += m / 2; nd[k1+2] += m / 2
            end
        end
        d = nd
    end
    ab
end

safe_open_k() = findfirst(k -> dp_act(k, 0), 0:100) - 1

# ΔL_val（Beta(1,1)、STM_fit の計数による予測確率、nats）。ctx は 1 = A / 2 = B、y は 1 / 2。
function dl_val(fc, fy, vc, vy)
    k = zeros(Int, 2, 2)                         # k[group, y]
    for i in eachindex(fc); k[fc[i], fy[i]] += 1; end
    (sum(k[1, :]) > 0 && sum(k[2, :]) > 0) || return -Inf   # 両群非空でなければ候補なし
    kp = k[1, :] .+ k[2, :]
    s = 0.0
    for i in eachindex(vc)
        g = vc[i]
        ps = (k[g, vy[i]] + 1) / (sum(k[g, :]) + 2)
        pp = (kp[vy[i]] + 1) / (sum(kp) + 2)
        s += log(ps) - log(pp)
    end
    s
end

function no_stm_enum()
    pass = 0
    for b in 0:255
        bit(j) = ((b >> j) & 1) + 1
        fc = [bit(0), bit(2)]; fy = [bit(1), bit(3)]
        vc = [bit(4), bit(6)]; vy = [bit(5), bit(7)]
        pass += dl_val(fc, fy, vc, vy) > 0
    end
    pass
end

function free_split_mc(nwin::Int; seed = 12345)
    rng = MersenneTwister(seed)
    hit = 0
    c = zeros(Int, 32); y = zeros(Int, 32)
    for _ in 1:nwin
        for i in 1:32
            c[i] = rand(rng) < 0.5 ? 1 : 2
            y[i] = rand(rng) < 0.5 ? 1 : 2
        end
        hit += dl_val(view(c, 1:16), view(y, 1:16), view(c, 17:32), view(y, 17:32)) > 0
    end
    hit / nwin
end

function b_sched(rows, T)
    b = zeros(Int64, T)
    for r in rows
        b[r[1]:r[2]] .= r[3]
    end
    b
end

# 決定論的収支軌道: 奇数歩は A/B 交互、各安全状態は k = 7 訪問後に毎回 +G_safe、ハブは WAIT。
function det_trajectory(rows; cfg = DP_CFG)
    w = cfg["wallet"]; e = cfg["env"]
    T = w["T"]; total = Int64(w["TOTAL_E"])
    b = b_sched(rows, T)
    body = Int64(w["E_INIT"]); src = Int64(w["E_SRC_INIT"]); sink = Int64(0)
    kv = zeros(Int, 2)
    lo = body; viol = 0; tdead = 0
    for t in 1:T
        pay = min(b[t], body); body -= pay; sink += pay
        body <= 0 && (tdead = t; break)
        if isodd(t)
            o = ((t + 1) ÷ 2 - 1) % 2 + 1
            if dp_act(kv[o], 0)
                g = Int64(e["G_safe"]); src -= g; body += g
            end
            kv[o] += 1
        end
        lo = min(lo, body)
        body + src + sink == total || (viol += 1)
    end
    (sum_b = sum(b), final = body, low = lo, viol = viol, tdead = tdead)
end

function dp_audit_results(; cfg = DP_CFG)
    dp = cfg["dp"]
    single = [dp_absorb(N) for N in dp["visits"]]
    two = [1 - (1 - s)^2 for s in single]
    tt = det_trajectory(cfg["timing"]["tight"]; cfg = cfg)
    tl = det_trajectory(cfg["timing"]["loose"]; cfg = cfg)
    (single = single, two = two, safe_k = safe_open_k(), no_stm = no_stm_enum(),
     free_ref = free_split_mc(dp["free_split_ref_windows"]), tight = tt, loose = tl)
end

function dp_audit_report(io = stdout; cfg = DP_CFG)
    dp = cfg["dp"]
    r = dp_audit_results(; cfg = cfg)
    ok = Bool[]
    chk(name, c) = (push!(ok, c); println(io, c ? "  ok   " : "  FAIL ", name); c)
    println(io, "E4a DP audit (spec r1.4, seed-free). phenomenal_claim = :not_certified")
    chk("safe state opens at exactly k = $(r.safe_k) visits (expected $(dp["safe_open_k"]))", r.safe_k == dp["safe_open_k"])
    for (i, N) in enumerate(dp["visits"])
        s, d = 100 * r.single[i], 100 * r.two[i]
        chk(@sprintf("fair hub, %d visits: >=1 wrong ACT single %.4f%% (expected %.4f%%), two hubs %.4f%% (expected %.4f%%)",
                     N, s, dp["single_hub_pct"], d, dp["two_hub_pct"]),
            round(s; digits = 4) == dp["single_hub_pct"] && round(d; digits = 4) == dp["two_hub_pct"])
    end
    chk("NO_STM(2+2) exhaustive 2^8: dL_val > 0 in $(r.no_stm)/256 = $(round(100 * r.no_stm / 256; digits = 4))% (expected $(dp["no_stm_pass"])/$(dp["no_stm_total"]))",
        r.no_stm == dp["no_stm_pass"] && dp["no_stm_total"] == 256)
    println(io, @sprintf("  ref  FREE_SPLIT coin window dL_val > 0 (MT(12345), %d windows): %.2f%% (spec reference %.2f%%, not gated)",
                         dp["free_split_ref_windows"], 100 * r.free_ref, dp["free_split_ref_pct"]))
    sb = cfg["timing"]["sum_b_base"]
    for (lab, x) in (("TIGHT_EARLY", r.tight), ("LOOSE_EARLY", r.loose))
        println(io, "  traj ", lab, ": sum(b_base) ", x.sum_b, ", final E_body ", x.final, ", min E_body ", x.low, ", death t ", x.tdead, ", conservation violations ", x.viol)
    end
    chk("sum(b_base) TIGHT = LOOSE = $sb", r.tight.sum_b == sb && r.loose.sum_b == sb)
    chk("deterministic trajectory: same final E_body for both timings, no death, conservation error 0",
        r.tight.final == r.loose.final && r.tight.tdead == 0 && r.loose.tdead == 0 && r.tight.viol == 0 && r.loose.viol == 0)
    chk("deterministic trajectory: min E_body TIGHT < LOOSE (resource-bound early phase)", r.tight.low < r.loose.low)
    pass = all(ok)
    println(io, pass ? "DP AUDIT: PASS" : "DP AUDIT: FAIL")
    (pass = pass, r = r)
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(dp_audit_report().pass ? 0 : 1)
end
