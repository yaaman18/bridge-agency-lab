module AT2PreCore
# Stage AT2 Step -1（S-AT2-PRE-CPC r1.1）: 財布なし推論型 CPC 決定論プレ検証。
# 隠れ 6-cycle π（120 通り）上で話し手 A が推論器で最初のマーク節点の属性 (g1, g2) の 2 軸分布を直接推し、その最尤 (ĝ1, ĝ2) を因子化 2 語
# PublicSignal(w1, w2) で聞き手 B へ送る。語彙は共通成否 1 bit（A）と B 自身の局所逆置換（B）だけで合意する。
# 個体間の受け渡しは PublicSignal のみ（ハード閾値 0、ソフト帯域レベル 1）。
using TOML

const phenomenal_claim = :not_certified
const config = TOML.parsefile(joinpath(@__DIR__, "at2_pre_predictions.toml"))
@assert Symbol(config["meta"]["phenomenal_claim"]) === phenomenal_claim
section(name) = (; (Symbol(k)=>v for (k,v) in config[name])...)
const TASK, TRAIN, CPC, BUDGET = section("task"), section("training"), section("cpc"), section("budget")
const GATES, SEEDS = section("gates"), section("seeds")
const predictions = config["predictions"]
const KMAX, NC = TASK.k_max, TASK.n_cycles
@assert CPC.b0 == 1 / 9 && CPC.beta_bal == 0.0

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

# ---- 有限課題（固定順の全列挙、6-cycle は AT1 と同一） ----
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
const PERMS3 = [Tuple(p)::NTuple{3,Int} for p in lexperms([1,2,3])]
# ラテン方陣 3 対角分割: 訓練・既見は L1 ∪ L2（非対角 6 組）、未見は主対角 D
const L1 = ((1,2), (2,3), (3,1))
const L2 = ((1,3), (3,2), (2,1))
const DIAG = ((1,1), (2,2), (3,3))
function make_xm()
    out = Tuple{Int,NTuple{3,Int}}[]
    for x0 in 1:6
        others = [v for v in 1:6 if v != x0]
        for i in 1:5, j in i+1:5, l in j+1:5
            push!(out, (x0, (others[i], others[j], others[l])))
        end
    end
    out
end
const XM = make_xm()

# A の局所観測（x0・マーク・マーク節点の属性）。π・v*・World を持たない
struct ObsA
    x0::Int
    m::NTuple{6,Bool}
    c1::NTuple{6,Int}
    c2::NTuple{6,Int}
end
# B の文脈（2 軸独立の 3 値置換）
struct CtxB
    s1::NTuple{3,Int}
    s2::NTuple{3,Int}
end
# 個体間の唯一の受け渡し（因子化は w ∈ 1..3 の 2 語、HOLISTIC_9 は (w, 0) で w ∈ 1..9）
struct PublicSignal
    w1::Int
    w2::Int
end
struct World
    pi::Int
end
function make_obs(xm::Tuple{Int,NTuple{3,Int}}, pairs::NTuple{3,NTuple{2,Int}}, perm::NTuple{3,Int})
    x0, M = xm
    lab(v, a) = (k = findfirst(==(v), M); k === nothing ? 0 : pairs[perm[k]][a])
    ObsA(x0, ntuple(v -> v in M, 6), ntuple(v -> lab(v, 1), 6), ntuple(v -> lab(v, 2), 6))
end
const TRAIN_INPUTS = [make_obs(xm, L, p) for xm in XM for L in (L1, L2) for p in PERMS3]
const UNSEEN_INPUTS = [make_obs(xm, DIAG, p) for xm in XM for p in PERMS3]
# 最初に当たるマーク節点 v* と到達距離 r（環境側）
function hit(π::NTuple{6,Int}, o::ObsA)
    v = o.x0
    for r in 1:5
        v = π[v]
        o.m[v] && return (r, v)
    end
    error("no terminal")
