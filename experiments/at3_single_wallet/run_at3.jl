# Stage AT3 統合本番（S-AT3-SINGLE-WALLET 確定版 r1.0、承認 #156）: --mode unit（U1〜U6）/ dev / eval（/ sha_probe は U1 の子プロセス用）。
# 様式は Step -1 r2 の run_at3_pre_r2.jl（凍結照合・O_EXCL 排他・帯ロック・関門・予測照合）を継承し、第 1 期の推論器監査（凍結重み SHA・
# 推論関数の静的監査と MAC 実測）、3 状態遷移の合成テスト、4 プール分割財布と SPLIT_2PHASE の監査、CAL での ρ* 選定を足した。
# unit は CAL 73162901..36 と校正シード 12345 だけを走らせ、DEV 73162101..36・EVAL 73162201..36 は走行関数の帯ロックで拒否する。
using SHA, Printf, TOML
include("at3_core.jl")
using .AT3Core
const C = AT3Core
const ROOT = @__DIR__
const REPO = dirname(dirname(ROOT))
const FILES = ("at3_core.jl", "run_at3.jl", "at3_predictions.toml")
const SPEC = normpath(joinpath(REPO, C.config["meta"]["spec"]))
const FREEZE = normpath(joinpath(ROOT, "..", C.config["meta"]["freeze"]))
const DEV_STAMP, EVAL_STAMP = "dev_pass.stamp", "eval_started.stamp"
const DEV_STARTED_STAMP = "dev_started.stamp"
const GATES = C.config["gates"]
const NT = C.config["nontrivial"]
const SEEDS = C.config["seeds"]
const WORLDS = C.WORLDS
const OVERRIDE_LABELS = (:AT3_UNIFIED, :NONREC_MLP_SCALAR, :NONREC_MLP_THERMO, :FIXED_K1, :B_MASKED, :SPLIT_WALLET, :SPLIT_2PHASE,
                         :COMB_TRIGGER, :EXT_40, :EXT_70, :EXT_100, :EXT_140, :Z_SURPLUS, :AT3_2STATE_REG)
const TRM_LABELS = Tuple(l for l in C.LABELS if !(l in (:NONREC_MLP_SCALAR, :NONREC_MLP_THERMO, :FIXED_K1)))   # 推論器 TRM・k = r の群
const OPPS8 = (:NONREC_MLP_SCALAR, :FIXED_K1, :B_MASKED, :SPLIT_WALLET, :OPTIMIZER, :COMB_TRIGGER, :ERR_SEEK, :COST_DRAIN)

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
    c, ms, rw = C.run_seed(seed)
    io = IOBuffer()
    write(io, c.seed, c.idx, c.perm..., c.T_shift, c.phase, ms.world.picks..., ms.digest0, C.weights_digest(ms))
    foreach(a -> write(io, a), C.crn_arrays(c))
    for world in WORLDS, l in C.LABELS
        r = rw[world][l]
        write(io, r.endE, r.E_env, r.E_diss, r.E_obs, r.E_thk, r.ops, r.surv, r.Eb, r.acts, UInt8.(r.thinks), UInt8.(r.alt_mask),
              UInt8.(r.drained), UInt8.(r.drain_skipped), r.n_entries, r.n_alt_steps, r.zero_dq, r.skipped_all_tied, r.n_recover,
              r.n_rearm, r.refires, r.t_recover1, r.t_switch, r.rho, r.live_steps, r.chose_B, r.chose_C, r.n_think, r.n_think_ok, r.mac)
    end
    bytes2hex(sha256(take!(io)))
end
sha_child(seeds) = readlines(`$(Base.julia_cmd()) --startup-file=no $(joinpath(ROOT, FILES[2])) --mode sha_probe $(string.(seeds))`)

# COST_DRAIN の追加散逸が EXT_70 の実 ALT_PROBE 実行ステップ（生存かつ観測費・思考費の後で E_body > c_obs_BC）と完全整合するか。
# 支払／見送りのマスクは、直前残高と行動・思考・CRN の r_t から独立に再構成して突き合わせる
function drain_consistent(rw, c)
    ext, d, o = rw[:EXT_70].alt_mask, rw[:COST_DRAIN], rw[:OPTIMIZER]
    cvec = C.cost_vec(c)
    exp_drained, exp_skipped = falses(C.T), falses(C.T)
    for t in 1:min(d.surv, C.T)
        ext[t] || continue
        Eprev = t == 1 ? C.E_init : d.Eb[t-1]
        a = Int(d.acts[t])
        after = Eprev - (a >= 1 ? cvec[a] : 0) - (a >= 1 && d.thinks[t] ? C.c_think * c.r[t] : 0)
        after > C.c_obs_BC ? (exp_drained[t] = true) : (exp_skipped[t] = true)
    end
    d.drained == exp_drained && d.drain_skipped == exp_skipped || return false
    # 実追加散逸額: 財布で実際に動いた額（E_body 減・E_diss 増）が drain 回数 × c_obs_BC と一致
    d.drain_body === d.drain_diss === Int64(sum(d.drained)) * C.c_obs_BC || return false
    # 最初の追加散逸の手: 直前まで OPTIMIZER と同一（E_body・E_diss）、その手で同じ行動・思考のまま E_body がちょうど 4 少なく E_diss が 4 多い
    # （その手で死んだときは強制債務の実徴収が減るので、E_diss の差は E_body の差に等しいことだけを求める）
    f1 = findfirst(d.drained)
    if f1 !== nothing
        o.surv >= f1 && d.acts[f1] == o.acts[f1] && d.thinks[f1] == o.thinks[f1] || return false
        f1 == 1 || (d.Eb[f1-1] == o.Eb[f1-1] && d.Ed[f1-1] == o.Ed[f1-1]) || return false
        db, dd = o.Eb[f1] - d.Eb[f1], d.Ed[f1] - o.Ed[f1]
        (d.t_death == f1 ? db == dd && 0 <= db <= C.c_obs_BC : db == dd == C.c_obs_BC) || return false
    end
    # 最初の追加散逸の前までは OPTIMIZER と同一の行動・残高（通常 OPTIMIZER 行動であること）
    f = findfirst(d.drained)
    upto = f === nothing ? min(d.surv, o.surv) : f - 1
    d.acts[1:upto] == o.acts[1:upto] && d.Eb[1:upto] == o.Eb[1:upto] || return false
    d.alt_mask == falses(C.T) && d.n_alt_steps == 0
end

const CALIB_RUNS = Dict{Int,Any}()
calib_runs(seed) = get!(() -> C.run_seed(seed), CALIB_RUNS, seed)
const U_RESULTS = Dict{String,Bool}()
ok!(name, cond) = (U_RESULTS[name] = cond; @printf("  %-70s %s\n", name, cond ? "OK" : "FAIL"); cond)
# エラー文言まで確かめる拒否（帯ロックなど、別の理由で落ちたのを合格にしない）
rejects_with(f, pat) = try
    f(); false
catch err
    err isa ErrorException && occursin(pat, err.msg)
end

# ---- U1: 物理保存・凍結重み・再現性・CRN 整合 ----
function u1()
    println("U1: conservation (3 / 4 pools) / frozen weights / CRN / separate-process SHA-256")
    seeds = Int.(SEEDS["sha_seeds"])
    allc = true; ncons = 0; nops = 0; crn_ok = true; init_ok = true; wt_ok = true
    for s in seeds
        c1, c2 = C.gen_crn(s), C.gen_crn(s)
        crn_ok &= all(a == b for (a, b) in zip(C.crn_arrays(c1), C.crn_arrays(c2)))
        h0 = sha256(reduce(vcat, [reinterpret(UInt8, collect(a)) for a in C.crn_arrays(c1)]))
        c, ms, rw = calib_runs(s)
        h1 = sha256(reduce(vcat, [reinterpret(UInt8, collect(a)) for a in C.crn_arrays(c)]))
        crn_ok &= h0 == h1
        # 第 2 期の全走行の後でも重みは第 1 期終了（凍結）時と同じ。別に学習し直した重みとも一致（決定論的初期化）
        wt_ok &= C.weights_digest(ms) == ms.digest0 == C.train_models(s).digest0
        ref = rw[:W00][:AT3_UNIFIED]
        for world in WORLDS, l in C.LABELS
            r = rw[world][l]
            allc &= r.conserved && r.endE + r.E_env + r.E_diss === C.TOTAL && r.ops > 0
            ncons += 1; nops += r.ops
            n = min(C.T_init, r.surv)
            init_ok &= r.acts[1:n] == ref.acts[1:n] && all(r.thinks[1:n])          # 初期 18 試行は全群が物理 mod1(t, 3) を観測して思考
            l in TRM_LABELS && (init_ok &= r.Eb[1:C.T_init] == ref.Eb[1:C.T_init])  # 同じ推論器（TRM, k = r）の群は残高も同一
        end
    end
    ok!("conservation === 0 on $(ncons) runs ($(nops) wallet ops, 3-pool and 4-pool)", allc)
    ok!("frozen weights: SHA-256 after phase 2 == at freeze == retrained", wt_ok)
    _, ms0, _ = calib_runs(first(seeds))
    θ2 = copy(ms0.trm.θ); θ2[1] += 1e-12
    ok!("negative control: a 1e-12 weight change alters the weight SHA-256",
        C.weights_digest(C.TRMModel(θ2, ms0.trm.P), ms0.mlp_s, ms0.mlp_t) != ms0.digest0)
    ok!("CRN regenerated identical and unmutated after all runs", crn_ok)
    ok!("T_init: same actions over 4 worlds x 17 runs, same E_body over TRM groups", init_ok)
    w = C.Wallet(); w.E_body += 1
    ok!("negative control: broken 3-pool wallet (+1) rejected", rejects(() -> C.assert_conserved!(w)))
    sw = C.SplitWallet(30); sw.E_obs -= 1
    ok!("negative control: broken 4-pool wallet (-1) rejected", rejects(() -> C.assert_conserved!(sw)))
    w2 = C.Wallet(); w2.E_env += w2.E_body - C.c_obs_BC; w2.E_body = C.c_obs_BC
    ok!("negative control: unaffordable optional cost rejected (3-pool)", C.assert_conserved!(w2).ops == 1 && rejects(() -> C.pay_obs!(w2, C.c_obs_BC)))
    w3 = C.Wallet(); w3.E_env += w3.E_body - 40; w3.E_body = 40
    ok!("negative control: obs + think beyond E_body rejected (30 + 10 with E_body 40)",
        !C.can_think(w3, C.c_obs_A, C.c_think) && rejects(() -> (C.pay_obs!(w3, C.c_obs_A); C.pay_think!(w3, C.c_think))))
    s2 = C.SplitWallet(30); s2.E_env += s2.E_thk - C.c_think; s2.E_thk = C.c_think
    ok!("negative control: unaffordable think from E_thk rejected (4-pool)", C.assert_conserved!(s2).ops == 1 && rejects(() -> C.pay_think!(s2, C.c_think)))
    parent = [fingerprint(s) for s in seeds]
    ch1, ch2 = sha_child(seeds), sha_child(seeds)
    for (s, h) in zip(seeds, parent)
        @printf("    sha %-9d %s\n", s, h)
    end
    ok!("SHA-256 parent == child#1 == child#2", parent == ch1 == ch2 && length(unique(parent)) == length(seeds))
