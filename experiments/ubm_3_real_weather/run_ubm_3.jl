# UBM-3 検証ランナー（--mode unit | prediag | dev | eval | verify_demo）
# 設計正本: discussion/notes/D-UBM-3-REAL-WEATHER-ECOSYSTEM.md (r1.0)
# 事前予測: experiments/ubm_3_real_weather/ubm_3_predictions.toml（読むだけ）
# --mode unit は完全オフライン（合成気象と一時ディレクトリの模擬キャッシュのみ）。外部への発信コードを持たない。
using Sockets, SHA, TOML, Dates, Statistics

include(joinpath(@__DIR__, "ubm_3_server.jl"))
const S = UBM3Server
const E = UBM3Server.UBM3Engine
const T = UBM3Server.UBM3Translator
const C = UBM3Server.UBM3Engine.UBM3Core

const HERE = @__DIR__
const ROOT = normpath(joinpath(HERE, "..", ".."))
const OUT = joinpath(HERE, "out")
const PRED_REL = "experiments/ubm_3_real_weather/ubm_3_predictions.toml"
const DESIGN_REL = "discussion/notes/D-UBM-3-REAL-WEATHER-ECOSYSTEM.md"
const FREEZE_DEV_REL = "experiments/freeze-ubm-3-dev.txt"
const FREEZE_EVAL_REL = "experiments/freeze-ubm-3-eval.txt"
const FREEZE_DEV_RELS = [
    DESIGN_REL,
    PRED_REL,
    "experiments/ubm_3_real_weather/fetch_weather.py",
    "experiments/ubm_3_real_weather/ubm_3_core.jl",
    "experiments/ubm_3_real_weather/ubm_3_engine.jl",
    "experiments/ubm_3_real_weather/ubm_3_translator.jl",
    "experiments/ubm_3_real_weather/ubm_3_server.jl",
    "experiments/ubm_3_real_weather/run_ubm_3.jl",
    "experiments/ubm_3_real_weather/ui/index.html",
]
const WEIGHTS_REL = "experiments/ubm_3_real_weather/out/dev_calibrated_weights.json"
const STAMP_REL = "experiments/ubm_3_real_weather/out/dev_pass.stamp"
const FREEZE_EVAL_RELS = vcat(FREEZE_DEV_RELS, [WEIGHTS_REL, STAMP_REL])
const SRC_FILES = ["ubm_3_core.jl", "ubm_3_engine.jl", "ubm_3_translator.jl", "ubm_3_server.jl", "run_ubm_3.jl"]

