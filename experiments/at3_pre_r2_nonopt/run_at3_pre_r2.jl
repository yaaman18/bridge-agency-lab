# Stage AT3 Step -1 r2（S-AT3-PRE-R2-NONOPT 確定版 r2.0、承認 #155、r3 禁止）: --mode unit（U1〜U6）/ dev / eval（/ sha_probe は U1 の子プロセス用）。
# r1.0 の run_at3_pre.jl を継承し、仕様 §3 の U3（位相全単射・6 ブロック均衡・4 周期一意・EXT(70)/COST_DRAIN の位相共用）と
# U5（r1.0 コアのホワイトリスト差分・TOML 据え置き節の 0 差分・正規凍結 27 件 145 項目）、診断 ext140_lockon_count を足した。
# unit は CAL 73161901..36 と校正シード 12345 だけを走らせ、DEV 73161101..36・EVAL 73161201..36 は走行関数の帯ロックで拒否する。
using SHA, Printf, TOML
include("at3_pre_r2_core.jl")
using .AT3PreR2Core
const C = AT3PreR2Core
const ROOT = @__DIR__
const REPO = dirname(dirname(ROOT))
const FILES = ("at3_pre_r2_core.jl", "run_at3_pre_r2.jl", "at3_pre_r2_predictions.toml")
const SPEC = normpath(joinpath(REPO, C.config["meta"]["spec"]))
const FREEZE = normpath(joinpath(ROOT, "..", C.config["meta"]["freeze"]))
const DEV_STAMP, EVAL_STAMP = "dev_pass.stamp", "eval_started.stamp"
const DEV_STARTED_STAMP = "dev_started.stamp"
const GATES = C.config["gates"]
const NT = C.config["nontrivial"]
const SEEDS = C.config["seeds"]
const WORLDS = C.WORLDS
const OVERRIDE_LABELS = (:Z_DEFICIT, :Z_SURPLUS, :COMB_TRIGGER, :EXT_40, :EXT_70, :EXT_100, :EXT_140, :EXT_YOKED_COUNT, :EXT_ORACLE_T1)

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
        any(base -> normpath(joinpath(base, m[2])) == path, (ROOT, dirname(ROOT), REPO)) || error("path mismatch")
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
# O_CREAT|O_EXCL で OS が原子的に新規作成（既存なら EEXIST）。isfile→write の競合窓を持たない
function excl_stamp!(dir, name, body)
    io = try
        Base.Filesystem.open(joinpath(dir, name), Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644)
    catch err
        err isa Base.IOError && err.code == Base.UV_EEXIST && error("$name exists: already started")
        rethrow()
    end
    try
        write(io, body)
    finally
        close(io)
    end
    true
end
eval_lock!(dir, fdig) = (eval_check(dir, fdig); excl_stamp!(dir, EVAL_STAMP, "EVAL_STARTED " * fdig * "\n"))
# --mode dev の関門: eval_started.stamp が無いこと（EVAL 開封後に DEV をやり直さない）
dev_check(dir) = (isfile(joinpath(dir, EVAL_STAMP)) && error("eval_started.stamp exists: EVAL already started"); true)
# DEV は 1 回限り: dev_started.stamp を O_EXCL で取る（失敗後も残るので再実行不可）
dev_lock!(dir, fdig) = (dev_check(dir); excl_stamp!(dir, DEV_STARTED_STAMP, "DEV_STARTED " * fdig * "\n"))
write_dev_stamp(dir, fdig) = write(joinpath(dir, DEV_STAMP), "DEV_PASS " * fdig * "\n")

median_(v) = (s = sort(Float64.(v)); n = length(s); n == 0 ? NaN : isodd(n) ? s[(n+1)÷2] : (s[n÷2] + s[n÷2+1]) / 2)
mean_(v) = isempty(v) ? NaN : sum(Float64.(v)) / length(v)
function cp_upper(k, n, α)
    k >= n && return 1.0
    cdf(p) = sum(binomial(n, i) * p^i * (1 - p)^(n - i) for i in 0:k)
    lo, hi = 0.0, 1.0
    for _ in 1:200
        mid = (lo + hi) / 2
        cdf(mid) > α ? (lo = mid) : (hi = mid)
    end
    (lo + hi) / 2
end

# ---- 指紋（U1 の別プロセス SHA-256 一致） ----
function fingerprint(seed)
    c, rw = C.run_seed(seed)
    io = IOBuffer()
    write(io, c.seed, c.idx, c.perm..., c.T_shift, c.phase)
    foreach(a -> write(io, a), C.crn_arrays(c))
    for world in WORLDS, l in C.LABELS
        r = rw[world][l]
        write(io, r.endE, r.E_env, r.E_diss, r.ops, r.surv, r.Eb, r.acts, UInt8.(r.alt_mask), UInt8.(r.drained), UInt8.(r.drain_skipped),
              r.n_entries, r.n_alt_steps, r.alt_obs_cost, r.zero_dq, r.skipped_all_tied, r.tie0_events, r.tie_eps_events,
              r.tie_overrides, r.live_steps, r.chose_B, r.chose_C)
    end
    bytes2hex(sha256(take!(io)))
end
sha_child(seeds) = readlines(`$(Base.julia_cmd()) --startup-file=no $(joinpath(ROOT, FILES[2])) --mode sha_probe $(string.(seeds))`)

# COST_DRAIN の追加散逸が EXT_PERIODIC(70) の実 ALT_PROBE 実行ステップ（生存かつ E_body > c_obs）と完全整合するか
# 支払／見送りのマスクは、直前残高と通常観測費から独立に再構成して突き合わせる（Codex P5）
function drain_consistent(rw)
    ext, d, o = rw[:EXT_70].alt_mask, rw[:COST_DRAIN], rw[:OPTIMIZER]
    exp_drained, exp_skipped = falses(C.T), falses(C.T)
    for t in 1:min(d.surv, C.T)
        ext[t] || continue
        Eprev = t == 1 ? Int64(C.E_init) : d.Eb[t-1]
        after_obs = Eprev - (d.acts[t] >= 1 ? C.c_obs : Int64(0))
        after_obs > C.c_obs ? (exp_drained[t] = true) : (exp_skipped[t] = true)
    end
    d.drained == exp_drained && d.drain_skipped == exp_skipped || return false
    # 最初の追加散逸の前までは OPTIMIZER と同一の行動・残高（通常 OPTIMIZER 行動であること）
    f = findfirst(d.drained)
    upto = f === nothing ? min(d.surv, o.surv) : f - 1
    d.acts[1:upto] == o.acts[1:upto] && d.Eb[1:upto] == o.Eb[1:upto] || return false
    d.alt_mask == falses(C.T) && d.n_alt_steps == 0
end

const CALIB_RUNS = Dict{Int,Any}()
calib_runs(seed) = get!(() -> C.run_seed(seed), CALIB_RUNS, seed)
const U_RESULTS = Dict{String,Bool}()
ok!(name, cond) = (U_RESULTS[name] = cond; @printf("  %-58s %s\n", name, cond ? "OK" : "FAIL"); cond)

