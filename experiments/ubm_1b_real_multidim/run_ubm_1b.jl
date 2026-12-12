# UBM-1b ランナー: julia run_ubm_1b.jl --mode unit | dev | eval
# 実 universal-brain-xtiny（1.6M）の 4 軸固定射影（feat_4..7）を NTuple{8,Int32} 契約で UBM1bCore へ接続する。
# 設計正本: discussion/notes/D-UBM-1b-REAL-MULTIDIM-BRIDGE.md (r1.0)
# unit/dev は S001 calib [0, 3840) のみ使用し、S001 後半・S002 に非接触。CC BY-NC 派生物はリポジトリ外隔離。
using TOML, SHA, Statistics, Dates

include(joinpath(@__DIR__, "ubm_1b_core.jl"))
using .UBM1bCore
const U = UBM1bCore

const HERE = @__DIR__
const ROOT = normpath(joinpath(HERE, "..", ".."))
const DESIGN_REL = "discussion/notes/D-UBM-1b-REAL-MULTIDIM-BRIDGE.md"
const PRED_REL = "experiments/ubm_1b_real_multidim/ubm_1b_predictions.toml"
const SHIM_REL = "experiments/ubm_0b_real_bridge/ubm_compat_shim.py"
const EXTRACT_REL = "experiments/ubm_1b_real_multidim/ubm_1b_extract.py"
const CORE_REL = "experiments/ubm_1b_real_multidim/ubm_1b_core.jl"
const RUN_REL = "experiments/ubm_1b_real_multidim/run_ubm_1b.jl"
const FREEZE_REL = "experiments/freeze-ubm-1b.txt"
const DEV_PASS_STAMP_REL = "experiments/ubm_1b_real_multidim/out/dev_pass.stamp"
const E2E_PREFIX_EPISODES = 48
const _DRAW_SALT = UInt64(0x1B1B_EE60_D2A1_0001)
const _FLIP_SALT = UInt64(0x1B1B_F11F_0000_0002)

sha_file(rel) = bytes2hex(open(sha256, joinpath(ROOT, rel)))

