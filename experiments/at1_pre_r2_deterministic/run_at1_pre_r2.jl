using SHA, InteractiveUtils, Printf
include("at1_pre_r2_core.jl")
using .AT1PreCore
const C = AT1PreCore
const ROOT = @__DIR__
const FILES = ("at1_pre_r2_core.jl", "run_at1_pre_r2.jl", "at1_pre_r2_predictions.toml")
const SPEC = normpath(joinpath(ROOT, "../..", C.config["meta"]["spec"]))
const FREEZE = normpath(joinpath(ROOT, "..", C.config["meta"]["freeze"]))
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
function verify_freeze()
    isfile(FREEZE) || error("freeze file missing: $FREEZE")
    verify_manifest(read(FREEZE, String))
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

# ---- 実行器の厳密期待値（既知世界、全 360 入力 × y* × プローブ観測を確率付きで列挙） ----
# 実際の実行器 bayes_trial を通す。p_max = 1 なのでプローブは高々 1 回で、観測 ±1 を返す応答の 2 通りで尽くせる。
function exec_expect(T, w)
    @assert TASK.p_max == 1
    o_hit(j, obs, y) = j == w.s ? (obs == y ? TASK.p_obs : 1.0 - TASK.p_obs) : TASK.p_tv
    tot = 0.0
    for oi in 1:TASK.n_inputs
        bh = BTAB[w.pi, oi]
        for y in (1, -1)
            py = bh == 0 ? 0.5 : bh == y ? 1.0 : 0.0
            py > 0.0 || continue
            rp = C.bayes_trial(T, INPUTS[oi], false, ProbeOracle((1, 1)))
            rm = C.bayes_trial(T, INPUTS[oi], false, ProbeOracle((-1, -1)))
            @assert rp.np <= 1 && rm.np <= 1 && rp.probe == rm.probe
            e = rp.probe == 0 ? (@assert(rp == rm); F(rp.go, y, rp.k, rp.np)) :
                o_hit(rp.probe, 1, y) * F(rp.go, y, rp.k, rp.np) + o_hit(rm.probe, -1, y) * F(rm.go, y, rm.k, rm.np)
            tot += py * e
        end
    end
    tot / TASK.n_inputs
end
function fingerprint(seed)
    r = C.episode(seed)
    io = IOBuffer()
    write(io, r.world.pi, r.world.s, r.nets, r.acc, r.accr, r.θtrm, r.θmlp, r.trm_mac_train, r.mlp_mac_train)
    for a in r.actions
        write(io, a...)
    end
    bytes2hex(sha256(take!(io)))
end