end
meaning(g1::Int, g2::Int) = 3 * (g1 - 1) + g2
unmeaning(m::Int) = ((m - 1) ÷ 3 + 1, (m - 1) % 3 + 1)
function argmax_first(v::AbstractVector{Float64})
    k = 1
    for i in 2:length(v)
        v[i] > v[k] && (k = i)
    end
    k
end

# BEGIN AGENTS（真の π・World・v* 由来の真の g は語彙更新へ入らない。個体間は PublicSignal のみ）
# ---- 共通: Adam と対称 L2（損失 + 0.5 λ_wd Σθ²、勾配 + λ_wd θ） ----
mutable struct Adam
    m::Vector{Float64}
    v::Vector{Float64}
    t::Int
end
Adam(n::Int) = Adam(zeros(n), zeros(n), 0)
function adam!(θ::Vector{Float64}, gr::Vector{Float64}, s::Adam)
    s.t += 1
    b1, b2 = TRAIN.beta1, TRAIN.beta2
    k1, k2 = 1.0 - b1^s.t, 1.0 - b2^s.t
    for i in eachindex(θ)
        s.m[i] = b1 * s.m[i] + (1.0 - b1) * gr[i]
        s.v[i] = b2 * s.v[i] + (1.0 - b2) * (gr[i] * gr[i])
        θ[i] -= TRAIN.lr * (s.m[i] / k1) / (sqrt(s.v[i] / k2) + TRAIN.adam_eps)
    end
    θ
end
function l2!(gr::Vector{Float64}, θ::Vector{Float64}, mac::Base.RefValue{Int})
    λ = TRAIN.l2_wd
    r = 0.0
    for i in eachindex(θ)
        r += θ[i] * θ[i]
        gr[i] += λ * θ[i]
    end
    mac[] += length(θ)
    0.5 * λ * r
end

# ---- TRM_SHARED: θ = vec(W)（6×6）、P = col_softmax(W)。再生バッファ（観測と自身の局所採餌結果 g*）は推論器の中に閉じる ----
mutable struct TRM
    θ::Vector{Float64}
    opt::Adam
    buf::Vector{ObsA}
    ys::Vector{NTuple{2,Int}}
    mac_train::Int
end
function col_softmax(θ::Vector{Float64})
    W = reshape(θ, 6, 6)
    P = similar(W)
    for j in 1:6
        mx = maximum(@view W[:, j])
        z = 0.0
        for i in 1:6
            P[i, j] = exp(W[i, j] - mx)
            z += P[i, j]
        end
        for i in 1:6
            P[i, j] /= z
        end
    end
    P
end
# 展開: k 段 × 36 MAC（TRM_SHARED は k = k_max = 3 で 108、FIXED_K1 は k = 1 で 36）。吸収/継続の振分けは選択（MAC なし）。
# h に吸収質量を書き、R/3 を返す（R: k 段で未到達の残存質量。和はバイアス同様に別計上）
function trm_forward!(V::Matrix{Float64}, h::Vector{Float64}, P::Matrix{Float64}, o::ObsA, k::Int, mac::Base.RefValue{Int})
    fill!(V, 0.0)
    fill!(h, 0.0)
    V[o.x0, 1] = 1.0
    for t in 1:k
        for i in 1:6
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
    end
    R = 0.0
    for i in 1:6
        R += V[i, k+1]
    end
    mac[] += k * 36
    R * (1.0 / 3.0)
end
# 2 軸属性読出し（2 × 6 = 12 MAC）: p[a] = Σ_{v∈M, c1(v)=a} h_v + R/3、p[3+a] = Σ_{v∈M, c2(v)=a} h_v + R/3
function trm_readout!(p::Vector{Float64}, h::Vector{Float64}, R3::Float64, o::ObsA, mac::Base.RefValue{Int})
    fill!(p, R3)
    for v in 1:6
        if o.m[v]
            p[o.c1[v]] += h[v]
            p[3 + o.c2[v]] += h[v]
        end
    end
    mac[] += 12
    p