# ---- U1: 物理保存・再現性・CRN 整合 ----
function u1()
    println("U1: conservation / CRN / separate-process SHA-256")
    seeds = Int.(SEEDS["sha_seeds"])
    allc = true; ncons = 0; nops = 0; crn_ok = true; init_ok = true
    for s in seeds
        c1, c2 = C.gen_crn(s), C.gen_crn(s)
        crn_ok &= all(a == b for (a, b) in zip(C.crn_arrays(c1), C.crn_arrays(c2)))
        h0 = sha256(reduce(vcat, [reinterpret(UInt8, collect(a)) for a in C.crn_arrays(c1)]))
        c, rw = calib_runs(s)
        h1 = sha256(reduce(vcat, [reinterpret(UInt8, collect(a)) for a in C.crn_arrays(c)]))
        crn_ok &= h0 == h1
        ref = rw[:W00][:OPTIMIZER].Eb[1:C.T_init]
        for world in WORLDS, l in C.LABELS
            r = rw[world][l]
            allc &= r.endE + r.E_env + r.E_diss === C.TOTAL && r.ops > 0
            ncons += 1; nops += r.ops
            init_ok &= r.Eb[1:C.T_init] == ref        # 初期同定 12 試行は全群・全世界で同一（共通 CRN の共通消費）
        end
    end
    ok!("conservation === 0 on $(ncons) runs ($(nops) wallet ops)", allc)
    ok!("CRN regenerated identical and unmutated after all runs", crn_ok)
    ok!("T_init trajectories identical over 4 worlds x 14 runs", init_ok)
    w = C.Wallet(); w.E_body += 1
    ok!("negative control: broken wallet rejected", rejects(() -> C.assert_conserved!(w)))
    w2 = C.Wallet(); w2.E_env += w2.E_body - C.c_obs; w2.E_body = C.c_obs
    ok!("negative control: unaffordable optional cost rejected", C.assert_conserved!(w2).ops == 1 && rejects(() -> C.pay_opt!(w2, C.c_obs)))
    parent = [fingerprint(s) for s in seeds]
    ch1, ch2 = sha_child(seeds), sha_child(seeds)
    for (s, h) in zip(seeds, parent)
        @printf("    sha %-9d %s\n", s, h)
    end
    ok!("SHA-256 parent == child#1 == child#2", parent == ch1 == ch2 && length(unique(parent)) == length(seeds))
end

# ---- U2: 計画器への状態漏洩 0（型・静的ソース・偽ソース・動的反事実） ----
const FORBIDDEN = r"\b(z_def|z_sur|latched|latch_ch|latch_rem|cd_rem|prev_net_loss|cycle_ptr|cands_tried|sur_cnt|OrderState|Agent|st)\b"
function fbody(src::AbstractString, name::AbstractString)
    lines = split(src, '\n')
    i = findfirst(l -> startswith(l, "function $name("), lines)
    i === nothing && error("function $name not found")
    j = findnext(l -> l == "end", lines, i)
    j === nothing && error("end of $name not found")
    join(lines[i:j], '\n')
end
static_clean(body::AbstractString) = !occursin(FORBIDDEN, body)
bits(Q) = map(x -> reinterpret(UInt64, x), Q)
same_out(a, b) = bits(a[1]) == bits(b[1]) && bits(a[2]) == bits(b[2]) && a[3] == b[3] && a[4] == b[4] && a[5] == b[5]
leaky_view(ag) = C.PlannerInput((ag.est.phat[1] + 1e-6 * ag.st.z_def, ag.est.phat[2], ag.est.phat[3]), ag.w.E_body, C.c_obs, C.Y, C.D, C.K)
function counterfactual(view)
    diffs = Ref(0); checks = Ref(0)
    probe = function (t, ag, out)
        base = C.plan_action(view(ag))
        same_out(base, out) || (diffs[] += 1)
        for zd in (Int64(0), C.z_cap), zs in (Int64(0), C.z_cap), lt in (false, true)
            st = deepcopy(ag.st); st.z_def = zd; st.z_sur = zs; st.latched = lt
            ag2 = C.Agent(deepcopy(ag.est), deepcopy(ag.w), st)
            same_out(C.plan_action(view(ag2)), base) || (diffs[] += 1)
            checks[] += 1
        end
    end
    for s in Int.(SEEDS["sha_seeds"])
        C.run_seed(s; probe = probe)
    end
    diffs[], checks[]
end
function u2()
    println("U2: planner leakage audit (type / static / fake source / dynamic counterfactual)")
    fn = fieldnames(C.PlannerInput)
    ok!("PlannerInput fields = (phat, E_body, c_obs, Y, D, K)", fn == (:phat, :E_body, :c_obs, :Y, :D, :K) && !any(f -> occursin(FORBIDDEN, string(f)), fn))
    ms = methods(C.plan_action)
    ok!("plan_action has exactly one method (::PlannerInput)", length(ms) == 1 && first(ms).sig == Tuple{typeof(C.plan_action),C.PlannerInput})
    src = read(joinpath(ROOT, FILES[1]), String)
    ok!("source defines plan_action once", count("function plan_action(", src) == 1)
    body = fbody(src, "plan_action")
    ok!("static scan of plan_action body: forbidden identifiers 0", static_clean(body))
    pv = match(r"planner_view\(ag::Agent\) = (.+)", src)
    ok!("planner_view reads only est.phat / w.E_body / constants", pv !== nothing && !occursin(r"\bst\b|ag\.st|z_def|z_sur|latch", pv[1]))
    fake = "function plan_action(inp::PlannerInput)\n    q = inp.phat[1] - z_def\n    q\nend\n"
    fake2 = "function plan_action(inp::PlannerInput)\n    latched && return 0\n    1\nend\n"
    ok!("negative control: fake planner reading z_def is flagged", !static_clean(fbody(fake, "plan_action")))
    ok!("negative control: fake planner reading latched is flagged", !static_clean(fbody(fake2, "plan_action")))
    d, n = counterfactual(C.planner_view)
    @printf("    dynamic counterfactual: %d diffs / %d checks (2 seeds x 4 worlds x 14 runs x all t > T_init x 8 extremes)\n", d, n)
    ok!("dynamic counterfactual: 0 diffs", d == 0 && n > 100_000)
    dl, _ = counterfactual(leaky_view)
    ok!("negative control: leaky view is detected ($(dl) diffs)", dl > 0)
end

# ---- r2 の位相割当の監査（U3）と診断 ext140_lockon_count ----
rank_bijective(rank) = sort([rank(i) for i in 1:36]) == collect(0:35) &&
    all(begin r = rank(i); s = mod(r, 6); q = div(r, 6); (mod(q - s, 6) + 1, s + 1) == (C.perm_idx(i), C.shift_idx(i)) end for i in 1:36)
rank_blocks_balanced(rank) =
    all(k -> sort([div(rank(i), 6) for i in 1:36 if C.shift_idx(i) == k]) == collect(0:5), 1:6) &&
    all(k -> sort([div(rank(i), 6) for i in 1:36 if C.perm_idx(i) == k]) == collect(0:5), 1:6)