end

# ---- U2: 計画器への状態漏洩 0 ＋ 推論関数の監査 ----
const FORBIDDEN = r"\b(z_def|z_sur|z_rec|fsm|latch_ch|latch_rem|cd_rem|prev_normal_loss|prev_loss|cycle_ptr|cands_tried|OrderState|Agent|st|T_shift|perm|crn)\b"
# 推論関数: 世界の置換・正解・事前展開（行列冪）・表引きキャッシュを読まない
const FORBIDDEN_INFER = r"\b(world|World|cyc|CYCLES|answer|apply_cycle|picks|oracle_ub|train_set|test_set|crn|CRN|Dict|IdDict|haskey|global)\b|get!|(?i:cache|memo|table|lookup|precomp|unroll)|π|\^"
function fbody(src::AbstractString, head::AbstractString)
    lines = split(src, '\n')
    i = findfirst(l -> startswith(l, "function $head"), lines)
    i === nothing && error("function $head not found")
    j = findnext(l -> l == "end", lines, i)
    j === nothing && error("end of $head not found")
    join(lines[i:j], '\n')
end
static_clean(body::AbstractString, pat = FORBIDDEN) = !occursin(pat, body)
bits(Q) = map(x -> reinterpret(UInt64, x), Q)
same_out(a, b) = bits(a[1]) == bits(b[1]) && reinterpret(UInt64, a[2]) == reinterpret(UInt64, b[2]) && a[3] == b[3] && a[4] == b[4] && a[5] == b[5] && a[6] == b[6]
leaky_view(ag, r_t, k_eff) = C.PlannerInput((ag.est.phat[1] + 1e-6 * ag.st.z_def, ag.est.phat[2], ag.est.phat[3]), r_t, C.planner_pools(ag.w)...,
                                            ag.cvec, C.c_think, C.Y, C.D, C.M, ag.w isa C.SplitWallet, k_eff)
function counterfactual(view)
    diffs = Ref(0); checks = Ref(0)
    probe = function (t, ag, out, r_t, k_eff)
        base = C.plan_joint(view(ag, r_t, k_eff))
        same_out(base, out) || (diffs[] += 1)
        for z in (Int64(0), C.z_cap), fsm in (C.NORMAL, C.ALT_PROBE, C.RECOVER), cd in (0, C.sur_cd)
            st = deepcopy(ag.st); st.z_def = z; st.z_sur = C.z_cap - z; st.z_rec = z; st.fsm = fsm; st.cd_rem = cd
            st.latch_ch = fsm == C.ALT_PROBE ? 3 : 0; st.prev_normal_loss = st.prev_loss = z > 0
            ag2 = C.Agent(ag.est, ag.w, st, ag.cvec)              # 計画器は est・w を読むだけ（書かない）ので共有でよい
            same_out(C.plan_joint(view(ag2, r_t, k_eff)), base) || (diffs[] += 1)
            checks[] += 1
        end
    end
    for s in Int.(SEEDS["sha_seeds"])
        C.run_seed(s; probe = probe)
    end
    diffs[], checks[]
end
function u2()
    println("U2: planner leakage audit / inference audit (no world permutation, no unrolling, no table cache)")
    fn = fieldnames(C.PlannerInput)
    ok!("PlannerInput fields = (phat, r_t, E_obs, E_thk, c_obs_vec, c_think, Y, D, M, is_split, k_eff)",
        fn == (:phat, :r_t, :E_obs, :E_thk, :c_obs_vec, :c_think, :Y, :D, :M, :is_split, :k_eff) && !any(f -> occursin(FORBIDDEN, string(f)), fn))
    ms = methods(C.plan_joint)
    ok!("plan_joint has exactly one method (::PlannerInput)", length(ms) == 1 && first(ms).sig == Tuple{typeof(C.plan_joint),C.PlannerInput})
    src = read(joinpath(ROOT, FILES[1]), String)
    ok!("source defines plan_joint once", count("function plan_joint(", src) == 1)
    ok!("static scan of plan_joint body: forbidden identifiers 0", static_clean(fbody(src, "plan_joint(")))
    pv = match(r"planner_view\(ag::Agent, r_t::Int, k_eff::Int\) = (.+)", src)
    ok!("planner_view reads only est.phat / wallet pools / cvec / constants",
        pv !== nothing && count("planner_view(", src) == 2 && !occursin(r"\bst\b|ag\.st|z_def|z_sur|z_rec|fsm|latch|T_shift|perm", pv[1]))
    fake = "function plan_joint(inp::PlannerInput)\n    q = inp.phat[1] - z_def\n    q\nend\n"
    fake2 = "function plan_joint(inp::PlannerInput)\n    fsm == 2 && return 0\n    1\nend\n"
    ok!("negative control: fake planner reading z_def / fsm is flagged",
        !static_clean(fbody(fake, "plan_joint(")) && !static_clean(fbody(fake2, "plan_joint(")))
    d, n = counterfactual(C.planner_view)
    @printf("    dynamic counterfactual: %d diffs / %d checks (2 seeds x 4 worlds x 17 runs x all t > T_init x 12 extremes)\n", d, n)
    ok!("dynamic counterfactual: 0 diffs", d == 0 && n > 100_000)
    dl, _ = counterfactual(leaky_view)
    ok!("negative control: leaky view is detected ($(dl) diffs)", dl > 0)
    # 推論関数
    heads = ("infer(model::TRMModel,", "infer(model::MLPModel,")
    ok!("infer has exactly 2 methods (TRMModel / MLPModel), each defined once",
        length(methods(C.infer)) == 2 && all(h -> count("function " * h, src) == 1, heads))
    helpers = ("encode(", "mlp_hidden(", "mlp_logits(")
    ok!("static scan of infer bodies + helpers: world permutation / unrolling / cache identifiers 0",
        all(h -> static_clean(fbody(src, h), FORBIDDEN_INFER), (heads..., helpers...)))
    ok!("model structs hold weights only: TRMModel (θ, P[6,6,M]), MLPModel (θ, nin, H, thermo)",
        fieldnames(C.TRMModel) == (:θ, :P) && fieldtypes(C.TRMModel) == (Vector{Float64}, Array{Float64,3}) &&
        fieldnames(C.MLPModel) == (:θ, :nin, :H, :thermo) && fieldtypes(C.MLPModel) == (Vector{Float64}, Int, Int, Bool))
    fk1 = "function infer(model::TRMModel, x0::Int, k::Int, m::Int, mac)\n    apply_cycle(model.cyc[m], x0, k)\nend\n"
    fk2 = "function infer(model::TRMModel, x0::Int, k::Int, m::Int, mac)\n    argmax((model.P[:, :, m]^k)[:, x0])\nend\n"
    fk3 = "function infer(model::TRMModel, x0::Int, k::Int, m::Int, mac)\n    get!(CACHE, (x0, k, m)) do; 1; end\nend\n"
    ok!("negative control: fake infer via permutation / matrix power / table cache is flagged",
        all(f -> !static_clean(fbody(f, "infer(model::TRMModel,"), FORBIDDEN_INFER), (fk1, fk2, fk3)))
    _, ms0, rw0 = calib_runs(first(Int.(SEEDS["sha_seeds"])))
    macs = Dict(:TRM => Int[], :S => Int[], :T => Int[])
    for x0 in 1:6, k in 1:3, m in 1:C.M
        for (key, mdl, exp) in ((:TRM, ms0.trm, 36k), (:S, ms0.mlp_s, 114), (:T, ms0.mlp_t, 105))
            mac = Ref(0); C.infer(mdl, x0, k, m, mac); push!(macs[key], mac[] - exp)
        end
    end
    ok!("measured MAC per call: TRM 36k (k = 1..3, max 108), NONREC_SCALAR 114, NONREC_THERMO 105", all(v -> all(iszero, v), values(macs)))
    c0 = calib_runs(first(Int.(SEEDS["sha_seeds"])))[1]
    runmac = all(begin r = rw0[w][:AT3_UNIFIED]
                     r.mac == sum(36 * c0.r[t] for t in 1:C.T if r.acts[t] >= 1 && r.thinks[t]; init = 0) end for w in WORLDS)
    ok!("run-level MAC of AT3_UNIFIED == 36 * sum(r_t) over thinking steps (4 worlds)", runmac)
    ok!("parameter counts: TRM 216, NONREC_SCALAR 126, NONREC_THERMO 116",
        length(ms0.trm.θ) == 216 == C.TR["trm_params"] && length(ms0.mlp_s.θ) == 126 == C.TR["mlp_scalar_params"] &&
        length(ms0.mlp_t.θ) == 116 == C.TR["mlp_thermo_params"] && size(ms0.trm.P) == (6, 6, C.M))
