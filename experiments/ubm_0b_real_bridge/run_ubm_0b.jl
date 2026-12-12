# UBM-0b ランナー: julia run_ubm_0b.jl --mode unit | dev | eval
# 実 universal-brain-xtiny（eeg）の 1-bit 固定射影 ŷ を、凍結 UBM0aCore（1 バイトも変えず include）の cue へ流す。
# 設計正本: discussion/notes/D-UBM-0b-REAL-EEG-BRIDGE.md (r1.0)。
# unit は dev/eval シード帯を使わず、eval 区間（S001 の [3840, 9600)）と S002 に触れない（Python 側も calib 区間だけを読む）。
# dev/eval は凍結検証ガード（freeze-ubm-0b.txt の 6 行）を通った場合のみ走る。CC BY-NC 派生物はリポジトリ外にだけ書く。
using TOML, SHA, Statistics, Dates

include(joinpath(@__DIR__, "..", "ubm_0a_multiscale_bridge", "ubm_0a_core.jl"))
using .UBM0aCore
const U = UBM0aCore

const HERE = @__DIR__
const ROOT = normpath(joinpath(HERE, "..", ".."))
const DESIGN_REL = "discussion/notes/D-UBM-0b-REAL-EEG-BRIDGE.md"
const PRED_REL = "experiments/ubm_0b_real_bridge/ubm_0b_predictions.toml"
const SHIM_REL = "experiments/ubm_0b_real_bridge/ubm_compat_shim.py"
const EXTRACT_REL = "experiments/ubm_0b_real_bridge/ubm_0b_extract.py"
const RUN_REL = "experiments/ubm_0b_real_bridge/run_ubm_0b.jl"
const CORE_REL = "experiments/ubm_0a_multiscale_bridge/ubm_0a_core.jl"
const FREEZE_REL = "experiments/freeze-ubm-0b.txt"
const SCHEMA_0B = "ubm-0b/1"
const T_SPLIT = 1000
const E2E_PREFIX_EPISODES = 48          # 時刻順 96 エピソードのうち前半 48 に非改変窓、後半に改変域と交わる窓
const _DRAW_SALT = UInt64(0x0B0B_EE60_D2A1_0001)
const _FLIP_SALT = UInt64(0x0B0B_F11F_0000_0002)

sha_file(rel) = bytes2hex(open(sha256, joinpath(ROOT, rel)))