end
# 3 クラス NLL（p を p_floor で下から切る。切った域は損失が定数なので勾配も 0）
active(q::Float64) = q > TRAIN.p_floor
nll(q::Float64) = -log(max(q, TRAIN.p_floor))
# バッファ平均の 2 軸 NLL（-log p1(g1*) - log p2(g2*)）の勾配（BPTT、k_max 段）を gr に書き、平均損失 + L2 を返す
function trm_grad!(gr::Vector{Float64}, θ::Vector{Float64}, obs::Vector{ObsA}, ys::Vector{NTuple{2,Int}}, mac::Base.RefValue{Int})
    P = col_softmax(θ)
    GP = zeros(6, 6)
    V, h, p = zeros(6, KMAX+1), zeros(6), zeros(6)
    gu, gv = zeros(6), zeros(6)
    loss = 0.0
    nb = length(obs)
    for n in 1:nb
        o, (g1, g2) = obs[n], ys[n]
        R3 = trm_forward!(V, h, P, o, KMAX, mac)
        trm_readout!(p, h, R3, o, mac)
        q1, q2 = p[g1], p[3 + g2]
        loss += nll(q1) + nll(q2)
        d1 = active(q1) ? -1.0 / q1 : 0.0
        d2 = active(q2) ? -1.0 / q2 : 0.0
        dR = (d1 + d2) * (1.0 / 3.0)
        for i in 1:6
            gv[i] = o.m[i] ? 0.0 : dR
        end
        for t in KMAX:-1:1
            for i in 1:6
                gu[i] = o.m[i] ? (o.c1[i] == g1 ? d1 : 0.0) + (o.c2[i] == g2 ? d2 : 0.0) : gv[i]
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
        mac[] += KMAX * 72 + 12
    end
    for j in 1:6
        d = 0.0
        for i in 1:6
            d += P[i, j] * GP[i, j]
        end
        for i in 1:6
            gr[i + 6(j-1)] = P[i, j] * (GP[i, j] - d) / nb
        end
    end
    mac[] += 72
    loss / nb + l2!(gr, θ, mac)
end
# 発話・評価時の (ĝ1, ĝ2): k 段展開 → 2 軸読出し → 各軸の最大（同点は最小添字）。
# k = 1（FIXED_K1）で 1 歩先が M に当たらなければ R/3 が全クラスに同じだけ乗る（真の P_π では全 3 クラス同点 → 添字 1、上界 11/15）
function trm_ghat(P::Matrix{Float64}, o::ObsA, k::Int, mac::Base.RefValue{Int})
    h, p = zeros(6), zeros(6)
    R3 = trm_forward!(zeros(6, KMAX+1), h, P, o, k, mac)
    trm_readout!(p, h, R3, o, mac)
    (argmax_first(@view p[1:3]), argmax_first(@view p[4:6]))
end

# ---- 非再帰の対照（NONREC_MLP_120 / LIN_ORACLE / NONREC_MLP_ONEHOT_240）: 入力 nin → 隠れ H の ReLU（H = 0 は線形）→ 6 ロジット ----
# 出力は軸 1（z[1:3]）と軸 2（z[4:6]）の 3 クラス softmax。推論 MAC は積和だけ（バイアス加算は全群共通で別計上）:
# MLP120 = 18*5 + 5*6 = 120、LIN = 18*6 = 108、MLP240 = 42*5 + 5*6 = 240。
# θ = [W1(H×nin) ; b1(H) ; W2(6×H) ; b2(6)]、H = 0 は [W(6×nin) ; b(6)]
mutable struct MLP
    θ::Vector{Float64}
    opt::Adam
    buf::Vector{ObsA}
    ys::Vector{NTuple{2,Int}}
    mac_train::Int
    nin::Int
    H::Int
