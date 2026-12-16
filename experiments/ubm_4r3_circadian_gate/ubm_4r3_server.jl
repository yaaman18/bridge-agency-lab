# UBM-4r3（REAL-L1）ローカル HTTP/JSON サーバ（127.0.0.1 限定・完全オフライン・CSRF/Host/Origin/Body 上限保護）
# 設計正本: discussion/notes/D-UBM-4r3-CIRCADIAN-GATE.md (r1.0 §3 W4・§4)
# 起動例: julia experiments/ubm_4r3_circadian_gate/ubm_4r3_server.jl --port 8765 [--cache-root DIR] [--split dev2023|live|synthetic]
# eval2024 は out/eval_started.stamp（eval の 1 回評価の開始印）が在るときだけ読む（未解禁の参照を拒否）。
# 外部への発信コードを持たない（listen と accept のみ）。キャッシュの切替は POST /api/reset でのみ行う。
module UBM4r3Server

using Sockets, SHA

include(joinpath(@__DIR__, "ubm_4r3_engine.jl"))
include(joinpath(@__DIR__, "ubm_4r3_translator.jl"))
using .UBM4r3Engine
using .UBM4r3Translator

const E = UBM4r3Engine
const T = UBM4r3Translator
const C = UBM4r3Engine.UBM4r3Core

const DEFAULT_HOST = "127.0.0.1"
const DEFAULT_PORT = 8765
const MAX_BODY_BYTES = 16384
const MAX_STEPS_PER_CALL = 72
const UI_HTML_PATH = joinpath(@__DIR__, "ui", "index.html")
const WEIGHTS_PATH = joinpath(@__DIR__, "out", "dev_eval_weights.json")
const EVAL_UNLOCK_PATH = joinpath(@__DIR__, "out", "eval_started.stamp")
const EVAL_REPORT_PATH = joinpath(@__DIR__, "out", "eval_report.txt")

"""eval2024 確定結果の表示文（out/eval_report.txt の "EVAL verdict:" 行をそのまま写す。W2-L1 未達・未実施なら非検証用途を明示）。
表示専用で、live・評価・再調整へは逆流しない。"""
function eval_status_text(path::AbstractString=EVAL_REPORT_PATH)::String
    isfile(path) || return E.EVAL_STATUS[]
    ln = findlast(l -> startswith(l, "EVAL verdict:"), readlines(path))
    ln === nothing && return "INCOMPLETE: eval_report.txt has no verdict line; this demo is not validation evidence"
    v = strip(readlines(path)[ln])
    return occursin("W2-L1=PASS", v) && occursin("_PASS", v) ? String(v) :
           String(v) * " | W2-L1 not met or eval failed: non-validation (demo only) use"
end
const SPLITS_ALLOWED = ("synthetic", "dev2023", "eval2024", "live")

"コア状態への参照を一切含まない不変スナップショット値コピーを作成。"
function build_snapshot(s::E.L1Session)::T.RealL1TelemetrySnapshot
    k = C.WARMUP + clamp(s.t, 1, s.t_max)
    g = s.tgt
    cols = s.cols
    p(c, v) = (x = E.latest_pred(c, s, v, 3); x === nothing ? typemin(Int64) : Int64(x))
    m(c, v) = (x = E.cum_mae(c, v, 3); x === nothing ? NaN : Float64(x))
    return T.RealL1TelemetrySnapshot(
        s.t, s.t_max, s.n, String(s.split), String(s.data_type), String(C.CITY_NAMES[s.city]), s.window,
        String(Dates_fmt(E.utc_at(s, max(s.t, 1)))), E.is_forecast_hour(s, s.t),
        g.T[k], g.RH[k], g.Prec[k], g.Pres[k], g.Rad[k], E.cons_err_max(s), C.TOTAL_E,
        (cols[1].label, cols[2].label, cols[3].label),
        (cols[1].l2.alive, cols[2].l2.alive, cols[3].l2.alive),
        (cols[1].l2.alive_steps, cols[2].l2.alive_steps, cols[3].l2.alive_steps),
        (cols[1].l2.E_body, cols[2].l2.E_body, cols[3].l2.E_body),
        (p(cols[1], 1), p(cols[2], 1), p(cols[3], 1)), (p(cols[1], 2), p(cols[2], 2), p(cols[3], 2)),
        (m(cols[1], 1), m(cols[2], 1), m(cols[3], 1)), (m(cols[1], 2), m(cols[2], 2), m(cols[3], 2)))
