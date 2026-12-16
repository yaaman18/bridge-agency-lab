# UBM-3 3 カラム同期ステップエンジン＋デモ専用気象ショック介入（DEMO_INTERVENED）
# 設計正本: discussion/notes/D-UBM-3-REAL-WEATHER-ECOSYSTEM.md (r1.0 §4)
# 外部通信・ソケット・外部コマンドを一切持たない。介入は環境の気象列だけを次の未開始歩以降で書き換え、エネルギーは直接操作しない。
# phenomenal_claim = not_certified 固定。
module UBM3Engine

using SHA, Dates

include(joinpath(@__DIR__, "ubm_3_core.jl"))
using .UBM3Core
const C = UBM3Core

const PHENOMENAL_CLAIM = C.PHENOMENAL_CLAIM
const SCHEMA_VERSION = "ubm-3/engine-1"
const RIGHT_CONTROLS = ("YOKED_DATE_ADJ", "YOKED_CITY_SHIFT1", "YOKED_CITY_SHIFT2", "BEST_LAG1_LINEAR")
const INTERVENTION_KINDS = ("squall", "heatwave", "shade")
const DEFAULT_DURATION = Dict("squall" => 6, "heatwave" => 24, "shade" => 12)
const MAX_DURATION = 72

mutable struct Column
    label::String
    gname::String
    gs::C.GroupSpec
    W::Vector{Int64}
    obs_is_env::Bool
    obs::C.RawSeg          # obs_is_env=false（YOKED）のとき固定の感覚源
    wd::C.WindowData
    pin::C.PolicyIn
    st::C.ColState
    events::Vector{String}
end

struct Intervention
    branch_id::String
    kind::String
    t_at::Int              # 介入時の確定済み歩
    t_from::Int            # 適用開始（= t_at + 1）
    t_to::Int
    duration::Int
    orig::Vector{NTuple{5,Int64}}    # 適用前の (T, RH, Prec, Pres, Rad)
    new::Vector{NTuple{5,Int64}}
    q_before::Vector{Tuple{String,Int8,Int8}}   # 介入直前の各カラムの commit_queue
end

mutable struct DemoSession
    split::String
    data_kind::String
    city::Int
    window::Int
    right::String
    seed::UInt64
    t::Int
    t_max::Int
    env_orig::C.RawSeg
    env::C.RawSeg
    cols::Vector{Column}
    interventions::Vector{Intervention}
    weights_label::String
    weights_sha::String
    cache_sha::Vector{String}
    fetched_at_utc::String
    observed_until_utc::String
end

demo_intervened(s::DemoSession) = !isempty(s.interventions)

function _make_column(label, gname, W, env::C.RawSeg, obs::C.RawSeg, obs_is_env::Bool, seed::UInt64)
    gs = C.GROUPS[gname]
    wd = C.build_window(env, obs_is_env ? env : obs, seed, gs.noisy)
    pin = C.policy_inputs(wd, gs)
    st = C.ColState(wd.n_main; rec=true)
    C.init_state!(st, wd)
    return Column(label, gname, gs, W, obs_is_env, obs, wd, pin, st, String[])
end

"セッション作成（split・都市・窓・右対照の切替はここでのみ）。"
function create_session(sd::C.SplitData; city::Int=1, window::Int=1, right::String="YOKED_DATE_ADJ",
                        weights::C.WeightSet=C.zero_weights(), weights_sha::String="")::DemoSession
    1 <= city <= C.NCITY || throw(ArgumentError("city out of range"))
    1 <= window <= sd.nwin || throw(ArgumentError("window out of range"))
    right in RIGHT_CONTROLS || throw(ArgumentError("unsupported right control"))
    (sd.nwin == 1 && right == "YOKED_DATE_ADJ") && throw(ArgumentError("YOKED_DATE_ADJ needs 12 windows (not available for live)"))
    oob = Ref(0)
    env = C.extract_seg(sd.cities[city], window, sd.n_main, oob)
    seed = sd.split == "live" ? UInt64(C.DEMO_SEED) : C.window_seed(sd, city, window)
    cols = Column[]
    push!(cols, _make_column("INTACT", "INTACT", weights.intact, env, env, true, seed))
    push!(cols, _make_column("MEM_RESET", "MEM_RESET", weights.memreset, env, env, true, seed))
    gs_r = C.GROUPS[right]
    if right == "BEST_LAG1_LINEAR"
        push!(cols, _make_column(right, right, weights.lag1, env, env, true, seed))
    else
        oc, ow = C.obs_source(gs_r.obs_map, city, window)
        obs = C.extract_seg(sd.cities[oc], ow, sd.n_main, oob)
        push!(cols, _make_column(right, right, weights.intact, env, obs, false, seed))
    end
    oob[] == 0 || throw(ArgumentError("cache range out-of-bounds reference ($(oob[]))"))
    m = sd.meta[city]
    return DemoSession(sd.split, sd.data_kind, city, window, right, seed, 0, sd.n_main, C.copyseg(env), env, cols,
                       Intervention[], weights.label, weights_sha, copy(sd.cache_sha),
                       String(get(m, "fetched_at_utc", "")), String(get(m, "observed_until_utc", "")))
