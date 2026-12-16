# UBM-4（REAL-L1）検証ランナー（--mode unit | prediag | dev | eval | verify_demo、--freeze-file 指定可）
# 設計正本: discussion/notes/D-UBM-4-REAL-L1.md (r1.0)
# 事前予測: experiments/ubm_4_real_l1/ubm_4_predictions.toml（読むだけ）
# --mode unit は完全オフライン（合成気象と一時ディレクトリの模擬キャッシュのみ、実キャッシュは読まない）。外部への発信コードを持たない。
using Sockets, SHA, TOML, Dates, Statistics

include(joinpath(@__DIR__, "ubm_4_server.jl"))
const S = UBM4Server
const E = UBM4Server.UBM4Engine
const T = UBM4Server.UBM4Translator
const C = UBM4Server.UBM4Engine.UBM4Core

const HERE = @__DIR__
const ROOT = normpath(joinpath(HERE, "..", ".."))
const OUT = joinpath(HERE, "out")
const PRED_REL = "experiments/ubm_4_real_l1/ubm_4_predictions.toml"
const DESIGN_REL = "discussion/notes/D-UBM-4-REAL-L1.md"
const FREEZE_DEV_REL = "experiments/freeze-ubm-4-dev.txt"
const FREEZE_EVAL_REL = "experiments/freeze-ubm-4-eval.txt"
const FREEZE_DEV_RELS = [
    DESIGN_REL,
    PRED_REL,
    "experiments/ubm_4_real_l1/fetch_weather.py",
    "experiments/ubm_4_real_l1/ubm_4_core.jl",
    "experiments/ubm_4_real_l1/ubm_4_engine.jl",
    "experiments/ubm_4_real_l1/ubm_4_translator.jl",
    "experiments/ubm_4_real_l1/ubm_4_server.jl",
    "experiments/ubm_4_real_l1/run_ubm_4.jl",
    "experiments/ubm_4_real_l1/ui/index.html",
]
const WEIGHTS_REL = "experiments/ubm_4_real_l1/out/dev_eval_weights.json"
const STAMP_REL = "experiments/ubm_4_real_l1/out/dev_pass.stamp"
const FREEZE_EVAL_RELS = vcat(FREEZE_DEV_RELS, [WEIGHTS_REL])
const SRC_FILES = ["ubm_4_core.jl", "ubm_4_engine.jl", "ubm_4_translator.jl", "ubm_4_server.jl", "run_ubm_4.jl"]
const DEV_VALID_WINDOWS = 7:12

sha_file(path) = bytes2hex(open(sha256, path))
"dev2023 キャッシュ 3 都市の側印 sha を 1 本にまとめた照合値。"
cache_digest(sd::C.SplitData) = bytes2hex(sha256(join(sd.cache_sha, "\n")))

function parse_args(args)
    o = Dict{String,String}("mode" => "unit", "freeze-file" => "", "cache-root" => C.DEFAULT_CACHE_ROOT)
    i = 1
    while i <= length(args)
        a = args[i]
        if startswith(a, "--") && i < length(args) && haskey(o, a[3:end])
            o[a[3:end]] = args[i+1]; i += 2
        else
            error("unknown argument: $a")
        end
    end
    o["mode"] in ("unit", "prediag", "dev", "eval", "verify_demo") || error("unknown mode $(o["mode"])")
    return o
end

# ---------------------------------------------------------------- 厳密凍結照合（正規行数のみ受理・空行や不足を拒否）
function verify_freeze_file(fpath::AbstractString, expected_rels::Vector{String}; root::AbstractString=ROOT)
    isfile(fpath) || return false, "freeze file missing: $fpath", ""
    raw = read(fpath, String)
    endswith(raw, "\n") || return false, "freeze file must end with a single newline", ""
    endswith(raw, "\n\n") && return false, "trailing blank line", ""
    lines = split(raw[1:end-1], "\n"; keepempty=true)
    length(lines) == length(expected_rels) || return false, "freeze line count $(length(lines)) != $(length(expected_rels))", ""
    seen = Set{String}()
    for ln in lines
        m = match(r"^([0-9a-f]{64})  (.+)$", ln)
        m === nothing && return false, "malformed freeze line: $(repr(ln))", ""
        h_exp = String(m.captures[1]); rel = String(m.captures[2])
        rel in expected_rels || return false, "unexpected freeze entry: $rel", ""
        rel in seen && return false, "duplicate freeze entry: $rel", ""
        push!(seen, rel)
        p = joinpath(root, rel)
        isfile(p) || return false, "frozen file missing: $rel", ""
        sha_file(p) == h_exp || return false, "SHA mismatch for $rel", ""
    end
    return true, "OK ($(length(seen))/$(length(expected_rels)))", sha_file(fpath)
end

# ---------------------------------------------------------------- 生 HTTP クライアント（127.0.0.1 の自サーバ専用）
function raw_http_req(port::Int, method::String, path::String; host::String="127.0.0.1:$(port)",
                      headers::Vector{Pair{String,String}}=Pair{String,String}[], body::String="")
    sock = Sockets.connect(Sockets.localhost, port)
    try
        io = IOBuffer()
        print(io, "$(method) $(path) HTTP/1.1\r\nHost: $(host)\r\n")
        for (k, v) in headers
            print(io, "$(k): $(v)\r\n")
        end
        bb = Vector{UInt8}(codeunits(body))
        (!isempty(bb) || method == "POST") && print(io, "Content-Length: $(length(bb))\r\n")
        print(io, "Connection: close\r\n\r\n")
        write(sock, take!(io))
        isempty(bb) || write(sock, bb)
        flush(sock)
        resp = String(read(sock))
        sp = findfirst("\r\n\r\n", resp)
        sp === nothing && error("Malformed HTTP response")
        hl = split(resp[1:first(sp)-1], "\r\n")
        rh = Dict{String,String}()
        for l in hl[2:end]
            idx = findfirst(':', l)
            idx === nothing || (rh[lowercase(strip(l[1:idx-1]))] = String(strip(l[idx+1:end])))
        end
        return (status=parse(Int, split(hl[1], ' ')[2]), headers=rh, body=resp[last(sp)+1:end])
    finally
        try; close(sock); catch; end
    end
end

# ---------------------------------------------------------------- 静的監査（外部発信 0・通訳隔離・UI）
# 自分自身の監査語が自己一致しないよう、語は連結で組む。
const TOK_DL = "Down" * "loads"
const TOK_DL2 = "down" * "load("
const TOK_RUN = "ru" * "n("
const TOK_CONNECT = "conn" * "ect("
const TOK_GAI = "getaddr" * "info"
const TOK_URLOPEN = "url" * "open"
const TOK_HTTPREQ = "HTTP" * ".request"
const TOK_SOCK = "Sock" * "ets"
const TOK_BT = "`"

function audit_net_source(name::String, src::String)::Vector{String}
    hits = String[]
    common = [TOK_DL, TOK_DL2, TOK_GAI, TOK_URLOPEN, TOK_HTTPREQ, "0.0.0" * ".0"]
    for tok in common
        occursin(tok, src) && push!(hits, "$name:$tok")
    end
    if name in ("ubm_4_core.jl", "ubm_4_engine.jl", "ubm_4_translator.jl")
        for tok in (TOK_SOCK, TOK_RUN, TOK_CONNECT, TOK_BT)
            occursin(tok, src) && push!(hits, "$name:$tok")
        end
    elseif name == "ubm_4_server.jl"
        for tok in (TOK_RUN, TOK_CONNECT, TOK_BT, "Access-Control-Allow-" * "Origin")
            occursin(tok, src) && push!(hits, "$name:$tok")
        end
        occursin("Sockets.listen" * "(Sockets.localhost", src) || push!(hits, "$name:listen_not_localhost")
    elseif name == "run_ubm_4.jl"
        # connect は Sockets.localhost 宛てだけ、外部コマンドは python3 の自己試験と git ls-files だけ
        for m in eachmatch(Regex("conn" * "ect\\(([^,)]*)"), src)
            strip(m.captures[1]) == "Sockets.localhost" || push!(hits, "$name:connect_non_localhost")
        end
        for m in eachmatch(Regex(TOK_BT * "([^" * TOK_BT * "\\n]*)" * TOK_BT), src)
            cmd = m.captures[1]
            (startswith(cmd, "python3 -I ") || startswith(cmd, "git -C ")) || push!(hits, "$name:cmd:$cmd")
        end
    end
    return hits
end

function audit_translator_source(src::String)::Vector{String}
    forbidden = ["UBM4Core", "UBM4Engine", "L1Session", "MemState", "FeatRow", "L2State", "mem_step!", "l2_step!", "step_one!",
                 "Main.", "@eval", "Core.eval", "eval(", "getfield", "setfield!", "include(", "ccall", "unsafe_",
                 "Random", TOK_SOCK, TOK_DL, TOK_RUN, "open(", "read(", "write("]
    return [tok for tok in forbidden if occursin(tok, src)]
end

function audit_ui_source(src::String)::Vector{String}
    issues = String[]
    for tok in ("inner" * "HTML", "outer" * "HTML", "insertAdjacent" * "HTML", "document." * "write", "eval" * "(",
                "<script " * "src", "<link", "@imp" * "ort", "http" * "://")
        occursin(tok, src) && push!(issues, "ui:$tok")
    end
    for m in eachmatch(r"https://[^\s\"'）)<]+", src)
        m.match == C.LICENSE_URL || push!(issues, "ui:external_url:$(m.match)")
    end
    occursin("CC BY 4.0", src) || push!(issues, "ui:missing_cc_by_attribution")
    occursin("Open-Meteo", src) || push!(issues, "ui:missing_open_meteo_attribution")
    occursin("not_certified", src) || push!(issues, "ui:missing_not_certified")
    occursin("ERA5 Reanalysis", src) || push!(issues, "ui:missing_era5_reanalysis_label")
    occursin("Live Operational Model", src) || push!(issues, "ui:missing_live_operational_model_label")
    return issues
end

function audit_fetch_source(src::String)::Vector{String}
    allowed = Set(["https://archive-api.open-meteo.com/v1/archive", "https://api.open-meteo.com/v1/forecast", C.LICENSE_URL])
    issues = String[]
    # 自己試験の拒否例（偽 URL）は監査の対象外。取得経路の本体だけを見る。
    cut = findfirst("自己試験（完全オフライン）", src)
    body = cut === nothing ? src : src[1:first(cut)-1]
    for m in eachmatch(r"https?://[^\s\"'%,)]+", body)
        u = rstrip(m.match, ['.', ')'])
        u in allowed || push!(issues, "fetch:url:$u")
    end
    return issues
end

function audit_translate_handler(srv_src::String)::Vector{String}
    issues = String[]
    m = match(r"elseif path == \"/api/translate\"(.*?)else\n\s+_send_err"s, srv_src)
    m === nothing && return ["translate_handler_not_found"]
    blk = m.captures[1]
    for mut in ("step_one!", "step_n!", "mem_step!", "l2_step!", "create_session", "h.sess =")
        occursin(mut, blk) && push!(issues, "translate_mutates_$(mut)")
    end
    return issues
end

function static_audit_all()
    hits = String[]
    for f in SRC_FILES
        append!(hits, audit_net_source(f, read(joinpath(HERE, f), String)))
    end
    tr = audit_translator_source(read(joinpath(HERE, "ubm_4_translator.jl"), String))
    ui = audit_ui_source(read(joinpath(HERE, "ui", "index.html"), String))
    fe = audit_fetch_source(read(joinpath(HERE, "fetch_weather.py"), String))
    th = audit_translate_handler(read(joinpath(HERE, "ubm_4_server.jl"), String))
    return (net=hits, translator=tr, ui=ui, fetch=fe, handler=th, total=length(hits) + length(tr) + length(ui) + length(fe) + length(th))
