# Stage AT6 Phase A コア（S-AT6-PERSISTENT-REAL-CORE 確定版 r1.0、承認 #163）。AT5-REAL r1.1 コアからの派生。
# 現実常駐スケールの極低平時散逸（hm = true で b = 2/歩、平穏無給餌 17,999 歩生存）・厳密 Int64 3 プール保存財布・
# 単一の因果時間窓 [t+1, t+8]・毎有効歩の M1/M2 立上りラッチ（欠測では変えない）・毎歩の処理順 ①〜⑨（①④⑧ の直後に吸収死を確定）。
# 状態ゼロ純粋 SGD＋スロット別有償 FIFO（運用中の重み更新［連続学習］）と単一 3 項 EFE は AT5 と同じ形。
# Phase B（Mac マイク・カメラ、Raspberry Pi）からもこのファイルを 1 バイトも変えずに include して step_agent! を呼ぶ。
# 外部採点の札（EvalFrame の側の名前）はこのファイルに一切現れない（EvalFrame は run_at6.jl の側）。
# 依存は標準ライブラリ Random・Statistics・SHA だけ。内積・ノルム・和はすべて固定順の自前スカラループ（BLAS を呼ばない）。
# phenomenal_claim = :not_certified に固定（Lab 内仮定 H-AT6）。
#
# 仕様の文面から一意に決まらない点の読み（I-R で確かめてもらう）。AT5 の R1・R3・R5・R6・R8 はそのまま引き継ぐ:
#   R1 match_or_alloc_slot! は AT5 と同一（「best_sim < 0.78 かつ空きあり」以外は best_k へ 0.96/0.04 で寄せる）。
#   R2 choose_action の M2 側の引き金は全群で m2_edge。「決済の見込み」has_due は「窓が開いていて今の歩が評価対象スパン内」。
#   R3 in_known_tv_burst は AT5 と同じ式（last_m1_slot・last_m1_t・9 歩）。CURIOSITY_ERR は既知 TV でも窓を開く（AT5 の pending と同じ扱い）。
#   R4 正規化器 norm2 は att2 && valid[2] の歩で毎回更新し（AT5 と同じ）、決済・無窓単独判定はその f2 を使う。norm1 は att1 && valid[1] の歩で毎回更新。
#   R5 無窓 A2 単独判定は「⑤の開始時に窓がなかった」ときだけ行う（⑤で窓が閉じた歩では行わない。決済歩は既に判定済み、満期歩は
#      att2 && m2_edge なら必ず決済されるので、どちらの読みでも結果は同じ）。
#   R6 dropped_m1_edge は ⑥ の時点で m1_edge かつ窓が開いている（⑤で閉じなかった）こと。注意の有無は問わない。
#   R7 死亡した個体は ACT_REST を返し、状態を一切変えない（alive = alive_pre_act = false）。e_body は死亡時の残高をそのまま返し、
#      評価側が有効終端残高を alive ? E_body : 0 で読む。①の吸収死は alive は ① の後、④・⑧ の吸収死は行動を返す。
#   R8 SPLIT_WALLET は E_info と E_act の相互融通を全段で禁止。REST は ACT_A2 と同じく E_act から払う。初期分割 E_info = E_INIT * rho ÷ 100、
#      補充の分割は round(Int64, Float64(sup) * (rho / 100))。
#   R9 FIXED_LAG_ONLY は win_expire = t0 + 4、評価対象スパンは t == t0 + 4 の 1 歩だけ（has_due もその 1 歩だけ真）。
module AT6PersistentCore

using Random, Statistics, SHA

export CoreInput, PersistentAgent, CausalNorm, Params, BASE_P, make_agent, step_agent!, state_hash, project_to_core_input,
       ACT_REST, ACT_A1, ACT_A2, ACT_ALL, TOTAL_E, E_INIT, ALL_GROUPS, CONTROLS, action_cost, has_mem

const phenomenal_claim = :not_certified

# ---- §1.1 コア入力契約 ----
const F4 = NTuple{4,Float64}
struct CoreInput
    t::Int
    dt_ms::Int
    wake::Tuple{Int,Int}          # 2-bit 量子化粗ウェイクアップ (0..3)
    x1::F4                        # Modality 1 精密特徴
    x2::F4                        # Modality 2 精密特徴
    valid::Tuple{Bool,Bool}       # false = 欠測（無音は valid = true, wake = 0）
    env_stress::Float64
    storm_ratio::Float64