end

"1 歩進める（t_max 到達後は何もしない）。返り値は進めたか。"
function step_one!(s::DemoSession)::Bool
    s.t >= s.t_max && return false
    s.t += 1
    for col in s.cols
        was = col.st.alive
        a = C.main_step!(col.st, col.wd, col.pin, col.W, col.gs, s.t)
        if was && !col.st.alive
            push!(col.events, "t=$(s.t): DEAD (E_body=0)")
        end
    end
    return true
end
function step_n!(s::DemoSession, n::Int)
    k = 0
    for _ in 1:n
        step_one!(s) || break
        k += 1
    end
    return k
end

_tuple5(e::C.RawSeg, k::Int) = (e.T[k], e.RH[k], e.Prec[k], e.Pres[k], e.Rad[k])

"デモ専用の気象ショック。t_next = t+1 以降の環境気象列だけを変える（全カラム同一、YOKED の感覚源は固定）。"
function intervene!(s::DemoSession, kind::String; duration::Int=get(DEFAULT_DURATION, kind, 6))
    kind in INTERVENTION_KINDS || return (ok=false, code=400, reason="unknown_kind", branch_id="")
    (1 <= duration <= MAX_DURATION) || return (ok=false, code=400, reason="invalid_duration", branch_id="")
    s.t >= s.t_max && return (ok=false, code=409, reason="episode_finished", branch_id="")
    t_from = s.t + 1
    t_to = min(t_from + duration - 1, s.t_max)
    e = s.env
    orig = NTuple{5,Int64}[]; new = NTuple{5,Int64}[]
    for t in t_from:t_to
        k = t + C.WARMUP
        push!(orig, _tuple5(e, k))
        if kind == "squall"
            e.Prec[k] += 80; e.RH[k] = max(e.RH[k], 95); e.Rad[k] = e.Rad[k] >> 2; e.wcode[k] = 82
        elseif kind == "heatwave"
            e.T[k] += 60; e.RH[k] = min(100, e.RH[k] + 10)
        elseif kind == "shade"
            e.Rad[k] = 0
        end
        push!(new, _tuple5(e, k))
    end
    qb = [(c.label, c.st.q1, c.st.q2) for c in s.cols]
    n = length(s.interventions) + 1
    bid = "DEMO_INTERVENED#$(n)@t=$(s.t):$(kind)x$(duration)"
    push!(s.interventions, Intervention(bid, kind, s.t, t_from, t_to, duration, orig, new, qb))
    for col in s.cols
        obs = col.obs_is_env ? e : col.obs
        col.wd = C.build_window(e, obs, s.seed, col.gs.noisy)
        col.pin = C.policy_inputs(col.wd, col.gs)
    end
    return (ok=true, code=200, reason="applied", branch_id=bid)
end

"介入ログの再生（新しいセッションに同じ時刻で同じ介入を入れる）。"
function replay!(s::DemoSession, log::Vector{Intervention}; t_end::Int=s.t_max)
    for iv in log
        step_n!(s, iv.t_at - s.t)
        r = intervene!(s, iv.kind; duration=iv.duration)
        r.ok || error("replay failed: $(r.reason)")
    end
    step_n!(s, t_end - s.t)
    return s
end

"全カラムの h・pools・commit_queue・alive・alive_steps・t・act_hist・E_hist・events＋介入ログの SHA-256。"
function session_digest(s::DemoSession)::String
    io = IOBuffer()
    print(io, s.split, "|", s.city, "|", s.window, "|", s.right, "|", s.t, "|", s.t_max, "|")
    write(io, s.env.T, s.env.RH, s.env.Prec, s.env.Pres, s.env.Rad, s.env.wcode)
    for col in s.cols
        st = col.st
        print(io, col.label, "|")
        k = s.t + C.WARMUP
        write(io, col.wd.hk[:, k])
        write(io, st.E_res, st.R_sun, st.R_wet, st.E_body, st.E_waste, st.q1, st.q2, UInt8(st.alive),
              Int64(st.alive_steps), Int64(st.t), st.cons_err_max, Int64(st.neg_pool))
        r = 1:s.t
        write(io, st.act[r], st.dec[r], st.cost[r], st.harv[r], st.mc[r], st.pools[:, r])
        for ev in col.events
            print(io, ev, ";")
        end
    end
    for iv in s.interventions
        print(io, iv.branch_id, "|", iv.t_from, "|", iv.t_to, "|")
        for (o, n) in zip(iv.orig, iv.new)
            print(io, o, "->", n, ";")
        end
    end
    return bytes2hex(sha256(take!(io)))
end

cons_err_max(s::DemoSession) = maximum(c.st.cons_err_max for c in s.cols)

