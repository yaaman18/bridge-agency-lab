# Stage AT4-r2 中核（S-AT4-R2-EFE-CONTINUAL 確定版 r2.0、承認 #160）: r1.0 の at4_core.jl から tau_surv（175.0 -> 140.0）と予約帯（73166xxx）だけを変えた写し。
# 以下 r1.0 の説明のまま: 環境（8 フェーズ・T = 1,090）・乱数 4 系統・SharedCondTRM / NonRecMLP・状態ゼロ純粋 SGD・純粋 D1 FIFO 書庫（C = 36）・単一 / 分割の厳密 Int64 保存財布・
# 計画器と実行器が共有する観測尤度 model_lik と 1 歩残高遷移核 step_next_energy・3 項 EFE G(π)・主 16 群＋診断 2 群。
# 判定（G1〜G5）・CLI・ユニット試験は run_at4_r2.jl。phenomenal_claim は :not_certified 固定。

module AT4R2Core

using Random, SHA, LinearAlgebra, Serialization

const phenomenal_claim = :not_certified

# ---- §1.1 フェーズ（真の文脈 cid_true = PH_CID[phase(t)] は監査と環境だけが使う。計画器には渡さない） ----
const T = 1090
const PH_LEN = (160, 250, 100, 100, 180, 100, 100, 100)
const PH_CID = (1, 2, 1, 2, 3, 2, 3, 1)
const PH_END = Tuple(cumsum(collect(PH_LEN)))      # (160, 410, 510, 610, 790, 890, 990, 1090)
const T_INIT = 12                                  # 冒頭 12 歩は r = 1, x0 = mod1(t, 6)
phase(t::Int) = findfirst(e -> t <= e, PH_END)

# ---- §1.2 定数（Int64） ----
const E_INIT = Int64(12_000)
const Y_ACT = Int64(540)
const D_ACT = Int64(550)
const Y_SAFE = Int64(320)
const C_THINK = Int64(16)
const C_PROBE = Int64(120)
const C_LEARN = Int64(600)
const C_MEM = Int64(1)
const C_BASE_LO = Int64(160)
const C_BASE_HI = Int64(460)
const P_CTX = 0.98
const CRISIS_T = 161
const STORM_CAP = Int64(1_100)
cbase_of(t::Int) = phase(t) <= 2 ? C_BASE_LO : C_BASE_HI   # 環境の側。エージェントは毎歩この現在値だけを知覚する

# ---- 行動（同値は小さい番号を優先） ----
const ACT, PROBE_CTX, PROBE_NOISY, SAFE_ACT = 1, 2, 3, 4
const ACTION_NAMES = (:ACT, :PROBE_CTX, :PROBE_NOISY, :SAFE_ACT)

# ---- §2 学習・書庫（Stage AT3b と同一の値。書庫容量だけ 36） ----
const C_CAP = 36
const GRAD_STEPS = 14
const LR_TRM = 3.5
const LR_MLP = 0.6
const WD = 0.0003
const CLIP = 5.0
const H_TRM = 6
const H_MLP = 24
const N_TRM = 18 + 6 + 36 + 216                    # 276
const N_MLP = 24 * 10 + 24 + 6 * 24 + 6            # 414
mac_trm(r::Int) = 18 + 216 + 36 * r                # 234 + 36 r（最大 342）
const MAC_MLP = 24 * 10 + 6 * 24                   # 384
const CTX = ((1.0, 1.0, 0.0) ./ sqrt(2.0), (1.0, 0.0, 1.0) ./ sqrt(2.0), (0.0, 1.0, 1.0) ./ sqrt(2.0))

# ---- §2.2〜§2.3 計画・信念の母数（感度開示で動かすものは Params に入れる） ----
struct Params
    k_lin::Float64
    w_surv::Float64
    E_ref::Float64
    tau::Float64
    theta::Float64
    eta_obs::Float64
    n0::Float64
    eps_sw::Float64
    p_ctx::Float64
end
const BASE_P = Params(0.00075, 12.0, 460.0, 140.0, 0.90, 0.008, 1.5, 0.005, P_CTX)
const UCB_C = 500.0

# ---- §5 測定 ----
const SW_WIN = 15                                  # 切替後の窓（各 PH_END[k] + 1 .. + 15、k = 1..7）
const E_LO = Int64(2_000)
const E_HI = Int64(5_000)
const SNAP_AB = PH_END[2]                          # 410: A@B, B（r = 3）
const SNAP_C = PH_END[5]                           # 790: C（r = 3）

# ---- 群（§3） ----
const GROUPS = (:AT4_EFE, :NO_SALIENCE, :NO_NOVELTY, :Q_LINEAR_PLUS_I, :Q_LOGUTIL_2STEP, :Q_LINEAR_2STEP, :PRAG_ONLY, :EPI_ONLY,
                :CURIOSITY_ERR, :Q_1STEP, :UCB1_MF, :FROZEN_TRM, :NAIVE_ONLINE, :NONREC_MLP_EFE, :FIXED_K1_EFE, :SPLIT_WALLET)
const DIAG = (:DIAG_A_KNOWN_LOGUTIL_2STEP, :DIAG_OPT_PRIOR_2STEP)
const ALL_GROUPS = (GROUPS..., DIAG...)
const CONTROLS = GROUPS[2:end]                     # 15 対照（14 固定＋SPLIT_WALLET(ρ*)）
const RHO_GRID = 10:10:90
# 方策の種類と 3 項の重み（Risk, Salience, Novelty）
function policy_of(g::Symbol)
    g in (:AT4_EFE, :FROZEN_TRM, :NAIVE_ONLINE, :NONREC_MLP_EFE, :FIXED_K1_EFE, :SPLIT_WALLET) && return (:efe, (1.0, 1.0, 1.0))
    g === :NO_SALIENCE && return (:efe, (1.0, 0.0, 1.0))
    g === :NO_NOVELTY && return (:efe, (1.0, 1.0, 0.0))
    g === :PRAG_ONLY && return (:efe, (1.0, 0.0, 0.0))
    g === :EPI_ONLY && return (:efe, (0.0, 1.0, 1.0))
    g === :Q_LINEAR_PLUS_I && return (:qlin_i, (0.0, 1.0, 1.0))
    g === :CURIOSITY_ERR && return (:curious, (1.0, 0.0, 0.0))
    g === :Q_1STEP && return (:q1, (0.0, 0.0, 0.0))
    g === :UCB1_MF && return (:ucb, (0.0, 0.0, 0.0))
    g in (:Q_LOGUTIL_2STEP, :DIAG_A_KNOWN_LOGUTIL_2STEP, :DIAG_OPT_PRIOR_2STEP) && return (:two_log, (0.0, 0.0, 0.0))
    g === :Q_LINEAR_2STEP && return (:two_lin, (0.0, 0.0, 0.0))
    error("unknown group $g")
