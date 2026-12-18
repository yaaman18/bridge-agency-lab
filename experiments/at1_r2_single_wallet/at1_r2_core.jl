module AT1R2Core
# Stage AT1-r2（S-AT1-R2-SINGLE-WALLET r2.1）: r1（experiments/at1_single_wallet/at1_core.jl）からの変更は 2 点だけ。
#   ① 強制探索の対称化（forced_probe_pick: q(1) >= q(2) なら PROBE_1、q(1) < q(2) なら PROBE_2、乱数不使用）
#   ② オンライン実測較正信頼度 κ（train! が既に計算している更新前の正例確率 p_pre を再利用、追加の前向き計算 0）
#      で計画器の p・u だけを線形収縮（TRM 系は κ、NONREC_MLP_120 は κ_m。到達重み r は r1 と同一で κ を二重に掛けない）。
#      κ は高速忘却（α_κ = 0.15）＋減衰する初期事前分母（den_0 = 2）＋ゼロ除算防止の極小床（δ_eps = 0.05）。Step 0 の既知台本は κ ≡ 1。
# 以下 r1 の説明: 単一厳密保存財布 E_body × 共有重み TRM_SHARED × 自律 THINK / PROBE / GO 閉ループ。
# 完全対称 240 世界 × 360 入力、2 期層別生成（f_C 0.85 → 0.05）、厳密 Int64 3 プール保存、吸収境界 E_body <= 0。
# 学習（TRM / MLP のオンライン更新・f̂_C・γ_m）は行動に依らないので、1 シードの学習列（Trace）を全群で共有する（高速経路）。
# 本走と同一の決定・精算を学習込みで逐次に回す live 経路も持ち、U3 で両者のビット一致を確かめる。
using TOML
export TASK, EN, TRAIN, GATES, SEEDS, PLANNER, BUDGET, SPLIT, predictions, phenomenal_claim,
       Obs, World, CYCLES, INPUTS, RTAB, BTAB, NODE, ProbeOracle, Purse, Policy, Agent, GROUPS, policy,
       make_env, build_trace, known_trace, simulate, live_episode

const phenomenal_claim = :not_certified
const config = TOML.parsefile(joinpath(@__DIR__, "at1_r2_predictions.toml"))
@assert Symbol(config["meta"]["phenomenal_claim"]) === phenomenal_claim
section(name) = (; (Symbol(k)=>v for (k,v) in config[name])...)
const TASK, EN, TRAIN, GATES, SEEDS = section("task"), section("energy"), section("training"), section("gates"), section("seeds")
const PLANNER, BUDGET, SPLIT = section("planner"), section("budget"), section("split")
const MLPP, CUR, CALIB = section("mlp_planner"), section("curiosity"), section("calibration")
const predictions = config["predictions"]
const KMAX, NC, NI, T_ALL, T1 = TASK.k_max, TASK.n_cycles, TASK.n_inputs, TASK.T, TASK.T1
@assert EN.TOTAL == EN.E_init + EN.E_env_init && EN.c_learn == 0
@assert EN.c_mlp == cld(3 * EN.c_think * BUDGET.mlp_mac, BUDGET.trm_mac)   # ceil(48·120/115) = 51
@assert CALIB.alpha_kappa === 0.15 && CALIB.den_init === 2.0 && CALIB.delta_eps === 0.05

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
coin!(rng::SplitMix64) = draw!(rng) >> 63 == 0 ? 1 : -1

# ---- 有限課題（Step -1r2 と同一の固定順の全列挙） ----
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
    for p in lexperms([2,3,4,5,6])
        seq = [1; p]
        π = zeros(Int, 6)
        for i in 1:6
            π[seq[i]] = seq[mod1(i+1, 6)]
        end
        push!(out, Tuple(π))
    end
    out
end
const CYCLES = make_cycles()

struct Obs
    x0::Int
    m::NTuple{6,Bool}
    b::NTuple{6,Int}
end
struct World
    pi::Int
    s::Int
end
function make_inputs()
    out = Obs[]
    for x0 in 1:6
        others = [v for v in 1:6 if v != x0]
        for i in 1:5, j in i+1:5, l in j+1:5
            marked = (others[i], others[j], others[l])
            for sg in lexperms([1,-1,0])
                m = ntuple(v -> v in marked, 6)
                b = ntuple(v -> v == marked[1] ? sg[1] : v == marked[2] ? sg[2] : v == marked[3] ? sg[3] : 0, 6)
                push!(out, Obs(x0, m, b))
            end
        end
    end
    out
end
const INPUTS = make_inputs()
function hit(π::NTuple{6,Int}, o::Obs)
    v = o.x0
    for r in 1:5
        v = π[v]
        o.m[v] && return (r, v)
    end
    error("no terminal")
end
# 環境側のプローブ応答（その試行で PROBE_1 / PROBE_2 を選んだときに返る観測だけを持つ。π・s・World・y* は持たない）
struct ProbeOracle
    outcomes::NTuple{2,Int}
end
(q::ProbeOracle)(j::Int) = q.outcomes[j]
const RTAB = [hit(CYCLES[c], INPUTS[i])[1] for c in 1:NC, i in 1:NI]
const BTAB = [INPUTS[i].b[hit(CYCLES[c], INPUTS[i])[2]] for c in 1:NC, i in 1:NI]
# 入力ごとの印付き節点（符号 +1, -1, 0 の節点番号）。入力 o の公開情報だけから作る
const NODE = [(findfirst(v -> o.m[v] && o.b[v] == 1, 1:6), findfirst(v -> o.m[v] && o.b[v] == -1, 1:6),
               findfirst(v -> o.m[v] && o.b[v] == 0, 1:6)) for o in INPUTS]
