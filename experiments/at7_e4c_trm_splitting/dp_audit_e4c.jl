# dp_audit_e4c.jl — Stage AT7 E4c r1.1（仕様 SHA-256 21589a05...）のシード非参照の厳密数学・DP 監査
#   1. 行動規則（n_min=7, z_act=2.10, p*=0.60）の安全歩開放 k = 7
#   2. 公平 50/50 ハブの厳密吸収 DP（400 / 500 訪問で 1 回以上誤 ACT）: 単ハブ 4.2636%、独立 2 ハブ 8.3454%
#   3. NO_STM(2+2) の 2^8 = 256 全列挙（Dirichlet 1/6 平滑化＋保留両群非空）: 32/256 = 12.5000%
#   4. 自己遷移・既分裂前駆を含む厳密集約保存則 max|P_new^k M - M P_old^k| < 1e-12 (k=1,2,3)
#   5. 対称 3 歩周期の両極性 π_b ∈ {1,2} 時間平均定常分布 μ(1..6)=1/6, P(prev=A|C1)=0.500000,
#      P^2(C1_A->B)=0.8825 vs SHARED_ROW=0.5000, P^3(A->B)=0.8825 vs SHARED_ROW=0.5000, pv*dr > 1.0
#   6. E_INIT=1600 決定論的収支軌道（T=3000, sum(b_base)=22920, TIGHT/LOOSE 終値一致, Int64 保存誤差 0）
#   7. T_VERIFY=330 歩の真分裂誤刈り込み率 MC（<= 10.0%）
# 実行: julia experiments/at7_e4c_trm_splitting/dp_audit_e4c.jl（run_e4c.jl の G-ENG-PRE からも include）
using Random, LinearAlgebra, Statistics, Printf, TOML

const DP_CFG = isdefined(Main, :CFG_RAW) ? Main.CFG : TOML.parsefile(joinpath(@__DIR__, "e4c_config.toml"))

function dp_act(k1::Int, k2::Int; cfg = DP_CFG)
    pr = cfg["predictor"]
    k = k1 + k2
    n1, n2 = k1 + 1, k2 + 1
    p = max(n1, n2) / (n1 + n2)
    k >= pr["n_min"] && p - pr["z_act"] * sqrt(p * (1 - p) / (k + 3)) > pr["p_star"]
end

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

function no_stm_enum_e4c()
    pass = 0
    for b in 0:255
        bit(j) = ((b >> j) & 1) + 1
        fc = (bit(0), bit(2)); fy = (bit(1), bit(3))
        vc = (bit(4), bit(6)); vy = (bit(5), bit(7))
        (fc[1] != fc[2] && vc[1] != vc[2]) || continue
        kL = [0, 0]; kR = [0, 0]
        for i in 1:2
            fc[i] == 1 ? (kL[fy[i]] += 1) : (kR[fy[i]] += 1)
        end
        kP = kL .+ kR
        dl = 0.0
        for i in 1:2
            ps = ((vc[i] == 1 ? kL[vy[i]] : kR[vy[i]]) + 1.0 / 6.0) / 2.0
            pp = (kP[vy[i]] + 1.0 / 6.0) / 3.0
            dl += log(ps) - log(pp)
        end
        pass += (dl > 0.0)
    end
    pass
end

