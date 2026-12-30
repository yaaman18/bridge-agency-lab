# Stage AT5-REAL Phase B: Mac 実時間ライブ・サーバ（承認 #161 / #162）。
# 凍結コア experiments/at5_r2_real_core/at5_real_core.jl を 1 バイトも変えずに、起動時に単一 read したバイト列を
# SHA-256 照合（凍結マニフェスト freeze-at5-r2-real-core.txt と期待値の両方）したうえで、まさにそのバイト列を include_string する。
# 呼ぶのは AT5RealCore.make_agent / step_agent! / state_hash / project_to_core_input だけ。ほかは個体のフィールドを読むだけ。
# 通訳（日本語の状態解説）は一方向・読取専用で、生成前後の state_hash のビット一致を毎歩確かめて返す。コアには一切戻さない。
# 依存は標準ライブラリ Sockets・SHA・Dates・Printf・Random だけ（JSON は自前の軽量パーサ・エンコーダ）。
# phenomenal_claim = :not_certified に固定。用語は「運用中の重み更新（連続学習）」。
#
# 使い方（リポジトリ直下から）:
#   julia experiments/at5_mac_live/at5_mac_server.jl --mode serve [--port 8768]
#   julia experiments/at5_mac_live/at5_mac_server.jl --mode replay experiments/at5_mac_live/recordings/session_<...>.jsonl
#   julia experiments/at5_mac_live/at5_mac_server.jl --mode verify

using Sockets, SHA, Dates, Printf, Random

const LIVE_DIR = @__DIR__
const EXP_DIR = dirname(LIVE_DIR)
const REPO_DIR = dirname(EXP_DIR)
const MANIFEST_PATH = joinpath(EXP_DIR, "freeze-at5-r2-real-core.txt")
const CORE_REL = "experiments/at5_r2_real_core/at5_real_core.jl"
const CORE_PATH = joinpath(REPO_DIR, CORE_REL)
const EXPECTED_CORE_SHA = "e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22"
const UI_PATH = joinpath(LIVE_DIR, "ui", "index.html")
const REC_DIR = joinpath(LIVE_DIR, "recordings")
const MAX_BODY = 16 * 1024
const MAX_HEADER = 8 * 1024
const PHENOMENAL_CLAIM = "not_certified"

# ---- 認証コアの単一読込と照合 ----
# manifest_text の中の CORE_REL 行の SHA と期待値と core_bytes の SHA の 3 者一致を求める。不一致は error。
function core_gate(core_bytes::Vector{UInt8}, manifest_text::AbstractString)
    man_sha = ""
    for ln in split(manifest_text, '\n')
        m = match(r"^([0-9a-f]{64})\s+\*?(\S+)\s*$", ln)
        m !== nothing && m.captures[2] == CORE_REL && (man_sha = String(m.captures[1]))
    end
    man_sha == "" && error("core gate: manifest has no entry for $CORE_REL")
    man_sha == EXPECTED_CORE_SHA || error("core gate: manifest SHA $man_sha != expected $EXPECTED_CORE_SHA")
    got = bytes2hex(sha256(core_bytes))
    got == EXPECTED_CORE_SHA || error("core gate: core SHA $got != expected $EXPECTED_CORE_SHA (refusing to load)")
    got
end

const MANIFEST_TEXT = read(MANIFEST_PATH, String)
const CORE_BYTES = read(CORE_PATH)
const CORE_SHA = core_gate(CORE_BYTES, MANIFEST_TEXT)
include_string(Main, String(copy(CORE_BYTES)), CORE_PATH)
using .AT5RealCore
const C = AT5RealCore
C.phenomenal_claim === :not_certified || error("phenomenal_claim must be :not_certified")

# ---- 自前の軽量 JSON ----
struct JSONError <: Exception
    msg::String
end
mutable struct JP
    s::Vector{UInt8}
    i::Int
    depth::Int
end
jpeek(p::JP) = p.i <= length(p.s) ? p.s[p.i] : 0x00
function jws!(p::JP)
    while p.i <= length(p.s) && p.s[p.i] in (0x20, 0x09, 0x0a, 0x0d)
        p.i += 1
    end
end
function jexpect!(p::JP, c::UInt8)
    jpeek(p) == c || throw(JSONError("expected '$(Char(c))' at $(p.i)"))
    p.i += 1
end
function jlit!(p::JP, lit::String, v)
    n = ncodeunits(lit)
    (p.i + n - 1 <= length(p.s) && String(p.s[p.i:p.i+n-1]) == lit) || throw(JSONError("bad literal at $(p.i)"))
    p.i += n
    v
end
function jhex4!(p::JP)
    p.i + 3 <= length(p.s) || throw(JSONError("short \\u escape"))
    v = tryparse(UInt16, String(p.s[p.i:p.i+3]); base = 16)
    v === nothing && throw(JSONError("bad \\u escape"))
    p.i += 4
    v
end
function jstring!(p::JP)
    jexpect!(p, UInt8('"'))
    io = IOBuffer()
    while true
        p.i <= length(p.s) || throw(JSONError("unterminated string"))
        c = p.s[p.i]
        p.i += 1
        if c == UInt8('"')
            break
        elseif c == UInt8('\\')
            p.i <= length(p.s) || throw(JSONError("bad escape"))
            e = p.s[p.i]
            p.i += 1
            if e == UInt8('"') || e == UInt8('\\') || e == UInt8('/')
                write(io, e)
            elseif e == UInt8('b'); write(io, 0x08)
            elseif e == UInt8('f'); write(io, 0x0c)
            elseif e == UInt8('n'); write(io, 0x0a)
            elseif e == UInt8('r'); write(io, 0x0d)
            elseif e == UInt8('t'); write(io, 0x09)
            elseif e == UInt8('u')
                u = jhex4!(p)
                if 0xd800 <= u <= 0xdbff
                    (jpeek(p) == UInt8('\\') && p.i + 1 <= length(p.s) && p.s[p.i+1] == UInt8('u')) || throw(JSONError("lone surrogate"))
                    p.i += 2
                    l = jhex4!(p)
                    0xdc00 <= l <= 0xdfff || throw(JSONError("bad surrogate pair"))
                    print(io, Char(0x10000 + ((UInt32(u) - 0xd800) << 10) + (UInt32(l) - 0xdc00)))
                elseif 0xdc00 <= u <= 0xdfff
                    throw(JSONError("lone surrogate"))
                else
                    print(io, Char(u))
                end
            else
                throw(JSONError("bad escape"))
            end
        elseif c < 0x20
            throw(JSONError("control char in string"))
        else
            write(io, c)
        end
    end
    s = String(take!(io))
    isvalid(s) || throw(JSONError("invalid UTF-8"))
    s
