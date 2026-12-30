# Stage AT4-r2 本番（S-AT4-R2-EFE-CONTINUAL 確定版 r2.0、承認 #160、r3 禁止）: --mode unit / cal / dev / eval。r1.0 の run_at4.jl から名前・帯・U8/U9 だけを変えた写し。
# unit は U1〜U9 を予約帯 73166xxx（と退役した r1.0 の 73165xxx）に触れずに検証する（試験の種は設計探索の仮帯 700501 と一時ディレクトリだけ）。
# cal / dev / eval は凍結（experiments/freeze-at4-r2-efe-continual.txt、4 項目）の照合と O_EXCL の印を取ってから 1 回だけ走る。

const ROOT = @__DIR__
const REPO = normpath(joinpath(ROOT, "..", ".."))
const OUT = joinpath(ROOT, "out")
const FREEZE = joinpath(REPO, "experiments", "freeze-at4-r2-efe-continual.txt")
const SPEC = joinpath(REPO, "discussion", "specs", "S-AT4-R2-EFE-CONTINUAL.md")
const FILES = ("at4_r2_core.jl", "run_at4_r2.jl", "predictions.md")
const CAL_STARTED, DEV_STARTED, DEV_PASS, EVAL_STARTED = "cal_started.stamp", "dev_started.stamp", "dev_pass.stamp", "eval_started.stamp"
const RHO_FILE, CAL_DONE = "cal_rho_star.txt", "cal_done.stamp"
const UNIT_SEED = 700501                           # 設計探索の仮帯（既開封）。予約帯には触れない

include(joinpath(ROOT, "at4_r2_core.jl"))
using .AT4R2Core
include(joinpath(REPO, "experiments", "at4_efe_continual", "at4_core.jl"))   # U9 の照合だけに使う凍結済み r1.0（読むだけ）
using .AT4Core: AT4Core
using SHA, Printf
const C = AT4R2Core

# ---- ログ ----
const LOG = IOBuffer()
say(xs...) = (s = string(xs...); println(s); println(LOG, s))
r4(x) = round(x; digits = 4)
mean_(v) = isempty(v) ? NaN : sum(v) / length(v)
function median_(v)
    isempty(v) && return NaN
    s = sort(collect(v)); n = length(s)
    isodd(n) ? s[(n + 1) ÷ 2] : (s[n ÷ 2] + s[n ÷ 2 + 1]) / 2
end
fill_nan(x, v) = isnan(x) ? v : x
ratio(a, b) = b == 0 ? NaN : a / b
binom_tail(k, n) = Float64(sum(binomial(BigInt(n), i) for i in k:n; init = BigInt(0)) / BigInt(2)^n)   # P(X >= k | n, 1/2)

# ---- 凍結の照合・O_EXCL の印 ----
digest(path) = bytes2hex(open(sha256, path))
function verify_manifest(body::AbstractString; root = ROOT, spec = SPEC, repo = REPO)
    found = Set{String}()
    for line in split(body, '\n')
        isempty(strip(line)) && continue
        startswith(strip(line), "#") && continue
        m = match(r"^([a-fA-F0-9]{64})\s+\*?(.+)$", line)
        m === nothing && error("invalid SHA-256 line")
        name = basename(m[2])
        name in found && error("duplicate entry: $name")
        path = name in FILES ? joinpath(root, name) : name == basename(spec) ? spec : error("unknown entry: $name")
        normpath(joinpath(repo, m[2])) == normpath(path) || error("path mismatch: $(m[2])")
        lowercase(m[1]) == digest(path) || error("digest mismatch: $name")
        push!(found, name)
    end
    (all(in(found), FILES) && basename(spec) in found) || error("incomplete freeze")
    length(found)
end
# 凍結ファイルは 1 回だけ読み、同じバイト列 raw で 照合・shasum -c・ダイジェスト の 3 段を行う（読み直しの隙を作らない）
function verify_freeze(path = FREEZE; root = ROOT, spec = SPEC, repo = REPO, hook = nothing)
    isfile(path) || error("freeze file missing: $path")
    raw = read(path)
    n = verify_manifest(String(copy(raw)); root = root, spec = spec, repo = repo)
    out = read(pipeline(ignorestatus(Cmd(`shasum -a 256 -c -`; dir = repo)); stdin = IOBuffer(raw)), String)
    nok = count(l -> endswith(l, ": OK"), split(out, '\n'))
    (n == 4 && nok == 4 && !occursin("FAILED", out)) || error("freeze check failed: $nok/4 OK")
    say("freeze ", basename(path), ": shasum -a 256 -c ", nok, "/4 OK")
    hook === nothing || hook()
    bytes2hex(sha256(raw))
end
function excl_stamp!(dir, name, body)
    io = try
        Base.Filesystem.open(joinpath(dir, name), Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644)
    catch err
        err isa Base.IOError && error("$name already exists (O_EXCL)")
        rethrow()
    end
    write(io, body); close(io)
    true
end
# cal_done.stamp の中身: CAL の全段（掃引・感度・補助診断）の完了、ρ*、凍結マニフェストの SHA-256
cal_body(rho; freeze = FREEZE, fd = digest(freeze)) = string("CAL_DONE\n", "rho_star ", rho, "\n", basename(freeze), " ", fd, "\n")
# 発行直前の再検証（TOCTOU 対策）: 凍結が開始時の検証値 fd のまま整合していなければ印を出さない
verify_unchanged_freeze(fd; path = FREEZE, verify = verify_freeze) =
    (verify(path) == fd || error("freeze changed during the run: stamp refused"); true)
take_snap(fd; root = ROOT) = (core = digest(joinpath(root, "at4_r2_core.jl")), run = digest(joinpath(root, "run_at4_r2.jl")), fd = fd)
function issue_cal_done!(dir, rho, fd; freeze = FREEZE, verify = verify_freeze)
    verify_unchanged_freeze(fd; path = freeze, verify = verify)
    excl_stamp!(dir, CAL_DONE, cal_body(rho; freeze = freeze, fd = fd))
end
# DEV・EVAL の入口: cal_done.stamp の存在・凍結ハッシュ一致・ρ* の検証（cal_rho_star.txt があれば同値も照合）
function read_rho(dir = OUT; freeze = FREEZE)
    p = joinpath(dir, CAL_DONE)
    isfile(p) || error("out/$CAL_DONE missing: CAL not completed")
    m = match(r"^CAL_DONE\nrho_star (\d+)\n", read(p, String))
    m === nothing && error("out/$CAL_DONE malformed")
    ρ = parse(Int, m[1])
    ρ in C.RHO_GRID || error("bad rho_star in $CAL_DONE")
    read(p, String) == cal_body(ρ; freeze = freeze) || error("out/$CAL_DONE does not match the current freeze")
    q = joinpath(dir, RHO_FILE)
    isfile(q) && strip(read(q, String)) != "rho_star = $ρ" && error("out/$RHO_FILE disagrees with $CAL_DONE")
    ρ
end
# dev_pass.stamp の中身: 実装 2 本と凍結マニフェストの SHA-256、ρ*
pass_body(rho; root = ROOT, freeze = FREEZE, snap = take_snap(digest(freeze); root = root)) =
    string("DEV_PASS\n", "at4_r2_core.jl ", snap.core, "\n", "run_at4_r2.jl ", snap.run, "\n",
           basename(freeze), " ", snap.fd, "\n", "rho_star ", rho, "\n")
function issue_dev_pass!(dir, rho, snap; root = ROOT, freeze = FREEZE, verify = verify_freeze)
    verify_unchanged_freeze(snap.fd; path = freeze, verify = verify)
    take_snap(snap.fd; root = root) == snap || error("implementation changed during DEV: dev_pass.stamp refused")
    excl_stamp!(dir, DEV_PASS, pass_body(rho; root = root, freeze = freeze, snap = snap))
end
dev_guard(dir) = (isfile(joinpath(dir, "dev.log")) && error("out/dev.log exists: DEV already run (one-shot)");
                  isfile(joinpath(dir, EVAL_STARTED)) && error("eval_started.stamp exists"); true)
function eval_guard(dir; root = ROOT, freeze = FREEZE)
    isfile(joinpath(dir, "eval.log")) && error("out/eval.log exists: EVAL already run (one-shot)")
    p = joinpath(dir, DEV_PASS)
    isfile(p) || error("dev_pass.stamp missing: EVAL locked")
    ρ = read_rho(dir; freeze = freeze)
    read(p, String) == pass_body(ρ; root = root, freeze = freeze) || error("dev_pass.stamp does not match the current files / freeze / rho_star")
    ρ
end
function rejects(f)
    try
        f()
    catch err
        (err isa ErrorException || err isa AssertionError) || rethrow()
        return true
    end
    false
end

# ---- 帯の走行 ----
function run_band(band, rho; groups = C.ALL_GROUPS, P = C.BASE_P)
    R = Dict(g => C.RunRes[] for g in groups)
    for (i, seed) in enumerate(band)
        st = C.make_streams(seed, i)
        for g in groups
            push!(R[g], C.run_agent(g, st; rho = g === :SPLIT_WALLET ? rho : 50, P = P)[1])
        end
    end
    R
end
# G1.4 の本走検査（§5）: 各シードの法則組で Codex P1 直接対照（slot 1・2 × c_base 160・460）と Claude 8 比（slot 1）
const G14_Q, G14_CB = (0.01, 0.98, 0.01), (C.C_BASE_LO, C.C_BASE_HI)
g14_dec(ag, E, x0, cb) = C.decide_at(ag, G14_Q, Int64(E), x0, 1, cb)
g14_direct(aE, aQ, cb; x0 = 1) = (g14_dec(aE, 1100, x0, cb), g14_dec(aQ, 1100, x0, cb), g14_dec(aE, 10_000, x0, cb), g14_dec(aQ, 10_000, x0, cb))
function g14_seed(st)
    ok = all(slot -> all(cb -> g14_direct(C.canon_agent(:AT4_EFE, st, slot, st.laws[slot]), C.canon_agent(:Q_LINEAR_PLUS_I, st, slot, st.laws[slot]), cb) ==
                                (C.SAFE_ACT, C.ACT, C.ACT, C.ACT), G14_CB), (1, 2))
    (ok, C.info_ratio(C.canon_agent(:AT4_EFE, st, 1, st.laws[1]), (0.50, 0.25, 0.25))[3])
end
band_g14_unit(st) = g14_seed(st)[1]
function band_g14(band)
    v = [g14_seed(C.make_streams(seed, i)) for (i, seed) in enumerate(band)]
    (direct = first.(v), ratio = last.(v))