end

# ---------------------------------------------------------------- W4 ライセンス隔離（64KB ストリーミング走査）
const FORBIDDEN_EXTS = (".npy", ".npz", ".edf", ".safetensors", ".pt", ".pth", ".ckpt", ".nc", ".grib", ".grib2", ".parquet")
const DATA_EXTS = (".json", ".jsonl", ".csv", ".txt", ".log", ".out", ".tmp", ".bin", ".dat")
const RAW_SIGNATURES = ["\"generationtime_" * "ms\"", "\"utc_offset_" * "seconds\"", "\"hourly_" * "units\""]
const LEGACY_NPY_PREFIX = "experiments/trm-data/"

is_forbidden_ext(low::AbstractString) = any(ext -> endswith(low, ext), FORBIDDEN_EXTS)

"内容のバイト一致をサイズ上限なしの 64KB 分割で走査（境界は重なりで連結）。読取失敗は違反として返す。"
function stream_scan(path::AbstractString, pats::Vector{String}; chunk::Int=65536)
    pb = [Vector{UInt8}(codeunits(p)) for p in pats]
    overlap = maximum(length, pb) - 1
    found = Set{String}()
    try
        open(path, "r") do io
            tail = UInt8[]
            while !eof(io)
                buf = vcat(tail, read(io, chunk))
                for (p, b) in zip(pats, pb)
                    p in found && continue
                    findfirst(b, buf) !== nothing && push!(found, p)
                end
                tail = buf[max(1, length(buf) - overlap + 1):end]
            end
        end
    catch
        return (ok=false, found=collect(found))
    end
    return (ok=true, found=collect(found))
end

function scan_tree(base::AbstractString; rel_prefix::AbstractString="", content::Bool=true)
    hits = String[]
    isdir(base) || return hits
    for (root, dirs, files) in walkdir(base)
        filter!(d -> d != ".git", dirs)
        for fn in files
            full = joinpath(root, fn)
            rel = rel_prefix * replace(relpath(full, base), '\\' => '/')
            low = lowercase(fn)
            legacy = startswith(rel, LEGACY_NPY_PREFIX) && endswith(low, ".npy")
            if !legacy && is_forbidden_ext(low)
                push!(hits, "ext:$rel"); continue
            end
            if content && any(ext -> endswith(low, ext), DATA_EXTS)
                r = stream_scan(full, RAW_SIGNATURES)
                r.ok || push!(hits, "read_error:$rel")
                isempty(r.found) || push!(hits, "raw_weather_json:$rel")
            end
        end
    end
    return hits
end

function scan_git_tracked(repo_root::AbstractString)
    out = try
        read(`git -C $repo_root ls-files -z`, String)
    catch
        return ["git_ls_files_failed"]
    end
    hits = String[]
    for rel in split(out, '\0'; keepempty=false)
        low = lowercase(rel)
        legacy = startswith(rel, LEGACY_NPY_PREFIX) && endswith(low, ".npy")
        (!legacy && is_forbidden_ext(low)) && push!(hits, "tracked:$rel")
        (occursin("ubm_3_weather", rel) || endswith(low, ".raw.json")) && push!(hits, "tracked_cache:$rel")
    end
    return hits
end

function check_license_isolation(; repo_root::AbstractString=ROOT)
    h_tracked = scan_git_tracked(repo_root)
    h_ubm = String[]
    exp_dir = joinpath(repo_root, "experiments")
    for d in sort(readdir(exp_dir))
        (startswith(d, "ubm_") && isdir(joinpath(exp_dir, d))) || continue
        append!(h_ubm, scan_tree(joinpath(exp_dir, d); rel_prefix="experiments/$d/"))
    end
    cache_in_repo = startswith(normpath(C.DEFAULT_CACHE_ROOT) * "/", normpath(repo_root))
    cache_in_repo && push!(h_ubm, "cache_root_inside_repo")
    return (all=vcat(h_tracked, h_ubm), tracked=h_tracked, ubm=h_ubm)
end


# ---------------------------------------------------------------- 共通の小道具
pass_str(b) = b ? "PASS" : "FAIL"
function report!(lines::Vector{String}, s::AbstractString)
    println(s); flush(stdout)
    push!(lines, String(s))
end
fmt(x; d=4) = x isa AbstractFloat ? (isfinite(x) ? string(round(x; digits=d)) : "NA") : string(x)
col_by(s, label) = s.cols[findfirst(c -> c.label == label, s.cols)]

const _SYN = Ref{Any}(nothing)
"合成気象と窓 1..6 の当て（単体試験用、実気象ではない）。"
function synth_fit()
    if _SYN[] === nothing
        sd = C.synthetic_split()
        segs, _ = C.segs_of(sd)
        fit = C.fit_all(sd, segs, 1:6; cutoff=C.main_start_index(7), label="UNIT_SYNTHETIC_FIT")
        _SYN[] = (sd, segs, fit)
    end
    return _SYN[]
end

"エンジン逐次とコア一括の差（発報・記憶費・層 1・層 2 軌跡・発報後改訂）。"
function engine_batch_diff(sd::C.SplitData, fit::C.FitSet, cases)
    segs, _ = C.segs_of(sd)
    n = sd.n_main
    diff = 0; revisions = 0; ncol = 0
    for (city, win, right) in cases
        s = E.create_session(sd, fit; city=city, window=win, right=right)
        E.step_n!(s, s.t_max)
        for col in s.cols
            ncol += 1
            sc, sw = C.obs_source(col.gs.obs, city, win, sd.nwin)
            P, mc = C.window_preds(col.gs, fit, segs[sc][sw], n)
            st = C.simulate_l2(P, mc, segs[city][win], n, fit, Int64(100), Int64(100))
            l1 = C.l1_window(P, segs[city][win], n)
            ok = col.P == P && col.mc == mc && col.l2.hist == st.hist && col.l2.alive_steps == st.alive_steps &&
                 col.l2.E_body == st.E_body && col.l2.issued == st.issued && col.l1.abs_sum == l1.abs_sum &&
                 col.l1.cnt == l1.cnt && col.l1.day_sum == l1.day_sum && col.l1.day_cnt == l1.day_cnt
            ok || (diff += 1)
            for t in 1:n
                col.l2.issued[t] || continue
                for v in 1:2, hi in 1:3
                    col.l2.Q[(v - 1) * 3 + hi, t] == P[C.tidx(v, hi), t] || (revisions += 1)
                end
            end
        end
    end
    return (diff=diff, revisions=revisions, columns=ncol)
end

"通訳の一方向隔離（遅延ビット差・静的違反・innerHTML・語句ガード・陽性対照）。"
function translator_isolation(sd::C.SplitData, fit::C.FitSet)
    sE = E.create_session(sd, fit; city=2, window=2, right="PERSISTENCE")
    sF = E.create_session(sd, fit; city=2, window=2, right="PERSISTENCE")
    hits = 0
    for _ in 1:25
        E.step_n!(sE, 30)
        tr = T.translate_snapshot(S.build_snapshot(sE))
        hits += tr.guard_tripped ? 1 : 0
        (tr.read_only && tr.phenomenal_claim == "not_certified" && occursin("ERA5 Reanalysis", tr.summary_ja)) || (hits += 1)
        E.step_n!(sF, 30)
    end
    dig = E.session_digest(sE) == E.session_digest(sF)
    tr_static = audit_translator_source(read(joinpath(HERE, "ubm_4_translator.jl"), String))
    ui_src = read(joinpath(HERE, "ui", "index.html"), String)
    n_inner = count("inner" * "HTML", ui_src)
    ui_issues = audit_ui_source(ui_src)
    pos1 = T.apply_phenomenal_guard("エージェントは暑さを感じている")[2]
    pos2 = T.apply_phenomenal_guard("the agent feels pain")[2]
    pos3 = !isempty(audit_translator_source("using Sockets; open(\"x\")"))
    ok = dig && isempty(tr_static) && isempty(ui_issues) && n_inner == 0 && hits == 0 && pos1 && pos2 && pos3
    msg = "digest diff=$(dig ? 0 : 1) static_violations=$(length(tr_static)) ui_issues=$(length(ui_issues)) innerHTML=$(n_inner) guard_hits=$(hits) (positive controls tripped: $(pos1 && pos2), audit self-test: $(pos3))"
    return ok, msg
end

"判定の組立て（層 1 と層 2 を分けて保存）。"
function dev_verdict(w1::Bool, l1::Bool, l2::Bool, w3::Bool, w4::Bool)
    (w1 && l1 && w3 && w4) || return "DEV_FAIL"
    return l2 ? "DEV_FULL_PASS" : "DEV_L1_ONLY_PASS"
end

