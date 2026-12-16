# UBM-4r3（REAL-L1-FINAL）3 カラム逐次ステップエンジン（INTACT / MEM_RESET / 右対照）
# r2 からの差分: 右対照を r3 の群（NO_DARK_GATE・BEST_LAGK_DIURNAL_FIR_GATED・FULL_37_GATED ほか）に改め、各カラムの暗期ゲートの
# 発火（dark_gate_active、読み取り専用）と eval2024 確定結果の表示文（eval_status、サーバが設定）を state_json に載せる。
# r1 からの差分（r2 継承）: 概日プロファイル（circ_T/circ_Rad/circ_slot）の読み取り専用スナップショットを
# state_json に載せる（include_circadian_display で表示の有無を切替。表示は状態・予測・収支・session_digest に関与しない）。
# 設計正本: discussion/notes/D-UBM-4r3-CIRCADIAN-GATE.md (r1.0 §4)
# 先読み 0: 逐次・ライブ再生の右対照は過去だけを見る対照に限る（YOKED_DATE_ADJ はアーカイブ事後比較専用で拒否）。
# コアの mem_step! / predict_at / l1_mature! / l2_step! を 1 歩ずつ呼ぶだけで、一括評価と同じ式を使う。
# 外部通信・外部コマンドを一切持たない。phenomenal_claim = not_certified 固定。
module UBM4r3Engine

using SHA, Dates

include(joinpath(@__DIR__, "ubm_4r3_core.jl"))
using .UBM4r3Core
const C = UBM4r3Core

const PHENOMENAL_CLAIM = C.PHENOMENAL_CLAIM
const SCHEMA_VERSION = "ubm-4r3/engine-1"
const RIGHT_CONTROLS = ("PERSISTENCE", "DIURNAL_PERSIST", "MEM_RESET", "BEST_LAG1_LINEAR", "BEST_LAGK_LINEAR", "YOKED_PAST",
                        "BEST_LAGK_DIURNAL_FIR", "BEST_LAGK_DIURNAL_FIR_GATED", "DIURNAL_MEAN3", "NO_DARK_GATE", "FULL_37_GATED")
"eval2024 確定結果の表示文（サーバが out/eval_report.txt の判定行から設定。未実施なら下の既定文）。表示専用で系へ入力しない。"
const EVAL_STATUS = Ref("NOT_RUN: eval2024 unfetched/unevaluated; this demo is not validation evidence")
const POSTHOC_ONLY = ("YOKED_DATE_ADJ",)

mutable struct Column
    label::String
    gs::C.GroupSpec
    obs::C.RawSeg
    ms::C.MemState
    last_fr::Union{Nothing,C.FeatRow}
    P::Matrix{Int64}       # 12 × n（発報時に確定）
    mc::Vector{Int64}
    l1::C.L1Acc
    l2::C.L2State          # 中心格子 (100, 100)
end

mutable struct L1Session
    split::String
    data_kind::String
    data_type::String
    city::Int
    window::Int
    right::String
    t::Int
    n::Int
    t_max::Int
    tgt::C.RawSeg
    fit::C.FitSet
    cols::Vector{Column}
    weights_label::String
    weights_sha::String
    cache_sha::Vector{String}
    fetched_at_utc::String
    observed_until_utc::String
end

