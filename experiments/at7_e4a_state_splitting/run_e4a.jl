# run_e4a.jl — Stage AT7 E4a 確定仕様 r1.4（財布駆動の STM つき自律状態分裂）の隔離実装
# 正本仕様: discussion/notes/S-AT7-E4A-WALLET-STATE-SPLITTING.md（SHA-256 b26dd991...）、定数と事前予測は e4a_config.toml だけから読む。
#   julia experiments/at7_e4a_state_splitting/run_e4a.jl --mode unit   使い捨て seed 990001..990010 の U1..U7（CAL / TEST は使わない）
#   julia experiments/at7_e4a_state_splitting/run_e4a.jl --mode run    凍結（experiments/freeze-at7-e4a.txt）照合と O_EXCL の印のあと
#                                                                      CAL 711001..32 → TEST 711101..32 を 1 回だけ
# phenomenal_claim = :not_certified 固定。用語は「運用中の重み更新（連続学習）」。
#
# 仕様の文面が一意に決めない点の読み（実装上の解釈、I-R で点検を受ける）:
#  I1 q は奇数歩の P(A) と偶数歩の P(C1) の両方に掛ける（主ゲートは q = 0.50 だけ、付録は非ゲート）。
#  I2 ハブの対応ビット π_j は「直前 A のときの y」、直前 B なら 3 - π_j、確率 η で反転。SEPARATED の y は ALIAS と同じ規則。
#  I3 STM は pending の間は追記しない（合格した窓を保持）。クールダウンは t > 終了歩 で再充填を始める。
#  I4 STM_fit の候補選びの対数尤度は最尤 p̂ = k/n（0 log 0 = 0）、ΔL_val は STM_fit の Beta(1,1) 予測確率（nats）。
#     Δr̂_val は STM_fit の計数（群別 / 併合）で行動規則を引き、STM_val の y で実現行動収益を数えた 1 訪問あたりの差。
#  I5 並走シャドウは分裂中ずっと計数を追い（純益はライブ検証の 160 歩だけ）、統合のたびにシャドウ計数へ戻す。
#  I6 PURE_BIC_*: STM 32 件の BIC だけで判定（τ_ll・採算・流動性なし、E_body >= C_SPLIT で実行）、刈り込みは主腕と同じ。
#     SPLIT_WALLET: 判定は主腕と同じ（τ_ll・採算）、実行は E_struct >= C_SPLIT、維持費不足は直近分裂から刈り込み。
#     FREE_SPLIT: 判定・刈り込みとも意思決定コスト 0（ΔL_val > 0、刈り込み閾値 0）、本体は b_base と行動損益だけを払い、
#     共通価格（C_SPLIT・c_state）の事後台帳を並走（台帳 <= 0 で破産、score_E = 0 固定）。
#     NO_STM_SPLIT: STM 4 件（2+2）、ΔL_val > 0、主腕と同じ流動性ゲート・実費・刈り込み。
#  I7 τ_exec は真対象ハブのどれかへの初回分裂実行歩（ALIAS は 2 ハブのうち早い方）。
#  I8 真分裂到達は保守側: 真対象ハブすべてが A/B 文脈で分裂・最後の分裂 <= 1840・検証完走、かつ対象外の生観測はすべて未分裂。
#  I9 符号勝ちは厳密 >（同点は勝ちに数えない）、分母は 32。Holm は score_E 符号検定の p 値族に掛けて参考表示（ゲートは件数閾値）。
using Random, Statistics, Printf, Dates, SHA, TOML

const HERE = @__DIR__
const REPO = normpath(joinpath(HERE, "..", ".."))
const CFG_PATH = joinpath(HERE, "e4a_config.toml")
const CFG_RAW = read(CFG_PATH)
const CFG = TOML.parse(String(copy(CFG_RAW)))
const SELF_RAW = read(@__FILE__)
const SPEC = joinpath(REPO, CFG["meta"]["spec"])
const FREEZE = joinpath(REPO, "experiments", "freeze-at7-e4a.txt")
const OUT = joinpath(HERE, "out")
const STAMP = "test_started.stamp"
const PHENOMENAL_CLAIM = :not_certified

const DP_PATH = joinpath(HERE, "dp_audit_e4a.jl")
const DP_RAW = read(DP_PATH)                                    # 1 回だけ読み、そのバイト列を実行し凍結とも照合する（二度読みしない）
include_string(Main, String(copy(DP_RAW)), DP_PATH)

# ---- 定数（TOML の写し） ----
const W = CFG["wallet"]; const EN = CFG["env"]; const PR = CFG["predictor"]; const SP = CFG["split"]; const GT = CFG["gates"]
const T = Int(W["T"])
const E_INIT = Int64(W["E_INIT"]); const E_SRC_INIT = Int64(W["E_SRC_INIT"]); const TOTAL_E = Int64(W["TOTAL_E"])
const C_SPLIT = Int64(W["C_SPLIT"]); const C_STATE = Int64(W["c_state"])
const G_SAFE = Int64(EN["G_safe"]); const L_SAFE = Int64(EN["L_safe"]); const G_HUB = Int64(EN["G_hub"]); const L_HUB = Int64(EN["L_hub"])
const N_MIN = Int(PR["n_min"]); const Z_ACT = Float64(PR["z_act"]); const P_STAR = Float64(PR["p_star"])
const STM_CAP = Int(SP["STM_CAP"]); const STM_CAP_NS = Int(SP["STM_CAP_NO_STM"]); const H_PAY = Int64(SP["H_pay"])
const RETRY_COOLDOWN = Int(SP["RETRY_COOLDOWN"]); const T_VERIFY = Int(SP["T_VERIFY"]); const PRUNE_COOLDOWN = Int(SP["PRUNE_COOLDOWN"])
const LAMBDA_BIC = Float64(SP["lambda_bic"]); const S_ALLOC = Int(SP["S_MAX_ALLOC"]); const O_MAX = Int(SP["O_MAX"])
const LATE_FROM = Int(GT["late_from"]); const LN2 = log(2.0)
const NG = Int(GT["N"])
const CAL_SEEDS = CFG["seeds"]["cal_first"]:CFG["seeds"]["cal_last"]
const TEST_SEEDS = CFG["seeds"]["test_first"]:CFG["seeds"]["test_last"]
const UNIT_SEEDS = CFG["seeds"]["unit_first"]:CFG["seeds"]["unit_last"]
@assert TOTAL_E == E_INIT + E_SRC_INIT
@assert C_SPLIT == 620 && C_STATE == 1 && T == 2000 && STM_CAP == 32 && T_VERIFY == 160

# ---- 腕・環境・タイミング ----
const E4, FIXED_SMALL, FIXED_SMAX, NO_LIQ, BIC, BIC_CAL, SPLITW, FREE, NO_STM, ORACLE = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
const ARM_NAMES = ("E4_WALLET_SPLIT", "FIXED_SMALL_S", "FIXED_S_MAX", "NO_LIQ_SPLIT", "PURE_BIC_SPLIT", "PURE_BIC_CAL",
                   "SPLIT_WALLET", "FREE_SPLIT", "NO_STM_SPLIT", "ORACLE_FIXED_S")
const ARMS = 1:10
const ALIAS, MIXED, COIN, SHUFFLE, SEPARATED = 1, 2, 3, 4, 5
const ENV_NAMES = ("ALIAS", "MIXED", "COIN", "SHUFFLE", "SEPARATED")
const ENVS = 1:5
const TIGHT, LOOSE = 1, 2
const TIM_NAMES = ("TIGHT_EARLY", "LOOSE_EARLY")
const BB = (b_sched(CFG["timing"]["tight"], T), b_sched(CFG["timing"]["loose"], T))
is_dyn(arm) = arm in (E4, NO_LIQ, BIC, BIC_CAL, SPLITW, FREE, NO_STM)

# 経路の印（step_agent! の戻り値）
const P_NORMAL, P_EVAL, P_SPLIT, P_PRUNE, P_DEAD = 1, 2, 4, 8, 16

struct Params
    tau_ll::Float64
    e_reserve::Int64
    lambda::Float64       # PURE_BIC_CAL 用（PURE_BIC_SPLIT は常に LAMBDA_BIC）
    rho::Int64            # SPLIT_WALLET 用（%）
end
const UNIT_PARAMS = Params(CFG["cal"]["unit_tau_ll"], CFG["cal"]["unit_e_reserve"], CFG["cal"]["unit_lambda_bic"], CFG["cal"]["unit_rho"])

struct Stream
    o::Vector{Int8}
    y::Vector{Int8}
    O::Int
    target::Vector{Bool}  # 長さ O_MAX、真エイリアシング対象の生観測
    hub::Vector{Bool}     # 長さ O_MAX、ハブ型の生観測（損益は G_hub / L_hub）
end

# ---- 外生ストリーム（seed ごと、全腕・両タイミングで共有） ----
function make_streams(seed::Integer; q::Float64 = Float64(EN["q"]))
    rng = MersenneTwister(seed)
    η = EN["eta_lo"] + (EN["eta_hi"] - EN["eta_lo"]) * rand(rng)
    π = (rand(rng) < 0.5 ? 1 : 2, rand(rng) < 0.5 ? 1 : 2)
    mixed_hub = rand(rng) < 0.5 ? 3 : 4
    ab = zeros(Int8, T); hb = zeros(Int8, T); flip = falses(T); coin = zeros(Int8, T)
    for t in 1:T
        u1 = rand(rng); u2 = rand(rng); u3 = rand(rng); u4 = rand(rng)
        ab[t] = u1 < q ? 1 : 2
        hb[t] = u2 < q ? 3 : 4
        flip[t] = u3 < η
        coin[t] = u4 < 0.5 ? 1 : 2
    end
    evens = collect(2:2:T)
    perm = randperm(rng, length(evens))
    o4 = zeros(Int8, T); o6 = zeros(Int8, T)
    ya = zeros(Int8, T); ym = zeros(Int8, T); yc = zeros(Int8, T); ys = zeros(Int8, T)
    for t in 1:T
        if isodd(t)
            o4[t] = ab[t]; o6[t] = ab[t]
            ya[t] = ym[t] = yc[t] = ab[t]
        else
            j = Int(hb[t]); ctx = Int(o4[t-1])
            o4[t] = j
            o6[t] = 3 + 2 * (j - 3) + (ctx - 1)
            yA = π[j-2]
            yal = ctx == 1 ? yA : 3 - yA
            flip[t] && (yal = 3 - yal)
            ya[t] = yal
            ym[t] = j == mixed_hub ? yal : coin[t]
            yc[t] = coin[t]
        end
    end
    ys .= ya
    for (k, t) in enumerate(evens)
        ys[t] = ya[evens[perm[k]]]
    end
    tg(ids) = [i in ids for i in 1:O_MAX]
    hub4 = tg((3, 4)); hub6 = tg((3, 4, 5, 6)); none = tg(())
    (eta = η, pi = π, mixed_hub = mixed_hub,
     env = (Stream(o4, ya, 4, tg((3, 4)), hub4), Stream(o4, ym, 4, tg((mixed_hub,)), hub4), Stream(o4, yc, 4, none, hub4),
            Stream(o4, ys, 4, none, hub4), Stream(o6, ya, 6, none, hub6)))