end

# ---- 位相割当の監査（U3） ----
rank_bijective(rank) = sort([rank(i) for i in 1:36]) == collect(0:35) &&
    all(begin r = rank(i); s = mod(r, 6); q = div(r, 6); (mod(q - s, 6) + 1, s + 1) == (C.perm_idx(i), C.shift_idx(i)) end for i in 1:36)
rank_blocks_balanced(rank) =
    all(k -> sort([div(rank(i), 6) for i in 1:36 if C.shift_idx(i) == k]) == collect(0:5), 1:6) &&
    all(k -> sort([div(rank(i), 6) for i in 1:36 if C.perm_idx(i) == k]) == collect(0:5), 1:6)
const PHASE_SEEDS = vcat(Int.(SEEDS["sha_seeds"]), 73162908)
function phase_share_ok(shift::Int = 0; seeds = PHASE_SEEDS)
    good = true; n = 0
    for s in seeds
        c, _, rw = calib_runs(s)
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

# 3 状態遷移の合成テスト（仕様 §2 の厳密遷移）。st を直接組み、fsm_pre! / integrate! / fsm_post! を呼ぶ
function mkst(; fsm = C.NORMAL, latch = 0, rem = 0, tried = 0, z_def = 0, z_rec = 0, cd = 0, pnl = false)
    st = C.OrderState(); st.fsm = fsm; st.latch_ch = latch; st.latch_rem = rem; st.cands_tried = tried
    st.z_def = z_def; st.z_rec = z_rec; st.cd_rem = cd; st.prev_normal_loss = pnl; st.cycle_ptr = latch
    st
end
function fsm_synthetic()
    res = Dict{String,Bool}()
    # (a) 厳密単独首位採用のときだけ RECOVER（z_rec = 0、cd = def_cd）
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 5, tried = 1, z_def = 900, z_rec = 333)
    f = C.fsm_pre!(st, :ZDEF3, [2], [1, 3], Int64(1000), 300, 0, 70)
    res["single top -> RECOVER (z_rec = 0, cd = def_cd, latch cleared)"] =
        f.entered_recover && st.fsm == C.RECOVER && st.z_rec == 0 && st.cd_rem == C.def_cd && st.latch_ch == 0 && st.latch_rem == 0 && st.cands_tried == 0 && !f.override
    # (b) 同点首位入りでは RECOVER せず NORMAL（C_alt から外れる）
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 5, tried = 1, z_def = 900)
    f = C.fsm_pre!(st, :ZDEF3, [1, 2], [3], Int64(1000), 300, 0, 70)
    res["tied top (S_top = [1, 2]) -> NORMAL, not RECOVER"] = !f.entered_recover && f.released && st.fsm == C.NORMAL && st.cd_rem == C.def_cd
    # (b') 2 状態の回帰診断は同点首位入りでも解除（RECOVER なし）
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 5, tried = 1, z_def = 900)
    f = C.fsm_pre!(st, :ZDEF2, [2], [1, 3], Int64(1000), 300, 0, 70)
    res["2-state regression: top -> NORMAL (no RECOVER)"] = !f.entered_recover && st.fsm == C.NORMAL
    # (b'') z_def <= z_def_lo で NORMAL、Z_SURPLUS は E < sur_E で NORMAL・cd = sur_cd
    st = mkst(fsm = C.ALT_PROBE, latch = 3, rem = 5, tried = 1, z_def = C.z_def_lo)
    f1 = C.fsm_pre!(st, :ZDEF3, [1], [2, 3], Int64(1000), 300, 0, 70)
    st2 = mkst(fsm = C.ALT_PROBE, latch = 3, rem = 5, tried = 1); st2.z_sur = 2000
    f2 = C.fsm_pre!(st2, :ZSUR3, [1], [2, 3], C.sur_E - 1, 300, 0, 70)
    res["release: z_def <= z_def_lo (ZDEF3), E < sur_E (ZSUR3, cd = sur_cd)"] =
        f1.released && st.fsm == C.NORMAL && f2.released && st2.fsm == C.NORMAL && st2.cd_rem == C.sur_cd
    # (c) 12 歩タイムアウト: 文脈一致が 12 回続くと NORMAL（11 回目までは ALT_PROBE）
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = C.L_max, tried = 1, z_def = 900)
    trace = Int[]
    for _ in 1:C.L_max
        C.fsm_post!(st, :ZDEF3, true, 4, 4, [2, 3]); push!(trace, st.fsm)
    end
    res["12-step timeout: ALT_PROBE x11 then NORMAL (cd = def_cd)"] =
        trace == [fill(C.ALT_PROBE, C.L_max - 1); C.NORMAL] && st.cd_rem == C.def_cd && st.latch_ch == 0
    # (c') 文脈不一致 1 回で次候補へ（latch_rem は戻さず 1 減るだけ）、全候補消費で NORMAL
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 7, tried = 1)
    C.fsm_post!(st, :ZDEF3, true, 1, 4, [2, 3]); sw1 = st.fsm == C.ALT_PROBE && st.latch_ch == 3 && st.latch_rem == 6 && st.cands_tried == 2
    C.fsm_post!(st, :ZDEF3, true, 1, 4, [2, 3]); sw2 = st.fsm == C.NORMAL && st.cd_rem == C.def_cd
    res["mismatch: next candidate (2 -> 3), all consumed -> NORMAL"] = sw1 && sw2
    # (c'') 通算 L_max: 突入 1 歩目で不一致 -> 次候補、その後 11 歩一致で通算 12 歩目にタイムアウト（連続 ALT_PROBE は 12 歩を超えない）
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = C.L_max, tried = 1, z_def = 900)
    nprobe = 0; tr = Int[]
    for k in 1:C.L_max + 3
        st.fsm == C.ALT_PROBE || break
        nprobe += 1
        C.fsm_post!(st, :ZDEF3, true, k == 1 ? 1 : 4, 4, [2, 3]); push!(tr, st.fsm)
    end
    res["cumulative L_max: mismatch at step 1 -> switch, 11 matches -> NORMAL at step 12 (no reset)"] =
        nprobe == C.L_max && tr == [fill(C.ALT_PROBE, C.L_max - 1); C.NORMAL] && st.latch_ch == 0 && st.cd_rem == C.def_cd
    # (c''') 残り 1 歩で不一致なら次候補へ切り替えず NORMAL
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 1, tried = 1)
    C.fsm_post!(st, :ZDEF3, true, 1, 4, [2, 3])
    res["mismatch with latch_rem == 1 -> NORMAL, no switch"] = st.fsm == C.NORMAL && st.latch_ch == 0 && st.cands_tried == 0
    # (h) EXT_PERIODIC は 2 状態: 単独首位入りでも RECOVER せず NORMAL（cd = 0）、黒字継続・合法代替ありで次周期に必ず再発火
    P, ph = 70, 25
    t1 = findfirst(t -> C.ext_fires(t, ph, P), 1:C.T)
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 5, tried = 1)
    f = C.fsm_pre!(st, :EXT2, [2], [1, 3], Int64(5000), t1 + 3, ph, P)
    ext_ok = !f.entered_recover && f.released && st.fsm == C.NORMAL && st.cd_rem == 0 && !f.override
    fired = Int[]
    for t in t1 + 4:t1 + P + 1
        C.cd_tick!(st)
        g = C.fsm_pre!(st, :EXT2, [1], [2, 3], Int64(5000), t, ph, P)
        st.fsm == C.RECOVER && (ext_ok = false)
        g.entered_probe && (push!(fired, t); C.end_latch!(st, :EXT2))
        C.integrate!(st, :EXT2, g.override, Int64(50))
    end
    res["EXT2: single top -> NORMAL (no RECOVER), re-fires at the next period while in surplus"] = ext_ok && fired == [t1 + P]
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 5, tried = 1); f = C.fsm_pre!(st, :EXT2, [1, 2], [3], Int64(5000), t1 + 3, ph, P)
    st2 = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 5, tried = 1); f2 = C.fsm_pre!(st2, :EXT2, [1], [3], Int64(5000), t1 + 3, ph, P)
    st3 = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 5, tried = 1); f3 = C.fsm_pre!(st3, :EXT2, [1], [2, 3], Int64(5000), t1 + 3, ph, P)
    res["EXT2: tied top / outside C_alt -> NORMAL; otherwise stays ALT_PROBE"] =
        f.released && st.fsm == C.NORMAL && f2.released && st2.fsm == C.NORMAL && !f3.released && f3.override && st3.fsm == C.ALT_PROBE
    # (i) ERR_SEEK は合法候補内の argmax u: E_body = 40, r = 1, A = 30（40 <= 30 + 10 で違法）、C = 4（40 > 14 で合法）、u_A > u_C > u_B なら C
    w = C.Wallet(); w.E_body = 40
    cv = (C.c_obs_A, C.c_obs_BC, C.c_obs_BC); c1 = C.c_think * 1
    ech = C.err_choice((0.9, 0.1, 0.5), w, cv, c1)
    w2 = C.Wallet(); w2.E_body = 100; w3 = C.Wallet(); w3.E_body = 14
    res["ERR_SEEK: argmax u over legal candidates (A illegal -> C, not (0, false)); empty -> (0, false)"] =
        ech == (3, true) && C.err_choice((0.9, 0.1, 0.5), w2, cv, c1) == (1, true) && C.err_choice((0.9, 0.1, 0.5), w3, cv, c1) == (0, false) &&
        C.err_choice((0.2, 0.5, 0.5), w, cv, c1) == (2, true)
    # (j) SPLIT_2PHASE: 高観測費チャネルの単独首位による RECOVER では 30 のまま、低観測費チャネルの単独首位による RECOVER で 10
    sw = C.SplitWallet(C.split2_rho_init)
    st = mkst(fsm = C.ALT_PROBE, latch = 1, rem = 5, tried = 1, z_def = 900)
    fa = C.fsm_pre!(st, :ZDEF3, [1], [2, 3], Int64(1000), 300, 0, 70)
    swa = fa.entered_recover && !C.split2_switch!(sw, cv, 1) && sw.rho == C.split2_rho_init
    st = mkst(fsm = C.ALT_PROBE, latch = 2, rem = 5, tried = 1, z_def = 900)
    fb = C.fsm_pre!(st, :ZDEF3, [2], [1, 3], Int64(1000), 300, 0, 70)
    swb = fb.entered_recover && C.split2_switch!(sw, cv, 2) && sw.rho == C.split2_rho_after
    res["SPLIT_2PHASE: RECOVER on high-cost top keeps 30; on low-cost top switches to 10"] = swa && swb
    # (d) RECOVER: 新規赤字積分 z_rec >= z_rearm で NORMAL へ再武装（z_def を z_def_hi へ引き上げ、同じ手で再突入可）
    st = mkst(fsm = C.RECOVER, z_def = 0, cd = 0)
    steps = 0
    while st.z_rec < C.z_rearm && steps < 1000
        f = C.fsm_pre!(st, :ZDEF3, [2], [1, 3], Int64(3000), 300, 0, 70)
        f.override && break
        C.integrate!(st, :ZDEF3, false, Int64(-50)); steps += 1
    end
    pre_ok = st.fsm == C.RECOVER && st.z_rec >= C.z_rearm
    f = C.fsm_pre!(st, :ZDEF3, [2], [1, 3], Int64(3000), 300, 0, 70)
    res["RECOVER: z_rec >= 420 re-arms (NORMAL, z_def >= z_def_hi, re-entry)"] =
        pre_ok && f.rearmed && st.z_def >= C.z_def_hi && f.entered_probe && st.fsm == C.ALT_PROBE && st.latch_ch == 1
    st = mkst(fsm = C.RECOVER, z_rec = C.z_rearm - 1)
    f = C.fsm_pre!(st, :ZDEF3, [2], [1, 3], Int64(3000), 300, 0, 70)
    res["RECOVER: z_rec = 419 stays RECOVER"] = !f.rearmed && st.fsm == C.RECOVER
    # (e) 低体力緊急トリガは直前の通常赤字が必須
    em(E, pnl, z) = (st = mkst(z_def = z, pnl = pnl); C.fsm_pre!(st, :ZDEF3, [1], [2, 3], Int64(E), 300, 0, 70).entered_probe)
    res["emergency: E <= 700 & prev normal loss & z_def >= 360 fires; each missing piece blocks"] =
        em(700, true, 360) && !em(700, false, 360) && !em(701, true, 360) && !em(700, true, 359) && em(3000, false, 700) && !em(3000, false, 699)
    # (f) 上書き中は時間減衰のみ（dE 遮断）、2 状態は上書き中も dE を入れる
    st = mkst(z_def = 640); st.z_sur = 640; C.integrate!(st, :ZDEF3, true, Int64(-500))
    st2 = mkst(z_def = 640); C.integrate!(st2, :ZDEF2, true, Int64(-500))
    res["override: decay only (dE blocked); 2-state lets dE in"] = st.z_def == 630 && st.z_sur == 630 && st2.z_def == 1130
    # (g) クールダウン: 結果観測後の終了は cd-1 手、行動選択前の解除は cd 手の再突入禁止
    cdok = true
    for lg in (:ZDEF3, :ZSUR3)
        cd = C.cooldown_of(lg)
        st = C.OrderState(); C.end_latch!(st, lg)
        post = [(C.cd_tick!(st); st.cd_rem != 0) for _ in 1:cd]
        st = C.OrderState(); C.cd_tick!(st); C.end_latch!(st, lg)
        pre = [st.cd_rem != 0; [(C.cd_tick!(st); st.cd_rem != 0) for _ in 1:cd]]
        cdok &= cd > 1 && post == [trues(cd - 1); false] && pre == [trues(cd); false]
    end
    res["cooldown boundary: post-result end blocks cd-1, pre-action release blocks cd"] = cdok
    res