end
net_size(nin::Int, H::Int) = H == 0 ? 6nin + 6 : H * nin + H + 6H + 6
# 入力 18 次元: one-hot(x0) 6 ＋ c1(v) ∈ 0..3 の 6 ＋ c2(v) ∈ 0..3 の 6（非マーク 0、無損失）。
# 入力 42 次元: one-hot(x0) 6 ＋ 節点別 c1 の one-hot 18 ＋ 節点別 c2 の one-hot 18（非マーク全 0）
function feat!(x::Vector{Float64}, o::ObsA)
    fill!(x, 0.0)
    x[o.x0] = 1.0
    for v in 1:6
        if length(x) == 18
            x[6 + v] = Float64(o.c1[v])
            x[12 + v] = Float64(o.c2[v])
        elseif o.m[v]
            x[6 + 3(v-1) + o.c1[v]] = 1.0
            x[24 + 3(v-1) + o.c2[v]] = 1.0
        end
    end
    x
end
function net_forward!(hid::Vector{Float64}, z::Vector{Float64}, θ::Vector{Float64}, x::Vector{Float64}, H::Int, mac::Base.RefValue{Int})
    nin = length(x)
    if H == 0
        for k in 1:6
            a = θ[6nin + k]
            for j in 1:nin
                a += θ[k + 6(j-1)] * x[j]
            end
            z[k] = a
        end
        mac[] += 6nin
        return z
    end
    o1, o2 = H * nin, H * nin + H
    for i in 1:H
        a = θ[o1 + i]
        for j in 1:nin
            a += θ[i + H * (j-1)] * x[j]
        end
        hid[i] = a > 0.0 ? a : 0.0
    end
    for k in 1:6
        a = θ[o2 + 6H + k]
        for i in 1:H
            a += θ[o2 + k + 6(i-1)] * hid[i]
        end
        z[k] = a
    end
    mac[] += nin * H + 6H
    z
end
function lse3(z::Vector{Float64}, off::Int)
    mx = max(z[off+1], z[off+2], z[off+3])
    mx + log(exp(z[off+1] - mx) + exp(z[off+2] - mx) + exp(z[off+3] - mx))
end
function net_grad!(gr::Vector{Float64}, θ::Vector{Float64}, obs::Vector{ObsA}, ys::Vector{NTuple{2,Int}}, nin::Int, H::Int, mac::Base.RefValue{Int})
    fill!(gr, 0.0)
    x, hid, z, dz = zeros(nin), zeros(max(H, 1)), zeros(6), zeros(6)
    o1, o2 = H * nin, H * nin + H
    loss = 0.0
    nb = length(obs)
    for n in 1:nb
        feat!(x, obs[n])
        g1, g2 = ys[n]
        net_forward!(hid, z, θ, x, H, mac)
        s1, s2 = lse3(z, 0), lse3(z, 3)
        loss += (s1 - z[g1]) + (s2 - z[3 + g2])
        for k in 1:3
            dz[k] = exp(z[k] - s1) - (k == g1 ? 1.0 : 0.0)
            dz[3 + k] = exp(z[3 + k] - s2) - (k == g2 ? 1.0 : 0.0)
        end
        if H == 0
            for k in 1:6
                gr[6nin + k] += dz[k]
                for j in 1:nin
                    gr[k + 6(j-1)] += dz[k] * x[j]
                end
            end
            mac[] += 6nin
            continue
        end
        for k in 1:6
            gr[o2 + 6H + k] += dz[k]
        end
        for i in 1:H
            gh = 0.0
            for k in 1:6
                gr[o2 + k + 6(i-1)] += dz[k] * hid[i]
                gh += θ[o2 + k + 6(i-1)] * dz[k]
            end
            hid[i] > 0.0 || (gh = 0.0)
            gr[o1 + i] += gh
            for j in 1:nin
                gr[i + H * (j-1)] += gh * x[j]
            end
        end
        mac[] += nin * H + 12H
    end
    for i in eachindex(gr)
        gr[i] /= nb
    end
    loss / nb + l2!(gr, θ, mac)