function parse_mode(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: --mode unit|dev|eval"); exit(64))
    m = args[i+1]
    m in ("unit", "dev", "eval") || (println("unknown mode: $m"); exit(64))
    return m
end

inside_repo(p) = startswith(realpath(p) * "/", realpath(ROOT))

# ---------------------------------------------------------------- Python 抽出器呼出
function run_python(pred, pyargs::Vector{String}; dir::AbstractString)
    ea = pred["external_assets"]
    py = ea["venv_python"]
    venv = dirname(dirname(py))
    env = copy(ENV)
    env["HF_HUB_OFFLINE"] = "1"
    env["HF_HOME"] = joinpath(venv, "hf_cache")
    env["MPLCONFIGDIR"] = joinpath(venv, "mpl_cache")
    env["OMP_NUM_THREADS"] = "1"; env["MKL_NUM_THREADS"] = "1"; env["OPENBLAS_NUM_THREADS"] = "1"
    cmd = setenv(Cmd(`$py -I -B $(joinpath(ROOT, EXTRACT_REL)) $pyargs`; dir=dir), env)
    out = IOBuffer(); err = IOBuffer()
    p = run(pipeline(ignorestatus(cmd); stdout=out, stderr=err))
    so = String(take!(out)); se = String(take!(err))
    for ln in split(so, '\n'); isempty(ln) || println("     py| ", ln); end
    if p.exitcode != 0
        for ln in last(split(se, '\n'), 15); println("     py-err| ", ln); end
    end
    return p.exitcode, so
end

# ---------------------------------------------------------------- 窓プール＆ストリーム構成
to_win(r) = U.WinFeat(r["key"], Int(r["y"]), Int(r["y_hat"]),
                      Int32(r["feat4"]), Int32(r["feat5"]), Int32(r["feat6"]), Int32(r["feat7"]))
pools_of(rows) = (U.WinFeat[to_win(r) for r in rows if r["y"] == 0],
                  U.WinFeat[to_win(r) for r in rows if r["y"] == 1])
acc_rows(rows) = (count(r -> r["y"] == r["y_hat"], rows), length(rows))

function draw_wins(blab::Matrix{Int8}, pools, seed::Integer)
    r = U.SplitMix64(reinterpret(UInt64, Int64(seed)) ⊻ _DRAW_SALT)
    ws = Matrix{U.WinFeat}(undef, U.N_BLOCKS, 3)
    for b in 1:U.N_BLOCKS, s in 1:3
        P = pools[blab[b, s] + 1]
        ws[b, s] = P[Int(U.next!(r) % UInt64(length(P))) + 1]
    end
    return ws
end

function real_stream(seed::Integer, noisy::Bool, pools; source_mode="ubm1b_real_eeg")
    blab = U.generate_block_labels(seed)
    ws = draw_wins(blab, pools, seed)
    noise = U.gen_noise(Int64(seed), noisy)
    fr = U.encode_frames_from_wins(ws, noise)
    tr = U.make_truth(blab, noisy; source_mode=source_mode)
    return blab, ws, noise, fr, tr
end

function real_yoked_frames(seed::Integer, noisy::Bool, pools, noise::Vector{Int32})
    yblab = U.generate_block_labels(Int64(seed) + 1_000_000)
    yws = draw_wins(yblab, pools, Int64(seed) + 1_000_000)
    return U.encode_frames_from_wins(yws, noise)
end

function shift_wins_blocks(ws::Matrix{U.WinFeat}, k::Int)
    out = similar(ws)
    for b in 1:U.N_BLOCKS, s in 1:3
        out[b, s] = ws[mod1(b - k, U.N_BLOCKS), s]
    end
    return out
end

function synth_flip_frames(blab::Matrix{Int8}, noise::Vector{Int32}, seed::Integer, p::Float64)
    r = U.SplitMix64(reinterpret(UInt64, Int64(seed)) ⊻ _FLIP_SALT)
    ws = Matrix{U.WinFeat}(undef, U.N_BLOCKS, 3)
    for b in 1:U.N_BLOCKS, s in 1:3
        u = Float64(U.next!(r) >> 11) * 2.0^-53
        yh = u < p ? (1 - Int(blab[b, s])) : Int(blab[b, s])
        f4 = Int32(yh == 1 ? 512 : -512)
        ws[b, s] = U.WinFeat("synth", Int(blab[b, s]), yh, f4, Int32(0), Int32(0), Int32(0))
    end
    return U.encode_frames_from_wins(ws, noise)
end

# ---------------------------------------------------------------- E2E 生 EDF 因果検査
function e2e_causal(cz, seed::Integer, dir::AbstractString; force_flip::Bool=false)
    prefix = cz["prefix"]; cross = cz["crossing"]; split_s = cz["split_sample"]
    geom_ok = all(p -> p["end_sample"] <= split_s, prefix) && all(c -> c["end_sample"] > split_s, cross) &&
              !isempty(prefix) && !isempty(cross)
    sha_ok = all(p -> p["exact"] == true && p["pre"]["emb_sha256"] == p["post"]["emb_sha256"], prefix)
    r = U.SplitMix64(reinterpret(UInt64, Int64(seed)) ⊻ _DRAW_SALT)
    # 96 エピソードをブロック×尺度で時刻順に並べ、前半 48 に非改変窓、後半 48 に改変域交差窓を配置
    order = sort!([(b, s, U.BLOCK_LEN * (b - 1) + U.EPISODE[s][1]) for b in 1:U.N_BLOCKS for s in 1:3], by=x -> x[3])
    wpre = Matrix{U.WinFeat}(undef, U.N_BLOCKS, 3)
    wpost = Matrix{U.WinFeat}(undef, U.N_BLOCKS, 3)
    first_cross_step = U.T_MAX + 1
    for (idx, (b, s, t0)) in enumerate(order)
        if idx <= E2E_PREFIX_EPISODES
            w = prefix[Int(U.next!(r) % UInt64(length(prefix))) + 1]
            a = w["pre"]; m = w["post"]
            yh_m = (force_flip && idx == 1) ? (1 - Int(m["y_hat"])) : Int(m["y_hat"])
            f4_m = (force_flip && idx == 1) ? Int32(-m["feat4"]) : Int32(m["feat4"])
            wpre[b, s] = U.WinFeat("p", 0, Int(a["y_hat"]), Int32(a["feat4"]), Int32(a["feat5"]), Int32(a["feat6"]), Int32(a["feat7"]))
            wpost[b, s] = U.WinFeat("p", 0, yh_m, f4_m, Int32(m["feat5"]), Int32(m["feat6"]), Int32(m["feat7"]))
        else
            first_cross_step = min(first_cross_step, t0)
            w = cross[Int(U.next!(r) % UInt64(length(cross))) + 1]
            a = w["pre"]; m = w["post"]
            wpre[b, s] = U.WinFeat("c", 0, Int(a["y_hat"]), Int32(a["feat4"]), Int32(a["feat5"]), Int32(a["feat6"]), Int32(a["feat7"]))
            wpost[b, s] = U.WinFeat("c", 0, Int(m["y_hat"]), Int32(m["feat4"]), Int32(m["feat5"]), Int32(m["feat6"]), Int32(m["feat7"]))
        end
    end
    blab = U.generate_block_labels(seed); noise = U.gen_noise(Int64(seed), true)
    tr = U.make_truth(blab, true; source_mode="ubm1b_causal_e2e")
    fpre = U.encode_frames_from_wins(wpre, noise); fpost = U.encode_frames_from_wins(wpost, noise)
    p1 = joinpath(dir, "e2e_pre.jsonl"); p2 = joinpath(dir, "e2e_post.jsonl")
    U.write_frames_jsonl(p1, fpre); U.write_frames_jsonl(p2, fpost)
    rpre, _, _ = U.read_frames_jsonl(p1); rpost, _, _ = U.read_frames_jsonl(p2)
    t_end = first_cross_step - 1
    tok_ok = t_end > 0 && rpre[1:t_end] == rpost[1:t_end]
    ep1 = U.run_episode(rpre, tr, U.AueConfig()); ep2 = U.run_episode(rpost, tr, U.AueConfig())
    act_ok = ep1.actions[1:t_end] == ep2.actions[1:t_end] && ep1.E_traj[1:t_end] == ep2.E_traj[1:t_end]
    return (geom=geom_ok, sha=sha_ok, tokens=tok_ok, actions=act_ok, t_prefix_end=t_end,
            pass=geom_ok && sha_ok && tok_ok && act_ok && cz["pass"] == true)
end

# ---------------------------------------------------------------- 判定関数
function compare_diff(d::Vector{<:Real}, min_wins, min_med)
    wins = count(>(0), d); ties = count(==(0), d); med = median(d)
    return (wins=wins, ties=ties, losses=length(d) - wins - ties, median=med, pass=wins >= min_wins && med >= min_med)
end
compare_alive(a::Vector{Int}, b::Vector{Int}, gate) = compare_diff(a .- b, gate["min_wins_of_32"], gate["min_median_alive_diff"])
b1_run_ok(r::U.RunResult, g1) = r.cons_err_max <= g1["max_conservation_error"] && r.neg_pool_events <= g1["max_negative_pool_events"]
function b4_posctrl_ok(pos::Vector{Int}, intact::Vector{Int}, g4)
    return all(i -> pos[i] <= g4["posctrl_max_alive_every_seed"] &&
                    intact[i] - pos[i] >= g4["posctrl_min_drop_vs_intact_every_seed"], eachindex(pos))
end
function b5_ok(p, g5)
    return p.unperturbed_max_diff <= g5["unperturbed_max_diff"] &&
           p.pre_harvest_balance_max_diff <= g5["pre_harvest_balance_max_diff"] &&
           p.n_forage_eligible >= g5["min_n_forage_eligible"] &&
           p.forage_flip_rate >= g5["target_forage_flip_rate"] &&
           p.idle_flip_count <= g5["max_idle_flip_count"] &&
           p.other_scale_immediate_diff <= g5["other_scale_immediate_diff"]
end

# ---------------------------------------------------------------- 厳密 6 行凍結＋dev_pass.stamp ガード
function freeze_guard(pred)
    fail(msg) = (println("FREEZE_GUARD_FAIL: $msg"); exit(2))
    fz = joinpath(ROOT, FREEZE_REL)
    isfile(fz) || fail("$FREEZE_REL not found")
    txt = read(fz, String)
    (endswith(txt, "\n\n") || endswith(txt, "\r\n\r\n")) && fail("trailing blank line")
    lines = split(chomp(txt), '\n')
    length(lines) == 6 || fail("expected exactly 6 lines, got $(length(lines))")
    want = Set([DESIGN_REL, PRED_REL, SHIM_REL, EXTRACT_REL, CORE_REL, RUN_REL])
    got = Set{String}()
    for ln in lines
        (isempty(ln) || ln != strip(ln)) && fail("blank line or whitespace: \"$ln\"")
        m = match(r"^([0-9a-f]{64})  (\S+)$", ln)
        m === nothing && fail("bad line: $ln")
        h, rel = m.captures[1], String(m.captures[2])
        rel in want || fail("unexpected file: $rel")
        rel in got && fail("duplicate file: $rel")
        isfile(joinpath(ROOT, rel)) || fail("missing file: $rel")
        sha_file(rel) == h || fail("sha256 mismatch: $rel")
        push!(got, rel)
    end
    got == want || fail("files mismatch")
    sha_file(DESIGN_REL) == pred["meta"]["design_doc_sha256"] || fail("design_doc_sha256 mismatch")
    sha_file(SHIM_REL) == pred["meta"]["inherited_shim_sha256"] || fail("inherited_shim_sha256 mismatch")
    fsha = sha_file(FREEZE_REL)
    println("FREEZE_GUARD_OK (freeze_sha256=$fsha)")
    return fsha
end

function check_dev_pass_stamp(stamp_path::AbstractString, expected_fsha::AbstractString)
    isfile(stamp_path) || return (false, "dev_pass stamp not found: $stamp_path")
    lines = readlines(stamp_path)
    length(lines) == 1 || return (false, "dev_pass stamp must be 1 line, got $(length(lines))")
    m = match(r"^DEV_PASS_FREEZE_SHA256=([0-9a-f]{64})$", lines[1])
    m === nothing && return (false, "dev_pass stamp not PASS: $(lines[1])")
    m.captures[1] == expected_fsha || return (false, "freeze_sha256 mismatch (stamp=$(m.captures[1]), current=$expected_fsha)")
    return (true, "ok")
end

function write_dev_stamp(stamp_path::AbstractString, passed::Bool, fsha::AbstractString)
    mkpath(dirname(stamp_path))
    open(stamp_path, "w") do io
        println(io, (passed ? "DEV_PASS_FREEZE_SHA256=" : "DEV_FAIL_FREEZE_SHA256=") * fsha)
    end
end

function write_provenance(path::AbstractString, pred, bundle, mode::String, seed::Integer)
    ea = pred["external_assets"]
    open(path, "w") do io
        println(io, U.json_obj((
            "schema_version" => U.SCHEMA_VERSION, "mode" => mode, "generator_seed" => Int64(seed),
            "encoder_id" => ea["encoder_id"], "code_license" => ea["code_license"],
            "weights_license" => ea["weights_license"], "weights_sha256" => bundle["weights_sha256"],
            "shim_sha256" => bundle["shim_sha256"], "extract_cfg_sha256" => bundle["extract_cfg_sha256"],
            "table_sha256" => get(bundle, "table_sha256", "unit"),
            "eeg_dataset" => ea["eeg_dataset"], "eeg_attribution" => ea["eeg_attribution"],
            "model_attribution" => ea["model_attribution"], "license_taint" => pred["meta"]["license_taint"],
            "phenomenal_claim" => pred["meta"]["phenomenal_claim"], "open_loop" => true,
        )))
    end
end

function bridge_roundtrip(d::AbstractString, fr, tr, r, pred, bundle, mode::String, seed::Integer)
    ff = joinpath(d, "frames.jsonl"); ft = joinpath(d, "eval_truth.jsonl")
    fp = joinpath(d, "provenance.json"); fe = joinpath(d, "emissions.jsonl")
    taint = pred["meta"]["license_taint"]
    U.write_frames_jsonl(ff, fr; license_taint=taint)
    U.write_eval_truth_jsonl(ft, tr)
    write_provenance(fp, pred, bundle, mode, seed)
    U.write_emissions_jsonl(fe, r; license_taint=taint)
    fr2, fids, frows = U.read_frames_jsonl(ff)
    em = U.read_emissions_jsonl(fe; expected_taint=taint)
    pv = U.parse_json(read(fp, String))
    ok_f = fr2 == fr && fids == collect(1:length(fr)) && all(x -> x["license_taint"] == taint, frows)
    ok_e = length(em) == length(r.actions) && all(i -> em[i]["action_id"] == r.actions[i] &&
           em[i]["energy"] == r.E_traj[i] && em[i]["alive"] == r.alive_traj[i], eachindex(em))
    ok_p = pv["license_taint"] == taint && pv["phenomenal_claim"] == "not_certified" && pv["open_loop"] == true
    r2 = U.run_episode(fr2, tr, U.AueConfig())
    ok_r = r2.actions == r.actions && r2.E_traj == r.E_traj && r2.alive_steps == r.alive_steps
    return ok_f && ok_e && ok_p && ok_r
end

# ---------------------------------------------------------------- 32 シード評価ブロック（dev / eval / S002 共通）
function eval_pool_32(seeds::Vector{Int}, pools, pred, bundle, mode::String; sample_dir=nothing, source_mode="ubm1b_real_eeg")
    G = pred["gates"]
    groups = ["MULTIDIM_FULL", "MULTIDIM_F4_ONLY", "MULTIDIM_NO_BRAKE", "ONEBIT_BRAKE", "ONEBIT_NO_BRAKE",
              "REFLEX", "MEM_RESET", "BS_FAST", "BS_MID", "BS_SLOW",
              "YOKED_IND", "SHUFFLE_CUE_SHIFT1", "CLEAN_NOISY_OFF", "CURIOSITY_EXT"]
    alive = Dict(g => Int[] for g in groups)
    efinal = Dict(g => Int64[] for g in groups)
    hits_tot = Dict(g => 0 for g in groups)
    fgs_tot = Dict(g => 0 for g in groups)
    idls_tot = Dict(g => 0 for g in groups)
    ood_tot = 0; mem_tot = Int64(0); blk_tot = 0.0
    b1_ok = true; coll = 0; maxrun = 0; shift_matches = Float64[]
    probes = []; abl_drops = [Float64[], Float64[], Float64[]]; abl_idles = [0, 0, 0]
    for sd in seeds
        blab, ws, noise, fr, tr = real_stream(sd, true, pools; source_mode=source_mode)
        coll += U.cue_query_collisions(fr)
        runs = Dict{String,U.RunResult}()
        runs["MULTIDIM_FULL"]     = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true))
        runs["MULTIDIM_F4_ONLY"]  = U.run_episode(fr, tr, U.AueConfig(feat_mode=:f4_only, use_brake=true))
        runs["MULTIDIM_NO_BRAKE"] = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=false))
        runs["ONEBIT_BRAKE"]      = U.run_episode(fr, tr, U.AueConfig(feat_mode=:onebit, use_brake=true))
        runs["ONEBIT_NO_BRAKE"]   = U.run_episode(fr, tr, U.AueConfig(feat_mode=:onebit, use_brake=false))
        runs["REFLEX"]            = U.run_episode(fr, tr, U.AueConfig(mode=:reflex, use_brake=false))
        runs["MEM_RESET"]         = U.run_episode(fr, tr, U.AueConfig(mode=:mem_reset, use_brake=false))
        # 公正 B2a: BEST_SINGLE にも本群と同一の確信度ブレーキ＋多次元更新を付与
        runs["BS_FAST"]           = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true, only_scale=1))
        runs["BS_MID"]            = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true, only_scale=2))
        runs["BS_SLOW"]           = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true, only_scale=3))
        fy = real_yoked_frames(sd, true, pools, noise); coll += U.cue_query_collisions(fy)
        runs["YOKED_IND"]         = U.run_episode(fy, tr, U.AueConfig(feat_mode=:full, use_brake=true))
        shw = shift_wins_blocks(ws, G["B3"]["shuffle_shift_blocks"])
        fsh = U.encode_frames_from_wins(shw, noise); coll += U.cue_query_collisions(fsh)
        runs["SHUFFLE_CUE_SHIFT1"] = U.run_episode(fsh, tr, U.AueConfig(feat_mode=:full, use_brake=true))
        push!(shift_matches, count(i -> shw[i].y_hat == Int(blab[i]), eachindex(blab)) / length(blab))
        _, _, _, frc, trc = real_stream(sd, false, pools; source_mode=source_mode)
        runs["CLEAN_NOISY_OFF"]   = U.run_episode(frc, trc, U.AueConfig(feat_mode=:full, use_brake=true))
        runs["CURIOSITY_EXT"]     = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true, alpha=U.ALPHA_POSCTRL))

        for g in groups
            r = runs[g]; push!(alive[g], r.alive_steps); push!(efinal[g], r.E_body_final)
            hits_tot[g] += sum(r.hits_by_scale); fgs_tot[g] += sum(r.forages_by_scale); idls_tot[g] += sum(r.idles_by_scale)
            b1_ok &= b1_run_ok(r, G["B1"])
        end
        rm = runs["MULTIDIM_FULL"]
        ood_tot += rm.ood_triggers; mem_tot += rm.mem_cost_total; blk_tot += rm.alive_steps / U.BLOCK_LEN
        maxrun = max(maxrun, rm.max_consec_probes)
        push!(probes, U.run_emem_probe(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true)))

        # B2b 無死アブレーション（-fast/-mid/-slow、棄権含む全 32 クエリ分母）
        r_imm = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true, immortal=true))
        for s in 1:3
            r_ab = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true, ablate_scale=s, immortal=true))
            b1_ok &= b1_run_ok(r_ab, G["B1"]) && r_imm.queries_by_scale == (32, 32, 32) && r_ab.queries_by_scale == (32, 32, 32)
            base_acc = 100.0 * r_imm.hits_by_scale[s] / 32.0
            ab_acc = 100.0 * r_ab.hits_by_scale[s] / 32.0
            push!(abl_drops[s], base_acc - ab_acc)
            abl_idles[s] += r_ab.idles_by_scale[s]
        end

        if sample_dir !== nothing && sd == seeds[1]
            mkpath(sample_dir)
            ok = bridge_roundtrip(sample_dir, fr, tr, rm, pred, bundle, mode, sd)
            println("  sample_bridge ($sd) -> $sample_dir round-trip=$ok")
            b1_ok &= ok
        end
    end
    return (alive=alive, efinal=efinal, hits_tot=hits_tot, fgs_tot=fgs_tot, idls_tot=idls_tot,
            ood_tot=ood_tot, mem_per_blk=(blk_tot > 0 ? mem_tot / blk_tot : NaN),
            b1_ok=b1_ok, coll=coll, maxrun=maxrun, shift_match_mean=mean(shift_matches),
            probes=probes, abl_drops=abl_drops, abl_idles=abl_idles)
