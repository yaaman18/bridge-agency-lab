# Stage AT2-r2（S-AT2-R2-SINGLE-WALLET r2.0）: --mode unit（U1〜U6）/ dev / eval。r1.1 の run_at2.jl から期間長の TOML 参照・死亡時の bits800 照合・
# 思考財布の拒否の分離計数・r1.1 との機械比較・Step 0 の 4 点分離・未見 3 対角の組別内訳・帯内最大中央値点を足した最小差分。
# 凍結照合・O_EXCL 排他・帯の走査は AT1-r2、テレパシー監査（型・署名・AGENTS 走査・偽ソース・LLVM）は Step -1 の作法を引き継ぐ。
using SHA, InteractiveUtils, Printf, TOML
include("at2_r2_core.jl")
using .AT2R2Core
const C = AT2R2Core
const ROOT = @__DIR__
const FILES = ("at2_r2_core.jl", "run_at2_r2.jl", "at2_r2_predictions.toml")
# r1.1 の凍結資産（読むだけ。U5 で 0 差分と 4/4 不変を機械照合）
const OLD_TOML = normpath(joinpath(ROOT, "..", "at2_single_wallet", "at2_predictions.toml"))
const OLD_FREEZE = normpath(joinpath(ROOT, "..", "freeze-at2-single-wallet.txt"))
const OLD_FREEZE_SHA = "220df780df100ffd0814ae0418974218d8270bf2fec04bfd282841414b901f25"
const OLD_FREEZE_LINES = (
    "cb8b3bedebded7b82acf09f04fc95e6f6ca6618b448aadacbf63ac208f450bba" => "discussion/specs/S-AT2-SINGLE-WALLET.md",
    "a4055fd4c8b0329efefdc7c536e2fdebc505bfeb79688182d5dfd7c5d1161f19" => "experiments/at2_single_wallet/at2_core.jl",
    "d47fc4dc49ded983db3dd37c192c8ea5adbd4d652b647d1bd27f34f0cf269aa3" => "experiments/at2_single_wallet/run_at2.jl",
    "8a6600f12ffe60682997cac667e8f19e76120b65a2d182e1d545cfa4ddc1466d" => "experiments/at2_single_wallet/at2_predictions.toml")