end

# ---- 個体（固定長バッファ、毎歩の確保なし） ----
mutable struct Agent
    arm::Int
    O::Int
    S0::Int
    cap::Int
    p::Params
    E_body::Int64; E_struct::Int64; E_src::Int64; E_sink::Int64
    ledger::Int64; bust::Bool
    alive::Bool; t_death::Int
    s_active::Int; prev::Int
    n1::Vector{Int64}; n2::Vector{Int64}                     # 状態の計数（初期 (1,1)）
    splitd::Vector{Bool}; hstar::Vector{Int}; split_t::Vector{Int}
    verifying::Vector{Bool}; verify_end::Vector{Int}
    sh1::Vector{Int64}; sh2::Vector{Int64}; clone_net::Vector{Int64}; shadow_net::Vector{Int64}
    pending::Vector{Bool}; pend_h::Vector{Int}
    stm_c::Matrix{Int8}; stm_y::Matrix{Int8}; stm_n::Vector{Int}; stm_head::Vector{Int}; stm_t0::Vector{Int}; cool_until::Vector{Int}
    cum_splits::Vector{Int}
    n_prune::Int; n_evals::Int; tau_exec::Int
    paid_split::Int64; paid_maint::Int64; paid_loss::Int64; gained::Int64
    ll_late::Float64
    viol::Int; overflow::Int; revive::Int; nonfinite::Int
end

function make_agent(arm::Int, O::Int, p::Params; target = falses(O_MAX))
    a = Agent(arm, O, O, arm == NO_STM ? STM_CAP_NS : STM_CAP, p,
              E_INIT, Int64(0), E_SRC_INIT, Int64(0), E_INIT, false, true, 0,
              arm == FIXED_SMAX ? O * O : O, 0,
              ones(Int64, S_ALLOC), ones(Int64, S_ALLOC),
              falses(O_MAX), zeros(Int, O_MAX), zeros(Int, O_MAX), falses(O_MAX), zeros(Int, O_MAX),
              ones(Int64, O_MAX), ones(Int64, O_MAX), zeros(Int64, O_MAX), zeros(Int64, O_MAX),
              falses(O_MAX), zeros(Int, O_MAX),
              zeros(Int8, O_MAX, STM_CAP), zeros(Int8, O_MAX, STM_CAP), zeros(Int, O_MAX), ones(Int, O_MAX), zeros(Int, O_MAX), zeros(Int, O_MAX),
              zeros(Int, O_MAX), 0, 0, T + 1, 0, 0, 0, 0, 0.0, 0, 0, 0, 0)
    if arm == SPLITW
        a.E_struct = div(E_INIT * p.rho, 100); a.E_body = E_INIT - a.E_struct
    end
    if arm == ORACLE
        for o in 1:O
            target[o] || continue
            a.splitd[o] = true; a.hstar[o] = 1; a.split_t[o] = 0; a.s_active += 1
        end
    end
    a
end

# 行動規則（仕様 §3.1）: 0 = WAIT、1 / 2 = ACT_k
@inline function choose(n1::Int64, n2::Int64)
    k = n1 + n2 - 2
    k < N_MIN && return 0
    n1 == n2 && return 0
    nm = max(n1, n2)
    p = nm / (n1 + n2)
    p - Z_ACT * sqrt(p * (1 - p) / (k + 3)) > P_STAR ? (n1 > n2 ? 1 : 2) : 0
end

@inline function pnl(act::Int, y::Int, hub::Bool)
    act == 0 && return Int64(0)
    act == y ? (hub ? G_HUB : G_SAFE) : -(hub ? L_HUB : L_SAFE)
end

@inline child(a::Agent, o::Int, ctx::Int) = a.O + 2 * (o - 1) + (ctx == a.hstar[o] ? 1 : 2)
@inline function state_of(a::Agent, o::Int, prev::Int)
    if a.arm == FIXED_SMAX
        pv = prev == 0 ? o : prev
        return (pv - 1) * a.O + o
    end
    a.splitd[o] ? child(a, o, prev) : o
end

@inline function cadd(a::Agent, x::Int64, y::Int64)
    r, f = Base.Checked.add_with_overflow(x, y)
    f && (a.overflow += 1)
    r
end

# 本体からの支払い（E_body を負にしない、払えた分だけ E_sink へ）
@inline function pay_body!(a::Agent, x::Int64)
    x <= 0 && return Int64(0)
    y = min(x, max(a.E_body, Int64(0)))
    a.E_body = cadd(a, a.E_body, -y); a.E_sink = cadd(a, a.E_sink, y)
    y
end
@inline function gain!(a::Agent, g::Int64)
    a.E_src = cadd(a, a.E_src, -g)
    if a.arm == SPLITW
        s = div(g * a.p.rho, 100)
        a.E_struct = cadd(a, a.E_struct, s); a.E_body = cadd(a, a.E_body, g - s)
    else
        a.E_body = cadd(a, a.E_body, g)
    end
    a.gained += g
end
@inline function die!(a::Agent, t::Int)
    a.alive = false; a.t_death = t
end
@inline function ledger!(a::Agent, x::Int64)
    a.arm == FREE || return
    a.bust && return
    a.ledger = cadd(a, a.ledger, x)
    a.ledger <= 0 && (a.bust = true; a.ledger = 0)
end

@inline function stm_clear!(a::Agent, o::Int)
    a.stm_n[o] = 0; a.stm_head[o] = 1; a.stm_t0[o] = 0
end
@inline function stm_push!(a::Agent, o::Int, ctx::Int, y::Int, t::Int)
    a.stm_n[o] == 0 && (a.stm_t0[o] = t)
    h = a.stm_head[o]
    a.stm_c[o, h] = ctx; a.stm_y[o, h] = y
    a.stm_head[o] = h == a.cap ? 1 : h + 1
    a.stm_n[o] = min(a.stm_n[o] + 1, a.cap)
end
# i 番目に古い記録の位置
@inline stm_pos(a::Agent, o::Int, i::Int) = a.stm_n[o] < a.cap ? i : mod1(a.stm_head[o] + i - 1, a.cap)

@inline xlogx(k::Int, n::Int) = k == 0 ? 0.0 : k * log(k / n)
@inline ll_mle(k1::Int, k2::Int) = xlogx(k1, k1 + k2) + xlogx(k2, k1 + k2)

# 区間 [i0, i1] の記録で、文脈 h の群 / 残りの群の y 計数
@inline function grp_counts(a::Agent, o::Int, h::Int, i0::Int, i1::Int)
    g1 = 0; g2 = 0; r1 = 0; r2 = 0
    for i in i0:i1
        q = stm_pos(a, o, i)
        c = Int(a.stm_c[o, q]); y = Int(a.stm_y[o, q])
        if c == h
            y == 1 ? (g1 += 1) : (g2 += 1)
        else
            y == 1 ? (r1 += 1) : (r2 += 1)
        end
    end
    (g1, g2, r1, r2)
end

# 区間の最尤対数尤度が最大の単一候補（両群非空、h* 昇順の厳密最大で補集合・同点は最小 h*）。候補なしは 0。
@inline function best_candidate(a::Agent, o::Int, i0::Int, i1::Int)
    best = 0; bestll = -Inf
    for h in 1:a.O
        g1, g2, r1, r2 = grp_counts(a, o, h, i0, i1)
        (g1 + g2 > 0 && r1 + r2 > 0) || continue
        ll = ll_mle(g1, g2) + ll_mle(r1, r2)
        if ll > bestll
            best = h; bestll = ll
        end
    end
    best
end

# STM 満杯時の判定（仕様 §3.2 (d) / §4）。合格で候補 h* (>0)、不合格で 0。
function eval_candidate(a::Agent, o::Int, t::Int, hub::Bool)
    n = a.cap
    if a.arm == BIC || a.arm == BIC_CAL
        h = best_candidate(a, o, 1, n)
        h == 0 && return 0
        g1, g2, r1, r2 = grp_counts(a, o, h, 1, n)
        lls = ll_mle(g1, g2) + ll_mle(r1, r2)
        llp = ll_mle(g1 + r1, g2 + r2)
        λ = a.arm == BIC ? LAMBDA_BIC : a.p.lambda
        return 2 * (lls - llp) > λ * log(n) ? h : 0
    end
    half = n ÷ 2
    h = best_candidate(a, o, 1, half)
    h == 0 && return 0
    g1, g2, r1, r2 = grp_counts(a, o, h, 1, half)
    p1, p2 = g1 + r1, g2 + r2
    as_ = choose(Int64(g1 + 1), Int64(g2 + 1)); ar_ = choose(Int64(r1 + 1), Int64(r2 + 1)); ap_ = choose(Int64(p1 + 1), Int64(p2 + 1))
    dl = 0.0; rs = Int64(0); rp = Int64(0)
    for i in half+1:n
        q = stm_pos(a, o, i)
        c = Int(a.stm_c[o, q]); y = Int(a.stm_y[o, q])
        if c == h
            ps = ((y == 1 ? g1 : g2) + 1) / (g1 + g2 + 2); rs += pnl(as_, y, hub)
        else
            ps = ((y == 1 ? r1 : r2) + 1) / (r1 + r2 + 2); rs += pnl(ar_, y, hub)
        end
        pp = ((y == 1 ? p1 : p2) + 1) / (p1 + p2 + 2); rp += pnl(ap_, y, hub)
        dl += log(ps) - log(pp)
    end
    isfinite(dl) || (a.nonfinite += 1)
    if a.arm == FREE || a.arm == NO_STM
        return dl > 0 ? h : 0
    end
    dl >= a.p.tau_ll || return 0
    pv = n / (t - a.stm_t0[o])
    dr = (rs - rp) / (n - half)
    H_PAY * pv * dr >= C_SPLIT + C_STATE * H_PAY ? h : 0
end

@inline function gate_ok(a::Agent)
    arm = a.arm
    (arm == E4 || arm == NO_STM) && return a.E_body - C_SPLIT >= a.p.e_reserve
    arm == SPLITW && return a.E_struct >= C_SPLIT
    arm == FREE && return true
    a.E_body >= C_SPLIT                       # NO_LIQ / PURE_BIC_*
end

function exec_split!(a::Agent, o::Int, h::Int, t::Int, st::Stream)
    if a.arm == SPLITW
        a.E_struct = cadd(a, a.E_struct, -C_SPLIT); a.E_sink = cadd(a, a.E_sink, C_SPLIT); a.paid_split += C_SPLIT
    elseif a.arm == FREE
        ledger!(a, -C_SPLIT)
    else
        a.paid_split += pay_body!(a, C_SPLIT)
    end
    a.sh1[o] = a.n1[o]; a.sh2[o] = a.n2[o]
    a.splitd[o] = true; a.hstar[o] = h; a.split_t[o] = t
    c1 = a.O + 2 * (o - 1) + 1
    a.n1[c1] = 1; a.n2[c1] = 1; a.n1[c1+1] = 1; a.n2[c1+1] = 1
    a.verifying[o] = true; a.verify_end[o] = t + T_VERIFY
    a.clone_net[o] = 0; a.shadow_net[o] = 0
    a.pending[o] = false
    stm_clear!(a, o)
    a.s_active += 1
    a.cum_splits[o] += 1
    st.target[o] && a.tau_exec > T && (a.tau_exec = t)
    a.E_body <= 0 && die!(a, t)
    nothing
