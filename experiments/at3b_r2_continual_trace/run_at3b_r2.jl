# Stage AT3b-r2 本番（S-AT3B-R2-CONTINUAL-TRACE 確定版 r2.0、承認 #158、r3 禁止）: --mode unit / cal / dev / eval。
# r1.0 の run_at3b.jl からの変更はホワイトリスト 2 点だけ: (1) A@B を r = 3 の 6 入力へ（G2.3・G2.4・G5、P10/P15/P17/P19/P27/P28）、
# (2) N = 108 で整数件数の閾値を厳密 3 倍（割合は不変）。旧 18 入力版 A@B_all18 は判定外の併記診断。
# unit は U1〜U8・G3 回帰・U9（r1.0 コア 0 差分と旧凍結の不変）を予約帯 73164xxx / 73163xxx に触れずに検証する（種は仮帯 700001.. と一時ディレクトリだけ）。
# cal / dev / eval は凍結（experiments/freeze-at3b-r2-continual-trace.txt）の照合と O_EXCL の印を取ってから 1 回だけ走る。

const ROOT = @__DIR__
const REPO = normpath(joinpath(ROOT, "..", ".."))
const OUT = joinpath(ROOT, "out")
const FREEZE = joinpath(REPO, "experiments", "freeze-at3b-r2-continual-trace.txt")
const SPEC = joinpath(REPO, "discussion", "specs", "S-AT3B-R2-CONTINUAL-TRACE.md")
const FILES = ("at3b_r2_core.jl", "run_at3b_r2.jl", "predictions.md")
# U9 の監査対象（読むだけ）: r1.0 のコアと凍結
const R1_DIR = joinpath(REPO, "experiments", "at3b_continual_trace")
const R1_FREEZE = joinpath(REPO, "experiments", "freeze-at3b-continual-trace.txt")
const CAL_STARTED, DEV_STARTED, DEV_PASS, EVAL_STARTED = "cal_started.stamp", "dev_started.stamp", "dev_pass.stamp", "eval_started.stamp"
const UNIT_SEEDS = (700001, 700002)                 # 設計探索の仮帯（既開封）。予約帯には触れない

include(joinpath(ROOT, "at3b_r2_core.jl"))
using .AT3bR2Core
using SHA
const C = AT3bR2Core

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
nan0(x) = isnan(x) ? 0.0 : x                       # 「>=」側の保守的な代入（死亡は最悪値）
nan1(x) = isnan(x) ? 1.0 : x                       # 「<=」側の保守的な代入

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
function verify_freeze(path = FREEZE)
    isfile(path) || error("freeze file missing: $path")
    verify_manifest(read(path, String))
    digest(path)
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
dev_lock!(dir, fd) = (isfile(joinpath(dir, EVAL_STARTED)) && error("eval_started.stamp exists"); excl_stamp!(dir, DEV_STARTED, "DEV_STARTED $fd\n"))
write_dev_pass(dir, fd) = excl_stamp!(dir, DEV_PASS, "DEV_PASS $fd\n")
function eval_lock!(dir, fd)
    p = joinpath(dir, DEV_PASS)
    isfile(p) || error("dev_pass.stamp missing: EVAL locked")
    strip(read(p, String)) == "DEV_PASS $fd" || error("dev_pass.stamp does not match the current freeze")
    excl_stamp!(dir, EVAL_STARTED, "EVAL_STARTED $fd\n")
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
function run_band(band, rho; groups = C.GROUPS, lo = C.C_BASE_LO, hi = C.C_BASE_HI, probes = true)
    R = Dict(g => C.RunRes[] for g in groups)
    for (i, seed) in enumerate(band)
        st = C.make_streams(seed, i)
        for g in groups
            push!(R[g], C.run_agent(g, st; rho = rho, lo = lo, hi = hi, probes = probes))
        end
    end
    R
end
acc(S, cid, r) = S[cid, r] < 0 ? NaN : S[cid, r] / 6
A_r3(x) = acc(x.snaps[1], 1, 3)
AatB(x) = x.snaps[2][1, 3] < 0 ? NaN : x.snaps[2][1, 3] / 6                      # r2: t = 390 の cid = 1, r = 3（6 入力）
AatB18(x) = x.snaps[2][1, 1] < 0 ? NaN : sum(x.snaps[2][1, :]) / 18              # r1.0 の 18 入力版（判定外の併記診断）
B_r3(x) = acc(x.snaps[2], 2, 3)
C_r3(x) = acc(x.snaps[3], 3, 3)
# 対照の「全体 r = 3 正答率」: 全生存歩の r_t == 3 試行に対する正答率（試行 0 なら NaN = FAIL）
online_r3(v) = (n = sum(x.n_r3 for x in v); n == 0 ? NaN : sum(x.c_r3 for x in v) / n)
alive_ab(v) = (xs = filter(!isnan, AatB.(v)); (length(xs), isempty(xs) ? NaN : mean_(xs)))   # A@B(r=3) の生存数と生存者平均（併記用）
wins(R, g) = count(i -> R[:AT3B_L2L][i].E_end > R[g][i].E_end, eachindex(R[:AT3B_L2L]))
medE(v) = median_([Float64(x.E_end) for x in v])

