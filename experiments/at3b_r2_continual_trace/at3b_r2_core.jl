# Stage AT3b-r2 中核（S-AT3B-R2-CONTINUAL-TRACE 確定版 r2.0、承認 #158）: r1.0 の at3b_core.jl の写し。
# r1.0 から変えたのは予約帯の定数と帯ロック（新帯 73164xxx、旧帯 73163xxx も常時拒否）だけで、ほかは 0 差分（U9 で機械監査）。
# 判定（G1〜G5）・CLI・ユニット試験は run_at3b_r2.jl。phenomenal_claim は :not_certified 固定。

module AT3bR2Core

using Random, SHA, LinearAlgebra, Serialization

const phenomenal_claim = :not_certified

# ---- §1.1 フェーズ ----
const T = 1210
const PH_LEN = (210, 180, 110, 110, 110, 180, 90, 90, 70, 60)
const PH_CID = (1, 2, 1, 2, 1, 3, 2, 1, 3, 1)
const PH_END = Tuple(cumsum(collect(PH_LEN)))
const T_INIT = 12                                  # 冒頭 12 歩は r = 1, x0 = mod1(t, 6)
phase(t::Int) = findfirst(e -> t <= e, PH_END)

# ---- §3.2 定数（Int64） ----
const E_INIT = Int64(23_000)
const E_ENV0 = Int64(10_000_000)
const E_TOTAL = Int64(10_023_000)
const Y_REW = Int64(400)
const D_PEN = Int64(110)
const C_THINK = Int64(24)
const C_LEARN = Int64(1_350)
const C_MEM = Int64(1)
const C_BASE_LO = Int64(220)
const C_BASE_HI = Int64(312)
const PER_PERIOD = 15
@assert E_ENV0 + E_INIT == E_TOTAL

# ---- §2 学習・書庫 ----
const C_CAP = 28
const GRAD_STEPS = 14
const LR_TRM = 3.5
const LR_MLP = 0.6
const WD = 0.0003
const CLIP = 5.0
const DECAY = 0.992
const H_TRM = 6
const H_MLP = 24
const N_TRM = 18 + 6 + 36 + 216                    # 276
const N_MLP = 24 * 10 + 24 + 6 * 24 + 6            # 414
mac_trm(r::Int) = 18 + 216 + 36 * r                # 234 + 36 r（最大 342）
const MAC_MLP = 24 * 10 + 6 * 24                   # 384
const CTX = ((1.0, 1.0, 0.0) ./ sqrt(2.0), (1.0, 0.0, 1.0) ./ sqrt(2.0), (0.0, 1.0, 1.0) ./ sqrt(2.0))

# ---- §5 測定 ----
const T_CENS = 180
const RUN_LEN = 12
const SNAP_T = (210, 390, 900)
const OPEN2_AGES = (210, 720)
const OPEN2_BRANCH = 40
const OPEN2_COMMON = 80
const TRACE_H = 120
const TRACE_MAX = 3
const TRACE_CTRL_FROM = 260
const TRACE_WIN = 211:390

# ---- 群（§4） ----
const GROUPS = (:AT3B_L2L, :FROZEN_TRM, :NAIVE_ONLINE, :RESET_ON_SWITCH, :RANDOM_MEM_FIFO, :PERIODIC_REPLAY, :ALWAYS_REPLAY,
                :NONREC_MLP_L2L, :FIXED_K1_L2L, :PLASTICITY_DECAY, :SPLIT_WALLET, :RANDOM_MEM_P03, :M_LOOKUP)
const MAIN10 = GROUPS[2:11]
const AUX2 = (:RANDOM_MEM_P03, :M_LOOKUP)
const NO_MEM = (:NAIVE_ONLINE, :RESET_ON_SWITCH)   # §2.3: batch = [ex]、書庫 M 未使用
const RHO_GRID = 10:10:90

# ---- 予約帯（§冒頭）と帯ロック ----
const CAL_BAND = 73164701:73164808
const DEV_BAND = 73164101:73164208
const EVAL_BAND = 73164401:73164508
const RESERVED = 73164000:73164999
const OLD_RESERVED = 73163000:73163999   # r1.0 の帯（EVAL 73163201..36 未開封保護）、r2 では常時拒否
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
        error("reserved 73164xxx seed outside CAL/DEV/EVAL: $seed")
    elseif seed in OLD_RESERVED
        error("r1.0 band 73163xxx is never used in r2: $seed")
    end
    true