end
function net_ghat(θ::Vector{Float64}, nin::Int, H::Int, o::ObsA, mac::Base.RefValue{Int})
    z = net_forward!(zeros(max(H, 1)), zeros(6), θ, feat!(zeros(nin), o), H, mac)
    (argmax_first(@view z[1:3]), argmax_first(@view z[4:6]))
end
function train!(L::Union{TRM,MLP})
    gr = zeros(length(L.θ))
    mac = Ref(0)
    for _ in 1:TRAIN.steps_per_trial
        L isa TRM ? trm_grad!(gr, L.θ, L.buf, L.ys, mac) : net_grad!(gr, L.θ, L.buf, L.ys, L.nin, L.H, mac)
        adam!(L.θ, gr, L.opt)
    end
    L.mac_train += mac[]
    L
end

# ---- 話し手 A の語彙（因子化: U[d] は 3×3、HOLISTIC_9: U[1] は 9×9）。発話履歴は自身の (ĝ, w, π_A) だけ ----
mutable struct VocabA
    U::Vector{Matrix{Float64}}
    b::Float64
    frozen::Bool
    last_g_hat::NTuple{2,Int}
    last_w::NTuple{2,Int}
    last_p::Vector{Vector{Float64}}
end
# 話し手 A: 推論器 ＋ 語彙 ＋ A 独立の乱数だけを持つ（B・World・文脈 σ を持たない）
mutable struct AgentA
    reasoner::Union{TRM,MLP}
    k::Int          # 発話・評価時の展開段数（TRM_SHARED: k_max、FIXED_K1: 1、MLP: 0）
    voc::VocabA
    rng::SplitMix64
    seed::UInt64
end
# 聞き手 B: 語彙カウント ＋ B 独立の乱数だけを持つ（A・World・x0・M・v* を持たない）
mutable struct AgentB
    C::Vector{Matrix{Float64}}
    rng::SplitMix64
    seed::UInt64
end
const A_XOR = 0x243f6a8885a308d3
const B_XOR = 0x13198a2e03707344
seed_a(seed::Int) = UInt64(seed) ⊻ A_XOR
seed_b(seed::Int) = UInt64(seed) ⊻ B_XOR
# kind ∈ (:trm, :k1, :mlp, :lin, :mlp240, :holistic, :frozen)。非再帰の対照は (入力次元, 隠れ, 初期化幅)
const NETS = Dict(:mlp => (18, TRAIN.mlp_hidden, TRAIN.mlp_init_scale), :lin => (18, 0, TRAIN.lin_init_scale),
                  :mlp240 => (42, TRAIN.mlp_hidden, TRAIN.mlp240_init_scale))
function AgentA(seed::Int, kind::Symbol)
    s = seed_a(seed)
    rng = SplitMix64(s)
    if haskey(NETS, kind)
        nin, H, sc = NETS[kind]
        n = net_size(nin, H)
        θ = [sc * (2.0 * unif!(rng) - 1.0) for _ in 1:n]
        L = MLP(θ, Adam(n), ObsA[], NTuple{2,Int}[], 0, nin, H)
    else
        θ = [TRAIN.trm_init_scale * (2.0 * unif!(rng) - 1.0) for _ in 1:36]
        L = TRM(θ, Adam(36), ObsA[], NTuple{2,Int}[], 0)
    end
    k = kind === :k1 ? 1 : haskey(NETS, kind) ? 0 : KMAX
    nw = kind === :holistic ? 9 : 3
    U = kind === :holistic ? [zeros(9, 9)] : [zeros(3, 3), zeros(3, 3)]
    voc = VocabA(U, CPC.b0, kind === :frozen, (0, 0), (0, 0), [zeros(nw) for _ in U])
    AgentA(L, k, voc, rng, s)
end
function AgentB(seed::Int, holistic::Bool)
    s = seed_b(seed)
    C = holistic ? [fill(CPC.cB_init, 9, 9)] : [fill(CPC.cB_init, 3, 3), fill(CPC.cB_init, 3, 3)]
    AgentB(C, SplitMix64(s), s)
