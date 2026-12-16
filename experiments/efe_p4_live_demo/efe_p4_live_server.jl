using SHA, Sockets, Random

const CORE = joinpath(@__DIR__, "..", "efe_p4r2_cpc_emergence", "efe_p4_core.jl")
const EXPECTED_CORE_SHA = "5c04c80699051a1fb0d43e66368d47eb55e99c3ec0e5f574d1ea3e376ffe6235"
@assert bytes2hex(sha256(read(CORE))) == EXPECTED_CORE_SHA "Frozen Stage P4r2 core SHA mismatch"

include(CORE)
using .P4
const C = P4
const P = C.P
const M = C.M
const S = C.S

pushfirst!(LOAD_PATH, normpath(joinpath(@__DIR__, "../..")))
import JSON
popfirst!(LOAD_PATH)

const UI_PATH = joinpath(@__DIR__, "ui", "index.html")
const DEFAULT_SEED = 73123801
const ALLOWED_MODES = (:CPC_COMP, :HOLISTIC_9, :SHUFFLE_WAVE, :NO_COMM)

struct HumanWaveEvent
    step_global::Int
    i::Int
    j::Int
    amp::Float64
end

mutable struct LiveSession
    seed::Int
    mode::Symbol
    b::C.World
    aA::C.Agent
    aB::C.Agent
    sched::Vector{Int}
    rng::Xoshiro
    cycle::Int
    u::Int
    global_step::Int
    # Per-cycle live state
    j_true::Int
    seen::C.PairWord
    word::C.PairWord
    sent::C.PairWord
    heard::C.PairWord
    dest::Int
    first_choice::Int
    meaning::Int
    visited::Vector{Int}
    p::Vector{Float64}
    released::Bool
    found::Bool
    initial_m::Int
    joined_hit::Bool
    # History & diagnostics
    history::Vector{Dict{String,Any}}
    events::Vector{HumanWaveEvent}
    pending_pokes::Vector{Tuple{Int,Int,Float64}}
    trails_A::Vector{Vector{Float64}}
    trails_B::Vector{Vector{Float64}}
    dialect_swapped::Bool
    swap_donor_seed::Int
    finished::Bool
end

function init_cycle!(st::LiveSession)
    st.cycle > P.cycles && (st.finished = true; return)
    st.u = 0
    st.j_true = st.sched[st.cycle]
    C.reset!(st.b.s, P.source)
    C.reset!(st.b.l, P.wait)
    st.seen = (0, 0)
    st.word = (0, 0)
    st.sent = (0, 0)
    st.heard = (0, 0)
    st.dest = 0
    st.first_choice = 0
    st.meaning = 0
    empty!(st.visited)
    fill!(st.p, 0.0)
    st.released = false
    st.found = false
    st.initial_m = C.observe(st.b, st.b.l).membrane
    st.joined_hit = false
    empty!(st.trails_A)
    empty!(st.trails_B)
end

function LiveSession(seed::Int=DEFAULT_SEED, mode::Symbol=:CPC_COMP)
    mode in ALLOWED_MODES || error("Unsupported mode: $mode")
    b = C.world()
    hol = (mode == :HOLISTIC_9)
    aA = C.agent(2 * seed, hol)
    aB = C.agent(2 * seed + 1, hol)
    sched = C.schedule(seed)
    rng = Xoshiro(S.rng_origin - seed)
    st = LiveSession(
        seed, mode, b, aA, aB, sched, rng,
        1, 0, 0,
        sched[1], (0,0), (0,0), (0,0), (0,0),
        0, 0, 0, Int[], zeros(9), false, false, P.M_max, false,
        Dict{String,Any}[], HumanWaveEvent[], Tuple{Int,Int,Float64}[],
        Vector{Float64}[], Vector{Float64}[], false, 0, false
    )
    init_cycle!(st)
    return st
end

function current_roles(st::LiveSession)
    if isodd(st.cycle)
        return (st.aA, st.aB, "A", "B")
    else
        return (st.aB, st.aA, "B", "A")
    end