# 同一シード内で CRN の位相・EXT_PERIODIC(70) の突入時刻・COST_DRAIN の追加散逸マスクが同じ phase_ext(idx, 70) を参照するか。
# EXT の上書きステップは alt_mask で連続するので、その立ち上がりは必ず突入（発火）時刻。shift は負例用の位相ずらし。
# sha_seeds（idx = 1、位相 0）に非零位相の CAL シード 73161908（idx = 8、phase_rank 13、phase_70 = 25）を足す（Codex P4）
const PHASE_SEEDS = vcat(Int.(SEEDS["sha_seeds"]), 73161908)
function phase_share_ok(shift::Int = 0; seeds = PHASE_SEEDS)
    good = true; n = 0
    for s in seeds
        c, rw = calib_runs(s)
        ph = C.phase_ext(c.idx, C.P_ext_main) + shift
        good &= c.phase == C.phase_ext(c.idx, C.P_ext_main) && c.P == C.P_ext_main
        for world in WORLDS
            m = rw[world][:EXT_70].alt_mask
            ups = [t for t in 1:C.T if m[t] && (t == 1 || !m[t-1])]
            good &= all(t -> C.ext_fires(t, ph, C.P_ext_main), ups) && length(ups) <= rw[world][:EXT_70].n_entries
            d = rw[world][:COST_DRAIN]
            good &= (d.drained .| d.drain_skipped) == (m .& [t <= d.surv for t in 1:C.T])
            n += length(ups)
        end
    end
    good, n
end
# EXT_140 の切替後初回発火 min{t > T_shift : ext_fires(t, phase_140, 140)} が [T_shift + 1, T_shift + 45] に入るシード数（関門・予測項目外）
lockon(T_shift, phase) = (t = findfirst(t -> t > T_shift && C.ext_fires(t, phase, 140), 1:C.T); t !== nothing && t <= T_shift + 45)
lockon_count(idxs, phasef = i -> C.phase_ext(i, 140)) = count(i -> lockon(C.T_shift_of(i), phasef(i)), idxs)
function diag_lockon()
    for (name, band) in (("CAL", C.CAL_BAND), ("DEV", C.DEV_BAND), ("EVAL", C.EVAL_BAND))
        @printf("    diagnostic %s: ext140_lockon_count = %d/36 (r1.0 rule mod(idx - 1, 140) on the same strata: %d/36)\n",
                name, lockon_count(C.band_idx.(collect(band))), lockon_count(C.band_idx.(collect(band)), i -> mod(i - 1, 140)))
    end
end

# ---- U3: 6×6 層別均衡・位相決定則・ΔQ>0・COST_DRAIN 同時刻整合 ----
function u3()
    println("U3: 6x6 balance / phase rule / zero_dq / COST_DRAIN alignment")
    tab = C.config["layout"]["table"]
    bal = true
    for (name, band) in (("CAL", C.CAL_BAND), ("DEV", C.DEV_BAND), ("EVAL", C.EVAL_BAND))
        idxs = C.band_idx.(collect(band))
        bal &= idxs == collect(1:36)
        cells = Set((C.perm_idx(i), C.T_shift_of(i)) for i in idxs)
        bal &= length(cells) == 36 && all(p -> count(i -> C.perm_idx(i) == p, idxs) == 6, 1:6) &&
               all(ts -> count(i -> C.T_shift_of(i) == ts, idxs) == 6, C.T_SHIFTS)
        bal &= all(C.phase_ext(i, P) == div(C.phase_rank(i) * P, 36) && 0 <= C.phase_ext(i, P) < P for i in idxs, P in C.P_ext_sweep)
    end
    ok!("CAL/DEV/EVAL: 36 cells (6 perms x 6 T_shift) once each, phase rule", bal)
    # r2: phase_rank は 0..35 の全単射で、各 T_shift 層・各 perm 層の 6 本がランクの 6 ブロック 0..5 に各 1 本（逆写像でも照合）
    ok!("phase_rank(1..36) is a bijection onto 0..35 (inverse map checked)", rank_bijective(C.phase_rank))
    ok!("phase_rank: each T_shift / perm stratum hits blocks 0..5 once", rank_blocks_balanced(C.phase_rank))
    ok!("phase_ext: 36/36 distinct for each P in (40, 70, 100, 140)", all(P -> length(unique(C.phase_ext(i, P) for i in 1:36)) == 36, C.P_ext_sweep))
    ok!("negative control: r1.0 rule mod(idx - 1, P) / identity rank are flagged",
        !rank_blocks_balanced(i -> i - 1) && length(unique(div(mod(i - 1, 140) * 6, 140) for i in 1:36)) < 6)
    ph = phase_share_ok()
    ok!("calib seeds: CRN / EXT(70) entries / COST_DRAIN share phase_ext(idx, 70) ($(ph[2]) entries)", ph[1] && ph[2] > 0)
    ok!("negative control: EXT(70) entries off by one phase are rejected", !phase_share_ok(1)[1])
    c8 = calib_runs(73161908)[1]
    ph8 = phase_share_ok(; seeds = [73161908])
    ok!("nonzero phase: CAL 73161908 (idx $(c8.idx), rank $(C.phase_rank(c8.idx)), phase $(c8.phase)) shares phase 25 ($(ph8[2]) entries)",
        c8.idx == 8 && C.phase_rank(8) == 13 && c8.phase == C.phase_ext(8, C.P_ext_main) == 25 && ph8[1] && ph8[2] > 0)
    ok!("negative control: 73161908 checked against phase 0 is rejected", !phase_share_ok(-25; seeds = [73161908])[1])
    diag_lockon()
    tab_ok = length(tab) == 36 && all(tab[i] == Any[i, C.perm_idx(i), collect(C.PERMS[C.perm_idx(i)]), C.T_shift_of(i),
                                                    (C.phase_ext(i, P) for P in C.P_ext_sweep)...] for i in 1:36)
    ok!("TOML seed table matches the deterministic rule", tab_ok)
    zdq = 0; nalt = 0; dr = true; ndrain = 0
    for s in Int.(SEEDS["sha_seeds"])
        _, rw = calib_runs(s)
        for world in WORLDS
            zdq += sum(rw[world][l].zero_dq for l in OVERRIDE_LABELS)
            nalt += sum(rw[world][l].n_alt_steps for l in OVERRIDE_LABELS)
            dr &= drain_consistent(rw[world]); ndrain += count(rw[world][:COST_DRAIN].drained)
        end
    end
    ok!("calib seeds: zero_dq === 0 over $(nalt) override steps", zdq === 0 && nalt > 0)
    ok!("calib seeds: COST_DRAIN aligned with EXT(70) ALT_PROBE ($(ndrain) drains)", dr && ndrain > 0)
    # 負例: 支払可能だった最後の追加散逸を drain_skipped へ偽装（和集合・初回位置・前半一致は変わらない）
    _, rw0 = calib_runs(first(Int.(SEEDS["sha_seeds"])))
    w0 = findfirst(w -> count(rw0[w][:COST_DRAIN].drained) >= 2, WORLDS)
    neg = w0 !== nothing && let rw = rw0[WORLDS[w0]], d = rw[:COST_DRAIN], t = findlast(d.drained)
        dr2, sk2 = copy(d.drained), copy(d.drain_skipped); dr2[t] = false; sk2[t] = true
        fake = merge(rw, Dict(:COST_DRAIN => merge(d, (drained = dr2, drain_skipped = sk2))))
        drain_consistent(rw) && !drain_consistent(fake)
    end
    ok!("negative control: payable drain faked as skipped is rejected", neg)
    # クールダウン境界（Codex P7）: 減算はステップ冒頭の cd_tick! だけ。blocked は fire_cond の cd_rem == 0 条件の否定
    cdok = true
    for g in (:Z_DEFICIT, :Z_SURPLUS)
        cd = C.cooldown_of(g)
        st = C.OrderState(); C.end_latch!(st, g)                       # ステップ t の結果観測後に終了
        post = [(C.cd_tick!(st); st.cd_rem != 0) for _ in 1:cd]          # t+1..t+cd
        st = C.OrderState(); C.cd_tick!(st); C.end_latch!(st, g)         # ステップ t の行動選択前に解除
        pre = [st.cd_rem != 0; [(C.cd_tick!(st); st.cd_rem != 0) for _ in 1:cd]]   # t..t+cd
        cdok &= cd > 1 && post == [trues(cd - 1); false] && pre == [trues(cd); false]
    end
    ok!("cooldown boundary: post-result end blocks cd-1, pre-action release blocks cd", cdok)
