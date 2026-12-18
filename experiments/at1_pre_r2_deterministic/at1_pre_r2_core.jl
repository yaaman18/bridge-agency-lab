module AT1PreCore
# Stage AT1 Step -1r2（S-AT1-PRE-R2-DETERMINISTIC r2.0）: r1.2 に対称 L2 正則化（損失加算、λ_wd）だけを足した版。
# 財布・2D 物理を外した最小有限課題。
# 240 世界 (π, s) × 360 初期入力 (x0, m, b)、共通収支 F、BAYES_240 / TRM_SHARED / NONREC_MLP_120 / TABLE_360。
using TOML
export TASK, TRAIN, GATES, SEEDS, PLANNER, BUDGET, predictions, phenomenal_claim,
       Obs, World, CYCLES, INPUTS, RTAB, BTAB, F, Bayes, Tables, Node, TRM, MLP, Table,
       ProbeOracle, episode, known_tables, root, qvalues, value, think_children, probe_child

const phenomenal_claim = :not_certified
const config = TOML.parsefile(joinpath(@__DIR__, "at1_pre_r2_predictions.toml"))
@assert Symbol(config["meta"]["phenomenal_claim"]) === phenomenal_claim
section(name) = (; (Symbol(k)=>v for (k,v) in config[name])...)
const TASK, TRAIN, GATES, SEEDS = section("task"), section("training"), section("gates"), section("seeds")
const PLANNER, BUDGET = section("planner"), section("budget")
const predictions = config["predictions"]
const KMAX, PMAX = TASK.k_max, TASK.p_max
const NC, NI = TASK.n_cycles, TASK.n_inputs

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

# ---- 有限課題（固定順の全列挙） ----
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
const INDEX = Dict(o => i for (i, o) in enumerate(INPUTS))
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

# 共通収支関数（計画器・実行器で同一）
F(a::Int, y::Int, k::Int, np::Int) = (a == y ? TASK.Y : -TASK.D) - k * TASK.c_think - np * TASK.c_obs

# BEGIN LEARNERS（真の π・真の s・局面ラベルを受け取らない）
# ---- BAYES_240: q(π) は 2 冪の非正規化重み（尤度 1 / 0.5 / 0）、q(s) は独立に正規化 ----
mutable struct Bayes
    w::Vector{Float64}
    qs::Vector{Float64}
end
Bayes() = Bayes(ones(NC), [0.5, 0.5])
function bayes_update!(B::Bayes, o::Obs, y::Int, probe::Int, obs::Int)
    oi = INDEX[o]
    for c in 1:NC
        bh = BTAB[c, oi]
        B.w[c] *= bh == y ? 1.0 : bh == 0 ? 0.5 : 0.0
    end
    B.w .*= 2.0^(-exponent(maximum(B.w)))
    if probe != 0
        hit_like = obs == y ? TASK.p_obs : 1.0 - TASK.p_obs
        l1 = probe == 1 ? hit_like : TASK.p_tv
        l2 = probe == 2 ? hit_like : TASK.p_tv
        a, b = B.qs[1] * l1, B.qs[2] * l2
        B.qs[1], B.qs[2] = a / (a + b), b / (a + b)
    end
    B
end
# 展開表: A[j+1, o] = Σ_{π: r ≤ j} w b_hit, U[j+1, o] = Σ_{π: r > j} w, p3 = 0.5 + 0.5 A_3 / Z
struct Tables
    A::Matrix{Float64}
    U::Matrix{Float64}
    p3::Vector{Float64}
    acc::NTuple{2,Float64}