# 自己遷移・既分裂前駆の両方を含む厳密集約保存則の一般検証（spec §3.3）
function check_lumpability_general(; cfg = DP_CFG)
    kappa0 = Float64(cfg["split"]["kappa0"])
    # 状態集合: 基底 1..6 のうち語 1 は既に (1a, 1b) に分裂済み（既分裂前駆）、ここで語 3 を h*=1 で (3a, 3b) に分裂し自己遷移 > 0 も入れる
    # old active: [1a(base=1), 1b(base=1), 2(base=2), 3(base=3), 4(base=4), 5(base=5), 6(base=6)] (7 states)
    base_old = [1, 1, 2, 3, 4, 5, 6]
    rng = MersenneTwister(20261231)
    alpha_old = 0.5 .+ 10.0 .* rand(rng, 7, 7) # すべての自己遷移・交差遷移が厳密に正
    P_old = alpha_old ./ sum(alpha_old; dims = 2)

    # Split state idx=4 (o=3) into (4 -> c1, 8 -> c2) with h* = 1 (base(u) == 1 -> c1, else -> c2)
    hstar = 1; o_split = 3
    # Map M: 8 x 7 (rows 1..7 = I_7, row 8 = e_4')
    M = zeros(8, 7)
    for i in 1:7; M[i, i] = 1.0; end
    M[8, 4] = 1.0

    alpha_new = zeros(8, 8)
    for u in 1:7
        u == 4 && continue
        for v in 1:7
            if v == 4
                if base_old[u] == hstar
                    alpha_new[u, 4] = alpha_old[u, 4]; alpha_new[u, 8] = 0.0
                else
                    alpha_new[u, 4] = 0.0; alpha_new[u, 8] = alpha_old[u, 4]
                end
            else
                alpha_new[u, v] = alpha_old[u, v]
            end
        end
    end
    for ci in (4, 8)
        for v in 1:7
            v == 4 && continue
            alpha_new[ci, v] = kappa0 * P_old[4, v]
        end
        if o_split == hstar
            alpha_new[ci, 4] = kappa0 * P_old[4, 4]; alpha_new[ci, 8] = 0.0
        else
            alpha_new[ci, 4] = 0.0; alpha_new[ci, 8] = kappa0 * P_old[4, 4]
        end
    end
    P_new = alpha_new ./ sum(alpha_new; dims = 2)
    e1 = maximum(abs.(P_new * M - M * P_old))
    e2 = maximum(abs.((P_new^2) * M - M * (P_old^2)))
    e3 = maximum(abs.((P_new^3) * M - M * (P_old^3)))
    (e1 = e1, e2 = e2, e3 = e3, maxe = max(e1, e2, e3))
end

# 対称 3 歩周期の両極性 π_b ∈ {1,2} 時間平均定常分布・P^2・P^3 解析
function check_period3_symmetry(; cfg = DP_CFG)
    ev = cfg["env"]; w = cfg["wallet"]; sp = cfg["split"]
    eta1 = 0.5 * (ev["eta1_lo"] + ev["eta1_hi"])
    eta2 = Float64(ev["eta2"])
    G_h = Float64(ev["G_hub"]); L_h = Float64(ev["L_hub"])
    res = NamedTuple[]
    for pi_b in (1, 2)
        # 8 split states: 1=A, 2=B, 3=C1_A, 4=C1_B, 5=C2_A, 6=C2_B, 7=M1, 8=M2
        P = zeros(8, 8)
        P[1, 3] = 0.5; P[1, 5] = 0.5
        P[2, 4] = 0.5; P[2, 6] = 0.5
        if pi_b == 1
            P[3, 7] = 1 - eta1; P[3, 8] = eta1
            P[4, 8] = 1 - eta1; P[4, 7] = eta1
            P[5, 7] = 1 - eta1; P[5, 8] = eta1
            P[6, 8] = 1 - eta1; P[6, 7] = eta1
            P[7, 2] = 1 - eta2; P[7, 1] = eta2
            P[8, 1] = 1 - eta2; P[8, 2] = eta2
        else
            P[3, 8] = 1 - eta1; P[3, 7] = eta1
            P[4, 7] = 1 - eta1; P[4, 8] = eta1
            P[5, 8] = 1 - eta1; P[5, 7] = eta1
            P[6, 7] = 1 - eta1; P[6, 8] = eta1
            P[8, 2] = 1 - eta2; P[8, 1] = eta2
            P[7, 1] = 1 - eta2; P[7, 2] = eta2
        end
        # 時間平均定常分布: 3 連続歩の平均（周期 3 の厳密 Cesaro 平均）
        v0 = fill(1/8, 1, 8)
        for _ in 1:300; v0 = v0 * P; end
        mu = (v0 + v0 * P + v0 * P^2) ./ 3.0
        mu6 = [mu[1], mu[2], mu[3] + mu[4], mu[5] + mu[6], mu[7], mu[8]]
        p_prevA_C1 = mu[3] / (mu[3] + mu[4])
        P2 = P^2; P3 = P^3
        P_sh = copy(P)
        for c in 3:6; P_sh[c, 7] = 0.5; P_sh[c, 8] = 0.5; end
        p2_ok = P2[3, 2]; p2_sh = (P_sh^2)[3, 2]
        p3_ok = P3[1, 2]; p3_sh = (P_sh^3)[1, 2]
        dr = p2_ok * G_h - (1 - p2_ok) * L_h
        pv = 1.0 / 6.0
        payback = Float64(sp["H_pay"]) * pv * dr
        cost = Float64(w["C_SPLIT"]) + Float64(w["c_state"]) * Float64(sp["H_pay"])
        push!(res, (pi_b = pi_b, mu6_err = maximum(abs.(mu6 .- 1/6)), p_prevA_C1 = p_prevA_C1,
                    p2_ok = p2_ok, p2_sh = p2_sh, p3_ok = p3_ok, p3_sh = p3_sh,
                    pv_dr = pv * dr, payback = payback, cost = cost))
    end
    res