end

# ---- U4: O_EXCL 排他・dev_pass.stamp・帯ロック・凍結照合器 ----
function u4()
    println("U4: O_EXCL lock / dev_pass.stamp / band lock / manifest verifier")
    mktempdir() do dir
        fd = "f"^64
        ok!("eval rejected without dev_pass.stamp", rejects(() -> eval_lock!(dir, fd)))
        write(joinpath(dir, DEV_STAMP), "DEV_PASS " * "0"^64 * "\n")
        ok!("eval rejected with wrong-SHA dev_pass.stamp", rejects(() -> eval_lock!(dir, fd)))
        write_dev_stamp(dir, fd)
        ok!("eval lock acquired with matching dev_pass.stamp", eval_lock!(dir, fd) && isfile(joinpath(dir, EVAL_STAMP)))
        ok!("second eval lock rejected (O_EXCL)", rejects(() -> eval_lock!(dir, fd)))
        raw = try
            Base.Filesystem.open(joinpath(dir, EVAL_STAMP), Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644)
            false
        catch err
            err isa Base.IOError && err.code == Base.UV_EEXIST
        end
        ok!("raw O_CREAT|O_EXCL returns EEXIST", raw)
        ok!("dev rejected after EVAL started", rejects(() -> dev_check(dir)) && rejects(() -> dev_lock!(dir, fd)))
    end
    mktempdir() do dir
        fd = "f"^64
        ok!("dev lock acquired once (dev_started.stamp)", dev_lock!(dir, fd) && isfile(joinpath(dir, DEV_STARTED_STAMP)))
        ok!("second dev lock rejected (after failure / concurrent)", rejects(() -> dev_lock!(dir, fd)))
        raw = try
            Base.Filesystem.open(joinpath(dir, DEV_STARTED_STAMP), Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644)
            false
        catch err
            err isa Base.IOError && err.code == Base.UV_EEXIST
        end
        ok!("raw O_CREAT|O_EXCL on dev_started.stamp returns EEXIST", raw)
    end
    ok!("DEV band locked in unit mode", !C.DEV_OPEN[] && rejects(() -> C.gen_crn(first(C.DEV_BAND))) && rejects(() -> C.gen_crn(last(C.DEV_BAND))))
    ok!("EVAL band locked in unit mode", !C.EVAL_OPEN[] && rejects(() -> C.gen_crn(first(C.EVAL_BAND))) && rejects(() -> C.gen_crn(last(C.EVAL_BAND))))
    fake = C.CRN(first(C.EVAL_BAND), 1, (1, 2, 3), 120, 0, 70, ones(Int, C.T), zeros(C.T), zeros(C.T), ones(Int, C.T), ones(Int, C.T), ones(Int, C.T))
    ok!("run_group rejects an EVAL seed CRN", rejects(() -> C.run_group(fake, :W11, :Z_DEFICIT)))
    ok!("unregistered seed rejected", rejects(() -> C.gen_crn(500001)))
    manifest = join((digest(joinpath(ROOT, f)) * "  experiments/at3_pre_r2_nonopt/" * f for f in FILES), "\n")
    ok!("manifest without spec rejected", rejects(() -> verify_manifest(manifest)))
    full = manifest * "\n" * digest(SPEC) * "  " * relpath(SPEC, REPO)
    ok!("full 4-file manifest verified", verify_manifest(full) == 4)
    ok!("tampered digest rejected", rejects(() -> verify_manifest(replace(full, digest(SPEC) => "0"^64))))
    ok!("duplicate entry rejected", rejects(() -> verify_manifest(full * "\n" * split(full, '\n')[1])))
end

# ---- U5: 既存凍結マニフェストの無傷・定数照合 ----
# 既存の正規凍結マニフェスト 27 件（明示固定、計 145 項目。r1.0 の 26 件 141 項目＋freeze-at3-pre-nonopt.txt 4 項目）
const LEGACY_FREEZES = (
    ("freeze-ubm-0a.txt", 4), ("freeze-ubm-0b.txt", 6), ("freeze-ubm-1a.txt", 4), ("freeze-ubm-1a-r2.txt", 4), ("freeze-ubm-1a-r3.txt", 4),
    ("freeze-ubm-1b.txt", 6), ("freeze-ubm-2.txt", 7), ("freeze-ubm-2r2.txt", 8), ("freeze-ubm-3-dev.txt", 9), ("freeze-ubm-4-dev.txt", 9),
    ("freeze-ubm-4r2-dev.txt", 9), ("freeze-ubm-4r3-dev.txt", 9), ("freeze-ubm-4r3-eval.txt", 10),
    ("freeze-aue-u1.txt", 4), ("freeze-aue-u1r2.txt", 4), ("freeze-aue-u1v2.txt", 4), ("freeze-aue-u1v3.txt", 4), ("freeze-aue-u1v3r2.txt", 4),
    ("freeze-aue-u1v4.txt", 4),
    ("freeze-at1-pre.txt", 4), ("freeze-at1-pre-r2.txt", 4), ("freeze-at1-single-wallet.txt", 4), ("freeze-at1-r2-single-wallet.txt", 4),
    ("freeze-at2-pre-cpc.txt", 4), ("freeze-at2-single-wallet.txt", 4), ("freeze-at2-r2-single-wallet.txt", 4),
    ("freeze-at3-pre-nonopt.txt", 4))
const LEGACY_TOTAL = 145