end
function jnumber!(p::JP)
    st = p.i
    jpeek(p) == UInt8('-') && (p.i += 1)
    isint = true
    if jpeek(p) == UInt8('0')
        p.i += 1
    elseif UInt8('1') <= jpeek(p) <= UInt8('9')
        while UInt8('0') <= jpeek(p) <= UInt8('9'); p.i += 1; end
    else
        throw(JSONError("bad number at $st"))
    end
    if jpeek(p) == UInt8('.')
        isint = false
        p.i += 1
        UInt8('0') <= jpeek(p) <= UInt8('9') || throw(JSONError("bad fraction at $st"))
        while UInt8('0') <= jpeek(p) <= UInt8('9'); p.i += 1; end
    end
    if jpeek(p) in (UInt8('e'), UInt8('E'))
        isint = false
        p.i += 1
        jpeek(p) in (UInt8('+'), UInt8('-')) && (p.i += 1)
        UInt8('0') <= jpeek(p) <= UInt8('9') || throw(JSONError("bad exponent at $st"))
        while UInt8('0') <= jpeek(p) <= UInt8('9'); p.i += 1; end
    end
    txt = String(p.s[st:p.i-1])
    if isint
        v = tryparse(Int64, txt)
        v !== nothing && return v
    end
    parse(Float64, txt)
end
function jvalue!(p::JP)
    jws!(p)
    c = jpeek(p)
    if c == UInt8('{')
        p.depth += 1
        p.depth > 32 && throw(JSONError("too deep"))
        p.i += 1
        d = Dict{String,Any}()
        jws!(p)
        if jpeek(p) == UInt8('}')
            p.i += 1
        else
            while true
                jws!(p)
                k = jstring!(p)
                jws!(p)
                jexpect!(p, UInt8(':'))
                d[k] = jvalue!(p)
                jws!(p)
                jpeek(p) == UInt8(',') ? (p.i += 1) : (jexpect!(p, UInt8('}')); break)
            end
        end
        p.depth -= 1
        return d
    elseif c == UInt8('[')
        p.depth += 1
        p.depth > 32 && throw(JSONError("too deep"))
        p.i += 1
        v = Any[]
        jws!(p)
        if jpeek(p) == UInt8(']')
            p.i += 1
        else
            while true
                push!(v, jvalue!(p))
                jws!(p)
                jpeek(p) == UInt8(',') ? (p.i += 1) : (jexpect!(p, UInt8(']')); break)
            end
        end
        p.depth -= 1
        return v
    elseif c == UInt8('"')
        return jstring!(p)
    elseif c == UInt8('t')
        return jlit!(p, "true", true)
    elseif c == UInt8('f')
        return jlit!(p, "false", false)
    elseif c == UInt8('n')
        return jlit!(p, "null", nothing)
    else
        return jnumber!(p)
    end
end
function json_parse(s::Union{String,Vector{UInt8}})
    p = JP(Vector{UInt8}(codeunits(s isa String ? s : String(copy(s)))), 1, 0)
    v = jvalue!(p)
    jws!(p)
    p.i == length(p.s) + 1 || throw(JSONError("trailing data at $(p.i)"))
    v
end

function jesc(io::IO, s::AbstractString)
    print(io, '"')
    for c in s
        if c == '"'; print(io, "\\\"")
        elseif c == '\\'; print(io, "\\\\")
        elseif c == '\n'; print(io, "\\n")
        elseif c == '\r'; print(io, "\\r")
        elseif c == '\t'; print(io, "\\t")
        elseif c < ' '; @printf(io, "\\u%04x", UInt32(c))
        else print(io, c)
        end
    end
    print(io, '"')
end
function jwrite(io::IO, x)
    if x === nothing
        print(io, "null")
    elseif x isa Bool
        print(io, x ? "true" : "false")
    elseif x isa Integer
        print(io, Int64(x))
    elseif x isa AbstractFloat
        isfinite(x) ? print(io, repr(Float64(x))) : print(io, "null")
    elseif x isa AbstractString
        jesc(io, x)
    elseif x isa Symbol
        jesc(io, String(x))
    elseif x isa AbstractDict
        print(io, '{')
        first = true
        for k in sort!(collect(keys(x)); by = string)
            first || print(io, ',')
            first = false
            jesc(io, string(k)); print(io, ':'); jwrite(io, x[k])
        end
        print(io, '}')
    elseif x isa NamedTuple
        print(io, '{')
        for (j, k) in enumerate(keys(x))
            j > 1 && print(io, ',')
            jesc(io, String(k)); print(io, ':'); jwrite(io, x[k])
        end
        print(io, '}')
    elseif x isa Union{AbstractVector,Tuple}
        print(io, '[')
        for (j, v) in enumerate(x)
            j > 1 && print(io, ',')
            jwrite(io, v)
        end
        print(io, ']')
    else
        error("jwrite: unsupported $(typeof(x))")
    end
end
json(x) = (io = IOBuffer(); jwrite(io, x); String(take!(io)))

# ---- 入力の検査（不正は 400） ----
struct BadRequest <: Exception
    msg::String
end
bad(msg) = throw(BadRequest(msg))
getk(d, k, default) = haskey(d, k) ? d[k] : default
function as_int(x, lo, hi, name)
    # 変換の前に範囲を検査する（巨大値で InexactError -> 500 にしない）
    if x isa Integer && !(x isa Bool)
        lo <= x <= hi || bad("$name out of range [$lo, $hi]")
    elseif x isa AbstractFloat
        (isfinite(x) && isinteger(x)) || bad("$name must be an integer")
        Float64(lo) <= x <= Float64(hi) || bad("$name out of range [$lo, $hi]")
    else
        bad("$name must be an integer")
    end
    Int(x)
end
function as_f64(x, lo, hi, name)
    (x isa Real && !(x isa Bool)) || bad("$name must be a number")
    v = Float64(x)
    (isfinite(v) && lo <= v <= hi) || bad("$name out of range [$lo, $hi]")
    v