end

# 任意 (M >= 2, d_m >= 2) の入力を CoreInput へ写す。先頭 2 モダリティだけを使い、3 番目以降は読まない。
# 各モダリティは 4 次元未満ならゼロ埋め、4 次元超なら先頭 3 次元＋残り（4..d_m）の自乗和の平方根へ集約（L2 ノルムを保つ）。
function proj4(v)
    d = length(v)
    d >= 2 || error("each modality needs d_m >= 2 (got $d)")
    if d <= 4
        return (Float64(v[1]), Float64(v[2]), d >= 3 ? Float64(v[3]) : 0.0, d >= 4 ? Float64(v[4]) : 0.0)
    end
    s = 0.0
    for i in 4:d
        s += Float64(v[i]) * Float64(v[i])
    end
    (Float64(v[1]), Float64(v[2]), Float64(v[3]), sqrt(s))
end
function project_to_core_input(t, dt_ms, wake_vec, feats_vec, valid_vec; env_stress = 1.0, storm_ratio = 0.0)
    M = length(feats_vec)
    M >= 2 || error("need M >= 2 modalities (got $M)")
    (length(wake_vec) == M && length(valid_vec) == M) || error("wake_vec / valid_vec must have one entry per modality")
    CoreInput(Int(t), Int(dt_ms), (clamp(Int(wake_vec[1]), 0, 3), clamp(Int(wake_vec[2]), 0, 3)),
              proj4(feats_vec[1]), proj4(feats_vec[2]), (Bool(valid_vec[1]), Bool(valid_vec[2])),
              Float64(env_stress), Float64(storm_ratio))
end

# ---- §1.2 行動・定数 ----
const ACT_REST, ACT_A1, ACT_A2, ACT_ALL = 0, 1, 2, 3
const TOTAL_E = Int64(10_000_000)
const E_INIT = Int64(36_000)
const BASE_SUPPLY = Int64(0)
const LAG_MIN, LAG_MAX, FIXED_LAG = 1, 8, 4
const C_REST, C_MEM_SLOT = Int64(1), Int64(1)
const C_A1, C_A2, C_ALL = Int64(150), Int64(60), Int64(210)
const BONUS_SCALE = 1_500.0
const C_WRONG_PEN = Int64(1_600)
const ELL_S = 0.6931471805599453
const K_SLOTS = 6
const FIFO_PER_SLOT = 8
const K_LIN, W_SURV, E_REF, TAU_SURV, W_SAL, W_NOV = 0.00045, 22.0, 19_000.0, 2_800.0, 1.35, 4.20

const ALL_GROUPS = (:AT6_CORE, :FIXED_LAG_ONLY, :RISK_ONLY, :Q_LINEAR_PLUS_I, :NO_KLIN, :CURIOSITY_ERR, :NAIVE_ONLINE, :FIXED_WEIGHT,
                    :ALWAYS_ALL, :ALWAYS_REST, :WAKE_BANDIT, :SPLIT_WALLET, :YOKED)
const CONTROLS = ALL_GROUPS[2:end]

has_mem(kind::Symbol) = !(kind in (:FIXED_WEIGHT, :WAKE_BANDIT, :ALWAYS_REST))
active_cost(act::Int) = act == ACT_REST ? Int64(0) : act == ACT_A1 ? C_A1 : act == ACT_A2 ? C_A2 : C_ALL
action_cost(act::Int, stress::Float64, hm::Bool) =
    round(Int64, Float64(C_REST) * stress) + round(Int64, Float64(active_cost(act)) * (1.0 + 0.05 * max(0.0, stress - 1.0))) +
    (hm ? C_MEM_SLOT : Int64(0))

# EFE の選好パラメータ（感度開示で E_REF・TAU_SURV・K_LIN を動かすためだけに束ねる）
struct Params
    k_lin::Float64
    w_surv::Float64
    e_ref::Float64
    tau_surv::Float64
end
const BASE_P = Params(K_LIN, W_SURV, E_REF, TAU_SURV)

# ---- 状態 ----
mutable struct CausalNorm
    n::Int
    rms::Float64
end