# ---- 関門 G1〜G5（§5） ----
function gates(R; unit_ok::Bool)
    U = R[:AT3B_L2L]; N = length(U)
    out = Tuple{String,Bool,String}[]
    add!(id, ok, d) = push!(out, (id, ok, d))
    allr = reduce(vcat, [R[g] for g in C.GROUPS])
    # G1
    add!("G1.1 conservation & no revival", all(x -> x.cons_checks > 0, allr) && all(x -> x.alive || x.E_end == 0, allr),
         "checks=$(sum(x.cons_checks for x in allr)), dead_with_E>0=$(count(x -> !x.alive && x.E_end != 0, allr))")
    add!("G1.2 r=3 direct teacher use 0", all(x -> x.teach[3] == 0 && x.mem_r3 == 0, allr) && sum(x.teach[1] + x.teach[2] for x in U) > 0,
         "teach_r3=$(sum(x.teach[3] for x in allr)), mem_r3=$(sum(x.mem_r3 for x in allr)), L2L teach_r12=$(sum(x.teach[1] + x.teach[2] for x in U))")
    L = R[:M_LOOKUP]; lr3 = online_r3(L); la = count(x -> x.alive, L)
    add!("G1.3 M_LOOKUP r3<=0.25 & complete 0", lr3 <= 0.25 && la == 0, "r3=$(r4(lr3)), alive=$la/$N")
    bn, cn = count(!isnan, B_r3.(U)), count(!isnan, C_r3.(U))
    bm, cm = mean_(nan0.(B_r3.(U))), mean_(nan0.(C_r3.(U)))
    upool = mean_(vcat(nan0.(B_r3.(U)), nan0.(C_r3.(U))))
    nrp, k1p = online_r3(R[:NONREC_MLP_L2L]), online_r3(R[:FIXED_K1_L2L])
    add!("G1.4 L2L zero-shot r3 B,C nonNaN>=102 & >=0.95 & +0.70 over NONREC/K1 online_r3",
         bn >= 102 && cn >= 102 && bm >= 0.95 && cm >= 0.95 && !isnan(nrp) && !isnan(k1p) && upool - nrp >= 0.70 && upool - k1p >= 0.70,
         "B=$(r4(bm)) C=$(r4(cm)) nonNaN B=$bn C=$cn pool=$(r4(upool)) NONREC online_r3=$(r4(nrp)) K1 online_r3=$(r4(k1p))")
    # G2
    ua = count(x -> x.alive, U)
    add!("G2.1 L2L complete >=102/108", ua >= 102, "alive=$ua/$N")
    w = Dict(g => wins(R, g) for g in C.MAIN10)
    add!("G2.2 E_end wins >=93/108 vs each main-10", all(g -> w[g] >= 93, C.MAIN10), join(["$g=$(w[g])" for g in C.MAIN10], " "))
    RM = R[:RANDOM_MEM_P03]; wrm = wins(R, :RANDOM_MEM_P03)
    dmed = medE(U) - medE(RM); dab = mean_(nan0.(AatB.(U))) - mean_(nan1.(AatB.(RM)))
    (rmn, rmm), (uan, uam) = alive_ab(RM), alive_ab(U)
    add!("G2.3 RANDOM_MEM_P03 independent gate", wrm >= 81 && dmed >= 15_000 && dab >= 0.15,
         "wins=$wrm medE_diff=$(dmed) A@B(r=3)_diff=$(r4(dab)) (A@B(r=3) alive/survivor-mean: L2L $uan/$(r4(uam)) RM_P03 $rmn/$(r4(rmm)))")
    NV = R[:NAIVE_ONLINE]
    na210 = count(x -> x.snaps[1][1, 1] >= 0, NV)
    nar3, nab = mean_(nan0.(A_r3.(NV))), mean_(nan1.(AatB.(NV)))
    uab = mean_(nan0.(AatB.(U)))
    add!("G2.4 catastrophic forgetting separated", na210 >= 102 && nar3 >= 0.90 && nab <= 0.30 && uab >= 0.90 && uab - mean_(nan1.(AatB.(NV))) >= 0.60,
         "NAIVE alive@210=$na210 A_r3=$(r4(nar3)) A@B(r=3)=$(r4(nab)); L2L A@B(r=3)=$(r4(uab)) diff=$(r4(uab - nab))" *
         " (A@B(r=3) alive/survivor-mean: L2L $(alive_ab(U)[1])/$(r4(alive_ab(U)[2])) NAIVE $(alive_ab(NV)[1])/$(r4(alive_ab(NV)[2])))")
    # G3
    PD = R[:PLASTICITY_DECAY]
    ub, uc = count(x -> x.TB < C.T_CENS, U), count(x -> x.TC < C.T_CENS, U)
    ud = mean_([x.TC for x in U]) - mean_([x.TB for x in U])
    add!("G3.1 OPEN-1 L2L reach>=102 both & meanΔ<=+12", ub >= 102 && uc >= 102 && ud <= 12.0, "reachB=$ub reachC=$uc Δ=$(r4(ud))")
    pb, pc = count(x -> x.TB < C.T_CENS, PD), count(x -> x.TC < C.T_CENS, PD)
    pdd = mean_([x.TC for x in PD]) - mean_([x.TB for x in PD])
    add!("G3.2 OPEN-1 PLASTICITY_DECAY non-trivial", pb >= 90 && (pc <= 30 || pdd >= 20.0), "reachB=$pb reachC=$pc Δ=$(r4(pdd))")
    # G4-a
    FR = R[:FROZEN_TRM]
    for ai in 1:2
        du = [x.d_open2[ai] for x in U]; dn = [x.d_open2[ai] for x in NV]; df = [x.d_open2[ai] for x in FR]
        add!("G4-a OPEN-2 age t=$(C.OPEN2_AGES[ai])",
             count(>(0.10), du) >= 99 && median_(du) >= 0.40 && maximum(df) === 0.0 && median_(du) - median_(dn) >= 0.20,
             "L2L >0.10=$(count(>(0.10), du)) med=$(r4(median_(du))) FROZEN max=$(maximum(df)) NAIVE med=$(r4(median_(dn)))")
    end
    # G4-b
    tu = [x.d_max3 for x in U]; tn = [x.d_max3 for x in NV]; tf = [x.d_max3 for x in FR]
    add!("G4-b.1 TRACE-1 I1..I5 unit audit", unit_ok, "unit_ok=$unit_ok")
    add!("G4-b.2 L2L d_max3>0.01 >=99/108", count(>(0.01), tu) >= 99, "count=$(count(>(0.01), tu)) med=$(r4(median_(tu)))")
    add!("G4-b.3 FROZEN d_max3 max === 0.0", maximum(tf) === 0.0, "max=$(maximum(tf))")
    add!("G4-b.4 median L2L >= 5 x NAIVE", median_(tu) >= 5.0 * max(median_(tn), 1e-6), "L2L=$(r4(median_(tu))) NAIVE=$(r4(median_(tn)))")
    # G5
    succ(i; ctrls = C.MAIN10) = U[i].alive && all(g -> U[i].E_end > R[g][i].E_end, ctrls) &&
        U[i].snaps[2][2, 3] >= 5 && U[i].snaps[2][1, 3] >= 5 && U[i].snaps[3][3, 3] >= 5   # r2: A@B 項は r = 3 の 6 入力中 5 以上
    kf = count(i -> !succ(i), 1:N)
    k11 = count(i -> succ(i; ctrls = (C.MAIN10..., :RANDOM_MEM_P03)), 1:N)
    add!("G5 k_fail<=6/108", kf <= 6, "k_fail=$kf (11-control joint success=$k11/$N)")
    out
end

# ---- 事前予測 P1〜P28 の照合（predictions.md §5 の表と同じ番号・同じ条件。A@B は r = 3 の 6 入力、N = 108） ----
function predictions(R, G)
    U = R[:AT3B_L2L]; NV = R[:NAIVE_ONLINE]; FR = R[:FROZEN_TRM]; RM = R[:RANDOM_MEM_P03]; PD = R[:PLASTICITY_DECAY]
    gp(id) = G[findfirst(g -> startswith(g[1], id), G)][2]
    upool = mean_(vcat(nan0.(B_r3.(U)), nan0.(C_r3.(U))))
    ok(f) = try f() catch; false end
    P = [
        ("P1", gp("G1.1")),
        ("P2", gp("G1.2")),
        ("P3", gp("G1.3")),
        ("P4", mean_(nan0.(B_r3.(U))) >= 0.97),
        ("P5", mean_(nan0.(C_r3.(U))) >= 0.97),
        ("P6", ok(() -> (v = online_r3(R[:NONREC_MLP_L2L]); !isnan(v) && upool - v >= 0.70))),
        ("P7", ok(() -> (v = online_r3(R[:FIXED_K1_L2L]); !isnan(v) && upool - v >= 0.70))),
        ("P8", count(x -> x.alive, U) >= 102),
        ("P9", 38_000 <= medE(U) <= 58_000),
        ("P10", mean_(nan0.(AatB.(U))) >= 0.95),
        ("P11", all(g -> wins(R, g) >= 102, C.MAIN10)),
        ("P12", count(x -> x.alive, R[:SPLIT_WALLET]) == 0),
        ("P13", wins(R, :RANDOM_MEM_P03) >= 81),
        ("P14", medE(U) - medE(RM) >= 15_000),
        ("P15", mean_(nan0.(AatB.(U))) - mean_(nan1.(AatB.(RM))) >= 0.15),
        ("P16", count(x -> x.snaps[1][1, 1] >= 0, NV) >= 102 && mean_(nan0.(A_r3.(NV))) >= 0.95),
        ("P17", mean_(nan1.(AatB.(NV))) <= 0.25),
        ("P18", count(x -> x.alive, NV) <= 6),
        ("P19", mean_(nan0.(AatB.(U))) - mean_(nan1.(AatB.(NV))) >= 0.60),
        ("P20", count(x -> x.TB < C.T_CENS, U) >= 102 && count(x -> x.TC < C.T_CENS, U) >= 102),
        ("P21", mean_([x.TC for x in U]) - mean_([x.TB for x in U]) <= 10.0),
        ("P22", count(x -> x.TB < C.T_CENS, PD) >= 90 && count(x -> x.TC < C.T_CENS, PD) <= 15),
        ("P23", all(ai -> count(x -> x.d_open2[ai] > 0.10, U) >= 102 && median_([x.d_open2[ai] for x in U]) >= 0.55, 1:2)),
        ("P24", all(ai -> maximum([x.d_open2[ai] for x in FR]) === 0.0 &&
                        median_([x.d_open2[ai] for x in U]) - median_([x.d_open2[ai] for x in NV]) >= 0.20, 1:2)),
        ("P25", count(x -> x.d_max3 > 0.01, U) >= 102),
        ("P26", maximum([x.d_max3 for x in FR]) === 0.0 && median_([x.d_max3 for x in U]) >= 5.0 * max(median_([x.d_max3 for x in NV]), 1e-6)),
        ("P27", gp("G5")),
        ("P28", all(g -> g[2], G)),
    ]
    P