sha_file(path) = bytes2hex(open(sha256, path))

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
    if name in ("ubm_3_core.jl", "ubm_3_engine.jl", "ubm_3_translator.jl")
        for tok in (TOK_SOCK, TOK_RUN, TOK_CONNECT, TOK_BT)
            occursin(tok, src) && push!(hits, "$name:$tok")
        end
    elseif name == "ubm_3_server.jl"
        for tok in (TOK_RUN, TOK_CONNECT, TOK_BT, "Access-Control-Allow-" * "Origin")
            occursin(tok, src) && push!(hits, "$name:$tok")
        end
        occursin("Sockets.listen" * "(Sockets.localhost", src) || push!(hits, "$name:listen_not_localhost")
    elseif name == "run_ubm_3.jl"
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
    forbidden = ["UBM3Core", "UBM3Engine", "DemoSession", "ColState", "WindowData", "main_step!", "step_one!",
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
    for mut in ("step_one!", "step_n!", "intervene!", "create_session", "h.sess =", "replay!")
        occursin(mut, blk) && push!(issues, "translate_mutates_$(mut)")
    end
    return issues
end

function static_audit_all()
    hits = String[]
    for f in SRC_FILES
        append!(hits, audit_net_source(f, read(joinpath(HERE, f), String)))
    end
    tr = audit_translator_source(read(joinpath(HERE, "ubm_3_translator.jl"), String))
    ui = audit_ui_source(read(joinpath(HERE, "ui", "index.html"), String))
    fe = audit_fetch_source(read(joinpath(HERE, "fetch_weather.py"), String))
    th = audit_translate_handler(read(joinpath(HERE, "ubm_3_server.jl"), String))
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

"単体試験用の手組み重み（較正済み重みではない）。"
function unit_weights()
    wi = zeros(Int64, 33); wl = zeros(Int64, 33); wm = zeros(Int64, 18)
    wi[11 + 11] = 1; wi[11 + 5] = 1; wi[22 + 3] = 2; wi[22 + 8] = 2; wi[11] = 0
    wl[11 + 11] = 1; wl[11 + 5] = 1; wl[22 + 3] = 2
    wm[6 + 6] = 1; wm[6 + 5] = 1; wm[12 + 3] = 2
    return C.WeightSet(wi, wl, wm, "UNIT_HANDMADE")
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
    ok_load = try
        sd = C.load_split(tmp, "dev2023"; allow_mock=true)
        lv = C.load_split(tmp, "live"; allow_mock=true)
        sd.data_kind == "MOCK" && length(sd.cities[1]) == 8832 && lv.n_main == 744 - 72
    catch ex
        report!(lines, "  U1b loader error: $(sprint(showerror, ex))")
        false
    end
    report!(lines, "  U1b Julia loader (8832h dev + 744h live, requantize bit-match with Python): $(pass_str(ok_load))")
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

# ---------------------------------------------------------------- U2
function unit_u2(lines, pred)
    sd = C.synthetic_split()
    segs, oob = C.segs_of(sd)
    ws = unit_weights()
    res = C.evaluate_all(sd, segs, ws)
    cons = maximum(maximum(r.cons_err for r in v) for v in values(res))
    neg = sum(sum(r.neg_pool for r in v) for v in values(res))
    ok_cons = cons == 0 && neg == 0
    report!(lines, "  U2a conservation over 36 synthetic windows × $(length(res)) groups: cons_err_max=$(cons) neg_pool=$(neg) → $(pass_str(ok_cons))")
    # 陰性対照（保存則改ざん検出）
    st = C.ColState(C.WIN)
    wd = C.build_window(segs[1][1], segs[1][1], C.window_seed(sd, 1, 1), false)
    C.run_window!(st, wd, C.policy_inputs(wd, C.GROUPS["INTACT"]), ws.intact, C.GROUPS["INTACT"])
    st.E_body += 1
    e1 = C.check_pools!(st)
    st.E_body -= 1; st.R_sun = -st.R_sun - 1; st.E_res += 2 * (-st.R_sun) - 1
    n0 = st.neg_pool; C.check_pools!(st)
    ok_negctl = e1 == 1 && st.neg_pool > n0
    report!(lines, "  U2b negative control (tampered pools): cons_err=$(e1) neg_detected=$(st.neg_pool > n0) → $(pass_str(ok_negctl))")
    # 助走 72h の範囲外参照 0 と陰性対照
    oob13 = Ref(0); C.extract_seg(sd.cities[1], 13, C.WIN, oob13)
    ok_oob = oob == 0 && oob13[] > 0
    report!(lines, "  U2c warmup/cache out-of-range refs: windows1..12=$(oob) (negative control window13=$(oob13[]) detected) → $(pass_str(ok_oob))")
    # mcost ∈ 0..4 と h クランプ（極端入力）
    mmin = minimum(r.mcost_min for r in res["INTACT"]); mmax = maximum(r.mcost_max for r in res["INTACT"])
    N = C.WARMUP + C.WIN
    ext = C.RawSeg([isodd(k ÷ 50) ? 9000 : -9000 for k in 1:N], [isodd(k ÷ 7) ? 100 : 0 for k in 1:N],
                   [isodd(k ÷ 30) ? 5000 : 0 for k in 1:N], [isodd(k ÷ 40) ? 20000 : 0 for k in 1:N],
                   fill(Int64(5000), N), zeros(Int64, N), DateTime(2023))
    wde = C.build_window(ext, ext, UInt64(1), false)
    hmax = maximum(abs, wde.hk)
    pe = C.policy_inputs(wde, C.GROUPS["INTACT"])
    allh = C.mcost_of(Int64(15 * 256))
    ok_mc = 0 <= mmin && mmax <= 4 && hmax <= 256 && maximum(pe.mcost) <= 4 && allh == 4 &&
            maximum(C.policy_inputs(wde, C.GROUPS["BEST_LAG1_LINEAR"]).mcost) <= 2
    report!(lines, "  U2d mcost range INTACT=$(mmin)..$(mmax), extreme-input max|h|=$(hmax) mcost_max=$(maximum(pe.mcost)) all-256→$(allh), LAG1≤2 → $(pass_str(ok_mc))")
    # 残量 1..15 で収穫 >= 1
    ok_h = all(C.harvest_amount(Int64(r)) >= 1 for r in 1:15) && C.harvest_amount(Int64(0)) == 0 &&
           C.harvest_amount(C.R_CAP) == 75
    report!(lines, "  U2e harvest R∈1..15 ≥1, R=0→0, R=1200→75: $(pass_str(ok_h))")
    # alpha=0 で PROBE_NOISE == 0
    pr = Dict(g => sum(r.probe for r in res[g]) for g in C.GROUP_ORDER if C.GROUPS[g].alpha == 0)
    ok_pr = all(==(0), values(pr)) && sum(r.probe for r in res["CURIOSITY_EXT"]) > 0
    report!(lines, "  U2f alpha=0 PROBE_NOISE total=$(sum(values(pr))) (CURIOSITY_EXT probes=$(sum(r.probe for r in res["CURIOSITY_EXT"]))) → $(pass_str(ok_pr))")
    # 予測 TOML の固定定数とコアの一致
    pf = pred["physics_fixed"]
    ok_const = pf["TOTAL_E"] == C.TOTAL_E && pf["E_BODY0"] == C.E_BODY0 && pf["R_CAP"] == C.R_CAP &&
               pf["R_CYCLE"] == C.R_CYCLE && pf["C_BASE_REST"] == C.C_BASE_REST && pf["C_FORAGE"] == C.C_FORAGE &&
               pf["C_NOISE"] == C.C_NOISE && pf["COMMIT_DELAY"] == C.COMMIT_DELAY && Tuple(pf["SHIFTS"]) == C.SHIFTS &&
               pf["ALPHA_CURIOSITY"] == C.ALPHA_CURIOSITY && pf["N_EVAL_BUDGET"] == C.N_EVAL &&
               pf["WEIGHT_GRID"] == C.GRID && pf["U_ALIVE_MULT"] == C.U_ALIVE_MULT &&
               pred["seeds"]["dev_start"] == C.DEV_SEED0 && pred["seeds"]["eval_start"] == C.EVAL_SEED0 &&
               pred["seeds"]["demo_intervention_seed"] == C.DEMO_SEED &&
               pred["splits"]["dev_expected_hours"] == C.SPLIT_HOURS["dev2023"] &&
               pred["splits"]["eval_expected_hours"] == C.SPLIT_HOURS["eval2024"] &&
               pred["meta"]["license_url"] == C.LICENSE_URL && pred["cities"]["order"] == C.CITY_KEYS
    report!(lines, "  U2g predictions.toml constants == core constants: $(pass_str(ok_const))")
    return ok_cons && ok_negctl && ok_oob && ok_mc && ok_h && ok_pr && ok_const
end

# ---------------------------------------------------------------- U3
function unit_u3(lines)
    sd = C.synthetic_split()
    segs, _ = C.segs_of(sd)
    ws = unit_weights()
    cells = [(1, 1), (1, 6), (2, 4), (2, 11), (3, 2), (3, 9)]
    d = C.future_block_test(sd, segs, ws; cells=cells)
    nonor = sum(d[g] for g in C.NON_ORACLE)
    ok_f = nonor == 0 && d["ORACLE"] > 0
    report!(lines, "  U3a future alteration (t_split ∈ 120/360/600, $(length(cells)) windows): non-oracle prefix diffs=$(nonor), ORACLE (negative control) diffs=$(d["ORACLE"]) → $(pass_str(ok_f))")
    ok_city = all(C.city_shift1(c) != c && C.city_shift2(c) != c for c in 1:3) &&
              sort([C.city_shift1(c) for c in 1:3]) == [1, 2, 3] && sort([C.city_shift2(c) for c in 1:3]) == [1, 2, 3] &&
              all(C.city_shift1(c) != C.city_shift2(c) for c in 1:3) &&
              (C.city_shift1(1), C.city_shift1(2), C.city_shift1(3)) == (2, 3, 1) &&
              (C.city_shift2(1), C.city_shift2(2), C.city_shift2(3)) == (3, 1, 2)
    report!(lines, "  U3b YOKED_CITY_SHIFT1/2 self-pairs=0, permutations distinct: $(pass_str(ok_city))")
    adj = [C.date_adj(w) for w in 1:12]
    ok_adj = all(adj[w] != w for w in 1:12) && sort(adj) == collect(1:12) && all(C.date_adj(adj[w]) == w for w in 1:12) &&
             all(abs(adj[w] - w) == 1 for w in 1:12)
    half = [C.date_half(w) for w in 1:12]
    ok_half = sort(half) == collect(1:12) && all(half[w] != w for w in 1:12)
    report!(lines, "  U3c YOKED_DATE_ADJ ±1 involution without overlap: $(pass_str(ok_adj)); YOKED_DATE_HALF bijection: $(pass_str(ok_half))")
    return ok_f && ok_city && ok_adj && ok_half
end

# ---------------------------------------------------------------- U4
function unit_u4(lines, pred)
    sd = C.synthetic_split()
    segs, _ = C.segs_of(sd)
    ok_lex = C.J_better((10, 0), (9, 10^9)) && !C.J_better((9, 10^9), (10, 0)) && C.J_better((10, 5), (10, 4)) &&
             !C.J_better((10, 4), (10, 4))
    report!(lines, "  U4a J tuple lexicographic order (alive strictly first): $(pass_str(ok_lex))")
    r1 = C.calibrate_kind(sd, segs, :intact; budget=1)
    ok_b1 = r1.eval_count == 1 && all(==(0), r1.w)
    r40 = C.calibrate_kind(sd, segs, :lag1; budget=40)
    ok_b40 = r40.eval_count == 40 && !r40.converged
    report!(lines, "  U4b budget=1 → eval_count=$(r1.eval_count) w=0 kept: $(pass_str(ok_b1)); budget=40 → eval_count=$(r40.eval_count) (cut mid-sweep): $(pass_str(ok_b40))")
    times = Float64[]; rs = []
    for (kind, rep) in ((:intact, 1), (:intact, 2), (:lag1, 1), (:memreset, 1))
        t0 = time()
        r = C.calibrate_kind(sd, segs, kind)
        push!(times, time() - t0); push!(rs, (kind, r))
        report!(lines, "  U4c calibrate $(kind)#$(rep) budget=$(C.N_EVAL): eval_count=$(r.eval_count) sweeps=$(r.sweeps) converged=$(r.converged) J=$(r.J) time=$(round(times[end]; digits=2))s")
    end
    ok_det = rs[1][2].w == rs[2][2].w && rs[1][2].J == rs[2][2].J && rs[1][2].eval_count == rs[2][2].eval_count
    ok_cnt = all(r.eval_count <= C.N_EVAL for (_, r) in rs)
    # 初期評価より悪化しないこと
    gs, wds, pins = C.calib_inputs(sd, segs, :intact)
    J0 = C.eval_J(zeros(Int64, 33), gs, wds, pins, C.ColState(C.WIN; rec=false))
    ok_mono = !C.J_better(J0, rs[1][2].J)
    report!(lines, "  U4d determinism (2 runs bit-equal): $(pass_str(ok_det)); eval_count ≤ $(C.N_EVAL): $(pass_str(ok_cnt)); J_final ≥ J(w=0)=$(J0): $(pass_str(ok_mono))")
    # dev 手順の小予算の通し（合成、書出しなし）
    t0 = time()
    dv = run_dev_pipeline(sd, pred; budget=30, lines=String[], quiet=true)
    report!(lines, "  U4e dev pipeline smoke on synthetic (budget=30, no write): completed=$(dv.completed) prediag=$(pass_str(dv.prediag_pass)) gates W1=$(pass_str(dv.w1.pass)) W2=$(pass_str(dv.w2.pass)) W3core=$(pass_str(dv.w3.pass)) (verdicts informational only) time=$(round(time() - t0; digits=1))s")
    return ok_lex && ok_b1 && ok_b40 && ok_det && ok_cnt && ok_mono && dv.completed, sum(times)
end

# ---------------------------------------------------------------- U5（エンジン・介入・通訳）
col_by(s, label) = s.cols[findfirst(c -> c.label == label, s.cols)]

function unit_u5(lines)
    sd = C.synthetic_split()
    ws = unit_weights()
    ok_all = true
    # ① バッチ一致
    s1 = E.create_session(sd; city=1, window=1, right="YOKED_DATE_ADJ", weights=ws)
    E.step_n!(s1, s1.t_max)
    segs, _ = C.segs_of(sd)
    diff = 0
    for col in s1.cols
        gs = col.gs
        oc, ow = C.obs_source(gs.obs_map, 1, 1)
        wd = C.build_window(segs[1][1], segs[oc][ow], C.window_seed(sd, 1, 1), gs.noisy)
        st = C.run_window!(C.ColState(C.WIN), wd, C.policy_inputs(wd, gs), col.W, gs)
        C.traj_digest(st) == C.traj_digest(col.st) || (diff += 1)
    end
    s1b = E.create_session(sd; city=3, window=7, right="BEST_LAG1_LINEAR", weights=ws)
    E.step_n!(s1b, s1b.t_max)
    for col in s1b.cols
        wd = C.build_window(segs[3][7], segs[3][7], C.window_seed(sd, 3, 7), col.gs.noisy)
        st = C.run_window!(C.ColState(C.WIN), wd, C.policy_inputs(wd, col.gs), col.W, col.gs)
        C.traj_digest(st) == C.traj_digest(col.st) || (diff += 1)
    end
    report!(lines, "  U5① engine step-by-step vs batch core (6 columns): diff=$(diff) → $(pass_str(diff == 0))")
    ok_all &= diff == 0
    # ② 介入前接頭辞差 0 ／ ④ 生存例の確定済み 2 行動と新気象費用
    sA = E.create_session(sd; city=2, window=5, right="YOKED_CITY_SHIFT1", weights=ws)
    sB = E.create_session(sd; city=2, window=5, right="YOKED_CITY_SHIFT1", weights=ws)
    E.step_n!(sA, 150)
    ci = col_by(sA, "INTACT")
    while sA.t < 600 && !(ci.st.alive && (ci.st.q1 in (C.SUN, C.WET) || ci.st.q2 in (C.SUN, C.WET)))
        E.step_one!(sA)
    end
    t_iv = sA.t
    r = E.intervene!(sA, "squall")
    E.step_n!(sA, sA.t_max); E.step_n!(sB, sB.t_max)
    pre = 1:t_iv
    pdiff = count(i -> begin
        a = sA.cols[i].st; b = sB.cols[i].st
        !(a.act[pre] == b.act[pre] && a.dec[pre] == b.dec[pre] && a.pools[:, pre] == b.pools[:, pre] &&
          a.cost[pre] == b.cost[pre] && a.mc[pre] == b.mc[pre])
    end, eachindex(sA.cols))
    post_changed = any(sA.cols[i].st.cost != sB.cols[i].st.cost for i in eachindex(sA.cols))
    report!(lines, "  U5② intervention at t=$(t_iv) ($(r.branch_id)): prefix diff=$(pdiff), post-intervention trajectory changed=$(post_changed) → $(pass_str(r.ok && pdiff == 0 && post_changed))")
    ok_all &= r.ok && pdiff == 0 && post_changed
    iv = sA.interventions[1]
    n_checked = 0; n_bad = 0; n_forage = 0; n_changed = 0
    for (i, col) in enumerate(sA.cols)
        lab, q1, q2 = iv.q_before[i]
        st = col.st
        (st.alive_hist[t_iv + 2]) || continue
        n_checked += 1
        for (dt, q) in ((1, q1), (2, q2))
            t = t_iv + dt; k = t + C.WARMUP
            e = sA.env
            exp_cost = q == C.REST ? C.C_BASE_REST : q == C.SUN ? C.cost_sun(e.T[k], e.RH[k], e.Prec[k], e.Rad[k]) :
                       q == C.WET ? C.cost_wet(e.T[k], e.RH[k], e.Prec[k]) : C.C_NOISE
            o5 = iv.orig[dt]
            orig_cost = q == C.SUN ? C.cost_sun(o5[1], o5[2], o5[3], o5[5]) : q == C.WET ? C.cost_wet(o5[1], o5[2], o5[3]) : exp_cost
            q in (C.SUN, C.WET) && (n_forage += 1; exp_cost != orig_cost && (n_changed += 1))
            (st.act[t] == q && st.cost[t] == exp_cost) || (n_bad += 1)
        end
    end
    ok4 = n_checked >= 1 && n_bad == 0 && n_forage >= 1 && n_changed >= 1
    report!(lines, "  U5④ survivors keep pre-committed 2 actions in order with new-weather cost: columns=$(n_checked) forage-checks=$(n_forage) (weather-changed cost $(n_changed)) violations=$(n_bad) → $(pass_str(ok4))")
    ok_all &= ok4
    # ③ 同一ログ再生差 0
    sC = E.create_session(sd; city=2, window=5, right="YOKED_CITY_SHIFT1", weights=ws)
    E.replay!(sC, sA.interventions)
    ok3 = E.session_digest(sC) == E.session_digest(sA)
    report!(lines, "  U5③ replay of the same intervention log: digest equal=$(ok3) → $(pass_str(ok3))")
    ok_all &= ok3
    # ⑤ 途中死亡例：介入で t+1 に死亡し、t+2 の確定済み行動は DEAD・消費 0・収穫 0
    wsun = C.WeightSet(begin w = zeros(Int64, 33); w[11 + 11] = 1; w end, zeros(Int64, 33), zeros(Int64, 18), "UNIT_SUN")
    found = false; detail = ""
    for (city, win) in ((3, 1), (3, 12), (2, 1), (1, 1))
        sD = E.create_session(sd; city=city, window=win, right="YOKED_DATE_ADJ", weights=wsun)
        while sD.t < sD.t_max - 3 && !found
            cI = col_by(sD, "INTACT")
            cI.st.alive || break
            if cI.st.q1 in (C.SUN, C.WET) && cI.st.q2 != C.ACT_DEAD
                trial = deepcopy(sD); ctrl = deepcopy(sD)
                E.intervene!(trial, "squall"); E.step_one!(trial); E.step_one!(ctrl)
                tI = col_by(trial, "INTACT").st; cc = col_by(ctrl, "INTACT").st
                t1 = sD.t + 1
                if !tI.alive && tI.death_t == t1 && cc.alive
                    q2 = col_by(sD, "INTACT").st.q2
                    E.step_one!(trial)
                    t2 = t1 + 1
                    ok5 = tI.act[t2] == C.ACT_DEAD && tI.cost[t2] == 0 && tI.harv[t2] == 0 && tI.mc[t2] == 0 &&
                          tI.E_body == 0 && q2 != C.ACT_DEAD && tI.cons_err_max == 0
                    E.step_n!(trial, trial.t_max)
                    ok5 &= all(tI.act[t] == C.ACT_DEAD && tI.cost[t] == 0 && tI.harv[t] == 0 for t in t2:trial.t_max)
                    detail = "city=$(city) win=$(win) t_iv=$(sD.t) died t=$(t1), committed $(C.act_name(q2)) at t=$(t2) → DEAD cost=0 harvest=0"
                    found = ok5
                    ok5 || (detail *= " [VIOLATION]")
                    break
                end
            end
            E.step_one!(sD)
        end
        found && break
    end
    report!(lines, "  U5⑤ intervention-induced death: $(isempty(detail) ? "no case found" : detail) → $(pass_str(found))")
    ok_all &= found
    # ⑥ 通訳の遅延影響込みビット差 0・静的違反 0・innerHTML 0・現象語ヒット 0
    sE = E.create_session(sd; city=1, window=3, right="YOKED_DATE_ADJ", weights=ws)
    sF = E.create_session(sd; city=1, window=3, right="YOKED_DATE_ADJ", weights=ws)
    hits = 0
    for _ in 1:24
        E.step_n!(sE, 30)
        tr = T.translate_snapshot(S.build_snapshot(sE))
        sleep(0.005)
        hits += tr.guard_tripped ? 1 : 0
        (tr.read_only && tr.phenomenal_claim == "not_certified") || (hits += 1)
        E.step_n!(sF, 30)
    end
    ok_dig = E.session_digest(sE) == E.session_digest(sF)
    tr_static = audit_translator_source(read(joinpath(HERE, "ubm_3_translator.jl"), String))
    ui_src = read(joinpath(HERE, "ui", "index.html"), String)
    n_inner = count("inner" * "HTML", ui_src)
    pos1 = T.apply_phenomenal_guard("エージェントは暑さを感じている")[2]
    pos2 = T.apply_phenomenal_guard("the agent feels pain")[2]
    pos3 = !isempty(audit_translator_source("using Sockets; open(\"x\")"))
    ok6 = ok_dig && isempty(tr_static) && n_inner == 0 && hits == 0 && pos1 && pos2 && pos3
    report!(lines, "  U5⑥ translator: digest diff=$(ok_dig ? 0 : 1) static_violations=$(length(tr_static)) innerHTML=$(n_inner) guard_hits=$(hits) (positive controls tripped: $(pos1 && pos2), audit self-test: $(pos3)) → $(pass_str(ok6))")
    ok_all &= ok6
    # ⑦ 温度表示 _d1 の符号（負の 1 桁を含む）
    d1cases = ((-1, "-0.1"), (-15, "-1.5"), (0, "0.0"), (253, "25.3"))
    ok7 = all(T._d1(v) == e for (v, e) in d1cases)
    report!(lines, "  U5⑦ _d1 sign: $(join(["$(v)→$(T._d1(v))" for (v, _) in d1cases], " ")) → $(pass_str(ok7))")
    ok_all &= ok7
    return ok_all
end

# ---------------------------------------------------------------- HTTP E2E（正常ルート＋拒否 7 系＋409）
function run_http_e2e(; cache_root::String, allow_mock::Bool, archive_split::String, live_ok::Bool)
    h = S.start_server(; port=0, cache_root=cache_root, allow_mock=allow_mock, initial_split="synthetic",
                       weights_path=joinpath(mktempdir(), "none.json"))
    port = h.port; tok = h.token; orig = "http://127.0.0.1:$(port)"
    hdr = ["Content-Type" => "application/json", "X-UBM3-Token" => tok, "Origin" => orig]
    dg() = lock(h.lock) do; E.session_digest(h.sess); end
    try
        r = raw_http_req(port, "GET", "/")
        (r.status == 200 && occursin(tok, r.body) && !haskey(r.headers, "access-control-allow-origin")) || return false, "GET / failed"
        r = raw_http_req(port, "GET", "/api/health")
        jh = C.parse_json(r.body)
        (r.status == 200 && jh["phenomenal_claim"] == "not_certified" && jh["bind_host"] == "127.0.0.1" &&
         jh["external_network"] == "off" && jh["license"] == C.LICENSE && jh["attribution"] == C.ATTRIBUTION) ||
            return false, "health failed"
        r = raw_http_req(port, "GET", "/api/state")
        r.status == 200 || return false, "state failed"
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr,
                         body="{\"split\":\"$(archive_split)\",\"city\":\"miami_beach\",\"window\":2,\"right\":\"YOKED_DATE_ADJ\"}")
        r.status == 200 || return false, "reset $(archive_split) status=$(r.status) $(r.body)"
        js = C.parse_json(r.body)
        (js["split"] == archive_split && js["window"] == 2) || return false, "reset content mismatch"
        r = raw_http_req(port, "POST", "/api/step"; headers=hdr, body="{\"steps\":24}")
        js = C.parse_json(r.body)
        (r.status == 200 && js["t"] == 24 && js["cons_err_max"] == 0 && js["phenomenal_claim"] == "not_certified") ||
            return false, "step failed"
        r = raw_http_req(port, "POST", "/api/intervene"; headers=hdr, body="{\"kind\":\"heatwave\",\"duration\":12}")
        ji = C.parse_json(r.body)
        (r.status == 200 && ji["state"]["demo_intervened"] == true && startswith(ji["branch_id"], "DEMO_INTERVENED")) ||
            return false, "intervene failed"
        d0 = dg()
        r = raw_http_req(port, "POST", "/api/translate"; headers=hdr, body="{}")
        jt = C.parse_json(r.body)
        (r.status == 200 && jt["read_only"] == true && jt["phenomenal_claim"] == "not_certified" && jt["guard_tripped"] == false) ||
            return false, "translate failed"
        dg() == d0 || return false, "translate mutated session"
        # 進行中（0 < t < t_max）のディスク再読込は 409 で拒否され状態不変
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr,
                         body="{\"split\":\"$(archive_split)\",\"reload_cache\":true}")
        (r.status == 409 && occursin("reload_forbidden_while_running", r.body) && dg() == d0) ||
            return false, "running reload not rejected ($(r.status))"
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"$(archive_split)\",\"reload_cache\":1}")
        (r.status == 400 && dg() == d0) || return false, "non-bool reload_cache not rejected"
        # 進行中の不正な切替は拒否され状態不変（存在しない分割・live の DATE_ADJ）
        r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"bogus\"}")
        (r.status == 400 && dg() == d0) || return false, "bad reset not rejected"
        if live_ok
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"live\",\"city\":\"tokyo\",\"right\":\"YOKED_DATE_ADJ\"}")
            (r.status == 409 && dg() == d0) || return false, "live DATE_ADJ not rejected ($(r.status))"
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"live\",\"city\":\"tokyo\",\"right\":\"YOKED_CITY_SHIFT1\"}")
            (r.status == 409 && occursin("reload_forbidden_while_running", r.body) && dg() == d0) ||
                return false, "unloaded split load while running not rejected ($(r.status))"
        end
        # 拒否 7 系（すべて状態不変）
        rej = [
            ("NEG_HOST", raw_http_req(port, "GET", "/api/state"; host="evil.example:$(port)"), 403),
            ("NEG_ORIGIN", raw_http_req(port, "POST", "/api/step"; headers=["Content-Type" => "application/json", "X-UBM3-Token" => tok, "Origin" => "http://evil.example"], body="{\"steps\":1}"), 403),
            ("NEG_MISSING_ORIGIN", raw_http_req(port, "POST", "/api/step"; headers=["Content-Type" => "application/json", "X-UBM3-Token" => tok], body="{\"steps\":1}"), 403),
            ("NEG_TOKEN", raw_http_req(port, "POST", "/api/step"; headers=["Content-Type" => "application/json", "X-UBM3-Token" => "wrong", "Origin" => orig], body="{\"steps\":1}"), 403),
            ("NEG_CT", raw_http_req(port, "POST", "/api/step"; headers=["Content-Type" => "text/plain", "X-UBM3-Token" => tok, "Origin" => orig], body="{\"steps\":1}"), 415),
            ("NEG_BODY_CAP", raw_http_req(port, "POST", "/api/step"; headers=hdr, body="{\"pad\":\"" * repeat("a", S.MAX_BODY_BYTES + 64) * "\"}"), 413),
            ("NEG_404", raw_http_req(port, "GET", "/../ubm_3_predictions.toml"), 404),
        ]
        for (nm, rr, code) in rej
            rr.status == code || return false, "$nm expected $code got $(rr.status)"
        end
        dg() == d0 || return false, "rejections mutated session"
        # 409（終端到達後の介入・前進）
        lock(h.lock) do
            E.step_n!(h.sess, h.sess.t_max)
        end
        d1 = dg()
        r1 = raw_http_req(port, "POST", "/api/intervene"; headers=hdr, body="{\"kind\":\"squall\"}")
        r2 = raw_http_req(port, "POST", "/api/step"; headers=hdr, body="{\"steps\":1}")
        (r1.status == 409 && r2.status == 409 && dg() == d1) || return false, "409 checks failed ($(r1.status),$(r2.status))"
        # 終端（t == t_max）と停止（t == 0）ではディスク再読込を受理
        for phase in ("t_max", "t0")
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr,
                             body="{\"split\":\"$(archive_split)\",\"window\":2,\"reload_cache\":true}")
            js = r.status == 200 ? C.parse_json(r.body) : nothing
            (r.status == 200 && js["t"] == 0 && js["split"] == archive_split) || return false, "reload at $(phase) not accepted ($(r.status))"
        end
        if live_ok
            r = raw_http_req(port, "POST", "/api/reset"; headers=hdr, body="{\"split\":\"live\",\"city\":\"tokyo\",\"right\":\"YOKED_CITY_SHIFT1\"}")
            js = C.parse_json(r.body)
            (r.status == 200 && js["split"] == "live" && js["t_max"] == C.SPLIT_HOURS["live"] - C.WARMUP) || return false, "live reset failed"
        end
        return true, "normal 7 routes OK, 7 rejections + bad resets + 409×2 state-invariant, running reload 409 / t_max·t0 reload 200"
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
    neg_audit = !isempty(audit_net_source("ubm_3_core.jl", "x = " * TOK_DL * "." * TOK_DL2 * "\"u\")")) &&
                !isempty(audit_net_source("run_ubm_3.jl", "s = Sockets." * TOK_CONNECT * "ip\"8.8.8.8\", 53)")) &&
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
function run_dev_pipeline(sd::C.SplitData, pred; budget::Int=C.N_EVAL, lines::Vector{String}=String[], quiet::Bool=false)
    say(s) = quiet ? push!(lines, s) : report!(lines, s)
    segs, oob = C.segs_of(sd)
    g = pred["gates"]["prediag"]
    pdg = C.prediag(sd, segs; λ=Float64(g["ridge_lambda"]), minority=Float64(g["state_aliased_minority_min"]))
    pre1 = pdg.coverage >= g["state_aliased_coverage_min"]
    pre2 = pdg.gap >= g["ridge_acc_gap_min"]
    say("PRE_DIAG: coverage=$(round(pdg.coverage; digits=4)) (aliased bins $(pdg.aliased_bins)/64, PRE-1 ≥ $(g["state_aliased_coverage_min"]): $(pass_str(pre1))) " *
        "ridge acc INTACT=$(round(pdg.acc_intact; digits=4)) LAG1=$(round(pdg.acc_lag1; digits=4)) gap=$(round(pdg.gap; digits=4)) (PRE-2 ≥ $(g["ridge_acc_gap_min"]): $(pass_str(pre2))) pos_rate=$(round(pdg.pos_rate; digits=4)) n=$(pdg.n)")
    empty = (pass=false,)
    if !(pre1 && pre2) && budget == C.N_EVAL
        say("PRE_DIAG STOP_REDESIGN（較正せず停止、eval2024 は取得しない）")
        return (completed=true, prediag=pdg, prediag_pass=false, weights=nothing, calib=nothing,
                w1=empty, w2=empty, w3=empty, post2=false, all_pass=false)
    end
    calib = Dict{Symbol,Any}()
    for kind in (:intact, :lag1, :memreset)
        t0 = time()
        r = C.calibrate_kind(sd, segs, kind; budget=budget)
        calib[kind] = r
        say("CALIB $(kind): eval_count=$(r.eval_count) sweeps=$(r.sweeps) converged=$(r.converged) J=$(r.J) w=$(r.w) ($(round(time() - t0; digits=1))s)")
    end
    ws = C.WeightSet(calib[:intact].w, calib[:lag1].w, calib[:memreset].w, "DEV2023_CALIBRATED")
    res = C.evaluate_all(sd, segs, ws)
    res2 = C.evaluate_all(sd, segs, ws)
    noisy_intact = C.run_group(sd, segs, "INTACT", ws; noisy_override=true)
    fut = C.future_block_test(sd, segs, ws)
    fut_nonor = sum(fut[gg] for gg in C.NON_ORACLE)
    w1 = C.gate_w1(res, res2, oob)
    w1_all = w1.pass && fut_nonor == 0
    say("W1: cons_err_max=$(w1.cons_err_max) neg_pool=$(w1.neg_pool) batch_diff=$(w1.batch_diff) oob=$(w1.oob) future_prefix_diff(non-oracle)=$(fut_nonor) ORACLE_diff=$(fut["ORACLE"]) → $(pass_str(w1_all))")
    w2 = C.gate_w2(res, pred)
    for row in w2.rows
        say("W2 vs $(row.control): Miami wins=$(row.miami.wins)/12 median ΔU=$(row.miami.median_dU) | all wins=$(row.all.wins)/36 median ΔU=$(row.all.median_dU) → $(pass_str(row.pass))")
    end
    say("W2 (ref) vs YOKED_DATE_HALF: all wins=$(w2.date_half.wins)/36 median ΔU=$(w2.date_half.median_dU)")
    for a in w2.ablation
        say("W2 ablation $(a.scale): EQUAL mean Δalive=$(round(a.equal.mean_dalive; digits=2)) both_alive=$(a.equal.n_both_alive) mean ΔE_both=$(round(a.equal.mean_dE_both; digits=1)) | SAVED mean Δalive=$(round(a.saved.mean_dalive; digits=2)) both_alive=$(a.saved.n_both_alive) mean ΔE_both=$(round(a.saved.mean_dE_both; digits=1)) → $(pass_str(a.pass))")
    end
    for ref in ("BEST_LAG1_LINEAR_FREE", "ALWAYS_REST", "ORACLE")
        d = C.delta_stats(res["INTACT"], res[ref])
        say("REF vs $(ref): wins=$(d.wins)/36 median ΔU=$(d.median_dU) mean Δalive=$(round(d.mean_dalive; digits=2))")
    end
    say("W2 → $(pass_str(w2.pass))")
    w3 = C.gate_w3_core(res, noisy_intact, pred)
    say("W3(core)/POST-1: CURIOSITY wins=$(w3.curiosity.wins)/36 mean Δalive=$(round(w3.curiosity.mean_dalive; digits=2)) both_alive=$(w3.curiosity.n_both_alive) mean ΔE_both=$(round(w3.curiosity.mean_dE_both; digits=1)) collapse=$(pass_str(w3.curiosity_ok)) INTACT probe=$(w3.intact_probe) noisy_diff=$(w3.noisy_diff) → $(pass_str(w3.pass))")
    mc_min = minimum(r.mcost_min for r in res["INTACT"]); mc_max = maximum(r.mcost_max for r in res["INTACT"])
    alive_steps_total = sum(r.alive for r in res["INTACT"])
    mc_zero = sum(r.mcost_zero for r in res["INTACT"])
    post2_mc = 0 <= mc_min && mc_max <= 4
    say("POST-2 mcost INTACT range=$(mc_min)..$(mc_max) zero-mcost steps=$(mc_zero)/$(alive_steps_total) ($(round(100 * mc_zero / max(alive_steps_total, 1); digits=2))%) → $(pass_str(post2_mc))")
    return (completed=true, prediag=pdg, prediag_pass=pre1 && pre2, weights=ws, calib=calib,
            w1=(pass=w1_all, detail=w1), w2=w2, w3=w3, post2=post2_mc, res=res,
            all_pass=pre1 && pre2 && w1_all && w2.pass && w3.pass && post2_mc)