# ---------------------------------------------------------------- U2
function unit_u2(lines, pred)
    sd, segs, fit = synth_fit()
    ok = true
    res = C.evaluate_all(sd, segs, fit, DEV_VALID_WINDOWS)
    ce = maximum(r.cons_err_max for v in values(res) for r in v)
    np = sum(r.neg_pool for v in values(res) for r in v)
    bv = sum(r.body_viol for v in values(res) for r in v)
    nwin = sum(length(v) for v in values(res))
    a = ce == 0 && np == 0 && bv == 0
    report!(lines, "  U2a conservation over $(nwin) synthetic group-windows × 9 grid cells × 744 steps: cons_err_max=$(ce) neg_pool=$(np) E_body_out_of_range=$(bv) → $(pass_str(a))")
    ok &= a
    st = C.L2State(C.WIN); st.E_env += 1; C.check_pools!(st)
    st2 = C.L2State(C.WIN); st2.E_waste = -5; st2.E_env += 5; C.check_pools!(st2)
    st3 = C.L2State(C.WIN); st3.E_body = C.TOTAL_E + 1; st3.E_env -= C.TOTAL_E + 1 - C.E_BODY0; C.check_pools!(st3)
    b = st.cons_err_max == 1 && st2.neg_pool == 1 && st3.body_viol == 1
    report!(lines, "  U2b negative controls (tampered pools): cons_err=$(st.cons_err_max) neg_detected=$(st2.neg_pool == 1) body_range_detected=$(st3.body_viol == 1) → $(pass_str(b))")
    ok &= b
    eqv = C.equilibrium_violations(1:10000)
    eqv_fit = C.equilibrium_violations([fit.e_med])
    off = count(em -> C.harvest_of(Int64(3), Int64(em), Int64(em), Int64(115), Int64(100)) - C.C_BASE != 0, 1:10000)
    c = eqv == 0 && eqv_fit == 0 && off == 10000
    report!(lines, "  U2c equilibrium identity center (100,100), k_t=3, e_t=e_med: violations over e_med∈1..10000 = $(eqv), at fitted e_med=$(fit.e_med): $(eqv_fit); off-center (115,100) negative control nonzero=$(off)/10000 → $(pass_str(c))")
    ok &= c
    # 記憶維持費の範囲（実窓と極端入力）
    rng(g) = (minimum(r.mc_min for r in res[g]), maximum(r.mc_max for r in res[g]))
    ri = rng("INTACT"); rk = rng("BEST_LAGK_LINEAR"); rl = rng("BEST_LAG1_LINEAR"); rm = rng("MEM_RESET")
    function extreme_mcost(vals)
        ms = C.MemState(); fr = nothing
        for k in 1:100
            fr = C.mem_step!(ms, C.RealSensorFrame(vals, C.FRAME_UNITS, C.FRAME_SCALES, fill(false, 5), 3600, ""))
        end
        return (C.model_mcost(:intact, fr), C.model_mcost(:lagk, fr), C.model_mcost(:lag1, fr), C.model_mcost(:memreset, fr))
    end
    hi = extreme_mcost(Int64[10_000, 10_000, 10_000, 20_000, 10_000])
    zr = extreme_mcost(Int64[200, 50, 0, 10130, 0])
    d = 0 <= ri[1] && ri[2] <= 7 && 0 <= rk[1] && rk[2] <= 30 && 0 <= rl[1] && rl[2] <= 2 && rm == (0, 0) &&
        hi == (7, 30, 2, 0) && zr == (0, 0, 0, 0)
    report!(lines, "  U2d mcost range windows: INTACT=$(ri) LAGK=$(rk) LAG1=$(rl) MEM_RESET=$(rm); extreme all-256 input (INTACT,LAGK,LAG1,MEM_RESET)=$(hi) zero input=$(zr) → $(pass_str(d))")
    ok &= d
    # 死亡後は発報・維持費・記憶費・収穫 0、廃熱還流のみ。層 1 は死と独立。
    harsh = C.FitSet("HARSH", fit.models, fit.scale, ones(Int64, C.NTGT), Int64(1), fit.n_train, 0)
    gs = C.GROUPS["INTACT"]
    P, mc = C.window_preds(gs, fit, segs[1][8], C.WIN)
    sth = C.simulate_l2(P, mc, segs[1][8], C.WIN, harsh, Int64(100), Int64(100))
    dt = sth.death_t
    e_ok = dt > 0
    if e_ok
        for t in dt+1:C.WIN+C.TAIL
            t <= C.WIN && sth.issued[t] && (e_ok = false)
            (sth.cost[t] == 0 && sth.harv[t] == 0 && sth.hist[2, t] == 0) || (e_ok = false)
            wprev = sth.hist[3, t-1]
            (sth.hist[3, t] == wprev - min(wprev, C.R_CYCLE) && sth.hist[1, t] == sth.hist[1, t-1] + min(wprev, C.R_CYCLE)) || (e_ok = false)
        end
    end
    l1h = C.l1_window(P, segs[1][8], C.WIN)
    l1_ok = all(l1h.cnt .== C.WIN) && l1h.abs_sum == res["INTACT"][2].l1.abs_sum
    e_ok &= l1_ok && sth.cons_err_max == 0 && sth.neg_pool == 0
    report!(lines, "  U2e post-death (harsh conversion: scale_int=1, e_med=1): died t=$(dt), afterwards issue/upkeep/memory/harvest=0 and only waste→env recycle(20); layer-1 count per (v,Δ)=$(C.WIN) and MAE identical to non-dying run=$(l1_ok) → $(pass_str(e_ok))")
    ok &= e_ok
    pf = pred["physics_fixed"]; sp = pred["splits"]; sd_ = pred["seeds"]
    g = pf["TOTAL_E"] == C.TOTAL_E && pf["E_BODY0"] == C.E_BODY0 && pf["R_CYCLE"] == C.R_CYCLE && pf["C_BASE"] == C.C_BASE &&
        pf["R_MAX_0"] == C.R_MAX_0 && Tuple(pf["SHIFTS"]) == C.SHIFTS && pf["CASC_SHIFT"] == C.CASC_SHIFT &&
        Tuple(pf["FIR_LAGS"]) == C.FIR_LAGS && pf["RIDGE_LAMBDA"] == C.RIDGE_LAMBDA && pf["Q_SHIFT"] == C.Q_SHIFT &&
        pf["Q_SCALE"] == C.Q_SCALE && pf["W_CLAMP"] == C.W_CLAMP && pf["U_ALIVE_MULT"] == C.U_ALIVE_MULT &&
        Tuple(pf["GRID_R_NUM"]) == C.GRID_R_NUM && Tuple(pf["GRID_S_NUM"]) == C.GRID_S_NUM &&
        sp["warmup_hours"] == C.WARMUP && sp["window_hours"] == C.WIN && sp["settlement_tail_hours"] == C.TAIL &&
        Tuple(sp["horizons_hours"]) == C.HORIZONS && sp["windows_per_city"] == C.NWIN &&
        sp["dev_expected_hours"] == C.SPLIT_HOURS["dev2023"] && sp["eval_expected_hours"] == C.SPLIT_HOURS["eval2024"] &&
        sd_["band_start"] <= C.DEV_SEED0 && C.DEMO_SEED == sd_["demo_scenario_id"] && C.EVAL_SEED0 <= sd_["band_end"] &&
        pred["meta"]["cache_root"] == C.DEFAULT_CACHE_ROOT && pred["meta"]["phenomenal_claim"] == C.PHENOMENAL_CLAIM &&
        pred["cities"]["order"] == C.CITY_KEYS
    report!(lines, "  U2f predictions.toml constants == core constants: $(pass_str(g))")
    ok &= g
    return ok
end

# ---------------------------------------------------------------- U3
"系列の大域添字 i0 以降を極端値へ書き換えた分割（漏れ試験用）。"
function alter_split_from(sd::C.SplitData, i0::Int)::C.SplitData
    cities = C.CitySeries[]
    for c in sd.cities
        f(v, a, b) = [i >= i0 ? (isodd(i) ? a : b) : v[i] for i in eachindex(v)]
        push!(cities, C.CitySeries(c.key, c.start_utc, f(c.T, 600, -600), f(c.RH, 0, 100), f(c.Prec, 500, 500),
                                   f(c.Pres, 8000, 11000), f(c.Rad, 1400, 0), copy(c.wcode)))
    end
    return C.SplitData(sd.split, sd.data_kind, cities, sd.nwin, sd.n_main, sd.seed0, sd.meta, sd.cache_sha)
end
fit_equal(a::C.FitSet, b::C.FitSet) = a.scale == b.scale && a.scale_int == b.scale_int && a.e_med == b.e_med &&
    a.n_train == b.n_train && all(a.models[m].W == b.models[m].W && a.models[m].mu == b.models[m].mu &&
                                  a.models[m].sigma == b.models[m].sigma for m in C.RIDGE_MODELS)

function unit_u3(lines)
    sd, segs, fit = synth_fit()
    ok = true
    # a. 未来改変遮断（採点側 target_seg と YOKED 供与側 obs_seg の双方、t_split ∈ {120, 360, 600}）
    diffs = Dict{String,Int}()
    for g in vcat(C.GROUP_ORDER, ["ORACLE_PEEK"]), c in 1:C.NCITY, w in (7, 10)
        diffs[g] = get(diffs, g, 0) + C.future_prefix_diffs(C.GROUPS[g], fit, segs, c, w, sd.n_main, sd.nwin)
    end
    nd = sum(diffs[g] for g in C.GROUP_ORDER)
    a = nd == 0 && diffs["ORACLE_PEEK"] > 0
    report!(lines, "  U3a future alteration (target_seg & yoked obs_seg, t_split ∈ 120/360/600, $(length(C.GROUP_ORDER)) groups × 6 windows): prefix diffs=$(nd), ORACLE_PEEK negative control diffs=$(diffs["ORACLE_PEEK"]) → $(pass_str(a))")
    ok &= a
    # b. 窓 6 末尾 24h 満期リーク除外（窓 7 以降を極端値へ改変しても訓練の全量がビット不変）
    cut = C.main_start_index(7)
    sd2 = alter_split_from(sd, cut)
    segs2, _ = C.segs_of(sd2)
    fit2 = C.fit_all(sd2, segs2, 1:6; cutoff=cut, label="UNIT_SYNTHETIC_FIT")
    same = fit_equal(fit, fit2)
    nl1 = C.fit_all(sd, segs, 1:6; label="NOLEAKGUARD")
    nl2 = C.fit_all(sd2, segs2, 1:6; label="NOLEAKGUARD")
    leak_detected = !fit_equal(nl1, nl2)
    b = same && leak_detected && fit.n_train == [3 * 6 * C.WIN - 3 * Δ for Δ in C.HORIZONS]
    report!(lines, "  U3b 24h maturity leak exclusion (window 7+ altered to extremes): W/μ/σ/scale_train/e_med_pers bit-identical=$(same), n_train=$(fit.n_train); negative control without exclusion changed=$(leak_detected) → $(pass_str(b))")
    ok &= b
    # c. 分母 0・昼間空集合は NA かつ関門 FAIL
    res = C.evaluate_all(sd, segs, fit, 7:8; groups=["INTACT", "PERSISTENCE"])
    zero_l1(r; day=false) = C.WinRes(r.city, r.window, day ? C.L1Acc(r.l1.abs_sum, r.l1.cnt, r.l1.day_sum, zeros(Int64, 3)) :
                                     C.L1Acc(zeros(Int64, C.NTGT), r.l1.cnt, zeros(Int64, 3), r.l1.day_cnt),
                                     day ? r.smae : 0.0, r.U, r.alive, r.ebody, r.death_t, r.cons_err_max, r.neg_pool,
                                     r.body_viol, r.mc_min, r.mc_max, r.digest)
    kw = (city_min=0, all_min=0, comb_max=10.0, t_max=10.0, rad_max=10.0, day_max=10.0)
    base = C.compare_l1(res["INTACT"], res["PERSISTENCE"]; kw...)
    z = C.compare_l1(res["INTACT"], [zero_l1(r) for r in res["PERSISTENCE"]]; kw...)
    dz = C.compare_l1(res["INTACT"], [zero_l1(r; day=true) for r in res["PERSISTENCE"]]; kw...)
    zs = C.s_mae(C.L1Acc(), fit.scale)
    cc = base.pass && !base.na && z.na && !z.pass && dz.na && !dz.pass && isnan(dz.rD) && isnan(zs)
    report!(lines, "  U3c NA guards: zero denominator → na=$(z.na) pass=$(z.pass); empty daytime → na=$(dz.na) rD=$(fmt(dz.rD)) pass=$(dz.pass); empty S_MAE=$(fmt(zs)); baseline na=$(base.na) → $(pass_str(cc))")
    ok &= cc
    # d. YOKED の対合
    s1 = [C.obs_source(:city1, c, 1, 12)[1] for c in 1:3]; s2 = [C.obs_source(:city2, c, 1, 12)[1] for c in 1:3]
    selfp = count(c -> s1[c] == c, 1:3) + count(c -> s2[c] == c, 1:3)
    perm_ok = sort(s1) == [1, 2, 3] && sort(s2) == [1, 2, 3] && s1 == [2, 3, 1] && s2 == [3, 1, 2] && all(s2[s1[c]] == c for c in 1:3)
    da = [C.obs_source(:date_adj, 1, w, 12)[2] for w in 1:12]
    inv = all(da[da[w]] == w && da[w] != w && abs(da[w] - w) == 1 for w in 1:12)
    d = selfp == 0 && perm_ok && inv
    report!(lines, "  U3d YOKED_CITY_SHIFT1=$(s1) SHIFT2=$(s2) self-pairs=$(selfp) inverse=$(perm_ok); YOKED_DATE_ADJ ±1 involution=$(inv) → $(pass_str(d))")
    ok &= d
    return ok
end

