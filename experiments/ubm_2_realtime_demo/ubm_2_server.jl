# UBM-2 ローカル HTTP/JSON サーバ（127.0.0.1 限定・CSRF/Host/Origin/Body 上限保護）
# 設計正本: discussion/notes/D-UBM-2-REALTIME-DEMO.md (r1.2 §1.4)
# 起動例: julia experiments/ubm_2_realtime_demo/ubm_2_server.jl --port 8765
module UBM2Server

using Sockets, SHA, TOML

include(joinpath(@__DIR__, "ubm_2_engine.jl"))
include(joinpath(@__DIR__, "ubm_2_translator.jl"))
using .UBM2Engine
using .UBM2Translator

const E = UBM2Engine
const T = UBM2Translator
const U = UBM2Engine.UBM1bCore

const DEFAULT_HOST = "127.0.0.1"
const DEFAULT_PORT = 8765
const MAX_BODY_BYTES = 16384
const MAX_STEPS_PER_CALL = 72
const UI_HTML_PATH = joinpath(@__DIR__, "ui", "index.html")
const PRED_TOML_PATH = joinpath(@__DIR__, "ubm_2_predictions.toml")

"コア状態への参照を一切含まない不変スナップショット値コピーを作成。"
function build_snapshot(sess::E.DemoSession)::T.TelemetrySnapshot
    ri = sess.intact.rt; si = ri.st
    rm = sess.mem_reset.rt; sm = rm.st
    ry = sess.yoked.rt; sy = ry.st
    cur_blk = sess.t == 0 ? 0 : ((sess.t - 1) ÷ U.BLOCK_LEN) + 1
    cons_max = max(ri.cons_err_max, rm.cons_err_max, ry.cons_err_max)
    h_tuple = (si.h[1, 1], si.h[1, 2], si.h[2, 1], si.h[2, 2], si.h[3, 1], si.h[3, 2])
    last_ev = isempty(ri.events) ? "" : String(ri.events[end])
    return T.TelemetrySnapshot(
        sess.t, U.T_MAX, cur_blk, String(sess.actual_source), sess.use_brake,
        cons_max, Int64(U.TOTAL_E),
        si.alive, si.alive_steps, si.pools.E_body, sum(ri.hits), sum(ri.forages), sum(ri.idles),
        si.ood_triggers, h_tuple, last_ev,
        sm.alive, sm.alive_steps, sm.pools.E_body, sum(rm.hits), sum(rm.forages),
        sy.alive, sy.alive_steps, sy.pools.E_body, sum(ry.hits), sum(ry.forages),
        length(sess.applied_cues), length(sess.pending_cues)
    )
end

mutable struct ServerHandle
    server::Sockets.TCPServer
    host::String
    port::Int
    token::String
    bundle::E.RealBundleCache
    lock::ReentrantLock
    sess::E.DemoSession
    ui_template::String
    max_body_bytes::Int
    running::Bool
    task::Union{Nothing, Task}
end

function _gen_token()::String
    raw = "ubm2|$(time_ns())|$(getpid())|$(objectid(Ref(0)))"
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
          "Connection: close\r\n\r\n"
    try
        write(sock, hdr)
        write(sock, bytes)
        flush(sock)
    catch
    end
end

function _send_json(sock::TCPSocket, code::Int, json_str::String)
    _send_response(sock, code, "application/json; charset=utf-8", json_str)
end

function _json_escape(s::AbstractString)::String
    s2 = replace(s, "\\" => "\\\\", "\"" => "\\\"", "\n" => "\\n", "\r" => "\\r", "\t" => "\\t")
    return "\"" * s2 * "\""