const SPEC = normpath(joinpath(ROOT, "../..", C.config["meta"]["spec"]))
const FREEZE = normpath(joinpath(ROOT, "..", C.config["meta"]["freeze"]))
const DEV_STAMP, EVAL_STAMP = "dev_pass.stamp", "eval_started.stamp"
const TASK, EN, GATES, SEEDS, SPLIT, BUDGET = C.TASK, C.EN, C.GATES, C.SEEDS, C.SPLIT, C.BUDGET
const P_UNIT = C.predictions["unit"]
const T1A, T1B, T1C, T = C.T1A, C.T1B, C.T1C, C.T_ALL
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
# --mode dev の関門: eval_started.stamp が無いこと（EVAL 開封後に DEV をやり直さない）
dev_check(dir) = (isfile(joinpath(dir, EVAL_STAMP)) && error("eval_started.stamp exists: EVAL already started"); true)
in_dir(dir, root) = let d = normpath(dir), r = normpath(root); d == r || startswith(d, r * Base.Filesystem.path_separator) end
rat(s::AbstractString) = (p = split(s, "/"); parse(Int, p[1]) // parse(Int, p[2]))
median_(v) = (s = sort(Float64.(v)); n = length(s); n == 0 ? NaN : isodd(n) ? s[(n+1)÷2] : (s[n÷2] + s[n÷2+1]) / 2)
mean_(v) = isempty(v) ? NaN : sum(v) / length(v)
nanmean(v) = (w = filter(!isnan, collect(Float64, v)); isempty(w) ? NaN : sum(w) / length(w))
seeds_of(a, b) = collect(a:b)
const CAL_SEEDS = seeds_of(SEEDS.cal_start, SEEDS.cal_end)
rhostr(ρ) = string("(", ρ[1], ",", ρ[2], ",", ρ[3], ")")
# オンライン（学習キャッシュを使う）実行が CAL 帯のシードに触れた回数。U6 Step 0 の判定前は 0 でなければならない（仕様 §3 U6）
const ONLINE_CAL = Threads.Atomic{Int}(0)
is_cal(s) = SEEDS.cal_start <= s <= SEEDS.cal_end
note_online!(seed) = (is_cal(seed) && Threads.atomic_add!(ONLINE_CAL, 1); nothing)

# ---------------- 群の実行（共有学習キャッシュ・スレッド並列。シードごとに独立・決定的） ----------------
function prepare(seeds)
    envs = [C.make_env(s) for s in seeds]
    foreach(note_online!, seeds)
    caches = Vector{C.Cache}(undef, length(seeds))
    Threads.@threads for i in eachindex(seeds)
        caches[i] = C.build_cache(envs[i])
    end
    envs, caches
end
function run_band(envs, caches; rho::NTuple{3,Int}, grid::Bool, known::Bool = false)
    n = length(envs)
    known || foreach(e -> note_online!(e.seed), envs)
    gs = [g for g in C.GROUPS if g !== :SPLIT_WALLET]
    res = Matrix{C.Run}(undef, length(gs), n)
    jobs = [(a, i) for a in eachindex(gs) for i in 1:n]
    Threads.@threads for q in eachindex(jobs)
        a, i = jobs[q]
        res[a, i] = C.run_group(envs[i], gs[a]; cache = known ? nothing : caches[i], known = known)
    end
    out = Dict{Symbol,Vector{C.Run}}(gs[a] => res[a, :] for a in eachindex(gs))
    rhos = grid ? C.RHO_GRID : [rho]
    rs = Matrix{C.Run}(undef, length(rhos), n)
    jobs = [(a, i) for a in eachindex(rhos) for i in 1:n]
    Threads.@threads for q in eachindex(jobs)
        a, i = jobs[q]
        rs[a, i] = C.run_group(envs[i], :SPLIT_WALLET; rho = rhos[a], cache = known ? nothing : caches[i], known = known)
    end
    byrho = Dict{NTuple{3,Int},Vector{C.Run}}(rhos[a] => rs[a, :] for a in eachindex(rhos))
    haskey(byrho, rho) && (out[:SPLIT_WALLET] = byrho[rho])
    out, byrho
end
net2(rs) = [C.net2B(r) for r in rs]
ncomplete(rs) = count(r -> r.completeB, rs)
# ρ の辞書順選定: ① 完走数 → ② 第 2 期純益中央値 → ③ 平均 → ④ 最小 (ρ1, ρ2, ρ3)（格子は辞書順に並ぶので、厳密に大きいときだけ更新）
function select_rho(byrho)
    best = nothing
    for ρ in C.RHO_GRID
        haskey(byrho, ρ) || continue
        rs = byrho[ρ]
        key = (ncomplete(rs), median_(net2(rs)), mean_(net2(rs)))
        (best === nothing || key > best[1]) && (best = (key, ρ))
    end
    best[2]
end
# 帯内の最大中央値点（参考）: 第 2 期純益中央値が最大、同点は格子の辞書順で最初（最小 ρ）
function band_max_med(byrho)
    best = nothing
    for ρ in C.RHO_GRID
        haskey(byrho, ρ) || continue
        m = median_(net2(byrho[ρ]))
        (best === nothing || m > best[1]) && (best = (m, ρ))
    end
    best[2]
end
function pairstats(ra, rb)
    d = net2(ra) .- net2(rb)
    (med = median_(d), wins = count(>(0), d), ties = count(==(0), d))
end
fmtp(p) = @sprintf("med %+.1f wins %d/32 ties %d", p.med, p.wins, p.ties)

# 第 2 期の 3 窓（P2a・P2b-非対角・P2b-主対角）
const WINS = (("P2a", T1C + 1, C.T_P2A_END), ("P2b-off", C.T_P2A_END + 1, C.TSEEN), ("P2b-diag", C.TSEEN + 1, T))
# 全期（1a・1b・1c・P2a・P2b-非対角・P2b-主対角）と境界の所属
const PERIODS = (("1a", 1, T1A), ("1b", T1A + 1, T1B), ("1c", T1B + 1, T1C), WINS...)
period(t) = PERIODS[findfirst(p -> p[2] <= t <= p[3], PERIODS)][1]
# 境界の直書き検査で探す整数（r1.1 の 380/500/680/740/860 と r2 の 680/800/1040/1160/1280、それぞれの次の値）
const BOUND_LITS = sort(unique([v + d for v in (380, 500, 680, 740, 860, 800, 1040, 1160, 1280) for d in (0, 1)]); rev = true)
const MKEYS = (:think_s, :comm_s, :emp, :e1_comm, :e0_probe, :noisy)
ix(k) = findfirst(==(k), MKEYS)
# 1 シードの第 2 期の行動指標の計数（仕様 §4 B5）。itt[m, (分子, 分母), 窓]: ITT（死亡後の試行は分子 0、対象局面なら分母に入る）。
# 分母は S 試行（THINK・COMM）、非 S 試行（EMP）、非 S かつ真の e（群の表出。L2 は e_emp）が 1 / 0 の全試行（e=1 COMM・e=0 PROBE、最保守）、
# COMM 試行（雑音話し手率）。sv[m, (分子, 分母)]: 生存試行だけ（e=1 COMM・e=0 PROBE は EMP で観測した e 別）
function seed_metrics(env, r)
    cfg = C.CFG[r.group]
    itt, sv = zeros(Int, length(MKEYS), 2, length(WINS)), zeros(Int, length(MKEYS), 2)
    for (w, (_, ta, tb)) in enumerate(WINS), t in ta:tb
        tr = env.trials[t]
        alive, S = r.k[t] >= 0, tr.phase == 1
        et = cfg.noisy ? tr.e_noisy : tr.e_emp
        cm = r.comm[t] > 0
        num = (alive && r.k[t] > 0, alive && cm, alive && r.emp[t] >= 0, r.emp[t] == 1 && cm, r.emp[t] == 0 && r.probe[t], cm && r.comm[t] != env.s_comm)
        den = (S, S, !S, !S && et == 1, !S && et == 0, cm)
        dsv = (S && alive, S && alive, !S && alive, r.emp[t] == 1, r.emp[t] == 0, cm)
        for m in eachindex(MKEYS)
            itt[m, 1, w] += den[m] && num[m]
            itt[m, 2, w] += den[m]
            sv[m, 1] += dsv[m] && num[m]
            sv[m, 2] += dsv[m]
        end
    end
    (itt = itt, sv = sv, reached = any(t -> r.k[t] >= 0, T1C+1:T))
end
seed_rate(x, k) = (d = sum(x.itt[ix(k), 2, :]); d == 0 ? NaN : sum(x.itt[ix(k), 1, :]) / d)
# B6 ⑤: 第 2 期到達かつ noisy-speaker 率が有限で上限以下（COMM 0 回の NaN は欠測で不成立）
b6_noisy_ok(reached, nr) = reached && isfinite(nr) && nr <= GATES.noisy_max
# 32 シード合算 ITT プール率（窓 w）と生存者条件付き平均
function pool(ms, k; w = 1:length(WINS))
    n, d = sum(x -> sum(x.itt[ix(k), 1, w]), ms), sum(x -> sum(x.itt[ix(k), 2, w]), ms)
    (n, d, d == 0 ? NaN : n / d)
end
svmean(ms, k) = nanmean([x.sv[ix(k), 2] == 0 ? NaN : x.sv[ix(k), 1] / x.sv[ix(k), 2] for x in ms])
function print_rates(prefix, g, ms)
    println(prefix, rpad(g, 24), " ITT pooled (num/den=rate) | survivor-conditional mean:")
    for k in MKEYS
        n, d, q = pool(ms, k)
        wl = join((@sprintf("%s %d/%d=%.3f", WINS[w][1], pool(ms, k; w = w:w)...) for w in eachindex(WINS)), ", ")
        println(prefix, "    ", rpad(k, 9), @sprintf(" %d/%d=%.3f | surv %.3f | windows: ", n, d, q, svmean(ms, k)), wl)
    end
end
# 第 2 期の窓別の B 純益（各窓の終端と始端直前の E_body_B の差）
win_net(r, w) = r.EB[WINS[w][3]] - (WINS[w][2] - 1 == T1C ? EN.E_init_B : r.EB[WINS[w][2] - 1])
win_line(rs) = join((@sprintf("%s med %+.1f", WINS[w][1], median_([win_net(r, w) for r in rs])) for w in eachindex(WINS)), ", ")
split_line(rs) = string("split_blocks sum ", sum(r -> r.split_blocks, rs), " (seeds ", count(r -> r.split_blocks > 0, rs), "/", length(rs),
                        "), split_changed sum ", sum(r -> r.split_changed, rs), " (seeds ", count(r -> r.split_changed > 0, rs), "/", length(rs),
                        "), split_think_blocks sum ", sum(r -> r.split_think_blocks, rs), " (seeds ", count(r -> r.split_think_blocks > 0, rs), "/", length(rs), ")")
unseen_acc(env, r) = C.forced_hits(r.A, r.B, C.CYCLES[env.piA], max(r.jbest, 1), C.UNSEEN_A) / length(C.UNSEEN_A)
# 未見 3 対角の組別内訳: 強制応答（各組 120 入力）の正答数と、実戦 P2b-diag の C-COMM 試行（分母・死亡後の欠測・生存中の成功）
function diag_pair_acc(env, r)
    πA, j = C.CYCLES[env.piA], max(r.jbest, 1)
    hits, n = zeros(Int, 3), zeros(Int, 3)
    for o in C.UNSEEN_A
        g = C.truth(o, C.hit(πA, o)[2])
        d = findfirst(==(g), C.DIAG)
        n[d] += 1
        hits[d] += C.decode_b(r.B, j, C.speak(r.A, o; greedy = true), true) == g
    end
    hits, n
end
function diag_pair_live(env, r)
    den, miss, ok = zeros(Int, 3), zeros(Int, 3), zeros(Int, 3)
    for t in C.TSEEN+1:T
        tr = env.trials[t]
        tr.phase == 2 || continue
        d = findfirst(==(C.gstar(tr)), C.DIAG)
        den[d] += 1
        miss[d] += r.k[t] < 0
        ok[d] += r.k[t] >= 0 && r.succ[t]
    end
    den, miss, ok
end
function print_diag_pairs(prefix, g, envs, rs)
    fa = [diag_pair_acc(envs[i], rs[i]) for i in eachindex(rs)]
    lv = [diag_pair_live(envs[i], rs[i]) for i in eachindex(rs)]
    println(prefix, rpad(g, 24), " unseen diag by pair: ",
            join((@sprintf("%s forced %d/%d=%.4f, live C-COMM den %d missing(dead) %d success %d", C.DIAG[d], sum(x -> x[1][d], fa), sum(x -> x[2][d], fa),
                           sum(x -> x[1][d], fa) / sum(x -> x[2][d], fa), sum(x -> x[1][d], lv), sum(x -> x[2][d], lv), sum(x -> x[3][d], lv)) for d in 1:3), "; "))
    @assert all(x -> x[2] == [120, 120, 120], fa)
end
function cross_pairs(envs, rs)
    n = length(rs)
    v = Float64[]
    for i in 1:n, j in 1:n
        i == j && continue
        push!(v, C.forced_hits(rs[i].A, rs[j].B, C.CYCLES[envs[i].piA], max(rs[j].jbest, 1), C.UNSEEN_A) / length(C.UNSEEN_A))
    end
    v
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
const PRED_KEYS = ("b2_pass", "b3_pass", "b4_pass", "b5_pass", "b6_pass", "k_fail", "verdict", "complete_L2", "complete_L1",
                   "diff_L2_L1", "diff_L2_NOISY_EMP", "diff_L2_SPLIT", "diff_NOISY_EMP_L1", "diff_L1_NO_COMM", "diff_L1_ALWAYS_COMM",
                   "diff_L1_A_FROZEN_VOCAB", "diff_L1_NOISY_SPEAKER_CURIOSITY", "think_s_L2", "emp_L2", "noisy_L2", "unseen_L2", "cross_mean",
                   "A_complete_L2", "A_net2_mean_L2")
# B2〜B6（B1 は unit の合格で別に判定）
function gates(label, envs, out, byrho; grid = true)
    ns = length(envs)
    actual = Dict{String,Any}()
    println(label, " group summary (B complete / phase-2 net median / final E_B median / A complete / A phase-2 net mean):")
    for g in C.GROUPS
        rs = out[g]
        println("  ", rpad(g, 24), " ", ncomplete(rs), "/", ns, " net2 med ", median_(net2(rs)), " endE med ", median_([r.EB[end] for r in rs]),
                " | A ", count(r -> r.completeA, rs), "/", ns, " net2A mean ", round(mean_([C.net2A(r) for r in rs]); digits = 1),
                " | windows ", win_line(rs))
    end
    L2, L1 = out[:AT2_L2], out[:AT2_L1]
    cmp(a, b, key) = (p = pairstats(out[a], out[b]); actual[key] = p.med; println("  ", a, " vs ", rpad(b, 24), fmtp(p)); p)
    # B2
    b2 = ncomplete(L1) >= GATES.complete_min
    for (g, key) in ((:NO_COMM, "diff_L1_NO_COMM"), (:ALWAYS_COMM, "diff_L1_ALWAYS_COMM"), (:A_FROZEN_VOCAB, "diff_L1_A_FROZEN_VOCAB"),
                     (:NOISY_SPEAKER_CURIOSITY, "diff_L1_NOISY_SPEAKER_CURIOSITY"))
        p = cmp(:AT2_L1, g, key)
        b2 &= p.med > GATES.margin && p.wins >= GATES.wins_min
    end
    println("  B2 (L1 complete ", ncomplete(L1), "/", ns, ") = ", b2)
    # B3
    b3 = ncomplete(L2) >= GATES.complete_min
    for (g, key) in ((:AT2_L1, "diff_L2_L1"), (:AT2_NOISY_EMP, "diff_L2_NOISY_EMP"))
        p = cmp(:AT2_L2, g, key)
        b3 &= p.med > GATES.margin && p.wins >= GATES.wins_min
    end
    pn = cmp(:AT2_NOISY_EMP, :AT2_L1, "diff_NOISY_EMP_L1")
    b3 &= pn.med <= GATES.noisy_emp_max
    println("  B3 (L2 complete ", ncomplete(L2), "/", ns, ", NOISY_EMP - L1 <= ", GATES.noisy_emp_max, ") = ", b3)
    # B4
    ps = cmp(:AT2_L2, :SPLIT_WALLET, "diff_L2_SPLIT")
    b4 = ps.med > GATES.margin && ps.wins >= GATES.wins_min
    println("  ref: SPLIT(rho*) ", split_line(out[:SPLIT_WALLET]))
    if grid
        gb = select_rho(byrho)
        pg = pairstats(L2, byrho[gb])
        println("  ref: band-best SPLIT grid rho=", rhostr(gb), " (", ncomplete(byrho[gb]), "/", ns, ", net2 med ", median_(net2(byrho[gb])), ") L2 ", fmtp(pg),
                "; ", split_line(byrho[gb]))
        gm = band_max_med(byrho)
        pm = pairstats(L2, byrho[gm])
        println("  ref: band-max-med SPLIT grid rho=", rhostr(gm), " (", ncomplete(byrho[gm]), "/", ns, ", net2 med ", median_(net2(byrho[gm])), ") L2 ", fmtp(pm),
                "; ", split_line(byrho[gm]))
    end
    println("  B4 = ", b4)
    # B5
    m = Dict(g => [seed_metrics(envs[i], out[g][i]) for i in 1:ns] for g in C.GROUPS)
    mm(g, k) = pool(m[g], k)[3]
    ua = [unseen_acc(envs[i], L2[i]) for i in 1:ns]
    cr = cross_pairs(envs, L2)
    c1 = all(g -> mm(g, :think_s) >= GATES.think_s_min && mm(g, :comm_s) <= GATES.comm_s_max, (:AT2_L2, :AT2_L1))
    c2 = mm(:AT2_L2, :emp) >= GATES.emp_min && mm(:AT2_L2, :e1_comm) >= GATES.emp_comm_min && mm(:AT2_L2, :e0_probe) >= GATES.emp_probe_min
    c3 = all(g -> mm(g, :noisy) <= GATES.noisy_max, (:AT2_L2, :AT2_L1)) && mm(:NOISY_SPEAKER_CURIOSITY, :noisy) >= GATES.noisy_cur_min
    c4 = mean_(ua) >= GATES.unseen_min && mean_(cr) < GATES.cross_max
    acomp(g) = count(r -> r.completeA, out[g])
    anet(g) = mean_([C.net2A(r) for r in out[g]])
    c5 = all(g -> acomp(g) == ns && anet(g) > 0, (:AT2_L2, :AT2_L1))
    nreach(g) = count(x -> x.reached, m[g])
    for g in C.GROUPS
        println(@sprintf("  B5 %-24s reached phase 2 %d/%d: S THINK %.3f COMM %.3f | nonS EMP %.3f e=1 COMM %.3f e=0 PROBE %.3f | noisy-speaker %.3f (ITT pooled)",
                         g, nreach(g), ns, mm(g, :think_s), mm(g, :comm_s), mm(g, :emp), mm(g, :e1_comm), mm(g, :e0_probe), mm(g, :noisy)))
        print_rates("  ", g, m[g])
    end
    foreach(g -> print_diag_pairs("  B5 ④ ", g, envs, out[g]), (:AT2_L2, :AT2_L1))
    println(@sprintf("  B5 ④ unseen 3-diag forced-response acc (L2) mean %.4f | 992 cross-pair mean %.4f (chance 1/9=%.4f)", mean_(ua), mean_(cr), 1 / 9),
            @sprintf(" | ⑤ A complete L2 %d L1 %d, A net2 mean L2 %.1f L1 %.1f", acomp(:AT2_L2), acomp(:AT2_L1), anet(:AT2_L2), anet(:AT2_L1)))
    b5 = c1 && c2 && c3 && c4 && c5
    println("  B5 ①..⑤ = ", (c1, c2, c3, c4, c5), " -> ", b5)
    # B6
    fails = zeros(Int, 6)
    kf = 0
    for i in 1:ns
        r, mi = L2[i], m[:AT2_L2][i]
        nr = seed_rate(mi, :noisy)
        conds = (r.completeB && r.completeA, C.net2B(r) > C.net2B(L1[i]), C.net2B(r) > C.net2B(out[:AT2_NOISY_EMP][i]),
                 C.net2B(r) > C.net2B(out[:SPLIT_WALLET][i]), b6_noisy_ok(mi.reached, nr), ua[i] >= GATES.b6_unseen_min)
        f = findfirst(!, conds)
        f === nothing || (fails[f] += 1; kf += 1)
    end
    ub = cp_upper(kf, ns, 0.05)
    b6 = kf <= GATES.k_fail_max
    println(@sprintf("  B6 k_fail %d/%d (first failures ①..⑥ %s), one-sided 95%% CP upper %.4f -> %s", kf, ns, string(fails), ub, b6))
    merge!(actual, Dict{String,Any}("b2_pass" => b2, "b3_pass" => b3, "b4_pass" => b4, "b5_pass" => b5, "b6_pass" => b6, "k_fail" => kf,
                        "complete_L2" => ncomplete(L2), "complete_L1" => ncomplete(L1), "think_s_L2" => mm(:AT2_L2, :think_s),
                        "emp_L2" => mm(:AT2_L2, :emp), "noisy_L2" => mm(:AT2_L2, :noisy), "unseen_L2" => mean_(ua), "cross_mean" => mean_(cr),
                        "A_complete_L2" => acomp(:AT2_L2), "A_net2_mean_L2" => anet(:AT2_L2)))
    pass = b2 && b3 && b4 && b5 && b6
    actual["verdict"] = pass
    pass, actual
end

# ---------------- U1: 保存・全列挙・SHA ----------------
# 窓 L（入力の台）・答えの組 pairs・巡回 π・話し手の語 f の全列挙。重み（S, C-COMM, C-EXT）= ws（P2a 4:64:32、P2b 85:10:5、1c 0:2:1）、
# e は状態 1/0 に p_emp = 17/20 の雑音。
# C-COMM は真の入力（g* は到達属性）、S と C-EXT は同じ台のダミー入力（g* は窓内一様・独立）。整数の共通分母で厳密に比べる
const REGIME_WS = ((TASK.p2a_s_num, TASK.p2a_cc_num, TASK.p2a_den - TASK.p2a_s_num - TASK.p2a_cc_num),
                   (TASK.p2b_s_num, TASK.p2b_cc_num, TASK.p2b_den - TASK.p2b_s_num - TASK.p2b_cc_num),
                   (0, TASK.cal_cc_num, TASK.cal_den - TASK.cal_cc_num))
function enum_window(L, pairs, π, f; ws = REGIME_WS[1])
    nw = length(pairs)
    J = Dict{Tuple{Int,NTuple{2,Int},NTuple{2,Int},Int},Int}()
    add(k, v) = (v > 0 && (J[k] = get(J, k, 0) + v); nothing)
    hitsx, totx = 0, 0
    for o in L
        w = f(o)
        g = C.truth(o, C.hit(π, o)[2])
        @assert g in pairs
        for e in 0:1
            add((2, w, g, e), ws[2] * nw * (e == 1 ? 17 : 3))
        end
        for gx in pairs, (ph, wt) in ((1, ws[1]), (3, ws[3])), e in 0:1
            add((ph, w, gx, e), wt * (e == 1 ? 3 : 17))
        end
        for gx in pairs
            hitsx += w == gx
            totx += 1
        end
    end
    tot = Int128(sum(values(J)))
    marg(sel) = (d = Dict{Any,Int128}(); for (k, v) in J; s = sel(k); d[s] = get(d, s, 0) + v; end; d)
    Mwp, Mw, Mp = marg(k -> (k[1], k[2])), marg(k -> k[2]), marg(k -> k[1])
    mi_wp = all(Mwp[(p, w)] * tot == Mw[w] * Mp[p] for p in keys(Mp) for w in keys(Mw) if haskey(Mwp, (p, w))) &&
            length(Mwp) == length(Mw) * length(Mp)
    Mge_wp, Mg_wp, Me_wp = marg(k -> k), marg(k -> (k[1], k[2], k[3])), marg(k -> (k[1], k[2], k[4]))
    ci = all(get(Mge_wp, (p, w, g, e), 0) * Mwp[(p, w)] == get(Mg_wp, (p, w, g), 0) * Me_wp[(p, w, e)]
             for (p, w) in keys(Mwp) for g in pairs for e in 0:1)
    Mge, Mg, Me = marg(k -> (k[3], k[4])), marg(k -> k[3]), marg(k -> k[4])
    ge = all(Mge[(g, e)] * tot == Mg[g] * Me[e] for g in pairs for e in 0:1) && all(Mg[g] * nw == tot for g in pairs)
    (mi_wp = mi_wp, ci = ci, ge = ge, ext = hitsx // totx, closed = all(o -> f(o) in pairs, L))
end
const WINDOWS = (("offdiag", C.SEEN_A, C.OFFDIAG), ("diag", C.UNSEEN_A, C.DIAG), ("all9", [C.SEEN_A; C.UNSEEN_A], (C.OFFDIAG..., C.DIAG...)))
# 理想台本の A 期待純益（第 2 期 1 試行あたり、有理数）: レジーム (s, cc, den)・窓 nwin。B の判断は 1c（非対角）で凍結した真の較正値
# （H-AT2-CAL の全窓外挿）、成否は窓の真の確率。L1 は非 S で COMM、L2 は EMP 後に e 別の最善（有理数の Q で決める）。S では A は応答しない
function a_expected(regime, nwin::Int, l2::Bool)
    pe6, pie6, pall6 = C.true_calib(6, false)
    pe, _, pall = C.true_calib(nwin, false)
    qprobe = (EN.Y + EN.D) * rationalize(TASK.p_obs) - EN.D - EN.c_obs
    qc(p) = (EN.Y + EN.D) * p - EN.D - EN.c_comm
    vb = (EN.Y + EN.D) // nwin - EN.D
    pns = (regime[2] + regime[3]) // (regime[1] + regime[2] + regime[3])
    gainA(p) = EN.Y_A * p - EN.c_reply_A
    if l2
        v = 0 // 1
        for e in 1:2
            qc(pe6[e]) > max(qprobe, vb) && (v += pie6[e] * gainA(pe[e]))
        end
        -EN.c_base_A + pns * v
    else
        @assert qc(pall6) > max(qprobe, vb)
        -EN.c_base_A + pns * gainA(pall)
    end
end
# 局面 S の閉形式（有理数）: q_think(0)（γ = 1、全段払える、k = 0 の p_joint = 1/9）、QPROBE、V(blind_n)、q_comm(p)
function s_rationals()
    G = EN.Y + EN.D
    ph = rationalize.(TASK.p_hit)
    qprobe = G * rationalize(TASK.p_obs) - EN.D - EN.c_obs
    qc(p) = G * p - EN.D - EN.c_comm
    vb(n) = G // n - EN.D
    vg = G * (1 // 9) - EN.D
    function qt(kk, n)
        w = max(vg, qprobe, qc(1 // n))
        kk + 1 < TASK.k_max && (w = max(w, qt(kk + 1, n)))
        ph[kk+1] * EN.Y + (1 - ph[kk+1]) * w - EN.c_think
    end
    (qprobe = qprobe, qc = qc, vb = vb, qt0 = qt(0, 6), qt0_diag = qt(0, 3))
end
function fingerprint(seed)
    note_online!(seed)
    env = C.make_env(seed)
    cache = C.build_cache(env)
    io = IOBuffer()
    write(io, env.piA, env.piB, env.s_comm, cache.θA, cache.θB)
    for g in C.GROUPS
        r = C.run_group(env, g; cache = cache, rho = (20, 40, 40))
        write(io, r.EB, r.EA, r.k, r.emp, r.comm, UInt8.(r.probe), UInt8.(r.succ), r.mac, r.jbest, C.learn_bits(r.A, r.B))
    end
    bytes2hex(sha256(take!(io)))
end
const CALIB_RUNS = Dict{Int,Any}()
calib_runs() = get!(CALIB_RUNS, SEEDS.calib_seed) do
    env = C.make_env(SEEDS.calib_seed)
    cache = C.build_cache(env)
    env, cache, Dict(g => C.run_group(env, g; cache = cache, rho = (20, 40, 40)) for g in C.GROUPS)
end
# 親と子（別プロセス）で fingerprint を計算し一致を確かめる。シードは引数で指定
function sha_check(seeds)
    @assert !isempty(seeds)
    hashes = [fingerprint(s) for s in seeds]
    script = "include(" * repr(joinpath(ROOT, FILES[2])) * "); foreach(println, fingerprint.(parse.(Int, ARGS)))"
    child = readlines(`$(Base.julia_cmd()) --startup-file=no --project=$(dirname(dirname(ROOT))) -e $script $(string.(seeds))`)
    @assert child == hashes && length(unique(hashes)) == length(hashes)
    push!(SHA_DONE, seeds...)
    hashes
end
const SHA_DONE = Int[]
function u1()
    # 4 プール保存: 全操作の直後に check（保存誤差 0・非負・E_max・3 分割の 100 倍保存）。校正シードの全 8 群で数える
    n0 = C.NCHECK[]
    env, _, rs = calib_runs()
    nops = sum(r -> r.nchecks, values(rs))
    @assert nops > 0 && all(r -> r.EB[end] >= 0 && r.EA[end] >= 0, values(rs))
    # 全列挙（理想の話し手: 既知 π・恒等語彙、語 = 到達属性）: 全 120 巡回 × 3 窓
    ok = Dict(n => (true, true, true, true) for (n, _, _) in WINDOWS)
    exts = Dict{String,Rational{Int}}()
    for (name, L, pairs) in WINDOWS, π in C.CYCLES
        f = o -> C.truth(o, C.hit(π, o)[2])
        rs3 = [enum_window(L, pairs, π, f; ws = ws) for ws in REGIME_WS]   # P2a・P2b・1c の局面比
        a = rs3[1]
        @assert all(x -> x.mi_wp && x.ci && x.ge && x.closed && x.ext == 1 // length(pairs), rs3) (name, π)
        exts[name] = a.ext
    end
    @assert exts["offdiag"] == rat(P_UNIT["ext_acc_offdiag"]) && exts["diag"] == rat(P_UNIT["ext_acc_diag"])
    # 学習済みの話し手（校正シード AT2_L2 の凍結 A の貪欲発話）でも、真の入力とダミー入力が同じ台なので I(語対; 局面 | 窓) = 0
    r = rs[:AT2_L2]
    πA = C.CYCLES[env.piA]
    fA = o -> (s = C.speak(r.A, o; greedy = true); (s.w1, s.w2))
    for (name, L, pairs) in WINDOWS[1:2], ws in REGIME_WS
        a = enum_window(L, pairs, πA, fA; ws = ws)
        @assert a.mi_wp && a.ci && a.ge (name, ws)
    end
    # 生成則: 真の入力とダミー入力は同じ台からの一様抽選（ソースで確かめる）
    src = read(joinpath(ROOT, FILES[1]), String)
    @assert occursin("oA = inA[pick!(rng, length(inA))]", src) && occursin("dc = inA[pick!(rng, length(inA))]", src)
    # 真の較正値（有理数）
    pe6, pie6, pall6 = C.true_calib(6, false)
    pe3, _, pall3 = C.true_calib(3, false)
    @assert pie6[2] == rat(P_UNIT["p_e1"]) == TASK.e_noisy_num // TASK.e_noisy_den
    @assert (pe6[2], pe6[1], pall6) == (rat(P_UNIT["p_comm_e1"]), rat(P_UNIT["p_comm_e0"]), rat(P_UNIT["p_comm_all"]))
    @assert (pe3[2], pe3[1], pall3) == (rat(P_UNIT["p_comm_e1_diag"]), rat(P_UNIT["p_comm_e0_diag"]), rat(P_UNIT["p_comm_all_diag"]))
    # A 期待純益 > 0（P2a / P2b-非対角 / P2b-主対角 × L1 / L2 の全 6 組合せ、有理数）
    cells = (("P2a", REGIME_WS[1], 6), ("P2b-off", REGIME_WS[2], 6), ("P2b-diag", REGIME_WS[2], 3))
    an = Dict((c[1], l) => a_expected(c[2], c[3], l) for c in cells for l in (false, true))
    @assert length(an) == 6 && all(>(0), values(an)) an
    # 局面 S の不等号（有理数）: q_think(0) > QPROBE > V(blind_n) > q_comm(1/n)（n = 6 非対角、3 主対角）、主対角の真の q_comm(e=0) < QPROBE
    sr = s_rationals()
    @assert sr.qt0 > sr.qprobe > sr.vb(6) > sr.qc(1 // 6) && sr.qt0_diag > sr.qprobe > sr.vb(3) > sr.qc(1 // 3) sr
    @assert sr.qc(pe3[1]) < sr.qprobe && pe3[1] == rat(P_UNIT["p_comm_e0_diag"])
    tt = (true, true, true, true)
    @assert C.plan_s(0, 1 / 9, 1.0, 6, true, tt, tt, tt) == 4 && C.plan_s(0, 1 / 9, 1.0, 3, true, tt, tt, tt) == 4
    # 全 4 行動（＋EMP）の最適領域が非空（閉形式計画器、真の較正値）
    pef, pief = Float64.(pe6), Float64.(pie6)
    reg = (go = C.plan_s(3, 1.0, 1.0, 6, true, tt, tt, tt), think = C.plan_s(0, 1 / 9, 1.0, 6, true, tt, tt, tt),
           probe = C.plan_l1(pef[1], 6, true, true), comm = C.plan_l1(pef[2], 6, true, true),
           emp = C.plan_l2(pef, pief, 6, true, true, true, true, true),
           noisy_emp = C.plan_l2((Float64(pall6), Float64(pall6)), pief, 6, true, true, true, true, true))
    @assert (reg.go, reg.think, reg.probe, reg.comm, reg.emp) == (1, 4, 2, 3, 5) && reg.noisy_emp != 5 reg
    # 別プロセス SHA-256 一致（非 CAL のシードのみ。CAL 帯のシードは U6 の Step 0 通過後に照合する）
    hashes = sha_check(filter(!is_cal, SEEDS.sha_seeds))
    s(x) = string(numerator(x), "/", denominator(x))
    println("U1 conservation: ", nops, " checked ops (calib 8 groups), error 0; enumeration 120 cycles x windows(offdiag 720, diag 360, all9 1080):",
            " regimes(P2a,P2b,1c) I(words;phase|window)=0, I(e;g*|words,phase,history)=0, P(g*|e)=P(g*) (1/6,1/3,1/9), C-EXT closed acc=(", s(exts["offdiag"]), ",", s(exts["diag"]), ",", s(exts["all9"]), ");",
            " trained-speaker MI=0 (offdiag, diag); true calib offdiag p(e=1)=", s(pie6[2]), " p_comm(e)=(", s(pe6[1]), ",", s(pe6[2]), ") p_all=", s(pall6),
            " diag p_comm(e)=(", s(pe3[1]), ",", s(pe3[2]), ") p_all=", s(pall3), "; A expected net/trial (L1,L2) ",
            join((c[1] * "=(" * s(an[(c[1], false)]) * "," * s(an[(c[1], true)]) * ")" for c in cells), " "), " all >0 (6/6);",
            " S: q_think(0)=", s(sr.qt0), " > QPROBE=", s(sr.qprobe), " > V(blind6)=", s(sr.vb(6)), " > q_comm(1/6)=", s(sr.qc(1 // 6)),
            "; diag q_think(0)=", s(sr.qt0_diag), " > QPROBE > V(blind3)=", s(sr.vb(3)), " > q_comm(1/3)=", s(sr.qc(1 // 3)),
            "; diag true q_comm(e=0)=", s(sr.qc(pe3[1])), " < QPROBE; optimal regions GO/THINK/PROBE/COMM/EMP non-empty",
            " (noisy e -> no EMP); SHA256(parent==child)=", join(hashes, ","), " PASS")
end

# ---------------- U2: 有限差分・MAC・REINFORCE・無料先読み 0 ----------------
function fd_check(θ, obs, ys)
    gr = zeros(length(θ))
    C.trm_grad!(gr, θ, obs, ys, Ref(0))
    err = 0.0
    for i in eachindex(θ)
        θp, θm = copy(θ), copy(θ)
        θp[i] += 1e-6
        θm[i] -= 1e-6
        fp = C.trm_grad!(zeros(length(θ)), θp, obs, ys, Ref(0))
        fm = C.trm_grad!(zeros(length(θ)), θm, obs, ys, Ref(0))
        err = max(err, abs((fp - fm) / 2e-6 - gr[i]))
    end
    err
end
sigs(f) = [Tuple(Base.unwrap_unionall(m.sig).parameters[2:end]) for m in methods(f)]
function u2()
    o = C.UNSEEN_A[1]
    mt, ms = Ref(0), Ref(0)
    C.trm_ghat(C.col_softmax(zeros(36)), o, TASK.k_max, mt)
    C.trm_step!(zeros(6, TASK.k_max + 1), zeros(6), C.col_softmax(zeros(36)), o, 1, ms)
    @assert mt[] == P_UNIT["trm_mac"] == BUDGET.mac_limit && ms[] == BUDGET.think_mac
    # 質量保存と既知 π の置換行列（v* に質量 1、残存 0）
    V, h, p = zeros(6, TASK.k_max + 1), zeros(6), zeros(6)
    for oo in [C.SEEN_A; C.UNSEEN_A], k in (1, TASK.k_max)
        R3 = C.trm_forward!(V, h, C.col_softmax(zeros(36)), oo, k, Ref(0))
        C.trm_readout!(p, h, R3, oo, Ref(0))
        @assert abs(sum(p[1:3]) - 1.0) < 1e-14 && abs(sum(p[4:6]) - 1.0) < 1e-14
    end
    for π in C.CYCLES[1:7:end], oo in C.SEEN_B
        Pπ = C.perm_matrix(π)
        R3 = C.trm_forward!(V, h, Pπ, oo, TASK.k_max, Ref(0))
        g = C.truth(oo, C.hit(π, oo)[2])
        @assert R3 == 0.0 && h[C.hit(π, oo)[2]] == 1.0
        pj, gh = C.b_read(V, h, oo, TASK.k_max)
        @assert pj == 1.0 && gh == g
    end
    # 有限差分（L2 込み）: 通常域と飽和域、A（ObsA）と B（ObsB）の両方
    rng = C.SplitMix64(UInt64(SEEDS.calib_seed))
    πc = C.CYCLES[C.pick!(rng, length(C.CYCLES))]
    errs = Pair{String,Float64}[]
    for (nm, L) in (("A", C.SEEN_A), ("B", C.SEEN_B))
        obs = [L[C.pick!(rng, length(L))] for _ in 1:24]
        ys = [C.truth(x, C.hit(πc, x)[2]) for x in obs]
        for n in 13:24
            ys[n] = (C.pick!(rng, 3), C.pick!(rng, 3))
        end
        θt = [2.0 * C.unif!(rng) - 1.0 for _ in 1:36]
        θs = [2.0 * C.unif!(rng) - 1.0 for _ in 1:36]
        for j in 1:6
            θs[πc[j] + 6(j-1)] += 12.0
        end
        @assert all(j -> maximum(C.col_softmax(θs)[:, j]) > 0.99, 1:6)
        push!(errs, "TRM_" * nm => fd_check(θt, obs, ys), "TRM_" * nm * "_sat" => fd_check(θs, obs, ys))
    end
    @assert maximum(last, errs) < GATES.grad_tol errs
    # b_read は k_max 段後に trm_ghat と同じ (ĝ1, ĝ2)（学習途中の P でも）
    θr = [2.0 * C.unif!(rng) - 1.0 for _ in 1:36]
    Pr = C.col_softmax(θr)
    for oo in C.UNSEEN_B
        C.trm_forward!(V, h, Pr, oo, TASK.k_max, Ref(0))
        @assert C.b_read(V, h, oo, TASK.k_max)[2] == C.trm_ghat(Pr, oo, TASK.k_max, Ref(0))
    end
    # 1 bit REINFORCE: 更新方向 (1[j = w] - π(j)) = ∂ log π(w | ĝ) / ∂ U[ĝ, j]
    rerr = 0.0
    for n in 1:20
        Uq = [4.0 * (2.0 * C.unif!(rng) - 1.0) for _ in 1:3, _ in 1:3]
        row, w = C.pick!(rng, 3), C.pick!(rng, 3)
        pr = C.softmax_row(Uq, row)
        for j in 1:3
            Up, Um = copy(Uq), copy(Uq)
            Up[row, j] += 1e-6
            Um[row, j] -= 1e-6
            fd = (log(C.softmax_row(Up, row)[w]) - log(C.softmax_row(Um, row)[w])) / 2e-6
            rerr = max(rerr, abs(fd - ((j == w ? 1.0 : 0.0) - pr[j])))
        end
    end
    @assert rerr < GATES.grad_tol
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
                E[gh[d], j] += C.CPC.lr_A * adv * ((j == w[d] ? 1.0 : 0.0) - ps[d][j])
            end
            E .*= C.CPC.u_decay
            @assert reinterpret(UInt64, vec(Vb.U[d])) == reinterpret(UInt64, vec(E))
        end
        @assert Vb.b === (1.0 - C.CPC.alpha_b) * 0.3 + C.CPC.alpha_b * rs
        Vf = C.VocabA(deepcopy(U0), 0.3, true, gh, w, deepcopy(ps))
        C.vocab_step!(Vf, rs)
        @assert all(d -> reinterpret(UInt64, vec(Vf.U[d])) == reinterpret(UInt64, vec(U0[d])), 1:2) && Vf.b === 0.3
    end
    @assert rejects(() -> C.vocab_step!(C.VocabA([zeros(3, 3), zeros(3, 3)], C.CPC.b0, false, (1, 1), (1, 1), [fill(1/3, 3), fill(1/3, 3)]), 2))
    # 無料先読み 0 MAC: 計画器はスカラー・真偽の組だけを受け取り（推論器・P・観測・MAC 計数器を持てない）、本体に前向き計算がない
    scal(T) = T <: Union{Int,Float64,Bool} || (T <: Tuple && all(scal, T.parameters))
    planners = (C.q_think, C.plan_s, C.plan_l1, C.q_emp, C.plan_l2, C.vgo, C.q_comm, C.vblind)
    @assert all(f -> all(sg -> all(scal, sg), sigs(f)), planners)
    src = read(joinpath(ROOT, FILES[1]), String)
    for name in ("q_think", "plan_s", "q_emp", "plan_l2")
        body = fbody(src, name)
        @assert !occursin(r"trm_|reasoner|\bP\b|b_read|mac", body) name
    end
    # 本走の推論 MAC: S の各試行で 36k + 12（k >= 1）、最大 <= 120。計画器の分は 0
    env, _, rs = calib_runs()
    rk = C.run_group(env, :AT2_L2; known = true)
    for r in (rs[:AT2_L2], rk)
        @assert all(t -> r.mac[t] == (r.k[t] <= 0 ? 0 : BUDGET.think_mac * r.k[t] + BUDGET.readout_mac), 1:T) && maximum(r.mac) <= BUDGET.mac_limit
    end
    @assert maximum(rk.mac) == BUDGET.mac_limit
    r = rs[:AT2_L2]
    println("U2 MAC(TRM infer)=", mt[], " (THINK step ", ms[], ", readout ", BUDGET.readout_mac, ") <= ", BUDGET.mac_limit,
            "; FD=", join((k * "=" * @sprintf("%.1e", e) for (k, e) in errs), ","), " REINFORCE_FD=", @sprintf("%.1e", rerr),
            "; update_order_bitexact=2/2 frozen_noop=2/2; b_read==trm_ghat 360/360; planners scalar-only ", length(planners),
            "/", length(planners), " (free lookahead 0 MAC); run MAC == 36k+12, max (online calib L2, known-script L2) = (", maximum(r.mac), ",", maximum(rk.mac), ") PASS")
end

# ---------------- U3: 3 分割財布・吸収境界・凍結・本走＝共有キャッシュ ----------------
function purse_with(rho; bodyB, a = 0, b = 0, c = 0, bodyA = EN.E_init_A)
    P = C.WorldPurse(rho)
    P.bodyB, P.bodyA, P.a, P.b, P.c, P.diss = bodyB, bodyA, a, b, c, 0
    P.env = EN.TOTAL - bodyA - bodyB
    C.check(P)
end
function u3()
    # ① ランダム操作列（全 36 格子点 × 各 400 操作、死亡まで）: 100 倍保存・4 プール保存は check の中で毎回アサート
    rng = C.SplitMix64(UInt64(SEEDS.calib_seed) ⊻ 0x5555)
    nops = 0
    for ρ in C.RHO_GRID
        P = C.WorldPurse(ρ)
        for _ in 1:400
            P.deadB && break
            u = C.pick!(rng, 6)
            if u == 1
                C.debitB_forced!(P, 1 + C.pick!(rng, 400))
            elseif u == 2
                C.creditB!(P, C.pick!(rng, 200))
            else
                which, c = ((:think, EN.c_think), (:comm, EN.c_comm), (:comm, EN.c_emp), (:obs, EN.c_obs))[u - 2]
                C.affB(P, which, c) ? C.payB!(P, which, c) : @assert(rejects(() -> C.payB!(P, which, c)))
            end
            nops += 1
        end
    end
    # ② 共通債務の強制徴収: (10,30,60)、a = 0 → 不足 420 を残高最大の c から
    P = purse_with((10, 30, 60); bodyB = 100, a = 0, b = 3000, c = 7000)
    C.debitB_forced!(P, 42)
    @assert (P.bodyB, P.a, P.b, P.c) == (58, 0, 1740, 4060)
    # 同点は添字の小さい側: b = c で a 不足
    P = purse_with((10, 30, 60); bodyB = 100, a = 0, b = 5000, c = 5000)
    C.debitB_forced!(P, 50)    # need (500, 1500, 3000) → a 不足 500、残 b 3500 > c 2000 → b から
    @assert (P.a, P.b, P.c) == (0, 3000, 2000)
    P = purse_with((10, 30, 60); bodyB = 100, a = 0, b = 4000, c = 6000)
    C.debitB_forced!(P, 50)    # 残 b 2500, c 3000 → c から 500
    @assert (P.a, P.b, P.c) == (0, 2500, 2500)
    P = purse_with((20, 40, 40); bodyB = 100, a = 1000, b = 4500, c = 4500)
    C.debitB_forced!(P, 50)    # need (1000, 2000, 2000) → a = 0、不足なし
    @assert (P.a, P.b, P.c) == (0, 2500, 2500)
    # ③ 振替禁止: 本体は十分でも専用財布が足りなければ不可（他の財布は不変）
    a0 = 100 * EN.c_think - 1
    P = purse_with((10, 30, 60); bodyB = 5000, a = a0, b = 150000, c = 350000 - a0)
    @assert !C.affB(P, :think, EN.c_think) && rejects(() -> C.payB!(P, :think, EN.c_think)) && (P.a, P.b, P.c) == (a0, 150000, 350000 - a0)
    @assert C.affB(P, :comm, EN.c_comm) && C.affB(P, :obs, EN.c_obs)
    # 単一財布の規則（総額）なら払える＝部分財布枯渇の判定（single = true）
    @assert C.affB(P, :think, EN.c_think, true) && C.can_tuples(P, true)[1][1] && !C.can_tuples(P)[1][1]
    P = purse_with((10, 30, 60); bodyB = 5000, a = a0 + 1, b = 150000, c = 350000 - a0 - 1)
    @assert C.affB(P, :think, EN.c_think)
    C.payB!(P, :think, EN.c_think)
    @assert (P.a, P.b, P.c) == (0, 150000, 350000 - a0 - 1)
    # ④ can_after 境界（単一財布: E - c_think > c_obs、3 分割: 観測財布 >= 100 c_obs）
    P = purse_with((0, 0, 0); bodyB = EN.c_think + EN.c_obs + 1)
    @assert C.can_after_think(P, 1)[2] && C.affB(P, :obs, EN.c_obs)
    P = purse_with((0, 0, 0); bodyB = EN.c_think + EN.c_obs)
    @assert !C.can_after_think(P, 1)[2] && C.affB(P, :obs, EN.c_obs)
    P = purse_with((0, 0, 0); bodyB = 2EN.c_think + 1)
    @assert C.can_after_think(P, 1)[1] && !C.can_after_think(P, 2)[1]
    P = purse_with((0, 0, 0); bodyB = EN.c_emp + EN.c_comm + 1)
    @assert C.can_after_emp(P)[2]
    P = purse_with((0, 0, 0); bodyB = EN.c_emp + EN.c_comm)
    @assert !C.can_after_emp(P)[2] && C.affB(P, :comm, EN.c_comm)
    be = 100 * (EN.c_emp + EN.c_comm)
    P = purse_with((10, 30, 60); bodyB = 1000, a = 3000, b = be, c = 97000 - be)
    @assert C.can_after_emp(P)[2]
    P = purse_with((10, 30, 60); bodyB = 1000, a = 3001, b = be - 1, c = 97000 - be)
    @assert !C.can_after_emp(P)[2] && C.affB(P, :comm, EN.c_comm) && C.can_after_emp(P, true)[2]
    co = 100 * EN.c_obs
    P = purse_with((10, 30, 60); bodyB = 1000, a = 3000, b = 97000 - co, c = co)
    @assert C.can_after_think(P, 1)[2] && C.can_after_think(P, 3)[2]
    P = purse_with((10, 30, 60); bodyB = 1000, a = 3001, b = 97000 - co, c = co - 1)
    @assert !C.can_after_think(P, 1)[2] && !C.affB(P, :obs, EN.c_obs) && C.can_after_think(P, 1, true)[2]
    P = purse_with((10, 30, 60); bodyB = 1000, a = 200 * EN.c_think, b = 100000 - 200 * EN.c_think - co, c = co)
    @assert C.can_after_think(P, 1)[1] && !C.can_after_think(P, 2)[1]
    # ⑤ 吸収境界: paid = min(E_body, c)、0 で即死、以後は控除・収入・任意控除とも拒否（復活なし）
    for ρ in ((0, 0, 0), (10, 30, 60))
        P = purse_with(ρ; bodyB = 30, a = ρ[1] * 30, b = ρ[2] * 30, c = ρ[3] * 30)
        d0 = P.diss
        C.debitB_forced!(P, 42)
        @assert P.bodyB == 0 && P.deadB && P.diss - d0 == 30 && (ρ == (0, 0, 0) || P.a + P.b + P.c == 0)
        @assert rejects(() -> C.creditB!(P, 100)) && rejects(() -> C.debitB_forced!(P, 1)) && !C.affB(P, :obs, 1)
    end
    PA = purse_with((0, 0, 0); bodyB = 100, bodyA = EN.c_base_A)
    C.debitA_forced!(PA, EN.c_base_A)
    @assert PA.bodyA == 0 && PA.deadA && !C.affA(PA, 1) && rejects(() -> C.creditA!(PA, 60))
    PA = purse_with((0, 0, 0); bodyB = 100, bodyA = EN.c_reply_A)
    @assert !C.affA(PA, EN.c_reply_A)
    # ⑥ t > T1C で全重み・語彙・較正値・チャネルが 0 ビット不変（全 8 群、P2a・P2b-非対角・P2b-主対角の各終端と B の死亡試行で）。負の対照: 1c の較正は凍結前に値を動かす
    env, cache, rs = calib_runs()
    @assert all(r -> r.frozen_ok && r.frozen_win == (true, true, true) && r.frozen_death, values(rs))
    # H-AT2-CAL: 第 2 期の全窓で B.pe・B.pie・B.pall は t = T1C の凍結値のまま（全群同一規則）。計画器は窓別の較正を持たない
    @assert all(r -> (r.B.pe, r.B.pie, r.B.pall) === r.cal800, values(rs))
    srcc = read(joinpath(ROOT, FILES[1]), String)
    @assert occursin("plan_l2(B.pe, B.pie, nwin,", srcc) && occursin("plan_l1(B.pe[e+1], nwin,", srcc) && occursin("p = cfg.comm ? B.pall : 0.0", srcc)
    # 第 2 期開始時の同一初期残高: 全 8 群（オンライン・既知台本）と SPLIT 全 36 点
    s2(ρ) = (EN.E_env_init, EN.E_init_A, EN.E_init_B, 0, ρ[1] * EN.E_init_B, ρ[2] * EN.E_init_B, ρ[3] * EN.E_init_B)
    @assert all(g -> rs[g].start2 == s2(g === :SPLIT_WALLET ? (20, 40, 40) : (0, 0, 0)) && rs[g].EB[T1C] == EN.E_init_B && rs[g].EA[T1C] == EN.E_init_A, C.GROUPS)
    rk8 = Dict(g => C.run_group(env, g; known = true, rho = (20, 40, 40)) for g in C.GROUPS)
    @assert all(g -> rk8[g].start2 == s2(g === :SPLIT_WALLET ? (20, 40, 40) : (0, 0, 0)) && rk8[g].frozen_ok, C.GROUPS)
    # bits800 の死亡時照合: 死んだ個体（NO_COMM・ALWAYS_COMM ほか）は死亡試行の末と終端で bits800 と 0 ビット一致、死亡試行は第 2 期の中
    dead = [r for r in [collect(values(rs)); collect(values(rk8))] if !r.completeB]
    @assert !isempty(dead) && all(r -> T1C < r.t_deathB <= T && r.frozen_death && r.frozen_win[3] && r.EB[r.t_deathB] == 0 && r.EB[r.t_deathB-1] > 0, dead)
    @assert all(r -> r.t_deathB == 0, [r for r in [collect(values(rs)); collect(values(rk8))] if r.completeB])
    @assert any(r -> r.group in (:NO_COMM, :ALWAYS_COMM), dead) [(r.group, r.t_deathB) for r in dead]
    sg = [C.run_group(env, :SPLIT_WALLET; cache = cache, rho = ρ) for ρ in C.RHO_GRID]
    @assert all(i -> sg[i].start2 == s2(C.RHO_GRID[i]) && C.learn_bits(sg[i].A, sg[i].B) == C.learn_bits(rs[:AT2_L2].A, rs[:AT2_L2].B), eachindex(sg))
    @assert all(r -> all(t -> r.EB[t] == EN.E_init_B && r.EA[t] == EN.E_init_A, 1:T1C), [collect(values(rs)); collect(values(rk8)); sg])
    @assert all(g -> rs[g].split_blocks == rs[g].split_changed == rs[g].split_think_blocks == 0, filter(!=(:SPLIT_WALLET), collect(C.GROUPS)))
    # 思考財布の拒否は部分財布枯渇の部分集合（体の残高で THINK を払える＝単一財布なら可）
    @assert all(r -> r.split_think_blocks <= r.split_blocks, [sg; rs[:SPLIT_WALLET]])
    # ⑥'' 期境界の所属と各窓の試行数（すべて TOML の [task] 由来、仕様 §1 の値と一致）
    @assert (C.T1A, C.T1B, C.T1C, C.T_P2A_END, C.TSEEN, C.T_ALL) == (TASK.t1a, TASK.t1b, TASK.t1c, TASK.t_p2a_end, TASK.t_seen_end, TASK.T)
    @assert (TASK.t1a, TASK.t1b, TASK.t1c, TASK.t_p2a_end, TASK.t_seen_end, TASK.T) == (80, 680, 800, 1040, 1160, 1280)
    @assert Tuple(p[3] - p[2] + 1 for p in PERIODS) == (80, 600, 120, 240, 120, 120) && length(env.trials) == T
    @assert [period(t) for t in (80, 81, 680, 681, 800, 801, 1040, 1041, 1160, 1161, 1280)] ==
            ["1a", "1b", "1b", "1c", "1c", "P2a", "P2a", "P2b-off", "P2b-off", "P2b-diag", "P2b-diag"]
    @assert Tuple((w[1], w[2], w[3]) for w in WINS) == Tuple(PERIODS[4:6])
    # 境界の中身を生成則と走りで確かめる: 1a は局面 0、1b は C-COMM のみ（交互探索 81..100 は 1,2,…、以後 UCB1）、1c は非 S、窓は t > TSEEN だけ主対角、
    # P2a は S 少・P2b は S 多、第 1 期は財布不変で第 2 期の初試行から基礎代謝
    tr = env.trials
    @assert all(t -> (tr[t].phase == 0) == (t <= T1A), 1:T) && all(t -> tr[t].phase == 2, T1A+1:T1B) && all(t -> tr[t].phase in (2, 3), T1B+1:T1C)
    @assert all(t -> tr[t].diag == (t > C.TSEEN), 1:T)
    nS(a, b) = count(t -> tr[t].phase == 1, a:b)
    @assert nS(T1C+1, C.T_P2A_END) < 0.2 * (C.T_P2A_END - T1C) && nS(C.T_P2A_END+1, T) > 0.6 * (T - C.T_P2A_END)
    rl = rs[:AT2_L1]
    @assert all(t -> rl.comm[t] == 0, 1:T1A) && all(t -> rl.comm[t] > 0, T1A+1:T1C) && all(t -> rl.comm[t] == rl.jbest, T1B+1:T1C)
    @assert [rl.comm[t] for t in T1A+1:TASK.explore_end] == [1 + (i - 1) % 2 for i in 1:TASK.explore_end-T1A]
    @assert all(r -> r.EB[T1C] == EN.E_init_B && r.EB[T1C+1] != EN.E_init_B, values(rs))
    # 古い境界の直書きがない（コメントを除くコード行で、t・境界名と境界値の整数リテラルの比較や範囲がない）
    lits = join(string.(BOUND_LITS), "|")
    names = "t|te|T|T1A|T1B|T1C|T_P2A_END|TSEEN|T_ALL"
    stale = join((string(p, 500) for p in ("bits", "cal")), "|")
    rx = Regex("\\b($names)\\s*(==|!=|<=|>=|<|>)\\s*($lits)\\b|\\b($lits)\\s*(==|!=|<=|>=|<|>)\\s*($names)\\b|\\b($lits)\\s*:\\s*($lits)\\b|\\b($stale)\\b")
    nlit = 0
    for f in FILES[1:2]
        for (ln, line) in enumerate(split(read(joinpath(ROOT, f), String), '\n'))
            code = replace(line, r"#.*$" => "")
            occursin(rx, code) && error("hard-coded boundary literal: $f:$ln: $line")
            nlit += 1
        end
    end
    @assert occursin(rx, "t <= " * string(500)) && occursin(rx, "T1C == " * string(500)) && occursin(rx, string(501) * ":" * string(860)) && !occursin(rx, "t <= T1C")
    B = C.AgentB(SEEDS.calib_seed, false)
    A = C.AgentA(SEEDS.calib_seed, false)
    b0 = C.learn_bits(A, B)
    C.calib_update!(B, 1, 1)
    C.freeze_calib!(B)
    @assert C.learn_bits(A, B) != b0
    @assert sum(rs[:AT2_L2].B.ne) == T1C - T1B && rs[:AT2_L1].B.nall == T1C - T1B && rs[:NO_COMM].B.nall == 0
    # 第 1 期の介入の bits800 残存: A_FROZEN_VOCAB は U_A === 0 のまま・低 B.pall、NOISY_SPEAKER_CURIOSITY は誤チャネル j_best
    fz = rs[:A_FROZEN_VOCAB]
    @assert all(U -> all(x -> x === 0.0, U), fz.A.voc.U) && fz.A.voc.b === C.CPC.b0 && fz.B.pall < GATES.afrozen_pall_max (fz.B.pall)
    cu = rs[:NOISY_SPEAKER_CURIOSITY]
    @assert cu.jbest != env.s_comm (cu.jbest, env.s_comm)
    # ⑥' 1b の UCB1（仕様 §2: s_j/n_j + sqrt(0.5 log(n_1 + n_2) / n_j)、同点最小添字、CURIOSITY は失敗率側）。交互探索の後も UCB が両チャネルを選ぶ
    Bu = C.AgentB(SEEDS.calib_seed, false)
    Bu.n, Bu.s = [290, 10], [33, 0]
    @assert C.choose_channel(Bu, 200) == 2     # 2: 0 + sqrt(0.5 log 300 / 10) = 0.534 > 1: 33/290 + sqrt(0.5 log 300 / 290) = 0.213
    Bu.n, Bu.s = [10, 290], [0, 33]
    @assert C.choose_channel(Bu, 200) == 1
    Bu.n, Bu.s = [150, 150], [100, 20]
    @assert C.choose_channel(Bu, 200) == 1 && C.choose_channel(Bu, 1) == 1 && C.choose_channel(Bu, 2) == 2
    Bu.s = [20, 100]
    @assert C.choose_channel(Bu, 200) == 2
    Bu.s = [50, 50]
    @assert C.choose_channel(Bu, 200) == 1     # 同点は最小添字
    Bc = C.AgentB(SEEDS.calib_seed, true)
    Bc.n, Bc.s = [150, 150], [100, 20]
    @assert C.choose_channel(Bc, 200) == 2
    # 本走の 1b: 交互探索の後、両チャネルとも選ばれる（校正シードの AT2_L1 で 1b の両チャネルの試行数 > 交互探索の 10）
    @assert all(>(10), rs[:AT2_L1].B.n) || maximum(rs[:AT2_L1].B.s ./ rs[:AT2_L1].B.n) > 0.5 rs[:AT2_L1].B.n
    # ⑦ 本走（1a の TRM を本走の中で学習）＝ 共有キャッシュのビット一致（5 組以上）
    pairs = [(SEEDS.calib_seed, :AT2_L2), (SEEDS.calib_seed, :SPLIT_WALLET), (SEEDS.calib_seed, :A_FROZEN_VOCAB),
             (CAL_SEEDS[1], :AT2_L1), (CAL_SEEDS[2], :NOISY_SPEAKER_CURIOSITY), (CAL_SEEDS[3], :AT2_NOISY_EMP)]
    nm = 0
    for (s, g) in pairs
        e = C.make_env(s)
        ca = C.build_cache(e)
        a = C.run_group(e, g; cache = ca, rho = (20, 40, 40))
        b = C.run_group(e, g; cache = nothing, rho = (20, 40, 40))
        same = (a.EB, a.EA, a.k, a.emp, a.comm, a.probe, a.succ, a.mac, a.jbest, a.split_blocks, a.split_changed, a.split_think_blocks, a.t_deathB, a.frozen_death) ==
               (b.EB, b.EA, b.k, b.emp, b.comm, b.probe, b.succ, b.mac, b.jbest, b.split_blocks, b.split_changed, b.split_think_blocks, b.t_deathB, b.frozen_death) &&
               C.learn_bits(a.A, a.B) == C.learn_bits(b.A, b.B) && reinterpret(UInt64, ca.θA) == reinterpret(UInt64, b.A.reasoner.θ) &&
               reinterpret(UInt64, ca.θB) == reinterpret(UInt64, b.B.reasoner.θ)
        @assert same (s, g)
        nm += 1
    end
    @assert nm >= 5
    # B6 ⑤ の負例: COMM 0 回（分母 0）は seed_rate = NaN で不成立、未到達も不成立
    x0 = (itt = zeros(Int, length(MKEYS), 2, length(WINS)), sv = zeros(Int, length(MKEYS), 2), reached = true)
    nr0 = seed_rate(x0, :noisy)
    @assert isnan(nr0) && !b6_noisy_ok(true, nr0)
    @assert b6_noisy_ok(true, 0.0) && !b6_noisy_ok(false, 0.0) && !b6_noisy_ok(true, GATES.noisy_max + 0.01)
    println("U3 B6 (5) negative control: COMM=0 -> noisy rate NaN -> false; unreached -> false PASS")
    println("U3 SPLIT random ops ", nops, " (36 grid points) 100x-conservation exact; forced collection (largest wallet first, ties lowest index) 4/4;",
            " no transfer 2/2; UCB1 channel choice 7/7; can_after boundaries (single 4, split 6) PASS; absorbing paid=min(E,c), dead, no revival (B single/split, A) PASS;",
            " t>", T1C, " learning state bit-unchanged at t=", C.T_P2A_END, "/", C.TSEEN, "/", T, " 8/8 groups and at B death (", length(dead), " dead runs: ",
            join((string(r.group, "@", r.t_deathB) for r in dead), ","), ") (negative control detects change); H-AT2-CAL (pe,pie,pall)==t", T1C, " 8/8;",
            " boundaries 11/11 (", join((string(p[1], " ", p[2], "..", p[3]) for p in PERIODS), ", "), "; counts ", Tuple(p[3] - p[2] + 1 for p in PERIODS),
            ") from TOML, no hard-coded boundary literal in ", nlit, " code lines (regex self-test 4/4); split_think_blocks <= split_blocks;",
            " phase-2 start purse identical (8 online + 8 known + 36 SPLIT), phase 1 purse untouched; A_FROZEN U_A bit-unchanged, B.pall=",
            round(fz.B.pall; digits = 3), " < ", GATES.afrozen_pall_max, "; CURIOSITY j_best=", cu.jbest, " != s_comm=", env.s_comm, "; live == shared cache ",
            nm, "/", length(pairs), " PASS")
end

# ---------------- U4: テレパシー閾値 0・帯域レベル 1/2 ----------------
function reach_types!(acc, T)
    T in acc && return acc
    push!(acc, T)
    if T isa Union
        foreach(S -> reach_types!(acc, S), Base.uniontypes(T))
    elseif T isa DataType && (T <: AbstractArray || T <: Tuple)
        foreach(p -> p isa Type && reach_types!(acc, p), T.parameters)
    elseif T isa DataType && isstructtype(T) && parentmodule(T) === C
        foreach(S -> reach_types!(acc, S), fieldtypes(T))
        foreach(p -> p isa Type && reach_types!(acc, p), T.parameters)
    end
    acc
end
function fbody(src, name)
    i = findfirst("function " * name * "(", src)
    if i === nothing
        ls = split(src, '\n')
        l = findfirst(x -> startswith(x, name * "("), ls)
        return ls[l]
    end
    src[first(i):last(findnext("\nend\n", src, last(i)))]
end
function check_llvm()
    source = read(joinpath(ROOT, FILES[1]), String)
    @assert !occursin(r"@fastmath|\b(muladd|fma)\s*\(", source)
    V, Mx, R = Vector{Float64}, Matrix{Float64}, Base.RefValue{Int}
    B4 = NTuple{4,Bool}
    KW = NamedTuple{(:greedy,),Tuple{Bool}}
    checks = ((C.col_softmax, Tuple{V}), (C.colconf, Tuple{Mx}), (C.trm_step!, Tuple{Mx,V,Mx,C.ObsA,Int,R}), (C.trm_step!, Tuple{Mx,V,Mx,C.ObsB,Int,R}),
        (C.trm_forward!, Tuple{Mx,V,Mx,C.ObsA,Int,R}), (C.trm_readout!, Tuple{V,V,Float64,C.ObsA,R}),
        (C.trm_grad!, Tuple{V,V,Vector{C.ObsA},Vector{NTuple{2,Int}},R}), (C.trm_grad!, Tuple{V,V,Vector{C.ObsB},Vector{NTuple{2,Int}},R}),
        (C.trm_ghat, Tuple{Mx,C.ObsA,Int,R}), (C.adam!, Tuple{V,V,C.Adam}), (C.l2!, Tuple{V,V,R}), (C.nll, Tuple{Float64}),
        (C.train!, Tuple{C.TRM{C.ObsA}}), (C.train!, Tuple{C.TRM{C.ObsB}}), (C.softmax_row, Tuple{Mx,Int}), (C.sample!, Tuple{C.SplitMix64,V}),
        (C.vocab_step!, Tuple{C.VocabA,Int}), (C.update_vocab_a!, Tuple{C.AgentA,Int}), (C.update_reasoner_a!, Tuple{C.AgentA,C.ObsA,NTuple{2,Int}}),
        (C.update_reasoner_b!, Tuple{C.AgentB,C.ObsB,NTuple{2,Int}}), (Core.kwcall, Tuple{KW,typeof(C.speak),C.AgentA,C.ObsA}),
        (C.decode_b, Tuple{C.AgentB,Int,C.PublicSignal,Bool}), (C.pick_row, Tuple{C.AgentB,Mx,Int,Bool}),
        (C.update_vocab_b!, Tuple{C.AgentB,Int,C.PublicSignal,NTuple{2,Int}}), (C.b_local, Tuple{C.CtxB,NTuple{2,Int}}),
        (C.choose_channel, Tuple{C.AgentB,Int}), (C.select_jbest!, Tuple{C.AgentB}), (C.calib_update!, Tuple{C.AgentB,Int,Int}),
        (C.freeze_calib!, Tuple{C.AgentB}), (C.b_read, Tuple{Mx,V,C.ObsB,Int}), (C.blind_pick, Tuple{C.AgentB,Bool}),
        (C.q_think, Tuple{Int,Int,Float64,Float64,Float64,B4,B4,B4}), (C.plan_s, Tuple{Int,Float64,Float64,Int,Bool,B4,B4,B4}),
        (C.plan_l1, Tuple{Float64,Int,Bool,Bool}), (C.q_emp, Tuple{NTuple{2,Float64},NTuple{2,Float64},Int,Bool,Bool}),
        (C.plan_l2, Tuple{NTuple{2,Float64},NTuple{2,Float64},Int,Bool,Bool,Bool,Bool,Bool}),
        (C.AgentA, Tuple{Int,Bool}), (C.AgentB, Tuple{Int,Bool}), (C.make_env, Tuple{Int}), (C.build_cache, Tuple{C.Env}),
        (C.debitB_forced!, Tuple{C.WorldPurse,Int}), (C.creditB!, Tuple{C.WorldPurse,Int}), (C.payB!, Tuple{C.WorldPurse,Symbol,Int}),
        (C.split_collect!, Tuple{C.WorldPurse,Int}), (C.draw!, Tuple{C.SplitMix64}), (C.unif!, Tuple{C.SplitMix64}))
    for (fn, types) in checks
        ir = sprint(io -> code_llvm(io, fn, types; raw = true, debuginfo = :none))
        @assert !occursin(r"llvm\.(?:fma|fmuladd)\.|\b(?:contract|fast|reassoc)\b", ir) (fn, types)
    end
    length(checks)
end
function agents_code(source::AbstractString)
    occursin("# BEGIN AGENTS", source) && occursin("# END AGENTS", source) || error("AGENTS block not found")
    block = split(split(source, "# BEGIN AGENTS")[2], "# END AGENTS")[1]
    join(filter(l -> !startswith(strip(l), "#"), split(block, '\n')[2:end]), '\n') * "\n"
end
const AGENTS_FORBIDDEN = r"\bWorldPurse\b|\bEnv\b|\benv\b|\bTrial\b|CYCLES|getfield|\.pi[AB]?\b|\bpiA\b|\bpiB\b|run_group|make_env|\bhit\(|\btruth\(|\bbodyA\b|\bbodyB\b|\bs_comm\b|\bdecoy\b|\be_emp\b|\be_noisy\b|\.g[AB]\b|\bgext\b|\bystar\b|\bgstar\b"
const VOCAB_A_FORBIDDEN = r"g_star|gstar|\bg\b|reasoner|\bbuf\b|\bys\b|ObsA|ObsB|\bo\.|\.c1|\.c2|AgentB|PublicSignal|\bhit\(|\be\b|e_emp"
scan_agents(code::AbstractString) = count(_ -> true, eachmatch(AGENTS_FORBIDDEN, code))
scan_vocab_a(code::AbstractString) = count(_ -> true, eachmatch(VOCAB_A_FORBIDDEN, fbody(code, "update_vocab_a!")))
function u4()
    @assert fieldnames(C.PublicSignal) == (:w1, :w2) && fieldtypes(C.PublicSignal) == (Int, Int)
    @assert fieldnames(C.AgentA) == (:reasoner, :voc, :rng, :seed) && fieldtypes(C.AgentA)[1] == C.TRM{C.ObsA}
    @assert fieldnames(C.AgentB) == (:reasoner, :C, :n, :s, :jbest, :curiosity, :ne, :se, :nall, :sall, :pe, :pie, :pall, :γ, :rng, :seed)
    @assert fieldtypes(C.AgentB)[1] == C.TRM{C.ObsB}
    @assert fieldnames(C.VocabA) == (:U, :b, :frozen, :last_g_hat, :last_w, :last_p)
    ra, rb, rv = reach_types!(Set{Any}(), C.AgentA), reach_types!(Set{Any}(), C.AgentB), reach_types!(Set{Any}(), C.VocabA)
    world = (C.WorldPurse, C.Env, C.Trial)
    @assert !any(T -> T isa Type && (any(W -> T <: W, world) || T <: C.AgentB || T <: C.ObsB || T <: C.CtxB || T <: C.PublicSignal || T <: C.TRM{C.ObsB}), ra)
    @assert !any(T -> T isa Type && (any(W -> T <: W, world) || T <: C.AgentA || T <: C.ObsA || T <: C.VocabA || T <: C.TRM{C.ObsA} || T <: C.PublicSignal), rb)
    @assert !any(T -> T isa Type && (T <: C.ObsA || T <: C.TRM || any(W -> T <: W, world)), rv)
    # メソッドのシグネチャ（相手・財布・環境を取らない）
    @assert sigs(C.speak) == [(C.AgentA, C.ObsA)]
    @assert sigs(C.update_vocab_a!) == [(C.AgentA, Int)] && sigs(C.vocab_step!) == [(C.VocabA, Int)]
    @assert sigs(C.update_reasoner_a!) == [(C.AgentA, C.ObsA, NTuple{2,Int})]
    @assert sigs(C.update_reasoner_b!) == [(C.AgentB, C.ObsB, NTuple{2,Int})]
    @assert sigs(C.decode_b) == [(C.AgentB, Int, C.PublicSignal, Bool)]
    @assert sigs(C.update_vocab_b!) == [(C.AgentB, Int, C.PublicSignal, NTuple{2,Int})]
    @assert sigs(C.b_local) == [(C.CtxB, NTuple{2,Int})]
    @assert sigs(C.b_read) == [(Matrix{Float64}, Vector{Float64}, C.ObsB, Int)]
    afns = (C.speak, C.update_vocab_a!, C.vocab_step!, C.update_reasoner_a!, C.softmax_row, C.sample!)
    bfns = (C.decode_b, C.pick_row, C.update_vocab_b!, C.b_local, C.update_reasoner_b!, C.freeze_reasoner_b!, C.choose_channel,
            C.record_channel!, C.select_jbest!, C.calib_update!, C.freeze_calib!, C.blind_pick, C.b_read)
    nm = 0
    for f in afns, sg in sigs(f)
        @assert !any(T -> T isa Type && (any(W -> T <: W, world) || T <: C.AgentB || T <: C.ObsB || T <: C.CtxB), sg) f
        nm += 1
    end
    for f in bfns, sg in sigs(f)
        @assert !any(T -> T isa Type && (any(W -> T <: W, world) || T <: C.AgentA || T <: C.ObsA || T <: C.VocabA), sg) f
        nm += 1
    end
    # ソース走査（# BEGIN AGENTS … # END AGENTS、注釈行を除く）
    source = read(joinpath(ROOT, FILES[1]), String)
    code = agents_code(source)
    @assert scan_agents(code) == 0 && scan_vocab_a(code) == 0
    fake(x) = "# BEGIN AGENTS hdr\nstruct AgentA end\n" * x * "\n# END AGENTS\n"
    neg_a = ("p = P::WorldPurse", "x = env.trials", "t = Trial(1)", "q = CYCLES[1]", "r = getfield(A, :voc)", "z = env.piA", "v = hit(p, o)",
             "y = truth(o, 1)", "b = P.bodyA", "j = env.s_comm", "o = tr.decoy", "e = tr.e_emp", "g = tr.gA", "u = run_group(e, :X)", "w = make_env(1)",
             "k = ystar(tr)")
    @assert all(x -> scan_agents(agents_code(fake(x))) > 0, neg_a)
    @assert scan_agents(agents_code(fake("# WorldPurse CYCLES s_comm\nok = 1"))) == 0
    neg_v = ("A.voc.b .+= g_star[1]", "f(o::ObsA) = o.c1", "A.reasoner", "vocab_step!(A.voc, e)")
    @assert all(x -> scan_vocab_a(agents_code(fake("function update_vocab_a!(A::AgentA, r::Int)\n    " * x * "\nend\n"))) > 0, neg_v)
    @assert all(x -> scan_vocab_a(agents_code(fake("update_vocab_a!(A::AgentA, r::Int) = (" * x * "; A)"))) > 0, neg_v)
    @assert rejects(() -> agents_code("no block here"))
    nl = check_llvm()
    @assert strip(fbody(code, "update_vocab_a!")) == "update_vocab_a!(A::AgentA, r_succ::Int) = (vocab_step!(A.voc, r_succ); A)"
    @assert !occursin(VOCAB_A_FORBIDDEN, fbody(code, "vocab_step!"))
    @assert !occursin(r"g_star|gstar|AgentB|CtxB|\bbuf\b|\bys\b", fbody(code, "speak"))
    # g_star は推論器の更新（A・B 各自）だけが受け、推論器の再生バッファにだけ入る
    @assert occursin("push!(L.ys, g_star)", fbody(code, "update_reasoner_a!")) && occursin("push!(L.ys, g_star)", fbody(code, "update_reasoner_b!"))
    @assert count("g_star", code) == 4 && !occursin(r"\bvoc\b|\.U\b|\.C\b", fbody(code, "update_reasoner_a!") * fbody(code, "update_reasoner_b!"))
    for name in ("pick_row", "update_vocab_b!", "choose_channel", "select_jbest!", "calib_update!", "freeze_calib!", "b_read")
        @assert !occursin(r"AgentA|ObsA|reasoner\.buf|\bvoc\b|bodyA|s_comm", fbody(code, name)) name
    end
    # 独立シード（全帯 + 校正）: A・B・環境の初期状態が互いに異なる
    S = SEEDS
    allseeds = [S.calib_seed; collect(S.cal_start:S.cal_end); collect(S.dev_start:S.dev_end); collect(S.eval_start:S.eval_end)]
    @assert all(s -> length(unique((C.seed_a(s), C.seed_b(s), UInt64(s)))) == 3, allseeds)
    @assert all(s -> C.AgentA(s, false).reasoner.θ != C.AgentB(s, false).reasoner.θ, allseeds[1:3])
    # 動的: 配列を共有しない・送信語は字母内（因子化 3×3 ≤ log2 9 bit）・e は 1 bit
    env, _, rs = calib_runs()
    for g in C.GROUPS
        r = rs[g]
        @assert !any(U -> any(c -> any(M -> U === M, c), r.B.C), r.A.voc.U) && r.A.reasoner.θ !== r.B.reasoner.θ
        @assert all(e -> e in (-1, 0, 1), r.emp) && (C.CFG[g].emp || all(==(-1), r.emp))
    end
    nsig = Set{NTuple{2,Int}}()
    rA = rs[:AT2_L2].A
    for o in C.SEEN_A
        s = C.speak(rA, o; greedy = true)
        @assert 1 <= s.w1 <= 3 && 1 <= s.w2 <= 3
        push!(nsig, (s.w1, s.w2))
    end
    @assert length(nsig) <= 9
    @assert all(tr -> 1 <= tr.noise.w1 <= 3 && 1 <= tr.noise.w2 <= 3 && tr.e_emp in (0, 1) && tr.e_noisy in (0, 1), env.trials)
    println("U4 PublicSignal=(w1::Int,w2::Int); AgentA/AgentB/VocabA reachable types isolated (TRM{ObsA} vs TRM{ObsB}, no WorldPurse/Env/Trial);",
            " signatures exact 8/8; A-side/B-side methods without world/partner=", nm, "; AGENTS refs(WorldPurse,Env,Trial,CYCLES,piA/B,hit,truth,bodyA/B,s_comm,decoy,e_emp,gA/gB,gext)=0;",
            " update_vocab_a! = vocab_step!(A.voc, r_succ) refs(g,g_star,e,ObsA,reasoner,buffer)=0; g_star only in update_reasoner_a!/b! -> own buffers;",
            " seeds A!=B!=env ", length(allseeds), "/", length(allseeds), "; no shared arrays 8/8; soft band: words<=", length(nsig),
            " (log2 9=", round(log2(9); digits = 2), " bit), e_emp 1 bit (L2 groups only); fake-source negatives rejected ",
            length(neg_a) + 2length(neg_v) + 1, "/", length(neg_a) + 2length(neg_v) + 1, "; LLVM_flags(fma,fmuladd,contract,fast,reassoc)=0/", nl, " PASS")
end

# ---------------- U5: 帯・凍結照合・EVAL 保護・排他 ----------------
function u5()
    S = SEEDS
    bands = (S.cal_start:S.cal_end, S.dev_start:S.dev_end, S.eval_start:S.eval_end)
    @assert all(b -> length(b) == GATES.n_seeds, bands)
    @assert all(isdisjoint(bands[i], bands[j]) for i in 1:3 for j in i+1:3)
    @assert Set.(collect.(bands)) == Set.(collect.((73159901:73159932, 73159101:73159132, 73159201:73159232)))
    # 旧帯（AT1 73152xxx〜73154xxx、Step -1 73155xxx・73156xxx、r1.0 の破棄帯 73157xxx、r1.1 の 73158xxx）と設計探索の仮帯 400001..400500 と非重複
    @assert all(b -> all(s -> s ÷ 1000 == 73159, b), bands) && all(b -> isdisjoint(b, 73150000:73158999) && isdisjoint(b, 400001:400500), bands)
    @assert all(b -> !(S.calib_seed in b), bands) && all(s -> s == S.calib_seed || s in bands[1], S.sha_seeds)
    @assert in_dir(ROOT, ROOT) && in_dir(joinpath(ROOT, "sub"), ROOT) && !in_dir(ROOT * "_backup", ROOT)
    hits = String[]
    repo = dirname(dirname(ROOT))
    for (dir, _, files) in walkdir(joinpath(repo, "experiments")), f in files
        in_dir(dir, ROOT) && continue
        any(e -> endswith(f, e), (".jl", ".toml")) || continue
        occursin(r"73159(1|2|9)\d{2}", read(joinpath(dir, f), String)) && push!(hits, joinpath(dir, f))
    end
    for f in readdir(joinpath(repo, "discussion", "specs"); join = true)
        f == SPEC && continue
        endswith(f, ".md") && occursin(r"73159(1|2|9)\d{2}", read(f, String)) && push!(hits, f)
    end
    @assert isempty(hits) hits
    # r1.1 の凍結 TOML との機械比較: [energy]・[training]・[cpc]・[budget]・[gates]・[predictions.unit] と [task] の非期間長キーが厳密 0 差分、変更は期間長 5 キーだけ
    old = TOML.parsefile(OLD_TOML)
    for sec in ("energy", "training", "cpc", "budget", "gates")
        @assert isequal(old[sec], C.config[sec]) sec
    end
    @assert isequal(old["predictions"]["unit"], C.config["predictions"]["unit"])
    ot, nt = old["task"], C.config["task"]
    @assert Set(keys(ot)) == Set(keys(nt))
    period_keys = Set(["T", "t1b", "t1c", "t_p2a_end", "t_seen_end"])
    @assert Set(k for k in keys(nt) if !isequal(ot[k], nt[k])) == period_keys
    nsame = count(k -> isequal(ot[k], nt[k]), keys(nt))
    @assert all(k -> isequal(ot[k], nt[k]), ("n_cycles", "k_max", "t1a", "explore_end", "ucb_c", "p_obs", "p_emp", "p_hit", "cal_cc_num", "cal_den",
                                            "p2a_s_num", "p2a_cc_num", "p2a_den", "p2b_s_num", "p2b_cc_num", "p2b_den", "e_noisy_num", "e_noisy_den"))
    @assert isequal(old["seeds"]["calib_seed"], S.calib_seed) && old["meta"]["phenomenal_claim"] == C.config["meta"]["phenomenal_claim"] == "not_certified"
    # 旧凍結 freeze-at2-single-wallet.txt: ファイル自身の SHA-256 と 4 行の digest・パスが不変、4 ファイルの現在の digest と 4/4 一致
    @assert digest(OLD_FREEZE) == OLD_FREEZE_SHA
    oldlines = filter(!isempty, strip.(split(read(OLD_FREEZE, String), '\n')))
    @assert length(oldlines) == 4
    repo0 = dirname(dirname(ROOT))
    nold = 0
    for (line, (h, rel)) in zip(oldlines, OLD_FREEZE_LINES)
        m = match(r"^([a-f0-9]{64})\s+(.+)$", line)
        @assert m !== nothing && m[1] == h && m[2] == rel line
        @assert digest(joinpath(repo0, rel)) == h rel
        nold += 1
    end
    @assert nold == 4
    # EVAL 帯は走行関数で拒否（環境は生成しない: 試行なしの合成 Env で確かめる）
    @assert rejects(() -> C.run_group(C.Env(S.eval_start, 1, 1, 1, C.Trial[]), :AT2_L2))
    @assert rejects(() -> C.run_group(C.Env(S.eval_end, 1, 1, 1, C.Trial[]), :SPLIT_WALLET; rho = (20, 40, 40)))
    # 凍結の照合器
    manifest = join((digest(joinpath(ROOT, f)) * "  " * f for f in FILES), "\n")
    @assert rejects(() -> verify_manifest(manifest))
    manifest *= "\n" * digest(SPEC) * "  " * relpath(SPEC, ROOT)
    @assert verify_manifest(manifest) == 4
    @assert rejects(() -> verify_manifest(""))
    @assert rejects(() -> verify_manifest(repeat("0", 64) * manifest[65:end]))
    @assert rejects(() -> verify_manifest(manifest * "\n" * manifest))
    @assert rejects(() -> verify_manifest(manifest * "\n" * repeat("a", 64) * "  other.jl"))
    # EVAL の関門（一時ディレクトリ。本物の stamp には触れない）: dev_pass.stamp の 3 種拒否（なし・別凍結・EVAL 開始済み）
    fdig = repeat("ab", 32)
    mktempdir() do d
        @assert rejects(() -> eval_lock!(d, fdig))
        write(joinpath(d, DEV_STAMP), "DEV_PASS " * repeat("cd", 32) * "\n")
        @assert rejects(() -> eval_lock!(d, fdig))
        write(joinpath(d, DEV_STAMP), "DEV_PASS " * fdig * "\n")
        @assert eval_lock!(d, fdig) && isfile(joinpath(d, EVAL_STAMP))
        @assert rejects(() -> eval_lock!(d, fdig))
        @assert rejects(() -> dev_check(d))
    end
    mktempdir() do d
        @assert dev_check(d)
    end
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
    # dev / eval は凍結照合が先（凍結が無い・digest 不一致なら何も開かずに拒否）。一時パスでだけ試す
    nfz = mktempdir() do d
        bad = joinpath(d, "bad.txt")
        write(bad, join((repeat("0", 64) * "  " * x for x in FILES), "\n") * "\n" * repeat("0", 64) * "  " * relpath(SPEC, ROOT) * "\n")
        n = 0
        for f in (dev_mode, eval_mode)
            @assert rejects(() -> f(; freeze = joinpath(d, "missing.txt"))) && rejects(() -> f(; freeze = bad))
            n += 1
        end
        n
    end
    @assert C.EVAL_GUARD[]
    frozen = isfile(FREEZE) ? string(verify_freeze(), "/4") : "absent(dev/eval refused)"
    stamps = (isfile(joinpath(ROOT, DEV_STAMP)), isfile(joinpath(ROOT, EVAL_STAMP)))
    println("U5 bands(cal,dev,eval)=(", S.cal_start, "..", S.cal_end, ",", S.dev_start, "..", S.dev_end, ",", S.eval_start, "..", S.eval_end,
            ") exact sets, disjoint, 32 each, all in 73159xxx, disjoint from old 73150000..73158999 and probe 400001..400500; 73159(1|2|9)xx outside own dir/spec=0;",
            " r1.1 TOML machine diff: energy/training/cpc/budget/gates/predictions.unit 6/6 identical, task ", nsame, " keys identical, changed = ",
            join(sort(collect(period_keys)), ","), " only; old freeze-at2-single-wallet.txt sha256 pinned, ", nold, "/4 lines OK;",
            " eval band refused in run_group (no env generated); manifest checks 6/6; dev_pass.stamp refusals (missing, other freeze, eval started) 3/3, lock created (O_EXCL);",
            " race: threads ", nthr, "->1, tasks 8->1, processes ", nproc, "->1; freeze-first(dev,eval) refuse missing/bad ", nfz, "/2; freeze=", frozen,
            " stamps(dev_pass,eval_started)=", stamps, " PASS")
end

# ---------------- U6: Step 0 既知理想上界・CAL の ρ* 選定・参考集計 ----------------
function u6()
    n_online0 = ONLINE_CAL[]
    println("U6 online CAL calls before Step 0 = ", n_online0)
    @assert n_online0 == 0 "online CAL run before Step 0"
    envs = [C.make_env(s) for s in CAL_SEEDS]
    # ① 既知理想台本（既知 π_A・π_B・s_comm、既知全単射語彙、既知の真の較正値）
    kout, kbyrho = run_band(envs, nothing; rho = (0, 0, 0), grid = true, known = true)
    ρs = select_rho(kbyrho)
    ks = kout[:AT2_L2]
    ok0 = ncomplete(ks) >= GATES.step0_complete_min
    println("U6 Step 0 (known pi_A, pi_B, s_comm, bijective vocab, true calibration; CAL ", CAL_SEEDS[1], "..", CAL_SEEDS[end], "): AT2_L2 complete ",
            ncomplete(ks), "/32 net2 med ", median_(net2(ks)), " endE med ", median_([r.EB[end] for r in ks]))
    for (name, rs) in ((:AT2_L1, kout[:AT2_L1]), (Symbol("SPLIT(rho*_script=" * rhostr(ρs) * ")"), kbyrho[ρs]),
                       (:NO_COMM, kout[:NO_COMM]), (:ALWAYS_COMM, kout[:ALWAYS_COMM]))
        p = pairstats(ks, rs)
        okg = p.med > GATES.margin && p.wins >= GATES.wins_min
        println("  vs known ", rpad(name, 30), " complete ", ncomplete(rs), "/32 ", fmtp(p), " ok=", okg)
        ok0 &= okg
    end
    sps = kbyrho[ρs]
    dks = net2(ks) .- net2(sps)
    blk0 = sum(r -> r.split_blocks, sps)
    chg0 = sum(r -> r.split_changed, sps)
    tblk0 = sum(r -> r.split_think_blocks, sps)
    println("  known best SPLIT(rho*_script=", rhostr(ρs), "): ", split_line(sps), "; L2 - SPLIT nonzero seeds ", count(!=(0), dks), "/32")
    println("  Step 0 four points: (1) ok0=", ok0, " (2) blk0=", blk0, " >= 1 -> ", blk0 >= 1, " [split_think_blocks ", tblk0, "] (3) chg0=", chg0, " >= 1 -> ", chg0 >= 1,
            " (4) any(L2 - SPLIT != 0)=", any(!=(0), dks), " (L2 - SPLIT med ", median_(dks), ")")
    ntie = count(ρ -> all(==(0), net2(ks) .- net2(kbyrho[ρ])), C.RHO_GRID)
    println("  known SPLIT grid: points identical to AT2_L2 in phase-2 net on all 32 seeds = ", ntie, "/36; rho: complete/net2 med/blocks = ",
            join((rhostr(ρ) * ":" * string(ncomplete(kbyrho[ρ])) * "/" * string(median_(net2(kbyrho[ρ]))) * "/" * string(sum(r -> r.split_blocks, kbyrho[ρ]))
                  for ρ in C.RHO_GRID), " "))
    for (name, rs) in ((:AT2_L2, ks), (:AT2_L1, kout[:AT2_L1]), (Symbol("SPLIT" * rhostr(ρs)), sps), (:NO_COMM, kout[:NO_COMM]), (:ALWAYS_COMM, kout[:ALWAYS_COMM]))
        println("  known window B net ", rpad(name, 22), " ", win_line(rs))
    end
    km = Dict(g => [seed_metrics(envs[i], kout[g][i]) for i in eachindex(envs)] for g in (:AT2_L2, :AT2_L1))
    foreach(g -> print_rates("  known ", g, km[g]), (:AT2_L2, :AT2_L1))
    s2 = (EN.E_env_init, EN.E_init_A, EN.E_init_B, 0)
    ok_start = all(r -> r.start2[1:4] == s2 && r.frozen_ok, [reduce(vcat, values(kout)); reduce(vcat, values(kbyrho))])
    # Step 0 の 4 点を分離して判定し、1 点でも不成立なら即停止（オンライン CAL の前、仕様 §3 U6）
    @assert ok0 "Step 0 (1) failed: AT2_L2 complete / margins / wins"
    @assert blk0 >= 1 "Step 0 (2) failed: split_blocks == 0"
    @assert chg0 >= 1 "Step 0 (3) failed: split_changed == 0"
    @assert any(!=(0), dks) "Step 0 (4) failed: L2 - SPLIT(rho*_script) == 0 on all seeds"
    @assert ONLINE_CAL[] == 0 "online CAL run during Step 0"
    println("U6 Step 0 passed with online CAL calls = ", ONLINE_CAL[])
    # Step 0 通過後に CAL 帯の sha_seeds を別プロセスで照合（sha_seeds 全件の照合を確かめる）
    hcal = sha_check(filter(is_cal, SEEDS.sha_seeds))
    @assert sort(unique(SHA_DONE)) == sort(unique(SEEDS.sha_seeds)) (SHA_DONE, SEEDS.sha_seeds)
    println("U6 SHA256(parent==child) CAL sha_seeds ", join(filter(is_cal, SEEDS.sha_seeds), ","), " = ", join(hcal, ","), "; all sha_seeds checked ",
            length(unique(SHA_DONE)), "/", length(SEEDS.sha_seeds), " PASS")
    # ② オンライン学習版（共有キャッシュ）全 8 群 + SPLIT 36 点格子、ρ* を辞書順で選定。CAL 参考集計（判定に使わない）
    el = @elapsed (envs, caches) = prepare(CAL_SEEDS)
    el2 = @elapsed (out, byrho) = run_band(envs, caches; rho = (0, 0, 0), grid = true)
    ρ = select_rho(byrho)
    println("U6 online SPLIT grid (CAL, rho: complete/net2 med/mean/blocks): ",
            join((rhostr(r) * ":" * string(ncomplete(byrho[r])) * "/" * string(median_(net2(byrho[r]))) * "/" * string(round(mean_(net2(byrho[r])); digits = 1)) *
                  "/" * string(sum(x -> x.split_blocks, byrho[r])) for r in C.RHO_GRID), " "))
    println("U6 rho*(lexi: complete, median, mean, min rho)=", rhostr(ρ), " toml rho_star=", rhostr(Tuple(SPLIT.rho_star)), " | rho*_script=", rhostr(ρs),
            " toml rho_star_script=", rhostr(Tuple(SPLIT.rho_star_script)), " | caches ", round(el; digits = 1), "s, runs ", round(el2; digits = 1),
            "s (threads=", Threads.nthreads(), ")")
    ok_start &= all(r -> r.start2[1:4] == s2 && r.frozen_ok, [reduce(vcat, values(out)); reduce(vcat, values(byrho))])
    out[:SPLIT_WALLET] = byrho[ρ]
    pass, _ = gates("U6 CAL reference (not a gate, rho*=" * rhostr(ρ) * ")", envs, out, byrho)
    # 第 1 期の経過（参考）と介入の bits800 残存（U3 の帯での確認）
    L2 = out[:AT2_L2]
    sl = [count(t -> L2[i].succ[t] && L2[i].comm[t] > 0, T1B-99:T1B) / count(t -> L2[i].comm[t] > 0, T1B-99:T1B) for i in eachindex(L2)]
    cuw = count(i -> out[:NOISY_SPEAKER_CURIOSITY][i].jbest != envs[i].s_comm, eachindex(envs))
    fzp = [r.B.pall for r in out[:A_FROZEN_VOCAB]]
    alls = [reduce(vcat, values(kout)); reduce(vcat, values(kbyrho)); reduce(vcat, values(out)); reduce(vcat, values(byrho))]
    ndead = count(r -> !r.completeB, alls)
    @assert all(r -> r.frozen_death && (r.completeB || T1C < r.t_deathB <= T), alls)
    println("U6 CAL phase 1 (no purse): AT2_L2 COMM success t=", T1B - 99, "..", T1B, " mean ", round(mean_(sl); digits = 3), ", j_best == s_comm ",
            count(i -> L2[i].jbest == envs[i].s_comm, eachindex(L2)), "/32, calib p_comm(e=0,1) med (", round(median_([r.B.pe[1] for r in L2]); digits = 3), ",",
            round(median_([r.B.pe[2] for r in L2]); digits = 3), ") | CURIOSITY wrong j_best ", cuw, "/32 | A_FROZEN B.pall max ", round(maximum(fzp); digits = 3),
            " (< ", GATES.afrozen_pall_max, ": ", count(<(GATES.afrozen_pall_max), fzp), "/32) | phase-2 start purse identical & bits800 unchanged at window ends and B death (all ",
            length(alls), " runs, ", ndead, " dead) ", ok_start)
    println("U6 CAL reference B2..B6 all=", pass)
    # 判定（出力の後で）: ρ* の toml 一致 → 予測の鍵（Step 0 はオンライン CAL の前に判定済み）
    @assert ok_start "phase-2 start purse / bits800"
    @assert cuw >= GATES.noisy_cur_min * length(envs) "CURIOSITY wrong j_best rate"
    @assert ρs == Tuple(SPLIT.rho_star_script) "rho*_script=$ρs != toml $(SPLIT.rho_star_script)"
    @assert ρ == Tuple(SPLIT.rho_star) "rho*=$ρ != toml $(SPLIT.rho_star)"
    for k in ("dev", "eval")
        haskey(C.predictions, k) || error("predictions.$k missing")
        Set(keys(C.predictions[k])) == Set(PRED_KEYS) || error("predictions.$k keys mismatch")
    end
    println("U6 Step 0 PASS (incl. sub-wallet depletion >= 1 and L2 - SPLIT != 0), rho* confirmed, prediction keys complete PASS")
end

function unit()
    println("phenomenal_claim=", C.phenomenal_claim)
    t0 = time()
    for (name, f) in (("U1", u1), ("U2", u2), ("U3", u3), ("U4", u4), ("U5", u5), ("U6", u6))
        el = @elapsed f()
        println("  [", name, " ", round(el; digits = 1), "s]")
    end
    println("UNIT: PASS (", round(time() - t0; digits = 1), "s)")
    true
end

# ---------------- dev / eval（凍結後のみ） ----------------
function band(label, seeds, pkey; grid::Bool)
    el = @elapsed (envs, caches) = prepare(seeds)
    out, byrho = run_band(envs, caches; rho = Tuple(SPLIT.rho_star), grid = grid)
    println(label, " caches ", length(seeds), " seeds ", round(el; digits = 1), "s")
    pass, actual = gates(label, envs, out, byrho; grid = grid)
    println("  B1 = UNIT PASS (this run, same process)")
    check_predictions(actual, pkey)
    pass
end
function check_predictions(actual, pkey)
    np_ = 0
    for (key, pred) in sort(collect(C.predictions[pkey]); by = first)
        haskey(actual, key) || error("prediction key without actual: $key")
        v = actual[key]
        m = pred isa Vector ? (v isa Number && pred[1] <= v <= pred[2]) : isequal(v, pred)
        println("prediction ", key, " predicted=", pred, " actual=", v, " match=", m)
        np_ += 1
    end
    @assert np_ == length(PRED_KEYS)
    np_
end
function dev_mode(; freeze = FREEZE)
    @assert verify_freeze(freeze) == 4
    dev_check(ROOT)
    unit()
    @assert verify_freeze(freeze) == 4
    ok = band("DEV " * string(SEEDS.dev_start) * ".." * string(SEEDS.dev_end), seeds_of(SEEDS.dev_start, SEEDS.dev_end), "dev"; grid = true)
    @assert verify_freeze(freeze) == 4
    ok && write(joinpath(ROOT, DEV_STAMP), "DEV_PASS " * digest(freeze) * "\n")
    println(ok ? "VERDICT: AT2_DEV_PASS (B1..B6) dev_pass.stamp issued" : "VERDICT: AT2_DEV_FAIL (EVAL stays sealed)")
    ok
end
function eval_mode(; freeze = FREEZE)
    @assert verify_freeze(freeze) == 4
    fdig = digest(freeze)
    eval_check(ROOT, fdig)
    unit()
    @assert verify_freeze(freeze) == 4 && digest(freeze) == fdig
    eval_lock!(ROOT, fdig)
    C.EVAL_GUARD[] = false
    ok = band("EVAL " * string(SEEDS.eval_start) * ".." * string(SEEDS.eval_end), seeds_of(SEEDS.eval_start, SEEDS.eval_end), "eval"; grid = false)
    println(ok ? "VERDICT: AT2_EVAL_PASS (B1..B6)" : "VERDICT: AT2_EVAL_FAIL")
    ok
end
function main(args)
    args == ["--mode", "unit"] && return unit()
    for (flag, f) in (("dev", dev_mode), ("eval", eval_mode))
        if args == ["--mode", flag]
            ok = f()
            ok || exit(1)
            return ok
        end
    end
    error("usage: --mode unit | --mode dev | --mode eval")
end
if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    main(ARGS)
end