end

# ---------------------------------------------------------------- unit
function run_unit(pred)
    fails = String[]
    check(name, ok) = (println(ok ? "  PASS " : "  FAIL ", name); ok || push!(fails, name); ok)
    P = pred["params"]; G = pred["gates"]
    seed0 = pred["seeds"]["unit_dummy_seed"]

    println("[U0] 予測ファイル・設計書・継承シム・定数の一致")
    check("design_doc_sha256", sha_file(DESIGN_REL) == pred["meta"]["design_doc_sha256"])
    check("inherited_shim_sha256", sha_file(SHIM_REL) == pred["meta"]["inherited_shim_sha256"])
    check("TOTAL_E == E_ENV0 + E_BODY0 + E_WASTE0", U.TOTAL_E == U.E_ENV0 + U.E_BODY0 + U.E_WASTE0)
    check("E_env non-depletion bound (96*R_HIT < E_ENV0)", 96 * U.R_HIT == 24960 && 24960 < U.E_ENV0)
    check("core constants match predictions.toml",
          P["K_DIM"] == U.K_DIM && P["T_MAX"] == U.T_MAX && P["E_ENV0"] == U.E_ENV0 && P["E_BODY0"] == U.E_BODY0 &&
          P["TOTAL_E"] == U.TOTAL_E && P["R_CYCLE"] == U.R_CYCLE && P["C_BASE"] == U.C_BASE &&
          P["C_FORAGE"] == U.C_FORAGE && P["R_HIT"] == U.R_HIT && P["C_NOISE"] == U.C_NOISE &&
          P["idle_thresh"] == collect(U.IDLE_THRESH) && P["ood_thresh"] == U.OOD_THRESH &&
          P["shifts"] == collect(U.SHIFTS_MULTISCALE))

    println("[U1] Python 実 universal-brain-xtiny 単体検査（calib [0,3840) のみ、eval/S002 非接触）")
    bundle = nothing
    mktempdir() do td
        cb_path = joinpath(td, "unit_causal_bundle.json")
        rc, _ = run_python(pred, ["--mode", "unit", "--causal-bundle-out", cb_path,
                                  "--predictions", joinpath(ROOT, PRED_REL)]; dir=td)
        check("python unit exit 0", rc == 0 && isfile(cb_path))
        if isfile(cb_path)
            bundle = U.parse_json(read(cb_path, String))
            println("[U2] 生 160Hz EDF 未来改変 E2E 因果一致＋陰性対照")
            ec = e2e_causal(bundle["causal"], seed0, td)
            println("     e2e_causal: ", ec)
            check("E2E raw-EDF causal prefix invariance", ec.pass)
            ec_neg = e2e_causal(bundle["causal"], seed0, td; force_flip=true)
            check("NEG_CAUSAL forced flip detected", !ec_neg.pass)
        end
    end

    println("[U3] 合成 OOD_THRESH(>3000) 発火・72 歩状態持越しフル再生（opp 連打後の弱/強 cue）")
    # 合成 OOD チェック: ood_l1 = 3001 で w_eff が半減すること
    w_in_id, ood0 = U.effective_w_in((Int32(1), Int32(0), Int32(0), Int32(0), Int32(400), Int32(1000), Int32(1000), Int32(1000)), :full)
    w_in_ood, ood1 = U.effective_w_in((Int32(1), Int32(0), Int32(0), Int32(0), Int32(400), Int32(1001), Int32(1000), Int32(1000)), :full)
    check("synthetic OOD (>3000) halves w_eff (in=$w_in_id/$ood0, ood=$w_in_ood/$ood1)",
          w_in_id == 400 && !ood0 && w_in_ood == 200 && ood1)
    # 72 歩状態持越しフル再生（弱マージン 104 vs 強マージン 400、2 ブロック連続で状態持越し確認）
    for (lbl, f4val) in [("weak_104", Int32(104)), ("strong_400", Int32(400))]
        blab = zeros(Int8, U.N_BLOCKS, 3)
        for b in 1:U.N_BLOCKS, s in 1:3; blab[b, s] = Int8((b + s) % 2); end
        ws = Matrix{U.WinFeat}(undef, U.N_BLOCKS, 3)
        for b in 1:U.N_BLOCKS, s in 1:3
            yh = Int(blab[b, s])
            ws[b, s] = U.WinFeat(lbl, yh, yh, Int32(yh == 1 ? f4val : -f4val), Int32(0), Int32(0), Int32(0))
        end
        fr = U.encode_frames_from_wins(ws, U.gen_noise(Int64(seed0), true))
        tr = U.make_truth(blab, true; source_mode="unit_carried")
        r = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true, immortal=true))
        println("     carried-state $lbl: hits=$(r.hits_by_scale) forages=$(r.forages_by_scale) idles=$(r.idles_by_scale)")
        if lbl == "weak_104"
            check("carried-state weak_104 abstains on all 3 scales (forages==0, idles==32 each)",
                  r.forages_by_scale == (0, 0, 0) && r.idles_by_scale == (32, 32, 32))
        else
            check("carried-state strong_400 forages & hits on all 3 scales (hits==32 each)",
                  r.hits_by_scale == (32, 32, 32) && r.idles_by_scale == (0, 0, 0))
        end
    end

    if bundle !== nothing
        println("[U4] calib 18 窓上での保存則・B5 E_mem'・FORAGE->IDLE 分岐・JSONL 往復・陰性対照")
        pools = pools_of(bundle["calib"])
        _, _, _, fr, tr = real_stream(seed0, true, pools)
        rm = U.run_episode(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true))
        check("unit real_stream conservation 0 & collisions 0", b1_run_ok(rm, G["B1"]) && U.cue_query_collisions(fr) == 0)
        p = U.run_emem_probe(fr, tr, U.AueConfig(feat_mode=:full, use_brake=true))
        println("     E_mem' unit: ", p)
        check("B5 E_mem' passes on unit dummy seed (FORAGE flip=1.0, IDLE flip=0)", b5_ok(p, G["B5"]))
        # 減衰による FORAGE -> IDLE 分岐確認
        st_b = U.AueState(); st_b.h[1, 1] = 80; st_b.h[1, 2] = 10
        a_hi = U.aue_decide(st_b, (Int32(0), Int32(0), Int32(1), Int32(0), Int32(0), Int32(0), Int32(0), Int32(0)), U.AueConfig(use_brake=true))
        st_b.h[1, 1] = 20; st_b.h[1, 2] = 10
        a_lo = U.aue_decide(st_b, (Int32(0), Int32(0), Int32(1), Int32(0), Int32(0), Int32(0), Int32(0), Int32(0)), U.AueConfig(use_brake=true))
        check("confidence brake crossing h < IDLE_THRESH flips FORAGE -> IDLE", a_hi == U.ACT_FORAGE_0 && a_lo == U.ACT_IDLE)
        # 陰性対照: 保存則 +1 改ざん、CURIOSITY_EXT 崩壊＆偽装、dev_pass.stamp
        rt = U.run_episode(fr, tr, U.AueConfig(tamper_cons_at=500))
        check("NEG_CONS conservation +1 tamper detected", !b1_run_ok(rt, G["B1"]))
        rcur = U.run_episode(fr, tr, U.AueConfig(alpha=U.ALPHA_POSCTRL))
        check("NEG_CUR CURIOSITY_EXT collapses <= 400 (alive=$(rcur.alive_steps))", rcur.alive_steps <= 400 && rm.alive_steps - rcur.alive_steps >= 1500)
        mktempdir() do td
            check("JSONL 4-file round-trip with license_taint", bridge_roundtrip(td, fr, tr, rm, pred, bundle, "unit", seed0))
            sp = joinpath(td, "dev_pass.stamp"); f1 = repeat("a", 64); f2 = repeat("b", 64)
            ok_m, _ = check_dev_pass_stamp(sp, f1)
            write_dev_stamp(sp, false, f1); ok_f, _ = check_dev_pass_stamp(sp, f1)
            write_dev_stamp(sp, true, f1); ok_b, _ = check_dev_pass_stamp(sp, f2); ok_g, _ = check_dev_pass_stamp(sp, f1)
            check("NEG_STAMP dev_pass.stamp guard rejects missing/FAIL/mismatch and accepts PASS", !ok_m && !ok_f && !ok_b && ok_g)
        end
    end

    if isempty(fails)
        println("ALL_UNIT_PASS"); exit(0)
    else
        println("UNIT_FAIL: ", join(fails, "; ")); exit(1)
    end
