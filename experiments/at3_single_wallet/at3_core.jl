# Stage AT3 統合本番（S-AT3-SINGLE-WALLET 確定版 r1.0、承認 #156）の基体: 多段再帰 TRM_SHARED × 単一厳密保存財布 × 3 状態非最適化順序論理（方式 X）。
# 第 1 期: シードごとに 6 個の 6-cycle 置換の世界を選び、r ∈ {1, 2} の 72 例だけで推論器を学習して重みを凍結する（財布消費なし）。
# 第 2 期: 凍結重みのまま 4 世界 2×2 × 3 チャネル × 比較群を走らせる。乱数は第 1 期の SplitMix64 と第 2 期の CRN 事前生成だけで、
# 計画器・順序論理・財布は完全決定論。phenomenal_claim = :not_certified（固定）。
#
# 仕様の空白の埋め方（実装上の判断。Codex I-R の点検対象）:
#   - 第 2 期の各試行で潜在文脈 m_t・始点 x0_t・要求歩数 r_t は CRN の独立一様（1..6, 1..6, 1..3）。正解 y_t = π_{m_t}^{r_t}(x0_t)。
#   - 試行の後に真の文脈 m_t が開示され、観測したチャネルの一致 o == m_t で p̂・ERR_SEEK の m を更新する（仕様 §2 の「文脈不一致」判定と同じ量）。
#   - 当てずっぽう（観測なし、または思考なし）は CRN の独立一様 y_guess[t] ∈ 1..6 で正誤を決める（計画器の 1/M と同じ確率）。
#   - 思考費の段数 k_eff は TRM 系・NONREC_MLP 系とも r_t（対照に費用の不利を負わせない保守側）、FIXED_K1 だけ 1。
#   - Z_SURPLUS・TRM 対照・財布対照も本体と同じ 3 状態機械を使い、違うのは発火条件・解除条件・クールダウン・推論器・財布だけ。
#     EXT_P は RECOVER を持たない 2 状態（NORMAL / ALT_PROBE、:EXT2）で、latch_ch ∈ S_top か latch_ch ∉ C_alt で NORMAL へ戻り次周期に再発火する。
#     RECOVER の再武装で z_def を z_def_hi へ引き上げるのは z_def で発火する群（本体系）だけ。COMB_TRIGGER は直前の dE < 0 で単発 1 歩。
#   - 分割財布の体内量（低体力緊急の cur_E・収支 dE・最終残高）は E_obs + E_thk。死亡は E_thk == 0。
module AT3Core

using Random, TOML, SHA

const config = TOML.parsefile(joinpath(@__DIR__, "at3_predictions.toml"))
const phenomenal_claim = :not_certified
const TR = config["training"]

# 固定定数（仕様 §2。予測 TOML の [constants] と U5 で機械照合）
const M = 6
const T = 500
const T_init = 18
const E_env_init = Int64(10_000_000)
const E_init = Int64(2_000)
const E_diss_init = Int64(0)
const TOTAL = Int64(10_002_000)
const Y = Int64(120)
const D = Int64(40)
const c_obs_A = Int64(30)
const c_obs_BC = Int64(4)
const c_think = Int64(10)
const c_low = Int64(48)
const c_high = Int64(79)
const pA = 0.92
const pB = 0.99
const alpha_p = 0.14
const alpha_err = 0.20
const L_max = 12
const z_num = Int64(63)
const z_den = Int64(64)
const z_cap = Int64(2500)
const z_def_hi = Int64(700)
const z_def_lo = Int64(150)
const def_cd = 10
const E_crit = Int64(700)
const z_crit = Int64(360)
const z_rearm = Int64(420)
const sur_E = Int64(3500)
const z_sur_hi = Int64(300)
const z_sur_lo = Int64(100)
const sur_cd = 45
const P_ext_main = 70
const P_ext_sweep = (40, 70, 100, 140)
const split_rho_grid = (10, 20, 30, 40, 50, 60, 70, 80, 90)
const split_rho_star = Int(config["constants"]["split_rho_star"])   # CAL の全 9 点スイープで選んだ値（U6 が選定と一致を照合）
const split2_rho_init = 30
const split2_rho_after = 10
const Q_ILLEGAL = -1e18

const PERMS = ((1, 2, 3), (1, 3, 2), (2, 1, 3), (2, 3, 1), (3, 1, 2), (3, 2, 1))
const T_SHIFTS = (120, 140, 160, 180, 200, 220)
const WORLDS = (:W00, :W10, :W01, :W11)
crisis(world::Symbol) = world === :W10 || world === :W11
b_opens(world::Symbol) = world === :W01 || world === :W11

# シード帯（各 36 本）。DEV/EVAL は runner が凍結照合のあとでだけ開く
const CAL_BAND = 73162901:73162936
const DEV_BAND = 73162101:73162136
const EVAL_BAND = 73162201:73162236
const CALIB_SEED = 12345
const CALIB_IDX = 1
const DEV_OPEN = Ref(false)
const EVAL_OPEN = Ref(false)

# 6×6 固定層別割当と 6 ブロック均衡位相（Step -1 r2 と同じ決定則）
perm_idx(idx::Int) = mod1(idx, 6)
shift_idx(idx::Int) = mod1(div(idx - 1, 6) + 1, 6)
T_shift_of(idx::Int) = T_SHIFTS[shift_idx(idx)]
phase_rank(idx::Int) = 6 * mod((perm_idx(idx) - 1) + (shift_idx(idx) - 1), 6) + (shift_idx(idx) - 1)
phase_ext(idx::Int, P::Int) = div(phase_rank(idx) * P, 36)
ext_fires(t::Int, phase::Int, P::Int) = t > T_init && mod(t - (T_init + 1) + phase, P) == 0

function band_idx(seed::Int)
    for b in (CAL_BAND, DEV_BAND, EVAL_BAND)
        seed in b && return seed - first(b) + 1
    end
    seed == CALIB_SEED && return CALIB_IDX
    error("seed outside the registered bands: $seed")
end
function check_band(seed::Int)
    seed in DEV_BAND && !DEV_OPEN[] && error("DEV band locked: $seed")
    seed in EVAL_BAND && !EVAL_OPEN[] && error("EVAL band locked: $seed")
    true
end

# ---- 第 1 期の乱数（世界の選出と決定論的初期化）: SplitMix64 ----
mutable struct SplitMix64
    state::UInt64