const P_UNIT = predictions["unit"]
# 正答数の閾値（A∪B 240 入力、有理数で厳密に整数化）: 95% → 228、+20pt → 48
const N_AB = count(!=(0), BTAB[1, :])
@assert all(c -> count(!=(0), BTAB[c, :]) == N_AB, 1:TASK.n_cycles) && N_AB == 240
const HIT_NEED = ceil(Int, rationalize(GATES.acc_threshold) * N_AB)
const MARGIN_HITS = Int(rationalize(GATES.mlp_margin) * N_AB)
@assert (HIT_NEED, MARGIN_HITS) == (228, 48)
function u1()
    @assert length(CYCLES) == length(unique(CYCLES)) == P_UNIT["n_cycles"] == TASK.n_cycles
    for π in CYCLES
        v, seen = 1, Int[]
        for _ in 1:6
            push!(seen, v)
            v = π[v]
        end
        @assert v == 1 && length(unique(seen)) == 6
    end
    @assert length(INPUTS) == length(unique(INPUTS)) == P_UNIT["n_inputs"] == TASK.n_inputs
    @assert all(o -> !o.m[o.x0] && count(o.m) == 3 && sort(collect(o.b[i] for i in 1:6 if o.m[i])) == [-1, 0, 1] &&
                     all(i -> o.m[i] || o.b[i] == 0, 1:6), INPUTS)
    @assert all(r -> 1 <= r <= 3, RTAB)
    rfreq = [count(==(r), RTAB) for r in 1:3]
    @assert rfreq .* 10 == [6, 3, 1] .* (TASK.n_cycles * TASK.n_inputs)
    # π 未知時の最適正答率（全 360 入力）
    accs = Float64[]
    for oi in 1:TASK.n_inputs
        np_ = count(c -> BTAB[c, oi] == 1, 1:TASK.n_cycles)
        n0 = count(c -> BTAB[c, oi] == 0, 1:TASK.n_cycles)
        pp = (np_ + 0.5 * n0) / TASK.n_cycles
        push!(accs, max(pp, 1.0 - pp))
    end
    @assert maximum(accs) == minimum(accs) == P_UNIT["pi_unknown_max_acc"]
    # 計画＝実行（同一 F、計画器の根の価値と実行器の厳密期待値）
    worlds = (World(1, 1), World(1, 2), World(60, 1), World(TASK.n_cycles, 2))
    diffs = [abs(value(known_tables(w), root(known_tables(w))) - exec_expect(known_tables(w), w)) for w in worlds]
    @assert maximum(diffs) < GATES.unit_value_tol
    # 別プロセス SHA-256 一致（校正シードのみ）
    hashes = [fingerprint(s) for s in SEEDS.sha_seeds]
    script = "include(" * repr(joinpath(ROOT, FILES[2])) * "); foreach(println, fingerprint.(C.SEEDS.sha_seeds))"
    child = readlines(`$(Base.julia_cmd()) --startup-file=no --project=$(dirname(dirname(ROOT))) -e $script`)
    @assert child == hashes && length(unique(hashes)) == length(hashes)
    # LLVM: fma / fmuladd / contract / fast / reassoc なし
    source = read(joinpath(ROOT, FILES[1]), String)
    @assert !occursin(r"@fastmath|\b(muladd|fma)\s*\(", source)
    V, Mx = Vector{Float64}, Matrix{Float64}
    R = Base.RefValue{Int}
    checks = ((F, Tuple{Int,Int,Int,Int}), (C.bayes_update!, Tuple{Bayes,Obs,Int,Int,Int}),
        (Tables, Tuple{Bayes}), (qvalues, Tuple{Tables,Node}), (value, Tuple{Tables,Node}),
        (probe_child, Tuple{Node,Float64,Int}), (think_children, Tuple{Tables,Node}),
        (C.col_softmax, Tuple{V}), (C.trm_forward!, Tuple{Mx,V,Mx,Obs,R}),
        (C.trm_grad!, Tuple{V,V,Vector{Obs},Vector{Int},R}), (C.mlp_forward!, Tuple{V,V,Obs,R}),
        (C.mlp_grad!, Tuple{V,V,Vector{Obs},Vector{Int},R}), (C.adam!, Tuple{V,V,C.Adam}),
        (C.bce, Tuple{Float64,Int}), (C.dbce, Tuple{Float64,Int}), (C.sign_accuracy, Tuple{Tables,Tables,World}),
        (C.bayes_trial, Tuple{Tables,Obs,Bool,ProbeOracle}), (ProbeOracle, Tuple{Int}),
        (C.run_episode, Tuple{Int,Int}), (Core.kwcall, Tuple{NamedTuple{(:T,),Tuple{Int}},typeof(C.episode),Int}),
        (C.episode, Tuple{Int}), (C.train!, Tuple{TRM,Vector{Obs},Vector{Int}}), (C.train!, Tuple{MLP,Vector{Obs},Vector{Int}}),
        (C.pcorrect, Tuple{Float64,Int}), (C.active, Tuple{Float64,Int}), (C.reach_time, Tuple{Vector{Int},Int}),
        (C.trm_predict, Tuple{Mx,Obs,R}), (C.mlp_predict, Tuple{V,Obs,R}), (Tables, Tuple{Bayes}))
    for (fn, types) in checks
        ir = sprint(io -> code_llvm(io, fn, types; raw = true, debuginfo = :none))
        @assert !occursin(r"llvm\.(?:fma|fmuladd)\.|\b(?:contract|fast|reassoc)\b", ir) (fn, types)
    end
    println("U1 cycles=", length(CYCLES), " inputs=", length(INPUTS), " r_freq=", rfreq ./ sum(rfreq),
            " pi_unknown_acc(max,min)=(", maximum(accs), ",", minimum(accs), ")",
            " plan_exec_maxdiff=", maximum(diffs), " SHA256(parent==child)=", join(hashes, ","),
            " LLVM_flags=0/", length(checks), " PASS")
end