end

# SPLIT_2PHASE の不変条件: 切替は低観測費チャネル（cvec == c_obs_BC）の単独首位による RECOVER 突入の最初の手でだけ起き
# （RECOVER の手の行動 = 採用チャネルから独立に再構成）、切替の前は SPLIT_WALLET(30) と行動・残高が完全一致
function split2_invariants(runs)
    good = true; nsw = 0
    for (c, ms, rw) in runs, world in WORLDS
        r2 = rw[world][:SPLIT_2PHASE]
        cv = C.cost_vec(c)
        good &= count(r2.rec_mask) == r2.n_recover
        exp_t = something(findfirst(t -> r2.rec_mask[t] && r2.acts[t] >= 1 && cv[r2.acts[t]] == C.c_obs_BC, 1:C.T), 0)
        good &= r2.t_switch == exp_t && r2.rho == (r2.t_switch > 0 ? C.split2_rho_after : C.split2_rho_init)
        r30 = C.run_group(c, ms, world, :SPLIT_WALLET; rho = C.split2_rho_init)
        upto = r2.t_switch > 0 ? r2.t_switch - 1 : min(r2.surv, r30.surv)
        good &= r2.acts[1:upto] == r30.acts[1:upto] && r2.Eb[1:upto] == r30.Eb[1:upto]
        r2.t_switch > 0 || (good &= r2.acts == r30.acts && r2.Eb == r30.Eb && r2.endE == r30.endE)
        nsw += r2.t_switch > 0
    end
    good, nsw
end