end
function softmax_row(U::Matrix{Float64}, row::Int)
    n = size(U, 2)
    mx = maximum(@view U[row, :])
    p = zeros(n)
    z = 0.0
    for j in 1:n
        p[j] = exp(U[row, j] - mx)
        z += p[j]
    end
    for j in 1:n
        p[j] /= z
    end
    p
end
function sample!(rng::SplitMix64, p::Vector{Float64})
    u = unif!(rng)
    c = 0.0
    for j in eachindex(p)
        c += p[j]
        u < c && return j
    end
    length(p)
end
function infer_ghat(A::AgentA, o::ObsA, mac::Base.RefValue{Int})
    L = A.reasoner
    L isa MLP ? net_ghat(L.θ, L.nin, L.H, o, mac) : trm_ghat(col_softmax(L.θ), o, A.k, mac)
end
# 発話: 自身の推論器の 2 軸分布の最尤 (ĝ1, ĝ2) を各軸の語彙で語にする。訓練はサンプル、評価は貪欲（同点は最小添字）で履歴を残さない
function speak(A::AgentA, o::ObsA; greedy::Bool)
    gh = infer_ghat(A, o, Ref(0))
    V = A.voc
    holistic = length(V.U) == 1
    rows = holistic ? (meaning(gh[1], gh[2]), 0) : gh
    if greedy
        ws = ntuple(d -> d <= length(V.U) ? argmax_first(V.U[d][rows[d], :]) : 0, 2)
    else
        ps = [softmax_row(V.U[d], rows[d]) for d in eachindex(V.U)]
        ws = ntuple(d -> d <= length(ps) ? sample!(A.rng, ps[d]) : 0, 2)
        V.last_g_hat, V.last_w, V.last_p = gh, ws, ps
    end
    PublicSignal(ws[1], ws[2])
end
# A の語彙更新: 入力は共通 1 bit r_succ と自身の発話履歴だけ（adv → 方策勾配 → ベースライン → 減衰の順）
update_vocab_a!(A::AgentA, r_succ::Int) = (vocab_step!(A.voc, r_succ); A)
function vocab_step!(V::VocabA, r_succ::Int)
    (r_succ == 0 || r_succ == 1) || error("r_succ must be 1 bit")
    V.frozen && return V
    adv = r_succ - V.b
    holistic = length(V.U) == 1
    for d in eachindex(V.U)
        row = holistic ? meaning(V.last_g_hat[1], V.last_g_hat[2]) : V.last_g_hat[d]
        p = V.last_p[d]
        for j in 1:size(V.U[d], 2)
            V.U[d][row, j] += CPC.lr_A * adv * ((j == V.last_w[d] ? 1.0 : 0.0) - p[j])
        end
    end
    V.b = (1.0 - CPC.alpha_b) * V.b + CPC.alpha_b * r_succ
    for d in eachindex(V.U)
        V.U[d] .*= CPC.u_decay
    end
    V
end
# A の推論器更新: 自身の局所採餌結果 g* = (g1*, g2*) は推論器（再生バッファ）だけに入る。語彙には触れない
function update_reasoner_a!(A::AgentA, o::ObsA, g_star::NTuple{2,Int})
    L = A.reasoner
    push!(L.buf, o)
    push!(L.ys, g_star)
    train!(L)
    A
end
# B の復号: 訓練は argmax（同点は B の独立乱数で一様）、評価は貪欲（同点は最小添字）
function pick_row(B::AgentB, C::Matrix{Float64}, w::Int, greedy::Bool)
    row = @view C[w, :]
    greedy && return argmax_first(row)
    mx = maximum(row)
    ties = findall(==(mx), row)
    length(ties) == 1 ? ties[1] : ties[pick!(B.rng, length(ties))]
end
function decode_b(B::AgentB, sig::PublicSignal, greedy::Bool)
    length(B.C) == 1 && return unmeaning(pick_row(B, B.C[1], sig.w1, greedy))
    (pick_row(B, B.C[1], sig.w1, greedy), pick_row(B, B.C[2], sig.w2, greedy))
