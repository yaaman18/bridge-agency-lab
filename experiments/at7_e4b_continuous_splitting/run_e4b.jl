# run_e4b.jl — Stage AT7 E4b 確定仕様 r1.3（連続高分散ノイズ E1 × 財布駆動の STM つき自律状態分裂、方式 1）の隔離実装
# 正本仕様: discussion/notes/S-AT7-E4B-CONTINUOUS-STATE-SPLITTING.md（SHA-256 d6c737f8...（r1.3））、定数と事前予測は e4b_config.toml だけから読む。
# 手本: experiments/at7_e4a_state_splitting/run_e4a.jl（E4a r1.4、codex-lab Round 3 ACCEPT）を写し、E4b の差分だけを書き換えた。
#   julia experiments/at7_e4b_continuous_splitting/run_e4b.jl --mode unit   使い捨て seed 991001..991010 の U1..U8（CAL / TEST は使わない）
#   julia experiments/at7_e4b_continuous_splitting/run_e4b.jl --mode run    凍結（experiments/freeze-at7-e4b.txt）照合・U2 事前監査・O_EXCL の印のあと
#                                                                          CAL 711201..32 → TEST 711301..32 を 1 回だけ
# phenomenal_claim = :not_certified 固定。用語は「運用中の重み更新（連続学習）」。
#
# 仕様の文面が一意に決めない点の読み（実装上の解釈、I-R で点検を受ける）。I1〜I9 は E4a の読みを引き継ぎ、E4b での変更を併記する:
#  I1 q は奇数歩の P(A) と偶数歩の P(C1) の両方に掛ける（q = 0.50 だけ、付録なし）。
#  I2 ハブの対応ビット π_j は「直前 A のときの y」、直前 B なら 3 - π_j、確率 η で反転。SIMPLE_NONALIAS は C1 -> 1, C2 -> 2 を同じ反転列で反転。
#  I3 STM は pending の間は追記しない（合格した窓を保持）。クールダウンは t > 終了歩 で再充填を始める。
#  I4 STM_fit の候補選びは最尤 p̂ = k/n（0 log 0 = 0）、ΔL_val は Beta(1,1) 予測確率（nats）。Δr̂_val は STM_val に実測記録した
#     (y_t, G_t, L_t) で実現行動収益を数えた 1 訪問あたりの差（E4b: 損益の大きさは記録の G_t / L_t だけ、真の型は読まない）。
#  I5 並走シャドウは分裂中ずっと計数を追い（純益はライブ検証の 160 歩だけ）、統合のたびにシャドウ計数へ戻す。
#  I6 対照腕の判定は E4a と同じ（PURE_BIC_*・SPLIT_WALLET・FREE_SPLIT・NO_STM_SPLIT）。SPLIT_WALLET の配分率の記号は rho_split。
#     ORACLE_TOKEN は真の o_t を受け取る E4B と同じ規則の腕（E_reserve の流動性ゲートつき）、ORACLE_FIXED_S は E4a の ORACLE_FIXED_S。
#  I7 （E4b で変更）τ_exec は内部トークンのどれか（誤分裂を含む）への初回分裂実行歩。真ハブ対応トークンの初回は τ_true_exec（診断）。
#  I8 真分裂到達は保守側: e1_valid、生存、真対象ハブ対応の符号語すべてが A/B 対応の符号語 h* で分裂・最後の分裂 <= 1840・検証完走、
#     かつ非対象の符号語はすべて未分裂。ORACLE_* は真の o 空間で同じ述語（e1_valid は問わない）。
#  I9 符号勝ちは厳密 >（同点は勝ちに数えない）、分母は 32。Holm は score_E 符号検定と McNemar の p 値族（rho_env ごと）に掛けて参考表示。
#  J1 連続観測: d_1 = σ_dist ξ_1（定常の初期値）、d_t = ρ d_{t-1} + sqrt(1 - ρ^2) σ_dist ξ_t。両 rho_env は同じ ξ・ε_sig・o_t を共有する。
#     Q・U_sig は Gaussian 行列の QR（R の対角の符号で補正）による Haar 一様。U_sig の第 1〜4 列を 4 型に当てる。
#     o_t は 5 環境で共有（E4a と同じく y だけが環境ごとに違う）ので x_t も 5 環境で同一、SHUFFLE は ALIAS と x・o がビット一致。
#  J2 探索期は同じ seed の乱数列から運用期のあとに引いた独立ストリーム（3000 歩、同じ Q・U_sig・rho_env・環境規則）。
#     観測マスクは 1 歩 1 回のベルヌーイ（p_obs = 0.30）で、観測歩には 3 ビット f_t を全部見る（n_h は 3 ヘッドで等しい）。
#  J3 ScalarRMS は全歩の ||x_t||^2 / 16 の累積平均（当該歩を含む因果）で x̃ = x / sqrt(ms + 1e-8)。ヘッドは V = 0, c = 0 から、
#     重み勾配 (σ(z) - f) x̃ の各成分を [-10, 10]、ロジット z を [-8, 8] に切る。L2 は重みだけ（切片なし）。
#     Polyak 平均は観測歩の更新ごとの等重み累積平均。推論（ŷ）は Polyak 平均だけで行う。
#  J4 有効観測門: min_h n_h >= 120 を満たした歩から ŷ を FIFO（64）に積み、満杯の歩で開門。最遠点初期化は FIFO 平均から最遠の点を
#     第 1 符号語、以後は既選択への最小距離が最大の点（同点は最古）。FSCL は開門後の全歩（観測の有無によらない）で
#     k* = argmin f_k ||ŷ - μ_k||^2（同点は最小 k）、μ_k* += 0.05 (ŷ - μ_k*)、f は 0.98 / 0.02 の EMA（初期 1/4）。
#     死符号: 開門から 100 歩ごとの窓で勝ち 0 の符号語を、FIFO の中で他の符号語への最小距離が最大の点へ移し f_k = 1/4 に戻す。
#  J5 凍結器 tokenize_frozen! は凍結した ScalarRMS 尺度・V_avg・c_avg・符号帳で ŷ を作り純最近傍（同点は最小 k）。
#     π_E1 は探索末尾 500 歩の 4x4 混同行列（真 o × 符号語）でトレース最大の順列（24 通り、辞書順で最初）を代表に採る。
#     e1_valid = 開門済み ∧ 未使用符号語なし ∧（最適順列が複数なら、真対象ハブ集合の像がすべての最適順列で同じ）。
#     A/B 対応符号語はすべての最適順列で A/B に当たる符号語だけ（I8 の保守側）。π_E1 と混同行列はエージェントに渡さない。
#  J6 不要分裂: 非神託腕は π_E1 代表順列で真対象ハブに当たらない符号語への分裂、神託腕は真の非対象観測への分裂。
using Random, Statistics, Printf, Dates, SHA, TOML, LinearAlgebra

const HERE = @__DIR__
const REPO = normpath(joinpath(HERE, "..", ".."))
const CFG_PATH = joinpath(HERE, "e4b_config.toml")
const CFG_RAW = read(CFG_PATH)
const CFG = TOML.parse(String(copy(CFG_RAW)))
const SELF_RAW = read(@__FILE__)
const SPEC = joinpath(REPO, CFG["meta"]["spec"])
const FREEZE = joinpath(REPO, "experiments", "freeze-at7-e4b.txt")
const OUT = joinpath(HERE, "out")
const STAMP = "test_started.stamp"
const PHENOMENAL_CLAIM = :not_certified

const DP_PATH = joinpath(HERE, "dp_audit_e4b.jl")
const DP_RAW = read(DP_PATH)                                    # 1 回だけ読み、そのバイト列を実行し凍結とも照合する（二度読みしない）
include_string(Main, String(copy(DP_RAW)), DP_PATH)

# ---- 定数（TOML の写し） ----
const W = CFG["wallet"]; const EN = CFG["env"]; const PR = CFG["predictor"]; const SP = CFG["split"]; const GT = CFG["gates"]; const E1C = CFG["e1"]
const T = Int(W["T"]); const T_E1 = Int(W["T_E1"])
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
const O4 = Int(EN["O"]); const RHOS = Float64.(EN["rho_env"]); const NR = length(RHOS)
const DX = Int(EN["D_x"]); const DS = Int(EN["D_sig"]); const DD = Int(EN["D_dist"])
const SIG_SIG = Float64(EN["sigma_sig"]); const SIG_DIST = Float64(EN["sigma_dist"])
const P_OBS = Float64(E1C["p_obs"]); const NH = Int(E1C["heads"]); const ETA0 = Float64(E1C["eta0"]); const ETA_N = Float64(E1C["eta_n"])
const L2 = Float64(E1C["l2"]); const GCLIP = Float64(E1C["grad_clip"]); const ZCLIP = Float64(E1C["logit_clip"]); const RMS_EPS = Float64(E1C["rms_eps"])
const N_GATE = Int(E1C["n_gate"]); const FIFO_N = Int(E1C["fifo"]); const KC = Int(E1C["K"]); const FSCL_LR = Float64(E1C["fscl_lr"])
const F_KEEP = Float64(E1C["f_keep"]); const F_GAIN = Float64(E1C["f_gain"]); const DEAD_WIN = Int(E1C["dead_window"]); const RECODE = Int(E1C["recode_last"])
@assert TOTAL_E == E_INIT + E_SRC_INIT
@assert C_SPLIT == 680 && C_STATE == 1 && T == 2000 && T_E1 == 3000 && STM_CAP == 32 && T_VERIFY == 160
@assert O4 == O_MAX == KC == 4 && DX == DS + DD && T_E1 == Int(E1C["T_E1"]) && S_ALLOC >= max(O_MAX + 2 * O_MAX, O_MAX^2)
const G_SEQ = Int64[isodd(t) ? G_SAFE : G_HUB for t in 1:T]   # 決済後に開示される G_t（奇数歩 = 安全、偶数歩 = ハブ）
const L_SEQ = Int64[isodd(t) ? L_SAFE : L_HUB for t in 1:T]

# ---- 腕・環境・タイミング ----
const E4B, FIXED_SMALL, FIXED_SMAX, NO_LIQ, BIC, BIC_CAL, SPLITW, FREE, NO_STM, ORACLE_TOK, ORACLE_FIX = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
const ARM_NAMES = ("E4B_WALLET_SPLIT", "FIXED_SMALL_S", "FIXED_S_MAX", "NO_LIQ_SPLIT", "PURE_BIC_SPLIT", "PURE_BIC_CAL",
                   "SPLIT_WALLET", "FREE_SPLIT", "NO_STM_SPLIT", "ORACLE_TOKEN", "ORACLE_FIXED_S")
const ARMS = 1:11
const ALIAS, MIXED, COIN, SHUFFLE, SIMPLE = 1, 2, 3, 4, 5
const ENV_NAMES = ("ALIAS", "MIXED", "COIN", "SHUFFLE", "SIMPLE_NONALIAS")
const ENVS = 1:5
const TIGHT, LOOSE = 1, 2
const TIM_NAMES = ("TIGHT_EARLY", "LOOSE_EARLY")
const BB = (b_sched(CFG["timing"]["tight"], T), b_sched(CFG["timing"]["loose"], T))
is_dyn(arm) = arm in (E4B, NO_LIQ, BIC, BIC_CAL, SPLITW, FREE, NO_STM, ORACLE_TOK)
uses_true(arm) = arm == ORACLE_TOK || arm == ORACLE_FIX          # 真の離散 o_t を受け取る神託腕（診断・非ゲート）
rho_lab(ri) = @sprintf("rho_env %.2f", RHOS[ri])

# 経路の印（step_agent! の戻り値）
const P_NORMAL, P_EVAL, P_SPLIT, P_PRUNE, P_DEAD = 1, 2, 4, 8, 16

struct Params
    tau_ll::Float64
    e_reserve::Int64
    lambda::Float64       # PURE_BIC_CAL 用（PURE_BIC_SPLIT は常に LAMBDA_BIC）
    rho_split::Int64      # SPLIT_WALLET 用（%）
end
const UNIT_PARAMS = Params(CFG["cal"]["unit_tau_ll"], CFG["cal"]["unit_e_reserve"], CFG["cal"]["unit_lambda_bic"], CFG["cal"]["unit_rho_split"])

# ---- 探索期 E1 記号接地（PSR_VQ_A_POLYAK、3 ヘッド）と凍結器 ----
struct FrozenE1                 # エージェントが使う凍結器（尺度・Polyak 平均・符号帳だけ）
    inv_scale::Float64
    V::Matrix{Float64}          # NH × DX
    c::Vector{Float64}          # NH
    C::Matrix{Float64}          # NH × KC
end
struct E1Eval                   # 評価専用（エージェントの判断には渡さない）
    opened::Bool; t_open::Int
    conf::Matrix{Int}           # O4 × KC（真 o × 符号語）、探索末尾 500 歩の再符号化
    perm::NTuple{4,Int}         # 代表 π_E1: 真 o -> 符号語
    nopt::Int; valid::Bool; unused::Int
    ab_tok::Vector{Bool}        # すべての最適順列で A / B に当たる符号語
    tgt_tok::Vector{Bool}       # 代表 π_E1 で真対象ハブに当たる符号語
end

@inline sig_clip(z::Float64) = 1.0 / (1.0 + exp(-clamp(z, -ZCLIP, ZCLIP)))

@inline function nearest(C::Matrix{Float64}, yt::Vector{Float64})
    best = 1; bd = Inf
    @inbounds for k in 1:KC
        d = 0.0
        for h in 1:NH
            u = yt[h] - C[h, k]; d += u * u
        end
        if d < bd
            bd = d; best = k
        end
    end
    best