end
function Tables(B::Bayes)
    supp = [c for c in 1:NC if B.w[c] != 0.0]
    Z = 0.0
    for c in supp
        Z += B.w[c]
    end
    A, U, p3 = zeros(KMAX+1, NI), zeros(KMAX+1, NI), zeros(NI)
    for oi in 1:NI, j in 0:KMAX
        a = 0.0
        u = 0.0
        for c in supp
            if RTAB[c, oi] <= j
                a += B.w[c] * BTAB[c, oi]
            else
                u += B.w[c]
            end
        end
        A[j+1, oi], U[j+1, oi] = a, u
    end
    for oi in 1:NI
        p3[oi] = 0.5 + 0.5 * (A[KMAX+1, oi] / Z)
    end
    acc = (TASK.p_tv + (TASK.p_obs - TASK.p_tv) * B.qs[1], TASK.p_tv + (TASK.p_obs - TASK.p_tv) * B.qs[2])
    Tables(A, U, p3, acc)
end
struct Node
    idx::Vector{Int}
    wp::Vector{Float64}
    wm::Vector{Float64}
    k::Int
    np::Int
end
root(T::Tables) = Node(collect(1:NI), copy(T.p3), 1.0 .- T.p3, 0, 0)
function probe_child(n::Node, a::Float64, obs::Int)
    fp, fm = obs == 1 ? (a, 1.0 - a) : (1.0 - a, a)
    Node(n.idx, n.wp .* fp, n.wm .* fm, n.k, n.np + 1)
end
can_think(T::Tables, n::Node) = n.k < KMAX && T.U[n.k+1, n.idx[1]] > 0.0
function think_children(T::Tables, n::Node)
    keys = Tuple{Float64,Float64}[]
    groups = Vector{Int}[]
    for pos in eachindex(n.idx)
        oi = n.idx[pos]
        key = (T.A[n.k+2, oi], T.U[n.k+2, oi])
        g = findfirst(==(key), keys)
        if g === nothing
            push!(keys, key)
            push!(groups, [pos])
        else
            push!(groups[g], pos)
        end
    end
    [Node(n.idx[g], n.wp[g], n.wm[g], n.k + 1, n.np) for g in groups]
end
mass(n::Node) = sum(n.wp) + sum(n.wm)
# Q 値（行動順: GO_+1, GO_-1, PROBE_1, PROBE_2, THINK；不許可は -Inf）
function qvalues(T::Tables, n::Node)
    Wp, Wm = sum(n.wp), sum(n.wm)
    W = Wp + Wm
    qgp = (Wp * F(1, 1, n.k, n.np) + Wm * F(1, -1, n.k, n.np)) / W
    qgm = (Wp * F(-1, 1, n.k, n.np) + Wm * F(-1, -1, n.k, n.np)) / W
    qp = [-Inf, -Inf]
    if n.np < PMAX
        for j in 1:2
            q = 0.0
            for obs in (1, -1)
                c = probe_child(n, T.acc[j], obs)
                mc = mass(c)
                mc > 0.0 && (q += (mc / W) * value(T, c))
            end
            qp[j] = q
        end
    end
    qt = -Inf
    if can_think(T, n)
        qt = 0.0
        for c in think_children(T, n)
            qt += (mass(c) / W) * value(T, c)
        end
    end
    (qgp, qgm, qp[1], qp[2], qt)
end
value(T::Tables, n::Node) = maximum(qvalues(T, n))
choose(q::NTuple{5,Float64}) = argmax(q)   # 同点は行動順の先
child_of(children::Vector{Node}, oi::Int) = children[findfirst(c -> oi in c.idx, children)]
# 1 試行の計画実行（probe_oracle は環境が返すプローブ観測。呼ぶだけで中身は読まない）
function bayes_trial(T::Tables, o::Obs, forced::Bool, probe_oracle::ProbeOracle)
    oi = INDEX[o]
    n = root(T)
    probe, obs = 0, 0
    while true
        a = forced && n.np == 0 ? 2 + PLANNER.forced_probe : choose(qvalues(T, n))
        if a == 5
            n = child_of(think_children(T, n), oi)
        elseif a == 3 || a == 4
            probe = a - 2
            obs = probe_oracle(probe)
            n = probe_child(n, T.acc[probe], obs)
        else
            return (go = a == 1 ? 1 : -1, k = n.k, np = n.np, probe = probe, obs = obs)
        end
    end