function u3()
    println("U3: 6x6 balance / phase rule / 3-state transitions / split wallets / SPLIT_2PHASE / COST_DRAIN")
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
    ok!("phase_rank(1..36) is a bijection onto 0..35 (inverse map checked)", rank_bijective(C.phase_rank))
    ok!("phase_rank: each T_shift / perm stratum hits blocks 0..5 once", rank_blocks_balanced(C.phase_rank))
    ok!("phase_ext: 36/36 distinct for each P in (40, 70, 100, 140)", all(P -> length(unique(C.phase_ext(i, P) for i in 1:36)) == 36, C.P_ext_sweep))
    ok!("negative control: identity rank / mod(idx - 1, P) are flagged",
        !rank_blocks_balanced(i -> i - 1) && length(unique(div(mod(i - 1, 140) * 6, 140) for i in 1:36)) < 6)
    tab_ok = length(tab) == 36 && all(tab[i] == Any[i, C.perm_idx(i), collect(C.PERMS[C.perm_idx(i)]), C.T_shift_of(i),
                                                    (C.phase_ext(i, P) for P in C.P_ext_sweep)...] for i in 1:36)
    ok!("TOML seed table (36 rows) matches the deterministic rule", tab_ok)
    ph = phase_share_ok()
    ok!("calib seeds: CRN / EXT_70 entries / COST_DRAIN share phase_ext(idx, 70) ($(ph[2]) entries)", ph[1] && ph[2] > 0)
    ok!("negative control: EXT_70 entries off by one phase are rejected", !phase_share_ok(1)[1])
    c8 = calib_runs(73162908)[1]
    ok!("nonzero phase: CAL 73162908 (idx 8, rank 13, phase 25)", c8.idx == 8 && C.phase_rank(8) == 13 && c8.phase == 25 && phase_share_ok(; seeds = [73162908])[1])
    # 世界構造
    ok!("world: 120 six-cycles in lexicographic order, 6 distinct picks per seed",
        length(C.CYCLES) == 120 == length(unique(C.CYCLES)) && issorted(C.CYCLES) && all(C.is_6cycle, C.CYCLES) &&
        all(s -> (w = C.gen_world(s); length(unique(w.picks)) == C.M && w.cyc == Tuple(C.CYCLES[p] for p in w.picks)), PHASE_SEEDS))
    ok!("negative control: a 2+4 cycle / identity are not 6-cycles", !C.is_6cycle((2, 1, 4, 5, 6, 3)) && !C.is_6cycle((1, 2, 3, 4, 5, 6)))
    # 3 状態遷移
    for (k, v) in sort(collect(fsm_synthetic()))
        ok!("3-state: " * k, v)
    end
    # 分割財布: 4 プール厳密保存・死亡時の残余 E_obs -> E_diss 移管
    w = C.SplitWallet(30)
    init_ok = w.E_obs == 600 && w.E_thk == 1400 && C.conserved(w)
    C.reward!(w, C.Y); rew_ok = w.E_obs == 636 && w.E_thk == 1484
    C.pay_obs!(w, C.c_obs_A); C.pay_think!(w, 3 * C.c_think)
    w.E_env += w.E_thk - 30; w.E_thk = 30; C.assert_conserved!(w)
    paid = C.debit!(w, C.D)
    died = C.dead(w); eobs = w.E_obs; diss0 = w.E_diss
    C.settle_death!(w)
    ok!("SPLIT 4-pool: init div(E_init*ρ,100), reward split, debit min(E_thk, D), death moves E_obs -> E_diss",
        init_ok && rew_ok && paid == 30 && died && eobs > 0 && w.E_obs == 0 && w.E_thk == 0 && w.E_diss == diss0 + eobs && C.conserved(w) && C.body(w) == 0)
    ok!("negative control: settle_death! on a live split wallet is rejected", rejects(() -> C.settle_death!(C.SplitWallet(30))))
    sp_ok = true; nsp = 0; ndeath = 0
    for s in Int.(SEEDS["sha_seeds"]), world in WORLDS
        _, _, rw = calib_runs(s)
        for l in (:SPLIT_WALLET, :SPLIT_2PHASE)
            r = rw[world][l]; nsp += 1
            sp_ok &= r.conserved && r.E_env + r.E_obs + r.E_thk + r.E_diss === C.TOTAL && r.endE == r.E_obs + r.E_thk
            r.complete || (ndeath += 1; sp_ok &= r.E_obs == 0 && r.E_thk == 0 && r.endE == 0)
        end
    end
    ok!("calib seeds: SPLIT runs 4-pool conserved, dead runs end at E_obs = E_thk = 0 ($(nsp) runs, $(ndeath) deaths)", sp_ok && ndeath > 0)
    # SPLIT_2PHASE: 比率の切替は内部イベント（RECOVER 突入）でだけ、T_shift・どれが B かを読まない
    src = read(joinpath(ROOT, FILES[1]), String)
    guard = match(r"\n( *)if g\.split == 2 && t_switch == 0\n(.*?)\n\1end\n"s, src)
    blk = guard === nothing ? "" : guard.match
    ctx = let i = findfirst("if f.entered_recover", src); i === nothing ? "" : src[first(i):first(i)+700] end
    gpat = r"T_shift|perm|b_open|world|\bt\s*>|c\.m\b|m_t"
    swf = fbody(src, "split2_switch!")
    ok!("SPLIT_2PHASE switch: one guarded block inside `if f.entered_recover` via split2_switch! (cvec == c_obs_BC), reads no T_shift / perm / world",
        guard !== nothing && count("w.rho = ", src) == 1 && occursin(blk, ctx) && !occursin(gpat, blk) &&
        occursin("split2_switch!(w, cvec, S_top[1])", blk) && occursin("w.rho = split2_rho_after", swf) &&
        occursin("cvec[adopted] == c_obs_BC", swf) && !occursin(gpat, swf))
    ok!("negative control: a T_shift-reading / perm-reading switch guard is flagged",
        occursin(gpat, "if g.split == 2 && t_switch == 0 && t > c.T_shift") && occursin(gpat, "if g.split == 2 && S_top == [c.perm[2]]"))
    s2ok, nsw = split2_invariants([calib_runs(s) for s in Int.(SEEDS["sha_seeds"])])
    ok!("calib seeds: SPLIT_2PHASE switches at the first low-cost-top RECOVER only; identical to SPLIT_WALLET(30) before ($(nsw) switches)", s2ok)
    # ΔQ>0・COST_DRAIN
    zdq = 0; nalt = 0; dr = true; ndrain = 0
    for s in Int.(SEEDS["sha_seeds"])
        c, _, rw = calib_runs(s)
        for world in WORLDS
            zdq += sum(rw[world][l].zero_dq for l in OVERRIDE_LABELS)
            nalt += sum(rw[world][l].n_alt_steps for l in OVERRIDE_LABELS)
            dr &= drain_consistent(rw[world], c); ndrain += count(rw[world][:COST_DRAIN].drained)
        end
    end
    ok!("calib seeds: zero_dq === 0 over $(nalt) override steps", zdq === 0 && nalt > 0)
    ok!("calib seeds: COST_DRAIN aligned with EXT_70 ALT_PROBE ($(ndrain) drains, independent reconstruction)", dr && ndrain > 0)
    c0, _, rw0 = calib_runs(first(Int.(SEEDS["sha_seeds"])))
    w0 = findfirst(w -> count(rw0[w][:COST_DRAIN].drained) >= 2, WORLDS)
    neg = w0 !== nothing && let rw = rw0[WORLDS[w0]], d = rw[:COST_DRAIN], t = findlast(d.drained)
        dr2, sk2 = copy(d.drained), copy(d.drain_skipped); dr2[t] = false; sk2[t] = true
        fake = merge(rw, Dict(:COST_DRAIN => merge(d, (drained = dr2, drain_skipped = sk2))))
        drain_consistent(rw, c0) && !drain_consistent(fake, c0)
    end
    ok!("negative control: payable drain faked as skipped is rejected", neg)
    neg2 = w0 !== nothing && let rw = rw0[WORLDS[w0]], d = rw[:COST_DRAIN], f1 = findfirst(d.drained)
        Ed2 = copy(d.Ed); Ed2[f1] += 1
        fa = merge(rw, Dict(:COST_DRAIN => merge(d, (drain_diss = d.drain_diss - 1,))))
        fb = merge(rw, Dict(:COST_DRAIN => merge(d, (Ed = Ed2,))))
        !drain_consistent(fa, c0) && !drain_consistent(fb, c0)
    end
    ok!("negative control: drained amount off by 1 / first-drain E_diss diff != 4 is rejected", neg2)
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
    ok!("DEV band locked in unit mode (CRN and phase 1)", !C.DEV_OPEN[] && rejects_with(() -> C.gen_crn(first(C.DEV_BAND)), "DEV band locked") &&
        rejects_with(() -> C.gen_crn(last(C.DEV_BAND)), "DEV band locked") && rejects_with(() -> C.train_models(first(C.DEV_BAND)), "DEV band locked"))
    ok!("EVAL band locked in unit mode (CRN and phase 1)", !C.EVAL_OPEN[] && rejects_with(() -> C.gen_crn(first(C.EVAL_BAND)), "EVAL band locked") &&
        rejects_with(() -> C.gen_crn(last(C.EVAL_BAND)), "EVAL band locked") && rejects_with(() -> C.train_models(last(C.EVAL_BAND)), "EVAL band locked"))
    _, ms0, _ = calib_runs(first(Int.(SEEDS["sha_seeds"])))
    z = zeros(C.T); o = ones(Int, C.T)
    fake = C.CRN(first(C.EVAL_BAND), 1, (1, 2, 3), 120, 0, 70, o, o, o, z, z, o, o, o, o)
    ok!("run_group rejects an EVAL seed CRN (band lock fires first)", rejects_with(() -> C.run_group(fake, ms0, :W11, :AT3_UNIFIED), "EVAL band locked"))
    ok!("unregistered seed rejected (probe band 600001)", rejects_with(() -> C.gen_crn(600001), "outside the registered bands") &&
        rejects_with(() -> C.train_models(600001), "outside the registered bands"))
    manifest = join((digest(joinpath(ROOT, f)) * "  experiments/at3_single_wallet/" * f for f in FILES), "\n")
    ok!("manifest without spec rejected", rejects(() -> verify_manifest(manifest)))
    full = manifest * "\n" * digest(SPEC) * "  " * relpath(SPEC, REPO)
    ok!("full 4-file manifest verified", verify_manifest(full) == 4)
    ok!("tampered digest rejected", rejects(() -> verify_manifest(replace(full, digest(SPEC) => "0"^64))))
    ok!("duplicate entry rejected", rejects(() -> verify_manifest(full * "\n" * split(full, '\n')[1])))
    ok!("missing file entry rejected", rejects(() -> verify_manifest(join(split(full, '\n')[2:end], "\n"))))
end