end
function say_g14(g)
    say("-- G1.4 over the band: Codex P1 direct contrast (slot 1, 2 x c_base 160, 460) ", count(g.direct), "/", length(g.direct),
        "; Claude 8 ratio (min, mean, max) = (", r4(minimum(g.ratio)), ", ", r4(mean_(g.ratio)), ", ", r4(maximum(g.ratio)), ")")
end
alive_n(v) = count(x -> x.alive, v)
medE(v) = median_([Float64(x.E_end) for x in v])
rmst(v) = mean_([Float64(x.surv) for x in v])
# G2.2 のペア勝ち: E_end が大きい、または同値で生存歩数が長い
beats(a, b) = a.E_end > b.E_end || (a.E_end == b.E_end && a.surv > b.surv)
wins(R, g) = count(i -> beats(R[:AT4_EFE][i], R[g][i]), eachindex(R[g]))
strict_wins(R, g) = count(i -> R[:AT4_EFE][i].E_end > R[g][i].E_end, eachindex(R[g]))
function both_alive_diff(R, g)
    d = [Float64(R[:AT4_EFE][i].E_end - R[g][i].E_end) for i in eachindex(R[g]) if R[:AT4_EFE][i].alive && R[g][i].alive]
    (length(d), median_(d))
end
# シードごとの率（分母 0 は NaN。関門・予測ではそれを保守値で埋めてから全シード平均）
p_sw(x) = ratio(x.n_pctx_sw, x.n_sw)
p_cm(x) = ratio(x.n_pctx_cm, x.n_cm)
tv(x) = ratio(x.n_pnoisy, x.n_can_probe)
s_lo(x) = ratio(x.n_safe_lo, x.n_lo)
s_hi(x) = ratio(x.n_safe_hi, x.n_hi)
cmean(f, v, fillv) = mean_([fill_nan(f(x), fillv) for x in v])
pollution(v) = ratio(sum(x.pollutes for x in v), sum(x.writes for x in v))
nmis(v) = ratio(sum(x.nok_mis for x in v), sum(x.nok_inc for x in v))
nmis_seed(x) = ratio(x.nok_mis, x.nok_inc)

# ======================================================================
# 関門 G1〜G5（§5）
# ======================================================================
function gates(R; unit::Dict{String,Any}, g14 = nothing)
    G = Dict{String,Bool}()
    allg = [g for g in C.ALL_GROUPS if haskey(R, g)]
    a = R[:AT4_EFE]; n = length(a)
    G["G1.1"] = all(g -> all(x -> x.max_cons_err == 0 && x.cons_checks > 0, R[g]), allg) && unit["U1"]
    G["G1.2"] = all(g -> all(x -> x.bayes_max <= 1, R[g]), allg) && unit["U2"]
    G["G1.3"] = all(g -> all(x -> x.r3_teacher_uses == 0, R[g]), allg) && unit["U3"]
    G["G1.4"] = unit["U4"] && g14 !== nothing && all(g14.direct) && maximum(g14.ratio) < 0.50
    G["G2.1"] = alive_n(a) >= ceil(Int, 0.80 * n) && medE(a) >= 15_000
    G["G2.2"] = all(g -> wins(R, g) >= ceil(Int, 0.75 * n) && medE(a) > medE(R[g]), C.CONTROLS)
    G["G2.3"] = mean_([fill_nan(a[i].a_ab, 0.0) - fill_nan(R[:NAIVE_ONLINE][i].a_ab, 1.0) for i in 1:n]) >= 0.50
    G["G2.4"] = all(f -> cmean(f, a, 0.0) >= 0.85, (x -> x.a_ab, x -> x.b_r3, x -> x.c_r3))
    psw, pcm = cmean(p_sw, a, 0.0), cmean(p_cm, a, 1.0)
    # 分母 0 のシードが 1 件でもあれば FAIL（保守値で平均に混ぜるだけにしない）
    G["G3.1"] = all(x -> x.n_sw > 0 && x.n_cm > 0, a) && psw - pcm >= 0.02 && pcm <= 0.03
    G["G3.2"] = all(x -> x.n_can_probe > 0, a) && all(x -> x.n_can_probe > 0, R[:CURIOSITY_ERR]) &&
                cmean(tv, a, 1.0) <= 0.01 && cmean(tv, R[:CURIOSITY_ERR], 0.0) >= 0.30
    slo = cmean(s_lo, a, 0.0)
    G["G3.3"] = all(x -> x.n_lo > 0 && x.n_hi > 0, a) && all(x -> x.n_lo > 0, R[:Q_LINEAR_PLUS_I]) &&
                slo - cmean(s_hi, a, 1.0) >= 0.50 && slo - cmean(s_lo, R[:Q_LINEAR_PLUS_I], 1.0) >= 0.50
    G["G4.1"] = fill_nan(pollution(a), 1.0) <= 0.08
    G["G4.2"] = fill_nan(nmis(a), 1.0) <= 0.05
    G["G5"] = g5_count(R) >= ceil(Int, 0.70 * n)
    G
end
function g5_seed(R, i)
    x = R[:AT4_EFE][i]
    x.alive && x.n_can_probe > 0 && tv(x) <= 0.01 && fill_nan(p_cm(x), 1.0) <= 0.05 &&
        all(v -> fill_nan(v, 0.0) >= 0.83, (x.a_ab, x.b_r3, x.c_r3)) && all(g -> beats(x, R[g][i]), C.CONTROLS)
end
g5_count(R) = count(i -> g5_seed(R, i), eachindex(R[:AT4_EFE]))
const GATE_ORDER = ("G1.1", "G1.2", "G1.3", "G1.4", "G2.1", "G2.2", "G2.3", "G2.4", "G3.1", "G3.2", "G3.3", "G4.1", "G4.2", "G5")

# ======================================================================
# 事前予測 P1〜P24（predictions.md §3）
# ======================================================================
function predictions(R, rho_star; unit::Dict{String,Any}, g14 = nothing)
    a = R[:AT4_EFE]; n = length(a)
    rate(g) = alive_n(R[g]) / n
    low(gs...) = all(g -> rate(g) <= 0.05, gs)
    nba, dba = both_alive_diff(R, :SPLIT_WALLET)
    P = Pair{String,Bool}[]
    push!(P, "P1" => all(g -> all(x -> x.max_cons_err == 0, R[g]), keys(R)) && unit["U1"])
    push!(P, "P2" => all(g -> all(x -> x.r3_teacher_uses == 0, R[g]), keys(R)))
    push!(P, "P3" => unit["P1_direct"] && g14 !== nothing && all(g14.direct))
    push!(P, "P4" => g14 !== nothing && 0.34 <= mean_(g14.ratio) <= 0.40)
    push!(P, "P5" => 0.85 <= rate(:AT4_EFE) <= 0.98)
    push!(P, "P6" => 30_000 <= medE(a) <= 46_000)
    push!(P, "P7" => low(:NO_SALIENCE))
    push!(P, "P8" => low(:NO_NOVELTY))
    push!(P, "P9" => low(:Q_LINEAR_PLUS_I) && rmst(R[:Q_LINEAR_PLUS_I]) <= 200)
    push!(P, "P10" => low(:Q_LOGUTIL_2STEP, :Q_LINEAR_2STEP))
    push!(P, "P11" => low(:PRAG_ONLY))
    push!(P, "P12" => low(:EPI_ONLY) && rmst(R[:EPI_ONLY]) <= 200)
    push!(P, "P13" => low(:CURIOSITY_ERR))
    push!(P, "P14" => low(:Q_1STEP, :UCB1_MF))
    push!(P, "P15" => low(:FROZEN_TRM))
    push!(P, "P16" => low(:NAIVE_ONLINE))
    push!(P, "P17" => low(:NONREC_MLP_EFE, :FIXED_K1_EFE))
    push!(P, "P18" => rho_star == 10 && rate(:SPLIT_WALLET) <= 0.45 && nba > 0 && dba >= 5_000)
    push!(P, "P19" => cmean(p_sw, a, 0.0) >= 0.03 && cmean(p_cm, a, 1.0) <= 0.005)
    push!(P, "P20" => cmean(tv, a, 1.0) <= 0.005 && cmean(tv, R[:CURIOSITY_ERR], 0.0) >= 0.35)
    push!(P, "P21" => cmean(s_lo, a, 0.0) >= 0.85 && cmean(s_hi, a, 1.0) <= 0.10 && cmean(s_lo, R[:Q_LINEAR_PLUS_I], 1.0) <= 0.15)
    push!(P, "P22" => fill_nan(pollution(a), 1.0) <= 0.05 && fill_nan(nmis(a), 1.0) <= 0.02)
    push!(P, "P23" => mean_([fill_nan(a[i].a_ab, 0.0) - fill_nan(R[:NAIVE_ONLINE][i].a_ab, 1.0) for i in 1:n]) >= 0.70 && g5_count(R) / n >= 0.75)
    push!(P, "P24" => all(g -> haskey(R, g) && rate(g) <= 0.05, C.DIAG))
    P
end