# ---------------------------------------------------------------- U4
function unit_u4(lines, pred)
    sd, segs, fit = synth_fit()
    ok = true
    t0 = time()
    f2 = C.fit_all(sd, segs, 1:6; cutoff=C.main_start_index(7), label="UNIT_SYNTHETIC_FIT")
    tfit = time() - t0
    a = fit_equal(fit, f2)
    report!(lines, "  U4a closed-form ridge determinism (2 fits bit-equal, 8 models × 12 targets): $(pass_str(a)) ($(round(tfit; digits=2))s) sat_count=$(fit.sat_total) e_med_pers=$(fit.e_med) scale_train_int=$(fit.scale_int[1:6])")
    ok &= a
    # 切片非罰則: λ を巨大にすると傾きは 0、切片は y の平均を保つ
    n = 500
    X = Matrix{Float64}(undef, n, 3)
    for i in 1:n
        X[i, 1] = Float64((i * 37) % 101 - 50); X[i, 2] = Float64((i * 11) % 23); X[i, 3] = 256.0
    end
    y = [5000.0 + 3.0 * X[i, 1] for i in 1:n]
    Wq, _, _, sat, _ = C.ridge_fit(X, y; λ=1e15)
    ybar = sum(y) / n
    pred0 = fld(Wq[3] * 256, C.Q_SCALE)
    b = Wq[1] == 0 && Wq[2] == 0 && abs(pred0 - ybar) <= 1 && sat == 0
    Wq2, _, _, _, w2 = C.ridge_fit(X, y; λ=0.0)
    b &= abs(w2[1] - 3.0) < 1e-6 && Wq2[1] == 3072
    report!(lines, "  U4b intercept unpenalized: λ=1e15 → slopes=$(Wq[1:2]) intercept pred=$(pred0) (mean y=$(ybar)); λ=0 recovers slope 3.0 → W_q=$(Wq2[1]) → $(pass_str(b))")
    ok &= b
    Xs = copy(X); ys = [5000.0 * X[i, 1] for i in 1:n]
    Wq3, _, _, sat3, _ = C.ridge_fit(Xs, ys; λ=0.0)
    c = sat3 >= 1 && Wq3[1] == C.W_CLAMP
    report!(lines, "  U4c W_q saturation count: y=5000·x → sat=$(sat3) W_q[1]=$(Wq3[1]) (clamp ±$(C.W_CLAMP)) → $(pass_str(c))")
    ok &= c
    r = C.eval_window(C.GROUPS["INTACT"], fit, segs[2][9], segs[2][9], 2, 9, C.WIN)
    rmax = [C.r_max_g(Int64(x)) for x in C.GRID_R_NUM]
    d = size(r.U) == (3, 3) && all(r.U .> 0) && rmax == [34, 40, 46] && length(unique(r.ebody)) > 1
    report!(lines, "  U4d 3×3 conversion grid: 9 cells evaluated, R_max_g=$(rmax), E_body grid=$(vec(r.ebody)) → $(pass_str(d))")
    ok &= d
    cases = [((true, true, true, true, true), "DEV_FULL_PASS"), ((true, true, false, true, true), "DEV_L1_ONLY_PASS"),
             ((true, false, true, true, true), "DEV_FAIL"), ((false, true, true, true, true), "DEV_FAIL"),
             ((true, true, true, false, true), "DEV_FAIL"), ((true, true, true, true, false), "DEV_FAIL")]
    e = all(dev_verdict(x...) == v for (x, v) in cases)
    report!(lines, "  U4e layer-1 / layer-2 separated verdicts (L1 PASS + L2 FAIL → DEV_L1_ONLY_PASS; L2 never rescues L1): $(pass_str(e))")
    ok &= e
    na = "NA (undetermined; cascade hypothesis NOT accepted)"
    gcases = [(0.0, 1.0), (1.0, 0.0), (NaN, 1.0), (1.0, NaN), (Inf, 1.0), (-1.0, 1.0)]
    g = all(cascade_verdict(cascade_gain(a, b), 0.01) == na for (a, b) in gcases) &&
        cascade_verdict(cascade_gain(1.0, 1.005), 0.01) == "cascaded-EMA phase hypothesis REJECTED" &&
        cascade_verdict(cascade_gain(1.0, 1.02), 0.01) == "cascade gain >= 1%"
    gn = grid_note(9, 0) == "all cells pass" && startswith(grid_note(7, 0), "cells with insufficient wins") &&
         startswith(grid_note(7, 2), "sign flips inside grid")
    report!(lines, "  U4g NO_CASCADE gain guard (sI/sC = 0, NaN, Inf, <0 → NA; finite cases unchanged) and grid gate-vs-sign separation: guard=$(pass_str(g)) grid=$(pass_str(gn))")
    ok &= g && gn
    t0 = time()
    dv = run_dev_pipeline(sd, pred; lines=String[], quiet=true, w4_fn=nothing)
    f = dv.completed && dv.prediag_pass
    report!(lines, "  U4f dev pipeline smoke on synthetic (no write, W4 skipped): completed=$(dv.completed) prediag=$(pass_str(dv.prediag_pass)) W1=$(pass_str(dv.w1)) W2-L1=$(pass_str(dv.l1)) W2-L2=$(pass_str(dv.l2)) W3=$(pass_str(dv.w3)) verdict=$(dv.verdict) (informational only) ($(round(time() - t0; digits=1))s) → $(pass_str(f))")
    ok &= f
    return ok
end

# ---------------------------------------------------------------- U5（エンジン・先読み 0・通訳）
function unit_u5(lines)
    sd, segs, fit = synth_fit()
    ok = true
    cases = [(1, 1, "PERSISTENCE"), (2, 5, "DIURNAL_PERSIST"), (3, 7, "BEST_LAG1_LINEAR"), (1, 12, "BEST_LAGK_LINEAR"),
             (2, 3, "YOKED_PAST"), (3, 2, "MEM_RESET")]
    r = engine_batch_diff(sd, fit, cases)
    a = r.diff == 0 && r.revisions == 0
    report!(lines, "  U5① engine sequential vs batch core ($(r.columns) columns × 744 steps): diff=$(r.diff) post-issue revisions=$(r.revisions) → $(pass_str(a))")
    ok &= a
    rej(f) = try; f(); false; catch ex; ex isa ArgumentError; end
    b1 = rej(() -> E.create_session(sd, fit; city=1, window=3, right="YOKED_DATE_ADJ"))
    b2 = rej(() -> E.create_session(sd, fit; city=1, window=1, right="YOKED_PAST"))
    b3 = rej(() -> E.create_session(sd, fit; city=1, window=1, right="ORACLE_PEEK"))
    b = b1 && b2 && b3
    report!(lines, "  U5② lookahead-0: YOKED_DATE_ADJ rejected in sequential mode=$(b1), YOKED_PAST at window 1 rejected=$(b2), ORACLE_PEEK rejected=$(b3) → $(pass_str(b))")
    ok &= b
    okt, msg = translator_isolation(sd, fit)
    report!(lines, "  U5③ translator: $(msg) → $(pass_str(okt))")
    ok &= okt
    d1cases = ((-1, "-0.1"), (-15, "-1.5"), (0, "0.0"), (253, "25.3"))
    okd = all(T._d1(v) == e for (v, e) in d1cases)
    report!(lines, "  U5④ _d1 sign: $(join(["$(v)→$(T._d1(v))" for (v, _) in d1cases], " ")) → $(pass_str(okd))")
    ok &= okd
    # U5⑤ t == 0 の表示は本走第 1 歩（k = WARMUP + 1）の気象に依存しない（改変しても 1 ビット不変）
    s0 = E.create_session(sd, fit; city=1, window=3, right="PERSISTENCE")
    j0 = E.state_json(s0)
    k1 = C.WARMUP + 1
    for (fv, x) in ((s0.tgt.T, 9999), (s0.tgt.RH, 100), (s0.tgt.Prec, 9999), (s0.tgt.Pres, 99999), (s0.tgt.Rad, 9999))
        fv[k1] = x
    end
    j1 = E.state_json(s0)
    s0.t = 1                                   # 正の対照: t == 1 では改変が表示に出る
    pos = E.state_json(s0) != j1 && occursin("\"T_d1\":9999", E.state_json(s0))
    s0.t = 0
    okz = j0 == j1 && pos
    report!(lines, "  U5⑤ t=0 shows warmup-end weather only: state_json unchanged after extreme edit at k=WARMUP+1=$(j0 == j1), positive control (t=1 shows edit)=$(pos) → $(pass_str(okz))")
    ok &= okz
    return ok
end

# ---------------------------------------------------------------- U1
function unit_u1(tmp::String, lines)
    py = joinpath(HERE, "fetch_weather.py")
    out = try
        read(`python3 -I $py --self-test --mock-cache-out $tmp`, String)
    catch ex
        report!(lines, "  U1 python self-test raised: $(typeof(ex))")
        return false
    end
    py_ok = occursin("SELF_TEST_PASS", out)
    report!(lines, "  U1a fetch_weather.py --self-test: $(pass_str(py_ok))  [$(strip(split(out, '\n')[1]))]")
    # Julia 側の読込（UTC 連続・欠測 0・再量子化ビット一致・帰属）
    ok_load = false; win_msg = ""
    try
        sd = C.load_split(tmp, "dev2023"; allow_mock=true)
        lv = C.load_split(tmp, "live"; allow_mock=true)
        ev = C.load_split(tmp, "eval2024"; allow_mock=true, dev_sd=sd)
        fmtu(dt) = Dates.format(dt, "yyyy-mm-ddTHH:MM")
        dsegs, doob = C.segs_of(sd); esegs, eoob = C.segs_of(ev)
        d12 = dsegs[1][12]; e1 = esegs[1][1]; e12 = esegs[1][12]
        tail_start(sg) = sg.start_utc + C.Hour(C.WARMUP + C.WIN)
        last_utc(sg) = sg.start_utc + C.Hour(length(sg) - 1)
        main1(sg) = sg.start_utc + C.Hour(C.WARMUP)
        join_ok = e1.T[1:C.WARMUP] == sd.cities[1].T[end-C.WARMUP+1:end] && e1.T[C.WARMUP+1] == ev.cities[1].T[C.WARMUP+1]
        ok_load = sd.data_kind == "MOCK" && length(sd.cities[1]) == 8832 && length(ev.cities[1]) == 8784 + C.WARMUP &&
                  lv.n_main == 744 - C.WARMUP - C.TAIL && doob == 0 && eoob == 0 && join_ok &&
                  fmtu(main1(dsegs[1][1])) == "2023-01-01T00:00" && fmtu(main1(e1)) == "2024-01-01T00:00" &&
                  fmtu(e1.start_utc) == "2023-12-29T00:00" &&
                  fmtu(tail_start(d12)) == "2023-12-27T00:00" && fmtu(last_utc(d12)) == "2023-12-27T23:00" &&
                  fmtu(tail_start(e12)) == "2024-12-26T00:00" && fmtu(last_utc(e12)) == "2024-12-26T23:00" &&
                  C.data_type_label(lv) == "Live Operational Model" && C.data_type_label(sd) == "ERA5 Reanalysis"
        win_msg = "dev W12 tail $(fmtu(tail_start(d12)))..$(fmtu(last_utc(d12))), eval W1 warmup from $(fmtu(e1.start_utc)) (dev tail joined=$(join_ok)), eval W12 tail $(fmtu(tail_start(e12)))..$(fmtu(last_utc(e12))), oob dev=$(doob) eval=$(eoob)"
    catch ex
        report!(lines, "  U1b loader error: $(sprint(showerror, ex))")
    end
    report!(lines, "  U1b Julia loader (mock 8832h dev + 8784h eval + 744h live, UTC-contiguous, requantize bit-match with Python, attribution): $(pass_str(ok_load)) [$(win_msg)]")
    # 陰性対照：mock 拒否・量子化改ざん・側印改ざん・原バイト改ざん
    neg = Dict{String,Bool}()
    neg["mock_refused"] = try
        C.load_split(tmp, "dev2023"; allow_mock=false); false
    catch ex
        ex isa C.CacheError
    end
    function tampered(f)
        d2 = mktempdir()
        src = joinpath(tmp, "dev2023")
        dst = joinpath(d2, "dev2023"); mkpath(dst)
        for fn in readdir(src)
            cp(joinpath(src, fn), joinpath(dst, fn))
        end
        f(dst)
        try
            C.load_split(d2, "dev2023"; allow_mock=true); return false
        catch ex
            return ex isa C.CacheError
        end
    end
    neg["quantized_tamper"] = tampered(dst -> begin
        p = joinpath(dst, "tokyo.json")
        s = read(p, String)
        m = match(r"\"T_d1\":\[(-?\d+)", s)
        s2 = replace(s, m.match => "\"T_d1\":[" * string(parse(Int, m.captures[1]) + 1); count=1)
        write(p, s2); write(p * ".sha256", bytes2hex(sha256(s2)) * "\n")
    end)
    neg["sidecar_tamper"] = tampered(dst -> write(joinpath(dst, "miami_beach.json.sha256"), repeat("0", 64) * "\n"))
    neg["raw_tamper"] = tampered(dst -> begin
        p = joinpath(dst, "reykjavik.raw.json")
        b = read(p); b[end-2] = b[end-2] == UInt8('1') ? UInt8('2') : UInt8('1'); write(p, b)
    end)
    neg["eval_without_dev_tail"] = try
        C.load_split(tmp, "eval2024"; allow_mock=true); false
    catch
        true
    end
    for (k, v) in sort(collect(neg))
        report!(lines, "  U1c negative control $(k): $(v ? "DETECTED" : "MISSED")")
    end
    return py_ok && ok_load && all(values(neg))