end

# ---- 併記・診断（判定に使わない） ----
function report(R)
    N = length(R[:AT3B_L2L])
    say("-- per-group summary (dead snapshots: NaN; E_end of dead = 0) --")
    for g in C.GROUPS
        v = R[g]
        say(rpad(string(g), 18), " alive=", count(x -> x.alive, v), "/", N, " medE=", medE(v), " RMST=", r4(mean_([x.surv for x in v])),
            " A_r3@210=", r4(mean_(filter(!isnan, A_r3.(v)))), " A@B(r=3)=", r4(alive_ab(v)[2]), " (alive ", alive_ab(v)[1], ")",
            " B_r3=", r4(mean_(filter(!isnan, B_r3.(v)))), " C_r3=", r4(mean_(filter(!isnan, C_r3.(v)))), " online_r3=", r4(online_r3(v)),
            " reachB=", count(x -> x.TB < C.T_CENS, v), " reachC=", count(x -> x.TC < C.T_CENS, v),
            " TB=", r4(mean_([x.TB for x in v])), " TC=", r4(mean_([x.TC for x in v])),
            " open2med=", r4(median_([x.d_open2[1] for x in v])), "/", r4(median_([x.d_open2[2] for x in v])),
            " trace_max3_med=", r4(median_([x.d_max3 for x in v])))
    end
    say("-- A@B_all18 (r1.0 18-input A@B, NOT a gate): survivor mean / nan0 / nan1 --")
    for g in (:AT3B_L2L, :RANDOM_MEM_P03, :NAIVE_ONLINE)
        xs = AatB18.(R[g]); sv = filter(!isnan, xs)
        say(rpad(string(g), 18), " alive=", length(sv), "/", N, " survivor_mean=", r4(mean_(sv)),
            " nan0=", r4(mean_(nan0.(xs))), " nan1=", r4(mean_(nan1.(xs))))
    end
    u18 = mean_(nan0.(AatB18.(R[:AT3B_L2L])))
    say("A@B_all18 diff (L2L nan0 - RM_P03 nan1) = ", r4(u18 - mean_(nan1.(AatB18.(R[:RANDOM_MEM_P03])))),
        "  (L2L nan0 - NAIVE nan1) = ", r4(u18 - mean_(nan1.(AatB18.(R[:NAIVE_ONLINE])))))
    say("-- memory/update ledger (Codex P3) --")
    for g in (:AT3B_L2L, :RANDOM_MEM_FIFO, :RANDOM_MEM_P03)
        v = R[g]
        say(rpad(string(g), 18), " writes=", sum(x.writes for x in v), " (mean ", r4(mean_([x.writes for x in v])), ")",
            " occupancy_sum=", sum(x.occ for x in v), " (mean ", r4(mean_([x.occ for x in v])), ")",
            " upds=", sum(x.upds for x in v), " (mean ", r4(mean_([x.upds for x in v])), ") learn_skips=", sum(x.learn_skips for x in v))
    end
    say("-- OPEN-1 by counterbalance parity (Codex P7): mean(TC_cens) - mean(TB_cens) --")
    for g in (:AT3B_L2L, :PLASTICITY_DECAY), (lab, par) in (("odd", isodd), ("even", iseven))
        v = filter(x -> par(x.idx), R[g])
        say(rpad(string(g), 18), " ", lab, " n=", length(v), " TB=", r4(mean_([x.TB for x in v])), " TC=", r4(mean_([x.TC for x in v])),
            " Δ=", r4(mean_([x.TC for x in v]) - mean_([x.TB for x in v])))
    end
    say("-- TRACE-1 r6 diagnostics (s1 = first candidate only; ctrl = main expected, twin-only surprise, t>=260) --")
    for g in (:AT3B_L2L, :NAIVE_ONLINE, :FROZEN_TRM, :RESET_ON_SWITCH, :RANDOM_MEM_P03)
        v = R[g]; dc = filter(!isnan, [x.d_ctrl for x in v])
        say(rpad(string(g), 18), " s1>0.01=", count(x -> x.d_s1 > 0.01, v), " s1_med=", r4(median_([x.d_s1 for x in v])),
            " max3_med=", r4(median_([x.d_max3 for x in v])), " ncand_mean=", r4(mean_([x.ncand for x in v])),
            " ctrl_n=", length(dc), " ctrl>0.01=", count(>(0.01), dc), " ctrl_med=", r4(median_(dc)))
    end
    say("-- per-seed rows: group seed idx alive surv E_end A_r3@210 A@B(r=3) A@B_all18 B_r3 C_r3 TB TC open2(210,720) max3 s1 ctrl writes occ upds skips --")
    for g in C.GROUPS, x in R[g]
        say(join((g, x.seed, x.idx, x.alive, x.surv, x.E_end, r4(A_r3(x)), r4(AatB(x)), r4(AatB18(x)), r4(B_r3(x)), r4(C_r3(x)), x.TB, x.TC,
                  r4(x.d_open2[1]), r4(x.d_open2[2]), r4(x.d_max3), r4(x.d_s1), r4(x.d_ctrl), x.writes, x.occ, x.upds, x.learn_skips), " "))
    end
end
function judge(R; unit_ok::Bool)
    G = gates(R; unit_ok = unit_ok)
    say("-- gates G1..G5 --")
    for (id, ok, d) in G
        say(ok ? "PASS " : "FAIL ", id, " | ", d)
    end
    P = predictions(R, G)
    say("-- pre-registered predictions (predictions.md P1..P28) --")
    say(join(["$(p[1])=$(p[2] ? "hit" : "MISS")" for p in P], " "))
    say("predictions hit: ", count(p -> p[2], P), "/", length(P))
    all(g -> g[2], G)
end

# ======================================================================
# §6 ユニット試験
# ======================================================================
mutable struct Tally; n::Int; fail::Int; end
const TL = Tally(0, 0)
function ok!(name, cond)
    TL.n += 1
    cond === true || (TL.fail += 1)
    say(cond === true ? "  ok   " : "  FAIL ", name)
    cond === true
end
function setpool!(a::C.Agent, f::Symbol, x::Int64)
    a.E_diss += getfield(a, f) - x
    setfield!(a, f, x)
    C.check_cons!(a)
end
function advance(g::Symbol, st, tend; rho = 50)
    a = C.new_agent(g, st; rho = rho)
    for t in 1:tend
        C.main_step!(a, st, t, C.C_BASE_LO, C.C_BASE_HI)
    end
    a
end
pre_of(g, st, s) = advance(g, st, s - 1)
monotone(eqs) = all(i -> !eqs[i] || eqs[i + 1], 1:length(eqs) - 1)