end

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
    for i in eachindex(θ)
        s.m[i] = b1 * s.m[i] + (1.0 - b1) * g[i]
        s.v[i] = b2 * s.v[i] + (1.0 - b2) * (g[i] * g[i])
        θ[i] -= TRAIN.lr * (s.m[i] / c1) / (sqrt(s.v[i] / c2) + TRAIN.adam_eps)
    end
    θ
end
# 正解確率 q を p_floor で下から切る。切った域（q ≤ p_floor）は損失が定数なので勾配も 0（損失と勾配を一致させる）
pcorrect(p::Float64, y::Int) = y == 1 ? p : 1.0 - p
active(p::Float64, y::Int) = pcorrect(p, y) > TRAIN.p_floor
bce(p::Float64, y::Int) = -log(max(pcorrect(p, y), TRAIN.p_floor))
dbce(p::Float64, y::Int) = !active(p, y) ? 0.0 : y == 1 ? -1.0 / p : 1.0 / (1.0 - p)
# r2: 対称 L2（損失 + 0.5 λ_wd Σθ²、勾配 + λ_wd θ）。TRM・MLP で同一。訓練 MAC に length(θ) を足す（推論 MAC は不変）
function l2!(g::Vector{Float64}, θ::Vector{Float64}, mac::Base.RefValue{Int})
    λ = TRAIN.l2_wd
    r = 0.0
    for i in eachindex(θ)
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
# 推論: 108 MAC（3 反復 × 36）＋ 符号読取り 6 MAC ＋ 1（p）＝ 115 MAC。到達/継続の振分けは選択（MAC なし）。
function trm_forward!(V::Matrix{Float64}, h::Vector{Float64}, P::Matrix{Float64}, o::Obs, mac::Base.RefValue{Int})
    fill!(V, 0.0)
    fill!(h, 0.0)
    V[o.x0, 1] = 1.0
    for t in 1:KMAX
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
    S = 0.0
    for i in 1:6
        S += o.b[i] * h[i]
    end
    mac[] += KMAX * 36 + 6 + 1
    0.5 + 0.5 * S
end
function trm_predict(P::Matrix{Float64}, o::Obs, mac::Base.RefValue{Int})
    trm_forward!(zeros(6, KMAX+1), zeros(6), P, o, mac)
end
urem(V::Matrix{Float64}) = sum(@view V[:, KMAX+1])
# バッファ平均 BCE の勾配（BPTT）を g に書き、平均損失を返す
function trm_grad!(g::Vector{Float64}, θ::Vector{Float64}, obs::Vector{Obs}, ys::Vector{Int}, mac::Base.RefValue{Int})
    P = col_softmax(θ)
    GP = zeros(6, 6)
    V, h = zeros(6, KMAX+1), zeros(6)
    gu, gv = zeros(6), zeros(6)
    loss = 0.0
    nb = length(obs)
    for n in 1:nb
        o = obs[n]
        p = trm_forward!(V, h, P, o, mac)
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
    for j in 1:6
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
feat(o::Obs, j::Int) = j <= 6 ? (o.x0 == j ? 1.0 : 0.0) : j <= 12 ? (o.m[j-6] ? 1.0 : 0.0) : Float64(o.b[j-12])
function mlp_forward!(hid::Vector{Float64}, θ::Vector{Float64}, o::Obs, mac::Base.RefValue{Int})
    for i in 1:6
        a = θ[108 + i]
        for j in 1:18
            a += w1(θ, i, j) * feat(o, j)
        end
        hid[i] = tanh(a)
    end
    z1, z2 = θ[126 + 1], θ[126 + 2]
    for i in 1:6
        z1 += w2(θ, 1, i) * hid[i]
        z2 += w2(θ, 2, i) * hid[i]
    end
    mac[] += 108 + 12
    1.0 / (1.0 + exp(-(z1 - z2)))