"セッション作成（split・都市・窓・右対照の切替はここでのみ）。YOKED_DATE_ADJ（未来窓を含み得る）は拒否する。"
function create_session(sd::C.SplitData, fit::C.FitSet; city::Int=1, window::Int=1, right::String="PERSISTENCE",
                        weights_sha::String="")::L1Session
    right in POSTHOC_ONLY && throw(ArgumentError("$(right) is archive post-hoc only (lookahead); not allowed in sequential/live mode"))
    right in RIGHT_CONTROLS || throw(ArgumentError("unknown right control"))
    1 <= city <= C.NCITY || throw(ArgumentError("city out of range"))
    1 <= window <= sd.nwin || throw(ArgumentError("window out of range"))
    oob = Ref(0)
    n = sd.n_main
    seg(c, w) = C.extract_seg(sd.cities[c], w, n, oob)
    tgt = seg(city, window)
    cols = Column[]
    for (label, g) in (("INTACT", "INTACT"), ("MEM_RESET", "MEM_RESET"), (right, right))
        gs = C.GROUPS[g]
        sc, sw = C.obs_source(gs.obs, city, window, sd.nwin)
        obs = (sc, sw) == (city, window) ? tgt : seg(sc, sw)
        col = Column(label, gs, obs, C.MemState(), nothing, zeros(Int64, C.NTGT, n), zeros(Int64, n), C.L1Acc(), C.L2State(n))
        for k in 1:C.WARMUP     # 助走（過去 72h）だけで記憶を温める
            col.last_fr = C.mem_step!(col.ms, C.frame_at(obs, k))
        end
        push!(cols, col)
    end
    oob[] == 0 || throw(ArgumentError("window references out-of-range hours"))
    m1 = isempty(sd.meta) ? Dict{String,Any}() : sd.meta[1]
    return L1Session(sd.split, sd.data_kind, C.data_type_label(sd), city, window, right, 0, n, n + C.TAIL, tgt, fit, cols,
                     fit.label, weights_sha, copy(sd.cache_sha), String(get(m1, "fetched_at_utc", "")),
                     String(get(m1, "observed_until_utc", "")))
end

"1 歩進める（t = 1..n で発報、t = n+1..n+24 は満期決済のみ）。"
function step_one!(s::L1Session)
    s.t >= s.t_max && return s
    t = s.t + 1
    for col in s.cols
        if t <= s.n
            k = C.WARMUP + t
            fr = C.mem_step!(col.ms, C.frame_at(col.obs, k))
            col.last_fr = fr
            col.P[:, t] = C.predict_at(col.gs, s.fit, fr, col.obs, k)
            col.mc[t] = C.mcost_for(col.gs, fr)
        end
        C.l1_mature!(col.l1, col.P, s.tgt, t, s.n)
        C.l2_step!(col.l2, t, s.n, col.P, col.mc, s.tgt, s.fit, Int64(100), Int64(100))
    end
    s.t = t
    return s
end
function step_n!(s::L1Session, k::Int)
    for _ in 1:k
        s.t >= s.t_max && break
        step_one!(s)
    end
    return s
end

cons_err_max(s::L1Session) = maximum(c.l2.cons_err_max for c in s.cols)
utc_at(s::L1Session, t::Int) = s.tgt.start_utc + Hour(C.WARMUP + t - 1)
is_forecast_hour(s::L1Session, t::Int) = s.data_kind == "LIVE" && !isempty(s.observed_until_utc) &&
    Dates.format(utc_at(s, max(t, 1)), "yyyy-mm-ddTHH:MM") > s.observed_until_utc

function session_digest(s::L1Session)::String
    io = IOBuffer()
    print(io, s.split, "|", s.city, "|", s.window, "|", s.right, "|", s.t, "|")
    for c in s.cols
        write(io, reinterpret(UInt8, vec(copy(c.P))))
        write(io, reinterpret(UInt8, copy(c.mc)))
        write(io, reinterpret(UInt8, vec(copy(c.l2.hist))))
        write(io, reinterpret(UInt8, copy(c.l1.abs_sum)))
    end
    return bytes2hex(sha256(take!(io)))
end

"物理単位の累積 MAE（満期済みのみ）。T は °C、Rad は W/m²。"
function cum_mae(col::Column, v::Int, hi::Int)
    j = C.tidx(v, hi)
    col.l1.cnt[j] == 0 && return nothing
    m = col.l1.abs_sum[j] / col.l1.cnt[j]
    return v == 1 ? m / 10 : m
end
_r2(x) = x === nothing ? nothing : round(x; digits=2)

"直近に発報した予測（t <= n のとき t の発報、以降は最後の発報）。"
latest_pred(col::Column, s::L1Session, v::Int, hi::Int) = s.t == 0 ? nothing : col.P[C.tidx(v, hi), min(s.t, s.n)]

"暗期ゲートの発火（Δ = 2, 6, 24、直近の発報の特徴での読み取り専用表示。ゲートなしの群は常に false）。"
dark_gate_active(col::Column) = col.last_fr === nothing ? [false, false, false] :
    [C.gate_fires(col.gs.gate, col.last_fr, hi) for hi in 1:3]

