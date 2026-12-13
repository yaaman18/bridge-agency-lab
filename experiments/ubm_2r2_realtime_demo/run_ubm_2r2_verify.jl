# UBM-2r2 検証ランナー: julia run_ubm_2r2_verify.jl --mode unit | verify
# 設計正本: discussion/notes/D-UBM-2r2-REALTIME-DEMO.md (r2.0、r1.2 からの最小差分: V4 走査境界の厳密化＋新シード帯)
# 継承元 experiments/ubm_2_realtime_demo/ の core/engine/translator/server/ui は 1 バイト無変更で include・SHA 照合する。
# V1（物理・保存則・バッチ一致・真値非リーク）、V2（3カラム分離・人間対話応答）、
# V3（通訳一方向隔離・遅延不変性・DOM安全・現象的主張ガード）、V4（ライセンス隔離・HTTPセキュリティ・E2E）を検証する。
using TOML, SHA, Sockets, Statistics, Dates

include(joinpath(@__DIR__, "..", "ubm_2_realtime_demo", "ubm_2_server.jl"))
using .UBM2Server
const S = UBM2Server
const E = UBM2Server.UBM2Engine
const T = UBM2Server.UBM2Translator
const U = UBM2Server.UBM2Engine.UBM1bCore

const HERE = @__DIR__
const ROOT = normpath(joinpath(HERE, "..", ".."))
const INHERIT_DIR = joinpath(ROOT, "experiments", "ubm_2_realtime_demo")
const FREEZE_REL = "experiments/freeze-ubm-2r2.txt"
const PRED_REL = "experiments/ubm_2r2_realtime_demo/ubm_2r2_predictions.toml"
const EXPECTED_FREEZE_RELS = [
    "discussion/notes/D-UBM-2r2-REALTIME-DEMO.md",
    "experiments/ubm_2r2_realtime_demo/ubm_2r2_predictions.toml",
    "experiments/ubm_2r2_realtime_demo/run_ubm_2r2_verify.jl",
    "experiments/ubm_1b_real_multidim/ubm_1b_core.jl",
    "experiments/ubm_2_realtime_demo/ubm_2_engine.jl",
    "experiments/ubm_2_realtime_demo/ubm_2_translator.jl",
    "experiments/ubm_2_realtime_demo/ubm_2_server.jl",
    "experiments/ubm_2_realtime_demo/ui/index.html",
]
const INHERITED_KEYS = ("ubm_1b_core", "ubm_2_engine", "ubm_2_translator", "ubm_2_server", "ubm_2_ui")

sha_file(rel) = bytes2hex(open(sha256, joinpath(ROOT, rel)))

# 無変更継承 5 ファイルの SHA-256 を pred["meta"] の期待値と照合する（不一致キーの一覧を返す）
function check_inherited_shas(pred)
    bad = String[]
    for k in INHERITED_KEYS
        rel = String(pred["meta"]["$(k)_rel"])
        got = isfile(joinpath(ROOT, rel)) ? sha_file(rel) : "missing"
        got == String(pred["meta"]["$(k)_sha256"]) || push!(bad, k)
    end
    return bad
end