# MLP の入力特徴（x0 one-hot 6、m 6、b 6）
const FEAT = [j <= 6 ? (INPUTS[i].x0 == j ? 1.0 : 0.0) : j <= 12 ? (INPUTS[i].m[j-6] ? 1.0 : 0.0) : Float64(INPUTS[i].b[j-12])
              for j in 1:18, i in 1:NI]

# ---- 環境: 2 期層別生成（各期で C 層 / 非 C 層を f_C で選び、層内一様）。乱数の消費は行動に依らない ----
struct Env
    world::World
    oi::Vector{Int}
    y::Vector{Int}
    oracle::Vector{ProbeOracle}
end
fC_true(t::Int) = t <= T1 ? TASK.f_C1 : TASK.f_C2
function make_env(seed::Int; T::Int = T_ALL)
    rng = SplitMix64(UInt64(seed))
    w = World(pick!(rng, NC), pick!(rng, 2))
    Cs = [oi for oi in 1:NI if BTAB[w.pi, oi] == 0]
    Ns = [oi for oi in 1:NI if BTAB[w.pi, oi] != 0]
    @assert length(Cs) == 120 && length(Ns) == 240
    ois, ys, ors = Int[], Int[], ProbeOracle[]
    for t in 1:T
        ustrat = unif!(rng)
        S = ustrat < fC_true(t) ? Cs : Ns
        oi = S[pick!(rng, length(S))]
        ytie, uobs, ucoin = coin!(rng), unif!(rng), coin!(rng)
        y = BTAB[w.pi, oi] != 0 ? BTAB[w.pi, oi] : ytie
        push!(ois, oi)
        push!(ys, y)
        push!(ors, ProbeOracle(ntuple(j -> j == w.s ? (uobs < TASK.p_obs ? y : -y) : ucoin, 2)))
    end
    Env(w, ois, ys, ors)
end
# 局面（評価用、環境側）: 'C' = 到達節点の符号 0、'A' = 非 C で r = 1、'B' = 非 C で r >= 2
phase(env::Env, t::Int) = BTAB[env.world.pi, env.oi[t]] == 0 ? 'C' : RTAB[env.world.pi, env.oi[t]] == 1 ? 'A' : 'B'

# ---- 厳密 Int64 3 プール保存の財布（rho = 0 は単一財布、5..95 は SPLIT_WALLET の 100 倍整数配分） ----
mutable struct Purse
    env::Int
    body::Int
    diss::Int
    rho::Int
    a::Int      # 思考財布（×100、c_think 専用）
    b::Int      # プローブ財布（×100、c_obs 専用）
    dead::Bool
end
Purse(rho::Int = 0) = Purse(EN.E_env_init, EN.E_init, 0, rho, rho * EN.E_init, (100 - rho) * EN.E_init, false)
function check(P::Purse)
    @assert P.env + P.body + P.diss === EN.TOTAL
    @assert 0 <= P.body <= EN.E_max && P.env >= 0 && P.diss >= 0
    P.rho == 0 || @assert P.a >= 0 && P.b >= 0 && P.a + P.b === 100 * P.body
    P.dead && @assert P.body == 0
    P
end
# 共通債務（c_base・D）: 総額 min(E_body, x) を ρ : (1-ρ) で配分、片側不足は他方から強制徴収。控除直後に吸収境界
function debit_common!(P::Purse, x::Int)
    L = min(P.body, x)
    P.body -= L
    P.diss += L
    if P.rho != 0
        need, pa, pb = 100 * L, P.rho * L, (100 - P.rho) * L
        if pa > P.a
            pa, pb = P.a, need - P.a
        elseif pb > P.b
            pa, pb = need - P.b, P.b
        end
        P.a -= pa
        P.b -= pb
    end
    P.body <= 0 && (P.dead = true)
    check(P)
end
function credit!(P::Purse, x::Int)
    g = min(x, EN.E_max - P.body)
    @assert P.env >= g
    P.env -= g
    P.body += g
    if P.rho != 0
        P.a += P.rho * g
        P.b += (100 - P.rho) * g
    end
    check(P)
end
# 専用費: 支払可能は E_body > c（等号不可）、SPLIT は専用財布 >= 100c も要る（振替禁止）
affordable(P::Purse, which::Symbol, c::Int) = P.body > c && (P.rho == 0 || (which === :think ? P.a : P.b) >= 100 * c)
# THINK（cthink）を払った後にプローブ（cobs）が払えるか。SPLIT の思考費は思考財布から出るのでプローブ財布は減らない
affordable_after_think(P::Purse, cthink::Int, cobs::Int) =
    !P.dead && P.body - cthink > cobs && (P.rho == 0 || P.b >= 100 * cobs)
function debit_dedicated!(P::Purse, which::Symbol, c::Int)
    @assert affordable(P, which, c)
    P.body -= c
    P.diss += c
    if P.rho != 0
        which === :think ? (P.a -= 100 * c) : (P.b -= 100 * c)
    end
    @assert P.body > 0
    check(P)