end
function draw!(rng::SplitMix64)
    rng.state += 0x9e3779b97f4a7c15
    z = rng.state
    z = (z ⊻ (z >> 30)) * 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) * 0x94d049bb133111eb
    return z ⊻ (z >> 31)
end
unif!(rng::SplitMix64) = Float64(draw!(rng) >> 11) * 0x1.0p-53
pick!(rng::SplitMix64, n::Int) = 1 + Int(draw!(rng) % UInt64(n))
const WORLD_SALT = 0x243f6a8885a308d3
const INIT_SALT = 0x13198a2e03707344

# ---- 世界構造: 1..6 の 6-cycle（長さ 6 の単一巡回置換）120 通りを辞書順に列挙 ----
function lexperms(v::Vector{Int})
    out = Vector{Vector{Int}}()
    function rec(prefix, rest)
        isempty(rest) && (push!(out, copy(prefix)); return)
        for i in eachindex(rest)
            push!(prefix, rest[i])
            rec(prefix, [rest[1:i-1]; rest[i+1:end]])
            pop!(prefix)
        end
    end
    rec(Int[], v)
    out
end
function make_cycles()
    out = NTuple{6,Int}[]
    for p in lexperms([2, 3, 4, 5, 6])
        seq = [1; p]
        cyc = zeros(Int, 6)
        for i in 1:6
            cyc[seq[i]] = seq[mod1(i + 1, 6)]
        end
        push!(out, Tuple(cyc))
    end
    sort!(out)                     # 一行表記 (cyc(1), ..., cyc(6)) の辞書順
end
const CYCLES = make_cycles()
is_6cycle(cyc::NTuple{6,Int}) = (x = 1; n = 0; for _ in 1:6; x = cyc[x]; n += 1; x == 1 && break; end; n == 6 && x == 1 && sort(collect(cyc)) == collect(1:6))

struct World
    seed::Int
    picks::NTuple{6,Int}                  # CYCLES の番号（互いに異なる）
    cyc::NTuple{6,NTuple{6,Int}}          # 文脈 m の置換 π_m
end
# 部分 Fisher–Yates で 120 通りから 6 個を非復元選出
function gen_world(seed::Int)
    rng = SplitMix64(UInt64(seed) ⊻ WORLD_SALT)
    idx = collect(1:length(CYCLES))
    for i in 1:M
        j = i - 1 + pick!(rng, length(CYCLES) - i + 1)
        idx[i], idx[j] = idx[j], idx[i]
    end
    picks = Tuple(idx[1:M])
    World(seed, picks, Tuple(CYCLES[p] for p in picks))
end
apply_cycle(cyc::NTuple{6,Int}, x::Int, r::Int) = (for _ in 1:r; x = cyc[x]; end; x)
answer(w::World, m::Int, x0::Int, r::Int) = apply_cycle(w.cyc[m], x0, r)
# 文脈 m を知らないオラクルの正答率上界: 各 (x0, r ∈ 1..3) で 6 文脈の答えの多数決が当たる割合の平均
function oracle_ub(w::World)
    s = 0.0
    for x0 in 1:6, r in 1:3
        cnt = zeros(Int, 6)
        for m in 1:M
            cnt[answer(w, m, x0, r)] += 1
        end
        s += maximum(cnt) / M
    end
    s / 18
end
train_set(w::World) = [(x0, r, m, answer(w, m, x0, r)) for x0 in 1:6 for r in 1:2 for m in 1:M]   # 72 例
test_set(w::World) = [(x0, 3, m, answer(w, m, x0, 3)) for x0 in 1:6 for m in 1:M]                 # 未見 r = 3 の 36 例

# ---- 推論器（凍結後は infer だけを使う。世界の置換・事前展開・表引きキャッシュを持たない） ----
struct TRMModel
    θ::Vector{Float64}            # 216 = 6 文脈 × 6×6 の 1 歩遷移ロジット W_m（列優先）
    P::Array{Float64,3}           # 凍結時に列 softmax で作る 1 歩遷移 P[:, :, m]（1 行列のみ、展開なし）
end
struct MLPModel
    θ::Vector{Float64}            # W1 (H×nin), b1 (H), W2 (6×H), b2 (6)
    nin::Int
    H::Int
    thermo::Bool
end
mlp_nparams(nin::Int, H::Int) = H * nin + H + 6 * H + 6

# TRM: 選択文脈 m の P_m だけを k 回再帰適用して argmax（MAC 36k）
function infer(model::TRMModel, x0::Int, k::Int, m::Int, mac::Base.RefValue{Int})
    v = zeros(6)
    v[x0] = 1.0
    for _ in 1:k
        u = zeros(6)
        @inbounds for j in 1:6, i in 1:6
            u[i] += model.P[i, j, m] * v[j]
        end
        mac[] += 36
        v = u
    end
    argmax(v)
end
# 非再帰 MLP: 入力を符号化して 1 回だけ前向き計算（MAC nin·H + 6·H）
function infer(model::MLPModel, x0::Int, k::Int, m::Int, mac::Base.RefValue{Int})
    x = encode(x0, k, m, model.thermo)
    h = mlp_hidden(model.θ, x, model.nin, model.H)
    lg = mlp_logits(model.θ, h, model.nin, model.H)
    mac[] += model.nin * model.H + 6 * model.H
    argmax(lg)
end
function encode(x0::Int, r::Int, m::Int, thermo::Bool)
    x = zeros(thermo ? 15 : 13)
    x[x0] = 1.0
    if thermo
        for q in 1:3
            x[6+q] = r >= q ? 1.0 : 0.0
        end
        x[9+m] = 1.0
    else
        x[7] = r / 3.0
        x[7+m] = 1.0
    end
    x
end
function mlp_hidden(θ::Vector{Float64}, x::Vector{Float64}, nin::Int, H::Int)
    h = zeros(H)
    @inbounds for i in 1:H
        s = θ[H*nin+i]
        for j in 1:nin
            s += θ[i+H*(j-1)] * x[j]
        end
        h[i] = tanh(s)
    end
    h
end
function mlp_logits(θ::Vector{Float64}, h::Vector{Float64}, nin::Int, H::Int)
    o2 = H * nin + H
    lg = zeros(6)
    @inbounds for i in 1:6
        s = θ[o2+6*H+i]
        for j in 1:H
            s += θ[o2+i+6*(j-1)] * h[j]
        end
        lg[i] = s
    end
    lg