function parse_mode(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: --mode unit|verify"); exit(64))
    m = args[i+1]
    m in ("unit", "verify") || (println("unknown mode: $m"); exit(64))
    return m
end

# ---------------------------------------------------------------- 厳密8行凍結照合（空行・余剰行を一切許容しない）
function verify_freeze_file(fpath::AbstractString=joinpath(ROOT, FREEZE_REL))
    isfile(fpath) || return false, "freeze file missing: $fpath", ""
    raw_lines = readlines(fpath)
    length(raw_lines) == length(EXPECTED_FREEZE_RELS) ||
        return false, "freeze line count $(length(raw_lines)) != $(length(EXPECTED_FREEZE_RELS))", ""
    seen = Set{String}()
    for ln in raw_lines
        m = match(r"^([0-9a-f]{64})  (.+)$", ln)
        m === nothing && return false, "malformed freeze line: $ln", ""
        h_exp = String(m.captures[1]); rel = String(m.captures[2])
        rel in EXPECTED_FREEZE_RELS || return false, "unexpected freeze entry: $rel", ""
        rel in seen && return false, "duplicate freeze entry: $rel", ""
        push!(seen, rel)
        h_got = sha_file(rel)
        h_got == h_exp || return false, "SHA mismatch for $rel: exp=$h_exp got=$h_got", ""
    end
    length(seen) == length(EXPECTED_FREEZE_RELS) || return false, "missing freeze entries", ""
    return true, "OK ($(length(seen))/$(length(EXPECTED_FREEZE_RELS)))", bytes2hex(open(sha256, fpath))
end

# ---------------------------------------------------------------- 生 HTTP クライアント（標準 Sockets のみ）
function raw_http_req(port::Int, method::String, path::String;
                      host::String="127.0.0.1:$(port)",
                      headers::Vector{Pair{String,String}}=Pair{String,String}[],
                      body::String="")
    sock = Sockets.connect(Sockets.localhost, port)
    try
        io = IOBuffer()
        print(io, "$(method) $(path) HTTP/1.1\r\n")
        print(io, "Host: $(host)\r\n")
        for (k, v) in headers
            print(io, "$(k): $(v)\r\n")
        end
        bbytes = Vector{UInt8}(codeunits(body))
        if !isempty(bbytes) || method == "POST"
            print(io, "Content-Length: $(length(bbytes))\r\n")
        end
        print(io, "Connection: close\r\n\r\n")
        write(sock, take!(io))
        isempty(bbytes) || write(sock, bbytes)
        flush(sock)
        resp_raw = String(read(sock))
        sp = findfirst("\r\n\r\n", resp_raw)
        sp === nothing && error("Malformed HTTP response")
        head_str = resp_raw[1:first(sp)-1]
        body_str = resp_raw[last(sp)+1:end]
        hlines = split(head_str, "\r\n")
        status_code = parse(Int, split(hlines[1], ' ')[2])
        rhdrs = Dict{String,String}()
        for hl in hlines[2:end]
            idx = findfirst(':', hl)
            idx === nothing && continue
            rhdrs[lowercase(strip(hl[1:idx-1]))] = String(strip(hl[idx+1:end]))
        end
        return (status=status_code, headers=rhdrs, body=body_str)
    finally
        try; close(sock); catch; end
    end
end

# ---------------------------------------------------------------- 静的監査（V3・V4）
function static_audit_translator()
    src = read(joinpath(INHERIT_DIR, "ubm_2_translator.jl"), String)
    forbidden = [
        "AueState", "Pools", "DemoSession", "step_aue_action!", "step_env_feedback!",
        "UBM1bCore", "UBM2Engine", "Main.", "@eval", "Core.eval", "eval(",
        "getfield", "setfield!", "include(", "ccall", "unsafe_",
        "Random", "Sockets", "Downloads", "run(", "open("
    ]
    hits = String[]
    for tok in forbidden
        occursin(tok, src) && push!(hits, tok)
    end
    return hits
end

function static_audit_ui_and_server()
    ui_src = read(joinpath(INHERIT_DIR, "ui", "index.html"), String)
    srv_src = read(joinpath(INHERIT_DIR, "ubm_2_server.jl"), String)
    issues = String[]
    occursin("innerHTML", ui_src) && push!(issues, "ui_contains_innerHTML")
    occursin("0.0.0.0", srv_src) && push!(issues, "server_contains_0.0.0.0")
    occursin("Access-Control-Allow-Origin", srv_src) && push!(issues, "server_emits_cors")
    # /api/translate ハンドラ内に session 変更関数が含まれないこと
    m = match(r"elseif path == \"/api/translate\"(.*?)else\n\s+_send_err"s, srv_src)
    if m === nothing
        push!(issues, "translate_handler_not_found")
    else
        blk = m.captures[1]
        for mut in ("step_one!", "step_n!", "queue_human_cue!", "create_session", "h.sess =")
            occursin(mut, blk) && push!(issues, "translate_mutates_$(mut)")
        end
    end
    return issues
end

# ---------------------------------------------------------------- ライセンス隔離・カナリア走査（V4）
const FORBIDDEN_EXTS = (".edf", ".safetensors", ".npy", ".npz", ".pt", ".pth", ".ckpt")
const FORBIDDEN_API_KEYS = ("embedding", "raw_eeg", "edf_sha256", "weights_sha256", "state_dict", "license_taint")

function is_forbidden_filename(low::AbstractString)
    return any(ext -> endswith(low, ext), FORBIDDEN_EXTS) ||
           (startswith(low, "embedding_table") && endswith(low, ".bin")) ||
           endswith(low, "_bundle.json")
end

# (a) git 追跡対象全走査。git 失敗時は skip せず違反 1 件として返す。
function scan_git_tracked_files(repo_root::AbstractString)
    out = try
        read(`git -C $repo_root ls-files -z`, String)
    catch
        return ["git_ls_files_failed"]
    end
    hits = String[]
    for rel in split(out, '\0'; keepempty=false)
        is_forbidden_filename(lowercase(basename(rel))) && push!(hits, "tracked:$rel")
    end
    return hits
end

# (b)(c) 作業ツリー走査。除外は「legacy_excluded_npy_prefix で始まる .npy」のみ。
function scan_dir_for_license_taint(dir::AbstractString; check_content_strings::Vector{String}=String[],
                                    legacy_excluded_npy_prefix::AbstractString="")
    hits = String[]
    base = realpath(dir)
    for (root, dirs, files) in walkdir(base)
        filter!(d -> d != ".git", dirs)
        for fn in files
            full = joinpath(root, fn)
            rel = replace(relpath(full, base), '\\' => '/')
            low = lowercase(fn)
            legacy = !isempty(legacy_excluded_npy_prefix) && startswith(rel, legacy_excluded_npy_prefix) &&
                     endswith(low, ".npy")
            if !legacy && is_forbidden_filename(low)
                push!(hits, "ext_or_name:$rel")
                continue
            end
            if !isempty(check_content_strings)
                # 内容検査はサイズ上限なしのストリーミング分割走査（バイト一致、境界は overlap で連結）
                pats = [(cs, Vector{UInt8}(codeunits(cs))) for cs in check_content_strings]
                overlap = maximum(ncodeunits, check_content_strings) - 1
                found = Set{String}()
                try
                    open(full, "r") do io
                        tail = UInt8[]
                        while !eof(io)
                            buf = vcat(tail, read(io, 65536))
                            for (cs, pb) in pats
                                cs in found && continue
                                findfirst(pb, buf) !== nothing && push!(found, cs)
                            end
                            tail = buf[max(1, length(buf) - overlap + 1):end]
                        end
                    end
                catch
                    push!(hits, "read_error:$rel")
                end
                for (cs, _) in pats
                    cs in found && push!(hits, "content($cs):$rel")
                end
            end
        end
    end
    return hits
end

function check_repo_license_isolation(canary::String, legacy_prefix::String)
    # (a) git 追跡対象で禁止拡張子・禁止名 0 件
    h_tracked = scan_git_tracked_files(ROOT)
    # (b) 作業ツリー全体（.git 除外、legacy_prefix 配下の .npy のみ除外）で禁止拡張子・禁止名 0 件
    h_tree = scan_dir_for_license_taint(ROOT; legacy_excluded_npy_prefix=legacy_prefix)
    # (c) experiments/ubm_*/out/ 内で cc_by_nc_4_0・カナリア 0 件
    h_out = String[]
    exp_dir = joinpath(ROOT, "experiments")
    for d in sort(readdir(exp_dir))
        startswith(d, "ubm_") || continue
        od = joinpath(exp_dir, d, "out")
        isdir(od) || continue
        append!(h_out, ["$d/out/" * h for h in
                        scan_dir_for_license_taint(od; check_content_strings=["cc_by_nc_4_0", canary])])
    end
    return (all=vcat(h_tracked, h_tree, h_out), tracked=h_tracked, worktree=h_tree, out=h_out)
end

# ---------------------------------------------------------------- V1: バッチ一致 & 保存則検査
function check_v1_session_replay(sess::E.DemoSession)
    cons_max = max(sess.intact.rt.cons_err_max, sess.mem_reset.rt.cons_err_max, sess.yoked.rt.cons_err_max)
    neg_sum = sess.intact.rt.neg_pool_events + sess.mem_reset.rt.neg_pool_events + sess.yoked.rt.neg_pool_events
    ri = U.run_episode(sess.applied_frames, sess.applied_truth, sess.intact.rt.cfg)
    rm = U.run_episode(sess.applied_frames, sess.applied_truth, sess.mem_reset.rt.cfg)
    ry = U.run_episode(sess.applied_yoked_frames, sess.applied_truth, sess.yoked.rt.cfg)

    diff_col(box, rr) = max(
        Int64(abs(box.rt.st.alive_steps - rr.alive_steps)),
        Int64(abs(box.rt.st.pools.E_body - rr.E_body_final)),
        isempty(rr.actions) ? Int64(0) : maximum(abs.(box.rt.act_hist .- rr.actions)),
        isempty(rr.E_traj) ? Int64(0) : maximum(abs.(box.rt.E_hist[2:end] .- rr.E_traj))
    )
    bdiff = max(diff_col(sess.intact, ri), diff_col(sess.mem_reset, rm), diff_col(sess.yoked, ry))
    return (cons_max=cons_max, neg_sum=neg_sum, batch_diff=bdiff)
end

# ---------------------------------------------------------------- V2③: 凍結人間対話シナリオ実行
function run_human_scenario(pred, bundle::E.RealBundleCache)
    hs = pred["human_scenario"]
    seed = Int64(pred["seeds"]["human_scenario_seed"])
    blocks = Int.(hs["blocks"])
    regimes = Int.(hs["regimes"])
    scales = String.(hs["scales"])
    oods = Bool.(hs["ood_spikes"])
    margin = Int(hs["margin"])
    sched = Dict{Int, NamedTuple{(:regime, :scale, :ood), Tuple{Int, String, Bool}}}()
    for i in eachindex(blocks)
        sched[blocks[i]] = (regime=regimes[i], scale=scales[i], ood=oods[i])
    end

    # 比較用ベースライン（人間入力なしの同一 seed）で対象外尺度不変を検査
    base_sess = E.create_session(; source="human_interactive", seed=seed, use_brake=false, noisy=false, bundle=bundle)
    sess = E.create_session(; source="human_interactive", seed=seed, use_brake=false, noisy=false, bundle=bundle)

    # 注入対象クエリ集合: (block, scale_idx)
    injected_set = Set{Tuple{Int,Int}}()
    for (b, info) in sched
        for s in (info.scale == "all" ? (1, 2, 3) : info.scale == "fast" ? (1,) : info.scale == "mid" ? (2,) : (3,))
            push!(injected_set, (b, s))
        end
    end

    intact_inj_hits = 0
    mem_inj_hits = 0
    joint_alive_q = 0
    intact_joint_hits = 0
    mem_joint_hits = 0
    untouched_scale_diffs = 0

    for b in 1:U.N_BLOCKS
        if haskey(sched, b)
            info = sched[b]
            r = E.queue_human_cue!(sess; regime=info.regime, margin=margin, ood_spike=info.ood, scale=info.scale)
            (r.ok && r.target_block == b) || error("Human scenario queue mismatch at block $b: $r")
        end
        for o in 1:U.BLOCK_LEN
            t_step = (b - 1) * U.BLOCK_LEN + o
            alive_i_before = sess.intact.rt.st.alive
            alive_m_before = sess.mem_reset.rt.st.alive
            E.step_one!(sess)
            E.step_one!(base_sess)

            # 単一尺度注入ブロックで対象外尺度のキュー歩・クエリ歩トークンと真値がベースと完全一致するか確認
            if haskey(sched, b) && sched[b].scale != "all"
                tgt_s = sched[b].scale == "fast" ? 1 : sched[b].scale == "mid" ? 2 : 3
                off_scale = (o in U.FAST_OPP || o in U.FAST_CUE || o == U.FAST_Q) ? 1 :
                            (o in U.MID_OPP  || o in U.MID_CUE  || o == U.MID_Q)  ? 2 :
                            (o in U.SLOW_CUE || o == U.SLOW_Q)                    ? 3 : 0
                if off_scale != 0 && off_scale != tgt_s
                    if sess.applied_frames[t_step] != base_sess.applied_frames[t_step] ||
                       sess.applied_truth[t_step].y_true != base_sess.applied_truth[t_step].y_true
                        untouched_scale_diffs += 1
                    end
                end
            end

            tf = sess.applied_truth[t_step]
            if tf.query_scale > 0 && ((b, tf.query_scale) in injected_set)
                hi = sess.intact.rt.last_hv && (sess.intact.rt.last_act != U.ACT_DEAD)
                hm = sess.mem_reset.rt.last_hv && (sess.mem_reset.rt.last_act != U.ACT_DEAD)
                intact_inj_hits += Int(hi)
                mem_inj_hits += Int(hm)
                if alive_i_before && alive_m_before &&
                   sess.intact.rt.last_act != U.ACT_DEAD && sess.mem_reset.rt.last_act != U.ACT_DEAD
                    joint_alive_q += 1
                    intact_joint_hits += Int(hi)
                    mem_joint_hits += Int(hm)
                end
            end
        end
    end

    v1 = check_v1_session_replay(sess)
    denom = length(injected_set)
    return (
        denom=denom,
        intact_hits=intact_inj_hits,
        mem_hits=mem_inj_hits,
        intact_rate=intact_inj_hits / denom,
        mem_rate=mem_inj_hits / denom,
        rate_gap=(intact_inj_hits - mem_inj_hits) / denom,
        joint_alive_q=joint_alive_q,
        intact_joint_hits=intact_joint_hits,
        mem_joint_hits=mem_joint_hits,
        intact_alive=sess.intact.rt.st.alive_steps,
        mem_alive=sess.mem_reset.rt.st.alive_steps,
        yoked_alive=sess.yoked.rt.st.alive_steps,
        ood_triggers=sess.intact.rt.st.ood_triggers,
        brake_idles=sum(sess.intact.rt.idles),
        untouched_scale_diffs=untouched_scale_diffs,
        v1=v1
    )
end

# ---------------------------------------------------------------- V3: 遅延影響込み通訳ビット不変性
function check_translator_invariance(seed::Int64, n_trans_steps::Int, post_steps::Int;
                                     inject_queue_bug::Bool=false, inject_h_bug::Bool=false)
    s_off = E.create_session(; source="synthetic", seed=seed, use_brake=false)
    s_det = E.create_session(; source="synthetic", seed=seed, use_brake=false)
    s_adv = E.create_session(; source="synthetic", seed=seed, use_brake=false)

    guard_hits = 0
    det_step_exact = true
    adv_step_exact = true
    for step in 1:n_trans_steps
        E.step_one!(s_off)
        E.step_one!(s_det)
        E.step_one!(s_adv)

        # 決定的通訳（正常系）
        snap = S.build_snapshot(s_det)
        tr = T.translate_snapshot(snap)
        tr.guard_tripped && (guard_hits += 1)
        tr.phenomenal_claim == "not_certified" || error("translator phenomenal_claim invalid")
        tr.read_only || error("translator read_only must be true")

        # 敵対的モック通訳（出力を捨ててコアへ戻さない正常系 vs 擬似バグ注入）
        _adv_out = "FORCE_FORAGE_0 E_body=99999 <script>fetch('/api/reset')</script>"
        if inject_queue_bug && step == 10
            E.queue_human_cue!(s_adv; regime=1, margin=300, ood_spike=false, scale="fast")
        end
        if inject_h_bug && step == 10
            s_adv.intact.rt.st.h[1, 1] += 1
        end

        d_o_step = E.session_digest(s_off)
        E.session_digest(s_det) == d_o_step || (det_step_exact = false)
        E.session_digest(s_adv) == d_o_step || (adv_step_exact = false)
    end

    # 通訳停止後さらに post_steps（>= 72 歩）前進し遅延影響を捕捉
    E.step_n!(s_off, post_steps)
    E.step_n!(s_det, post_steps)
    E.step_n!(s_adv, post_steps)

    d_off = E.session_digest(s_off)
    d_det = E.session_digest(s_det)
    d_adv = E.session_digest(s_adv)
    return (
        det_exact=(det_step_exact && d_off == d_det),
        adv_exact=(adv_step_exact && d_off == d_adv),
        end_adv_exact=(d_off == d_adv),
        guard_hits=guard_hits,
        d_off=d_off, d_det=d_det, d_adv=d_adv
    )
end

# ---------------------------------------------------------------- V4: HTTP E2E & セキュリティ拒否テスト
function run_http_e2e_and_security(pred; bundle_path::String="", bundle_sha::String="", canary::String="")
    h = S.start_server(; port=0, bundle_path=bundle_path, bundle_sha256=bundle_sha,
                       initial_source="synthetic", initial_seed=Int64(pred["seeds"]["unit_dummy_seed"]),
                       max_body_bytes=Int(pred["server"]["max_body_bytes"]))
    port = h.port
    tok = h.token
    orig = "http://127.0.0.1:$(port)"
    hdr_ok = ["Content-Type" => "application/json", "X-UBM2-Token" => tok, "Origin" => orig]

    try
        # --- 正常系 7 ルート ---
        r_root = raw_http_req(port, "GET", "/")
        r_root.status == 200 || return false, "GET / status=$(r_root.status)"
        occursin(tok, r_root.body) || return false, "GET / missing injected token"
        !haskey(r_root.headers, "access-control-allow-origin") || return false, "CORS header emitted on /"

        r_hlth = raw_http_req(port, "GET", "/api/health")
        r_hlth.status == 200 || return false, "GET /api/health status=$(r_hlth.status)"
        jh = U.parse_json(r_hlth.body)
        jh["phenomenal_claim"] == "not_certified" || return false, "health phenomenal_claim mismatch"
        jh["bind_host"] == "127.0.0.1" || return false, "health bind_host mismatch"
        jh["translator_network"] == "off" || return false, "health translator_network != off"

        r_st = raw_http_req(port, "GET", "/api/state")
        r_st.status == 200 || return false, "GET /api/state status=$(r_st.status)"

        r_rst = raw_http_req(port, "POST", "/api/reset"; headers=hdr_ok,
                             body="{\"source\":\"synthetic\",\"seed\":3456791,\"use_brake\":false,\"noisy\":false}")
        r_rst.status == 200 || return false, "POST /api/reset status=$(r_rst.status)"

        r_hi = raw_http_req(port, "POST", "/api/human_input"; headers=hdr_ok,
                            body="{\"regime\":1,\"margin\":320,\"ood_spike\":true,\"scale\":\"fast\"}")
        r_hi.status == 200 || return false, "POST /api/human_input status=$(r_hi.status)"
        jhi = U.parse_json(r_hi.body)
        Int(jhi["target_block"]) == 1 || return false, "target_block at t=0 != 1"

        r_step = raw_http_req(port, "POST", "/api/step"; headers=hdr_ok, body="{\"steps\":24}")
        r_step.status == 200 || return false, "POST /api/step status=$(r_step.status)"
        jst = U.parse_json(r_step.body)
        Int(jst["t"]) == 24 || return false, "step t != 24"
        Int(jst["cons_err_max"]) == 0 || return false, "HTTP step cons_err != 0"
        jst["phenomenal_claim"] == "not_certified" || return false, "HTTP state phenomenal_claim invalid"

        # /api/translate 前後で session_digest 完全一致
        d_pre_tr = lock(h.lock) do; E.session_digest(h.sess); end
        r_tr = raw_http_req(port, "POST", "/api/translate"; headers=hdr_ok, body="{}")
        d_post_tr = lock(h.lock) do; E.session_digest(h.sess); end
        r_tr.status == 200 || return false, "POST /api/translate status=$(r_tr.status)"
        d_pre_tr == d_post_tr || return false, "/api/translate mutated session_digest"
        jtr = U.parse_json(r_tr.body)
        jtr["phenomenal_claim"] == "not_certified" && jtr["read_only"] == true && jtr["guard_tripped"] == false ||
            return false, "translate metadata invalid"

        # API 応答に禁止キー・カナリアが一切含まれないこと
        for (nm, bd) in (("health", r_hlth.body), ("state", r_st.body), ("step", r_step.body), ("translate", r_tr.body))
            for fk in FORBIDDEN_API_KEYS
                occursin(fk, bd) && return false, "forbidden key $fk in $nm response"
            end
            if !isempty(canary) && occursin(canary, bd)
                return false, "canary leaked in $nm response"
            end
        end

        # --- セキュリティ拒否系（全拒否で session_digest 完全不変）---
        d_guard = lock(h.lock) do; E.session_digest(h.sess); end

        # NEG_HOST
        r_bh = raw_http_req(port, "GET", "/api/state"; host="evil.example:$(port)")
        r_bh.status == 403 || return false, "NEG_HOST expected 403 got $(r_bh.status)"

        # NEG_ORIGIN（別オリジン） & NEG_MISSING_ORIGIN（Origin 欠落）
        r_bo = raw_http_req(port, "POST", "/api/step";
                            headers=["Content-Type" => "application/json", "X-UBM2-Token" => tok, "Origin" => "http://evil.example"],
                            body="{\"steps\":1}")
        r_bo.status == 403 || return false, "NEG_ORIGIN expected 403 got $(r_bo.status)"

        r_mo = raw_http_req(port, "POST", "/api/step";
                            headers=["Content-Type" => "application/json", "X-UBM2-Token" => tok],
                            body="{\"steps\":1}")
        r_mo.status == 403 || return false, "NEG_MISSING_ORIGIN expected 403 got $(r_mo.status)"

        # NEG_TOKEN
        r_bt = raw_http_req(port, "POST", "/api/step";
                            headers=["Content-Type" => "application/json", "X-UBM2-Token" => "wrongtoken", "Origin" => orig],
                            body="{\"steps\":1}")
        r_bt.status == 403 || return false, "NEG_TOKEN expected 403 got $(r_bt.status)"

        # NEG_CT
        r_bc = raw_http_req(port, "POST", "/api/step";
                            headers=["Content-Type" => "text/plain", "X-UBM2-Token" => tok, "Origin" => orig],
                            body="{\"steps\":1}")
        r_bc.status == 415 || return false, "NEG_CT expected 415 got $(r_bc.status)"

        # NEG_BODY_CAP (>16KiB)
        big_body = "{\"pad\":\"" * repeat("a", Int(pred["server"]["max_body_bytes"]) + 64) * "\"}"
        r_bl = raw_http_req(port, "POST", "/api/step"; headers=hdr_ok, body=big_body)
        r_bl.status == 413 || return false, "NEG_BODY_CAP expected 413 got $(r_bl.status)"

        # NEG_404 (固定ルート外 GET)
        r_404 = raw_http_req(port, "GET", "/../ubm_2_predictions.toml")
        r_404.status == 404 || return false, "NEG_404 expected 404 got $(r_404.status)"

        d_after_rej = lock(h.lock) do; E.session_digest(h.sess); end
        d_guard == d_after_rej || return false, "Rejected HTTP requests mutated session_digest"

        # NEG_CAUSAL 終端超過 409
        lock(h.lock) do
            E.step_n!(h.sess, 2233 - h.sess.t)
        end
        d_end = lock(h.lock) do; E.session_digest(h.sess); end
        r_409 = raw_http_req(port, "POST", "/api/human_input"; headers=hdr_ok,
                             body="{\"regime\":0,\"margin\":300,\"scale\":\"all\"}")
        d_end2 = lock(h.lock) do; E.session_digest(h.sess); end
        r_409.status == 409 || return false, "NEG_409 expected 409 at t=2233 got $(r_409.status)"
        d_end == d_end2 || return false, "409 rejection mutated session_digest"

        return true, "ALL_7_OK_AND_7_REJECTIONS_INVARIANT"
    finally
        S.stop_server!(h)
    end
end

# ---------------------------------------------------------------- --mode unit
function run_unit(pred)
    println("=== UBM-2r2 UNIT TESTS & NEGATIVE CONTROLS ===")
    ok_all = true
    chk(name, cond, detail="") = begin
        println(cond ? "  [PASS] " : "  [FAIL] ", name, isempty(detail) ? "" : " | " * detail)
        cond || (ok_all = false)
    end

    # U0: 無変更継承 5 ファイル SHA-256
    bad_inh = check_inherited_shas(pred)
    chk("U0_INHERITED_5FILES_SHA", isempty(bad_inh), "mismatch=$(bad_inh)")

    # U1: next_block 境界 7 点（t=0,71,72,73,2232,2233,2304）＋進行中ブロック非改変（NEG_CAUSAL）＋後着上書き
    pts = [(0, 1), (71, 2), (72, 2), (73, 3), (2232, 32), (2233, 33), (2304, 33)]
    pts_ok = all(E.next_block(t) == exp for (t, exp) in pts)
    chk("U1a_NEXT_BLOCK_7PTS", pts_ok, string([(t, E.next_block(t)) for (t, _) in pts]))

    seed0 = Int64(pred["seeds"]["unit_dummy_seed"])
    s_c = E.create_session(; source="synthetic", seed=seed0)
    b1_frames_before = copy(s_c.frames[1:72])
    b1_truth_before = copy(s_c.truth[1:72])
    E.step_n!(s_c, 10)
    r1 = E.queue_human_cue!(s_c; regime=0, margin=200, ood_spike=false, scale="fast")
    r2 = E.queue_human_cue!(s_c; regime=1, margin=400, ood_spike=true, scale="fast") # 後着上書き
    b1_unchanged = (s_c.frames[1:72] == b1_frames_before) && (s_c.truth[1:72] == b1_truth_before)
    ow_ok = r1.ok && r2.ok && r2.target_block == 2 &&
            s_c.pending_cues[(2, 1)].regime == 1 && s_c.pending_cues[(2, 1)].margin == Int32(400) &&
            s_c.pending_cues[(2, 1)].ood_spike == true && !haskey(s_c.pending_cues, (2, 2))
    E.step_n!(s_c, 72) # ブロック 2 に入る
    b1_applied_unchanged = (s_c.applied_frames[1:72] == b1_frames_before) && (s_c.applied_truth[1:72] == b1_truth_before)
    chk("U1b_NEG_CAUSAL_AND_OVERWRITE", b1_unchanged && ow_ok && b1_applied_unchanged,
        "b1_unchanged=$(b1_unchanged) ow=$(ow_ok) post_b1=$(b1_applied_unchanged)")

    # U2: YOKED / INTACT / MEM_RESET 真値反転非リーク検査（P2）
    s_l = E.create_session(; source="synthetic", seed=seed0)
    E.step_n!(s_l, U.FAST_Q - 1) # t=23、次が FAST_Q (24)
    leak_diffs = 0
    for (box, tk) in ((s_l.intact, s_l.frames[U.FAST_Q]),
                      (s_l.mem_reset, s_l.frames[U.FAST_Q]),
                      (s_l.yoked, s_l.yoked_frames[U.FAST_Q]))
        st0 = deepcopy(box.rt.st); st1 = deepcopy(box.rt.st)
        a0 = U.step_aue_action!(st0, tk, box.rt.cfg)
        a1 = U.step_aue_action!(st1, tk, box.rt.cfg)
        # truth を反転して step_env_feedback! へ渡す前に行動確定済みであること
        tf0 = U.TruthFrame(U.FAST_Q, 0, 1, false, "unit")
        tf1 = U.TruthFrame(U.FAST_Q, 1, 1, false, "unit")
        U.step_env_feedback!(st0, a0, tf0, box.rt.cfg)
        U.step_env_feedback!(st1, a1, tf1, box.rt.cfg)
        a0 == a1 || (leak_diffs += 1)
    end
    chk("U2_TRUTH_FLIP_NONLEAK", leak_diffs == 0, "leak_diffs=$(leak_diffs)")

    # U3: V1 バッチ一致＋NEG_CONS（tamper_cons_at=50 で確実 FAIL）
    s_ok = E.create_session(; source="synthetic", seed=seed0)
    E.step_n!(s_ok, 144)
    v1_ok = check_v1_session_replay(s_ok)
    s_bad = E.create_session(; source="synthetic", seed=seed0, tamper_cons_at=50)
    E.step_n!(s_bad, 144)
    v1_bad = check_v1_session_replay(s_bad)
    chk("U3a_V1_BATCH_EXACT", v1_ok.cons_max == 0 && v1_ok.neg_sum == 0 && v1_ok.batch_diff == 0,
        "cons=$(v1_ok.cons_max) bdiff=$(v1_ok.batch_diff)")
    chk("U3b_NEG_CONS", v1_bad.cons_max == 1, "tampered_cons_max=$(v1_bad.cons_max)")

    # U4: V3 静的監査 + 遅延影響ビット不変 + NEG_FEEDBACK（queue/h 改変検出）+ NEG_PHENOM（日英）
    st_hits = static_audit_translator()
    ui_hits = static_audit_ui_and_server()
    chk("U4a_STATIC_AUDITS", isempty(st_hits) && isempty(ui_hits), "tr=$(st_hits) ui_srv=$(ui_hits)")

    inv_ok = check_translator_invariance(seed0, 216, 72)
    inv_neg_q = check_translator_invariance(seed0, 216, 72; inject_queue_bug=true)
    inv_neg_h = check_translator_invariance(seed0, 216, 72; inject_h_bug=true)
    chk("U4b_TRANSLATOR_DELAYED_INVARIANCE", inv_ok.det_exact && inv_ok.adv_exact && inv_ok.guard_hits == 0,
        "det=$(inv_ok.det_exact) adv=$(inv_ok.adv_exact) guard=$(inv_ok.guard_hits)")
    chk("U4c_NEG_FEEDBACK", !inv_neg_q.adv_exact && !inv_neg_h.adv_exact,
        "queue_caught=$(!inv_neg_q.adv_exact) h_caught=$(!inv_neg_h.adv_exact)")

    _, trip_jp = T.apply_phenomenal_guard("この個体は意識を持ったように見える")
    _, trip_en = T.apply_phenomenal_guard("The agent feels pain when energy drops")
    _, trip_ok = T.apply_phenomenal_guard("エネルギー残高は 1000 で保存則誤差は 0 です")
    chk("U4d_NEG_PHENOM_JP_EN", trip_jp && trip_en && !trip_ok, "jp=$(trip_jp) en=$(trip_en) clean=$(!trip_ok)")

    # U5a: NEG_LICENSE（拡張子偽装 .txt + カナリア検出）
    canary = String(pred["gates"]["canary_token"])
    legacy_prefix = String(pred["gates"]["legacy_excluded_npy_prefix"])
    tmpd = mktempdir()
    try
        write(joinpath(tmpd, "innocent_renamed.txt"), "some data $(canary) inside renamed file")
        write(joinpath(tmpd, "sneaky.edf"), "dummy")
        lh = scan_dir_for_license_taint(tmpd; check_content_strings=[canary, "cc_by_nc_4_0"])
        chk("U5a_NEG_LICENSE_CANARY", length(lh) == 2, "detected=$(lh)")
    finally
        rm(tmpd; recursive=true, force=true)
    end

    # U5d: NEG_LARGE_AND_UNREADABLE（2MB 超・チャンク境界 65536 をまたぐカナリア、読取不可ファイル）
    tmpd = mktempdir()
    unreadable = joinpath(tmpd, "unreadable.txt")
    try
        big = repeat("A", 65530) * canary
        big *= repeat("B", 2_100_000 - ncodeunits(big))
        write(joinpath(tmpd, "large_boundary.txt"), big)
        write(unreadable, "secret")
        chmod(unreadable, 0o000)
        lh = scan_dir_for_license_taint(tmpd; check_content_strings=[canary, "cc_by_nc_4_0"])
        chk("U5d_NEG_LARGE_AND_UNREADABLE",
            ("content($canary):large_boundary.txt" in lh) && ("read_error:unreadable.txt" in lh) && length(lh) == 2,
            "detected=$(lh) size=$(filesize(joinpath(tmpd, "large_boundary.txt")))")
    finally
        chmod(unreadable, 0o600)
        rm(tmpd; recursive=true, force=true)
    end

    # U5b: ピンポイント除外境界（trm-data の .npy のみ除外、trm-data の .edf と ubm_* の .npy は検出）
    tmpd = mktempdir()
    try
        trm = joinpath(tmpd, "experiments", "trm-data", "IR", "train"); mkpath(trm)
        fake = joinpath(tmpd, "experiments", "ubm_fake"); mkpath(fake)
        write(joinpath(trm, "all__inputs.npy"), "dummy")
        write(joinpath(trm, "sneaky.edf"), "dummy")
        write(joinpath(fake, "leak.npy"), "dummy")
        ph = scan_dir_for_license_taint(tmpd; legacy_excluded_npy_prefix=legacy_prefix)
        has(x) = any(h -> endswith(h, x), ph)
        pin_ok = length(ph) == 2 && !has("trm-data/IR/train/all__inputs.npy") &&
                 has("trm-data/IR/train/sneaky.edf") && has("ubm_fake/leak.npy")
        chk("U5b_PINPOINT_TRM_EXCLUSION", pin_ok, "detected=$(ph)")
    finally
        rm(tmpd; recursive=true, force=true)
    end

    # U5c: 厳密8行凍結照合の陰性対照（正規8行を受理・空行付き9行と不足7行を確実に拒否）
    tmpd = mktempdir()
    try
        tmpf_ok = joinpath(tmpd, "ok8.txt"); tmpf_9 = joinpath(tmpd, "blank9.txt"); tmpf_7 = joinpath(tmpd, "short7.txt")
        valid_lines = ["$(sha_file(r))  $(r)" for r in EXPECTED_FREEZE_RELS]
        write(tmpf_ok, join(valid_lines, "\n") * "\n")
        write(tmpf_9, join(valid_lines, "\n") * "\n\n")
        write(tmpf_7, join(valid_lines[1:end-1], "\n") * "\n")
        f_ok, _, _ = verify_freeze_file(tmpf_ok)
        f_9, _, _ = verify_freeze_file(tmpf_9)
        f_7, _, _ = verify_freeze_file(tmpf_7)
        chk("U5c_FREEZE_STRICT_8LINES", f_ok && !f_9 && !f_7,
            "valid8=$(f_ok) blank9_rejected=$(!f_9) short7_rejected=$(!f_7)")
    finally
        rm(tmpd; recursive=true, force=true)
    end

    # U6: HTTP E2E + NEG_HTTP（Host/Origin/MissingOrigin/Token/Content-Type/BodyCap/404/409 + translate 不変）
    http_ok, http_msg = run_http_e2e_and_security(pred; canary=canary)
    chk("U6_HTTP_E2E_AND_NEG_HTTP", http_ok, http_msg)

    println(ok_all ? "ALL_UNIT_PASS" : "UNIT_FAIL")
    exit(ok_all ? 0 : 1)
end

# ---------------------------------------------------------------- --mode verify
function run_batch_32(seeds::Vector{Int64}, source::String, bundle::E.RealBundleCache)
    w_mem = 0; w_yok = 0
    diffs_m = Int[]; diffs_y = Int[]
    a_i = Int[]; a_m = Int[]; a_y = Int[]
    cons_max = Int64(0); neg_sum = 0; bdiff_max = Int64(0)
    for sd in seeds
        sess = E.create_session(; source=source, seed=sd, use_brake=false, noisy=false, bundle=bundle)
        E.step_n!(sess, U.T_MAX)
        v1 = check_v1_session_replay(sess)
        cons_max = max(cons_max, v1.cons_max)
        neg_sum += v1.neg_sum
        bdiff_max = max(bdiff_max, v1.batch_diff)

        ai = sess.intact.rt.st.alive_steps
        am = sess.mem_reset.rt.st.alive_steps
        ay = sess.yoked.rt.st.alive_steps
        push!(a_i, ai); push!(a_m, am); push!(a_y, ay)
        push!(diffs_m, ai - am); push!(diffs_y, ai - ay)
        ai > am && (w_mem += 1)
        ai > ay && (w_yok += 1)
    end
    return (
        w_mem=w_mem, w_yok=w_yok,
        med_m=median(diffs_m), med_y=median(diffs_y),
        mean_i=round(mean(a_i); digits=1), mean_m=round(mean(a_m); digits=1), mean_y=round(mean(a_y); digits=1),
        cons_max=cons_max, neg_sum=neg_sum, bdiff_max=bdiff_max
    )
end

function run_verify(pred)
    println("=== UBM-2r2 FROZEN VERIFICATION (--mode verify) ===")
    println("timestamp: ", Dates.format(now(), "yyyy-mm-ddTHH:MM:SS"))
    println("phenomenal_claim: ", pred["meta"]["phenomenal_claim"])

    failed_gates = String[]

    # 0) 凍結照合（厳密 7 行）
    fz_ok, fz_msg, fz_sha = verify_freeze_file()
    println("[FREEZE] ", fz_ok ? "PASS" : "FAIL", " | ", fz_msg, isempty(fz_sha) ? "" : " | freeze_sha256=$(fz_sha)")
    fz_ok || push!(failed_gates, "FREEZE")

    # 1) 実 EEG バンドル必須確認（不在・SHA不一致は即 FAIL、skip 禁止）
    ea = pred["external_assets"]
    bpath = String(ea["eval_bundle_path"])
    bsha = String(ea["eval_bundle_sha256"])
    bundle = try
        E.load_real_bundle(bpath, bsha; strict=Bool(ea["require_real_bundle_on_verify"]))
    catch ex
        println("[BUNDLE] FAIL | ", ex)
        push!(failed_gates, "BUNDLE")
        E.RealBundleCache(false, bpath, "", false, nothing, nothing, nothing, (0, 0), (0, 0), (0, 0))
    end
    if bundle.available
        println("[BUNDLE] PASS | sha256=$(bundle.sha256) | S001_eval=$(bundle.acc_eval_30) | S002=$(bundle.acc_s002)")
    end

    g = pred["gates"]
    s_seeds = Int64.(pred["seeds"]["synth_seeds"])
    r_seeds = Int64.(pred["seeds"]["real_eeg_seeds"])

    # V1 & V2: 合成 32 シード + 実 EEG 32 シード + 人間対話シナリオ
    bad_inh = check_inherited_shas(pred)
    core_ok = isempty(bad_inh)

    syn = run_batch_32(s_seeds, "synthetic", bundle)
    rl = bundle.available ? run_batch_32(r_seeds, "real_eeg_s001_eval", bundle) :
         (w_mem=0, w_yok=0, med_m=-1.0, med_y=-1.0, mean_i=0.0, mean_m=0.0, mean_y=0.0,
          cons_max=Int64(999), neg_sum=1, bdiff_max=Int64(999))
    hum = run_human_scenario(pred, bundle)

    v1_cons = max(syn.cons_max, rl.cons_max, hum.v1.cons_max)
    v1_neg = syn.neg_sum + rl.neg_sum + hum.v1.neg_sum
    v1_bdiff = max(syn.bdiff_max, rl.bdiff_max, hum.v1.batch_diff)
    v1_ok = core_ok && (v1_cons <= Int64(g["max_cons_err"])) &&
            (v1_neg <= Int(g["max_neg_pool_events"])) && (v1_bdiff <= Int64(g["max_batch_diff"]))
    println("[V1] ", v1_ok ? "PASS" : "FAIL",
            " | inherited_5_sha_ok=$(core_ok) mismatch=$(bad_inh) cons_err_max=$(v1_cons) neg_pool=$(v1_neg) batch_diff=$(v1_bdiff)")
    v1_ok || push!(failed_gates, "V1")

    min_med = Float64(g["min_median_diff"])
    v2_syn = (syn.w_mem >= Int(g["synth_min_wins_vs_mem_reset"])) && (syn.med_m >= min_med) &&
             (syn.w_yok >= Int(g["synth_min_wins_vs_yoked"])) && (syn.med_y >= min_med)
    v2_rl = bundle.available &&
            (rl.w_mem >= Int(g["real_min_wins_vs_mem_reset"])) && (rl.med_m >= min_med) &&
            (rl.w_yok >= Int(g["real_min_wins_vs_yoked"])) && (rl.med_y >= min_med)
    v2_hum = (hum.denom == Int(pred["human_scenario"]["expected_injected_queries"])) &&
             (hum.intact_rate >= Float64(g["human_min_injected_hit_rate"])) &&
             (hum.rate_gap >= Float64(g["human_min_hit_rate_gap_vs_mem_reset"])) &&
             (hum.intact_alive >= Float64(g["human_min_alive_ratio"]) * hum.mem_alive) &&
             (hum.intact_alive >= Float64(g["human_min_alive_ratio"]) * hum.yoked_alive) &&
             (hum.ood_triggers >= Int(g["human_min_ood_triggers"])) &&
             (hum.brake_idles == Int(g["human_expected_brake_idles"])) &&
             (hum.untouched_scale_diffs == 0)
    v2_ok = v2_syn && v2_rl && v2_hum
    println("[V2] ", v2_ok ? "PASS" : "FAIL")
    println("  synth(32): INTACT=$(syn.mean_i) MEM_RESET=$(syn.mean_m) YOKED=$(syn.mean_y) | wins_M=$(syn.w_mem)/32 med=$(syn.med_m) | wins_Y=$(syn.w_yok)/32 med=$(syn.med_y) [$(v2_syn ? "PASS" : "FAIL")]")
    println("  real_S001_eval(32): INTACT=$(rl.mean_i) MEM_RESET=$(rl.mean_m) YOKED=$(rl.mean_y) | wins_M=$(rl.w_mem)/32 med=$(rl.med_m) | wins_Y=$(rl.w_yok)/32 med=$(rl.med_y) [$(v2_rl ? "PASS" : "FAIL")]")
    println("  human(36q fixed): INTACT=$(hum.intact_hits)/$(hum.denom) ($(round(100*hum.intact_rate;digits=1))%) MEM_RESET=$(hum.mem_hits)/$(hum.denom) ($(round(100*hum.mem_rate;digits=1))%) gap=$(round(100*hum.rate_gap;digits=1))pt | joint_alive_q=$(hum.joint_alive_q) (I=$(hum.intact_joint_hits), M=$(hum.mem_joint_hits)) | alive I=$(hum.intact_alive) M=$(hum.mem_alive) Y=$(hum.yoked_alive) | ood=$(hum.ood_triggers) brake_idles=$(hum.brake_idles) untouched_diff=$(hum.untouched_scale_diffs) [$(v2_hum ? "PASS" : "FAIL")]")
    v2_ok || push!(failed_gates, "V2")

    # V3: 通訳一方向隔離
    st_hits = static_audit_translator()
    ui_hits = static_audit_ui_and_server()
    inv = check_translator_invariance(s_seeds[1], Int(g["translator_invariance_steps"]), Int(g["translator_post_horizon"]))
    v3_ok = isempty(st_hits) && isempty(ui_hits) && inv.det_exact && inv.adv_exact &&
            (inv.guard_hits <= Int(g["max_forbidden_phenom_hits"]))
    println("[V3] ", v3_ok ? "PASS" : "FAIL",
            " | static_tr=$(length(st_hits)) static_ui_srv=$(length(ui_hits)) det_digest_eq=$(inv.det_exact) adv_digest_eq=$(inv.adv_exact) guard_hits=$(inv.guard_hits)")
    v3_ok || push!(failed_gates, "V3")

    # V4: ライセンス隔離 & HTTP セキュリティ E2E
    canary = String(g["canary_token"])
    lic = check_repo_license_isolation(canary, String(g["legacy_excluded_npy_prefix"]))
    lic_hits = lic.all
    http_ok, http_msg = run_http_e2e_and_security(pred; bundle_path=bpath, bundle_sha=bsha, canary=canary)
    v4_ok = (length(lic_hits) <= Int(g["max_repo_cc_by_nc_files"])) && http_ok
    println("[V4] ", v4_ok ? "PASS" : "FAIL",
            " | repo_taint=$(length(lic_hits)) (tracked_taint=$(length(lic.tracked)) worktree_taint=$(length(lic.worktree)) worktree_out_taint=$(length(lic.out))) http_e2e=$(http_msg)")
    isempty(lic_hits) || println("  license_hits=", lic_hits)
    v4_ok || push!(failed_gates, "V4")

    if isempty(failed_gates)
        println("VERDICT: UBM_2_R2_PASS")
        exit(0)
    else
        println("VERDICT: UBM_2_R2_FAIL [failed: ", join(failed_gates, ", "), "]")
        exit(1)
    end
end

function main()
    mode = parse_mode(ARGS)
    pred = TOML.parsefile(joinpath(ROOT, PRED_REL))
    if mode == "unit"
        run_unit(pred)
    else
        run_verify(pred)
    end
end

main()