end

"W4（ライセンス隔離・静的監査・HTTP E2E）。"
function gate_w4(lines; cache_root::String, archive_split::String)
    lic = check_license_isolation()
    sa = static_audit_all()
    e2e_ok, msg = try
        run_http_e2e(; cache_root=cache_root, allow_mock=false, archive_split=archive_split,
                     live_ok=isfile(joinpath(cache_root, "live", "tokyo.json.sha256")))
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
    report!(lines, "UBM-3 --mode unit（完全オフライン・合成気象と一時キャッシュのみ）phenomenal_claim=not_certified")
    mock = mktempdir()
    res = Dict{String,Bool}()
    t0 = time(); res["U1"] = unit_u1(mock, lines); report!(lines, "U1 → $(pass_str(res["U1"])) ($(round(time() - t0; digits=1))s)")
    t0 = time(); res["U2"] = unit_u2(lines, pred); report!(lines, "U2 → $(pass_str(res["U2"])) ($(round(time() - t0; digits=1))s)")
    t0 = time(); res["U3"] = unit_u3(lines); report!(lines, "U3 → $(pass_str(res["U3"])) ($(round(time() - t0; digits=1))s)")
    t0 = time(); u4, tcal = unit_u4(lines, pred); res["U4"] = u4
    report!(lines, "U4 → $(pass_str(u4)) ($(round(time() - t0; digits=1))s, calibrator benchmark 4×budget-1500 runs = $(round(tcal; digits=2))s)")
    t0 = time(); res["U5"] = unit_u5(lines); report!(lines, "U5 → $(pass_str(res["U5"])) ($(round(time() - t0; digits=1))s)")
    t0 = time(); res["U6"] = unit_u6(lines, mock); report!(lines, "U6 → $(pass_str(res["U6"])) ($(round(time() - t0; digits=1))s)")
    allp = all(values(res))
    report!(lines, "total time $(round(time() - t_all; digits=1))s")
    report!(lines, allp ? "ALL_UNIT_PASS" : "UNIT_FAIL: " * join([k for k in sort(collect(keys(res))) if !res[k]], ","))
    mkpath(OUT)
    write_atomic(joinpath(OUT, "unit_report.txt"), join(lines, "\n") * "\n")
    return allp ? 0 : 1