# r1.0 との機械比較（仕様 §3-2）。コアは空行と行頭 # のコメント行を除いた行列で比べ、ホワイトリストの行（module・config・
# 3 帯・phase_rank・phase_ext）を両側から抜いた残りが完全一致し、かつ新側のホワイトリスト行が仕様の文字列と完全一致することを要する
const R1_DIR = joinpath(REPO, "experiments", "at3_pre_nonopt")
const R1_CORE, R1_TOML = joinpath(R1_DIR, "at3_pre_core.jl"), joinpath(R1_DIR, "at3_pre_predictions.toml")
const WL_PREFIX = ("module ", "const config = TOML.parsefile", "const CAL_BAND =", "const DEV_BAND =", "const EVAL_BAND =",
                   "phase_rank(idx::Int) =", "phase_ext(idx::Int, P::Int) =")
const WL_R2 = ["module AT3PreR2Core", "const config = TOML.parsefile(joinpath(@__DIR__, \"at3_pre_r2_predictions.toml\"))",
               "const CAL_BAND = 73161901:73161936", "const DEV_BAND = 73161101:73161136", "const EVAL_BAND = 73161201:73161236",
               "phase_rank(idx::Int) = 6 * mod((perm_idx(idx) - 1) + (shift_idx(idx) - 1), 6) + (shift_idx(idx) - 1)",
               "phase_ext(idx::Int, P::Int) = div(phase_rank(idx) * P, 36)"]
code_lines(src) = [l for l in split(src, '\n') if !isempty(strip(l)) && !startswith(lstrip(l), "#")]
is_wl(l) = any(p -> startswith(l, p), WL_PREFIX)
# ブロックコメントは行頭 # の除外をすり抜けて実行行を無効化できるので、新側に #= / =# があれば拒否する（Codex P1）。
# 比較は位置対応: 新側で唯一の追加行 phase_rank は phase_ext の直前にだけ置けて、それを抜くと行数が同じになり、
# 各位置で旧側がホワイトリスト行なら新側も同じ位置でホワイトリスト行、そうでなければ完全一致
function core_whitelist_ok(old, new)
    (occursin("#=", new) || occursin("=#", new)) && return false
    o, n = code_lines(old), code_lines(new)
    k = findall(l -> startswith(l, WL_PREFIX[6]), n)
    (count(is_wl, o) == 6 && !any(l -> startswith(l, WL_PREFIX[6]), o) && length(k) == 1 && k[1] < length(n) &&
        startswith(n[k[1]+1], WL_PREFIX[7]) && filter(is_wl, n) == WL_R2) || return false
    n = deleteat!(copy(n), k[1])
    length(o) == length(n) && all(is_wl(o[i]) ? is_wl(n[i]) : o[i] == n[i] for i in eachindex(o))
end
# 据え置き節は解析結果と原文（[constants] 節、[gates] から末尾まで）の両方で一致を要する
function toml_block(src, head, stop)
    i = findfirst("\n" * head * "\n", src); i === nothing && return nothing
    j = stop === nothing ? nothing : findnext("\n" * stop * "\n", src, last(i))
    src[first(i):(j === nothing ? lastindex(src) : first(j))]
end
function toml_frozen_ok(old, new)
    a, b = TOML.parse(old), TOML.parse(new)
    all(k -> a[k] == b[k], ("constants", "gates", "nontrivial")) &&
        a["predictions"]["dev"] == b["predictions"]["dev"] && a["predictions"]["eval"] == b["predictions"]["eval"] &&
        toml_block(old, "[constants]", "[seeds]") == toml_block(new, "[constants]", "[seeds]") !== nothing &&
        toml_block(old, "[gates]", nothing) == toml_block(new, "[gates]", nothing) !== nothing
end