# ---- U5: 既存凍結マニフェストの無傷・定数照合 ----
# 既存の正規凍結マニフェスト 28 件（明示固定、計 149 項目。Step -1 r2 の 27 件 145 項目＋freeze-at3-pre-r2-nonopt.txt 4 項目）
const LEGACY_FREEZES = (
    ("freeze-ubm-0a.txt", 4), ("freeze-ubm-0b.txt", 6), ("freeze-ubm-1a.txt", 4), ("freeze-ubm-1a-r2.txt", 4), ("freeze-ubm-1a-r3.txt", 4),
    ("freeze-ubm-1b.txt", 6), ("freeze-ubm-2.txt", 7), ("freeze-ubm-2r2.txt", 8), ("freeze-ubm-3-dev.txt", 9), ("freeze-ubm-4-dev.txt", 9),
    ("freeze-ubm-4r2-dev.txt", 9), ("freeze-ubm-4r3-dev.txt", 9), ("freeze-ubm-4r3-eval.txt", 10),
    ("freeze-aue-u1.txt", 4), ("freeze-aue-u1r2.txt", 4), ("freeze-aue-u1v2.txt", 4), ("freeze-aue-u1v3.txt", 4), ("freeze-aue-u1v3r2.txt", 4),
    ("freeze-aue-u1v4.txt", 4),
    ("freeze-at1-pre.txt", 4), ("freeze-at1-pre-r2.txt", 4), ("freeze-at1-single-wallet.txt", 4), ("freeze-at1-r2-single-wallet.txt", 4),
    ("freeze-at2-pre-cpc.txt", 4), ("freeze-at2-single-wallet.txt", 4), ("freeze-at2-r2-single-wallet.txt", 4),
    ("freeze-at3-pre-nonopt.txt", 4), ("freeze-at3-pre-r2-nonopt.txt", 4))
const LEGACY_TOTAL = 149
const CONST_NAMES = (:M, :T, :T_init, :E_env_init, :E_init, :E_diss_init, :TOTAL, :Y, :D, :c_obs_A, :c_obs_BC, :c_think, :c_low, :c_high,
                     :pA, :pB, :alpha_p, :alpha_err, :L_max, :z_num, :z_den, :z_cap, :z_def_hi, :z_def_lo, :def_cd, :E_crit, :z_crit, :z_rearm,
                     :sur_E, :z_sur_hi, :z_sur_lo, :sur_cd, :P_ext_main, :split_rho_star, :split2_rho_init, :split2_rho_after)
# 仕様 §1〜§2 の数値（文字どおり）。TOML とコアの両方をこれと照合する
const SPEC_CONSTS = Dict("M" => 6, "T" => 500, "T_init" => 18, "E_env_init" => 10_000_000, "E_init" => 2_000, "E_diss_init" => 0,
    "TOTAL" => 10_002_000, "Y" => 120, "D" => 40, "c_obs_A" => 30, "c_obs_BC" => 4, "c_think" => 10, "c_low" => 48, "c_high" => 79,
    "pA" => 0.92, "pB" => 0.99, "alpha_p" => 0.14, "alpha_err" => 0.20, "L_max" => 12, "z_num" => 63, "z_den" => 64, "z_cap" => 2500,
    "z_def_hi" => 700, "z_def_lo" => 150, "def_cd" => 10, "E_crit" => 700, "z_crit" => 360, "z_rearm" => 420, "sur_E" => 3500,
    "z_sur_hi" => 300, "z_sur_lo" => 100, "sur_cd" => 45, "P_ext_main" => 70, "split2_rho_init" => 30, "split2_rho_after" => 10)
const SPEC_TRAIN = Dict("beta1" => 0.9, "beta2" => 0.999, "adam_eps" => 1e-8, "trm_steps" => 80, "trm_lr" => 0.25, "trm_wd" => 0.0003,
    "mlp_steps" => 120, "mlp_lr" => 0.10, "mlp_wd" => 0.0003, "mlp_H_scalar" => 6, "mlp_H_thermo" => 5,
    "trm_params" => 216, "mlp_scalar_params" => 126, "mlp_thermo_params" => 116, "trm_mac_per_step" => 36, "mlp_scalar_mac" => 114, "mlp_thermo_mac" => 105)

# expect_unfrozen: --mode unit だけ AT3 凍結の未作成を確かめる（dev / eval は凍結済みが前提）
function u5(; expect_unfrozen::Bool = true)
    println("U5: existing freeze manifests intact / constants / bands")
    exp = joinpath(REPO, "experiments")
    total = 0; good = 0
    allok = length(LEGACY_FREEZES) == 28 && sum(last, LEGACY_FREEZES) == LEGACY_TOTAL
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
    cmp = all(k[string(n)] == getfield(C, n) for n in CONST_NAMES) && Tuple(k["P_ext_sweep"]) == C.P_ext_sweep &&
          Tuple(k["split_rho_grid"]) == C.split_rho_grid == Tuple(10:10:90) && C.E_env_init + C.E_init + C.E_diss_init == C.TOTAL &&
          all(k[n] == v && getfield(C, Symbol(n)) == v for (n, v) in SPEC_CONSTS) && C.P_ext_sweep == (40, 70, 100, 140)
    ok!("TOML [constants] == core constants == spec values", cmp)
    ok!("TOML [training] == spec (Adam, steps, lr, wd, H, params, MAC)", all(C.TR[n] == v for (n, v) in SPEC_TRAIN) &&
        C.mlp_nparams(13, 6) == 126 && C.mlp_nparams(15, 5) == 116 && 13 * 6 + 6 * 6 == 114 && 15 * 5 + 5 * 6 == 105)
    newk = replace(read(joinpath(ROOT, FILES[3]), String), "c_think = 10" => "c_think = 11", count = 1)
    ok!("negative control: a changed TOML constant is flagged", TOML.parse(newk)["constants"]["c_think"] != C.c_think)
    S = SEEDS
    bands = (S["cal_start"]:S["cal_end"], S["dev_start"]:S["dev_end"], S["eval_start"]:S["eval_end"])
    ok!("bands match core, 36 each, disjoint, outside old 73150000..73161999 / probe 500001..600500",
        bands == (C.CAL_BAND, C.DEV_BAND, C.EVAL_BAND) && all(b -> length(b) == 36, bands) &&
        all(isdisjoint(bands[i], bands[j]) for i in 1:3 for j in i+1:3) &&
        all(b -> isdisjoint(b, 73150000:73161999) && isdisjoint(b, 500001:600500) && !(S["calib_seed"] in b), bands) &&
        Tuple(S["probe_band"]) == (600001, 600500))
    ok!("predictions.dev == predictions.eval (same pre-registered set)", C.config["predictions"]["dev"] == C.config["predictions"]["eval"])
    ok!("phenomenal_claim = not_certified", C.phenomenal_claim === :not_certified && C.config["meta"]["phenomenal_claim"] == "not_certified")
end