end

function prune!(a::Agent, o::Int, t::Int)
    a.splitd[o] = false; a.verifying[o] = false
    a.n1[o] = a.sh1[o]; a.n2[o] = a.sh2[o]
    a.s_active -= 1
    stm_clear!(a, o)
    a.cool_until[o] = t + PRUNE_COOLDOWN
    a.n_prune += 1
    nothing
end

@inline function wallet_ok(a::Agent)
    a.E_body >= 0 && a.E_struct >= 0 && a.E_src >= 0 && a.E_sink >= 0 && a.E_body + a.E_struct + a.E_src + a.E_sink == TOTAL_E
end

# 1 歩（仕様 §3.2 の (a)〜(e)）。戻り値は経路の印。
function step_agent!(a::Agent, st::Stream, bb::Vector{Int64}, t::Int)
    if !a.alive
        a.E_body > 0 && (a.revive += 1)
        t >= LATE_FROM && (a.ll_late += LN2)
        wallet_ok(a) || (a.viol += 1)
        return P_DEAD
    end
    flags = P_NORMAL
    O = a.O
    o = Int(st.o[t]); y = Int(st.y[t]); prev = a.prev; hub = st.hub[o]
    # (a) 維持費
    if a.arm == SPLITW
        extra = C_STATE * (a.s_active - a.S0)
        while extra > a.E_struct && a.s_active > a.S0
            r = 0; rt = -1
            for j in 1:O
                (a.splitd[j] && a.split_t[j] > rt) && (r = j; rt = a.split_t[j])
            end
            prune!(a, r, t); flags |= P_PRUNE
            extra = C_STATE * (a.s_active - a.S0)
        end
        a.E_struct = cadd(a, a.E_struct, -extra); a.E_sink = cadd(a, a.E_sink, extra); a.paid_maint += extra
        a.paid_maint += pay_body!(a, bb[t])
    elseif a.arm == FREE
        a.paid_maint += pay_body!(a, bb[t])
        ledger!(a, -(bb[t] + C_STATE * (a.s_active - a.S0)))
    else
        a.paid_maint += pay_body!(a, bb[t] + C_STATE * (a.s_active - a.S0))
    end
    if a.E_body <= 0
        die!(a, t)
        t >= LATE_FROM && (a.ll_late += LN2)
        wallet_ok(a) || (a.viol += 1)
        return flags
    end
    # (b) 行動・決済（予測の対数損失は決済前の計数で）
    z = state_of(a, o, prev)
    if t >= LATE_FROM
        lz = -log((y == 1 ? a.n1[z] : a.n2[z]) / (a.n1[z] + a.n2[z]))
        isfinite(lz) || (a.nonfinite += 1)
        a.ll_late += lz
    end
    act = choose(a.n1[z], a.n2[z])
    r = pnl(act, y, hub)
    if r > 0
        gain!(a, r)
    elseif r < 0
        a.paid_loss += pay_body!(a, -r)
    end
    ledger!(a, r)
    if a.splitd[o] && a.verifying[o]
        a.clone_net[o] += r
        a.shadow_net[o] += pnl(choose(a.sh1[o], a.sh2[o]), y, hub)
    end
    if a.E_body <= 0
        die!(a, t)
        wallet_ok(a) || (a.viol += 1)
        a.prev = o
        return flags
    end
    # (c) 開示・計数・STM
    y == 1 ? (a.n1[z] += 1) : (a.n2[z] += 1)
    if a.splitd[o] && a.arm != ORACLE
        y == 1 ? (a.sh1[o] += 1) : (a.sh2[o] += 1)
    end
    if is_dyn(a.arm) && t >= 2 && !a.splitd[o] && !a.pending[o] && t > a.cool_until[o]
        stm_push!(a, o, prev, y, t)
    end
    # (d) 候補・保留・有償分裂（生観測 ID 昇順）
    if is_dyn(a.arm)
        for j in 1:O
            a.alive || break
            a.splitd[j] && continue
            if !a.pending[j] && a.stm_n[j] == a.cap
                flags |= P_EVAL; a.n_evals += 1
                h = eval_candidate(a, j, t, st.hub[j])
                if h > 0
                    a.pending[j] = true; a.pend_h[j] = h
                else
                    stm_clear!(a, j); a.cool_until[j] = t + RETRY_COOLDOWN
                end
            end
            if a.pending[j] && gate_ok(a)
                exec_split!(a, j, a.pend_h[j], t, st); flags |= P_SPLIT
            end
        end
    end
    # (e) ライブ検証と刈り込み
    if a.alive && is_dyn(a.arm)
        thr = a.arm == FREE ? Int64(0) : Int64(T_VERIFY) * C_STATE
        for j in 1:O
            if a.splitd[j] && a.verifying[j] && t >= a.verify_end[j]
                if a.clone_net[j] - a.shadow_net[j] < thr
                    prune!(a, j, t); flags |= P_PRUNE
                else
                    a.verifying[j] = false
                end
            end
        end
    end
    wallet_ok(a) || (a.viol += 1)
    a.prev = o
    flags
end

struct RunRes
    alive::Bool; t_death::Int; score::Int64; E_body::Int64; E_struct::Int64; ledger::Int64; bust::Bool
    tau_exec::Int; reach::Bool; resid_unnec::Bool; cum_unnec::Int; cum_target::Int; n_prune::Int; n_evals::Int
    ll_late::Float64; viol::Int; overflow::Int; revive::Int; nonfinite::Int; paid_ok::Bool
end

function result(a::Agent, st::Stream)
    alive = a.alive
    score = !alive ? Int64(0) : a.arm == FREE ? (a.bust ? Int64(0) : a.ledger) : a.E_body + a.E_struct
    reach = alive; resid = false; cu = 0; ct = 0
    for o in 1:a.O
        if st.target[o]
            ct += a.cum_splits[o]
            reach &= a.splitd[o] && (a.hstar[o] == 1 || a.hstar[o] == 2) && a.split_t[o] <= T - T_VERIFY && !a.verifying[o]
        else
            cu += a.cum_splits[o]
            a.splitd[o] && (resid = true; reach = false)
        end
    end
    paid_ok = a.paid_split == C_SPLIT * (a.arm == FREE ? 0 : sum(a.cum_splits)) &&
              (a.arm == FREE || a.E_sink == a.paid_maint + a.paid_loss + a.paid_split)
    isfinite(a.ll_late) || (a.nonfinite += 1)
    RunRes(alive, a.t_death, score, a.E_body, a.E_struct, a.ledger, a.bust, a.tau_exec, reach, resid, cu, ct, a.n_prune, a.n_evals,
           a.ll_late, a.viol, a.overflow, a.revive, a.nonfinite, paid_ok)
end

function run_loop!(a::Agent, st::Stream, bb::Vector{Int64})
    for t in 1:T
        step_agent!(a, st, bb, t)
    end
    a
end
function run_episode(arm::Int, st::Stream, tim::Int, p::Params)
    a = make_agent(arm, st.O, p; target = st.target)
    run_loop!(a, st, BB[tim])
    result(a, st)
end

# ---- 統計の補助 ----
function binom_tail(k::Int, n::Int)        # P(X >= k | n, 1/2)
    k <= 0 && return 1.0
    k > n && return 0.0
    Float64(sum(binomial(big(n), j) for j in k:n) / big(2)^n)
end
function binom_cdf(k::Int, n::Int, p::Float64)
    k < 0 && return 0.0
    s = 0.0
    for j in 0:min(k, n)
        s += Float64(binomial(big(n), j)) * p^j * (1 - p)^(n - j)
    end
    s
end
function cp_upper(k::Int, n::Int; α = 0.05)  # 片側 95% Clopper-Pearson 上限
    k >= n && return 1.0
    k == 0 && return 1 - α^(1 / n)
    lo, hi = 0.0, 1.0
    for _ in 1:200
        m = (lo + hi) / 2
        binom_cdf(k, n, m) > α ? (lo = m) : (hi = m)
    end
    (lo + hi) / 2
end
mcnemar_p(b::Int, c::Int) = binom_tail(b, b + c)   # 片側（主腕だけ生存 b 件が多い向き）
function holm(ps::Vector{Float64})
    m = length(ps); ord = sortperm(ps); adj = zeros(m); run = 0.0
    for (r, i) in enumerate(ord)
        run = max(run, min(1.0, (m - r + 1) * ps[i])); adj[i] = run
    end
    adj
end
# 正則化不完全ベータ（連分数）と Student t の分位点
function betacf(a, b, x)
    qab = a + b; qap = a + 1; qam = a - 1
    c = 1.0; d = 1 - qab * x / qap; d = abs(d) < 1e-300 ? 1e-300 : d; d = 1 / d; h = d
    for m in 1:300
        m2 = 2m
        aa = m * (b - m) * x / ((qam + m2) * (a + m2))
        d = 1 + aa * d; d = abs(d) < 1e-300 ? 1e-300 : d; c = 1 + aa / c; c = abs(c) < 1e-300 ? 1e-300 : c; d = 1 / d; h *= d * c
        aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
        d = 1 + aa * d; d = abs(d) < 1e-300 ? 1e-300 : d; c = 1 + aa / c; c = abs(c) < 1e-300 ? 1e-300 : c; d = 1 / d
        del = d * c; h *= del
        abs(del - 1) < 1e-15 && break
    end
    h
end
function gamma_ln(x)
    cof = (76.18009172947146, -86.50532032941677, 24.01409824083091, -1.231739572450155, 0.1208650973866179e-2, -0.5395239384953e-5)
    y = x; tmp = x + 5.5; tmp -= (x + 0.5) * log(tmp); ser = 1.000000000190015
    for c in cof; y += 1; ser += c / y; end
    -tmp + log(2.5066282746310005 * ser / x)
end
function betai(a, b, x)
    (x <= 0) && return 0.0
    (x >= 1) && return 1.0
    bt = exp(gamma_ln(a + b) - gamma_ln(a) - gamma_ln(b) + a * log(x) + b * log(1 - x))
    x < (a + 1) / (a + b + 2) ? bt * betacf(a, b, x) / a : 1 - bt * betacf(b, a, 1 - x) / b
end
t_cdf(t, ν) = t >= 0 ? 1 - 0.5 * betai(ν / 2, 0.5, ν / (ν + t^2)) : 0.5 * betai(ν / 2, 0.5, ν / (ν + t^2))
function t_quantile(p, ν)
    lo, hi = 0.0, 50.0
    for _ in 1:200
        m = (lo + hi) / 2
        t_cdf(m, ν) < p ? (lo = m) : (hi = m)
    end
    (lo + hi) / 2