end
mlp_predict(θ::Vector{Float64}, o::Obs, mac::Base.RefValue{Int}) = mlp_forward!(zeros(6), θ, o, mac)
function mlp_grad!(g::Vector{Float64}, θ::Vector{Float64}, obs::Vector{Obs}, ys::Vector{Int}, mac::Base.RefValue{Int})
    fill!(g, 0.0)
    hid, gh = zeros(6), zeros(6)
    loss = 0.0
    nb = length(obs)
    for n in 1:nb
        o = obs[n]
        p = mlp_forward!(hid, θ, o, mac)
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
                g[i + 6(j-1)] += gh[i] * feat(o, j)
            end
        end
        mac[] += 12 + 6 + 108
    end
    for i in eachindex(g)
        g[i] /= nb
    end
    loss / nb + l2!(g, θ, mac)
end

# ---- TABLE_360: 経験最頻表引き（参考上限・計算制約外） ----
struct Table
    cnt::Vector{Int}
end
Table() = Table(zeros(Int, NI))
table_update!(t::Table, o::Obs, y::Int) = (t.cnt[INDEX[o]] += y; t)
table_sign(t::Table, o::Obs) = sign(t.cnt[INDEX[o]])

function train!(L::Union{TRM,MLP}, obs::Vector{Obs}, ys::Vector{Int})
    g = zeros(length(L.θ))
    mac = Ref(0)
    grad! = L isa TRM ? trm_grad! : mlp_grad!
    for _ in 1:TRAIN.steps_per_trial
        grad!(g, L.θ, obs, ys, mac)
        adam!(L.θ, g, L.opt)
    end
    L.mac_train += mac[]
    L
end
function init_learners(seed::Int)
    rng = SplitMix64(UInt64(seed) ⊻ 0x6a09e667f3bcc909)
    θt = [TRAIN.trm_init_scale * (2.0 * unif!(rng) - 1.0) for _ in 1:36]
    θm = [TRAIN.mlp_init_scale * (2.0 * unif!(rng) - 1.0) for _ in 1:MLP_N]
    TRM(θt, Adam(36), 0), MLP(θm, Adam(MLP_N), 0)
end
psign(p::Float64) = p > 0.5 ? 1 : p < 0.5 ? -1 : 0
# END LEARNERS

# 既知 (π, s) の一点事後の展開表（U3・Step -1.1・Step -1.2 の真値）
function known_tables(w::World)
    B = Bayes()
    B.w .= [c == w.pi ? 1.0 : 0.0 for c in 1:NC]
    B.qs .= [w.s == 1 ? 1.0 : 0.0, w.s == 2 ? 1.0 : 0.0]
    Tables(B)
end
dq(q::NTuple{5,Float64}) = q[5] - max(q[3], q[4])

# Q(THINK) - Q(PROBE) 符号正答率（真の世界で未到達の決定状態、|ΔQ_true| ≥ dq_tie）
function sign_accuracy(Ta::Tables, Tt::Tables, w::World)
    good, tot = 0, 0
    for oi in 1:NI
        na, nt = root(Ta), root(Tt)
        for k in 0:RTAB[w.pi, oi]-1
            dt, da = dq(qvalues(Tt, nt)), dq(qvalues(Ta, na))
            if abs(dt) >= GATES.dq_tie
                tot += 1
                good += sign(da) == sign(dt) ? 1 : 0
            end
            k == RTAB[w.pi, oi]-1 && break
            nt = child_of(think_children(Tt, nt), oi)
            can_think(Ta, na) || break
            na = child_of(think_children(Ta, na), oi)
        end
    end
    good, tot
end