end

# ---------------------------------------------------------------- HTTP E2E（正常ルート＋拒否 7 系＋409＋未解禁 eval2024 拒否）
function run_http_e2e(; cache_root::String, allow_mock::Bool, archive_split::String, live_ok::Bool,
                      unlock_path::String=joinpath(mktempdir(), "no_eval_started.stamp"), fit=nothing)
    h = S.start_server(; port=0, cache_root=cache_root, allow_mock=allow_mock, initial_split="synthetic",
                       weights_path=joinpath(mktempdir(), "none.json"), eval_unlock_path=unlock_path,
                       fit=fit === nothing ? synth_fit()[3] : fit)
    port = h.port; tok = h.token; orig = "http://127.0.0.1:$(port)"
    hdr = ["Content-Type" => "application/json", "X-UBM4-Token" => tok, "Origin" => orig]
    dg() = lock(h.lock) do; E.session_digest(h.sess); end
    try
        r = raw_http_req(port, "GET", "/")
        (r.status == 200 && occursin(tok, r.body) && !haskey(r.headers, "access-control-allow-origin")) || return false, "GET / failed"
        r = raw_http_req(port, "GET", "/api/health")
        jh = C.parse_json(r.body)
        (r.status == 200 && jh["phenomenal_claim"] == "not_certified" && jh["bind_host"] == "127.0.0.1" &&
         jh["external_network"] == "off" && jh["license"] == C.LICENSE && jh["attribution"] == C.ATTRIBUTION &&
         jh["archive_data_type"] == "ERA5 Reanalysis" && jh["live_data_type"] == "Live Operational Model") ||
            return false, "health failed"
        r = raw_http_req(port, "GET", "/api/state")
        r.status == 200 || return false, "state failed"
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr,
                         body="{\"split\":\"$(archive_split)\",\"city\":\"miami_beach\",\"window\":2,\"right\":\"BEST_LAG1_LINEAR\"}")
        r.status == 200 || return false, "reset $(archive_split) status=$(r.status) $(r.body)"
        js = C.parse_json(r.body)
        (js["split"] == archive_split && js["window"] == 2 && js["phenomenal_claim"] == "not_certified") || return false, "reset content mismatch"
        r = raw_http_req(port, "POST", "/api/step"; headers=hdr, body="{\"steps\":30}")
        js = C.parse_json(r.body)
        (r.status == 200 && js["t"] == 30 && js["cons_err_max"] == 0 && length(js["columns"]) == 3 &&
         js["columns"][1]["mae_matured"]["T_degC"][3] !== nothing) || return false, "step failed"
        d0 = dg()
        r = raw_http_req(port, "POST", "/api/translate"; headers=hdr, body="{}")
        jt = C.parse_json(r.body)
        (r.status == 200 && jt["read_only"] == true && jt["phenomenal_claim"] == "not_certified" && jt["guard_tripped"] == false) ||
            return false, "translate failed"
        dg() == d0 || return false, "translate mutated session"
        # 進行中（0 < t < t_max）のディスク再読込は 409 で拒否され状態不変
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"$(archive_split)\",\"reload_cache\":true}")
        (r.status == 409 && occursin("reload_forbidden_while_running", r.body) && dg() == d0) ||
            return false, "running reload not rejected ($(r.status))"
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"$(archive_split)\",\"reload_cache\":1}")
        (r.status == 400 && dg() == d0) || return false, "non-bool reload_cache not rejected"
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"bogus\"}")
        (r.status == 400 && dg() == d0) || return false, "bad reset not rejected"
        # 先読み 0: YOKED_DATE_ADJ は逐次・ライブで 400
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"$(archive_split)\",\"right\":\"YOKED_DATE_ADJ\"}")
        (r.status == 400 && occursin("post-hoc", r.body) && dg() == d0) || return false, "YOKED_DATE_ADJ not rejected ($(r.status))"
        if live_ok
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"live\",\"city\":\"tokyo\",\"right\":\"YOKED_DATE_ADJ\"}")
            (r.status == 400 && dg() == d0) || return false, "live DATE_ADJ not rejected ($(r.status))"
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"live\",\"city\":\"tokyo\",\"right\":\"PERSISTENCE\"}")
            (r.status == 409 && occursin("reload_forbidden_while_running", r.body) && dg() == d0) ||
                return false, "unloaded split load while running not rejected ($(r.status))"
        end
        # 拒否 7 系（すべて状態不変）
        rej = [
            ("NEG_HOST", raw_http_req(port, "GET", "/api/state"; host="evil.example:$(port)"), 403),
            ("NEG_ORIGIN", raw_http_req(port, "POST", "/api/step"; headers=["Content-Type" => "application/json", "X-UBM4-Token" => tok, "Origin" => "http://evil.example"], body="{\"steps\":1}"), 403),
            ("NEG_MISSING_ORIGIN", raw_http_req(port, "POST", "/api/step"; headers=["Content-Type" => "application/json", "X-UBM4-Token" => tok], body="{\"steps\":1}"), 403),
            ("NEG_TOKEN", raw_http_req(port, "POST", "/api/step"; headers=["Content-Type" => "application/json", "X-UBM4-Token" => "wrong", "Origin" => orig], body="{\"steps\":1}"), 403),
            ("NEG_CT", raw_http_req(port, "POST", "/api/step"; headers=["Content-Type" => "text/plain", "X-UBM4-Token" => tok, "Origin" => orig], body="{\"steps\":1}"), 415),
            ("NEG_BODY_CAP", raw_http_req(port, "POST", "/api/step"; headers=hdr, body="{\"pad\":\"" * repeat("a", S.MAX_BODY_BYTES + 64) * "\"}"), 413),
            ("NEG_404", raw_http_req(port, "GET", "/../ubm_4_predictions.toml"), 404),
        ]
        for (nm, rr, code) in rej
            rr.status == code || return false, "$nm expected $code got $(rr.status)"
        end
        dg() == d0 || return false, "rejections mutated session"
        # 終端到達後の前進は 409
        lock(h.lock) do
            E.step_n!(h.sess, h.sess.t_max)
        end
        d1 = dg()
        r2 = raw_http_req(port, "POST", "/api/step"; headers=hdr, body="{\"steps\":1}")
        (r2.status == 409 && dg() == d1) || return false, "409 at t_max failed ($(r2.status))"
        # 終端（t == t_max）と停止（t == 0）ではディスク再読込を受理
        for phase in ("t_max", "t0")
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr,
                             body="{\"split\":\"$(archive_split)\",\"window\":2,\"reload_cache\":true}")
            js = r.status == 200 ? C.parse_json(r.body) : nothing
            (r.status == 200 && js["t"] == 0 && js["split"] == archive_split) || return false, "reload at $(phase) not accepted ($(r.status))"
        end
        # 未解禁 eval2024 の参照拒否（t == 0 でも 403、状態不変）
        lockmsg = "eval2024 unlocked (eval started)"
        if !isfile(unlock_path)
            d2 = dg()
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"eval2024\",\"city\":\"tokyo\"}")
            (r.status == 403 && occursin("eval2024_locked", r.body) && dg() == d2) || return false, "locked eval2024 not rejected ($(r.status))"
            lockmsg = "locked eval2024 → 403"
        end
        if live_ok
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"live\",\"city\":\"tokyo\",\"right\":\"PERSISTENCE\"}")
            js = C.parse_json(r.body)
            (r.status == 200 && js["split"] == "live" && js["data_type"] == "Live Operational Model" &&
             js["t_max"] == C.SPLIT_HOURS["live"] - C.WARMUP) || return false, "live reset failed"
        end
        return true, "normal 6 routes OK, 7 rejections + bad resets + YOKED_DATE_ADJ 400 state-invariant, running reload 409 / t_max·t0 reload 200, $(lockmsg)"
    finally
        S.stop_server!(h)
    end
end