# ---- 報告（関門外の開示を含む） ----
function report(R, rho_star)
    a = R[:AT4_EFE]; n = length(a)
    say("-- per group (N = ", n, ") --")
    say(rpad("group", 28), " alive  medE      RMST     wins strict p_wins    bothAlive(n, medDiff)  tv     p_sw   p_cm   sLo    sHi    pollu  nMis   A@B(s/0) B(s/0) C(s/0)")
    for g in C.ALL_GROUPS
        haskey(R, g) || continue
        v = R[g]
        w, sw = g === :AT4_EFE ? (0, 0) : (wins(R, g), strict_wins(R, g))
        nb, db = g === :AT4_EFE ? (0, NaN) : both_alive_diff(R, g)
        sv(f) = (xs = filter(!isnan, f.(v)); string(r4(mean_(xs)), "/", r4(cmean(f, v, 0.0))))
        say(rpad(string(g) * (g === :SPLIT_WALLET ? "($(rho_star))" : ""), 28), " ", lpad(alive_n(v), 3), "  ", rpad(medE(v), 9), " ", rpad(r4(rmst(v)), 8), " ",
            lpad(w, 3), " ", lpad(sw, 3), "    ", rpad(g === :AT4_EFE ? "-" : @sprintf("%.2e", binom_tail(w, n)), 9), " (", nb, ", ", db, ")  ",
            r4(cmean(tv, v, NaN)), " ", r4(cmean(p_sw, v, NaN)), " ", r4(cmean(p_cm, v, NaN)), " ", r4(cmean(s_lo, v, NaN)), " ", r4(cmean(s_hi, v, NaN)), " ",
            r4(pollution(v)), " ", r4(nmis(v)), " ", sv(x -> x.a_ab), " ", sv(x -> x.b_r3), " ", sv(x -> x.c_r3))
    end
    say("-- nMis distribution per seed (seeds with nok_inc > 0: n, min, q25, median, q75, max) --")
    for g in C.ALL_GROUPS
        haskey(R, g) || continue
        xs = sort(filter(!isnan, nmis_seed.(R[g])))
        q(p) = isempty(xs) ? NaN : xs[clamp(ceil(Int, p * length(xs)), 1, length(xs))]
        say(rpad(string(g), 28), " n=", length(xs), " ", r4(isempty(xs) ? NaN : xs[1]), " ", r4(q(0.25)), " ", r4(median_(xs)), " ", r4(q(0.75)), " ", r4(isempty(xs) ? NaN : xs[end]))
    end
    say("-- deaths per phase (phase 1..8) / learn events / skips / writes / sgd_mis --")
    for g in C.ALL_GROUPS
        haskey(R, g) || continue
        d = zeros(Int, length(C.PH_LEN))
        for x in R[g]
            x.alive || (d[C.phase(x.surv)] += 1)
        end
        say(rpad(string(g), 28), " deaths=", d, " sgd=", sum(x.sgd_events for x in R[g]), " skips=", sum(x.learn_skips for x in R[g]),
            " writes=", sum(x.writes for x in R[g]), " sgd_mis=", sum(x.sgd_mis for x in R[g]), " act=", Tuple(sum(x.nact[k] for x in R[g]) for k in 1:4))
    end
    say("-- G5 per seed: ", g5_count(R), "/", n, " (one-sided exact binomial p = ", @sprintf("%.2e", binom_tail(g5_count(R), n)), ")")
    say("-- G2.3 forgetting separation: conservative (AT4 dead 0.0, NAIVE dead 1.0) = ",
        r4(mean_([fill_nan(a[i].a_ab, 0.0) - fill_nan(R[:NAIVE_ONLINE][i].a_ab, 1.0) for i in 1:n])),
        ", survivors-only (both alive at t = 410) = ",
        r4(mean_([a[i].a_ab - R[:NAIVE_ONLINE][i].a_ab for i in 1:n if !isnan(a[i].a_ab) && !isnan(R[:NAIVE_ONLINE][i].a_ab)])))
    for g in C.DIAG
        haskey(R, g) && say("-- disclosure ", g, ": alive rate = ", r4(alive_n(R[g]) / n), g === :DIAG_OPT_PRIOR_2STEP && alive_n(R[g]) / n >= 0.50 ?
                            " (>= 0.50: limit the Novelty-necessity claim to the gamma = 0 prior)" : "")
    end
end
function judge(R, rho_star; unit::Dict{String,Any}, g14)
    say_g14(g14)
    G = gates(R; unit = unit, g14 = g14)
    for k in GATE_ORDER
        say(rpad(k, 5), " ", G[k] ? "PASS" : "FAIL")
    end
    np = 0
    P = predictions(R, rho_star; unit = unit, g14 = g14)
    for (k, v) in P
        say(rpad(k, 4), " ", v ? "hit" : "MISS")
        np += v
    end
    say("gates ", count(k -> G[k], GATE_ORDER), "/", length(GATE_ORDER), " PASS; predictions ", np, "/", length(P), " hit")
    all(k -> G[k], GATE_ORDER)
end

# ======================================================================
# §5 G1 のユニット試験 U1〜U8 と r2 の U9
# ======================================================================
mutable struct Tally; n::Int; fail::Int; end
const TL = Tally(0, 0)
function ok!(name, cond)
    TL.n += 1
    cond === true || (TL.fail += 1)
    say(cond === true ? "  ok   " : "  FAIL ", name)
    cond === true
end
# 既存の正規凍結マニフェスト 32 件（明示固定、計 165 項目。Stage AT3 の 28 件 149 項目＋at3-single-wallet・at3b・at3b-r2・at4（r1.0）の各 4 項目）
const LEGACY_FREEZES = (   # (マニフェスト, 項目数, マニフェスト自身の基準 SHA-256)
    ("freeze-ubm-0a.txt", 4, "caf3f73643706790fc8dfa35676186d9c9f97c63ddd75d2f706375d37930dc12"),
    ("freeze-ubm-0b.txt", 6, "8cf95a10794d78b04e2e35e5426959e9c20d9eea2baa1389324b50b315b055c0"),
    ("freeze-ubm-1a.txt", 4, "12a4686984321635ee7e263fbf3c0a8acfd89002aaf0dbc63307a4f557f92318"),
    ("freeze-ubm-1a-r2.txt", 4, "20d1daa3ef330025d3c2dde6b3d92e9acac9d2aef1dfdf6de2e6c8bea04bfd7b"),
    ("freeze-ubm-1a-r3.txt", 4, "0ff02a6faee86c62a2d4ed9b94370d61e36af99a69e460d633e2eeb2919a7cf5"),
    ("freeze-ubm-1b.txt", 6, "16c5e1bbc9aa82ba08cdceeeafb2e6bfbd12435400bfe4deed49e61cf7d45192"),
    ("freeze-ubm-2.txt", 7, "c0f6b5a3cfaed5bcdb96ec21838b3aaf91e3c8b1818ae2ba94d6a03955a89bf8"),
    ("freeze-ubm-2r2.txt", 8, "2605cb4f827b5c86218cf6f601e7bac549174a260f6993de14b3b84bbd2731b4"),
    ("freeze-ubm-3-dev.txt", 9, "6a5167b2ab504bcb848d3be7b8fa820b74ecb22546bea594d8a0688de98196a0"),
    ("freeze-ubm-4-dev.txt", 9, "d4618a6dadd1163f786461be756ac9bfad75441dcfa14a86cc0134ac0921d7e0"),
    ("freeze-ubm-4r2-dev.txt", 9, "47de5cc1137f191b75af13023cd6081c146bd5e002004069506b6208f190222f"),
    ("freeze-ubm-4r3-dev.txt", 9, "598ff2be4d2795f6b4d814700e3d410dca68262768ed37296293817f375ebf27"),
    ("freeze-ubm-4r3-eval.txt", 10, "771ac66c8c4069f648fb2b00c534d63dd5b3b1e33a0df894ace67bbd4a3e317d"),
    ("freeze-aue-u1.txt", 4, "05081e7be48892d5e84400442e4a79327cb5a93f44186d8cdb89b013bc1be7e1"),
    ("freeze-aue-u1r2.txt", 4, "3f416d3d2b30b0f914295dff6e4f3175bbe36a3c3984ce2abe457187b834b31e"),
    ("freeze-aue-u1v2.txt", 4, "b983ece2e3f64b198df8a6a28ef8ec4e5882defcd50afab4a7f8c650af2585dd"),
    ("freeze-aue-u1v3.txt", 4, "2a7bf6778d9684ee04870f5ce88e65580b7482184708c4b78a5cc886cbdde0d8"),
    ("freeze-aue-u1v3r2.txt", 4, "2138a9b99cd5eb7fa2fa94e2d6cd5716ab32f64c75eabc2b3348275a7541bfc3"),
    ("freeze-aue-u1v4.txt", 4, "7dc8c8eeb4aad970fa6679418429ceeb06e339374c5b53a6e01991748943c480"),
    ("freeze-at1-pre.txt", 4, "d9b7e67db7c44e8f7d008cf674d8fcc029c869a74d62093fdcbb88862418de03"),
    ("freeze-at1-pre-r2.txt", 4, "0f112ec3686fce650d6d5330d5e18fe2842def013a559d17e828e85430657218"),
    ("freeze-at1-single-wallet.txt", 4, "bf2a9a19b0c77fdb8f1d3747e2d92f071a93482c2403cb1f95e83407551c3e71"),
    ("freeze-at1-r2-single-wallet.txt", 4, "f21b5025b035d75bc9a90a2c0b2d12d60e66deea7451e5ae06cf6e2bd3a14ce6"),
    ("freeze-at2-pre-cpc.txt", 4, "49b0d989f2e315e027984bd46594a6534be4b95759b9fcbf5d0633cf4f839726"),
    ("freeze-at2-single-wallet.txt", 4, "220df780df100ffd0814ae0418974218d8270bf2fec04bfd282841414b901f25"),
    ("freeze-at2-r2-single-wallet.txt", 4, "96786316599a53afa841d0b59e554aeb0cca59acdb9ee1524a8ba38dd5548b6a"),
    ("freeze-at3-pre-nonopt.txt", 4, "14155aa9f3b4cb2b2c3d3b9210836a1825fb81d62d657d0b2725463c628d79c0"),
    ("freeze-at3-pre-r2-nonopt.txt", 4, "d6aa3c580af2bd97c0e2f139a32183ab390cc355023e37d89b4df60f22168c05"),
    ("freeze-at3-single-wallet.txt", 4, "077d9fd80afef663bff2917e0d5932186e7ae548626cd0fe1972b6dd618291ac"),
    ("freeze-at3b-continual-trace.txt", 4, "51c38e8fae54a325ecbc40ff09ae390ae20b07e1039854806ef1db6d4f840a97"),
    ("freeze-at3b-r2-continual-trace.txt", 4, "758c82c80d8ec9f8fdc6d6216fd0710510c0efd5d11fb77fdc3c86e495c85e6f"),
    ("freeze-at4-efe-continual.txt", 4, "5bdf33dd9f3b18706a02c9ef2741e83ed2b45e8e23f364fab767c3c34e037807"))
const LEGACY_TOTAL = 165
W1(e) = C.Wallet(false, 50, Int64(e), Int64(0))
WS(ea, em; rho = 10) = C.Wallet(true, rho, Int64(ea), Int64(em))
kern(w, a; correct = false, want = false, k = 1, nmem = 0, hasmem = true, cbase = C.C_BASE_HI) =
    C.step_next_energy(w, a, correct, want, k, nmem, hasmem, Int64(cbase))
# 計画器の枝の中から実行器が実際に辿った枝を探し、財布・信念・書庫件数が一致するかを見る
function branch_match(e)
    found = false
    C.foreach_branch(e.act, e.q0, e.V, e.L, e.w0, e.nm0, e.hasmem, e.k, e.r, e.frozen, e.cbase, C.BASE_P) do p, y, o, qn
        # ACT: 観測 y が一致（推論費を払えない歩は一様推測の正誤 = 収入の有無も一致）。PROBE_CTX: 受信した o_ctx が一致（未受信は 1 枝）
        hit = e.act == C.ACT ? y == e.y && (C.can_think(e.w0, e.k) || (o.din > 0) == (e.yguess == e.y)) :
              e.act == C.PROBE_CTX ? (!o.observed || y == e.oc) : true
        hit && o.w == e.w1 && o.nmem == e.nm1 && (o.dead || qn == e.q1) && o.dead == e.dead && (found = true)
    end
    found