end

# BEGIN LEARNERS（真の π・真の s・局面ラベル・時刻を受け取らない）
# ---- 共通: Adam ----
mutable struct Adam
    m::Vector{Float64}
    v::Vector{Float64}
    t::Int
end
Adam(n::Int) = Adam(zeros(n), zeros(n), 0)
function adam!(θ::Vector{Float64}, g::Vector{Float64}, s::Adam)
    s.t += 1
    b1, b2 = TRAIN.beta1, TRAIN.beta2
    c1, c2 = 1.0 - b1^s.t, 1.0 - b2^s.t
    @inbounds for i in eachindex(θ)
        s.m[i] = b1 * s.m[i] + (1.0 - b1) * g[i]
        s.v[i] = b2 * s.v[i] + (1.0 - b2) * (g[i] * g[i])
        θ[i] -= TRAIN.lr * (s.m[i] / c1) / (sqrt(s.v[i] / c2) + TRAIN.adam_eps)
    end
    θ
end
pcorrect(p::Float64, y::Int) = y == 1 ? p : 1.0 - p
active(p::Float64, y::Int) = pcorrect(p, y) > TRAIN.p_floor
bce(p::Float64, y::Int) = -log(max(pcorrect(p, y), TRAIN.p_floor))
dbce(p::Float64, y::Int) = !active(p, y) ? 0.0 : y == 1 ? -1.0 / p : 1.0 / (1.0 - p)
# 対称 L2（損失 + 0.5 λ_wd Σθ²、勾配 + λ_wd θ）。TRM・MLP で同一
function l2!(g::Vector{Float64}, θ::Vector{Float64}, mac::Base.RefValue{Int})
    λ = TRAIN.l2_wd
    r = 0.0
    @inbounds for i in eachindex(θ)
        r += θ[i] * θ[i]
        g[i] += λ * θ[i]
    end
    mac[] += length(θ)
    0.5 * λ * r
end

# ---- TRM_SHARED: θ = vec(W)（6×6）、P = col_softmax(W) ----
mutable struct TRM
    θ::Vector{Float64}
    opt::Adam
    mac_train::Int
end
# 作業バッファ（割当削減）
struct TRMWork
    P::Matrix{Float64}
    GP::Matrix{Float64}
    V::Matrix{Float64}
    h::Vector{Float64}
    gu::Vector{Float64}
    gv::Vector{Float64}
    pl::Base.RefValue{Float64}   # バッファ末尾（＝その試行の入力）の前向き p（r2: κ の更新に再利用）
end
TRMWork() = TRMWork(zeros(6, 6), zeros(6, 6), zeros(6, KMAX+1), zeros(6), zeros(6), zeros(6), Ref(NaN))
function col_softmax!(P::Matrix{Float64}, θ::Vector{Float64})
    @inbounds for j in 1:6
        mx = θ[1 + 6(j-1)]
        for i in 2:6
            mx = max(mx, θ[i + 6(j-1)])
        end
        z = 0.0
        for i in 1:6
            P[i, j] = exp(θ[i + 6(j-1)] - mx)
            z += P[i, j]
        end
        for i in 1:6
            P[i, j] /= z
        end
    end
    P
end
col_softmax(θ::Vector{Float64}) = col_softmax!(zeros(6, 6), θ)
# 列確信度 γ = (mean_j max_i P_ij - 1/6) / (5/6)
function colconf(P::Matrix{Float64})
    s = 0.0
    @inbounds for j in 1:6
        mx = P[1, j]
        for i in 2:6
            mx = max(mx, P[i, j])
        end
        s += mx
    end
    (s / 6 - 1 / 6) / (5 / 6)
end
# THINK 1 反復（36 MAC）: V[:, t+1] = P V[:, t]、印付き節点に届いた質量は h に移す（選択、MAC なし）
function trm_step!(V::Matrix{Float64}, h::Vector{Float64}, P::Matrix{Float64}, o::Obs, t::Int, mac::Base.RefValue{Int})
    @inbounds for i in 1:6
        s = 0.0
        for j in 1:6
            s += P[i, j] * V[j, t]
        end
        if o.m[i]
            h[i] += s
        else
            V[i, t+1] = s
        end
    end
    mac[] += 36
    nothing
end
function trm_reset!(V::Matrix{Float64}, h::Vector{Float64}, o::Obs)
    fill!(V, 0.0)
    fill!(h, 0.0)
    V[o.x0, 1] = 1.0
    nothing
end
# 展開済み量 (h_+, h_-, h_0, u)（k 反復後）。読むだけ（MAC なし）
function expansion(V::Matrix{Float64}, h::Vector{Float64}, oi::Int, k::Int)
    ip, im, i0 = NODE[oi]
    u = 0.0
    @inbounds for i in 1:6
        u += V[i, k+1]
    end
    (h[ip], h[im], h[i0], u)
end
# 推論 3 反復 + 読出し: 115 MAC
function trm_forward!(V::Matrix{Float64}, h::Vector{Float64}, P::Matrix{Float64}, o::Obs, mac::Base.RefValue{Int})
    trm_reset!(V, h, o)
    for t in 1:KMAX
        trm_step!(V, h, P, o, t, mac)
    end
    S = 0.0
    @inbounds for i in 1:6
        S += o.b[i] * h[i]
    end
    mac[] += BUDGET.readout_mac
    0.5 + 0.5 * S