# ---------------------------------------------------------------- U6
function unit_u6(lines, mock_root::String)
    ok = true
    lic = check_license_isolation()
    report!(lines, "  U6a license isolation (git ls-files + experiments/ubm_* 64KB streaming scan): violations=$(length(lic.all)) $(isempty(lic.all) ? "" : string(lic.all[1:min(end, 5)]))")
    ok &= isempty(lic.all)
    # 陰性対照
    td = mktempdir()
    ub = joinpath(td, "experiments", "ubm_x"); mkpath(ub)
    big = joinpath(ub, "big.log")
    sig = RAW_SIGNATURES[1]
    open(big, "w") do io
        write(io, repeat("x", 65536 - 5)); write(io, sig); write(io, repeat("y", 70000))
    end
    write(joinpath(ub, "w.npy"), "x")
    write(joinpath(ub, "cache.json"), "{" * RAW_SIGNATURES[2] * ":0}")
    unread = joinpath(ub, "locked.txt"); write(unread, "z"); chmod(unread, 0o000)
    trm = joinpath(td, "experiments", "trm-data"); mkpath(trm)
    write(joinpath(trm, "ok.npy"), "x"); write(joinpath(trm, "bad.npz"), "x")
    hits = scan_tree(joinpath(td, "experiments"); rel_prefix="experiments/")
    chmod(unread, 0o644)
    has(p) = any(h -> occursin(p, h), hits)
    neg = Dict("boundary_straddle_64KB" => has("raw_weather_json:experiments/ubm_x/big.log"),
               "npy_in_ubm" => has("ext:experiments/ubm_x/w.npy"),
               "raw_json_in_ubm" => has("raw_weather_json:experiments/ubm_x/cache.json"),
               "read_error" => has("read_error:experiments/ubm_x/locked.txt"),
               "trm_npy_excluded_only" => !has("trm-data/ok.npy") && has("ext:experiments/trm-data/bad.npz"))
    for (k, v) in sort(collect(neg))
        report!(lines, "  U6b scanner negative control $(k): $(v ? "DETECTED/OK" : "MISSED")")
    end
    ok &= all(values(neg))
    sa = static_audit_all()
    neg_audit = !isempty(audit_net_source("ubm_4_core.jl", "x = " * TOK_DL * "." * TOK_DL2 * "\"u\")")) &&
                !isempty(audit_net_source("run_ubm_4.jl", "s = Sockets." * TOK_CONNECT * "ip\"8.8.8.8\", 53)")) &&
                !isempty(audit_ui_source("<script " * "src=\"https://cdn.example/x.js\"></script>"))
    report!(lines, "  U6c static audit (external send code / translator isolation / UI / fetch URLs / translate handler): violations=$(sa.total) $(sa.total == 0 ? "" : string(vcat(sa.net, sa.translator, sa.ui, sa.fetch, sa.handler))) negative control=$(neg_audit ? "DETECTED" : "MISSED")")
    ok &= sa.total == 0 && neg_audit
    t0 = time()
    e2e_ok, e2e_msg = try
        run_http_e2e(; cache_root=mock_root, allow_mock=true, archive_split="dev2023", live_ok=true)
    catch ex
        false, "exception $(sprint(showerror, ex))"
    end
    report!(lines, "  U6d HTTP E2E (127.0.0.1, mock cache): $(pass_str(e2e_ok)) $(e2e_msg) ($(round(time() - t0; digits=1))s)")
    ok &= e2e_ok
    # 凍結ファイル行照合（一時ルート）
    fr = mktempdir()
    rels = ["a/x.txt", "b/y.jl", "c.toml"]
    for (i, r) in enumerate(rels)
        mkpath(dirname(joinpath(fr, r))); write(joinpath(fr, r), "content $i")
    end
    good = join(["$(sha_file(joinpath(fr, r)))  $r" for r in rels], "\n") * "\n"
    function fz(txt)
        p = joinpath(fr, "freeze.txt"); write(p, txt)
        return verify_freeze_file(p, rels; root=fr)[1]
    end
    lines3 = split(good[1:end-1], "\n")
    cases = Dict(
        "canonical_accepted" => fz(good),
        "extra_blank_line_rejected" => !fz(good * "\n"),
        "blank_line_inside_rejected" => !fz(lines3[1] * "\n\n" * join(lines3[2:end], "\n") * "\n"),
        "missing_line_rejected" => !fz(join(lines3[1:2], "\n") * "\n"),
        "duplicate_rejected" => !fz(join([lines3[1], lines3[1], lines3[3]], "\n") * "\n"),
        "sha_mismatch_rejected" => !fz(replace(good, lines3[2][1:8] => "00000000"; count=1)),
        "no_trailing_newline_rejected" => !fz(good[1:end-1]),
    )
    # 厳密 9 / 10 行（dev / eval の対象数そのもの）
    r10 = ["f$(i).txt" for i in 1:10]
    for (i, r) in enumerate(r10); write(joinpath(fr, r), "c$i"); end
    body(rs) = join(["$(sha_file(joinpath(fr, r)))  $r" for r in rs], "\n") * "\n"
    fz2(txt, rs) = (p = joinpath(fr, "fz2.txt"); write(p, txt); verify_freeze_file(p, rs; root=fr)[1])
    cases["strict_9_accepted"] = fz2(body(r10[1:9]), r10[1:9])
    cases["strict_10_accepted"] = fz2(body(r10), r10)
    cases["10_lines_for_9_rejected"] = !fz2(body(r10), r10[1:9])
    cases["9_lines_for_10_rejected"] = !fz2(body(r10[1:9]), r10)
    cases["target_lists_9_10"] = length(FREEZE_DEV_RELS) == 9 && length(FREEZE_EVAL_RELS) == 10 &&
        FREEZE_EVAL_RELS[1:9] == FREEZE_DEV_RELS && FREEZE_EVAL_RELS[10] == WEIGHTS_REL && length(unique(FREEZE_EVAL_RELS)) == 10
    for (k, v) in sort(collect(cases))
        report!(lines, "  U6e freeze-line check $(k): $(pass_str(v))")
    end
    ok &= all(values(cases))
    # U6f started.stamp の排他作成（1 回目成功・2 回目拒否・内容不変）
    sp = joinpath(fr, "started.stamp")
    first_ok = try; create_exclusive(sp, "first\n"); true; catch; false; end
    second_rej = try; create_exclusive(sp, "second\n"); false; catch; true; end
    okf = first_ok && second_rej && read(sp, String) == "first\n"
    report!(lines, "  U6f started.stamp O_EXCL: first=$(first_ok) second_rejected=$(second_rej) content_unchanged=$(read(sp, String) == "first\n") → $(pass_str(okf))")
    ok &= okf
    # U6g dev_cache_sha256 照合（一致は受理、不一致・欠落は拒否）
    wp = joinpath(fr, "w.json")
    write(wp, "{\"dev_cache_sha256\":\"$(repeat("a", 64))\"}")
    g1 = check_dev_cache_sha(wp, repeat("a", 64))[1]
    g2 = !check_dev_cache_sha(wp, repeat("b", 64))[1]
    write(wp, "{\"other\":1}")
    g3 = !check_dev_cache_sha(wp, repeat("a", 64))[1]
    okg = g1 && g2 && g3
    report!(lines, "  U6g dev_cache_sha256 check: match_accepted=$(g1) mismatch_rejected=$(g2) missing_rejected=$(g3) → $(pass_str(okg))")
    ok &= okg
    return ok
end

# ---------------------------------------------------------------- dev / eval の共通手順
"PRE_DIAG（比較を出さない事前確認）: 分母 > 0・昼間件数 > 0・S_MAE 有限・均衡恒等・飽和回数。"
function prediag_checks(res, fit::C.FitSet)
    groups = vcat(["INTACT"], C.PRIMARY_CONTROLS)
    den_bad = 0; day_bad = 0; smae_bad = 0
    for g in groups
        rs = res[g]
        for v in 1:2, hi in 1:3
            m = mean(C.mae(r.l1, C.tidx(v, hi)) for r in rs)
            (isfinite(m) && m > 0) || (den_bad += 1)
        end
        for hi in 1:3
            sum(r.l1.day_cnt[hi] for r in rs) > 0 || (day_bad += 1)
        end
        smae_bad += count(r -> !isfinite(r.smae), rs)
    end
    scale_bad = count(j -> !(fit.scale[j] > 0), [C.tidx(v, hi) for v in 1:2 for hi in 1:3])
    eqv = C.equilibrium_violations(vcat(collect(1:10000), [fit.e_med]))
    eb_ok = all(0 <= r.ebody[i] <= C.TOTAL_E for v in values(res) for r in v for i in 1:9)
    pass = den_bad == 0 && day_bad == 0 && smae_bad == 0 && scale_bad == 0 && eqv == 0 && eb_ok
    return (den_bad=den_bad, day_bad=day_bad, smae_bad=smae_bad, scale_bad=scale_bad, eqv=eqv, eb_ok=eb_ok,
            sat=fit.sat_total, pass=pass)
end

"NO_CASCADE の改善率（S_MAE 比 - 1）。分子・分母が非有限または <= 0 なら NaN（未決）。"
cascade_gain(sI::Real, sC::Real) = (!isfinite(sI) || !isfinite(sC) || sI <= 0 || sC <= 0) ? NaN : sC / sI - 1
cascade_verdict(g::Real, thr::Real) = !isfinite(g) ? "NA (undetermined; cascade hypothesis NOT accepted)" :
    g < thr ? "cascaded-EMA phase hypothesis REJECTED" : "cascade gain >= 1%"
"3×3 格子の表記。ゲート未達（勝数不足）と中央値の符号反転（<= 0）を分けて書く。"
grid_note(ok::Int, nonpos::Int) = ok == 9 ? "all cells pass" :
    nonpos > 0 ? "sign flips inside grid (median ΔU <= 0 in $(nonpos) cell(s)) → survival advantage reported as limited/conversion-dependent" :
    "cells with insufficient wins present; no median sign flip"

"層 1・層 2・副判定の集計と報告（dev 後半 18 窓 / eval 36 窓で共通）。"
function report_gates(res, fit::C.FitSet, pred, lines, say; phase::Symbol)
    gl = pred["gates"]["w2_l1"]; g2 = pred["gates"]["w2_l2"]
    city_min = phase === :dev ? gl["dev_city_min_wins"] : gl["eval_city_min_wins"]
    all_min = phase === :dev ? gl["dev_all_min_wins"] : gl["eval_all_min_wins"]
    l2_min = phase === :dev ? g2["dev_all_min_wins"] : g2["eval_all_min_wins"]
    kw = (city_min=city_min, all_min=all_min, comb_max=Float64(gl["combined_mae_ratio_max"]), t_max=Float64(gl["temp_mae_ratio_max"]),
          rad_max=Float64(gl["rad_mae_ratio_max"]), day_max=Float64(gl["rad_daytime_mae_ratio_max"]))
    I = res["INTACT"]
    l1rows = Dict{String,Any}()
    for ctl in C.PRIMARY_CONTROLS
        x = C.compare_l1(I, res[ctl]; kw...)
        l1rows[ctl] = x
        say("W2-L1 vs $(ctl): wins per city (Miami/Tokyo/Reykjavik)=$(x.wins_city)/$(x.per_city) all=$(x.wins)/$(x.n) " *
            "combined MAE ratio=$(fmt(x.comb)) T ratio=$(fmt(x.rT)) Rad ratio=$(fmt(x.rR)) Rad daytime ratio=$(fmt(x.rD)) NA=$(x.na) → $(pass_str(x.pass))")
    end
    l1_pass = all(l1rows[c].pass for c in C.PRIMARY_CONTROLS)
    say("W2-L1 physical MAE (window mean): " * join(["$(g) T[°C]=" * join([fmt(C.phys_mae(res[g], 1, hi); d=3) for hi in 1:3], "/") *
        " Rad[W/m²]=" * join([fmt(C.phys_mae(res[g], 2, hi); d=2) for hi in 1:3], "/") *
        " Rad_day[W/m²]=" * join([fmt(C.phys_day_mae(res[g], hi); d=2) for hi in 1:3], "/") for g in vcat(["INTACT"], C.PRIMARY_CONTROLS)], " | ") * " (Δ=2/6/24h)")
    say("W2-L1 → $(pass_str(l1_pass))")
    # W2-SUB（独立報告）
    xs = C.compare_l1(I, res["BEST_LAGK_LINEAR"]; kw...)
    say("W2-SUB INTACT vs BEST_LAGK_LINEAR (31-feature 24h FIR): wins=$(xs.wins)/$(xs.n) combined ratio=$(fmt(xs.comb)) T=$(fmt(xs.rT)) Rad=$(fmt(xs.rR)) day=$(fmt(xs.rD))")
    sI = mean(r.smae for r in I)
    abl = Pair{String,Float64}[]
    for g in C.ABLATIONS
        sg = mean(r.smae for r in res[g])
        push!(abl, g => sg / sI - 1)
    end
    say("W2-SUB ablation degradation (mean S_MAE / INTACT - 1): " * join(["$(k)=$(fmt(v))" for (k, v) in abl], " ") *
        " order(largest first)=" * join([k for (k, _) in sort(abl; by=x -> -x[2])], ">"))
    sC = mean(r.smae for r in res["NO_CASCADE"])
    casc = cascade_gain(sI, sC)
    say("W2-SUB cascade gain=$(fmt(casc)) (threshold $(pred["gates"]["w2_sub"]["cascade_min_rel_gain"])) → $(cascade_verdict(casc, Float64(pred["gates"]["w2_sub"]["cascade_min_rel_gain"])))")
    for g in ("YOKED_CITY_SHIFT1", "YOKED_CITY_SHIFT2")
        x = C.compare_l1(I, res[g]; kw...)
        say("W2-SUB INTACT vs $(g): wins=$(x.wins)/$(x.n) combined ratio=$(fmt(x.comb))")
    end
    for g in vcat(["INTACT"], C.PRIMARY_CONTROLS)
        say("W2-SUB secondary $(g): Pres[hPa]=" * join([fmt(C.phys_mae(res[g], 3, hi); d=3) for hi in 1:3], "/") *
            " Prec[mm/h]=" * join([fmt(C.phys_mae(res[g], 4, hi); d=3) for hi in 1:3], "/") * " (Δ=2/6/24h)")
    end
    # W2-L2（中心換算で判定、3×3 全 9 セルを報告）
    l2c = Dict{String,Any}()
    for ctl in vcat(C.PRIMARY_CONTROLS, ["BEST_LAG1_FREE", "BEST_LAGK_LINEAR", "BEST_LAGK_FREE"])
        x = C.compare_l2(I, res[ctl]; min_wins=l2_min, median_min=Int(g2["median_delta_u_min"]))
        l2c[ctl] = x
        tag = ctl in C.PRIMARY_CONTROLS ? "W2-L2" : "W2-L2 (ref)"
        say("$(tag) center (100,100) vs $(ctl): ΔU>0 wins=$(x.wins)/$(x.n) median ΔU=$(x.median) → $(pass_str(x.pass))")
    end
    l2_pass = all(l2c[c].pass for c in C.PRIMARY_CONTROLS)
    cells_ok = 0
    cells_nonpos = 0
    for (ri, r) in enumerate(C.GRID_R_NUM), (si, s) in enumerate(C.GRID_S_NUM)
        xs2 = [C.compare_l2(I, res[c]; cell=(ri, si), min_wins=l2_min, median_min=Int(g2["median_delta_u_min"])) for c in C.PRIMARY_CONTROLS]
        cp = all(x.pass for x in xs2)
        cells_ok += cp
        cells_nonpos += any(x.median <= 0 for x in xs2)
        say("W2-L2 grid (r_num=$(r), s_num=$(s)): wins=" * join(["$(x.wins)" for x in xs2], "/") * " medians=" * join([fmt(x.median; d=1) for x in xs2], "/") * " → $(pass_str(cp))")
    end
    say("W2-L2 → $(pass_str(l2_pass)) (grid cells_gate_ok = $(cells_ok)/9, cells_median_nonpos = $(cells_nonpos)/9; $(grid_note(cells_ok, cells_nonpos)))")
    return (l1=l1_pass, l2=l2_pass, l1rows=l1rows, l2rows=l2c, cells_ok=cells_ok, cells_nonpos=cells_nonpos, abl=abl, lagk=xs)