end

# 凍結 E1 による 1 歩の符号化（固定長バッファ xt / yt だけを書き換える、0 bytes）
@inline function tokenize_frozen!(xt::Vector{Float64}, yt::Vector{Float64}, fe::FrozenE1, x::Matrix{Float64}, t::Int)
    s = fe.inv_scale
    @inbounds for i in 1:DX
        xt[i] = x[i, t] * s
    end
    @inbounds for h in 1:NH
        z = fe.c[h]
        for i in 1:DX
            z += fe.V[h, i] * xt[i]
        end
        yt[h] = sig_clip(z)
    end
    nearest(fe.C, yt)
end

# 参照符号化器（確保あり、事前計算と U2 のビット一致照合だけに使う。演算順は tokenize_frozen! と同じ）
function tokenize_ref(fe::FrozenE1, x::Matrix{Float64}, t::Int)
    xt = [x[i, t] * fe.inv_scale for i in 1:DX]
    yt = [sig_clip(foldl(+, (fe.V[h, i] * xt[i] for i in 1:DX); init = fe.c[h])) for h in 1:NH]
    d = [foldl(+, ((yt[h] - fe.C[h, k]) * (yt[h] - fe.C[h, k]) for h in 1:NH); init = 0.0) for k in 1:KC]
    argmin(d)
end

@inline function sqd(F::Matrix{Float64}, j::Int, C::Matrix{Float64}, k::Int)
    s = 0.0
    for h in 1:NH
        u = F[h, j] - C[h, k]; s += u * u
    end
    s
end

# 決定論的最遠点初期化（J4）
function farthest_init!(C::Matrix{Float64}, F::Matrix{Float64}, n::Int)
    m = zeros(NH, 1)
    for j in 1:n, h in 1:NH
        m[h, 1] += F[h, j] / n
    end
    jb = 1; bd = -1.0
    for j in 1:n
        d = sqd(F, j, m, 1); d > bd && (bd = d; jb = j)
    end
    C[:, 1] .= F[:, jb]
    for k in 2:KC
        jb = 1; bd = -1.0
        for j in 1:n
            d = minimum(sqd(F, j, C, kk) for kk in 1:k-1)
            d > bd && (bd = d; jb = j)
        end
        C[:, k] .= F[:, jb]
    end
    C
end

# 死符号の再配置（J4）。戻り値は再配置した数
function relocate_dead!(C::Matrix{Float64}, f::Vector{Float64}, wins::Vector{Int}, F::Matrix{Float64}, n::Int)
    nrel = 0
    for k in 1:KC
        wins[k] == 0 || continue
        jb = 1; bd = -1.0
        for j in 1:n
            d = Inf
            for kk in 1:KC
                kk == k && continue
                d = min(d, sqd(F, j, C, kk))
            end
            d > bd && (bd = d; jb = j)
        end
        C[:, k] .= F[:, jb]
        f[k] = 1 / KC; nrel += 1
    end
    nrel
end

# 探索期の 2 段オンライン学習（J2〜J4）。f3 は 3 ビット事後フィードバック、obs は観測マスク
function train_e1(xe::Matrix{Float64}, f3::Matrix{Int8}, obs::BitVector)
    n = size(xe, 2)
    V = zeros(NH, DX); c = zeros(NH); Va = zeros(NH, DX); ca = zeros(NH)
    nh = zeros(Int, NH); npoly = 0; ms = 0.0
    xt = zeros(DX); yt = zeros(NH)
    F = zeros(NH, FIFO_N); fn = 0; fh = 1
    C = zeros(NH, KC); f = fill(1 / KC, KC); wins = zeros(Int, KC)
    opened = false; t_open = 0; nrel = 0
    for t in 1:n
        # ScalarRMS（当該歩を含む累積平均）
        s2 = 0.0
        for i in 1:DX
            s2 += xe[i, t] * xe[i, t]
        end
        ms += (s2 / DX - ms) / t
        isc = 1 / sqrt(ms + RMS_EPS)
        for i in 1:DX
            xt[i] = xe[i, t] * isc
        end
        # 第 2 段: Polyak 平均だけで ŷ を作り、有効観測門 → 最遠点初期化 → FSCL ＋死符号再配置
        if opened || minimum(nh) >= N_GATE
            for h in 1:NH
                z = ca[h]
                for i in 1:DX
                    z += Va[h, i] * xt[i]
                end
                yt[h] = sig_clip(z)
            end
            for h in 1:NH
                F[h, fh] = yt[h]
            end
            fh = fh == FIFO_N ? 1 : fh + 1; fn = min(fn + 1, FIFO_N)
            if !opened
                if fn == FIFO_N
                    farthest_init!(C, F, fn); opened = true; t_open = t
                end
            else
                kb = 1; bd = Inf
                for k in 1:KC
                    s = 0.0
                    for h in 1:NH
                        u = yt[h] - C[h, k]; s += u * u
                    end
                    s *= f[k]
                    s < bd && (bd = s; kb = k)
                end
                for h in 1:NH
                    C[h, kb] += FSCL_LR * (yt[h] - C[h, kb])
                end
                for k in 1:KC
                    f[k] = F_KEEP * f[k] + F_GAIN * (k == kb)
                end
                wins[kb] += 1
                if (t - t_open) % DEAD_WIN == 0
                    nrel += relocate_dead!(C, f, wins, F, fn); fill!(wins, 0)
                end
            end
        end
        # 第 1 段: 観測歩だけ 3 ヘッドの凸ロジスティック SGD と等重み累積 Polyak 平均
        if obs[t]
            for h in 1:NH
                z = c[h]
                for i in 1:DX
                    z += V[h, i] * xt[i]
                end
                g = sig_clip(z) - f3[h, t]
                η = ETA0 / sqrt(1 + nh[h] / ETA_N)
                for i in 1:DX
                    gi = clamp(g * xt[i], -GCLIP, GCLIP)
                    V[h, i] -= η * (gi + L2 * V[h, i])
                end
                c[h] -= η * g
                nh[h] += 1
            end
            npoly += 1
            for h in 1:NH
                for i in 1:DX
                    Va[h, i] += (V[h, i] - Va[h, i]) / npoly
                end
                ca[h] += (c[h] - ca[h]) / npoly
            end
        end
    end
    opened || (fn > 0 && farthest_init!(C, F, fn))   # 未開門（e1_valid = false）でも符号化器を定義する
    (fe = FrozenE1(1 / sqrt(ms + RMS_EPS), Va, ca, C), opened = opened, t_open = t_open, n_obs = npoly, n_reloc = nrel)
end

# 探索末尾 RECODE 歩を最終凍結器で再符号化した混同行列（真 o × 符号語）
function e1_recode(fe::FrozenE1, xe::Matrix{Float64}, oe::Vector{Int8})
    n = size(xe, 2); conf = zeros(Int, O4, KC); xt = zeros(DX); yt = zeros(NH)
    for t in n-RECODE+1:n
        conf[oe[t], tokenize_frozen!(xt, yt, fe, xe, t)] += 1
    end
    conf
end

function perms4()
    out = NTuple{4,Int}[]
    for a in 1:4, b in 1:4, c in 1:4, d in 1:4
        length(unique((a, b, c, d))) == 4 && push!(out, (a, b, c, d))
    end
    out
end
const PERMS4 = perms4()       # 24 通り、辞書順

# π_E1 と潰れ・非一意の保守処理（J5、評価専用）
function e1_eval(conf::Matrix{Int}, opened::Bool, t_open::Int, tgt::Vector{Bool})
    sc = [sum(conf[o, p[o]] for o in 1:O4) for p in PERMS4]
    mx = maximum(sc)
    opt = [PERMS4[i] for i in eachindex(PERMS4) if sc[i] == mx]
    perm = opt[1]
    unused = count(k -> sum(conf[:, k]) == 0, 1:KC)
    img(p) = sort([p[o] for o in 1:O4 if tgt[o]])
    same_tgt = all(p -> img(p) == img(perm), opt)
    valid = opened && unused == 0 && same_tgt
    tgt_tok = [any(o -> tgt[o] && perm[o] == k, 1:O4) for k in 1:KC]
    ab_tok = [all(p -> p[1] == k || p[2] == k, opt) for k in 1:KC]
    E1Eval(opened, t_open, conf, perm, length(opt), valid, unused, ab_tok, tgt_tok)
end

struct Stream
    o::Vector{Int8}       # 真の生観測型（評価と神託腕だけが読む）
    y::Vector{Int8}
    g::Vector{Int64}; l::Vector{Int64}   # 決済後に開示される G_t / L_t
    x::Matrix{Float64}    # DX × T、行動前にエージェントが受け取る唯一の観測
    fe::FrozenE1
    tok::Vector{Int8}     # 参照符号化器で事前計算したトークン列（診断と U2 のビット一致照合だけ）
    ev::E1Eval
    O::Int
    target::Vector{Bool}  # 長さ O_MAX、真エイリアシング対象の生観測（真の o 空間）
end

# ---- 外生ストリーム（seed ごと、全腕・両タイミングで共有） ----
function haar(rng::AbstractRNG, n::Int)
    F = qr(randn(rng, n, n))
    Matrix(F.Q) .* transpose(sign.(diag(F.R)))
end

# 1 系列ぶんの生観測型と 5 環境の y（E4a の make_streams と同じ引き方）と連続観測の雑音
function draw_base(rng::AbstractRNG, n::Int, η::Float64, π::NTuple{2,Int}, mixed_hub::Int, q::Float64)
    ab = zeros(Int8, n); hb = zeros(Int8, n); flip = falses(n); coin = zeros(Int8, n)
    for t in 1:n
        u1 = rand(rng); u2 = rand(rng); u3 = rand(rng); u4 = rand(rng)
        ab[t] = u1 < q ? 1 : 2
        hb[t] = u2 < q ? 3 : 4
        flip[t] = u3 < η
        coin[t] = u4 < 0.5 ? 1 : 2
    end
    evens = collect(2:2:n)
    perm = randperm(rng, length(evens))
    eps = randn(rng, DS, n); xi = randn(rng, DD, n)
    o = zeros(Int8, n)
    ya = zeros(Int8, n); ym = zeros(Int8, n); yc = zeros(Int8, n); ys = zeros(Int8, n); yn = zeros(Int8, n)
    for t in 1:n
        if isodd(t)
            o[t] = ab[t]
            ya[t] = ym[t] = yc[t] = yn[t] = ab[t]
        else
            j = Int(hb[t]); ctx = Int(o[t-1])
            o[t] = j
            yA = π[j-2]
            yal = ctx == 1 ? yA : 3 - yA
            flip[t] && (yal = 3 - yal)
            ya[t] = yal
            ym[t] = j == mixed_hub ? yal : coin[t]
            yc[t] = coin[t]
            ysn = j == 3 ? 1 : 2
            flip[t] && (ysn = 3 - ysn)
            yn[t] = ysn
        end
    end
    ys .= ya
    for (k, t) in enumerate(evens)
        ys[t] = ya[evens[perm[k]]]
    end
    (o = o, y = (ya, ym, yc, ys, yn), eps = eps, xi = xi, flip = flip)
end

# x_t = Q [U_sig[:, o_t] + σ_sig ε_t; d_t(ρ)]（J1）
function build_x(Q::Matrix{Float64}, U::Matrix{Float64}, o::Vector{Int8}, eps::Matrix{Float64}, xi::Matrix{Float64}, ρ::Float64)
    n = length(o); x = zeros(DX, n); v = zeros(DX); a = sqrt(1 - ρ^2) * SIG_DIST
    for t in 1:n
        for i in 1:DS
            v[i] = U[i, o[t]] + SIG_SIG * eps[i, t]
        end
        for i in 1:DD
            v[DS+i] = t == 1 ? SIG_DIST * xi[i, 1] : ρ * v[DS+i] + a * xi[i, t]
        end
        mul!(view(x, :, t), Q, v)
    end
    x
end

# 3 ビット事後フィードバック f_t = (y == 1, safe, hub C1)（行動に非依存、隠れ文脈の教師は 0 bit）
function feedback(o::Vector{Int8}, y::Vector{Int8})
    n = length(o); f = zeros(Int8, NH, n)
    for t in 1:n
        f[1, t] = y[t] == 1; f[2, t] = isodd(t); f[3, t] = iseven(t) && o[t] == 3
    end
    f
end