end
as_bool(x, name) = x isa Bool ? x : bad("$name must be true/false")
function as_vec(x, n_lo, n_hi, name)
    x isa AbstractVector || bad("$name must be an array")
    n_lo <= length(x) <= n_hi || bad("$name length must be in [$n_lo, $n_hi]")
    x
end
const XLIM = 1.0e6

function parse_step(d::Dict{String,Any}, t::Int)
    dt = as_int(getk(d, "dt_ms", 100), 1, 60_000, "dt_ms")
    w = as_vec(getk(d, "wake", nothing), 2, 2, "wake")
    x1 = as_vec(getk(d, "x1", nothing), 4, 4, "x1")
    x2 = as_vec(getk(d, "x2", nothing), 4, 4, "x2")
    v = as_vec(getk(d, "valid", nothing), 2, 2, "valid")
    es = as_f64(getk(d, "env_stress", 1.0), 0.1, 10.0, "env_stress")
    sr = as_f64(getk(d, "storm_ratio", 0.0), 0.0, 1.0, "storm_ratio")
    f4(a, nm) = ntuple(i -> as_f64(a[i], -XLIM, XLIM, "$nm[$i]"), 4)
    C.CoreInput(t, dt, (as_int(w[1], 0, 3, "wake[1]"), as_int(w[2], 0, 3, "wake[2]")), f4(x1, "x1"), f4(x2, "x2"),
                (as_bool(v[1], "valid[1]"), as_bool(v[2], "valid[2]")), es, sr)
end
function parse_step_multi(d::Dict{String,Any}, t::Int)
    dt = as_int(getk(d, "dt_ms", 100), 1, 60_000, "dt_ms")
    fv = as_vec(getk(d, "feats_vec", nothing), 2, 16, "feats_vec")
    M = length(fv)
    wv = as_vec(getk(d, "wake_vec", nothing), M, M, "wake_vec")
    vv = as_vec(getk(d, "valid_vec", nothing), M, M, "valid_vec")
    feats = [Float64[as_f64(z, -XLIM, XLIM, "feats_vec[$m][$j]") for (j, z) in enumerate(as_vec(fv[m], 2, 64, "feats_vec[$m]"))] for m in 1:M]
    wakes = [as_int(wv[m], 0, 3, "wake_vec[$m]") for m in 1:M]
    valids = [as_bool(vv[m], "valid_vec[$m]") for m in 1:M]
    es = as_f64(getk(d, "env_stress", 1.0), 0.1, 10.0, "env_stress")
    sr = as_f64(getk(d, "storm_ratio", 0.0), 0.0, 1.0, "storm_ratio")
    ci = C.project_to_core_input(t, dt, wakes, feats, valids; env_stress = es, storm_ratio = sr)
    ci, M, [length(f) for f in feats]
end

# ---- 群と会話（セッション） ----
const SELECTABLE = (:CURIOSITY_ERR, :NAIVE_ONLINE, :RISK_ONLY, :Q_LINEAR_PLUS_I, :FIXED_WEIGHT, :SPLIT_WALLET)
const DEFAULT_CONTROLS = (:CURIOSITY_ERR, :NAIVE_ONLINE)
group_rho(k::Symbol) = k === :SPLIT_WALLET ? 30 : 50
new_agent(k::Symbol) = C.make_agent(k; rho = group_rho(k))
const ACT_LABEL = Dict(0 => "REST", 1 => "M1聴覚", 2 => "M2視覚", 3 => "ALL")

mutable struct Session
    id::String
    kinds::Vector{Symbol}
    agents::Vector{Any}
    t::Int
    rec_path::String
    last::Vector{Any}
end
const LOCK = ReentrantLock()
const SESSION = Ref{Session}()

f64bits(x::Float64) = string(reinterpret(UInt64, x); base = 16, pad = 16)
bitsf64(s::AbstractString) = reinterpret(Float64, parse(UInt64, s; base = 16))

function new_session(c2::Symbol, c3::Symbol; tag = "session")
    mkpath(REC_DIR)
    id = Dates.format(now(), "yyyymmdd_HHMMSS") * "_" * bytes2hex(rand(RandomDevice(), UInt8, 3))
    kinds = [:AT5_CORE, c2, c3]
    agents = Any[new_agent(k) for k in kinds]
    path = joinpath(REC_DIR, "$(tag)_$(id).jsonl")
    hdr = Dict{String,Any}("type" => "header", "session_id" => id, "core_sha256" => CORE_SHA, "groups" => [String(k) for k in kinds],
                           "rho" => [group_rho(k) for k in kinds], "phenomenal_claim" => PHENOMENAL_CLAIM,
                           "init_state_hash" => [C.state_hash(a) for a in agents], "created" => string(now()))
    open(io -> println(io, json(hdr)), path, "w")
    Session(id, kinds, agents, 0, path, Any[nothing, nothing, nothing])
end

cons_err(a) = Int64(a.E_env + a.E_body + a.E_diss - C.TOTAL_E)
function wnorm(a, k)
    s = 0.0
    for i in 1:4
        s += a.w[i, k] * a.w[i, k]
    end
    sqrt(s)
end
# 読むだけ（コアの in_known_tv_burst と同じ式をフィールドの読み取りだけで書く。コアの関数は呼ばない）
read_tv_flag(a, t) = (k = a.last_m1_slot; k > 0 && (t - a.last_m1_t <= 9) && a.n_assoc[k] >= 2.0 && a.p_assoc[k] < 0.30)

# 一方向・読取専用の通訳（コアの状態を読むだけ。返り値は表示にしか使わない）
function interpret(a, tel, t)::String
    a.alive || return "停止（残高枯渇）。この試行では復活しない（別試行のリスタートのみ）。"
    parts = String["生存・残高 $(a.E_body)"]
    act = tel.act
    if act == C.ACT_REST
        push!(parts, "休止（REST）で消費を抑える")
    else
        push!(parts, "行動 $(ACT_LABEL[act])")
    end
    tel.slot_used > 0 && push!(parts, @sprintf("聴覚の型をスロット%dに照合（p_assoc=%.2f）", tel.slot_used, a.p_assoc[tel.slot_used]))
    read_tv_flag(a, t) && push!(parts, "既知の雑音バーストとみなし聴覚の精査を控える")
    if tel.settled
        push!(parts, tel.hit_obs > 0 ? "予測が当たり補充 +$(tel.bonus)" : "予測が外れ罰 -$(tel.pen)（運用中の重み更新［連続学習］で補正）")
    elseif tel.pen > 0
        push!(parts, "視覚の誤答罰 -$(tel.pen)")
    end
    join(parts, "。") * "。"