end

"dev2023: 前半 6 窓で当て（24h 満期リーク除外）→ 後半 6 窓で検証。w4_fn は W4 の関数（単体の煙試験では nothing）。"
function run_dev_pipeline(sd::C.SplitData, pred; lines::Vector{String}=String[], quiet::Bool=false, w4_fn=nothing)
    say(s) = quiet ? push!(lines, s) : report!(lines, s)
    segs, oob = C.segs_of(sd)
    cut = C.main_start_index(7)
    fit = C.fit_all(sd, segs, 1:6; cutoff=cut, label="DEV2023_TRAIN_W1-6")
    say("FIT windows 1..6 (leak-excluded maturity >= window-7 start): n_train(Δ=2/6/24)=$(fit.n_train) scale_train_int(T 2/6/24, Rad 2/6/24)=$(fit.scale_int[1:6]) e_med_pers=$(fit.e_med) sat_count=$(fit.sat_total)")
    res = C.evaluate_all(sd, segs, fit, DEV_VALID_WINDOWS)
    pd = prediag_checks(res, fit)
    say("PRE_DIAG: zero denominators=$(pd.den_bad) empty daytime sets=$(pd.day_bad) non-finite S_MAE=$(pd.smae_bad) scale_train<=0=$(pd.scale_bad) equilibrium violations=$(pd.eqv) E_body range=$(pass_str(pd.eb_ok)) weight saturation=$(pd.sat) (0 expected) → $(pass_str(pd.pass))")
    if !pd.pass
        say("PRE_DIAG FAIL → STOP (no gates evaluated, no weights written, eval2024 must not be fetched)")
        return (completed=true, prediag_pass=false, w1=false, l1=false, l2=false, w3=false, w4=false, verdict="DEV_FAIL",
                fit=fit, res=res, segs=segs)
    end
    res2 = C.evaluate_all(sd, segs, fit, DEV_VALID_WINDOWS)
    fut = 0
    for g in C.GROUP_ORDER, c in 1:C.NCITY, w in DEV_VALID_WINDOWS
        fut += C.future_prefix_diffs(C.GROUPS[g], fit, segs, c, w, sd.n_main, sd.nwin)
    end
    eb = engine_batch_diff(sd, fit, [(c, w, "BEST_LAGK_LINEAR") for c in 1:C.NCITY for w in (7, 12)])
    w1c = C.w1_core(res, res2, oob, fit.e_med)
    w1 = w1c.pass && fut == 0 && eb.diff == 0 && eb.revisions == 0
    say("W1: cons_err_max=$(w1c.cons_err_max) neg_pool=$(w1c.neg_pool) E_body_out_of_range=$(w1c.body_viol) equilibrium_violations=$(w1c.eq_viol) oob=$(w1c.oob) batch_diff(rerun)=$(w1c.batch_diff) engine_vs_batch_diff=$(eb.diff) post-issue revisions=$(eb.revisions) future_prefix_diff(target & donor, t_split 120/360/600)=$(fut) → $(pass_str(w1))")
    gr = report_gates(res, fit, pred, lines, say; phase=:dev)
    # 奇偶分割（将来窓を含む参考値、関門外）
    fo = C.fit_all(sd, segs, 1:2:11; label="ODD_REF")
    ro = C.evaluate_all(sd, segs, fo, 2:2:12; groups=vcat(["INTACT"], C.PRIMARY_CONTROLS))
    say("REF (outside gates, includes future windows) odd→even split combined ratios: " *
        join(["$(c)=$(fmt(mean(r.smae for r in ro["INTACT"]) / mean(r.smae for r in ro[c])))" for c in C.PRIMARY_CONTROLS], " "))
    w3, w3msg = translator_isolation(sd, fit)
    sa = static_audit_all()
    w3 &= isempty(sa.translator) && isempty(sa.ui)
    say("W3: $(w3msg) static(translator+UI)=$(length(sa.translator) + length(sa.ui)) → $(pass_str(w3))")
    w4 = w4_fn === nothing ? false : w4_fn(lines)
    w4_fn === nothing && say("W4: skipped (unit smoke)")
    verdict = dev_verdict(w1, gr.l1, gr.l2, w3, w4)
    return (completed=true, prediag_pass=true, w1=w1, l1=gr.l1, l2=gr.l2, w3=w3, w4=w4, verdict=verdict, fit=fit, res=res,
            segs=segs, gates=gr)
end

"W4（ライセンス隔離・静的監査・HTTP E2E）。"
function gate_w4(lines; cache_root::String, archive_split::String, unlock_path::String, fit)
    lic = check_license_isolation()
    sa = static_audit_all()
    e2e_ok, msg = try
        run_http_e2e(; cache_root=cache_root, allow_mock=false, archive_split=archive_split,
                     live_ok=isfile(joinpath(cache_root, "live", "tokyo.json.sha256")), unlock_path=unlock_path, fit=fit)
    catch ex
        false, sprint(showerror, ex)
    end
    report!(lines, "W4: license violations=$(length(lic.all)) static violations=$(sa.total) HTTP E2E=$(pass_str(e2e_ok)) ($(msg))")
    return isempty(lic.all) && sa.total == 0 && e2e_ok
end

"排他作成（O_CREAT|O_EXCL）。既存なら例外（内容は変えない）。"
function create_exclusive(path::AbstractString, content::AbstractString)
    flags = Base.Filesystem.JL_O_WRONLY | Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL
    f = Base.Filesystem.open(path, flags, 0o644)
    try
        write(f, content)
    finally
        close(f)
    end
    return nothing
end

"較正重み JSON の dev_cache_sha256 と、いま読んだ dev2023 キャッシュの sha の完全一致。"
function check_dev_cache_sha(weights_path::AbstractString, dev_cache_sha::AbstractString)
    j = C.parse_json(read(weights_path, String))
    w = j isa AbstractDict ? get(j, "dev_cache_sha256", nothing) : nothing
    w isa AbstractString || return false, "weights JSON lacks dev_cache_sha256"
    w == dev_cache_sha || return false, "dev_cache_sha256 mismatch (weights=$(w), cache=$(dev_cache_sha))"
    return true, "dev_cache_sha256 match"
end

function write_atomic(path::AbstractString, content::AbstractString)
    tmp = path * ".tmp"
    write(tmp, content)
    mv(tmp, path; force=true)
end

# ---------------------------------------------------------------- モード
function mode_unit(pred)
    lines = String[]
    t_all = time()
    report!(lines, "UBM-4 --mode unit（完全オフライン・合成気象と一時キャッシュのみ、実キャッシュ非参照）phenomenal_claim=not_certified")
    mock = mktempdir()
    res = Dict{String,Bool}()
    for (k, f) in (("U1", () -> unit_u1(mock, lines)), ("U2", () -> unit_u2(lines, pred)), ("U3", () -> unit_u3(lines)),
                   ("U4", () -> unit_u4(lines, pred)), ("U5", () -> unit_u5(lines)), ("U6", () -> unit_u6(lines, mock)))
        t0 = time()
        res[k] = try
            f()
        catch ex
            report!(lines, "  $(k) raised: $(sprint(showerror, ex))")
            false
        end
        report!(lines, "$(k) → $(pass_str(res[k])) ($(round(time() - t0; digits=1))s)")
    end
    allp = all(values(res))
    report!(lines, "total time $(round(time() - t_all; digits=1))s")
    report!(lines, allp ? "ALL_UNIT_PASS" : "UNIT_FAIL: " * join([k for k in sort(collect(keys(res))) if !res[k]], ","))
    mkpath(OUT)
    write_atomic(joinpath(OUT, "unit_report.txt"), join(lines, "\n") * "\n")
    return allp ? 0 : 1
end

check_design_sha(pred) = sha_file(joinpath(ROOT, DESIGN_REL)) == pred["meta"]["design_sha256"]

function mode_prediag(pred, o)
    lines = String[]
    mkpath(OUT)
    check_design_sha(pred) || (report!(lines, "design_sha256 mismatch"); return 1)
    fz = isempty(o["freeze-file"]) ? joinpath(ROOT, FREEZE_DEV_REL) : o["freeze-file"]
    ok, msg, _ = verify_freeze_file(fz, FREEZE_DEV_RELS)
    report!(lines, "freeze (dev): $(msg)")
    ok || return 1
    sd = C.load_split(o["cache-root"], "dev2023")
    segs, oob = C.segs_of(sd)
    fit = C.fit_all(sd, segs, 1:6; cutoff=C.main_start_index(7), label="DEV2023_TRAIN_W1-6")
    res = C.evaluate_all(sd, segs, fit, DEV_VALID_WINDOWS; groups=vcat(["INTACT"], C.PRIMARY_CONTROLS))
    pd = prediag_checks(res, fit)
    report!(lines, "PRE_DIAG (no comparisons shown): oob=$(oob) zero denominators=$(pd.den_bad) empty daytime sets=$(pd.day_bad) non-finite S_MAE=$(pd.smae_bad) scale_train<=0=$(pd.scale_bad) equilibrium violations=$(pd.eqv) sat=$(pd.sat) → $(pass_str(pd.pass && oob == 0))")
    write_atomic(joinpath(OUT, "prediag_report.txt"), join(lines, "\n") * "\n")
    return pd.pass && oob == 0 ? 0 : 1
end