mutable struct PersistentAgent
    kind::Symbol
    k_lin::Float64
    w_surv::Float64
    e_ref::Float64
    tau_surv::Float64
    use_info::Bool
    cur_err::Bool
    has_mem::Bool
    split::Bool
    fixed_lag::Bool
    rho::Int                      # SPLIT_WALLET の E_info 比率（%）
    E_env::Int64
    E_body::Int64
    E_diss::Int64
    E_info::Int64
    E_act::Int64
    alive::Bool
    norm1::CausalNorm
    norm2::CausalNorm
    proto::Matrix{Float64}        # 4 × K_SLOTS
    proto_init::Vector{Bool}
    w::Matrix{Float64}            # 4 × K_SLOTS
    p_assoc::Vector{Float64}
    n_assoc::Vector{Float64}
    g_gain::Vector{Float64}
    n_law::Vector{Float64}
    slot_fifo::Vector{Vector{Tuple{F4,Int}}}
    last_m1_slot::Int
    last_m1_t::Int
    m1_armed::Bool                # 立上りラッチ（初期 true、valid のときだけ更新）
    m2_armed::Bool
    win_active::Bool              # 単一の因果時間窓
    win_open::Int
    win_expire::Int
    win_slot::Int
    win_f1::F4
    win_p::Float64
    win_all_valid::Bool
    win_saw_m2_edge::Bool
end

function make_agent(kind::Symbol; rho::Int = 50, P::Params = BASE_P)
    kind in ALL_GROUPS || error("unknown group: $kind")
    k_lin = kind === :NO_KLIN ? 0.0 : P.k_lin
    w_surv = kind === :Q_LINEAR_PLUS_I ? 0.0 : P.w_surv
    split = kind === :SPLIT_WALLET
    split && !(0 <= rho <= 100) && error("rho out of range: $rho")
    e_info = split ? E_INIT * Int64(rho) ÷ Int64(100) : Int64(0)
    e_act = split ? E_INIT - e_info : Int64(0)
    PersistentAgent(kind, k_lin, w_surv, P.e_ref, P.tau_surv, kind !== :RISK_ONLY, kind === :CURIOSITY_ERR, has_mem(kind), split,
                    kind === :FIXED_LAG_ONLY, split ? rho : 0,
                    TOTAL_E - E_INIT, E_INIT, Int64(0), e_info, e_act, true,
                    CausalNorm(0, 0.0), CausalNorm(0, 0.0), zeros(4, K_SLOTS), fill(false, K_SLOTS), zeros(4, K_SLOTS),
                    fill(0.55, K_SLOTS), fill(0.0, K_SLOTS), fill(0.30, K_SLOTS), fill(0.0, K_SLOTS),
                    [Tuple{F4,Int}[] for _ in 1:K_SLOTS], 0, 0,
                    true, true, false, 0, 0, 0, (0.0, 0.0, 0.0, 0.0), 0.5, true, false)
end

# ---- §2.1 因果正規化 ----
function update_and_norm!(cn::CausalNorm, x::F4)
    s = 0.0
    for i in 1:4
        s += x[i] * x[i]
    end
    en = sqrt(s)
    cn.n += 1
    en <= 1e-12 && return (0.0, 0.0, 0.0, 0.0)
    alpha = cn.n < 10 ? 1.0 / cn.n : 0.05
    cn.rms = (1.0 - alpha) * cn.rms + alpha * en
    (x[1] / en, x[2] / en, x[3] / en, x[4] / en)
end

# ---- §2.2 自己組織化スロット ----
function match_or_alloc_slot!(a::PersistentAgent, f::F4)
    a.kind === :NAIVE_ONLINE && return 1
    e2, e3, e4 = f[2] * f[2], f[3] * f[3], f[4] * f[4]
    s_all = f[2] + f[3] + f[4]
    p1 = max(0.0, e2 - 0.45 * (e3 + e4))
    p2 = max(0.0, e4 - 0.45 * (e2 + e3))
    p3 = max(0.0, e3 - 0.45 * (e2 + e4))
    p4 = max(0.0, 0.45 * s_all * s_all - 0.65 * max(e2, e3, e4))
    nrm = sqrt(p1 * p1 + p2 * p2 + p3 * p3 + p4 * p4)
    nrm <= 1e-12 && return 1
    v = (p1 / nrm, p2 / nrm, p3 / nrm, p4 / nrm)
    best_k, best_sim, free = 0, -Inf, 0
    for k in 1:K_SLOTS
        if a.proto_init[k]
            sim = 0.0
            for i in 1:4
                sim += a.proto[i, k] * v[i]
            end
            if sim > best_sim
                best_sim, best_k = sim, k
            end
        elseif free == 0
            free = k
        end
    end
    if best_sim < 0.78 && free > 0
        for i in 1:4
            a.proto[i, free] = v[i]
        end
        a.proto_init[free] = true
        return free
    end
    ks = best_k == 0 ? 1 : best_k
    u1 = 0.96 * a.proto[1, ks] + 0.04 * v[1]
    u2 = 0.96 * a.proto[2, ks] + 0.04 * v[2]
    u3 = 0.96 * a.proto[3, ks] + 0.04 * v[3]
    u4 = 0.96 * a.proto[4, ks] + 0.04 * v[4]
    un = sqrt(u1 * u1 + u2 * u2 + u3 * u3 + u4 * u4)
    if un > 1e-12
        a.proto[1, ks], a.proto[2, ks], a.proto[3, ks], a.proto[4, ks] = u1 / un, u2 / un, u3 / un, u4 / un
    end
    ks