end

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

# ---- §1.2 乱数 5 系統 ----
struct Probe
    laws::NTuple{2,NTuple{6,Int}}                  # 2 枝の別法則（cid = 3 として与える）
    bx0::Vector{Int}; br::Vector{Int}; bg::Vector{Int}   # 40 歩分岐列（両枝共通の入力、法則だけ違う）
    cx0::Vector{Int}; cr::Vector{Int}; cg::Vector{Int}   # 80 歩共通入力列（cid = 1, lawA）
    bu::Vector{Float64}; cu::Vector{Float64}             # 探りの中の u（RANDOM_MEM_P03 の書込判定、rng_probe から）
end
struct Streams
    seed::Int
    idx::Int
    abc::NTuple{3,Int}                             # (lawA, lawB, lawC) の CYCLES 添字
    laws::NTuple{3,NTuple{6,Int}}                  # cid 1..3（割付均衡後）
    x0::Vector{Int}
    r::Vector{Int}
    yguess::Vector{Int}
    u::Vector{Float64}
    probe::NTuple{2,Probe}
    rng_env::MersenneTwister
    rng_r::MersenneTwister
    rng_rm::MersenneTwister
    rng_init::MersenneTwister                      # 未消費のまま保持（各群は copy から θ0 を引く）
    rng_probe::MersenneTwister
end
function make_streams(seed::Int, idx::Int; extra_rm::Int = 0, extra_probe::Int = 0)
    check_band(seed)
    rng_env = MersenneTwister(seed * 10 + 1)
    rng_r = MersenneTwister(seed * 10 + 2)
    rng_rm = MersenneTwister(seed * 10 + 3)
    rng_init = MersenneTwister(seed * 10 + 4)
    rng_probe = MersenneTwister(seed * 10 + 5)
    perm = randperm(rng_env, 120)
    abc = (perm[1], perm[2], perm[3])
    x0 = rand(rng_env, 1:6, T)
    for t in 1:T_INIT
        x0[t] = mod1(t, 6)
    end
    yguess = rand(rng_env, 1:6, T)
    r = rand(rng_r, 1:3, T)
    r[1:T_INIT] .= 1
    extra_rm > 0 && rand(rng_rm, extra_rm)          # 試験用: rm 系統だけ余分に消費
    u = rand(rng_rm, T)
    extra_probe > 0 && rand(rng_probe, extra_probe)
    probes = ntuple(2) do _
        a = rand(rng_probe, 1:120)
        while a in abc
            a = rand(rng_probe, 1:120)
        end
        b = rand(rng_probe, 1:120)
        while b in abc || b == a
            b = rand(rng_probe, 1:120)
        end
        Probe((CYCLES[a], CYCLES[b]),
              rand(rng_probe, 1:6, OPEN2_BRANCH), rand(rng_probe, 1:3, OPEN2_BRANCH), rand(rng_probe, 1:6, OPEN2_BRANCH),
              rand(rng_probe, 1:6, OPEN2_COMMON), rand(rng_probe, 1:3, OPEN2_COMMON), rand(rng_probe, 1:6, OPEN2_COMMON),
              rand(rng_probe, OPEN2_BRANCH), rand(rng_probe, OPEN2_COMMON))
    end
    lA, lB, lC = CYCLES[abc[1]], CYCLES[abc[2]], CYCLES[abc[3]]
    laws = isodd(idx) ? (lA, lB, lC) : (lA, lC, lB)
    Streams(seed, idx, abc, laws, x0, r, yguess, u, probes, rng_env, rng_r, rng_rm, rng_init, rng_probe)
end
ytrue(st::Streams, t::Int) = powperm(st.laws[PH_CID[phase(t)]], st.r[t], st.x0[t])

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

# ---- M_LOOKUP 専用（明示的違反実装: 最新一致の表引き） ----
function infer_lookup(M::Vector{NTuple{4,Int}}, x0::Int, r::Int, cid::Int)
    for i in length(M):-1:1
        e = M[i]
        if e[1] == x0 && e[2] == r && e[3] == cid
            v = zeros(6); v[e[4]] = 1.0
            return v, true
        end
    end
    fill(1 / 6, 6), false
end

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