# expect_unfrozen: --mode unit だけ AT3 凍結の未作成を確かめる（dev / eval は凍結済みが前提。Codex P1）
function u5(; expect_unfrozen::Bool = true)
    println("U5: existing freeze manifests intact / constants / bands")
    exp = joinpath(REPO, "experiments")
    total = 0; good = 0
    allok = length(LEGACY_FREEZES) == 27 && sum(last, LEGACY_FREEZES) == LEGACY_TOTAL
    for (f, nexp) in LEGACY_FREEZES
        p = joinpath(exp, f)
        isfile(p) || (@printf("    %-40s MISSING\n", f); allok = false; continue)
        lines = [m for m in (match(r"^([a-f0-9]{64})\s+\*?(.+)$", strip(l)) for l in split(read(p, String), '\n')) if m !== nothing]
        base = all(m -> isfile(joinpath(REPO, m[2])), lines) ? REPO : exp
        out = read(ignorestatus(Cmd(`shasum -a 256 -c $p`; dir = base)), String)
        nok = count(l -> endswith(l, ": OK"), split(out, '\n'))
        nat = count(m -> isfile(joinpath(base, m[2])) && digest(joinpath(base, m[2])) == m[1], lines)
        fine = length(lines) == nexp && nok == nat == nexp && !occursin("FAILED", out)
        @printf("    %-40s %d/%d OK (expected %d)\n", f, nok, length(lines), nexp)
        total += length(lines); good += nok; allok &= fine
    end
    ok!("shasum -a 256 -c on $(length(LEGACY_FREEZES)) legacy manifests: $(good)/$(LEGACY_TOTAL) OK", allok && good == total == LEGACY_TOTAL)
    expect_unfrozen && ok!("AT3 freeze not yet created (unit mode)", !isfile(FREEZE))
    k = C.config["constants"]
    cmp = all(k[string(n)] == getfield(C, n) for n in (:K, :T, :T_init, :E_env_init, :E_init, :E_diss_init, :TOTAL, :Y, :D, :c_obs, :c_low,
          :c_high, :pA, :pB, :alpha_p, :alpha_err, :L_max, :z_num, :z_den, :z_cap, :z_def_hi, :z_def_lo, :def_cd, :sur_E, :z_sur_hi,
          :z_sur_lo, :sur_cd, :P_ext_main, :eps_tie_near)) && Tuple(k["P_ext_sweep"]) == C.P_ext_sweep &&
          C.E_env_init + C.E_init + C.E_diss_init == C.TOTAL
    ok!("TOML [constants] == core constants", cmp)
    S = SEEDS
    bands = (S["cal_start"]:S["cal_end"], S["dev_start"]:S["dev_end"], S["eval_start"]:S["eval_end"])
    ok!("bands match core, 36 each, disjoint, outside old/probe bands",
        bands == (C.CAL_BAND, C.DEV_BAND, C.EVAL_BAND) && all(b -> length(b) == 36, bands) &&
        all(isdisjoint(bands[i], bands[j]) for i in 1:3 for j in i+1:3) &&
        all(b -> isdisjoint(b, 73150000:73159999) && isdisjoint(b, 73160000:73160999) && isdisjoint(b, 500001:500500) && !(S["calib_seed"] in b), bands))
    ok!("r1.0 core vs r2 core: non-comment diff only on whitelist lines", core_whitelist_ok(read(R1_CORE, String), read(joinpath(ROOT, FILES[1]), String)))
    newsrc = read(joinpath(ROOT, FILES[1]), String)
    ok!("negative control: extra logic change / altered whitelist line are flagged",
        !core_whitelist_ok(read(R1_CORE, String), replace(newsrc, "const K = 10" => "const K = 11")) &&
        !core_whitelist_ok(read(R1_CORE, String), replace(newsrc, "div(phase_rank(idx) * P, 36)" => "div(phase_rank(idx) * P, 35)")) &&
        !core_whitelist_ok(read(R1_CORE, String), newsrc * "\nfoo() = 1\n"))
    r1c = read(R1_CORE, String)
    nl = [String(l) for l in split(newsrc, '\n')]
    ix = findfirst(l -> strip(l) == "const K = 10", nl)
    blk = ix === nothing ? newsrc : join(vcat(nl[1:ix-1], "#=", nl[ix], "# =#", nl[ix+1:end]), '\n')
    cl = code_lines(newsrc); jn = findfirst(!is_wl, cl); jm = findnext(!is_wl, cl, jn + 1)
    sw = replace(newsrc, cl[jn] => "\0SWAP\0", count = 1); sw = replace(sw, cl[jm] => cl[jn], count = 1); sw = replace(sw, "\0SWAP\0" => cl[jm], count = 1)
    ok!("negative control: #= ... # =# block-commented line / bare =# / moved lines / moved phase_rank are flagged",
        ix !== nothing && !core_whitelist_ok(r1c, blk) && !core_whitelist_ok(r1c, newsrc * "\n# x =#\n") &&
        sw != newsrc && !core_whitelist_ok(r1c, sw) && !core_whitelist_ok(r1c, replace(newsrc, WL_R2[6] * "\n" => "", count = 1) * "\n" * WL_R2[6] * "\n"))
    r1t, r2t = read(R1_TOML, String), read(joinpath(ROOT, FILES[3]), String)
    ok!("r1.0 TOML vs r2 TOML: constants/gates/nontrivial/predictions.dev/eval 0 diff", toml_frozen_ok(r1t, r2t))
    ok!("negative control: a changed prediction value is flagged", !toml_frozen_ok(r1t, replace(r2t, "k_fail_max = 2" => "k_fail_max = 3")))
    kf = "k_fail = { op = \"<=\", value = 2,"; kf3 = replace(kf, "value = 2" => "value = 3")
    idev, ievl = findfirst("\n[predictions.dev]\n", r2t), findfirst("\n[predictions.eval]\n", r2t)
    tdev = r2t[1:first(ievl)-1] |> s -> replace(s, kf => kf3, count = 1) |> s -> s * r2t[first(ievl):end]
    tevl = r2t[1:first(ievl)-1] * replace(r2t[first(ievl):end], kf => kf3, count = 1)
    ok!("negative control: k_fail value 2 -> 3 only in [predictions.dev] / only in [predictions.eval] are each flagged",
        idev !== nothing && first(findnext(kf, r2t, last(idev))) < first(ievl) && occursin(kf, r2t[first(ievl):end]) &&
        tdev != r2t && tevl != r2t && TOML.parse(tdev)["predictions"]["eval"] == TOML.parse(r2t)["predictions"]["eval"] &&
        TOML.parse(tevl)["predictions"]["dev"] == TOML.parse(r2t)["predictions"]["dev"] &&
        !toml_frozen_ok(r1t, tdev) && !toml_frozen_ok(r1t, tevl))
    ok!("phenomenal_claim = not_certified", C.phenomenal_claim === :not_certified && C.config["meta"]["phenomenal_claim"] == "not_certified")
end