end

# ---- §2.3 予測・連続学習 ----
sigmoid(z) = 1.0 / (1.0 + exp(-clamp(z, -30.0, 30.0)))
function predict_slot(a::PersistentAgent, k::Int, f::F4)
    z = 0.0
    for i in 1:4
        z += a.w[i, k] * f[i]
    end
    sigmoid(z)
end
function bin_ent(p)
    q = clamp(p, 1e-9, 1.0 - 1e-9)
    -(q * log(q) + (1.0 - q) * log(1.0 - q))
end
function sgd_step!(a::PersistentAgent, slot::Int, feat::F4, y_bin::Int, lr::Float64)
    t_val = y_bin > 0 ? 1.0 : 0.0
    p = predict_slot(a, slot, feat)
    err = t_val - p
    for i in 1:4
        a.w[i, slot] = clamp(a.w[i, slot] + lr * err * feat[i], -6.0, 6.0)
    end
    nothing
end
function settle_real_sgd!(a::PersistentAgent, k::Int, f::F4, y_obs::Int, hit::Bool, ell_c::Float64)
    a.n_assoc[k] += 1.0
    a.p_assoc[k] = 0.70 * a.p_assoc[k] + 0.30 * 1.0
    a.n_law[k] += 1.0
    alpha_g = a.n_law[k] <= 4 ? 0.45 : 0.25
    a.g_gain[k] = (1.0 - alpha_g) * a.g_gain[k] + alpha_g * (ELL_S - ell_c)
    a.kind === :FIXED_WEIGHT && return nothing
    if a.kind === :NAIVE_ONLINE
        for _ in 1:3
            sgd_step!(a, 1, f, y_obs, 2.2)
        end
        return nothing
    end
    q = a.slot_fifo[k]
    push!(q, (f, y_obs))
    length(q) > FIFO_PER_SLOT && popfirst!(q)
    lr, n = hit ? (1.6, 3) : (3.4, 6)
    for _ in 1:n
        sgd_step!(a, k, f, y_obs, lr)
    end
    for ks in 1:K_SLOTS
        ks == k && continue
        r = a.slot_fifo[ks]
        L = length(r)
        for idx in L:-1:max(1, L - 2)
            ff, yy = r[idx]
            sgd_step!(a, ks, ff, yy, 0.45)
        end
    end
    nothing
end

# ---- §1.3 単一 3 項 EFE ----
softplus(z) = z > 30.0 ? z : log1p(exp(z))
log_pref(a::PersistentAgent, e::Real) = a.k_lin * Float64(e) - a.w_surv * softplus(-(Float64(e) - a.e_ref) / a.tau_surv)
risk(a::PersistentAgent, e::Integer) = e <= 0 ? -log_pref(a, 0.0) + 18.0 : -log_pref(a, e)

function in_known_tv_burst(a::PersistentAgent, t::Int)
    k = a.last_m1_slot
    k > 0 && (t - a.last_m1_t <= 9) && (a.n_assoc[k] >= 2.0) && (a.p_assoc[k] < 0.30)
end

# 今の歩が開いている窓の評価対象スパンに入るか（通常群 [t0+1, t0+8]、FIXED_LAG_ONLY は t0+4 の 1 歩）
function window_eligible(a::PersistentAgent, t::Int)
    a.win_active || return false
    a.fixed_lag ? t == a.win_open + FIXED_LAG : (a.win_open + LAG_MIN <= t <= a.win_expire)
end