end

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
    raw_target = String(parts[2])
    path = String(split(raw_target, '?')[1])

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
        k = lowercase(strip(hl[1:idx-1]))
        v = strip(hl[idx+1:end])
        headers[k] = String(v)
    end

    if haskey(headers, "transfer-encoding")
        return (:err, 400, "chunked_not_supported", "Transfer-Encoding not supported")
    end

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
        host_hdr = get(headers, "host", "")
        if !_valid_host(host_hdr, h.port)
            _send_err(sock, 403, "invalid_host", "Host header must be 127.0.0.1:$(h.port) or localhost:$(h.port)")
            return
        end

        # 2. GET（固定 3 ルートのみ）
        if method == "GET"
            if path == "/"
                html = replace(h.ui_template, "__UBM2_TOKEN__" => h.token)
                _send_response(sock, 200, "text/html; charset=utf-8", html)
                return
            elseif path == "/api/health"
                resp = lock(h.lock) do
                    U.json_obj((
                        "ok" => true,
                        "schema_version" => E.SCHEMA_VERSION,
                        "phenomenal_claim" => E.PHENOMENAL_CLAIM,
                        "bind_host" => h.host,
                        "port" => h.port,
                        "real_bundle_available" => h.bundle.available,
                        "real_bundle_sha_ok" => h.bundle.sha_ok,
                        "actual_source" => h.sess.actual_source,
                        "translator_mode" => T.TRANSLATOR_MODE,
                        "translator_network" => "off"
                    ))
                end
                _send_json(sock, 200, resp)
                return
            elseif path == "/api/state"
                resp = lock(h.lock) do
                    E.state_json(h.sess; include_hist=true)
                end
                _send_json(sock, 200, resp)
                return
            else
                _send_err(sock, 404, "not_found", "Unknown GET route")
                return
            end
        end

        # 3. POST（固定 4 ルート：Origin 必須・Content-Type・X-UBM2-Token 必須）
        if method == "POST"
            if !haskey(headers, "origin") || !_valid_origin(headers["origin"], h.port)
                _send_err(sock, 403, "invalid_origin", "Missing or cross-origin POST rejected")
                return
            end
            if !haskey(headers, "content-type") || !_valid_json_ct(headers["content-type"])
                _send_err(sock, 415, "unsupported_media_type", "Content-Type must be application/json")
                return
            end
            if get(headers, "x-ubm2-token", "") != h.token
                _send_err(sock, 403, "invalid_token", "Missing or invalid X-UBM2-Token")
                return
            end

            payload = Dict{String,Any}()
            if !isempty(strip(body))
                parsed = try
                    U.parse_json(body)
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
                steps = Int(get(payload, "steps", 1))
                if steps < 1 || steps > MAX_STEPS_PER_CALL
                    _send_err(sock, 400, "invalid_steps", "steps must be in 1..$(MAX_STEPS_PER_CALL)")
                    return
                end
                resp = lock(h.lock) do
                    E.step_n!(h.sess, steps)
                    E.state_json(h.sess; include_hist=true)
                end
                _send_json(sock, 200, resp)
                return

            elseif path == "/api/reset"
                src = String(get(payload, "source", "real_eeg_s001_eval"))
                if !(src in ("real_eeg_s001_eval", "real_eeg_s002", "real_eeg_s001_dev", "synthetic", "human_interactive"))
                    _send_err(sock, 400, "invalid_source", "Unsupported source mode")
                    return
                end
                seed = Int64(get(payload, "seed", 882613101))
                use_brake = Bool(get(payload, "use_brake", false))
                noisy = Bool(get(payload, "noisy", false))
                resp = lock(h.lock) do
                    h.sess = E.create_session(; source=src, seed=seed, use_brake=use_brake,
                                              noisy=noisy, bundle=h.bundle)
                    E.state_json(h.sess; include_hist=true)
                end
                _send_json(sock, 200, resp)
                return

            elseif path == "/api/human_input"
                haskey(payload, "regime") || (_send_err(sock, 400, "missing_regime", "regime required"); return)
                regime = Int(payload["regime"])
                margin = Int(get(payload, "margin", 320))
                ood_spike = Bool(get(payload, "ood_spike", false))
                scale = String(get(payload, "scale", "all"))
                res, st_json = lock(h.lock) do
                    r = E.queue_human_cue!(h.sess; regime=regime, margin=margin, ood_spike=ood_spike, scale=scale)
                    r, E.state_json(h.sess; include_hist=false)
                end
                if !res.ok
                    _send_err(sock, res.code, res.reason, "Human cue rejected (target_block=$(res.target_block))")
                    return
                end
                out = "{\"ok\":true,\"target_block\":$(res.target_block),\"reason\":$(_json_escape(res.reason)),\"state\":$(st_json)}"
                _send_json(sock, 200, out)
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

function start_server(; port::Int=DEFAULT_PORT,
                      bundle_path::AbstractString="",
                      bundle_sha256::AbstractString="",
                      initial_source::AbstractString="real_eeg_s001_eval",
                      initial_seed::Integer=882613101,
                      max_body_bytes::Int=MAX_BODY_BYTES)::ServerHandle
    if isempty(bundle_path) && isfile(PRED_TOML_PATH)
        pred = TOML.parsefile(PRED_TOML_PATH)
        bundle_path = pred["external_assets"]["eval_bundle_path"]
        bundle_sha256 = pred["external_assets"]["eval_bundle_sha256"]
    end
    bundle = isempty(bundle_path) ?
        E.RealBundleCache(false, "", "", false, nothing, nothing, nothing, (0, 0), (0, 0), (0, 0)) :
        E.load_real_bundle(bundle_path, bundle_sha256; strict=false)
    ui_tpl = read(UI_HTML_PATH, String)
    sess = E.create_session(; source=initial_source, seed=initial_seed, use_brake=false, noisy=false, bundle=bundle)

    # 127.0.0.1（Sockets.localhost）限定バインド
    actual_port, srv = if port == 0
        Sockets.listenany(Sockets.localhost, 18000)
    else
        port, Sockets.listen(Sockets.localhost, port)
    end
    handle = ServerHandle(srv, DEFAULT_HOST, Int(actual_port), _gen_token(), bundle,
                          ReentrantLock(), sess, ui_tpl, max_body_bytes, true, nothing)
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
    port = UBM2Server.DEFAULT_PORT
    open_browser = false
    i = 1
    while i <= length(args)
        if args[i] == "--port" && i < length(args)
            port = parse(Int, args[i+1]); i += 2
        elseif args[i] == "--open"
            open_browser = true; i += 1
        else
            i += 1
        end
    end
    h = UBM2Server.start_server(; port=port)
    url = "http://$(h.host):$(h.port)/"
    println("[UBM-2] Listening strictly on $(url)")
    println("[UBM-2] source=$(h.sess.actual_source) real_bundle_available=$(h.bundle.available) phenomenal_claim=not_certified")
    println("[UBM-2] Press Ctrl+C to stop.")
    flush(stdout)
    if open_browser
        try; run(`open $(url)`); catch; end
    end
    try
        wait(h.task)
    catch ex
        ex isa InterruptException || rethrow(ex)
    finally
        UBM2Server.stop_server!(h)
    end
end

if abspath(PROGRAM_FILE) == @__FILE__
    _cli_main(ARGS)
end