function fd_check(grad!, θ, obs, ys)
    g = zeros(length(θ))
    grad!(g, θ, obs, ys, Ref(0))
    err = 0.0
    for i in eachindex(θ)
        θp, θm = copy(θ), copy(θ)
        θp[i] += 1e-6
        θm[i] -= 1e-6
        fp = grad!(zeros(length(θ)), θp, obs, ys, Ref(0))
        fm = grad!(zeros(length(θ)), θm, obs, ys, Ref(0))
        err = max(err, abs((fp - fm) / 2e-6 - g[i]))
    end
    err
end
function u2()
    V, h = zeros(6, TASK.k_max + 1), zeros(6)
    P0 = C.col_softmax(zeros(36))
    for o in INPUTS
        p = C.trm_forward!(V, h, P0, o, Ref(0))
        @assert C.urem(V) == 1 / 8 && p == 0.5 && abs(sum(h) + C.urem(V) - 1.0) < 1e-15
    end
    nC = 0
    for c in 1:TASK.n_cycles
        Pπ = zeros(6, 6)
        for j in 1:6
            Pπ[CYCLES[c][j], j] = 1.0
        end
        for oi in 1:TASK.n_inputs
            p = C.trm_forward!(V, h, Pπ, INPUTS[oi], Ref(0))
            @assert C.urem(V) == 0.0
            bh = BTAB[c, oi]
            @assert p === (bh == 0 ? 0.5 : bh == 1 ? 1.0 : 0.0)
            nC += bh == 0 ? 1 : 0
        end
    end
    rng = C.SplitMix64(UInt64(SEEDS.calib_seed))
    obs = [INPUTS[C.pick!(rng, TASK.n_inputs)] for _ in 1:24]
    ys = [C.coin!(rng) for _ in 1:24]
    θt = [2.0 * C.unif!(rng) - 1.0 for _ in 1:36]
    θm = [0.5 * (2.0 * C.unif!(rng) - 1.0) for _ in 1:C.MLP_N]
    et, em = fd_check(C.trm_grad!, θt, obs, ys), fd_check(C.mlp_grad!, θm, obs, ys)
    @assert et < GATES.grad_tol && em < GATES.grad_tol
    # 飽和域（正解確率 ≤ p_floor）: TRM は W = 32·(π_1 の置換行列)、MLP は出力の偏り ±20 で誤ラベル側を切り域に入れる
    θs = zeros(36)
    for j in 1:6
        θs[CYCLES[1][j] + 6(j-1)] = 32.0
    end
    θms = copy(θm)
    θms[127], θms[128] = 20.0, -20.0
    Ps = C.col_softmax(θs)
    nst = count(n -> !C.active(C.trm_predict(Ps, obs[n], Ref(0)), ys[n]), 1:24)
    nsm = count(n -> !C.active(C.mlp_predict(θms, obs[n], Ref(0)), ys[n]), 1:24)
    @assert nst > 0 && nsm > 0
    est, esm = fd_check(C.trm_grad!, θs, obs, ys), fd_check(C.mlp_grad!, θms, obs, ys)
    @assert est < GATES.grad_tol && esm < GATES.grad_tol
    # r2: 損失は bce_mean + 0.5 λ_wd ||θ||²（fd_check は grad! の戻り値＝この総損失で差分を取る）。
    # 切り域だけのバッチでは BCE 勾配が 0 なので、勾配は λ_wd θ にビット一致し、損失は p_floor の定数 + L2
    λ = TRAIN.l2_wd
    @assert λ == 0.0003
    nl2 = 0
    for (grad!, θx, pred) in ((C.trm_grad!, θs, n -> C.trm_predict(Ps, obs[n], Ref(0))),
                              (C.mlp_grad!, θms, n -> C.mlp_predict(θms, obs[n], Ref(0))))
        idx = filter(n -> !C.active(pred(n), ys[n]), 1:24)
        gx = fill(NaN, length(θx))
        lx = grad!(gx, θx, obs[idx], ys[idx], Ref(0))
        @assert gx == λ .* θx && abs(lx - (-log(TRAIN.p_floor) + 0.5 * λ * sum(θx .^ 2))) < GATES.unit_value_tol
        @assert fd_check(grad!, θx, obs[idx], ys[idx]) < GATES.grad_tol
        nl2 += 1
    end
    # 訓練 MAC: 1 回の grad! は（推論 + 逆伝播）× 標本数 + TRM の softmax 逆伝播 72 + L2 の length(θ)
    gm_t, gm_m = Ref(0), Ref(0)
    C.trm_grad!(zeros(36), θt, obs, ys, gm_t)
    C.mlp_grad!(zeros(C.MLP_N), θm, obs, ys, gm_m)
    @assert gm_t[] == 24 * (P_UNIT["trm_mac"] + TASK.k_max * 72) + 72 + 36
    @assert gm_m[] == 24 * (P_UNIT["mlp_mac"] + 126) + C.MLP_N
    mt, mm = Ref(0), Ref(0)
    C.trm_predict(C.col_softmax(θt), INPUTS[1], mt)
    C.mlp_predict(θm, INPUTS[1], mm)
    @assert mt[] <= BUDGET.trm_mac_limit && mt[] == P_UNIT["trm_mac"] && mm[] == BUDGET.mlp_mac == P_UNIT["mlp_mac"]
    # 校正シード 12345 での学習則の健全性（A∪B 正答率 ≥ 0.95 に到達し末尾まで維持）
    el = @elapsed r = C.episode(SEEDS.calib_seed)
    @assert r.n_ab == N_AB
    N = C.reach_time(r.hits[1, :], HIT_NEED)
    @assert (N <= GATES.T) == P_UNIT["calib_trm_reaches_095"]
    println("U2 W=0:u_rem=1/8,p=0.5(360/360) P_pi:u_rem=0,p_C===0.5(", nC, " C pairs) grad_err(trm,mlp)=(",
            @sprintf("%.2e", et), ",", @sprintf("%.2e", em), ") saturated grad_err(trm,mlp)=(", @sprintf("%.2e", est), ",", @sprintf("%.2e", esm),
            ") [", nst, ",", nsm, " of 24 clamped] L2(λ_wd=", λ, ") clamped-only grad===λθ ", nl2, "/2 grad_MAC/step(trm,mlp)=(",
            gm_t[], ",", gm_m[], ") MAC(trm,mlp)=(", mt[], ",", mm[], ") PASS")
    println("U2 calib seed=", SEEDS.calib_seed, " N_TRM=", N, " acc@", GATES.n_eval, "(TRM,MLP,BAYES,TABLE)=",
            round.(r.acc[:, GATES.n_eval]; digits = 4), " train_MAC(trm,mlp)=(", r.trm_mac_train, ",", r.mlp_mac_train,
            ") time=", round(el; digits = 2), "s")