end

function group_view(a, kind, tel, t)
    h_before = C.state_hash(a)
    interp = tel === nothing ? "初期状態（まだ歩いていない）。" : interpret(a, tel, t)
    h_after = C.state_hash(a)
    Dict{String,Any}(
        "kind" => String(kind), "rho" => group_rho(kind), "alive" => a.alive,
        "E_body" => a.E_body, "E_env" => a.E_env, "E_diss" => a.E_diss, "E_info" => a.E_info, "E_act" => a.E_act,
        "cons_err" => cons_err(a),
        "act" => tel === nothing ? 0 : tel.act, "act_label" => tel === nothing ? "-" : ACT_LABEL[tel.act],
        "risk" => tel === nothing ? 0.0 : tel.risk_val, "salience" => tel === nothing ? 0.0 : tel.sal_val,
        "novelty" => tel === nothing ? 0.0 : tel.nov_val,
        "slot_used" => tel === nothing ? 0 : tel.slot_used, "settled" => tel === nothing ? false : tel.settled,
        "hit_obs" => tel === nothing ? 0 : tel.hit_obs, "bonus" => tel === nothing ? 0 : tel.bonus, "pen" => tel === nothing ? 0 : tel.pen,
        "slots" => [Dict{String,Any}("k" => k, "init" => a.proto_init[k], "p_assoc" => a.p_assoc[k], "g_gain" => a.g_gain[k],
                                     "n_assoc" => a.n_assoc[k], "w_norm" => wnorm(a, k)) for k in 1:C.K_SLOTS],
        "known_tv" => read_tv_flag(a, t),
        "state_hash" => h_after, "hash_before_interp" => h_before, "hash_after_interp" => h_after,
        "interp_noninterference" => h_before == h_after,
        "interp" => interp)
end

ci_record(ci) = Dict{String,Any}(
    "t" => ci.t, "dt_ms" => ci.dt_ms, "wake" => collect(ci.wake), "x1" => collect(ci.x1), "x2" => collect(ci.x2),
    "valid" => collect(ci.valid), "env_stress" => ci.env_stress, "storm_ratio" => ci.storm_ratio,
    "x1_bits" => f64bits.(collect(ci.x1)), "x2_bits" => f64bits.(collect(ci.x2)),
    "env_stress_bits" => f64bits(ci.env_stress), "storm_ratio_bits" => f64bits(ci.storm_ratio))

function ci_from_record(r)
    C.CoreInput(Int(r["t"]), Int(r["dt_ms"]), (Int(r["wake"][1]), Int(r["wake"][2])),
                ntuple(i -> bitsf64(r["x1_bits"][i]), 4), ntuple(i -> bitsf64(r["x2_bits"][i]), 4),
                (Bool(r["valid"][1]), Bool(r["valid"][2])), bitsf64(r["env_stress_bits"]), bitsf64(r["storm_ratio_bits"]))
end

# 1 歩（ロックの中で呼ぶ）
function do_step!(s::Session, mkci; src = "step", extra = Dict{String,Any}())
    t = s.t + 1
    ci = mkci(t)
    tels = Any[C.step_agent!(a, ci) for a in s.agents]
    s.t = t
    views = [group_view(s.agents[j], s.kinds[j], tels[j], t) for j in 1:3]
    rec = Dict{String,Any}("type" => "step", "t" => t, "src" => src, "input" => ci_record(ci),
                           "groups" => [Dict{String,Any}("kind" => String(s.kinds[j]), "act" => tels[j].act, "alive" => s.agents[j].alive,
                                                         "state_hash" => views[j]["state_hash"], "E_env" => s.agents[j].E_env,
                                                         "E_body" => s.agents[j].E_body, "E_diss" => s.agents[j].E_diss) for j in 1:3])
    merge!(rec, extra)
    open(io -> println(io, json(rec)), s.rec_path, "a")
    s.last = Any[tels...]
    Dict{String,Any}("ok" => true, "session_id" => s.id, "t" => t, "src" => src, "input" => ci_record(ci), "groups" => views,
                     "recording" => relpath(s.rec_path, REPO_DIR), "core_sha256" => CORE_SHA, "phenomenal_claim" => PHENOMENAL_CLAIM,
                     "total_e" => C.TOTAL_E)
end

function status_json(s::Session)
    Dict{String,Any}("ok" => true, "server" => "at5_mac_live", "core_sha256" => CORE_SHA, "core_path" => CORE_REL,
                     "phenomenal_claim" => PHENOMENAL_CLAIM, "session_id" => s.id, "t" => s.t,
                     "recording" => relpath(s.rec_path, REPO_DIR), "selectable_controls" => [String(k) for k in SELECTABLE],
                     "groups" => [group_view(s.agents[j], s.kinds[j], s.last[j], s.t) for j in 1:3], "total_e" => C.TOTAL_E)
end