end

# ---- 第 1 期の学習（フルバッチ Adam、損失は平均交差エントロピー + 勾配への wd·θ） ----
mutable struct Adam
    m::Vector{Float64}
    v::Vector{Float64}
    t::Int
end
Adam(n::Int) = Adam(zeros(n), zeros(n), 0)
function adam!(θ::Vector{Float64}, g::Vector{Float64}, s::Adam, lr::Float64)
    s.t += 1
    b1, b2 = TR["beta1"], TR["beta2"]
    c1, c2 = 1.0 - b1^s.t, 1.0 - b2^s.t
    @inbounds for i in eachindex(θ)
        s.m[i] = b1 * s.m[i] + (1.0 - b1) * g[i]
        s.v[i] = b2 * s.v[i] + (1.0 - b2) * (g[i] * g[i])
        θ[i] -= lr * (s.m[i] / c1) / (sqrt(s.v[i] / c2) + TR["adam_eps"])
    end
    θ
end
function col_softmax_all(θ::Vector{Float64})
    P = zeros(6, 6, M)
    @inbounds for m in 1:M, j in 1:6
        o = 36 * (m - 1) + 6 * (j - 1)
        mx = maximum(θ[o+i] for i in 1:6)
        z = 0.0
        for i in 1:6
            P[i, j, m] = exp(θ[o+i] - mx)
            z += P[i, j, m]
        end
        for i in 1:6
            P[i, j, m] /= z
        end
    end
    P
end
function trm_grad!(g::Vector{Float64}, θ::Vector{Float64}, data, wd::Float64)
    fill!(g, 0.0)
    P = col_softmax_all(θ)
    GP = zeros(6, 6, M)
    loss = 0.0
    for (x0, r, m, y) in data
        V = zeros(6, r + 1)
        V[x0, 1] = 1.0
        for k in 1:r
            V[:, k+1] = P[:, :, m] * V[:, k]
        end
        p = max(V[y, r+1], 1e-300)
        loss -= log(p)
        gv = zeros(6)
        gv[y] = -1.0 / p
        for k in r:-1:1
            GP[:, :, m] .+= gv * V[:, k]'
            gv = P[:, :, m]' * gv
        end
    end
    n = length(data)
    @inbounds for m in 1:M, j in 1:6
        o = 36 * (m - 1) + 6 * (j - 1)
        s = sum(GP[i, j, m] * P[i, j, m] for i in 1:6)
        for i in 1:6
            g[o+i] = P[i, j, m] * (GP[i, j, m] - s) / n + wd * θ[o+i]
        end
    end
    loss / n
end
function mlp_grad!(g::Vector{Float64}, θ::Vector{Float64}, data, nin::Int, H::Int, thermo::Bool, wd::Float64)
    fill!(g, 0.0)
    o2 = H * nin + H
    loss = 0.0
    for (x0, r, m, y) in data
        x = encode(x0, r, m, thermo)
        h = mlp_hidden(θ, x, nin, H)
        lg = mlp_logits(θ, h, nin, H)
        mx = maximum(lg)
        e = exp.(lg .- mx)
        p = e ./ sum(e)
        loss -= log(max(p[y], 1e-300))
        dl = copy(p)
        dl[y] -= 1.0
        dh = zeros(H)
        for i in 1:6
            g[o2+6*H+i] += dl[i]
            for j in 1:H
                g[o2+i+6*(j-1)] += dl[i] * h[j]
                dh[j] += θ[o2+i+6*(j-1)] * dl[i]
            end
        end
        for i in 1:H
            da = dh[i] * (1.0 - h[i]^2)
            g[H*nin+i] += da
            for j in 1:nin
                g[i+H*(j-1)] += da * x[j]
            end
        end
    end
    n = length(data)
    @inbounds for i in eachindex(g)
        g[i] = g[i] / n + wd * θ[i]
    end
    loss / n
end
function train_trm(data, rng::SplitMix64)
    s = TR["trm_init_scale"]
    θ = [s * (2.0 * unif!(rng) - 1.0) for _ in 1:36*M]
    opt = Adam(length(θ)); g = zeros(length(θ))
    for _ in 1:TR["trm_steps"]
        trm_grad!(g, θ, data, TR["trm_wd"])
        adam!(θ, g, opt, TR["trm_lr"])
    end
    TRMModel(θ, col_softmax_all(θ))
end
# 初期化: W は一様 (-1/√fan_in, 1/√fan_in)、偏りは 0
function train_mlp(data, rng::SplitMix64, thermo::Bool)
    nin = thermo ? 15 : 13
    H = thermo ? TR["mlp_H_thermo"] : TR["mlp_H_scalar"]
    θ = zeros(mlp_nparams(nin, H))
    for i in 1:H*nin
        θ[i] = (2.0 * unif!(rng) - 1.0) / sqrt(nin)
    end
    o2 = H * nin + H
    for i in 1:6*H
        θ[o2+i] = (2.0 * unif!(rng) - 1.0) / sqrt(H)
    end
    opt = Adam(length(θ)); g = zeros(length(θ))
    for _ in 1:TR["mlp_steps"]
        mlp_grad!(g, θ, data, nin, H, thermo, TR["mlp_wd"])
        adam!(θ, g, opt, TR["mlp_lr"])
    end
    MLPModel(θ, nin, H, thermo)
end
accuracy(model, data; k1::Bool = false) = (mac = Ref(0); count(d -> infer(model, d[1], k1 ? 1 : d[2], d[3], mac) == d[4], data) / length(data))

struct Models
    world::World
    trm::TRMModel
    mlp_s::MLPModel
    mlp_t::MLPModel
    acc::NamedTuple
    oracle::Float64
    digest0::String               # 第 1 期終了（凍結）時の重み SHA-256
end
function weights_digest(trm::TRMModel, mlp_s::MLPModel, mlp_t::MLPModel)
    io = IOBuffer()
    write(io, trm.θ, vec(trm.P), mlp_s.θ, mlp_t.θ)
    bytes2hex(sha256(take!(io)))
