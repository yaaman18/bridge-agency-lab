# UBM-4r3 表示ラベル日本語拡充版ローカルデモ起動ラッパー（非検証・表示専用）
# 凍結済み正本 ubm_4r3_server.jl / ui/index.html（freeze-ubm-4r3-*.txt）は一切変更せず、
# ServerHandle.ui_template のみ ui/index_ja.html に差し替えて起動する。
include(joinpath(@__DIR__, "ubm_4r3_server.jl"))

function _demo_ui_main(args)
    port = UBM4r3Server.DEFAULT_PORT
    cache_root = UBM4r3Server.C.DEFAULT_CACHE_ROOT
    split = "live"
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
    ui_ja_path = joinpath(@__DIR__, "ui", "index_ja.html")
    h = UBM4r3Server.start_server(; port=port, cache_root=cache_root, initial_split=split)
    h.ui_template = read(ui_ja_path, String)
    println("[UBM-4r3-UI-JA] Listening strictly on http://$(h.host):$(h.port)/  (ui=index_ja.html, frozen core unchanged)")
    println("[UBM-4r3-UI-JA] split=$(h.sess.split) data_type=$(h.sess.data_type) weights=$(h.fit.label) phenomenal_claim=not_certified")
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
    _demo_ui_main(ARGS)
end