end

# 既知世界の展開木（プローブ前の決定状態）を層別に集める
function layer_states(T::Tables)
    out = Tuple{String,NTuple{5,Float64}}[]
    function rec(n)
        q = qvalues(T, n)
        if can_think_(T, n)
            push!(out, ("U$(n.k)", q))
            for c in think_children(T, n)
                rec(c)
            end
        else
            a = T.A[n.k+1, n.idx[1]]
            push!(out, (a == 0.0 ? "C_r$(n.k)" : n.k == 1 ? "A_r1" : "B_r$(n.k)", q))
        end
    end
    rec(root(T))
    out
end
can_think_(T, n) = n.k < TASK.k_max && T.U[n.k+1, n.idx[1]] > 0.0
function separation(q)
    s = sort(collect(filter(isfinite, q)); rev = true)
    s[1] - s[2]
end
function u3()
    T = known_tables(World(1, 1))
    states = layer_states(T)
    st = Dict(layer => q for (layer, q) in states)
    tol = GATES.unit_value_tol
    think = [st["U$k"][5] for k in 0:2]
    goab = [maximum(st[k][1:2]) for k in ("A_r1", "B_r2", "B_r3")]
    prc = [maximum(st["C_r$r"][3:4]) for r in 1:3]
    @assert maximum(abs.(think .- [P_UNIT["think_k0"], P_UNIT["think_k1"], P_UNIT["think_k2"]])) < tol
    @assert maximum(abs.(goab .- P_UNIT["go_reached_ab"])) < tol
    @assert maximum(abs.(prc .- P_UNIT["probe_reached_c"])) < tol
    for (layer, q) in states
        @assert C.choose(q) in (startswith(layer, "U") ? (5,) : startswith(layer, "C") ? (3,) : (1, 2))
    end
    dmin = minimum(separation(q) for (_, q) in states)
    @assert abs(dmin - P_UNIT["delta_min"]) < tol && dmin >= GATES.delta_min_required
    # BAYES 尤度更新と強制探索の単体
    B = Bayes()
    oi = findfirst(oi -> BTAB[1, oi] == 1, 1:TASK.n_inputs)
    C.bayes_update!(B, INPUTS[oi], 1, 1, 1)
    @assert all(c -> B.w[c] == (BTAB[c, oi] == 1 ? 1.0 : BTAB[c, oi] == 0 ? 0.5 : 0.0), 1:TASK.n_cycles)
    @assert B.qs[1] == 0.95 / 1.45 && B.qs[2] == 0.5 / 1.45
    r = C.bayes_trial(Tables(Bayes()), INPUTS[1], true, ProbeOracle((1, 1)))
    @assert r.probe == PLANNER.forced_probe && r.np == 1
    println("U3 THINK(k=0,1,2)=", think, " GO(A/B r=1,2,3)=", goab, " PROBE(C r=1,2,3)=", prc,
            " PROBE(A/B r=1)=", maximum(st["A_r1"][3:4]), " Delta_min=", dmin, " forced_probe=PROBE_", r.probe, " PASS")