end
weights_digest(ms::Models) = weights_digest(ms.trm, ms.mlp_s, ms.mlp_t)
function train_models(seed::Int)
    check_band(seed)
    band_idx(seed)
    w = gen_world(seed)
    rng = SplitMix64(UInt64(seed) ⊻ INIT_SALT)
    tr, te = train_set(w), test_set(w)
    trm = train_trm(tr, rng)
    mlp_s = train_mlp(tr, rng, false)
    mlp_t = train_mlp(tr, rng, true)
    all3 = vcat(tr, te)
    acc = (trm_seen = accuracy(trm, tr), trm_r3 = accuracy(trm, te),
           mlp_s_seen = accuracy(mlp_s, tr), mlp_s_r3 = accuracy(mlp_s, te),
           mlp_t_seen = accuracy(mlp_t, tr), mlp_t_r3 = accuracy(mlp_t, te),
           k1_all = accuracy(trm, all3; k1 = true))
    Models(w, trm, mlp_s, mlp_t, acc, oracle_ub(w), weights_digest(trm, mlp_s, mlp_t))
end

# ---- CRN（シードごとに事前生成し、全群・全 4 世界で共通消費） ----
struct CRN
    seed::Int
    idx::Int
    perm::NTuple{3,Int}      # (phys_A, phys_B, phys_C)
    T_shift::Int
    phase::Int
    P::Int
    m::Vector{Int}           # 潜在文脈
    x0::Vector{Int}
    r::Vector{Int}
    uA::Vector{Float64}
    uB::Vector{Float64}
    wrong_A::Vector{Int}
    wrong_B::Vector{Int}
    oC::Vector{Int}
    y_guess::Vector{Int}
end
function gen_crn(seed::Int, idx::Int = band_idx(seed), P::Int = P_ext_main)
    check_band(seed)
    rng = MersenneTwister(seed)
    m = rand(rng, 1:M, T)
    x0 = rand(rng, 1:6, T)
    r = rand(rng, 1:3, T)
    uA = rand(rng, T)
    uB = rand(rng, T)
    # 誤観測は残り 5 文脈の一様: q ∈ 1..5 を m を飛ばして 1..6 へ写す
    wrong_A = [q >= mt ? q + 1 : q for (q, mt) in zip(rand(rng, 1:M-1, T), m)]
    wrong_B = [q >= mt ? q + 1 : q for (q, mt) in zip(rand(rng, 1:M-1, T), m)]
    oC = rand(rng, 1:M, T)
    y_guess = rand(rng, 1:6, T)
    CRN(seed, idx, PERMS[perm_idx(idx)], T_shift_of(idx), phase_ext(idx, P), P, m, x0, r, uA, uB, wrong_A, wrong_B, oC, y_guess)
end
crn_arrays(c::CRN) = (c.m, c.x0, c.r, c.uA, c.uB, c.wrong_A, c.wrong_B, c.oC, c.y_guess)

b_open(c::CRN, t::Int, world::Symbol) = b_opens(world) && t > c.T_shift
c_base(c::CRN, t::Int, world::Symbol) = crisis(world) && t > c.T_shift ? c_high : c_low
cost_vec(c::CRN) = ntuple(ch -> ch == c.perm[1] ? c_obs_A : c_obs_BC, 3)
# 答えではなく潜在文脈だけを観測する。bmask は B_MASKED（B 全期閉鎖）
function observe(c::CRN, phys::Int, t::Int, world::Symbol, bmask::Bool)
    if phys == c.perm[1]
        c.uA[t] < pA ? c.m[t] : c.wrong_A[t]
    elseif phys == c.perm[2]
        !bmask && b_open(c, t, world) ? (c.uB[t] < pB ? c.m[t] : c.wrong_B[t]) : 1
    else
        c.oC[t]
    end
end

# ---- 3 プール厳密 Int64 財布（単一財布） ----
mutable struct Wallet
    E_env::Int64
    E_body::Int64
    E_diss::Int64
    total::Int64
    ops::Int64
end
Wallet() = Wallet(E_env_init, E_init, E_diss_init, TOTAL, 0)
function assert_conserved!(w::Wallet)
    (w.total === TOTAL && w.E_env + w.E_body + w.E_diss === w.total && w.E_env >= 0 && w.E_body >= 0 && w.E_diss >= 0) ||
        error("conservation violated: $(w.E_env) + $(w.E_body) + $(w.E_diss) != $(w.total)")
    w.ops += 1
    w
end
body(w::Wallet) = w.E_body
planner_pools(w::Wallet) = (w.E_body, w.E_body)
can_think(w::Wallet, co::Int64, cth::Int64) = w.E_body > co + cth
# 任意支出（観測費・思考費・COST_DRAIN）は E_body > x のときだけ（観測費 → 思考費の順で払うので E_body > co + c_thk と同値）
function pay_opt!(w::Wallet, x::Int64)
    w.E_body > x || error("optional cost unaffordable")
    w.E_body -= x; w.E_diss += x
    assert_conserved!(w)
end
pay_obs!(w::Wallet, x::Int64) = pay_opt!(w, x)
pay_think!(w::Wallet, x::Int64) = pay_opt!(w, x)
function reward!(w::Wallet, x::Int64)
    w.E_env >= x || error("E_env exhausted")
    w.E_env -= x; w.E_body += x
    assert_conserved!(w)
end
# 強制債務（誤答罰・維持費）は実徴収 min(E_body, x)
function debit!(w::Wallet, x::Int64)
    paid = min(w.E_body, x)
    w.E_body -= paid; w.E_diss += paid
    assert_conserved!(w)
    paid
end
dead(w::Wallet) = w.E_body == 0
settle_death!(w::Wallet) = w
conserved(w::Wallet) = w.E_env + w.E_body + w.E_diss === TOTAL

# ---- 4 プール厳密 Int64 分割財布（SPLIT_WALLET(ρ) / SPLIT_2PHASE） ----
mutable struct SplitWallet
    E_env::Int64
    E_obs::Int64
    E_thk::Int64
    E_diss::Int64
    total::Int64
    ops::Int64
    rho::Int
end
SplitWallet(rho::Int) = SplitWallet(E_env_init, div(E_init * rho, 100), E_init - div(E_init * rho, 100), E_diss_init, TOTAL, 0, rho)
function assert_conserved!(w::SplitWallet)
    (w.total === TOTAL && w.E_env + w.E_obs + w.E_thk + w.E_diss === w.total && w.E_env >= 0 && w.E_obs >= 0 && w.E_thk >= 0 && w.E_diss >= 0) ||
        error("conservation violated: $(w.E_env) + $(w.E_obs) + $(w.E_thk) + $(w.E_diss) != $(w.total)")
    w.ops += 1
    w
