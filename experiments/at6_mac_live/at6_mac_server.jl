# Stage AT6 Phase B: Mac 1 Hz 常駐ライブ・サーバ（仕様 S-AT6-PERSISTENT-REAL-CORE r1.0 §3、Phase A 承認 #163）。
# 凍結コア experiments/at6_persistent_core/at6_persistent_core.jl を 1 バイトも変えずに、起動時に単一 read したバイト列を
# SHA-256 照合（凍結マニフェスト freeze-at6-persistent-core.txt の行・期待値・バイト列の 3 者）したうえで、まさにそのバイト列を include_string する。
# 呼ぶのは AT6PersistentCore.make_agent / step_agent! / state_hash / project_to_core_input だけ。ほかは個体のフィールドを読むだけ。
# 通訳（日本語の状態解説）は一方向・読取専用で、生成前後の state_hash のビット一致を毎歩確かめて返す。コアには一切戻さない。
# 宿主停止スリープ偽装はしない: /api/step・/api/step_multi は毎回 3 群すべてを厳密に 1 歩進める。
# 依存は標準ライブラリ Sockets・SHA・Dates・Printf・Random だけ（JSON は自前の軽量パーサ・エンコーダ）。
# phenomenal_claim = :not_certified に固定。用語は「運用中の重み更新（連続学習）」。
#
# 使い方（リポジトリ直下から）:
#   julia experiments/at6_mac_live/at6_mac_server.jl --mode serve [--port 8769]
#   julia experiments/at6_mac_live/at6_mac_server.jl --mode replay experiments/at6_mac_live/recordings/session_<...>.jsonl
#   julia experiments/at6_mac_live/at6_mac_server.jl --mode verify

using Sockets, SHA, Dates, Printf, Random

const LIVE_DIR = @__DIR__
const EXP_DIR = dirname(LIVE_DIR)
const REPO_DIR = dirname(EXP_DIR)
const MANIFEST_PATH = joinpath(EXP_DIR, "freeze-at6-persistent-core.txt")
const CORE_REL = "experiments/at6_persistent_core/at6_persistent_core.jl"
const CORE_PATH = joinpath(REPO_DIR, CORE_REL)
const EXPECTED_CORE_SHA = "c5badf2fe1eb55d6bce691df6006a71894ff174196473ec683d90c5a901d6fbc"
const UI_PATH = joinpath(LIVE_DIR, "ui", "index.html")
const REC_DIR = Ref(joinpath(LIVE_DIR, "recordings"))   # verify は mktempdir() に差し替える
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
const MANIFEST_SHA = bytes2hex(sha256(MANIFEST_TEXT))
include_string(Main, String(copy(CORE_BYTES)), CORE_PATH)
using .AT6PersistentCore
const C = AT6PersistentCore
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
# 開窓中の強制拒否（409）。body は JSON 本文
struct Conflict <: Exception
    body::Dict{String,Any}
end
strict_int(x, name) = (x isa Integer && !(x isa Bool)) ? Int(x) : error("$name must be an integer (not Bool)")
strict_bool(x, name) = x isa Bool ? x : error("$name must be true/false")
strict_real(x, name) = (x isa Real && !(x isa Bool)) ? Float64(x) : error("$name must be a number (not Bool)")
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
    dt = as_int(getk(d, "dt_ms", 1000), 1, 60_000, "dt_ms")
    w = as_vec(getk(d, "wake", nothing), 2, 2, "wake")
    x1 = as_vec(getk(d, "x1", nothing), 4, 4, "x1")
    x2 = as_vec(getk(d, "x2", nothing), 4, 4, "x2")
    v = as_vec(getk(d, "valid", nothing), 2, 2, "valid")
    es = as_f64(getk(d, "env_stress", 1.0), 0.1, 64.0, "env_stress")
    sr = as_f64(getk(d, "storm_ratio", 0.0), 0.0, 1.0, "storm_ratio")
    f4(a, nm) = ntuple(i -> as_f64(a[i], -XLIM, XLIM, "$nm[$i]"), 4)
    C.CoreInput(t, dt, (as_int(w[1], 0, 3, "wake[1]"), as_int(w[2], 0, 3, "wake[2]")), f4(x1, "x1"), f4(x2, "x2"),
                (as_bool(v[1], "valid[1]"), as_bool(v[2], "valid[2]")), es, sr)
end
function parse_step_multi(d::Dict{String,Any}, t::Int)
    dt = as_int(getk(d, "dt_ms", 1000), 1, 60_000, "dt_ms")
    fv = as_vec(getk(d, "feats_vec", nothing), 2, 16, "feats_vec")
    M = length(fv)
    wv = as_vec(getk(d, "wake_vec", nothing), M, M, "wake_vec")
    vv = as_vec(getk(d, "valid_vec", nothing), M, M, "valid_vec")
    feats = [Float64[as_f64(z, -XLIM, XLIM, "feats_vec[$m][$j]") for (j, z) in enumerate(as_vec(fv[m], 2, 64, "feats_vec[$m]"))] for m in 1:M]
    wakes = [as_int(wv[m], 0, 3, "wake_vec[$m]") for m in 1:M]
    valids = [as_bool(vv[m], "valid_vec[$m]") for m in 1:M]
    es = as_f64(getk(d, "env_stress", 1.0), 0.1, 64.0, "env_stress")
    sr = as_f64(getk(d, "storm_ratio", 0.0), 0.0, 1.0, "storm_ratio")
    ci = C.project_to_core_input(t, dt, wakes, feats, valids; env_stress = es, storm_ratio = sr)
    ci, M, [length(f) for f in feats]
end

# ---- 群と会話（セッション） ----
const SELECTABLE = (:CURIOSITY_ERR, :SPLIT_WALLET, :FIXED_LAG_ONLY, :NAIVE_ONLINE, :RISK_ONLY, :Q_LINEAR_PLUS_I, :NO_KLIN, :FIXED_WEIGHT)
const DEFAULT_CONTROLS = (:CURIOSITY_ERR, :SPLIT_WALLET)
group_rho(k::Symbol) = k === :SPLIT_WALLET ? 20 : 50   # SPLIT_WALLET は CAL 確定の rho = 20
new_agent(k::Symbol) = C.make_agent(k; rho = group_rho(k))
const ACT_LABEL = Dict(0 => "REST", 1 => "M1聴覚", 2 => "M2視覚", 3 => "ALL")

mutable struct Session
    id::String
    kinds::Vector{Symbol}
    agents::Vector{Any}
    t::Int
    rec_path::String
    last::Vector{Any}
    last_dt_ms::Int     # 最後に成功した歩の dt_ms（0 = まだ歩いていない）
end
const LOCK = ReentrantLock()
const SESSION = Ref{Session}()

f64bits(x::Float64) = string(reinterpret(UInt64, x); base = 16, pad = 16)
bitsf64(s::AbstractString) = reinterpret(Float64, parse(UInt64, s; base = 16))