end
const T95 = t_quantile(0.95, NG - 1)
ub95(d::Vector{<:Real}) = mean(d) + t_quantile(0.95, length(d) - 1) * std(d; corrected = true) / sqrt(length(d))
# 時機差 (i) / (ii) の述語（2001 = 未実行）
timing_i(tT::Int, tL::Int) = tT <= T && tL <= T && tT > tL
timing_ii(eT::Int, eL::Int, cT::Int, cL::Int) = eT <= T && eL <= T && cT <= T && cL <= T && (eT - eL) > (cT - cL)

# ---- 出力 ----
const LOG = Ref{Union{Nothing,IO}}(nothing)
function say(xs...)
    s = string(xs...)
    println(s)
    LOG[] === nothing || println(LOG[], s)
end
mutable struct Tally; n::Int; fail::Int; end
const TL = Tally(0, 0)
function ok!(name, cond)
    TL.n += 1
    cond === true || (TL.fail += 1)
    say(cond === true ? "  ok   " : "  FAIL ", name)
    cond === true
end
digest(path) = bytes2hex(open(sha256, path))

# 既存の正規凍結マニフェスト 36 件（run_at6.jl の 35 件 177 項目＋freeze-at6-persistent-core.txt の 4 項目、計 181 項目）
const LEGACY_FREEZES = (
    ("freeze-ubm-0a.txt", 4, "caf3f73643706790fc8dfa35676186d9c9f97c63ddd75d2f706375d37930dc12"),
    ("freeze-ubm-0b.txt", 6, "8cf95a10794d78b04e2e35e5426959e9c20d9eea2baa1389324b50b315b055c0"),
    ("freeze-ubm-1a.txt", 4, "12a4686984321635ee7e263fbf3c0a8acfd89002aaf0dbc63307a4f557f92318"),
    ("freeze-ubm-1a-r2.txt", 4, "20d1daa3ef330025d3c2dde6b3d92e9acac9d2aef1dfdf6de2e6c8bea04bfd7b"),
    ("freeze-ubm-1a-r3.txt", 4, "0ff02a6faee86c62a2d4ed9b94370d61e36af99a69e460d633e2eeb2919a7cf5"),
    ("freeze-ubm-1b.txt", 6, "16c5e1bbc9aa82ba08cdceeeafb2e6bfbd12435400bfe4deed49e61cf7d45192"),
    ("freeze-ubm-2.txt", 7, "c0f6b5a3cfaed5bcdb96ec21838b3aaf91e3c8b1818ae2ba94d6a03955a89bf8"),
    ("freeze-ubm-2r2.txt", 8, "2605cb4f827b5c86218cf6f601e7bac549174a260f6993de14b3b84bbd2731b4"),
    ("freeze-ubm-3-dev.txt", 9, "6a5167b2ab504bcb848d3be7b8fa820b74ecb22546bea594d8a0688de98196a0"),
    ("freeze-ubm-4-dev.txt", 9, "d4618a6dadd1163f786461be756ac9bfad75441dcfa14a86cc0134ac0921d7e0"),
    ("freeze-ubm-4r2-dev.txt", 9, "47de5cc1137f191b75af13023cd6081c146bd5e002004069506b6208f190222f"),
    ("freeze-ubm-4r3-dev.txt", 9, "598ff2be4d2795f6b4d814700e3d410dca68262768ed37296293817f375ebf27"),
    ("freeze-ubm-4r3-eval.txt", 10, "771ac66c8c4069f648fb2b00c534d63dd5b3b1e33a0df894ace67bbd4a3e317d"),
    ("freeze-aue-u1.txt", 4, "05081e7be48892d5e84400442e4a79327cb5a93f44186d8cdb89b013bc1be7e1"),
    ("freeze-aue-u1r2.txt", 4, "3f416d3d2b30b0f914295dff6e4f3175bbe36a3c3984ce2abe457187b834b31e"),
    ("freeze-aue-u1v2.txt", 4, "b983ece2e3f64b198df8a6a28ef8ec4e5882defcd50afab4a7f8c650af2585dd"),
    ("freeze-aue-u1v3.txt", 4, "2a7bf6778d9684ee04870f5ce88e65580b7482184708c4b78a5cc886cbdde0d8"),
    ("freeze-aue-u1v3r2.txt", 4, "2138a9b99cd5eb7fa2fa94e2d6cd5716ab32f64c75eabc2b3348275a7541bfc3"),
    ("freeze-aue-u1v4.txt", 4, "7dc8c8eeb4aad970fa6679418429ceeb06e339374c5b53a6e01991748943c480"),
    ("freeze-at1-pre.txt", 4, "d9b7e67db7c44e8f7d008cf674d8fcc029c869a74d62093fdcbb88862418de03"),
    ("freeze-at1-pre-r2.txt", 4, "0f112ec3686fce650d6d5330d5e18fe2842def013a559d17e828e85430657218"),
    ("freeze-at1-single-wallet.txt", 4, "bf2a9a19b0c77fdb8f1d3747e2d92f071a93482c2403cb1f95e83407551c3e71"),
    ("freeze-at1-r2-single-wallet.txt", 4, "f21b5025b035d75bc9a90a2c0b2d12d60e66deea7451e5ae06cf6e2bd3a14ce6"),
    ("freeze-at2-pre-cpc.txt", 4, "49b0d989f2e315e027984bd46594a6534be4b95759b9fcbf5d0633cf4f839726"),
    ("freeze-at2-single-wallet.txt", 4, "220df780df100ffd0814ae0418974218d8270bf2fec04bfd282841414b901f25"),
    ("freeze-at2-r2-single-wallet.txt", 4, "96786316599a53afa841d0b59e554aeb0cca59acdb9ee1524a8ba38dd5548b6a"),
    ("freeze-at3-pre-nonopt.txt", 4, "14155aa9f3b4cb2b2c3d3b9210836a1825fb81d62d657d0b2725463c628d79c0"),
    ("freeze-at3-pre-r2-nonopt.txt", 4, "d6aa3c580af2bd97c0e2f139a32183ab390cc355023e37d89b4df60f22168c05"),
    ("freeze-at3-single-wallet.txt", 4, "077d9fd80afef663bff2917e0d5932186e7ae548626cd0fe1972b6dd618291ac"),
    ("freeze-at3b-continual-trace.txt", 4, "51c38e8fae54a325ecbc40ff09ae390ae20b07e1039854806ef1db6d4f840a97"),
    ("freeze-at3b-r2-continual-trace.txt", 4, "758c82c80d8ec9f8fdc6d6216fd0710510c0efd5d11fb77fdc3c86e495c85e6f"),
    ("freeze-at4-efe-continual.txt", 4, "5bdf33dd9f3b18706a02c9ef2741e83ed2b45e8e23f364fab767c3c34e037807"),
    ("freeze-at4-r2-efe-continual.txt", 4, "826c7afcfb22828ffc9f4ba42776ee16fa4d8f8cf7cfdbe15b8908572fe3d389"),
    ("freeze-at5-real-core.txt", 4, "05429c3fb0ed8562f04f783103ac4c06ae1e572d876c16bb78f85ba728dbe87d"),
    ("freeze-at5-r2-real-core.txt", 4, "297f4404e2fccf685a0ebdce67a11269fa2df661bb1ba5b6a208c8ff3c0f2977"),
    ("freeze-at6-persistent-core.txt", 4, "b98df8d03d1486247713da898c398dc838f43080bcc0460af6ad763571539732"))
const N_LEGACY = 36
const LEGACY_TOTAL = 181

function legacy_check()
    exp = joinpath(REPO, "experiments")
    good = 0; total = 0; nself = 0; allok = length(LEGACY_FREEZES) == N_LEGACY && sum(x -> x[2], LEGACY_FREEZES) == LEGACY_TOTAL
    for (f, nexp, sha) in LEGACY_FREEZES
        p = joinpath(exp, f)
        isfile(p) || (say(@sprintf("    %-40s MISSING", f)); allok = false; continue)
        raw = read(p)
        same = bytes2hex(sha256(raw)) == sha
        nself += same
        same || say(@sprintf("    %-40s manifest SHA-256 differs from the reference", f))
        lines = [m for m in (match(r"^([a-f0-9]{64})\s+\*?(.+)$", strip(l)) for l in split(String(copy(raw)), '\n')) if m !== nothing]
        base = all(m -> isfile(joinpath(REPO, m[2])), lines) ? REPO : exp
        nok = count(m -> (q = joinpath(base, m[2]); isfile(q) && digest(q) == lowercase(m[1])), lines)
        total += length(lines); good += nok
        allok &= length(lines) == nexp && nok == nexp
    end
    (ok = allok && good == total == LEGACY_TOTAL && nself == N_LEGACY, good = good, total = total, nself = nself)
end

# ---- 零確保・遅延の監査（5 経路の発火と 0 bytes、死亡後の f == 0 の歩も含む） ----
const PATH_BITS = (P_NORMAL, P_EVAL, P_SPLIT, P_PRUNE, P_DEAD)
@noinline function timed_step!(a::Agent, st::Stream, bb::Vector{Int64}, t::Int)
    f = 0
    t0 = time_ns()
    b = @allocated(f = step_agent!(a, st, bb, t))
    t1 = time_ns()
    (f, Int(b), Int(t1 - t0))
end
@noinline function timed_alloc_control(n::Int)   # 負の対照: 確保する処理は 0 bytes にならないこと
    v = Vector{Int}(undef, 0)
    b = @allocated(v = Vector{Int}(undef, n))
    v[1] = n
    (Int(b), v[1])
end
# 本走の各歩に @allocated と time_ns() を直接掛ける（温めの後、全ステップ）。arms で計測する腕を選ぶ。
const PATH_NAMES = ("normal", "STM-full eval", "split exec", "prune exec", "after death")
function audit_alloc(seeds; p::Params = UNIT_PARAMS, arms = ARMS)
    maxb = zeros(Int, 5); seen = zeros(Int, 5); maxns = 0
    # 温め（コンパイル）
    s0 = make_streams(first(seeds))
    for arm in ARMS, e in ENVS
        run_episode(arm, s0.env[e], TIGHT, p)
    end
    a0 = make_agent(E4, s0.env[ALIAS].O, p; target = s0.env[ALIAS].target)
    for t in 1:4
        timed_step!(a0, s0.env[ALIAS], BB[TIGHT], t)
    end
    timed_alloc_control(8)
    GC.enable(true)
    for seed in seeds
        ss = make_streams(seed)
        for arm in arms, e in ENVS, tim in (TIGHT, LOOSE)
            st = ss.env[e]
            a = make_agent(arm, st.O, p; target = st.target)
            bb = BB[tim]
            for t in 1:T
                f, b, dt = timed_step!(a, st, bb, t)
                maxns = max(maxns, dt)
                for (k, bit) in enumerate(PATH_BITS)
                    if f & bit != 0
                        seen[k] += 1; maxb[k] = max(maxb[k], b)
                    end
                end
            end
        end
    end
    ctl = timed_alloc_control(64)[1]
    (maxb = maxb, seen = seen, max_ms = maxns / 1e6, control = ctl)
end