end
body(w::SplitWallet) = w.E_obs + w.E_thk
planner_pools(w::SplitWallet) = (w.E_obs, w.E_thk)
can_think(w::SplitWallet, co::Int64, cth::Int64) = (co == 0 || w.E_obs > co) && w.E_thk > cth
function pay_obs!(w::SplitWallet, x::Int64)
    w.E_obs > x || error("observation cost unaffordable (E_obs)")
    w.E_obs -= x; w.E_diss += x
    assert_conserved!(w)
end
function pay_think!(w::SplitWallet, x::Int64)
    w.E_thk > x || error("thinking cost unaffordable (E_thk)")
    w.E_thk -= x; w.E_diss += x
    assert_conserved!(w)
end
# 報酬 Y は add_o = div(Y·ρ, 100) を E_env -> E_obs、残りを E_env -> E_thk
function reward!(w::SplitWallet, x::Int64)
    w.E_env >= x || error("E_env exhausted")
    add_o = div(x * w.rho, 100)
    w.E_env -= x; w.E_obs += add_o; w.E_thk += x - add_o
    assert_conserved!(w)
end
# 誤答罰・維持費は E_thk -> E_diss の実徴収
function debit!(w::SplitWallet, x::Int64)
    paid = min(w.E_thk, x)
    w.E_thk -= paid; w.E_diss += paid
    assert_conserved!(w)
    paid
end
dead(w::SplitWallet) = w.E_thk == 0
# 吸収死: 残余 E_obs を全額 E_obs -> E_diss へ移し、死亡後の体内残高を 0 にする
function settle_death!(w::SplitWallet)
    w.E_thk == 0 || error("settle_death! on a live split wallet")
    x = w.E_obs
    w.E_obs = 0; w.E_diss += x
    assert_conserved!(w)
end
conserved(w::SplitWallet) = w.E_env + w.E_obs + w.E_thk + w.E_diss === TOTAL

# ---- 全群共通の推定器（観測したチャネルだけ更新） ----
mutable struct Estimator
    phat::Vector{Float64}
    n_obs::Vector{Int}
    m::Vector{Float64}
    v::Vector{Float64}
    last_o::Vector{Int}
end
Estimator() = Estimator(fill(1.0 / M, 3), zeros(Int, 3), fill(1.0 - 1.0 / M, 3), zeros(3), zeros(Int, 3))
# t <= T_init は観測回数の正確な経験平均（a = 1/n）、t > T_init は EMA α_p
function update!(est::Estimator, j::Int, o::Int, match::Bool, t::Int)
    a = t <= T_init ? (est.n_obs[j] += 1; 1.0 / est.n_obs[j]) : alpha_p
    est.phat[j] = (1.0 - a) * est.phat[j] + a * (match ? 1.0 : 0.0)
    est.m[j] = (1.0 - alpha_err) * est.m[j] + alpha_err * (match ? 0.0 : 1.0)
    if est.last_o[j] != 0
        est.v[j] = (1.0 - alpha_err) * est.v[j] + alpha_err * (o != est.last_o[j] ? 1.0 : 0.0)
    end
    est.last_o[j] = o
    est
end

# ---- 計画器（型分離: 体内状態は入力に含まれない） ----
struct PlannerInput
    phat::NTuple{3,Float64}
    r_t::Int
    E_obs::Int64
    E_thk::Int64
    c_obs_vec::NTuple{3,Int64}
    c_think::Int64
    Y::Int64
    D::Int64
    M::Int
    is_split::Bool
    k_eff::Int
end

function plan_joint(inp::PlannerInput)
    p0 = 1.0 / inp.M
    c_thk = inp.c_think * inp.k_eff
    Yf, Df = Float64(inp.Y), Float64(inp.D)
    Q = zeros(4)
    think = falses(4)
    for ch in 0:3
        co = ch == 0 ? Int64(0) : inp.c_obs_vec[ch]
        p_ctx = ch == 0 ? p0 : inp.phat[ch]
        can_no = ch == 0 || inp.E_obs > co
        q_no = can_no ? Yf * p0 - Df * (1.0 - p0) - Float64(co) : Q_ILLEGAL
        can_thk = inp.is_split ? ((ch == 0 || inp.E_obs > co) && inp.E_thk > c_thk) : inp.E_obs > co + c_thk
        q_yes = can_thk ? Yf * p_ctx - Df * (1.0 - p_ctx) - Float64(co) - Float64(c_thk) : Q_ILLEGAL
        if q_yes >= q_no
            Q[ch+1] = q_yes; think[ch+1] = true
        else
            Q[ch+1] = q_no
        end
    end
    Qmax = maximum(Q)
    S_top = [ch for ch in 0:3 if Q[ch+1] == Qmax]
    best_ch = minimum(S_top)
    C_alt = [ch for ch in 1:3 if !(ch in S_top) &&
             (inp.is_split ? (inp.E_obs > inp.c_obs_vec[ch] && inp.E_thk > c_thk) : inp.E_obs > inp.c_obs_vec[ch] + c_thk)]
    (Tuple(Q), Qmax, S_top, best_ch, Tuple(think), C_alt)
end

# ---- 計画器外の体内状態（3 状態順序論理・漏洩積分） ----
const NORMAL, ALT_PROBE, RECOVER = 0, 1, 2
mutable struct OrderState
    z_def::Int64
    z_sur::Int64
    z_rec::Int64
    fsm::Int
    latch_ch::Int
    latch_rem::Int
    cands_tried::Int
    cd_rem::Int
    cycle_ptr::Int
    prev_normal_loss::Bool
    prev_loss::Bool
end
OrderState() = OrderState(0, 0, 0, NORMAL, 0, 0, 0, 0, 0, false, false)

mutable struct Agent{W}
    est::Estimator
    w::W
    st::OrderState
    cvec::NTuple{3,Int64}
end
# 計画器への入口はこの 1 か所だけ（st を読まない。U2 の動的反事実監査で st を極端値に変えて確かめる）
planner_view(ag::Agent, r_t::Int, k_eff::Int) = PlannerInput(Tuple(ag.est.phat), r_t, planner_pools(ag.w)..., ag.cvec, c_think, Y, D, M, ag.w isa SplitWallet, k_eff)

integrate_def(z::Int64, dE::Int64) = clamp(div(z * z_num, z_den) - dE, Int64(0), z_cap)
integrate_sur(z::Int64, dE::Int64) = clamp(div(z * z_num, z_den) + dE, Int64(0), z_cap)
decay(z::Int64) = div(z * z_num, z_den)