end
Dates_fmt(dt) = E.Dates.format(dt, "yyyy-mm-ddTHH:MM")

mutable struct ServerHandle
    server::Sockets.TCPServer
    host::String
    port::Int
    token::String
    cache_root::String
    allow_mock::Bool
    fit::C.FitSet
    weights_sha::String
    eval_unlock_path::String
    lock::ReentrantLock
    sess::E.L1Session
    ui_template::String
    max_body_bytes::Int
    running::Bool
    task::Union{Nothing,Task}
    split_cache::Dict{String,C.SplitData}  # ロード済みの分割（進行中はディスクから読まない）
end

function _gen_token()::String
    raw = "ubm4|$(time_ns())|$(getpid())|$(objectid(Ref(0)))"
    return bytes2hex(sha256(raw))[1:32]
end

function _status_text(code::Int)::String
    code == 200 && return "OK"
    code == 400 && return "Bad Request"
    code == 403 && return "Forbidden"
    code == 404 && return "Not Found"
    code == 405 && return "Method Not Allowed"
    code == 409 && return "Conflict"
    code == 413 && return "Payload Too Large"
    code == 415 && return "Unsupported Media Type"
    return "Internal Server Error"
end

function _send_response(sock::TCPSocket, code::Int, content_type::String, body::String)
    bytes = Vector{UInt8}(codeunits(body))
    hdr = "HTTP/1.1 $(code) $(_status_text(code))\r\n" *
          "Content-Type: $(content_type)\r\n" *
          "Content-Length: $(length(bytes))\r\n" *
          "Cache-Control: no-store\r\n" *
          "X-Content-Type-Options: nosniff\r\n" *
          "X-Frame-Options: DENY\r\n" *
          "Content-Security-Policy: default-src 'self'; script-src 'unsafe-inline' 'self'; style-src 'unsafe-inline' 'self'; connect-src 'self'; img-src 'self'\r\n" *
          "Connection: close\r\n\r\n"
    try
        write(sock, hdr)
        write(sock, bytes)
        flush(sock)
    catch
    end
end

_send_json(sock::TCPSocket, code::Int, json_str::String) = _send_response(sock, code, "application/json; charset=utf-8", json_str)
_json_escape(s::AbstractString) = C.json_str(s)

function _send_err(sock::TCPSocket, code::Int, err_code::String, msg::String)
    body = "{\"ok\":false,\"error\":" * _json_escape(err_code) *
           ",\"message\":" * _json_escape(msg) *
           ",\"phenomenal_claim\":" * _json_escape(E.PHENOMENAL_CLAIM) * "}"
    _send_json(sock, code, body)
end

function _valid_host(host_hdr::String, port::Int)::Bool
    h = lowercase(strip(host_hdr))
    return h == "127.0.0.1:$(port)" || h == "localhost:$(port)"
end
function _valid_origin(origin_hdr::String, port::Int)::Bool
    o = lowercase(strip(origin_hdr))
    return o == "http://127.0.0.1:$(port)" || o == "http://localhost:$(port)"
end
function _valid_json_ct(ct::String)::Bool
    c = lowercase(strip(split(ct, ';')[1]))
    return c == "application/json"
end

function _read_http_request(sock::TCPSocket, max_body_bytes::Int)
    line = try
        readline(sock; keep=false)
    catch
        return nothing
    end
    isempty(line) && return nothing
    parts = split(strip(line), ' ')
    length(parts) >= 2 || return (:err, 400, "bad_request_line", "Malformed HTTP request line")
    method = uppercase(String(parts[1]))
    path = String(split(String(parts[2]), '?')[1])
    headers = Dict{String,String}()
    n_hdr = 0
    while true
        hl = try
            readline(sock; keep=false)
        catch
            return nothing
        end
        isempty(hl) && break
        n_hdr += 1
        n_hdr > 64 && return (:err, 400, "too_many_headers", "Header limit exceeded")
        idx = findfirst(':', hl)
        idx === nothing && return (:err, 400, "bad_header", "Malformed HTTP header")
        headers[lowercase(strip(hl[1:idx-1]))] = String(strip(hl[idx+1:end]))
    end
    haskey(headers, "transfer-encoding") && return (:err, 400, "chunked_not_supported", "Transfer-Encoding not supported")
    cl = 0
    if haskey(headers, "content-length")
        cl = tryparse(Int, headers["content-length"])
        (cl === nothing || cl < 0) && return (:err, 400, "bad_content_length", "Invalid Content-Length")
        cl > max_body_bytes && return (:err, 413, "payload_too_large", "Body exceeds $(max_body_bytes) bytes")
    end
    body = ""
    if cl > 0
        buf = read(sock, cl)
        length(buf) == cl || return (:err, 400, "truncated_body", "Incomplete request body")
        body = String(buf)
    end
    return (:ok, method, path, headers, body)