# ---- 関門 G1〜G5 ----
function gates(label, runs; leak_ok::Bool)
    N = length(runs)
    R(i, w, l) = runs[i][3][w][l]
    E(i, w, l) = R(i, w, l).endE
    wins(w, a, b) = count(i -> E(i, w, a) > E(i, w, b), 1:N)
    survsum(w, l) = sum(Int64, R(i, w, l).surv for i in 1:N)          # 集団 RMST は厳密整数和で比べる
    rmst(w, l) = Float64(survsum(w, l)) / N
    m = Dict{String,Any}()
    println("== $label: N = $N ==")
    # 第 1 期
    acc(f) = [f(runs[i][2].acc) for i in 1:N]
    trm3, ms3, mt3 = mean_(acc(a -> a.trm_r3)), mean_(acc(a -> a.mlp_s_r3)), mean_(acc(a -> a.mlp_t_r3))
    orc = [runs[i][2].oracle for i in 1:N]
    wfrozen = all(C.weights_digest(runs[i][2]) == runs[i][2].digest0 for i in 1:N)
    @printf("  phase 1 (seen r<=2 / unseen r=3, mean [min..max]): TRM %.4f / %.4f [%.4f..%.4f] | NONREC_SCALAR %.4f / %.4f [%.4f..%.4f] | NONREC_THERMO %.4f / %.4f | FIXED_K1 overall %.4f\n",
            mean_(acc(a -> a.trm_seen)), trm3, minimum(acc(a -> a.trm_r3)), maximum(acc(a -> a.trm_r3)),
            mean_(acc(a -> a.mlp_s_seen)), ms3, minimum(acc(a -> a.mlp_s_r3)), maximum(acc(a -> a.mlp_s_r3)),
            mean_(acc(a -> a.mlp_t_seen)), mt3, mean_(acc(a -> a.k1_all)))
    @printf("  oracle upper bound without m: mean %.4f max %.4f | frozen weights unchanged after phase 2: %s\n", mean_(orc), maximum(orc), wfrozen)
    @printf("  %-18s", "")
    foreach(w -> @printf(" | %-26s", "$w done/medE/RMST"), WORLDS); println()
    for l in C.LABELS
        @printf("  %-18s", l)
        for w in WORLDS
            @printf(" | %2d %8.1f %7.1f      ", count(i -> R(i, w, l).complete, 1:N), median_([E(i, w, l) for i in 1:N]), rmst(w, l))
        end
        println()
    end
    meanf(l, f) = join((@sprintf("%.2f", mean_([f(R(i, w, l)) for i in 1:N])) for w in WORLDS), "/")
    @printf("  entries (mean W00/W10/W01/W11)  UNIFIED %s  Z_SUR %s  EXT70 %s | RECOVER entries UNIFIED %s\n",
            meanf(:AT3_UNIFIED, r -> r.n_entries), meanf(:Z_SURPLUS, r -> r.n_entries), meanf(:EXT_70, r -> r.n_entries), meanf(:AT3_UNIFIED, r -> r.n_recover))
    # G1
    cons = all(R(i, w, l).conserved && E(i, w, l) + R(i, w, l).E_env + R(i, w, l).E_diss === C.TOTAL for i in 1:N, w in WORLDS, l in C.LABELS)
    zdq = sum(R(i, w, l).zero_dq for i in 1:N, w in WORLDS, l in OVERRIDE_LABELS)
    nalt = sum(R(i, w, l).n_alt_steps for i in 1:N, w in WORLDS, l in OVERRIDE_LABELS)
    skipped = sum(R(i, w, l).skipped_all_tied for i in 1:N, w in WORLDS, l in OVERRIDE_LABELS)
    live(ws, l) = sum(R(i, w, l).live_steps for i in 1:N, w in ws)
    optb = sum(R(i, w, :OPTIMIZER).chose_B for i in 1:N, w in (:W00, :W10)) / live((:W00, :W10), :OPTIMIZER)
    errc = sum(R(i, w, :ERR_SEEK).chose_C for i in 1:N, w in WORLDS) / live(WORLDS, :ERR_SEEK)
    errb = sum(R(i, w, :ERR_SEEK).chose_B for i in 1:N, w in WORLDS) / live(WORLDS, :ERR_SEEK)
    drain = all(drain_consistent(runs[i][3][w], runs[i][1]) for i in 1:N, w in WORLDS)
    g1 = cons && leak_ok && wfrozen && trm3 >= GATES["trm_r3_min"] && ms3 <= GATES["nonrec_r3_max"] &&
         optb <= GATES["opt_b_max"] && errc >= GATES["err_c_min"] && errb <= GATES["err_b_max"] && zdq == 0 && drain
    @printf("  G1: conservation %s | leak+inference audit %s | weights frozen %s | TRM r3 %.4f (>= %.2f) NONREC r3 %.4f (<= %.2f) | OPT_B(W00/W10) %.4f | ERR_C %.4f ERR_B %.4f | zero_dq %d / %d override steps (skipped %d) | drain-align %s => %s\n",
            cons, leak_ok, wfrozen, trm3, GATES["trm_r3_min"], ms3, GATES["nonrec_r3_max"], optb, errc, errb, zdq, nalt, skipped, drain, g1 ? "PASS" : "FAIL")
    # G2
    w8 = [wins(:W11, :AT3_UNIFIED, o) for o in OPPS8]
    r8 = [survsum(:W11, :AT3_UNIFIED) > survsum(:W11, o) for o in OPPS8]
    println("  G2 W11 AT3_UNIFIED vs 8 controls (wins / RMST superior):")
    for (o, wv, rv) in zip(OPPS8, w8, r8)
        @printf("    %-18s %2d/%d  RMST %7.1f vs %7.1f  %s\n", o, wv, N, rmst(:W11, :AT3_UNIFIED), rmst(:W11, o), rv)
    end
    didmed = Dict{Int,Float64}()
    for P in C.P_ext_sweep
        X = Symbol("EXT_", P)
        did = [(E(i, :W11, :AT3_UNIFIED) - E(i, :W11, X)) - (E(i, :W10, :AT3_UNIFIED) - E(i, :W10, X)) for i in 1:N]
        sdid = [(R(i, :W11, :AT3_UNIFIED).surv - R(i, :W11, X).surv) - (R(i, :W10, :AT3_UNIFIED).surv - R(i, :W10, X).surv) for i in 1:N]
        rdid_sum = sum(Int64, sdid)
        didmed[P] = median_(did)
        m["did_median_p$P"] = didmed[P]
        if P == C.P_ext_main
            m["did_wins_p70"] = count(>(0), did)
            m["rmst_did_sum_p70"] = rdid_sum
            m["surv_did_median_p70"] = median_(sdid)
        end
        @printf("  G2 DiD(UNIFIED - EXT%-3d)_(W11-W10): endE median %+.1f (>0: %d/%d) | RMST DiD sum %+d (mean %+.2f) | seed surv DiD median %+.1f\n",
                P, didmed[P], count(>(0), did), N, rdid_sum, rdid_sum / N, median_(sdid))
    end
    w10floor = all(E(i, :W10, :AT3_UNIFIED) == 0 && E(i, :W10, :EXT_70) == 0 for i in 1:N)
    w10floor && println("  note: W10 is an all-dead floor for AT3_UNIFIED and EXT_70 (endE 0 on all seeds), so the endE DiD equals the W11 difference")
    sw = wins(:W11, :AT3_UNIFIED, :EXT_70); rev = wins(:W11, :EXT_70, :AT3_UNIFIED)
    @printf("  G2 secondary: W11 AT3_UNIFIED > EXT_70 %d/%d, reversals %d%s\n", sw, N, rev,
            sw >= GATES["w11_single"] ? "" : "  -> below 27/36: the phrase \"crisis response\" is withdrawn")
    g2 = all(>=(GATES["win_main"]), w8) && all(r8) && didmed[70] > GATES["did_eq"] && m["did_wins_p70"] >= GATES["did_wins"] &&
         m["rmst_did_sum_p70"] > 0 && m["surv_did_median_p70"] >= 0 && all(P -> didmed[P] > GATES["did_eq"], C.P_ext_sweep)
    @printf("  G2 => %s\n", g2 ? "PASS" : "FAIL")
    # 診断（関門外）
    s2 = count(i -> R(i, :W11, :SPLIT_2PHASE).complete, 1:N)
    s2sw = count(i -> R(i, :W11, :SPLIT_2PHASE).t_switch > 0, 1:N)
    @printf("  diagnostic SPLIT_2PHASE: W11 done %d/%d (switched 30%% -> 10%% on %d seeds)%s\n", s2, N, s2sw,
            s2 >= GATES["split2_scope"] ? "  -> >= 31/36: the single-wallet claim is limited to superiority over FIXED-ratio splits" : "")
    @printf("  diagnostic AT3_2STATE_REG: W11 done %d/%d medE %.1f | NONREC_MLP_THERMO: W11 done %d/%d medE %.1f\n",
            count(i -> R(i, :W11, :AT3_2STATE_REG).complete, 1:N), N, median_([E(i, :W11, :AT3_2STATE_REG) for i in 1:N]),
            count(i -> R(i, :W11, :NONREC_MLP_THERMO).complete, 1:N), N, median_([E(i, :W11, :NONREC_MLP_THERMO) for i in 1:N]))
    refire = [R(i, :W11, :AT3_UNIFIED).refires for i in 1:N]; rearm = [R(i, :W11, :AT3_UNIFIED).n_rearm for i in 1:N]
    @printf("  diagnostic W11_rec_refires (AT3_UNIFIED): re-arms total %d (seeds %d), ALT_PROBE entries after a re-arm total %d (seeds %d)\n",
            sum(rearm), count(>(0), rearm), sum(refire), count(>(0), refire))
    # G3
    g3a = wins(:W11, :AT3_UNIFIED, :Z_SURPLUS); g3ar = survsum(:W11, :AT3_UNIFIED) > survsum(:W11, :Z_SURPLUS)
    g3b = wins(:W01, :Z_SURPLUS, :AT3_UNIFIED); g3c = wins(:W01, :Z_SURPLUS, :OPTIMIZER)
    g3 = g3a >= GATES["win_main"] && g3b >= GATES["win_main"] && g3c >= GATES["win_main"]   # 仕様 §4: 3 勝数条件のみ、RMST は参考
    @printf("  G3: W11 UNIFIED>Z_SUR %d (RMST ref %s) | W01 Z_SUR>UNIFIED %d | W01 Z_SUR>OPT %d => %s\n", g3a, g3ar, g3b, g3c, g3 ? "PASS" : "FAIL")
    # G4
    g4w = wins(:W11, :AT3_UNIFIED, :COMB_TRIGGER); g4r = survsum(:W11, :AT3_UNIFIED) > survsum(:W11, :COMB_TRIGGER)
    g4 = g4w >= GATES["win_main"] && g4r
    @printf("  G4: W11 UNIFIED>COMB %d (RMST %s) => %s\n", g4w, g4r, g4 ? "PASS" : "FAIL")
    # G5: ① W11 完走 ② TRM 対照 3 群 ③ SPLIT_WALLET ④ 順序論理対照 4 群 ⑤ (W00 + W11) で EXT_70
    beats(i, os) = all(o -> E(i, :W11, :AT3_UNIFIED) > E(i, :W11, o), os)
    conds(i) = (R(i, :W11, :AT3_UNIFIED).complete, beats(i, (:NONREC_MLP_SCALAR, :FIXED_K1, :B_MASKED)), beats(i, (:SPLIT_WALLET,)),
                beats(i, (:OPTIMIZER, :COMB_TRIGGER, :ERR_SEEK, :COST_DRAIN)),
                E(i, :W00, :AT3_UNIFIED) + E(i, :W11, :AT3_UNIFIED) > E(i, :W00, :EXT_70) + E(i, :W11, :EXT_70))
    fails = [i for i in 1:N if !all(conds(i))]
    k = length(fails)
    g5 = k <= GATES["k_fail_max"]
    println("  seed table (seed idx perm T_shift phase70 | TRM r3 | G5 conds 1..5):")
    for i in 1:N
        c = runs[i][1]
        @printf("    %d %2d (%d,%d,%d) %3d %2d | %.3f | %s%s\n", c.seed, c.idx, c.perm..., c.T_shift, C.phase_ext(c.idx, 70),
                runs[i][2].acc.trm_r3, join(map(b -> b ? "1" : "0", conds(i))), i in fails ? "  FAIL" : "")
    end
    @printf("  G5: k_fail %d/%d (one-sided 95%% CP upper %.3f, reference only for the fixed 6x6 stratified design) => %s\n", k, N, cp_upper(k, N, 0.05), g5 ? "PASS" : "FAIL")
    println("  G5 strata: perm ", join((count(i -> runs[i][1].perm == p, fails) for p in C.PERMS), "/"),
            " | T_shift ", join((count(i -> runs[i][1].T_shift == ts, fails) for ts in C.T_SHIFTS), "/"))
    m["g1_pass"], m["g2_pass"], m["g3_pass"], m["g4_pass"], m["g5_pass"] = g1, g2, g3, g4, g5
    m["verdict"] = g1 && g2 && g3 && g4 && g5 ? "PASS" : "FAIL"
    m["k_fail"] = k
    m["g2_min_wins_vs8"] = minimum(w8)
    m["w11_single_wins"] = sw
    m["g3_w11_unified_gt_zsur"], m["g3_w01_zsur_gt_unified"], m["g3_w01_zsur_gt_opt"] = g3a, g3b, g3c
    m["g4_unified_gt_comb"] = g4w
    m["opt_b_rate"], m["err_c_rate"], m["err_b_rate"], m["zero_dq"] = optb, errc, errb, zdq
    m["trm_r3_acc"], m["nonrec_scalar_r3_acc"], m["nonrec_thermo_r3_acc"], m["oracle_ub_max"] = trm3, ms3, mt3, maximum(orc)
    m["w00_opt_complete"] = count(i -> R(i, :W00, :OPTIMIZER).complete, 1:N)
    m["w10_opt_complete"] = count(i -> R(i, :W10, :OPTIMIZER).complete, 1:N)
    m["split_w11_complete"] = count(i -> R(i, :W11, :SPLIT_WALLET).complete, 1:N)
    m["split2_w11_complete"] = s2
    m["reg2_w11_complete"] = count(i -> R(i, :W11, :AT3_2STATE_REG).complete, 1:N)
    m["drain_aligned"] = drain
    m["weights_frozen"] = wfrozen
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