function mode_dev(pred, o)
    lines = String[]
    mkpath(OUT)
    started = joinpath(OUT, "dev_started.stamp")
    isfile(started) && (report!(lines, "dev already started once ($(started)); refusing to re-run (dev evaluation is once only)"); return 1)
    check_design_sha(pred) || (report!(lines, "design_sha256 mismatch"); return 1)
    fz = isempty(o["freeze-file"]) ? joinpath(ROOT, FREEZE_DEV_REL) : o["freeze-file"]
    ok, msg, fsha = verify_freeze_file(fz, FREEZE_DEV_RELS)
    report!(lines, "freeze (dev): $(msg) sha256=$(fsha)")
    ok || return 1
    try
        create_exclusive(started, "started_utc=$(Dates.now(Dates.UTC))\nfreeze_sha256=$(fsha)\n")
    catch ex
        report!(lines, "dev_started.stamp exclusive create failed ($(sprint(showerror, ex))); refusing to run"); return 1
    end
    sd = try
        C.load_split(o["cache-root"], "dev2023")
    catch ex
        report!(lines, "dev2023 cache error: $(sprint(showerror, ex))")
        write_atomic(joinpath(OUT, "dev_report.txt"), join(lines, "\n") * "\n")
        return 1
    end
    cdg = cache_digest(sd)
    report!(lines, "W1 data: dev2023 UTC-contiguous 8832h × 3, missing 0, duplicates 0, requantize bit-match OK (loader), data_type=$(C.data_type_label(sd)), dev_cache_sha256=$(cdg)")
    t0 = time()
    w4f = ls -> gate_w4(ls; cache_root=o["cache-root"], archive_split="dev2023",
                        unlock_path=joinpath(mktempdir(), "no_eval_started.stamp"), fit=nothing)
    dv = run_dev_pipeline(sd, pred; lines=lines, w4_fn=w4f)
    report!(lines, "DEV verdict: PRE_DIAG=$(pass_str(dv.prediag_pass)) W1=$(pass_str(dv.w1)) W2-L1=$(pass_str(dv.l1)) W2-L2=$(pass_str(dv.l2)) (independent) W3=$(pass_str(dv.w3)) W4=$(pass_str(dv.w4)) → $(dv.verdict) ($(round(time() - t0; digits=1))s)")
    if dv.verdict == "DEV_FAIL"
        report!(lines, "DEV_FAIL: safe stop; no weights written, eval2024 must not be fetched")
        write_atomic(joinpath(OUT, "dev_report.txt"), join(lines, "\n") * "\n")
        return 1
    end
    full = C.fit_all(sd, dv.segs, 1:12; label="DEV2023_ALL12_FOR_EVAL2024")
    report!(lines, "FIT windows 1..12 for eval2024 (last maturity 2023-12-27T23Z < 2024-01-01T00Z): n_train=$(full.n_train) scale_train_int=$(full.scale_int[1:6]) e_med_pers=$(full.e_med) sat_count=$(full.sat_total)")
    wj = C.weights_json(full, Pair{String,Any}["freeze_dev_sha256" => fsha, "dev_cache_sha256" => cdg,
                                               "dev_verdict" => dv.verdict])
    write_atomic(joinpath(OUT, "dev_eval_weights.json"), wj)
    wsha = sha_file(joinpath(OUT, "dev_eval_weights.json"))
    write_atomic(joinpath(OUT, "dev_pass.stamp"), "verdict=$(dv.verdict)\nfreeze_sha256=$(fsha)\nweights_sha256=$(wsha)\ndev_cache_sha256=$(cdg)\nphenomenal_claim=not_certified\n")
    report!(lines, "wrote out/dev_eval_weights.json (sha256=$(wsha)) and out/dev_pass.stamp")
    write_atomic(joinpath(OUT, "dev_report.txt"), join(lines, "\n") * "\n")
    return 0
end

function mode_eval(pred, o)
    lines = String[]
    mkpath(OUT)
    started = joinpath(OUT, "eval_started.stamp")
    isfile(started) && (report!(lines, "eval already run once; refusing to re-run"); return 1)
    check_design_sha(pred) || (report!(lines, "design_sha256 mismatch"); return 1)
    fz = isempty(o["freeze-file"]) ? joinpath(ROOT, FREEZE_EVAL_REL) : o["freeze-file"]
    ok, msg, fsha = verify_freeze_file(fz, FREEZE_EVAL_RELS)
    report!(lines, "freeze (eval): $(msg) sha256=$(fsha)")
    ok || return 1
    okd, msgd, fsha_dev = verify_freeze_file(joinpath(ROOT, FREEZE_DEV_REL), FREEZE_DEV_RELS)
    isfile(joinpath(ROOT, STAMP_REL)) || (report!(lines, "dev_pass.stamp missing"); return 1)
    stamp = Dict(String(split(l, "=")[1]) => String(split(l, "="; limit=2)[2]) for l in readlines(joinpath(ROOT, STAMP_REL)) if occursin("=", l))
    fit, wsha = C.load_weights(joinpath(ROOT, WEIGHTS_REL))
    (okd && get(stamp, "verdict", "") in ("DEV_FULL_PASS", "DEV_L1_ONLY_PASS") && get(stamp, "freeze_sha256", "") == fsha_dev &&
     get(stamp, "weights_sha256", "") == wsha) || (report!(lines, "stamp/weights/dev-freeze mismatch ($(msgd))"); return 1)
    dev = C.load_split(o["cache-root"], "dev2023")
    okc, msgc = check_dev_cache_sha(joinpath(ROOT, WEIGHTS_REL), cache_digest(dev))
    report!(lines, "dev cache vs weights: $(msgc)")
    okc || (report!(lines, "EVAL_FAIL (dev_cache_sha256 mismatch; safe stop)"); return 1)
    try
        create_exclusive(started, "started_utc=$(Dates.now(Dates.UTC))\nfreeze_sha256=$(fsha)\n")
    catch ex
        report!(lines, "eval_started.stamp exclusive create failed ($(sprint(showerror, ex))); refusing to run"); return 1
    end
    sd = try
        C.load_split(o["cache-root"], "eval2024"; dev_sd=dev)
    catch ex
        report!(lines, "eval2024 cache error: $(sprint(showerror, ex))")
        write_atomic(joinpath(OUT, "eval_report.txt"), join(lines, "\n") * "\n")
        return 1
    end
    report!(lines, "W1 data: eval2024 UTC-contiguous 8784h × 3 (+ dev2023 tail 72h for window-1 warmup), requantize bit-match OK, data_type=$(C.data_type_label(sd))")
    report!(lines, "fixed weights: $(fit.label) e_med_pers=$(fit.e_med) scale_train_int=$(fit.scale_int[1:6]) (no re-fitting on eval2024)")
    report!(lines, "knowledge contamination disclosure: $(pred["meta"]["knowledge_contamination_disclosure"])")
    segs, oob = C.segs_of(sd)
    say(s) = report!(lines, s)
    res = C.evaluate_all(sd, segs, fit, 1:12); res2 = C.evaluate_all(sd, segs, fit, 1:12)
    fut = 0
    for g in C.GROUP_ORDER, c in 1:C.NCITY, w in 1:12
        fut += C.future_prefix_diffs(C.GROUPS[g], fit, segs, c, w, sd.n_main, sd.nwin)
    end
    eb = engine_batch_diff(sd, fit, [(c, w, "BEST_LAGK_LINEAR") for c in 1:C.NCITY for w in (1, 12)])
    w1c = C.w1_core(res, res2, oob, fit.e_med)
    w1 = w1c.pass && fut == 0 && eb.diff == 0 && eb.revisions == 0
    say("W1: cons_err_max=$(w1c.cons_err_max) neg_pool=$(w1c.neg_pool) E_body_out_of_range=$(w1c.body_viol) equilibrium_violations=$(w1c.eq_viol) oob=$(w1c.oob) batch_diff=$(w1c.batch_diff) engine_vs_batch_diff=$(eb.diff) revisions=$(eb.revisions) future_prefix_diff=$(fut) → $(pass_str(w1))")
    gr = report_gates(res, fit, pred, lines, say; phase=:eval)
    w3, w3msg = translator_isolation(sd, fit)
    sa = static_audit_all()
    w3 &= isempty(sa.translator) && isempty(sa.ui)
    say("W3: $(w3msg) → $(pass_str(w3))")
    w4 = gate_w4(lines; cache_root=o["cache-root"], archive_split="eval2024", unlock_path=started, fit=fit)
    l1all = w1 && gr.l1 && w3 && w4
    verdict = !l1all ? "EVAL_FAIL" : gr.l2 ? "EVAL_FULL_PASS" : "EVAL_L1_ONLY_PASS"
    pp = pred["predictions_pre_data"]
    I = res["INTACT"]
    say("PREDICTIONS (frozen, structural) vs observed:")
    for (key, ctl) in (("pred_eval_mae_ratio_vs_persistence", "PERSISTENCE"), ("pred_eval_mae_ratio_vs_diurnal_persist", "DIURNAL_PERSIST"),
                       ("pred_eval_mae_ratio_vs_mem_reset", "MEM_RESET"), ("pred_eval_mae_ratio_vs_best_lag1", "BEST_LAG1_LINEAR"),
                       ("pred_eval_mae_ratio_vs_yoked_date_adj", "YOKED_DATE_ADJ"), ("pred_eval_mae_ratio_vs_best_lagk_fir", "BEST_LAGK_LINEAR"))
        say("  $(key): predicted=$(pp[key]) observed=$(fmt(mean(r.smae for r in I) / mean(r.smae for r in res[ctl])))")
    end
    say("  pred_eval_wins_vs_best_lag1: predicted=$(pp["pred_eval_wins_vs_best_lag1"]) observed=$(gr.l1rows["BEST_LAG1_LINEAR"].wins)")
    say("  pred_eval_wins_vs_diurnal_persist: predicted=$(pp["pred_eval_wins_vs_diurnal_persist"]) observed=$(gr.l1rows["DIURNAL_PERSIST"].wins)")
    say("  pred_eval_l2_grid_consistent_cells: predicted=$(pp["pred_eval_l2_grid_consistent_cells"]) observed=$(gr.cells_ok)")
    say("  pred_weight_saturation_count: predicted=$(pp["pred_weight_saturation_count"]) observed(dev fit)=$(fit.sat_total)")
    say("  pred_ablation_order: predicted=mid>fast>slow, cascade ~1-3% observed=" * join([k for (k, _) in sort(gr.abl; by=x -> -x[2])], ">"))
    say("EVAL verdict: W1=$(pass_str(w1)) W2-L1=$(pass_str(gr.l1)) W2-L2=$(pass_str(gr.l2)) (independent) W3=$(pass_str(w3)) W4=$(pass_str(w4)) → $(verdict) (no re-tuning; report as is)")
    write_atomic(joinpath(OUT, "eval_report.txt"), join(lines, "\n") * "\n")
    return l1all ? 0 : 1
end

function mode_verify_demo(pred, o)
    lines = String[]
    ok5 = unit_u5(lines)
    has_dev = isfile(joinpath(o["cache-root"], "dev2023", "tokyo.json.sha256"))
    e2e, msg = if has_dev
        run_http_e2e(; cache_root=o["cache-root"], allow_mock=false, archive_split="dev2023",
                     live_ok=isfile(joinpath(o["cache-root"], "live", "tokyo.json.sha256")))
    else
        report!(lines, "(no dev2023 cache; HTTP E2E on synthetic only)")
        run_http_e2e(; cache_root=mktempdir(), allow_mock=false, archive_split="synthetic", live_ok=false)
    end
    report!(lines, "HTTP E2E: $(pass_str(e2e)) $(msg)")
    report!(lines, ok5 && e2e ? "VERIFY_DEMO_PASS" : "VERIFY_DEMO_FAIL")
    return ok5 && e2e ? 0 : 1
end

function main(args)
    o = parse_args(args)
    pred = TOML.parsefile(joinpath(ROOT, PRED_REL))
    pred["meta"]["phenomenal_claim"] == "not_certified" || error("phenomenal_claim must be not_certified")
    m = o["mode"]
    m == "unit" && return mode_unit(pred)
    m == "prediag" && return mode_prediag(pred, o)
    m == "dev" && return mode_dev(pred, o)
    m == "eval" && return mode_eval(pred, o)
    return mode_verify_demo(pred, o)
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
