using SHA, InteractiveUtils, Printf
include("at2_pre_core.jl")
using .AT2PreCore
const C = AT2PreCore
const ROOT = @__DIR__
const FILES = ("at2_pre_core.jl", "run_at2_pre.jl", "at2_pre_predictions.toml")
const SPEC = normpath(joinpath(ROOT, "../..", C.config["meta"]["spec"]))
const FREEZE = normpath(joinpath(ROOT, "..", C.config["meta"]["freeze"]))
const TASK, TRAIN, CPC, GATES, SEEDS = C.TASK, C.TRAIN, C.CPC, C.GATES, C.SEEDS
const CYCLES, XM, PERMS3 = C.CYCLES, C.XM, C.PERMS3
const TRAIN_IN, UNSEEN_IN = C.TRAIN_INPUTS, C.UNSEEN_INPUTS
const P_UNIT = C.predictions["unit"]
digest(path) = bytes2hex(open(sha256, path))
function verify_manifest(body)
    found = Set{String}()
    for line in split(body, '\n')
        isempty(strip(line)) && continue
        startswith(strip(line), "#") && continue
        m = match(r"^([a-fA-F0-9]{64})\s+\*?(.+)$", line)
        isnothing(m) && error("invalid SHA-256 line")
        name = basename(m[2])
        name in found && error("duplicate entry")
        path = name in FILES ? joinpath(ROOT, name) : name == basename(SPEC) ? SPEC : error("unknown entry")
        any(base -> normpath(joinpath(base, m[2])) == path,
            (ROOT, dirname(ROOT), dirname(dirname(ROOT)))) || error("path mismatch")
        lowercase(m[1]) == digest(path) || error("digest mismatch: $name")
        push!(found, name)
    end
    all(in(found), FILES) && basename(SPEC) in found || error("incomplete freeze")
    length(found)
end
function verify_freeze(path = FREEZE)
    isfile(path) || error("freeze file missing: $path")
    verify_manifest(read(path, String))
end
function rejects(f)
    try
        f()
    catch err
        err isa ErrorException || rethrow()
        return true
    end
    false