function make_streams(seed::Integer; keep::Bool = false)
    q = Float64(EN["q"])
    rng = MersenneTwister(seed)
    η = EN["eta_lo"] + (EN["eta_hi"] - EN["eta_lo"]) * rand(rng)
    π = (rand(rng) < 0.5 ? 1 : 2, rand(rng) < 0.5 ? 1 : 2)
    mixed_hub = rand(rng) < 0.5 ? 3 : 4
    Q = haar(rng, DX); U = haar(rng, DS)
    op = draw_base(rng, T, η, π, mixed_hub, q)          # 運用期
    ex = draw_base(rng, T_E1, η, π, mixed_hub, q)       # 探索期（独立）
    obs = BitVector([rand(rng) < P_OBS for _ in 1:T_E1])
    tg(ids) = [i in ids for i in 1:O_MAX]
    targets = (tg((3, 4)), tg((mixed_hub,)), tg(()), tg(()), tg(()))
    fb = Tuple(feedback(ex.o, ex.y[e]) for e in ENVS)
    xo = Tuple(build_x(Q, U, op.o, op.eps, op.xi, ρ) for ρ in RHOS)
    xe = Tuple(build_x(Q, U, ex.o, ex.eps, ex.xi, ρ) for ρ in RHOS)
    env = Tuple(Tuple(begin
            tr = train_e1(xe[ri], fb[e], obs)
            ev = e1_eval(e1_recode(tr.fe, xe[ri], ex.o), tr.opened, tr.t_open, targets[e])
            tok = Int8[tokenize_ref(tr.fe, xo[ri], t) for t in 1:T]
            Stream(op.o, op.y[e], G_SEQ, L_SEQ, xo[ri], tr.fe, tok, ev, O4, targets[e])
        end for e in ENVS) for ri in 1:NR)
    (eta = η, pi = π, mixed_hub = mixed_hub, Q = Q, U = U, env = env,
     op = keep ? op : nothing, ex = keep ? (base = ex, obs = obs, x = xe, fb = fb) : nothing)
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
    s_active::Int; prev::Int; tok::Int
    n1::Vector{Int64}; n2::Vector{Int64}                     # 状態の計数（初期 (1,1)）
    splitd::Vector{Bool}; hstar::Vector{Int}; split_t::Vector{Int}
    verifying::Vector{Bool}; verify_end::Vector{Int}
    sh1::Vector{Int64}; sh2::Vector{Int64}; clone_net::Vector{Int64}; shadow_net::Vector{Int64}
    pending::Vector{Bool}; pend_h::Vector{Int}
    stm_c::Matrix{Int8}; stm_y::Matrix{Int8}; stm_g::Matrix{Int64}; stm_l::Matrix{Int64}
    stm_n::Vector{Int}; stm_head::Vector{Int}; stm_t0::Vector{Int}; cool_until::Vector{Int}
    cum_splits::Vector{Int}
    n_prune::Int; n_evals::Int; tau_exec::Int
    first_split_t::Vector{Int}                               # 符号語別の初回分裂実行歩（内部トークンだけで記録、評価情報は読まない）
    paid_split::Int64; paid_maint::Int64; paid_loss::Int64; gained::Int64
    ll_late::Float64
    viol::Int; overflow::Int; revive::Int; nonfinite::Int
    xt::Vector{Float64}; yt::Vector{Float64}                 # tokenize_frozen! の作業バッファ（固定長）
end

function make_agent(arm::Int, O::Int, p::Params; target = falses(O_MAX))
    a = Agent(arm, O, O, arm == NO_STM ? STM_CAP_NS : STM_CAP, p,
              E_INIT, Int64(0), E_SRC_INIT, Int64(0), E_INIT, false, true, 0,
              arm == FIXED_SMAX ? O * O : O, 0, 0,
              ones(Int64, S_ALLOC), ones(Int64, S_ALLOC),
              falses(O_MAX), zeros(Int, O_MAX), zeros(Int, O_MAX), falses(O_MAX), zeros(Int, O_MAX),
              ones(Int64, O_MAX), ones(Int64, O_MAX), zeros(Int64, O_MAX), zeros(Int64, O_MAX),
              falses(O_MAX), zeros(Int, O_MAX),
              zeros(Int8, O_MAX, STM_CAP), zeros(Int8, O_MAX, STM_CAP), zeros(Int64, O_MAX, STM_CAP), zeros(Int64, O_MAX, STM_CAP),
              zeros(Int, O_MAX), ones(Int, O_MAX), zeros(Int, O_MAX), zeros(Int, O_MAX),
              zeros(Int, O_MAX), 0, 0, T + 1, fill(T + 1, O_MAX), 0, 0, 0, 0, 0.0, 0, 0, 0, 0,
              zeros(DX), zeros(NH))
    if arm == SPLITW
        a.E_struct = div(E_INIT * p.rho_split, 100); a.E_body = E_INIT - a.E_struct
    end
    if arm == ORACLE_FIX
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

# 損益（決済後に開示された G_t / L_t の大きさで）
@inline function pnl(act::Int, y::Int, g::Int64, l::Int64)
    act == 0 && return Int64(0)
    act == y ? g : -l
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
        s = div(g * a.p.rho_split, 100)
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
@inline function stm_push!(a::Agent, o::Int, ctx::Int, y::Int, g::Int64, l::Int64, t::Int)
    a.stm_n[o] == 0 && (a.stm_t0[o] = t)
    h = a.stm_head[o]
    a.stm_c[o, h] = ctx; a.stm_y[o, h] = y; a.stm_g[o, h] = g; a.stm_l[o, h] = l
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

# STM 満杯時の判定（E4a r1.4 §3.2 (d) / §4）。合格で候補 h* (>0)、不合格で 0。
# 損益の大きさは STM に実測記録した (G_t, L_t) だけを使う（オラクル 0、I4）。
function eval_candidate(a::Agent, o::Int, t::Int)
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
        c = Int(a.stm_c[o, q]); y = Int(a.stm_y[o, q]); gq = a.stm_g[o, q]; lq = a.stm_l[o, q]
        if c == h
            ps = ((y == 1 ? g1 : g2) + 1) / (g1 + g2 + 2); rs += pnl(as_, y, gq, lq)
        else
            ps = ((y == 1 ? r1 : r2) + 1) / (r1 + r2 + 2); rs += pnl(ar_, y, gq, lq)
        end
        pp = ((y == 1 ? p1 : p2) + 1) / (p1 + p2 + 2); rp += pnl(ap_, y, gq, lq)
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
    (arm == E4B || arm == NO_STM || arm == ORACLE_TOK) && return a.E_body - C_SPLIT >= a.p.e_reserve
    arm == SPLITW && return a.E_struct >= C_SPLIT
    arm == FREE && return true
    a.E_body >= C_SPLIT                       # NO_LIQ / PURE_BIC_*
end

function exec_split!(a::Agent, o::Int, h::Int, t::Int)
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
    a.tau_exec > T && (a.tau_exec = t)                           # I7: どのトークンへの分裂でも（誤分裂を含む）
    a.first_split_t[o] = min(a.first_split_t[o], t)              # 診断の素: 内部トークン o の初回（真ハブとの対応づけは result 側だけ）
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

# 1 歩（E4a r1.4 §3.2 の (a)〜(e)、行動前の観測は連続ベクトル x_t の凍結 E1 符号化）。戻り値は経路の印。
function step_agent!(a::Agent, st::Stream, bb::Vector{Int64}, t::Int)
    if !a.alive
        a.E_body > 0 && (a.revive += 1)
        t >= LATE_FROM && (a.ll_late += LN2)
        wallet_ok(a) || (a.viol += 1)
        return P_DEAD
    end
    flags = P_NORMAL
    O = a.O
    # 行動前の観測: 非神託腕は x_t だけを凍結 E1 で符号化する（真の o_t・π_E1 は読まない）。神託腕だけが真の o_t を受け取る
    o = uses_true(a.arm) ? Int(st.o[t]) : tokenize_frozen!(a.xt, a.yt, st.fe, st.x, t)
    a.tok = o
    prev = a.prev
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
    # (b) 行動（決済前の計数で）→ 決済後に外部 (y_t, G_t, L_t) を開示（予測の対数損失は決済前の計数で）
    z = state_of(a, o, prev)
    act = choose(a.n1[z], a.n2[z])
    y = Int(st.y[t]); g = st.g[t]; l = st.l[t]
    if t >= LATE_FROM
        lz = -log((y == 1 ? a.n1[z] : a.n2[z]) / (a.n1[z] + a.n2[z]))
        isfinite(lz) || (a.nonfinite += 1)
        a.ll_late += lz
    end
    r = pnl(act, y, g, l)
    if r > 0
        gain!(a, r)
    elseif r < 0
        a.paid_loss += pay_body!(a, -r)
    end
    ledger!(a, r)
    if a.splitd[o] && a.verifying[o]
        a.clone_net[o] += r
        a.shadow_net[o] += pnl(choose(a.sh1[o], a.sh2[o]), y, g, l)
    end
    if a.E_body <= 0
        die!(a, t)
        wallet_ok(a) || (a.viol += 1)
        a.prev = o
        return flags
    end
    # (c) 開示・計数・STM（(ô_{t-1}, y_t, G_t, L_t) を現トークン別に、t = 1 は記録しない）
    y == 1 ? (a.n1[z] += 1) : (a.n2[z] += 1)
    if a.splitd[o] && a.arm != ORACLE_FIX
        y == 1 ? (a.sh1[o] += 1) : (a.sh2[o] += 1)
    end
    if is_dyn(a.arm) && t >= 2 && !a.splitd[o] && !a.pending[o] && t > a.cool_until[o]
        stm_push!(a, o, prev, y, g, l, t)
    end
    # (d) 候補・保留・有償分裂（トークン ID 昇順）
    if is_dyn(a.arm)
        for j in 1:O
            a.alive || break
            a.splitd[j] && continue
            if !a.pending[j] && a.stm_n[j] == a.cap
                flags |= P_EVAL; a.n_evals += 1
                h = eval_candidate(a, j, t)
                if h > 0
                    a.pending[j] = true; a.pend_h[j] = h
                else
                    stm_clear!(a, j); a.cool_until[j] = t + RETRY_COOLDOWN
                end
            end
            if a.pending[j] && gate_ok(a)
                exec_split!(a, j, a.pend_h[j], t); flags |= P_SPLIT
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
    tau_exec::Int; tau_true::Int; reach::Bool; resid_unnec::Bool; cum_unnec::Int; cum_target::Int; n_prune::Int; n_evals::Int
    ll_late::Float64; viol::Int; overflow::Int; revive::Int; nonfinite::Int; paid_ok::Bool; e1_valid::Bool
end

# 評価専用の対象マスク（非神託腕は π_E1 の像、神託腕は真の o 空間）。走行終了後の result でだけ使い、step_agent! からは呼ばない
@inline tmask(a::Agent, st::Stream) = uses_true(a.arm) ? st.target : st.ev.tgt_tok

function result(a::Agent, st::Stream)
    alive = a.alive
    score = !alive ? Int64(0) : a.arm == FREE ? (a.bust ? Int64(0) : a.ledger) : a.E_body + a.E_struct
    orc = uses_true(a.arm)
    tm = tmask(a, st)
    tau_true = minimum((a.first_split_t[k] for k in 1:a.O if tm[k]); init = T + 1)   # 診断: 真ハブ対応トークンの初回分裂実行歩
    reach = alive && (orc || st.ev.valid); resid = false; cu = 0; ct = 0
    for o in 1:a.O
        if tm[o]
            ct += a.cum_splits[o]
            h = a.hstar[o]
            abok = h > 0 && (orc ? (h == 1 || h == 2) : st.ev.ab_tok[h])
            reach &= a.splitd[o] && abok && a.split_t[o] <= T - T_VERIFY && !a.verifying[o]
        else
            cu += a.cum_splits[o]
            a.splitd[o] && (resid = true; reach = false)
        end
    end
    paid_ok = a.paid_split == C_SPLIT * (a.arm == FREE ? 0 : sum(a.cum_splits)) &&
              (a.arm == FREE || a.E_sink == a.paid_maint + a.paid_loss + a.paid_split)
    isfinite(a.ll_late) || (a.nonfinite += 1)
    RunRes(alive, a.t_death, score, a.E_body, a.E_struct, a.ledger, a.bust, a.tau_exec, tau_true, reach, resid, cu, ct, a.n_prune, a.n_evals,
           a.ll_late, a.viol, a.overflow, a.revive, a.nonfinite, paid_ok, st.ev.valid)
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
# G-WALLET(a) 対 NO_LIQ_SPLIT の述語（有利方向の McNemar・UB95・主腕の期待残高）
wallet_noliq_ok(p::Float64, ub::Float64, mean_main::Float64) = p <= GT["wallet_mcnemar_p"] && ub < 0 && mean_main > 0
# 後半対数損失の中央差（両腕生存 seed 集合が空なら不成立）
late_median_ok(both::Vector{Float64}) = !isempty(both) && median(both) < 0
# CAL の選定: 候補値の昇順で走査し、鍵が厳密に大きいときだけ更新する（最終同点は最小候補値）
function argbest(cands, keyf)
    best = nothing; bk = nothing
    for c in sort(collect(cands))
        k = keyf(c)
        if bk === nothing || k > bk
            best = c; bk = k
        end
    end
    (best, bk)
end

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

# 既存の正規凍結マニフェスト 37 件（E4a の run_e4a.jl の 36 件 181 項目＋freeze-at7-e4a.txt の 4 項目、計 185 項目）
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
    ("freeze-at6-persistent-core.txt", 4, "b98df8d03d1486247713da898c398dc838f43080bcc0460af6ad763571539732"),
    ("freeze-at7-e4a.txt", 4, "0fae2a324cc42961ef081d05a3a26acdca6c59438d8d4bf268e67b4aa1e46d9e"))
const N_LEGACY = 37
const LEGACY_TOTAL = 185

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
@noinline function timed_tokenize(a::Agent, st::Stream, t::Int)
    k = 0
    b = @allocated(k = tokenize_frozen!(a.xt, a.yt, st.fe, st.x, t))
    (k, Int(b))