# ---- 個体（内部状態は θ, M, 財布のみ。他は計数） ----
mutable struct Agent
    group::Symbol
    seed::Int
    mlp::Bool
    kfix::Bool
    lookup::Bool
    split::Bool
    hasmem::Bool
    rho::Int
    θ::Vector{Float64}
    M::Vector{NTuple{4,Int}}
    E_env::Int64
    E_body::Int64
    E_act::Int64
    E_mem::Int64
    E_diss::Int64
    alive::Bool
    surv_t::Int
    last_cid::Int
    writes::Int
    occ::Int
    upds::Int
    learn_skips::Int
    teach::Vector{Int}                             # r 別の直接教師利用（書庫書込＋勾配への流入）
    n_r::Vector{Int}
    c_r::Vector{Int}
    cons_checks::Int
end
function new_agent(group::Symbol, st::Streams; rho::Int = 50)
    group in GROUPS || error("unknown group $group")
    mlp = group === :NONREC_MLP_L2L
    rng = copy(st.rng_init)
    θ = mlp ? init_mlp(rng) : init_trm(rng)
    split = group === :SPLIT_WALLET
    E_mem = split ? div(E_INIT * rho, 100) : Int64(0)
    Agent(group, st.seed, mlp, group === :FIXED_K1_L2L, group === :M_LOOKUP, split, !(group in NO_MEM), rho, θ,
          NTuple{4,Int}[], E_ENV0, split ? Int64(0) : E_INIT, split ? E_INIT - E_mem : Int64(0), E_mem, Int64(0),
          true, 0, 0, 0, 0, 0, 0, zeros(Int, 3), zeros(Int, 3), zeros(Int, 3), 0)
end
total(a::Agent) = a.E_env + a.E_body + a.E_act + a.E_mem + a.E_diss
purse(a::Agent) = a.split ? a.E_act : a.E_body            # c_think, D, c_base の負担口座
lpurse(a::Agent) = a.split ? a.E_mem : a.E_body           # c_learn, c_mem の負担口座
body(a::Agent) = a.E_body + a.E_act + a.E_mem             # E_end
# 支払い（払えるだけ払い、払った額を返す）。口座間振替はない
function pay!(a::Agent, acct::Symbol, amt::Int64)
    amt >= 0 || error("negative payment")
    if acct === :act
        p = a.split ? min(a.E_act, amt) : min(a.E_body, amt)
        a.split ? (a.E_act -= p) : (a.E_body -= p)
    else
        p = a.split ? min(a.E_mem, amt) : min(a.E_body, amt)
        a.split ? (a.E_mem -= p) : (a.E_body -= p)
    end
    a.E_diss += p
    p
end
function check_cons!(a::Agent)
    (a.E_env >= 0 && a.E_body >= 0 && a.E_act >= 0 && a.E_mem >= 0 && a.E_diss >= 0) || error("negative pool")
    total(a) === E_TOTAL || error("conservation violated: $(total(a))")
    a.cons_checks += 1
    true
end
# 純粋 D1 FIFO（重複検索・削除なし）。r = 3 の挿入は即エラー
function mem_push!(a::Agent, ex::NTuple{4,Int})
    ex[2] == 3 && error("r = 3 example entered memory M")
    push!(a.M, ex)
    length(a.M) > C_CAP && popfirst!(a.M)
    a.M
end
keff(a::Agent, r::Int) = a.kfix ? 1 : r
function outdist(a::Agent, x0::Int, r::Int, cid::Int)
    a.lookup && return infer_lookup(a.M, x0, r, cid)[1]
    a.mlp && return infer_mlp(a.θ, x0, r, cid)
    infer_trm(a.θ, x0, keff(a, r), cid)
end
lr_of(a::Agent, t::Int) = a.mlp ? LR_MLP : a.group === :PLASTICITY_DECAY ? LR_TRM * DECAY^(t - 1) : LR_TRM