end

function u4()
    @assert fieldnames(Obs) == (:x0, :m, :b) && fieldtypes(Obs) == (Int, NTuple{6,Bool}, NTuple{6,Int})
    # プローブ応答は 2 つの観測だけを持つ（π・s・World・y* を持たない）。学習器はそれを呼ぶだけで中を読まない
    @assert fieldnames(ProbeOracle) == (:outcomes,) && fieldtypes(ProbeOracle) == (NTuple{2,Int},)
    @assert [m.sig for m in methods(C.bayes_trial)] == [Tuple{typeof(C.bayes_trial),Tables,Obs,Bool,ProbeOracle}]
    for S in (Bayes, Tables, Node, TRM, MLP, Table, C.Adam, ProbeOracle)
        @assert all(ft -> !(ft <: World), fieldtypes(S)) S
    end
    learners = (C.bayes_update!, Tables, C.bayes_trial, qvalues, value, think_children, probe_child, C.root,
                C.trm_forward!, C.trm_predict, C.trm_grad!, C.mlp_forward!, C.mlp_predict, C.mlp_grad!,
                C.train!, C.table_update!, C.table_sign, C.adam!, C.col_softmax, C.init_learners)
    nm = 0
    for f in learners, m in methods(f)
        @assert !any(T -> T isa Type && T <: World, Base.unwrap_unionall(m.sig).parameters) f
        nm += 1
    end
    source = read(joinpath(ROOT, FILES[1]), String)
    block = split(split(source, "# BEGIN LEARNERS")[2], "# END LEARNERS")[1]
    @assert !occursin(r"\bWorld\b|\.pi\b|\bw\.s\b|\bepisode\b|\bystar\b|\boutcomes\b|getfield|probe_oracle\s*\.", block)
    code = join(filter(l -> !startswith(strip(l), "#"), split(block, '\n')), '\n')
    # 現れるのは引数の宣言 probe_oracle::ProbeOracle と呼び出し probe_oracle(probe) の 2 か所だけ
    @assert length(collect(eachmatch(r"\bprobe_oracle\b", code))) == 2 &&
            occursin("probe_oracle::ProbeOracle", code) && occursin("obs = probe_oracle(probe)", code)
    println("U4 Obs=(x0,m,b) ProbeOracle=(outcomes::NTuple{2,Int}) call-only learner_structs_without_World=8/8 learner_methods_without_World=", nm,
            " LEARNERS block references(World,.pi,w.s,outcomes,getfield)=0 PASS")
end

in_dir(dir, root) = let d = normpath(dir), r = normpath(root); d == r || startswith(d, r * Base.Filesystem.path_separator) end