end

function b_sched(rows, T)
    b = zeros(Int64, T)
    for r in rows; b[r[1]:r[2]] .= r[3]; end
    b
end

function det_trajectory_e4c(rows; cfg = DP_CFG, split_at::Int = 0)
    w = cfg["wallet"]; e = cfg["env"]
    T = Int(w["T"]); total = Int64(w["TOTAL_E"])
    b = b_sched(rows, T)
    body = Int64(w["E_INIT"]); src = Int64(w["E_SRC_INIT"]); sink = Int64(0)
    kv = zeros(Int, 2); lo = body; viol = 0; tdead = 0
    for t in 1:T
        pay = min(b[t] + (split_at > 0 && t > split_at ? Int64(w["c_state"]) : Int64(0)), body)
        body -= pay; sink += pay
        body <= 0 && (tdead = t; break)
        if t % 3 == 1
            o = ((t - 1) ÷ 3) % 2 + 1
            if dp_act(kv[o], 0; cfg = cfg)
                g = Int64(e["G_safe"]); src -= g; body += g
            end
            kv[o] += 1
        end
        if t == split_at
            pay = min(Int64(w["C_SPLIT"]), body); body -= pay; sink += pay
            body <= 0 && (tdead = t; break)
        end
        lo = min(lo, body)
        body + src + sink == total || (viol += 1)
    end
    (sum_b = sum(b), final = body, low = lo, viol = viol, tdead = tdead)
end

function verify_false_prune_mc(; cfg = DP_CFG)
    dp = cfg["dp"]; ev = cfg["env"]; sp = cfg["split"]; pr = cfg["predictor"]; w = cfg["wallet"]
    rng = MersenneTwister(Int(dp["verify_mc_seed"]))
    eta1 = 0.5 * (ev["eta1_lo"] + ev["eta1_hi"]); eta2 = Float64(ev["eta2"])
    G_h = Int64(ev["G_hub"]); L_h = Int64(ev["L_hub"])
    tv = Int(sp["T_VERIFY"]); ncyc = tv ÷ 3; ntr = Int(dp["verify_mc_trials"])
    n_min = Int(pr["n_min"]); z_act = Float64(pr["z_act"]); p_star = Float64(pr["p_star"])
    c_st = Int64(w["c_state"]); kappa0 = Float64(sp["kappa0"])
    pruned = 0; acts = 0.0
    for _ in 1:ntr
        a = [kappa0 / 2 kappa0 / 2; kappa0 / 2 kappa0 / 2]
        emp = [0, 0]; net = Int64(0)
        for _ in 1:ncyc
            rand(rng) < 0.5 || continue
            c = rand(rng) < 0.5 ? 1 : 2
            pm1 = a[c, 1] / (a[c, 1] + a[c, 2]); pm2 = 1.0 - pm1
            pB = pm1 * (1 - eta2) + pm2 * eta2; pA = 1.0 - pB
            pmax = max(pA, pB); k = emp[c]; act = 0
            if k >= n_min && pmax - z_act * sqrt(pmax * (1 - pmax) / (k + 3)) > p_star
                act = pA > pB ? 1 : 2; acts += 1
            end
            m = (c == 1) ? (rand(rng) < eta1 ? 2 : 1) : (rand(rng) < eta1 ? 1 : 2)
            a[c, m] += 1.0; emp[c] += 1
            y = (m == 1) ? (rand(rng) < eta2 ? 1 : 2) : (rand(rng) < eta2 ? 2 : 1)
            act != 0 && (net += (act == y ? G_h : -L_h))
        end
        net <= c_st * tv && (pruned += 1)
    end
    (pct = 100.0 * pruned / ntr, mean_acts = acts / ntr)
end