end

# ---------------------------------------------------------------- dev / eval 本走行
function run_mode(pred, mode::String)
    fsha = freeze_guard(pred)
    stamp_path = joinpath(ROOT, DEV_PASS_STAMP_REL)
    if mode == "eval"
        ok_st, msg_st = check_dev_pass_stamp(stamp_path, fsha)
        if !ok_st
            println("DEV_PASS_GUARD_FAIL: $msg_st")
            exit(2)
        end
        println("DEV_PASS_GUARD_OK (freeze_sha256=$fsha)")
    end
    art_root = pred["external_assets"]["artifacts_dir"]
    mkpath(art_root)
    inside_repo(art_root) && (println("ARTIFACTS_DIR_INSIDE_REPO_REFUSED"); exit(2))
    run_dir = joinpath(art_root, "$(mode)_$(Dates.format(now(), "yyyymmddTHHMMSS"))")
    mkpath(run_dir)
    py_mode = mode == "dev" ? "calib" : "eval"
    rc, _ = run_python(pred, ["--mode", py_mode, "--out-dir", run_dir,
                              "--predictions", joinpath(ROOT, PRED_REL)]; dir=run_dir)
    rc == 0 || (println("VERDICT: UBM_1B_INVALID [python extraction rc=$rc]"); exit(2))
    bfile = joinpath(run_dir, mode == "dev" ? "calib_bundle.json" : "eval_bundle.json")
    bundle = U.parse_json(read(bfile, String))

    S = pred["seeds"]; G = pred["gates"]
    seeds = mode == "dev" ? collect(S["dev_start"]:S["dev_end"]) : collect(S["eval_start"]:S["eval_end"])
    length(seeds) == (mode == "dev" ? S["dev_count"] : S["eval_count"]) || (println("seed count mismatch"); exit(2))
    rows = mode == "dev" ? bundle["calib"] : bundle["eval"]
    pools = pools_of(rows)
    c_acc, n_acc = acc_rows(rows)
    acc_val = c_acc / n_acc

    println("== Channel accuracy ($mode): $c_acc/$n_acc = $(round(acc_val; digits=4))")
    if mode == "eval"
        cn, nn = acc_rows(bundle["eval_nonoverlap"])
        println("   eval non-overlapping 8 windows: $cn/$nn = $(round(cn / nn; digits=4))")
    end

    ec = e2e_causal(bundle["causal"], S["unit_dummy_seed"], run_dir)
    res = eval_pool_32(seeds, pools, pred, bundle, mode; sample_dir=joinpath(run_dir, "sample_bridge"),
                       source_mode=(mode == "dev" ? "ubm1b_dev_calib" : "ubm1b_eval_s001"))

    failed = String[]
    gate(name, ok) = (println(ok ? "  PASS " : "  FAIL ", name); ok || push!(failed, name); ok)

    println("== B1 provenance, conservation, cache bypass, raw-EDF E2E causality")
    w_ok = bundle["weights_sha256_ok"] == true
    edf_ok = mode == "dev" ? true : (get(bundle, "edf_sha256_ok", false) == true)
    cb_ok = bundle["cache_bypass_ok"] == true
    leak_ok = bundle["causal"]["leaky_detected"] == true
    println("  weights=$w_ok edf=$edf_ok cache_bypass=$cb_ok e2e_causal=$(ec.pass) leaky_detected=$leak_ok runs_ok=$(res.b1_ok) collisions=$(res.coll) out_outside_repo=$(!inside_repo(run_dir))")
    b1_pass = gate("B1", w_ok && edf_ok && cb_ok && ec.pass && leak_ok && res.b1_ok && res.coll == 0 && !inside_repo(run_dir))

    println("== B2 multiscale superiority (fair BEST_SINGLE_BRAKE) & immortal ablation")
    meta = res.alive["MULTIDIM_FULL"]
    bs_fixed_means = [mean(res.alive[k]) for k in ("BS_FAST", "BS_MID", "BS_SLOW")]
    best_k = ("BS_FAST", "BS_MID", "BS_SLOW")[argmax(bs_fixed_means)]
    bs_max = [maximum((res.alive["BS_FAST"][i], res.alive["BS_MID"][i], res.alive["BS_SLOW"][i])) for i in eachindex(seeds)]
    b2a = true
    for (nm, b) in [("REFLEX", res.alive["REFLEX"]), ("MEM_RESET", res.alive["MEM_RESET"]),
                    ("BEST_SINGLE_FIXED_K($best_k)", res.alive[best_k]), ("BEST_SINGLE_PER_SEED_MAX", bs_max)]
        c = compare_alive(meta, b, G["B2"]); b2a &= c.pass
        println("  vs $nm: wins=$(c.wins)/32 ties=$(c.ties) losses=$(c.losses) median=$(c.median) pass=$(c.pass)")
    end
    b2b = true
    for s in 1:3
        md = median(res.abl_drops[s]); ok = md >= G["B2"]["immortal_ablation_min_drop_pct"]; b2b &= ok
        println("  immortal -$(U.SCALE_NAMES[s]): median drop=$(round(md; digits=2))pt (abstained=$(res.abl_idles[s])) pass=$ok")
    end
    println("  mean alive: MULTIDIM_FULL=$(round(mean(meta); digits=1)) REFLEX=$(round(mean(res.alive["REFLEX"]); digits=1)) MEM_RESET=$(round(mean(res.alive["MEM_RESET"]); digits=1)) BS_MAX=$(round(mean(bs_max); digits=1))")
    println("  measured mem_cost/blk=$(round(res.mem_per_blk; digits=2)) (theoretical p*=$(round((484.75 + res.mem_per_blk)/780; digits=4)))")
    gate("B2", b2a && b2b)

    println("== B3 temporal structure causality (YOKED_IND & SHUFFLE_CUE_SHIFT1)")
    cy = compare_alive(meta, res.alive["YOKED_IND"], G["B3"])
    cs = compare_alive(meta, res.alive["SHUFFLE_CUE_SHIFT1"], G["B3"])
    sh_ok = res.shift_match_mean <= G["B3"]["max_mean_label_match_after_shift"]
    println("  vs YOKED_IND: wins=$(cy.wins)/32 ties=$(cy.ties) median=$(cy.median) pass=$(cy.pass)")
    println("  vs SHUFFLE_CUE_SHIFT1: wins=$(cs.wins)/32 ties=$(cs.ties) median=$(cs.median) match_after_shift=$(round(res.shift_match_mean; digits=3)) pass=$(cs.pass && sh_ok)")
    gate("B3", cy.pass && cs.pass && sh_ok)

    println("== B4 NOISY_TV sanity & CURIOSITY_EXT positive control")
    g4 = G["B4"]
    clean_eq = all(res.alive["CLEAN_NOISY_OFF"] .== meta)
    max_abs = maximum(abs.(res.alive["CLEAN_NOISY_OFF"] .- meta))
    cur = res.alive["CURIOSITY_EXT"]
    println("  max_consec_probes=$(res.maxrun) clean_eq_all=$clean_eq max_abs_diff=$max_abs CURIOSITY_EXT max=$(maximum(cur)) min_drop=$(minimum(meta .- cur))")
    gate("B4", res.maxrun <= g4["intact_max_consecutive_probes"] && clean_eq && max_abs == 0 && b4_posctrl_ok(cur, meta, g4))

    println("== B5 E_mem' counterfactual probe (FORAGE flip=1.0, IDLE flip=0)")
    println("  unperturbed(max)=$(maximum(p.unperturbed_max_diff for p in res.probes))",
            " pre_harvest_bal(max)=$(maximum(p.pre_harvest_balance_max_diff for p in res.probes))",
            " n_forage_elig(min)=$(minimum(p.n_forage_eligible for p in res.probes))",
            " forage_flip(min)=$(minimum(p.forage_flip_rate for p in res.probes))",
            " idle_flip(max)=$(maximum(p.idle_flip_count for p in res.probes))",
            " other_diff(max)=$(maximum(p.other_scale_immediate_diff for p in res.probes))")
    gate("B5", all(p -> b5_ok(p, G["B5"]), res.probes))

    println("== [記述] 要因分解 2×2 ({1bit, multi} × {brake ON, OFF}) ＋ F4_ONLY ＋ SYNTH_FLIP_p")
    for nm in ("MULTIDIM_FULL", "MULTIDIM_F4_ONLY", "MULTIDIM_NO_BRAKE", "ONEBIT_BRAKE", "ONEBIT_NO_BRAKE")
        fg = res.fgs_tot[nm]; prec = fg > 0 ? round(100.0 * res.hits_tot[nm] / fg; digits=2) : NaN
        println("  $nm: mean_alive=$(round(mean(res.alive[nm]); digits=1)) med_E=$(median(res.efinal[nm])) hits=$(res.hits_tot[nm])/$fg (prec=$(prec)%) idles=$(res.idls_tot[nm])")
    end
    println("  OOD_triggers(MULTIDIM_FULL)=$(res.ood_tot)  E_final_diff(FULL - ONEBIT_NO_BRAKE) median=$(median(res.efinal["MULTIDIM_FULL"] .- res.efinal["ONEBIT_NO_BRAKE"]))  E_final_diff(FULL - F4_ONLY) median=$(median(res.efinal["MULTIDIM_FULL"] .- res.efinal["MULTIDIM_F4_ONLY"]))")
    p_err = 1.0 - acc_val
    syn_a = Int[]; syn_e = Int64[]
    for sd in seeds
        blab = U.generate_block_labels(sd); noise = U.gen_noise(Int64(sd), true)
        r = U.run_episode(synth_flip_frames(blab, noise, sd, p_err), U.make_truth(blab, true; source_mode="synth_flip"), U.AueConfig(feat_mode=:onebit, use_brake=false))
        push!(syn_a, r.alive_steps); push!(syn_e, r.E_body_final)
    end
    println("  SYNTH_FLIP_p (p=$(round(p_err; digits=4))): mean_alive=$(round(mean(syn_a); digits=1)) med_E=$(median(syn_e))")

    if mode == "eval"
        println("== [記述] CROSS_SUBJ_DIAG (未見被験者 S002 全 54 窓＋非重複 14 窓；EO/EC 録音順交絡あり)")
        s2_c, s2_n = acc_rows(bundle["s002"]); s2n_c, s2n_n = acc_rows(bundle["s002_nonoverlap"])
        println("  S002 acc54=$s2_c/$s2_n ($(round(s2_c/s2_n; digits=4))) by_cond=$(bundle["acc_s002_by_cond"])")
        println("  S002 nonoverlap14=$s2n_c/$s2n_n ($(round(s2n_c/s2n_n; digits=4))) by_cond=$(bundle["acc_s002_nonoverlap_by_cond"])")
        r2 = eval_pool_32(seeds, pools_of(bundle["s002"]), pred, bundle, "s002_diag"; source_mode="ubm1b_eval_s002")
        for nm in ("MULTIDIM_FULL", "MULTIDIM_F4_ONLY", "ONEBIT_BRAKE", "ONEBIT_NO_BRAKE", "REFLEX", "YOKED_IND")
            fg = r2.fgs_tot[nm]; prec = fg > 0 ? round(100.0 * r2.hits_tot[nm] / fg; digits=2) : NaN
            println("  S002 $nm: mean_alive=$(round(mean(r2.alive[nm]); digits=1)) med_E=$(median(r2.efinal[nm])) hits=$(r2.hits_tot[nm])/$fg (prec=$(prec)%) idles=$(r2.idls_tot[nm])")
        end
        println("  S002 OOD_triggers=$(r2.ood_tot)")
    end

    # 判定優先順（§4）
    ch_ok = acc_val >= pred["channel_gate"]["min_eval_30_accuracy"]
    verdict, rc_exit = if !b1_pass
        ("UBM_1B_INVALID [failed: B1]", 2)
    elseif !ch_ok
        ("UBM_1B_CHANNEL_FAIL [acc=$c_acc/$n_acc < 0.80]", 1)
    elseif !isempty(failed)
        ("UBM_1B_FAIL [failed: $(join(failed, ", "))]", 1)
    else
        ("UBM_1B_PASS", 0)
    end
    if mode == "dev"
        write_dev_stamp(stamp_path, rc_exit == 0, fsha)
        println("DEV_STAMP_WRITTEN: $DEV_PASS_STAMP_REL (passed=$(rc_exit == 0))")
    end
    println("VERDICT: $verdict")
    rc_exit == 0 || exit(rc_exit)
end

function main()
    mode = parse_mode(ARGS)
    pred = TOML.parsefile(joinpath(ROOT, PRED_REL))
    mode == "unit" ? run_unit(pred) : run_mode(pred, mode)
end

main()