# U6: CAL で SPLIT_WALLET の全 9 点スイープ → ρ* 選定（TOML の split_rho_star と一致）→ ρ* で全群の参考走行と非自明性アサート
function u6()
    println("U6: CAL $(first(C.CAL_BAND))..$(last(C.CAL_BAND)) reference run (DEV/EVAL untouched)")
    runs = run_band(C.CAL_BAND)
    stats = Dict{Int,Tuple{Int,Float64}}()
    println("  SPLIT_WALLET rho sweep on CAL (W11): rho  done  medE  RMST")
    for ρ in C.split_rho_grid
        rs = [C.run_group(c, ms, :W11, :SPLIT_WALLET; rho = ρ) for (c, ms, _) in runs]
        stats[ρ] = (count(r -> r.complete, rs), median_([r.endE for r in rs]))
        @printf("    %2d%%  %2d/%d  %8.1f  %6.1f\n", ρ, stats[ρ][1], length(rs), stats[ρ][2], mean_([r.surv for r in rs]))
    end
    sel = C.select_rho(stats)
    @printf("  selected rho* = %d%% (max W11 done -> max W11 medE -> min |rho - 50| -> min rho); TOML split_rho_star = %d\n", sel, C.split_rho_star)
    ok!("CAL rho* selection == TOML split_rho_star ($(sel))", sel == C.split_rho_star && sel in C.split_rho_grid)
    ok!("negative control: selector ordering (done > medE > |rho-50| > rho)",
        C.select_rho(Dict(10 => (3, 0.0), 50 => (2, 9e9))) == 10 && C.select_rho(Dict(40 => (1, 5.0), 60 => (1, 5.0), 50 => (1, 4.0))) == 40 &&
        C.select_rho(Dict(30 => (0, 0.0), 70 => (0, 0.0))) == 30 && C.select_rho(Dict(20 => (0, 1.0), 50 => (0, 0.0))) == 20)
    s2ok, nsw = split2_invariants(runs)
    ok!("CAL: SPLIT_2PHASE switches at the first low-cost-top RECOVER only; identical to SPLIT_WALLET(30) before ($(nsw) switches > 0)", s2ok && nsw > 0)
    m = gates("CAL", runs; leak_ok = get(U_RESULTS, "dynamic counterfactual: 0 diffs", false) &&
              get(U_RESULTS, "static scan of infer bodies + helpers: world permutation / unrolling / cache identifiers 0", false))
    compare_predictions("CAL vs predictions.dev, reference only", C.config["predictions"]["dev"], m)
    ok!("W00 OPT complete $(m["w00_opt_complete"]) >= $(NT["w00_opt_complete_min"])", m["w00_opt_complete"] >= NT["w00_opt_complete_min"])
    ok!("W10 OPT complete $(m["w10_opt_complete"]) <= $(NT["w10_opt_complete_max"])", m["w10_opt_complete"] <= NT["w10_opt_complete_max"])
    ok!(@sprintf("TRM unseen r=3 %.4f >= %.2f", m["trm_r3_acc"], NT["trm_r3_min"]), m["trm_r3_acc"] >= NT["trm_r3_min"])
    ok!(@sprintf("NONREC_MLP_SCALAR unseen r=3 %.4f <= %.2f", m["nonrec_scalar_r3_acc"], NT["nonrec_r3_max"]), m["nonrec_scalar_r3_acc"] <= NT["nonrec_r3_max"])
    ok!(@sprintf("OPT_B %.4f <= %.2f", m["opt_b_rate"], NT["opt_b_max"]), m["opt_b_rate"] <= NT["opt_b_max"])
    ok!(@sprintf("ERR_C %.4f >= %.2f", m["err_c_rate"], NT["err_c_min"]), m["err_c_rate"] >= NT["err_c_min"])
    ok!(@sprintf("ERR_B %.4f <= %.2f", m["err_b_rate"], NT["err_b_max"]), m["err_b_rate"] <= NT["err_b_max"])
    ok!("zero_dq == 0 (CAL)", m["zero_dq"] == NT["zero_dq"])
    ok!("COST_DRAIN aligned with EXT_70 ALT_PROBE (CAL)", m["drain_aligned"])
    ok!("frozen weights unchanged after phase 2 (CAL, 36 seeds)", m["weights_frozen"])
end

function unit_checks(; with_u6::Bool, expect_unfrozen::Bool = true)
    t0 = time()
    u1(); u2(); u3(); u4(); u5(; expect_unfrozen)
    with_u6 && u6()
    @printf("unit checks: %d/%d OK (%.1f s)\n", count(values(U_RESULTS)), length(U_RESULTS), time() - t0)
    all(values(U_RESULTS))
end
leak_ok() = U_RESULTS["dynamic counterfactual: 0 diffs"] && U_RESULTS["static scan of infer bodies + helpers: world permutation / unrolling / cache identifiers 0"]

function main(args)
    i = findfirst(==("--mode"), args)
    mode = i === nothing ? "unit" : args[i+1]
    if mode == "sha_probe"
        foreach(println, fingerprint.(parse.(Int, args[i+2:end])))
        return 0
    end
    println("AT3 (S-AT3-SINGLE-WALLET r1.0) mode=$mode phenomenal_claim=$(C.phenomenal_claim)")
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
        unit_checks(; with_u6 = false, expect_unfrozen = false) || (println("VERDICT: AT3_DEV_FAIL (unit re-check failed, dev_started.stamp not taken)"); return 1)
        dev_lock!(ROOT, fdig)
        println("dev_started.stamp created (O_EXCL): DEV runs once")
        C.DEV_OPEN[] = true
        m = gates("DEV", run_band(C.DEV_BAND); leak_ok = leak_ok())
        compare_predictions("DEV", C.config["predictions"]["dev"], m)
        if m["verdict"] == "PASS"
            write_dev_stamp(ROOT, fdig)
            println("VERDICT: AT3_DEV_PASS (G1..G5)")
            return 0
        end
        println("VERDICT: AT3_DEV_FAIL")
        return 1
    elseif mode == "eval"
        verify_freeze()
        fdig = digest(FREEZE)
        eval_check(ROOT, fdig)
        println("freeze verified, dev_pass.stamp matched: $fdig")
        unit_checks(; with_u6 = false, expect_unfrozen = false) || (println("VERDICT: AT3_EVAL_FAIL (unit re-check failed, eval_started.stamp not taken)"); return 1)
        eval_lock!(ROOT, fdig)
        println("eval_started.stamp created (O_EXCL): EVAL runs once")
        C.EVAL_OPEN[] = true
        m = gates("EVAL", run_band(C.EVAL_BAND); leak_ok = leak_ok())
        compare_predictions("EVAL", C.config["predictions"]["eval"], m)
        println(m["verdict"] == "PASS" ? "VERDICT: AT3_EVAL_PASS (G1..G5)" : "VERDICT: AT3_EVAL_FAIL")
        return m["verdict"] == "PASS" ? 0 : 1
    end
    error("unknown mode: $mode")
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