end

"分割データを読む（synthetic は内蔵合成、他はキャッシュの全検証つき）。失敗は例外。"
struct EvalLocked <: Exception end

function load_split_data(h::ServerHandle, split::String)::C.SplitData
    split == "synthetic" && return C.synthetic_split()
    if split == "eval2024"
        isfile(h.eval_unlock_path) || throw(EvalLocked())
        dev = C.load_split(h.cache_root, "dev2023"; allow_mock=h.allow_mock)
        return C.load_split(h.cache_root, "eval2024"; allow_mock=h.allow_mock, dev_sd=dev)
    end
    return C.load_split(h.cache_root, split; allow_mock=h.allow_mock)
end

_getint(p, k, d) = (v = get(p, k, d); v isa Integer && !(v isa Bool) ? Int(v) : throw(ArgumentError("$k must be integer")))
_getbool(p, k, d) = (v = get(p, k, d); v isa Bool ? v : throw(ArgumentError("$k must be boolean")))
_getstr(p, k, d) = (v = get(p, k, d); v isa AbstractString ? String(v) : throw(ArgumentError("$k must be string")))

function _handle_client(h::ServerHandle, sock::TCPSocket)
    try
        req = _read_http_request(sock, h.max_body_bytes)
        req === nothing && return
        if req[1] == :err
            _send_err(sock, req[2], req[3], req[4])
            return
        end
        _, method, path, headers, body = req

        # 1. Host 厳密照合（全リクエスト必須）
        if !_valid_host(get(headers, "host", ""), h.port)
            _send_err(sock, 403, "invalid_host", "Host header must be 127.0.0.1:$(h.port) or localhost:$(h.port)")
            return
        end

        # 2. GET（固定 3 ルートのみ）
        if method == "GET"
            if path == "/"
                html = replace(h.ui_template, "__UBM4R2_TOKEN__" => h.token)
                _send_response(sock, 200, "text/html; charset=utf-8", html)
            elseif path == "/api/health"
                resp = lock(h.lock) do
                    C.json_obj((
                        "ok" => true,
                        "schema_version" => E.SCHEMA_VERSION,
                        "phenomenal_claim" => E.PHENOMENAL_CLAIM,
                        "bind_host" => h.host,
                        "port" => h.port,
                        "split" => h.sess.split,
                        "data_kind" => h.sess.data_kind,
                        "data_type" => h.sess.data_type,
                        "weights_label" => h.fit.label,
                        "weights_sha256" => h.weights_sha,
                        "license" => C.LICENSE,
                        "license_url" => C.LICENSE_URL,
                        "attribution" => C.ATTRIBUTION,
                        "archive_data_type" => C.ARCHIVE_DATA_TYPE,
                        "live_data_type" => C.LIVE_DATA_TYPE,
                        "eval2024_unlocked" => isfile(h.eval_unlock_path),
                        "translator_mode" => T.TRANSLATOR_MODE,
                        "translator_network" => "off",
                        "external_network" => "off",
                    ))
                end
                _send_json(sock, 200, resp)
            elseif path == "/api/state"
                resp = lock(h.lock) do
                    E.state_json(h.sess)
                end
                _send_json(sock, 200, resp)
            else
                _send_err(sock, 404, "not_found", "Unknown GET route")
            end
            return
        end

        # 3. POST（固定 3 ルート：Origin 必須・Content-Type・X-UBM4r3-Token 必須）
        if method == "POST"
            if !haskey(headers, "origin") || !_valid_origin(headers["origin"], h.port)
                _send_err(sock, 403, "invalid_origin", "Missing or cross-origin POST rejected")
                return
            end
            if !haskey(headers, "content-type") || !_valid_json_ct(headers["content-type"])
                _send_err(sock, 415, "unsupported_media_type", "Content-Type must be application/json")
                return
            end
            if get(headers, "x-ubm4r3-token", "") != h.token
                _send_err(sock, 403, "invalid_token", "Missing or invalid X-UBM4r3-Token")
                return
            end
            payload = Dict{String,Any}()
            if !isempty(strip(body))
                parsed = try
                    C.parse_json(body)
                catch
                    _send_err(sock, 400, "invalid_json", "Malformed JSON body")
                    return
                end
                if !(parsed isa Dict)
                    _send_err(sock, 400, "invalid_json", "JSON body must be an object")
                    return
                end
                payload = parsed
            end

            if path == "/api/step"
                steps = try
                    _getint(payload, "steps", 1)
                catch
                    _send_err(sock, 400, "invalid_steps", "steps must be integer"); return
                end
                if steps < 1 || steps > MAX_STEPS_PER_CALL
                    _send_err(sock, 400, "invalid_steps", "steps must be in 1..$(MAX_STEPS_PER_CALL)")
                    return
                end
                code, resp = lock(h.lock) do
                    h.sess.t >= h.sess.t_max && return (409, "")
                    E.step_n!(h.sess, steps)
                    (200, E.state_json(h.sess))
                end
                code == 409 ? _send_err(sock, 409, "episode_finished", "t >= t_max") : _send_json(sock, 200, resp)
                return

            elseif path == "/api/reset"
                # 都市・split・窓・右対照・キャッシュの原子切替はここでのみ（新セッションを作り終えてから差し替える）
                local split, city, window, right, reload
                try
                    split = _getstr(payload, "split", h.sess.split)
                    ck = _getstr(payload, "city", C.CITY_KEYS[h.sess.city])
                    city = findfirst(==(ck), C.CITY_KEYS)
                    window = _getint(payload, "window", 1)
                    right = _getstr(payload, "right", "PERSISTENCE")
                    reload = _getbool(payload, "reload_cache", false)
                    city === nothing && throw(ArgumentError("unknown city"))
                    split in SPLITS_ALLOWED || throw(ArgumentError("unknown split"))
                    right in E.POSTHOC_ONLY && throw(ArgumentError("$(right) is archive post-hoc only (lookahead 0 rule)"))
                    right in E.RIGHT_CONTROLS || throw(ArgumentError("unknown right control"))
                catch ex
                    _send_err(sock, 400, "invalid_reset", ex isa ArgumentError ? ex.msg : "invalid reset payload")
                    return
                end
                # ディスクからの読込み（reload_cache=true または未ロードの分割）は停止/終端（t == 0 || t == t_max）のときだけ
                _in_progress() = lock(h.lock) do; 0 < h.sess.t < h.sess.t_max; end
                cached = lock(h.lock) do; get(h.split_cache, split, nothing); end
                from_disk = reload || cached === nothing
                if from_disk && _in_progress()
                    _send_err(sock, 409, "reload_forbidden_while_running", "cache load is allowed only when t == 0 or t == t_max")
                    return
                end
                local sd
                new_sess = try
                    sd = from_disk ? load_split_data(h, split) : cached
                    E.create_session(sd, h.fit; city=city, window=window, right=right, weights_sha=h.weights_sha)
                catch ex
                    if ex isa EvalLocked
                        _send_err(sock, 403, "eval2024_locked", "eval2024 is not unlocked (eval_started.stamp missing)")
                        return
                    end
                    msg = ex isa C.CacheError ? ex.msg : ex isa ArgumentError ? ex.msg : string(typeof(ex))
                    _send_err(sock, 409, "reset_unavailable", msg)
                    return
                end
                resp = lock(h.lock) do
                    from_disk && 0 < h.sess.t < h.sess.t_max && return nothing  # 読込み中に進行が始まったら切り替えない
                    from_disk && (h.split_cache[split] = sd)
                    h.sess = new_sess
                    E.state_json(h.sess)
                end
                resp === nothing ? _send_err(sock, 409, "reload_forbidden_while_running", "session started during load") :
                                   _send_json(sock, 200, resp)
                return

            elseif path == "/api/translate"
                # 厳格一方向・読み取り専用：値コピー snapshot のみを作成しセッションを一切変更しない
                snap = lock(h.lock) do
                    build_snapshot(h.sess)
                end
                tr = T.translate_snapshot(snap)
                resp = "{\"ok\":true,\"mode\":" * _json_escape(tr.mode) *
                       ",\"read_only\":" * (tr.read_only ? "true" : "false") *
                       ",\"phenomenal_claim\":" * _json_escape(tr.phenomenal_claim) *
                       ",\"guard_tripped\":" * (tr.guard_tripped ? "true" : "false") *
                       ",\"summary_ja\":" * _json_escape(tr.summary_ja) * "}"
                _send_json(sock, 200, resp)
                return
            else
                _send_err(sock, 404, "not_found", "Unknown POST route")
                return
            end
        end

        _send_err(sock, 405, "method_not_allowed", "Only GET and POST are allowed")
    catch ex
        try
            _send_err(sock, 500, "internal_error", string(typeof(ex)))
        catch
        end
    finally
        try; close(sock); catch; end
    end