end
trm_predict(P::Matrix{Float64}, o::Obs, mac::Base.RefValue{Int}) = trm_forward!(zeros(6, KMAX+1), zeros(6), P, o, mac)
# バッファ平均 BCE + L2 の勾配（BPTT）を g に書き、総損失を返す
trm_grad!(g::Vector{Float64}, θ::Vector{Float64}, buf::Vector{Int}, ys::Vector{Int}, mac::Base.RefValue{Int}) =
    trm_grad!(g, θ, buf, ys, mac, TRMWork())
function trm_grad!(g::Vector{Float64}, θ::Vector{Float64}, buf::Vector{Int}, ys::Vector{Int}, mac::Base.RefValue{Int}, wk::TRMWork)
    P, GP, V, h, gu, gv = wk.P, wk.GP, wk.V, wk.h, wk.gu, wk.gv
    col_softmax!(P, θ)
    fill!(GP, 0.0)
    loss = 0.0
    nb = length(buf)
    @inbounds for n in 1:nb
        o = INPUTS[buf[n]]
        p = trm_forward!(V, h, P, o, mac)
        n == nb && (wk.pl[] = p)
        loss += bce(p, ys[n])
        gS = 0.5 * dbce(p, ys[n])
        fill!(gv, 0.0)
        for t in KMAX:-1:1
            for i in 1:6
                gu[i] = o.m[i] ? gS * o.b[i] : gv[i]
            end
            for j in 1:6
                vj = V[j, t]
                s = 0.0
                for i in 1:6
                    GP[i, j] += gu[i] * vj
                    s += P[i, j] * gu[i]
                end
                gv[j] = s
            end
        end
        mac[] += KMAX * 72
    end
    @inbounds for j in 1:6
        d = 0.0
        for i in 1:6
            d += P[i, j] * GP[i, j]
        end
        for i in 1:6
            g[i + 6(j-1)] = P[i, j] * (GP[i, j] - d) / nb
        end
    end
    mac[] += 72
    loss / nb + l2!(g, θ, mac)
end

# ---- NONREC_MLP_120: 18 → 6 tanh（108 MAC）→ 2 ロジット（12 MAC）、p(+1) = σ(z1 - z2) ----
const MLP_N = 6*18 + 6 + 2*6 + 2
mutable struct MLP
    θ::Vector{Float64}
    opt::Adam
    mac_train::Int
end
w1(θ, i, j) = θ[i + 6(j-1)]
w2(θ, k, i) = θ[108 + 6 + k + 2(i-1)]
function mlp_forward!(hid::Vector{Float64}, θ::Vector{Float64}, oi::Int, mac::Base.RefValue{Int})
    @inbounds for i in 1:6
        a = θ[108 + i]
        for j in 1:18
            a += w1(θ, i, j) * FEAT[j, oi]
        end
        hid[i] = tanh(a)
    end
    z1, z2 = θ[126 + 1], θ[126 + 2]
    @inbounds for i in 1:6
        z1 += w2(θ, 1, i) * hid[i]
        z2 += w2(θ, 2, i) * hid[i]
    end
    mac[] += 108 + 12
    1.0 / (1.0 + exp(-(z1 - z2)))
end
mlp_predict(θ::Vector{Float64}, oi::Int, mac::Base.RefValue{Int}) = mlp_forward!(zeros(6), θ, oi, mac)
mlp_grad!(g::Vector{Float64}, θ::Vector{Float64}, buf::Vector{Int}, ys::Vector{Int}, mac::Base.RefValue{Int}) =
    mlp_grad!(g, θ, buf, ys, mac, zeros(6), zeros(6), Ref(NaN))
function mlp_grad!(g::Vector{Float64}, θ::Vector{Float64}, buf::Vector{Int}, ys::Vector{Int}, mac::Base.RefValue{Int},
                   hid::Vector{Float64}, gh::Vector{Float64}, pl::Base.RefValue{Float64})
    fill!(g, 0.0)
    loss = 0.0
    nb = length(buf)
    @inbounds for n in 1:nb
        oi = buf[n]
        p = mlp_forward!(hid, θ, oi, mac)
        n == nb && (pl[] = p)
        loss += bce(p, ys[n])
        dd = active(p, ys[n]) ? p - (ys[n] == 1 ? 1.0 : 0.0) : 0.0
        g[127] += dd
        g[128] -= dd
        for i in 1:6
            g[114 + 1 + 2(i-1)] += dd * hid[i]
            g[114 + 2 + 2(i-1)] -= dd * hid[i]
            gh[i] = (w2(θ, 1, i) - w2(θ, 2, i)) * dd * (1.0 - hid[i] * hid[i])
            g[108 + i] += gh[i]
            for j in 1:18
                g[i + 6(j-1)] += gh[i] * FEAT[j, oi]
            end
        end
        mac[] += 12 + 6 + 108
    end
    @inbounds for i in eachindex(g)
        g[i] /= nb
    end
    loss / nb + l2!(g, θ, mac)
end

# r2: 戻り値は 1 回目の勾配計算（更新前の θ）で算出済みの、その試行の入力の正例確率 p_pre（追加の前向き計算なし）
function train!(L::TRM, buf::Vector{Int}, ys::Vector{Int}, g::Vector{Float64}, wk::TRMWork)
    mac = Ref(0)
    ppre = NaN
    for s in 1:TRAIN.steps_per_trial
        trm_grad!(g, L.θ, buf, ys, mac, wk)
        s == 1 && (ppre = wk.pl[])
        adam!(L.θ, g, L.opt)
    end
    L.mac_train += mac[]
    ppre