# ---- リプレイ（録画 JSONL を凍結コアで最初から再実行してビット一致を確かめる） ----
replay_file(path::AbstractString) = replay_lines(readlines(path))
function replay_lines(all_lines::Vector{String})
    lines = filter(!isempty, all_lines)
    isempty(lines) && return (false, 0, "empty file")
    hdr = json_parse(lines[1])
    get(hdr, "type", "") == "header" || return (false, 0, "missing header")
    hdr["core_sha256"] == CORE_SHA || return (false, 0, "core SHA in recording $(hdr["core_sha256"]) != loaded $CORE_SHA")
    kinds = [Symbol(g) for g in hdr["groups"]]
    length(kinds) == 3 && kinds[1] === :AT5_CORE || return (false, 0, "bad groups")
    agents = [C.make_agent(kinds[j]; rho = Int(hdr["rho"][j])) for j in 1:3]
    for j in 1:3
        C.state_hash(agents[j]) == hdr["init_state_hash"][j] || return (false, 0, "init hash mismatch group $j")
    end
    n = 0
    was_alive = trues(3)
    for ln in lines[2:end]
        r = json_parse(ln)
        get(r, "type", "") == "step" || return (false, n, "unexpected line type")
        ci = ci_from_record(r["input"])
        ci.t == n + 1 || return (false, n, "non-sequential t $(ci.t)")
        (r["t"] isa Integer && !(r["t"] isa Bool) && r["t"] == n + 1) || return (false, n, "outer t $(r["t"]) != expected $(n + 1)")
        # 録画の読みやすい値と bits の一致（録画側の整合）
        for i in 1:4
            Float64(r["input"]["x1"][i]) === ci.x1[i] || return (false, n, "x1 text/bits mismatch at t=$(ci.t)")
            Float64(r["input"]["x2"][i]) === ci.x2[i] || return (false, n, "x2 text/bits mismatch at t=$(ci.t)")
        end
        Float64(r["input"]["env_stress"]) === ci.env_stress || return (false, n, "env_stress text/bits mismatch at t=$(ci.t)")
        Float64(r["input"]["storm_ratio"]) === ci.storm_ratio || return (false, n, "storm_ratio text/bits mismatch at t=$(ci.t)")
        for j in 1:3
            a = agents[j]
            tel = C.step_agent!(a, ci)
            g = r["groups"][j]
            g["kind"] == String(kinds[j]) || return (false, n, "kind mismatch")
            tel.act == g["act"] || return (false, n, "act mismatch t=$(ci.t) group $j")
            C.state_hash(a) == g["state_hash"] || return (false, n, "state_hash mismatch t=$(ci.t) group $j")
            a.E_body == g["E_body"] && a.E_env == g["E_env"] && a.E_diss == g["E_diss"] || return (false, n, "energy mismatch t=$(ci.t) group $j")
            a.alive == g["alive"] || return (false, n, "alive mismatch t=$(ci.t) group $j")
            cons_err(a) == 0 || return (false, n, "conservation error t=$(ci.t) group $j")
            (a.E_body >= 0 && a.E_env >= 0 && a.E_diss >= 0 && a.E_info >= 0 && a.E_act >= 0) || return (false, n, "negative pool t=$(ci.t) group $j")
            (!was_alive[j] && a.alive) && return (false, n, "revival t=$(ci.t) group $j")
            was_alive[j] = a.alive
        end
        n += 1
    end
    (true, n, "ok: $n steps x 3 groups, act/state_hash/E bit-identical, cons_err=0, non-negative, no revival")
end

# ---- HTTP（127.0.0.1 限定） ----
mutable struct Server
    port::Int
    token::String
    sock::Any
end
const SRV = Ref{Server}()

const REASON = Dict(200 => "OK", 400 => "Bad Request", 403 => "Forbidden", 404 => "Not Found", 405 => "Method Not Allowed",
                    413 => "Payload Too Large", 431 => "Request Header Fields Too Large", 500 => "Internal Server Error")
function respond(sock, code::Int, body::AbstractString; ctype = "application/json; charset=utf-8", extra = "")
    b = Vector{UInt8}(codeunits(body))
    hdr = "HTTP/1.1 $code $(get(REASON, code, "Error"))\r\nContent-Type: $ctype\r\nContent-Length: $(length(b))\r\n" *
          "Cache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\nReferrer-Policy: no-referrer\r\n" *
          extra * "Connection: close\r\n\r\n"
    write(sock, hdr)
    write(sock, b)
    flush(sock)
end
err_json(code, msg) = json(Dict{String,Any}("ok" => false, "status" => code, "error" => msg))

# ヘッダは \r\n\r\n まで最大 MAX_HEADER バイト
function read_head(sock)
    buf = UInt8[]
    while true
        eof(sock) && return nothing
        push!(buf, read(sock, UInt8))
        length(buf) > MAX_HEADER && return :too_large
        n = length(buf)
        n >= 4 && buf[n-3] == 0x0d && buf[n-2] == 0x0a && buf[n-1] == 0x0d && buf[n] == 0x0a && break
    end
    lines = split(String(buf[1:end-4]), "\r\n")
    rl = split(lines[1], ' ')
    length(rl) == 3 || return :bad
    hd = Dict{String,String}()
    for ln in lines[2:end]
        i = findfirst(':', ln)
        i === nothing && return :bad
        k = lowercase(strip(ln[1:i-1]))
        haskey(hd, k) && k in ("host", "origin", "content-length", "x-at5-csrf") && return :bad   # 重複は拒否
        hd[k] = strip(ln[i+1:end])
    end
    (String(rl[1]), String(rl[2]), hd)
end

function const_eq(a::AbstractString, b::AbstractString)
    x, y = codeunits(a), codeunits(b)
    length(x) == length(y) || return false
    acc = 0x00
    for i in eachindex(x)
        acc |= x[i] ⊻ y[i]
    end
    acc == 0x00
end
allowed_hosts(port) = ("127.0.0.1:$port", "localhost:$port")
allowed_origins(port) = ("http://127.0.0.1:$port", "http://localhost:$port")

function serve_index(sock, srv)
    nonce = bytes2hex(rand(RandomDevice(), UInt8, 16))
    html = read(UI_PATH, String)
    html = replace(html, "__AT5_CSRF_TOKEN__" => srv.token, "__CSP_NONCE__" => nonce, "__CORE_SHA__" => CORE_SHA)
    csp = "Content-Security-Policy: default-src 'none'; script-src 'nonce-$nonce'; style-src 'nonce-$nonce'; img-src 'self' data: blob:; " *
          "media-src 'self' blob: mediastream:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'\r\n"
    respond(sock, 200, html; ctype = "text/html; charset=utf-8", extra = csp)
end