end

"重み: out/dev_eval_weights.json が在ればそれ、無ければ合成気象の窓 1..6 で当てた重み（SYNTHETIC_FIT、実気象の較正ではない）。"
function default_fit(weights_path::AbstractString)
    isfile(weights_path) && return C.load_weights(weights_path)
    sd = C.synthetic_split()
    segs, _ = C.segs_of(sd)
    return C.fit_all(sd, segs, 1:6; cutoff=C.main_start_index(7), label="SYNTHETIC_FIT (not real weather)"), ""
end

function start_server(; port::Int=DEFAULT_PORT, cache_root::AbstractString=C.DEFAULT_CACHE_ROOT,
                      initial_split::AbstractString="synthetic", allow_mock::Bool=false,
                      weights_path::AbstractString=WEIGHTS_PATH, max_body_bytes::Int=MAX_BODY_BYTES,
                      eval_unlock_path::AbstractString=EVAL_UNLOCK_PATH,
                      fit::Union{Nothing,C.FitSet}=nothing)::ServerHandle
    fs, wsha = fit === nothing ? default_fit(weights_path) : (fit, "")
    E.EVAL_STATUS[] = eval_status_text()
    ui_tpl = read(UI_HTML_PATH, String)
    # 127.0.0.1（Sockets.localhost）限定バインド
    actual_port, srv = if port == 0
        Sockets.listenany(Sockets.localhost, 18300)
    else
        port, Sockets.listen(Sockets.localhost, port)
    end
    tmp = C.synthetic_split()
    sess0 = E.create_session(tmp, fs; weights_sha=wsha)
    handle = ServerHandle(srv, DEFAULT_HOST, Int(actual_port), _gen_token(), String(cache_root), allow_mock, fs, wsha,
                          String(eval_unlock_path), ReentrantLock(), sess0, ui_tpl, max_body_bytes, true, nothing,
                          Dict{String,C.SplitData}("synthetic" => tmp))
    if initial_split != "synthetic"
        sd = load_split_data(handle, String(initial_split))
        handle.split_cache[String(initial_split)] = sd
        handle.sess = E.create_session(sd, fs; weights_sha=wsha)
    end
    handle.task = @async begin
        while handle.running
            sock = try
                accept(handle.server)
            catch
                break
            end
            @async _handle_client(handle, sock)
        end
    end
    return handle