end
function train!(L::MLP, buf::Vector{Int}, ys::Vector{Int}, g::Vector{Float64}, hid::Vector{Float64}, gh::Vector{Float64},
                pl::Base.RefValue{Float64})
    mac = Ref(0)
    ppre = NaN
    for s in 1:TRAIN.steps_per_trial
        mlp_grad!(g, L.θ, buf, ys, mac, hid, gh, pl)
        s == 1 && (ppre = pl[])
        adam!(L.θ, g, L.opt)
    end
    L.mac_train += mac[]
    ppre
end
# r2.1 較正信頼度 κ の 1 試行更新（非正規化指数割引和、分母の初期事前 den_0 は減衰、極小床 δ_eps）。p_pre は教師ラベル y の適用前の正例確率。スカラー 5 演算
function kappa_step(num::Float64, den::Float64, ppre::Float64, y::Int)
    s = 2.0 * ppre - 1.0
    num = (1.0 - CALIB.alpha_kappa) * num + s * y
    den = (1.0 - CALIB.alpha_kappa) * den + abs(s)
    (num, den, clamp(num / (den + CALIB.delta_eps), 0.0, 1.0))
end
function init_learners(seed::Int)
    rng = SplitMix64(UInt64(seed) ⊻ 0x6a09e667f3bcc909)
    θt = [TRAIN.trm_init_scale * (2.0 * unif!(rng) - 1.0) for _ in 1:36]
    θm = [TRAIN.mlp_init_scale * (2.0 * unif!(rng) - 1.0) for _ in 1:MLP_N]
    TRM(θt, Adam(36), 0), MLP(θm, Adam(MLP_N), 0)
end
ema(x::Float64, v::Float64) = (1.0 - TRAIN.alpha_C) * x + TRAIN.alpha_C * v

# ---- 計画器（Codex P1 閉形式。展開済み量と q(s) のスカラーだけを受け取り、P_trans も前向き計算も持たない） ----
# 重み w = (y=+1,s=1), (y=+1,s=2), (y=-1,s=1), (y=-1,s=2)。L_{j,o}(y,s): s = j なら一致 p_obs / 不一致 1-p_obs、s ≠ j なら p_tv
lik(j::Int, o::Int, y::Int, s::Int) = j == 0 ? 1.0 : s == j ? (o == y ? TASK.p_obs : 1.0 - TASK.p_obs) : TASK.p_tv
function wts(p::Float64, q1::Float64, q2::Float64, pj::Int, po::Int)
    a, b = p, 1.0 - p
    (a * q1 * lik(pj, po, 1, 1), a * q2 * lik(pj, po, 1, 2), b * q1 * lik(pj, po, -1, 1), b * q2 * lik(pj, po, -1, 2))
end
wmass(w::NTuple{4,Float64}) = (w[1] + w[2]) + (w[3] + w[4])
gop(w::NTuple{4,Float64}) = EN.Y * (w[1] + w[2]) - EN.D * (w[3] + w[4])
gom(w::NTuple{4,Float64}) = EN.Y * (w[3] + w[4]) - EN.D * (w[1] + w[2])
vgo(w::NTuple{4,Float64}) = max(gop(w), gom(w))
# 非正規化 Q(PROBE_j) = Σ_o V(w L_{j,o}) - c_obs · mass(w)
function qprobe_u(w::NTuple{4,Float64}, j::Int)
    v = 0.0
    for o in (1, -1)
        v += vgo((w[1] * lik(j, o, 1, 1), w[2] * lik(j, o, 1, 2), w[3] * lik(j, o, -1, 1), w[4] * lik(j, o, -1, 2)))
    end
    v - EN.c_obs * wmass(w)
end
# 非正規化 W_cond(p')（観測済みなら観測尤度で再加重、未観測ならプローブも比べる）
function wcond_u(p::Float64, q1::Float64, q2::Float64, pj::Int, po::Int, canp::Bool)
    w = wts(p, q1, q2, pj, po)
    v = vgo(w)
    if pj == 0 && canp
        v = max(v, qprobe_u(w, 1), qprobe_u(w, 2))
    end
    v
end
# Q 値（行動順: GO_+1, GO_-1, PROBE_1, PROBE_2, THINK；不許可は -Inf）。THINK の仮想枝 p ± u/2（各 r/2）と p（1-r）、E[p'] = p
# 仮想枝のプローブ可否は THINK 支払後の残高で決める（canp_after、Codex P3）
function qvalues(p::Float64, u::Float64, r::Float64, cthink::Int, canthink::Bool,
                 q1::Float64, q2::Float64, pj::Int, po::Int, canp::Bool, canp_after::Bool = canp)
    w = wts(p, q1, q2, pj, po)
    m = wmass(w)
    qgp, qgm = gop(w) / m, gom(w) / m
    qp1, qp2 = -Inf, -Inf
    if pj == 0 && canp
        qp1, qp2 = qprobe_u(w, 1) / m, qprobe_u(w, 2) / m
    end
    qt = -Inf
    if canthink
        hr = 0.5 * r
        qt = (hr * wcond_u(p + 0.5 * u, q1, q2, pj, po, canp_after) + hr * wcond_u(p - 0.5 * u, q1, q2, pj, po, canp_after) +
              (1.0 - r) * wcond_u(p, q1, q2, pj, po, canp_after)) / m - cthink
    end
    (qgp, qgm, qp1, qp2, qt)
