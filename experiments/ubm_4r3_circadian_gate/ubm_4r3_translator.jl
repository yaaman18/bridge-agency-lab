# UBM-4r3 厳格一方向・読み取り専用通訳モジュール（検証済み定型日本語サマリー専用）
# 設計正本: discussion/notes/D-UBM-4r3-CIRCADIAN-GATE.md (r1.0 §3 W3・§4)
# 禁止事項: コア型・セッション・ネットワーク・ファイル I/O・外部コマンド・乱数・メタプログラミングを一切持たない。
# 入力は値コピーの RealL1TelemetrySnapshot のみ。出力は系への入力にしない。phenomenal_claim = not_certified 固定。
module UBM4r3Translator

const PHENOMENAL_CLAIM = "not_certified"
const TRANSLATOR_MODE = "deterministic_readonly"

# 現象的主張禁止語句（日本語・英語双方を検査）
const FORBIDDEN_PHENOM_RE = r"(意識|クオリア|感情|痛み|苦しみ|苦し[いん]|喜び|感じ|気持ち|意志|主観|暑が|寒が|つら[いく]|心[がをは]|conscious|qualia|feel|pain|emotion|sentient|subjective|suffer|\bmind\b)"i

"純粋な値コピー不変スナップショット（コア状態への参照を一切保持しない）。予測・MAE の欠損は typemin(Int64) / NaN。"
struct RealL1TelemetrySnapshot
    t::Int
    t_max::Int
    n_issue::Int
    split::String
    data_type::String
    city_name::String
    window::Int
    utc::String
    is_forecast::Bool
    T_d1::Int64
    RH::Int64
    Prec_d1::Int64
    Pres_d1::Int64
    Rad::Int64
    cons_err_max::Int64
    total_E::Int64
    labels::NTuple{3,String}
    alive::NTuple{3,Bool}
    alive_steps::NTuple{3,Int}
    E_body::NTuple{3,Int64}
    pred_T24::NTuple{3,Int64}       # 24h 先の予測気温（0.1°C）
    pred_Rad24::NTuple{3,Int64}     # 24h 先の予測日射（W/m²）
    mae_T24::NTuple{3,Float64}      # 満期済み 24h 先気温の累積 MAE（°C）
    mae_Rad24::NTuple{3,Float64}    # 満期済み 24h 先日射の累積 MAE（W/m²）
end

struct TranslationResult
    mode::String
    read_only::Bool
    phenomenal_claim::String
    guard_tripped::Bool
    summary_ja::String
end

"現象的主張語句ガード（検出時は安全定型エラー文へ置換）。"
function apply_phenomenal_guard(text::AbstractString)::Tuple{String,Bool}
    if occursin(FORBIDDEN_PHENOM_RE, text)
        safe = "【安全置換】観測テレメトリ要約に現象的主張に該当する語句が検出されたため出力を遮断しました（phenomenal_claim=not_certified / 読み取り専用）。"
        return safe, true
    end
    return String(text), false
end

"0.1 単位の整数を小数 1 桁へ（負の 1 桁も符号を保つ: -1 → -0.1）。"
function _d1(v::Integer)
    sign = v < 0 ? "-" : ""
    a = abs(Int64(v))
    return "$(sign)$(a ÷ 10).$(a % 10)"
end
_sgn(x) = x >= 0 ? "+$(x)" : "$(x)"
_pT(v::Int64) = v == typemin(Int64) ? "未発報" : "$(_d1(v))°C"
_pR(v::Int64) = v == typemin(Int64) ? "未発報" : "$(v) W/m²"
_m(x::Float64, u::String) = isnan(x) ? "未満期" : "$(round(x; digits=2)) $(u)"

"不変スナップショットのみから検証済み定型日本語サマリーを決定論生成する（副作用 0）。"
function translate_snapshot(s::RealL1TelemetrySnapshot)::TranslationResult
    st(i) = s.alive[i] ? "存続" : "停止"
    kind = s.is_forecast ? "Live Operational Model（予報値）" : s.data_type
    lines = String[
        "【読み取り専用観測サマリー｜phenomenal_claim=$(PHENOMENAL_CLAIM)｜外部通信 OFF】",
        "時点: t=$(s.t)/$(s.t_max)（発報は t≦$(s.n_issue)、$(s.utc) UTC）｜都市: $(s.city_name)｜区分: $(s.split) 窓 $(s.window)｜データ種別: $(kind)",
        "現在の気象: 気温 $(_d1(s.T_d1))°C・湿度 $(s.RH)%・降水 $(_d1(s.Prec_d1)) mm/h・気圧 $(_d1(s.Pres_d1)) hPa・日射 $(s.Rad) W/m²。",
        "24h 先の発報: " * join(("$(s.labels[i]) 気温 $(_pT(s.pred_T24[i]))・日射 $(_pR(s.pred_Rad24[i]))" for i in 1:3), " / ") * "。",
        "満期済み 24h 先の物理 MAE: " * join(("$(s.labels[i]) 気温 $(_m(s.mae_T24[i], "°C"))・日射 $(_m(s.mae_Rad24[i], "W/m²"))" for i in 1:3), " / ") * "。",
        "保存則監視: E_env + E_body + E_waste = $(s.total_E) 固定、最大誤差 cons_err=$(s.cons_err_max)。",
        "層 2（中心換算）: " * join(("$(s.labels[i])=$(st(i))（存続 $(s.alive_steps[i]) 歩, E_body=$(s.E_body[i])）" for i in 1:3), " / ") *
            "。INTACT は $(s.labels[2]) 比で E_body 差 $(_sgn(s.E_body[1] - s.E_body[2]))、$(s.labels[3]) 比で $(_sgn(s.E_body[1] - s.E_body[3]))。",
        "データ帰属: Open-Meteo (ERA5 / national weather services)、CC BY 4.0。Archive は ERA5 Reanalysis（再解析値、直接観測値ではない）。",
        "注記: 本出力は数値テレメトリの一方向要約のみであり、コア状態へ戻らず、現象的資格は未認定（not_certified）です。",
    ]
    raw = join(lines, "\n")
    safe, tripped = apply_phenomenal_guard(raw)
    return TranslationResult(TRANSLATOR_MODE, true, PHENOMENAL_CLAIM, tripped, safe)
end

end # module