end

function stop_server!(h::ServerHandle)
    h.running = false
    try; close(h.server); catch; end
    return nothing
end

end # module

function _cli_main(args)
    port = UBM4r3Server.DEFAULT_PORT
    cache_root = UBM4r3Server.C.DEFAULT_CACHE_ROOT
    split = "synthetic"
    i = 1
    while i <= length(args)
        if args[i] == "--port" && i < length(args)
            port = parse(Int, args[i+1]); i += 2
        elseif args[i] == "--cache-root" && i < length(args)
            cache_root = args[i+1]; i += 2
        elseif args[i] == "--split" && i < length(args)
            split = args[i+1]; i += 2
        else
            i += 1
        end
    end
    h = UBM4r3Server.start_server(; port=port, cache_root=cache_root, initial_split=split)
    println("[UBM-4r3] Listening strictly on http://$(h.host):$(h.port)/  (open it in a local browser)")
    println("[UBM-4r3] split=$(h.sess.split) data_type=$(h.sess.data_type) weights=$(h.fit.label) phenomenal_claim=not_certified")
    println("[UBM-4r3] Data: Open-Meteo (ERA5 Reanalysis / national weather services), CC BY 4.0. Press Ctrl+C to stop.")
    flush(stdout)
    try
        wait(h.task)
    catch ex
        ex isa InterruptException || rethrow(ex)
    finally
        UBM4r3Server.stop_server!(h)
    end
end

if abspath(PROGRAM_FILE) == @__FILE__
    _cli_main(ARGS)
end