utc_at(s::DemoSession, t::Int) = s.env.start_utc + Hour(t + C.WARMUP - 1)

function is_forecast_hour(s::DemoSession, t::Int)::Bool
    isempty(s.observed_until_utc) && return false
    return utc_at(s, max(t, 1)) > DateTime(s.observed_until_utc, C.TIME_FMT)
end

function _mem_scales(col::Column, k::Int)
    col.gs.feat === :intact || return (0, 0, 0)
    h = col.wd.hk
    f(sc) = sc == col.gs.mask ? 0 : sum(abs(h[(sc - 1) * 5 + c, k]) for c in 1:5)
    return (f(1), f(2), f(3))
end

function _col_json(col::Column, t::Int)
    st = col.st
    k = t + C.WARMUP
    r = 1:t
    counts = [count(==(Int8(a)), st.act[r]) for a in 0:4]
    lo = max(1, t - 47)
    return C.json_obj((
        "label" => col.label,
        "group" => col.gname,
        "alive" => st.alive,
        "alive_steps" => st.alive_steps,
        "E_body" => st.E_body,
        "pools" => [st.E_res, st.R_sun, st.R_wet, st.E_body, st.E_waste],
        "cons_err" => st.cons_err_max,
        "neg_pool" => st.neg_pool,
        "commit_queue" => [C.act_name(st.q1), C.act_name(st.q2)],
        "mem_fast_mid_slow" => collect(_mem_scales(col, k)),
        "E_hist" => st.pools[4, r],
        "act_recent" => [C.act_name(a) for a in st.act[lo:t]],
        "act_counts" => counts,
        "events" => col.events,
    ))
end

"UI 用の状態 JSON（値の写しのみ）。"
function state_json(s::DemoSession)::String
    t = s.t
    kq = max(t, 1) + C.WARMUP
    e = s.env; o = s.env_orig
    lo = max(1, kq - 23)
    rng = lo:kq
    stress = C.heat_stress_sun(e.T[kq], e.RH[kq], e.Rad[kq])
    ivs = [C.json_obj(("branch_id" => iv.branch_id, "kind" => iv.kind, "t_from" => iv.t_from, "t_to" => iv.t_to))
           for iv in s.interventions]
    return C.json_obj((
        "ok" => true,
        "schema_version" => SCHEMA_VERSION,
        "phenomenal_claim" => PHENOMENAL_CLAIM,
        "split" => s.split,
        "data_kind" => s.data_kind,
        "city_key" => C.CITY_KEYS[s.city],
        "city_name" => C.CITY_NAMES[s.city],
        "city_tz" => C.CITY_TZ[s.city],
        "window" => s.window,
        "right_control" => s.right,
        "t" => t,
        "t_max" => s.t_max,
        "utc" => Dates.format(utc_at(s, max(t, 1)), "yyyy-mm-ddTHH:MM") * "Z",
        "is_forecast" => is_forecast_hour(s, t),
        "fetched_at_utc" => s.fetched_at_utc,
        "observed_until_utc" => s.observed_until_utc,
        "license" => C.LICENSE,
        "license_url" => C.LICENSE_URL,
        "attribution" => C.ATTRIBUTION,
        "weights_label" => s.weights_label,
        "weights_sha256" => s.weights_sha,
        "demo_intervened" => demo_intervened(s),
        "interventions" => C.Raw("[" * join(ivs, ",") * "]"),
        "weather" => C.Raw(C.json_obj(("T_d1" => e.T[kq], "RH" => e.RH[kq], "Prec_d1" => e.Prec[kq],
                                       "Pres_d1" => e.Pres[kq], "Rad" => e.Rad[kq], "weather_code" => e.wcode[kq],
                                       "heat_stress" => stress))),
        "weather_orig" => C.Raw(C.json_obj(("T_d1" => o.T[kq], "RH" => o.RH[kq], "Prec_d1" => o.Prec[kq],
                                            "Pres_d1" => o.Pres[kq], "Rad" => o.Rad[kq]))),
        "h24" => C.Raw(C.json_obj(("T_d1" => e.T[rng], "RH" => e.RH[rng], "Prec_d1" => e.Prec[rng],
                                   "Pres_d1" => e.Pres[rng], "Rad" => e.Rad[rng],
                                   "heat_stress" => [C.heat_stress_sun(e.T[k], e.RH[k], e.Rad[k]) for k in rng]))),
        "h24_orig" => C.Raw(C.json_obj(("T_d1" => o.T[rng], "RH" => o.RH[rng], "Prec_d1" => o.Prec[rng],
                                        "Pres_d1" => o.Pres[rng], "Rad" => o.Rad[rng]))),
        "cons_err_max" => cons_err_max(s),
        "total_E" => C.TOTAL_E,
        "columns" => C.Raw("[" * join((_col_json(c, t) for c in s.cols), ",") * "]"),
    ))
end

end # module