function unit_checks()
    TL.n = 0; TL.fail = 0
    t0 = time()
    st = C.make_streams(UNIT_SEEDS[1], 1)
    st2 = C.make_streams(UNIT_SEEDS[2], 2)
    lo, hi = C.C_BASE_LO, C.C_BASE_HI
    say("full runs on unit seeds (all 13 groups, probes on, rho=50) ...")
    RR = Dict(g => [C.run_agent(g, s) for s in (st, st2)] for g in C.GROUPS)
    for g in C.GROUPS
        say("  smoke ", rpad(string(g), 18), join([" seed=$(x.seed) alive=$(x.alive) surv=$(x.surv) E_end=$(x.E_end) upds=$(x.upds) writes=$(x.writes)" for x in RR[g]], " |"))
    end

    say("U1: exact Int64 conservation (3-pool / 4-pool)")
    a = C.new_agent(:AT3B_L2L, st); setpool!(a, :E_body, Int64(50))
    ok!("underpay pays only the balance", C.pay!(a, :act, Int64(110)) == 50 && a.E_body == 0 && C.check_cons!(a))
    a = C.new_agent(:AT3B_L2L, st); setpool!(a, :E_body, Int64(110))
    ok!("exact payment leaves exactly 0", C.pay!(a, :act, Int64(110)) == 110 && a.E_body == 0 && C.check_cons!(a))
    fin = Int64[]; deadok = true
    for E in 1:1500
        b = C.new_agent(:AT3B_L2L, st); setpool!(b, :E_body, Int64(E))
        C.main_step!(b, st, 1, lo, hi)
        deadok &= (b.alive == (b.E_body > 0)) && C.total(b) == C.E_TOTAL
        push!(fin, b.E_body)
    end
    ok!("single-step scan E=1..1500: dead iff E_body==0, conserved", deadok)
    ok!("scan covers truncated deaths and exact-zero (non-truncated) deaths",
        any(i -> fin[i] == 0 && fin[i + 1] == 1, 1:1499) && count(==(0), fin) > 1 && any(>(0), fin))
    a = C.new_agent(:AT3B_L2L, st)
    C.step!(a, 1, 1, 1, 1, 2, 3, 0.5, Int64(10^7), false, 1)
    e0 = (a.E_env, a.E_body, a.E_diss)
    C.step!(a, 2, 1, 1, 1, 2, 3, 0.5, Int64(0), false, 1)
    ok!("single wallet absorbing death, no revival", !a.alive && a.E_body == 0 && (a.E_env, a.E_body, a.E_diss) == e0 && C.check_cons!(a))
    a = C.new_agent(:SPLIT_WALLET, st; rho = 50)
    ok!("split initial allocation E_mem=div(E_init*rho,100)", a.E_mem == 11_500 && a.E_act == 11_500 && a.E_body == 0)
    m0 = a.E_mem
    C.step!(a, 1, 1, 3, 1, 2, 3, 0.5, Int64(10^7), false, 1)
    ok!("split absorbing death moves remaining E_mem to E_diss in the same step",
        !a.alive && a.E_act == 0 && a.E_mem == 0 && a.E_diss == C.E_TOTAL - a.E_env && m0 > 0 && C.check_cons!(a))
    e0 = (a.E_env, a.E_act, a.E_mem, a.E_diss)
    C.step!(a, 2, 1, 1, 1, 2, 3, 0.5, Int64(0), false, 1)
    ok!("split dead agent never revives", !a.alive && (a.E_env, a.E_act, a.E_mem, a.E_diss) == e0)
    a = C.new_agent(:SPLIT_WALLET, st; rho = 50)
    for i in 1:28; C.mem_push!(a, (mod1(i, 6), 1 + i % 2, 1, mod1(i + 1, 6))); end
    setpool!(a, :E_mem, Int64(10))
    v = C.outdist(a, 2, 3, 1); yw = mod1(argmax(v) + 1, 6)
    newest = a.M[19:28]
    C.step!(a, 1, 2, 3, 1, yw, mod1(yw + 1, 6), 0.5, Int64(5), false, 1)
    ok!("split mem shortfall: popfirst! to affordable length, then pay", length(a.M) == 10 && a.M == newest && a.E_mem == 0 && a.alive && C.check_cons!(a))
    a = C.new_agent(:SPLIT_WALLET, st; rho = 50)
    for i in 1:6; C.mem_push!(a, (i, 1, 1, mod1(i + 1, 6))); end
    v = C.outdist(a, 2, 1, 1); yw = mod1(argmax(v) + 1, 6)
    setpool!(a, :E_act, C.C_THINK + C.D_PEN)                  # 思考費を払うと残りがちょうど D_PEN
    θ0, M0, m0, d0 = copy(a.θ), copy(a.M), a.E_mem, a.E_diss
    o = C.step!(a, 7, 2, 1, 1, yw, mod1(yw + 1, 6), 0.0, Int64(5), false, 1)
    ok!("split penalty E_act==0: same-step death, E_mem -> E_diss in full, θ and M untouched (0 writes, 0 updates)",
        o.funded && !o.correct && o.p_y < 0.5 && !a.alive && a.surv_t == 7 && a.E_act == 0 && a.E_mem == 0 && m0 > 0 &&
        a.E_diss == d0 + C.C_THINK + C.D_PEN + m0 && a.θ == θ0 && a.M == M0 && a.writes == 0 && a.upds == 0 && a.learn_skips == 0 &&
        a.occ == length(M0) && C.check_cons!(a))
    for (g, tt, d_a, d_m) in ((:AT3B_L2L, 200, Int64(777), Int64(0)), (:SPLIT_WALLET, 60, Int64(77), Int64(5)))
        b1 = advance(g, st, tt); b2 = deepcopy(b1)
        f = g === :SPLIT_WALLET ? :E_act : :E_body
        setpool!(b2, f, getfield(b2, f) - d_a)
        d_m > 0 && setpool!(b1, :E_mem, b1.E_mem - d_m)
        d1, d2 = b1.E_diss, b2.E_diss
        C.equalize!(b1, b2)
        same = g === :SPLIT_WALLET ? (b1.E_act == b2.E_act && b1.E_mem == b2.E_mem) : b1.E_body == b2.E_body
        ok!("OPEN-2 wallet equalization ($g): E_eq=min, |E1-E2| dissipated exactly",
            b1.alive && same && (b1.E_diss - d1) + (b2.E_diss - d2) == d_a + d_m && C.check_cons!(b1) && C.check_cons!(b2))
    end
    a = advance(:AT3B_L2L, st, 210)
    d, b1, b2 = C.open2(a, st, 1, lo, hi; keep = true)
    ok!("OPEN-2 probe branches stay conserved", C.check_cons!(b1) && C.check_cons!(b2) && d >= 0)
    allr = reduce(vcat, values(RR))
    ok!("full runs: every step conservation-checked, dead have E_end=0",
        all(x -> x.cons_checks >= x.surv, allr) && all(x -> x.alive || x.E_end == 0, allr))

    say("U2: r = 3 direct teacher use is zero")
    a = C.new_agent(:AT3B_L2L, st)
    ok!("mem_push! rejects r=3", rejects(() -> C.mem_push!(a, (1, 3, 1, 2))))
    ok!("sgd! rejects r=3 in batch", rejects(() -> C.sgd!(copy(a.θ), [(1, 1, 1, 2), (1, 3, 1, 2)], 1.0, false, false)))
    ok!("trm_grad! rejects r=3", rejects(() -> C.trm_grad!(similar(a.θ), a.θ, [(1, 3, 1, 2)], false)))
    m = C.new_agent(:NONREC_MLP_L2L, st)
    ok!("mlp_grad! rejects r=3", rejects(() -> C.mlp_grad!(similar(m.θ), m.θ, [(1, 3, 1, 2)])))
    a = C.new_agent(:AT3B_L2L, st); θ0 = copy(a.θ)
    C.step!(a, 1, 1, 3, 1, 2, 3, 0.0, lo, false, 1)
    ok!("an r=3 step writes nothing and updates nothing", isempty(a.M) && a.θ == θ0 && a.upds == 0 && a.teach == [0, 0, 0])
    ok!("full runs: teach_r3 == 0 and no r=3 in M, all groups", all(x -> x.teach[3] == 0 && x.mem_r3 == 0, allr))
    ok!("full runs: learning groups did use r<=2 (non-vacuous)",
        all(g -> all(x -> x.teach[1] + x.teach[2] > 0, RR[g]), filter(g -> g !== :M_LOOKUP, collect(C.GROUPS))))

    say("U3: no lookup at inference & MAC fairness")
    sigok(f) = all(mm -> length(mm.sig.parameters) == 5 && !any(T -> T <: AbstractVector{NTuple{4,Int}}, mm.sig.parameters[2:end]), methods(f))
    ok!("infer_trm(θ, x0, k, cid) has no memory argument", sigok(C.infer_trm))
    ok!("infer_mlp(θ, x0, r, cid) has no memory argument", sigok(C.infer_mlp))
    ok!("params: TRM 276, MLP 414", length(C.new_agent(:AT3B_L2L, st).θ) == 276 == C.N_TRM && length(m.θ) == 414 == C.N_MLP)
    ok!("MAC: MLP 384 > TRM max 342 (mean 306)", C.mac_trm(3) == 342 && C.MAC_MLP == 384 > C.mac_trm(3) && sum(C.mac_trm.(1:3)) / 3 == 306)
    ok!("only M_LOOKUP looks up", all(g -> C.new_agent(g, st).lookup == (g === :M_LOOKUP), C.GROUPS))
    a = advance(:AT3B_L2L, st, 390)
    outs(b) = [C.outdist(b, x, r, c) for c in 1:3, x in 1:6, r in 1:3]
    o1 = outs(a); b = deepcopy(a); b.M = [(x, 1, 1, mod1(x + 3, 6)) for x in 1:6]
    ok!("TRM predictions are independent of M (bitwise)", !isempty(a.M) && o1 == outs(b))
    l = advance(:M_LOOKUP, st, 390); lb = deepcopy(l); lb.M = [(x, 1, 1, mod1(x + 3, 6)) for x in 1:6]
    ok!("M_LOOKUP predictions do depend on M (control is non-vacuous)", outs(l) != outs(lb))

    say("U4: pure D1 FIFO")
    a = C.new_agent(:AT3B_L2L, st)
    for _ in 1:30; C.mem_push!(a, (2, 1, 1, 3)); end
    ok!("duplicates are kept (no dedup), capped at 28", length(a.M) == 28 && all(==((2, 1, 1, 3)), a.M))
    a = C.new_agent(:AT3B_L2L, st)
    seq = [(mod1(i, 6), 1 + i % 2, 1 + i % 3, i % 6 + 1) for i in 1:30]
    for e in seq; C.mem_push!(a, e); end
    ok!("overflow evicts the oldest, order kept", a.M == seq[3:30])

    say("U5: R1 uses pre-update p_y; eval leaves (θ, M, E, RNG) hash unchanged")
    a = C.new_agent(:AT3B_L2L, st); pre = deepcopy(a)
    y1 = C.ytrue(st, 1)
    o = C.main_step!(a, st, 1, lo, hi)
    vpre = C.outdist(pre, st.x0[1], st.r[1], 1)
    ok!("p_y returned == pre-update v[y], write+update fired on p_y<0.5",
        o.p_y == vpre[y1] && o.p_y < 0.5 && a.writes == 1 && a.upds == 1 && a.θ != pre.θ && C.outdist(a, st.x0[1], 1, 1)[y1] != o.p_y)
    hashok = true
    for (g, tt) in ((:AT3B_L2L, 390), (:AT3B_L2L, 900), (:NONREC_MLP_L2L, 390), (:M_LOOKUP, 390), (:SPLIT_WALLET, 200), (:FIXED_K1_L2L, 390))
        b = advance(g, st, tt); h0 = C.state_hash(b, st)
        C.snapshot(b, st); C.dist_q(b, b, 1:3); C.outdist(b, 1, 3, 2)
        C.open2(b, st, 1, lo, hi); C.trace_pair(b, st, tt + 1, lo, hi)
        hashok &= C.state_hash(b, st) == h0
    end
    ok!("snapshot / dist_q / open2 / trace_pair do not change the SHA-256 state hash", hashok)
    a = advance(:AT3B_L2L, st, 50); h0 = C.state_hash(a, st)
    # 2 回目のスカラー整数抽選は内部の ints 退避だけを進める（copy して一括で引く旧指紋では見えなかった消費）
    hrng(f, n) = (s4 = deepcopy(st); for _ in 1:n; rand(getfield(s4, f), 1:6); end; C.state_hash(a, s4))
    ok!("state_hash covers the full RNG state: one draw on any of the 5 streams changes it (non-vacuous)",
        all(f -> (s4 = deepcopy(st); rand(getfield(s4, f)); C.state_hash(a, s4) != h0) && h0 != hrng(f, 1) != hrng(f, 2),
            (:rng_env, :rng_r, :rng_rm, :rng_init, :rng_probe)) && C.state_hash(a, deepcopy(st)) == h0)

    say("U6: five RNG streams are separated")
    s2 = C.make_streams(UNIT_SEEDS[1], 1; extra_rm = 17, extra_probe = 33)
    ok!("extra rm/probe draws leave laws, x0, r, y_guess bit-identical",
        s2.abc == st.abc && s2.laws == st.laws && s2.x0 == st.x0 && s2.r == st.r && s2.yguess == st.yguess)
    ok!("... while u_rand and probe material do change (non-vacuous)",
        s2.u != st.u && s2.probe[1].bx0 != st.probe[1].bx0 && s2.probe[1].bu != st.probe[1].bu)
    ok!("probe u: lengths 40/80 in [0,1), drawn from rng_probe (not the main u)",
        all(p -> length(p.bu) == C.OPEN2_BRANCH && length(p.cu) == C.OPEN2_COMMON && all(x -> 0 <= x < 1, vcat(p.bu, p.cu)), st.probe) &&
        st.probe[1].bu != st.u[1:C.OPEN2_BRANCH])
    nexp, okw = 0, true
    for s in (st, st2), ai in 1:2
        a = advance(:RANDOM_MEM_P03, s, C.OPEN2_AGES[ai]); a.alive || continue
        _, b1, b2 = C.open2(a, s, ai, lo, hi; keep = true); pr = s.probe[ai]
        (b1.alive && b2.alive) || continue
        e = count(i -> pr.br[i] <= 2 && pr.bu[i] < 0.03, 1:C.OPEN2_BRANCH) + count(i -> pr.cr[i] <= 2 && pr.cu[i] < 0.03, 1:C.OPEN2_COMMON)
        okw &= b1.writes - a.writes == e && b2.writes - a.writes == e; nexp += e
    end
    ok!("RANDOM_MEM_P03 writes inside OPEN-2 follow probe u (< 0.03 on r<=2), and some fire (non-vacuous)", okw && nexp > 0)
    ok!("counterbalance: odd idx (A,B,C), even idx (A,C,B)",
        C.make_streams(UNIT_SEEDS[1], 2).laws == (C.CYCLES[st.abc[1]], C.CYCLES[st.abc[3]], C.CYCLES[st.abc[2]]) &&
        st.laws == Tuple(C.CYCLES[i] for i in st.abc))
    ok!("first 12 steps: x0=mod1(t,6), r=1; probe laws distinct and unseen",
        st.x0[1:12] == mod1.(1:12, 6) && all(==(1), st.r[1:12]) &&
        all(p -> p.laws[1] != p.laws[2] && !(p.laws[1] in st.laws) && !(p.laws[2] in st.laws), st.probe))
    same = true
    for g in (:AT3B_L2L, :RANDOM_MEM_P03, :RESET_ON_SWITCH)
        x, y = C.run_agent(g, st; probes = true), C.run_agent(g, st; probes = false)
        same &= (x.E_end, x.snaps, x.TB, x.TC, x.writes, x.upds, x.occ) == (y.E_end, y.snaps, y.TB, y.TC, y.writes, y.upds, y.occ)
    end
    ok!("OPEN-2/TRACE probes do not perturb the main trajectory", same)
    sh(s) = bytes2hex(sha256(reinterpret(UInt8, vcat(s.x0, s.r, s.yguess, reinterpret(Int, s.u)))))
    st3 = C.make_streams(UNIT_SEEDS[1], 1); h0 = sh(st3); C.run_agent(:RANDOM_MEM_P03, st3); C.run_agent(:RANDOM_MEM_FIFO, st3)
    ok!("RANDOM_MEM_* runs do not mutate the stream arrays", sh(st3) == h0)

    say("G3 regression: death before the phase end restores right-censoring (T_CENS = 180)")
    x0 = C.run_agent(:AT3B_L2L, st; probes = false)
    tb, tc = x0.TB, x0.TC
    kb, kc = C.PH_END[1] + tb + 1, C.PH_END[5] + tc + 1
    ok!("baseline reaches 12-in-a-row early enough in both B and C (non-vacuous)",
        x0.alive && tb < C.T_CENS && tc < C.T_CENS && kb < C.PH_END[2] && kc < C.PH_END[6])
    xb = C.run_agent(:AT3B_L2L, st; probes = false, kill_at = kb)
    ok!("B: reach at TB, then death inside P2 => TB == 180 (TC == 180)",
        !xb.alive && xb.surv == kb && xb.TB == C.T_CENS && xb.TC == C.T_CENS)
    xc = C.run_agent(:AT3B_L2L, st; probes = false, kill_at = kc)
    ok!("C: reach at TC, then death inside P6 => TC == 180, TB kept",
        !xc.alive && xc.surv == kc && xc.TC == C.T_CENS && xc.TB == tb)
    xk = C.run_agent(:AT3B_L2L, st; probes = false, kill_at = C.PH_END[2] + 1)
    ok!("death after P2 ends keeps TB (control)", !xk.alive && xk.TB == tb && xk.TC == C.T_CENS)

    say("U7: TRACE-1 r6 identities I1..I5")
    i1 = true
    for g in C.GROUPS
        a = advance(g, st, 300); b = deepcopy(a)
        c = deepcopy(a); c.θ = collect(reinterpret(Float64, copy(reinterpret(UInt8, a.θ))))
        for t in 301:420
            C.main_step!(a, st, t, lo, hi); C.main_step!(b, st, t, lo, hi); C.main_step!(c, st, t, lo, hi)
            i1 &= C.state_hash(a, st) == C.state_hash(b, st) == C.state_hash(c, st)
            (a.alive && b.alive) && (i1 &= C.dist_q(a, b, 1:3) === 0.0)
        end
    end
    ok!("I1: two copies (incl. byte-rebuilt θ) on the same sequence: hash equal, D === 0.0", i1)
    i2 = true; recs = Tuple{Vector{Float64},Vector{Bool}}[]
    for g in C.GROUPS, s in (230, 330)
        pre = pre_of(g, st, s)
        _, _, _, ds, _, feqs = C.trace_pair(pre, st, s, lo, hi; flip = false, record = true)
        i2 &= all(d -> isnan(d) || d === 0.0, ds) && all(feqs)
        _, _, _, ds, _, feqs = C.trace_pair(pre, st, s, lo, hi; flip = true, record = true)
        push!(recs, (ds, feqs))
    end
    ok!("I2: no flip (y_twin == y_true) => D === 0.0 at every horizon", i2)
    ok!("I2: downward closed: once twin == main (full state, bitwise), stays equal", all(r -> monotone(r[2]), recs))
    trs = [Set(j for (j, r) in enumerate(recs) if length(r[2]) >= h && !r[2][h]) for h in (1, 40, 80, 121)]
    ok!("I2: trace-set inclusion is a preorder (reflexive, transitive)",
        all(A -> A ⊆ A, trs) && all(((A, B, Cc),) -> !(A ⊆ B && B ⊆ Cc) || A ⊆ Cc, Iterators.product(trs, trs, trs)))
    rng = C.MersenneTwister(4242); i3 = true
    for _ in 1:300
        p, q, w = (x -> x ./ sum(x)).((rand(rng, 6), rand(rng, 6), rand(rng, 6)))
        i3 &= 0.0 <= C.tv(p, q) <= 1.0 && C.tv(p, q) == C.tv(q, p) && C.tv(p, w) <= C.tv(p, q) + C.tv(q, w) + 1e-12 && C.tv(p, p) === 0.0
    end
    ok!("I3: TV in [0,1], symmetric, triangle, d(p,p) === 0", i3)
    ok!("I3: witness soundness: D(t') > 0 => twin != main at every t <= t'",
        all(((ds, eqs),) -> all(i -> !(ds[i] > 0) || !any(eqs[1:i]), eachindex(ds)), recs))
    ok!("I3: non-vacuous: some flip leaves a positive witness", any(((ds, eqs),) -> any(d -> d > 0, filter(!isnan, ds)), recs))
    s = first(t for t in 280:390 if st.r[t] <= 2)
    pre = pre_of(:RESET_ON_SWITCH, st, s)
    dfin, _, _, ds, eqs = C.trace_pair(pre, st, s, lo, hi; record = true)
    k = 391 - s + 1
    ok!("I4: RESET_ON_SWITCH: across the switch at t=391 predictor is bit-identical and D === 0.0",
        pre.alive && length(ds) > k && all(eqs[k:end]) && all(d -> d === 0.0, ds[k:end]) && dfin === 0.0)
    ok!("I4: identity: wherever predictor is bit-identical, D === 0.0", all(i -> !eqs[i] || isnan(ds[i]) || ds[i] === 0.0, eachindex(ds)))
    ok!("I4: non-vacuous: trace was positive before the switch", any(d -> d > 0, ds[1:k - 1]))
    i5 = true; l2l = false
    for s in (215, 300, 395, 640, 800)
        # 試験用の器: t = 211 に E_env から 600,000 を E_body へ移す（総量は保存）。後半の反転点でも生きたまま I5 を当てるため
        pf = C.new_agent(:FROZEN_TRM, st)
        for t in 1:s - 1
            t == 211 && (pf.E_env -= 600_000; pf.E_body += 600_000; C.check_cons!(pf))
            C.main_step!(pf, st, t, lo, hi)
        end
        d, _, _, ds, eqs = C.trace_pair(pf, st, s, lo, hi; record = true)
        i5 &= pf.alive && d === 0.0 && all(x -> isnan(x) || x === 0.0, ds) && all(eqs)
        l2l |= C.trace_pair(pre_of(:AT3B_L2L, st, s), st, s, lo, hi)[1] > 0
    end
    ok!("I5: FROZEN_TRM (funded fixture, alive at s=215..800): any single flip in P2+ leaves trace === 0.0", i5)
    ok!("I5: non-vacuous: AT3B_L2L at the same points has trace > 0", l2l)

    say("U8: stamps (O_EXCL), dev_pass gate, CAL tie-break, freeze verifier, band lock")
    mktempdir() do dir
        fd = "f" ^ 64
        ok!("eval rejected without dev_pass.stamp", rejects(() -> eval_lock!(dir, fd)))
        ok!("dev lock acquired once", dev_lock!(dir, fd) && isfile(joinpath(dir, DEV_STARTED)))
        ok!("second dev lock rejected (O_EXCL)", rejects(() -> dev_lock!(dir, fd)))
        write(joinpath(dir, DEV_PASS), "DEV_PASS " * "0" ^ 64 * "\n")
        ok!("eval rejected with a dev_pass.stamp of another freeze", rejects(() -> eval_lock!(dir, fd)))
        rm(joinpath(dir, DEV_PASS)); write_dev_pass(dir, fd)
        ok!("eval lock acquired with matching dev_pass.stamp", eval_lock!(dir, fd) && isfile(joinpath(dir, EVAL_STARTED)))
        ok!("second eval lock rejected (O_EXCL)", rejects(() -> eval_lock!(dir, fd)))
        dx = mkpath(joinpath(dir, "x")); cp(joinpath(dir, EVAL_STARTED), joinpath(dx, EVAL_STARTED))
        ok!("dev lock rejected once eval started", rejects(() -> dev_lock!(dx, fd)))
        raw = try
            Base.Filesystem.open(joinpath(dir, DEV_STARTED), Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644); false
        catch err
            err isa Base.IOError
        end
        ok!("raw JL_O_CREAT|JL_O_EXCL returns EEXIST", raw)
        ok!("cal_started.stamp is O_EXCL too", excl_stamp!(dir, CAL_STARTED, "x") && rejects(() -> excl_stamp!(dir, CAL_STARTED, "x")))
        # 凍結照合器（一時の写しで）
        sub = mkpath(joinpath(dir, "repo", "experiments", "at3b_r2_continual_trace")); sp = mkpath(joinpath(dir, "repo", "discussion", "specs"))
        for f in FILES; cp(joinpath(ROOT, f), joinpath(sub, f)); end
        cp(SPEC, joinpath(sp, basename(SPEC)))
        body = join(["$(digest(joinpath(sub, f)))  experiments/at3b_r2_continual_trace/$f" for f in FILES], "\n") *
               "\n$(digest(joinpath(sp, basename(SPEC))))  discussion/specs/$(basename(SPEC))\n"
        vm(b) = verify_manifest(b; root = sub, spec = joinpath(sp, basename(SPEC)), repo = joinpath(dir, "repo"))
        ok!("freeze verifier accepts a correct 4-file manifest", vm(body) == 4)
        ok!("freeze verifier rejects a tampered digest", rejects(() -> vm(replace(body, r"^[0-9a-f]" => "x"; count = 1))))
        ok!("freeze verifier rejects an incomplete manifest", rejects(() -> vm(join(split(body, '\n')[1:2], "\n"))))
        write(joinpath(sub, FILES[3]), "tampered"); ok!("freeze verifier rejects a modified file", rejects(() -> vm(body)))
    end
    tab = Dict(10 => (0, 100.0, 5.0), 20 => (3, 50.0, 1.0), 30 => (3, 50.0, 1.0), 40 => (3, 49.0, 9.0), 50 => (2, 900.0, 9.0))
    ok!("CAL: lexicographic max, tie -> smallest rho, reproducible", C.select_rho(tab) == 20 == C.select_rho(copy(tab)))
    ok!("CAL: all tied -> rho=10", C.select_rho(Dict(ρ => (0, 0.0, 1.0) for ρ in C.RHO_GRID)) == 10)
    ok!("band lock: DEV/EVAL/CAL seeds rejected while locked; other 73164xxx and r1.0 73163xxx always rejected",
        rejects(() -> C.make_streams(73164101, 1)) && rejects(() -> C.make_streams(73164401, 1)) &&
        rejects(() -> C.make_streams(73164701, 1)) && rejects(() -> C.make_streams(73164999, 1)) &&
        rejects(() -> C.make_streams(73163101, 1)))
    ok!("band sizes: CAL/DEV/EVAL N = 108 each, inside 73164xxx, disjoint",
        length(C.CAL_BAND) == length(C.DEV_BAND) == length(C.EVAL_BAND) == 108 &&
        all(b -> issubset(b, C.RESERVED), (C.CAL_BAND, C.DEV_BAND, C.EVAL_BAND)) &&
        isempty(intersect(C.CAL_BAND, C.DEV_BAND)) && isempty(intersect(C.DEV_BAND, C.EVAL_BAND)) && isempty(intersect(C.CAL_BAND, C.EVAL_BAND)))
    ok!("phenomenal_claim fixed at :not_certified", C.phenomenal_claim === :not_certified)

    u9_checks(RR)

    say("UNIT: ", TL.fail == 0 ? "PASS" : "FAIL", " (", TL.n - TL.fail, "/", TL.n, " checks, ", r4(time() - t0), " s)")
    TL.fail == 0