end

function body_AB(st::LiveSession)
    if isodd(st.cycle)
        return (st.b.s, st.b.l)
    else
        return (st.b.l, st.b.s)
    end
end

function phase_name(u::Int)
    u <= 0 && return "待機 (開始前)"
    u < P.travel && return "① 環境波観測 (Speaker)"
    u < P.speak && return "② 対話域へ移動"
    u < P.choose && return "③ 有償波動対話 (CPC)"
    u < P.release && return "④ 拠点移動 (EFE選択)"
    return "⑤ 協調共鳴収穫・更新"
end

function step_one!(st::LiveSession)
    st.finished && return false
    if !C.both(st.b)
        st.finished = true
        return false
    end
    st.u += 1
    st.global_step += 1
    u = st.u
    c = st.cycle
    j = st.j_true
    training = c <= P.train
    s, l, spk_name, lst_name = current_roles(st)
    s.elapsed = l.elapsed = u - 1

    if u == P.speak
        st.meaning = C.code(st.seen)
        st.word = C.say(s, st.meaning, training)
        st.sent = st.mode == :NO_COMM ? (0, 0) : st.word
    end

    t = u - P.speak + 1
    if u < P.travel
        C.wave!(st.b, Tuple(P.source), C.environment(j, u))
        if !isempty(st.pending_pokes)
            for (pi, pj, amp) in st.pending_pokes
                st.b.W[pi, pj] += amp
                push!(st.events, HumanWaveEvent(st.global_step, pi, pj, amp))
            end
            empty!(st.pending_pokes)
        end
        st.seen = C.sense(st.seen, u, C.observe(st.b, st.b.s))
    elseif P.speak <= u < P.choose
        if mod1(t, P.block) == 1 && st.mode != :NO_COMM
            C.pay!(st.b, st.b.s, P.c_emit)
        end
        C.wave!(st.b, C.cell(st.b.s), C.alive(st.b.s) ? C.pulse(st.sent, t) : 0.0)
        if !isempty(st.pending_pokes)
            for (pi, pj, amp) in st.pending_pokes
                st.b.W[pi, pj] += amp
                push!(st.events, HumanWaveEvent(st.global_step, pi, pj, amp))
            end
            empty!(st.pending_pokes)
        end
        if mod1(t, P.block) == 1 + P.read_delay
            st.heard = C.decode(st.heard, cld(t, P.block), C.observe(st.b, st.b.l))
        end
    else
        C.wave!(st.b, (1, 1), 0.0)
        if !isempty(st.pending_pokes)
            for (pi, pj, amp) in st.pending_pokes
                st.b.W[pi, pj] += amp
                push!(st.events, HumanWaveEvent(st.global_step, pi, pj, amp))
            end
            empty!(st.pending_pokes)
        end
    end

    if u == P.choose
        if st.mode == :SHUFFLE_WAVE
            st.heard = C.splitid(rand(st.rng, 1:16), 4)
        end
        st.p = C.belief(l, st.heard)
        st.first_choice = st.dest = C.choose(l, C.observe(st.b, st.b.l), st.p, st.visited)
    end

    q, hit, ol = C.step!(st.b, u, j, training, st.released)
    st.released |= q in (P.R_full, P.R_late)
    if u == P.release
        st.joined_hit = hit
        if training && C.alive(st.b.s) && C.update!(s, st.meaning, st.word, hit ? :hit : :miss)
            C.pay!(st.b, st.b.s, P.c_upd)
        end
    end

    if u >= P.release && !st.found && C.alive(st.b.l)
        m = C.identify(ol)
        if m != 0
            st.found = true
            if training && C.update!(l, m, st.heard, ol.membrane == st.initial_m ? :hit : :late)
                C.pay!(st.b, st.b.l, P.c_upd)
            end
        elseif training && st.dest != 0 && C.near(ol.dx_prop, ol.dy_prop, st.dest) && ol.membrane < st.initial_m && length(st.visited) < P.retries
            push!(st.visited, st.dest)
            st.dest = C.choose(l, ol, st.p, st.visited)
        end
    end

    C.step_body!(st.b, st.b.s, u < P.travel ? Tuple(P.source) : u < P.choose ? Tuple(P.talk) : C.site(st.meaning))
    C.step_body!(st.b, st.b.l, st.dest == 0 ? Tuple(P.wait) : C.site(st.dest))

    if training
        C.forget!(s, C.observe(st.b, st.b.s))
        C.forget!(l, C.observe(st.b, st.b.l))
    end

    bA, bB = body_AB(st)
    push!(st.trails_A, [bA.x, bA.y])
    push!(st.trails_B, [bB.x, bB.y])
    length(st.trails_A) > 45 && popfirst!(st.trails_A)
    length(st.trails_B) > 45 && popfirst!(st.trails_B)

    if u == P.T
        st.b.env += sum(st.b.R)
        fill!(st.b.R, 0)
    end
    @assert C.energy(st.b) == P.E_env + 2 * P.E_init "5-pool energy conservation violated!"

    if !C.both(st.b)
        push!(st.history, Dict(
            "cycle" => c, "phase" => training ? "train" : "unseen",
            "speaker" => spk_name, "target" => j, "target_xy" => collect(C.splitid(j)),
            "sent" => collect(st.sent), "heard" => collect(st.heard),
            "choice" => st.first_choice, "hit" => (st.first_choice == j),
            "died" => true
        ))
        st.finished = true
        return true
    end

    if u == P.T
        push!(st.history, Dict(
            "cycle" => c, "phase" => training ? "train" : "unseen",
            "speaker" => spk_name, "target" => j, "target_xy" => collect(C.splitid(j)),
            "sent" => collect(st.sent), "heard" => collect(st.heard),
            "choice" => st.first_choice, "hit" => (st.first_choice == j),
            "died" => false
        ))
        st.b.s, st.b.l = st.b.l, st.b.s
        st.cycle += 1
        init_cycle!(st)
    end
    return true