end
# 本走の各歩に @allocated と time_ns() を直接掛ける（温めの後、全ステップ、tokenize_frozen! は step_agent! の中で毎歩呼ぶ）。
# 非神託腕では、各歩の符号化トークンが参照符号化器の事前計算列とビット一致するかも数える。
const PATH_NAMES = ("normal", "STM-full eval", "split exec", "prune exec", "after death")
# 監査の累積（maxb / seen は経路別、sc = [max ns, in-step tokens, mismatches, standalone tokenize max bytes]）
new_acc() = (maxb = zeros(Int, 5), seen = zeros(Int, 5), sc = zeros(Int, 4))
# 1 エピソードを全ステップ timed_step! で走らせ、累積に足して result を返す（本走そのものの計測にも使う、再走はしない）
function timed_episode!(acc, a::Agent, st::Stream, bb::Vector{Int64})
    for t in 1:T
        f, b, dt = timed_step!(a, st, bb, t)
        acc.sc[1] = max(acc.sc[1], dt)
        for (k, bit) in enumerate(PATH_BITS)
            if f & bit != 0
                acc.seen[k] += 1; acc.maxb[k] = max(acc.maxb[k], b)
            end
        end
        if !uses_true(a.arm) && f != P_DEAD
            acc.sc[2] += 1; acc.sc[3] += a.tok != st.tok[t]
        end
    end
    uses_true(a.arm) || (acc.sc[4] = max(acc.sc[4], timed_tokenize(a, st, T)[2]))
    result(a, st)
end
acc_out(acc) = (maxb = acc.maxb, seen = acc.seen, max_ms = acc.sc[1] / 1e6, control = timed_alloc_control(64)[1],
                tok_n = acc.sc[2], tok_mismatch = acc.sc[3], tok_bytes = acc.sc[4])
# 温め（コンパイル）: 使い捨て帯の流れ s0 で全腕を 1 回ずつ、計測器の各関数も 1 回ずつ呼ぶ（計測には数えない）
function warm_audit!(s0, p::Params)
    for arm in ARMS, e in ENVS
        run_episode(arm, s0.env[1][e], TIGHT, p)
    end
    a0 = make_agent(E4B, s0.env[1][ALIAS].O, p; target = s0.env[1][ALIAS].target)
    for t in 1:4
        timed_step!(a0, s0.env[1][ALIAS], BB[TIGHT], t)
    end
    timed_tokenize(a0, s0.env[1][ALIAS], 5)
    timed_alloc_control(8)
    w = new_acc(); timed_episode!(w, make_agent(E4B, s0.env[1][ALIAS].O, p; target = s0.env[1][ALIAS].target), s0.env[1][ALIAS], BB[TIGHT])
    GC.enable(true)
    nothing
end
function audit_alloc(seeds; p::Params = UNIT_PARAMS, arms = ARMS)
    warm_audit!(make_streams(first(seeds)), p)
    acc = new_acc()
    for seed in seeds
        ss = make_streams(seed)
        for ri in 1:NR, arm in arms, e in ENVS, tim in (TIGHT, LOOSE)
            st = ss.env[ri][e]
            timed_episode!(acc, make_agent(arm, st.O, p; target = st.target), st, BB[tim])
        end
    end
    acc_out(acc)
end
# U2 / run_mode 冒頭の事前監査の合否（5 経路の発火・全 0 bytes・遅延・計測対照・トークンのビット一致・単体の符号化 0 bytes）
u2_ok(au) = all(>(0), au.seen) && all(==(GT["alloc_max_bytes"]), au.maxb) && au.max_ms <= GT["max_step_ms"] && au.control > 0 &&
            au.tok_n > 0 && au.tok_mismatch == 0 && au.tok_bytes == 0

# ---- 接地の診断（評価専用） ----
function tok_diag(st::Stream)
    pm = st.ev.perm; conf = zeros(Int, O4, KC); err = 0; run = 0; mx = 0
    for t in 1:T
        o = Int(st.o[t]); k = Int(st.tok[t]); conf[o, k] += 1
        if k != pm[o]
            err += 1; run += 1; mx = max(mx, run)
        else
            run = 0
        end
    end
    rec = minimum(conf[o, pm[o]] / max(1, sum(conf[o, :])) for o in 1:O4)
    (err = err / T, maxrun = mx, minrec = rec, conf = conf)
end
function grounding_report(sets; io = stdout)
    for ri in 1:NR, e in ENVS
        ds = [tok_diag(ss.env[ri][e]) for ss in sets]
        nv = count(ss -> ss.env[ri][e].ev.valid, sets)
        agg = zeros(Int, O4, O4)            # 行 = 真 o（A, B, C1, C2）、列 = π_E1(A, B, C1, C2) の順に並べた符号語
        for (ss, d) in zip(sets, ds)
            pm = ss.env[ri][e].ev.perm
            for o in 1:O4, o2 in 1:O4
                agg[o, o2] += d.conf[o, pm[o2]]
            end
        end
        println(io, @sprintf("    %s %-15s e1_valid %2d/%d, op-phase token error mean %.4f (max %.4f), max error run mean %.1f (max %d), min per-type recall mean %.4f; confusion rows true A,B,C1,C2 x cols pi_E1 order %s",
                             rho_lab(ri), ENV_NAMES[e], nv, length(sets), mean(d.err for d in ds), maximum(d.err for d in ds),
                             mean(d.maxrun for d in ds), maximum(d.maxrun for d in ds), mean(d.minrec for d in ds), string([agg[o, :] for o in 1:O4])))
    end
end
function oracle_report(res, n; io = stdout)
    for ri in 1:NR, e in (ALIAS, MIXED), tim in (TIGHT, LOOSE)
        (haskey(res, (E4B, e, tim, ri)) && haskey(res, (ORACLE_TOK, e, tim, ri))) || continue
        m = res[(E4B, e, tim, ri)]; o = res[(ORACLE_TOK, e, tim, ri)]
        dt = [m[i].tau_exec - o[i].tau_exec for i in 1:n if m[i].tau_exec <= T && o[i].tau_exec <= T]
        tt = [r.tau_true for r in m if r.tau_true <= T]
        println(io, @sprintf("    %s %-6s %-11s E4B reach %2d / ORACLE_TOKEN reach %2d; tau_exec(E4B) - tau_exec(ORACLE) median %s over %d seeds both executed; mean score_E diff (E4B - ORACLE) %.1f; E4B median tau_true_exec %s (%d executed)",
                             rho_lab(ri), ENV_NAMES[e], TIM_NAMES[tim], nreach(m), nreach(o), isempty(dt) ? "n/a" : @sprintf("%.1f", median(dt)), length(dt),
                             mean(Float64(m[i].score - o[i].score) for i in 1:n), isempty(tt) ? "n/a" : @sprintf("%.0f", median(tt)), length(tt)))
    end
end