function handle(sock, srv::Server)
    head = read_head(sock)
    head === nothing && return
    head === :too_large && return respond(sock, 431, err_json(431, "header too large"))
    head === :bad && return respond(sock, 400, err_json(400, "malformed request"))
    method, target, hd = head
    path = split(target, '?')[1]
    # DNS リバインディング対策: Host は 127.0.0.1:<port> / localhost:<port> だけ
    get(hd, "host", "") in allowed_hosts(srv.port) || return respond(sock, 403, err_json(403, "bad Host"))
    if method == "GET"
        path == "/" && return serve_index(sock, srv)
        path == "/api/status" && return respond(sock, 200, lock(() -> json(status_json(SESSION[])), LOCK))
        return respond(sock, 404, err_json(404, "not found"))
    end
    method == "POST" || return respond(sock, 405, err_json(405, "method not allowed"))
    path in ("/api/step", "/api/step_multi", "/api/reset") || return respond(sock, 404, err_json(404, "not found"))
    haskey(hd, "origin") && !(hd["origin"] in allowed_origins(srv.port)) && return respond(sock, 403, err_json(403, "bad Origin"))
    const_eq(get(hd, "x-at5-csrf", ""), srv.token) || return respond(sock, 403, err_json(403, "bad or missing CSRF token"))
    haskey(hd, "transfer-encoding") && return respond(sock, 400, err_json(400, "Transfer-Encoding not supported"))
    cl = tryparse(Int, get(hd, "content-length", ""))
    cl === nothing && return respond(sock, 400, err_json(400, "Content-Length required"))
    cl < 0 && return respond(sock, 400, err_json(400, "bad Content-Length"))
    if cl > MAX_BODY
        cl <= 1 << 20 && (try; read(sock, cl); catch; end)   # 応答前に読み捨て（RST で応答が消えないように）
        return respond(sock, 413, err_json(413, "body exceeds $MAX_BODY bytes"))
    end
    body = read(sock, cl)
    length(body) == cl || return respond(sock, 400, err_json(400, "short body"))
    local d
    try
        d = cl == 0 && path == "/api/reset" ? Dict{String,Any}() : json_parse(body)
    catch e
        return respond(sock, 400, err_json(400, e isa JSONError ? "invalid JSON: $(e.msg)" : "invalid JSON"))
    end
    d isa Dict{String,Any} || return respond(sock, 400, err_json(400, "JSON object required"))
    try
        out = lock(LOCK) do
            s = SESSION[]
            if path == "/api/step"
                do_step!(s, t -> parse_step(d, t); src = "step")
            elseif path == "/api/step_multi"
                info = Ref{Any}()
                r = do_step!(s, t -> (x = parse_step_multi(d, t); info[] = x; x[1]); src = "step_multi")
                r["multi_M"] = info[][2]
                r["multi_d"] = info[][3]
                r
            else
                ctl = getk(d, "controls", [String(k) for k in s.kinds[2:3]])
                ctl isa AbstractVector && length(ctl) == 2 && all(c -> c isa String, ctl) || bad("controls must be 2 group names")
                c2, c3 = Symbol(ctl[1]), Symbol(ctl[2])
                (c2 in SELECTABLE && c3 in SELECTABLE) || bad("controls must be among $(join(SELECTABLE, ", "))")
                c2 !== c3 || bad("controls must be distinct")
                SESSION[] = new_session(c2, c3; tag = startswith(basename(s.rec_path), "verify_") ? "verify" : "session")
                st = status_json(SESSION[])
                st["reset"] = true
                st["previous_session_id"] = s.id
                st
            end
        end
        respond(sock, 200, json(out))
    catch e
        e isa BadRequest && return respond(sock, 400, err_json(400, e.msg))
        rethrow()
    end
end

function start_server(port::Int; quiet = false)
    sock = Sockets.listen(ip"127.0.0.1", port)       # 外部インタフェースへは結ばない
    _, p = Sockets.getsockname(sock)
    srv = Server(Int(p), bytes2hex(rand(RandomDevice(), UInt8, 24)), sock)
    SRV[] = srv
    @async begin
        while isopen(sock)
            local c
            try
                c = accept(sock)
            catch
                break
            end
            @async begin
                tm = Timer(_ -> close(c), 15)
                try
                    handle(c, srv)
                catch e
                    quiet || (e isa Base.IOError || @warn "handler error" exception = (e, catch_backtrace()))
                    try; respond(c, 500, err_json(500, "internal error")); catch; end
                finally
                    close(tm)
                    close(c)
                end
            end
        end
    end
    srv
end

# ---- verify（実 HTTP の自律 E2E 検証） ----
function http_req(port, method, path; body = "", headers = Pair{String,String}[], host = "127.0.0.1:$port", clen = nothing)
    s = Sockets.connect(ip"127.0.0.1", port)
    b = Vector{UInt8}(codeunits(body))
    req = "$method $path HTTP/1.1\r\nHost: $host\r\n"
    for (k, v) in headers
        req *= "$k: $v\r\n"
    end
    (method == "POST") && (req *= "Content-Type: application/json\r\nContent-Length: $(clen === nothing ? length(b) : clen)\r\n")
    req *= "Connection: close\r\n\r\n"
    raw = UInt8[]
    try
        write(s, req)
        isempty(b) || write(s, b)
        raw = read(s)
    catch
    finally
        close(s)
    end
    txt = String(raw)
    i = findfirst("\r\n\r\n", txt)
    i === nothing && return (0, "")
    code = parse(Int, split(txt[1:i[1]-1], ' ')[2])
    (code, txt[i[end]+1:end])
end