end

function swap_dialect!(st::LiveSession)
    # Train an independent pair on another seed for 36 cycles and graft its B agent's lexicon into st.aB
    donor_seed = st.seed + 77 + (st.dialect_swapped ? 19 : 0)
    z = C.episode(donor_seed, st.mode == :HOLISTIC_9 ? :HOLISTIC_9 : :CPC_COMP)
    if z.snap !== nothing
        st.aB.tables = deepcopy(z.snap[2].tables)
    else
        # Fallback: independent random lexicon
        st.aB.tables = C.agent(2 * donor_seed + 1, st.mode == :HOLISTIC_9).tables
    end
    st.dialect_swapped = true
    st.swap_donor_seed = donor_seed
end

function norm_rows(mat::Matrix{Float64})
    out = Vector{Vector{Float64}}(undef, size(mat, 1))
    for i in 1:size(mat, 1)
        s = sum(@view mat[i, :])
        out[i] = [round(mat[i, j] / max(s, 1e-9), digits=3) for j in 1:size(mat, 2)]
    end
    return out
end

function lexicon_payload(ag::C.Agent)
    if length(ag.tables) == 1
        # Summarize 9x16 table as top word per meaning + marginal X/Y
        mat = ag.tables[1]
        best_w = [argmax(@view mat[m, :]) for m in 1:9]
        conf = [round(maximum(@view mat[m, :]) / max(sum(@view mat[m, :]), 1e-9), digits=3) for m in 1:9]
        return Dict("holistic" => true, "best_w" => best_w, "conf" => conf)
    else
        return Dict(
            "holistic" => false,
            "axis1" => norm_rows(ag.tables[1]),
            "axis2" => norm_rows(ag.tables[2])
        )
    end
end