end

# ---- U9: r1.0 コアとの 0 差分・旧凍結の不変（読むだけ） ----
module R1Ref
include(joinpath(@__DIR__, "..", "at3b_continual_trace", "at3b_core.jl"))   # module AT3bCore（r1.0、読み込みのみ）
end
const C1 = R1Ref.AT3bCore
const BAND_NAMES = (:CAL_BAND, :DEV_BAND, :EVAL_BAND, :RESERVED, :OLD_RESERVED, :CAL_OPEN, :DEV_OPEN, :EVAL_OPEN)
bitsame(a, b) = a === b
bitsame(a::AbstractArray, b::AbstractArray) = size(a) == size(b) && all(i -> bitsame(a[i], b[i]), eachindex(a, b))
bitsame(a::Tuple, b::Tuple) = length(a) == length(b) && all(i -> bitsame(a[i], b[i]), eachindex(a))
const U9_FIELDS = (:alive, :surv, :E_end, :snaps, :TB, :TC, :d_open2, :d_max3, :d_s1, :writes, :occ, :upds)
function consts_of(M)
    filter(n -> isconst(M, n) && !(getfield(M, n) isa Union{Function,Type,Module}) && !startswith(string(n), "#") && n !== nameof(M),
           names(M; all = true))
end
function u9_checks(RR)
    say("U9: r1.0 core 0-diff audit (source, constants, 13-group bitwise runs on 700001) and r1.0 freeze intact")
    # U9-1a 原文: 新コアに許した書き換え（冒頭 3 行の注記・module 名・帯の定数・帯ロックの分岐）を r1.0 の文へ戻すと全文一致
    src1 = read(joinpath(R1_DIR, "at3b_core.jl"), String); src2 = read(joinpath(ROOT, "at3b_r2_core.jl"), String)
    body(s) = join(split(s, '\n')[4:end], '\n')
    back = replace(body(src2), "module AT3bR2Core" => "module AT3bCore",
        "const CAL_BAND = 73164701:73164808\nconst DEV_BAND = 73164101:73164208\nconst EVAL_BAND = 73164401:73164508\nconst RESERVED = 73164000:73164999\n" *
        "const OLD_RESERVED = 73163000:73163999   # r1.0 の帯（EVAL 73163201..36 未開封保護）、r2 では常時拒否\n" =>
        "const CAL_BAND = 73163901:73163936\nconst DEV_BAND = 73163101:73163136\nconst EVAL_BAND = 73163201:73163236\nconst RESERVED = 73163000:73163999\n",
        "        error(\"reserved 73164xxx seed outside CAL/DEV/EVAL: \$seed\")\n    elseif seed in OLD_RESERVED\n        error(\"r1.0 band 73163xxx is never used in r2: \$seed\")\n" =>
        "        error(\"reserved 73163xxx seed outside CAL/DEV/EVAL: \$seed\")\n")
    ok!("U9-1a source: r2 core == r1.0 core except the whitelisted header/module/band lines", back == body(src1))
    # U9-1b 定数: 帯以外の全定数が一致、帯の名前の集合は OLD_RESERVED の追加だけ
    n1, n2 = consts_of(C1), consts_of(C)
    common = setdiff(n1, BAND_NAMES)
    bad = filter(n -> !isequal(getfield(C1, n), getfield(C, n)), common)
    ok!("U9-1b constants: all $(length(common)) non-band constants equal to r1.0 (mismatch=$(bad))",
        isempty(bad) && setdiff(n2, n1) == [:OLD_RESERVED] && isempty(setdiff(n1, n2)) && length(common) > 30)
    ok!("U9-1b constants: r1.0 bands are the 73163xxx ones and r2 rejects them all",
        C1.RESERVED == C.OLD_RESERVED && all(b -> issubset(b, C.OLD_RESERVED), (C1.CAL_BAND, C1.DEV_BAND, C1.EVAL_BAND)) &&
        all(s -> rejects(() -> C.check_band(s)), (first(C1.CAL_BAND), first(C1.DEV_BAND), first(C1.EVAL_BAND), last(C1.EVAL_BAND))))
    # U9-1c 走行: 仮帯 700001（idx 1）の全 13 群が r1.0 とビット一致
    st1 = C1.make_streams(UNIT_SEEDS[1], 1)
    diffs = String[]
    for g in C.GROUPS
        a, b = RR[g][1], C1.run_agent(g, st1)
        fieldnames(typeof(a)) == fieldnames(typeof(b)) || push!(diffs, "$g:fields")
        for f in U9_FIELDS; bitsame(getfield(a, f), getfield(b, f)) || push!(diffs, "$g.$f"); end
        all(f -> bitsame(getfield(a, f), getfield(b, f)), fieldnames(typeof(a))) || push!(diffs, "$g:other")
    end
    ok!("U9-1c runs: 13 groups on 700001 bitwise equal to r1.0 on $(U9_FIELDS) and all other RunRes fields (diffs=$(diffs))", isempty(diffs))
    ok!("U9-1c runs: non-vacuous (L2L alive with snapshots, some writes and updates)",
        RR[:AT3B_L2L][1].alive && RR[:AT3B_L2L][1].snaps[2][1, 3] >= 0 && RR[:AT3B_L2L][1].writes > 0 && RR[:AT3B_L2L][1].upds > 0)
    # U9-2 旧凍結: freeze-at3b-continual-trace.txt の 4 項目の SHA-256 が今も一致
    nok, nent = 0, 0
    for line in split(read(R1_FREEZE, String), '\n')
        m = match(r"^([a-fA-F0-9]{64})\s+\*?(.+)$", line); m === nothing && continue
        nent += 1; p = joinpath(REPO, m[2])
        isfile(p) && lowercase(m[1]) == digest(p) && (nok += 1)
    end
    say("U9-2 r1.0 freeze: $nok/$nent OK")
    ok!("U9-2 r1.0 freeze intact: 4/4 OK", nok == nent == 4)