# 返り値: (act, risk_val, sal_val, nov_val)。x1・x2 は一切読まない（wake・valid・stress・ラッチ・窓・内部状態だけ）。
function choose_action(a::PersistentAgent, ci::CoreInput, m1_edge::Bool, m2_edge::Bool)
    a.kind === :ALWAYS_ALL && return (ACT_ALL, 0.0, 0.0, 0.0)
    a.kind === :ALWAYS_REST && return (ACT_REST, 0.0, 0.0, 0.0)
    a.kind === :WAKE_BANDIT && return (m2_edge ? ACT_A2 : ACT_REST, 0.0, 0.0, 0.0)
    t = ci.t
    stress = ci.env_stress
    m1_trig = a.cur_err ? (ci.valid[1] && ci.wake[1] >= 2) : (m1_edge && !a.win_active)
    has_due = window_eligible(a, t)
    if has_due
        k_due, p_due = a.win_slot, a.win_p
        due_unc = bin_ent(p_due)
        conf_due = max(p_due, 1.0 - p_due)
    else
        k_due, p_due, due_unc, conf_due = 1, 0.5, 0.0, 0.5
    end
    in_tv = in_known_tv_burst(a, t)
    wmax = 0.0
    for k in 1:K_SLOTS
        s = 0.0
        for i in 1:4
            s += a.w[i, k] * a.w[i, k]
        end
        wmax = max(wmax, sqrt(s))
    end
    pmax = a.p_assoc[1]
    any_young = false
    for k in 1:K_SLOTS
        pmax = max(pmax, a.p_assoc[k])
        any_young |= a.n_assoc[k] < 4.0
    end
    best_act, best_G, best_r, best_s, best_n = ACT_REST, Inf, 0.0, 0.0, 0.0
    for act in (ACT_REST, ACT_A1, ACT_A2, ACT_ALL)
        att1 = act == ACT_A1 || act == ACT_ALL
        att2 = act == ACT_A2 || act == ACT_ALL
        cost = action_cost(act, stress, a.has_mem)
        a.split && att1 && a.E_info < cost && continue
        a.split && act == ACT_A2 && a.E_act < cost && continue
        e_after = a.E_body - cost
        if att2 && m2_edge && has_due
            gain_ok = floor(Int64, BONUS_SCALE * max(0.0, ELL_S - (-log(max(conf_due, 0.501)))))
            e_ok = e_after + gain_ok
            e_ng = max(Int64(0), e_after - C_WRONG_PEN)
            exp_risk = conf_due * risk(a, e_ok) + (1.0 - conf_due) * risk(a, e_ng)
        else
            exp_risk = risk(a, e_after)
        end
        if att1 && m1_trig && !in_tv && wmax > 1.2
            exp_risk -= 0.90 * a.k_lin * Float64(max(Int64(0), Int64(680) - C_A2))
        end
        sal, nov = 0.0, 0.0
        if a.use_info
            if att1 && m1_trig
                sal += a.cur_err ? W_SAL * 1.40 : in_tv ? 0.0 : W_SAL * (0.45 * pmax + (any_young ? 0.55 : 0.08))
            end
            if att2 && m2_edge && has_due
                if a.cur_err
                    nov += W_NOV * (due_unc + 0.50)
                else
                    epist = 1.0 / (1.0 + 0.65 * a.n_law[k_due])
                    learnable = (a.n_law[k_due] < 4.0 || a.g_gain[k_due] > -0.15) ? 1.0 : epist
                    nov += W_NOV * due_unc * a.p_assoc[k_due] * learnable
                end
            end
            if (att1 || att2) && !m1_trig && !m2_edge
                sal += 0.01
            end
        end
        G = exp_risk - (sal + nov)
        if G < best_G
            best_act, best_G, best_r, best_s, best_n = act, G, exp_risk, sal, nov
        end
    end
    (best_act, best_r, best_s, best_n)
end

# ---- §1.4 毎歩の処理 ①〜⑨ ----
telemetry(a, act, pred_sign, settled, hit_obs, bonus, pen, rv, sv, nv, slot, pre, e1, e2, drop, wos, wop) =
    (act = act, pred_sign = pred_sign, settled = settled, hit_obs = hit_obs, bonus = Int64(bonus), pen = Int64(pen),
     risk_val = rv, sal_val = sv, nov_val = nv, slot_used = slot, e_body = a.E_body, alive_pre_act = pre, alive = a.alive,
     m1_edge = e1, m2_edge = e2, dropped_m1_edge = drop, win_open_at_settle = wos, win_opened = wop)