end
rat(s::AbstractString) = (p = split(s, "//"); parse(Int, p[1]) // parse(Int, p[2]))

# 同一プロセス内の結果キャッシュ（校正シードと CAL のみ。DEV は dev() の中でだけ走る）
const CACHE = Dict{Int,Any}()
runs(seed) = get!(() -> C.run_seed(seed), CACHE, seed)

# 判定は整数の正答数（未見 360・既見 720・遮断 1080）
const NU, NS = TASK.n_unseen, TASK.n_train
const NEED_U = ceil(Int, rationalize(GATES.acc_unseen) * NU)
const NEED_S = ceil(Int, rationalize(GATES.acc_seen) * NS)
const KEEP = ceil(Int, rationalize(GATES.mask_keep) * 3NU)
const CUT = floor(Int, rationalize(GATES.mask_cut) * 3NU)
const M_K1 = Int(rationalize(GATES.margin_k1) * NU)
const M_OT = Int(rationalize(GATES.margin_other) * NU)
@assert (NEED_U, NEED_S, KEEP, CUT, M_K1, M_OT) == (324, 648, 972, 486, 54, 72)
mask_ok(m1, m2) = m1[2] >= KEEP && m1[1] <= CUT && m2[1] >= KEEP && m2[2] <= CUT

# ---------------- U1: 有理数の全列挙 ----------------
function exact_values()
    @assert length(XM) == length(unique(XM)) == TASK.n_xm
    @assert length(TRAIN_IN) == length(unique(TRAIN_IN)) == TASK.n_train
    @assert length(UNSEEN_IN) == length(unique(UNSEEN_IN)) == TASK.n_unseen
    labs(o) = Set((o.c1[v], o.c2[v]) for v in 1:6 if o.m[v])
    offd = Set([C.L1...; C.L2...])
    @assert all(o -> labs(o) == Set(C.L1) || labs(o) == Set(C.L2), TRAIN_IN) && all(o -> labs(o) == Set(C.DIAG), UNSEEN_IN)
    @assert all(o -> !o.m[o.x0] && count(o.m) == 3 && all(v -> o.m[v] || (o.c1[v], o.c2[v]) == (0, 0), 1:6), [TRAIN_IN; UNSEEN_IN])
    # 両軸周辺（真の g の分布、120 世界 × 全入力）
    function marg(inputs)
        cnt = zeros(Int, 2, 3)
        for π in CYCLES, o in inputs
            v = C.hit(π, o)[2]
            cnt[1, o.c1[v]] += 1
            cnt[2, o.c2[v]] += 1
        end
        cnt .// (NC * length(inputs))
    end
    mtr, mun = marg(TRAIN_IN), marg(UNSEEN_IN)
    # π 未知最適（各入力で最も多い v* の世界数 / 120 がすべて 1/3）
    piu(inputs) = [maximum(count(π -> C.hit(π, o)[2] == v, CYCLES) for v in 1:6 if o.m[v]) // NC for o in inputs]
    ptr, pun = piu(TRAIN_IN), piu(UNSEEN_IN)
    # r 分布（120 世界 × 60 (x0, M)）
    rc = zeros(Int, 3)
    for π in CYCLES, o in UNSEEN_IN[1:6:end]
        rc[C.hit(π, o)[1]] += 1
    end
    rdist = rc .// sum(rc)
    @assert length(UNSEEN_IN[1:6:end]) == TASK.n_xm
    # 訓練偏り（g1 ≠ g2）依存方策: 非対角の定数 6 通りと、軸 1 を正しく読み軸 2 を L1 / L2 で補う方策
    offpol = Function[(o, g) -> q for q in sort(collect(offd))]
    push!(offpol, (o, g) -> (g[1], mod1(g[1] + 1, 3)), (o, g) -> (g[1], mod1(g[1] - 1, 3)))
    offacc = [sum(count(o -> f(o, C.truth(o, C.hit(π, o)[2])) == C.truth(o, C.hit(π, o)[2]), UNSEEN_IN) for π in CYCLES) // (NC * NU)
              for f in offpol]
    # 節点独立: 各 (x0, M) と各マーク節点 v で c_d(v) の分布が厳密 (1/3, 1/3, 1/3)（I(c_d(v); v) = 0、x0・M とも独立）
    function node_indep(inputs)
        grp = Dict{Tuple{Int,NTuple{6,Bool}},Vector{C.ObsA}}()
        foreach(o -> push!(get!(grp, (o.x0, o.m), C.ObsA[]), o), inputs)
        vals = Set{Rational{Int}}()
        for os in values(grp), v in 1:6, d in 1:2, a in 1:3
            os[1].m[v] || continue
            push!(vals, count(o -> (d == 1 ? o.c1[v] : o.c2[v]) == a, os) // length(os))
        end
        @assert length(grp) == TASK.n_xm
        vals
    end
    nitr, niun = node_indep(TRAIN_IN), node_indep(UNSEEN_IN)
    # FIXED_K1 / k = k_max（既知 π: W = 30·置換行列、実際の trm_ghat を通して (ĝ1, ĝ2) = (g1*, g2*) を数える）
    k1, k3 = 0, 0
    for π in CYCLES
        θ = zeros(36)
        for j in 1:6
            θ[π[j] + 6(j-1)] = 30.0
        end
        P = C.col_softmax(θ)
        for o in UNSEEN_IN
            g = C.truth(o, C.hit(π, o)[2])
            k1 += C.trm_ghat(P, o, 1, Ref(0)) == g
            k3 += C.trm_ghat(P, o, TASK.k_max, Ref(0)) == g
        end
    end
    k1acc, k3acc = k1 // (NC * NU), k3 // (NC * NU)
    # HOLISTIC_9: 未見 3 語の復号が主対角 3 組の置換 τ（6 通り）なら、真の g を知る話し手でも期待値 1/3
    hol = sum(sum(count(o -> (g = C.truth(o, C.hit(π, o)[2]); (τ[g[1]], τ[g[1]]) == g), UNSEEN_IN) for π in CYCLES)
              for τ in PERMS3) // (6 * NC * NU)
    # A_FROZEN_VOCAB: U_A = 0 の貪欲発話は全入力で (1, 1)（実際の speak を通す）→ B の出力は定数 → 未見上限 1/3、ランダム復号 1/9
    Af = C.AgentA(SEEDS.calib_seed, :frozen)
    @assert all(o -> C.speak(Af, o; greedy = true) == C.PublicSignal(1, 1), [TRAIN_IN; UNSEEN_IN])
    fixed = [sum(count(o -> C.truth(o, C.hit(π, o)[2]) == (a1, a2), UNSEEN_IN) for π in CYCLES) // (NC * NU)
             for a1 in 1:3, a2 in 1:3]
    Dict("marginal_train" => [mtr[1, :]; mtr[2, :]], "marginal_unseen" => [mun[1, :]; mun[2, :]],
         "node_indep_train" => nitr, "node_indep_unseen" => niun, "pi_unknown_train" => extrema(ptr), "pi_unknown_unseen" => extrema(pun), "r_dist" => rdist,
         "offdiag_policy_unseen" => offacc, "fixed_k1_upper" => k1acc, "known_pi_k3" => k3acc,
         "holistic_sym_unseen" => hol, "frozen_fixed_max" => maximum(fixed), "frozen_random_decode" => sum(fixed) // 9)
end
function exact_ok(ex)
    third = rat(P_UNIT["marginal"])
    all(==(third), ex["marginal_train"]) && all(==(third), ex["marginal_unseen"]) &&
        ex["node_indep_train"] == ex["node_indep_unseen"] == Set([rat(P_UNIT["node_indep"])]) &&
        ex["pi_unknown_train"] == ex["pi_unknown_unseen"] == (rat(P_UNIT["pi_unknown_acc"]), rat(P_UNIT["pi_unknown_acc"])) &&
        ex["r_dist"] == rat.(P_UNIT["r_dist"]) && all(==(rat(P_UNIT["offdiag_policy_unseen"])), ex["offdiag_policy_unseen"]) &&
        ex["fixed_k1_upper"] === rat(P_UNIT["fixed_k1_upper"]) && ex["known_pi_k3"] === rat(P_UNIT["known_pi_k3"]) &&
        ex["holistic_sym_unseen"] === rat(P_UNIT["holistic_sym_unseen"]) &&
        ex["frozen_fixed_max"] === rat(P_UNIT["frozen_fixed_max"]) && ex["frozen_random_decode"] === rat(P_UNIT["frozen_random_decode"])
end
function fingerprint(seed)
    rs = runs(seed)
    io = IOBuffer()
    for g in C.GROUPS
        r = rs[g]
        write(io, r.world.pi, r.rewards, r.θ1, r.θend, r.A.voc.b, r.unseen, r.unseen_r, r.seen, r.mask1..., r.mask2..., r.ghat_unseen)
        foreach(U -> write(io, U), r.A.voc.U)
        foreach(M -> write(io, M), r.B.C)
    end
    bytes2hex(sha256(take!(io)))
end
const NC = TASK.n_cycles
function u1()
    @assert length(CYCLES) == length(unique(CYCLES)) == P_UNIT["n_cycles"] == NC
    for π in CYCLES
        v, seen = 1, Int[]
        for _ in 1:6
            push!(seen, v)
            v = π[v]
        end
        @assert v == 1 && length(unique(seen)) == 6
    end
    @assert (P_UNIT["n_xm"], P_UNIT["n_train"], P_UNIT["n_unseen"]) == (TASK.n_xm, TASK.n_train, TASK.n_unseen)
    ex = exact_values()
    @assert exact_ok(ex) ex
    # 別プロセス SHA-256 一致（校正シードのみ）
    hashes = [fingerprint(s) for s in SEEDS.sha_seeds]
    script = "include(" * repr(joinpath(ROOT, FILES[2])) * "); foreach(println, fingerprint.(C.SEEDS.sha_seeds))"
    child = readlines(`$(Base.julia_cmd()) --startup-file=no --project=$(dirname(dirname(ROOT))) -e $script`)
    @assert child == hashes && length(unique(hashes)) == length(hashes)
    s(x) = string(numerator(x), "//", denominator(x))
    println("U1 cycles=", NC, " xm=", length(XM), " train=", length(TRAIN_IN), " unseen=", length(UNSEEN_IN),
            " marginal(train,unseen)=all ", s(ex["marginal_train"][1]), " node_indep(train,unseen)=all ", s(only(ex["node_indep_train"])), " (I(c_d;v)=0)", " pi_unknown(train,unseen)=", s.(ex["pi_unknown_train"]), ",", s.(ex["pi_unknown_unseen"]),
            " r_dist=", s.(ex["r_dist"]), " offdiag_policy_unseen=", s.(ex["offdiag_policy_unseen"]),
            " FIXED_K1_upper=", s(ex["fixed_k1_upper"]), " known_pi_k3=", s(ex["known_pi_k3"]),
            " HOLISTIC_9_sym=", s(ex["holistic_sym_unseen"]), " A_FROZEN(fixed_max,random)=(", s(ex["frozen_fixed_max"]), ",", s(ex["frozen_random_decode"]), ")",
            " SHA256(parent==child)=", join(hashes, ","), " PASS")
end

# ---------------- U2: 有限差分・MAC・REINFORCE ----------------
function fd_check(grad!, θ, obs, ys)
    gr = zeros(length(θ))
    grad!(gr, θ, obs, ys, Ref(0))
    err = 0.0
    for i in eachindex(θ)
        θp, θm = copy(θ), copy(θ)
        θp[i] += 1e-6
        θm[i] -= 1e-6
        fp = grad!(zeros(length(θ)), θp, obs, ys, Ref(0))
        fm = grad!(zeros(length(θ)), θm, obs, ys, Ref(0))
        err = max(err, abs((fp - fm) / 2e-6 - gr[i]))
    end
    err
end
function net_minpre(θ, obs, nin, H)
    mn = Inf
    for o in obs
        x = C.feat!(zeros(nin), o)
        for i in 1:H
            a = θ[H * nin + i]
            for j in 1:nin
                a += θ[i + H * (j-1)] * x[j]
            end
            mn = min(mn, abs(a))
        end
    end
    mn
end
const NET_KINDS = (:mlp, :lin, :mlp240)
const NET_NAMES = ("MLP120", "LIN", "MLP240")
function u2()
    # MAC（推論、積和だけ・バイアス別計上）: TRM_SHARED 108+12=120、FIXED_K1 36+12=48、MLP120 120、LIN 108、MLP240 240。主方式・主対照は <= 120
    o = UNSEEN_IN[1]
    mt, m1 = Ref(0), Ref(0)
    C.trm_ghat(C.col_softmax(zeros(36)), o, TASK.k_max, mt)
    C.trm_ghat(C.col_softmax(zeros(36)), o, 1, m1)
    nm = map(NET_KINDS) do k
        nin, H, _ = C.NETS[k]
        m = Ref(0)
        C.net_ghat(zeros(C.net_size(nin, H)), nin, H, o, m)
        m[]
    end
    nps = map(k -> C.net_size(C.NETS[k][1], C.NETS[k][2]), NET_KINDS)
    lim = C.BUDGET.mac_limit
    @assert (mt[], m1[], nm...) == (P_UNIT["trm_mac"], P_UNIT["k1_mac"], P_UNIT["mlp_mac"], P_UNIT["lin_mac"], P_UNIT["mlp240_mac"])
    @assert nps == (P_UNIT["mlp_params"], P_UNIT["lin_params"], P_UNIT["mlp240_params"])
    @assert all(i -> length(C.AgentA(SEEDS.calib_seed, NET_KINDS[i]).reasoner.θ) == nps[i], 1:3)
    @assert max(mt[], m1[], nm[1]) <= lim
    # 質量保存: 一様 P で各軸 Σ_a p_d(a) = 1（k = 1, k_max）、既知 π の置換行列で v* に質量 1・残存 0・p_d(g_d*) = 1
    V, h, p = zeros(6, TASK.k_max + 1), zeros(6), zeros(6)
    for o in [TRAIN_IN; UNSEEN_IN], k in (1, TASK.k_max)
        R3 = C.trm_forward!(V, h, C.col_softmax(zeros(36)), o, k, Ref(0))
        C.trm_readout!(p, h, R3, o, Ref(0))
        @assert abs(sum(p[1:3]) - 1.0) < 1e-14 && abs(sum(p[4:6]) - 1.0) < 1e-14
    end
    for π in CYCLES[1:7:end], o in TRAIN_IN
        Pπ = zeros(6, 6)
        for j in 1:6
            Pπ[π[j], j] = 1.0
        end
        R3 = C.trm_forward!(V, h, Pπ, o, TASK.k_max, Ref(0))
        C.trm_readout!(p, h, R3, o, Ref(0))
        g = C.truth(o, C.hit(π, o)[2])
        @assert R3 == 0.0 && h[C.hit(π, o)[2]] == 1.0 && p[g[1]] == 1.0 && p[3 + g[2]] == 1.0
    end
    # 有限差分（L2 込みの総損失）: 通常域と飽和域。後半 12 個は 2 軸の正解を独立に引き、別々の節点を指す組も通す
    rng = C.SplitMix64(UInt64(SEEDS.calib_seed))
    πc = CYCLES[C.pick!(rng, NC)]
    obs = [TRAIN_IN[C.pick!(rng, NS)] for _ in 1:24]
    ys = [C.truth(o, C.hit(πc, o)[2]) for o in obs]
    for n in 13:24
        ys[n] = (C.pick!(rng, 3), C.pick!(rng, 3))
    end
    θt = [2.0 * C.unif!(rng) - 1.0 for _ in 1:36]
    # 飽和域: W = 12·(π_c の置換行列) + 一様雑音（各列の softmax が 0.99 超に張り付く）
    θts = [2.0 * C.unif!(rng) - 1.0 for _ in 1:36]
    for j in 1:6
        θts[πc[j] + 6(j-1)] += 12.0
    end
    Ps = C.col_softmax(θts)
    @assert all(j -> maximum(Ps[:, j]) > 0.99, 1:6)
    errs = ["TRM" => fd_check(C.trm_grad!, θt, obs, ys), "TRM_sat" => fd_check(C.trm_grad!, θts, obs, ys)]
    for (k, name) in zip(NET_KINDS, NET_NAMES)
        nin, H, _ = C.NETS[k]
        n = C.net_size(nin, H)
        f = (gr, θ, ob, y, m) -> C.net_grad!(gr, θ, ob, y, nin, H, m)
        θn = [0.5 * (2.0 * C.unif!(rng) - 1.0) for _ in 1:n]
        θs = [4.0 * (2.0 * C.unif!(rng) - 1.0) for _ in 1:n]
        H > 0 && @assert net_minpre(θn, obs, nin, H) > 1e-4 && net_minpre(θs, obs, nin, H) > 1e-4
        push!(errs, name => fd_check(f, θn, obs, ys), name * "_sat" => fd_check(f, θs, obs, ys))
    end
    @assert maximum(last, errs) < GATES.grad_tol errs
    # 1 bit REINFORCE: U[ĝ, j] の更新方向 (1[j = w] - π(j)) = ∂ log π(w | ĝ) / ∂ U[ĝ, j]（有限差分）
    rerr = 0.0
    for n in 1:20
        Uq = [4.0 * (2.0 * C.unif!(rng) - 1.0) for _ in 1:3, _ in 1:3]
        row, w = C.pick!(rng, 3), C.pick!(rng, 3)
        p = C.softmax_row(Uq, row)
        for j in 1:3
            Up, Um = copy(Uq), copy(Uq)
            Up[row, j] += 1e-6
            Um[row, j] -= 1e-6
            fd = (log(C.softmax_row(Up, row)[w]) - log(C.softmax_row(Um, row)[w])) / 2e-6
            rerr = max(rerr, abs(fd - ((j == w ? 1.0 : 0.0) - p[j])))
        end
    end
    @assert rerr < GATES.grad_tol
    # 更新順（adv → 方策勾配 → ベースライン → 減衰）のビット一致と凍結時の不変
    for rs in (0, 1)
        U0 = [[2.0 * C.unif!(rng) - 1.0 for _ in 1:3, _ in 1:3] for _ in 1:2]
        gh, w = (2, 3), (1, 2)
        ps = [C.softmax_row(U0[d], gh[d]) for d in 1:2]
        Vb = C.VocabA(deepcopy(U0), 0.3, false, gh, w, deepcopy(ps))
        C.vocab_step!(Vb, rs)
        adv = rs - 0.3
        for d in 1:2
            E = copy(U0[d])
            for j in 1:3
                E[gh[d], j] += CPC.lr_A * adv * ((j == w[d] ? 1.0 : 0.0) - ps[d][j])
            end
            E .*= CPC.u_decay
            @assert reinterpret(UInt64, vec(Vb.U[d])) == reinterpret(UInt64, vec(E))
        end
        @assert Vb.b === (1.0 - CPC.alpha_b) * 0.3 + CPC.alpha_b * rs
        Vf = C.VocabA(deepcopy(U0), 0.3, true, gh, w, deepcopy(ps))
        C.vocab_step!(Vf, rs)
        @assert all(d -> reinterpret(UInt64, vec(Vf.U[d])) == reinterpret(UInt64, vec(U0[d])), 1:2) && Vf.b === 0.3
    end
    @assert rejects(() -> C.vocab_step!(C.VocabA([zeros(3, 3), zeros(3, 3)], CPC.b0, false, (1, 1), (1, 1), [fill(1/3, 3), fill(1/3, 3)]), 2))
    # 校正シード 12345 の参考（判定外）
    rs = runs(SEEDS.calib_seed)
    r = rs[:AT2_2STAGE]
    println("U2 MAC(TRM,K1,MLP120,LIN,MLP240)=(", mt[], ",", m1[], ",", join(nm, ","), ") main+controls<=", lim, " params(MLP120,LIN,MLP240)=", nps,
            " FD=", join((k * "=" * @sprintf("%.1e", e) for (k, e) in errs), ","), " REINFORCE_FD=", @sprintf("%.1e", rerr),
            " update_order_bitexact=2/2 frozen_noop=2/2 calib12345 AT2_2STAGE(unseen,seen,ghat)=(", r.unseen, ",", r.seen, ",", r.ghat_unseen,
            ") reward_last100=", sum(r.rewards[end-99:end]), " PASS")
end

# ---------------- U3: 軸別遮断の合成反例・凍結 ----------------
function u3()
    honest_s(π) = o -> C.PublicSignal(C.truth(o, C.hit(π, o)[2])...)
    honest_a = (s, c) -> (c.s1[s.w1], c.s2[s.w2])
    copy1_s(π) = o -> (g = C.truth(o, C.hit(π, o)[2]); C.PublicSignal(g[1], g[1]))
    copy1_a = (s, c) -> (c.s1[s.w1], c.s2[s.w1])
    copy2_s(π) = o -> (g = C.truth(o, C.hit(π, o)[2]); C.PublicSignal(g[2], g[2]))
    copy2_a = (s, c) -> (c.s1[s.w2], c.s2[s.w2])
    for π in CYCLES
        for (sp, ac, honest) in ((honest_s(π), honest_a, true), (copy1_s(π), copy1_a, false), (copy2_s(π), copy2_a, false))
            un = C.eval_inputs(sp, ac, π, UNSEEN_IN)
            m1, m2 = C.eval_mask(sp, ac, π, UNSEEN_IN, 1), C.eval_mask(sp, ac, π, UNSEEN_IN, 2)
            @assert un.hits == NU   # 片軸複製は未見の主対角では満点を取る
            @assert mask_ok(m1, m2) == honest (m1, m2)
            honest && @assert (m1, m2) == ((NU, 3NU), (3NU, NU))
            honest || @assert C.eval_inputs(sp, ac, π, TRAIN_IN).hits == 0
        end
    end
    rs = runs(SEEDS.calib_seed)
    # A_FROZEN_VOCAB は A の語彙を 1 ビットも動かさない（B は動く）
    f = rs[:A_FROZEN_VOCAB]
    @assert all(U -> all(x -> x === 0.0, U), f.A.voc.U) && f.A.voc.b === CPC.b0 && any(M -> any(!=(CPC.cB_init), M), f.B.C)
    # 2 期制の後半で推論器の重みは 0 ビット変化（JOINT は変化する）。2 期制の語彙は動く
    for g in C.GROUPS
        same = reinterpret(UInt64, rs[g].θ1) == reinterpret(UInt64, rs[g].θend)
        @assert same == (g !== :AT2_JOINT) g
    end
    @assert any(U -> any(!=(0.0), U), rs[:AT2_2STAGE].A.voc.U)
    # FIXED_K1 の第 1 期は TRM_SHARED と同一の 3 段学習: 第 1 期末の重みが AT2_2STAGE とビット完全一致（第 1 期に学習した P_π を k = 1 で打ち切るだけ）
    @assert reinterpret(UInt64, rs[:FIXED_K1].θ1) == reinterpret(UInt64, rs[:AT2_2STAGE].θ1) && rs[:FIXED_K1].A.k == 1 && rs[:AT2_2STAGE].A.k == TASK.k_max
    # 負の対照: 同じ重みでも k = 1 の打ち切りは k_max と異なる (ĝ1, ĝ2) を出す入力がある（打ち切りが実際に効いている）
    Pk = C.col_softmax(rs[:FIXED_K1].θend)
    nk = count(o -> C.trm_ghat(Pk, o, 1, Ref(0)) != C.trm_ghat(Pk, o, TASK.k_max, Ref(0)), UNSEEN_IN)
    @assert nk > 0
    # 評価文脈: 固定恒等文脈の正答数は全 36 文脈と一致
    r = rs[:AT2_2STAGE]
    π = CYCLES[r.world.pi]
    hs = [C.eval_inputs(C.greedy_speaker(r.A), C.greedy_actor(r.B), π, UNSEEN_IN; ctx = C.CtxB(s1, s2)).hits for s1 in PERMS3, s2 in PERMS3]
    @assert all(==(r.unseen), hs)
    println("U3 synthetic(120 worlds): honest mask=((360,1080),(1080,360)) PASS-gate; copy-axis-1/2 cheats unseen=360/360 but mask gate FAIL, seen=0;",
            " A_FROZEN U_A bit-unchanged; reasoner theta bit-unchanged in phase 2 (", length(C.GROUPS) - 1, " two-stage groups), changed in JOINT;",
            " FIXED_K1 phase-1 theta == AT2_2STAGE phase-1 theta (bit-exact, 36/36), k=1 vs k_max differ on ", nk, "/", NU, " unseen; context invariance 36/36 PASS")
end

# ---------------- U4: テレパシー閾値 0・帯域レベル 1 ----------------
function reach_types!(acc, T)
    T in acc && return acc
    push!(acc, T)
    if T isa Union
        foreach(S -> reach_types!(acc, S), Base.uniontypes(T))
    elseif T isa DataType && (T <: AbstractArray || T <: Tuple)
        foreach(p -> p isa Type && reach_types!(acc, p), T.parameters)
    elseif T isa DataType && isstructtype(T) && parentmodule(T) === C
        foreach(S -> reach_types!(acc, S), fieldtypes(T))
    end
    acc
end
sigs(f) = [Tuple(Base.unwrap_unionall(m.sig).parameters[2:end]) for m in methods(f)]
function fbody(src, name)
    i = findfirst("function " * name * "(", src)
    if i === nothing
        l = findfirst(x -> startswith(x, name * "("), split(src, '\n'))
        return split(src, '\n')[l]
    end
    src[first(i):last(findnext("\nend\n", src, last(i)))]
end
# LLVM: fma / fmuladd / contract / fast / reassoc なし（仕様 §4 の U4。検査した関数数を返す）
function check_llvm()
    source = read(joinpath(ROOT, FILES[1]), String)
    @assert !occursin(r"@fastmath|\b(muladd|fma)\s*\(", source)
    V, Mx, R, VO, VI = Vector{Float64}, Matrix{Float64}, Base.RefValue{Int}, Vector{C.ObsA}, Vector{NTuple{2,Int}}
    KW = NamedTuple{(:greedy,),Tuple{Bool}}
    checks = ((C.col_softmax, Tuple{V}), (C.trm_forward!, Tuple{Mx,V,Mx,C.ObsA,Int,R}), (C.trm_readout!, Tuple{V,V,Float64,C.ObsA,R}),
        (C.trm_grad!, Tuple{V,V,VO,VI,R}), (C.trm_ghat, Tuple{Mx,C.ObsA,Int,R}), (C.feat!, Tuple{V,C.ObsA}),
        (C.net_forward!, Tuple{V,V,V,V,Int,R}), (C.net_grad!, Tuple{V,V,VO,VI,Int,Int,R}), (C.lse3, Tuple{V,Int}),
        (C.net_ghat, Tuple{V,Int,Int,C.ObsA,R}), (C.adam!, Tuple{V,V,C.Adam}), (C.l2!, Tuple{V,V,R}),
        (C.nll, Tuple{Float64}), (C.train!, Tuple{C.TRM}), (C.train!, Tuple{C.MLP}), (C.softmax_row, Tuple{Mx,Int}),
        (C.sample!, Tuple{C.SplitMix64,V}), (C.vocab_step!, Tuple{C.VocabA,Int}), (C.update_vocab_a!, Tuple{C.AgentA,Int}),
        (C.update_reasoner_a!, Tuple{C.AgentA,C.ObsA,NTuple{2,Int}}), (C.infer_ghat, Tuple{C.AgentA,C.ObsA,R}),
        (Core.kwcall, Tuple{KW,typeof(C.speak),C.AgentA,C.ObsA}), (Core.kwcall, Tuple{KW,typeof(C.act_b),C.AgentB,C.PublicSignal,C.CtxB}),
        (C.decode_b, Tuple{C.AgentB,C.PublicSignal,Bool}), (C.pick_row, Tuple{C.AgentB,Mx,Int,Bool}),
        (C.update_vocab_b!, Tuple{C.AgentB,C.PublicSignal,NTuple{2,Int}}), (C.b_local, Tuple{C.CtxB,NTuple{2,Int}}),
        (C.AgentA, Tuple{Int,Symbol}), (C.AgentB, Tuple{Int,Bool}), (C.run_group, Tuple{Int,Symbol}),
        (C.evaluate, Tuple{C.AgentA,C.AgentB,NTuple{6,Int}}), (C.argmax_first, Tuple{V}), (C.draw!, Tuple{C.SplitMix64}),
        (C.unif!, Tuple{C.SplitMix64}))
    for (fn, types) in checks
        ir = sprint(io -> code_llvm(io, fn, types; raw = true, debuginfo = :none))
        @assert !occursin(r"llvm\.(?:fma|fmuladd)\.|\b(?:contract|fast|reassoc)\b", ir) (fn, types)
    end
    length(checks)
end
# ソース走査（純粋関数）: # BEGIN AGENTS … # END AGENTS から注釈行を除いた本体、禁止参照の検出数
function agents_code(source::AbstractString)
    occursin("# BEGIN AGENTS", source) && occursin("# END AGENTS", source) || error("AGENTS block not found")
    block = split(split(source, "# BEGIN AGENTS")[2], "# END AGENTS")[1]
    # 先頭行は「# BEGIN AGENTS」見出しの残り（注釈）なので落とす
    join(filter(l -> !startswith(strip(l), "#"), split(block, '\n')[2:end]), '\n') * "\n"
end
const AGENTS_FORBIDDEN = r"\bWorld\b|CYCLES|getfield|\.pi\b|run_group|draw_trial|\bhit\(|\btruth\("
const VOCAB_A_FORBIDDEN = r"g_star|gstar|v_star|vstar|\bg\b|World|reasoner|\bbuf\b|\bys\b|ObsA|\bo\.|\.c1|\.c2|AgentB|PublicSignal|\bhit\("
scan_agents(code::AbstractString) = count(_ -> true, eachmatch(AGENTS_FORBIDDEN, code))
scan_vocab_a(code::AbstractString) = count(_ -> true, eachmatch(VOCAB_A_FORBIDDEN, fbody(code, "update_vocab_a!")))
function u4()
    @assert fieldnames(C.PublicSignal) == (:w1, :w2) && fieldtypes(C.PublicSignal) == (Int, Int)
    @assert fieldnames(C.ObsA) == (:x0, :m, :c1, :c2) && fieldnames(C.CtxB) == (:s1, :s2)
    @assert fieldnames(C.AgentA) == (:reasoner, :k, :voc, :rng, :seed) && fieldnames(C.AgentB) == (:C, :rng, :seed)
    @assert fieldnames(C.VocabA) == (:U, :b, :frozen, :last_g_hat, :last_w, :last_p)
    ra, rb, rv = reach_types!(Set{Any}(), C.AgentA), reach_types!(Set{Any}(), C.AgentB), reach_types!(Set{Any}(), C.VocabA)
    @assert !any(T -> T isa Type && (T <: C.World || T <: C.AgentB || T <: C.CtxB || T <: C.PublicSignal), ra)
    @assert !any(T -> T isa Type && (T <: C.World || T <: C.AgentA || T <: C.ObsA || T <: C.VocabA || T <: C.TRM || T <: C.MLP || T <: C.CtxB), rb)
    # A の語彙は観測・推論器・再生バッファへ届かない（v* は推論器のバッファにだけある）
    @assert !any(T -> T isa Type && (T <: C.ObsA || T <: C.TRM || T <: C.MLP || T <: C.World), rv)
    # メソッドのシグネチャ（相手・World・相手の観測を取らない）
    @assert sigs(C.speak) == [(C.AgentA, C.ObsA)]
    @assert sigs(C.update_vocab_a!) == [(C.AgentA, Int)] && sigs(C.vocab_step!) == [(C.VocabA, Int)]
    @assert sigs(C.update_reasoner_a!) == [(C.AgentA, C.ObsA, NTuple{2,Int})]
    @assert sigs(C.act_b) == [(C.AgentB, C.PublicSignal, C.CtxB)]
    @assert sigs(C.update_vocab_b!) == [(C.AgentB, C.PublicSignal, NTuple{2,Int})]
    @assert sigs(C.b_local) == [(C.CtxB, NTuple{2,Int})]
    afns = (C.speak, C.update_vocab_a!, C.vocab_step!, C.update_reasoner_a!, C.infer_ghat, C.train!, C.trm_grad!, C.net_grad!,
            C.trm_ghat, C.net_ghat, C.trm_forward!, C.trm_readout!, C.net_forward!, C.feat!, C.softmax_row, C.sample!, C.adam!, C.l2!)
    bfns = (C.act_b, C.decode_b, C.pick_row, C.update_vocab_b!, C.b_local)
    nm = 0
    for f in afns, sg in sigs(f)
        @assert !any(T -> T isa Type && (T <: C.World || T <: C.AgentB || T <: C.CtxB), sg) f
        nm += 1
    end
    for f in bfns, sg in sigs(f)
        @assert !any(T -> T isa Type && (T <: C.World || T <: C.AgentA || T <: C.ObsA || T <: C.VocabA), sg) f
        nm += 1
    end
    # ソース走査（# BEGIN AGENTS … # END AGENTS、注釈行を除く）
    source = read(joinpath(ROOT, FILES[1]), String)
    code = agents_code(source)
    @assert scan_agents(code) == 0 && scan_vocab_a(code) == 0
    # 負例: 禁止参照を埋め込んだ偽ソースは必ず検出される（注釈行は落ちる・ブロックなしは拒否）
    fake(x) = "# BEGIN AGENTS hdr\nstruct AgentA end\n" * x * "\n# END AGENTS\n"
    neg_a = ("w = World(1)", "p = CYCLES[1]", "x = getfield(A, :voc)", "q = w.pi", "r = run_group(1, :X)", "t = truth(o, 1)", "h = hit(p, o)")
    @assert all(x -> scan_agents(agents_code(fake(x))) > 0, neg_a)
    @assert scan_agents(agents_code(fake("# World CYCLES\nok = 1"))) == 0
    neg_v = ("A.voc.b .+= g_star[1]", "vocab_step!(A.voc, v_star)", "f(o::ObsA) = o.c1", "A.reasoner")
    @assert all(x -> scan_vocab_a(agents_code(fake("function update_vocab_a!(A::AgentA, r::Int)\n    " * x * "\nend\n"))) > 0, neg_v)
    @assert all(x -> scan_vocab_a(agents_code(fake("update_vocab_a!(A::AgentA, r::Int) = (" * x * "; A)"))) > 0, neg_v)
    @assert rejects(() -> agents_code("no block here"))
    nl = check_llvm()
    @assert strip(fbody(code, "update_vocab_a!")) == "update_vocab_a!(A::AgentA, r_succ::Int) = (vocab_step!(A.voc, r_succ); A)"
    @assert !occursin(r"g_star|gstar|v_star|vstar|\bg\b|World|reasoner|\bbuf\b|\bys\b|ObsA|\bo\.|\.c1|\.c2|AgentB|PublicSignal|\bhit\(", fbody(code, "vocab_step!"))
    @assert !occursin(r"g_star|gstar|v_star|vstar|World|AgentB|CtxB|\bbuf\b|\bys\b", fbody(code, "speak"))
    # 推論器の更新だけが g* を受け、g* は推論器の再生バッファにだけ入る
    @assert occursin("push!(L.ys, g_star)", fbody(code, "update_reasoner_a!")) && count("g_star", code) == 2
    @assert !occursin(r"\bvoc\b|\.U\b", fbody(code, "update_reasoner_a!"))
    for name in ("pick_row", "decode_b", "act_b", "update_vocab_b!")
        @assert !occursin(r"AgentA|ObsA|World|reasoner|\bvoc\b|v_star|\bx0\b", fbody(code, name)) name
    end
    @assert !occursin(r"AgentA|ObsA|World|reasoner|\bvoc\b|v_star|\bx0\b", fbody(code, "b_local"))
    # 独立シード（全帯 + 校正）: A・B・環境の初期状態が互いに異なる
    S = SEEDS
    allseeds = [S.calib_seed; collect(S.cal_start:S.cal_end); collect(S.dev_start:S.dev_end); collect(S.eval_start:S.eval_end)]
    @assert all(s -> length(unique((C.seed_a(s), C.seed_b(s), UInt64(s)))) == 3, allseeds)
    @assert all(s -> C.AgentA(s, :trm).rng.state != C.AgentB(s, false).rng.state, allseeds[1:2])
    # 動的: 実際の走行で配列を共有しない・送信語は字母内（因子化 3×3、HOLISTIC_9 は 9 語 × w2 = 0）
    rs = runs(SEEDS.calib_seed)
    nb = 0
    for g in C.GROUPS
        r = rs[g]
        @assert !any(U -> any(M -> U === M, r.B.C), r.A.voc.U) && r.A.voc.U !== r.B.C
        hol = g === :HOLISTIC_9
        @assert all(s -> hol ? (1 <= s[1] <= 9 && s[2] == 0) : (1 <= s[1] <= 3 && 1 <= s[2] <= 3), r.sigs)
        @assert length(r.sigs) <= 9
        nb = max(nb, length(r.sigs))
    end
    println("U4 PublicSignal=(w1::Int,w2::Int) AgentA/AgentB/VocabA reachable types isolated; signatures exact 6/6;",
            " A-side/B-side methods without World/partner=", nm, "; AGENTS block refs(World,CYCLES,hit,truth,getfield)=0;",
            " update_vocab_a! = vocab_step!(A.voc, r_succ) refs(g,g_star,v_star,ObsA,reasoner,buffer)=0; g_star only in update_reasoner_a! -> reasoner buffer;",
            " seeds A!=B!=env ", length(allseeds), "/", length(allseeds), "; no shared arrays ", length(C.GROUPS), "/", length(C.GROUPS), "; signals<=", nb,
            " (log2 9=", round(log2(9); digits = 2), " bit); fake-source negatives rejected ", length(neg_a) + 2length(neg_v) + 1, "/", length(neg_a) + 2length(neg_v) + 1,
            "; LLVM_flags(fma,fmuladd,contract,fast,reassoc)=0/", nl, " PASS")
end

# ---------------- U5: 帯・凍結照合・EVAL 保護 ----------------
in_dir(dir, root) = let d = normpath(dir), r = normpath(root); d == r || startswith(d, r * Base.Filesystem.path_separator) end
function u5()
    S = SEEDS
    bands = (S.cal_start:S.cal_end, S.dev_start:S.dev_end, S.eval_start:S.eval_end)
    @assert all(b -> length(b) == GATES.n_seeds, bands)
    @assert all(isdisjoint(bands[i], bands[j]) for i in 1:3 for j in i+1:3)
    @assert (S.cal_start, S.dev_start, S.eval_start) == (73156901, 73156101, 73156201)
    # r1.0 の破棄帯 73155xxx（cal/dev/eval）と非重複
    @assert all(b -> isdisjoint(b, 73155000:73155999), bands) && all(s -> !(s in 73155000:73155999), S.sha_seeds)
    @assert all(b -> !(S.calib_seed in b), bands) && all(s -> s == S.calib_seed || s in bands[1], S.sha_seeds)
    @assert in_dir(ROOT, ROOT) && in_dir(joinpath(ROOT, "sub"), ROOT) && !in_dir(ROOT * "_backup", ROOT)
    hits = String[]
    repo = dirname(dirname(ROOT))
    for (dir, _, files) in walkdir(joinpath(repo, "experiments")), f in files
        in_dir(dir, ROOT) && continue
        any(e -> endswith(f, e), (".jl", ".toml")) || continue
        occursin(r"73156[129]\d{2}", read(joinpath(dir, f), String)) && push!(hits, joinpath(dir, f))
    end
    for f in readdir(joinpath(repo, "discussion", "specs"); join = true)
        f == SPEC && continue
        endswith(f, ".md") && occursin(r"73156[129]\d{2}", read(f, String)) && push!(hits, f)
    end
    @assert isempty(hits) hits
    # EVAL は main でも走行関数でも拒否
    @assert rejects(() -> main(["--mode", "eval"]))
    @assert rejects(() -> main(["--mode", "eval", "--freeze", FREEZE]))
    @assert rejects(() -> C.run_group(S.eval_start, :AT2_2STAGE)) && rejects(() -> C.run_seed(S.eval_end))
    # DEV は凍結照合が通らなければ始めない（存在しない凍結ファイル。本物が無いときは既定の経路でも確かめる）
    @assert rejects(() -> main(["--mode", "dev"]; freeze = joinpath(ROOT, "freeze-missing-for-u5.txt")))
    isfile(FREEZE) || @assert rejects(() -> main(["--mode", "dev"]))
    manifest = join((digest(joinpath(ROOT, f)) * "  " * f for f in FILES), "\n")
    @assert rejects(() -> verify_manifest(manifest))
    manifest *= "\n" * digest(SPEC) * "  " * relpath(SPEC, ROOT)
    @assert verify_manifest(manifest) == 4
    @assert rejects(() -> verify_manifest(""))
    @assert rejects(() -> verify_manifest(repeat("0", 64) * manifest[65:end]))
    @assert rejects(() -> verify_manifest(manifest * "\n" * manifest))
    # go11 = false なら DEV 反復を始めない（run が呼ばれたら例外）
    @assert dev(S.dev_start:S.dev_end; s11 = () -> (false, Dict{String,Any}()), run = s -> error("DEV touched")) == false
    frozen = isfile(FREEZE) ? string(verify_freeze(), "/4") : "absent(dev refused)"
    println("U5 bands(cal,dev,eval)=disjoint,32 each; disjoint from discarded 73155xxx; 73156(1|2|9)xx outside own files+spec=0; eval refused (main, run_group, run_seed);",
            " dev refused without valid freeze; go11=false stops before DEV; manifest checks PASS; freeze=", frozen)
end

# ---------------- 集計（CAL 参考・DEV 判定で共通） ----------------
function cp_upper(k, n, α)
    k >= n && return 1.0
    cdf(p) = sum(binomial(n, i) * p^i * (1 - p)^(n - i) for i in 0:k)
    lo, hi = 0.0, 1.0
    for _ in 1:200
        mid = (lo + hi) / 2
        cdf(mid) > α ? (lo = mid) : (hi = mid)
    end
    hi
end
# 異ペア交換: ペア i の A（世界 π_i）× ペア j の B（i ≠ j）
function cross_pairs(rs, g)
    n = length(rs)
    sigs = [[C.speak(rs[i][g].A, o; greedy = true) for o in UNSEEN_IN] for i in 1:n]
    truths = [[C.truth(o, C.hit(CYCLES[rs[i][g].world.pi], o)[2]) for o in UNSEEN_IN] for i in 1:n]
    tot, np, nmatch = 0, 0, 0
    for i in 1:n, j in 1:n
        i == j && continue
        B = rs[j][g].B
        tot += count(k -> C.act_b(B, sigs[i][k], C.CTX_ID; greedy = true) == truths[i][k], eachindex(UNSEEN_IN))
        np += 1
        nmatch += C.dialect_match(rs[i][g].A, B)
    end
    (hits = tot, pairs = np, mean = tot / (np * NU), match = nmatch)
end
pct(x) = @sprintf("%.2f%%", 100x)
function group_line(rs, g)
    ns = length(rs)
    u = [r[g].unseen for r in rs]
    ur = [sum(r[g].unseen_r[k] for r in rs) / sum(r[g].n_r[k] for r in rs) for k in 1:3]
    fac = g !== :HOLISTIC_9
    println("  ", rpad(string(g), 22), " unseen mean=", pct(sum(u) / (ns * NU)), " min=", minimum(u), "/", NU,
            " r=1,2,3=", join(pct.(ur), ","), " seen=", pct(sum(r[g].seen for r in rs) / (ns * NS)),
            " inj(both)=", count(r -> all(r[g].inj), rs), "/", ns,
            fac ? string(" MASK_1(ax1,ax2)=(", pct(sum(r[g].mask1[1] for r in rs) / (3NU * ns)), ",", pct(sum(r[g].mask1[2] for r in rs) / (3NU * ns)), ")",
                         " MASK_2(ax1,ax2)=(", pct(sum(r[g].mask2[1] for r in rs) / (3NU * ns)), ",", pct(sum(r[g].mask2[2] for r in rs) / (3NU * ns)), ")") : " MASK=n/a",
            " ghat_unseen=", pct(sum(r[g].ghat_unseen for r in rs) / (ns * NU)),
            " reward_last100=", pct(sum(sum(r[g].rewards[end-99:end]) for r in rs) / (100ns)))
end
const CONTROLS = (:FIXED_K1 => M_K1, :NONREC_MLP_120 => M_OT, :HOLISTIC_9 => M_OT, :A_FROZEN_VOCAB => M_OT)
# 1 シード同時成功（Step -1.4）の最初の失敗条件（0 は成功）
function first_failure(r, g)
    a = r[g]
    a.unseen >= NEED_U || return 1
    a.seen >= NEED_S || return 2
    all(a.inj) || return 3
    mask_ok(a.mask1, a.mask2) || return 4
    a.unseen - r[:FIXED_K1].unseen > M_K1 || return 5
    all(c -> a.unseen - r[c].unseen > M_OT, (:NONREC_MLP_120, :HOLISTIC_9, :A_FROZEN_VOCAB)) || return 6
    0
end
function judge(rs, seeds, label; main_group = :AT2_2STAGE)
    ns = length(rs)
    g = main_group
    println("[", label, " ", first(seeds), "..", last(seeds), "] main=", g)
    foreach(x -> group_line(rs, x), C.GROUPS)
    println("ghat_unseen (reasoner only, both axes, mean over ", ns, " seeds x ", NU, "): ",
            join([string(x, "=", pct(sum(r[x].ghat_unseen for r in rs) / (ns * NU))) for x in C.GROUPS], " "))
    # Step -1.2（32 シード平均）
    su, ss = sum(r[g].unseen for r in rs), sum(r[g].seen for r in rs)
    ninj = count(r -> all(r[g].inj), rs)
    m1 = (sum(r[g].mask1[1] for r in rs), sum(r[g].mask1[2] for r in rs))
    m2 = (sum(r[g].mask2[1] for r in rs), sum(r[g].mask2[2] for r in rs))
    cr = cross_pairs(rs, g)
    # ⑥ 線形抜け道の監査（LIN_ORACLE の未見平均 < 50%）。仕様 §4 が Step -1.2 の列挙に含めるので、保守的に GO の条件へ入れる
    lin = sum(r[:LIN_ORACLE].unseen for r in rs)
    ling = sum(r[:LIN_ORACLE].ghat_unseen for r in rs)
    lin_ok = ling // (NU * ns) < rationalize(GATES.lin_max) && lin // (NU * ns) < rationalize(GATES.lin_max)
    T3 = 3NU * ns
    c12 = (su // (NU * ns) >= rationalize(GATES.acc_unseen), ss // (NS * ns) >= rationalize(GATES.acc_seen),
           ninj // ns >= rationalize(GATES.inj_rate),
           m1[2] // T3 >= rationalize(GATES.mask_keep) && m1[1] // T3 <= rationalize(GATES.mask_cut) &&
           m2[1] // T3 >= rationalize(GATES.mask_keep) && m2[2] // T3 <= rationalize(GATES.mask_cut),
           cr.hits // (NU * cr.pairs) < rationalize(GATES.cross_max), lin_ok)
    go12 = all(c12)
    println("Step -1.2 unseen=", pct(su / (NU * ns)), " seen=", pct(ss / (NS * ns)), " injective=", ninj, "/", ns,
            " MASK_1(ax1,ax2)=(", pct(m1[1] / T3), ",", pct(m1[2] / T3), ") MASK_2(ax1,ax2)=(", pct(m2[1] / T3), ",", pct(m2[2] / T3), ")",
            " CROSS_PAIR_SWAP mean=", pct(cr.mean), " over ", cr.pairs, " pairs, chance_full_match=", cr.match, "/", cr.pairs,
            " (theory 1/36 → ", round(cr.pairs / 36; digits = 1), ") LIN_ORACLE unseen=", pct(lin / (NU * ns)), " ghat_unseen=", pct(ling / (NU * ns)),
            lin_ok ? " (< 50%, linear shortcut 0)" : " (>= 50%: WARNING linear shortcut)", " conds=", c12, " GO=", go12)
    # Step -1.3（未見の同一シード対比較）
    kreq = max(1, GATES.wins_required - (GATES.n_seeds - ns))
    act = Dict{String,Any}("step12_unseen_mean" => su / (NU * ns), "step12_seen_mean" => ss / (NS * ns), "step12_injective" => ninj,
        "step12_mask1_ax1" => m1[1] / T3, "step12_mask1_ax2" => m1[2] / T3, "step12_mask2_ax1" => m2[1] / T3, "step12_mask2_ax2" => m2[2] / T3,
        "step12_cross_mean" => cr.mean, "step12_cross_match" => cr.match, "step12_lin_unseen_mean" => lin / (NU * ns), "step12_lin_ghat_unseen_mean" => ling / (NU * ns), "step12_lin_ok" => lin_ok,
        "step12_go" => go12)
    go13 = true
    for (c, mg) in CONTROLS
        d = sum(r[g].unseen - r[c].unseen for r in rs)
        wins = count(r -> r[g].unseen > r[c].unseen, rs)
        ok = d >= mg * ns && wins >= kreq
        go13 &= ok
        println("Step -1.3 vs ", rpad(string(c), 15), " mean_diff=", @sprintf("%+.2f", 100d / (NU * ns)), "pt (need >= ",
                round(100mg / NU; digits = 1), "pt) wins=", wins, "/", ns, " (need >= ", kreq, ") ", ok ? "PASS" : "FAIL")
        act["step13_diff_" * string(c)] = d / (NU * ns)
        act["step13_wins_" * string(c)] = wins
    end
    println("Step -1.3 GO=", go13)
    # Step -1.4（1 シード同時成功）
    ff = [first_failure(r, g) for r in rs]
    hist = [count(==(k), ff) for k in 1:6]
    kf = count(!=(0), ff)
    ε = cp_upper(kf, ns, 0.05)
    go14 = kf <= GATES.k_fail_max && ε <= GATES.eps_total
    for (i, f) in enumerate(ff)
        f > 0 && println("  seed ", seeds[i], " first_failure=", f)
    end
    println("Step -1.4 first_failures(unseen,seen,inj,mask,K1,others)=", hist, " k_fail=", kf, "/", ns,
            " eps_emp(CP 95%)=", round(ε; digits = 4), " GO=", go14)
    merge!(act, Dict("step13_go" => go13, "step14_k_fail" => kf, "step14_go" => go14))
    go12, go13, go14, act
end
# AT2_JOINT の参考比較（合否外）
function joint_reference(rs, seeds)
    ns = length(rs)
    d = sum(r[:AT2_2STAGE].unseen - r[:AT2_JOINT].unseen for r in rs)
    w2 = count(r -> r[:AT2_2STAGE].unseen > r[:AT2_JOINT].unseen, rs)
    wj = count(r -> r[:AT2_JOINT].unseen > r[:AT2_2STAGE].unseen, rs)
    cj = cross_pairs(rs, :AT2_JOINT)
    ffj = [first_failure(r, :AT2_JOINT) for r in rs]
    println("AT2_JOINT reference: unseen(2STAGE-JOINT)=", @sprintf("%+.2f", 100d / (NU * ns)), "pt wins(2STAGE,JOINT,tie)=(", w2, ",", wj, ",", ns - w2 - wj, ")",
            " JOINT CROSS_PAIR_SWAP=", pct(cj.mean), " match=", cj.match, "/", cj.pairs,
            " JOINT-as-main first_failures=", [count(==(k), ffj) for k in 1:6], " k_fail=", count(!=(0), ffj))
end
function cal_reference()
    seeds = SEEDS.cal_start:SEEDS.cal_end
    el = @elapsed rs = [runs(s) for s in seeds]
    println("---- CAL reference (", first(seeds), "..", last(seeds), ", 判定外・Step -1.2〜-1.4 の参考, ", round(el; digits = 1), "s) ----")
    judge(rs, seeds, "CAL")
    joint_reference(rs, seeds)
    println("---- end CAL reference ----")
end
function unit(; cal = true)
    println("phenomenal_claim=", C.phenomenal_claim)
    u1(); u2(); u3(); u4(); u5()
    println("U1-U5: PASS")
    cal && cal_reference()
    println("UNIT: PASS")
    true
end

# ---------------- dev（凍結後のみ） ----------------
function step11()
    ex = exact_values()
    go = exact_ok(ex)
    println("Step -1.1 exact enumeration (U1-U5 passed in unit()) GO=", go)
    go, Dict{String,Any}("step11_fixed_k1_upper" => Float64(ex["fixed_k1_upper"]), "step11_pi_unknown" => Float64(ex["pi_unknown_unseen"][2]),
                         "step11_holistic_sym" => Float64(ex["holistic_sym_unseen"]), "step11_frozen_max" => Float64(ex["frozen_fixed_max"]),
                         "step11_go" => go)
end
function dev(seeds = SEEDS.dev_start:SEEDS.dev_end; s11 = step11, run = C.run_seed)
    go11, actual = s11()
    if !go11
        println("Step -1.1 No-Go: DEV 反復（-1.2〜-1.4）を開始せず停止")
        return false
    end
    @assert issubset(seeds, SEEDS.dev_start:SEEDS.dev_end)
    el = @elapsed rs = [run(s) for s in seeds]
    println("DEV run time=", round(el; digits = 1), "s")
    go12, go13, go14, act = judge(rs, seeds, "DEV")
    joint_reference(rs, seeds)
    merge!(actual, act)
    missing_keys = [k for k in keys(C.predictions["dev"]) if !haskey(actual, k)]
    @assert isempty(missing_keys) missing_keys
    @assert all(k -> haskey(actual, k), keys(C.predictions["dev"]))
    np_ = 0
    for (key, pred) in sort(collect(C.predictions["dev"]); by = Base.first)
        v = get(actual, key, missing)
        println("prediction ", key, " predicted=", pred, " actual=", v, " match=",
                v isa Number && pred isa Number && !(v isa Bool) ? abs(v - pred) <= 1e-9 : isequal(v, pred))
        np_ += 1
    end
    @assert np_ == length(C.predictions["dev"])
    go11 && go12 && go13 && go14
end

function main(args; freeze = FREEZE)
    any(==("eval"), args) && error("--mode eval は本段で禁止（EVAL 73156201..32 保護）")
    args == ["--mode", "unit"] && return unit()
    args == ["--mode", "dev"] || error("usage: --mode unit | --mode dev")
    n = verify_freeze(freeze)
    unit(cal = false)
    @assert verify_freeze(freeze) == n == 4
    ok = dev()
    verify_freeze(freeze)
    println(ok ? "VERDICT: AT2_PRE_GO" : "VERDICT: AT2_PRE_NO_GO")
    ok || exit(1)
    ok
end
if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    main(ARGS)
end