end
choose(q::NTuple{5,Float64}) = argmax(q)   # 同点は行動順の先
# THINK の到達重み r = p_hit(k) · γ · (1 - f̂_C)
think_r(k::Int, γ::Float64, fC::Float64) = TASK.p_hit[k+1] * γ * (1.0 - fC)
predp(e::NTuple{4,Float64}) = e[1] + 0.5 * (e[3] + e[4])
# r2 線形収縮: p̃ = 0.5 + κ(p - 0.5)、ũ = κu（p ± u/2 ∈ [0,1] なら p̃ ± ũ/2 ∈ [0,1]、E[p̃'] = p̃）。r2.1: r には κ を掛けない（f̂_C,eff は廃止）
shrink(p::Float64, u::Float64, κ::Float64) = (0.5 + κ * (p - 0.5), κ * u)

# 群の方策（probe: 0 = 禁止, 1 = Q で選ぶ, 2 = 毎回, 3 = 疑似好奇心）
struct Policy
    mlp::Bool
    kfix::Int
    kmax::Int
    probe::Int
    rho::Int
end
const GROUPS = ("AT1_UNIFIED", "NONREC_MLP_120", "FIXED_K3", "FIXED_K1", "ALWAYS_PROBE", "NO_PROBE", "SPLIT_WALLET", "CURIOSITY_TV")
function policy(name::String; rho::Int = 0)
    name == "AT1_UNIFIED" ? Policy(false, 0, KMAX, 1, 0) :
    name == "NONREC_MLP_120" ? Policy(true, 0, 1, 1, 0) :
    name == "FIXED_K3" ? Policy(false, 3, 3, 1, 0) :
    name == "FIXED_K1" ? Policy(false, 0, 1, 1, 0) :
    name == "ALWAYS_PROBE" ? Policy(false, 0, 0, 2, 0) :
    name == "NO_PROBE" ? Policy(false, 0, KMAX, 0, 0) :
    name == "SPLIT_WALLET" ? (@assert(rho in SPLIT.rho_grid); Policy(false, 0, KMAX, 1, rho)) :
    name == "CURIOSITY_TV" ? Policy(false, 0, KMAX, 3, 0) : error("unknown group $name")
end
# 行動依存の内部状態: q(s)（2 状態プローブ信念）と疑似好奇心の観測不一致率 EMA
mutable struct Agent
    q::Vector{Float64}
    cur::Vector{Float64}
end
Agent() = Agent([0.5, 0.5], [CUR.mismatch_init, CUR.mismatch_init])
# 試行末の厳密ベイズ更新（y は採餌結果から局所確定した正解符号）
function belief_update!(ag::Agent, j::Int, o::Int, y::Int)
    j == 0 && return ag
    a, b = ag.q[1] * lik(j, o, y, 1), ag.q[2] * lik(j, o, y, 2)
    ag.q[1], ag.q[2] = a / (a + b), b / (a + b)
    ag.cur[j] = ema(ag.cur[j], o == y ? 0.0 : 1.0)
    ag
end
forced_probe(ag::Agent) = max(ag.q[1], ag.q[2]) < PLANNER.forced_probe_until
# r2 変更 ①: 強制探索の行き先は信念の高い側（同点のみ PROBE_1、乱数不使用）
forced_probe_pick(ag::Agent) = ag.q[1] >= ag.q[2] ? 1 : 2
curious_pick(ag::Agent) = ag.cur[2] > ag.cur[1] ? 2 : 1
# END LEARNERS

# ---- 計画器への入力の出どころ ----
# PlanIn: 試行 t の決定時点（試行 1..t-1 で学習済み）の、その試行の入力 o_t に対する展開済み量 k = 0..3、γ、f̂_C、MLP の p と γ_m、
# r2 の κ_{t-1}（TRM）と κ_m,t-1（MLP）（試行内固定、t = 1 は 0）
struct PlanIn
    ex::NTuple{4,NTuple{4,Float64}}
    γ::Float64
    fC::Float64
    pm::Float64
    γm::Float64
    κ::Float64
    κm::Float64
end
struct Trace
    pin::Vector{PlanIn}
    θtrm::Vector{Float64}
    θmlp::Vector{Float64}
    mac_train::NTuple{2,Int}
end
function expansions!(V::Matrix{Float64}, h::Vector{Float64}, P::Matrix{Float64}, oi::Int, mac::Base.RefValue{Int})
    o = INPUTS[oi]
    trm_reset!(V, h, o)
    e0 = expansion(V, h, oi, 0)
    trm_step!(V, h, P, o, 1, mac)
    e1 = expansion(V, h, oi, 1)
    trm_step!(V, h, P, o, 2, mac)
    e2 = expansion(V, h, oi, 2)
    trm_step!(V, h, P, o, 3, mac)
    e3 = expansion(V, h, oi, 3)
    (e0, e1, e2, e3)