end

function check_design_sha(pred)
    sha_file(joinpath(ROOT, DESIGN_REL)) == pred["meta"]["design_sha256"]
end

function mode_prediag(pred, o)
    lines = String[]
    fz = isempty(o["freeze-file"]) ? joinpath(ROOT, FREEZE_DEV_REL) : o["freeze-file"]
    ok, msg, _ = verify_freeze_file(fz, FREEZE_DEV_RELS)
    report!(lines, "freeze (dev): $(msg)")
    ok || return 1
    sd = C.load_split(o["cache-root"], "dev2023")
    segs, _ = C.segs_of(sd)
    g = pred["gates"]["prediag"]
    p = C.prediag(sd, segs; λ=Float64(g["ridge_lambda"]), minority=Float64(g["state_aliased_minority_min"]))
    pass = p.coverage >= g["state_aliased_coverage_min"] && p.gap >= g["ridge_acc_gap_min"]
    report!(lines, "PRE_DIAG coverage=$(p.coverage) gap=$(p.gap) (INTACT $(p.acc_intact) / LAG1 $(p.acc_lag1)) → $(pass ? "PASS" : "STOP_REDESIGN")")
    return pass ? 0 : 1
end

function mode_dev(pred, o)
    lines = String[]
    mkpath(OUT)
    started = joinpath(OUT, "dev_started.stamp")
    isfile(started) && (report!(lines, "dev already started once ($(started)); refusing to re-run (calibration is once only)"); return 1)
    check_design_sha(pred) || (report!(lines, "design_sha256 mismatch"); return 1)
    fz = isempty(o["freeze-file"]) ? joinpath(ROOT, FREEZE_DEV_REL) : o["freeze-file"]
    ok, msg, fsha = verify_freeze_file(fz, FREEZE_DEV_RELS)
    report!(lines, "freeze (dev): $(msg) sha256=$(fsha)")
    ok || return 1
    sd = try
        C.load_split(o["cache-root"], "dev2023")
    catch ex
        report!(lines, "dev2023 cache error: $(sprint(showerror, ex))"); return 1
    end
    try
        create_exclusive(started, "started_utc=$(Dates.now(Dates.UTC))\nfreeze_sha256=$(fsha)\n")
    catch ex
        report!(lines, "dev_started.stamp exclusive create failed ($(sprint(showerror, ex))); refusing to run"); return 1
    end
    report!(lines, "W1 data: dev2023 UTC-contiguous 8832h × 3, missing 0, duplicates 0, requantize bit-match OK (loader), cache_sha=$(sd.cache_sha)")
    t0 = time()
    dv = run_dev_pipeline(sd, pred; lines=lines)
    w4 = dv.prediag_pass ? gate_w4(lines; cache_root=o["cache-root"], archive_split="dev2023") : false
    allp = dv.all_pass && w4
    report!(lines, "DEV verdict: PRE_DIAG=$(pass_str(dv.prediag_pass)) W1=$(pass_str(dv.w1.pass)) W2=$(pass_str(dv.w2.pass)) W3=$(pass_str(dv.w3.pass)) W4=$(pass_str(w4)) POST-2=$(pass_str(dv.post2)) → $(allp ? "DEV_ALL_PASS" : "DEV_FAIL (safe stop; no weights written, eval2024 must not be fetched)") ($(round(time() - t0; digits=1))s)")
    write_atomic(joinpath(OUT, "dev_report.txt"), join(lines, "\n") * "\n")
    allp || return 1
    wj = C.weights_json(dv.weights, Pair{String,Any}[
        "freeze_dev_sha256" => fsha,
        "eval_counts" => [dv.calib[:intact].eval_count, dv.calib[:lag1].eval_count, dv.calib[:memreset].eval_count],
        "dev_cache_sha256" => sd.cache_sha])
    write_atomic(joinpath(OUT, "dev_calibrated_weights.json"), wj)
    wsha = sha_file(joinpath(OUT, "dev_calibrated_weights.json"))
    write_atomic(joinpath(OUT, "dev_pass.stamp"), "verdict=DEV_ALL_PASS\nfreeze_sha256=$(fsha)\nweights_sha256=$(wsha)\nphenomenal_claim=not_certified\n")
    report!(lines, "wrote out/dev_calibrated_weights.json (sha256=$(wsha)) and out/dev_pass.stamp")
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
    stamp = Dict(String(split(l, "=")[1]) => String(split(l, "="; limit=2)[2]) for l in readlines(joinpath(ROOT, STAMP_REL)) if occursin("=", l))
    ws, wsha = C.load_weights(joinpath(ROOT, WEIGHTS_REL))
    (okd && get(stamp, "verdict", "") == "DEV_ALL_PASS" && get(stamp, "freeze_sha256", "") == fsha_dev &&
     get(stamp, "weights_sha256", "") == wsha) || (report!(lines, "stamp/weights/dev-freeze mismatch ($(msgd))"); return 1)
    dev = C.load_split(o["cache-root"], "dev2023")
    okc, msgc = check_dev_cache_sha(joinpath(ROOT, WEIGHTS_REL), dev.cache_sha)
    report!(lines, "dev cache vs weights: $(msgc)")
    okc || (report!(lines, "EVAL_FAIL (dev_cache_sha256 mismatch; safe stop)"); return 1)
    sd = try
        C.load_split(o["cache-root"], "eval2024"; dev_sd=dev)
    catch ex
        report!(lines, "eval2024 cache error: $(sprint(showerror, ex))"); return 1
    end
    try
        create_exclusive(started, "started_utc=$(Dates.now(Dates.UTC))\nfreeze_sha256=$(fsha)\n")
    catch ex
        report!(lines, "eval_started.stamp exclusive create failed ($(sprint(showerror, ex))); refusing to run"); return 1
    end
    report!(lines, "W1 data: eval2024 UTC-contiguous 8784h × 3 (+ dev2023 tail 72h for window-1 warmup), requantize bit-match OK, cache_sha=$(sd.cache_sha)")
    report!(lines, "knowledge contamination disclosure: $(pred["meta"]["knowledge_contamination_disclosure"])")
    segs, oob = C.segs_of(sd)
    res = C.evaluate_all(sd, segs, ws); res2 = C.evaluate_all(sd, segs, ws)
    fut = C.future_block_test(sd, segs, ws)
    w1 = C.gate_w1(res, res2, oob); fn = sum(fut[g] for g in C.NON_ORACLE)
    w1p = w1.pass && fn == 0
    report!(lines, "W1: cons_err_max=$(w1.cons_err_max) neg_pool=$(w1.neg_pool) batch_diff=$(w1.batch_diff) oob=$(w1.oob) future_prefix_diff=$(fn) → $(pass_str(w1p))")
    w2 = C.gate_w2(res, pred)
    for row in w2.rows
        report!(lines, "W2 vs $(row.control): Miami wins=$(row.miami.wins)/12 median ΔU=$(row.miami.median_dU) | all wins=$(row.all.wins)/36 median ΔU=$(row.all.median_dU) → $(pass_str(row.pass))")
    end
    report!(lines, "W2 (ref) vs YOKED_DATE_HALF: all wins=$(w2.date_half.wins)/36 median ΔU=$(w2.date_half.median_dU)")
    for a in w2.ablation
        report!(lines, "W2 ablation $(a.scale): EQUAL mean Δalive=$(round(a.equal.mean_dalive; digits=2)) both=$(a.equal.n_both_alive) ΔE_both=$(round(a.equal.mean_dE_both; digits=1)) | SAVED mean Δalive=$(round(a.saved.mean_dalive; digits=2)) → $(pass_str(a.pass))")
    end
    w3 = C.gate_w3_core(res, C.run_group(sd, segs, "INTACT", ws; noisy_override=true), pred)
    sa = static_audit_all()
    w3p = w3.pass && isempty(sa.translator) && isempty(sa.ui)
    report!(lines, "W3: CURIOSITY wins=$(w3.curiosity.wins)/36 collapse=$(pass_str(w3.curiosity_ok)) INTACT probe=$(w3.intact_probe) noisy_diff=$(w3.noisy_diff) translator/UI static=$(length(sa.translator) + length(sa.ui)) → $(pass_str(w3p))")
    w4 = gate_w4(lines; cache_root=o["cache-root"], archive_split="eval2024")
    allp = w1p && w2.pass && w3p && w4
    report!(lines, "EVAL verdict: W1=$(pass_str(w1p)) W2=$(pass_str(w2.pass)) W3=$(pass_str(w3p)) W4=$(pass_str(w4)) → $(allp ? "EVAL_ALL_PASS" : "EVAL_FAIL (no re-tuning; report as is and close UBM-3)")")
    write_atomic(joinpath(OUT, "eval_report.txt"), join(lines, "\n") * "\n")
    return allp ? 0 : 1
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