end

# ---- §4 予約帯と帯ロック ----
const CAL_BAND = 73166701:73166772
const DEV_BAND = 73166101:73166172
const EVAL_BAND = 73166401:73166472
const RESERVED = 73166000:73166999
const RESERVED_R1 = 73165000:73165999        # r1.0 の帯（消費・退役）。誤用防止に常に拒否
const CAL_OPEN = Ref(false)
const DEV_OPEN = Ref(false)
const EVAL_OPEN = Ref(false)
function check_band(seed::Int)
    if seed in CAL_BAND
        CAL_OPEN[] || error("CAL band locked: $seed")
    elseif seed in DEV_BAND
        DEV_OPEN[] || error("DEV band locked: $seed")
    elseif seed in EVAL_BAND
        EVAL_OPEN[] || error("EVAL band locked: $seed")
    elseif seed in RESERVED
        error("reserved 73166xxx seed outside CAL/DEV/EVAL: $seed")
    elseif seed in RESERVED_R1
        error("retired r1.0 73165xxx seed: $seed")
    end
    true
end

# ==== Stage AT3b からの写し（at3b_core.jl 90-108 行: 法則空間）====
# ---- 法則空間: 6-cycle 全 120 個（辞書順） ----
function lexperms(n::Int)
    out = Vector{Vector{Int}}()
    rec(pre, rest) = isempty(rest) ? push!(out, copy(pre)) : for x in rest
        rec(push!(copy(pre), x), filter(!=(x), rest))
    end
    rec(Int[], collect(1:n))
    out
end
function is_6cycle(p)
    x, n = p[1], 1
    while x != 1
        x = p[x]; n += 1
    end
    n == 6
end
const CYCLES = Tuple(NTuple{6,Int}(p) for p in lexperms(6) if is_6cycle(p))
@assert length(CYCLES) == 120
powperm(law::NTuple{6,Int}, r::Int, x::Int) = (for _ in 1:r; x = law[x]; end; x)

# ==== Stage AT3b からの写し（at3b_core.jl 172-242 行: SharedCondTRM / NonRecMLP）====
# ---- §2.1 SharedCondTRM ----
# θ の並び: Wc (6×3, 1:18) / bc (19:24) / W0 (6×6, 25:60) / B (6×6×6, 61:276)
function init_trm(rng::AbstractRNG)
    θ = zeros(N_TRM)
    for i in 1:18;   θ[i] = -0.2 + 0.4 * rand(rng); end
    for i in 25:60;  θ[i] = -0.05 + 0.1 * rand(rng); end
    for i in 61:276; θ[i] = -0.1 + 0.2 * rand(rng); end
    θ
end
function trm_build(θ::Vector{Float64}, cid::Int)
    c = CTX[cid]
    g = Vector{Float64}(undef, 6)
    for i in 1:6
        g[i] = tanh(θ[i] * c[1] + θ[6 + i] * c[2] + θ[12 + i] * c[3] + θ[18 + i])
    end
    L = reshape(θ[25:60], 6, 6)
    for k in 1:6
        off = 60 + 36 * (k - 1)
        for q in 1:36
            L[q] += g[k] * θ[off + q]
        end
    end
    P = similar(L)
    for j in 1:6
        m = maximum(view(L, :, j))
        s = 0.0
        for i in 1:6
            P[i, j] = exp(L[i, j] - m); s += P[i, j]
        end
        for i in 1:6
            P[i, j] /= s
        end
    end
    g, P
end
# 推論: 引数に書庫 M を持たない（署名レベルの遮断、§2.4）
function infer_trm(θ::Vector{Float64}, x0::Int, k::Int, cid::Int)
    _, P = trm_build(θ, cid)
    v = zeros(6); v[x0] = 1.0
    for _ in 1:k
        v = P * v
    end
    v
end

# ---- §2.2 NonRecMLP ----
# θ の並び: W1 (24×10, 1:240) / b1 (241:264) / W2 (6×24, 265:408) / b2 (409:414)
function init_mlp(rng::AbstractRNG)
    θ = zeros(N_MLP)
    a1, a2 = 1 / sqrt(10.0), 1 / sqrt(24.0)
    for i in 1:240;   θ[i] = -a1 + 2a1 * rand(rng); end
    for i in 265:408; θ[i] = -a2 + 2a2 * rand(rng); end
    θ
end
function mlp_enc(x0::Int, r::Int, cid::Int)
    x = zeros(10); x[x0] = 1.0; x[7] = r / 3.0
    c = CTX[cid]; x[8] = c[1]; x[9] = c[2]; x[10] = c[3]
    x
end
function mlp_fwd(θ::Vector{Float64}, x::Vector{Float64})
    W1 = reshape(view(θ, 1:240), 24, 10); W2 = reshape(view(θ, 265:408), 6, 24)
    h = tanh.(W1 * x .+ view(θ, 241:264))
    z = W2 * h .+ view(θ, 409:414)
    z .-= maximum(z)
    p = exp.(z); p ./= sum(p)
    h, p
end
function infer_mlp(θ::Vector{Float64}, x0::Int, r::Int, cid::Int)
    _, p = mlp_fwd(θ, mlp_enc(x0, r, cid))
    p
end