dead_now(a::PersistentAgent) = a.E_body <= 0 || (a.split && a.E_act <= 0)

function step_agent!(a::PersistentAgent, ci::CoreInput)
    a.alive || return telemetry(a, ACT_REST, 0, false, 0, 0, 0, 0.0, 0.0, 0.0, 0, false, false, false, false, 0, 0)
    t = ci.t
    # ① 嵐散逸 → 吸収死
    if ci.storm_ratio > 0.0
        sd = min(a.E_body, round(Int64, Float64(a.E_body) * ci.storm_ratio))
        a.E_body -= sd
        a.E_diss += sd
        if a.split
            di = min(a.E_info, round(Int64, Float64(a.E_info) * ci.storm_ratio))
            da = sd - di
            if da > a.E_act
                da = a.E_act
                di = sd - da
            end
            a.E_info -= di
            a.E_act -= da
        end
    end
    if dead_now(a)
        a.alive = false
        return telemetry(a, ACT_REST, 0, false, 0, 0, 0, 0.0, 0.0, 0.0, 0, false, false, false, false, 0, 0)
    end
    # ② 立上りエッジ検出・静寂バースト解除
    m1_edge = ci.valid[1] && ci.wake[1] >= 2 && a.m1_armed
    m2_edge = ci.valid[2] && ci.wake[2] >= 2 && a.m2_armed
    (!ci.valid[1] || ci.wake[1] < 2) && (a.last_m1_slot = 0)
    # ③ 行動選択（x1・x2 非参照）
    act, rv, sv, nv = choose_action(a, ci, m1_edge, m2_edge)
    att1 = act == ACT_A1 || act == ACT_ALL
    att2 = act == ACT_A2 || act == ACT_ALL
    # ④ 行動費 → 吸収死（⑤〜⑨ を実行しない）
    cost = action_cost(act, ci.env_stress, a.has_mem)
    if a.split
        if att1
            paid = min(a.E_info, cost)
            a.E_info -= paid
        else
            paid = min(a.E_act, cost)
            a.E_act -= paid
        end
    else
        paid = min(a.E_body, cost)
    end
    a.E_body -= paid
    a.E_diss += paid
    if dead_now(a)
        a.alive = false
        return telemetry(a, act, 0, false, 0, 0, 0, rv, sv, nv, 0, true, m1_edge, m2_edge, false, 0, 0)
    end
    # ⑤ 既存窓の決済優先 → 満期処理、無窓なら A2 単独判定
    pred_sign, settled, hit_obs, bonus, pen, wos = 0, false, 0, Int64(0), Int64(0), 0
    f2 = (0.0, 0.0, 0.0, 0.0)
    att2 && ci.valid[2] && (f2 = update_and_norm!(a.norm2, ci.x2))
    had_win = a.win_active
    if had_win
        if window_eligible(a, t)
            a.win_all_valid &= ci.valid[2]
            m2_edge && (a.win_saw_m2_edge = true)
            if att2 && m2_edge
                k_due = a.win_slot
                p_due = a.win_p
                pred_sign = p_due >= 0.5 ? 1 : -1
                y_obs = f2[3] >= 0.0 ? 1 : -1
                hit = pred_sign == y_obs
                p_y = y_obs > 0 ? p_due : 1.0 - p_due
                ell_c = -log(clamp(p_y, 1e-4, 1.0 - 1e-4))
                if hit
                    bonus = floor(Int64, BONUS_SCALE * max(0.0, ELL_S - ell_c))
                else
                    pen = C_WRONG_PEN
                end
                settle_real_sgd!(a, k_due, a.win_f1, y_obs, hit, ell_c)
                settled = true
                hit_obs = hit ? 1 : -1
                wos = a.win_open
                a.win_active = false
            end
        end
        if a.win_active && t >= a.win_expire
            if a.win_all_valid && !a.win_saw_m2_edge
                a.n_assoc[a.win_slot] += 1.0
                a.p_assoc[a.win_slot] *= 0.40
            end
            a.win_active = false
        end
    elseif att2 && ci.valid[2] && m2_edge
        pred_sign = 1
        y_obs = f2[3] >= 0.0 ? 1 : -1
        hit = pred_sign == y_obs
        !hit && (pen = C_WRONG_PEN)
        hit_obs = hit ? 1 : -1
    end
    # ⑥ M1 精査・新規窓オープン（τ = 0 は評価対象スパンに入らない）
    slot_used, dropped, opened = 0, false, 0
    trig1 = a.cur_err ? (ci.valid[1] && ci.wake[1] >= 2) : m1_edge
    m1_edge && a.win_active && (dropped = true)
    if att1 && ci.valid[1]
        f1 = update_and_norm!(a.norm1, ci.x1)
        if trig1
            k = match_or_alloc_slot!(a, f1)
            slot_used = k
            a.last_m1_slot = k
            a.last_m1_t = t
            is_known_tv = !a.cur_err && (a.n_assoc[k] >= 2.0) && (a.p_assoc[k] < 0.30)
            if !is_known_tv && !a.win_active
                a.win_active = true
                a.win_open = t
                a.win_expire = t + (a.fixed_lag ? FIXED_LAG : LAG_MAX)
                a.win_slot = k
                a.win_f1 = f1
                a.win_p = predict_slot(a, k, f1)
                a.win_all_valid = true
                a.win_saw_m2_edge = false
                opened = t
            end
        end
    end
    # ⑦ 立上りラッチ更新（欠測では変えない）
    ci.valid[1] && (a.m1_armed = ci.wake[1] < 2)
    ci.valid[2] && (a.m2_armed = ci.wake[2] < 2)
    # ⑧ 誤答罰 → 吸収死（⑨ を実行しない）
    if pen > 0
        dp = a.split ? min(a.E_act, pen) : min(a.E_body, pen)
        a.split && (a.E_act -= dp)
        a.E_body -= dp
        a.E_diss += dp
        if dead_now(a)
            a.alive = false
            return telemetry(a, act, pred_sign, settled, hit_obs, bonus, pen, rv, sv, nv, slot_used, true, m1_edge, m2_edge, dropped, wos, opened)
        end
    end
    # ⑨ 報酬補充（⑤ により bonus > 0 と pen > 0 は排他）
    sup = min(a.E_env, BASE_SUPPLY + bonus)
    a.E_env -= sup
    a.E_body += sup
    if a.split
        add_i = round(Int64, Float64(sup) * (a.rho / 100.0))
        a.E_info += add_i
        a.E_act += sup - add_i
    end
    telemetry(a, act, pred_sign, settled, hit_obs, bonus, pen, rv, sv, nv, slot_used, true, m1_edge, m2_edge, dropped, wos, opened)