function run_verify()
    results = Tuple{String,Bool}[]
    chk(name, ok) = (push!(results, (name, ok)); println(ok ? "  PASS " : "  FAIL ", name); ok)
    println("== AT5-REAL Phase B verify (core SHA $CORE_SHA)")
    # 1. コア照合と 1 バイト改変の拒否
    chk("V1a core SHA == expected (U8)", CORE_SHA == EXPECTED_CORE_SHA && bytes2hex(sha256(CORE_BYTES)) == EXPECTED_CORE_SHA)
    chk("V1b manifest line matches", occursin("$EXPECTED_CORE_SHA  $CORE_REL", MANIFEST_TEXT))
    mut = copy(CORE_BYTES); mut[div(length(mut), 2)] ⊻= 0x01
    rej1 = try; core_gate(mut, MANIFEST_TEXT); false; catch; true; end
    chk("V1c 1-byte mutated core rejected", rej1)
    badman = replace(MANIFEST_TEXT, EXPECTED_CORE_SHA => "0"^64)
    rej2 = try; core_gate(CORE_BYTES, badman); false; catch; true; end
    chk("V1d mutated manifest rejected", rej2)
    chk("V1e core accepted when intact", (try; core_gate(copy(CORE_BYTES), MANIFEST_TEXT) == EXPECTED_CORE_SHA; catch; false; end))

    SESSION[] = new_session(DEFAULT_CONTROLS...; tag = "verify")
    srv = start_server(0; quiet = true)
    port = srv.port
    println("  server on 127.0.0.1:$port")
    # 2. GET / と status
    code, html = http_req(port, "GET", "/")
    m = match(r"<meta name=\"at5-csrf\" content=\"([0-9a-f]{48})\"", html)
    chk("V2a GET / 200 + embedded CSRF token", code == 200 && m !== nothing && m.captures[1] == srv.token)
    tok = m === nothing ? "" : String(m.captures[1])
    chk("V2b UI has no external URL (CDN-free)", !occursin(r"(src|href)\s*=\s*\"(https?:)?//"i, html) && !occursin("@import", html))
    code, st = http_req(port, "GET", "/api/status")
    sj = json_parse(st)
    chk("V2c status phenomenal_claim == not_certified", code == 200 && sj["phenomenal_claim"] == "not_certified" && C.phenomenal_claim === :not_certified)
    chk("V2d status core_sha256 matches", sj["core_sha256"] == EXPECTED_CORE_SHA)
    chk("V2e status does not leak CSRF token", !occursin(srv.token, st))
    # 3. 拒否
    good = ["X-AT5-CSRF" => tok, "Origin" => "http://127.0.0.1:$port"]
    stepbody = json(Dict("wake" => [0, 0], "x1" => [0.0, 0.0, 0.0, 0.0], "x2" => [0.0, 0.0, 0.0, 0.0], "valid" => [true, true]))
    chk("V3a POST without CSRF -> 403", http_req(port, "POST", "/api/step"; body = stepbody)[1] == 403)
    chk("V3b POST wrong CSRF -> 403", http_req(port, "POST", "/api/step"; body = stepbody, headers = ["X-AT5-CSRF" => "0"^48])[1] == 403)
    chk("V3c POST bad Origin -> 403", http_req(port, "POST", "/api/step"; body = stepbody,
                                               headers = ["X-AT5-CSRF" => tok, "Origin" => "http://evil.example"])[1] == 403)
    chk("V3d bad Host -> 403", http_req(port, "GET", "/"; host = "evil.example:$port")[1] == 403 &&
                               http_req(port, "POST", "/api/step"; body = stepbody, headers = good, host = "attacker.test")[1] == 403)
    big = "{\"pad\":\"" * "a"^(MAX_BODY + 10) * "\"}"
    chk("V3e body > 16KB -> 413", http_req(port, "POST", "/api/step"; body = big, headers = good)[1] == 413)
    chk("V3f invalid JSON -> 400", http_req(port, "POST", "/api/step"; body = "{\"wake\":[0,", headers = good)[1] == 400)
    chk("V3g2 huge dt_ms = 1e30 -> 400 (not 500)", http_req(port, "POST", "/api/step"; headers = good,
                                                 body = replace(stepbody, "\"wake\":[0,0]" => "\"dt_ms\":1e30,\"wake\":[0,0]"))[1] == 400)
    chk("V3g out-of-range wake -> 400", http_req(port, "POST", "/api/step"; headers = good,
                                                 body = replace(stepbody, "\"wake\":[0,0]" => "\"wake\":[7,0]"))[1] == 400)
    chk("V3h rejected requests did not step", SESSION[].t == 0)

    # 4. 40 歩（/api/step）＋ 10 歩（/api/step_multi, M=3, d_m=3）
    rng = Xoshiro(73168501)
    seq = Dict{String,Any}[]
    side = 1
    for t in 1:30
        w1, w2, v1, v2 = 0, 0, true, true
        x1 = [0.02 * randn(rng) for _ in 1:4]; x2 = [0.02 * randn(rng) for _ in 1:4]
        sr = 0.0
        if t in (1, 6, 11)                       # 通常随伴（音 → 4 歩後に視覚 右/左）
            side = t == 6 ? -1 : 1
            w1 = 3; x1 = side > 0 ? [0.9, 0.7, 0.1, 0.05] : [0.9, 0.05, 0.1, 0.7]
        end
        if t in (5, 10, 15)
            w2 = 3; x2 = [0.5, 0.8, 0.7 * (t == 10 ? -1 : 1), 0.0]
        end
        if 16 <= t <= 25                         # 持続 Noisy TV（聴覚の連続雑音、視覚は従わない）
            w1 = 3; x1 = [randn(rng) for _ in 1:4]
        end
        t in (26, 27) && (v1 = false)            # 欠測
        t == 28 && (v2 = false)
        t == 29 && (sr = 0.62)                   # 嵐ショック
        push!(seq, Dict{String,Any}("wake" => [w1, w2], "x1" => x1, "x2" => x2, "valid" => [v1, v2], "env_stress" => t >= 20 ? 1.5 : 1.0,
                                    "storm_ratio" => sr, "dt_ms" => 100))
    end
    all_ok, nonint_ok, hash_ok = true, true, true
    resp = Dict{String,Any}[]
    for b in seq
        c, r = http_req(port, "POST", "/api/step"; body = json(b), headers = good)
        c == 200 || (all_ok = false; continue)
        push!(resp, json_parse(r))
    end
    for t in 1:10                                # M=3, d_m=3 のラズパイ契約
        tt = 30 + t
        fv = [[0.1 * randn(rng) + (t == 2 ? 0.9 : 0.0), 0.3, 0.1], [0.2, 0.1 * randn(rng), t == 6 ? 0.7 : -0.05], [0.5, 0.5, 0.5]]
        b = Dict{String,Any}("wake_vec" => [t == 2 ? 3 : 0, t == 6 ? 3 : 0, 1], "feats_vec" => fv, "valid_vec" => [true, true, t != 9],
                             "env_stress" => 1.0, "storm_ratio" => 0.0, "dt_ms" => 100)
        c, r = http_req(port, "POST", "/api/step_multi"; body = json(b), headers = good)
        c == 200 || (all_ok = false; continue)
        j = json_parse(r)
        (j["multi_M"] == 3 && all(==(3), j["multi_d"])) || (all_ok = false)
        push!(resp, j)
    end
    for t in 41:50                               # 枯渇（嵐の連続、t=47 で完全散逸）と不復活
        b = Dict{String,Any}("wake" => [3, 3], "x1" => [0.9, 0.7, 0.1, 0.05], "x2" => [0.5, 0.8, 0.7, 0.0], "valid" => [true, true],
                             "env_stress" => 1.5, "storm_ratio" => t <= 46 ? 0.62 : t == 47 ? 1.0 : 0.0, "dt_ms" => 100)
        c, r = http_req(port, "POST", "/api/step"; body = json(b), headers = good)
        c == 200 || (all_ok = false; continue)
        push!(resp, json_parse(r))
    end
    chk("V4a 40 x /api/step + 10 x /api/step_multi all 200 (M=3, d_m=3)", all_ok && length(resp) == 50)
    cons_ok = all(r -> all(g -> g["cons_err"] == 0, r["groups"]), resp)
    chk("V4b cons_err == 0 for all 50 steps x 3 groups", cons_ok)
    for r in resp, g in r["groups"]
        (g["interp_noninterference"] && g["hash_before_interp"] == g["hash_after_interp"] == g["state_hash"]) || (nonint_ok = false)
    end
    chk("V4c read-only interpreter: state_hash identical before/after interp", nonint_ok)
    # 直接の非干渉: 通訳を 1000 回呼んでも状態は変わらない
    s = SESSION[]
    hs = [C.state_hash(a) for a in s.agents]
    for _ in 1:1000, j in 1:3
        interpret(s.agents[j], s.last[j], s.t)
    end
    chk("V4d interp x1000 leaves state_hash unchanged", hs == [C.state_hash(a) for a in s.agents])
    for (i, r) in enumerate(resp)
        r["t"] == i || (hash_ok = false)
    end
    chk("V4e t sequential 1..50", hash_ok)
    alive_hist = [[r["groups"][j]["alive"] for r in resp] for j in 1:3]
    dead_all = all(h -> !h[end], alive_hist)
    norevive = all(h -> all(i -> h[i] || !h[i+1], 1:length(h)-1), alive_hist)
    chk("V4f depletion reached for all groups and no revival", dead_all && norevive)
    chk("V4g all pools non-negative", all(r -> all(g -> g["E_body"] >= 0 && g["E_env"] >= 0 && g["E_diss"] >= 0, r["groups"]), resp))
    acts = Set(r["groups"][1]["act"] for r in resp[1:30])
    println("    AT5_CORE acts seen in t=1..30: ", sort!(collect(acts)), "; alive until t=",
            [something(findlast(identity, h), 0) for h in alive_hist])
    # 5. リプレイ
    rec = s.rec_path
    ok, n, msg = replay_file(rec)
    chk("V5a replay of recorded JSONL: $msg", ok && n == 50)
    # 改竄した録画はリプレイで落ちる（負の対照）
    lines = readlines(rec)
    r12 = json_parse(lines[13]); r12["groups"][1]["state_hash"] = "0"^64; lines[13] = json(r12)   # メモリ上だけで改竄
    ok2, _, msg2 = replay_lines(lines)
    chk("V5b tampered recording rejected by replay ($msg2)", !ok2)
    for (lbl, f!) in (("env_stress text", r -> (r["input"]["env_stress"] = r["input"]["env_stress"] + 0.25)),
                      ("storm_ratio text", r -> (r["input"]["storm_ratio"] = r["input"]["storm_ratio"] == 0.0 ? 0.5 : 0.0)),
                      ("outer t", r -> (r["t"] = r["t"] + 1)))
        lt = readlines(rec)
        rt = json_parse(lt[13]); f!(rt); lt[13] = json(rt)   # メモリ上だけで単独改竄
        okt, _, msgt = replay_lines(lt)
        chk("V5c tampered $lbl alone rejected by replay ($msgt)", !okt)
    end
    lb = readlines(rec)
    rb = json_parse(lb[2]); rb["t"] = true; lb[2] = json(rb)   # 先頭ステップ行の t を Bool に（メモリ上だけ）
    okb, _, msgb = replay_lines(lb)
    chk("V5c tampered outer t=true at t=1 rejected by replay ($msgb)", !okb)
    # 6. 明示的別試行リスタート
    old_id = s.id
    c, r = http_req(port, "POST", "/api/reset"; body = json(Dict("controls" => ["RISK_ONLY", "SPLIT_WALLET"])), headers = good)
    rj = c == 200 ? json_parse(r) : Dict{String,Any}()
    init = [C.state_hash(new_agent(k)) for k in (:AT5_CORE, :RISK_ONLY, :SPLIT_WALLET)]
    chk("V6a reset -> new session, state_hash == fresh initial", c == 200 && rj["session_id"] != old_id && rj["t"] == 0 &&
                                                               [g["state_hash"] for g in rj["groups"]] == init && rj["groups"][3]["rho"] == 30)
    chk("V6b reset -> new JSONL file", c == 200 && SESSION[].rec_path != rec && isfile(SESSION[].rec_path))
    c, r = http_req(port, "POST", "/api/reset"; body = "", headers = good)
    rj = c == 200 ? json_parse(r) : Dict{String,Any}()
    chk("V6c reset (empty body keeps controls)", c == 200 && [g["kind"] for g in rj["groups"]] == ["AT5_CORE", "RISK_ONLY", "SPLIT_WALLET"])
    chk("V6d reset with unknown control -> 400", http_req(port, "POST", "/api/reset"; headers = good,
                                                          body = json(Dict("controls" => ["ALWAYS_ALL", "YOKED"])))[1] == 400)
    close(srv.sock)
    npass = count(last, results)
    println("== $npass/$(length(results)) checks passed; recording: $(relpath(rec, REPO_DIR))")
    if npass == length(results)
        println("VERIFY: PASS")
        return 0
    end
    println("VERIFY: FAIL")
    1