end
function act_b(B::AgentB, sig::PublicSignal, ctx::CtxB; greedy::Bool)
    gb = decode_b(B, sig, greedy)
    (ctx.s1[gb[1]], ctx.s2[gb[2]])
end
# B の局所逆置換: 自身の文脈と自身の行動正解 y* から (g1, g2) を戻す（A へは戻さない）
b_local(ctx::CtxB, y::NTuple{2,Int}) = (findfirst(==(y[1]), ctx.s1), findfirst(==(y[2]), ctx.s2))
function update_vocab_b!(B::AgentB, sig::PublicSignal, g_local::NTuple{2,Int})
    for C in B.C
        C .*= CPC.b_decay
    end
    if length(B.C) == 1
        B.C[1][sig.w1, meaning(g_local[1], g_local[2])] += 1.0
    else
        B.C[1][sig.w1, g_local[1]] += 1.0
        B.C[2][sig.w2, g_local[2]] += 1.0
    end
    B
end
# END AGENTS

# ---- 環境と実験群（同一シードで環境列は全群共通。A・B は各自の独立乱数） ----
# 主 1 + 主対照 4（FIXED_K1, NONREC_MLP_120, HOLISTIC_9, A_FROZEN_VOCAB）+ 参考 3（AT2_JOINT, LIN_ORACLE, NONREC_MLP_ONEHOT_240）
const GROUPS = (:AT2_2STAGE, :AT2_JOINT, :FIXED_K1, :NONREC_MLP_120, :HOLISTIC_9, :A_FROZEN_VOCAB, :LIN_ORACLE, :NONREC_MLP_ONEHOT_240)
const KIND = Dict(:AT2_2STAGE => :trm, :AT2_JOINT => :trm, :FIXED_K1 => :k1, :NONREC_MLP_120 => :mlp, :HOLISTIC_9 => :holistic,
                  :A_FROZEN_VOCAB => :frozen, :LIN_ORACLE => :lin, :NONREC_MLP_ONEHOT_240 => :mlp240)
const CTX_ID = CtxB((1, 2, 3), (1, 2, 3))
const EVAL_BAND = SEEDS.eval_start:SEEDS.eval_end
function draw_trial!(rng::SplitMix64)
    xm = XM[pick!(rng, length(XM))]
    L = pick!(rng, 2) == 1 ? L1 : L2
    p = PERMS3[pick!(rng, 6)]
    s1, s2 = PERMS3[pick!(rng, 6)], PERMS3[pick!(rng, 6)]
    make_obs(xm, L, p), CtxB(s1, s2)
end
truth(o::ObsA, v::Int) = (o.c1[v], o.c2[v])

# 評価（全更新停止・貪欲）。speakf(o) -> PublicSignal、actf(sig, ctx) -> (a1, a2)
function eval_inputs(speakf, actf, π::NTuple{6,Int}, inputs::Vector{ObsA}; ctx::CtxB = CTX_ID)
    hits, hr, nr = 0, zeros(Int, 3), zeros(Int, 3)
    for o in inputs
        r, v = hit(π, o)
        g = truth(o, v)
        a = actf(speakf(o), ctx)
        ok = a == (ctx.s1[g[1]], ctx.s2[g[2]])
        hits += ok
        hr[r] += ok
        nr[r] += 1
    end
    (hits = hits, hits_r = hr, n_r = nr)
end
# 軸別遮断: 軸 d の語を 1..3 の全 3 語に置き換えて平均（正答数は 3×入力数のうち）
function eval_mask(speakf, actf, π::NTuple{6,Int}, inputs::Vector{ObsA}, d::Int)
    ax = zeros(Int, 2)
    for o in inputs
        g = truth(o, hit(π, o)[2])
        sig = speakf(o)
        for w in 1:3
            a = actf(d == 1 ? PublicSignal(w, sig.w2) : PublicSignal(sig.w1, w), CTX_ID)
            ax[1] += a[1] == g[1]
            ax[2] += a[2] == g[2]
        end
    end
    (ax[1], ax[2])