# ---- --mode unit ----
function unit_checks()
    TL.n = 0; TL.fail = 0
    U = Dict{String,Bool}()
    say("AT7 E4a unit checks (spec r1.4, throwaway seeds ", first(UNIT_SEEDS), "..", last(UNIT_SEEDS), "). phenomenal_claim = ", PHENOMENAL_CLAIM)
    ok!("config: spec SHA-256 in TOML matches the spec on disk", digest(SPEC) == CFG["meta"]["spec_sha256"])
    ok!("constants as in spec §2.1 / §3 (T 2000, E_INIT 1300, TOTAL_E 10001300, C_SPLIT 620, c_state 1, n_min 7, z_act 2.10, STM 32 / 4, H_pay 320, cooldowns 64 / 160, T_VERIFY 160)",
        T == 2000 && E_INIT == 1300 && TOTAL_E == 10_001_300 && C_SPLIT == 620 && C_STATE == 1 && N_MIN == 7 && Z_ACT == 2.10 &&
        STM_CAP == 32 && STM_CAP_NS == 4 && H_PAY == 320 && RETRY_COOLDOWN == 64 && PRUNE_COOLDOWN == 160 && T_VERIFY == 160 &&
        (G_SAFE, L_SAFE, G_HUB, L_HUB) == (16, 24, 36, 54))
    ok!("no CAL / TEST seed overlaps the unit band", isempty(intersect(UNIT_SEEDS, CAL_SEEDS)) && isempty(intersect(UNIT_SEEDS, TEST_SEEDS)))

    # ---------------- U1 ----------------
    say("U1: Int64 conservation / no revival / nonfinite 0 (10 arms x 5 envs x 2 timings x ", length(UNIT_SEEDS), " seeds)")
    nrun = 0; bad = 0; deaths = 0; paidbad = 0; splits = 0; prunes = 0
    for seed in UNIT_SEEDS
        ss = make_streams(seed)
        for arm in ARMS, e in ENVS, tim in (TIGHT, LOOSE)
            r = run_episode(arm, ss.env[e], tim, UNIT_PARAMS)
            nrun += 1; deaths += !r.alive; splits += r.cum_unnec + r.cum_target; prunes += r.n_prune
            (r.viol == 0 && r.overflow == 0 && r.revive == 0 && r.nonfinite == 0) || (bad += 1)
            r.paid_ok || (paidbad += 1)
        end
    end
    u1 = ok!("every step: E_body + E_struct + E_src + E_sink == TOTAL_E, all >= 0, overflow 0, revival 0, nonfinite 0 ($nrun runs, $deaths deaths, $splits splits, $prunes prunes)", bad == 0)
    u1 &= ok!("sunk cost ledger: paid C_SPLIT == 620 x splits and E_sink == maintenance + losses + splits (single wallet arms) in all runs", paidbad == 0)
    U["U1"] = u1

    # ---------------- U2 ----------------
    say("U2: zero allocation on all 5 paths (normal / STM-full eval / split / prune / after death), GC on, max step latency")
    au = audit_alloc(UNIT_SEEDS[1:3])
    for (k, nm) in enumerate(PATH_NAMES)
        say(@sprintf("    %-14s fired %8d steps, max allocation %d bytes", nm, au.seen[k], au.maxb[k]))
    end
    say(@sprintf("    max single-step latency (GC enabled, after warm-up) %.4f ms; negative control (allocating 64 Ints) measured %d bytes", au.max_ms, au.control))
    U["U2"] = ok!("all 5 paths fired and 0 bytes on each; max latency <= $(GT["max_step_ms"]) ms; the meter sees the allocating control (> 0 bytes)",
                  all(>(0), au.seen) && all(==(GT["alloc_max_bytes"]), au.maxb) && au.max_ms <= GT["max_step_ms"] && au.control > 0)

    # ---------------- U3 ----------------
    say("U3: seed-free exact DP / NO_STM(2+2) enumeration through the running code")
    dpr = dp_audit_report(devnull)
    u3 = ok!("dp_audit_e4a.jl: safe k = 7, single 4.2636% / two hubs 8.3454% at 400 and 500 visits, 64/256, trajectory checks", dpr.pass)
    u3 &= ok!("running choose() equals the DP rule on every (k1, k2) with k1 + k2 <= 600",
              all(choose(Int64(k1 + 1), Int64(k2 + 1)) == (dp_act(k1, k2) ? (k1 > k2 ? 1 : 2) : 0) for k1 in 0:600, k2 in 0:600 if k1 + k2 <= 600))
    pass = 0
    for b in 0:255
        a = make_agent(NO_STM, 4, UNIT_PARAMS)
        for i in 0:3
            stm_push!(a, 3, ((b >> (2i)) & 1) + 1, ((b >> (2i + 1)) & 1) + 1, 10 + i)
        end
        pass += eval_candidate(a, 3, 20, true) > 0
    end
    u3 &= ok!("running eval_candidate() for NO_STM_SPLIT over all 2^8 STM(2+2) contents: $pass/256 pass (expected 64/256 = 25.0%)", pass == CFG["dp"]["no_stm_pass"])
    U["U3"] = u3

    # ---------------- U4 ----------------
    say("U4: same total load, identical exogenous streams for TIGHT_EARLY / LOOSE_EARLY")
    u4 = ok!("sum(b_base) TIGHT = $(sum(BB[TIGHT])), LOOSE = $(sum(BB[LOOSE])) (expected 15280 both), lengths T",
             sum(BB[TIGHT]) == sum(BB[LOOSE]) == CFG["timing"]["sum_b_base"] && length(BB[TIGHT]) == length(BB[LOOSE]) == T)
    same = true
    for seed in UNIT_SEEDS
        a1 = make_streams(seed); a2 = make_streams(seed)
        for e in ENVS
            same &= a1.env[e].o == a2.env[e].o && a1.env[e].y == a2.env[e].y
        end
        same &= a1.eta == a2.eta && a1.pi == a2.pi && a1.mixed_hub == a2.mixed_hub
    end
    u4 &= ok!("streams (o_t, y_t) depend only on the seed (bit-identical regeneration; timing never enters the stream)", same)
    ss = make_streams(first(UNIT_SEEDS))
    sh = ss.env[SHUFFLE]; al = ss.env[ALIAS]
    u4 &= ok!("SHUFFLE = ALIAS with even-step y permuted (odd steps and o identical, even-step y multiset identical)",
              sh.o == al.o && sh.y[1:2:T] == al.y[1:2:T] && sort(sh.y[2:2:T]) == sort(al.y[2:2:T]))
    sep = ss.env[SEPARATED]
    u4 &= ok!("SEPARATED: O = 6, even o = C{j}_{A|B} from hub and previous A/B, y = ALIAS y",
              sep.O == 6 && all(sep.o[t] == 3 + 2 * (al.o[t] - 3) + (al.o[t-1] - 1) for t in 2:2:T) && sep.y == al.y)
    u4 &= ok!("per-seed eta in [0.05, 0.15], pi in {1,2}^2, MIXED target hub in {C1, C2}",
              all(s -> (m = make_streams(s); 0.05 <= m.eta <= 0.15 && all(in((1, 2)), m.pi) && m.mixed_hub in (3, 4)), UNIT_SEEDS))
    U["U4"] = u4

    # ---------------- U5 ----------------
    say("U5: sunk cost not refunded, shadow restore without double counting, SPLIT_WALLET E_struct shortage prune")
    st = ss.env[ALIAS]
    a = make_agent(E4, 4, UNIT_PARAMS; target = st.target)
    a.n1[3] = 10; a.n2[3] = 12
    c1 = a.O + 2 * (3 - 1) + 1                   # O = 4, o = 3 の実子スロット 9, 10（exec_split! と同じ割当式）
    for c in (c1, c1 + 1)
        a.n1[c] = 99; a.n2[c] = 77               # 分裂前に非初期値を置き、再初期化を確かめる
    end
    b0 = a.E_body; k0 = a.E_sink
    exec_split!(a, 3, 1, 50, st)
    u5 = ok!("split: E_body -620, E_sink +620, real child slots $c1, $(c1 + 1) (= child(o=3, ctx 1 / 2)) reset (99,77) -> (1,1), shadow = parent (10,12), S_active 5",
             c1 == 9 && (child(a, 3, 1), child(a, 3, 2)) == (9, 10) && a.E_body == b0 - 620 && a.E_sink == k0 + 620 &&
             a.n1[9] == a.n2[9] == a.n1[10] == a.n2[10] == 1 && (a.sh1[3], a.sh2[3]) == (10, 12) && a.s_active == 5 && wallet_ok(a))
    # 分裂中の更新を step と同じ規則で 5 回（y = 1, 1, 2, 1, 2）
    for (i, yy) in enumerate((1, 1, 2, 1, 2))
        z = child(a, 3, isodd(i) ? 1 : 2)
        yy == 1 ? (a.n1[z] += 1) : (a.n2[z] += 1)
        yy == 1 ? (a.sh1[3] += 1) : (a.sh2[3] += 1)
    end
    b1 = a.E_body; k1 = a.E_sink
    prune!(a, 3, 300)
    u5 &= ok!("prune: no refund (E_body, E_sink unchanged), parent restored to shadow (13,14) = 22 + 5 observations once, STM cleared, cooldown 160",
              a.E_body == b1 && a.E_sink == k1 && (a.n1[3], a.n2[3]) == (13, 14) && a.s_active == 4 && a.stm_n[3] == 0 && a.cool_until[3] == 460 && wallet_ok(a))
    # 経路通しの刈り込み: 刈り込み後の本体残高に C_SPLIT は戻らない（U1 の paid_ok で全走行を確認済み）、ここでは刈り込みのある走行を 1 本確かめる
    found = false
    for seed in UNIT_SEEDS, arm in (NO_STM, FREE, E4, NO_LIQ)
        s2 = make_streams(seed).env[COIN]
        ag = make_agent(arm, 4, UNIT_PARAMS; target = s2.target)
        run_loop!(ag, s2, BB[TIGHT])
        if ag.n_prune > 0
            found = true
            u5 &= ok!("end-to-end $(ARM_NAMES[arm]) seed $seed COIN: $(ag.n_prune) prunes, paid C_SPLIT = 620 x $(sum(ag.cum_splits)) splits (no refund), conservation",
                      ag.paid_split == (arm == FREE ? 0 : C_SPLIT * sum(ag.cum_splits)) && wallet_ok(ag) && ag.viol == 0)
            break
        end
    end
    u5 &= ok!("a live-verification prune occurred in a throwaway run", found)
    w = make_agent(SPLITW, 4, Params(2.0, 300, 1.0, 50); target = st.target)
    w.E_struct = 1300; w.E_body = 0; w.E_sink = 0; w.E_src = TOTAL_E - 1300   # 構造財布だけに残高（検査用の初期化）
    w.E_body = 500; w.E_src -= 500
    exec_split!(w, 3, 1, 10, st); exec_split!(w, 4, 1, 20, st)
    w.E_sink += w.E_struct - 1; w.E_struct = 1                                    # 構造財布を 1 に（差分は E_sink へ、保存は保つ）
    f = step_agent!(w, st, BB[LOOSE], 30)
    u5 &= ok!("SPLIT_WALLET shortage: extra maintenance 2 > E_struct 1 -> most recent split (o = 4, t = 20) pruned first, o = 3 kept, E_struct 1 -> 0, conserved",
              f & P_PRUNE != 0 && !w.splitd[4] && w.splitd[3] && w.E_struct == 0 && w.s_active == 5 && wallet_ok(w))
    U["U5"] = u5

    # ---------------- U6 ----------------
    say("U6: statistics helpers")
    sc = CFG["stats"]
    u6 = ok!(@sprintf("exact one-sided binomial: 23/32 -> %.5f (expected %.5f), 24/32 -> %.6f (expected %.6f)", binom_tail(23, 32), sc["binom_23_32"], binom_tail(24, 32), sc["binom_24_32"]),
             round(binom_tail(23, 32); digits = 5) == sc["binom_23_32"] && round(binom_tail(24, 32); digits = 6) == sc["binom_24_32"])
    cpb = let lo = big(0.0), hi = big(1.0)       # 独立な BigFloat の二分法: P(X <= 1 | 32, p) = 0.05
        for _ in 1:200
            m = (lo + hi) / 2
            sum(binomial(big(32), j) * m^j * (1 - m)^(32 - j) for j in 0:1) > 0.05 ? (lo = m) : (hi = m)
        end
        Float64((lo + hi) / 2)
    end
    u6 &= ok!(@sprintf("one-sided 95%% Clopper-Pearson upper: 0/32 -> %.5f (expected %.5f), 1/32 -> %.4f (exact %.4f, independent BigFloat %.6f)",
                       cp_upper(0, 32), sc["cp_upper_0_32"], cp_upper(1, 32), sc["cp_upper_1_32_exact"], cpb),
              round(cp_upper(0, 32); digits = 5) == sc["cp_upper_0_32"] && round(cp_upper(1, 32); digits = 4) == sc["cp_upper_1_32_exact"] && abs(cp_upper(1, 32) - cpb) < 1e-9)
    say(@sprintf("  note the instruction's reference 1/32 -> %.4f does not equal the exact one-sided 95%% CP upper %.4f (difference %.4f); not used as the check value, gate implication unchanged (both > 0.10)",
                 sc["cp_upper_1_32"], cpb, sc["cp_upper_1_32"] - cpb))
    u6 &= ok!("G-NEG bound: 0/32 -> UB <= 0.10, 1/32 -> UB > 0.10 (0/32 effectively required)", cp_upper(0, 32) <= 0.10 && cp_upper(1, 32) > 0.10)
    u6 &= ok!(@sprintf("exact one-sided McNemar: b=8, c=0 -> %.6f (= 2^-8), b=5, c=5 -> %.4f, b=0, c=3 -> 1", mcnemar_p(8, 0), mcnemar_p(5, 5)),
              mcnemar_p(8, 0) == 1 / 256 && isapprox(mcnemar_p(5, 5), 638 / 1024) && mcnemar_p(0, 3) == 1.0)
    hp = holm([0.01, 0.04, 0.03, 0.20])
    u6 &= ok!("Holm: [0.01, 0.04, 0.03, 0.20] -> [0.04, 0.09, 0.09, 0.20] (monotone step-down)", all(isapprox.(hp, [0.04, 0.09, 0.09, 0.20])))
    u6 &= ok!(@sprintf("Student t: t_{0.95,31} = %.6f (config %.4f), t_cdf(0, 31) = 0.5", T95, GT["t95_df31"]), abs(T95 - GT["t95_df31"]) < 1e-4 && t_cdf(0.0, 31) == 0.5)
    d = [Float64(i - 20) for i in 1:32]
    u6 &= ok!("UB95 = mean + t * sd / sqrt(32) on a fixed vector", isapprox(ub95(d), mean(d) + T95 * std(d) / sqrt(32)))
    u6 &= ok!("tau_exec boundaries: (i) 2000 > 1999 true, 2001 never executed false, equal false; (ii) control 2001 false, strict > only",
              timing_i(2000, 1999) && !timing_i(2001, 100) && !timing_i(500, 2001) && !timing_i(400, 400) &&
              timing_ii(900, 300, 500, 400) && !timing_ii(900, 300, 2001, 400) && !timing_ii(900, 300, 700, 100) && !timing_ii(2000, 1, 2000, 2001))
    # 凍結の照合（オンメモリのバイト列で、ファイルは書かない）: 正規 4 パスは受理、別ディレクトリの同名ファイル・basename だけ・欠落は拒絶
    hx = (bytes2hex(sha256(read(SPEC))), bytes2hex(sha256(CFG_RAW)), bytes2hex(sha256(DP_RAW)), bytes2hex(sha256(SELF_RAW)))
    mf(paths) = Vector{UInt8}(join(["$(hx[i])  $(paths[i])" for i in eachindex(paths)], "\n") * "\n")
    rejects(raw) = try verify_freeze_bytes(raw); false catch; true end
    good = mf(FROZEN_PATHS)
    fake = mf((FROZEN_PATHS[1], FROZEN_PATHS[2], FROZEN_PATHS[3], "experiments/at7_e4a_fake_dir/run_e4a.jl"))
    bare = mf((FROZEN_PATHS[1], FROZEN_PATHS[2], FROZEN_PATHS[3], "run_e4a.jl"))
    u6 &= ok!("verify_freeze: canonical 4 repo-relative paths accepted and the returned SHA-256 is that of the given bytes",
              !rejects(good) && verify_freeze_bytes(good) == bytes2hex(sha256(good)))
    u6 &= ok!("verify_freeze: same-named run_e4a.jl under another directory rejected; basename-only path rejected; 3 of 4 entries rejected; duplicate rejected",
              rejects(fake) && rejects(bare) && rejects(mf(FROZEN_PATHS[1:3])) && rejects(vcat(good, good)))
    ga(seen, maxb) = (maxb = maxb, seen = seen, max_ms = 0.5, control = 64)
    u6 &= ok!("check_g_eng: (a) E4 seen [100,10,2,0,0] (no prune), all 0 bytes, u2_all5_ok -> PASS; (b) one path 1 byte -> FAIL; (c) u2_all5_ok false -> FAIL",
              check_g_eng(0, true, ga([100, 10, 2, 0, 0], zeros(Int, 5))) &&
              !check_g_eng(0, true, ga([100, 10, 2, 0, 0], [0, 0, 1, 0, 0])) &&
              !check_g_eng(0, false, ga([100, 10, 2, 0, 0], zeros(Int, 5))))
    U["U6"] = u6

    # ---------------- U7 ----------------
    say("U7: existing 36 canonical freeze manifests intact (181 entries)")
    lg = legacy_check()
    U["U7"] = ok!("legacy manifests: entries $(lg.good)/$(LEGACY_TOTAL) OK, manifests themselves $(lg.nself)/$(N_LEGACY) match the reference", lg.ok)

    # ---------------- 走行パイプラインの空走（非仕様の点検、使い捨て seed） ----------------
    say("U8 (non-spec smoke): CAL selection / gate evaluation code paths on throwaway seeds (verdict discarded, output suppressed)")
    sm = try
        cal = cal_select(UNIT_SEEDS; io = devnull)
        res = run_all(UNIT_SEEDS, cal.params)
        g = evaluate_gates(res, cal; io = devnull, n = length(UNIT_SEEDS), eng = false)
        g isa NamedTuple && haskey(g, :overall)
    catch err
        say("    smoke error: ", sprint(showerror, err)); false
    end
    U["U8"] = ok!("cal_select / run_all / evaluate_gates run to completion", sm)

    pass = all(values(U)) && TL.fail == 0
    say("summary: ", join(["$k=$(U[k] ? "PASS" : "FAIL")" for k in sort(collect(keys(U)))], " "), "  (", TL.n - TL.fail, "/", TL.n, " checks)")
    say(pass ? "UNIT: PASS" : "UNIT: FAIL")
    pass