end

# ======================================================================
# CLI
# ======================================================================
function flush_log(name)
    mkpath(OUT)
    write(joinpath(OUT, name), String(take!(LOG)))
end
read_rho() = (p = joinpath(OUT, "cal_rho.txt"); isfile(p) || error("out/cal_rho.txt missing: run --mode cal first");
              ρ = parse(Int, strip(split(read(p, String), '=')[end])); ρ in C.RHO_GRID || error("bad rho"); ρ)

function mode_cal()
    fd = verify_freeze()
    mkpath(OUT)
    isfile(joinpath(OUT, "cal_rho.txt")) && error("out/cal_rho.txt exists: CAL already done")
    excl_stamp!(OUT, CAL_STARTED, "CAL_STARTED $fd\n")
    C.CAL_OPEN[] = true
    say("CAL ", first(C.CAL_BAND), "..", last(C.CAL_BAND), " SPLIT_WALLET rho grid ", collect(C.RHO_GRID), " freeze=", fd)
    tab = Dict{Int,Tuple{Int,Float64,Float64}}()
    for ρ in C.RHO_GRID
        v = run_band(C.CAL_BAND, ρ; groups = (:SPLIT_WALLET,), probes = false)[:SPLIT_WALLET]
        tab[ρ] = (count(x -> x.alive, v), medE(v), mean_([Float64(x.surv) for x in v]))
        say("rho=", ρ, " alive=", tab[ρ][1], " medE=", tab[ρ][2], " RMST=", r4(tab[ρ][3]))
    end
    ρs = C.select_rho(tab)
    say("rho_star = ", ρs, " (lexicographic max of (alive, median E_end, mean RMST), tie -> smallest rho)")
    write(joinpath(OUT, "cal_rho.txt"), "rho_star = $ρs\n")
    flush_log("cal.log")
    0