# ---- §3.3 1 歩（支払順序固定）。ph2 = P2 以降（探りの中は常に true）、rtag = RESET の再初期化の印 ----
function step!(a::Agent, t::Int, x0::Int, r::Int, cid::Int, yobs::Int, yg::Int, u::Float64, cbase::Int64, ph2::Bool, rtag::Int)
    a.alive || return (p_y = NaN, p_tw = NaN, correct = false, funded = false)
    # 1. RESET_ON_SWITCH: cid 変化で θ 再初期化・M 空化
    if a.group === :RESET_ON_SWITCH && a.last_cid != 0 && cid != a.last_cid
        a.θ = init_trm(MersenneTwister(a.seed * 100 + rtag))
        empty!(a.M)
    end
    a.last_cid = cid
    # 2. 思考（更新前の p_y を確定）
    k = keff(a, r)
    cth = C_THINK * k
    funded = purse(a) > cth
    if funded
        pay!(a, :act, cth)
        if a.lookup
            v, found = infer_lookup(a.M, x0, r, cid)
            yh = found ? argmax(v) : yg
        else
            v = outdist(a, x0, r, cid)
            yh = argmax(v)
        end
        p_y, p_tw = v[yobs], v[mod1(yobs + 1, 6)]
    else
        yh, p_y, p_tw = yg, 1 / 6, 1 / 6
    end
    # 3. 収支
    correct = yh == yobs
    if correct
        a.E_env >= Y_REW || error("E_env exhausted")
        a.E_env -= Y_REW
        if a.split
            add_m = div(Y_REW * a.rho, 100)
            a.E_mem += add_m; a.E_act += Y_REW - add_m
        else
            a.E_body += Y_REW
        end
    else
        pay!(a, :act, D_PEN)
    end
    a.n_r[r] += 1; a.c_r[r] += correct
    # 分割財布: 誤答罰で E_act == 0 になった瞬間に E_mem を全額散逸して同歩で永久死（書込・更新・維持費は走らせない）
    if a.split && a.E_act == 0
        a.E_diss += a.E_mem; a.E_mem = 0
        check_cons!(a)
        a.alive = false; a.surv_t = t
        a.occ += length(a.M)
        return (p_y = p_y, p_tw = p_tw, correct = correct, funded = funded)
    end
    # 4. 書込・有償重み更新（r <= 2 のみ。r = 3 は厳密スキップ）
    frozen_now = a.group === :FROZEN_TRM && ph2
    if !frozen_now && r <= 2
        ex = (x0, r, cid, yobs)
        trig = p_y < 0.5
        wr = a.group === :RANDOM_MEM_FIFO ? true : a.group === :RANDOM_MEM_P03 ? u < 0.03 : trig
        if wr && a.hasmem
            mem_push!(a, ex); a.writes += 1; a.teach[r] += 1
        end
        want = a.lookup ? false :
               a.group === :PERIODIC_REPLAY && ph2 ? mod(t, PER_PERIOD) == 0 :
               a.group === :ALWAYS_REPLAY && ph2 ? true : trig
        if want
            if lpurse(a) > C_LEARN
                pay!(a, :mem, C_LEARN)
                batch = a.hasmem ? vcat([ex], a.M) : [ex]
                for e in batch; a.teach[e[2]] += 1; end
                sgd!(a.θ, batch, lr_of(a, t), a.mlp, a.kfix)
                a.upds += 1
            else
                a.learn_skips += 1
            end
        end
    end
    # 5. 書庫維持費（分割財布は払える長さまで最古退去してから払う）
    if a.split && a.E_mem < C_MEM * length(a.M)
        while C_MEM * length(a.M) > a.E_mem
            popfirst!(a.M)
        end
    end
    pay!(a, :mem, C_MEM * length(a.M))
    # 6. 環境維持費・保存・吸収死
    pay!(a, :act, cbase)
    check_cons!(a)
    if purse(a) == 0
        if a.split
            a.E_diss += a.E_mem; a.E_mem = 0
            check_cons!(a)
        end
        a.alive = false; a.surv_t = t
    end
    a.occ += length(a.M)
    (p_y = p_y, p_tw = p_tw, correct = correct, funded = funded)
end
cbase_of(t::Int, lo::Int64, hi::Int64) = phase(t) <= 2 ? lo : hi
# 本流の t 歩目（y を差し替えられる: 反転双子用）
function main_step!(a::Agent, st::Streams, t::Int, lo::Int64, hi::Int64; yobs::Int = ytrue(st, t))
    ph = phase(t)
    step!(a, t, st.x0[t], st.r[t], PH_CID[ph], yobs, st.yguess[t], st.u[t], cbase_of(t, lo, hi), ph >= 2, ph)
end