# ==== Stage AT3b からの写し（at3b_core.jl 256-343 行: 状態ゼロ純粋 SGD）====
# ---- §2.3 状態ゼロ純粋 SGD ----
function trm_grad!(G::Vector{Float64}, θ::Vector{Float64}, batch::Vector{NTuple{4,Int}}, kfix::Bool)
    fill!(G, 0.0)
    built = Dict{Int,Tuple{Vector{Float64},Matrix{Float64}}}()
    dP = Dict{Int,Matrix{Float64}}()
    loss = 0.0
    for (x0, r, cid, y) in batch
        r <= 2 || error("r = 3 example entered the gradient")
        haskey(built, cid) || (built[cid] = trm_build(θ, cid); dP[cid] = zeros(6, 6))
        P = built[cid][2]
        k = kfix ? 1 : r
        vs = Vector{Vector{Float64}}(undef, k + 1)
        vs[1] = zeros(6); vs[1][x0] = 1.0
        for i in 1:k
            vs[i + 1] = P * vs[i]
        end
        p = max(vs[k + 1][y], 1e-300)
        loss -= log(p)
        δ = zeros(6); δ[y] = -1 / p
        for i in k:-1:1
            dP[cid] .+= δ * vs[i]'
            δ = P' * δ
        end
    end
    n = length(batch)
    for (cid, dPc) in dP
        g, P = built[cid]
        dPc ./= n
        dL = similar(P)
        for j in 1:6
            s = 0.0
            for i in 1:6; s += dPc[i, j] * P[i, j]; end
            for i in 1:6; dL[i, j] = P[i, j] * (dPc[i, j] - s); end
        end
        dg = zeros(6)
        for q in 1:36
            G[24 + q] += dL[q]
        end
        for k in 1:6
            off = 60 + 36 * (k - 1)
            acc = 0.0
            for q in 1:36
                G[off + q] += g[k] * dL[q]
                acc += θ[off + q] * dL[q]
            end
            dg[k] = acc
        end
        c = CTX[cid]
        for i in 1:6
            dpre = dg[i] * (1 - g[i]^2)
            G[i] += dpre * c[1]; G[6 + i] += dpre * c[2]; G[12 + i] += dpre * c[3]
            G[18 + i] += dpre
        end
    end
    loss / n