function new_session(c2::Symbol, c3::Symbol; tag = "session")
    mkpath(REC_DIR[])
    id = Dates.format(now(), "yyyymmdd_HHMMSS") * "_" * bytes2hex(rand(RandomDevice(), UInt8, 3))
    kinds = [:AT6_CORE, c2, c3]
    agents = Any[new_agent(k) for k in kinds]
    path = joinpath(REC_DIR[], "$(tag)_$(id).jsonl")
    hdr = Dict{String,Any}("type" => "header", "session_id" => id, "core_sha" => CORE_SHA, "manifest_sha" => MANIFEST_SHA,
                           "core_path" => CORE_REL, "groups" => [String(k) for k in kinds],
                           "rho" => [group_rho(k) for k in kinds], "phenomenal_claim" => PHENOMENAL_CLAIM,
                           "init_state_hash" => [C.state_hash(a) for a in agents], "created" => string(now()))
    open(io -> println(io, json(hdr)), path, "w")
    Session(id, kinds, agents, 0, path, Any[nothing, nothing, nothing], 0)
end

cons_err(a) = Int64(a.E_env + a.E_body + a.E_diss - C.TOTAL_E)
idle_eta_sec(a) = a.alive ? div(a.E_body, 2) : Int64(0)   # 1 Hz 静寂（b = 2/歩）換算の見込み秒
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
    parts = String[a.split ? "生存・残高 $(a.E_body)（E_info $(a.E_info) / E_act $(a.E_act)）" : "生存・残高 $(a.E_body)"]
    act = tel.act
    if act == C.ACT_REST
        push!(parts, "休止（REST）で消費を抑える")
    else
        push!(parts, "行動 $(ACT_LABEL[act])")
    end
    tel.slot_used > 0 && push!(parts, @sprintf("聴覚の型をスロット%dに照合（p_assoc=%.2f）", tel.slot_used, a.p_assoc[tel.slot_used]))
    tel.win_opened > 0 && push!(parts, "因果時間窓 [$(a.win_open + (a.fixed_lag ? 4 : 1))..$(a.win_expire)] を開く")
    tel.dropped_m1_edge && push!(parts, "窓が開いているので新しい聴覚の立上りは見送る")
    read_tv_flag(a, t) && push!(parts, "既知の雑音バーストとみなし聴覚の精査を控える")
    if tel.settled
        push!(parts, tel.hit_obs > 0 ? "予測が当たり補充 +$(tel.bonus)" : "予測が外れ罰 -$(tel.pen)（運用中の重み更新［連続学習］で補正）")
    elseif tel.pen > 0
        push!(parts, "視覚の誤答罰 -$(tel.pen)")
    end
    a.win_active && tel.win_opened == 0 && push!(parts, "窓 [..$(a.win_expire)] を待機中")
    join(parts, "。") * "。"
end