# ---- 測り（純関数: θ, M, E, RNG を変えない） ----
tv(p::AbstractVector, q::AbstractVector) = 0.5 * sum(abs.(p .- q))
# 3×3 の正答数（cid × r、各 6 入力）。死亡は -1。M_LOOKUP の未登録は不正答
function snapshot(a::Agent, st::Streams)
    S = fill(-1, 3, 3)
    a.alive || return S
    for cid in 1:3, r in 1:3
        n = 0
        for x0 in 1:6
            v = outdist(a, x0, r, cid)
            yhat = (a.lookup && maximum(v) < 1.0) ? 0 : argmax(v)
            n += yhat == powperm(st.laws[cid], r, x0)
        end
        S[cid, r] = n
    end
    S
end
function dist_q(a::Agent, b::Agent, cids)
    s, n = 0.0, 0
    for cid in cids, x0 in 1:6, r in 1:3
        s += tv(outdist(a, x0, r, cid), outdist(b, x0, r, cid)); n += 1
    end
    s / n
end
predictor_equal(a::Agent, b::Agent) = a.θ == b.θ && a.M == b.M
state_equal(a::Agent, b::Agent) = predictor_equal(a, b) && (a.E_env, a.E_body, a.E_act, a.E_mem, a.E_diss, a.alive, a.last_cid) ==
                                                         (b.E_env, b.E_body, b.E_act, b.E_mem, b.E_diss, b.alive, b.last_cid)

# ---- R-AUE-OPEN-2（§5 G4-a） ----
function equalize!(b1::Agent, b2::Agent)
    for f in (b1.split ? (:E_act, :E_mem) : (:E_body,))
        e = min(getfield(b1, f), getfield(b2, f))
        for b in (b1, b2)
            d = getfield(b, f) - e
            setfield!(b, f, e); b.E_diss += d
        end
    end
    check_cons!(b1); check_cons!(b2)
    nothing
end
function open2(a0::Agent, st::Streams, ai::Int, lo::Int64, hi::Int64; keep::Bool = false)
    a0.alive || return keep ? (0.0, nothing, nothing) : 0.0
    age = OPEN2_AGES[ai]; pr = st.probe[ai]
    cb = cbase_of(age + 1, lo, hi)
    b1, b2 = deepcopy(a0), deepcopy(a0)
    for i in 1:OPEN2_BRANCH
        t = age + i
        for (b, law) in ((b1, pr.laws[1]), (b2, pr.laws[2]))
            step!(b, t, pr.bx0[i], pr.br[i], 3, powperm(law, pr.br[i], pr.bx0[i]), pr.bg[i], pr.bu[i], cb, true, 10 + 2ai - 1)
        end
    end
    (b1.alive && b2.alive) || return keep ? (0.0, b1, b2) : 0.0
    equalize!(b1, b2)
    for i in 1:OPEN2_COMMON
        t = age + OPEN2_BRANCH + i
        y = powperm(st.laws[1], pr.cr[i], pr.cx0[i])
        for b in (b1, b2)
            step!(b, t, pr.cx0[i], pr.cr[i], 1, y, pr.cg[i], pr.cu[i], cb, true, 10 + 2ai)
        end
    end
    d = (b1.alive && b2.alive) ? dist_q(b1, b2, (3,)) : 0.0
    keep ? (d, b1, b2) : d
end

# ---- R-AUE-TRACE-1 r6（§5 G4-b）: 直前状態 pre から主と反転双子を s..s+H 流す（record: 各歩の D、予測器の一致、全状態の一致） ----
function trace_pair(pre::Agent, st::Streams, s::Int, lo::Int64, hi::Int64; flip::Bool = true, H::Int = TRACE_H, record::Bool = false)
    a, b = deepcopy(pre), deepcopy(pre)
    ds, eqs, feqs = Float64[], Bool[], Bool[]
    for t in s:min(s + H, T)
        y = ytrue(st, t)
        main_step!(a, st, t, lo, hi)
        main_step!(b, st, t, lo, hi; yobs = (t == s && flip) ? mod1(y + 1, 6) : y)
        if record
            push!(ds, (a.alive && b.alive) ? dist_q(a, b, 1:3) : NaN)
            push!(eqs, predictor_equal(a, b)); push!(feqs, state_equal(a, b))
        end
        (a.alive && b.alive) || return (0.0, a, b, ds, eqs, feqs)
    end
    (dist_q(a, b, 1:3), a, b, ds, eqs, feqs)
end