"概日プロファイルの読み取り専用スナップショット（コピーを返す。記憶そのものは渡さない）。"
circadian_snapshot(col::Column) = (slot=C.circ_slot(col.ms), T=copy(col.ms.circ[1, :]), Rad=copy(col.ms.circ[2, :]))

function state_json(s::L1Session; include_circadian_display::Bool=true)::String
    k = C.WARMUP + min(s.t, s.n + C.TAIL)   # t == 0 は助走末尾（k = WARMUP）の確定済み気象。本走の気象を先に出さない
    g = s.tgt
    lo = max(1, s.t - 168)
    cols = String[]
    for c in s.cols
        fr = c.last_fr
        mem = fr === nothing ? (0, 0, 0, 0) : (fr.sums[1], fr.sums[2], fr.sums[3], fr.sums[4])
        preds = C.json_obj(("T_d1" => [latest_pred(c, s, 1, hi) for hi in 1:3], "Rad" => [latest_pred(c, s, 2, hi) for hi in 1:3]))
        maes = C.json_obj(("T_degC" => [_r2(cum_mae(c, 1, hi)) for hi in 1:3], "Rad_Wm2" => [_r2(cum_mae(c, 2, hi)) for hi in 1:3]))
        hist = s.t == 0 ? Int64[] : c.l2.hist[2, lo:s.t]
        circ = Pair{String,Any}[]
        if include_circadian_display
            cs = circadian_snapshot(c)
            push!(circ, "circadian" => C.Raw(C.json_obj(("circ_slot" => cs.slot, "circ_T" => cs.T, "circ_Rad" => cs.Rad,
                                                          "read_only" => true))))
        end
        push!(cols, C.json_obj(vcat(Pair{String,Any}[
            "label" => c.label,
            "alive" => c.l2.alive,
            "alive_steps" => c.l2.alive_steps,
            "death_t" => c.l2.death_t,
            "E_body" => c.l2.E_body,
            "pools" => [c.l2.E_env, c.l2.E_body, c.l2.E_waste],
            "cons_err" => c.l2.cons_err_max,
            "mcost" => s.t == 0 ? 0 : c.mc[min(s.t, s.n)],
            "mem_fast_mid_slow_casc" => collect(mem),
            "pred_issued" => C.Raw(preds),
            "mae_matured" => C.Raw(maes),
            "dark_gate" => String(c.gs.gate),
            "dark_gate_active" => dark_gate_active(c),
            "E_hist" => hist], circ)))
    end
    return C.json_obj((
        "ok" => true,
        "schema_version" => SCHEMA_VERSION,
        "phenomenal_claim" => PHENOMENAL_CLAIM,
        "split" => s.split,
        "data_kind" => s.data_kind,
        "data_type" => s.data_type,
        "city" => C.CITY_KEYS[s.city],
        "city_name" => C.CITY_NAMES[s.city],
        "city_tz" => C.CITY_TZ[s.city],
        "window" => s.window,
        "right" => s.right,
        "t" => s.t,
        "n_issue" => s.n,
        "t_max" => s.t_max,
        "utc" => Dates.format(utc_at(s, s.t), "yyyy-mm-ddTHH:MM"),
        "is_forecast" => is_forecast_hour(s, s.t),
        "fetched_at_utc" => s.fetched_at_utc,
        "observed_until_utc" => s.observed_until_utc,
        "weather" => C.Raw(C.json_obj(("T_d1" => g.T[k], "RH" => g.RH[k], "Prec_d1" => g.Prec[k], "Pres_d1" => g.Pres[k], "Rad" => g.Rad[k]))),
        "cons_err_max" => cons_err_max(s),
        "total_E" => C.TOTAL_E,
        "e_med_pers" => s.fit.e_med,
        "weights_label" => s.weights_label,
        "license" => C.LICENSE,
        "license_url" => C.LICENSE_URL,
        "attribution" => C.ATTRIBUTION,
        "session_digest" => session_digest(s),
        "circadian_display" => include_circadian_display,
        "eval_status" => EVAL_STATUS[],
        "columns" => C.Raw("[" * join(cols, ",") * "]"),
    ))
end

end # module