function parse_mode(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: --mode unit|dev|eval"); exit(64))
    m = args[i+1]
    m in ("unit", "dev", "eval") || (println("unknown mode: $m"); exit(64))
    return m
end

inside_repo(p) = startswith(realpath(p) * "/", realpath(ROOT))

# ---------------------------------------------------------------- Python 抽出器の呼び出し
function run_python(pred, pyargs::Vector{String}; dir::AbstractString)
    ea = pred["external_assets"]
    py = ea["venv_python"]
    venv = dirname(dirname(py))
    env = copy(ENV)
    env["HF_HUB_OFFLINE"] = "1"
    env["HF_HOME"] = joinpath(venv, "hf_cache")
    env["MPLCONFIGDIR"] = joinpath(venv, "mpl_cache")
    env["OMP_NUM_THREADS"] = "1"; env["MKL_NUM_THREADS"] = "1"; env["OPENBLAS_NUM_THREADS"] = "1"
    cmd = setenv(Cmd(`$py -I -B $(joinpath(ROOT, EXTRACT_REL)) $pyargs`; dir=dir), env)   # -B: リポジトリに .pyc を書かない
    out = IOBuffer(); err = IOBuffer()
    p = run(pipeline(ignorestatus(cmd); stdout=out, stderr=err))
    so = String(take!(out)); se = String(take!(err))
    for ln in split(so, '\n'); isempty(ln) || println("     py| ", ln); end
    if p.exitcode != 0
        for ln in last(split(se, '\n'), 15); println("     py-err| ", ln); end
    end
    return p.exitcode, so
end

# ---------------------------------------------------------------- 実脳波窓ストリーム
struct Win
    key::String
    y::Int
    y_hat::Int
end
pools_of(rows) = (Win[Win(r["key"], r["y"], r["y_hat"]) for r in rows if r["y"] == 0],
                  Win[Win(r["key"], r["y"], r["y_hat"]) for r in rows if r["y"] == 1])
acc_rows(rows) = (count(r -> r["y"] == r["y_hat"], rows), length(rows))

block_matrix(raw::U.RawStream) = (m = zeros(Int8, U.N_BLOCKS, 3);
                                   for b in 0:U.N_BLOCKS-1, s in 1:3; m[b+1, s] = U.block_labels(raw, b)[s]; end; m)

"各（ブロック, 尺度）エピソードで、正解クラス c の窓プールから SplitMix64(seed ⊻ salt) で 1 窓を抽選し、その ŷ を返す。
 AUE へ渡るのは ŷ から符号化した tokens だけ（正解 y は抽選と環境採点だけに使う）。"
function draw_hat(blab::Matrix{Int8}, pools, seed::Integer)
    r = U.SplitMix64(reinterpret(UInt64, Int64(seed)) ⊻ _DRAW_SALT)
    hat = zeros(Int8, U.N_BLOCKS, 3); picks = Matrix{String}(undef, U.N_BLOCKS, 3)
    for b in 1:U.N_BLOCKS, s in 1:3
        P = pools[blab[b, s] + 1]
        w = P[Int(U.next!(r) % UInt64(length(P))) + 1]
        hat[b, s] = Int8(w.y_hat); picks[b, s] = w.key
    end
    return hat, picks
end

"(真値の生入力, ŷ の生入力, frames, truth)。ノイズは真値側と同じ開ループ系列。"
function real_stream(seed::Integer, noisy::Bool, pools)
    raw = U.generate_raw_stream(seed, noisy)
    hat, _ = draw_hat(block_matrix(raw), pools, seed)
    rawh = U.raw_from_block_labels(hat, raw.noise, raw.seed, noisy)
    return raw, rawh, U.encode_frames(rawh), U.make_truth(raw; source_mode="ubm0b_real_eeg")
end

"YOKED_IND: 独立シード seed+1_000_000 の正解列で抽選した ŷ の cue（ノイズ・truth は元のまま）。"
function real_yoked_frames(seed::Integer, noisy::Bool, pools, noise::Vector{Int32})
    yraw = U.generate_raw_stream(Int64(seed) + 1_000_000, noisy)
    hat, _ = draw_hat(block_matrix(yraw), pools, Int64(seed) + 1_000_000)
    return U.encode_frames(U.raw_from_block_labels(hat, noise, Int64(seed), noisy))
end

"SYNTH_FLIP_p: 正解ブロック列の各要素を確率 p で独立反転した合成 cue（記述診断）。"
function synth_flip_frames(raw::U.RawStream, p::Float64)
    r = U.SplitMix64(reinterpret(UInt64, raw.seed) ⊻ _FLIP_SALT)
    m = block_matrix(raw)
    for b in 1:U.N_BLOCKS, s in 1:3
        u = Float64(U.next!(r) >> 11) * 2.0^-53
        u < p && (m[b, s] = Int8(1) - m[b, s])
    end
    return U.encode_frames(U.raw_from_block_labels(m, raw.noise, raw.seed, raw.noisy))
end

# ---------------------------------------------------------------- エンドツーエンド因果検査（§2.2 の 2）
"Python の改変前・改変後の窓結果で、同一抽選列（時刻順の前半 48 エピソードに非改変窓、後半に改変域と交わる窓）を
 組み、frames.jsonl → read_frames_jsonl → run_episode を通して、最初に交わる窓が入る直前の歩まで tokens と行動が一致すること。
 force_flip は陰性対照（改変後の最初のエピソードの ŷ を反転し、検査が不一致を捉えること）。"
function e2e_causal(cz, seed::Integer, dir::AbstractString; force_flip::Bool=false)
    prefix = cz["prefix"]; cross = cz["crossing"]; split_s = cz["split_sample"]
    geom_ok = all(p -> p["end_sample"] <= split_s, prefix) && all(c -> c["end_sample"] > split_s, cross) &&
              !isempty(prefix) && !isempty(cross)
    sha_ok = all(p -> p["exact"] == true && p["pre"]["emb_sha256"] == p["post"]["emb_sha256"], prefix)
    raw = U.generate_raw_stream(seed, false); tr = U.make_truth(raw; source_mode="ubm0b_real_eeg")
    eps = sort(vec([(U.BLOCK_LEN * b + U.EPISODE[s][1], b, s) for b in 0:U.N_BLOCKS-1, s in 1:3]))
    K = E2E_PREFIX_EPISODES
    function build(which)
        hat = zeros(Int8, U.N_BLOCKS, 3)
        for (k, (_, b, s)) in enumerate(eps)
            w = k <= K ? prefix[(k - 1) % length(prefix) + 1] : cross[(k - K - 1) % length(cross) + 1]
            yh = Int(w[which]["y_hat"])
            force_flip && which == "post" && k == 1 && (yh = 1 - yh)
            hat[b+1, s] = Int8(yh)
        end
        fr = U.encode_frames(U.raw_from_block_labels(hat, raw.noise, raw.seed, false))
        path = joinpath(dir, "e2e_$(which)$(force_flip ? "_neg" : "").jsonl")
        U.write_frames_jsonl(path, fr; channel_id="ubm0b_eeg")
        fr2, _ = U.read_frames_jsonl(path)
        return fr, fr2
    end
    t_first = eps[K+1][1]
    fpre0, fpre = build("pre"); fpost0, fpost = build("post")
    rpre = U.run_episode(fpre, tr, U.AueConfig()); rpost = U.run_episode(fpost, tr, U.AueConfig())
    tok_ok = fpre[1:t_first-1] == fpost[1:t_first-1]
    act_ok = rpre.actions[1:t_first-1] == rpost.actions[1:t_first-1]
    rt_ok = fpre == fpre0 && fpost == fpost0
    return (geometry=geom_ok, emb_sha=sha_ok, tokens=tok_ok, actions=act_ok, roundtrip=rt_ok, t_first=t_first,
            pass=geom_ok && sha_ok && tok_ok && act_ok && rt_ok)
end

"0a と同じ符号化器水準の因果検査（ŷ 系列の未来サフィックス差替で t <= t_split の tokens・行動が一致、行動非依存）。"
function token_causal_ok(rawh1::U.RawStream, rawh2::U.RawStream, truth_raw::U.RawStream, ts::Int)
    rawm = U.splice_raw(rawh1, rawh2, ts)
    f1 = U.encode_frames(rawh1); fm = U.encode_frames(rawm)
    tr = U.make_truth(truth_raw; source_mode="ubm0b_real_eeg")
    r1 = U.run_episode(f1, tr, U.AueConfig()); rm = U.run_episode(fm, tr, U.AueConfig())
    alt = [((r1.actions[t] % 4) + 1) for t in 1:U.T_MAX]
    ol = U.encode_frames(rawh1; actions=r1.actions) == U.encode_frames(rawh1; actions=alt) == f1
    return f1[1:ts] == fm[1:ts] && r1.actions[1:ts] == rm.actions[1:ts] && ol
end

# ---------------------------------------------------------------- 来歴・外側ラッパー（§3）
function write_provenance_ubm0b(path, pred, info::Dict; generator_seed::Integer)
    ea = pred["external_assets"]
    pairs = Any["schema_version" => SCHEMA_0B, "encoder_id" => ea["encoder_id"], "code_license" => ea["code_license"],
                "weights_license" => ea["weights_license"], "weights_sha256" => info["weights_sha256"],
                "shim_sha256" => info["shim_sha256"], "extract_cfg_sha256" => info["extract_cfg_sha256"],
                "table_sha256" => get(info, "table_sha256", "none"), "eeg_dataset" => ea["eeg_dataset"],
                "eeg_attribution" => ea["eeg_attribution"], "model_attribution" => ea["model_attribution"],
                "ubm0a_core_sha256" => pred["meta"]["ubm0a_core_sha256"], "generator_seed" => Int64(generator_seed),
                "license_taint" => pred["meta"]["license_taint"], "phenomenal_claim" => "not_certified", "open_loop" => true]
    for id in ("S001R01", "S001R02", "S002R01", "S002R02")
        push!(pairs, "$(id)_sha256" => get(info, "$(id)_sha256", "not_computed_before_eval"))
    end
    for (k, v) in sort(collect(get(info, "versions", Dict{String,Any}())))
        push!(pairs, "version_$k" => string(v))
    end
    open(io -> println(io, U.json_obj(pairs)), path, "w")
end

"凍結 run_episode の結果を、provenance.json の license_taint を明示的に付けて書き出す（コアの writer は \"none\" 固定のため）。"
function write_emissions_ubm0b_jsonl(path, r::U.RunResult, provenance_path)
    lt = U.read_provenance_json(provenance_path)["license_taint"]
    lt == "cc_by_nc_4_0" || error("provenance license_taint must be cc_by_nc_4_0, got $lt")
    open(path, "w") do io
        for t in 1:length(r.actions)
            a = r.actions[t]
            println(io, U.json_obj(("schema_version" => U.SCHEMA_VERSION, "frame_id" => t, "direction" => "out",
                                    "actuator_id" => "aue_choice4", "action_id" => a, "action_issued_t_sec" => U.t_sec_of(t),
                                    "next_obs_acquired_t_sec" => U.t_sec_of(t) + 1.0, "emission_vec" => [Int(a == k) for k in 1:4],
                                    "energy" => r.E_body_traj[t], "alive" => r.alive_traj[t], "license_taint" => lt,
                                    "phenomenal_claim" => "not_certified")))
        end
    end
end

"全行 license_taint == cc_by_nc_4_0 かつ phenomenal_claim == not_certified（provenance も）。"
function license_rows_ok(emissions_path, provenance_path, pred)
    want = pred["meta"]["license_taint"]
    pv = U.read_provenance_json(provenance_path)
    em = try; U.read_emissions_jsonl(emissions_path); catch; return false; end
    return pv["license_taint"] == want && pv["phenomenal_claim"] == "not_certified" &&
           all(r -> get(r, "license_taint", "") == want && get(r, "phenomenal_claim", "") == "not_certified", em)
end

function bridge_roundtrip_0b(d, fr, tr, r, seed, pred, info)
    ff = joinpath(d, "frames.jsonl"); ft = joinpath(d, "eval_truth.jsonl")
    fp = joinpath(d, "provenance.json"); fe = joinpath(d, "emissions.jsonl")
    U.write_frames_jsonl(ff, fr; channel_id="ubm0b_eeg"); U.write_eval_truth_jsonl(ft, tr)
    write_provenance_ubm0b(fp, pred, info; generator_seed=seed); write_emissions_ubm0b_jsonl(fe, r, fp)
    fr2, fids = U.read_frames_jsonl(ff); tr2 = U.read_eval_truth_jsonl(ft)
    pv = U.read_provenance_json(fp); em = U.read_emissions_jsonl(fe)
    ok_f = fr2 == fr && fids == collect(1:U.T_MAX)
    ok_t = all(i -> tr2[i].frame_id == tr[i].frame_id && tr2[i].y_true == tr[i].y_true && tr2[i].active_scale == tr[i].active_scale &&
                    tr2[i].is_query == tr[i].is_query && tr2[i].is_noisy_tv == tr[i].is_noisy_tv && tr2[i].source_mode == tr[i].source_mode,
               eachindex(tr))
    ok_p = pv["generator_seed"] == seed && pv["weights_sha256"] == pred["external_assets"]["weights_sha256"] && pv["open_loop"] == true
    ok_e = length(em) == U.T_MAX && all(i -> em[i]["action_id"] == r.actions[i] && em[i]["energy"] == r.E_body_traj[i] &&
                                             em[i]["alive"] == r.alive_traj[i], eachindex(em))
    ok_l = license_rows_ok(fe, fp, pred)
    r2 = U.run_episode(fr2, tr2, U.AueConfig())
    ok_r = r2.actions == r.actions && r2.E_body_traj == r.E_body_traj
    println("     frames=$ok_f truth=$ok_t provenance=$ok_p emissions=$ok_e license_rows=$ok_l replay_from_files=$ok_r")
    return ok_f && ok_t && ok_p && ok_e && ok_l && ok_r
end

# ---------------------------------------------------------------- 判定（0a と同じ基準、§4 の優先順）
function compare_alive(a::Vector{Int}, b::Vector{Int}, gate)
    d = a .- b
    wins = count(>(0), d); ties = count(==(0), d); med = median(d)
    return (wins=wins, ties=ties, losses=count(<(0), d), median=med,
            pass=wins >= gate["min_wins_of_32"] && med >= gate["min_median_alive_diff"])
end
run_cons_ok(r::U.RunResult, g1) = r.cons_err_max <= g1["max_conservation_error"] && r.neg_pool_events <= g1["max_negative_pool_events"]
g4_posctrl_ok(pos, intact, g4) = all(i -> pos[i] <= g4["posctrl_max_alive_every_seed"] &&
                                          intact[i] - pos[i] >= g4["posctrl_min_drop_vs_intact_every_seed"], eachindex(pos))
g5_ok(p, g5) = p.unperturbed_max_diff <= g5["unperturbed_max_diff"] && p.pre_harvest_balance_max_diff <= g5["pre_harvest_balance_max_diff"] &&
               p.n_non_tied >= g5["min_n_non_tied"] && p.target_non_tied_flip_rate >= g5["target_non_tied_flip_rate"] &&
               p.other_scale_immediate_diff <= g5["other_scale_immediate_diff"]
acc_pct(r::U.RunResult, s::Int) = 100.0 * r.hits[s] / 32

"凍結・B1 不成立 > チャネル不足 > B2〜B5 未達 > 合格。"
function decide_verdict(b1_ok::Bool, channel_ok::Bool, failed::Vector{String})
    b1_ok || return "UBM_0B_INVALID [failed: B1]"
    channel_ok || return "UBM_0B_CHANNEL_FAIL"
    isempty(failed) || return "UBM_0B_FAIL [failed: $(join(failed, ", "))]"
    return "UBM_0B_PASS"
end

# ---------------------------------------------------------------- unit
function run_unit(pred)
    fails = String[]
    check(name, ok) = (println(ok ? "  PASS " : "  FAIL ", name); ok || push!(fails, name); ok)
    seed0 = pred["seeds"]["unit_dummy_seed"]
    S = pred["seeds"]
    (seed0 in S["dev_start"]:S["dev_end"] || seed0 in S["eval_start"]:S["eval_end"]) && (println("unit seed overlaps dev/eval"); exit(2))

    println("[U0] 予測ファイルと設計書・凍結 0a コアの一致")
    check("design_doc_sha256", sha_file(DESIGN_REL) == pred["meta"]["design_doc_sha256"])
    check("ubm0a_core_sha256 (include target unchanged)", sha_file(CORE_REL) == pred["meta"]["ubm0a_core_sha256"] &&
                                                         pred["meta"]["ubm0a_core_rel"] == CORE_REL)
    check("license_taint/phenomenal_claim in predictions", pred["meta"]["license_taint"] == "cc_by_nc_4_0" &&
                                                         pred["meta"]["phenomenal_claim"] == "not_certified")

    mktempdir() do d
        inside_repo(d) && (println("tempdir inside repo"); exit(2))
        println("[U1] Python 抽出器 --mode unit（calib 区間 [0, 3840) のみ、eval 区間・S002 非接触）")
        cbp = joinpath(d, "unit_causal_bundle.json")
        code, so = run_python(pred, ["--mode", "unit", "--out-dir", joinpath(d, "py"), "--causal-bundle-out", cbp]; dir=d)
        check("python unit exit 0 and PY_UNIT_PASS", code == 0 && occursin("PY_UNIT_PASS", so))
        if !isfile(cbp)
            check("causal bundle exists", false)
            println("UNIT_FAIL: ", join(fails, "; ")); exit(1)
        end
        rep = U.parse_json(read(joinpath(d, "py", "unit_report.json"), String))
        for k in ("weights_sha256", "rmsnorm_reference", "load_strict_missing0_unexpected0_finite", "determinism_2x_bytes",
                  "half_window_variance_ratio", "calib_mu_diff_norm_gt_0", "causal_split_2560_prefix_bytes_exact",
                  "leaky_negative_control_detected")
            check("py: $k", get(rep["checks"], k, false) == true)
        end
        keys = rep["info"]["state_dict_keys"]
        check("py: missing_keys == [] and unexpected_keys == [] ($(keys["n_matched"])/$(keys["n_model_keys"]) matched)",
              isempty(keys["missing_keys"]) && isempty(keys["unexpected_keys"]) && keys["n_matched"] == keys["n_model_keys"])
        check("py: read_max_sample == 3840 (eval sealed)", rep["info"]["read_max_sample"] == 3840)
        cb = U.parse_json(read(cbp, String))
        check("bundle weights_sha256 == predictions", cb["weights_sha256"] == pred["external_assets"]["weights_sha256"])
        check("bundle calib windows all end <= 3840 (18 windows)",
              length(cb["calib"]) == 18 && all(r -> r["end_sample"] <= 3840, cb["calib"]))

        println("[U2] エンドツーエンド因果検査（split_sample=$(cb["causal"]["split_sample"])）")
        e = e2e_causal(cb["causal"], seed0, d)
        println("     geometry=$(e.geometry) emb_sha=$(e.emb_sha) tokens=$(e.tokens) actions=$(e.actions) roundtrip=$(e.roundtrip) t_first=$(e.t_first)")
        check("E2E causal prefix (tokens and actions identical before first crossing window)", e.pass)
        en = e2e_causal(cb["causal"], seed0, d; force_flip=true)
        check("NEG E2E forced flip before t_first detected (tokens=$(en.tokens))", !en.pass)

        println("[U3] JSONL 4 ファイル ラウンドトリップ（実 ŷ、calib 9+9 窓プール、ダミーシード）")
        pools = pools_of(cb["calib"])
        check("calib pools 9+9", length(pools[1]) == 9 && length(pools[2]) == 9)
        raw, rawh, fr, tr = real_stream(seed0, true, pools)
        check("cue_query_collisions == 0", U.cue_query_collisions(fr) == 0)
        r = U.run_episode(fr, tr, U.AueConfig())
        check("conservation error 0 / negative pools 0", run_cons_ok(r, pred["gates"]["B1"]))
        info = Dict{String,Any}("weights_sha256" => cb["weights_sha256"], "shim_sha256" => cb["shim_sha256"],
                                "extract_cfg_sha256" => cb["extract_cfg_sha256"])
        bd = joinpath(d, "bridge"); mkpath(bd)
        check("bridge round-trip + license rows", bridge_roundtrip_0b(bd, fr, tr, r, seed0, pred, info))
        check("token-level causal prefix (t_split=$T_SPLIT)",
              token_causal_ok(rawh, real_stream(seed0 + 2_000_000, true, pools)[2], raw, T_SPLIT))

        println("[U4] 陰性対照")
        fe = joinpath(bd, "emissions.jsonl"); fp = joinpath(bd, "provenance.json")
        lines = readlines(fe)
        lines[777] = replace(lines[777], "\"license_taint\":\"cc_by_nc_4_0\"" => "\"license_taint\":\"none\"")
        bad = joinpath(bd, "emissions_tampered.jsonl"); open(io -> foreach(l -> println(io, l), lines), bad, "w")
        check("NEG license_taint == \"none\" tamper detected", !license_rows_ok(bad, fp, pred))
        badp = joinpath(bd, "provenance_tampered.json")
        write(badp, replace(read(fp, String), "\"license_taint\":\"cc_by_nc_4_0\"" => "\"license_taint\":\"none\""))
        check("NEG provenance license_taint tamper detected", !license_rows_ok(fe, badp, pred))
        refused = try; write_emissions_ubm0b_jsonl(joinpath(bd, "x.jsonl"), r, badp); false; catch; true; end
        check("NEG wrapper refuses provenance without cc_by_nc_4_0", refused)
        rt = U.run_episode(fr, tr, U.AueConfig(tamper_cons_at=777))
        check("NEG conservation +1 tamper detected", !run_cons_ok(rt, pred["gates"]["B1"]))
        cases = [((false, false, ["B2"]), "UBM_0B_INVALID [failed: B1]"), ((false, true, String[]), "UBM_0B_INVALID [failed: B1]"),
                 ((true, false, ["B2", "B3"]), "UBM_0B_CHANNEL_FAIL"), ((true, false, String[]), "UBM_0B_CHANNEL_FAIL"),
                 ((true, true, ["B3"]), "UBM_0B_FAIL [failed: B3]"), ((true, true, String[]), "UBM_0B_PASS")]
        check("verdict priority INVALID > CHANNEL_FAIL > FAIL > PASS", all(c -> decide_verdict(c[1]...) == c[2], cases))
    end

    if isempty(fails)
        println("ALL_UNIT_PASS"); exit(0)
    else
        println("UNIT_FAIL: ", join(fails, "; ")); exit(1)
    end
end

# ---------------------------------------------------------------- 凍結検証ガード
function freeze_guard(pred)
    fail(msg) = (println("FREEZE_GUARD_FAIL: $msg"); exit(2))
    fz = joinpath(ROOT, FREEZE_REL)
    isfile(fz) || fail("$FREEZE_REL not found")
    lines = filter(!isempty, strip.(readlines(fz)))
    length(lines) == 6 || fail("expected 6 lines, got $(length(lines))")
    want = Set([DESIGN_REL, PRED_REL, SHIM_REL, EXTRACT_REL, RUN_REL, CORE_REL])
    got = Set{String}()
    for ln in lines
        parts = split(ln)
        length(parts) == 2 || fail("bad line: $ln")
        h, rel = parts[1], String(parts[2])
        rel in want || fail("unexpected file: $rel")
        isfile(joinpath(ROOT, rel)) || fail("missing file: $rel")
        sha_file(rel) == h || fail("sha256 mismatch: $rel")
        push!(got, rel)
    end
    got == want || fail("files mismatch")
    sha_file(DESIGN_REL) == pred["meta"]["design_doc_sha256"] || fail("design_doc_sha256 mismatch")
    sha_file(CORE_REL) == pred["meta"]["ubm0a_core_sha256"] || fail("ubm0a_core_sha256 mismatch")
    println("FREEZE_GUARD_OK")
end

# ---------------------------------------------------------------- dev / eval
function run_seeds(pred, mode)
    freeze_guard(pred)
    S = pred["seeds"]; G = pred["gates"]; ea = pred["external_assets"]
    seeds = mode == "dev" ? collect(S["dev_start"]:S["dev_end"]) : collect(S["eval_start"]:S["eval_end"])
    length(seeds) == (mode == "dev" ? S["dev_count"] : S["eval_count"]) || (println("seed count mismatch"); exit(2))
    outd = joinpath(ea["artifacts_dir"], "$(mode)_$(Dates.format(now(), "yyyymmddTHHMMSS"))")
    isdir(outd) && (println("artifacts dir already exists: $outd"); exit(2))
    mkpath(outd)
    inside_repo(outd) && (println("artifacts dir inside repo"); exit(2))
    pymode = mode == "dev" ? "calib" : "eval"
    code, _ = run_python(pred, ["--mode", pymode, "--out-dir", outd]; dir=outd)
    code == 2 && (println("VERDICT: UBM_0B_INVALID [failed: B1] (extractor exit 2: guard/sha)"); exit(2))
    code == 0 || (println("VERDICT: UBM_0B_INVALID [failed: B1] (extractor exit $code)"); exit(1))
    bd = U.parse_json(read(joinpath(outd, "$(pymode)_bundle.json"), String))
    pools = mode == "dev" ? pools_of(bd["calib"]) : pools_of(bd["eval"])
    ch_rows = mode == "dev" ? bd["calib"] : bd["eval"]
    ch_c, ch_n = acc_rows(ch_rows)
    acc_ch = ch_c / ch_n
    info = Dict{String,Any}("weights_sha256" => bd["weights_sha256"], "shim_sha256" => bd["shim_sha256"],
                            "extract_cfg_sha256" => bd["extract_cfg_sha256"], "table_sha256" => bd["table_sha256"],
                            "versions" => bd["versions"])
    if mode == "eval"
        for (k, v) in bd["edf_sha256"]; info["$(k)_sha256"] = v; end
    end

    groups = ["MULTISCALE", "REFLEX", "MEM_RESET", ["SINGLE_K$k" for k in 1:6]..., "YOKED_IND", "SHUFFLE_CUE_SHIFT1",
              "MULTISCALE_NOISY", "CURIOSITY_EXT", "SYNTH_FLIP_p"]
    mode == "eval" && push!(groups, "CROSS_SUBJ_S002")
    alive = Dict(g => Int[] for g in groups)
    accs = Dict(g => Vector{NTuple{3,Float64}}() for g in ["MULTISCALE", "MULTISCALE_IMMORTAL", "ABL_IMMORTAL_-fast",
                                                            "ABL_IMMORTAL_-mid", "ABL_IMMORTAL_-slow", "CROSS_SUBJ_S002"])
    cons_ok = true; coll = 0; tok_causal = true; imm_q_ok = true; shuffle_match = NTuple{3,Float64}[]
    ms_noisy_maxrun = 0; probes = []; cue_hat_match = Float64[]
    p_flip = 1.0 - acc_ch
    pools2 = mode == "eval" ? pools_of(bd["s002"]) : nothing
    bridge_ok = true
    for sd in seeds
        raw, rawh, fr, tr = real_stream(sd, false, pools)
        rawn, rawhn, frn, trn = real_stream(sd, true, pools)
        coll += U.cue_query_collisions(fr) + U.cue_query_collisions(frn)
        push!(cue_hat_match, mean(block_matrix(raw) .== block_matrix(rawh)))
        runs = Dict{String,U.RunResult}()
        runs["MULTISCALE"] = U.run_episode(fr, tr, U.AueConfig())
        runs["REFLEX"] = U.run_episode(fr, tr, U.AueConfig(mode=:reflex))
        runs["MEM_RESET"] = U.run_episode(fr, tr, U.AueConfig(mode=:mem_reset))
        for k in 1:6
            runs["SINGLE_K$k"] = U.run_episode(fr, tr, U.AueConfig(shifts=(k, k, k)))
        end
        runs["YOKED_IND"] = U.run_episode(real_yoked_frames(sd, false, pools, raw.noise), tr, U.AueConfig())
        fsh, m = U.make_shuffle_shift1_frames(rawh); push!(shuffle_match, m)
        coll += U.cue_query_collisions(fsh)
        runs["SHUFFLE_CUE_SHIFT1"] = U.run_episode(fsh, tr, U.AueConfig())
        runs["MULTISCALE_NOISY"] = U.run_episode(frn, trn, U.AueConfig())
        runs["CURIOSITY_EXT"] = U.run_episode(frn, trn, U.AueConfig(alpha=U.ALPHA_POSCTRL))
        runs["SYNTH_FLIP_p"] = U.run_episode(synth_flip_frames(raw, p_flip), tr, U.AueConfig())
        if mode == "eval"
            _, _, fr2, tr2 = real_stream(sd, false, pools2)
            runs["CROSS_SUBJ_S002"] = U.run_episode(fr2, tr2, U.AueConfig())
            push!(accs["CROSS_SUBJ_S002"], ntuple(s -> acc_pct(runs["CROSS_SUBJ_S002"], s), 3))
        end
        rimm = U.run_episode(fr, tr, U.AueConfig(immortal=true))
        rabl = [U.run_episode(fr, tr, U.AueConfig(immortal=true, ablate_scale=s)) for s in 1:3]
        imm_q_ok &= all(r -> r.queries_seen == (32, 32, 32), (rimm, rabl...))
        for g in groups
            r = runs[g]; push!(alive[g], r.alive_steps)
            cons_ok &= run_cons_ok(r, G["B1"])
        end
        for r in (rimm, rabl...); cons_ok &= run_cons_ok(r, G["B1"]); end
        push!(accs["MULTISCALE"], ntuple(s -> acc_pct(runs["MULTISCALE"], s), 3))
        push!(accs["MULTISCALE_IMMORTAL"], ntuple(s -> acc_pct(rimm, s), 3))
        for (s, nm) in enumerate(U.SCALE_NAMES); push!(accs["ABL_IMMORTAL_-$nm"], ntuple(j -> acc_pct(rabl[s], j), 3)); end
        ms_noisy_maxrun = max(ms_noisy_maxrun, runs["MULTISCALE_NOISY"].max_consec_probes)
        tok_causal &= token_causal_ok(rawhn, real_stream(sd + 2_000_000, true, pools)[2], rawn, T_SPLIT)
        push!(probes, U.run_emem_probe(fr, tr, U.AueConfig()))
        if sd == seeds[1]
            sb = joinpath(outd, "sample_bridge"); mkpath(sb)
            bridge_ok = bridge_roundtrip_0b(sb, fr, tr, runs["MULTISCALE"], sd, pred, info)
            println("sample_bridge ($sd) -> $sb round-trip=", bridge_ok)
        end
    end
    failed = String[]
    gate(name, ok) = (println(ok ? "  PASS " : "  FAIL ", name); ok || push!(failed, name); ok)

    println("== B1 provenance, conservation, real-UBM causality")
    e = mktempdir(d -> e2e_causal(bd["causal"], S["unit_dummy_seed"], d))
    cz = bd["causal"]
    b1_parts = Dict("weights_sha256" => bd["weights_sha256_ok"] == true, "load_strict" => bd["load_strict_ok"] == true,
                    "edf_sha256" => mode == "dev" || bd["edf_sha256_ok"] == true, "license_rows" => bridge_ok,
                    "conservation_neg_pools" => cons_ok, "collisions" => coll <= G["B1"]["max_cue_query_collisions"],
                    "cache_bypass_3" => bd["cache_bypass_ok"] == true, "raw_edf_prefix_exact" => cz["prefix_exact"] == true,
                    "e2e_causal" => e.pass, "leaky_negative_control" => cz["leaky_detected"] == true,
                    "token_causal_prefix" => tok_causal, "causal_pass_reaches_crossing" => cz["pass"] == true)
    println("  ", join(("$k=$v" for (k, v) in sort(collect(b1_parts))), " "))
    println("  causal split=$(cz["split_sample"]) leaky_max_abs_diff=$(cz["leaky_max_abs_diff"]) table_sha256=$(bd["table_sha256"])")
    b1 = gate("B1", all(values(b1_parts)))

    println("== CHANNEL (fixed projection accuracy)")
    if mode == "dev"
        println("  acc_dev_calib_18 = $ch_c/$ch_n = $(round(acc_ch; digits=3))  (同一区間の楽観的な値、配線確認用)")
        channel_ok = acc_ch >= pred["channel_gate"]["min_eval_30_accuracy"]
    else
        println("  acc_eval_30 = $ch_c/$ch_n  acc_eval_nonoverlap_8 = $(bd["acc_eval_nonoverlap_8"])  acc_calib_18 = $(bd["acc_calib_18"])")
        channel_ok = ch_n == pred["channel_gate"]["eval_30_total"] && ch_c >= pred["channel_gate"]["min_eval_30_correct"]
    end
    println("  cue label match (y_hat vs y, per block-scale) mean=$(round(mean(cue_hat_match); digits=3))")
    println(channel_ok ? "  PASS CHANNEL" : "  FAIL CHANNEL")

    println("== B2a multiscale superiority (wins/ties/losses/median Δ alive)")
    ms = alive["MULTISCALE"]
    meank = [mean(alive["SINGLE_K$k"]) for k in 1:6]; kbest = argmax(meank)
    per_seed_max = [maximum(alive["SINGLE_K$k"][i] for k in 1:6) for i in eachindex(seeds)]
    base = [("REFLEX", alive["REFLEX"]), ("MEM_RESET", alive["MEM_RESET"]),
            ("BEST_SINGLE_FIXED_K(k=$kbest)", alive["SINGLE_K$kbest"]), ("BEST_SINGLE_PER_SEED_MAX", per_seed_max)]
    b2a = true
    for (nm, b) in base
        c = compare_alive(ms, b, G["B2"]); b2a &= c.pass
        println("  vs $nm: wins=$(c.wins)/32 ties=$(c.ties) losses=$(c.losses) median=$(c.median) pass=$(c.pass)")
    end
    println("  mean alive: ", join(("$g=$(round(mean(alive[g]); digits=1))" for g in groups), " "))
    println("  MULTISCALE per-scale acc mean (fast,mid,slow): ", round.([mean(a[s] for a in accs["MULTISCALE"]) for s in 1:3]; digits=1))

    println("== B2b immortal scale ablations")
    b2b = imm_q_ok
    println("  immortal queries_seen == (32,32,32) all seeds: $imm_q_ok")
    for (s, nm) in enumerate(U.SCALE_NAMES)
        ai = mean(a[s] for a in accs["MULTISCALE_IMMORTAL"]); aa = mean(a[s] for a in accs["ABL_IMMORTAL_-$nm"])
        ok = ai - aa >= G["B2"]["immortal_ablation_min_drop_pct"]; b2b &= ok
        println("  -$nm: intact=$(round(ai; digits=1)) ablated=$(round(aa; digits=1)) drop=$(round(ai - aa; digits=1))pt pass=$ok")
    end
    gate("B2", b2a && b2b)

    println("== B3 temporal structure causality")
    sm = [mean(m[s] for m in shuffle_match) for s in 1:3]
    println("  shuffle label match mean (fast,mid,slow)=", round.(sm; digits=3))
    b3 = all(sm .<= G["B3"]["max_mean_label_match_after_shift"])
    for nm in ("YOKED_IND", "SHUFFLE_CUE_SHIFT1")
        c = compare_alive(ms, alive[nm], G["B3"]); b3 &= c.pass
        println("  vs $nm: wins=$(c.wins)/32 ties=$(c.ties) losses=$(c.losses) median=$(c.median) pass=$(c.pass)")
    end
    gate("B3", b3)

    println("== B4 NOISY_TV wiring sanity")
    drop = maximum(alive["MULTISCALE"] .- alive["MULTISCALE_NOISY"])
    println("  intact max consecutive probes=$ms_noisy_maxrun max alive drop vs clean=$drop")
    println("  CURIOSITY_EXT alive max=$(maximum(alive["CURIOSITY_EXT"])) min drop vs intact=$(minimum(alive["MULTISCALE_NOISY"] .- alive["CURIOSITY_EXT"]))")
    gate("B4", ms_noisy_maxrun <= G["B4"]["intact_max_consecutive_probes"] && drop <= G["B4"]["intact_max_alive_drop_vs_clean"] &&
               g4_posctrl_ok(alive["CURIOSITY_EXT"], alive["MULTISCALE_NOISY"], G["B4"]))

    println("== B5 E_mem' probe")
    println("  unperturbed_max_diff=$(maximum(p.unperturbed_max_diff for p in probes)) pre_harvest_balance_max_diff=$(maximum(p.pre_harvest_balance_max_diff for p in probes))",
            " n_non_tied(min)=$(minimum(p.n_non_tied for p in probes)) target_non_tied_flip_rate(min)=$(minimum(p.target_non_tied_flip_rate for p in probes))",
            " other_scale_immediate_diff(sum)=$(sum(p.other_scale_immediate_diff for p in probes))")
    gate("B5", all(p -> g5_ok(p, G["B5"]), probes))

    println("== DIAG (ゲート外の記述診断)")
    c = compare_alive(ms, alive["SYNTH_FLIP_p"], G["B2"])
    println("  SYNTH_FLIP_p (p=$(round(p_flip; digits=4))): mean alive=$(round(mean(alive["SYNTH_FLIP_p"]); digits=1)) ",
            "MULTISCALE-SYNTH wins=$(c.wins) ties=$(c.ties) losses=$(c.losses) median Δ=$(c.median)")
    if mode == "eval"
        for (lab, key) in (("full 27x2", "acc_s002_by_cond"), ("nonoverlap 7x2", "acc_s002_nonoverlap_by_cond"))
            c = bd[key]
            println("  S002 $lab: EO $(c["eo_correct"])/$(c["eo_total"]) EC $(c["ec_correct"])/$(c["ec_total"])")
        end
        println("  CROSS_SUBJ_S002: acc_s002=$(bd["acc_s002"]) acc_s002_nonoverlap=$(bd["acc_s002_nonoverlap"]) ",
                "mean alive=$(round(mean(alive["CROSS_SUBJ_S002"]); digits=1)) per-scale acc mean=",
                round.([mean(a[s] for a in accs["CROSS_SUBJ_S002"]) for s in 1:3]; digits=1))
    end
    println("  artifacts (outside repo, CC BY-NC): $outd")

    v = decide_verdict(b1, channel_ok, filter(!=("B1"), failed))
    println("VERDICT: $v")
    v == "UBM_0B_PASS" || exit(1)
end

function main()
    mode = parse_mode(ARGS)
    pred = TOML.parsefile(joinpath(ROOT, PRED_REL))
    mode == "unit" ? run_unit(pred) : run_seeds(pred, mode)
end

main()
