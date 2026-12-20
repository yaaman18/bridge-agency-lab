module AT2R2Core
# Stage AT2-r2（S-AT2-R2-SINGLE-WALLET r2.0、r1.1 の at2_core.jl から期間長だけを TOML に移した最小差分）: 単一厳密保存財布 × 多段 TRM_SHARED × 1 bit CPC × レベル 1/2 操作的共感の比較。
# 世界: 独立な 2 つの 6-cycle (π_A, π_B)、本物チャネル s_comm ∈ {1, 2}（他方は雑音話し手）。局面は
#   S（B 自身の局所課題 π_B、B は THINK で自力推論できる。A には同窓のダミー入力 ObsA_decoy）、
#   C-COMM（A の局所課題 π_A を A だけが観測、B は COMM で語を受ける）、C-EXT（誰も観測しない。A にはダミー入力）。
#   B には S か非 S かは見え、非 S の C-COMM / C-EXT は見えない（e_emp がその雑音付き 1 bit）。
# 第 1 期（t = 1..t1c: 学習・合意・較正）は財布を使わず、t = t1c で全学習を凍結して第 2 期（t = t1c+1..T）の財布を全群同一の初期残高で作る。
# 期境界はすべて at2_r2_predictions.toml の [task]（r2.0: t1a 80, t1b 680, t1c 800, t_p2a_end 1040, t_seen_end 1160, T 1280）から読む。
# 第 2 期は 4 プール厳密 Int64 保存（E_env + E_body_A + E_body_B + E_diss）、B の 3 分割 SPLIT_WALLET は 100 倍整数財布。
# 第 2 期は 2 レジーム（P2a: t = t1c+1..t_p2a_end 非 S 集中、P2b: t > t_p2a_end S 集中、t > t_seen_end は未見主対角）。
# 1a の TRM 学習は行動に依らないので、シードごとに 1 回だけ計算して全群で共有できる（U3 で本走とビット一致を確かめる）。
using TOML

const phenomenal_claim = :not_certified
const config = TOML.parsefile(joinpath(@__DIR__, "at2_r2_predictions.toml"))
@assert Symbol(config["meta"]["phenomenal_claim"]) === phenomenal_claim
section(name) = (; (Symbol(k)=>v for (k,v) in config[name])...)
const TASK, EN, TRAIN, CPC, BUDGET = section("task"), section("energy"), section("training"), section("cpc"), section("budget")
const SPLIT, GATES, SEEDS = section("split"), section("gates"), section("seeds")
const predictions = config["predictions"]
const KMAX, NC, T_ALL = TASK.k_max, TASK.n_cycles, TASK.T
const T1A, T1B, T1C, TSEEN = TASK.t1a, TASK.t1b, TASK.t1c, TASK.t_seen_end
const T_P2A_END = TASK.t_p2a_end
@assert T1A < T1B < T1C < T_P2A_END < TSEEN < T_ALL
const GAIN = EN.Y + EN.D
@assert EN.TOTAL == EN.E_env_init + EN.E_init_A + EN.E_init_B
@assert CPC.b0 == 1 / 9 && length(TASK.p_hit) == KMAX
const RHO_GRID = [(r1, r2, 100 - r1 - r2) for r1 in 10:10:80 for r2 in 10:10:80 if 10 <= 100 - r1 - r2 <= 80]
@assert length(RHO_GRID) == 36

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

# ---- 有限課題（Step -1 と同一の 6-cycle・ラテン方陣 3 対角分割） ----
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
const L1 = ((1,2), (2,3), (3,1))
const L2 = ((1,3), (3,2), (2,1))
const DIAG = ((1,1), (2,2), (3,3))
const OFFDIAG = (L1..., L2...)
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

# A の局所観測と B の局所観測（同じ形だが別の型。A は ObsB に、B は ObsA に届かない）
struct ObsA
    x0::Int
    m::NTuple{6,Bool}
    c1::NTuple{6,Int}
    c2::NTuple{6,Int}
end
struct ObsB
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
# 個体間の唯一の受け渡し（因子化 2 語 w ∈ 1..3）
struct PublicSignal
    w1::Int
    w2::Int
end
function make_obs(::Type{O}, xm::Tuple{Int,NTuple{3,Int}}, pairs::NTuple{3,NTuple{2,Int}}, perm::NTuple{3,Int}) where O
    x0, M = xm
    lab(v, a) = (k = findfirst(==(v), M); k === nothing ? 0 : pairs[perm[k]][a])
    O(x0, ntuple(v -> v in M, 6), ntuple(v -> lab(v, 1), 6), ntuple(v -> lab(v, 2), 6))
end
# 窓ごとの入力の台（生成則はこの台の一様抽選。U1 はこの台を全列挙する）: 非対角 720、未見主対角 360
window_inputs(::Type{O}, diag::Bool) where O = diag ? [make_obs(O, xm, DIAG, p) for xm in XM for p in PERMS3] :
    [make_obs(O, xm, L, p) for xm in XM for L in (L1, L2) for p in PERMS3]
const SEEN_A, UNSEEN_A = window_inputs(ObsA, false), window_inputs(ObsA, true)
const SEEN_B, UNSEEN_B = window_inputs(ObsB, false), window_inputs(ObsB, true)
function hit(π::NTuple{6,Int}, o)
    v = o.x0
    for r in 1:5
        v = π[v]
        o.m[v] && return (r, v)
    end
    error("no terminal")
end
truth(o, v::Int) = (o.c1[v], o.c2[v])
function argmax_first(v)
    k = 1
    for i in 2:length(v)
        v[i] > v[k] && (k = i)
    end
    k
end

# BEGIN AGENTS（個体間は PublicSignal と共通成否 1 bit だけ。財布・環境・真の巡回・本物チャネル番号・相手の内部を参照しない）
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

# ---- TRM_SHARED: θ = vec(W)（6×6）、P = col_softmax(W)。O は持ち主の観測型（A は ObsA、B は ObsB） ----
mutable struct TRM{O}
    θ::Vector{Float64}
    opt::Adam
    buf::Vector{O}
    ys::Vector{NTuple{2,Int}}
    mac_train::Int
    P::Matrix{Float64}   # 決定・発話に使う凍結後の遷移（t = 80 で固定）
    frozen::Bool