# ---- --mode unit ----
function unit_checks()
    TL.n = 0; TL.fail = 0
    U = Dict{String,Bool}()
    say("AT7 E4b unit checks (spec r1.3, throwaway seeds ", first(UNIT_SEEDS), "..", last(UNIT_SEEDS), "). phenomenal_claim = ", PHENOMENAL_CLAIM)
    ok!("config: spec SHA-256 in TOML matches the spec on disk", digest(SPEC) == CFG["meta"]["spec_sha256"])
    ok!("constants as in spec §2 / §3 (T 2000, T_E1 3000, E_INIT 1400, TOTAL_E 10001400, C_SPLIT 680, c_state 1, n_min 7, z_act 2.10, p* 0.60, STM 32 / 4, H_pay 320, cooldowns 64 / 160, T_VERIFY 160, O 4, rho_env {0, 0.97}, sigma 0.25 / 1.0, 16 = 6 + 10, p_obs 0.30, eta 0.08 / 300, L2 2e-3, gate 120 / FIFO 64, FSCL 0.05, f_ema 0.98 / 0.02, dead 100, recode 500, 3 heads)",
        T == 2000 && T_E1 == 3000 && E_INIT == 1400 && TOTAL_E == 10_001_400 && C_SPLIT == 680 && C_STATE == 1 && N_MIN == 7 && Z_ACT == 2.10 && P_STAR == 0.60 &&
        STM_CAP == 32 && STM_CAP_NS == 4 && H_PAY == 320 && RETRY_COOLDOWN == 64 && PRUNE_COOLDOWN == 160 && T_VERIFY == 160 &&
        (G_SAFE, L_SAFE, G_HUB, L_HUB) == (16, 24, 36, 54) && O4 == 4 && RHOS == [0.0, 0.97] && SIG_SIG == 0.25 && SIG_DIST == 1.0 &&
        (DX, DS, DD) == (16, 6, 10) && P_OBS == 0.30 && ETA0 == 0.08 && ETA_N == 300 && L2 == 2e-3 && (GCLIP, ZCLIP) == (10.0, 8.0) &&
        N_GATE == 120 && FIFO_N == 64 && KC == 4 && FSCL_LR == 0.05 && (F_KEEP, F_GAIN) == (0.98, 0.02) && DEAD_WIN == 100 && RECODE == 500 && NH == 3 &&
        sum(BB[TIGHT]) == 15280 && LAMBDA_BIC == 1.0)
    ok!("seed bands: CAL 711201..711232, TEST 711301..711332, UNIT 991001..991010, pairwise disjoint",
        CAL_SEEDS == 711201:711232 && TEST_SEEDS == 711301:711332 && UNIT_SEEDS == 991001:991010 &&
        isempty(intersect(UNIT_SEEDS, CAL_SEEDS)) && isempty(intersect(UNIT_SEEDS, TEST_SEEDS)) && isempty(intersect(CAL_SEEDS, TEST_SEEDS)))
    cg = CFG["cal"]
    ok!("CAL grids as in spec §3 (tau_ll 1.5..3.5, E_reserve step 1 = 380, E_reserve {220..540}, lambda_bic 1.0..3.0, rho_split 10..90%, COIN penalty 3)",
        cg["tau_ll_grid"] == [1.5, 2.0, 2.5, 3.0, 3.5] && cg["e_reserve_step1"] == 380 && cg["e_reserve_grid"] == [220, 300, 380, 460, 540] &&
        cg["lambda_bic_grid"] == [1.0, 1.5, 2.0, 2.5, 3.0] && cg["rho_split_grid"] == [10, 15, 20, 30, 40, 50, 60, 70, 80, 90] && cg["coin_penalty"] == 3)
    ok!("gate thresholds as in spec §4 (precond 30 / 16 / 16, POS 28 / 24 / 23 / 25, MIXED 23, WALLET McNemar 0.05 / 23 / 24 / 24, NEG 4 / 28 / 0 (UB 0.10), late from 921, N 32)",
        (GT["precond_fixed_small_alive"], GT["precond_fixed_smax_alive"], GT["precond_tau_order"]) == (30, 16, 16) &&
        (GT["pos_complete"], GT["pos_reach"], GT["sign_wins"], GT["pos_logloss_wins"]) == (28, 24, 23, 25) && GT["mixed_reach"] == 23 &&
        GT["wallet_mcnemar_p"] == 0.05 && (GT["wallet_timing_i"], GT["wallet_timing_ii"]) == (24, 24) &&
        (GT["neg_residual_max"], GT["neg_both_alive"], GT["neg_only_e4b_dead_max"]) == (4, 28, 0) && GT["neg_only_e4b_dead_ub"] == 0.10 &&
        LATE_FROM == 921 && NG == 32 && GT["alloc_max_bytes"] == 0 && GT["max_step_ms"] == 2.0)
    sets = [make_streams(s) for s in UNIT_SEEDS]

    # ---------------- U1 ----------------
    say("U1: Int64 conservation / no revival / nonfinite 0 (11 arms x 5 envs x 2 timings x 2 rho_env x ", length(UNIT_SEEDS), " seeds)")
    nrun = 0; bad = 0; deaths = 0; paidbad = 0; splits = 0; prunes = 0
    for ss in sets, ri in 1:NR, arm in ARMS, e in ENVS, tim in (TIGHT, LOOSE)
        r = run_episode(arm, ss.env[ri][e], tim, UNIT_PARAMS)
        nrun += 1; deaths += !r.alive; splits += r.cum_unnec + r.cum_target; prunes += r.n_prune
        (r.viol == 0 && r.overflow == 0 && r.revive == 0 && r.nonfinite == 0) || (bad += 1)
        r.paid_ok || (paidbad += 1)
    end
    u1 = ok!("every step: E_body + E_struct + E_src + E_sink == TOTAL_E, all >= 0, overflow 0, revival 0, nonfinite 0 ($nrun runs, $deaths deaths, $splits splits, $prunes prunes)", bad == 0)
    u1 &= ok!("sunk cost ledger: paid C_SPLIT == 680 x splits and E_sink == maintenance + losses + splits (single wallet arms) in all runs", paidbad == 0)
    U["U1"] = u1

    # ---------------- U2 ----------------
    say("U2: zero allocation on all 5 paths with tokenize_frozen! called inside step_agent! every step, GC on, max step latency, token bit-match")
    au = audit_alloc(UNIT_SEEDS[1:3])
    for (k, nm) in enumerate(PATH_NAMES)
        say(@sprintf("    %-14s fired %8d steps, max allocation %d bytes", nm, au.seen[k], au.maxb[k]))
    end
    say(@sprintf("    max single-step latency (GC enabled, after warm-up) %.4f ms; negative control (allocating 64 Ints) measured %d bytes", au.max_ms, au.control))
    say(@sprintf("    in-step tokenize_frozen! tokens vs reference precomputed tokens: %d steps, %d mismatches; standalone tokenize_frozen! max allocation %d bytes", au.tok_n, au.tok_mismatch, au.tok_bytes))
    U["U2"] = ok!("all 5 paths fired and 0 bytes on each (tokenize_frozen! included); max latency <= $(GT["max_step_ms"]) ms; the meter sees the allocating control (> 0 bytes); in-step tokens bit-identical to the precomputed ones; standalone tokenize_frozen! 0 bytes",
                  u2_ok(au))

    # ---------------- U3 ----------------
    say("U3: seed-free exact DP / NO_STM(2+2) enumeration through the running code")
    dpr = dp_audit_report(devnull)
    u3 = ok!("dp_audit_e4b.jl: safe k = 7, single 4.2636% / two hubs 8.3454% at 400 and 500 visits, 64/256, E_INIT 1400 / C_SPLIT 680 trajectory checks", dpr.pass)
    u3 &= ok!("running choose() equals the DP rule on every (k1, k2) with k1 + k2 <= 600",
              all(choose(Int64(k1 + 1), Int64(k2 + 1)) == (dp_act(k1, k2) ? (k1 > k2 ? 1 : 2) : 0) for k1 in 0:600, k2 in 0:600 if k1 + k2 <= 600))
    pass = 0
    for b in 0:255
        a = make_agent(NO_STM, 4, UNIT_PARAMS)
        for i in 0:3
            stm_push!(a, 3, ((b >> (2i)) & 1) + 1, ((b >> (2i + 1)) & 1) + 1, G_HUB, L_HUB, 10 + i)
        end
        pass += eval_candidate(a, 3, 20) > 0
    end
    u3 &= ok!("running eval_candidate() for NO_STM_SPLIT over all 2^8 STM(2+2) contents: $pass/256 pass (expected 64/256 = 25.0%)", pass == CFG["dp"]["no_stm_pass"])
    U["U3"] = u3

    # ---------------- U4 ----------------
    say("U4: same total load, identical exogenous streams for both timings, continuous observation construction, SHUFFLE")
    u4 = ok!("sum(b_base) TIGHT = $(sum(BB[TIGHT])), LOOSE = $(sum(BB[LOOSE])) (expected 15280 both), lengths T",
             sum(BB[TIGHT]) == sum(BB[LOOSE]) == CFG["timing"]["sum_b_base"] && length(BB[TIGHT]) == length(BB[LOOSE]) == T)
    same = true
    for s in UNIT_SEEDS[1:3]
        a1 = make_streams(s); a2 = make_streams(s)
        same &= isequal(a1.Q, a2.Q) && isequal(a1.U, a2.U) && a1.eta == a2.eta && a1.pi == a2.pi && a1.mixed_hub == a2.mixed_hub
        for ri in 1:NR, e in ENVS
            x1 = a1.env[ri][e]; x2 = a2.env[ri][e]
            same &= isequal(x1.o, x2.o) && isequal(x1.y, x2.y) && isequal(x1.x, x2.x) && isequal(x1.tok, x2.tok) && isequal(x1.fe.inv_scale, x2.fe.inv_scale) &&
                    isequal(x1.fe.V, x2.fe.V) && isequal(x1.fe.c, x2.fe.c) && isequal(x1.fe.C, x2.fe.C) && isequal(x1.ev.conf, x2.ev.conf)
        end
    end
    u4 &= ok!("streams (x_t, o_t, y_t), the frozen E1 and its tokens depend only on the seed (bit-identical regeneration; the timing never enters the stream)", same)
    sk = make_streams(first(UNIT_SEEDS); keep = true)
    shok = true; permuted = true
    for ri in 1:NR
        al = sk.env[ri][ALIAS]; sh = sk.env[ri][SHUFFLE]
        shok &= isequal(sh.x, al.x) && all(reinterpret(UInt64, sh.x) .== reinterpret(UInt64, al.x)) && sh.o == al.o &&
                sh.y[1:2:T] == al.y[1:2:T] && sort(sh.y[2:2:T]) == sort(al.y[2:2:T])
        permuted &= sh.y[2:2:T] != al.y[2:2:T]
    end
    eb = sk.ex.base
    shok &= eb.y[SHUFFLE][1:2:T_E1] == eb.y[ALIAS][1:2:T_E1] && sort(eb.y[SHUFFLE][2:2:T_E1]) == sort(eb.y[ALIAS][2:2:T_E1]) && eb.y[SHUFFLE][2:2:T_E1] != eb.y[ALIAS][2:2:T_E1]
    u4 &= ok!("SHUFFLE = ALIAS with only even-step y permuted: x_t bit-identical (incl. the rho_env-correlated noise d_t), o_t identical, odd y identical, even-y multiset identical and actually permuted (operation and exploration phases)",
              shok && permuted)
    al = sk.env[1][ALIAS]; mx = sk.env[1][MIXED]; sn = sk.env[1][SIMPLE]; fl = sk.op.flip
    envok = all(e -> isequal(sk.env[1][e].x, al.x) && sk.env[1][e].o == al.o && sk.env[1][e].y[1:2:T] == al.o[1:2:T], ENVS) &&
            all(mx.y[t] == al.y[t] for t in 2:2:T if mx.o[t] == sk.mixed_hub) &&
            all(sn.y[t] == ((sn.o[t] == 3) == !fl[t] ? 1 : 2) for t in 2:2:T) &&
            all(isodd(t) ? (sk.env[1][1].g[t], sk.env[1][1].l[t]) == (G_SAFE, L_SAFE) : (sk.env[1][1].g[t], sk.env[1][1].l[t]) == (G_HUB, L_HUB) for t in 1:T)
    u4 &= ok!("all 5 envs share o_t and x_t; odd y = (A ? 1 : 2); MIXED target-hub y = ALIAS y; SIMPLE_NONALIAS C1 -> 1 / C2 -> 2 flipped w.p. eta; G/L = 16/24 odd, 36/54 even", envok)
    Qm = sk.Q; Us = sk.U
    geo = opnorm(Qm' * Qm - I) < 1e-12 && opnorm(Us' * Us - I) < 1e-12 && size(Qm) == (16, 16) && size(Us) == (6, 6)
    rec = 0.0; r1 = zeros(NR); sdv = zeros(NR)
    for ri in 1:NR
        zz = Qm' * sk.env[ri][ALIAS].x
        for t in 1:T, i in 1:DS
            rec = max(rec, abs(zz[i, t] - (Us[i, al.o[t]] + SIG_SIG * sk.op.eps[i, t])))
        end
        d = zz[DS+1:end, :]
        r1[ri] = mean(cor(d[i, 1:end-1], d[i, 2:end]) for i in 1:DD)
        sdv[ri] = std(vec(d))
    end
    u4 &= ok!(@sprintf("x_t = Q [U_sig[:, o_t] + eps; d_t]: Q in O(16), U_sig in O(6), signal part recovered by Q' (max err %.1e), noise lag-1 autocorrelation %.3f (rho 0.00) / %.3f (rho 0.97), noise sd %.3f / %.3f (sigma_dist 1.0)",
                       rec, r1[1], r1[2], sdv[1], sdv[2]),
              geo && rec < 1e-10 && abs(r1[1]) < 0.05 && abs(r1[2] - 0.97) < 0.03 && abs(sdv[1] - 1) < 0.05 && abs(sdv[2] - 1) < 0.15)
    fbok = all(e -> all(sk.ex.fb[e][1, t] == (eb.y[e][t] == 1) && sk.ex.fb[e][2, t] == isodd(t) && sk.ex.fb[e][3, t] == (iseven(t) && eb.o[t] == 3) for t in 1:T_E1), ENVS)
    u4 &= ok!(@sprintf("exploration stream: T_E1 = 3000 steps, observation rate %.3f (p_obs 0.30), feedback f = (y == 1, safe, hub C1) per env, independent of the operation stream (o differs)", mean(sk.ex.obs)),
              size(sk.ex.x[1], 2) == T_E1 && abs(mean(sk.ex.obs) - P_OBS) < 0.03 && fbok && eb.o[1:T] != al.o)
    u4 &= ok!("per-seed eta in [0.05, 0.15], pi in {1,2}^2, MIXED target hub in {C1, C2}",
              all(ss -> 0.05 <= ss.eta <= 0.15 && all(in((1, 2)), ss.pi) && ss.mixed_hub in (3, 4), sets))
    U["U4"] = u4

    # ---------------- U5 ----------------
    say("U5: sunk cost not refunded, shadow restore without double counting, SPLIT_WALLET E_struct shortage prune, STM-recorded (G, L) drive the payoff test")
    st = sets[1].env[1][ALIAS]
    a = make_agent(E4B, 4, UNIT_PARAMS; target = st.target)
    a.n1[3] = 10; a.n2[3] = 12
    c1 = a.O + 2 * (3 - 1) + 1                   # O = 4, o = 3 の実子スロット 9, 10（exec_split! と同じ割当式）
    for c in (c1, c1 + 1)
        a.n1[c] = 99; a.n2[c] = 77
    end
    b0 = a.E_body; k0 = a.E_sink
    exec_split!(a, 3, 1, 50)
    u5 = ok!("split: E_body -680, E_sink +680, real child slots $c1, $(c1 + 1) (= child(o=3, ctx 1 / 2)) reset (99,77) -> (1,1), shadow = parent (10,12), S_active 5, tau_exec = 50",
             c1 == 9 && (child(a, 3, 1), child(a, 3, 2)) == (9, 10) && a.E_body == b0 - 680 && a.E_sink == k0 + 680 &&
             a.n1[9] == a.n2[9] == a.n1[10] == a.n2[10] == 1 && (a.sh1[3], a.sh2[3]) == (10, 12) && a.s_active == 5 && a.tau_exec == 50 && wallet_ok(a))
    for (i, yy) in enumerate((1, 1, 2, 1, 2))
        z = child(a, 3, isodd(i) ? 1 : 2)
        yy == 1 ? (a.n1[z] += 1) : (a.n2[z] += 1)
        yy == 1 ? (a.sh1[3] += 1) : (a.sh2[3] += 1)
    end
    b1 = a.E_body; k1 = a.E_sink
    prune!(a, 3, 300)
    u5 &= ok!("prune: no refund (E_body, E_sink unchanged), parent restored to shadow (13,14) = 22 + 5 observations once, STM cleared, cooldown 160",
              a.E_body == b1 && a.E_sink == k1 && (a.n1[3], a.n2[3]) == (13, 14) && a.s_active == 4 && a.stm_n[3] == 0 && a.cool_until[3] == 460 && wallet_ok(a))
    found = false
    for ss in sets, arm in (NO_STM, FREE, E4B, NO_LIQ)
        s2 = ss.env[1][COIN]
        ag = make_agent(arm, 4, UNIT_PARAMS; target = s2.target)
        run_loop!(ag, s2, BB[TIGHT])
        if ag.n_prune > 0
            found = true
            u5 &= ok!("end-to-end $(ARM_NAMES[arm]) COIN (rho_env 0.00): $(ag.n_prune) prunes, paid C_SPLIT = 680 x $(sum(ag.cum_splits)) splits (no refund), conservation",
                      ag.paid_split == (arm == FREE ? 0 : C_SPLIT * sum(ag.cum_splits)) && wallet_ok(ag) && ag.viol == 0)
            break
        end
    end
    u5 &= ok!("a live-verification prune occurred in a throwaway run", found)
    w = make_agent(SPLITW, 4, Params(2.0, 380, 1.0, 50); target = st.target)
    w.E_struct = 1400; w.E_body = 0; w.E_sink = 0; w.E_src = TOTAL_E - 1400   # 構造財布だけに残高（検査用の初期化）
    w.E_body = 500; w.E_src -= 500
    exec_split!(w, 3, 1, 10); exec_split!(w, 4, 1, 20)
    w.E_sink += w.E_struct - 1; w.E_struct = 1                                    # 構造財布を 1 に（差分は E_sink へ、保存は保つ）
    f = step_agent!(w, st, BB[LOOSE], 30)
    u5 &= ok!("SPLIT_WALLET shortage: extra maintenance 2 > E_struct 1 -> most recent split (o = 4, t = 20) pruned first, o = 3 kept, E_struct 1 -> 0, conserved",
              f & P_PRUNE != 0 && !w.splitd[4] && w.splitd[3] && w.E_struct == 0 && w.s_active == 5 && wallet_ok(w))
    function stm_fill(gg::Int64, ll::Int64)
        ag = make_agent(E4B, 4, UNIT_PARAMS)
        for i in 1:STM_CAP
            ctx = isodd(i) ? 1 : 2
            stm_push!(ag, 3, ctx, ctx, gg, ll, 100 + 2i)                      # y = 直前文脈（完全な文脈依存）
        end
        ag
    end
    ah = stm_fill(G_HUB, L_HUB); az = stm_fill(Int64(0), Int64(0))
    u5 &= ok!("payoff test reads only the STM-recorded (G_t, L_t): same (ctx, y) contents pass with recorded (36, 54) and fail with recorded (0, 0); entries hold (ctx, y, G, L)",
              eval_candidate(ah, 3, 200) == 1 && eval_candidate(az, 3, 200) == 0 && ah.stm_g[3, 1] == 36 && ah.stm_l[3, 1] == 54 && ah.stm_c[3, 2] == 2 && ah.stm_y[3, 2] == 2)
    U["U5"] = u5

    # ---------------- U6 ----------------
    say("U6: statistics helpers, gate predicates, CAL tie rule, freeze verification, G-ENG predicate")
    sc = CFG["stats"]
    u6 = ok!(@sprintf("exact one-sided binomial: 23/32 -> %.5f (expected %.5f), 24/32 -> %.6f (expected %.6f), 25/32 -> %.6f (expected %.6f)",
                      binom_tail(23, 32), sc["binom_23_32"], binom_tail(24, 32), sc["binom_24_32"], binom_tail(25, 32), sc["binom_25_32"]),
             round(binom_tail(23, 32); digits = 5) == sc["binom_23_32"] && round(binom_tail(24, 32); digits = 6) == sc["binom_24_32"] && round(binom_tail(25, 32); digits = 6) == sc["binom_25_32"])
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
    u6 &= ok!("G-NEG bound: 0/32 -> UB 0.0894 <= 0.10, 1/32 -> UB > 0.10 (E4B-only death == 0/32 required)", cp_upper(0, 32) <= 0.10 && cp_upper(1, 32) > 0.10)
    u6 &= ok!(@sprintf("exact one-sided McNemar (favourable direction = E4B alive & ctrl dead): b=8, c=0 -> %.6f (= 2^-8), b=5, c=5 -> %.4f, b=0, c=3 -> 1, b=0, c=0 -> 1", mcnemar_p(8, 0), mcnemar_p(5, 5)),
              mcnemar_p(8, 0) == 1 / 256 && isapprox(mcnemar_p(5, 5), 638 / 1024) && mcnemar_p(0, 3) == 1.0 && mcnemar_p(0, 0) == 1.0)
    u6 &= ok!("G-WALLET(a) vs NO_LIQ predicate: (p 0.04, UB -1, mean 10) pass; p 0.06 fail; UB 0 fail; mean 0 fail",
              wallet_noliq_ok(0.04, -1.0, 10.0) && !wallet_noliq_ok(0.06, -1.0, 10.0) && !wallet_noliq_ok(0.04, 0.0, 10.0) && !wallet_noliq_ok(0.04, -1.0, 0.0))
    u6 &= ok!("late log-loss median predicate: both-alive set empty -> false; median -0.1 -> true; median 0 -> false",
              !late_median_ok(Float64[]) && late_median_ok([-0.3, -0.1, 0.2]) && !late_median_ok([0.0]))
    u6 &= ok!("CAL tie rule: equal keys -> smallest candidate (on unsorted input), strictly larger key wins, tuple keys compare lexicographically",
              argbest([3.0, 1.5, 2.0], c -> 5)[1] == 1.5 && argbest([540, 220, 380], c -> c == 380 ? 9 : 1)[1] == 380 &&
              argbest([10, 20, 30], c -> (2, c == 30 ? 7.0 : 5.0))[1] == 30 && argbest([10, 20, 30], c -> (c == 10 ? 3 : 2, 100.0))[1] == 10)
    hp = holm([0.01, 0.04, 0.03, 0.20])
    u6 &= ok!("Holm: [0.01, 0.04, 0.03, 0.20] -> [0.04, 0.09, 0.09, 0.20] (monotone step-down)", all(isapprox.(hp, [0.04, 0.09, 0.09, 0.20])))
    u6 &= ok!(@sprintf("Student t: t_{0.95,31} = %.6f (config %.4f), t_cdf(0, 31) = 0.5", T95, GT["t95_df31"]), abs(T95 - GT["t95_df31"]) < 1e-4 && t_cdf(0.0, 31) == 0.5)
    d = [Float64(i - 20) for i in 1:32]
    u6 &= ok!("UB95 = mean + t * sd / sqrt(32) on a fixed vector", isapprox(ub95(d), mean(d) + T95 * std(d) / sqrt(32)))
    u6 &= ok!("tau_exec boundaries: (i) 2000 > 1999 true, 2001 never executed false, equal false; (ii) control 2001 false, strict > only, equal differences false",
              timing_i(2000, 1999) && !timing_i(2001, 100) && !timing_i(500, 2001) && !timing_i(400, 400) && !timing_i(2001, 2001) &&
              timing_ii(900, 300, 500, 400) && !timing_ii(900, 300, 2001, 400) && !timing_ii(900, 300, 700, 100) && !timing_ii(2000, 1, 2000, 2001) && !timing_ii(900, 300, 800, 200))
    hx = (bytes2hex(sha256(read(SPEC))), bytes2hex(sha256(CFG_RAW)), bytes2hex(sha256(DP_RAW)), bytes2hex(sha256(SELF_RAW)))
    mf(paths) = Vector{UInt8}(join(["$(hx[i])  $(paths[i])" for i in eachindex(paths)], "\n") * "\n")
    rejects(raw) = try verify_freeze_bytes(raw); false catch; true end
    good = mf(FROZEN_PATHS)
    fake = mf((FROZEN_PATHS[1], FROZEN_PATHS[2], FROZEN_PATHS[3], "experiments/at7_e4b_fake_dir/run_e4b.jl"))
    bare = mf((FROZEN_PATHS[1], FROZEN_PATHS[2], FROZEN_PATHS[3], "run_e4b.jl"))
    wrong = Vector{UInt8}(replace(String(copy(good)), hx[2] => hx[3]; count = 1))
    u6 &= ok!("verify_freeze: canonical 4 repo-relative paths accepted and the returned SHA-256 is that of the given bytes",
              !rejects(good) && verify_freeze_bytes(good) == bytes2hex(sha256(good)))
    u6 &= ok!("verify_freeze: same-named run_e4b.jl under another directory rejected; basename-only path rejected; 3 of 4 entries rejected; duplicate rejected; wrong digest rejected",
              rejects(fake) && rejects(bare) && rejects(mf(FROZEN_PATHS[1:3])) && rejects(vcat(good, good)) && rejects(wrong))
    ga(seen, maxb; mis = 0, tb = 0) = (maxb = maxb, seen = seen, max_ms = 0.5, control = 64, tok_n = 100, tok_mismatch = mis, tok_bytes = tb)
    u6 &= ok!("check_g_eng: (a) E4B seen [100,10,2,0,0] (no prune), all 0 bytes -> PASS; (b) one path 1 byte -> FAIL; (c) u2_all5_ok false -> FAIL; (d) a token mismatch -> FAIL; (e) tokenize 16 bytes -> FAIL",
              check_g_eng(0, true, ga([100, 10, 2, 0, 0], zeros(Int, 5))) &&
              !check_g_eng(0, true, ga([100, 10, 2, 0, 0], [0, 0, 1, 0, 0])) &&
              !check_g_eng(0, false, ga([100, 10, 2, 0, 0], zeros(Int, 5))) &&
              !check_g_eng(0, true, ga([100, 10, 2, 0, 0], zeros(Int, 5); mis = 1)) &&
              !check_g_eng(0, true, ga([100, 10, 2, 0, 0], zeros(Int, 5); tb = 16)))
    U["U6"] = u6

    # ---------------- U7 ----------------
    say("U7: existing 37 canonical freeze manifests intact (185 entries)")
    lg = legacy_check()
    U["U7"] = ok!("legacy manifests: entries $(lg.good)/$(LEGACY_TOTAL) OK, manifests themselves $(lg.nself)/$(N_LEGACY) match the reference", lg.ok)

    # ---------------- U8 ----------------
    say("U8: frozen E1 grounding (pi_E1 collapse / non-unique rejection, freeze immutability, causal isolation of x_t) and pipeline smoke")
    tA = [false, false, true, true]; tM = [false, false, true, false]
    D = [100 0 0 0; 0 100 0 0; 0 0 100 0; 0 0 0 100]
    col = copy(D); col[4, 4] = 0; col[4, 3] = 100                        # 符号語 4 が未使用（C1 と C2 が符号語 3 に潰れる）
    sAC = [50 0 50 0; 0 100 0 0; 50 0 50 0; 0 0 0 100]                 # A と C1 の対応が同点で入れ替わる
    sCC = [100 0 0 0; 0 100 0 0; 0 0 50 50; 0 0 50 50]                 # C1 と C2 の対応が同点
    e_ok = e1_eval(D, true, 500, tA); e_col = e1_eval(col, true, 500, tA); e_ac = e1_eval(sAC, true, 500, tA)
    e_ccA = e1_eval(sCC, true, 500, tA); e_ccM = e1_eval(sCC, true, 500, tM); e_cl = e1_eval(D, false, 0, tA)
    u8 = ok!("pi_E1 clean diagonal -> valid, identity, unique; ALIAS target codewords {3, 4}, A/B codewords {1, 2}",
             e_ok.valid && e_ok.perm == (1, 2, 3, 4) && e_ok.nopt == 1 && e_ok.tgt_tok == [false, false, true, true] && e_ok.ab_tok == [true, true, false, false])
    u8 &= ok!("pi_E1 collapse: an unused codeword -> e1_valid = false (kept in the denominator as not reached)", !e_col.valid && e_col.unused == 1)
    u8 &= ok!("pi_E1 non-unique: an A <-> C1 tie changes the target-hub image -> invalid; A/B codewords = those agreeing in all optimal permutations ({2})",
              !e_ac.valid && e_ac.nopt == 2 && e_ac.ab_tok == [false, true, false, false])
    u8 &= ok!("pi_E1 non-unique: a C1 <-> C2 tie keeps the ALIAS image {C1, C2} -> valid for ALIAS, but changes MIXED's {C1} -> invalid for MIXED",
              e_ccA.valid && e_ccA.nopt == 2 && !e_ccM.valid)
    u8 &= ok!("pi_E1: the gate never opened during exploration -> invalid", !e_cl.valid)
    fz = sets[2].env[2][ALIAS]
    snap = (copy(fz.fe.V), copy(fz.fe.c), copy(fz.fe.C), fz.fe.inv_scale, copy(fz.tok))
    for arm in ARMS, tim in (TIGHT, LOOSE)
        run_episode(arm, fz, tim, UNIT_PARAMS)
    end
    u8 &= ok!("the frozen E1 (scale, V_avg, c_avg, codebook) and the token column are bit-unchanged after all 11 arms x 2 timings ran on it",
              isequal(snap, (fz.fe.V, fz.fe.c, fz.fe.C, fz.fe.inv_scale, fz.tok)))
    st1 = sets[1].env[1][ALIAS]
    rng = MersenneTwister(1)
    o2 = Int8[rand(rng, 1:4) for _ in 1:T]
    st2 = Stream(o2, st1.y, st1.g, st1.l, st1.x, st1.fe, st1.tok, e1_eval(fill(1, 4, 4), false, 0, trues(4) |> collect), st1.O, [true, true, true, true])
    function traj(arm, s)
        ag = make_agent(arm, s.O, UNIT_PARAMS; target = s.target)
        v = Int64[]
        for t in 1:T
            step_agent!(ag, s, BB[TIGHT], t); push!(v, ag.E_body); push!(v, ag.tok); push!(v, ag.s_active)
        end
        append!(v, ag.first_split_t)
        v
    end
    iso = all(arm -> traj(arm, st1) == traj(arm, st2), (E4B, FIXED_SMALL, FIXED_SMAX, NO_LIQ, BIC, BIC_CAL, SPLITW, FREE, NO_STM))
    ctl = traj(ORACLE_TOK, st1) != traj(ORACLE_TOK, st2)
    u8 &= ok!("causal isolation: the 9 non-oracle arms' trajectories (E_body, token, S_active per step, first_split_t) are identical when the true o_t, the target mask and pi_E1 are scrambled; negative control: ORACLE_TOKEN changes",
              iso && ctl)
    # P1: 個体側（Agent 定義〜step_agent! とその下請け、tmask の手前まで）のソースに評価専用情報への参照がないこと
    src = String(copy(SELF_RAW))
    i0 = findfirst("mutable struct Agent", src); i1 = findfirst("# 評価専用の対象マスク", src)
    agent_src = src[first(i0):prevind(src, first(i1))]
    noev = !occursin("st.ev", agent_src) && !occursin(".ev.", agent_src) && !occursin("tgt_tok", agent_src) && !occursin("tmask(", agent_src) &&
           occursin("function step_agent!", agent_src) && occursin("function exec_split!(a::Agent, o::Int, h::Int, t::Int)", agent_src)
    u8 &= ok!("non-oracle-ness (P1): the agent-side source (Agent .. step_agent! / exec_split!) never references st.ev / tgt_tok / tmask; tau_true is derived from first_split_t only in result()", noev)
    say("    (report, not gated) frozen E1 grounding on the throwaway seeds:")
    say(rstrip(sprint(io -> grounding_report(sets; io = io))))
    sm = try
        cal = cal_select(sets; io = devnull)
        ra = run_all_audited(sets, cal.params; warm = sets[1]); res = ra.res
        g = evaluate_gates(res, cal; io = devnull, n = length(UNIT_SEEDS), eng_audit = ra.eng_audit, u2_all5_ok = true)
        eq = all(isequal(ra.res[(E4B, e, tim, ri)][i], run_episode(E4B, sets[i].env[ri][e], tim, cal.params)) for e in ENVS, tim in (TIGHT, LOOSE), ri in 1:NR, i in (1, length(sets)))
        say(@sprintf("    (smoke) audited run_all on throwaway seeds: E4B seen %s, max bytes %s, max %.4f ms, control %d bytes, tokens %d / mismatches %d; audited E4B results == unaudited run_episode: %s",
                     string(ra.eng_audit.seen), string(ra.eng_audit.maxb), ra.eng_audit.max_ms, ra.eng_audit.control, ra.eng_audit.tok_n, ra.eng_audit.tok_mismatch, eq))
        eq || error("audited E4B results differ from unaudited run_episode")
        table(res, length(UNIT_SEEDS); io = devnull); oracle_report(res, length(UNIT_SEEDS); io = devnull)
        g isa NamedTuple && haskey(g, :overall)
    catch err
        say("    smoke error: ", sprint(showerror, err)); false
    end
    u8 &= ok!("(non-spec smoke) cal_select / run_all / evaluate_gates / table / diagnostics run to completion on throwaway seeds (verdict discarded, output suppressed)", sm)
    U["U8"] = u8

    pass = all(values(U)) && TL.fail == 0
    say("summary: ", join(["$k=$(U[k] ? "PASS" : "FAIL")" for k in sort(collect(keys(U)))], " "), "  (", TL.n - TL.fail, "/", TL.n, " checks)")
    say(pass ? "UNIT: PASS" : "UNIT: FAIL")
    pass
