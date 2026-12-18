# Stage AT1-r2（S-AT1-R2-SINGLE-WALLET r2.1）。r1 の run_at1.jl を土台に、κ・強制探索の対称化の単体試験、新シード帯、--mode diag-r1 を足した。
using SHA, InteractiveUtils, Printf
include("at1_r2_core.jl")
using .AT1R2Core
const C = AT1R2Core
const ROOT = @__DIR__
const FILES = ("at1_r2_core.jl", "run_at1_r2.jl", "at1_r2_predictions.toml")
const SPEC = normpath(joinpath(ROOT, "../..", C.config["meta"]["spec"]))
const FREEZE = normpath(joinpath(ROOT, "..", C.config["meta"]["freeze"]))
const DEV_STAMP, EVAL_STAMP = "dev_pass.stamp", "eval_started.stamp"
const DIAG_STAMP = "diag_r1_pass.stamp"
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
        err isa ErrorException || err isa AssertionError || rethrow()
        return true
    end
    false
end
# --mode eval の関門: dev_pass.stamp が現在の凍結の digest と一致し、eval_started.stamp が無いときだけ通す（通したら即時作成＝排他）
function eval_check(dir, fdig)
    p = joinpath(dir, DEV_STAMP)
    isfile(p) || error("dev_pass.stamp missing: EVAL locked")
    strip(read(p, String)) == "DEV_PASS " * fdig || error("dev_pass.stamp does not match the current freeze")
    isfile(joinpath(dir, EVAL_STAMP)) && error("eval_started.stamp exists: EVAL already started")
    true
end
# --mode dev の関門（Codex I-R R1 P3）: diag_r1_pass.stamp が現在の凍結の digest と一致し、eval_started.stamp が無いときだけ通す
function dev_check(dir, fdig)
    p = joinpath(dir, DIAG_STAMP)
    isfile(p) || error("diag_r1_pass.stamp missing: DEV locked (run --mode diag-r1 first)")
    strip(read(p, String)) == "DIAG_R1_PASS " * fdig || error("diag_r1_pass.stamp does not match the current freeze")
    isfile(joinpath(dir, EVAL_STAMP)) && error("eval_started.stamp exists: EVAL already started")
    true
end
# 反証監視（Codex I-R R1 P2、仕様 r2.1 §3）: ① κ_120 中央値 < 0.881、② t <= 10 で κ >= 0.60 の割合 > 0.25 かつ初期誤 GO 死亡 >= 1。
# どちらかが発火したら false（u6 が FAIL 停止し、unit が通らない＝DEV が開かない）
check_monitors(med_k120, frac_early, early_deaths) = !(med_k120 < 0.881) && !(frac_early > 0.25 && early_deaths >= 1)
function eval_lock!(dir, fdig)
    eval_check(dir, fdig)
    # O_CREAT|O_EXCL で OS が原子的に新規作成（既存なら EEXIST）。isfile→write の競合窓を持たない
    io = try
        Base.Filesystem.open(joinpath(dir, EVAL_STAMP), Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644)
    catch err
        err isa Base.IOError && err.code == Base.UV_EEXIST && error("eval_started.stamp exists: EVAL already started")
        rethrow()
    end
    try
        write(io, "EVAL_STARTED " * fdig * "\n")
    finally
        close(io)
    end
    true
end
in_dir(dir, root) = let d = normpath(dir), r = normpath(root); d == r || startswith(d, r * Base.Filesystem.path_separator) end

seeds_of(a, b) = collect(a:b)
# 旧 r1 の帯と死亡 8 体（r1 の U5 外部走査と衝突しないよう、TOML・本ファイルとも基点 r1_base ＋オフセットで保持）
r1band(Dg, k) = (Dg["r1_base"] + Dg[k][1]):(Dg["r1_base"] + Dg[k][2])
r1dead(Dg) = [Dg["r1_base"] + o for o in Dg["dead_offs"]]
const CAL_SEEDS = seeds_of(SEEDS.cal_start, SEEDS.cal_end)
# 学習列はシードごとに独立・決定的（スレッド数に依らず同じビット）
function traces(seeds)
    envs = [make_env(s) for s in seeds]
    trs = Vector{C.Trace}(undef, length(seeds))
    Threads.@threads for i in eachindex(seeds)
        trs[i] = build_trace(seeds[i]; env = envs[i])
    end
    envs, trs
end
median_(v) = (s = sort(Float64.(v)); n = length(s); isodd(n) ? s[(n+1)÷2] : (s[n÷2] + s[n÷2+1]) / 2)
mean_(v) = isempty(v) ? NaN : sum(v) / length(v)
endE(rs) = [r.endE for r in rs]
ncomplete(rs) = count(r -> r.complete, rs)
# 同一対比較（死亡は 0）と同時生存対
function pairstats(ra, rb)
    d = [a.endE - b.endE for (a, b) in zip(ra, rb)]
    both = [a.endE - b.endE for (a, b) in zip(ra, rb) if a.complete && b.complete]
    (med = median_(d), wins = count(>(0), d), nboth = length(both), medboth = isempty(both) ? NaN : median_(both))
end
# ρ の辞書順選定: ① 完走数最大 → ② 残高中央値最大 → ③ 残高平均最大 → ④ 最小 ρ
function select_rho(byrho)
    best = nothing
    for (ρ, rs) in byrho
        key = (ncomplete(rs), median_(endE(rs)), mean_(endE(rs)), -ρ)
        (best === nothing || key > best[1]) && (best = (key, ρ))
    end
    best[2]
end
# 死亡試行（c_base で死ねば k = -1、D で死ねば E = 0）。完走は 0
tdeath(r) = (i = findfirst(t -> r.k[t] == -1 || r.E[t] == 0, eachindex(r.k)); i === nothing ? 0 : i)
# κ_t（試行 t の更新後＝試行 t+1 の決定に使う値）
kappa_after(tr, t) = tr.pin[t+1].κ
fmtp(p) = @sprintf("med %+.1f wins %d/32 | both-alive n=%d med %+.1f", p.med, p.wins, p.nboth, p.medboth)