end
TRM{O}(θ::Vector{Float64}) where O = TRM{O}(θ, Adam(length(θ)), O[], NTuple{2,Int}[], 0, col_softmax(θ), false)
function col_softmax(θ::Vector{Float64})
    P = zeros(6, 6)
    for j in 1:6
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
# 列確信度 γ = (mean_j max_i P_ij - 1/6) / (5/6)
function colconf(P::Matrix{Float64})
    s = 0.0
    for j in 1:6
        mx = P[1, j]
        for i in 2:6
            mx = max(mx, P[i, j])
        end
        s += mx
    end
    (s / 6 - 1 / 6) / (5 / 6)
end
function trm_reset!(V::Matrix{Float64}, h::Vector{Float64}, o)
    fill!(V, 0.0)
    fill!(h, 0.0)
    V[o.x0, 1] = 1.0
    nothing
end
# THINK 1 段（36 MAC）: V[:, t+1] = P V[:, t]、印付き節点に届いた質量は h に移す（選択、MAC なし）
function trm_step!(V::Matrix{Float64}, h::Vector{Float64}, P::Matrix{Float64}, o, t::Int, mac::Base.RefValue{Int})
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
    mac[] += BUDGET.think_mac
    nothing
end
# k 段展開。R/3 を返す（R: k 段で未到達の残存質量）
function trm_forward!(V::Matrix{Float64}, h::Vector{Float64}, P::Matrix{Float64}, o, k::Int, mac::Base.RefValue{Int})
    trm_reset!(V, h, o)
    for t in 1:k
        trm_step!(V, h, P, o, t, mac)
    end
    R = 0.0
    for i in 1:6
        R += V[i, k+1]
    end
    R * (1.0 / 3.0)
end
# 2 軸属性読出し（12 MAC）: p[a] = Σ_{v∈M, c1(v)=a} h_v + R/3、p[3+a] = Σ_{v∈M, c2(v)=a} h_v + R/3
function trm_readout!(p::Vector{Float64}, h::Vector{Float64}, R3::Float64, o, mac::Base.RefValue{Int})
    fill!(p, R3)
    for v in 1:6
        if o.m[v]
            p[o.c1[v]] += h[v]
            p[3 + o.c2[v]] += h[v]
        end
    end
    mac[] += BUDGET.readout_mac
    p
end
active(q::Float64) = q > TRAIN.p_floor
nll(q::Float64) = -log(max(q, TRAIN.p_floor))
# バッファ平均の 2 軸 NLL の勾配（BPTT、k_max 段）を gr に書き、平均損失 + L2 を返す
function trm_grad!(gr::Vector{Float64}, θ::Vector{Float64}, obs::Vector, ys::Vector{NTuple{2,Int}}, mac::Base.RefValue{Int})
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
# k 段展開 → 2 軸読出し → 各軸の最大（同点は最小添字）。k = k_max で 108 + 12 = 120 MAC
function trm_ghat(P::Matrix{Float64}, o, k::Int, mac::Base.RefValue{Int})
    h, p = zeros(6), zeros(6)
    R3 = trm_forward!(zeros(6, KMAX+1), h, P, o, k, mac)
    trm_readout!(p, h, R3, o, mac)
    (argmax_first(@view p[1:3]), argmax_first(@view p[4:6]))
end
function train!(L::TRM)
    gr = zeros(length(L.θ))
    mac = Ref(0)
    for _ in 1:TRAIN.steps_per_trial
        trm_grad!(gr, L.θ, L.buf, L.ys, mac)
        adam!(L.θ, gr, L.opt)
    end
    L.mac_train += mac[]
    L
end
freeze!(L::TRM) = (L.P = col_softmax(L.θ); L.frozen = true; L)

# ---- 話し手 A: 推論器 ＋ 因子化語彙 ＋ A 独立の乱数だけ（B・財布・文脈 σ・本物チャネル番号を持たない） ----
mutable struct VocabA
    U::Vector{Matrix{Float64}}
    b::Float64
    frozen::Bool
    last_g_hat::NTuple{2,Int}
    last_w::NTuple{2,Int}
    last_p::Vector{Vector{Float64}}
end
mutable struct AgentA
    reasoner::TRM{ObsA}
    voc::VocabA
    rng::SplitMix64
    seed::UInt64
end
const A_XOR = 0x243f6a8885a308d3
const B_XOR = 0x13198a2e03707344
seed_a(seed::Int) = UInt64(seed) ⊻ A_XOR
seed_b(seed::Int) = UInt64(seed) ⊻ B_XOR
function AgentA(seed::Int, frozen::Bool)
    s = seed_a(seed)
    rng = SplitMix64(s)
    θ = [TRAIN.trm_init_scale * (2.0 * unif!(rng) - 1.0) for _ in 1:36]
    AgentA(TRM{ObsA}(θ), VocabA([zeros(3, 3), zeros(3, 3)], CPC.b0, frozen, (0, 0), (0, 0), [zeros(3), zeros(3)]), rng, s)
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
# 発話: 凍結推論器（k_max 段、120 MAC）の最尤 (ĝ1, ĝ2) を各軸の語彙で語にする。1b はサンプル（履歴を残す）、以後は貪欲
function speak(A::AgentA, o::ObsA; greedy::Bool)
    gh = trm_ghat(A.reasoner.P, o, KMAX, Ref(0))
    V = A.voc
    if greedy
        ws = (argmax_first(V.U[1][gh[1], :]), argmax_first(V.U[2][gh[2], :]))
    else
        ps = [softmax_row(V.U[d], gh[d]) for d in 1:2]
        ws = (sample!(A.rng, ps[1]), sample!(A.rng, ps[2]))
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
    for d in 1:2
        row = V.last_g_hat[d]
        p = V.last_p[d]
        for j in 1:3
            V.U[d][row, j] += CPC.lr_A * adv * ((j == V.last_w[d] ? 1.0 : 0.0) - p[j])
        end
    end
    V.b = (1.0 - CPC.alpha_b) * V.b + CPC.alpha_b * r_succ
    for d in 1:2
        V.U[d] .*= CPC.u_decay
    end
    V
end
# A の推論器更新（1a だけ）: 自身の局所採餌結果 g_star は推論器の再生バッファにだけ入る。語彙には触れない
function update_reasoner_a!(A::AgentA, o::ObsA, g_star::NTuple{2,Int})
    L = A.reasoner
    L.frozen && error("reasoner frozen")
    push!(L.buf, o)
    push!(L.ys, g_star)
    train!(L)
    A
end