end

# ---- CAL 選定と TEST ----
const RKey = NTuple{4,Int}   # (arm, env, timing, rho_env の番号)
function run_set(sets, arms, envs, tims, p::Params; acc = nothing)
    out = Dict{RKey,Vector{RunRes}}()
    for ss in sets, ri in 1:NR, arm in arms, e in envs, tim in tims
        st = ss.env[ri][e]
        r = (acc !== nothing && arm == E4B) ? timed_episode!(acc, make_agent(arm, st.O, p; target = st.target), st, BB[tim]) :
                                              run_episode(arm, st, tim, p)
        push!(get!(out, (arm, e, tim, ri), RunRes[]), r)
    end
    out
end
run_all(sets, p::Params) = run_set(sets, ARMS, ENVS, (TIGHT, LOOSE), p)
# G-ENG 用: 本走そのものの主腕 E4B（全 seed × 5 環境 × 2 タイミング × 2 rho_env）の各歩で @allocated・time_ns()・経路・トークン一致を同時収集する。
# 温めは冒頭で使い捨て帯 warm（UNIT_SEEDS の流れ）に対して 1 回だけ行い、計測には数えない。E4B の結果は計測した走行そのもの（再生成・再実行なし）。
function run_all_audited(sets, p::Params; warm = make_streams(first(UNIT_SEEDS)))
    warm_audit!(warm, p)
    acc = new_acc()
    res = run_set(sets, ARMS, ENVS, (TIGHT, LOOSE), p; acc = acc)
    (res = res, eng_audit = acc_out(acc))