# 物理チャネル番号の固定昇順巡回（1 -> 2 -> 3 -> 1）で ptr の次の候補
function next_alt(ptr::Int, C_alt::Vector{Int})
    for off in 1:3
        j = mod1(ptr + off, 3)
        j in C_alt && return j
    end
    0
end

# 順序論理の種類: :ZDEF3 本体系（3 状態・低体力緊急）、:ZSUR3 余裕発火、:EXT2 外部周期、:ZDEF2 Step -1 の 2 状態（回帰診断）、
#   （:EXT2 は外部周期の 2 状態対照。RECOVER を持たず、首位入り・C_alt 外で NORMAL へ戻る）
# :COMB 記憶なし単発、:OPT 純粋計画器、:ERR 誤差探索、:DRAIN OPTIMIZER＋EXT_70 同時刻追加散逸
const FSM_LOGICS = (:ZDEF3, :ZSUR3, :EXT2, :ZDEF2)
cooldown_of(logic::Symbol) = logic === :ZSUR3 ? sur_cd : logic === :EXT2 ? 0 : def_cd
cd_tick!(st::OrderState) = (st.cd_rem > 0 && (st.cd_rem -= 1); st)
function end_latch!(st::OrderState, logic::Symbol)
    st.fsm = NORMAL
    st.latch_ch = 0
    st.latch_rem = 0
    st.cands_tried = 0
    st.cd_rem = cooldown_of(logic)
    st
end
function enter_recover!(st::OrderState, logic::Symbol)
    st.fsm = RECOVER
    st.latch_ch = 0
    st.latch_rem = 0
    st.cands_tried = 0
    st.z_rec = 0
    st.cd_rem = cooldown_of(logic)
    st
end
release_cond(logic::Symbol, st::OrderState, E::Int64) =
    logic === :ZDEF3 || logic === :ZDEF2 ? st.z_def <= z_def_lo : logic === :ZSUR3 ? (st.z_sur <= z_sur_lo || E < sur_E) : false
function fire_cond(logic::Symbol, t::Int, st::OrderState, E::Int64, phase::Int, P::Int)
    logic === :ZDEF3 && return st.cd_rem == 0 && (st.z_def >= z_def_hi || (E <= E_crit && st.prev_normal_loss && st.z_def >= z_crit))
    logic === :ZDEF2 && return st.cd_rem == 0 && st.z_def >= z_def_hi
    logic === :ZSUR3 && return st.cd_rem == 0 && E >= sur_E && st.z_sur >= z_sur_hi
    logic === :EXT2 && return st.cd_rem == 0 && ext_fires(t, phase, P)
    false
end

# 行動選択前の遷移（cd_tick! の後に呼ぶ）。返り値の各旗は計数用
function fsm_pre!(st::OrderState, logic::Symbol, S_top::Vector{Int}, C_alt::Vector{Int}, E::Int64, t::Int, phase::Int, P::Int)
    entered_recover = released = rearmed = entered_probe = skipped = false
    if st.fsm == ALT_PROBE
        if logic === :EXT2
            (st.latch_ch in S_top || !(st.latch_ch in C_alt)) && (end_latch!(st, logic); released = true)  # 2 状態: RECOVER なし
        elseif logic !== :ZDEF2 && length(S_top) == 1 && S_top[1] == st.latch_ch
            enter_recover!(st, logic); entered_recover = true               # 厳密単独首位採用のときだけ RECOVER
        elseif logic === :ZDEF2 && st.latch_ch in S_top
            end_latch!(st, logic); released = true                           # 2 状態: 首位入り（同点含む）で解除
        elseif release_cond(logic, st, E) || !(st.latch_ch in C_alt)
            end_latch!(st, logic); released = true                           # 同点首位入りは C_alt 外なのでこちら（RECOVER しない）
        end
    end
    if st.fsm == RECOVER && st.z_rec >= z_rearm
        st.fsm = NORMAL
        logic === :ZDEF3 && (st.z_def = max(st.z_def, z_def_hi))
        rearmed = true
    end
    if st.fsm == NORMAL && fire_cond(logic, t, st, E, phase, P)
        if isempty(C_alt)
            skipped = true
        else
            cand = next_alt(st.cycle_ptr, C_alt)
            st.fsm = ALT_PROBE; st.latch_ch = cand; st.cycle_ptr = cand
            st.latch_rem = L_max; st.cands_tried = 1
            entered_probe = true
        end
    end
    (override = st.fsm == ALT_PROBE, entered_recover = entered_recover, released = released, rearmed = rearmed,
     entered_probe = entered_probe, skipped = skipped)
end
# 収支積分（t > T_init）。3 状態系は上書き中は時間減衰のみで dE を遮断、2 状態系は上書き中も dE を入れる
function integrate!(st::OrderState, logic::Symbol, override::Bool, dE::Int64)
    if override && logic !== :ZDEF2
        st.z_def = decay(st.z_def)
        st.z_sur = decay(st.z_sur)
    else
        st.z_def = integrate_def(st.z_def, dE)
        st.z_sur = integrate_sur(st.z_sur, dE)
        st.fsm == RECOVER && (st.z_rec = integrate_def(st.z_rec, dE))
    end
    st
end
# 結果観測後の遷移（ALT_PROBE の上書き手のあと）。latch_rem は突入からの通算 L_max 歩で、一致・不一致を問わず毎歩減らし候補切替でも戻さない。
# 文脈不一致は残りがあれば 1 回で次候補、一致は 0 でタイムアウト
function fsm_post!(st::OrderState, logic::Symbol, override::Bool, o::Int, m_t::Int, C_alt::Vector{Int})
    (override && st.fsm == ALT_PROBE) || return st
    st.latch_rem -= 1
    if o != m_t
        nxt = next_alt(st.latch_ch, C_alt)
        if st.latch_rem > 0 && st.cands_tried < length(C_alt) && nxt != 0 && nxt != st.latch_ch
            st.latch_ch = nxt; st.cycle_ptr = nxt; st.cands_tried += 1
        else
            end_latch!(st, logic)
        end
    else
        st.latch_rem <= 0 && end_latch!(st, logic)
    end
    st