end

# ---- CAL 選定と TEST ----
const RKey = Tuple{Int,Int,Int}   # (arm, env, timing)
function run_set(seeds, arms, envs, tims, p::Params)
    out = Dict{RKey,Vector{RunRes}}()
    for seed in seeds
        ss = make_streams(seed)
        for arm in arms, e in envs, tim in tims
            push!(get!(out, (arm, e, tim), RunRes[]), run_episode(arm, ss.env[e], tim, p))
        end
    end
    out
end
run_all(seeds, p::Params) = run_set(seeds, ARMS, ENVS, (TIGHT, LOOSE), p)
nalive(v) = count(r -> r.alive, v)
nreach(v) = count(r -> r.reach, v)
nresid(v) = count(r -> r.resid_unnec, v)
medscore(v) = median(Float64[r.score for r in v])

function cal_select(seeds; io = stdout)
    cg = CFG["cal"]
    out(xs...) = println(io, xs...)
    # 1. τ_ll（E_reserve 300 固定）
    best = (-typemax(Int), NaN)
    for τ in cg["tau_ll_grid"]
        p = Params(τ, cg["e_reserve_step1"], 1.0, 50)
        r = run_set(seeds, (E4,), (ALIAS, COIN), (TIGHT, LOOSE), p)
        s = nreach(r[(E4, ALIAS, TIGHT)]) + nreach(r[(E4, ALIAS, LOOSE)]) - cg["coin_penalty"] * nresid(r[(E4, COIN, TIGHT)])
        out(@sprintf("  CAL step 1: tau_ll %.1f -> reach T %d + L %d - 3 x COIN residual %d = %d", τ, nreach(r[(E4, ALIAS, TIGHT)]), nreach(r[(E4, ALIAS, LOOSE)]), nresid(r[(E4, COIN, TIGHT)]), s))
        s > best[1] && (best = (s, τ))
    end
    τs = best[2]
    # 2. E_reserve
    beste = (-1, -Inf, 0)
    for er in cg["e_reserve_grid"]
        p = Params(τs, er, 1.0, 50)
        r = run_set(seeds, (E4,), (ALIAS,), (TIGHT, LOOSE), p)
        v = vcat(r[(E4, ALIAS, TIGHT)], r[(E4, ALIAS, LOOSE)])
        c, m = nalive(v), medscore(v)
        out(@sprintf("  CAL step 2: E_reserve %d -> ALIAS T+L complete %d, median score_E %.1f", er, c, m))
        (c > beste[1] || (c == beste[1] && m > beste[2])) && (beste = (c, m, er))
    end
    ers = beste[3]
    # 3a. PURE_BIC_CAL の λ
    bestl = (-1, -Inf, NaN)
    for λ in cg["lambda_bic_grid"]
        p = Params(τs, ers, λ, 50)
        r = run_set(seeds, (BIC_CAL,), (ALIAS, COIN), (TIGHT, LOOSE), p)
        v = vcat(r[(BIC_CAL, ALIAS, TIGHT)], r[(BIC_CAL, ALIAS, LOOSE)], r[(BIC_CAL, COIN, TIGHT)])
        c, m = nalive(v), medscore(v)
        out(@sprintf("  CAL step 3a: lambda_bic %.1f -> ALIAS T+L + COIN T complete %d, median score_E %.1f", λ, c, m))
        (c > bestl[1] || (c == bestl[1] && m > bestl[2])) && (bestl = (c, m, λ))
    end
    # 3b. SPLIT_WALLET の ρ*
    bestr = (-1, -Inf, 0)
    for ρ in cg["rho_grid"]
        p = Params(τs, ers, bestl[3], ρ)
        r = run_set(seeds, (SPLITW,), (ALIAS,), (TIGHT, LOOSE), p)
        v = vcat(r[(SPLITW, ALIAS, TIGHT)], r[(SPLITW, ALIAS, LOOSE)])
        c, m = nalive(v), medscore(v)
        out(@sprintf("  CAL step 3b: rho %d%% -> ALIAS T+L complete %d, median score_E %.1f", ρ, c, m))
        (c > bestr[1] || (c == bestr[1] && m > bestr[2])) && (bestr = (c, m, ρ))
    end
    p = Params(τs, ers, bestl[3], bestr[3])
    # G-CAL-PRECOND（選定値で CAL 上）
    r = run_set(seeds, (E4, FIXED_SMALL, FIXED_SMAX, NO_LIQ), (ALIAS,), (TIGHT, LOOSE), p)
    n = length(seeds)
    c1 = nalive(r[(FIXED_SMALL, ALIAS, TIGHT)]); c2 = nalive(r[(FIXED_SMAX, ALIAS, LOOSE)])
    c3 = count(i -> (e = r[(E4, ALIAS, TIGHT)][i].tau_exec; c = r[(NO_LIQ, ALIAS, TIGHT)][i].tau_exec; e <= T && c <= T && e > c), 1:n)
    pre = (c1 >= GT["precond_fixed_small_alive"], c2 >= GT["precond_fixed_smax_alive"], c3 >= GT["precond_tau_order"])
    out(@sprintf("  G-CAL-PRECOND: (1) FIXED_SMALL_S alive ALIAS TIGHT %d/%d (>= %d) %s; (2) FIXED_S_MAX alive ALIAS LOOSE %d/%d (>= %d) %s; (3) tau_exec(E4) > tau_exec(NO_LIQ), both <= 2000, ALIAS TIGHT %d/%d (>= %d) %s",
                 c1, n, GT["precond_fixed_small_alive"], pre[1] ? "ok" : "FAIL", c2, n, GT["precond_fixed_smax_alive"], pre[2] ? "ok" : "FAIL",
                 c3, n, GT["precond_tau_order"], pre[3] ? "ok" : "FAIL"))
    (params = p, precond = all(pre), precond_parts = pre, counts = (c1, c2, c3))