end
nalive(v) = count(r -> r.alive, v)
nreach(v) = count(r -> r.reach, v)
nresid(v) = count(r -> r.resid_unnec, v)
medscore(v) = median(Float64[r.score for r in v])
pooled(r, ks) = vcat([r[(k[1], k[2], k[3], ri)] for k in ks for ri in 1:NR]...)   # 両 rho_env 合算

function cal_select(sets; io = stdout)
    cg = CFG["cal"]
    out(xs...) = println(io, xs...)
    # 1. τ_ll（E_reserve 380 固定）
    τs, _ = argbest(cg["tau_ll_grid"], τ -> begin
        r = run_set(sets, (E4B,), (ALIAS, COIN), (TIGHT, LOOSE), Params(τ, cg["e_reserve_step1"], 1.0, 50))
        rt = nreach(pooled(r, ((E4B, ALIAS, TIGHT),))); rl = nreach(pooled(r, ((E4B, ALIAS, LOOSE),))); rc = nresid(pooled(r, ((E4B, COIN, TIGHT),)))
        s = rt + rl - cg["coin_penalty"] * rc
        out(@sprintf("  CAL step 1 (E_reserve %d, both rho_env pooled): tau_ll %.1f -> ALIAS reach T %d + L %d - 3 x COIN T residual %d = %d", cg["e_reserve_step1"], τ, rt, rl, rc, s))
        s
    end)
    # 2. E_reserve
    ers, _ = argbest(cg["e_reserve_grid"], er -> begin
        r = run_set(sets, (E4B,), (ALIAS,), (TIGHT, LOOSE), Params(τs, er, 1.0, 50))
        v = pooled(r, ((E4B, ALIAS, TIGHT), (E4B, ALIAS, LOOSE)))
        c, m = nalive(v), medscore(v)
        out(@sprintf("  CAL step 2: E_reserve %d -> ALIAS T+L complete %d/%d, median score_E %.1f", er, c, length(v), m))
        (c, m)
    end)
    # 3a. PURE_BIC_CAL の λ
    λs, _ = argbest(cg["lambda_bic_grid"], λ -> begin
        r = run_set(sets, (BIC_CAL,), (ALIAS, COIN), (TIGHT, LOOSE), Params(τs, ers, λ, 50))
        v = pooled(r, ((BIC_CAL, ALIAS, TIGHT), (BIC_CAL, ALIAS, LOOSE), (BIC_CAL, COIN, TIGHT)))
        c, m = nalive(v), medscore(v)
        out(@sprintf("  CAL step 3a: lambda_bic %.1f -> ALIAS T+L + COIN T complete %d/%d, median score_E %.1f", λ, c, length(v), m))
        (c, m)
    end)
    # 3b. SPLIT_WALLET の rho_split*
    ρs, _ = argbest(cg["rho_split_grid"], ρ -> begin
        r = run_set(sets, (SPLITW,), (ALIAS,), (TIGHT, LOOSE), Params(τs, ers, λs, ρ))
        v = pooled(r, ((SPLITW, ALIAS, TIGHT), (SPLITW, ALIAS, LOOSE)))
        c, m = nalive(v), medscore(v)
        out(@sprintf("  CAL step 3b: rho_split %d%% -> ALIAS T+L complete %d/%d, median score_E %.1f", ρ, c, length(v), m))
        (c, m)
    end)
    p = Params(τs, ers, λs, ρs)
    # G-CAL-PRECOND（選定値で CAL 上、両 rho_env 個別）
    r = run_set(sets, (E4B, FIXED_SMALL, FIXED_SMAX, NO_LIQ, ORACLE_TOK), (ALIAS, MIXED), (TIGHT, LOOSE), p)
    n = length(sets)
    parts = NTuple{3,Bool}[]; cnts = NTuple{3,Int}[]
    for ri in 1:NR
        c1 = nalive(r[(FIXED_SMALL, ALIAS, TIGHT, ri)]); c2 = nalive(r[(FIXED_SMAX, ALIAS, LOOSE, ri)])
        c3 = count(i -> (e = r[(E4B, ALIAS, TIGHT, ri)][i].tau_exec; c = r[(NO_LIQ, ALIAS, TIGHT, ri)][i].tau_exec; e <= T && c <= T && e > c), 1:n)
        pre = (c1 >= GT["precond_fixed_small_alive"], c2 >= GT["precond_fixed_smax_alive"], c3 >= GT["precond_tau_order"])
        out(@sprintf("  G-CAL-PRECOND %s: (1) FIXED_SMALL_S alive ALIAS TIGHT %d/%d (>= %d) %s; (2) FIXED_S_MAX alive ALIAS LOOSE %d/%d (>= %d) %s; (3) tau_exec(E4B) > tau_exec(NO_LIQ), both <= 2000, ALIAS TIGHT %d/%d (>= %d) %s",
                     rho_lab(ri), c1, n, GT["precond_fixed_small_alive"], pre[1] ? "ok" : "FAIL", c2, n, GT["precond_fixed_smax_alive"], pre[2] ? "ok" : "FAIL",
                     c3, n, GT["precond_tau_order"], pre[3] ? "ok" : "FAIL"))
        push!(parts, pre); push!(cnts, (c1, c2, c3))
    end
    out("  CAL diagnostics (not gated): frozen E1 token grounding, ORACLE_TOKEN vs E4B split timing / balance")
    grounding_report(sets; io = io)
    oracle_report(r, n; io = io)
    (params = p, precond = all(all, parts), precond_parts = parts, counts = cnts)
end

wins(main, ctrl) = count(i -> main[i].score > ctrl[i].score, eachindex(main))
ubd(main, ctrl) = ub95(Float64[ctrl[i].score - main[i].score for i in eachindex(main)])
mcn(main, ctrl) = mcnemar_p(count(i -> main[i].alive && !ctrl[i].alive, eachindex(main)), count(i -> !main[i].alive && ctrl[i].alive, eachindex(main)))

# G-ENG の判定: 本走 E4B では通常歩の発火・発火した全経路 0 bytes・遅延・対照・トークンのビット一致・単体符号化 0 bytes を見て、
# 刈り込みの発火は要求しない（5 経路の発火網羅は run_mode 冒頭の U2 監査 u2_all5_ok が担う）
check_g_eng(viol, u2_all5_ok, au) = viol == 0 && u2_all5_ok && au.seen[1] > 0 &&
    all(==(GT["alloc_max_bytes"]), au.maxb) && au.max_ms <= GT["max_step_ms"] && au.control > 0 &&
    au.tok_n > 0 && au.tok_mismatch == 0 && au.tok_bytes == 0