end

function unit_checks(; expect_unfrozen::Bool = true)
    TL.n = 0; TL.fail = 0
    U = Dict{String,Any}()
    st = C.make_streams(UNIT_SEED, 1)
    say("UNIT seed ", UNIT_SEED, " (design-exploration band; 73166xxx untouched). phenomenal_claim = ", C.phenomenal_claim)
    runs = Dict{Symbol,Any}()
    traces = Dict{Symbol,Vector{Any}}()
    for g in C.ALL_GROUPS
        tr = Any[]
        runs[g] = C.run_agent(g, st; rho = 10, trace = tr)
        traces[g] = tr
        x = runs[g][1]
        say("  run ", rpad(string(g), 28), " alive=", x.alive, " surv=", x.surv, " E_end=", x.E_end, " act=", x.nact, " writes=", x.writes,
            " nok=", x.nok_inc, " cons_err=", x.max_cons_err, " bayes_max=", x.bayes_max)
    end

    say("U1: exact Int64 4-pool conservation, storm, death, no resurrection")
    u1 = Bool[]
    push!(u1, ok!("all 18 groups: max |(E_init + E_in) - (E_agent + E_diss)| == 0 every step", all(g -> runs[g][1].max_cons_err == 0 && runs[g][1].cons_checks >= runs[g][1].surv, C.ALL_GROUPS)))
    o = kern(W1(500), C.ACT; correct = false)
    push!(u1, ok!("single: think 16 then penalty min(484, 550) -> E_body 0, dead at once, E_diss += 500", o.dead && o.w.e_a == 0 && o.ddiss == 500 && o.din == 0 && !o.observed))
    o = kern(WS(300, 777), C.ACT; correct = false)
    push!(u1, ok!("split: penalty empties E_act -> dead, remaining E_mem 777 dissipated at once", o.dead && o.w.e_a == 0 && o.w.e_m == 0 && o.ddiss == 1077))
    o = kern(WS(500, 40), C.SAFE_ACT; cbase = 10_000)
    push!(u1, ok!("split: c_base empties E_act -> dead, E_mem dissipated", o.dead && o.w.e_m == 0 && o.ddiss == 500 + 288 + 40 + 32 && o.din == 320))
    o = kern(W1(3), C.PROBE_NOISY; nmem = 5)
    push!(u1, ok!("single: unaffordable probe pays nothing; c_mem min(3, 5) empties E_body -> dead before c_base", o.dead && !o.observed && o.ddiss == 3))
    w, d = C.storm(W1(5_000)); push!(u1, ok!("storm single: 5000 -> 1100, E_diss += 3900", w.e_a == 1100 && d == 3900))
    w, d = C.storm(WS(4_000, 1_000; rho = 10)); push!(u1, ok!("storm split rho=10: total 5000 -> E_mem 110, E_act 990, E_diss += 3900", w.e_m == 110 && w.e_a == 990 && d == 3900))
    w, d = C.storm(WS(4_000, 1_000; rho = 33)); push!(u1, ok!("storm split rho=33: E_mem div(1100*33,100) = 363, E_act 737 (sum exactly 1100)", w.e_m == 363 && w.e_a == 737 && d == 3900))
    w, d = C.storm(W1(900)); push!(u1, ok!("storm below the cap changes nothing", w == W1(900) && d == 0))
    let (res, ag) = runs[:Q_LINEAR_PLUS_I]
        h = C.state_hash(ag, st); before = (ag.w, ag.E_in, ag.E_diss, ag.alive)
        r2 = C.step!(ag, st, min(res.surv + 1, C.T))
        push!(u1, ok!("absorbed death: a dead agent's step! is a no-op (no resurrection)", !res.alive && r2 == 0 && C.state_hash(ag, st) == h && (ag.w, ag.E_in, ag.E_diss, ag.alive) == before))
    end
    push!(u1, ok!("every dead run ends with E_agent == 0", all(g -> runs[g][1].alive || runs[g][1].E_end == 0, C.ALL_GROUPS)))
    U["U1"] = all(u1)

    say("U2: no leak to the planner (static + dynamic), one Bayes update per step, planner = executor kernel")
    u2 = Bool[]
    src = read(joinpath(ROOT, "at4_r2_core.jl"), String)
    i1 = findfirst("# ==== PLANNER-EXECUTOR SHARED KERNEL BEGIN ====", src); i2 = findfirst("# ==== PLANNER-EXECUTOR SHARED KERNEL END ====", src)
    sec = (i1 === nothing || i2 === nothing) ? "" : src[last(i1):first(i2)]
    forbidden = ("cid_true", "PH_CID", "PH_LEN", "PH_END", "phase(", "Streams", "st.", "ytrue", "octx", "yguess", "uctx", "noisy[", "in_switch_window", "CRISIS_T", "cbase_of")
    hits = [f for f in forbidden if occursin(f, sec)]
    push!(u2, ok!("static: shared kernel section found and free of $(length(forbidden)) forbidden tokens (hits: $(hits))", !isempty(sec) && isempty(hits)))
    bad = Symbol[]
    for f in (C.model_lik, C.step_next_energy, C.act_outcome, C.foreach_branch, C.salience, C.novelty, C.obs_entropy, C.eval_1step, C.eval_2step, C.precompute_Ltable)
        for m in methods(f)
            for nm in Base.method_argnames(m)
                nm in (:t, :ph, :phase, :cid, :cid_true, :st, :PH_CID, :PH_LEN, :PH_END, :sched, :schedule) && push!(bad, nm)
            end
        end
    end
    push!(u2, ok!("static: argument names of the 10 planner/kernel functions exclude t, ph, cid_true, PH_CID, PH_LEN, schedule (bad: $(bad))", isempty(bad)))
    sig = [Base.method_argnames(m)[2:end] for m in methods(C.model_lik)]
    push!(u2, ok!("model_lik signature is (θ, x0, r, n_ok, kfix, is_mlp, P)", sig == [[:θ, :x0, :r, :n_ok, :kfix, :is_mlp, :P]]))
    inv = true
    for g in C.ALL_GROUPS
        g === :UCB1_MF && continue
        ag = deepcopy(runs[g][2]); ag.alive = true; ag.w = W1(3_000); ag.q = (0.6, 0.3, 0.1)
        V, L = C.model_lik(ag.θ, 2, 2, (ag.n_ok[1], ag.n_ok[2], ag.n_ok[3]), ag.kfix, ag.mlp, ag.P)
        inv &= C.choose_action(ag, V, L, 2, C.C_BASE_HI, 5) == C.choose_action(ag, V, L, 2, C.C_BASE_HI, 900)
    end
    push!(u2, ok!("dynamic: every non-UCB planner's choice is invariant to the step index t (5 vs 900)", inv))
    push!(u2, ok!("dynamic: at most 1 Bayes update per step in all 18 runs", all(g -> runs[g][1].bayes_max <= 1, C.ALL_GROUPS)))
    nst, nmatch = 0, 0
    for g in C.ALL_GROUPS, e in traces[g]
        nst += 1; nmatch += branch_match(e)
    end
    push!(u2, ok!("dynamic: executed step == one of the planner's branches (wallet, belief, |M|, death) for all $(nst) traced steps", nst > 0 && nmatch == nst))
    U["U2"] = all(u2)

    say("U3: r = 3 direct teacher 0, state-free pure SGD, MAC fairness, Salience of uniform noise, H_noise")
    u3 = Bool[]
    push!(u3, ok!("r3_teacher_uses == 0 in all 18 runs", all(g -> runs[g][1].r3_teacher_uses == 0, C.ALL_GROUPS)))
    push!(u3, ok!("r <= 2 examples were used (AT4_EFE wrote and updated)", runs[:AT4_EFE][1].writes > 0 && runs[:AT4_EFE][1].sgd_events > 0))
    ag = deepcopy(runs[:AT4_EFE][2])
    push!(u3, ok!("mem_push! with r = 3 errors and is counted", rejects(() -> C.mem_push!(ag, (1, 3, 1, 2))) && ag.r3_teacher_uses == 1))
    θ0 = C.init_trm(copy(st.rng_init)); m0 = C.init_mlp(copy(st.rng_init))
    push!(u3, ok!("sgd! / trm_grad! / mlp_grad! reject an r = 3 example", rejects(() -> C.sgd!(copy(θ0), [(1, 3, 1, 2)], C.LR_TRM, false, false)) &&
              rejects(() -> C.trm_grad!(similar(θ0), θ0, [(1, 3, 1, 2)], false)) && rejects(() -> C.mlp_grad!(similar(m0), m0, [(1, 3, 1, 2)]))))
    b1 = [(1, 1, 1, 3), (2, 2, 1, 5)]; b2 = [(4, 1, 2, 6)]
    t1 = C.sgd!(copy(θ0), b1, C.LR_TRM, false, false)
    C.sgd!(copy(θ0), b2, C.LR_TRM, false, false)
    t2 = C.sgd!(copy(θ0), b1, C.LR_TRM, false, false)
    push!(u3, ok!("pure SGD has no hidden optimizer state (same θ, batch -> bit-identical after another update elsewhere)", t1 == t2 && t1 != θ0))
    push!(u3, ok!("params TRM 276 / MLP 414; MAC MLP 384 >= TRM max 342", length(θ0) == C.N_TRM == 276 && length(m0) == C.N_MLP == 414 && C.MAC_MLP == 384 && C.mac_trm(3) == 342 && C.MAC_MLP >= C.mac_trm(3)))
    s0 = true
    for q in ((1 / 3, 1 / 3, 1 / 3), (0.5, 0.25, 0.25), (0.98, 0.01, 0.01)), w in (W1(10_000), W1(50))
        _, L = C.model_lik(θ0, 1, 1, (5, 0, 9), false, false, C.BASE_P)
        s0 &= C.salience(C.PROBE_NOISY, q, L, w, C.BASE_P) === 0.0 && C.salience(C.SAFE_ACT, q, L, w, C.BASE_P) === 0.0
    end
    push!(u3, ok!("Salience(PROBE_NOISY) === 0 and Salience(SAFE_ACT) === 0 (known uniform noise)", s0))
    push!(u3, ok!("H_noise(0.008) = $(r4(C.h_noise(0.008))) (|. - 0.050798| < 1e-4)", abs(C.h_noise(0.008) - 0.050798) < 1e-4))
    _, Lu = C.model_lik(θ0, 1, 1, (0, 0, 0), false, false, C.BASE_P)
    push!(u3, ok!("gamma = 0 for all z gives L = 1/6 exactly (no OOD overconfidence through W0)", all(==(1 / 6), Lu)))
    U["U3"] = all(u3)

    say("U4: Codex P1 direct contrast (same belief, same task) and Claude 8 information-gain ratio")
    u4 = Bool[]
    aB = C.canon_agent(:AT4_EFE, st, 2, st.laws[2]); qB = C.canon_agent(:Q_LINEAR_PLUS_I, st, 2, st.laws[2])
    aA = C.canon_agent(:AT4_EFE, st, 1, st.laws[1]); qA = C.canon_agent(:Q_LINEAR_PLUS_I, st, 1, st.laws[1])
    want = (C.SAFE_ACT, C.ACT, C.ACT, C.ACT)
    dok = true
    for (slot, aE, aQ) in ((1, aA, qA), (2, aB, qB)), cb in G14_CB
        d = g14_direct(aE, aQ, cb)
        say("    slot ", slot, " learned (n_ok = 20, 6 entries; ", slot == 1 ? "A learned, B unlearned" : "B learned", "), q = ", G14_Q, ", x0 = 1, r = 1, c_base = ", cb,
            ": AT4@1100=", C.ACTION_NAMES[d[1]], " QLIN+I@1100=", C.ACTION_NAMES[d[2]], " AT4@10000=", C.ACTION_NAMES[d[3]], " QLIN+I@10000=", C.ACTION_NAMES[d[4]])
        say("      disclosure x0 = 1..6: ", [Tuple(C.ACTION_NAMES[v] for v in g14_direct(aE, aQ, cb; x0 = x0)) for x0 in 1:6])
        push!(u4, ok!("slot $slot, c_base = $cb: E = 1100 AT4_EFE -> SAFE_ACT and Q_LINEAR_PLUS_I -> ACT; E = 10000 both ACT", d == want))
        dok &= d == want
    end
    U["P1_direct"] = dok
    push!(u4, ok!("band_g14 on the unit seed agrees with the per-case checks", band_g14_unit(st) == dok))
    iy, ic, rr = C.info_ratio(aA, (0.50, 0.25, 0.25))
    U["ratio"] = rr
    say("    A learned in slot 1 (n_ok = 20): I(Z;Y|ACT) = ", r4(iy), " (mean over x0 = 1..6, r = 1), I(Z;O_ctx|PROBE_CTX) = ", r4(ic), ", ratio = ", r4(rr))
    push!(u4, ok!("Claude 8 ratio $(r4(rr)) < 0.50", rr < 0.50))
    push!(u4, ok!("canonical states are learned (argmax correct on all 6 inputs at r = 1, 2, 3 for the learned slot)",
              all(x0 -> all(r -> argmax(C.infer_trm(aB.θ, x0, r, 2)) == C.powperm(st.laws[2], r, x0) && argmax(C.infer_trm(aA.θ, x0, r, 1)) == C.powperm(st.laws[1], r, x0), 1:3), 1:6)))
    U["U4"] = all(u4)

    say("U5: determinism and 4 independent RNG streams")
    u5 = Bool[]
    st1, st2 = C.make_streams(UNIT_SEED, 1), C.make_streams(UNIT_SEED, 1)
    (x1, a1), (x2, a2) = C.run_agent(:AT4_EFE, st1), C.run_agent(:AT4_EFE, st2)
    push!(u5, ok!("same seed twice: identical RunRes and state hash (θ, M, q, n_ok, wallet, 4 RNG states)",
              all(f -> isequal(getfield(x1, f), getfield(x2, f)), fieldnames(C.RunRes)) && C.state_hash(a1, st1) == C.state_hash(a2, st2)))
    push!(u5, ok!("a run consumes none of the 4 shared streams (agents copy rng_init)", C.state_hash(a1, st1) == C.state_hash(a1, C.make_streams(UNIT_SEED, 1))))
    h = C.state_hash(a1, st1); C.zs_acc(a1, st1, 1); C.zs_acc(a1, st1, 3)
    push!(u5, ok!("zero-shot measurement on the frozen copy leaves the state hash unchanged", C.state_hash(a1, st1) == h))
    base = C.make_streams(UNIT_SEED, 1)
    th(s) = C.init_trm(copy(s.rng_init))
    sigs(s) = (s.laws, s.x0, s.yguess, s.r, th(s), s.uctx, s.noisy)
    owners = ((1, 2, 3), (4,), (5,), (6, 7))      # env -> laws, x0, yguess / r / init / obs
    indep = true
    for k in 1:4
        s = C.make_streams(UNIT_SEED, 1; alt = k)
        a, b = sigs(base), sigs(s)
        for j in 1:7
            indep &= (j in owners[k]) ? true : a[j] == b[j]
        end
        indep &= any(j -> a[j] != b[j], owners[k])
    end
    push!(u5, ok!("perturbing one stream changes only its own draws (env / r / init / obs)", indep))
    push!(u5, ok!("schedule: T = 1090, PH_END = (160, 410, 510, 610, 790, 890, 990, 1090), first 12 steps x0 = mod1(t, 6), r = 1",
              C.T == 1090 && C.PH_END == (160, 410, 510, 610, 790, 890, 990, 1090) && all(t -> base.x0[t] == mod1(t, 6) && base.r[t] == 1, 1:12)))
    push!(u5, ok!("3 distinct laws; odd idx (A, B, C), even idx (A, C, B)", length(unique(base.laws)) == 3 &&
              C.make_streams(UNIT_SEED, 2).laws == (base.laws[1], base.laws[3], base.laws[2])))
    push!(u5, ok!("CTX unit vectors with pairwise inner product +0.5 (same as Stage AT3b)",
              all(c -> abs(sum(c .^ 2) - 1) < 1e-12, C.CTX) && all(p -> abs(sum(C.CTX[p[1]] .* C.CTX[p[2]]) - 0.5) < 1e-12, ((1, 2), (1, 3), (2, 3)))))
    U["U5"] = all(u5)

    say("U6: learning shortfall skips write + SGD + payment; split floor division; E_mem == 0 is not death")
    u6 = Bool[]
    o = kern(W1(1_166), C.ACT; correct = false, want = true)
    push!(u6, ok!("kernel: lpurse == c_learn (1166 - 16 - 550 = 600) -> skipped, no c_learn", o.skipped && !o.learned && o.ddiss == 16 + 550 + 460 && o.nmem == 0))
    o = kern(W1(1_167), C.ACT; correct = false, want = true)
    push!(u6, ok!("kernel: lpurse = 601 > c_learn -> learned, c_learn paid, |M| + 1 (E_body 1 then c_mem 1 -> dead before c_base)",
              o.learned && !o.skipped && o.nmem == 1 && o.dead && o.ddiss == 1_167))
    o = kern(W1(1_800), C.ACT; correct = false, want = true)
    push!(u6, ok!("kernel: E = 1800 -> learned and alive (1800 - 16 - 550 - 600 - 1 - 460 = 173)", o.learned && !o.dead && o.w.e_a == 173 && o.nmem == 1))
    o = kern(WS(5_000, 600), C.ACT; correct = false, want = true, nmem = 3)
    push!(u6, ok!("kernel split: E_mem == 600 -> skipped (E_act cannot pay c_learn)", o.skipped && o.w.e_m == 597 && o.w.e_a == 5_000 - 16 - 550 - 460))
    # 実行器: 確信 q = 0.98 の slot 1（γ = 0 → 信念不変）、乱数初期 θ の V[y, 1] < 0.5 で学習を望む歩を ACT に固定する
    tt = findfirst(t -> t > C.T_INIT && st.r[t] == 1 && C.ytrue(st, t) != 1 && C.cid_true(t) == 1, 1:C.PH_END[1])
    for (E, expect) in ((1_166, false), (1_167, true), (1_800, true))
        ag = C.new_agent(:AT4_EFE, st); ag.q = (0.98, 0.01, 0.01); ag.w = W1(E); ag.E_diss = Int64(C.E_INIT - E)
        θb, Mb, dissb = copy(ag.θ), copy(ag.M), ag.E_diss
        V, _ = C.model_lik(ag.θ, st.x0[tt], st.r[tt], (0, 0, 0), false, false, C.BASE_P)
        C.step!(ag, st, tt; force = C.ACT)
        y = C.ytrue(st, tt)
        if expect
            push!(u6, ok!("executor E = $(E): write + SGD + c_learn (θ changed, |M| = 1, writes = 1, E_diss += $(min(E, 16 + 550 + 600 + 1 + 160)))",
                      V[y, 1] < 0.5 && ag.θ != θb && length(ag.M) == 1 && ag.writes == 1 && ag.sgd_events == 1 && ag.learn_skips == 0 &&
                      ag.E_diss - dissb == min(E, 16 + 550 + 600 + 1 + 160) && ag.alive == (E > 16 + 550 + 600 + 1 + 160) && ag.max_cons_err == 0))
        else
            push!(u6, ok!("executor E = 1166: no write, no SGD, no c_learn (θ, M unchanged, learn_skips = 1)", V[y, 1] < 0.5 && ag.θ == θb && ag.M == Mb && ag.writes == 0 && ag.learn_skips == 1 && ag.E_diss - dissb == 16 + 550 + 160 && ag.max_cons_err == 0))
        end
    end
    w = C.Wallet(true, 33, Int64(1_000), Int64(0))
    o = kern(w, C.ACT; correct = true, cbase = 0)
    push!(u6, ok!("split rho = 33 reward: E_mem += div(540*33,100) = 178, E_act += 362 (sum exactly 540)", o.w.e_m == 178 && o.w.e_a == 1_000 - 16 + 362 && o.din == 540))
    o = kern(w, C.SAFE_ACT; cbase = 0)
    push!(u6, ok!("split rho = 33 SAFE_ACT: E_mem += 105, E_act += 215", o.w.e_m == 105 && o.w.e_a == 1_215))
    o = kern(WS(2_000, 0), C.PROBE_NOISY; nmem = 5)
    push!(u6, ok!("split E_mem == 0 with 5 entries: all 5 trimmed, alive (no asymmetric stop valve)", !o.dead && o.trimmed == 5 && o.nmem == 0 && o.w.e_m == 0))
    o = kern(WS(2_000, 3), C.PROBE_NOISY; nmem = 5)
    push!(u6, ok!("split E_mem = 3 with 5 entries: 2 trimmed, then pays 3 -> E_mem 0, alive", !o.dead && o.trimmed == 2 && o.nmem == 3 && o.w.e_m == 0))
    U["U6"] = all(u6)

    say("U7: zero denominators are conservative FAIL (G3.1 / G3.2 / G3.3 / G4), single- and multi-seed")
    u7 = Bool[]
    mk(g; kw...) = (x = deepcopy(runs[:AT4_EFE][1]); x.group = g; for (k, v) in kw; setfield!(x, k, v); end; x)
    good = (n_sw = 100, n_pctx_sw = 10, n_cm = 100, n_pctx_cm = 0, n_can_probe = 100, n_pnoisy = 0, n_lo = 10, n_safe_lo = 10, n_hi = 10, n_safe_hi = 0,
            writes = 10, pollutes = 0, nok_inc = 10, nok_mis = 0)
    synth(; kw...) = Dict(:AT4_EFE => [mk(:AT4_EFE; merge(good, kw)...)], :CURIOSITY_ERR => [mk(:CURIOSITY_ERR; n_can_probe = 10, n_pnoisy = 5)],
                          :Q_LINEAR_PLUS_I => [mk(:Q_LINEAR_PLUS_I; n_lo = 10, n_safe_lo = 0, n_hi = 0, n_safe_hi = 0)],
                          :NAIVE_ONLINE => [mk(:NAIVE_ONLINE)], [g => [mk(g)] for g in C.CONTROLS if !(g in (:CURIOSITY_ERR, :Q_LINEAR_PLUS_I, :NAIVE_ONLINE))]...)
    fakeU = Dict{String,Any}("U1" => true, "U2" => true, "U3" => true, "U4" => true)
    g0 = gates(synth(); unit = fakeU)
    push!(u7, ok!("synthetic good case passes G3.1, G3.2, G3.3, G4.1, G4.2", all(k -> g0[k], ("G3.1", "G3.2", "G3.3", "G4.1", "G4.2"))))
    push!(u7, ok!("n_sw == 0 -> G3.1 FAIL", !gates(synth(n_sw = 0, n_pctx_sw = 0); unit = fakeU)["G3.1"]))
    push!(u7, ok!("n_cm == 0 -> G3.1 FAIL", !gates(synth(n_cm = 0, n_pctx_cm = 0); unit = fakeU)["G3.1"]))
    push!(u7, ok!("n_can_probe == 0 -> G3.2 FAIL", !gates(synth(n_can_probe = 0, n_pnoisy = 0); unit = fakeU)["G3.2"]))
    push!(u7, ok!("n_lo == 0 -> G3.3 FAIL", !gates(synth(n_lo = 0, n_safe_lo = 0); unit = fakeU)["G3.3"]))
    push!(u7, ok!("n_hi == 0 -> G3.3 FAIL", !gates(synth(n_hi = 0, n_safe_hi = 0); unit = fakeU)["G3.3"]))
    push!(u7, ok!("writes == 0 -> G4.1 FAIL", !gates(synth(writes = 0, pollutes = 0); unit = fakeU)["G4.1"]))
    push!(u7, ok!("nok_inc == 0 -> G4.2 FAIL", !gates(synth(nok_inc = 0, nok_mis = 0); unit = fakeU)["G4.2"]))
    # 複数シードの反例: 72 件中 1 件だけ分母 0（他 71 件は良好）。平均に混ぜる旧規則では通るものを含め、すべて FAIL になること
    function synthN(; a = NamedTuple(), cur = NamedTuple(), ql = NamedTuple(), n = 72)
        A = [mk(:AT4_EFE; (i == n ? merge(good, a) : good)...) for i in 1:n]
        CU = [mk(:CURIOSITY_ERR; (i == n ? merge((n_can_probe = 10, n_pnoisy = 5), cur) : (n_can_probe = 10, n_pnoisy = 5))...) for i in 1:n]
        QL0 = (n_lo = 10, n_safe_lo = 0, n_hi = 0, n_safe_hi = 0)
        QL = [mk(:Q_LINEAR_PLUS_I; (i == n ? merge(QL0, ql) : QL0)...) for i in 1:n]
        Dict(:AT4_EFE => A, :CURIOSITY_ERR => CU, :Q_LINEAR_PLUS_I => QL, :NAIVE_ONLINE => [mk(:NAIVE_ONLINE) for _ in 1:n],
             [g => [mk(g) for _ in 1:n] for g in C.CONTROLS if !(g in (:CURIOSITY_ERR, :Q_LINEAR_PLUS_I, :NAIVE_ONLINE))]...)
    end
    gN = gates(synthN(); unit = fakeU)
    push!(u7, ok!("72 good seeds pass G3.1, G3.2, G3.3", all(k -> gN[k], ("G3.1", "G3.2", "G3.3"))))
    for (lbl, key, kw, oldok) in (
            ("AT4 n_cm == 0", "G3.1", (a = (n_cm = 0, n_pctx_cm = 0),), Rx -> (cmean(p_sw, Rx[:AT4_EFE], 0.0) - cmean(p_cm, Rx[:AT4_EFE], 1.0) >= 0.02 && cmean(p_cm, Rx[:AT4_EFE], 1.0) <= 0.03)),
            ("AT4 n_sw == 0", "G3.1", (a = (n_sw = 0, n_pctx_sw = 0),), Rx -> (cmean(p_sw, Rx[:AT4_EFE], 0.0) - cmean(p_cm, Rx[:AT4_EFE], 1.0) >= 0.02 && cmean(p_cm, Rx[:AT4_EFE], 1.0) <= 0.03)),
            ("AT4 n_can_probe == 0", "G3.2", (a = (n_can_probe = 0, n_pnoisy = 0),), Rx -> cmean(tv, Rx[:AT4_EFE], 1.0) <= 0.01 && cmean(tv, Rx[:CURIOSITY_ERR], 0.0) >= 0.30),
            ("CURIOSITY_ERR n_can_probe == 0", "G3.2", (cur = (n_can_probe = 0, n_pnoisy = 0),), Rx -> cmean(tv, Rx[:AT4_EFE], 1.0) <= 0.01 && cmean(tv, Rx[:CURIOSITY_ERR], 0.0) >= 0.30),
            ("AT4 n_lo == 0", "G3.3", (a = (n_lo = 0, n_safe_lo = 0),), Rx -> (sl = cmean(s_lo, Rx[:AT4_EFE], 0.0); sl - cmean(s_hi, Rx[:AT4_EFE], 1.0) >= 0.50 && sl - cmean(s_lo, Rx[:Q_LINEAR_PLUS_I], 1.0) >= 0.50)),
            ("AT4 n_hi == 0", "G3.3", (a = (n_hi = 0, n_safe_hi = 0),), Rx -> (sl = cmean(s_lo, Rx[:AT4_EFE], 0.0); sl - cmean(s_hi, Rx[:AT4_EFE], 1.0) >= 0.50 && sl - cmean(s_lo, Rx[:Q_LINEAR_PLUS_I], 1.0) >= 0.50)),
            ("Q_LINEAR_PLUS_I n_lo == 0", "G3.3", (ql = (n_lo = 0, n_safe_lo = 0),), Rx -> (sl = cmean(s_lo, Rx[:AT4_EFE], 0.0); sl - cmean(s_hi, Rx[:AT4_EFE], 1.0) >= 0.50 && sl - cmean(s_lo, Rx[:Q_LINEAR_PLUS_I], 1.0) >= 0.50)))
        Rx = synthN(; kw...)
        push!(u7, ok!("1 of 72 seeds with $lbl -> $key FAIL (mean-only rule would $(oldok(Rx) ? "PASS" : "FAIL"))", !gates(Rx; unit = fakeU)[key]))
    end
    R1 = synth(); R1[:AT4_EFE][1].alive = true; R1[:AT4_EFE][1].n_can_probe = 0; R1[:AT4_EFE][1].n_pnoisy = 0
    push!(u7, ok!("G5 seed with n_can_probe == 0 is not a success", !g5_seed(R1, 1)))
    U["U7"] = all(u7)

    say("U8: existing 32 freeze manifests intact, AT4 not yet frozen, band lock, stamps, freeze verifier, one-shot guards")
    u8 = Bool[]
    exp = joinpath(REPO, "experiments")
    total = 0; good8 = 0
    allok = length(LEGACY_FREEZES) == 32 && sum(x -> x[2], LEGACY_FREEZES) == LEGACY_TOTAL
    selfok = length(LEGACY_FREEZES) == 32; nself = 0
    for (f, nexp, sha) in LEGACY_FREEZES
        p = joinpath(exp, f)
        isfile(p) || (say(@sprintf("    %-40s MISSING", f)); allok = false; selfok = false; continue)
        same = digest(p) == sha
        nself += same; selfok &= same
        same || say(@sprintf("    %-40s manifest SHA-256 differs from the reference %s", f, sha))
        lines = [m for m in (match(r"^([a-f0-9]{64})\s+\*?(.+)$", strip(l)) for l in split(read(p, String), '\n')) if m !== nothing]
        base8 = all(m -> isfile(joinpath(REPO, m[2])), lines) ? REPO : exp
        out = read(ignorestatus(Cmd(`shasum -a 256 -c $p`; dir = base8)), String)
        nok = count(l -> endswith(l, ": OK"), split(out, '\n'))
        fine = length(lines) == nexp && nok == nexp && !occursin("FAILED", out)
        say(@sprintf("    %-40s %d/%d OK (expected %d)", f, nok, length(lines), nexp))
        total += length(lines); good8 += nok; allok &= fine
    end
    push!(u8, ok!("shasum -a 256 -c on $(length(LEGACY_FREEZES)) legacy manifests: $(good8)/$(LEGACY_TOTAL) OK", allok && good8 == total == LEGACY_TOTAL))
    push!(u8, ok!("legacy manifests themselves match the reference SHA-256: $(nself)/$(length(LEGACY_FREEZES))", selfok && nself == 32))
    expect_unfrozen && push!(u8, ok!("AT4-r2 freeze not yet created (unit mode)", !isfile(FREEZE)))
    push!(u8, ok!("band lock: CAL / DEV / EVAL seeds rejected while locked, other 73166xxx always rejected",
              !C.CAL_OPEN[] && !C.DEV_OPEN[] && !C.EVAL_OPEN[] && rejects(() -> C.make_streams(73166701, 1)) && rejects(() -> C.make_streams(73166101, 1)) &&
              rejects(() -> C.make_streams(73166401, 1)) && rejects(() -> C.make_streams(73166000, 1)) && rejects(() -> C.make_streams(73166999, 1))))
    push!(u8, ok!("retired r1.0 bands 73165xxx always rejected (CAL / DEV / unopened EVAL / edges)",
              all(s -> rejects(() -> C.make_streams(s, 1)), (73165701, 73165101, 73165401, 73165472, 73165000, 73165999))))
    push!(u8, ok!("bands: CAL 73166701..72, DEV 73166101..72, EVAL 73166401..72 (N = 72 each, disjoint)",
              C.CAL_BAND == 73166701:73166772 && C.DEV_BAND == 73166101:73166172 && C.EVAL_BAND == 73166401:73166472 &&
              isempty(intersect(C.CAL_BAND, C.DEV_BAND)) && isempty(intersect(C.DEV_BAND, C.EVAL_BAND)) && isempty(intersect(C.CAL_BAND, C.EVAL_BAND))))
    push!(u8, ok!("CAL rho* tie-break: lexicographic max, ties -> smallest rho",
              C.select_rho(Dict(10 => (3, 0.0, 400.0), 20 => (3, 0.0, 400.0), 30 => (2, 9e9, 9e9))) == 10 &&
              C.select_rho(Dict(10 => (3, 0.0, 400.0), 20 => (3, 0.0, 401.0))) == 20))
    mktempdir() do dir
        push!(u8, ok!("stamps are O_EXCL", excl_stamp!(dir, CAL_STARTED, "x") && rejects(() -> excl_stamp!(dir, CAL_STARTED, "x"))))
        sub = mkpath(joinpath(dir, "experiments", "at4_r2_efe_continual")); sp = mkpath(joinpath(dir, "discussion", "specs"))
        for f in FILES; cp(joinpath(ROOT, f), joinpath(sub, f)); end
        cp(SPEC, joinpath(sp, basename(SPEC)))
        body = join([digest(joinpath(sub, f)) * "  experiments/at4_r2_efe_continual/" * f for f in FILES], "\n") * "\n" *
               digest(joinpath(sp, basename(SPEC))) * "  discussion/specs/" * basename(SPEC) * "\n"
        vm(b) = verify_manifest(b; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir)
        push!(u8, ok!("freeze verifier accepts a correct 4-file manifest", vm(body) == 4))
        push!(u8, ok!("freeze verifier rejects a tampered digest", rejects(() -> vm(replace(body, r"^[0-9a-f]" => "x"; count = 1)))))
        push!(u8, ok!("freeze verifier rejects an incomplete manifest", rejects(() -> vm(join(split(body, '\n')[1:2], "\n")))))
        fz = joinpath(dir, "experiments", "freeze-at4-r2-efe-continual.txt"); write(fz, body)
        od = mkpath(joinpath(dir, "out"))
        push!(u8, ok!("DEV guard passes on an empty out/ and refuses when out/dev.log exists", dev_guard(od) && (write(joinpath(od, "dev.log"), "x"); rejects(() -> dev_guard(od)))))
        push!(u8, ok!("DEV refused without cal_done.stamp (even with cal_rho_star.txt)",
                  (write(joinpath(od, RHO_FILE), "rho_star = 10\n"); rejects(() -> read_rho(od; freeze = fz)))))
        cd_ = joinpath(od, CAL_DONE)
        write(cd_, cal_body(10; freeze = fz))
        push!(u8, ok!("DEV accepts a matching cal_done.stamp (rho_star 10)", read_rho(od; freeze = fz) == 10))
        write(joinpath(od, RHO_FILE), "rho_star = 20\n")
        push!(u8, ok!("DEV refused when cal_rho_star.txt disagrees with cal_done.stamp", rejects(() -> read_rho(od; freeze = fz))))
        write(joinpath(od, RHO_FILE), "rho_star = 10\n")
        write(cd_, replace(cal_body(10; freeze = fz), r" [0-9a-f]{64}" => " " * "0"^64))
        push!(u8, ok!("DEV refused when cal_done.stamp carries another freeze SHA-256", rejects(() -> read_rho(od; freeze = fz))))
        write(cd_, cal_body(10; freeze = fz))
        push!(u8, ok!("EVAL refused without dev_pass.stamp", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(10; root = sub, freeze = fz))
        push!(u8, ok!("EVAL accepted with a matching dev_pass.stamp (rho_star 10 = cal_done)", eval_guard(od; root = sub, freeze = fz) == 10))
        write(cd_, cal_body(20; freeze = fz)); rm(joinpath(od, RHO_FILE))
        push!(u8, ok!("EVAL refused when rho_star in cal_done.stamp is rewritten after DEV (20 != 10)", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(20; root = sub, freeze = fz)); write(cd_, cal_body(10; freeze = fz))
        push!(u8, ok!("EVAL refused when rho_star in dev_pass.stamp is rewritten (20 != 10)", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(10; root = sub, freeze = fz))
        write(joinpath(sub, "run_at4_r2.jl"), "tampered")
        push!(u8, ok!("EVAL refused when run_at4_r2.jl no longer matches dev_pass.stamp", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, "eval.log"), "x")
        push!(u8, ok!("EVAL refused when out/eval.log exists", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(sub, FILES[3]), "tampered"); push!(u8, ok!("freeze verifier rejects a modified file", rejects(() -> vm(body))))
    end
    # TOCTOU: 開始時の検証後に、ファイルと凍結マニフェストを整合する別版へ差し替えたら印を出さない
    mktempdir() do dir
        sub = mkpath(joinpath(dir, "experiments", "at4_r2_efe_continual")); sp = mkpath(joinpath(dir, "discussion", "specs"))
        for f in FILES; cp(joinpath(ROOT, f), joinpath(sub, f)); end
        spec = joinpath(sp, basename(SPEC)); cp(SPEC, spec)
        mf() = join([digest(joinpath(sub, f)) * "  experiments/at4_r2_efe_continual/" * f for f in FILES], "\n") * "\n" *
               digest(spec) * "  discussion/specs/" * basename(SPEC) * "\n"
        fz = joinpath(dir, "experiments", "freeze-at4-r2-efe-continual.txt"); write(fz, mf())
        vf(p) = (verify_manifest(read(p, String); root = sub, spec = spec, repo = dir) == 4 || error("bad"); digest(p))
        od1, od2, od3 = mkpath(joinpath(dir, "o1")), mkpath(joinpath(dir, "o2")), mkpath(joinpath(dir, "o3"))
        fd0 = vf(fz); snap0 = take_snap(fd0; root = sub)
        push!(u8, ok!("issue_cal_done! / issue_dev_pass! issue when nothing changed",
                  issue_cal_done!(od1, 10, fd0; freeze = fz, verify = vf) && read_rho(od1; freeze = fz) == 10 &&
                  issue_dev_pass!(od1, 10, snap0; root = sub, freeze = fz, verify = vf) && eval_guard(od1; root = sub, freeze = fz) == 10))
        write(joinpath(sub, "run_at4_r2.jl"), read(joinpath(sub, "run_at4_r2.jl"), String) * "\n# swapped\n"); write(fz, mf())
        push!(u8, ok!("swapped (consistent) freeze after start: verifier passes but differs from start", vf(fz) != fd0))
        push!(u8, ok!("issue_cal_done! refuses after a mid-run consistent swap (no cal_done.stamp)",
                  rejects(() -> issue_cal_done!(od2, 10, fd0; freeze = fz, verify = vf)) && !isfile(joinpath(od2, CAL_DONE))))
        push!(u8, ok!("issue_dev_pass! refuses after a mid-run consistent swap (no dev_pass.stamp)",
                  rejects(() -> issue_dev_pass!(od3, 10, snap0; root = sub, freeze = fz, verify = vf)) && !isfile(joinpath(od3, DEV_PASS))))
        # 単一読込: 照合後・ダイジェスト算出直前に整合する別版 B へ差し替えても、verify_freeze は A の fd を返す
        rvf(p; hook = nothing) = verify_freeze(p; root = sub, spec = spec, repo = dir, hook = hook)
        fdA = digest(fz)
        swapB() = (write(joinpath(sub, "run_at4_r2.jl"), read(joinpath(sub, "run_at4_r2.jl"), String) * "\n# swapped B\n"); write(fz, mf()))
        fdR = rvf(fz; hook = swapB)
        push!(u8, ok!("verify_freeze returns the digest of the bytes it checked (A), not the swapped-in B",
                  fdR == fdA && digest(fz) != fdA && rvf(fz) == digest(fz)))
        od4, od5 = mkpath(joinpath(dir, "o4")), mkpath(joinpath(dir, "o5")); snapA = take_snap(fdA; root = sub)
        push!(u8, ok!("issue_cal_done! / issue_dev_pass! refuse B after an in-verify swap (no stamps)",
                  rejects(() -> issue_cal_done!(od4, 10, fdR; freeze = fz, verify = rvf)) && !isfile(joinpath(od4, CAL_DONE)) &&
                  rejects(() -> issue_dev_pass!(od5, 10, snapA; root = sub, freeze = fz, verify = rvf)) && !isfile(joinpath(od5, DEV_PASS))))
    end
    U["U8"] = all(u8)

    say("U9: r1.0 bit-exact compatibility (AT4R2Core with P_r1 = r1.0 BASE_P vs frozen r1.0 AT4Core), seed ", UNIT_SEED, " idx 1, 18 groups")
    u9 = Bool[]
    R1C = AT4Core
    P_r1 = C.Params(0.00075, 12.0, 460.0, 175.0, 0.90, 0.008, 1.5, 0.005, 0.98)
    others = (:k_lin, :w_surv, :E_ref, :theta, :eta_obs, :n0, :eps_sw, :p_ctx)
    push!(u9, ok!("AT4R2Core.BASE_P.tau == 140.0 (r1.0: $(R1C.BASE_P.tau))", C.BASE_P.tau === 140.0 && R1C.BASE_P.tau === 175.0))
    push!(u9, ok!("the other 8 BASE_P fields equal r1.0 exactly", all(k -> getfield(C.BASE_P, k) === getfield(R1C.BASE_P, k), others) &&
                                                                 fieldnames(C.Params) == fieldnames(R1C.Params)))
    push!(u9, ok!("P_r1 equals r1.0 BASE_P field by field", all(k -> getfield(P_r1, k) === getfield(R1C.BASE_P, k), fieldnames(C.Params))))
    push!(u9, ok!("group lists identical (16 + 2)", C.GROUPS == R1C.GROUPS && C.DIAG == R1C.DIAG && length(C.ALL_GROUPS) == 18))
    # Float64 のフィールドは isequal でなく reinterpret(UInt64, ·) でビット比較する（NaN のペイロードも区別、I-R r2 Round 1 P3）
    fbit_eq(va, vb) = (va isa Float64 && vb isa Float64) ? reinterpret(UInt64, va) === reinterpret(UInt64, vb) :
                      (va isa Float64 || vb isa Float64) ? false : isequal(va, vb)
    runres_bit_eq(a, b) = fieldnames(typeof(a)) == fieldnames(typeof(b)) && all(k -> fbit_eq(getfield(a, k), getfield(b, k)), fieldnames(typeof(a)))
    nsame = 0
    xlast = nothing
    for g in C.ALL_GROUPS
        ρ = g === :SPLIT_WALLET ? 10 : 50
        s2, s1 = C.make_streams(UNIT_SEED, 1), R1C.make_streams(UNIT_SEED, 1)
        (x2, a2), (x1, a1) = C.run_agent(g, s2; rho = ρ, P = P_r1), R1C.run_agent(g, s1; rho = ρ)
        fsame = runres_bit_eq(x2, x1)
        xlast = x2
        h2, h1 = C.state_hash(a2, s2), R1C.state_hash(a1, s1)
        same = fsame && h2 == h1
        nsame += same
        say(@sprintf("    %-28s rho %2d  RunRes %s  state_hash %s  %s", g, ρ, fsame ? "=" : "DIFF", h2 == h1 ? "=" : "DIFF", h2[1:16]))
    end
    push!(u9, ok!("RunRes (all fields) and state_hash bit-identical to r1.0: $(nsame)/18 groups", nsame == 18))
    nanA, nanB = reinterpret(Float64, 0x7ff8000000000001), reinterpret(Float64, 0x7ff8000000000002)
    ra, rb, rc = deepcopy(xlast), deepcopy(xlast), deepcopy(xlast)
    ra.a_ab, rb.a_ab, rc.a_ab = nanA, nanB, reinterpret(Float64, 0x7ff8000000000001)
    push!(u9, ok!("negative control: RunRes with NaN payloads 0x...01 vs 0x...02 in a_ab are NOT bit-equal (same-bit NaN pair is)",
                  isequal(nanA, nanB) && !runres_bit_eq(ra, rb) && runres_bit_eq(ra, rc)))
    U["U9"] = all(u9)
    pass = TL.fail == 0
    say(pass ? "UNIT: PASS ($(TL.n)/$(TL.n))" : "UNIT: FAIL ($(TL.fail) of $(TL.n) failed)")
    U["pass"] = pass
    U
end

# ======================================================================
# CLI
# ======================================================================
function flush_log(name)
    mkpath(OUT)
    write(joinpath(OUT, name), String(take!(LOG)))
end
sens_points() = (P = C.BASE_P;
    [("baseline", P),
     ("tau-20%", C.Params(P.k_lin, P.w_surv, P.E_ref, P.tau * 0.8, P.theta, P.eta_obs, P.n0, P.eps_sw, P.p_ctx)),
     ("tau+20%", C.Params(P.k_lin, P.w_surv, P.E_ref, P.tau * 1.2, P.theta, P.eta_obs, P.n0, P.eps_sw, P.p_ctx)),
     ("Eref-20%", C.Params(P.k_lin, P.w_surv, P.E_ref * 0.8, P.tau, P.theta, P.eta_obs, P.n0, P.eps_sw, P.p_ctx)),
     ("Eref+20%", C.Params(P.k_lin, P.w_surv, P.E_ref * 1.2, P.tau, P.theta, P.eta_obs, P.n0, P.eps_sw, P.p_ctx)),
     ("klin-20%", C.Params(P.k_lin * 0.8, P.w_surv, P.E_ref, P.tau, P.theta, P.eta_obs, P.n0, P.eps_sw, P.p_ctx)),
     ("klin+20%", C.Params(P.k_lin * 1.2, P.w_surv, P.E_ref, P.tau, P.theta, P.eta_obs, P.n0, P.eps_sw, P.p_ctx)),
     ("theta=0.80", C.Params(P.k_lin, P.w_surv, P.E_ref, P.tau, 0.80, P.eta_obs, P.n0, P.eps_sw, P.p_ctx)),
     ("theta=0.95", C.Params(P.k_lin, P.w_surv, P.E_ref, P.tau, 0.95, P.eta_obs, P.n0, P.eps_sw, P.p_ctx))])

function mode_cal()
    fd = verify_freeze()
    mkpath(OUT)
    (isfile(joinpath(OUT, RHO_FILE)) || isfile(joinpath(OUT, CAL_DONE))) && error("out/$RHO_FILE or $CAL_DONE exists: CAL already done")
    excl_stamp!(OUT, CAL_STARTED, "CAL_STARTED $fd\n")
    C.CAL_OPEN[] = true
    band = C.CAL_BAND; n = length(band)
    say("CAL ", first(band), "..", last(band), " (N = ", n, ") SPLIT_WALLET rho grid ", collect(C.RHO_GRID), " freeze=", fd)
    tab = Dict{Int,Tuple{Int,Float64,Float64}}()
    for ρ in C.RHO_GRID
        v = run_band(band, ρ; groups = (:SPLIT_WALLET,))[:SPLIT_WALLET]
        tab[ρ] = (alive_n(v), medE(v), rmst(v))
        say("rho=", ρ, " alive=", tab[ρ][1], " medE=", tab[ρ][2], " RMST=", r4(tab[ρ][3]))
    end
    ρs = C.select_rho(tab)
    say("rho_star = ", ρs, " (lexicographic max of (alive, median E_end, mean RMST), tie -> smallest rho)")
    say("-- sensitivity disclosure (not a gate): AT4_EFE and Q_LINEAR_PLUS_I --")
    for (name, P) in sens_points()
        S = run_band(band, ρs; groups = (:AT4_EFE, :Q_LINEAR_PLUS_I), P = P)
        for g in (:AT4_EFE, :Q_LINEAR_PLUS_I)
            v = S[g]
            say(rpad(name, 11), " ", rpad(string(g), 16), " alive=", alive_n(v), "/", n, " medE=", medE(v), " pollution=", r4(pollution(v)), " nMis=", r4(nmis(v)),
                " A@B=", r4(cmean(x -> x.a_ab, v, 0.0)), " B=", r4(cmean(x -> x.b_r3, v, 0.0)), " C=", r4(cmean(x -> x.c_r3, v, 0.0)),
                " tv=", r4(cmean(tv, v, NaN)), " p_cm=", r4(cmean(p_cm, v, NaN)))
        end
    end
    say("-- Claude 8 ratio disclosure (A learned in slot 1, n_ok = 20; q = (0.50, 0.25, 0.25); per CAL seed) --")
    rs = Float64[]
    for (i, seed) in enumerate(band)
        st = C.make_streams(seed, i)
        push!(rs, C.info_ratio(C.canon_agent(:AT4_EFE, st, 1, st.laws[1]), (0.50, 0.25, 0.25))[3])
    end
    say("ratio mean=", r4(mean_(rs)), " min=", r4(minimum(rs)), " median=", r4(median_(rs)), " max=", r4(maximum(rs)), " (< 0.50 in ", count(<(0.50), rs), "/", n, ")")
    say("-- auxiliary diagnostics (not a gate) --")
    D = run_band(band, ρs; groups = C.DIAG)
    for g in C.DIAG
        say(rpad(string(g), 28), " alive=", alive_n(D[g]), "/", n, " medE=", medE(D[g]), " RMST=", r4(rmst(D[g])), " act=", Tuple(sum(x.nact[k] for x in D[g]) for k in 1:4))
    end
    # 全段の完了後にだけ ρ* を出す（途中で落ちたら cal_done.stamp が無く DEV は進めない）
    write(joinpath(OUT, RHO_FILE), "rho_star = $ρs\n")
    issue_cal_done!(OUT, ρs, fd)
    say("cal_done.stamp created (O_EXCL): rho_star ", ρs, " freeze=", fd)
    flush_log("cal.log")
    0
end
function mode_dev()
    fd = verify_freeze()
    snap = take_snap(fd)
    ρs = read_rho()
    mkpath(OUT)
    dev_guard(OUT)
    U = unit_checks(; expect_unfrozen = false)
    U["pass"] || (say("VERDICT: AT4_R2_DEV_REFUSED (unit failed, dev_started.stamp not taken)"); flush_log("dev_refused.log"); return 1)
    excl_stamp!(OUT, DEV_STARTED, "DEV_STARTED $fd\n")
    C.DEV_OPEN[] = true
    say("dev_started.stamp created (O_EXCL). DEV ", first(C.DEV_BAND), "..", last(C.DEV_BAND), " rho_star=", ρs, " freeze=", fd)
    t0 = time()
    R = run_band(C.DEV_BAND, ρs)
    g14 = band_g14(C.DEV_BAND)
    say("DEV runs done in ", r4(time() - t0), " s")
    report(R, ρs)
    pass = judge(R, ρs; unit = U, g14 = g14)
    if pass
        issue_dev_pass!(OUT, ρs, snap)
        say("VERDICT: AT4_R2_DEV_PASS (dev_pass.stamp issued)")
    else
        say("VERDICT: AT4_R2_DEV_FAIL (dev_pass.stamp NOT issued; EVAL stays sealed)")
    end
    flush_log("dev.log")
    pass ? 0 : 1
end
function mode_eval()
    fd = verify_freeze()
    ρs = eval_guard(OUT)
    U = unit_checks(; expect_unfrozen = false)
    U["pass"] || (say("VERDICT: AT4_R2_EVAL_REFUSED (unit failed)"); flush_log("eval_refused.log"); return 1)
    excl_stamp!(OUT, EVAL_STARTED, "EVAL_STARTED $fd\n")
    C.EVAL_OPEN[] = true
    say("eval_started.stamp created (O_EXCL). EVAL ", first(C.EVAL_BAND), "..", last(C.EVAL_BAND), " rho_star=", ρs, " freeze=", fd)
    R = run_band(C.EVAL_BAND, ρs)
    g14 = band_g14(C.EVAL_BAND)
    report(R, ρs)
    pass = judge(R, ρs; unit = U, g14 = g14)
    say(pass ? "VERDICT: AT4_R2_EVAL_PASS" : "VERDICT: AT4_R2_EVAL_FAIL")
    flush_log("eval.log")
    pass ? 0 : 1
end
function main(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: run_at4_r2.jl --mode unit|cal|dev|eval"); return 2)
    mode = args[i + 1]
    if mode == "unit"
        U = unit_checks(); flush_log("unit.log"); return U["pass"] ? 0 : 1
    elseif mode == "cal"
        return mode_cal()
    elseif mode == "dev"
        return mode_dev()
    elseif mode == "eval"
        return mode_eval()
    end
    println("unknown mode: $mode"); 2
end

abspath(PROGRAM_FILE) == (@__FILE__) && exit(main(ARGS))