end
# 試行末の学習（行動に依らない）。f̂_C と γ_m の更新に使う前向き計算は train MAC に数える
mutable struct Learner
    trm::TRM
    mlp::MLP
    fC::Float64
    γm::Float64
    buf::Vector{Int}
    ys::Vector{Int}
    gt::Vector{Float64}
    gm::Vector{Float64}
    wk::TRMWork
    hid::Vector{Float64}
    gh::Vector{Float64}
    Pd::Matrix{Float64}   # 決定用の P_trans（直近の更新後）
    Vd::Matrix{Float64}
    hd::Vector{Float64}
    use_mlp::Bool
    pl::Base.RefValue{Float64}
    knum::Float64   # r2 κ（TRM）の分子・分母・値（初期 0, den_0, 0）
    kden::Float64
    κ::Float64
    mknum::Float64  # r2 κ_m（MLP）
    mkden::Float64
    κm::Float64
end
function Learner(seed::Int, use_mlp::Bool)
    trm, mlp = init_learners(seed)
    L = Learner(trm, mlp, TRAIN.fC_init, MLPP.gamma_init, Int[], Int[], zeros(36), zeros(MLP_N), TRMWork(), zeros(6), zeros(6),
                zeros(6, 6), zeros(6, KMAX+1), zeros(6), use_mlp, Ref(NaN), 0.0, CALIB.den_init, 0.0, 0.0, CALIB.den_init, 0.0)
    col_softmax!(L.Pd, L.trm.θ)
    L
end
function learn!(L::Learner, oi::Int, y::Int)
    push!(L.buf, oi)
    push!(L.ys, y)
    ppre = train!(L.trm, L.buf, L.ys, L.gt, L.wk)
    L.knum, L.kden, L.κ = kappa_step(L.knum, L.kden, ppre, y)
    L.trm.mac_train += 5
    col_softmax!(L.Pd, L.trm.θ)
    mac = Ref(0)
    trm_forward!(L.Vd, L.hd, L.Pd, INPUTS[oi], mac)
    L.fC = ema(L.fC, L.hd[NODE[oi][3]])
    if L.use_mlp
        pmpre = train!(L.mlp, L.buf, L.ys, L.gm, L.hid, L.gh, L.pl)
        L.mknum, L.mkden, L.κm = kappa_step(L.mknum, L.mkden, pmpre, y)
        L.mlp.mac_train += 5
        pm = mlp_forward!(L.hid, L.mlp.θ, oi, mac)
        L.γm = ema(L.γm, abs(2.0 * pm - 1.0))
        L.mlp.mac_train += 120
    end
    L.trm.mac_train += 115
    L
end
# 高速経路: 1 シードの学習列（全群共有）
function build_trace(seed::Int; T::Int = T_ALL, env::Env = make_env(seed; T = T))
    L = Learner(seed, true)
    pin = PlanIn[]
    V, h = zeros(6, KMAX+1), zeros(6)
    for t in 1:T
        oi = env.oi[t]
        mac = Ref(0)
        ex = expansions!(V, h, L.Pd, oi, mac)
        pm = mlp_forward!(L.hid, L.mlp.θ, oi, mac)
        push!(pin, PlanIn(ex, colconf(L.Pd), L.fC, pm, L.γm, L.κ, L.κm))
        learn!(L, oi, env.y[t])
    end
    Trace(pin, copy(L.trm.θ), copy(L.mlp.θ), (L.trm.mac_train, L.mlp.mac_train))
end
# 既知 (π, s) 適応台本の入力: P = 真の置換行列、γ = 1、f̂_C = その期の真の f_C（時刻既知の台本）、κ ≡ 1（r1 と同一）
function known_trace(env::Env)
    Pπ = zeros(6, 6)
    for j in 1:6
        Pπ[CYCLES[env.world.pi][j], j] = 1.0
    end
    V, h = zeros(6, KMAX+1), zeros(6)
    pin = [PlanIn(expansions!(V, h, Pπ, env.oi[t], Ref(0)), 1.0, fC_true(t), 0.5, 0.0, 1.0, 1.0) for t in eachindex(env.oi)]
    Trace(pin, vec(copy(Pπ)), Float64[], (0, 0))
end
known_agent(env::Env) = (ag = Agent(); ag.q .= [env.world.s == 1 ? 1.0 : 0.0, env.world.s == 2 ? 1.0 : 0.0]; ag)

# 決定時点の展開の出どころ: 高速経路は PlanIn を読む、live 経路は THINK を選んだときだけ前向き 1 反復を計算する
mutable struct LiveSrc
    L::Learner
    V::Matrix{Float64}
    h::Vector{Float64}
    oi::Int
    k::Int
    mac::Base.RefValue{Int}
end
getex(pin::PlanIn, k::Int) = pin.ex[k+1]
function getex(s::LiveSrc, k::Int)
    if k == 0
        trm_reset!(s.V, s.h, INPUTS[s.oi])
    else
        @assert k == s.k + 1
        trm_step!(s.V, s.h, s.L.Pd, INPUTS[s.oi], k, s.mac)
    end
    s.k = k
    expansion(s.V, s.h, s.oi, k)
end
getpm(pin::PlanIn) = pin.pm
getpm(s::LiveSrc) = mlp_forward!(s.L.hid, s.L.mlp.θ, s.oi, s.mac)
getγ(pin::PlanIn) = pin.γ
getγ(s::LiveSrc) = colconf(s.L.Pd)
getfC(pin::PlanIn) = pin.fC
getfC(s::LiveSrc) = s.L.fC
getγm(pin::PlanIn) = pin.γm
getγm(s::LiveSrc) = s.L.γm
getκ(pin::PlanIn) = pin.κ
getκ(s::LiveSrc) = s.L.κ
getκm(pin::PlanIn) = pin.κm
getκm(s::LiveSrc) = s.L.κm