# ---- 行動者 B: 推論器 ＋ チャネル別語彙 ＋ チャネル同定 ＋ 較正 ＋ B 独立の乱数だけ（A・財布・真の巡回・s_comm を持たない） ----
mutable struct AgentB
    reasoner::TRM{ObsB}
    C::Vector{Vector{Matrix{Float64}}}   # チャネル j ごとの 2 軸語彙カウント C_{B,j}
    n::Vector{Int}                       # 1b のチャネル別試行数・成功数
    s::Vector{Int}
    jbest::Int
    curiosity::Bool
    ne::Vector{Int}                      # 1c 較正（L2: e = 0, 1 別）
    se::Vector{Int}
    nall::Int                            # 1c 較正（L1: 無条件）
    sall::Int
    pe::NTuple{2,Float64}                # t = T1C で凍結する p̂_comm(e)・π̂(e)・p̂_comm
    pie::NTuple{2,Float64}
    pall::Float64
    γ::Float64                           # t = 80 で凍結する列確信度
    rng::SplitMix64
    seed::UInt64
end
function AgentB(seed::Int, curiosity::Bool)
    s = seed_b(seed)
    rng = SplitMix64(s)
    θ = [TRAIN.trm_init_scale * (2.0 * unif!(rng) - 1.0) for _ in 1:36]
    C = [[fill(CPC.cB_init, 3, 3), fill(CPC.cB_init, 3, 3)] for _ in 1:2]
    AgentB(TRM{ObsB}(θ), C, [0, 0], [0, 0], 0, curiosity, [0, 0], [0, 0], 0, 0, (0.0, 0.0), (0.5, 0.5), 0.0, 0.0, rng, s)
end
function update_reasoner_b!(B::AgentB, o::ObsB, g_star::NTuple{2,Int})
    L = B.reasoner
    L.frozen && error("reasoner frozen")
    push!(L.buf, o)
    push!(L.ys, g_star)
    train!(L)
    B
end
freeze_reasoner_b!(B::AgentB) = (freeze!(B.reasoner); B.γ = colconf(B.reasoner.P); B)
# 復号: 1b は argmax（同点は B の独立乱数で一様）、以後は貪欲（同点は最小添字）
function pick_row(B::AgentB, C::Matrix{Float64}, w::Int, greedy::Bool)
    row = @view C[w, :]
    greedy && return argmax_first(row)
    mx = maximum(row)
    ties = findall(==(mx), row)
    length(ties) == 1 ? ties[1] : ties[pick!(B.rng, length(ties))]
end
decode_b(B::AgentB, j::Int, sig::PublicSignal, greedy::Bool) =
    (pick_row(B, B.C[j][1], sig.w1, greedy), pick_row(B, B.C[j][2], sig.w2, greedy))
# B の局所逆置換: 自身の文脈と自身の行動正解 y* から (g1, g2) を戻す（A へは戻さない）
b_local(ctx::CtxB, y::NTuple{2,Int}) = (findfirst(==(y[1]), ctx.s1), findfirst(==(y[2]), ctx.s2))
function update_vocab_b!(B::AgentB, j::Int, sig::PublicSignal, g_local::NTuple{2,Int})
    for M in B.C[j]
        M .*= CPC.b_decay
    end
    B.C[j][1][sig.w1, g_local[1]] += 1.0
    B.C[j][2][sig.w2, g_local[2]] += 1.0
    B
end
# 1b のチャネル選択: i 番目（1 始まり）の 1b 試行。最初の n_explore は交互、以後 UCB1（疑似好奇心は失敗率側）。同点は最小添字
function choose_channel(B::AgentB, i::Int)
    i <= TASK.explore_end - T1A && return 1 + (i - 1) % 2
    best, bv = 1, -Inf
    for j in 1:2
        B.n[j] == 0 && return j
        rate = B.s[j] / B.n[j]
        v = (B.curiosity ? 1.0 - rate : rate) + sqrt(TASK.ucb_c * log(B.n[1] + B.n[2]) / B.n[j])
        if v > bv
            best, bv = j, v
        end
    end
    best
end
record_channel!(B::AgentB, j::Int, r::Int) = (B.n[j] += 1; B.s[j] += r; B)
function select_jbest!(B::AgentB)
    rate(j) = B.n[j] > 0 ? B.s[j] / B.n[j] : 0.0
    B.jbest = B.curiosity ? (rate(2) < rate(1) ? 2 : 1) : (rate(2) > rate(1) ? 2 : 1)
    B
end
# 1c 較正（e = -1 は L1 の無条件）。t = T1C で凍結値へ
function calib_update!(B::AgentB, e::Int, r::Int)
    if e < 0
        B.nall += 1
        B.sall += r
    else
        B.ne[e+1] += 1
        B.se[e+1] += r
    end
    B
end
function freeze_calib!(B::AgentB)
    B.pe = ((1 + B.se[1]) / (2 + B.ne[1]), (1 + B.se[2]) / (2 + B.ne[2]))
    den = 2 + B.ne[1] + B.ne[2]
    B.pie = ((1 + B.ne[1]) / den, (1 + B.ne[2]) / den)
    B.pall = (1 + B.sall) / (2 + B.nall)
    B
end
# 盲目 GO: 公開の窓から B の独立乱数で一様に 1 組
blind_pick(B::AgentB, diag::Bool) = diag ? DIAG[pick!(B.rng, 3)] : OFFDIAG[pick!(B.rng, 6)]
# S の自力推論の読出し（k 段後の 2 軸分布の同時最尤 p_joint と ĝ。既存の展開済み量を読むだけ）
function b_read(V::Matrix{Float64}, h::Vector{Float64}, o::ObsB, k::Int)
    R = 0.0
    for i in 1:6
        R += V[i, k+1]
    end
    p = fill(R * (1.0 / 3.0), 6)
    for v in 1:6
        if o.m[v]
            p[o.c1[v]] += h[v]
            p[3 + o.c2[v]] += h[v]
        end
    end
    i1, i2 = argmax_first(@view p[1:3]), argmax_first(@view p[4:6])
    (p[i1] * p[3 + i2], (i1, i2))
end

# ---- 閉形式期待収支計画器（スカラーだけを受け取る。推論器・P・前向き計算を持たない＝無料先読み 0 MAC） ----
# 行動番号: 1 = GO, 2 = PROBE, 3 = COMM, 4 = THINK, 5 = EMP（同点は番号の小さい側）
const QPROBE = GAIN * TASK.p_obs - EN.D - EN.c_obs
vgo(p::Float64) = GAIN * p - EN.D
q_comm(p::Float64) = GAIN * p - EN.D - EN.c_comm
vblind(nwin::Int) = GAIN / nwin - EN.D
function argmax_t(q::NTuple{N,Float64}) where N
    k = 1
    for i in 2:N
        q[i] > q[k] && (k = i)
    end
    k