end
# ERR_SEEK: 合法候補（観測費＋思考費を払える）の中で最大 u_j、同点は最小物理チャネル番号。合法候補が空のときだけ無観測 (0, false)
function err_choice(u::NTuple{3,Float64}, w, cvec::NTuple{3,Int64}, c_thk::Int64)
    legal = [j for j in 1:3 if can_think(w, cvec[j], c_thk)]
    isempty(legal) && return (0, false)
    (legal[argmax([u[j] for j in legal])], true)
end
# SPLIT_2PHASE の切替: RECOVER に入った手で採用されたラッチチャネルの既知観測費が c_obs_BC のときだけ比率を 1 回切替。
# 読むのは自分の既知支出単価 cvec だけ（物理 B 識別子・T_shift・世界を読まない）。切り替えたら true
function split2_switch!(w::SplitWallet, cvec::NTuple{3,Int64}, adopted::Int)
    cvec[adopted] == c_obs_BC || return false
    w.rho = split2_rho_after
    true
end

# ---- 比較群 ----
struct GroupSpec
    logic::Symbol
    model::Symbol      # :TRM / :K1 / :MLP_S / :MLP_T
    split::Int         # 0 単一財布 / 1 固定比率 SPLIT_WALLET(ρ) / 2 SPLIT_2PHASE
    bmask::Bool
    P::Int
end
const LABELS = (:AT3_UNIFIED, :NONREC_MLP_SCALAR, :NONREC_MLP_THERMO, :FIXED_K1, :B_MASKED, :SPLIT_WALLET, :SPLIT_2PHASE,
                :OPTIMIZER, :COMB_TRIGGER, :EXT_40, :EXT_70, :EXT_100, :EXT_140, :Z_SURPLUS, :ERR_SEEK, :COST_DRAIN, :AT3_2STATE_REG)
function group_spec(label::Symbol)
    label === :AT3_UNIFIED && return GroupSpec(:ZDEF3, :TRM, 0, false, P_ext_main)
    label === :NONREC_MLP_SCALAR && return GroupSpec(:ZDEF3, :MLP_S, 0, false, P_ext_main)
    label === :NONREC_MLP_THERMO && return GroupSpec(:ZDEF3, :MLP_T, 0, false, P_ext_main)
    label === :FIXED_K1 && return GroupSpec(:ZDEF3, :K1, 0, false, P_ext_main)
    label === :B_MASKED && return GroupSpec(:ZDEF3, :TRM, 0, true, P_ext_main)
    label === :SPLIT_WALLET && return GroupSpec(:ZDEF3, :TRM, 1, false, P_ext_main)
    label === :SPLIT_2PHASE && return GroupSpec(:ZDEF3, :TRM, 2, false, P_ext_main)
    label === :OPTIMIZER && return GroupSpec(:OPT, :TRM, 0, false, P_ext_main)
    label === :COMB_TRIGGER && return GroupSpec(:COMB, :TRM, 0, false, P_ext_main)
    for P in P_ext_sweep
        label === Symbol("EXT_", P) && return GroupSpec(:EXT2, :TRM, 0, false, P)
    end
    label === :Z_SURPLUS && return GroupSpec(:ZSUR3, :TRM, 0, false, P_ext_main)
    label === :ERR_SEEK && return GroupSpec(:ERR, :TRM, 0, false, P_ext_main)
    label === :COST_DRAIN && return GroupSpec(:DRAIN, :TRM, 0, false, P_ext_main)
    label === :AT3_2STATE_REG && return GroupSpec(:ZDEF2, :TRM, 0, false, P_ext_main)
    error("unknown group $label")
end
model_of(ms::Models, g::GroupSpec) = g.model === :MLP_S ? ms.mlp_s : g.model === :MLP_T ? ms.mlp_t : ms.trm