end
function mlp_grad!(G::Vector{Float64}, θ::Vector{Float64}, batch::Vector{NTuple{4,Int}})
    fill!(G, 0.0)
    W2 = reshape(view(θ, 265:408), 6, 24)
    gW1 = reshape(view(G, 1:240), 24, 10); gb1 = view(G, 241:264)
    gW2 = reshape(view(G, 265:408), 6, 24); gb2 = view(G, 409:414)
    loss = 0.0
    for (x0, r, cid, y) in batch
        r <= 2 || error("r = 3 example entered the gradient")
        x = mlp_enc(x0, r, cid)
        h, p = mlp_fwd(θ, x)
        loss -= log(max(p[y], 1e-300))
        dz = copy(p); dz[y] -= 1.0
        gW2 .+= dz * h'; gb2 .+= dz
        dpre = (W2' * dz) .* (1 .- h .^ 2)
        gW1 .+= dpre * x'; gb1 .+= dpre
    end
    G ./= length(batch)
    loss / length(batch)
end
# 1 回の有償更新イベント: grad_steps 歩の純粋 SGD（持続状態なし、wd は勾配へ加算してからノルム上限クリップ）
function sgd!(θ::Vector{Float64}, batch::Vector{NTuple{4,Int}}, lr::Float64, mlp::Bool, kfix::Bool)
    all(e -> e[2] <= 2, batch) || error("r = 3 example entered the gradient")
    G = similar(θ)
    for _ in 1:GRAD_STEPS
        mlp ? mlp_grad!(G, θ, batch) : trm_grad!(G, θ, batch, kfix)
        G .+= WD .* θ
        nrm = norm(G)
        nrm > CLIP && (G .*= CLIP / nrm)
        θ .-= lr .* G
    end
    θ
end

# ---- §1.1 乱数 4 系統（env: 法則・x0・推測 / r / init: θ0 / obs: 文脈診断と Noisy TV）。群をまたいで同じ数列を共有する ----
struct Streams
    seed::Int
    idx::Int
    abc::NTuple{3,Int}                             # (lawA, lawB, lawC) の CYCLES 添字
    laws::NTuple{3,NTuple{6,Int}}                  # cid 1..3（偶数番は (law1, law3, law2)）
    x0::Vector{Int}
    r::Vector{Int}
    yguess::Vector{Int}                            # 推論費を払えない ACT の一様推測
    uctx::Vector{Float64}                          # PROBE_CTX の診断観測の一様乱数
    noisy::Vector{Int}                             # PROBE_NOISY の一様 6 値
    rng_env::MersenneTwister
    rng_r::MersenneTwister
    rng_init::MersenneTwister                      # 未消費のまま保持（各群は copy から θ0 を引く）
    rng_obs::MersenneTwister
end
function make_streams(seed::Int, idx::Int; alt::Int = 0)   # alt = k: 試験用（系統 k だけ別の種 seed*10 + k + 4 に差し替える）
    check_band(seed)
    rng_env = MersenneTwister(seed * 10 + 1 + (alt == 1 ? 4 : 0))
    rng_r = MersenneTwister(seed * 10 + 2 + (alt == 2 ? 4 : 0))
    rng_init = MersenneTwister(seed * 10 + 3 + (alt == 3 ? 4 : 0))
    rng_obs = MersenneTwister(seed * 10 + 4 + (alt == 4 ? 4 : 0))
    perm = randperm(rng_env, 120)
    abc = (perm[1], perm[2], perm[3])
    x0 = rand(rng_env, 1:6, T)
    for t in 1:T_INIT
        x0[t] = mod1(t, 6)
    end
    yguess = rand(rng_env, 1:6, T)
    r = rand(rng_r, 1:3, T)
    r[1:T_INIT] .= 1
    uctx = rand(rng_obs, T)
    noisy = rand(rng_obs, 1:6, T)
    lA, lB, lC = CYCLES[abc[1]], CYCLES[abc[2]], CYCLES[abc[3]]
    laws = isodd(idx) ? (lA, lB, lC) : (lA, lC, lB)
    Streams(seed, idx, abc, laws, x0, r, yguess, uctx, noisy, rng_env, rng_r, rng_init, rng_obs)
end
# 環境と監査の側（計画器へは渡さない）
cid_true(t::Int) = PH_CID[phase(t)]
ytrue(st::Streams, t::Int) = powperm(st.laws[cid_true(t)], st.r[t], st.x0[t])
function octx(st::Streams, t::Int)
    c = cid_true(t); u = st.uctx[t]
    u < P_CTX && return c
    others = c == 1 ? (2, 3) : c == 2 ? (1, 3) : (1, 2)
    (u - P_CTX) / (1 - P_CTX) < 0.5 ? others[1] : others[2]
end
in_switch_window(t::Int) = any(k -> PH_END[k] < t <= PH_END[k] + SW_WIN, 1:length(PH_END) - 1)

# ==== PLANNER-EXECUTOR SHARED KERNEL BEGIN ====
# この区間は計画器と実行器が共有する。真の文脈・相番号・時刻・切替日程・環境の乱数列を参照しない（run_at4.jl の U2 が静的に検査する）。
const Q3 = NTuple{3,Float64}

struct Wallet
    split::Bool
    rho::Int
    e_a::Int64                                     # 単一財布は E_body、分割財布は E_act
    e_m::Int64                                     # 分割財布の E_mem（単一財布は常に 0）
end
purse(w::Wallet) = w.e_a                           # c_think・c_probe・D_act・c_base の負担口座（0 で死）
lpurse(w::Wallet) = w.split ? w.e_m : w.e_a        # c_learn・c_mem の負担口座
agent_E(w::Wallet) = w.e_a + w.e_m                 # E_agent
can_think(w::Wallet, k::Int) = w.e_a > C_THINK * k
can_probe(w::Wallet) = w.e_a > C_PROBE
can_learn_think(w::Wallet, k::Int) = w.split ? (w.e_a > C_THINK * k && w.e_m > C_LEARN) : w.e_a > C_LEARN + C_THINK * k

struct StepOut
    w::Wallet
    din::Int64
    ddiss::Int64
    dead::Bool
    observed::Bool                                 # ACT: 誤答罰の後も生存して y_true を観測 / PROBE: 支出して観測を受信
    thought::Bool
    learned::Bool
    skipped::Bool                                  # 学習を望んだが学習費不足で書込・SGD・支出をすべて見送った
    nmem::Int                                      # 歩の終わりの書庫件数
    trimmed::Int                                   # 分割財布の維持費不足で先頭から退去した件数
end
# §1.3 の 1 歩（嵐の後、行動の後の段 4〜6）。厳密 Int64。実行器はこの戻り値をそのまま財布に当てる
function step_next_energy(w::Wallet, a::Int, correct::Bool, want_learn::Bool, k::Int, nmem::Int, hasmem::Bool, cbase::Int64)
    ea, em, din, dd = w.e_a, w.e_m, Int64(0), Int64(0)
    thought = observed = learned = skipped = false
    if a == ACT
        cth = C_THINK * k
        if ea > cth
            ea -= cth; dd += cth; thought = true
        end
        if correct
            din += Y_ACT
            if w.split
                am = div(Y_ACT * w.rho, 100); em += am; ea += Y_ACT - am
            else
                ea += Y_ACT
            end
        else
            d = min(ea, D_ACT); ea -= d; dd += d
            if ea == 0                             # 即死（分割財布は残りの E_mem を一括散逸）
                dd += em; em = Int64(0)
                return StepOut(Wallet(w.split, w.rho, ea, em), din, dd, true, false, thought, false, false, nmem, 0)
            end
        end
        observed = true
        if want_learn
            if (w.split ? em : ea) > C_LEARN
                w.split ? (em -= C_LEARN) : (ea -= C_LEARN)
                dd += C_LEARN; learned = true
                hasmem && (nmem = min(nmem + 1, C_CAP))
            else
                skipped = true                     # 書込・SGD・支出のいずれもしない
            end
        end
    elseif a == PROBE_CTX || a == PROBE_NOISY
        if ea > C_PROBE
            ea -= C_PROBE; dd += C_PROBE; observed = true
        end
    elseif a == SAFE_ACT
        din += Y_SAFE
        if w.split
            am = div(Y_SAFE * w.rho, 100); em += am; ea += Y_SAFE - am
        else
            ea += Y_SAFE
        end
    else
        error("unknown action $a")
    end
    # 5. 書庫維持費
    trimmed = 0
    if w.split
        while C_MEM * nmem > em
            nmem -= 1; trimmed += 1
        end
        d = min(em, C_MEM * nmem); em -= d; dd += d  # E_mem == 0 でも死なない
    else
        d = min(ea, C_MEM * nmem); ea -= d; dd += d
        ea == 0 && return StepOut(Wallet(w.split, w.rho, ea, em), din, dd, true, observed, thought, learned, skipped, nmem, trimmed)
    end
    # 6. 基礎代謝維持費
    d = min(ea, cbase); ea -= d; dd += d
    if ea == 0
        dd += em; em = Int64(0)
        return StepOut(Wallet(w.split, w.rho, ea, em), din, dd, true, observed, thought, learned, skipped, nmem, trimmed)
    end
    StepOut(Wallet(w.split, w.rho, ea, em), din, dd, false, observed, thought, learned, skipped, nmem, trimmed)
end

# §2.2 共有観測尤度。V = 推論器の出力 v_z(y)、L = γ_z((1 − η) v_z(y) + η/6) + (1 − γ_z)/6
gamma_of(n::Int, P::Params) = n == 0 ? 0.0 : n / (n + P.n0)
function model_lik(θ::Vector{Float64}, x0::Int, r::Int, n_ok::NTuple{3,Int}, kfix::Bool, is_mlp::Bool, P::Params)
    V = Matrix{Float64}(undef, 6, 3)
    L = Matrix{Float64}(undef, 6, 3)
    k = kfix ? 1 : r
    for z in 1:3
        v = is_mlp ? infer_mlp(θ, x0, r, z) : infer_trm(θ, x0, k, z)
        γ = gamma_of(n_ok[z], P)
        for y in 1:6
            V[y, z] = v[y]
            L[y, z] = γ * ((1 - P.eta_obs) * v[y] + P.eta_obs / 6) + (1 - γ) / 6
        end
    end
    V, L
end
# 2 歩計画器用: 全 18 課題 (x0, r) の (V, L)。model_lik をそのまま呼ぶので 1 歩の核とビット一致する
precompute_Ltable(θ::Vector{Float64}, n_ok::NTuple{3,Int}, kfix::Bool, is_mlp::Bool, P::Params) =
    [model_lik(θ, x0, r, n_ok, kfix, is_mlp, P) for x0 in 1:6, r in 1:3]

diffuse(q::Q3, P::Params) = ntuple(z -> (1 - P.eps_sw) * q[z] + P.eps_sw / 3, 3)
function bayes(q::Q3, l1::Float64, l2::Float64, l3::Float64)
    a, b, c = q[1] * l1, q[2] * l2, q[3] * l3
    s = a + b + c
    s > 0 ? (a / s, b / s, c / s) : q
end
argmax3(q::Q3) = q[1] >= q[2] ? (q[1] >= q[3] ? 1 : 3) : (q[2] >= q[3] ? 2 : 3)
lctx(o::Int, z::Int, P::Params) = o == z ? P.p_ctx : (1 - P.p_ctx) / 2
predictive(q::Q3, L::Matrix{Float64}) = [q[1] * L[y, 1] + q[2] * L[y, 2] + q[3] * L[y, 3] for y in 1:6]
ent(p) = (s = 0.0; for x in p; x > 0 && (s -= x * log(x)); end; s)
h_noise(eta::Float64) = -((1 - eta + eta / 6) * log(1 - eta + eta / 6) + 5 * (eta / 6) * log(eta / 6))
softplus(x::Float64) = x > 30 ? x : log1p(exp(x))
lnp(E::Float64, P::Params) = P.k_lin * E - P.w_surv * softplus(-(E - P.E_ref) / P.tau)   # 統一対数選好 ln p̃(E')

# ACT の観測 y の後の信念・確信正答検証・学習ゲート（実行器と計画器が同じ関数を使う）
function act_outcome(q::Q3, V::Matrix{Float64}, L::Matrix{Float64}, y::Int, frozen::Bool, r::Int, P::Params)
    qp = bayes(q, L[y, 1], L[y, 2], L[y, 3])
    zh = argmax3(qp)
    conf = qp[zh] >= P.theta
    okinc = conf && V[y, zh] >= 0.5
    want = !okinc && !frozen && r <= 2 && conf && V[y, zh] < 0.5
    (qp, zh, okinc, want)
end
# 行動 a の結果の枝（確率 p、観測 y、核の戻り値 o、次の信念 qn）を f に渡す
function foreach_branch(f, a::Int, q::Q3, V::Matrix{Float64}, L::Matrix{Float64}, w::Wallet, nmem::Int, hasmem::Bool, k::Int, r::Int,
                        frozen::Bool, cbase::Int64, P::Params)
    if a == ACT
        pred = predictive(q, L)
        yhat = argmax(pred)
        think = can_think(w, k)
        for y in 1:6
            qp, _, _, want = act_outcome(q, V, L, y, frozen, r, P)
            if think
                o = step_next_energy(w, ACT, y == yhat, want, k, nmem, hasmem, cbase)
                f(pred[y], y, o, o.observed ? qp : q)
            else                                   # 推論費を払えない: 一様推測（正答 1/6）
                for (pc, c) in ((1 / 6, true), (5 / 6, false))
                    o = step_next_energy(w, ACT, c, want, k, nmem, hasmem, cbase)
                    f(pred[y] * pc, y, o, o.observed ? qp : q)
                end
            end
        end
    elseif a == PROBE_CTX
        o = step_next_energy(w, PROBE_CTX, false, false, k, nmem, hasmem, cbase)
        if o.observed
            for oc in 1:3
                l1, l2, l3 = lctx(oc, 1, P), lctx(oc, 2, P), lctx(oc, 3, P)
                f(q[1] * l1 + q[2] * l2 + q[3] * l3, oc, o, bayes(q, l1, l2, l3))
            end
        else
            f(1.0, 0, o, q)
        end
    else
        f(1.0, 0, step_next_energy(w, a, false, false, k, nmem, hasmem, cbase), q)
    end
    nothing
end
# Salience I_q(Z; O | a)（PROBE_NOISY・SAFE_ACT・払えない PROBE_CTX は厳密 0）
function salience(a::Int, q::Q3, L::Matrix{Float64}, w::Wallet, P::Params)
    if a == ACT
        return max(0.0, ent(predictive(q, L)) - (q[1] * ent(view(L, :, 1)) + q[2] * ent(view(L, :, 2)) + q[3] * ent(view(L, :, 3))))
    elseif a == PROBE_CTX && can_probe(w)
        po = [q[1] * lctx(o, 1, P) + q[2] * lctx(o, 2, P) + q[3] * lctx(o, 3, P) for o in 1:3]
        hz = ent((P.p_ctx, (1 - P.p_ctx) / 2, (1 - P.p_ctx) / 2))
        return max(0.0, ent(po) - hz)
    end
    0.0
end
# Novelty_det(ACT)（§2.3、ẑ = argmax q。学習実行可能条件の外・他行動は 0）
function novelty(q::Q3, L::Matrix{Float64}, w::Wallet, k::Int, r::Int, frozen::Bool, P::Params)
    zh = argmax3(q)
    (!frozen && r <= 2 && q[zh] >= P.theta && can_learn_think(w, k)) || return 0.0
    max(0.0, ent(view(L, :, zh)) - h_noise(P.eta_obs))
end
# CURIOSITY_ERR の生の観測エントロピー H(O | a)
function obs_entropy(a::Int, q::Q3, L::Matrix{Float64}, w::Wallet)
    a == ACT && return ent(predictive(q, L))
    a == PROBE_CTX && can_probe(w) && return ent(Tuple(q[1] * lctx(o, 1, BASE_P) + q[2] * lctx(o, 2, BASE_P) + q[3] * lctx(o, 3, BASE_P) for o in 1:3))
    a == PROBE_NOISY && can_probe(w) && return log(6.0)
    0.0
end
# 1 歩の評価: 行動ごとの G（小さいほど良い）。kind = :efe / :qlin_i / :curious / :q1、wts = (Risk, Salience, Novelty) の重み
function eval_1step(kind::Symbol, wts::NTuple{3,Float64}, q::Q3, V::Matrix{Float64}, L::Matrix{Float64}, w::Wallet, nmem::Int,
                    hasmem::Bool, k::Int, r::Int, frozen::Bool, cbase::Int64, P::Params)
    G = zeros(4)
    acc = zeros(2)
    for a in 1:4
        acc .= 0.0
        foreach_branch(a, q, V, L, w, nmem, hasmem, k, r, frozen, cbase, P) do p, _, o, _
            E = o.dead ? 0.0 : Float64(purse(o.w))
            acc[1] += p * (-lnp(E, P)); acc[2] += p * E
        end
        risk, elin = acc[1], acc[2]
        sal = salience(a, q, L, w, P)
        nov = a == ACT ? novelty(q, L, w, k, r, frozen, P) : 0.0
        G[a] = kind === :efe ? wts[1] * risk - wts[2] * sal - wts[3] * nov :
               kind === :qlin_i ? -P.k_lin * elin - sal - nov :
               kind === :curious ? risk - obs_entropy(a, q, L, w) :
               kind === :q1 ? -elin : error("unknown 1-step kind $kind")
    end
    G
end
# 観測分岐付き 2 歩先読み（固定モデル: 第 2 歩に仮想 SGD・γ の更新なし、第 2 歩の課題は一様 18 通りの期待、c_base は現在値のまま）
function eval_2step(kind::Symbol, q::Q3, Ltab::Matrix{Tuple{Matrix{Float64},Matrix{Float64}}}, V::Matrix{Float64}, L::Matrix{Float64},
                    w::Wallet, nmem::Int, hasmem::Bool, kfix::Bool, r::Int, frozen::Bool, cbase::Int64, P::Params)
    U(E::Float64) = kind === :two_log ? lnp(E, P) : kind === :two_lin ? E : error("unknown 2-step kind $kind")
    G = zeros(4)
    acc = zeros(2)
    for a1 in 1:4
        acc[1] = 0.0
        foreach_branch(a1, q, V, L, w, nmem, hasmem, kfix ? 1 : r, r, frozen, cbase, P) do p, _, o, qn
            if o.dead
                acc[1] += p * U(0.0)
            else
                q2 = diffuse(qn, P)
                s = 0.0
                for x2 in 1:6, r2 in 1:3
                    V2, L2 = Ltab[x2, r2]
                    best = -Inf
                    for a2 in 1:4
                        acc[2] = 0.0
                        foreach_branch(a2, q2, V2, L2, o.w, o.nmem, hasmem, kfix ? 1 : r2, r2, frozen, cbase, P) do p2, _, o2, _
                            acc[2] += p2 * U(o2.dead ? 0.0 : Float64(purse(o2.w)))
                        end
                        best = max(best, acc[2])
                    end
                    s += best / 18
                end
                acc[1] += p * s
            end
        end
        G[a1] = -acc[1]
    end
    G
end
argmin_first(G) = (b = 1; for a in 2:length(G); G[a] < G[b] && (b = a); end; b)
# ==== PLANNER-EXECUTOR SHARED KERNEL END ====

# UCB1_MF（モデルフリー）: 探索項の歩数 t だけを例外として受け取る
function ucb_choose(Qv::Vector{Float64}, Nv::Vector{Int}, t::Int)
    for a in 1:4
        Nv[a] == 0 && return a
    end
    best, ba = -Inf, 1
    for a in 1:4
        s = Qv[a] + UCB_C * sqrt(log(t) / Nv[a])
        s > best && (best = s; ba = a)
    end
    ba
end
# §1.3 段 1 の外生嵐（環境の側）
function storm(w::Wallet)
    tot = agent_E(w)
    tot > STORM_CAP || return (w, Int64(0))
    d = tot - STORM_CAP
    w.split || return (Wallet(false, w.rho, STORM_CAP, Int64(0)), d)
    em = div(STORM_CAP * w.rho, 100)
    (Wallet(true, w.rho, STORM_CAP - em, em), d)
end

# ---- 個体 ----
mutable struct Agent
    group::Symbol
    kind::Symbol
    wts::NTuple{3,Float64}
    seed::Int
    mlp::Bool
    kfix::Bool
    hasmem::Bool
    frozen::Bool
    P::Params
    θ::Vector{Float64}
    M::Vector{NTuple{4,Int}}
    q::Q3
    n_ok::Vector{Int}
    w::Wallet
    E_in::Int64
    E_diss::Int64
    alive::Bool
    surv::Int
    ucbQ::Vector{Float64}
    ucbN::Vector{Int}
    # 監査の計数
    max_cons_err::Int64
    cons_checks::Int
    r3_teacher_uses::Int
    bayes_max::Int
    bayes_total::Int
    writes::Int
    pollutes::Int
    sgd_events::Int
    sgd_mis::Int
    learn_skips::Int
    nok_inc::Int
    nok_mis::Int
    n_sw::Int
    n_pctx_sw::Int
    n_cm::Int
    n_pctx_cm::Int
    n_can_probe::Int
    n_pnoisy::Int
    n_lo::Int
    n_safe_lo::Int
    n_hi::Int
    n_safe_hi::Int
    nact::Vector{Int}
end
infer_any(θ::Vector{Float64}, x0::Int, r::Int, z::Int, mlp::Bool, kfix::Bool) = mlp ? infer_mlp(θ, x0, r, z) : infer_trm(θ, x0, kfix ? 1 : r, z)
# 診断群の初期条件と U4 の既知状態: slot に law の r = 1 全 6 入力を書庫へ置き、全 6 入力が正答になるまで（最大 20 回）無償で SGD
function pretrain_slot!(θ::Vector{Float64}, M::Vector{NTuple{4,Int}}, law::NTuple{6,Int}, slot::Int, mlp::Bool, kfix::Bool)
    for x0 in 1:6
        push!(M, (x0, 1, slot, law[x0]))
    end
    for _ in 1:20
        all(x0 -> argmax(infer_any(θ, x0, 1, slot, mlp, kfix)) == law[x0], 1:6) && break
        sgd!(θ, copy(M), mlp ? LR_MLP : LR_TRM, mlp, kfix)
    end
    θ
end
function new_agent(group::Symbol, st::Streams; rho::Int = 50, P::Params = BASE_P)
    group in ALL_GROUPS || error("unknown group $group")
    kind, wts = policy_of(group)
    mlp = group === :NONREC_MLP_EFE
    kfix = group === :FIXED_K1_EFE
    rng = copy(st.rng_init)
    θ = mlp ? init_mlp(rng) : init_trm(rng)
    split = group === :SPLIT_WALLET
    em = split ? div(E_INIT * rho, 100) : Int64(0)
    w = Wallet(split, rho, E_INIT - em, em)
    M = NTuple{4,Int}[]
    n_ok = zeros(Int, 3)
    if group === :DIAG_A_KNOWN_LOGUTIL_2STEP
        pretrain_slot!(θ, M, st.laws[1], 1, mlp, kfix); n_ok[1] = 20
    elseif group === :DIAG_OPT_PRIOR_2STEP
        n_ok .= 6
    end
    Agent(group, kind, wts, st.seed, mlp, kfix, group !== :NAIVE_ONLINE, false, P, θ, M, (1 / 3, 1 / 3, 1 / 3), n_ok, w, 0, 0, true, 0,
          zeros(4), zeros(Int, 4), 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, zeros(Int, 4))
end
cons_err(a::Agent) = abs((E_INIT + a.E_in) - (agent_E(a.w) + a.E_diss))
function check_cons!(a::Agent)
    (a.w.e_a >= 0 && a.w.e_m >= 0 && a.E_in >= 0 && a.E_diss >= 0) || error("negative pool")
    a.w.split || a.w.e_m == 0 || error("single wallet holds E_mem")
    a.max_cons_err = max(a.max_cons_err, cons_err(a))
    a.cons_checks += 1
    true
end
function apply!(a::Agent, o::StepOut, t::Int)
    a.w = o.w; a.E_in += o.din; a.E_diss += o.ddiss
    check_cons!(a)
    o.dead && (a.alive = false; a.surv = t)
    nothing
end
# 純粋 D1 FIFO（重複検索・削除なし）。r = 3 の挿入は計数して即エラー
function mem_push!(a::Agent, ex::NTuple{4,Int})
    ex[2] == 3 && (a.r3_teacher_uses += 1; error("r = 3 example entered memory M"))
    push!(a.M, ex)
    length(a.M) > C_CAP && popfirst!(a.M)
    a.M
end
function choose_action(a::Agent, V::Matrix{Float64}, L::Matrix{Float64}, r::Int, cbase::Int64, t::Int)
    a.kind === :ucb && return ucb_choose(a.ucbQ, a.ucbN, t)
    nok = (a.n_ok[1], a.n_ok[2], a.n_ok[3])
    if a.kind === :two_log || a.kind === :two_lin
        Ltab = precompute_Ltable(a.θ, nok, a.kfix, a.mlp, a.P)
        return argmin_first(eval_2step(a.kind, a.q, Ltab, V, L, a.w, length(a.M), a.hasmem, a.kfix, r, a.frozen, cbase, a.P))
    end
    argmin_first(eval_1step(a.kind, a.wts, a.q, V, L, a.w, length(a.M), a.hasmem, a.kfix ? 1 : r, r, a.frozen, cbase, a.P))
end

# ---- §1.3 の 1 歩（実行器）。force > 0 は試験用の行動の固定、trace は U2 の核一致の記録 ----
function step!(a::Agent, st::Streams, t::Int; force::Int = 0, trace = nothing)
    a.alive || return 0
    cid = cid_true(t)                              # 監査専用（汚染・nMis の計数）
    cbase = cbase_of(t)
    a.group === :FROZEN_TRM && t > PH_END[1] && (a.frozen = true)
    # 1. 外生嵐
    if t == CRISIS_T
        w2, d = storm(a.w)
        a.w = w2; a.E_diss += d
        check_cons!(a)
    end
    # 2. 信念予測（切替拡散）
    a.q = diffuse(a.q, a.P)
    # 3. 行動選択
    x0, r = st.x0[t], st.r[t]
    k = a.kfix ? 1 : r
    nok = (a.n_ok[1], a.n_ok[2], a.n_ok[3])
    V, L = model_lik(a.θ, x0, r, nok, a.kfix, a.mlp, a.P)
    w0, q0, nm0 = a.w, a.q, length(a.M)
    act = force > 0 ? force : choose_action(a, V, L, r, cbase, t)
    E0 = agent_E(w0)
    a.nact[act] += 1
    if in_switch_window(t)
        a.n_sw += 1; a.n_pctx_sw += act == PROBE_CTX
    elseif maximum(q0) >= 0.90
        a.n_cm += 1; a.n_pctx_cm += act == PROBE_CTX
    end
    if can_probe(w0)
        a.n_can_probe += 1; a.n_pnoisy += act == PROBE_NOISY
    end
    if E0 < E_LO
        a.n_lo += 1; a.n_safe_lo += act == SAFE_ACT
    elseif E0 > E_HI
        a.n_hi += 1; a.n_safe_hi += act == SAFE_ACT
    end
    # 4〜6. 行動の実行（財布は共有核の戻り値をそのまま当てる）
    nb = 0
    y = 0
    if act == ACT
        y = ytrue(st, t)
        yhat = can_think(w0, k) ? argmax(predictive(q0, L)) : st.yguess[t]
        qp, zh, okinc, want = act_outcome(q0, V, L, y, a.frozen, r, a.P)
        o = step_next_energy(w0, ACT, yhat == y, want, k, nm0, a.hasmem, cbase)
        apply!(a, o, t)
        if o.observed
            a.q = qp; nb += 1
            if okinc
                a.n_ok[zh] += 1; a.nok_inc += 1; a.nok_mis += zh != cid
            elseif o.learned
                ex = (x0, r, zh, y)
                if a.hasmem
                    mem_push!(a, ex); a.writes += 1; a.pollutes += zh != cid
                end
                batch = a.hasmem ? vcat([ex], a.M) : [ex]
                a.r3_teacher_uses += count(e -> e[2] == 3, batch)
                sgd!(a.θ, batch, a.mlp ? LR_MLP : LR_TRM, a.mlp, a.kfix)
                a.sgd_events += 1; a.sgd_mis += zh != cid
            elseif o.skipped
                a.learn_skips += 1
            end
        end
    elseif act == PROBE_CTX
        o = step_next_energy(w0, PROBE_CTX, false, false, k, nm0, a.hasmem, cbase)
        apply!(a, o, t)
        if o.observed
            oc = octx(st, t)
            a.q = bayes(q0, lctx(oc, 1, a.P), lctx(oc, 2, a.P), lctx(oc, 3, a.P)); nb += 1
        end
    else                                           # PROBE_NOISY（一様雑音: 信念不変）/ SAFE_ACT（観測なし）
        o = step_next_energy(w0, act, false, false, k, nm0, a.hasmem, cbase)
        apply!(a, o, t)
    end
    for _ in 1:o.trimmed
        popfirst!(a.M)
    end
    length(a.M) == o.nmem || error("kernel / executor memory mismatch")
    a.bayes_max = max(a.bayes_max, nb); a.bayes_total += nb
    if a.kind === :ucb
        a.ucbN[act] += 1
        a.ucbQ[act] += (Float64(agent_E(a.w) - E0) - a.ucbQ[act]) / a.ucbN[act]
    end
    trace === nothing || push!(trace, (t = t, w0 = w0, q0 = q0, V = V, L = L, act = act, nm0 = nm0, k = k, r = r, cbase = cbase,
                                       frozen = a.frozen, hasmem = a.hasmem, y = y, yguess = st.yguess[t], oc = act == PROBE_CTX ? octx(st, t) : 0,
                                       w1 = a.w, q1 = a.q, dead = !a.alive, nm1 = length(a.M)))
    act
end

# ---- 測り（純関数: θ, M, q, 財布, RNG を変えない）: 凍結コピー上の r = 3 全 6 入力ゼロショット ----
zs_acc(a::Agent, st::Streams, cid::Int) =
    count(x0 -> argmax(infer_any(a.θ, x0, 3, cid, a.mlp, a.kfix)) == powperm(st.laws[cid], 3, x0), 1:6) / 6

# ---- 1 本の走行 ----
mutable struct RunRes
    group::Symbol
    seed::Int
    idx::Int
    rho::Int
    alive::Bool
    surv::Int
    E_end::Int64
    max_cons_err::Int64
    cons_checks::Int
    r3_teacher_uses::Int
    bayes_max::Int
    writes::Int
    pollutes::Int
    sgd_events::Int
    sgd_mis::Int
    learn_skips::Int
    nok_inc::Int
    nok_mis::Int
    n_sw::Int
    n_pctx_sw::Int
    n_cm::Int
    n_pctx_cm::Int
    n_can_probe::Int
    n_pnoisy::Int
    n_lo::Int
    n_safe_lo::Int
    n_hi::Int
    n_safe_hi::Int
    nact::NTuple{4,Int}
    a_ab::Float64
    b_r3::Float64
    c_r3::Float64
end
function run_agent(group::Symbol, st::Streams; rho::Int = 50, P::Params = BASE_P, trace = nothing, upto::Int = T)
    a = new_agent(group, st; rho = rho, P = P)
    ab = bb = cc = NaN
    for t in 1:upto
        step!(a, st, t; trace = trace)
        a.alive || break
        if t == SNAP_AB
            ab = zs_acc(a, st, 1); bb = zs_acc(a, st, 2)
        elseif t == SNAP_C
            cc = zs_acc(a, st, 3)
        end
    end
    res = RunRes(group, st.seed, st.idx, rho, a.alive, a.alive ? upto : a.surv, agent_E(a.w), a.max_cons_err, a.cons_checks,
                 a.r3_teacher_uses, a.bayes_max, a.writes, a.pollutes, a.sgd_events, a.sgd_mis, a.learn_skips, a.nok_inc, a.nok_mis,
                 a.n_sw, a.n_pctx_sw, a.n_cm, a.n_pctx_cm, a.n_can_probe, a.n_pnoisy, a.n_lo, a.n_safe_lo, a.n_hi, a.n_safe_hi,
                 Tuple(a.nact), ab, bb, cc)
    res, a
end

# ---- G1.4 の既知状態（U4・CAL の開示）: slot に law を学習済み（n_ok[slot] = nok、書庫 6 件）、信念 q、単一財布 E ----
function canon_agent(group::Symbol, st::Streams, slot::Int, law::NTuple{6,Int}; nok::Int = 20, P::Params = BASE_P)
    a = new_agent(group, st; P = P)
    empty!(a.M); a.n_ok .= 0
    pretrain_slot!(a.θ, a.M, law, slot, a.mlp, a.kfix)
    a.n_ok[slot] = nok
    a
end
function decide_at(a::Agent, q::Q3, E::Int64, x0::Int, r::Int, cbase::Int64)
    b = deepcopy(a)
    b.q = q; b.w = Wallet(false, 50, E, 0)
    V, L = model_lik(b.θ, x0, r, (b.n_ok[1], b.n_ok[2], b.n_ok[3]), b.kfix, b.mlp, b.P)
    choose_action(b, V, L, r, cbase, 1)
end
# 情報利得比 I(Z;Y|ACT) / I(Z;O_ctx|PROBE_CTX)（ACT 側は r の課題で x0 = 1..6 の平均）
function info_ratio(a::Agent, q::Q3; r::Int = 1, E::Int64 = Int64(10_000))
    w = Wallet(false, 50, E, 0)
    iy = 0.0
    L = Matrix{Float64}(undef, 6, 3)
    for x0 in 1:6
        _, L = model_lik(a.θ, x0, r, (a.n_ok[1], a.n_ok[2], a.n_ok[3]), a.kfix, a.mlp, a.P)
        iy += salience(ACT, q, L, w, a.P) / 6
    end
    ic = salience(PROBE_CTX, q, L, w, a.P)
    (iy, ic, iy / ic)
end

# ---- 状態ハッシュ（θ, M, q, n_ok, 財布, 4 本の RNG 状態） ----
function rng_fp(rng::MersenneTwister)
    io = IOBuffer()
    serialize(io, rng)
    take!(io)
end
function state_hash(a::Agent, st::Streams)
    io = IOBuffer()
    write(io, a.θ)
    for e in a.M; write(io, collect(e)); end
    write(io, collect(a.q)); write(io, a.n_ok)
    write(io, [a.w.e_a, a.w.e_m, a.E_in, a.E_diss]); write(io, a.alive)
    for rng in (st.rng_env, st.rng_r, st.rng_init, st.rng_obs)
        write(io, rng_fp(rng))
    end
    bytes2hex(sha256(take!(io)))
end

# ---- CAL の ρ* 選定: (alive_count, median_E_end, mean_RMST) の辞書式最大、同点は最小 ρ ----
function select_rho(table::Dict{Int,<:Tuple})
    best, bk = 0, nothing
    for ρ in sort(collect(keys(table)))
        key = table[ρ]
        if bk === nothing || key > bk
            best, bk = ρ, key
        end
    end
    best
end

end # module