end

# ---- リプレイ監査用の状態ハッシュ（全状態・ラッチ・窓・重みは reinterpret(UInt64)） ----
wbits(io, x::Float64) = write(io, reinterpret(UInt64, x))
function state_hash(a::PersistentAgent)::String
    io = IOBuffer()
    write(io, codeunits(String(a.kind)))
    write(io, UInt8(0))
    for x in (a.k_lin, a.w_surv, a.e_ref, a.tau_surv)
        wbits(io, x)
    end
    write(io, a.use_info, a.cur_err, a.has_mem, a.split, a.fixed_lag, Int64(a.rho))
    write(io, a.E_env, a.E_body, a.E_diss, a.E_info, a.E_act, a.alive)
    for cn in (a.norm1, a.norm2)
        write(io, Int64(cn.n))
        wbits(io, cn.rms)
    end
    for k in 1:K_SLOTS
        write(io, a.proto_init[k])
        for i in 1:4
            wbits(io, a.proto[i, k])
            wbits(io, a.w[i, k])
        end
        wbits(io, a.p_assoc[k]); wbits(io, a.n_assoc[k]); wbits(io, a.g_gain[k]); wbits(io, a.n_law[k])
        q = a.slot_fifo[k]
        write(io, Int64(length(q)))
        for (f, y) in q
            for i in 1:4
                wbits(io, f[i])
            end
            write(io, Int64(y))
        end
    end
    write(io, Int64(a.last_m1_slot), Int64(a.last_m1_t), a.m1_armed, a.m2_armed)
    write(io, a.win_active, Int64(a.win_open), Int64(a.win_expire), Int64(a.win_slot))
    for i in 1:4
        wbits(io, a.win_f1[i])
    end
    wbits(io, a.win_p)
    write(io, a.win_all_valid, a.win_saw_m2_edge)
    bytes2hex(sha256(take!(io)))
end

end # module