function u5()
    S = SEEDS
    bands = (S.cal_start:S.cal_end, S.old_dev_start:S.old_dev_end, S.dev_start:S.dev_end, S.eval_start:S.eval_end)
    @assert all(b -> length(b) == GATES.n_seeds, bands)
    @assert all(isdisjoint(bands[i], bands[j]) for i in 1:4 for j in i+1:4)
    @assert (S.old_dev_start, S.dev_start, S.eval_start, S.cal_start) == (73151101, 73151301, 73151201, 73151901)
    @assert all(b -> !(S.calib_seed in b), bands) && all(s -> s == S.calib_seed || s in bands[1], S.sha_seeds)
    @assert in_dir(ROOT, ROOT) && in_dir(joinpath(ROOT, "sub"), ROOT) && !in_dir(ROOT * "_backup", ROOT)
    hits = String[]
    repo = dirname(dirname(ROOT))
    for (dir, _, files) in walkdir(joinpath(repo, "experiments")), f in files
        in_dir(dir, ROOT) && continue
        any(e -> endswith(f, e), (".jl", ".toml")) || continue
        occursin(r"731513\d{2}", read(joinpath(dir, f), String)) && push!(hits, joinpath(dir, f))
    end
    for f in readdir(joinpath(repo, "discussion", "specs"); join = true)
        f == SPEC && continue
        endswith(f, ".md") && occursin(r"731513\d{2}", read(f, String)) && push!(hits, f)
    end
    @assert isempty(hits) hits
    @assert rejects(() -> main(["--mode", "eval"]))
    @assert rejects(() -> main(["--mode", "eval", "--freeze", FREEZE]))
    manifest = join((digest(joinpath(ROOT, f)) * "  " * f for f in FILES), "\n")
    @assert rejects(() -> verify_manifest(manifest))
    manifest *= "\n" * digest(SPEC) * "  " * relpath(SPEC, ROOT)
    @assert verify_manifest(manifest) == 4
    @assert rejects(() -> verify_manifest(""))
    @assert rejects(() -> verify_manifest(repeat("0", 64) * manifest[65:end]))
    @assert rejects(() -> verify_manifest(manifest * "\n" * manifest))
    # go11 = false なら DEV 反復を始めない（run が呼ばれたら例外）
    @assert dev(S.cal_start:S.cal_start+1; s11 = () -> (false, Dict{String,Any}()), run = s -> error("DEV touched")) == false
    # スモーク: 校正 CAL 2 本で集計・予測照合・末尾まで通る（判定値は使わない）
    smoke = dev(S.cal_start:S.cal_start+1)
    @assert smoke isa Bool
    frozen = isfile(FREEZE) ? string(verify_freeze(), "/4") : "absent(skip)"
    println("U5 bands(cal,old_dev,dev,eval)=disjoint,32 each; 731513xx outside own files=0; eval refused; go11=false stops before DEV; smoke(CAL ", S.cal_start, "..", S.cal_start+1, ") ran to end; manifest checks PASS; freeze=", frozen)
end
function unit()
    println("phenomenal_claim=", phenomenal_claim)
    u1(); u2(); u3(); u4(); u5()
    println("UNIT: PASS")
    true
end