end
# Q(THINK)（深さ kk から m 回支払済みの次の 1 段）: 到達 r = p_hit(kk)·γ で +Y、非到達は次段／最善行動。可否は支払後残高（can*[m+1]）
function q_think(kk::Int, m::Int, vg::Float64, qc::Float64, γ::Float64,
                 canT::NTuple{4,Bool}, canP::NTuple{4,Bool}, canC::NTuple{4,Bool})
    r = TASK.p_hit[kk+1] * γ
    mm = m + 1
    w = vg
    canP[mm+1] && (w = max(w, QPROBE))
    canC[mm+1] && (w = max(w, qc))
    kk + 1 < KMAX && canT[mm+1] && (w = max(w, q_think(kk + 1, mm, vg, qc, γ, canT, canP, canC)))
    r * EN.Y + (1.0 - r) * w - EN.c_think
end
# 局面 S: GO（現在の p_joint）・PROBE・COMM（S では A は観測を持たないので偶然 1/窓）・THINK
function plan_s(k::Int, pj::Float64, γ::Float64, nwin::Int, comm_ok::Bool,
                canT::NTuple{4,Bool}, canP::NTuple{4,Bool}, canC::NTuple{4,Bool})
    qc = comm_ok ? q_comm(1.0 / nwin) : -Inf
    cC = comm_ok ? canC : (false, false, false, false)
    vg = vgo(pj)
    q = (vg, canP[1] ? QPROBE : -Inf, cC[1] ? qc : -Inf,
         k < KMAX && canT[1] ? q_think(k, 0, vg, qc, γ, canT, canP, cC) : -Inf)
    argmax_t(q)
end
# 非 S（L1、および L2 の EMP 観測後）: 盲目 GO・PROBE・COMM
plan_l1(p::Float64, nwin::Int, canP::Bool, canC::Bool) =
    argmax_t((vblind(nwin), canP ? QPROBE : -Inf, canC ? q_comm(p) : -Inf))
# 非 S（L2、EMP 未観測）: Q(EMP) = Σ_e π̂(e) max(Q(COMM|e), Q(PROBE), V(GO_blind)) - c_emp（EMP 支払後残高で可否）
function q_emp(pe::NTuple{2,Float64}, pie::NTuple{2,Float64}, nwin::Int, canPe::Bool, canCe::Bool)
    v = 0.0
    for e in 1:2
        w = vblind(nwin)
        canPe && (w = max(w, QPROBE))
        canCe && (w = max(w, q_comm(pe[e])))
        v += pie[e] * w
    end
    v - EN.c_emp
end
function plan_l2(pe::NTuple{2,Float64}, pie::NTuple{2,Float64}, nwin::Int, canP::Bool, canC::Bool, canE::Bool, canPe::Bool, canCe::Bool)
    punc = pie[1] * pe[1] + pie[2] * pe[2]
    a = argmax_t((vblind(nwin), canP ? QPROBE : -Inf, canC ? q_comm(punc) : -Inf,
                  canE ? q_emp(pe, pie, nwin, canPe, canCe) : -Inf))
    a == 4 ? 5 : a
end
# END AGENTS

# ---- 環境（シードごとに 1 本、全 8 群・全 ρ で共有する CRN 対合の試行列） ----
struct Trial
    phase::Int          # 0 = 1a, 1 = S, 2 = C-COMM, 3 = C-EXT
    diag::Bool          # 窓（false: 非対角 6 組、true: 未見主対角 3 組）
    obsA::ObsA          # A の局所課題（π_A）
    gA::NTuple{2,Int}
    obsB::ObsB          # B の局所課題（π_B）
    gB::NTuple{2,Int}
    decoy::ObsA         # 同窓・独立のダミー入力 ObsA_decoy
    gext::NTuple{2,Int} # C-EXT の答え（窓内一様・独立）
    ctx::CtxB
    noise::PublicSignal # 雑音話し手の語対（窓内一様）
    randw::PublicSignal # A 無応答時のランダム語対（窓内一様）
    probe::NTuple{2,Int}
    e_emp::Int
    e_noisy::Int
end
struct Env
    seed::Int
    piA::Int
    piB::Int
    s_comm::Int
    trials::Vector{Trial}
end
gstar(tr::Trial) = tr.phase <= 1 ? tr.gB : tr.phase == 2 ? tr.gA : tr.gext
ystar(tr::Trial) = (g = gstar(tr); (tr.ctx.s1[g[1]], tr.ctx.s2[g[2]]))
const ACTIONS9 = [(a, b) for a in 1:3 for b in 1:3]
function make_env(seed::Int)
    rng = SplitMix64(UInt64(seed))
    piA, piB, s_comm = pick!(rng, NC), pick!(rng, NC), pick!(rng, 2)
    πA, πB = CYCLES[piA], CYCLES[piB]
    trials = Trial[]
    for t in 1:T_ALL
        # 1c は非 S（C-COMM 2/3・C-EXT 1/3）、P2a（t <= T_P2A_END）と P2b（t > T_P2A_END）は各レジームの母確率で S・C-COMM・C-EXT
        u = t <= T1B ? 0 : t <= T1C ? pick!(rng, TASK.cal_den) : t <= T_P2A_END ? pick!(rng, TASK.p2a_den) : pick!(rng, TASK.p2b_den)
        ns, nc = t <= T_P2A_END ? (TASK.p2a_s_num, TASK.p2a_cc_num) : (TASK.p2b_s_num, TASK.p2b_cc_num)
        phase = t <= T1A ? 0 : t <= T1B ? 2 : t <= T1C ? (u <= TASK.cal_cc_num ? 2 : 3) : (u <= ns ? 1 : u <= ns + nc ? 2 : 3)
        diag = t > TSEEN
        inA, inB = diag ? (UNSEEN_A, UNSEEN_B) : (SEEN_A, SEEN_B)
        win = diag ? DIAG : OFFDIAG
        oA = inA[pick!(rng, length(inA))]
        oB = inB[pick!(rng, length(inB))]
        dc = inA[pick!(rng, length(inA))]
        gext = win[pick!(rng, length(win))]
        ctx = CtxB(PERMS3[pick!(rng, 6)], PERMS3[pick!(rng, 6)])
        nz = win[pick!(rng, length(win))]
        rw = win[pick!(rng, length(win))]
        uobs, wrong = unif!(rng), pick!(rng, 8)
        uemp, unoisy = unif!(rng), pick!(rng, TASK.e_noisy_den)
        tr0 = Trial(phase, diag, oA, truth(oA, hit(πA, oA)[2]), oB, truth(oB, hit(πB, oB)[2]), dc, gext, ctx,
                    PublicSignal(nz...), PublicSignal(rw...), (0, 0), 0, 0)
        y = ystar(tr0)
        others = [a for a in ACTIONS9 if a != y]
        probe = uobs < TASK.p_obs ? y : others[wrong]
        status = phase == 2 ? 1 : 0
        e_emp = uemp < TASK.p_emp ? status : 1 - status
        e_noisy = unoisy <= TASK.e_noisy_num ? 1 : 0
        push!(trials, Trial(phase, diag, oA, tr0.gA, oB, tr0.gB, dc, gext, ctx, tr0.noise, tr0.randw, probe, e_emp, e_noisy))
    end
    Env(seed, piA, piB, s_comm, trials)