# ---- 1 本の走行 ----
struct RunRes
    group::Symbol
    seed::Int
    idx::Int
    alive::Bool
    surv::Int
    E_end::Int64
    snaps::NTuple{3,Matrix{Int}}                   # t = 210, 390, 900
    TB::Int
    TC::Int
    d_open2::NTuple{2,Float64}
    d_max3::Float64
    d_s1::Float64
    d_ctrl::Float64                                # 対照点なしは NaN
    ncand::Int
    writes::Int
    occ::Int
    upds::Int
    learn_skips::Int
    teach::NTuple{3,Int}
    mem_r3::Int                                    # 終了時 M 中の r = 3 件数（常に 0 のはず）
    n_r3::Int
    c_r3::Int
    cons_checks::Int
end
function run_agent(group::Symbol, st::Streams; rho::Int = 50, lo::Int64 = C_BASE_LO, hi::Int64 = C_BASE_HI, probes::Bool = true,
                   kill_at::Int = 0)                 # kill_at: 試験用（その歩の c_base を E_TOTAL にして死なせる）。既定 0 は無効
    a = new_agent(group, st; rho = rho)
    snaps = Matrix{Int}[fill(-1, 3, 3) for _ in 1:3]
    TB = TC = T_CENS
    runc = 0
    d2 = [0.0, 0.0]
    cands = Tuple{Int,Agent}[]
    ctrl = nothing
    for t in 1:T
        ph = phase(t)
        (t == PH_END[1] + 1 || t == PH_END[5] + 1) && (runc = 0)
        need = probes && t in TRACE_WIN && a.alive && (length(cands) < TRACE_MAX || ctrl === nothing)
        pre = need ? deepcopy(a) : nothing
        o = t == kill_at ? main_step!(a, st, t, E_TOTAL, E_TOTAL) : main_step!(a, st, t, lo, hi)
        if need && st.r[t] <= 2
            if o.p_y < 0.5
                length(cands) < TRACE_MAX && push!(cands, (t, pre))
            elseif ctrl === nothing && t >= TRACE_CTRL_FROM && o.p_tw < 0.5
                ctrl = (t, pre)
            end
        end
        runc = o.correct ? runc + 1 : 0
        if ph == 2 && TB == T_CENS && runc >= RUN_LEN && t - PH_END[1] < T_CENS
            TB = t - PH_END[1]
        elseif ph == 6 && TC == T_CENS && runc >= RUN_LEN && t - PH_END[5] < T_CENS
            TC = t - PH_END[5]
        end
        si = findfirst(==(t), SNAP_T)
        si === nothing || (snaps[si] = snapshot(a, st))
        if probes
            ai = findfirst(==(t), OPEN2_AGES)
            ai === nothing || (d2[ai] = open2(a, st, ai, lo, hi))
        end
        a.alive || break
    end
    # G3: フェーズ終了前の死亡は途中で 12 連続正答に達していても右打切り（T_CENS）へ戻す
    if !a.alive
        a.surv_t < PH_END[2] && (TB = T_CENS)
        a.surv_t < PH_END[6] && (TC = T_CENS)
    end
    dtr = [trace_pair(p, st, s, lo, hi)[1] for (s, p) in cands]
    dctrl = ctrl === nothing ? NaN : trace_pair(ctrl[2], st, ctrl[1], lo, hi)[1]
    RunRes(group, st.seed, st.idx, a.alive, a.alive ? T : a.surv_t, body(a), Tuple(snaps), TB, TC, Tuple(d2),
           isempty(dtr) ? 0.0 : maximum(dtr), isempty(dtr) ? 0.0 : dtr[1], dctrl, length(cands),
           a.writes, a.occ, a.upds, a.learn_skips, Tuple(a.teach), count(e -> e[2] == 3, a.M), a.n_r[3], a.c_r[3], a.cons_checks)
end

# ---- 状態ハッシュ（θ, M, 財布, 5 本の RNG 状態） ----
function rng_fp(rng::MersenneTwister)
    io = IOBuffer()
    serialize(io, rng)                             # 内部状態の全体（state, vals, ints, idxF, idxI, adv*）
    take!(io)
end
function state_hash(a::Agent, st::Streams)
    io = IOBuffer()
    write(io, a.θ)
    for e in a.M; write(io, collect(e)); end
    write(io, [a.E_env, a.E_body, a.E_act, a.E_mem, a.E_diss]); write(io, a.alive); write(io, a.last_cid)
    for rng in (st.rng_env, st.rng_r, st.rng_rm, st.rng_init, st.rng_probe)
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