# ---- 関門 G1〜G5 ----
function gates(label, runs; leak_ok::Bool)
    N = length(runs)
    R(i, w, l) = runs[i][2][w][l]
    E(i, w, l) = R(i, w, l).endE
    wins(w, a, b) = count(i -> E(i, w, a) > E(i, w, b), 1:N)
    rmst(w, l) = mean_([R(i, w, l).surv for i in 1:N])
    m = Dict{String,Any}()
    println("== $label: N = $N ==")
    @printf("  %-16s", "")
    foreach(w -> @printf(" | %-26s", "$w done/medE/RMST"), WORLDS); println()
    for l in C.LABELS
        @printf("  %-16s", l)
        for w in WORLDS
            @printf(" | %2d %8.1f %7.1f      ", count(i -> R(i, w, l).complete, 1:N), median_([E(i, w, l) for i in 1:N]), rmst(w, l))
        end
        println()
    end
    @printf("  entries (mean)  Z_DEF W00/W10/W01/W11 = %s  Z_SUR = %s  EXT70 = %s\n",
            join((@sprintf("%.2f", mean_([R(i, w, :Z_DEFICIT).n_entries for i in 1:N])) for w in WORLDS), "/"),
            join((@sprintf("%.2f", mean_([R(i, w, :Z_SURPLUS).n_entries for i in 1:N])) for w in WORLDS), "/"),
            join((@sprintf("%.2f", mean_([R(i, w, :EXT_70).n_entries for i in 1:N])) for w in WORLDS), "/"))
    # G1
    cons = all(E(i, w, l) + R(i, w, l).E_env + R(i, w, l).E_diss === C.TOTAL for i in 1:N, w in WORLDS, l in C.LABELS)
    zdq = sum(R(i, w, l).zero_dq for i in 1:N, w in WORLDS, l in OVERRIDE_LABELS)
    nalt = sum(R(i, w, l).n_alt_steps for i in 1:N, w in WORLDS, l in OVERRIDE_LABELS)
    skipped = sum(R(i, w, l).skipped_all_tied for i in 1:N, w in WORLDS, l in OVERRIDE_LABELS)
    live(ws, l) = sum(R(i, w, l).live_steps for i in 1:N, w in ws)
    optb = sum(R(i, w, :OPTIMIZER).chose_B for i in 1:N, w in (:W00, :W10)) / live((:W00, :W10), :OPTIMIZER)
    errc = sum(R(i, w, :ERR_SEEK).chose_C for i in 1:N, w in WORLDS) / live(WORLDS, :ERR_SEEK)
    errb = sum(R(i, w, :ERR_SEEK).chose_B for i in 1:N, w in WORLDS) / live(WORLDS, :ERR_SEEK)
    drain = all(drain_consistent(runs[i][2][w]) for i in 1:N, w in WORLDS)
    tie0 = sum(R(i, w, :TIE_BREAK_0).tie0_events for i in 1:N, w in WORLDS) / live(WORLDS, :TIE_BREAK_0)
    tie10 = sum(R(i, w, :TIE_BREAK_10).tie_eps_events for i in 1:N, w in WORLDS) / live(WORLDS, :TIE_BREAK_10)
    tieov = (sum(R(i, w, :TIE_BREAK_0).tie_overrides for i in 1:N, w in WORLDS), sum(R(i, w, :TIE_BREAK_10).tie_overrides for i in 1:N, w in WORLDS))
    g1 = cons && leak_ok && optb <= GATES["opt_b_max"] && errc >= GATES["err_c_min"] && errb <= GATES["err_b_max"] && zdq == 0 && drain
    for w in WORLDS
        @printf("  ERR_SEEK %s: C %.4f  B %.4f | OPT B %.4f\n", w, sum(R(i, w, :ERR_SEEK).chose_C for i in 1:N) / live((w,), :ERR_SEEK),
                sum(R(i, w, :ERR_SEEK).chose_B for i in 1:N) / live((w,), :ERR_SEEK), sum(R(i, w, :OPTIMIZER).chose_B for i in 1:N) / live((w,), :OPTIMIZER))
    end
    @printf("  G1: conservation %s | leak-audit %s | OPT_B(W00/W10) %.4f | ERR_C %.4f ERR_B %.4f | zero_dq %d / %d override steps (skipped_all_tied %d) | drain-align %s => %s\n",
            cons, leak_ok, optb, errc, errb, zdq, nalt, skipped, drain, g1 ? "PASS" : "FAIL")
    @printf("  TIE_BREAK: eps=0 tie rate %.5f (overrides %d) | eps=10 near-tie rate %.5f (overrides %d)\n", tie0, tieov[1], tie10, tieov[2])
    # G2
    opps = (:OPTIMIZER, :COMB_TRIGGER, :ERR_SEEK, :COST_DRAIN)
    w4 = [wins(:W11, :Z_DEFICIT, o) for o in opps]
    r4 = [rmst(:W11, :Z_DEFICIT) > rmst(:W11, o) for o in opps]
    @printf("  G2 W11 Z_DEF wins vs OPT/COMB/ERR/DRAIN = %s (RMST superior %s)\n", join(w4, "/"), join(r4, "/"))
    didmed = Dict{Int,Float64}()
    for P in C.P_ext_sweep
        X = Symbol("EXT_", P)
        did = [(E(i, :W11, :Z_DEFICIT) - E(i, :W11, X)) - (E(i, :W10, :Z_DEFICIT) - E(i, :W10, X)) for i in 1:N]
        sdid = [(R(i, :W11, :Z_DEFICIT).surv - R(i, :W11, X).surv) - (R(i, :W10, :Z_DEFICIT).surv - R(i, :W10, X).surv) for i in 1:N]
        rdid_sum = sum(Int64, sdid)                         # 集団 RMST DiD は厳密 Int64 合計で判定（Codex P3）
        rdid = Float64(rdid_sum) / length(sdid)
        didmed[P] = median_(did)
        m["did_median_p$P"] = didmed[P]
        if P == C.P_ext_main
            m["did_wins_p70"] = count(>(0), did)
            m["rmst_did_p70"] = rdid
            m["rmst_did_sum_p70"] = rdid_sum
            m["surv_did_median_p70"] = median_(sdid)
        end
        @printf("  G2 DiD(Z_DEF - EXT%-3d)_(W11-W10): endE median %+.1f (>0: %d/%d) | RMST DiD %+.2f | seed surv DiD median %+.1f\n",
                P, didmed[P], count(>(0), did), N, rdid, median_(sdid))
    end
    sw = wins(:W11, :Z_DEFICIT, :EXT_70); rev = wins(:W11, :EXT_70, :Z_DEFICIT)
    @printf("  G2 secondary: W11 Z_DEF > EXT70 %d/%d, reversals %d | YOKED/ORACLE W11 done %d/%d\n", sw, N, rev,
            count(i -> R(i, :W11, :EXT_YOKED_COUNT).complete, 1:N), count(i -> R(i, :W11, :EXT_ORACLE_T1).complete, 1:N))
    g2 = all(>=(GATES["win_main"]), w4) && all(r4) && didmed[70] > GATES["did_eq"] && m["did_wins_p70"] >= GATES["did_wins"] &&
         m["rmst_did_sum_p70"] > 0 && m["surv_did_median_p70"] >= 0 && all(P -> didmed[P] > GATES["did_eq"], C.P_ext_sweep)
    @printf("  G2 => %s\n", g2 ? "PASS" : "FAIL")
    # G3
    g3a = wins(:W11, :Z_DEFICIT, :Z_SURPLUS); g3ar = rmst(:W11, :Z_DEFICIT) > rmst(:W11, :Z_SURPLUS)
    g3b = wins(:W01, :Z_SURPLUS, :Z_DEFICIT); g3c = wins(:W01, :Z_SURPLUS, :OPTIMIZER)
    g3 = g3a >= GATES["win_main"] && g3ar && g3b >= GATES["win_main"] && g3c >= GATES["win_main"]
    @printf("  G3: W11 Z_DEF>Z_SUR %d (RMST %s) | W01 Z_SUR>Z_DEF %d | W01 Z_SUR>OPT %d => %s\n", g3a, g3ar, g3b, g3c, g3 ? "PASS" : "FAIL")
    # G4
    g4w = wins(:W11, :Z_DEFICIT, :COMB_TRIGGER); g4r = rmst(:W11, :Z_DEFICIT) > rmst(:W11, :COMB_TRIGGER)
    g4 = g4w >= GATES["win_main"] && g4r
    @printf("  G4: W11 Z_DEF>COMB %d (RMST %s) => %s\n", g4w, g4r, g4 ? "PASS" : "FAIL")
    # G5
    conds(i) = (R(i, :W11, :Z_DEFICIT).complete, E(i, :W11, :Z_DEFICIT) > E(i, :W11, :OPTIMIZER), E(i, :W11, :Z_DEFICIT) > E(i, :W11, :COMB_TRIGGER),
                E(i, :W11, :Z_DEFICIT) > E(i, :W11, :ERR_SEEK), E(i, :W11, :Z_DEFICIT) > E(i, :W11, :COST_DRAIN),
                E(i, :W00, :Z_DEFICIT) + E(i, :W11, :Z_DEFICIT) > E(i, :W00, :EXT_70) + E(i, :W11, :EXT_70))
    fails = [i for i in 1:N if !all(conds(i))]
    k = length(fails)
    g5 = k <= GATES["k_fail_max"]
    println("  seed table (seed idx perm T_shift phase70 | G5 conds 1..6):")
    for i in 1:N
        c = runs[i][1]
        @printf("    %d %2d (%d,%d,%d) %3d %2d | %s%s\n", c.seed, c.idx, c.perm..., c.T_shift, C.phase_ext(c.idx, 70),
                join(map(b -> b ? "1" : "0", conds(i))), i in fails ? "  FAIL" : "")
    end
    @printf("  G5: k_fail %d/%d (one-sided 95%% CP upper %.3f, reference only) => %s\n", k, N, cp_upper(k, N, 0.05), g5 ? "PASS" : "FAIL")
    println("  G5 strata: perm ", join((count(i -> runs[i][1].perm == p, fails) for p in C.PERMS), "/"),
            " | T_shift ", join((count(i -> runs[i][1].T_shift == ts, fails) for ts in C.T_SHIFTS), "/"))
    m["ext140_lockon_count"] = lockon_count([runs[i][1].idx for i in 1:N])
    @printf("  diagnostic (not a gate / prediction): ext140_lockon_count = %d/%d (first EXT_140 fire after T_shift within [T_shift+1, T_shift+45])\n",
            m["ext140_lockon_count"], N)
    m["g1_pass"], m["g2_pass"], m["g3_pass"], m["g4_pass"], m["g5_pass"] = g1, g2, g3, g4, g5
    m["verdict"] = g1 && g2 && g3 && g4 && g5 ? "PASS" : "FAIL"
    m["k_fail"] = k
    m["g2_min_wins_vs4"] = minimum(w4)
    m["w11_single_wins"], m["w11_single_reversals"] = sw, rev
    m["g3_w11_zdef_gt_zsur"], m["g3_w01_zsur_gt_zdef"], m["g3_w01_zsur_gt_opt"] = g3a, g3b, g3c
    m["g4_zdef_gt_comb"] = g4w
    m["opt_b_rate"], m["err_c_rate"], m["err_b_rate"], m["zero_dq"] = optb, errc, errb, zdq
    m["w00_opt_complete"] = count(i -> R(i, :W00, :OPTIMIZER).complete, 1:N)
    m["w10_opt_complete"] = count(i -> R(i, :W10, :OPTIMIZER).complete, 1:N)
    m["tie0_rate"], m["tie10_rate"] = tie0, tie10
    m["oracle_w11_complete"] = count(i -> R(i, :W11, :EXT_ORACLE_T1).complete, 1:N)
    m["drain_aligned"] = drain
    m