end

# ---- 4 プール厳密 Int64 保存の財布（rho = (0,0,0) は単一財布、他は B の 3 分割 100 倍整数財布） ----
mutable struct WorldPurse
    env::Int
    bodyA::Int
    bodyB::Int
    diss::Int
    deadA::Bool
    deadB::Bool
    rho::NTuple{3,Int}
    a::Int      # 思考財布（×100、c_think 専用）
    b::Int      # 通信財布（×100、c_comm + c_emp 専用）
    c::Int      # 観測財布（×100、c_obs 専用）
end
function WorldPurse(rho::NTuple{3,Int} = (0, 0, 0))
    @assert rho == (0, 0, 0) || rho in RHO_GRID
    WorldPurse(EN.E_env_init, EN.E_init_A, EN.E_init_B, 0, false, false, rho, rho[1] * EN.E_init_B, rho[2] * EN.E_init_B, rho[3] * EN.E_init_B)
end
issplit(P::WorldPurse) = P.rho != (0, 0, 0)
const NCHECK = Threads.Atomic{Int}(0)
function check(P::WorldPurse)
    @assert P.env + P.bodyA + P.bodyB + P.diss === EN.TOTAL
    @assert P.env >= 0 && P.bodyA >= 0 && P.bodyB >= 0 && P.diss >= 0 && P.bodyA <= EN.E_max && P.bodyB <= EN.E_max
    issplit(P) && @assert P.a >= 0 && P.b >= 0 && P.c >= 0 && P.a + P.b + P.c === 100 * P.bodyB
    P.deadA && @assert P.bodyA == 0
    P.deadB && @assert P.bodyB == 0
    Threads.atomic_add!(NCHECK, 1)
    P
end
# 3 分割の共通債務の徴収: 各財布へ ρ_i·paid、不足した財布は 0 で止め、不足額を残高最大の他財布から順に（同点は添字小）
function split_collect!(P::WorldPurse, paid::Int)
    w = [P.a, P.b, P.c]
    short = 0
    for i in 1:3
        need = P.rho[i] * paid
        take = min(w[i], need)
        w[i] -= take
        short += need - take
    end
    while short > 0
        i = argmax_first(w)
        @assert w[i] > 0
        take = min(w[i], short)
        w[i] -= take
        short -= take
    end
    P.a, P.b, P.c = w[1], w[2], w[3]
    P
end
# 強制控除（c_base_B・D）: paid = min(E_body, c)、0 で即死・復活なし
function debitB_forced!(P::WorldPurse, x::Int)
    @assert !P.deadB
    paid = min(P.bodyB, x)
    P.bodyB -= paid
    P.diss += paid
    issplit(P) && split_collect!(P, paid)
    P.bodyB == 0 && (P.deadB = true)
    check(P)
end
function debitA_forced!(P::WorldPurse, x::Int)
    @assert !P.deadA
    paid = min(P.bodyA, x)
    P.bodyA -= paid
    P.diss += paid
    P.bodyA == 0 && (P.deadA = true)
    check(P)
end
function creditB!(P::WorldPurse, x::Int)
    @assert !P.deadB
    g = min(x, EN.E_max - P.bodyB)
    @assert P.env >= g
    P.env -= g
    P.bodyB += g
    if issplit(P)
        P.a += P.rho[1] * g
        P.b += P.rho[2] * g
        P.c += P.rho[3] * g
    end
    check(P)
end
function creditA!(P::WorldPurse, x::Int)
    @assert !P.deadA
    g = min(x, EN.E_max - P.bodyA)
    @assert P.env >= g
    P.env -= g
    P.bodyA += g
    check(P)
end
# 任意控除: E_body > c（等号不可）、SPLIT は専用財布 >= 100c も要る（振替禁止）。which ∈ (:think, :comm, :obs)
# single = true は同じ状態を単一財布の規則（総額 E_body > c だけ）で判定する（SPLIT の部分財布枯渇の記録用。支払いには使わない）
wallet(P::WorldPurse, which::Symbol) = which === :think ? P.a : which === :comm ? P.b : P.c
affB(P::WorldPurse, which::Symbol, c::Int, single::Bool = false) = !P.deadB && P.bodyB > c && (single || !issplit(P) || wallet(P, which) >= 100 * c)
function payB!(P::WorldPurse, which::Symbol, c::Int)
    @assert affB(P, which, c)
    P.bodyB -= c
    P.diss += c
    if issplit(P)
        which === :think ? (P.a -= 100c) : which === :comm ? (P.b -= 100c) : (P.c -= 100c)
    end
    @assert P.bodyB > 0
    check(P)
end
affA(P::WorldPurse, c::Int) = !P.deadA && P.bodyA > c
function payA!(P::WorldPurse, c::Int)
    @assert affA(P, c)
    P.bodyA -= c
    P.diss += c
    check(P)
end
# 支払後残高判定 can_after: THINK を m 回払った後に THINK・PROBE・COMM が払えるか（SPLIT の思考費は思考財布からだけ出る）
function can_after_think(P::WorldPurse, m::Int, single::Bool = false)
    body = P.bodyB - m * EN.c_think
    sp = issplit(P) && !single
    (!P.deadB && body > EN.c_think && (!sp || P.a - 100 * m * EN.c_think >= 100 * EN.c_think),
     !P.deadB && body > EN.c_obs && (!sp || P.c >= 100 * EN.c_obs),
     !P.deadB && body > EN.c_comm && (!sp || P.b >= 100 * EN.c_comm))