end

# ---- CLI ----
function main(args)
    mode, port, path = "serve", 8768, ""
    i = 1
    while i <= length(args)
        a = args[i]
        if a == "--mode"
            mode = args[i+1]; i += 2
            if mode == "replay" && i <= length(args) && !startswith(args[i], "--")
                path = args[i]; i += 1
            end
        elseif a == "--port"
            port = parse(Int, args[i+1]); i += 2
            1 <= port <= 65535 || error("bad port")
        else
            error("unknown argument: $a")
        end
    end
    if mode == "serve"
        SESSION[] = new_session(DEFAULT_CONTROLS...)
        srv = start_server(port)
        println("AT5-REAL Phase B live server: http://127.0.0.1:$(srv.port)/  (127.0.0.1 only)")
        println("core SHA-256 $CORE_SHA (verified)  phenomenal_claim = :not_certified")
        println("recording: $(relpath(SESSION[].rec_path, REPO_DIR))")
        println("Ctrl-C で停止")
        try
            wait(Condition())
        catch e
            e isa InterruptException || rethrow()
        end
        return 0
    elseif mode == "replay"
        isempty(path) && error("usage: --mode replay <jsonl_path>")
        ok, n, msg = replay_file(path)
        println(msg)
        println(ok ? "REPLAY: PASS" : "REPLAY: FAIL (after $n steps)")
        return ok ? 0 : 1
    elseif mode == "verify"
        return run_verify()
    end
    error("unknown mode: $mode")
end

exit(main(ARGS))