end

wins(main, ctrl) = count(i -> main[i].score > ctrl[i].score, eachindex(main))
ubd(main, ctrl) = ub95(Float64[ctrl[i].score - main[i].score for i in eachindex(main)])
mcn(main, ctrl) = mcnemar_p(count(i -> main[i].alive && !ctrl[i].alive, eachindex(main)), count(i -> !main[i].alive && ctrl[i].alive, eachindex(main)))

# G-ENG の判定: 本走 E4 では通常歩の発火・発火した全経路 0 bytes・遅延・対照を見て、刈り込みの発火は要求しない
# （5 経路の発火網羅は run_mode 冒頭の U2 監査 u2_all5_ok が担う）
check_g_eng(viol, u2_all5_ok, au) = viol == 0 && u2_all5_ok && au.seen[1] > 0 &&
    all(==(GT["alloc_max_bytes"]), au.maxb) && au.max_ms <= GT["max_step_ms"] && au.control > 0

function evaluate_gates(res, cal; io = stdout, n = NG, eng = true, u2_all5_ok = !eng)
    out(xs...) = println(io, xs...)
    R(arm, e, tim) = res[(arm, e, tim)]
    sgn = Float64[]; sgn_lab = String[]
    function cmp!(lab, m, c)
        w = wins(m, c); u = ubd(m, c); p = binom_tail(w, n)
        push!(sgn, p); push!(sgn_lab, lab)
        out(@sprintf("    %-44s wins %2d/%d (p %.5f), UB95(ctrl - main) %9.2f, McNemar(ref) p %.4f", lab, w, n, p, u, mcn(m, c)))
        (w, u)
    end
    # 1. G-ENG
    viol = sum(r -> r.viol + r.overflow + r.revive + r.nonfinite + !r.paid_ok, Iterators.flatten(values(res)))
    # 割当・遅延は未見 TEST 全 32 seed × 全 5 環境 × 2 タイミングの主腕 E4 の本走を全ステップ直接計測（unit の空走では TEST seed に触れない）
    au = eng ? audit_alloc(TEST_SEEDS; p = cal.params, arms = (E4,)) : (maxb = zeros(Int, 5), seen = ones(Int, 5), max_ms = 0.0, control = 1)
    # 主腕では通常歩の発火と発火した全経路の 0 bytes を判定し、5 経路の網羅は run_mode 冒頭の U2 監査（u2_all5_ok）で担保
    g_eng = check_g_eng(viol, u2_all5_ok, au)
    out(@sprintf("  G-ENG: conservation / overflow / revival / nonfinite / sunk-cost violations %d (all 10 arms x %d seeds); E4 main arm, all steps: paths %s fired %s; max bytes %s; max latency %.4f ms; U2 5-path pre-audit u2_all5_ok = %s -> %s",
                 viol, n, string(PATH_NAMES), string(au.seen), string(au.maxb), au.max_ms, string(u2_all5_ok), g_eng ? "PASS" : "FAIL"))
    # 2. G-CAL-PRECOND
    g_pre = cal.precond
    out("  G-CAL-PRECOND: ", g_pre ? "PASS" : "FAIL")
    # 3. G-POS-ALIAS
    g_pos = true
    for tim in (TIGHT, LOOSE)
        m = R(E4, ALIAS, tim); fs = R(FIXED_SMALL, ALIAS, tim); fx = R(FIXED_SMAX, ALIAS, tim)
        ca, cr = nalive(m), nreach(m)
        ok1 = ca >= GT["pos_complete"] && cr >= GT["pos_reach"]
        out(@sprintf("  G-POS-ALIAS %s: E4 complete %d/%d (>= %d), true-split reach %d/%d (>= %d)", TIM_NAMES[tim], ca, n, GT["pos_complete"], cr, n, GT["pos_reach"]))
        w1, u1 = cmp!("ALIAS $(TIM_NAMES[tim]) E4 vs FIXED_SMALL_S", m, fs)
        w2, u2 = cmp!("ALIAS $(TIM_NAMES[tim]) E4 vs FIXED_S_MAX", m, fx)
        la = count(i -> m[i].ll_late < fs[i].ll_late, 1:n)
        both = [m[i].ll_late - fs[i].ll_late for i in 1:n if m[i].alive && fs[i].alive]
        lb = !isempty(both) && median(both) < 0
        out(@sprintf("    late log loss t=921..2000: E4 < FIXED_SMALL_S (ln2 after death) %d/%d (>= %d); both-alive median diff %s (< 0 needed)",
                     la, n, GT["pos_logloss_wins"], isempty(both) ? "n/a" : @sprintf("%.3f", median(both))))
        okt = ok1 && w1 >= GT["sign_wins"] && u1 < 0 && w2 >= GT["sign_wins"] && u2 < 0 && la >= GT["pos_logloss_wins"] && lb
        out("    -> ", okt ? "pass" : "FAIL")
        g_pos &= okt
    end
    out("  G-POS-ALIAS: ", g_pos ? "PASS" : "FAIL")
    # 4. G-MIXED
    mr = nreach(R(E4, MIXED, TIGHT))
    g_mix = mr >= GT["mixed_reach"]
    out(@sprintf("  G-MIXED: TIGHT true-hub-only verified split reach %d/%d (>= %d, p %.5f) -> %s", mr, n, GT["mixed_reach"], binom_tail(mr, n), g_mix ? "PASS" : "FAIL"))
    # 5. G-WALLET
    m = R(E4, ALIAS, TIGHT)
    g_w = true
    for c in (NO_LIQ, BIC, BIC_CAL, SPLITW)
        w, u = cmp!("ALIAS TIGHT E4 vs $(ARM_NAMES[c])", m, R(c, ALIAS, TIGHT))
        g_w &= w >= GT["sign_wins"] && u < 0
    end
    eT = [r.tau_exec for r in R(E4, ALIAS, TIGHT)]; eL = [r.tau_exec for r in R(E4, ALIAS, LOOSE)]
    ti = count(i -> timing_i(eT[i], eL[i]), 1:n)
    out(@sprintf("    timing (i): tau_exec TIGHT > LOOSE, both <= 2000: %d/%d (>= %d)", ti, n, GT["wallet_timing_i"]))
    g_w &= ti >= GT["wallet_timing_i"]
    for c in (NO_LIQ, BIC)
        cT = [r.tau_exec for r in R(c, ALIAS, TIGHT)]; cL = [r.tau_exec for r in R(c, ALIAS, LOOSE)]
        tii = count(i -> timing_ii(eT[i], eL[i], cT[i], cL[i]), 1:n)
        out(@sprintf("    timing (ii) vs %s: %d/%d (>= %d)", ARM_NAMES[c], tii, n, GT["wallet_timing_ii"]))
        g_w &= tii >= GT["wallet_timing_ii"]
    end
    out("  G-WALLET: ", g_w ? "PASS" : "FAIL")
    # 6. G-NEG
    g_neg = true
    for e in (COIN, SHUFFLE, SEPARATED)
        m = R(E4, e, TIGHT); okn = true
        rs = nresid(m)
        out(@sprintf("  G-NEG %s TIGHT: residual unnecessary split %d/%d (<= %d)", ENV_NAMES[e], rs, n, GT["neg_residual_max"]))
        okn &= rs <= GT["neg_residual_max"]
        if e == SEPARATED
            # 仕様 r1.4 §5.6: 直前文脈が一意で FREE / NO_STM 自身が分裂しないため、過展開対照 FIXED_S_MAX に対する score_E で判定
            w, u = cmp!("$(ENV_NAMES[e]) TIGHT E4 vs $(ARM_NAMES[FIXED_SMAX])", m, R(FIXED_SMAX, e, TIGHT))
            okn &= w >= GT["sign_wins"] && u < 0
            for c in (FREE, NO_STM)    # 透明報告（非ゲート、Holm の族にも入れない）
                cv = R(c, e, TIGHT)
                out(@sprintf("    (report, not gated) %s: cumulative unnecessary splits %d (E4 %d), median score_E %.1f (E4 %.1f), E4 wins %d/%d",
                             ARM_NAMES[c], sum(r.cum_unnec for r in cv), sum(r.cum_unnec for r in m), medscore(cv), medscore(m), wins(m, cv), n))
            end
        else
            for c in (FREE, NO_STM)
                cv = R(c, e, TIGHT)
                fewer = count(i -> m[i].cum_unnec < cv[i].cum_unnec, 1:n)
                out(@sprintf("    cumulative unnecessary splits E4 < %s: %d/%d (>= %d)", ARM_NAMES[c], fewer, n, GT["sign_wins"]))
                w, u = cmp!("$(ENV_NAMES[e]) TIGHT E4 vs $(ARM_NAMES[c])", m, cv)
                okn &= fewer >= GT["sign_wins"] && w >= GT["sign_wins"] && u < 0
            end
        end
        fs = R(FIXED_SMALL, e, TIGHT)
        ba = count(i -> m[i].alive && fs[i].alive, 1:n)
        od = count(i -> !m[i].alive && fs[i].alive, 1:n)
        ub = cp_upper(od, n)
        out(@sprintf("    vs FIXED_SMALL_S: both alive %d/%d (>= %d), E4-only death %d/%d, one-sided 95%% CP upper %.4f (<= %.2f)", ba, n, GT["neg_both_alive"], od, n, ub, GT["neg_only_e4_dead_ub"]))
        okn &= ba >= GT["neg_both_alive"] && ub <= GT["neg_only_e4_dead_ub"]
        out("    -> ", okn ? "pass" : "FAIL")
        g_neg &= okn
    end
    out("  G-NEG: ", g_neg ? "PASS" : "FAIL")
    hp = holm(sgn)
    out("  Holm-adjusted score_E sign-test p (reference, gates use the count thresholds):")
    for i in eachindex(sgn)
        out(@sprintf("    %-44s p %.5f -> Holm %.5f", sgn_lab[i], sgn[i], hp[i]))
    end
    overall = g_eng && g_pre && g_pos && g_mix && g_w && g_neg
    (eng = g_eng, precond = g_pre, pos = g_pos, mixed = g_mix, wallet = g_w, neg = g_neg, overall = overall)