# 1 試行の精算と自律意思決定（probe_oracle は環境が返すプローブ観測。呼ぶだけで中身は読まない）
# 戻り値: (k, probe, obs, go)、c_base で死亡なら k = -1
function trial!(P::Purse, G::Policy, ag::Agent, src, probe_oracle::ProbeOracle, y::Int)
    debit_common!(P, EN.c_base)
    P.dead && return (-1, 0, 0, 0)
    k, pj, po, inferred = 0, 0, 0, false
    ex = getex(src, 0)
    pm = 0.5
    γ, fC = getγ(src), getfC(src)
    κ, κm = getκ(src), getκm(src)   # r2: 前試行末の値（試行内固定）
    while true
        if G.mlp
            p, u, r, cth = inferred ? 0.5 + κm * (pm - 0.5) : 0.5, inferred ? 0.0 : κm * 1.0, getγm(src), EN.c_mlp
            canthink = !inferred && affordable(P, :think, cth)
            forcethink = false
        else
            p0, u0, cth = predp(ex), ex[4], EN.c_think
            p, u = shrink(p0, u0, κ)
            r = k < KMAX ? think_r(k, γ, fC) : 0.0   # r1 と同一（κ の二重掛けなし）
            forcethink = k < G.kfix && affordable(P, :think, cth)
            canthink = k < G.kmax && u0 > TASK.u_eps && affordable(P, :think, cth)   # 生の u0 で判定（r1 と同じ打切り）
        end
        canp = pj == 0 && G.probe != 0 && affordable(P, :obs, EN.c_obs)
        canp_after = pj == 0 && G.probe != 0 && affordable_after_think(P, cth, EN.c_obs)
        a = if forcethink
            5
        elseif canp && forced_probe(ag)
            2 + forced_probe_pick(ag)
        else
            q = qvalues(p, u, r, cth, canthink, ag.q[1], ag.q[2], pj, po, canp, canp_after)
            G.probe == 2 && canp ? (q[3] >= q[4] ? 3 : 4) : choose(q)
        end
        if a == 5
            debit_dedicated!(P, :think, cth)
            if G.mlp
                pm = getpm(src)
                inferred = true
            else
                k += 1
                ex = getex(src, k)
            end
        elseif a == 3 || a == 4
            pj = G.probe == 3 && !forced_probe(ag) ? curious_pick(ag) : a - 2
            debit_dedicated!(P, :obs, EN.c_obs)
            po = probe_oracle(pj)
        else
            go = a == 1 ? 1 : -1
            go == y ? credit!(P, EN.Y) : debit_common!(P, EN.D)
            belief_update!(ag, pj, po, y)
            return (G.mlp ? Int(inferred) : k, pj, po, go)
        end
    end
end

struct Run
    endE::Int
    complete::Bool
    k::Vector{Int}       # 思考段数（MLP は推論 0/1）、死亡後は -1
    probe::Vector{Int}
    go::Vector{Int}
    mac::Vector{Int}     # 推論 MAC
    E::Vector{Int}       # 試行末の E_body
end
infer_mac(G::Policy, k::Int) = k <= 0 ? 0 : G.mlp ? BUDGET.mlp_mac : BUDGET.think_mac * k + BUDGET.readout_mac
function record!(rec, G::Policy, P::Purse, t::Int, r)
    rec.k[t], rec.probe[t], rec.go[t] = r[1], r[2], r[4]
    rec.mac[t] = infer_mac(G, r[1])
    rec.E[t] = P.body
end
blank(T::Int) = (k = fill(-1, T), probe = zeros(Int, T), go = zeros(Int, T), mac = zeros(Int, T), E = zeros(Int, T))
# 高速経路（Trace を読む）
function simulate(env::Env, tr::Trace, G::Policy; ag::Agent = Agent())
    T = length(env.oi)
    P = Purse(G.rho)
    rec = blank(T)
    for t in 1:T
        P.dead && break
        r = trial!(P, G, ag, tr.pin[t], env.oracle[t], env.y[t])
        record!(rec, G, P, t, r)
    end
    Run(P.body, !P.dead, rec.k, rec.probe, rec.go, rec.mac, rec.E)
end
# live 経路（学習込みで逐次、THINK のときだけ前向き計算）。死亡後も学習は続ける（行動非依存の学習則）
function live_episode(seed::Int, G::Policy; T::Int = T_ALL)
    env = make_env(seed; T = T)
    L = Learner(seed, G.mlp)
    ag = Agent()
    P = Purse(G.rho)
    rec = blank(T)
    mac = Ref(0)
    for t in 1:T
        if !P.dead
            src = LiveSrc(L, zeros(6, KMAX+1), zeros(6), env.oi[t], 0, mac)
            r = trial!(P, G, ag, src, env.oracle[t], env.y[t])
            record!(rec, G, P, t, r)
        end
        learn!(L, env.oi[t], env.y[t])
    end
    Run(P.body, !P.dead, rec.k, rec.probe, rec.go, rec.mac, rec.E), mac[]
end

end