function state_json(st::LiveSession)
    bA, bB = body_AB(st)
    _, _, spk_name, lst_name = current_roles(st)
    e0 = P.E_env + 2 * P.E_init
    etot = C.energy(st.b)
    train_hist = [h for h in st.history if h["phase"] == "train"]
    late_hist = [h for h in st.history if h["cycle"] >= P.late_start && h["cycle"] <= P.train]
    unseen_hist = [h for h in st.history if h["phase"] == "unseen"]
    rate(arr) = isempty(arr) ? nothing : round(count(h -> h["hit"], arr) / length(arr), digits=3)

    # Flatten W and R (row-major y=1..32, x=1..32)
    W_flat = Vector{Float64}(undef, P.N * P.N)
    R_flat = Vector{Int64}(undef, P.N * P.N)
    idx = 1
    for j in 1:P.N, i in 1:P.N
        W_flat[idx] = round(st.b.W[i, j], digits=3)
        R_flat[idx] = st.b.R[i, j]
        idx += 1
    end

    payload = Dict(
        "phenomenal_claim" => "not_certified",
        "seed" => st.seed,
        "mode" => String(st.mode),
        "cycle" => st.cycle,
        "max_cycles" => P.cycles,
        "train_cycles" => P.train,
        "is_unseen_phase" => st.cycle > P.train,
        "u" => st.u,
        "t_cyc" => P.T,
        "global_step" => st.global_step,
        "phase_label" => phase_name(st.u),
        "finished" => st.finished,
        "speaker" => spk_name,
        "listener" => lst_name,
        "target_site" => st.j_true,
        "target_xy" => collect(C.splitid(st.j_true)),
        "sent" => collect(st.sent),
        "heard" => collect(st.heard),
        "dest" => st.dest,
        "first_choice" => st.first_choice,
        "joined_hit" => st.joined_hit,
        "belief" => [round(v, digits=3) for v in st.p],
        "visited" => st.visited,
        "dialect_swapped" => st.dialect_swapped,
        "swap_donor_seed" => st.swap_donor_seed,
        "N" => P.N,
        "sites" => [collect(C.site(k)) for k in 1:9],
        "source" => collect(P.source),
        "talk" => collect(P.talk),
        "wait" => collect(P.wait),
        "W" => W_flat,
        "R" => R_flat,
        "agentA" => Dict("x" => round(bA.x, digits=2), "y" => round(bA.y, digits=2), "e" => bA.e, "m" => bA.m, "alive" => C.alive(bA), "trail" => st.trails_A),
        "agentB" => Dict("x" => round(bB.x, digits=2), "y" => round(bB.y, digits=2), "e" => bB.e, "m" => bB.m, "alive" => C.alive(bB), "trail" => st.trails_B),
        "E_max" => P.E_max,
        "M_max" => P.M_max,
        "pools" => Dict("R" => Int64(sum(st.b.R)), "E_env" => st.b.env, "E_A" => bA.e, "E_B" => bB.e, "E_diss" => st.b.diss, "E_total" => etot, "E0" => e0, "err" => etot - e0),
        "lexA" => lexicon_payload(st.aA),
        "lexB" => lexicon_payload(st.aB),
        "metrics" => Dict(
            "train_rate" => rate(train_hist),
            "late_rate" => rate(late_hist),
            "unseen_rate" => rate(unseen_hist),
            "n_events" => length(st.events)
        ),
        "history" => st.history[max(1, end - 17):end]
    )
    return JSON.json(payload)
end

function parse_http(sock)
    req_line = readline(sock)
    isempty(req_line) && return nothing
    parts = split(req_line, ' ')
    length(parts) < 2 && return nothing
    method, target = String(parts[1]), String(parts[2])
    content_length = 0
    while true
        line = readline(sock)
        (isempty(line) || line == "\r") && break
        if startswith(lowercase(line), "content-length:")
            content_length = parse(Int, strip(split(line, ':', limit=2)[2]))
        end
    end
    body = content_length > 0 ? String(read(sock, content_length)) : ""
    return (method, target, body)
end

function write_resp(sock, status::Int, ctype::String, body::String)
    reason = status == 200 ? "OK" : status == 400 ? "Bad Request" : "Not Found"
    bytes = Vector{UInt8}(codeunits(body))
    write(sock, "HTTP/1.1 $status $reason\r\nContent-Type: $ctype; charset=utf-8\r\nContent-Length: $(length(bytes))\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n")
    write(sock, bytes)