# ---------------- dev（凍結後のみ） ----------------
function step11()
    NW = TASK.n_worlds
    accs = Float64[]
    for oi in 1:TASK.n_inputs
        np_ = count(c -> BTAB[c, oi] == 1, 1:TASK.n_cycles)
        n0 = count(c -> BTAB[c, oi] == 0, 1:TASK.n_cycles)
        pp = (np_ + 0.5 * n0) / TASK.n_cycles
        push!(accs, max(pp, 1.0 - pp))
    end
    cup = 0.0
    nCw = 0
    worlds = [World(c, s) for c in 1:TASK.n_cycles for s in 1:2]
    for w in worlds, oi in 1:TASK.n_inputs
        BTAB[w.pi, oi] == 0 || continue
        py = 0.5   # 局面 C: y* は独立 1/2、初期観測は同一
        cup = max(cup, max(py, 1.0 - py))
        nCw += 1
    end
    dl = Dict{String,Float64}()
    best = Dict{String,Float64}()
    for w in worlds
        for (layer, q) in layer_states(known_tables(w))
            dl[layer] = min(get(dl, layer, Inf), separation(q))
            best[layer] = maximum(q)
        end
    end
    dmin = minimum(values(dl))
    # 1 試行観測 (o, y*, PROBE_1 の観測) の分布
    dist = zeros(TASK.n_inputs * 4, NW)
    for (wi, w) in enumerate(worlds), oi in 1:TASK.n_inputs
        bh = BTAB[w.pi, oi]
        for (yi, y) in enumerate((1, -1)), (bi, ob) in enumerate((1, -1))
            py = bh == 0 ? 0.5 : bh == y ? 1.0 : 0.0
            po = w.s == 1 ? (ob == y ? TASK.p_obs : 1.0 - TASK.p_obs) : TASK.p_tv
            dist[4(oi-1) + 2(yi-1) + bi, wi] = py * po / TASK.n_inputs
        end
    end
    tv_pi, tv_s, bcmax = Inf, Inf, 0.0
    for a in 1:NW, b in a+1:NW
        tv, bc = 0.0, 0.0
        for i in axes(dist, 1)
            tv += abs(dist[i, a] - dist[i, b])
            bc += sqrt(dist[i, a] * dist[i, b])
        end
        tv /= 2
        if worlds[a].pi == worlds[b].pi
            tv_s = min(tv_s, tv)
        else
            tv_pi = min(tv_pi, tv)
        end
        bcmax = max(bcmax, bc)
    end
    δ = min(tv_pi, tv_s)
    Nth = ceil(Int, log((NW - 1) / GATES.mle_error) / -log(bcmax))
    go = maximum(accs) <= 0.5 + 1e-12 && cup === 0.5 && dmin >= GATES.delta_min_required && all(>(0.0), values(dl)) && δ > 0.0
    println("Step -1.1 pi_unknown_acc max=", maximum(accs), " mean=", sum(accs) / length(accs),
            " | C_no_obs_upper=", cup, " (", nCw, " world-input pairs)")
    for layer in sort(collect(keys(dl)))
        println("  layer ", layer, " best=", round(best[layer]; digits = 6), " Delta=", round(dl[layer]; digits = 6))
    end
    println("  Delta_min=", dmin, " delta_min(TV)=", δ, " [diff pi ", tv_pi, ", same pi diff s ", tv_s, "]",
            " BC_max=", bcmax, " N_theory(union bound, MLE err<", GATES.mle_error, ")=", Nth)
    println("Step -1.1 GO=", go)
    go, Dict("step11_pi_unknown_max" => maximum(accs), "step11_pi_unknown_mean" => sum(accs) / length(accs),
             "step11_c_upper" => cup, "step11_delta_min" => dmin, "step11_delta_A_r1" => dl["A_r1"],
             "step11_delta_B_r2" => dl["B_r2"], "step11_delta_B_r3" => dl["B_r3"],
             "step11_delta_C" => minimum(dl["C_r$r"] for r in 1:3), "step11_delta_U0" => dl["U0"],
             "step11_delta_U1" => dl["U1"], "step11_delta_U2" => dl["U2"], "step11_tv_min" => δ,
             "step11_N_theory" => Nth, "step11_go" => go)