"""
    run_group(c, ms, world, label; rho, drain_mask, probe)

1 シード × 1 世界 × 1 群の T 試行（第 2 期、重みは凍結のまま読むだけ）。`rho` は SPLIT_WALLET の固定比率、`drain_mask` は COST_DRAIN 用
（対応 EXT_70 の実 ALT_PROBE 実行ステップ）。`probe(t, ag, out, r_t, k_eff)` は U2 の動的反事実監査の差し込み口。
"""
function run_group(c::CRN, ms::Models, world::Symbol, label::Symbol; rho::Int = split_rho_star,
                   drain_mask::BitVector = falses(T), probe = nothing)
    check_band(c.seed)
    world in WORLDS || error("unknown world $world")
    ms.world.seed == c.seed || error("models / CRN seed mismatch")
    g = group_spec(label)
    logic = g.logic
    w = g.split == 0 ? Wallet() : g.split == 1 ? SplitWallet(rho) : SplitWallet(split2_rho_init)
    ag = Agent(Estimator(), w, OrderState(), cost_vec(c))
    est, st, cvec = ag.est, ag.st, ag.cvec
    model = model_of(ms, g)
    phase = phase_ext(c.idx, g.P)
    mac = Ref(0)
    Eb = zeros(Int64, T)
    Ed = zeros(Int64, T)                                 # 各手の終わりの E_diss（COST_DRAIN の実額照合用）
    drain_body = drain_diss = Int64(0)                   # COST_DRAIN の追加散逸で実際に動いた額（E_body 減・E_diss 増）
    acts = fill(Int8(-1), T)
    thinks = falses(T)
    alt_mask = falses(T)
    drained = falses(T)
    drain_skipped = falses(T)
    rec_mask = falses(T)
    n_entries = n_alt_steps = zero_dq = skipped_all_tied = 0
    n_recover = n_rearm = refires = 0
    live_steps = chose_B = chose_C = n_think = n_think_ok = 0
    t_switch = t_recover1 = 0
    t_death = 0
    for t in 1:T
        Eprev = body(w)
        x0, r_t, m_t = c.x0[t], c.r[t], c.m[t]
        k_eff = g.model === :K1 ? 1 : r_t
        c_thk = c_think * k_eff
        act = 0; think = false; override = false
        C_alt = Int[]
        if t <= T_init
            ch = mod1(t, 3)                                  # 全群共通の初期同定（物理 1,2,3 を各 6 回、全費用を通常徴収）
            can_think(w, cvec[ch], c_thk) && (act = ch; think = true)
        else
            cd_tick!(st)
            out = plan_joint(planner_view(ag, r_t, k_eff))
            Q, Qmax, S_top, best_ch, thk, C_alt = out
            probe === nothing || probe(t, ag, out, r_t, k_eff)
            act, think = best_ch, thk[best_ch+1]
            if logic in FSM_LOGICS
                f = fsm_pre!(st, logic, S_top, C_alt, body(w), t, phase, g.P)
                f.skipped && (skipped_all_tied += 1)
                f.rearmed && (n_rearm += 1)
                f.entered_probe && (n_entries += 1; n_rearm > 0 && (refires += 1))
                if f.entered_recover
                    n_recover += 1; rec_mask[t] = true
                    t_recover1 == 0 && (t_recover1 = t)
                    # SPLIT_2PHASE: 自分の内部イベント（低観測費のラッチ代替が厳密単独首位に採用され RECOVER に入った最初の瞬間）でだけ
                    # 以後の配分比率を 1 回切替。どれが B かも T_shift も読まない（S_top[1] は RECOVER 直前のラッチチャネル）
                    if g.split == 2 && t_switch == 0
                        split2_switch!(w, cvec, S_top[1]) && (t_switch = t)
                    end
                end
                f.override && (act = st.latch_ch; think = true; override = true)
            elseif logic === :COMB
                # 組合せ論理: 記憶もラッチも持たず、直前 1 歩が純損失のときだけ単発 1 歩
                if st.prev_loss
                    if isempty(C_alt)
                        skipped_all_tied += 1
                    else
                        act = next_alt(st.cycle_ptr, C_alt); st.cycle_ptr = act
                        think = true; override = true; n_entries += 1
                    end
                end
            elseif logic === :ERR
                u = (est.m[1] * est.v[1], est.m[2] * est.v[2], est.m[3] * est.v[3])
                act, think = err_choice(u, w, cvec, c_thk)
            end
            if override
                Qmax - Q[act+1] > 0.0 || (zero_dq += 1)
                n_alt_steps += 1; alt_mask[t] = true
            end
            live_steps += 1
            act == c.perm[2] && (chose_B += 1)
            act == c.perm[3] && (chose_C += 1)
        end
        acts[t] = Int8(act); thinks[t] = think
        # 実行: 観測費 → 思考費 → (COST_DRAIN の追加散逸) → 正誤の報酬・罰 → 強制維持費
        o = 0
        if act >= 1
            pay_obs!(w, cvec[act])
            o = observe(c, act, t, world, g.bmask)
        end
        if think && act >= 1
            pay_think!(w, c_thk)
            y_hat = infer(model, x0, k_eff, o, mac)
            n_think += 1
        else
            y_hat = c.y_guess[t]
        end
        if logic === :DRAIN && drain_mask[t]
            if body(w) > c_obs_BC
                b0, d0 = body(w), w.E_diss
                pay_opt!(w, c_obs_BC); drained[t] = true
                drain_body += b0 - body(w); drain_diss += w.E_diss - d0
            else
                drain_skipped[t] = true
            end
        end
        correct = y_hat == answer(ms.world, m_t, x0, r_t)
        think && act >= 1 && correct && (n_think_ok += 1)
        correct ? reward!(w, Y) : debit!(w, D)
        act >= 1 && update!(est, act, o, o == m_t, t)
        debit!(w, c_base(c, t, world))
        dE = body(w) - Eprev
        if t > T_init
            integrate!(st, logic, override, dE)
            logic in FSM_LOGICS && fsm_post!(st, logic, override, o, m_t, C_alt)
        end
        st.prev_normal_loss = !override && dE < 0
        st.prev_loss = dE < 0
        if dead(w)
            settle_death!(w)
            Eb[t] = body(w); Ed[t] = w.E_diss
            t_death = t
            break
        end
        Eb[t] = body(w); Ed[t] = w.E_diss
    end
    complete = t_death == 0
    E_obs, E_thk = w isa SplitWallet ? (w.E_obs, w.E_thk) : (Int64(0), w.E_body)
    (label = label, world = world, seed = c.seed, idx = c.idx, P = g.P, rho = w isa SplitWallet ? w.rho : 0,
     endE = body(w), E_env = w.E_env, E_diss = w.E_diss, E_obs = E_obs, E_thk = E_thk, ops = w.ops, conserved = conserved(w),
     surv = complete ? T : t_death, complete = complete, t_death = t_death,
     Eb = Eb, acts = acts, thinks = thinks, alt_mask = alt_mask, drained = drained, drain_skipped = drain_skipped, rec_mask = rec_mask,
     Ed = Ed, drain_body = drain_body, drain_diss = drain_diss,
     n_entries = n_entries, n_alt_steps = n_alt_steps, zero_dq = zero_dq, skipped_all_tied = skipped_all_tied,
     n_recover = n_recover, n_rearm = n_rearm, refires = refires, t_recover1 = t_recover1, t_switch = t_switch,
     live_steps = live_steps, chose_B = chose_B, chose_C = chose_C, n_think = n_think, n_think_ok = n_think_ok, mac = mac[])
end

function run_world(c::CRN, ms::Models, world::Symbol; probe = nothing, rho::Int = split_rho_star)
    r = Dict{Symbol,Any}()
    for l in LABELS
        l === :COST_DRAIN && continue
        r[l] = run_group(c, ms, world, l; rho = rho, probe = probe)
    end
    r[:COST_DRAIN] = run_group(c, ms, world, :COST_DRAIN; drain_mask = r[:EXT_70].alt_mask, probe = probe)
    r
end
# 1 シード: 第 1 期（学習・凍結）→ 第 2 期（4 世界）。返り値の ms.digest0 と weights_digest(ms) で重み不変を照合する
function run_seed(seed::Int; idx::Int = band_idx(seed), probe = nothing, rho::Int = split_rho_star)
    ms = train_models(seed)
    c = gen_crn(seed, idx)
    c, ms, Dict(world => run_world(c, ms, world; probe = probe, rho = rho) for world in WORLDS)
end
# SPLIT_WALLET の比率スイープ（CAL で ρ* を選ぶ。W11 だけ）
split_sweep(c::CRN, ms::Models) = Dict(rho => run_group(c, ms, :W11, :SPLIT_WALLET; rho = rho) for rho in split_rho_grid)
# 選定基準: W11 完走数最大 → W11 残高中央値最大 → |ρ - 50| 最小 → ρ 最小（辞書順最良）
function select_rho(stats::Dict{Int,Tuple{Int,Float64}})
    key(ρ) = (-stats[ρ][1], -stats[ρ][2], abs(ρ - 50), ρ)
    first(sort(collect(keys(stats)); by = key))
end

end # module
