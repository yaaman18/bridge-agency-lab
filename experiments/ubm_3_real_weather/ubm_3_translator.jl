# UBM-3 厳格一方向・読み取り専用通訳モジュール（検証済み定型日本語サマリー専用）
# 設計正本: discussion/notes/D-UBM-3-REAL-WEATHER-ECOSYSTEM.md (r1.0 §3.3 W3・§4)
# 禁止事項: コア型・セッション・ネットワーク・ファイル I/O・外部コマンド・乱数・メタプログラミングを一切持たない。
# phenomenal_claim = not_certified 固定。
module UBM3Translator

const PHENOMENAL_CLAIM = "not_certified"
const TRANSLATOR_MODE = "deterministic_readonly"

# 現象的主張禁止語句（日本語・英語双方を検査）
const FORBIDDEN_PHENOM_RE = r"(意識|クオリア|感情|痛み|苦しみ|苦し[いん]|喜び|感じ|気持ち|意志|主観|暑が|寒が|つら[いく]|心[がをは]|conscious|qualia|feel|pain|emotion|sentient|subjective|suffer|\bmind\b)"i

"純粋な値コピー不変スナップショット（コア状態への参照を一切保持しない）。"
struct WeatherTelemetrySnapshot
    t::Int
    t_max::Int
    split::String
    data_kind::String
    city_name::String
    window::Int
    utc::String
    is_forecast::Bool
    T_d1::Int64
    RH::Int64
    Prec_d1::Int64
    Pres_d1::Int64
    Rad::Int64
    heat_stress::Int64
    demo_intervened::Bool
    n_interventions::Int
    cons_err_max::Int64
    total_E::Int64
    labels::NTuple{3,String}
    alive::NTuple{3,Bool}
    alive_steps::NTuple{3,Int}
    E_body::NTuple{3,Int64}
    last_action::NTuple{3,String}
    intact_mem::NTuple{3,Int64}     # (fast, mid, slow) の |h| 合計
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

function _d1(v::Integer)
    sign = v < 0 ? "-" : ""
    a = abs(Int64(v))
    return "$(sign)$(a ÷ 10).$(a % 10)"
end
_sgn(x) = x >= 0 ? "+$(x)" : "$(x)"

function _mem_note(m::NTuple{3,Int64})::String
    mx = maximum(m)
    mx == 0 && return "INTACT の記憶トレース（fast/mid/slow）はいずれも 0 です。"
    nm = m[3] == mx ? "slow（約 64h）" : m[2] == mx ? "mid（約 16h）" : "fast（約 4h）"
    return "INTACT の記憶トレース |h| 合計は fast=$(m[1]) / mid=$(m[2]) / slow=$(m[3]) で、最大は $(nm) です。"
end

"不変スナップショットのみから検証済み定型日本語サマリーを決定論生成する（副作用 0）。"
function translate_snapshot(s::WeatherTelemetrySnapshot)::TranslationResult
    st(i) = s.alive[i] ? "生存" : "停止"
    lines = String[
        "【読み取り専用観測サマリー｜phenomenal_claim=$(PHENOMENAL_CLAIM)｜外部通信 OFF】",
        "時点: t=$(s.t)/$(s.t_max)（$(s.utc) UTC、$(s.is_forecast ? "予報値" : "実測・再解析値")）｜都市: $(s.city_name)｜区分: $(s.split)/$(s.data_kind) 窓 $(s.window)",
        "環境気象: 気温 $(_d1(s.T_d1))°C・湿度 $(s.RH)%・降水 $(_d1(s.Prec_d1)) mm/h・気圧 $(_d1(s.Pres_d1)) hPa・日射 $(s.Rad) W/m²・熱ストレス係数 $(s.heat_stress)（操作的量）。",
        "保存則監視: E_env + E_body + E_waste = $(s.total_E) 固定、最大誤差 cons_err=$(s.cons_err_max)。",
        "3 カラム比較: " * join(("$(s.labels[i])=$(st(i))(生存 $(s.alive_steps[i]) 歩, E_body=$(s.E_body[i]), 直近行動 $(s.last_action[i]))" for i in 1:3), " / ") * "。",
        "分離指標: INTACT は $(s.labels[2]) 比で生存 $(_sgn(s.alive_steps[1] - s.alive_steps[2])) 歩（E_body 差 $(_sgn(s.E_body[1] - s.E_body[2]))）、$(s.labels[3]) 比で生存 $(_sgn(s.alive_steps[1] - s.alive_steps[3])) 歩（E_body 差 $(_sgn(s.E_body[1] - s.E_body[3]))）です。",
        _mem_note(s.intact_mem),
    ]
    if s.demo_intervened
        push!(lines, "DEMO_INTERVENED: デモ専用の気象ショックが $(s.n_interventions) 件入っています（検証集計の対象外、確定済みの過去歩は非改変）。")
    end
    push!(lines, "データ帰属: Open-Meteo (ERA5 / national weather services)、CC BY 4.0。")
    push!(lines, "注記: 本出力は数値テレメトリの一方向要約のみであり、コア状態へ戻らず、現象的資格は未認定（not_certified）です。")
    raw = join(lines, "\n")
    safe, tripped = apply_phenomenal_guard(raw)
    return TranslationResult(TRANSLATOR_MODE, true, PHENOMENAL_CLAIM, tripped, safe)
end

end # module