end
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
order_stat(v, k) = sort(v)[k]
# seeds は DEV 32 本（本番）か校正帯の数本（U5 のスモーク）。s11 / run は負例試験で差し替える
function dev(seeds = SEEDS.dev_start:SEEDS.dev_end; s11 = step11, run = C.episode)
    ns = length(seeds)
    go11, actual = s11()
    if !go11
        println("Step -1.1 No-Go: DEV 反復（-1.2〜-1.4）を開始せず停止")
        return false
    end
    kreq = max(1, GATES.seeds_required - (GATES.n_seeds - ns))   # 32 本で 30（スモークの 2 本では 1）
    el = @elapsed rs = [run(s) for s in seeds]
    @assert all(r -> r.n_ab == N_AB, rs)
    ne = GATES.n_eval
    signok = [r.s_ident && r.sign_tot > 0 && r.sign_good / r.sign_tot >= GATES.sign_threshold for r in rs]
    go12 = count(signok) >= kreq
    println("Step -1.2 s_identified=", count(r -> r.s_ident, rs), "/", ns, " sign_acc(min)=",
            minimum(r.sign_good / r.sign_tot for r in rs), " pass=", count(signok), "/", ns, " GO=", go12)
    # 判定は A∪B 240 入力の正答数（整数）で比べる
    h = [r.hits[l, ne] for r in rs, l in 1:4]
    a = h ./ N_AB
    Nl = [C.reach_time(r.hits[l, :], HIT_NEED) for r in rs, l in 1:4]
    M = floor(Int, GATES.W0 / (TASK.D + TASK.c_obs + 3 * TASK.c_think))
    @assert M == GATES.M
    trm_pass = count(>=(HIT_NEED), h[:, 1])
    hgap = sum(h[:, 1]) - sum(h[:, 2])
    gap = hgap / (ns * N_AB)
    wins = count(i -> h[i, 1] > h[i, 2], 1:ns)
    NTRM, Nstar = order_stat(Nl[:, 1], kreq), order_stat(Nl[:, 3], kreq)
    go13 = trm_pass >= kreq && hgap >= ns * MARGIN_HITS && wins == ns && NTRM <= M
    names = ("TRM_SHARED", "NONREC_MLP_120", "BAYES_240", "TABLE_360")
    for l in 1:4
        println("  ", rpad(names[l], 15), " hits@", ne, " sum=", sum(h[:, l]), "/", ns * N_AB, " mean=",
                round(sum(a[:, l]) / ns; digits = 4), " min=", minimum(h[:, l]), "/", N_AB, " r=1,2,3 mean=",
                round.([sum(r.accr[l, k] for r in rs) / ns for k in 1:3]; digits = 4),
                " N(", kreq, "th)=", order_stat(Nl[:, l], kreq))
    end
    println("  train_MAC mean(TRM,MLP)=(", sum(r.trm_mac_train for r in rs) ÷ ns, ",", sum(r.mlp_mac_train for r in rs) ÷ ns,
            ") time=", round(el; digits = 1), "s")
    println("Step -1.3 TRM>=", HIT_NEED, "/", N_AB, ": ", trm_pass, "/", ns, " hit_gap(TRM-MLP)=", hgap, " (need >= ",
            ns * MARGIN_HITS, ", mean ", round(gap; digits = 4), ") wins=", wins, "/", ns,
            " N_TRM=", NTRM, " N*=", Nstar, " M=", M, " GO=", go13)
    first_fail = zeros(Int, 3)
    for (i, r) in enumerate(rs)
        c2 = h[i, 1] >= HIT_NEED && h[i, 1] - h[i, 2] > MARGIN_HITS
        c3 = r.minbal > 0.0
        f = !signok[i] ? 1 : !c2 ? 2 : !c3 ? 3 : 0
        f > 0 && (first_fail[f] += 1)
        f > 0 && println("  seed ", seeds[i], " first_failure=", f)
    end
    kf = sum(first_fail)
    ε = cp_upper(kf, ns, 0.05)
    go14 = go11 && kf <= GATES.k_fail_max && ε <= GATES.eps_total
    println("Step -1.4 first_failures(-1.2,-1.3,balance)=", first_fail, " k_fail=", kf, " eps_emp(CP 95%)=",
            round(ε; digits = 4), " min_balance=", round(minimum(r.minbal for r in rs); digits = 4), " GO=", go14)
    merge!(actual, Dict("step12_pass" => count(signok), "step12_s_identified" => count(r -> r.s_ident, rs),
        "step13_trm_pass" => trm_pass, "step13_trm_mean" => sum(a[:, 1]) / ns, "step13_mlp_mean" => sum(a[:, 2]) / ns,
        "step13_bayes_mean" => sum(a[:, 3]) / ns, "step13_table_mean" => sum(a[:, 4]) / ns, "step13_gap" => gap,
        "step13_wins" => wins, "step13_N_TRM" => NTRM, "step13_N_star" => Nstar, "step13_go" => go13,
        "step14_k_fail" => kf, "step14_go" => go14))
    np_ = 0
    for (key, pred) in sort(collect(predictions["dev"]); by = Base.first)
        v = get(actual, key, missing)
        println("prediction ", key, " predicted=", pred, " actual=", v, " match=",
                v isa Number && pred isa Number ? abs(v - pred) <= 1e-9 : isequal(v, pred))
        np_ += 1
    end
    @assert np_ == length(predictions["dev"])
    go11 && go12 && go13 && go14
end

function main(args)
    length(args) >= 2 && args[1] == "--mode" && args[2] == "eval" &&
        error("--mode eval は本段で禁止（EVAL 73151201..32 保護）")
    args == ["--mode", "unit"] && return unit()
    args == ["--mode", "dev"] || error("usage: --mode unit | --mode dev")
    n = verify_freeze()
    unit()
    @assert verify_freeze() == n == 4
    ok = dev()
    verify_freeze()
    println(ok ? "VERDICT: AT1_PRE_R2_GO" : "VERDICT: AT1_PRE_R2_NO_GO")
    ok || exit(1)
end
if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    main(ARGS)
end