end
greedy_speaker(A::AgentA) = o -> speak(A, o; greedy = true)
greedy_actor(B::AgentB) = (s, c) -> act_b(B, s, c; greedy = true)
injective(A::AgentA) = length(A.voc.U) == 1 ? (false, false) :
    ntuple(d -> sort([argmax_first(A.voc.U[d][g, :]) for g in 1:3]) == [1, 2, 3], 2)
enc(A::AgentA, d::Int, g::Int) = argmax_first(A.voc.U[d][g, :])
dec(B::AgentB, d::Int, w::Int) = argmax_first(B.C[d][w, :])
# 異ペアの語彙が偶然完全一致（両軸とも dec_B ∘ enc_A が恒等）
dialect_match(A::AgentA, B::AgentB) = length(A.voc.U) == 2 && length(B.C) == 2 &&
    all(dec(B, d, enc(A, d, g)) == g for d in 1:2, g in 1:3)
function reasoner_hits(A::AgentA, π::NTuple{6,Int}, inputs::Vector{ObsA})
    n = 0
    for o in inputs
        n += infer_ghat(A, o, Ref(0)) == truth(o, hit(π, o)[2])
    end
    n
end
function evaluate(A::AgentA, B::AgentB, π::NTuple{6,Int})
    sp, ac = greedy_speaker(A), greedy_actor(B)
    un = eval_inputs(sp, ac, π, UNSEEN_INPUTS)
    se = eval_inputs(sp, ac, π, TRAIN_INPUTS)
    fac = length(A.voc.U) == 2
    m1 = fac ? eval_mask(sp, ac, π, UNSEEN_INPUTS, 1) : (0, 0)
    m2 = fac ? eval_mask(sp, ac, π, UNSEEN_INPUTS, 2) : (0, 0)
    (unseen = un.hits, unseen_r = un.hits_r, n_r = un.n_r, seen = se.hits, mask1 = m1, mask2 = m2,
     inj = injective(A), ghat_unseen = reasoner_hits(A, π, UNSEEN_INPUTS))
end

# 1 群 1 シード（N1 + N2 試行）。2 期制は第 1 期 N1 で推論器のみ、第 2 期 N2 で推論器を凍結し CPC。AT2_JOINT は全試行で両方
function run_group(seed::Int, group::Symbol)
    seed in EVAL_BAND && error("EVAL band is locked")
    rng = SplitMix64(UInt64(seed))
    w = World(pick!(rng, NC))
    π = CYCLES[w.pi]
    kind = KIND[group]
    A, B = AgentA(seed, kind), AgentB(seed, kind === :holistic)
    joint = group === :AT2_JOINT
    N1, T = TASK.N1, TASK.N1 + TASK.N2
    rewards = Int[]
    sigs = Set{NTuple{2,Int}}()
    θ1 = copy(A.reasoner.θ)
    for t in 1:T
        o, ctx = draw_trial!(rng)
        g = truth(o, hit(π, o)[2])
        if joint || t > N1
            sig = speak(A, o; greedy = false)
            push!(sigs, (sig.w1, sig.w2))
            a = act_b(B, sig, ctx; greedy = false)
            y = (ctx.s1[g[1]], ctx.s2[g[2]])
            r = Int(a == y)
            push!(rewards, r)
            update_vocab_a!(A, r)
            update_vocab_b!(B, sig, b_local(ctx, y))
        end
        (joint || t <= N1) && update_reasoner_a!(A, o, g)
        t == N1 && (θ1 = copy(A.reasoner.θ))
    end
    ev = evaluate(A, B, π)
    (; group, seed, world = w, A, B, rewards, θ1, θend = copy(A.reasoner.θ), sigs, ev...)
end
run_seed(seed::Int) = Dict(g => run_group(seed, g) for g in GROUPS)

end