function evaluate_gates(res, cal; io = stdout, n = NG, eng_audit = nothing, u2_all5_ok = eng_audit === nothing)
    out(xs...) = println(io, xs...)
    R(arm, e, tim, ri) = res[(arm, e, tim, ri)]
    # Holm の p 値族は rho_env ごとに分離（I9）: sgn[ri] / sgn_lab[ri]、cur[] が現在の rho_env の番号
    sgn = [Float64[] for _ in 1:NR]; sgn_lab = [String[] for _ in 1:NR]; cur = Ref(1)
    function cmp!(lab, m, c)
        w = wins(m, c); u = ubd(m, c); p = binom_tail(w, n)
        push!(sgn[cur[]], p); push!(sgn_lab[cur[]], lab)
        out(@sprintf("    %-58s wins %2d/%d (p %.5f), UB95(ctrl - main) %9.2f, McNemar(ref) p %.4f", lab, w, n, p, u, mcn(m, c)))
        (w, u)
    end
    # 1. G-ENG
    viol = sum(r -> r.viol + r.overflow + r.revive + r.nonfinite + !r.paid_ok, Iterators.flatten(values(res)))
    # 割当・遅延は run_all_audited が本走そのもの（TEST 全 32 seed × 5 環境 × 2 タイミング × 2 rho_env の主腕 E4B）の各歩で直接集めた eng_audit を使う（ここでは再走しない）
    au = eng_audit !== nothing ? eng_audit :
               (maxb = zeros(Int, 5), seen = ones(Int, 5), max_ms = 0.0, control = 1, tok_n = 1, tok_mismatch = 0, tok_bytes = 0)
    g_eng = check_g_eng(viol, u2_all5_ok, au)
    out(@sprintf("  G-ENG: conservation / overflow / revival / nonfinite / sunk-cost violations %d (all 11 arms x %d seeds x 2 rho_env); E4B main arm, all steps with tokenize_frozen! inside step_agent!: paths %s fired %s; max bytes %s; max latency %.4f ms; negative control (64 Ints) %d bytes; in-step tokens %d, mismatches vs precomputed %d, standalone tokenize_frozen! max %d bytes; U2 5-path pre-audit u2_all5_ok = %s -> %s",
                 viol, n, string(PATH_NAMES), string(au.seen), string(au.maxb), au.max_ms, au.control, au.tok_n, au.tok_mismatch, au.tok_bytes, string(u2_all5_ok), g_eng ? "PASS" : "FAIL"))
    # 2. G-CAL-PRECOND
    g_pre = cal.precond
    out("  G-CAL-PRECOND (CAL, each rho_env individually): ", join([rho_lab(ri) * " " * (all(cal.precond_parts[ri]) ? "pass" : "FAIL") for ri in 1:NR], ", "), " -> ", g_pre ? "PASS" : "FAIL")
    gp = trues(NR); gm = trues(NR); gw = trues(NR); gn = trues(NR)
    for ri in 1:NR
        rl = rho_lab(ri); cur[] = ri
        out("  ---- ", rl, " ----")
        # 3. G-POS-ALIAS
        for tim in (TIGHT, LOOSE)
            m = R(E4B, ALIAS, tim, ri); fs = R(FIXED_SMALL, ALIAS, tim, ri); fx = R(FIXED_SMAX, ALIAS, tim, ri)
            ca, cr = nalive(m), nreach(m)
            ok1 = ca >= GT["pos_complete"] && cr >= GT["pos_reach"]
            out(@sprintf("  G-POS-ALIAS %s %s: E4B complete %d/%d (>= %d), true-split reach %d/%d (>= %d)", rl, TIM_NAMES[tim], ca, n, GT["pos_complete"], cr, n, GT["pos_reach"]))
            w1, u1 = cmp!("$rl ALIAS $(TIM_NAMES[tim]) E4B vs FIXED_SMALL_S", m, fs)
            w2, u2 = cmp!("$rl ALIAS $(TIM_NAMES[tim]) E4B vs FIXED_S_MAX", m, fx)
            la = count(i -> m[i].ll_late < fs[i].ll_late, 1:n)
            both = Float64[m[i].ll_late - fs[i].ll_late for i in 1:n if m[i].alive && fs[i].alive]
            lb = late_median_ok(both)
            out(@sprintf("    late log loss t=921..2000: E4B < FIXED_SMALL_S (ln2 after death) %d/%d (>= %d); both-alive %d seeds, median diff %s (< 0 needed, empty set fails)",
                         la, n, GT["pos_logloss_wins"], length(both), isempty(both) ? "n/a" : @sprintf("%.3f", median(both))))
            okt = ok1 && w1 >= GT["sign_wins"] && u1 < 0 && w2 >= GT["sign_wins"] && u2 < 0 && la >= GT["pos_logloss_wins"] && lb
            out("    -> ", okt ? "pass" : "FAIL")
            gp[ri] &= okt
        end
        # 4. G-MIXED
        mr = nreach(R(E4B, MIXED, TIGHT, ri))
        gm[ri] = mr >= GT["mixed_reach"]
        out(@sprintf("  G-MIXED %s TIGHT: true-hub-only verified split reach %d/%d (>= %d, p %.5f) -> %s", rl, mr, n, GT["mixed_reach"], binom_tail(mr, n), gm[ri] ? "pass" : "FAIL"))
        # 5. G-WALLET(a)
        m = R(E4B, ALIAS, TIGHT, ri); nl = R(NO_LIQ, ALIAS, TIGHT, ri)
        bb_ = count(i -> m[i].alive && !nl[i].alive, 1:n); cc_ = count(i -> !m[i].alive && nl[i].alive, 1:n)
        pm = mcnemar_p(bb_, cc_); un = ubd(m, nl); mm = mean(Float64(r.score) for r in m); wn = wins(m, nl)
        push!(sgn[ri], pm); push!(sgn_lab[ri], "$rl ALIAS TIGHT McNemar E4B vs NO_LIQ_SPLIT")
        okl = wallet_noliq_ok(pm, un, mm)
        out(@sprintf("  G-WALLET(a) %s ALIAS TIGHT vs NO_LIQ_SPLIT: McNemar one-sided (E4B alive & NO_LIQ dead %d, reverse %d) p %.5f (<= %.2f), UB95(ctrl - main) %.2f (< 0), mean score_E(E4B) %.1f (> 0); sign wins %d/%d (secondary, not gated) -> %s",
                     rl, bb_, cc_, pm, GT["wallet_mcnemar_p"], un, mm, wn, n, okl ? "ok" : "FAIL"))
        gw[ri] &= okl
        for c in (BIC, BIC_CAL, SPLITW)
            w, u = cmp!("$rl ALIAS TIGHT E4B vs $(ARM_NAMES[c])", m, R(c, ALIAS, TIGHT, ri))
            gw[ri] &= w >= GT["sign_wins"] && u < 0
        end
        eT = [r.tau_exec for r in R(E4B, ALIAS, TIGHT, ri)]; eL = [r.tau_exec for r in R(E4B, ALIAS, LOOSE, ri)]
        ti = count(i -> timing_i(eT[i], eL[i]), 1:n)
        out(@sprintf("    timing (i): tau_exec TIGHT > LOOSE, both <= 2000: %d/%d (>= %d)", ti, n, GT["wallet_timing_i"]))
        gw[ri] &= ti >= GT["wallet_timing_i"]
        for c in (NO_LIQ, BIC)
            cT = [r.tau_exec for r in R(c, ALIAS, TIGHT, ri)]; cL = [r.tau_exec for r in R(c, ALIAS, LOOSE, ri)]
            tii = count(i -> timing_ii(eT[i], eL[i], cT[i], cL[i]), 1:n)
            out(@sprintf("    timing (ii) vs %s: %d/%d (>= %d)", ARM_NAMES[c], tii, n, GT["wallet_timing_ii"]))
            gw[ri] &= tii >= GT["wallet_timing_ii"]
        end
        out("  G-WALLET ", rl, ": ", gw[ri] ? "pass" : "FAIL")
        # 6. G-NEG
        for e in (COIN, SHUFFLE, SIMPLE)
            m = R(E4B, e, TIGHT, ri); okn = true
            rs = nresid(m)
            out(@sprintf("  G-NEG %s %s TIGHT: residual unnecessary split %d/%d (<= %d)", rl, ENV_NAMES[e], rs, n, GT["neg_residual_max"]))
            okn &= rs <= GT["neg_residual_max"]
            if e == SIMPLE
                w, u = cmp!("$rl $(ENV_NAMES[e]) TIGHT E4B vs $(ARM_NAMES[FIXED_SMAX])", m, R(FIXED_SMAX, e, TIGHT, ri))
                okn &= w >= GT["sign_wins"] && u < 0
                out(@sprintf("    (report) cumulative unnecessary splits incl. pruned: E4B %d (mean %.2f), FIXED_S_MAX %d", sum(r.cum_unnec for r in m), mean(r.cum_unnec for r in m),
                             sum(r.cum_unnec for r in R(FIXED_SMAX, e, TIGHT, ri))))
                for c in (FREE, NO_STM)    # 透明報告（非ゲート、Holm の族にも入れない）
                    cv = R(c, e, TIGHT, ri)
                    out(@sprintf("    (report, not gated) %s: cumulative unnecessary splits %d (E4B %d), median score_E %.1f (E4B %.1f), E4B wins %d/%d",
                                 ARM_NAMES[c], sum(r.cum_unnec for r in cv), sum(r.cum_unnec for r in m), medscore(cv), medscore(m), wins(m, cv), n))
                end
            else
                for c in (FREE, NO_STM)
                    cv = R(c, e, TIGHT, ri)
                    fewer = count(i -> m[i].cum_unnec < cv[i].cum_unnec, 1:n)
                    out(@sprintf("    cumulative unnecessary splits E4B < %s: %d/%d (>= %d)", ARM_NAMES[c], fewer, n, GT["sign_wins"]))
                    w, u = cmp!("$rl $(ENV_NAMES[e]) TIGHT E4B vs $(ARM_NAMES[c])", m, cv)
                    okn &= fewer >= GT["sign_wins"] && w >= GT["sign_wins"] && u < 0
                end
            end
            fs = R(FIXED_SMALL, e, TIGHT, ri)
            ba = count(i -> m[i].alive && fs[i].alive, 1:n)
            od = count(i -> !m[i].alive && fs[i].alive, 1:n)
            ub = cp_upper(od, n)
            out(@sprintf("    vs FIXED_SMALL_S: both alive %d/%d (>= %d), E4B-only death %d/%d (== %d), one-sided 95%% CP upper %.4f (<= %.2f)",
                         ba, n, GT["neg_both_alive"], od, n, GT["neg_only_e4b_dead_max"], ub, GT["neg_only_e4b_dead_ub"]))
            okn &= ba >= GT["neg_both_alive"] && od <= GT["neg_only_e4b_dead_max"] && ub <= GT["neg_only_e4b_dead_ub"]
            out("    -> ", okn ? "pass" : "FAIL")
            gn[ri] &= okn
        end
    end
    for (nm, g) in (("G-POS-ALIAS", gp), ("G-MIXED", gm), ("G-WALLET", gw), ("G-NEG", gn))
        out("  ", nm, ": ", join([rho_lab(ri) * " " * (g[ri] ? "pass" : "FAIL") for ri in 1:NR], ", "), " -> ", all(g) ? "PASS" : "FAIL")
    end
    for ri in 1:NR
        hp = holm(sgn[ri])
        out("  Holm-adjusted p, family ", rho_lab(ri), " only (", length(sgn[ri]), " score_E sign tests and McNemar tests; reference, gates use the pre-registered thresholds):")
        for i in eachindex(sgn[ri])
            out(@sprintf("    %-58s p %.5f -> Holm %.5f", sgn_lab[ri][i], sgn[ri][i], hp[i]))
        end
    end
    g_pos = all(gp); g_mix = all(gm); g_w = all(gw); g_neg = all(gn)
    overall = g_eng && g_pre && g_pos && g_mix && g_w && g_neg
    (eng = g_eng, precond = g_pre, pos = g_pos, mixed = g_mix, wallet = g_w, neg = g_neg, overall = overall)
end

function table(res, n; io = stdout)
    println(io, "  rho_env x env x timing x arm: complete / reach / mean score_E / median tau_exec / residual unnecessary / mean cum unnecessary / prunes / late log loss")
    for ri in 1:NR, e in ENVS, tim in (TIGHT, LOOSE), arm in ARMS
        v = res[(arm, e, tim, ri)]
        println(io, @sprintf("    %.2f %-15s %-11s %-16s %2d/%d  %2d  %9.1f  %6.0f  %2d  %6.2f  %5.2f  %8.2f", RHOS[ri], ENV_NAMES[e], TIM_NAMES[tim], ARM_NAMES[arm],
                             nalive(v), n, nreach(v), mean(r.score for r in v), median([r.tau_exec for r in v]), nresid(v),
                             mean(r.cum_unnec for r in v), mean(r.n_prune for r in v), mean(r.ll_late for r in v)))
    end
end

# ---- 凍結の照合と O_EXCL の印 ----
# 収録はリポジトリ相対の正規 4 パスの完全一致（basename 照合はしない）。各 SHA-256 は実行中のオンメモリのバイト列と照合する。
const FROZEN_PATHS = ("discussion/notes/S-AT7-E4B-CONTINUOUS-STATE-SPLITTING.md", "experiments/at7_e4b_continuous_splitting/e4b_config.toml",
                      "experiments/at7_e4b_continuous_splitting/dp_audit_e4b.jl", "experiments/at7_e4b_continuous_splitting/run_e4b.jl")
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
    # 本走前の U2 5 経路網羅監査（使い捨て帯、同じ凍結バイト列、tokenize_frozen! 込み）。不合格なら印を作らず止める
    u2 = audit_alloc(UNIT_SEEDS)
    u2_all5_ok = u2_ok(u2)
    u2_all5_ok || error("U2 5-path pre-audit failed (seen $(u2.seen), max bytes $(u2.maxb), max $(u2.max_ms) ms, control $(u2.control), tokens $(u2.tok_n) / mismatches $(u2.tok_mismatch) / tokenize bytes $(u2.tok_bytes)); no stamp created")
    excl_stamp!(OUT, STAMP, string("TEST_STARTED ", now(), "\n", basename(FREEZE), " ", fd, "\n"))
    logio = open(joinpath(OUT, "e4b_run.log"), "w")
    LOG[] = logio
    try
        say("AT7 E4b run (spec r1.3), ", now(), ". phenomenal_claim = ", PHENOMENAL_CLAIM)
        say("freeze ", basename(FREEZE), " OK (", fd, "), stamp ", STAMP, " created with O_EXCL; U2 5-path pre-audit u2_all5_ok = ", u2_all5_ok)
        say("CAL ", first(CAL_SEEDS), "..", last(CAL_SEEDS), " (both rho_env):")
        cal_sets = [make_streams(s) for s in CAL_SEEDS]
        cref = Ref{Any}(nothing)
        say(rstrip(sprint(io -> (cref[] = cal_select(cal_sets; io = io)))))
        cal = cref[]
        p = cal.params
        say(@sprintf("CAL selected: tau_ll* %.1f, E_reserve* %d, lambda_bic* %.1f, rho_split* %d%%; G-CAL-PRECOND %s", p.tau_ll, p.e_reserve, p.lambda, p.rho_split, cal.precond ? "PASS" : "FAIL"))
        cal_sets = nothing
        say("TEST ", first(TEST_SEEDS), "..", last(TEST_SEEDS), " (single confirmatory run, both rho_env):")
        sets = [make_streams(s) for s in TEST_SEEDS]
        ra = run_all_audited(sets, p); res = ra.res
        tb = sprint(io -> table(res, NG; io = io)); say(rstrip(tb))
        say("TEST diagnostics (not gated): frozen E1 token grounding, ORACLE_TOKEN vs E4B")
        say(rstrip(sprint(io -> grounding_report(sets; io = io))))
        say(rstrip(sprint(io -> oracle_report(res, NG; io = io))))
        gref = Ref{Any}(nothing)
        say(rstrip(sprint(io -> (gref[] = evaluate_gates(res, cal; io = io, eng_audit = ra.eng_audit, u2_all5_ok = u2_all5_ok)))))
        g = gref[]
        say("6 main gates (each = AND over rho_env 0.00 / 0.97): G-ENG ", g.eng ? "PASS" : "FAIL", " | G-CAL-PRECOND ", g.precond ? "PASS" : "FAIL", " | G-POS-ALIAS ", g.pos ? "PASS" : "FAIL",
            " | G-MIXED ", g.mixed ? "PASS" : "FAIL", " | G-WALLET ", g.wallet ? "PASS" : "FAIL", " | G-NEG ", g.neg ? "PASS" : "FAIL")
        # 事前予測の照合
        pr = CFG["predictions"]
        say("pre-registered predictions (e4b_config.toml [predictions], written before any run):")
        for (k, v) in (("G_ENG", g.eng), ("G_CAL_PRECOND", g.precond), ("G_POS_ALIAS", g.pos), ("G_MIXED", g.mixed), ("G_WALLET", g.wallet), ("G_NEG", g.neg))
            act = v ? "PASS" : "FAIL"
            say(@sprintf("    %-16s predicted %s (p_pass %.2f), observed %s -> %s", k, pr[k], pr[k*"_p"], act, pr[k] == act ? "HIT" : "MISS"))
        end
        ov = g.overall ? "E4B_PASS" : "E4B_FAIL"
        say(@sprintf("    %-16s predicted %s, observed %s -> %s", "OVERALL", pr["OVERALL"], ov, pr["OVERALL"] == ov ? "HIT" : "MISS"))
        q1 = all(count(ss -> ss.env[ri][e].ev.valid, sets) >= 30 for ri in 1:NR, e in ENVS)
        q2 = all(mean(tok_diag(ss.env[ri][e]).err for ss in sets) < 0.10 for ri in 1:NR, e in ENVS)
        q3 = all(nreach(res[(ORACLE_TOK, ALIAS, TIGHT, ri)]) >= nreach(res[(E4B, ALIAS, TIGHT, ri)]) for ri in 1:NR)
        q4 = p.tau_ll <= 2.5
        for (k, v) in (("e1_valid_ge_30_all", q1), ("token_err_mean_lt_0_10_all", q2), ("oracle_reach_ge_e4b_alias_tight", q3), ("cal_tau_ll_star_le_2_5", q4))
            say(@sprintf("    %-32s predicted %s, observed %s -> %s", k, pr[k], v, pr[k] == v ? "HIT" : "MISS"))
        end
        say("OVERALL E4b VERDICT: ", ov)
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