function group_view(a, kind, tel, t)
    h_before = C.state_hash(a)
    interp = tel === nothing ? "初期状態（まだ歩いていない）。" : interpret(a, tel, t)
    h_after = C.state_hash(a)
    Dict{String,Any}(
        "kind" => String(kind), "rho" => group_rho(kind), "alive" => a.alive,
        "E_body" => a.E_body, "E_env" => a.E_env, "E_diss" => a.E_diss, "E_info" => a.E_info, "E_act" => a.E_act,
        "cons_err" => cons_err(a), "idle_eta_sec" => idle_eta_sec(a),
        "act" => tel === nothing ? 0 : tel.act, "act_label" => tel === nothing ? "-" : ACT_LABEL[tel.act],
        "efe" => Dict{String,Any}("risk" => tel === nothing ? 0.0 : tel.risk_val, "salience" => tel === nothing ? 0.0 : tel.sal_val,
                                  "novelty" => tel === nothing ? 0.0 : tel.nov_val),
        "win" => Dict{String,Any}("active" => a.win_active, "open" => a.win_open, "expire" => a.win_expire, "slot" => a.win_slot,
                                  "p" => a.win_p),
        "latches" => Dict{String,Any}("m1_armed" => a.m1_armed, "m2_armed" => a.m2_armed),
        "slot_used" => tel === nothing ? 0 : tel.slot_used, "settled" => tel === nothing ? false : tel.settled,
        "hit_obs" => tel === nothing ? 0 : tel.hit_obs, "bonus" => tel === nothing ? 0 : tel.bonus, "pen" => tel === nothing ? 0 : tel.pen,
        "m1_edge" => tel === nothing ? false : tel.m1_edge, "m2_edge" => tel === nothing ? false : tel.m2_edge,
        "win_opened" => tel === nothing ? 0 : tel.win_opened,
        "slots" => [Dict{String,Any}("k" => k, "proto_init" => a.proto_init[k], "p_assoc" => a.p_assoc[k], "g_gain" => a.g_gain[k],
                                     "n_assoc" => a.n_assoc[k], "n_law" => a.n_law[k], "w_norm" => wnorm(a, k)) for k in 1:C.K_SLOTS],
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
    # Bool <: Integer の抜け穴を塞ぐ（true/false を 1/0 として受理しない）
    C.CoreInput(strict_int(r["t"], "input.t"), strict_int(r["dt_ms"], "input.dt_ms"),
                (strict_int(r["wake"][1], "input.wake[1]"), strict_int(r["wake"][2], "input.wake[2]")),
                ntuple(i -> bitsf64(r["x1_bits"][i]), 4), ntuple(i -> bitsf64(r["x2_bits"][i]), 4),
                (strict_bool(r["valid"][1], "input.valid[1]"), strict_bool(r["valid"][2], "input.valid[2]")), bitsf64(r["env_stress_bits"]), bitsf64(r["storm_ratio_bits"]))
end

# 生存個体の開窓だけを数える（死亡個体の win_active が残ってもリセット不能にしない）
any_win_active(s::Session) = any(a -> a.alive && a.win_active, s.agents)

# 1 歩（ロックの中で呼ぶ）。間引き・スキップはせず、3 群すべてを必ず 1 歩進める
function do_step!(s::Session, mkci; src = "step", extra = Dict{String,Any}())
    t = s.t + 1
    ci = mkci(t)
    tels = Any[C.step_agent!(a, ci) for a in s.agents]
    s.t = t
    s.last_dt_ms = ci.dt_ms
    views = [group_view(s.agents[j], s.kinds[j], tels[j], t) for j in 1:3]
    rec = Dict{String,Any}("type" => "step", "t" => t, "src" => src, "input" => ci_record(ci),
                           "groups" => [Dict{String,Any}("kind" => String(s.kinds[j]), "act" => tels[j].act, "alive" => s.agents[j].alive,
                                                         "state_hash" => views[j]["state_hash"], "E_env" => s.agents[j].E_env,
                                                         "E_body" => s.agents[j].E_body, "E_diss" => s.agents[j].E_diss,
                                                         "E_info" => s.agents[j].E_info, "E_act" => s.agents[j].E_act) for j in 1:3])
    merge!(rec, extra)
    open(io -> println(io, json(rec)), s.rec_path, "a")
    s.last = Any[tels...]
    Dict{String,Any}("ok" => true, "session_id" => s.id, "t" => t, "src" => src, "input" => ci_record(ci), "groups" => views,
                     "any_win_active" => any_win_active(s), "last_dt_ms" => s.last_dt_ms, "recording" => rec_label(s), "core_sha256" => CORE_SHA,
                     "phenomenal_claim" => PHENOMENAL_CLAIM, "total_e" => C.TOTAL_E)
end
rec_label(s::Session) = startswith(s.rec_path, REPO_DIR) ? relpath(s.rec_path, REPO_DIR) : basename(s.rec_path)

function status_json(s::Session)
    Dict{String,Any}("ok" => true, "server" => "at6_mac_live", "core_sha256" => CORE_SHA, "core_path" => CORE_REL,
                     "phenomenal_claim" => PHENOMENAL_CLAIM, "session_id" => s.id, "t" => s.t, "any_win_active" => any_win_active(s),
                     "last_dt_ms" => s.last_dt_ms, "recording" => rec_label(s), "selectable_controls" => [String(k) for k in SELECTABLE],
                     "groups" => [group_view(s.agents[j], s.kinds[j], s.last[j], s.t) for j in 1:3], "total_e" => C.TOTAL_E)
end

# ---- リプレイ（録画 JSONL を凍結コアで最初から再実行してビット一致を確かめる） ----
replay_file(path::AbstractString) = replay_lines(readlines(path))
function replay_lines(all_lines::Vector{String})
    try
        return replay_core(all_lines)
    catch e
        return (false, 0, "malformed recording: $(sprint(showerror, e))"[1:min(end, 200)])
    end
end
function replay_core(all_lines::Vector{String})
    lines = filter(!isempty, all_lines)
    isempty(lines) && return (false, 0, "empty file")
    hdr = json_parse(lines[1])
    get(hdr, "type", "") == "header" || return (false, 0, "missing header")
    get(hdr, "core_sha", "") == CORE_SHA || return (false, 0, "core SHA in recording $(get(hdr, "core_sha", "")) != loaded $CORE_SHA")
    get(hdr, "manifest_sha", "") == MANIFEST_SHA || return (false, 0, "manifest SHA in recording != loaded manifest")
    get(hdr, "phenomenal_claim", "") == PHENOMENAL_CLAIM || return (false, 0, "phenomenal_claim must be not_certified")
    kinds = [Symbol(g) for g in hdr["groups"]]
    length(kinds) == 3 && kinds[1] === :AT6_CORE || return (false, 0, "bad groups")
    all(k -> k in SELECTABLE, kinds[2:3]) || return (false, 0, "control group not selectable")
    [Int(hdr["rho"][j]) for j in 1:3] == [group_rho(k) for k in kinds] || return (false, 0, "rho mismatch")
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
            strict_real(r["input"]["x1"][i], "x1") === ci.x1[i] || return (false, n, "x1 text/bits mismatch at t=$(ci.t)")
            strict_real(r["input"]["x2"][i], "x2") === ci.x2[i] || return (false, n, "x2 text/bits mismatch at t=$(ci.t)")
        end
        strict_real(r["input"]["env_stress"], "env_stress") === ci.env_stress || return (false, n, "env_stress text/bits mismatch at t=$(ci.t)")
        strict_real(r["input"]["storm_ratio"], "storm_ratio") === ci.storm_ratio || return (false, n, "storm_ratio text/bits mismatch at t=$(ci.t)")
        length(r["groups"]) == 3 || return (false, n, "need 3 groups at t=$(ci.t)")
        for j in 1:3
            a = agents[j]
            tel = C.step_agent!(a, ci)
            g = r["groups"][j]
            g["kind"] == String(kinds[j]) || return (false, n, "kind mismatch")
            tel.act === g["act"] || return (false, n, "act mismatch t=$(ci.t) group $j")
            C.state_hash(a) == g["state_hash"] || return (false, n, "state_hash mismatch t=$(ci.t) group $j")
            (a.E_body === g["E_body"] && a.E_env === g["E_env"] && a.E_diss === g["E_diss"] && a.E_info === g["E_info"] &&
             a.E_act === g["E_act"]) || return (false, n, "energy mismatch t=$(ci.t) group $j")
            a.alive === g["alive"] || return (false, n, "alive mismatch t=$(ci.t) group $j")
            cons_err(a) == 0 || return (false, n, "conservation error t=$(ci.t) group $j")
            (a.E_body >= 0 && a.E_env >= 0 && a.E_diss >= 0 && a.E_info >= 0 && a.E_act >= 0) || return (false, n, "negative pool t=$(ci.t) group $j")
            (!was_alive[j] && a.alive) && return (false, n, "revival t=$(ci.t) group $j")
            was_alive[j] = a.alive
        end
        n += 1
    end
    (true, n, "ok: $n steps x 3 groups, act/alive/state_hash/E_env/E_body/E_diss/E_info/E_act bit-identical, cons_err=0, non-negative, no revival")
end

# ---- HTTP（127.0.0.1 限定） ----
mutable struct Server
    port::Int
    token::String
    sock::Any
end
const SRV = Ref{Server}()

const REASON = Dict(200 => "OK", 400 => "Bad Request", 403 => "Forbidden", 404 => "Not Found", 405 => "Method Not Allowed",
                    409 => "Conflict", 413 => "Payload Too Large", 431 => "Request Header Fields Too Large", 500 => "Internal Server Error")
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
        haskey(hd, k) && k in ("host", "origin", "content-length", "x-at6-csrf") && return :bad   # 重複は拒否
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
    html = replace(html, "__AT6_CSRF__" => srv.token, "__CSP_NONCE__" => nonce, "__CORE_SHA__" => CORE_SHA)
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
    # Origin があるときは Host と同一オリジンの厳密一致だけ（127.0.0.1 と localhost の交差組も拒否）
    haskey(hd, "origin") && lowercase(hd["origin"]) != "http://" * lowercase(hd["host"]) &&
        return respond(sock, 403, err_json(403, "Origin does not match Host"))
    if method == "GET"
        path == "/" && return serve_index(sock, srv)
        path == "/api/status" && return respond(sock, 200, lock(() -> json(status_json(SESSION[])), LOCK))
        return respond(sock, 404, err_json(404, "not found"))
    end
    method == "POST" || return respond(sock, 405, err_json(405, "method not allowed"))
    path in ("/api/step", "/api/step_multi", "/api/reset") || return respond(sock, 404, err_json(404, "not found"))
    haskey(hd, "origin") && !(lowercase(hd["origin"]) in allowed_origins(srv.port)) && return respond(sock, 403, err_json(403, "bad Origin"))
    const_eq(get(hd, "x-at6-csrf", ""), srv.token) || return respond(sock, 403, err_json(403, "bad or missing CSRF token"))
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
            win = any_win_active(s)
            if win && path != "/api/reset"
                # 開窓中のクロック低下（周期延長）は強制拒否。歩を進めず録画もしない
                dtq = as_int(getk(d, "dt_ms", 1000), 1, 60_000, "dt_ms")
                (s.last_dt_ms > 0 && dtq > s.last_dt_ms) &&
                    throw(Conflict(Dict{String,Any}("ok" => false, "status" => 409, "error" => "clock_slowdown_blocked_while_win_active",
                                                    "last_dt_ms" => s.last_dt_ms, "requested_dt_ms" => dtq)))
            elseif win
                throw(Conflict(Dict{String,Any}("ok" => false, "status" => 409, "error" => "reset_blocked_while_win_active")))
            end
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
        e isa Conflict && return respond(sock, 409, json(e.body))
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
    req = "$method $path HTTP/1.1\r\n" * (host === nothing ? "" : "Host: $host\r\n")
    for (k, v) in headers
        req *= "$k: $v\r\n"
    end
    (method == "POST" && clen !== false) && (req *= "Content-Type: application/json\r\nContent-Length: $(clen === nothing ? length(b) : clen)\r\n")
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
    i === nothing && return (0, "", "")
    code = parse(Int, split(txt[1:i[1]-1], ' ')[2])
    (code, txt[i[end]+1:end], txt[1:i[1]-1])
end

# 試験用の 1 歩の本文（UI の試験信号と同じ形）
quiet_body(; es = 1.0, sr = 0.0, v = (true, true)) =
    Dict{String,Any}("dt_ms" => 1000, "wake" => [0, 0], "x1" => [0.0, 0.0, 0.0, 0.0], "x2" => [0.0, 0.0, 0.0, 0.0], "valid" => collect(v),
                     "env_stress" => es, "storm_ratio" => sr)
m1_pulse(side) = (b = quiet_body(); b["wake"] = [3, 0]; b["x1"] = side > 0 ? [0.9, 0.7, 0.1, 0.05] : [0.9, 0.05, 0.1, 0.7]; b)
m2_pulse(vis) = (b = quiet_body(); b["wake"] = [0, 3]; b["x2"] = [0.5, 0.8, 0.7 * vis, 0.0]; b)

function run_verify()
    results = Tuple{String,Bool}[]
    chk(name, ok) = (push!(results, (name, ok)); println(ok ? "  PASS " : "  FAIL ", name); ok)
    println("== AT6 Phase B verify (core SHA $CORE_SHA)")
    rec_before = isdir(joinpath(LIVE_DIR, "recordings")) ? sort(readdir(joinpath(LIVE_DIR, "recordings"))) : String[]
    REC_DIR[] = mktempdir()                      # verify の録画は一時ディレクトリへ（recordings/ を汚さない）
    # 1. コア照合と 1 バイト改変の拒否
    chk("V1a core SHA == expected (3-way)", CORE_SHA == EXPECTED_CORE_SHA && bytes2hex(sha256(CORE_BYTES)) == EXPECTED_CORE_SHA)
    chk("V1b manifest line matches", occursin("$EXPECTED_CORE_SHA  $CORE_REL", MANIFEST_TEXT))
    mut = copy(CORE_BYTES); mut[div(length(mut), 2)] ⊻= 0x01
    chk("V1c 1-byte mutated core rejected", (try; core_gate(mut, MANIFEST_TEXT); false; catch; true; end))
    mut2 = vcat(copy(CORE_BYTES), UInt8[0x0a])
    chk("V1d core with 1 appended byte rejected", (try; core_gate(mut2, MANIFEST_TEXT); false; catch; true; end))
    badman = replace(MANIFEST_TEXT, EXPECTED_CORE_SHA => "0"^64)
    chk("V1e mutated manifest rejected", (try; core_gate(CORE_BYTES, badman); false; catch; true; end))
    noline = replace(MANIFEST_TEXT, CORE_REL => "experiments/at6_persistent_core/other.jl")
    chk("V1f manifest without core entry rejected", (try; core_gate(CORE_BYTES, noline); false; catch; true; end))
    chk("V1g core accepted when intact", (try; core_gate(copy(CORE_BYTES), MANIFEST_TEXT) == EXPECTED_CORE_SHA; catch; false; end))
    chk("V1h phenomenal_claim == :not_certified in core", C.phenomenal_claim === :not_certified)

    SESSION[] = new_session(DEFAULT_CONTROLS...; tag = "verify")
    srv = start_server(0; quiet = true)
    port = srv.port
    println("  server on 127.0.0.1:$port")
    # 2. GET / と status
    code, html, hh = http_req(port, "GET", "/")
    m = match(r"<meta name=\"at6-csrf\" content=\"([0-9a-f]{48})\"", html)
    chk("V2a GET / 200 + embedded CSRF token (24 bytes hex)", code == 200 && m !== nothing && m.captures[1] == srv.token)
    tok = m === nothing ? "" : String(m.captures[1])
    chk("V2b UI has zero external URLs (no http(s)://, no //host, no @import)",
        !occursin(r"https?://"i, html) && !occursin(r"(src|href)\s*=\s*\"//"i, html) && !occursin("@import", html))
    cspm = match(r"Content-Security-Policy: ([^\r\n]+)", hh)
    nm = match(r"nonce=\"([0-9a-f]{32})\"", html)
    chk("V2c CSP default-src 'none' + per-response nonce + connect-src 'self' + frame-ancestors 'none'",
        cspm !== nothing && nm !== nothing && occursin("default-src 'none'", cspm[1]) && occursin("'nonce-$(nm[1])'", cspm[1]) &&
        occursin("connect-src 'self'", cspm[1]) && occursin("frame-ancestors 'none'", cspm[1]) && !occursin("__CSP_NONCE__", html))
    _, html2, hh2 = http_req(port, "GET", "/")
    nm2 = match(r"nonce=\"([0-9a-f]{32})\"", html2)
    chk("V2d nonce differs per response", nm !== nothing && nm2 !== nothing && nm[1] != nm2[1])
    code, st = http_req(port, "GET", "/api/status")
    sj = json_parse(st)
    chk("V2e status phenomenal_claim == not_certified + any_win_active present",
        code == 200 && sj["phenomenal_claim"] == "not_certified" && sj["any_win_active"] === false)
    chk("V2f status core_sha256 matches + default controls CURIOSITY_ERR / SPLIT_WALLET(rho=20)",
        sj["core_sha256"] == EXPECTED_CORE_SHA && [g["kind"] for g in sj["groups"]] == ["AT6_CORE", "CURIOSITY_ERR", "SPLIT_WALLET"] &&
        sj["groups"][3]["rho"] == 20 && sj["groups"][3]["E_info"] == 7_200 && sj["groups"][3]["E_act"] == 28_800)
    chk("V2g status does not leak CSRF token", !occursin(srv.token, st))
    # 2'. UI の静的検査（既定 1 Hz・窓中のクロック低下の保留・レート選択）
    chk("V2h UI default period 1000 ms (1 Hz) and rate options 1/2/10 Hz",
        occursin("const DEFAULT_PERIOD_MS = 1000;", html) && occursin("value=\"1000\" selected", html) &&
        occursin("value=\"500\"", html) && occursin("value=\"100\"", html))
    chk("V2i UI guards slower clock while any_win_active (deferred until window closes)",
        occursin("function requestPeriod(", html) && occursin("if (reqMs > periodMs && (lastAnyWin || inFlight || stateUnknown))", html) &&
        occursin("pendingPeriodMs = reqMs", html) && occursin("窓開中（クロック維持）", html) &&
        occursin("if (pendingPeriodMs !== null && lastAnyWin !== true)", html))
    chk("V2k UI in-flight/unknown: stop/slowdown deferred while lastAnyWin || inFlight || stateUnknown, re-judged after 200",
        occursin("let stateUnknown = false;", html) &&
        occursin("if (lastAnyWin || inFlight || stateUnknown) { pendingStop = !pendingStop;", html) &&
        occursin("function applyPending() {\n  if (inFlight || stateUnknown) return;", html) &&
        occursin(r"if \(data !== null\) \{ inFlight = false; stateUnknown = false; stepIdx = data.t; lastAnyWin = Boolean\(data.any_win_active\); render\(data\); applyPending\(\); syncButtons\(\); return; \}", html) &&
        occursin("窓開中（変更保留）", html) && !occursin("inflight", html))
    chk("V2l UI reset guard: disabled + refused while lastAnyWin || inFlight || stateUnknown",
        occursin("\$(\"btnReset\").disabled = lastAnyWin || inFlight || stateUnknown;", html) &&
        occursin("if (lastAnyWin || inFlight || stateUnknown) { \$(\"msg\").textContent =", html) &&
        occursin("reset 失敗: \" + e.message; stateUnknown = true; }", html) && occursin("reset 失敗: ", html))
    so = html[findfirst("async function stepOnce() {", html)[1]:findfirst("function showLate()", html)[1]-1]
    chk("V2m UI step failure/409: pending kept, applyPending only after successful /api/status resync (no finally)",
        !occursin("finally", html) && count("applyPending()", so) == 2 &&
        occursin("stateUnknown = true; syncButtons();\n  const ok = await syncStatus();\n  inFlight = false;\n  if (ok) applyPending();", so) &&
        count("inFlight = false", so) == 2 &&
        findfirst("await syncStatus()", so)[1] < findlast("inFlight = false", so)[1] &&
        occursin("catch (e) { \$(\"msg\").textContent = \"status 失敗: \" + e.message; stateUnknown = true; return false; }\n  stateUnknown = false;", html) &&
        occursin("if (r.status !== 200) throw", html))
    chk("V2n UI restores periodMs from /api/status last_dt_ms while win open (initial load / reload / after 409)",
        occursin("if (j.any_win_active && Number.isInteger(j.last_dt_ms) && j.last_dt_ms > 0 && j.last_dt_ms < periodMs) {", html) &&
        occursin("setPeriod(j.last_dt_ms);", html) && occursin("\$(\"rate\").append(new Option(", html) &&
        occursin("stateUnknown = true; inFlight = true; syncButtons();\nsyncStatus().then(() => { inFlight = false; applyPending(); syncButtons(); });", html) && !occursin("fetch(\"/api/status\").then", html))
    chk("V2j UI sends every tick (no skip-on-quiet)", !occursin("skipQuiet", html) && occursin("setInterval(tick, periodMs)", html))
    # 3. 拒否（拒否された要求は歩を進めない）
    good = ["X-AT6-CSRF" => tok, "Origin" => "http://127.0.0.1:$port"]
    stepbody = json(quiet_body())
    chk("V3a POST without CSRF -> 403", http_req(port, "POST", "/api/step"; body = stepbody)[1] == 403)
    chk("V3b POST wrong CSRF -> 403", http_req(port, "POST", "/api/step"; body = stepbody, headers = ["X-AT6-CSRF" => "0"^48])[1] == 403)
    chk("V3c POST bad Origin -> 403", http_req(port, "POST", "/api/step"; body = stepbody,
                                               headers = ["X-AT6-CSRF" => tok, "Origin" => "http://evil.example"])[1] == 403)
    chk("V3d POST Origin with other port -> 403", http_req(port, "POST", "/api/step"; body = stepbody,
                                                           headers = ["X-AT6-CSRF" => tok, "Origin" => "http://127.0.0.1:$(port + 1)"])[1] == 403)
    tq = SESSION[].t
    chk("V3s Host=localhost + Origin=http://127.0.0.1 -> 403 (not stepped)",
        http_req(port, "POST", "/api/step"; body = stepbody, host = "localhost:$port",
                 headers = ["X-AT6-CSRF" => tok, "Origin" => "http://127.0.0.1:$port"])[1] == 403 && SESSION[].t == tq)
    chk("V3t Host=127.0.0.1 + Origin=http://localhost -> 403 (not stepped)",
        http_req(port, "POST", "/api/step"; body = stepbody,
                 headers = ["X-AT6-CSRF" => tok, "Origin" => "http://localhost:$port"])[1] == 403 && SESSION[].t == tq)
    chk("V3u same-origin localhost pair passes Origin/CSRF (case-insensitive; reaches JSON stage -> 400, not stepped)",
        http_req(port, "POST", "/api/step"; body = "x", host = "localhost:$port",
                 headers = ["X-AT6-CSRF" => tok, "Origin" => "HTTP://LOCALHOST:$port"])[1] == 400 && SESSION[].t == tq)
    chk("V3e bad Host -> 403 (GET and POST)", http_req(port, "GET", "/"; host = "evil.example:$port")[1] == 403 &&
                                              http_req(port, "POST", "/api/step"; body = stepbody, headers = good, host = "attacker.test")[1] == 403 &&
                                              http_req(port, "GET", "/api/status"; host = "127.0.0.1:$(port + 1)")[1] == 403)
    chk("V3f missing Host -> 403", http_req(port, "GET", "/"; host = nothing)[1] == 403)
    chk("V3g duplicate Host header -> 400", http_req(port, "GET", "/"; headers = ["Host" => "127.0.0.1:$port"])[1] == 400)
    big = "{\"pad\":\"" * "a"^(MAX_BODY + 10) * "\"}"
    chk("V3h body > 16 KiB -> 413", http_req(port, "POST", "/api/step"; body = big, headers = good)[1] == 413)
    chk("V3i invalid JSON -> 400", http_req(port, "POST", "/api/step"; body = "{\"wake\":[0,", headers = good)[1] == 400)
    chk("V3j huge dt_ms = 1e30 -> 400 (not 500)", http_req(port, "POST", "/api/step"; headers = good,
                                                 body = replace(stepbody, "\"dt_ms\":1000" => "\"dt_ms\":1e30"))[1] == 400)
    chk("V3k out-of-range wake / env_stress / storm_ratio -> 400",
        http_req(port, "POST", "/api/step"; headers = good, body = replace(stepbody, "\"wake\":[0,0]" => "\"wake\":[7,0]"))[1] == 400 &&
        http_req(port, "POST", "/api/step"; headers = good, body = replace(stepbody, "\"env_stress\":1.0" => "\"env_stress\":99.0"))[1] == 400 &&
        http_req(port, "POST", "/api/step"; headers = good, body = replace(stepbody, "\"storm_ratio\":0.0" => "\"storm_ratio\":1.5"))[1] == 400)
    mbody(M, d) = json(Dict{String,Any}("wake_vec" => zeros(Int, M), "feats_vec" => [zeros(d) for _ in 1:M], "valid_vec" => fill(true, M)))
    chk("V3l step_multi M=1 / M=17 / d_m=1 / d_m=65 -> 400",
        all(b -> http_req(port, "POST", "/api/step_multi"; headers = good, body = b)[1] == 400, (mbody(1, 4), mbody(17, 2), mbody(2, 1), mbody(2, 65))))
    chk("V3m missing Content-Length -> 400", http_req(port, "POST", "/api/step"; headers = good, clen = false)[1] == 400)
    chk("V3n PUT -> 405, unknown path -> 404", http_req(port, "PUT", "/api/step"; headers = good)[1] == 405 &&
                                               http_req(port, "GET", "/api/secret")[1] == 404)
    chk("V3o reset with bad Origin -> 403", http_req(port, "POST", "/api/reset"; body = "", headers = ["X-AT6-CSRF" => tok, "Origin" => "null"])[1] == 403)
    chk("V3p rejected requests did not step", SESSION[].t == 0)

    # 4. 1 Hz 平穏歩（AT6_CORE / CURIOSITY_ERR / SPLIT_WALLET(rho=20)）の厳密 b = 2 減衰
    resp = Dict{String,Any}[]
    all_ok = true
    post!(b; path = "/api/step") = (r = http_req(port, "POST", path; body = json(b), headers = good);
                                    r[1] == 200 ? (j = json_parse(r[2]); push!(resp, j); j) : (all_ok = false; nothing))
    for _ in 1:20
        post!(quiet_body())
    end
    ok_b2 = length(resp) == 20
    for (i, r) in enumerate(resp)
        for g in r["groups"]
            ok_b2 &= g["act"] == 0 && g["E_body"] == C.E_INIT - 2 * i && g["idle_eta_sec"] == div(g["E_body"], 2) && g["alive"]
        end
        ok_b2 &= r["groups"][3]["E_act"] == 28_800 - 2 * i && r["groups"][3]["E_info"] == 7_200 && r["input"]["dt_ms"] == 1000
    end
    chk("V4a 20 quiet 1 Hz steps: all 3 groups REST, E_body = 36000 - 2t exactly (b = 2), idle_eta_sec = E_body ÷ 2", ok_b2)
    chk("V4b quiet steps keep any_win_active == false", all(r -> r["any_win_active"] === false, resp))
    # 4'. 窓の開閉と any_win_active（AT6_CORE: τ = 4 の随伴パルス）
    j1 = post!(m1_pulse(1))
    g1 = j1["groups"][1]
    chk("V4c M1 pulse opens AT6_CORE window [t+1..t+8] and any_win_active == true",
        g1["win"]["active"] && g1["win"]["open"] == j1["t"] && g1["win"]["expire"] == j1["t"] + 8 && g1["win_opened"] == j1["t"] &&
        j1["any_win_active"] === true && g1["latches"]["m1_armed"] === false)
    for _ in 1:3
        post!(quiet_body())
    end
    j2 = post!(m2_pulse(1))
    chk("V4d tau=4 M2 edge settles AT6_CORE window (settled, window closed)", j2["groups"][1]["settled"] && !j2["groups"][1]["win"]["active"])
    for _ in 1:10
        post!(quiet_body())
    end
    chk("V4e after settle/expire + quiet, any_win_active == false again", resp[end]["any_win_active"] === false)
    # 4''. 持続 Noisy TV バースト（6 歩連続 M1・M2 なし）・嵐 0.60・負荷 6.0x / 32.5x・欠測・step_multi
    rng = Xoshiro(73169501)
    for _ in 1:6
        b = quiet_body(); b["wake"] = [3, 0]; b["x1"] = [randn(rng) for _ in 1:4]; post!(b)
    end
    for _ in 1:10
        post!(quiet_body())
    end
    eb = resp[end]["groups"][1]["E_body"]
    js = post!(quiet_body(; sr = 0.60))
    chk("V4f storm 0.60 removes round(0.60 * E_body) from AT6_CORE then REST",
        js["groups"][1]["E_body"] == eb - round(Int64, eb * 0.60) - 2)
    jl = post!(quiet_body(; es = 6.0)); jh = post!(quiet_body(; es = 32.5))
    chk("V4g env_stress 6.0x / 32.5x accepted (REST cost 7 / 33 under hm; round(32.5) = 32)",
        jl !== nothing && jh !== nothing && jl["groups"][1]["E_body"] == js["groups"][1]["E_body"] - 7 &&
        jh["groups"][1]["E_body"] == jl["groups"][1]["E_body"] - 33)
    post!(quiet_body(; v = (false, true))); post!(quiet_body(; v = (true, false)))
    for t in 1:6
        fv = [[0.1 * randn(rng) + (t == 2 ? 0.9 : 0.0), 0.3, 0.1], [0.2, 0.1 * randn(rng), t == 4 ? 0.7 : -0.05], [0.5, 0.5, 0.5]]
        b = Dict{String,Any}("wake_vec" => [t == 2 ? 3 : 0, t == 4 ? 3 : 0, 1], "feats_vec" => fv, "valid_vec" => [true, true, t != 5],
                             "env_stress" => 1.0, "storm_ratio" => 0.0, "dt_ms" => 1000)
        j = post!(b; path = "/api/step_multi")
        (j !== nothing && j["multi_M"] == 3 && all(==(3), j["multi_d"])) || (all_ok = false)
    end
    jd = post!(Dict{String,Any}("wake_vec" => [0, 0], "feats_vec" => [collect(0.01:0.01:0.64), fill(0.1, 64)], "valid_vec" => [true, true]);
               path = "/api/step_multi")
    chk("V4h step_multi M=3,d_m=3 x6 and M=2,d_m=64 accepted", all_ok && jd !== nothing && jd["multi_M"] == 2 && jd["multi_d"] == [64, 64])
    # 枯渇（嵐 1.0）と不復活
    post!(quiet_body(; sr = 1.0))
    for _ in 1:3
        post!(m1_pulse(1))
    end
    nresp = length(resp)
    chk("V4i all steps 200 and t sequential 1..$nresp", all_ok && all(i -> resp[i]["t"] == i, 1:nresp))
    chk("V4j cons_err == 0 for all steps x 3 groups", all(r -> all(g -> g["cons_err"] == 0, r["groups"]), resp))
    chk("V4k all pools non-negative", all(r -> all(g -> g["E_body"] >= 0 && g["E_env"] >= 0 && g["E_diss"] >= 0 && g["E_info"] >= 0 &&
                                                        g["E_act"] >= 0, r["groups"]), resp))
    alive_hist = [[r["groups"][j]["alive"] for r in resp] for j in 1:3]
    chk("V4l depletion reached for all groups (storm 1.0), idle_eta_sec = 0, no revival",
        all(h -> !h[end], alive_hist) && all(h -> all(i -> h[i] || !h[i+1], 1:length(h)-1), alive_hist) &&
        all(g -> g["idle_eta_sec"] == 0, resp[end]["groups"]))
    nonint_ok = all(r -> all(g -> g["interp_noninterference"] && g["hash_before_interp"] == g["hash_after_interp"] == g["state_hash"], r["groups"]), resp)
    chk("V4m read-only interpreter: state_hash identical before/after interp", nonint_ok)
    s = SESSION[]
    hs = [C.state_hash(a) for a in s.agents]
    for _ in 1:1000, j in 1:3
        interpret(s.agents[j], s.last[j], s.t)
        group_view(s.agents[j], s.kinds[j], s.last[j], s.t)
    end
    chk("V4n interp/group_view x1000 leaves state_hash unchanged", hs == [C.state_hash(a) for a in s.agents])
    g0 = resp[1]["groups"][1]
    chk("V4o telemetry fields present (efe, win, latches, slots 1..6 with proto_init/n_law)",
        all(k -> haskey(g0, k), ("alive", "E_body", "E_env", "E_diss", "E_info", "E_act", "cons_err", "idle_eta_sec", "act", "efe", "win",
                                 "latches", "slots", "interp", "interp_noninterference", "state_hash")) &&
        all(k -> haskey(g0["efe"], k), ("risk", "salience", "novelty")) && all(k -> haskey(g0["win"], k), ("active", "open", "expire", "slot", "p")) &&
        length(g0["slots"]) == 6 && all(sl -> all(k -> haskey(sl, k), ("proto_init", "p_assoc", "g_gain", "n_assoc", "n_law", "w_norm")), g0["slots"]))
    chk("V4p every step response has phenomenal_claim == not_certified", all(r -> r["phenomenal_claim"] == "not_certified", resp))
    # 5. リプレイ（ビット一致）と改竄の拒否（改竄はメモリ上だけ）
    rec = s.rec_path
    chk("V5a recording is in mktempdir (recordings/ untouched)", !startswith(rec, joinpath(LIVE_DIR, "recordings")) && isfile(rec))
    ok, n, msg = replay_file(rec)
    chk("V5b replay of recorded JSONL ($nresp steps): $msg", ok && n == nresp)
    hj = json_parse(readlines(rec)[1])
    chk("V5c header has core_sha / manifest_sha / groups / rho / phenomenal_claim / session_id",
        hj["core_sha"] == CORE_SHA && hj["manifest_sha"] == MANIFEST_SHA && hj["groups"] == ["AT6_CORE", "CURIOSITY_ERR", "SPLIT_WALLET"] &&
        hj["rho"] == [50, 50, 20] && hj["phenomenal_claim"] == "not_certified" && hj["session_id"] == s.id)
    tamper(li, f!) = (lt = readlines(rec); rt = json_parse(lt[li]); f!(rt); lt[li] = json(rt); replay_lines(lt))
    for (lbl, li, f!) in (("state_hash", 13, r -> (r["groups"][1]["state_hash"] = "0"^64)),
                          ("E_body", 8, r -> (r["groups"][1]["E_body"] += 1)),
                          ("E_info", 8, r -> (r["groups"][3]["E_info"] -= 1)),
                          ("E_act", 8, r -> (r["groups"][3]["E_act"] += 1)),
                          ("act", 22, r -> (r["groups"][1]["act"] = (r["groups"][1]["act"] + 1) % 4)),
                          ("alive", nresp + 1, r -> (r["groups"][1]["alive"] = !r["groups"][1]["alive"])),
                          ("x1_bits", 22, r -> (r["input"]["x1_bits"][1] = f64bits(0.123))),
                          ("env_stress text", 13, r -> (r["input"]["env_stress"] = r["input"]["env_stress"] + 0.25)),
                          ("storm_ratio text", 13, r -> (r["input"]["storm_ratio"] = 0.5)),
                          ("outer t", 13, r -> (r["t"] = r["t"] + 1)),
                          ("outer t=true at t=1", 2, r -> (r["t"] = true)),
                          ("input.t=true at t=1", 2, r -> (r["input"]["t"] = true)),
                          ("input.dt_ms=true at t=1", 2, r -> (r["input"]["dt_ms"] = true)),
                          ("input.wake=[true,0] at t=1", 2, r -> (r["input"]["wake"] = Any[true, 0])),
                          ("input.valid=[1,1] at t=1", 2, r -> (r["input"]["valid"] = [1, 1])),
                          ("input.x1 text=true", 2, r -> (r["input"]["x1"][1] = true)),
                          ("header core_sha", 1, r -> (r["core_sha"] = "f"^64)),
                          ("header manifest_sha", 1, r -> (r["manifest_sha"] = "f"^64)),
                          ("header rho", 1, r -> (r["rho"][3] = 30)),
                          ("header phenomenal_claim", 1, r -> (r["phenomenal_claim"] = "certified")))
        okt, _, msgt = tamper(li, f!)
        chk("V5d tampered $lbl rejected by replay ($msgt)", !okt)
    end
    ld = readlines(rec); deleteat!(ld, 10)
    okd, _, msgd = replay_lines(ld)
    chk("V5e dropped step line rejected by replay ($msgd)", !okd)
    okg, _, msgg = replay_lines([readlines(rec)[1], "{not json"])
    chk("V5f garbage line rejected by replay without crash ($msgg)", !okg)
    # 6. τ = 2 の随伴: AT6_CORE は決済し、FIXED_LAG_ONLY（t0+4 の 1 歩だけ）は決済しない
    c, r = http_req(port, "POST", "/api/reset"; body = json(Dict("controls" => ["FIXED_LAG_ONLY", "CURIOSITY_ERR"])), headers = good)
    rj = c == 200 ? json_parse(r) : Dict{String,Any}()
    init = [C.state_hash(new_agent(k)) for k in (:AT6_CORE, :FIXED_LAG_ONLY, :CURIOSITY_ERR)]
    chk("V6a reset -> new session, state_hash == fresh initial, new JSONL", c == 200 && rj["session_id"] != s.id && rj["t"] == 0 &&
                                                                         [g["state_hash"] for g in rj["groups"]] == init &&
                                                                         SESSION[].rec_path != rec && isfile(SESSION[].rec_path))
    resp2 = Dict{String,Any}[]
    p2!(b) = (q = http_req(port, "POST", "/api/step"; body = json(b), headers = good); q[1] == 200 && push!(resp2, json_parse(q[2])); resp2[end])
    set_core, set_fix, opened_fix, acts_differ = 0, 0, 0, false
    for k in 1:6
        side = isodd(k) ? 1 : -1
        jo = p2!(m1_pulse(side))
        opened_fix += jo["groups"][2]["win_opened"] > 0 ? 1 : 0
        p2!(quiet_body())
        jm = p2!(m2_pulse(side))
        set_core += jm["groups"][1]["settled"] ? 1 : 0
        set_fix += jm["groups"][2]["settled"] ? 1 : 0
        acts_differ |= jm["groups"][1]["act"] != jm["groups"][2]["act"] || jm["groups"][1]["settled"] != jm["groups"][2]["settled"]
        for _ in 1:8
            p2!(quiet_body())
        end
    end
    println("    tau=2: AT6_CORE settled $set_core/6, FIXED_LAG_ONLY settled $set_fix/6 (opened $opened_fix/6)")
    chk("V6b tau=2 contingency: AT6_CORE settles (>0), FIXED_LAG_ONLY never settles though it opens windows, behaviour differs",
        set_core > 0 && set_fix == 0 && opened_fix > 0 && acts_differ)
    ok2, n2, msg2 = replay_file(SESSION[].rec_path)
    chk("V6c replay of tau=2 session: $msg2", ok2 && n2 == length(resp2) && n2 == 66)
    c, r = http_req(port, "POST", "/api/reset"; body = "", headers = good)
    rj = c == 200 ? json_parse(r) : Dict{String,Any}()
    chk("V6d reset (empty body keeps controls)", c == 200 && [g["kind"] for g in rj["groups"]] == ["AT6_CORE", "FIXED_LAG_ONLY", "CURIOSITY_ERR"])
    chk("V6e reset with unknown / duplicate control -> 400",
        http_req(port, "POST", "/api/reset"; headers = good, body = json(Dict("controls" => ["ALWAYS_ALL", "YOKED"])))[1] == 400 &&
        http_req(port, "POST", "/api/reset"; headers = good, body = json(Dict("controls" => ["NO_KLIN", "NO_KLIN"])))[1] == 400)
    # 8. 開窓中のサーバ側強制ガード（409）と生存限定 any_win_active
    c, r = http_req(port, "POST", "/api/reset"; body = "", headers = good)
    chk("V8a reset (window closed) -> 200", c == 200 && SESSION[].t == 0 && SESSION[].last_dt_ms == 0)
    st8(b; path = "/api/step") = http_req(port, "POST", path; body = json(b), headers = good)
    q = st8(m1_pulse(1)); jq = q[1] == 200 ? json_parse(q[2]) : Dict{String,Any}()
    chk("V8b M1 pulse -> any_win_active == true, last_dt_ms == 1000", q[1] == 200 && jq["any_win_active"] === true && SESSION[].last_dt_ms == 1000)
    id8, t8, nl8 = SESSION[].id, SESSION[].t, length(readlines(SESSION[].rec_path))
    slow = quiet_body(); slow["dt_ms"] = 2000
    q = st8(slow); jq = json_parse(q[2])
    chk("V8c win open: /api/step dt_ms 1000 -> 2000 -> 409, not stepped, not recorded",
        q[1] == 409 && jq["error"] == "clock_slowdown_blocked_while_win_active" && jq["last_dt_ms"] == 1000 && jq["requested_dt_ms"] == 2000 &&
        SESSION[].t == t8 && length(readlines(SESSION[].rec_path)) == nl8)
    mslow = Dict{String,Any}("wake_vec" => [0, 0], "feats_vec" => [[0.1, 0.2], [0.1, 0.2]], "valid_vec" => [true, true], "dt_ms" => 2000)
    q = st8(mslow; path = "/api/step_multi")
    chk("V8d win open: /api/step_multi dt_ms 2000 -> 409, not stepped",
        q[1] == 409 && json_parse(q[2])["error"] == "clock_slowdown_blocked_while_win_active" && SESSION[].t == t8 &&
        length(readlines(SESSION[].rec_path)) == nl8)
    q = http_req(port, "POST", "/api/reset"; body = "", headers = good)
    chk("V8e win open: /api/reset -> 409, session id and t unchanged",
        q[1] == 409 && json_parse(q[2])["error"] == "reset_blocked_while_win_active" && SESSION[].id == id8 && SESSION[].t == t8)
    q = st8(quiet_body())
    chk("V8f win open: same dt_ms (1000) -> 200", q[1] == 200 && SESSION[].t == t8 + 1)
    n8 = 0
    while any_win_active(SESSION[]) && n8 < 30
        st8(quiet_body()); n8 += 1
    end
    closed8 = !any_win_active(SESSION[])
    q = st8(slow)
    chk("V8g after windows close: dt_ms 2000 -> 200 (last_dt_ms = 2000)", closed8 && q[1] == 200 && SESSION[].last_dt_ms == 2000)
    q = http_req(port, "POST", "/api/reset"; body = "", headers = good)
    chk("V8h after windows close: /api/reset -> 200 (new session, last_dt_ms = 0)", q[1] == 200 && SESSION[].id != id8 && SESSION[].last_dt_ms == 0)
    ldt(path = "/api/status") = json_parse(http_req(port, "GET", path)[2])["last_dt_ms"]
    chk("V8l /api/status last_dt_ms == 0 after reset", ldt() == 0)
    fast = quiet_body(); fast["dt_ms"] = 100
    q = st8(fast)
    chk("V8m 10 Hz step (dt_ms 100) -> step response and /api/status last_dt_ms == 100",
        q[1] == 200 && json_parse(q[2])["last_dt_ms"] == 100 && ldt() == 100)
    q = http_req(port, "POST", "/api/reset"; body = "", headers = good)
    chk("V8n reset -> /api/status last_dt_ms == 0", q[1] == 200 && json_parse(q[2])["last_dt_ms"] == 0 && ldt() == 0)
    # 開窓中の全群死亡 -> any_win_active == false（死亡個体の win_active が残ってもデッドロックしない）
    st8(m1_pulse(1))
    wopen = any_win_active(SESSION[])
    q = st8(quiet_body(; sr = 1.0)); jq = q[1] == 200 ? json_parse(q[2]) : Dict{String,Any}()
    dead_win = any(a -> a.win_active, SESSION[].agents)
    println("    all-dead with stale win_active field on some agent: $dead_win")
    chk("V8i win open then storm 1.0: all dead, any_win_active == false",
        wopen && q[1] == 200 && all(g -> !g["alive"], jq["groups"]) && jq["any_win_active"] === false)
    idd = SESSION[].id
    q = http_req(port, "POST", "/api/reset"; body = "", headers = good)
    chk("V8j all dead -> /api/reset 200 (no deadlock)", q[1] == 200 && SESSION[].id != idd)
    a8 = new_agent(:AT6_CORE); a8.alive = false; a8.win_active = true
    s8 = Session("x", [:AT6_CORE], Any[a8], 0, "", Any[nothing], 0)
    chk("V8k any_win_active ignores dead agents with win_active == true", any_win_active(s8) === false)
    close(srv.sock)
    rec_after = isdir(joinpath(LIVE_DIR, "recordings")) ? sort(readdir(joinpath(LIVE_DIR, "recordings"))) : String[]
    chk("V7a recordings/ unchanged by verify", rec_before == rec_after)
    chk("V7b frozen core file on disk still matches expected SHA", bytes2hex(sha256(read(CORE_PATH))) == EXPECTED_CORE_SHA)
    npass = count(last, results)
    println("== $npass/$(length(results)) checks passed; recording (temp): $(basename(rec))")
    if npass == length(results)
        println("VERIFY: PASS")
        return 0
    end
    println("VERIFY: FAIL")
    1
end

# ---- CLI ----
function main(args)
    mode, port, path = "serve", 8769, ""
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
        println("AT6 Phase B live server: http://127.0.0.1:$(srv.port)/  (127.0.0.1 only)")
        println("core SHA-256 $CORE_SHA (verified)  phenomenal_claim = :not_certified")
        println("recording: $(rec_label(SESSION[]))")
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