# 1 エピソード（1 シード、T 試行）。BAYES は計画実行、TRM / MLP / TABLE は同じ (o, y*) 列でオンライン学習。
episode(seed::Int; T::Int = GATES.T) = run_episode(seed, T)
function run_episode(seed::Int, T::Int)
    rng = SplitMix64(UInt64(seed))
    w = World(pick!(rng, NC), pick!(rng, 2))
    trm, mlp = init_learners(seed)
    tab, bay = Table(), Bayes()
    AB = [oi for oi in 1:NI if BTAB[w.pi, oi] != 0]
    hits = zeros(Int, 4, T)   # 行: TRM, MLP, BAYES, TABLE（A∪B 240 入力の正答数）
    hitsr = zeros(Int, 4, 3)  # n_eval 時点の r 層別正答数
    obs_buf, y_buf = Obs[], Int[]
    balance, minbal, nets = GATES.W0, GATES.W0, Float64[]
    actions = Tuple{Int,Int,Int,Int,Int}[]
    s_ident, sign_good, sign_tot = false, 0, 0
    mac_infer = Ref(0)
    Tt = known_tables(w)
    for t in 1:T
        oi = pick!(rng, NI)
        o = INPUTS[oi]
        ytie, uobs, ucoin = coin!(rng), unif!(rng), coin!(rng)
        ystar = BTAB[w.pi, oi] != 0 ? BTAB[w.pi, oi] : ytie
        oracle = ProbeOracle(ntuple(j -> j == w.s ? (uobs < TASK.p_obs ? ystar : -ystar) : ucoin, 2))
        Tb = Tables(bay)
        forced = maximum(bay.qs) < PLANNER.forced_probe_until
        r = bayes_trial(Tb, o, forced, oracle)
        net = F(r.go, ystar, r.k, r.np)
        push!(nets, net)
        push!(actions, (r.go, r.k, r.np, r.probe, r.obs))
        balance += net
        minbal = min(minbal, balance)
        bayes_update!(bay, o, ystar, r.probe, r.obs)
        push!(obs_buf, o)
        push!(y_buf, ystar)
        train!(trm, obs_buf, y_buf)
        train!(mlp, obs_buf, y_buf)
        table_update!(tab, o, ystar)
        P = col_softmax(trm.θ)
        Tb = Tables(bay)
        for oj in AB
            oo = INPUTS[oj]
            truth = BTAB[w.pi, oj]
            preds = (psign(trm_predict(P, oo, mac_infer)), psign(mlp_predict(mlp.θ, oo, mac_infer)),
                     psign(Tb.p3[oj]), table_sign(tab, oo))
            for l in 1:4
                hits[l, t] += preds[l] == truth ? 1 : 0
                t == GATES.n_eval && (hitsr[l, RTAB[w.pi, oj]] += preds[l] == truth ? 1 : 0)
            end
        end
        if t == GATES.n_eval
            s_ident = bay.qs[w.s] >= GATES.s_ident
            sign_good, sign_tot = sign_accuracy(Tb, Tt, w)
        end
    end
    acc = hits ./ length(AB)
    nr = [count(oj -> RTAB[w.pi, oj] == r, AB) for r in 1:3]
    accr = hitsr ./ nr'
    (world = w, n_ab = length(AB), hits = hits, hitsr = hitsr, acc = acc, accr = accr, nets = nets, actions = actions, minbal = minbal, balance = balance,
     s_ident = s_ident, sign_good = sign_good, sign_tot = sign_tot,
     trm_mac_train = trm.mac_train, mlp_mac_train = mlp.mac_train, θtrm = copy(trm.θ), θmlp = copy(mlp.θ))
end
# 正答率 ≥ thr に到達し末尾まで維持する最小試行数（未到達は T+1）
function reach_time(a::AbstractVector{T}, thr::T) where {T<:Real}
    n = length(a) + 1
    for t in length(a):-1:1
        a[t] >= thr || break
        n = t
    end
    n
end

end