end
function can_tuples(P::WorldPurse, single::Bool = false)
    cs = ntuple(m -> can_after_think(P, m - 1, single), 4)
    (ntuple(i -> cs[i][1], 4), ntuple(i -> cs[i][2], 4), ntuple(i -> cs[i][3], 4))
end
# EMP 支払後に (PROBE, COMM) が払えるか
function can_after_emp(P::WorldPurse, single::Bool = false)
    body = P.bodyB - EN.c_emp
    sp = issplit(P) && !single
    (!P.deadB && body > EN.c_obs && (!sp || P.c >= 100 * EN.c_obs),
     !P.deadB && body > EN.c_comm && (!sp || P.b - 100 * EN.c_emp >= 100 * EN.c_comm))
end

# ---- 実験群 ----
const GROUPS = (:AT2_L2, :AT2_L1, :AT2_NOISY_EMP, :NO_COMM, :ALWAYS_COMM, :SPLIT_WALLET, :A_FROZEN_VOCAB, :NOISY_SPEAKER_CURIOSITY)
struct GroupCfg
    emp::Bool        # L2 系（EMP を使う）
    noisy::Bool      # e を独立雑音 e_noisy に置換
    comm::Bool       # COMM 可
    always::Bool     # 第 2 期は全試行で払える限り COMM
    curiosity::Bool  # 1b で失敗率側を選び、第 2 期非 S で j_best へ COMM
    frozenA::Bool    # A の語彙を凍結
end
const CFG = Dict(:AT2_L2 => GroupCfg(true, false, true, false, false, false),
                 :AT2_L1 => GroupCfg(false, false, true, false, false, false),
                 :AT2_NOISY_EMP => GroupCfg(true, true, true, false, false, false),
                 :NO_COMM => GroupCfg(false, false, false, false, false, false),
                 :ALWAYS_COMM => GroupCfg(false, false, true, true, false, false),
                 :SPLIT_WALLET => GroupCfg(true, false, true, false, false, false),
                 :A_FROZEN_VOCAB => GroupCfg(false, false, true, false, false, true),
                 :NOISY_SPEAKER_CURIOSITY => GroupCfg(false, false, true, false, true, false))
const EVAL_GUARD = Ref(true)   # --mode eval の正規経路だけが外す
in_eval_band(seed::Int) = SEEDS.eval_start <= seed <= SEEDS.eval_end

# 共有学習キャッシュ: 1a の TRM 学習（行動非依存）をシードごとに 1 回だけ
struct Cache
    θA::Vector{Float64}
    θB::Vector{Float64}
    macA::Int
    macB::Int
end
function build_cache(env::Env)
    A, B = AgentA(env.seed, false), AgentB(env.seed, false)
    for t in 1:T1A
        tr = env.trials[t]
        update_reasoner_a!(A, tr.obsA, tr.gA)
        update_reasoner_b!(B, tr.obsB, tr.gB)
    end
    Cache(copy(A.reasoner.θ), copy(B.reasoner.θ), A.reasoner.mac_train, B.reasoner.mac_train)