end
function mode_dev()
    fd = verify_freeze()
    ρs = read_rho()
    mkpath(OUT)
    unit_checks() || (say("VERDICT: AT3B_R2_DEV_REFUSED (unit failed, dev_started.stamp not taken)"); flush_log("dev_refused.log"); return 1)
    dev_lock!(OUT, fd)
    say("dev_started.stamp created (O_EXCL). DEV ", first(C.DEV_BAND), "..", last(C.DEV_BAND), " rho_star=", ρs, " freeze=", fd)
    C.DEV_OPEN[] = true
    t0 = time()
    R = run_band(C.DEV_BAND, ρs)
    say("DEV runs done in ", r4(time() - t0), " s")
    report(R)
    pass = judge(R; unit_ok = true)
    if pass
        write_dev_pass(OUT, fd)
        say("VERDICT: AT3B_R2_DEV_PASS (dev_pass.stamp issued)")
    else
        say("VERDICT: AT3B_R2_DEV_FAIL (dev_pass.stamp NOT issued; EVAL stays sealed)")
    end
    say("-- appendix (not a gate): c_base ±10% sensitivity on DEV --")
    for f in (0.9, 1.1)
        lo, hi = Int64(round(Int, C.C_BASE_LO * f)), Int64(round(Int, C.C_BASE_HI * f))
        S = run_band(C.DEV_BAND, ρs; groups = (:AT3B_L2L, :RANDOM_MEM_P03, :RANDOM_MEM_FIFO, :NAIVE_ONLINE, :SPLIT_WALLET), lo = lo, hi = hi, probes = false)
        for g in keys(S) |> collect |> sort
            say("c_base x", f, " (", lo, "/", hi, ") ", rpad(string(g), 18), " alive=", count(x -> x.alive, S[g]), " medE=", medE(S[g]),
                g === :AT3B_L2L ? "" : " L2L_wins=$(count(i -> S[:AT3B_L2L][i].E_end > S[g][i].E_end, eachindex(S[g])))")
        end
    end
    flush_log("dev.log")
    pass ? 0 : 1
end
function mode_eval()
    fd = verify_freeze()
    ρs = read_rho()
    isfile(joinpath(OUT, DEV_PASS)) || error("dev_pass.stamp missing: EVAL refused")
    unit_checks() || (say("VERDICT: AT3B_R2_EVAL_REFUSED (unit failed)"); flush_log("eval_refused.log"); return 1)
    eval_lock!(OUT, fd)
    say("eval_started.stamp created (O_EXCL). EVAL ", first(C.EVAL_BAND), "..", last(C.EVAL_BAND), " rho_star=", ρs, " freeze=", fd)
    C.EVAL_OPEN[] = true
    R = run_band(C.EVAL_BAND, ρs)
    report(R)
    pass = judge(R; unit_ok = true)
    say(pass ? "VERDICT: AT3B_R2_EVAL_PASS" : "VERDICT: AT3B_R2_EVAL_FAIL")
    flush_log("eval.log")
    pass ? 0 : 1
end
function main(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: run_at3b_r2.jl --mode unit|cal|dev|eval"); return 2)
    mode = args[i + 1]
    if mode == "unit"
        ok = unit_checks(); flush_log("unit.log"); return ok ? 0 : 1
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