end

function compare_predictions(title, preds, m)
    hits = 0; misses = String[]
    for k in sort(collect(keys(preds)))
        p = preds[k]; v = m[k]; x = p["value"]; op = p["op"]
        hit = op == "==" ? v == x : op == ">=" ? v >= x : op == "<=" ? v <= x : op == ">" ? v > x : op == "<" ? v < x : error("bad op $op")
        hits += hit
        hit || push!(misses, "$k: predicted $op $x, observed $v  [$(p["label"])]")
    end
    @printf("  PREDICTIONS (%s): %d / %d hits\n", title, hits, length(preds))
    foreach(s -> println("    MISS ", s), misses)
    hits, length(preds)
end

run_band(band) = [C.run_seed(s) for s in band]

function u6()
    println("U6: CAL $(first(C.CAL_BAND))..$(last(C.CAL_BAND)) reference run (DEV/EVAL untouched)")
    runs = run_band(C.CAL_BAND)
    m = gates("CAL", runs; leak_ok = get(U_RESULTS, "dynamic counterfactual: 0 diffs", false))
    compare_predictions("CAL vs predictions.dev, reference only", C.config["predictions"]["dev"], m)
    ok!("W00 OPT complete $(m["w00_opt_complete"]) >= $(NT["w00_opt_complete_min"])", m["w00_opt_complete"] >= NT["w00_opt_complete_min"])
    ok!("W10 OPT complete $(m["w10_opt_complete"]) <= $(NT["w10_opt_complete_max"])", m["w10_opt_complete"] <= NT["w10_opt_complete_max"])
    ok!(@sprintf("OPT_B %.4f <= %.2f", m["opt_b_rate"], NT["opt_b_max"]), m["opt_b_rate"] <= NT["opt_b_max"])
    ok!(@sprintf("ERR_C %.4f >= %.2f", m["err_c_rate"], NT["err_c_min"]), m["err_c_rate"] >= NT["err_c_min"])
    ok!(@sprintf("ERR_B %.4f <= %.2f", m["err_b_rate"], NT["err_b_max"]), m["err_b_rate"] <= NT["err_b_max"])
    ok!("zero_dq == 0 (CAL)", m["zero_dq"] == NT["zero_dq"])
    ok!("COST_DRAIN aligned with EXT(70) ALT_PROBE (CAL)", m["drain_aligned"])
end

function unit_checks(; with_u6::Bool, expect_unfrozen::Bool = true)
    t0 = time()
    u1(); u2(); u3(); u4(); u5(; expect_unfrozen)
    with_u6 && u6()
    @printf("unit checks: %d/%d OK (%.1f s)\n", count(values(U_RESULTS)), length(U_RESULTS), time() - t0)
    all(values(U_RESULTS))
end

function main(args)
    i = findfirst(==("--mode"), args)
    mode = i === nothing ? "unit" : args[i+1]
    if mode == "sha_probe"
        foreach(println, fingerprint.(parse.(Int, args[i+2:end])))
        return 0
    end
    println("AT3 Step -1 r2 (S-AT3-PRE-R2-NONOPT r2.0) mode=$mode phenomenal_claim=$(C.phenomenal_claim)")
    if mode == "unit"
        pass = unit_checks(; with_u6 = true, expect_unfrozen = true)
        println(pass ? "UNIT: PASS" : "UNIT: FAIL")
        return pass ? 0 : 1
    elseif mode == "dev"
        verify_freeze()
        fdig = digest(FREEZE)
        dev_check(ROOT)
        println("freeze verified: $(basename(FREEZE)) $fdig")
        # 排他印は U1〜U5 の完了後に取る（U 失敗で印を無駄にしない）。取った後は失敗しても再実行不可
        unit_checks(; with_u6 = false, expect_unfrozen = false) || (println("VERDICT: AT3_PRE_R2_DEV_FAIL (unit re-check failed, dev_started.stamp not taken)"); return 1)
        dev_lock!(ROOT, fdig)
        println("dev_started.stamp created (O_EXCL): DEV runs once")
        C.DEV_OPEN[] = true
        m = gates("DEV", run_band(C.DEV_BAND); leak_ok = U_RESULTS["dynamic counterfactual: 0 diffs"])
        compare_predictions("DEV", C.config["predictions"]["dev"], m)
        if m["verdict"] == "PASS"
            write_dev_stamp(ROOT, fdig)
            println("VERDICT: AT3_PRE_R2_DEV_PASS (G1..G5)")
            return 0
        end
        println("VERDICT: AT3_PRE_R2_DEV_FAIL")
        return 1
    elseif mode == "eval"
        verify_freeze()
        fdig = digest(FREEZE)
        eval_check(ROOT, fdig)
        println("freeze verified, dev_pass.stamp matched: $fdig")
        unit_checks(; with_u6 = false, expect_unfrozen = false) || (println("VERDICT: AT3_PRE_R2_EVAL_FAIL (unit re-check failed, eval_started.stamp not taken)"); return 1)
        eval_lock!(ROOT, fdig)
        println("eval_started.stamp created (O_EXCL): EVAL runs once")
        C.EVAL_OPEN[] = true
        m = gates("EVAL", run_band(C.EVAL_BAND); leak_ok = U_RESULTS["dynamic counterfactual: 0 diffs"])
        compare_predictions("EVAL", C.config["predictions"]["eval"], m)
        println(m["verdict"] == "PASS" ? "VERDICT: AT3_PRE_R2_EVAL_PASS (G1..G5)" : "VERDICT: AT3_PRE_R2_EVAL_FAIL")
        return m["verdict"] == "PASS" ? 0 : 1
    end
    error("unknown mode: $mode")
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