end
# 既知理想台本の真の較正値（窓非対角、完全な話し手: C-COMM で正答 1、C-EXT で偶然 1/6）
function true_calib(nwin::Int, noisy::Bool)
    pcc, pemp = TASK.cal_cc_num // TASK.cal_den, TASK.p_emp |> rationalize
    pex = 1 - pcc
    succ_cc, succ_ex = 1 // 1, 1 // nwin
    pall = pcc * succ_cc + pex * succ_ex
    noisy && return ((pall, pall), (1 - TASK.e_noisy_num // TASK.e_noisy_den, TASK.e_noisy_num // TASK.e_noisy_den), pall)
    j1cc, j1ex = pcc * pemp, pex * (1 - pemp)
    j0cc, j0ex = pcc * (1 - pemp), pex * pemp
    p1 = (j1cc * succ_cc + j1ex * succ_ex) / (j1cc + j1ex)
    p0 = (j0cc * succ_cc + j0ex * succ_ex) / (j0cc + j0ex)
    ((p0, p1), (j0cc + j0ex, j1cc + j1ex), pall)
end
perm_matrix(π::NTuple{6,Int}) = (P = zeros(6, 6); for j in 1:6; P[π[j], j] = 1.0; end; P)
function set_known!(A::AgentA, B::AgentB, env::Env, noisy::Bool)
    A.reasoner.P, A.reasoner.frozen = perm_matrix(CYCLES[env.piA]), true
    A.voc.U, A.voc.frozen = [Matrix{Float64}([i == j ? 1.0 : 0.0 for i in 1:3, j in 1:3]) for _ in 1:2], true
    B.reasoner.P, B.reasoner.frozen, B.γ = perm_matrix(CYCLES[env.piB]), true, 1.0
    B.C[env.s_comm] = [Matrix{Float64}([i == j ? 1.0 : 0.0 for i in 1:3, j in 1:3]) for _ in 1:2]
    B.jbest = env.s_comm
    pe, pie, pall = true_calib(6, noisy)
    B.pe, B.pie, B.pall = Float64.(pe), Float64.(pie), Float64(pall)
    nothing
end
# 学習状態のビット列（t = T1C と第 2 期の各窓の終端・B の死亡時で比べる）
function learn_bits(A::AgentA, B::AgentB)
    u = UInt64[]
    f(x::Float64) = push!(u, reinterpret(UInt64, x))
    f(x::Int) = push!(u, reinterpret(UInt64, x))
    foreach(f, A.reasoner.θ); foreach(f, A.reasoner.P); foreach(U -> foreach(f, U), A.voc.U); f(A.voc.b)
    foreach(f, B.reasoner.θ); foreach(f, B.reasoner.P); foreach(c -> foreach(M -> foreach(f, M), c), B.C)
    foreach(f, B.n); foreach(f, B.s); f(B.jbest); foreach(f, B.ne); foreach(f, B.se); f(B.nall); f(B.sall)
    foreach(f, B.pe); foreach(f, B.pie); f(B.pall); f(B.γ)
    u
end

struct Run
    group::Symbol
    rho::NTuple{3,Int}
    completeB::Bool
    completeA::Bool
    EB::Vector{Int}       # 試行末の E_body_B（死亡後 0）
    EA::Vector{Int}
    k::Vector{Int}        # THINK 段数（死亡後 -1）
    emp::Vector{Int}      # EMP で観測した e（なしは -1）
    comm::Vector{Int}     # COMM のチャネル（なしは 0）
    probe::Vector{Bool}
    succ::Vector{Bool}
    mac::Vector{Int}      # B の推論 MAC
    jbest::Int
    A::AgentA
    B::AgentB
    frozen_ok::Bool       # t = T1C 以後の学習状態 0 ビット不変（frozen_win の全部と frozen_death）
    frozen_win::NTuple{3,Bool}   # t = T_P2A_END・TSEEN・T_ALL（P2a・P2b-非対角・P2b-主対角の終端）で bits800 と一致
    frozen_death::Bool    # B が死んだ試行の末で bits800 と一致（死ななければ true）
    t_deathB::Int         # B が死んだ試行（死ななければ 0）
    cal800::Tuple{NTuple{2,Float64},NTuple{2,Float64},Float64}   # t = T1C で凍結した (B.pe, B.pie, B.pall)
    start2::NTuple{7,Int} # 第 2 期開始時の財布 (env, bodyA, bodyB, diss, a, b, c)
    split_blocks::Int     # 第 2 期: 単一財布の規則なら払えるのに専用財布の不足で可否が変わった判定を含む試行数（SPLIT のみ）
    split_changed::Int    # 第 2 期: 同じ状態・同じ計画器で単一財布の可否なら別の行動を選んだ判定を含む試行数（SPLIT のみ）
    split_think_blocks::Int   # 第 2 期 S: 体の残高では THINK を払えるのに思考財布 a の不足（a < 100 c_think）で拒否された判定を含む試行数（SPLIT のみ）
    nchecks::Int
end
net2B(r::Run) = r.EB[end] - EN.E_init_B
net2A(r::Run) = r.EA[end] - EN.E_init_A

# 1 群 1 シード。cache = nothing なら 1a の TRM を本走の中で学習（live 経路）
# 第 1 期（t <= T1C）は財布を使わない（控除・収入なし、A は本物チャネルで必ず応答）。t = T1C で全学習を凍結し、第 2 期の財布を作る
function run_group(env::Env, group::Symbol; rho::NTuple{3,Int} = (0, 0, 0), cache::Union{Cache,Nothing} = nothing, known::Bool = false)
    EVAL_GUARD[] && in_eval_band(env.seed) && error("EVAL band is locked")
    cfg = CFG[group]
    rho2 = group === :SPLIT_WALLET ? rho : (0, 0, 0)
    @assert rho2 == (0, 0, 0) || rho2 in RHO_GRID
    P::WorldPurse = WorldPurse(rho2)
    A, B = AgentA(env.seed, cfg.frozenA), AgentB(env.seed, cfg.curiosity)
    if known
        set_known!(A, B, env, cfg.noisy)
    elseif cache !== nothing
        A.reasoner.θ, B.reasoner.θ = copy(cache.θA), copy(cache.θB)
        A.reasoner.mac_train, B.reasoner.mac_train = cache.macA, cache.macB
    end
    T = T_ALL
    EB, EA, ks, emps, comms = zeros(Int, T), zeros(Int, T), fill(-1, T), fill(-1, T), zeros(Int, T)
    probes, succs, macs = falses(T), falses(T), zeros(Int, T)
    V, h = zeros(6, KMAX+1), zeros(6)
    bits800 = UInt64[]
    fwin = [true, true, true]
    fdeath, tdeath = true, 0
    cal800 = ((0.0, 0.0), (0.0, 0.0), 0.0)
    start2 = (0, 0, 0, 0, 0, 0, 0)
    nblock, nchange, ntblock = 0, 0, 0
    n0 = NCHECK[]
    for t in 1:T
        tr = env.trials[t]
        y = ystar(tr)
        nwin = tr.diag ? 3 : 6
        if t <= T1C
            # ---- 第 1 期（財布なし）: 1a は TRM 学習だけ、1b は COMM 専念の語彙合意とチャネル同定、1c は非 S の較正 ----
            e, cj, ok = -1, 0, false
            function comm1!(j::Int, oA::ObsA, greedy::Bool)
                cj = j
                replied = j == env.s_comm
                sig = replied ? speak(A, oA; greedy = greedy || known) : tr.noise
                gb = decode_b(B, j, sig, greedy || known)
                ok = (tr.ctx.s1[gb[1]], tr.ctx.s2[gb[2]]) == y
                (sig, replied, Int(ok))
            end
            if t <= T1A
                nothing
            elseif t <= T1B
                if cfg.comm
                    j = known ? env.s_comm : choose_channel(B, t - T1A)
                    sig, replied, r = comm1!(j, tr.obsA, false)
                    if !known
                        replied && update_vocab_a!(A, r)
                        update_vocab_b!(B, j, sig, b_local(tr.ctx, y))
                        record_channel!(B, j, r)
                    end
                end
            elseif cfg.comm
                oAt = tr.phase == 2 ? tr.obsA : tr.decoy
                e = cfg.emp ? (cfg.noisy ? tr.e_noisy : tr.e_emp) : -1
                _, _, r = comm1!(B.jbest, oAt, true)
                known || calib_update!(B, e, r)
            end
            ks[t], emps[t], comms[t], succs[t] = 0, e, cj, ok
            # 1a の TRM 学習（行動非依存。共有キャッシュがあれば使わない）
            if t <= T1A && !known && cache === nothing
                update_reasoner_a!(A, tr.obsA, tr.gA)
                update_reasoner_b!(B, tr.obsB, tr.gB)
            end
            if !known
                t == T1A && (freeze!(A.reasoner); freeze_reasoner_b!(B))
                t == T1B && (select_jbest!(B); A.voc.frozen = true)
                t == T1C && freeze_calib!(B)
            end
            if t == T1C
                bits800 = learn_bits(A, B)
                cal800 = (B.pe, B.pie, B.pall)
                # 第 2 期の財布: 全 8 群・既知台本・SPLIT 全 36 点で同一の初期残高
                P = WorldPurse(rho2)
                check(P)
                start2 = (P.env, P.bodyA, P.bodyB, P.diss, P.a, P.b, P.c)
            end
            EB[t], EA[t] = EN.E_init_B, EN.E_init_A
            continue
        end
        # ---- 第 2 期（更新なし・4 プール保存財布） ----
        alive0 = !P.deadB
        P.deadA || debitA_forced!(P, EN.c_base_A)
        P.deadB || debitB_forced!(P, EN.c_base_B)
        if !P.deadB
            k, e, cj, pr, ok = 0, -1, 0, false, false
            # SPLIT の部分財布枯渇の記録: 可否の組を単一財布の規則でも作り、違えば blk、同じ計画器の選ぶ行動が違えば chg（行動は 3 分割の可否で決める）
            sp = issplit(P)
            blk, chg, tblk = false, false, false
            go!(act) = (ok = act == y; ok ? creditB!(P, EN.Y) : debitB_forced!(P, EN.D); ok)
            probe!() = (payB!(P, :obs, EN.c_obs); pr = true; go!(tr.probe))
            blind!() = (g = blind_pick(B, tr.diag); go!((tr.ctx.s1[g[1]], tr.ctx.s2[g[2]])))
            # COMM_j → GO。本物チャネルで A が生きて払えるときだけ A が応答（c_reply_A）、他は雑音語・ランダム語
            function comm!(j::Int, oA::ObsA)
                payB!(P, :comm, EN.c_comm)
                cj = j
                replied = j == env.s_comm && affA(P, EN.c_reply_A)
                if replied
                    payA!(P, EN.c_reply_A)
                    sig = speak(A, oA; greedy = true)
                else
                    sig = j == env.s_comm ? tr.randw : tr.noise
                end
                gb = decode_b(B, j, sig, true)
                r = go!((tr.ctx.s1[gb[1]], tr.ctx.s2[gb[2]]))
                replied && r && creditA!(P, EN.Y_A)
                (sig, replied, Int(r))
            end
            oAt = tr.phase == 2 ? tr.obsA : tr.decoy
            if tr.phase == 1 && !(cfg.always && affB(P, :comm, EN.c_comm))
                # 局面 S: 凍結 TRM を 1〜3 段自律展開
                trm_reset!(V, h, tr.obsB)
                pj, gh = b_read(V, h, tr.obsB, 0)
                while true
                    canT, canP, canC = can_tuples(P)
                    a = plan_s(k, pj, B.γ, nwin, cfg.comm, canT, canP, canC)
                    if sp
                        tblk |= !P.deadB && P.bodyB > EN.c_think && P.a < 100 * EN.c_think
                        f1 = can_tuples(P, true)
                        blk |= f1 != (canT, canP, canC)
                        chg |= plan_s(k, pj, B.γ, nwin, cfg.comm, f1...) != a
                    end
                    if a == 4
                        payB!(P, :think, EN.c_think)
                        k += 1
                        trm_step!(V, h, B.reasoner.P, tr.obsB, k, Ref(0))
                        pj, gh = b_read(V, h, tr.obsB, k)
                    elseif a == 2
                        probe!()
                        break
                    elseif a == 3
                        comm!(B.jbest, tr.decoy)
                        break
                    else
                        go!((tr.ctx.s1[gh[1]], tr.ctx.s2[gh[2]]))
                        break
                    end
                end
            elseif (cfg.always || (cfg.curiosity && tr.phase != 1)) && affB(P, :comm, EN.c_comm)
                comm!(B.jbest, oAt)
            else
                canP, canC = affB(P, :obs, EN.c_obs), cfg.comm && affB(P, :comm, EN.c_comm)
                if cfg.emp
                    canE = affB(P, :comm, EN.c_emp)
                    canPe, canCe = can_after_emp(P)
                    a = plan_l2(B.pe, B.pie, nwin, canP, canC, canE, canPe, canCe)
                    if sp
                        f1 = (affB(P, :obs, EN.c_obs, true), cfg.comm && affB(P, :comm, EN.c_comm, true), affB(P, :comm, EN.c_emp, true),
                              can_after_emp(P, true)...)
                        blk |= f1 != (canP, canC, canE, canPe, canCe)
                        chg |= plan_l2(B.pe, B.pie, nwin, f1...) != a
                    end
                    if a == 5
                        payB!(P, :comm, EN.c_emp)
                        e = cfg.noisy ? tr.e_noisy : tr.e_emp
                        canP, canC = affB(P, :obs, EN.c_obs), affB(P, :comm, EN.c_comm)
                        a = plan_l1(B.pe[e+1], nwin, canP, canC)
                        if sp
                            f1 = (affB(P, :obs, EN.c_obs, true), affB(P, :comm, EN.c_comm, true))
                            blk |= f1 != (canP, canC)
                            chg |= plan_l1(B.pe[e+1], nwin, f1...) != a
                        end
                    end
                else
                    p = cfg.comm ? B.pall : 0.0
                    a = plan_l1(p, nwin, canP, canC)
                end
                a == 3 ? comm!(B.jbest, oAt) : a == 2 ? probe!() : blind!()
            end
            ks[t], emps[t], comms[t], probes[t], succs[t] = k, e, cj, pr, ok
            macs[t] = k == 0 ? 0 : BUDGET.think_mac * k + BUDGET.readout_mac
            nblock += blk
            nchange += chg
            ntblock += tblk
        end
        EB[t], EA[t] = P.bodyB, P.bodyA
        # B が死んだ試行の末で学習状態が t = T1C と 0 ビット一致か
        if alive0 && P.deadB
            tdeath = t
            fdeath = bits800 == learn_bits(A, B)
        end
        # 第 2 期の各窓の終端で学習状態が t = T1C と 0 ビット一致か
        for (w, te) in enumerate((T_P2A_END, TSEEN, T_ALL))
            t == te && (fwin[w] = bits800 == learn_bits(A, B))
        end
    end
    Run(group, P.rho, !P.deadB, !P.deadA, EB, EA, ks, emps, comms, probes, succs, macs, B.jbest, A, B,
        all(fwin) && fdeath, Tuple(fwin), fdeath, tdeath, cal800, start2, nblock, nchange, ntblock, NCHECK[] - n0)
end

# 強制応答の復号精度（凍結後、更新なし）: A が入力に貪欲発話し、B が j のチャネル語彙で貪欲復号した (ĝ1, ĝ2) の正答数
function forced_hits(A::AgentA, B::AgentB, πA::NTuple{6,Int}, j::Int, inputs::Vector{ObsA})
    n = 0
    for o in inputs
        n += decode_b(B, j, speak(A, o; greedy = true), true) == truth(o, hit(πA, o)[2])
    end
    n
end

end