end

function run_unit()
    st = LiveSession(DEFAULT_SEED, :CPC_COMP)
    for _ in 1:200
        step_one!(st)
    end
    @assert C.energy(st.b) == P.E_env + 2 * P.E_init
    # Test human wave poke preserves 5-pool conservation and records event
    push!(st.pending_pokes, (16, 11, 6.0))
    step_one!(st)
    @assert length(st.events) == 1
    @assert C.energy(st.b) == P.E_env + 2 * P.E_init
    # Test JSON serialization and dialect swap
    js = state_json(st)
    @assert occursin("\"err\":0", js)
    swap_dialect!(st)
    @assert st.dialect_swapped
    # Test HTML exists
    @assert isfile(UI_PATH) && filesize(UI_PATH) > 1000
    println("LIVE_P4_UNIT_PASS core_sha=", EXPECTED_CORE_SHA, " step=", st.global_step, " err=0 events=", length(st.events))
end

function serve(port::Int)
    st = Ref(LiveSession(DEFAULT_SEED, :CPC_COMP))
    lck = ReentrantLock()
    server = listen(ip"127.0.0.1", port)
    println("Stage P4 CPC Live Physics Demo listening on http://127.0.0.1:$port/ (phenomenal_claim=not_certified)")
    flush(stdout)
    while true
        sock = accept(server)
        @async try
            req = parse_http(sock)
            req === nothing && return
            method, path, body = req
            if method == "GET" && (path == "/" || startswith(path, "/?"))
                write_resp(sock, 200, "text/html", read(UI_PATH, String))
            elseif method == "GET" && path == "/api/state"
                out = lock(lck) do; state_json(st[]); end
                write_resp(sock, 200, "application/json", out)
            elseif method == "POST" && path == "/api/step"
                n = 1
                if !isempty(body)
                    d = JSON.parse(body)
                    n = clamp(Int(get(d, "n", 1)), 1, 360)
                end
                out = lock(lck) do
                    for _ in 1:n
                        step_one!(st[]) || break
                    end
                    state_json(st[])
                end
                write_resp(sock, 200, "application/json", out)
            elseif method == "POST" && path == "/api/poke"
                d = JSON.parse(body)
                pi = clamp(Int(get(d, "i", 16)), 1, P.N)
                pj = clamp(Int(get(d, "j", 16)), 1, P.N)
                amp = clamp(Float64(get(d, "amp", 6.0)), -10.0, 10.0)
                out = lock(lck) do
                    push!(st[].pending_pokes, (pi, pj, amp))
                    state_json(st[])
                end
                write_resp(sock, 200, "application/json", out)
            elseif method == "POST" && path == "/api/reset"
                d = isempty(body) ? Dict() : JSON.parse(body)
                seed = Int(get(d, "seed", st[].seed))
                mode = Symbol(String(get(d, "mode", String(st[].mode))))
                mode in ALLOWED_MODES || (mode = :CPC_COMP)
                out = lock(lck) do
                    st[] = LiveSession(seed, mode)
                    state_json(st[])
                end
                write_resp(sock, 200, "application/json", out)
            elseif method == "POST" && path == "/api/swap_dialect"
                out = lock(lck) do
                    swap_dialect!(st[])
                    state_json(st[])
                end
                write_resp(sock, 200, "application/json", out)
            else
                write_resp(sock, 404, "text/plain", "Not Found")
            end
        catch e
            try write_resp(sock, 400, "text/plain", "Error: $(sprint(showerror, e))") catch end
        finally
            close(sock)
        end
    end
end

function main(args)
    if "--mode" in args
        idx = findfirst(==("--mode"), args)
        m = args[idx + 1]
        if m == "unit"
            run_unit()
            return
        end
    end
    port = 8767
    if "--port" in args
        idx = findfirst(==("--port"), args)
        port = parse(Int, args[idx + 1])
    end
    serve(port)
end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    main(ARGS)
end