function dp_audit_report(io = stdout; cfg = DP_CFG)
    dp = cfg["dp"]; sp = cfg["split"]; w = cfg["wallet"]
    ok = Bool[]
    chk(name, c) = (push!(ok, c); println(io, c ? "  ok   " : "  FAIL ", name); c)
    println(io, "E4c DP audit (spec r1.1, seed-free). phenomenal_claim = :not_certified")
    sk = safe_open_k()
    chk("safe state opens at exactly k = $sk (expected $(dp["safe_open_k"]))", sk == dp["safe_open_k"])
    for N in dp["visits"]
        s = 100 * dp_absorb(N); d = 100 * (1 - (1 - s / 100)^2)
        chk(@sprintf("fair hub, %d visits: single %.4f%% (exp %.4f%%), two hubs %.4f%% (exp %.4f%%)",
                     N, s, dp["single_hub_pct"], d, dp["two_hub_pct"]),
            round(s; digits = 4) == dp["single_hub_pct"] && round(d; digits = 4) == dp["two_hub_pct"])
    end
    ns = no_stm_enum_e4c()
    chk("NO_STM(2+2) exhaustive 2^8 (Dirichlet 1/6, both val non-empty): $ns/256 = $(round(100*ns/256; digits=4))% (expected $(dp["no_stm_pass"])/$(dp["no_stm_total"]))",
        ns == dp["no_stm_pass"] && dp["no_stm_total"] == 256)
    lp = check_lumpability_general(; cfg = cfg)
    chk(@sprintf("general lumpability (self-loops + already-split precursor): max|P^k M - M P_old^k| = %.2e (< %.1e)", lp.maxe, sp["lump_tol"]),
        lp.maxe < sp["lump_tol"])
    sym = check_period3_symmetry(; cfg = cfg)
    for r in sym
        chk(@sprintf("period-3 symmetry pi_b=%d: max|mu-1/6|=%.2e, P(A|C1)=%.6f, P^2=%.4f (sh %.4f), P^3=%.4f (sh %.4f), pv*dr=%.2f, payback=%.1f > cost=%.0f",
                     r.pi_b, r.mu6_err, r.p_prevA_C1, r.p2_ok, r.p2_sh, r.p3_ok, r.p3_sh, r.pv_dr, r.payback, r.cost),
            r.mu6_err < 1e-12 && abs(r.p_prevA_C1 - 0.5) < 1e-12 &&
            abs(r.p2_sh - 0.5) < 1e-12 && abs(r.p3_sh - 0.5) < 1e-12 &&
            r.p2_ok > 0.85 && r.p3_ok > 0.85 && r.pv_dr > 1.0 && r.payback > r.cost)
    end
    tt = det_trajectory_e4c(cfg["timing"]["tight"]; cfg = cfg)
    tl = det_trajectory_e4c(cfg["timing"]["loose"]; cfg = cfg)
    k = Int(dp["split_probe_t"])
    st_ = det_trajectory_e4c(cfg["timing"]["tight"]; cfg = cfg, split_at = k)
    sl_ = det_trajectory_e4c(cfg["timing"]["loose"]; cfg = cfg, split_at = k)
    sb = Int64(cfg["timing"]["sum_b_base"])
    chk("sum(b_base) TIGHT = LOOSE = $sb (got $(tt.sum_b) / $(tl.sum_b))", tt.sum_b == sb && tl.sum_b == sb)
    chk("det FIXED_SMALL_S: final TIGHT=$(tt.final) == LOOSE=$(tl.final), min $(tt.low) < $(tl.low), dead=0, viol=0",
        tt.final == tl.final && tt.low < tl.low && tt.tdead == 0 && tl.tdead == 0 && tt.viol == 0 && tl.viol == 0)
    exp_diff = Int64(w["C_SPLIT"]) + Int64(w["c_state"]) * Int64(Int(w["T"]) - k)
    chk("det split probe t=$k: alive, viol=0, final diff = $exp_diff (got $(tt.final - st_.final) / $(tl.final - sl_.final))",
        st_.tdead == 0 && sl_.tdead == 0 && st_.viol == 0 && sl_.viol == 0 &&
        (tt.final - st_.final) == exp_diff && (tl.final - sl_.final) == exp_diff)
    mc = verify_false_prune_mc(; cfg = cfg)
    chk(@sprintf("T_VERIFY=%d MC (%d trials): false-prune=%.2f%% <= %.1f%%, mean_acts=%.1f",
                 sp["T_VERIFY"], dp["verify_mc_trials"], mc.pct, dp["verify_false_prune_max_pct"], mc.mean_acts),
        mc.pct <= dp["verify_false_prune_max_pct"])
    pass = all(ok)
    println(io, "DP AUDIT: ", pass ? "PASS" : "FAIL", " ($(count(ok))/$(length(ok)))")
    pass
end

if abspath(PROGRAM_FILE) == @__FILE__
    dp_audit_report() || exit(1)
end