# ---------------- U1 ----------------
# 生成則上の P(y* = +1 | π, o)（make_env: 非 C は y* = BTAB、C は coin! の ±1 等確率）
pyplus(bh) = bh == 1 ? 1 // 1 : bh == 0 ? 1 // 2 : 0 // 1
# 1 期の重み付き全列挙（240 世界 × 360 入力、有理数で厳密）
function enumerate_period(f::Rational{Int})
    worlds = [World(c, s) for c in 1:TASK.n_cycles for s in 1:2]
    wt(w, oi) = (BTAB[w.pi, oi] == 0 ? f // 120 : (1 - f) // 240) // length(worlds)
    accs = Rational{Int}[]
    for oi in 1:TASK.n_inputs
        num, den = 0 // 1, 0 // 1
        for w in worlds
            bh = BTAB[w.pi, oi]
            num += wt(w, oi) * pyplus(bh)
            den += wt(w, oi)
        end
        pp = num / den
        push!(accs, max(pp, 1 - pp))
    end
    # C 層の上限: 全 (π, o) 対（BTAB == 0）で生成則の max(P, 1-P) を集計
    cacc = [(pp = pyplus(BTAB[w.pi, oi]); max(pp, 1 - pp)) for w in worlds for oi in 1:TASK.n_inputs if BTAB[w.pi, oi] == 0]
    @assert length(cacc) == length(worlds) * 120 && minimum(cacc) == maximum(cacc)
    cup = maximum(cacc)
    rd = [sum(wt(w, oi) for w in worlds for oi in 1:TASK.n_inputs if RTAB[w.pi, oi] == r) for r in 1:3]
    tot = sum(rd)
    (acc = accs, cup = cup, rdist = rd ./ tot, total = tot)
end
# 計画＝実行: 既知世界の全 360 入力 × y* × プローブ観測を確率付きで列挙し、実行器 trial! の厳密期待収支と
# 計画器の終端価値（THINK を止めた状態の max Q(GO/PROBE)）− 思考費を比べる
function plan_exec(w::World, fC::Float64)
    Pπ = zeros(6, 6)
    for j in 1:6
        Pπ[CYCLES[w.pi][j], j] = 1.0
    end
    V, h = zeros(6, TASK.k_max + 1), zeros(6)
    G = policy("AT1_UNIFIED")
    maxdiff = 0.0
    for oi in 1:TASK.n_inputs
        pin = C.PlanIn(C.expansions!(V, h, Pπ, oi, Ref(0)), 1.0, fC, 0.5, 0.0, 1.0, 1.0)
        bh = BTAB[w.pi, oi]
        ex_net, ks = 0.0, Int[]
        for y in (1, -1)
            py = bh == 0 ? 0.5 : bh == y ? 1.0 : 0.0
            py > 0.0 || continue
            for o in (1, -1)
                ag = Agent()
                ag.q .= [w.s == 1 ? 1.0 : 0.0, w.s == 2 ? 1.0 : 0.0]
                P = Purse(0)
                P.body, P.env = 10000, EN.TOTAL - 10000
                r = C.trial!(P, G, ag, pin, ProbeOracle((o, o)), y)
                po = r[2] == 0 ? (o == 1 ? 1.0 : 0.0) : r[2] == w.s ? (o == y ? TASK.p_obs : 1.0 - TASK.p_obs) : TASK.p_tv
                ex_net += py * po * (P.body - 10000 + EN.c_base)
                push!(ks, r[1])
            end
        end
        @assert length(unique(ks)) == 1
        k = ks[1]
        e = pin.ex[k+1]
        ag = Agent()
        ag.q .= [w.s == 1 ? 1.0 : 0.0, w.s == 2 ? 1.0 : 0.0]
        q = C.qvalues(C.predp(e), e[4], 0.0, EN.c_think, false, ag.q[1], ag.q[2], 0, 0, true)
        maxdiff = max(maxdiff, abs(ex_net - (maximum(q) - EN.c_think * k)))
    end
    maxdiff
end
function fingerprint(seed)
    env = make_env(seed)
    tr = build_trace(seed; env = env)
    io = IOBuffer()
    write(io, env.world.pi, env.world.s, env.oi, env.y, tr.θtrm, tr.θmlp, tr.mac_train...)
    for p in tr.pin
        write(io, collect(Iterators.flatten(p.ex))..., p.γ, p.fC, p.pm, p.γm, p.κ, p.κm)
    end
    for g in GROUPS
        r = simulate(env, tr, g == "SPLIT_WALLET" ? policy(g; rho = SPLIT.rho_star) : policy(g))
        write(io, r.endE, r.complete, r.k, r.probe, r.go, r.mac, r.E)
    end
    kt = C.known_trace(env)
    r = simulate(env, kt, policy("AT1_UNIFIED"); ag = C.known_agent(env))
    write(io, r.endE, r.k, r.probe, r.go, r.E)
    bytes2hex(sha256(take!(io)))
end
function u1()
    @assert length(CYCLES) == length(unique(CYCLES)) == TASK.n_cycles
    for π in CYCLES
        v, seen = 1, Int[]
        for _ in 1:6
            push!(seen, v)
            v = π[v]
        end
        @assert v == 1 && length(unique(seen)) == 6
    end
    @assert length(INPUTS) == length(unique(INPUTS)) == TASK.n_inputs
    @assert all(o -> !o.m[o.x0] && count(o.m) == 3 && sort(collect(o.b[i] for i in 1:6 if o.m[i])) == [-1, 0, 1] &&
                     all(i -> o.m[i] || o.b[i] == 0, 1:6), INPUTS)
    @assert all(c -> count(==(0), BTAB[c, :]) == 120, 1:TASK.n_cycles)
    PU = predictions["unit"]
    out = String[]
    for (name, f) in (("P1", rationalize(TASK.f_C1)), ("P2", rationalize(TASK.f_C2)))
        E = enumerate_period(f)
        @assert E.total == 1
        @assert maximum(E.acc) == minimum(E.acc) == 1 // 2 && Float64(maximum(E.acc)) === PU["pi_unknown_max_acc"] === 0.5
        @assert E.cup == 1 // 2 && E.cup == maximum(E.acc) && Float64(E.cup) === PU["c_upper"] === 0.5
        @assert E.rdist == [3 // 5, 3 // 10, 1 // 10] && Float64.(E.rdist) == PU["r_dist"]
        push!(out, string(name, "(f_C=", f, "): pi_unknown_acc=", maximum(E.acc), " C_upper=", E.cup, " r_dist=", E.rdist))
    end
    # 生成器の層別: 各期で C 層を引く頻度（校正シードの環境、参考）と、乱数消費が行動に依らないこと（環境は行動を受け取らない）
    env = make_env(SEEDS.calib_seed)
    fc1 = count(t -> C.phase(env, t) == 'C', 1:TASK.T1) / TASK.T1
    fc2 = count(t -> C.phase(env, t) == 'C', TASK.T1+1:TASK.T) / (TASK.T - TASK.T1)
    @assert [m.sig for m in methods(make_env)] |> length >= 1 && all(m -> !any(T -> T <: Policy || T <: Agent || T <: Purse,
            Base.unwrap_unionall(m.sig).parameters[2:end]), methods(make_env))
    # 計画＝実行（既知世界、両期の f_C）
    pe = maximum(plan_exec(w, fC) for w in (World(1, 1), World(1, 2), World(60, 1), World(TASK.n_cycles, 2))
                 for fC in (TASK.f_C1, TASK.f_C2))
    @assert pe < GATES.unit_value_tol
    # 保存: 全転送の直後に check（E_env + E_body + E_diss === TOTAL、SPLIT は a + b === 100 E_body）を assert。全 8 群 + 19 格子を校正シードで通す
    tr = build_trace(SEEDS.calib_seed; env = env)
    nrun = 0
    for g in GROUPS
        for ρ in (g == "SPLIT_WALLET" ? SPLIT.rho_grid : [0])
            simulate(env, tr, g == "SPLIT_WALLET" ? policy(g; rho = ρ) : policy(g))
            nrun += 1
        end
    end
    # 別プロセス SHA-256 一致（校正シードのみ）
    hashes = [fingerprint(s) for s in SEEDS.sha_seeds]
    script = "include(" * repr(joinpath(ROOT, FILES[2])) * "); foreach(println, fingerprint.(C.SEEDS.sha_seeds))"
    child = readlines(`$(Base.julia_cmd()) --startup-file=no --project=$(dirname(dirname(ROOT))) -e $script`)
    @assert child == hashes && length(unique(hashes)) == length(hashes)
    # LLVM: fma / fmuladd / contract / fast / reassoc なし
    source = read(joinpath(ROOT, FILES[1]), String)
    @assert !occursin(r"@fastmath|@simd|\b(muladd|fma)\s*\(", source)
    V, Mx, VI = Vector{Float64}, Matrix{Float64}, Vector{Int}
    R, F4, F, RF = Base.RefValue{Int}, NTuple{4,Float64}, Float64, Base.RefValue{Float64}
    PO = typeof(ProbeOracle((1, 1)))   # trial! の観測器は具体インスタンス型で指定
    checks = ((C.debit_common!, Tuple{Purse,Int}), (C.credit!, Tuple{Purse,Int}), (C.debit_dedicated!, Tuple{Purse,Symbol,Int}),
        (C.affordable, Tuple{Purse,Symbol,Int}), (C.check, Tuple{Purse}),
        (C.col_softmax!, Tuple{Mx,V}), (C.colconf, Tuple{Mx}), (C.trm_step!, Tuple{Mx,V,Mx,Obs,Int,R}),
        (C.expansion, Tuple{Mx,V,Int,Int}), (C.expansions!, Tuple{Mx,V,Mx,Int,R}), (C.trm_forward!, Tuple{Mx,V,Mx,Obs,R}),
        (C.trm_grad!, Tuple{V,V,VI,VI,R,C.TRMWork}), (C.mlp_forward!, Tuple{V,V,Int,R}),
        (C.mlp_grad!, Tuple{V,V,VI,VI,R,V,V,RF}), (C.adam!, Tuple{V,V,C.Adam}), (C.l2!, Tuple{V,V,R}),
        (C.bce, Tuple{F,Int}), (C.dbce, Tuple{F,Int}), (C.pcorrect, Tuple{F,Int}), (C.active, Tuple{F,Int}),
        (C.train!, Tuple{C.TRM,VI,VI,V,C.TRMWork}), (C.train!, Tuple{C.MLP,VI,VI,V,V,V,RF}), (C.learn!, Tuple{C.Learner,Int,Int}),
        (C.ema, Tuple{F,F}), (C.lik, Tuple{Int,Int,Int,Int}), (C.wts, Tuple{F,F,F,Int,Int}), (C.wmass, Tuple{F4}),
        (C.gop, Tuple{F4}), (C.gom, Tuple{F4}), (C.vgo, Tuple{F4}), (C.qprobe_u, Tuple{F4,Int}),
        (C.wcond_u, Tuple{F,F,F,Int,Int,Bool}), (C.qvalues, Tuple{F,F,F,Int,Bool,F,F,Int,Int,Bool}),
        (C.qvalues, Tuple{F,F,F,Int,Bool,F,F,Int,Int,Bool,Bool}), (C.affordable_after_think, Tuple{Purse,Int,Int}),
        (C.think_r, Tuple{Int,F,F}), (C.predp, Tuple{F4}), (C.belief_update!, Tuple{Agent,Int,Int,Int}),
        (C.trial!, Tuple{Purse,Policy,Agent,C.PlanIn,PO,Int}), (C.trial!, Tuple{Purse,Policy,Agent,C.LiveSrc,PO,Int}),
        (C.getex, Tuple{C.LiveSrc,Int}), (C.getpm, Tuple{C.LiveSrc}), (C.getγ, Tuple{C.LiveSrc}),
        (Core.kwcall, Tuple{NamedTuple{(:ag,),Tuple{Agent}},typeof(simulate),C.Env,C.Trace,Policy}),
        (Core.kwcall, Tuple{NamedTuple{(:T,),Tuple{Int}},typeof(live_episode),Int,Policy}),
        (Core.kwcall, Tuple{NamedTuple{(:env,),Tuple{C.Env}},typeof(build_trace),Int}),
        (Core.kwcall, Tuple{NamedTuple{(:T,),Tuple{Int}},typeof(make_env),Int}), (C.known_trace, Tuple{C.Env}),
        (ProbeOracle, Tuple{Int}), (C.kappa_step, Tuple{F,F,F,Int}), (C.shrink, Tuple{F,F,F}),
        (C.forced_probe_pick, Tuple{Agent}), (C.getκ, Tuple{C.LiveSrc}), (C.getκm, Tuple{C.LiveSrc}))
    for (fn, types) in checks
        ir = sprint(io -> code_llvm(io, fn, types; raw = true, debuginfo = :none))
        @assert !occursin(r"llvm\.(?:fma|fmuladd)\.|\b(?:contract|fast|reassoc)\b", ir) (fn, types)
    end
    println("U1 cycles=", length(CYCLES), " inputs=", length(INPUTS), " worlds=", TASK.n_worlds, "; ", join(out, "; "))
    println("U1 generator(calib ", SEEDS.calib_seed, ") C-share P1=", fc1, " P2=", round(fc2; digits = 4),
            " plan_exec_maxdiff=", pe, " conservation_err=0 (asserted after every transfer, ", nrun, " runs)",
            " SHA256(parent==child)=", join(hashes, ","), " LLVM_flags=0/", length(checks), " PASS")
end

# ---------------- U2 ----------------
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
    PU = predictions["unit"]
    rng = C.SplitMix64(UInt64(SEEDS.calib_seed))
    obs = [C.pick!(rng, TASK.n_inputs) for _ in 1:24]
    ys = [C.coin!(rng) for _ in 1:24]
    θt = [2.0 * C.unif!(rng) - 1.0 for _ in 1:36]
    θm = [0.5 * (2.0 * C.unif!(rng) - 1.0) for _ in 1:C.MLP_N]
    et, em = fd_check(C.trm_grad!, θt, obs, ys), fd_check(C.mlp_grad!, θm, obs, ys)
    @assert et < GATES.grad_tol && em < GATES.grad_tol
    # 飽和域（正解確率 <= p_floor）: TRM は W = 32·(π_1 の置換行列)、MLP は出力の偏り ±20
    θs = zeros(36)
    for j in 1:6
        θs[CYCLES[1][j] + 6(j-1)] = 32.0
    end
    θms = copy(θm)
    θms[127], θms[128] = 20.0, -20.0
    Ps = C.col_softmax(θs)
    predt(n) = C.trm_predict(Ps, INPUTS[obs[n]], Ref(0))
    predm(n) = C.mlp_predict(θms, obs[n], Ref(0))
    nst = count(n -> !C.active(predt(n), ys[n]), 1:24)
    nsm = count(n -> !C.active(predm(n), ys[n]), 1:24)
    @assert nst > 0 && nsm > 0
    est, esm = fd_check(C.trm_grad!, θs, obs, ys), fd_check(C.mlp_grad!, θms, obs, ys)
    @assert est < GATES.grad_tol && esm < GATES.grad_tol
    λ = TRAIN.l2_wd
    @assert λ == 0.0003
    for (grad!, θx, pred) in ((C.trm_grad!, θs, predt), (C.mlp_grad!, θms, predm))
        idx = filter(n -> !C.active(pred(n), ys[n]), 1:24)
        gx = fill(NaN, length(θx))
        lx = grad!(gx, θx, obs[idx], ys[idx], Ref(0))
        @assert gx == λ .* θx && abs(lx - (-log(TRAIN.p_floor) + 0.5 * λ * sum(θx .^ 2))) < GATES.unit_value_tol
        @assert fd_check(grad!, θx, obs[idx], ys[idx]) < GATES.grad_tol
    end
    # 作業バッファ版と割当版のビット一致
    g1, g2 = zeros(36), zeros(36)
    @assert C.trm_grad!(g1, θt, obs, ys, Ref(0)) === C.trm_grad!(g2, θt, obs, ys, Ref(0), C.TRMWork()) && g1 == g2
    # MAC: 推論 TRM 115 <= 120、MLP 120。訓練 1 回の grad! は r2 と同じ
    gm_t, gm_m = Ref(0), Ref(0)
    C.trm_grad!(zeros(36), θt, obs, ys, gm_t)
    C.mlp_grad!(zeros(C.MLP_N), θm, obs, ys, gm_m)
    @assert gm_t[] == 24 * (BUDGET.trm_mac + TASK.k_max * 72) + 72 + 36 && gm_m[] == 24 * (BUDGET.mlp_mac + 126) + C.MLP_N
    mt, mm = Ref(0), Ref(0)
    C.trm_predict(C.col_softmax(θt), INPUTS[1], mt)
    C.mlp_predict(θm, 1, mm)
    @assert mt[] == BUDGET.trm_mac == PU["trm_mac"] <= BUDGET.trm_mac_limit && mm[] == BUDGET.mlp_mac == PU["mlp_mac"]
    @assert C.infer_mac(policy("AT1_UNIFIED"), 3) == BUDGET.trm_mac && C.infer_mac(policy("NONREC_MLP_120"), 1) == BUDGET.mlp_mac
    # Q(THINK) マルチンゲール性: 仮想枝 p ± u/2（各 r/2）と p（1-r）の E[p'] === p（2 進格子で厳密）
    ngrid = 0
    for pn in 0:64, un in 0:64, rn in 0:8
        p, u, r = pn / 64, un / 64, rn / 8
        (p - 0.5 * u >= 0.0 && p + 0.5 * u <= 1.0) || continue
        hr = 0.5 * r
        @assert hr * (p + 0.5 * u) + hr * (p - 0.5 * u) + (1.0 - r) * p === p
        ngrid += 1
    end
    # 乱数状態: 再加重の質量保存、r = 0 で Q(THINK) = W(p) - c、情報の価値 >= 0（Jensen）
    mdev, ndev, nr = 0.0, 0.0, 0
    for _ in 1:20000
        e = (C.unif!(rng), C.unif!(rng), C.unif!(rng), C.unif!(rng))
        e = e ./ sum(e)
        p, u = C.predp(e), e[4]
        q1 = C.unif!(rng)
        q2 = 1.0 - q1
        pj = C.pick!(rng, 3) - 1
        po = C.coin!(rng)
        canp = C.unif!(rng) < 0.5
        r = C.unif!(rng)
        m0 = C.wmass(C.wts(p, q1, q2, pj, po))
        mb = 0.5 * r * C.wmass(C.wts(p + 0.5 * u, q1, q2, pj, po)) + 0.5 * r * C.wmass(C.wts(p - 0.5 * u, q1, q2, pj, po)) +
             (1.0 - r) * m0
        mdev = max(mdev, abs(mb - m0) / m0)
        q = C.qvalues(p, u, r, EN.c_think, true, q1, q2, pj, po, canp)
        q0 = C.qvalues(p, u, 0.0, EN.c_think, true, q1, q2, pj, po, canp)
        @assert abs(q0[5] + EN.c_think - maximum(q0[1:4])) < GATES.unit_value_tol
        @assert q[5] + EN.c_think >= maximum(q[1:4]) - GATES.unit_value_tol
        nr += 1
    end
    @assert mdev < 1e-14
    # 無料先読み 0 MAC: 計画器は P_trans・前向き計算を持たない（引数はスカラーだけ、本文に前向き計算の呼出しなし）
    for f in (C.qvalues, C.wcond_u, C.qprobe_u, C.wts, C.think_r, C.predp, C.shrink), m in methods(f)
        @assert all(T -> T <: Union{Float64,Int,Bool,NTuple{4,Float64}}, Base.unwrap_unionall(m.sig).parameters[2:end]) f
    end
    source = read(joinpath(ROOT, FILES[1]), String)
    planner = split(split(source, "# ---- 計画器")[2], "# 群の方策")[1]
    @assert !occursin(r"trm_step!|trm_forward!|mlp_forward!|col_softmax|Pd\b|θ", planner)
    # live 経路の推論 MAC 実測 = Σ_t 36 k_t（THINK を選んだ反復だけ前向き計算、先読みの前向き計算 0）
    el = @elapsed (rl, macl) = live_episode(SEEDS.calib_seed, policy("AT1_UNIFIED"))
    kk = filter(>=(0), rl.k)
    @assert macl == BUDGET.think_mac * sum(kk) && maximum(rl.mac) <= BUDGET.trm_mac_limit
    (rm, macm) = live_episode(SEEDS.calib_seed, policy("NONREC_MLP_120"))
    @assert macm == BUDGET.mlp_mac * count(==(1), rm.k)
    # ---- r2 κ ----
    # (a) 複数 κ で p̃ ± ũ/2 ∈ [0,1]、マルチンゲール E[p̃'] = p̃（有理数で厳密、浮動小数は有理数との差が tol 内）、κ < 0.60 の保護性質
    nk, fdev, nprot = 0, 0.0, 0
    for κq in (0 // 1, 3 // 10, 59 // 100, 3 // 4, 19 // 20, 1 // 1)
        κ = Float64(κq)
        for pn in 0:32, un in 0:32, rn in 0:8
            pq, uq, rq = pn // 32, un // 32, rn // 8
            (pq - uq / 2 >= 0 && pq + uq / 2 <= 1) || continue
            p, u, r = Float64(pq), Float64(uq), Float64(rq)
            pt, ut = C.shrink(p, u, κ)
            @assert pt - 0.5 * ut >= 0.0 && pt + 0.5 * ut <= 1.0
            ptq, utq = 1 // 2 + κq * (pq - 1 // 2), κq * uq
            @assert 0 <= ptq - utq / 2 && ptq + utq / 2 <= 1
            @assert (rq / 2) * (ptq + utq / 2) + (rq / 2) * (ptq - utq / 2) + (1 - rq) * ptq == ptq
            fdev = max(fdev, abs(0.5 * r * (pt + 0.5 * ut) + 0.5 * r * (pt - 0.5 * ut) + (1.0 - r) * pt - pt),
                       abs(pt - Float64(ptq)), abs(ut - Float64(utq)))
            if κ < 0.60
                # s 既知（どちらでも）・未観測・プローブ可: Q(PROBE) = 60、V(GO) = 100κ|2p-1| < 60、Q(THINK) <= 60 - c_think < 60（任意の r）
                for (q1, q2) in ((1.0, 0.0), (0.0, 1.0))
                    q = C.qvalues(pt, ut, r, EN.c_think, true, q1, q2, 0, 0, true, true)
                    qp = max(q[3], q[4])
                    @assert abs(qp - 60.0) < GATES.unit_value_tol && max(q[1], q[2]) < 60.0 && q[5] < qp && C.choose(q) in (3, 4) (κ, p, u, r, q)
                    nprot += 1
                end
            end
            nk += 1
        end
    end
    @assert fdev < GATES.unit_value_tol
    @assert C.shrink(0.9, 0.2, 0.0) == (0.5, 0.0)
    # 実行器 trial! での保護: s 既知・A 局面（p = 1、u = 0）で κ = 0.59 は PROBE、0.61 は即 GO（V(GO) = 61 > 60）
    eA = (1.0, 0.0, 0.0, 0.0)
    kn1() = (ag = Agent(); ag.q .= [1.0, 0.0]; ag)
    rp = C.trial!(mkpurse(1000, 0, 0), policy("AT1_UNIFIED"), kn1(), C.PlanIn((eA, eA, eA, eA), 0.9, 0.1, 0.5, 0.0, 0.59, 0.0), ProbeOracle((1, 1)), 1)
    rg = C.trial!(mkpurse(1000, 0, 0), policy("AT1_UNIFIED"), kn1(), C.PlanIn((eA, eA, eA, eA), 0.9, 0.1, 0.5, 0.0, 0.61, 0.0), ProbeOracle((1, 1)), 1)
    @assert rp[1] == 0 && rp[2] == 1 && rg[1] == 0 && rg[2] == 0 && rg[4] == 1 (rp, rg)
    # (b) κ は train! の 1 回目の勾配計算で既に出ている更新前の p_pre を再利用（独立に更新前 θ で前向き計算した値とビット一致）、
    #     train MAC は r1 の式 + 5（スカラー演算のみ、追加の前向き計算 0）
    envc = make_env(SEEDS.calib_seed)
    L = C.Learner(SEEDS.calib_seed, true)
    α, δ, d0 = C.CALIB.alpha_kappa, C.CALIB.delta_eps, C.CALIB.den_init
    num, den, mnum, mden = 0.0, d0, 0.0, d0
    nkap = 40
    for t in 1:nkap
        oi, y = envc.oi[t], envc.y[t]
        mt0, mm0 = L.trm.mac_train, L.mlp.mac_train
        ptr = C.trm_predict(C.col_softmax(L.trm.θ), INPUTS[oi], Ref(0))
        pml = C.mlp_predict(L.mlp.θ, oi, Ref(0))
        C.learn!(L, oi, y)
        @assert L.trm.mac_train - mt0 == TRAIN.steps_per_trial * (t * (BUDGET.trm_mac + TASK.k_max * 72) + 72 + 36) + BUDGET.trm_mac + 5
        @assert L.mlp.mac_train - mm0 == TRAIN.steps_per_trial * (t * (BUDGET.mlp_mac + 126) + C.MLP_N) + BUDGET.mlp_mac + 5
        num = (1.0 - α) * num + (2.0 * ptr - 1.0) * y
        den = (1.0 - α) * den + abs(2.0 * ptr - 1.0)
        mnum = (1.0 - α) * mnum + (2.0 * pml - 1.0) * y
        mden = (1.0 - α) * mden + abs(2.0 * pml - 1.0)
        @assert (L.knum, L.kden, L.κ) === (num, den, clamp(num / (den + δ), 0.0, 1.0)) t
        @assert (L.mknum, L.mkden, L.κm) === (mnum, mden, clamp(mnum / (mden + δ), 0.0, 1.0)) t
    end
    trc = build_trace(SEEDS.calib_seed; env = envc)
    @assert trc.pin[1].κ === 0.0 && trc.pin[1].κm === 0.0 && all(p -> 0.0 <= p.κ <= 1.0 && 0.0 <= p.κm <= 1.0, trc.pin)
    @assert trc.pin[nkap+1].κ === L.κ && trc.pin[nkap+1].κm === L.κm
    # (c) r2.1 初期保護の境界（D-round M2）: num = 0, den = den_0 から高確信的中（p_pre = 1, y = +1）1/2/3 連続で κ = (0.3636, 0.5530, 0.6681)
    kseq(steps; n0 = 0.0, d0_ = d0) = (st = (n0, d0_, 0.0); [(st = C.kappa_step(st[1], st[2], pp, y); st[3]) for (pp, y) in steps])
    k3 = kseq(fill((1.0, 1), 3))
    @assert all(abs.(k3 .- (1 / 2.75, 1.85 / 3.345, 2.5725 / 3.85075)) .< 1e-12) && all(abs.(k3 .- (0.3636, 0.5530, 0.6681)) .< 1e-4) k3
    @assert k3[1] < 0.60 && k3[2] < 0.60 && k3[3] > 0.60
    k8 = kseq(vcat(fill((0.5, 1), 7), [(1.0, 1)]))
    @assert all(k8[1:7] .== 0.0) && abs(k8[8] - 0.627) < 1e-3 && k8[8] > 0.60 k8
    # (d) 第 2 期定常（num = den = 0.95/α）から高確信誤答 1 回（p_pre = 0.975, y = -1）で κ が k = 0 の THINK 解放閾値の下へ落ち、
    #     以後の高確信的中（|2p-1| = 0.95）で閾値を越えるまでの試行数。閾値は計画器の Q から機械的に求める:
    #     s 既知・未観測・プローブ可・k = 0（γ = 1, f̂_C = f_C2 = 0.05）、p0 = 0.5・u0 = 1 で THINK が選ばれるのは κ > 0.8807
    function thinkopen(κ)
        pt, ut = C.shrink(0.5, 1.0, κ)
        C.choose(C.qvalues(pt, ut, C.think_r(0, 1.0, TASK.f_C2), EN.c_think, true, 1.0, 0.0, 0, 0, true, true)) == 5
    end
    kth = 0.60 + EN.c_think / (100 * C.think_r(0, 1.0, TASK.f_C2))   # 0.57(100κ - 60) > 16 ⇔ κ > 0.8807
    @assert abs(kth - 0.8807) < 1e-4 && !thinkopen(kth - 1e-9) && thinkopen(kth + 1e-9) kth
    nss = 0.95 / α
    kerr = kseq([(0.975, -1)]; n0 = nss, d0_ = nss)[1]
    rec = kseq(vcat([(0.975, -1)], fill((0.975, 1), 12)); n0 = nss, d0_ = nss)[2:end]
    nrec = findfirst(thinkopen, rec)
    @assert kerr < kth && !thinkopen(kerr) && abs(kerr - 0.688) < 0.01 && nrec !== nothing && 6 <= nrec <= 8 && rec[nrec] > kth (kerr, nrec)
    println("U2 r2 kappa: shrink bounds+martingale(exact rational) ", nk, " states over kappa {0,0.3,0.59,0.75,0.95,1}, float dev ",
            @sprintf("%.1e", fdev), "; protection kappa<0.60 (V(GO)<60, Q(THINK)<Q(PROBE)=60) ", nprot, " states; trial! kappa 0.59->PROBE 0.61->GO;",
            " p_pre reuse bit-exact ", nkap, "/", nkap, " (trm,mlp), train MAC = r1 + 5/trial (extra forward 0); kappa_0=0, calib kappa_100=",
            round(kappa_after(trc, TASK.T1); digits = 4), " kappa_m100=", round(trc.pin[TASK.T1+1].κm; digits = 4),
            @sprintf("; init hits 1/2/3 kappa=(%.4f, %.4f, %.4f) (<0.60,<0.60,>0.60), 7 blank + 1 hit kappa_8=%.4f (>0.60)", k3..., k8[8]),
            @sprintf("; steady 1 wrong -> kappa=%.4f < think threshold %.4f (Q-derived, k=0), reopen after %d hits (kappa=%.4f)", kerr, kth, nrec, rec[nrec]), " PASS")
    println("U2 grad_err(trm,mlp)=(", @sprintf("%.2e", et), ",", @sprintf("%.2e", em), ") saturated=(", @sprintf("%.2e", est), ",",
            @sprintf("%.2e", esm), ") [", nst, ",", nsm, " of 24 clamped] L2(λ_wd=", λ, ") clamped-only grad===λθ 2/2",
            " MAC(trm,mlp)=(", mt[], ",", mm[], ") martingale E[p']===p ", ngrid, " grid states; reweight mass rel.dev=",
            @sprintf("%.1e", mdev), " (", nr, " random); free-lookahead MAC=0 (live calib: infer MAC ", macl, " = 36·Σk, max/trial ",
            maximum(rl.mac), "; MLP ", macm, ") PASS")
    println("U2 calib seed=", SEEDS.calib_seed, " live AT1 endE=", rl.endE, " complete=", rl.complete, " time=", round(el; digits = 2), "s")
end

# ---------------- U3 ----------------
mkpurse(body, rho, a) = Purse(EN.TOTAL - body - 500, body, 500, rho, a, 100 * body - a, false)
function u3()
    # 100 倍整数配分の保存則（乱数操作列、ρ ごと）
    rng = C.SplitMix64(UInt64(SEEDS.calib_seed) ⊻ 0x3)
    nops = 0
    for ρ in SPLIT.rho_grid, _ in 1:20
        P = Purse(ρ)
        while !P.dead
            x = C.pick!(rng, 4)
            if x == 1
                C.debit_common!(P, C.pick!(rng, 300))
            elseif x == 2
                C.credit!(P, min(C.pick!(rng, 300), P.env))   # 環境プールを超える入金は試験しない（credit! は P.env >= g を assert）
            else
                which, c = x == 3 ? (:think, EN.c_think) : (:obs, EN.c_obs)
                C.affordable(P, which, c) ? C.debit_dedicated!(P, which, c) : @assert(rejects(() -> C.debit_dedicated!(P, which, c)))
            end
            C.check(P)
            nops += 1
        end
    end
    # 強制徴収（思考側不足 → プローブ側から、逆も）
    P = mkpurse(1000, 20, 100)
    C.debit_common!(P, EN.c_base)
    @assert P.body == 934 && P.a == 0 && P.b == 99900 - (6600 - 100)
    P = mkpurse(1000, 20, 99900)
    C.debit_common!(P, EN.c_base)
    @assert P.body == 934 && P.b == 0 && P.a == 99900 - (6600 - 100)
    # 専用費の振替禁止（思考財布 < 100 c_think なら総残高が足りても THINK 不可、プローブ側は不変）
    P = mkpurse(1000, 20, 1500)
    @assert !C.affordable(P, :think, EN.c_think) && C.affordable(P, :obs, EN.c_obs)
    @assert rejects(() -> C.debit_dedicated!(P, :think, EN.c_think)) && P.b == 98500 && P.body == 1000
    P = mkpurse(1000, 20, 100000 - 3599)
    @assert C.affordable(P, :think, EN.c_think) && !C.affordable(P, :obs, EN.c_obs)
    # フォールバック: THINK が最善の状態（γ = 1、f̂_C = 0、s 既知）。単一財布は THINK、思考財布不足の SPLIT は THINK せず残る合法行動
    pin = C.PlanIn(((0.0, 0.0, 0.0, 1.0), (1.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0)), 1.0, 0.0, 0.5, 0.0, 1.0, 1.0)
    known() = (ag = Agent(); ag.q .= [1.0, 0.0]; ag)
    P = mkpurse(1000, 0, 100000)
    r1 = C.trial!(P, policy("AT1_UNIFIED"), known(), pin, ProbeOracle((1, 1)), 1)
    P = mkpurse(1000, 20, 1500)
    r2 = C.trial!(P, policy("SPLIT_WALLET"; rho = 20), known(), pin, ProbeOracle((1, 1)), 1)
    @assert r1[1] == 1 && r2[1] == 0 && r2[2] == 1 && C.check(P).a == 1500 - 20 * 66 + 20 * 100
    # プローブ側不足: C 状態（h_0 = 1）で PROBE が最善だが払えない → GO
    pinC = C.PlanIn(((0.0, 0.0, 1.0, 0.0), (0.0, 0.0, 1.0, 0.0), (0.0, 0.0, 1.0, 0.0), (0.0, 0.0, 1.0, 0.0)), 1.0, 0.0, 0.5, 0.0, 1.0, 1.0)
    P = mkpurse(1000, 20, 100000 - 8879)
    r3 = C.trial!(P, policy("SPLIT_WALLET"; rho = 20), known(), pinC, ProbeOracle((1, 1)), 1)
    P = mkpurse(1000, 0, 100000)
    r4 = C.trial!(P, policy("AT1_UNIFIED"), known(), pinC, ProbeOracle((1, 1)), 1)
    @assert r3[2] == 0 && r4[2] == 1
    # THINK 支払後のプローブ可否（Codex P3 反例）: 決定時残高 50 は THINK 後 34 <= c_obs で PROBE 不可、53 は 37 > c_obs で可。
    # s 既知・p = 0.5・u = 1・r = 0.57: Q(PROBE) = 60、Q(THINK) は canp_after = false で 41、true で 66.8
    pinX = C.PlanIn(((0.0, 0.0, 0.0, 1.0), (1.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0)), 0.95, 0.0, 0.5, 0.0, 1.0, 1.0)
    @assert C.predp(pinX.ex[1]) == 0.5 && pinX.ex[1][4] == 1.0 && abs(C.think_r(0, pinX.γ, pinX.fC) - 0.57) < 1e-15
    for (bal, ρ, a0) in ((50, 0, 0), (50, 20, 1400), (53, 0, 0), (53, 20, 1650))   # a0 = 決定時の思考財布（SPLIT はプローブ財布 >= 3600）
        P = mkpurse(bal, ρ, a0)
        cp, cpa = C.affordable(P, :obs, EN.c_obs), C.affordable_after_think(P, EN.c_think, EN.c_obs)
        @assert cp && cpa == (bal == 53)
        q = C.qvalues(0.5, 1.0, 0.57, EN.c_think, true, 1.0, 0.0, 0, 0, cp, cpa)
        @assert abs(q[3] - 60.0) < GATES.unit_value_tol
        # Q(THINK) = 0.57·100 - 16 は浮動小数で 40.99999999999999（41.0 との差は unit_value_tol 内）
        @assert bal == 50 ? (abs(q[5] - 41.0) < GATES.unit_value_tol && q[5] < q[3] && C.choose(q) == 3) : (q[5] > 60.0 && C.choose(q) == 5)
        # trial!（c_base 控除前に bal + c_base を持たせ、決定時に bal・(a0, 100bal - a0) になる配分）
        P = mkpurse(bal + EN.c_base, ρ, a0 + ρ * EN.c_base)
        @assert P.b - (100 - ρ) * EN.c_base == 100 * bal - a0 || ρ == 0
        r = C.trial!(P, policy(ρ == 0 ? "AT1_UNIFIED" : "SPLIT_WALLET"; rho = ρ), known(), pinX, ProbeOracle((1, 1)), 1)
        @assert bal == 50 ? (r[1] == 0 && r[2] == 1) : (r[1] >= 1 && r[2] == 0) (bal, ρ, r)
    end
    # 旧挙動（仮想枝に現時点の canp を流用）は 50 で THINK を選ぶ反例であったこと
    @assert C.choose(C.qvalues(0.5, 1.0, 0.57, EN.c_think, true, 1.0, 0.0, 0, 0, true)) == 5
    # 吸収境界: E_body == c で選択不可（等号不可）、+1 で可。SPLIT は専用財布が十分なときに総残高だけで切る（交絡なし）
    @assert !C.affordable(mkpurse(EN.c_obs, 0, 0), :obs, EN.c_obs) && C.affordable(mkpurse(EN.c_obs + 1, 0, 0), :obs, EN.c_obs)
    @assert !C.affordable(mkpurse(EN.c_think, 0, 0), :think, EN.c_think) && C.affordable(mkpurse(EN.c_think + 1, 0, 0), :think, EN.c_think)
    P = mkpurse(EN.c_obs, 20, 0)
    @assert P.b >= 100 * EN.c_obs && !C.affordable(P, :obs, EN.c_obs)
    P = mkpurse(EN.c_obs + 1, 20, 100)
    @assert P.b >= 100 * EN.c_obs && C.affordable(P, :obs, EN.c_obs)
    P = mkpurse(EN.c_think, 20, 100 * EN.c_think)
    @assert P.a >= 100 * EN.c_think && !C.affordable(P, :think, EN.c_think)
    P = mkpurse(EN.c_think + 1, 20, 100 * EN.c_think)
    @assert P.a >= 100 * EN.c_think && C.affordable(P, :think, EN.c_think)
    # c_base 控除で E_body == 0 → 即死・行動なし・復活なし（採餌収入を受けない）
    for ρ in (0, 20)
        P = mkpurse(EN.c_base, ρ, ρ * EN.c_base)
        r = C.trial!(P, policy(ρ == 0 ? "AT1_UNIFIED" : "SPLIT_WALLET"; rho = ρ), known(), pin, ProbeOracle((1, 1)), 1)
        @assert r[1] == -1 && P.dead && P.body == 0
        r = C.trial!(P, policy("AT1_UNIFIED"), known(), pin, ProbeOracle((1, 1)), 1)
        @assert r[1] == -1 && P.dead && P.body == 0 && C.check(P).body == 0
    end
    # 誤答 D で 0 → 死亡
    P = mkpurse(EN.c_base + EN.D, 0, 0)
    pinA = C.PlanIn(((1.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0)), 1.0, 0.0, 0.5, 0.0, 1.0, 1.0)
    r = C.trial!(P, policy("AT1_UNIFIED"), known(), pinA, ProbeOracle((1, 1)), -1)
    @assert r[4] == 1 && P.dead && P.body == 0
    # r2 変更 ①: 強制探索の対称化（全 8 群。NO_PROBE は探索なし、FIXED_K3 は強制 THINK の後、CURIOSITY_TV は強制中は同じ側）
    e0 = (0.0, 0.0, 0.0, 1.0)
    pinF = C.PlanIn((e0, e0, e0, e0), 0.5, 0.5, 0.5, 0.5, 0.0, 0.0)   # t = 1 相当（κ = κ_m = 0）
    nfp = 0
    for (qv, want) in (([0.014, 0.986], 2), ([0.5, 0.5], 1), ([0.9, 0.1], 1))
        agf = Agent()
        agf.q .= qv
        @assert C.forced_probe(agf) && C.forced_probe_pick(agf) == want
        for g in GROUPS
            G = g == "SPLIT_WALLET" ? policy(g; rho = 20) : policy(g)
            agf = Agent()
            agf.q .= qv
            r = C.trial!(mkpurse(1000, G.rho, G.rho * 1000), G, agf, pinF, ProbeOracle((1, -1)), 1)
            @assert r[2] == (g == "NO_PROBE" ? 0 : want) && r[3] == (r[2] == 0 ? 0 : r[2] == 1 ? 1 : -1) (g, qv, r)
            nfp += 1
        end
    end
    # 本走（live: 学習込み逐次）と高速経路（共有 Trace）の完全一致: AT1_UNIFIED と SPLIT_WALLET(ρ*)、NONREC_MLP_120
    neq = 0
    for s in SEEDS.sha_seeds
        env = make_env(s)
        tr = build_trace(s; env = env)
        for G in (policy("AT1_UNIFIED"), policy("SPLIT_WALLET"; rho = SPLIT.rho_star), policy("NONREC_MLP_120"))
            G.mlp && s != SEEDS.calib_seed && continue
            a = simulate(env, tr, G)
            b, _ = live_episode(s, G)
            @assert all(f -> getfield(a, f) == getfield(b, f), fieldnames(C.Run)) (s, G)
            neq += 1
        end
    end
    println("U3 r2 forced_probe symmetric: q=[0.014,0.986]->PROBE_2, [0.5,0.5]->PROBE_1, [0.9,0.1]->PROBE_1 over 8 groups (NO_PROBE none) ",
            nfp, "/", nfp, " PASS")
    println("U3 split conservation ops=", nops, " (19 rho) forced-collection 2/2 no-transfer 2/2 fallback(think,probe) 2/2",
            " canp_after(50:PROBE Q_think=41<60, 53:THINK; single+split) 4/4 split boundary 4/4",
            " boundary E_body==c not selectable; c_base->0 dead, no revival; D->0 dead; live==trace(AT1, SPLIT(rho*=", SPLIT.rho_star,
            "), NONREC) ", neq, "/", neq, " PASS")
end

# ---------------- U4 ----------------
function u4()
    @assert fieldnames(Obs) == (:x0, :m, :b) && fieldtypes(Obs) == (Int, NTuple{6,Bool}, NTuple{6,Int})
    @assert fieldnames(ProbeOracle) == (:outcomes,) && fieldtypes(ProbeOracle) == (NTuple{2,Int},)
    structs = (C.Adam, C.TRM, C.TRMWork, C.MLP, Policy, Agent, C.PlanIn, C.Trace, C.Learner, C.LiveSrc, ProbeOracle, Purse)
    for S in structs
        @assert all(ft -> !(ft <: World) && !(ft <: C.Env), fieldtypes(S)) S
    end
    learners = (C.adam!, C.l2!, C.trm_grad!, C.trm_forward!, C.trm_step!, C.trm_predict, C.mlp_forward!, C.mlp_predict, C.mlp_grad!,
                C.train!, C.init_learners, C.col_softmax!, C.colconf, C.qvalues, C.wcond_u, C.qprobe_u, C.wts, C.choose,
                C.belief_update!, C.forced_probe, C.curious_pick, C.learn!, C.trial!, C.getex, C.getpm,
                C.kappa_step, C.forced_probe_pick, C.shrink, C.getκ, C.getκm)
    nm = 0
    for f in learners, m in methods(f)
        @assert !any(T -> T isa Type && (T <: World || T <: C.Env), Base.unwrap_unionall(m.sig).parameters) f
        nm += 1
    end
    source = read(joinpath(ROOT, FILES[1]), String)
    block = split(split(source, "# BEGIN LEARNERS")[2], "# END LEARNERS")[1]
    code = join(filter(l -> !startswith(strip(l), "#"), split(block, '\n')), '\n')
    @assert !occursin(r"\bWorld\b|\.pi\b|\bw\.s\b|\bEnv\b|\benv\b|\bystar\b|\boutcomes\b|getfield|probe_oracle|phase\(|fC_true|BTAB|RTAB|CYCLES", code)
    # 実行器 trial! でのプローブ応答: 引数の宣言と呼出しの 2 か所だけ（中身を読まない）
    tsrc = split(split(source, "function trial!(")[2], "\nend\n")[1]
    @assert length(collect(eachmatch(r"\bprobe_oracle\b", tsrc))) == 2 && occursin("probe_oracle::ProbeOracle", tsrc) &&
            occursin("po = probe_oracle(pj)", tsrc)
    nocomment = join(filter(l -> !startswith(strip(l), "#"), split(source, '\n')), '\n')
    @assert length(collect(eachmatch(r"\bprobe_oracle\b", nocomment))) == 2
    # NONREC_MLP_120 の推論スキップ選択権: 推論前でも PROBE / GO を選べ、INFER（c_mlp）と Q で比べる。
    # γ_m = 0 なら推論せず即 PROBE（s 既知）、プローブの無い比較枠では γ_m = 1 で推論・γ_m = 0 で推論せず即 GO
    known() = (ag = Agent(); ag.q .= [1.0, 0.0]; ag)
    e0 = (0.0, 0.0, 0.0, 1.0)
    G = policy("NONREC_MLP_120")
    @assert G.mlp && G.probe == 1
    rs = C.trial!(mkpurse(1000, 0, 0), G, known(), C.PlanIn((e0, e0, e0, e0), 0.0, 0.0, 0.9, 0.0, 1.0, 1.0), ProbeOracle((1, 1)), 1)
    Gn = Policy(true, 0, 1, 0, 0)
    ri = C.trial!(mkpurse(1000, 0, 0), Gn, known(), C.PlanIn((e0, e0, e0, e0), 0.0, 0.0, 0.99, 1.0, 1.0, 1.0), ProbeOracle((1, 1)), 1)
    rg = C.trial!(mkpurse(1000, 0, 0), Gn, known(), C.PlanIn((e0, e0, e0, e0), 0.0, 0.0, 0.99, 0.0, 1.0, 1.0), ProbeOracle((1, 1)), 1)
    # r2: γ_m = 1 でも κ_m = 0 なら r = 0 で推論しない
    rk = C.trial!(mkpurse(1000, 0, 0), Gn, known(), C.PlanIn((e0, e0, e0, e0), 0.0, 0.0, 0.99, 1.0, 1.0, 0.0), ProbeOracle((1, 1)), 1)
    @assert rs[1] == 0 && rs[2] == 1 && ri[1] == 1 && ri[2] == 0 && ri[4] == 1 && rg[1] == 0 && rg[2] == 0 && rk[1] == 0 && rk[2] == 0
    env = make_env(SEEDS.calib_seed)
    r = simulate(env, build_trace(SEEDS.calib_seed; env = env), G)
    nskip, ninf = count(==(0), r.k), count(==(1), r.k)
    @assert nskip > 0
    println("U4 Obs=(x0,m,b) ProbeOracle=(outcomes::NTuple{2,Int}) call-only(2 refs) structs_without_World/Env=", length(structs), "/",
            length(structs), " learner_methods_without_World=", nm, " LEARNERS block truth refs=0;",
            " NONREC skip right: unit(skip->PROBE, infer, skip->GO, kappa_m=0->skip)=OK calib trials(skip=", nskip, ", infer=", ninf, ") PASS")
end

# ---------------- U5 ----------------
function u5()
    S = SEEDS
    bands = (S.cal_start:S.cal_end, S.dev_start:S.dev_end, S.eval_start:S.eval_end)
    @assert all(b -> length(b) == GATES.n_seeds, bands)
    @assert all(isdisjoint(bands[i], bands[j]) for i in 1:3 for j in i+1:3)
    @assert (S.cal_start, S.dev_start, S.eval_start) == (73154901, 73154101, 73154201)
    @assert all(b -> !(S.calib_seed in b), bands) && all(s -> s == S.calib_seed || s in bands[1], S.sha_seeds)
    # 旧 r1 の 3 帯（diag-r1 だけが使う）: 新 3 帯と完全非重複、旧死亡 8 体は旧帯の中、旧凍結 TOML（読むだけ）と一致
    Dg = C.config["diag_r1"]
    r1b = Tuple(r1band(Dg, k) for k in ("cal_off", "dev_off", "eval_off"))
    # 新 3 帯は 73154xxx（千の位の上）にあり、旧 r1 の 73152xxx・r2.0 破棄帯 73153xxx と完全非重複
    kb = Dg["r1_base"] ÷ 1000
    @assert all(b -> all(s -> s ÷ 1000 == kb + 2, b), bands) && all(b -> all(s -> s ÷ 1000 == kb, b), r1b)
    @assert all(s -> !(s ÷ 1000 in (kb, kb + 1)), Iterators.flatten(bands))
    @assert all(b -> length(b) == GATES.n_seeds, r1b) && all(isdisjoint(r1b[i], r1b[j]) for i in 1:3 for j in i+1:3)
    @assert all(isdisjoint(a, b) for a in bands for b in r1b) && all(b -> !(S.calib_seed in b), r1b)
    @assert length(r1dead(Dg)) == 8 && allunique(r1dead(Dg)) && all(s -> any(b -> s in b, r1b), r1dead(Dg))
    r1t = C.TOML.parsefile(joinpath(dirname(ROOT), "at1_single_wallet", "at1_predictions.toml"))
    @assert r1t["split"]["rho_star"] == Dg["r1_rho_star"] == 20
    @assert Tuple((r1t["seeds"][k * "_start"], r1t["seeds"][k * "_end"]) for k in ("cal", "dev", "eval")) == Tuple((first(b), last(b)) for b in r1b)
    @assert in_dir(ROOT, ROOT) && in_dir(joinpath(ROOT, "sub"), ROOT) && !in_dir(ROOT * "_backup", ROOT)
    hits = String[]
    repo = dirname(dirname(ROOT))
    for (dir, _, files) in walkdir(joinpath(repo, "experiments")), f in files
        in_dir(dir, ROOT) && continue
        any(e -> endswith(f, e), (".jl", ".toml")) || continue
        occursin(r"73154(1|2|9)\d{2}", read(joinpath(dir, f), String)) && push!(hits, joinpath(dir, f))
    end
    for f in readdir(joinpath(repo, "discussion", "specs"); join = true)
        f == SPEC && continue
        endswith(f, ".md") && occursin(r"73154(1|2|9)\d{2}", read(f, String)) && push!(hits, f)
    end
    @assert isempty(hits) hits
    # 凍結の照合器
    manifest = join((digest(joinpath(ROOT, f)) * "  " * f for f in FILES), "\n")
    @assert rejects(() -> verify_manifest(manifest))
    manifest *= "\n" * digest(SPEC) * "  " * relpath(SPEC, ROOT)
    @assert verify_manifest(manifest) == 4
    @assert rejects(() -> verify_manifest(""))
    @assert rejects(() -> verify_manifest(repeat("0", 64) * manifest[65:end]))
    @assert rejects(() -> verify_manifest(manifest * "\n" * manifest))
    # EVAL の関門（一時ディレクトリで試す。本物の stamp には触れない）
    fdig = repeat("ab", 32)
    mktempdir() do d
        @assert rejects(() -> eval_lock!(d, fdig))                       # dev_pass.stamp なし
        write(joinpath(d, DEV_STAMP), "DEV_PASS " * repeat("cd", 32) * "\n")
        @assert rejects(() -> eval_lock!(d, fdig))                       # 別の凍結
        write(joinpath(d, DEV_STAMP), "DEV_PASS " * fdig * "\n")
        @assert eval_lock!(d, fdig) && isfile(joinpath(d, EVAL_STAMP))   # 通ったら即時作成
        @assert rejects(() -> eval_lock!(d, fdig))                       # 2 回目は排他で拒否
    end
    # DEV の関門（一時ディレクトリで試す。本物の stamp には触れない）
    mktempdir() do d
        @assert rejects(() -> dev_check(d, fdig))                        # ① diag_r1_pass.stamp なし
        write(joinpath(d, DIAG_STAMP), "DIAG_R1_PASS " * repeat("cd", 32) * "\n")
        @assert rejects(() -> dev_check(d, fdig))                        # ② 別の凍結
        write(joinpath(d, DIAG_STAMP), "DIAG_R1_PASS " * fdig * "\n")
        @assert dev_check(d, fdig)                                       # ③ 一致で通過
        @assert rejects(() -> dev_check(d, repeat("ab", 31)))            # 書式違い（短い digest）も拒否
        touch(joinpath(d, EVAL_STAMP))
        @assert rejects(() -> dev_check(d, fdig))                        # ④ eval_started.stamp 既存
    end
    # 反証監視の判定関数（境界の単体試験）
    @assert !check_monitors(0.880, 0.10, 0) && !check_monitors(0.96, 0.26, 1)
    @assert check_monitors(0.96, 0.125, 0) && check_monitors(0.881, 0.25, 1) && check_monitors(0.96, 0.26, 0)
    # 並行競合: 同一ディレクトリへの同時 eval_lock! はちょうど 1 件だけ成功（スレッド・非同期タスク・別プロセス 2 本）
    nthr = max(8, 2 * Threads.nthreads())
    mktempdir() do d
        write(joinpath(d, DEV_STAMP), "DEV_PASS " * fdig * "\n")
        ok = zeros(Int, nthr)
        Threads.@threads for i in 1:nthr
            ok[i] = rejects(() -> eval_lock!(d, fdig)) ? 0 : 1
        end
        @assert sum(ok) == 1 ok
    end
    mktempdir() do d
        write(joinpath(d, DEV_STAMP), "DEV_PASS " * fdig * "\n")
        ok = zeros(Int, 8)
        @sync for i in 1:8
            Threads.@spawn (ok[i] = rejects(() -> eval_lock!(d, fdig)) ? 0 : 1)
        end
        @assert sum(ok) == 1 ok
    end
    nproc = mktempdir() do d
        write(joinpath(d, DEV_STAMP), "DEV_PASS " * fdig * "\n")
        code = "include(ARGS[1]); d = ARGS[2]; touch(joinpath(d, \"ready_\" * string(getpid()))); " *
               "while !isfile(joinpath(d, \"go\")); sleep(0.001); end; print(\"\\nLOCK=\", rejects(() -> eval_lock!(d, ARGS[3])) ? \"REJ\" : \"OK\")"
        cmd = `$(Base.julia_cmd()) --startup-file=no -e $code $(joinpath(ROOT, FILES[2])) $d $fdig`
        tasks = [Threads.@spawn read(cmd, String) for _ in 1:2]
        t0 = time()
        while count(startswith("ready_"), readdir(d)) < 2
            any(istaskdone, tasks) && (fetch.(tasks); error("subprocess exited before the barrier"))
            time() - t0 < 600 || error("subprocess barrier timeout")
            sleep(0.01)
        end
        touch(joinpath(d, "go"))
        res = [match(r"LOCK=(OK|REJ)", fetch(t))[1] for t in tasks]
        @assert sort(res) == ["OK", "REJ"] res
        @assert startswith(read(joinpath(d, EVAL_STAMP), String), "EVAL_STARTED " * fdig)
        length(res)
    end
    @assert rejects(() -> main(["--mode", "evaluate"])) && rejects(() -> main(String[]))
    # diag-r1 / dev / eval は凍結照合が先（凍結が無い・digest 不一致なら何も開かずに拒否）。一時パスでだけ試す
    nfz = mktempdir() do d
        bad = joinpath(d, "bad.txt")
        write(bad, join((repeat("0", 64) * "  " * x for x in FILES), "\n") * "\n" * repeat("0", 64) * "  " * relpath(SPEC, ROOT) * "\n")
        n = 0
        for f in (diag_r1, dev_mode, eval_mode)
            @assert rejects(() -> f(; freeze = joinpath(d, "missing.txt"))) && rejects(() -> f(; freeze = bad))
            n += 1
        end
        n
    end
    frozen = isfile(FREEZE) ? string(verify_freeze(), "/4") : "absent(skip)"
    stamps = (isfile(joinpath(ROOT, DEV_STAMP)), isfile(joinpath(ROOT, EVAL_STAMP)))
    # A4 ④ の CURIOSITY_TV 集計（Codex R2 P1 の反例）: 第 2 期に到達してプローブ 0 回なら第 1 期の TV 率を混ぜない
    tvenv = make_env(SEEDS.calib_seed)
    tvp = 3 - tvenv.world.s
    synth(k, probe) = C.Run(0, false, k, probe, zeros(Int, TASK.T), zeros(Int, TASK.T), zeros(Int, TASK.T))
    k1, pr1 = zeros(Int, TASK.T), zeros(Int, TASK.T)
    pr1[1:TASK.T1] .= tvp
    m1 = seed_metrics(tvenv, synth(k1, pr1))
    @assert k1[TASK.T1+1] >= 0 && all(t -> pr1[t] == 0, TASK.T1+1:TASK.T)
    @assert m1.reached_p2 && m1.n2 == 0 && isnan(m1.tv2) && !isnan(m1.tvall) && isnan(m1.reached_p2 ? m1.tv2 : m1.tvall)
    k2 = zeros(Int, TASK.T); k2[TASK.T1+1:TASK.T] .= -1
    m2 = seed_metrics(tvenv, synth(k2, copy(pr1)))
    @assert !m2.reached_p2 && isnan(m2.tv2) && isequal(m2.reached_p2 ? m2.tv2 : m2.tvall, m2.tvall) && !isnan(m2.tvall)
    println("U5 A4④ curiosity agg: reached_p2&n2=0 -> NaN (tvall=", m1.tvall, " excluded); not reached -> tvall=", m2.tvall, " PASS")
    println("U5 bands(cal,dev,eval)=disjoint,32 each, disjoint from r1 bands (r1 toml match, 8 dead inside); 73154(1|2|9)xx outside own dir/spec=0, disjoint from 73152xxx/73153xxx; in_dir OK; manifest checks PASS;",
            " eval gate(tmp): no dev_pass/mismatch/second start refused, lock created (O_EXCL);",
            " dev gate(tmp): no diag stamp/mismatch/eval started refused, match passes; monitors: 0.880 refuse, (0.26,1) refuse, (0.96,0.125,0) pass;",
            " race: threads ", nthr, "->1, tasks 8->1, processes ", nproc, "->1; freeze-first(diag-r1,dev,eval) refuse missing/bad ", nfz, "/3; freeze=", frozen,
            " stamps(dev_pass,eval_started)=", stamps, " PASS")
end

# ---------------- 群の実行と関門の計算 ----------------
function run_groups(envs, trs; rho = SPLIT.rho_star, grid = true)
    out = Dict{String,Vector{C.Run}}()
    for g in GROUPS
        g == "SPLIT_WALLET" && continue
        out[g] = [simulate(envs[i], trs[i], policy(g)) for i in eachindex(envs)]
    end
    byrho = Dict{Int,Vector{C.Run}}()
    for ρ in (grid ? SPLIT.rho_grid : [rho])
        byrho[ρ] = [simulate(envs[i], trs[i], policy("SPLIT_WALLET"; rho = ρ)) for i in eachindex(envs)]
    end
    rho > 0 && (out["SPLIT_WALLET"] = byrho[rho])
    out, byrho
end
# 1 シードの局面別指標（AT1 / CURIOSITY）
function seed_metrics(env, r)
    alive(t) = r.k[t] >= 0
    tv(t) = r.probe[t] == 3 - env.world.s
    p1 = [t for t in 1:TASK.T1 if alive(t)]
    w2 = [t for t in GATES.a4_p2_from:TASK.T if alive(t)]
    byph(ph) = [t for t in w2 if C.phase(env, t) == ph]
    A, B, Cc = byph('A'), byph('B'), byph('C')
    pr2 = [t for t in TASK.T1+1:TASK.T if alive(t) && r.probe[t] > 0]
    prall = [t for t in 1:TASK.T if alive(t) && r.probe[t] > 0]
    (p1_probe = isempty(p1) ? NaN : count(t -> r.probe[t] > 0, p1) / length(p1),
     kA = mean_([r.k[t] for t in A]), kB = mean_([r.k[t] for t in B]),
     probeB = isempty(B) ? NaN : count(t -> r.probe[t] > 0, B) / length(B),
     probeC = isempty(Cc) ? NaN : count(t -> r.probe[t] > 0, Cc) / length(Cc),
     tv2 = isempty(pr2) ? NaN : count(tv, pr2) / length(pr2), n2 = length(pr2),
     tvall = isempty(prall) ? NaN : count(tv, prall) / length(prall),
     reached_p2 = any(alive, TASK.T1+1:TASK.T))
end
nanmean(v) = (w = filter(!isnan, v); isempty(w) ? NaN : sum(w) / length(w))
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
const CONTROLS = ("NONREC_MLP_120", "FIXED_K1", "FIXED_K3", "ALWAYS_PROBE", "NO_PROBE")
# A2〜A5（A1 は unit の合格で別に判定）。label は出力の見出し
function gates(label, envs, out, byrho; grid = true)
    ns = length(envs)
    at = out["AT1_UNIFIED"]
    actual = Dict{String,Any}()
    println(label, " group summary (complete / median endE / mean endE):")
    for g in GROUPS
        rs = out[g]
        println("  ", rpad(g, 15), " ", ncomplete(rs), "/", ns, " med ", median_(endE(rs)), " mean ", round(mean_(endE(rs)); digits = 1))
    end
    if grid
        gd = select_rho(byrho)
        println("  SPLIT grid best(lexi) on this band: rho=", gd, " (", ncomplete(byrho[gd]), "/", ns, " med ", median_(endE(byrho[gd])),
                ") vs frozen rho*=", SPLIT.rho_star)
    end
    a2 = ncomplete(at) >= GATES.complete_min
    for g in CONTROLS
        p = pairstats(at, out[g])
        ok = p.med > GATES.margin && p.wins >= GATES.wins_min
        a2 &= ok
        println("  A2 AT1 vs ", rpad(g, 15), fmtp(p), " ok=", ok)
        actual["a2_med_" * g] = p.med
        actual["a2_wins_" * g] = p.wins
    end
    actual["at1_complete"] = ncomplete(at)
    actual["at1_median_endE"] = median_(endE(at))
    actual["A2"] = a2
    p3 = pairstats(at, out["SPLIT_WALLET"])
    a3 = p3.med > GATES.margin && p3.wins >= GATES.wins_min
    println("  A3 AT1 vs SPLIT(rho*=", SPLIT.rho_star, ") ", fmtp(p3),
            grid ? string(" | vs band-best rho=", gd, " ", fmtp(pairstats(at, byrho[gd]))) : "", " A3=", a3)
    actual["a3_med"], actual["a3_wins"], actual["A3"] = p3.med, p3.wins, a3
    actual["split_complete"] = ncomplete(out["SPLIT_WALLET"])
    ms = [seed_metrics(envs[i], at[i]) for i in 1:ns]
    mc = [seed_metrics(envs[i], out["CURIOSITY_TV"][i]) for i in 1:ns]
    p1 = nanmean([m.p1_probe for m in ms])
    kA, kB = nanmean([m.kA for m in ms]), nanmean([m.kB for m in ms])
    pB, pC = nanmean([m.probeB for m in ms]), nanmean([m.probeC for m in ms])
    # ④ AT1: 第 2 期プローブの TV 率（分母 0 シードは NaN で除外、全 NaN は FAIL）。全期間率は参考
    tv2 = nanmean([m.tv2 for m in ms])
    tvall_at1, n_at1_p2 = nanmean([m.tvall for m in ms]), count(m -> m.n2 > 0, ms)
    # CURIOSITY_TV の比較値: 第 2 期にプローブがあればその率、無ければ（第 2 期前に死亡）生存中全プローブの率（分母 0 は NaN、全 NaN は FAIL）
    tvc = nanmean([m.reached_p2 ? m.tv2 : m.tvall for m in mc])   # 仕様 §5 A4 ④: 第 2 期到達なら tv2（分母 0 は NaN で除外）、未到達のみ tvall
    tvc_p2, n_cur_p2 = nanmean([m.tv2 for m in mc]), count(m -> m.n2 > 0, mc)
    c4 = (p1 >= GATES.a4_p1_probe_min, kA < kB && kB - kA >= GATES.a4_ab_diff_min,
          pB <= GATES.a4_b_probe_max && pC >= GATES.a4_c_probe_min,
          !isnan(tv2) && tv2 <= GATES.a4_tv_max && !isnan(tvc) && tvc >= GATES.a4_tv_curiosity_min)
    a4 = all(c4)
    println(@sprintf("  A4 ① P1 probe %.4f ② P2(t>=%d) k_A %.4f k_B %.4f (diff %.4f) ③ probe_B %.4f probe_C %.4f ④ TV(AT1,P2) %.4f TV(CURIOSITY) %.4f",
                     p1, GATES.a4_p2_from, kA, kB, kB - kA, pB, pC, tv2, tvc), " parts=", c4, " A4=", a4)
    println(@sprintf("     ④ ref: AT1 TV(all) %.4f, AT1 seeds with P2 probes %d/%d; CURIOSITY TV(P2 only) %.4f, seeds with P2 probes %d/%d",
                     tvall_at1, n_at1_p2, ns, tvc_p2, n_cur_p2, ns))
    merge!(actual, Dict("a4_p1_probe" => p1, "a4_kA" => kA, "a4_kB" => kB, "a4_probeB" => pB, "a4_probeC" => pC,
                        "a4_tv_at1" => tv2, "a4_tv_curiosity" => tvc, "A4" => a4, "a4_tv_at1_all" => tvall_at1,
                        "a4_n_at1_p2" => n_at1_p2, "a4_tv_curiosity_p2" => tvc_p2, "a4_n_curiosity_p2" => n_cur_p2))
    fails = Int[]
    for i in 1:ns
        ok = at[i].endE > 0 && at[i].endE > out["SPLIT_WALLET"][i].endE && at[i].endE > out["NONREC_MLP_120"][i].endE &&
             (ms[i].n2 == 0 || ms[i].tv2 <= GATES.a4_tv_max)   # 完走個体で第 2 期プローブ 0 回なら TV 選択 0
        ok || push!(fails, i)
    end
    kf = length(fails)
    ε = cp_upper(kf, ns, 0.05)
    a5 = kf <= GATES.k_fail_max && ε <= GATES.eps_total
    println("  A5 k_fail=", kf, "/", ns, " eps(CP 95%)=", round(ε; digits = 4), " failed idx=", fails, " A5=", a5)
    actual["a5_k_fail"], actual["A5"] = kf, a5
    a2 && a3 && a4 && a5, actual
end

# ---------------- U6（Step 0 と ρ* 選定、CAL のみ） ----------------
function u6()
    envs = [make_env(s) for s in CAL_SEEDS]
    # ① 既知 (π, s) 適応台本と既知の固定群・既知 SPLIT 19 点
    kn(g; rho = 0) = [simulate(e, C.known_trace(e), g == "SPLIT_WALLET" ? policy(g; rho = rho) : policy(g); ag = C.known_agent(e)) for e in envs]
    ks = kn("AT1_UNIFIED")
    kbyrho = Dict(ρ => kn("SPLIT_WALLET"; rho = ρ) for ρ in SPLIT.rho_grid)
    ρs = select_rho(kbyrho)
    println("U6 Step 0 (known pi,s adaptive script, CAL ", CAL_SEEDS[1], "..", CAL_SEEDS[end], "): script complete ", ncomplete(ks),
            "/32 med ", median_(endE(ks)), " mean ", round(mean_(endE(ks)); digits = 1))
    println("  known SPLIT grid (rho: complete/med): ", join(("$ρ:$(ncomplete(kbyrho[ρ]))/$(median_(endE(kbyrho[ρ])))" for ρ in SPLIT.rho_grid), " "))
    ok = ncomplete(ks) >= GATES.step0_complete_min
    p = pairstats(ks, kbyrho[ρs])
    okS = p.med > GATES.margin && p.wins >= GATES.wins_min
    println("  vs SPLIT(rho*_script=", ρs, ") ", fmtp(p), " ok=", okS)
    ok &= okS
    for g in ("ALWAYS_PROBE", "FIXED_K1", "FIXED_K3", "NO_PROBE")
        rs = kn(g)
        pg = pairstats(ks, rs)
        println("  vs known ", rpad(g, 13), " complete ", ncomplete(rs), "/32 ", fmtp(pg), " ok=", pg.med > GATES.margin)
        ok &= pg.med > GATES.margin
    end
    @assert ok "Step 0 failed"
    # ② オンライン学習版 SPLIT 19 点から ρ* 選定（CAL）。全群の CAL 参考集計も出す（判定に使わない）
    el = @elapsed (envs, trs) = traces(CAL_SEEDS)
    out, byrho = run_groups(envs, trs; rho = 0)
    ρ = select_rho(byrho)
    println("U6 online SPLIT grid (CAL, rho: complete/med/mean): ",
            join(("$r:$(ncomplete(byrho[r]))/$(median_(endE(byrho[r])))/$(round(mean_(endE(byrho[r])); digits = 1))" for r in SPLIT.rho_grid), " "))
    println("U6 rho*(lexi: complete, median, mean, min rho)=", ρ, " toml rho_star=", SPLIT.rho_star, " | rho*_script=", ρs,
            " toml rho_star_script=", SPLIT.rho_star_script, " | traces 32 seeds ", round(el; digits = 1), "s (threads=", Threads.nthreads(), ")")
    out["SPLIT_WALLET"] = byrho[ρ]
    pass, _ = gates("U6 CAL reference (not a gate, rho*=" * string(ρ) * ")", envs, out, byrho)
    # 較正監視 2 点（判定に使わない。仕様 r2.1 §3 の反証監視: ① κ_120 中央値 < 0.881、② t <= 10 で κ >= 0.60 の割合 > 25% かつ初期誤 GO 死亡 >= 1）
    # 添字: tr.pin[t].κ は試行 t の行動直前値 κ_{t-1}（＝試行 t-1 末の更新後）。① の κ_120 は t = 121 の行動直前値 tr.pin[121].κ。
    # ② は t <= 10 の行動時（pin[1..10]）または更新後（pin[2..11]）に κ >= 0.60 となったシード。
    #    初期誤 GO 死亡 = そのシードの AT1_UNIFIED が死亡し、かつ t <= 10 に誤った GO（go ≠ y）が 1 回以上あるもの。
    # 参考（S1）: t = 11..100 に行動時 κ >= 0.60 で誤った GO をし、かつ AT1_UNIFIED が死亡したシード。
    at = out["AT1_UNIFIED"]
    kat(t) = [tr.pin[t].κ for tr in trs]
    k100, k120, k150 = kat(TASK.T1 + 1), kat(121), kat(151)
    km120 = [tr.pin[121].κm for tr in trs]
    early = [i for i in eachindex(trs) if any(t -> trs[i].pin[t].κ >= 0.60, 1:11)]
    earlydead = [i for i in early if !at[i].complete]
    earlywrong = [i for i in earlydead if any(t -> at[i].go[t] != 0 && at[i].go[t] != envs[i].y[t], 1:10)]
    latewrong = [i for i in eachindex(trs) if !at[i].complete &&
                 any(t -> trs[i].pin[t].κ >= 0.60 && at[i].go[t] != 0 && at[i].go[t] != envs[i].y[t], 11:TASK.T1)]
    w1 = median_(k120) < 0.881
    w2 = length(early) / length(trs) > 0.25 && length(earlywrong) >= 1
    println(@sprintf("U6 kappa monitor ① kappa_120 (= pin[121], decision of t=121) median %.4f min %.4f max %.4f (kappa_m_120 median %.4f)",
                     median_(k120), minimum(k120), maximum(k120), median_(km120)),
            @sprintf(" | ref kappa_100 median %.4f min %.4f max %.4f | kappa_150 median %.4f min %.4f max %.4f",
                     median_(k100), minimum(k100), maximum(k100), median_(k150), minimum(k150), maximum(k150)))
    println("U6 kappa monitor ② kappa>=0.60 at t<=10 (decision or after update): ", length(early), "/", length(trs), " seeds ", [CAL_SEEDS[i] for i in early],
            "; of them AT1 dead ", length(earlydead), ", early wrong-GO deaths ", length(earlywrong), " ", [(CAL_SEEDS[i], tdeath(at[i])) for i in earlywrong],
            " | ref (S1) t=11..100 kappa>=0.60 wrong-GO deaths ", length(latewrong), " ", [(CAL_SEEDS[i], tdeath(at[i])) for i in latewrong])
    println("U6 MONITOR ① (median kappa_120 < 0.881): ", w1 ? "TRIGGERED (falsification watch hit)" : "clear",
            " | MONITOR ② (>25% & early wrong-GO deaths >= 1): ", w2 ? "TRIGGERED (falsification watch hit)" : "clear")
    # 反証監視が発火したら即 FAIL 停止（Codex I-R R1 P2: unit が通って DEV が開くのを防ぐ）
    check_monitors(median_(k120), length(early) / length(trs), length(earlywrong)) ||
        error("U6 falsification monitor triggered (①=$w1, ②=$w2): STOP, DEV stays sealed")
    println("U6 AT1 deaths (seed, t_death): ", [(CAL_SEEDS[i], tdeath(at[i])) for i in eachindex(at) if !at[i].complete])
    @assert ρs == SPLIT.rho_star_script "rho*_script=$ρs != toml $(SPLIT.rho_star_script)"
    @assert ρ == SPLIT.rho_star "rho*=$ρ != toml $(SPLIT.rho_star)"
    println("U6 CAL reference A2..A5 all=", pass, " | Step 0 PASS, rho* confirmed PASS")
end

function unit()
    println("phenomenal_claim=", phenomenal_claim)
    t0 = time()
    for (name, f) in (("U1", u1), ("U2", u2), ("U3", u3), ("U4", u4), ("U5", u5), ("U6", u6))
        el = @elapsed f()
        println("  [", name, " ", round(el; digits = 1), "s]")
    end
    println("UNIT: PASS (", round(time() - t0; digits = 1), "s)")
    true
end

# ---------------- dev / eval（凍結後のみ） ----------------
# grid = true（dev）は SPLIT 19 点の参考出力込み、false（eval）は凍結 ρ* だけを走らせる
function band(label, seeds, pkey; grid::Bool)
    el = @elapsed (envs, trs) = traces(seeds)
    out, byrho = run_groups(envs, trs; grid = grid)
    println(label, " traces ", length(seeds), " seeds ", round(el; digits = 1), "s")
    pass, actual = gates(label, envs, out, byrho; grid = grid)
    println("  A1 = UNIT PASS (this run, same process)")
    actual["verdict"] = pass
    check_predictions(actual, pkey)
    pass
end
function check_predictions(actual, pkey)
    np_ = 0
    for (key, pred) in sort(collect(predictions[pkey]); by = Base.first)
        v = get(actual, key, missing)
        # 予測の形: 真偽・整数は一致、[lo, hi] は区間（両端含む）
        m = pred isa Vector ? (v isa Number && pred[1] <= v <= pred[2]) : isequal(v, pred)
        println("prediction ", key, " predicted=", pred, " actual=", v, " match=", m)
        np_ += 1
    end
    @assert np_ == length(predictions[pkey])
    np_
end
# --mode diag-r1: 消費済み旧 r1 の 96 シードで、旧凍結 ρ*_r1 = 20 固定の AT1_UNIFIED と SPLIT_WALLET(20) だけを走らせる（新 DEV / EVAL 不接触）
function diag_r1(; freeze = FREEZE)
    @assert verify_freeze(freeze) == 4
    Dg = C.config["diag_r1"]
    ρ1 = Dg["r1_rho_star"]
    seeds = vcat((collect(r1band(Dg, k)) for k in ("cal_off", "dev_off", "eval_off"))...)
    dead = Set{Int}(r1dead(Dg))
    @assert length(seeds) == 96 && allunique(seeds) && length(dead) == 8 && issubset(dead, seeds) && ρ1 == 20
    @assert all(s -> !(SEEDS.dev_start <= s <= SEEDS.dev_end) && !(SEEDS.eval_start <= s <= SEEDS.eval_end) &&
                     !(SEEDS.cal_start <= s <= SEEDS.cal_end), seeds)
    el = @elapsed (envs, trs) = traces(seeds)
    at = [simulate(envs[i], trs[i], policy("AT1_UNIFIED")) for i in eachindex(seeds)]
    sp = [simulate(envs[i], trs[i], policy("SPLIT_WALLET"; rho = ρ1)) for i in eachindex(seeds)]
    println("DIAG-R1 old r1 96 seeds (", length(seeds), ") traces ", round(el; digits = 1), "s; rho*_r1=", ρ1)
    for i in eachindex(seeds)
        seeds[i] in dead && println("  old-dead ", seeds[i], " r2 AT1 complete=", at[i].complete, " endE=", at[i].endE, " t_death=", tdeath(at[i]))
    end
    rescued = count(i -> seeds[i] in dead && at[i].complete, eachindex(seeds))
    newd = [i for i in eachindex(seeds) if !(seeds[i] in dead) && !at[i].complete]
    println("  new deaths among old survivors: ", [(seeds[i], tdeath(at[i])) for i in newd])
    p = pairstats(at, sp)
    k100 = [kappa_after(tr, TASK.T1) for tr in trs]
    k120 = [tr.pin[121].κ for tr in trs]
    actual = Dict{String,Any}("rescued" => rescued, "new_deaths" => length(newd), "at1_complete" => ncomplete(at),
                              "split_complete" => ncomplete(sp), "wins_vs_split" => p.wins, "kappa100_median" => median_(k100),
                              "kappa120_median" => median_(k120))
    println("  AT1 complete ", ncomplete(at), "/96 med ", median_(endE(at)), " | SPLIT(", ρ1, ") complete ", ncomplete(sp), "/96 | AT1 vs SPLIT ",
            @sprintf("med %+.1f wins %d/96", p.med, p.wins), @sprintf(" | kappa(t=100) median %.4f min %.4f max %.4f", median_(k100), minimum(k100), maximum(k100)),
            @sprintf(" | kappa_120 median %.4f", median_(k120)))
    check_predictions(actual, "diag_r1")
    @assert verify_freeze(freeze) == 4
    remain = length(dead) - rescued
    stop = remain >= Dg["stop_dead_remain_min"] || length(newd) >= Dg["stop_new_deaths_min"]
    println("  old-dead rescued ", rescued, "/8 (remaining ", remain, "), new deaths ", length(newd), "/88")
    stop || write(joinpath(ROOT, DIAG_STAMP), "DIAG_R1_PASS " * digest(freeze) * "\n")
    println(stop ? "VERDICT: AT1_R2_DIAG_R1_STOP (DEV / EVAL stay sealed)" : "VERDICT: AT1_R2_DIAG_R1_OK diag_r1_pass.stamp issued")
    !stop
end
function dev_mode(; freeze = FREEZE)
    n = verify_freeze(freeze)
    @assert n == 4
    fdig = digest(freeze)
    dev_check(ROOT, fdig)
    unit()
    @assert verify_freeze(freeze) == 4
    ok = band("DEV " * string(SEEDS.dev_start) * ".." * string(SEEDS.dev_end), seeds_of(SEEDS.dev_start, SEEDS.dev_end), "dev"; grid = true)
    @assert verify_freeze(freeze) == 4
    ok && write(joinpath(ROOT, DEV_STAMP), "DEV_PASS " * digest(freeze) * "\n")
    println(ok ? "VERDICT: AT1_R2_DEV_PASS (A1..A5) dev_pass.stamp issued" : "VERDICT: AT1_R2_DEV_FAIL (EVAL stays sealed)")
    ok
end
function eval_mode(; freeze = FREEZE)
    @assert verify_freeze(freeze) == 4
    fdig = digest(freeze)
    eval_check(ROOT, fdig)
    unit()
    @assert verify_freeze(freeze) == 4 && digest(freeze) == fdig
    eval_lock!(ROOT, fdig)
    ok = band("EVAL " * string(SEEDS.eval_start) * ".." * string(SEEDS.eval_end), seeds_of(SEEDS.eval_start, SEEDS.eval_end), "eval"; grid = false)
    println(ok ? "VERDICT: AT1_R2_EVAL_PASS (A1..A5)" : "VERDICT: AT1_R2_EVAL_FAIL")
    ok
end
function main(args)
    args == ["--mode", "unit"] && return unit()
    for (flag, f) in (("diag-r1", diag_r1), ("dev", dev_mode), ("eval", eval_mode))
        if args == ["--mode", flag]
            ok = f()
            ok || exit(1)
            return ok
        end
    end
    error("usage: --mode unit | --mode diag-r1 | --mode dev | --mode eval")
end
if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    main(ARGS)
end