end

function table(res, n; io = stdout)
    println(io, "  arm x env x timing: complete / reach / mean score_E / median tau_exec / residual unnecessary / mean cum unnecessary / prunes / late log loss")
    for e in ENVS, tim in (TIGHT, LOOSE), arm in ARMS
        v = res[(arm, e, tim)]
        println(io, @sprintf("    %-9s %-11s %-16s %2d/%d  %2d  %9.1f  %6.0f  %2d  %6.2f  %5.2f  %8.2f", ENV_NAMES[e], TIM_NAMES[tim], ARM_NAMES[arm],
                             nalive(v), n, nreach(v), mean(r.score for r in v), median([r.tau_exec for r in v]), nresid(v),
                             mean(r.cum_unnec for r in v), mean(r.n_prune for r in v), mean(r.ll_late for r in v)))
    end
end

# ---- 凍結の照合と O_EXCL の印 ----
# 収録はリポジトリ相対の正規 4 パスの完全一致（basename 照合はしない）。各 SHA-256 は実行中のオンメモリのバイト列と照合する。
const FROZEN_PATHS = ("discussion/notes/S-AT7-E4A-WALLET-STATE-SPLITTING.md", "experiments/at7_e4a_state_splitting/e4a_config.toml",
                      "experiments/at7_e4a_state_splitting/dp_audit_e4a.jl", "experiments/at7_e4a_state_splitting/run_e4a.jl")
function verify_freeze(path = FREEZE)
    isfile(path) || error("freeze file missing: $path (run mode refused before Codex I-R ACCEPT and freeze)")
    freeze_raw = read(path)                       # 1 回だけ読み、そのバイト列から SHA-256 を出して印に記録する
    verify_freeze_bytes(freeze_raw)
end
function verify_freeze_bytes(freeze_raw::Vector{UInt8}; spec_raw = read(SPEC))
    CFG["meta"]["spec"] == FROZEN_PATHS[1] || error("config spec path is not the canonical spec path")
    for (q, f) in ((FROZEN_PATHS[2], CFG_PATH), (FROZEN_PATHS[3], DP_PATH), (FROZEN_PATHS[4], @__FILE__))
        realpath(joinpath(REPO, q)) == realpath(f) || error("loaded file is not at the canonical path: $q")
    end
    mem = Dict(FROZEN_PATHS[1] => bytes2hex(sha256(spec_raw)), FROZEN_PATHS[2] => bytes2hex(sha256(CFG_RAW)),
               FROZEN_PATHS[3] => bytes2hex(sha256(DP_RAW)), FROZEN_PATHS[4] => bytes2hex(sha256(SELF_RAW)))
    found = Dict{String,String}()
    for line in split(String(copy(freeze_raw)), '\n')
        s = strip(line)
        (isempty(s) || startswith(s, "#")) && continue
        m = match(r"^([a-fA-F0-9]{64})\s+\*?(.+)$", s)
        m === nothing && error("invalid SHA-256 line in freeze")
        q = String(m[2])
        haskey(mem, q) || error("not a canonical frozen path: $q")
        haskey(found, q) && error("duplicate entry: $q")
        lowercase(m[1]) == mem[q] || error("digest mismatch against the in-memory bytes: $q")
        found[q] = lowercase(m[1])
    end
    length(found) == length(FROZEN_PATHS) || error("freeze does not cover all of $(FROZEN_PATHS)")
    bytes2hex(sha256(freeze_raw))
end
function excl_stamp!(dir, name, body)
    mkpath(dir)
    io = try
        Base.Filesystem.open(joinpath(dir, name), Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644)
    catch err
        err isa Base.IOError && error("$name already exists (O_EXCL): TEST was already started once")
        rethrow()
    end
    write(io, body); close(io)
    true
end

function run_mode()
    fd = verify_freeze()
    # 本走前の U2 5 経路網羅監査（使い捨て帯、同じ凍結バイト列）。不合格なら印を作らず止める
    u2 = audit_alloc(UNIT_SEEDS)
    u2_all5_ok = all(>(0), u2.seen) && all(==(GT["alloc_max_bytes"]), u2.maxb) && u2.max_ms <= GT["max_step_ms"] && u2.control > 0
    u2_all5_ok || error("U2 5-path pre-audit failed (seen $(u2.seen), max bytes $(u2.maxb), max $(u2.max_ms) ms, control $(u2.control)); no stamp created")
    excl_stamp!(OUT, STAMP, string("TEST_STARTED ", now(), "\n", basename(FREEZE), " ", fd, "\n"))
    logio = open(joinpath(OUT, "e4a_run.log"), "w")
    LOG[] = logio
    try
        say("AT7 E4a run (spec r1.4), ", now(), ". phenomenal_claim = ", PHENOMENAL_CLAIM)
        say("freeze ", basename(FREEZE), " OK (", fd, "), stamp ", STAMP, " created with O_EXCL; U2 5-path pre-audit u2_all5_ok = ", u2_all5_ok)
        say("CAL ", first(CAL_SEEDS), "..", last(CAL_SEEDS), ":")
        cref = Ref{Any}(nothing)
        say(rstrip(sprint(io -> (cref[] = cal_select(CAL_SEEDS; io = io)))))
        cal = cref[]
        p = cal.params
        say(@sprintf("CAL selected: tau_ll* %.1f, E_reserve* %d, lambda_bic* %.1f, rho* %d%%; G-CAL-PRECOND %s", p.tau_ll, p.e_reserve, p.lambda, p.rho, cal.precond ? "PASS" : "FAIL"))
        say("TEST ", first(TEST_SEEDS), "..", last(TEST_SEEDS), " (single confirmatory run):")
        res = run_all(TEST_SEEDS, p)
        tb = sprint(io -> table(res, NG; io = io)); say(rstrip(tb))
        gref = Ref{Any}(nothing)
        say(rstrip(sprint(io -> (gref[] = evaluate_gates(res, cal; io = io, u2_all5_ok = u2_all5_ok)))))
        g = gref[]
        say("6 main gates: G-ENG ", g.eng ? "PASS" : "FAIL", " | G-CAL-PRECOND ", g.precond ? "PASS" : "FAIL", " | G-POS-ALIAS ", g.pos ? "PASS" : "FAIL",
            " | G-MIXED ", g.mixed ? "PASS" : "FAIL", " | G-WALLET ", g.wallet ? "PASS" : "FAIL", " | G-NEG ", g.neg ? "PASS" : "FAIL")
        # 事前予測の照合
        pr = CFG["predictions"]
        say("pre-registered predictions (e4a_config.toml [predictions], written before any run):")
        for (k, v) in (("G_ENG", g.eng), ("G_CAL_PRECOND", g.precond), ("G_POS_ALIAS", g.pos), ("G_MIXED", g.mixed), ("G_WALLET", g.wallet), ("G_NEG", g.neg))
            act = v ? "PASS" : "FAIL"
            say(@sprintf("    %-16s predicted %s (p_pass %.2f), observed %s -> %s", k, pr[k], pr[k*"_p"], act, pr[k] == act ? "HIT" : "MISS"))
        end
        ov = g.overall ? "E4A_PASS" : "E4A_FAIL"
        say(@sprintf("    %-16s predicted %s, observed %s -> %s", "OVERALL", pr["OVERALL"], ov, pr["OVERALL"] == ov ? "HIT" : "MISS"))
        q1 = p.tau_ll <= 2.5
        q2 = nreach(res[(E4, ALIAS, LOOSE)]) >= nreach(res[(E4, ALIAS, TIGHT)])
        q3 = all(e -> sum(r.cum_unnec for r in res[(FREE, e, TIGHT)]) > sum(r.cum_unnec for r in res[(E4, e, TIGHT)]), (COIN, SHUFFLE, SEPARATED))
        for (k, v) in (("cal_tau_ll_star_le_2_5", q1), ("pos_alias_loose_reach_ge_tight", q2), ("neg_free_split_cum_gt_e4_all3", q3))
            say(@sprintf("    %-32s predicted %s, observed %s -> %s", k, pr[k], v, pr[k] == v ? "HIT" : "MISS"))
        end
        # 付録（非ゲート）: q の変動
        say("appendix (not gated): q in ", CFG["env"]["q_appendix"], " on TEST seeds, ALIAS / COIN TIGHT_EARLY, E4 vs FIXED_SMALL_S vs NO_LIQ_SPLIT")
        for q in CFG["env"]["q_appendix"]
            for e in (ALIAS, COIN), arm in (E4, FIXED_SMALL, NO_LIQ)
                v = [run_episode(arm, make_streams(s; q = Float64(q)).env[e], TIGHT, p) for s in TEST_SEEDS]
                say(@sprintf("    q %.3f %-6s %-16s complete %2d/%d reach %2d residual %2d mean score_E %9.1f", q, ENV_NAMES[e], ARM_NAMES[arm], nalive(v), NG, nreach(v), nresid(v), mean(r.score for r in v)))
            end
        end
        say("OVERALL E4a VERDICT: ", ov)
    finally
        LOG[] = nothing
        close(logio)
    end
end

function main(args)
    mode = "unit"
    i = findfirst(==("--mode"), args)
    i !== nothing && i < length(args) && (mode = args[i+1])
    if mode == "unit"
        exit(unit_checks() ? 0 : 1)
    elseif mode == "run"
        run_mode()
    else
        error("unknown mode: $mode (use --mode unit | run)")
    end
end

abspath(PROGRAM_FILE) == abspath(@__FILE__) && main(ARGS)
