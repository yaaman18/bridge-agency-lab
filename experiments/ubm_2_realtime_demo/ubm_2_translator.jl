# UBM-2 厳格一方向・読み取り専用通訳モジュール（検証済み定型日本語サマリー専用）
# 設計正本: discussion/notes/D-UBM-2-REALTIME-DEMO.md (r1.2 §1.3)
# 禁止事項: コア型・セッション・ネットワーク・ファイル I/O・外部コマンド・乱数・メタプログラミングを一切持たない。
# phenomenal_claim = not_certified 固定。
module UBM2Translator

const PHENOMENAL_CLAIM = "not_certified"
const TRANSLATOR_MODE = "deterministic_readonly"

# 現象的主張禁止語句（日本語・英語双方を検査）
const FORBIDDEN_PHENOM_RE = r"(意識|クオリア|感情|痛み|苦しみ|喜び|感じ|気持ち|意志|主観|心[がをは]|conscious|qualia|feel|pain|emotion|sentient|subjective|\bmind\b)"i

"純粋な値コピー不変スナップショット（コア状態への参照を一切保持しない）。"
struct TelemetrySnapshot
    t::Int
    t_max::Int
    block::Int
    actual_source::String
    use_brake::Bool
    cons_err_max::Int64
    total_E_const::Int64
    intact_alive::Bool
    intact_alive_steps::Int
    intact_E_body::Int64
    intact_hits::Int
    intact_forages::Int
    intact_idles::Int
    intact_ood_triggers::Int
    intact_h::NTuple{6,Int64}      # (fast0, fast1, mid0, mid1, slow0, slow1)
    intact_last_event::String
    mem_reset_alive::Bool
    mem_reset_alive_steps::Int
    mem_reset_E_body::Int64
    mem_reset_hits::Int
    mem_reset_forages::Int
    yoked_alive::Bool
    yoked_alive_steps::Int
    yoked_E_body::Int64
    yoked_hits::Int
    yoked_forages::Int
    applied_cue_count::Int
    pending_cue_count::Int
end

struct TranslationResult
    mode::String
    read_only::Bool
    phenomenal_claim::String
    guard_tripped::Bool
    summary_ja::String
end

"現象的主張語句ガード（検出時は安全定型エラー文へ置換）。"
function apply_phenomenal_guard(text::AbstractString)::Tuple{String, Bool}
    if occursin(FORBIDDEN_PHENOM_RE, text)
        safe = "【安全置換】観測テレメトリ要約に現象的主張に該当する語句が検出されたため出力を遮断しました（phenomenal_claim=not_certified / 読み取り専用）。"
        return safe, true
    end
    return String(text), false
end

function _pct_str(h::Int, f::Int)::String
    f == 0 && return "0.0% (0/0)"
    pct = round(100.0 * h / f; digits=1)
    return "$(pct)% ($(h)/$(f))"
end

function _dominant_scale_note(h::NTuple{6,Int64})::String
    df = abs(h[1] - h[2])
    dm = abs(h[3] - h[4])
    ds = abs(h[5] - h[6])
    m = max(df, dm, ds)
    m == 0 && return "現在、短中長期の記憶トレースはいずれも対称（差 0）です。"
    if ds == m
        side = h[6] >= h[5] ? "Regime 1" : "Regime 0"
        return "長期記憶トレース（slow）が最も大きく非対称（|h1-h0|=$(ds)、$(side) 側優位）です。"
    elseif dm == m
        side = h[4] >= h[3] ? "Regime 1" : "Regime 0"
        return "中期記憶トレース（mid）が最も大きく非対称（|h1-h0|=$(dm)、$(side) 側優位）です。"
    else
        side = h[2] >= h[1] ? "Regime 1" : "Regime 0"
        return "短期記憶トレース（fast）が最も大きく非対称（|h1-h0|=$(df)、$(side) 側優位）です。"
    end
end

"不変スナップショットのみから検証済み定型日本語サマリーを決定論生成する（副作用 0）。"
function translate_snapshot(snap::TelemetrySnapshot)::TranslationResult
    status_i = snap.intact_alive ? "生存" : "停止"
    status_m = snap.mem_reset_alive ? "生存" : "停止"
    status_y = snap.yoked_alive ? "生存" : "停止"

    diff_m = snap.intact_alive_steps - snap.mem_reset_alive_steps
    diff_y = snap.intact_alive_steps - snap.yoked_alive_steps
    eb_diff_m = snap.intact_E_body - snap.mem_reset_E_body
    eb_diff_y = snap.intact_E_body - snap.yoked_E_body

    lines = String[
        "【読み取り専用観測サマリー｜phenomenal_claim=$(PHENOMENAL_CLAIM)｜外部通信 OFF】",
        "時点: t=$(snap.t)/$(snap.t_max)（Block $(snap.block)/32）｜ソース: $(snap.actual_source)｜ブレーキ: $(snap.use_brake ? "ON（未検証UIモード）" : "OFF（検証既定）")",
        "保存則監視: E_env + E_body + E_waste = $(snap.total_E_const) 固定、最大誤差 cons_err=$(snap.cons_err_max)。",
        "3 カラム比較: INTACT=$(status_i)(生存 $(snap.intact_alive_steps) 歩, E_body=$(snap.intact_E_body), 命中 $(_pct_str(snap.intact_hits, snap.intact_forages))) / MEM_RESET=$(status_m)(生存 $(snap.mem_reset_alive_steps) 歩, E_body=$(snap.mem_reset_E_body), 命中 $(_pct_str(snap.mem_reset_hits, snap.mem_reset_forages))) / YOKED=$(status_y)(生存 $(snap.yoked_alive_steps) 歩, E_body=$(snap.yoked_E_body), 命中 $(_pct_str(snap.yoked_hits, snap.yoked_forages)))。",
        "分離指標: INTACT は MEM_RESET 比で生存 $(diff_m >= 0 ? "+" : "")$(diff_m) 歩（E_body 差 $(eb_diff_m >= 0 ? "+" : "")$(eb_diff_m)）、YOKED 比で生存 $(diff_y >= 0 ? "+" : "")$(diff_y) 歩（E_body 差 $(eb_diff_y >= 0 ? "+" : "")$(eb_diff_y)）です。",
        "記憶トレース: $(_dominant_scale_note(snap.intact_h)) OOD 減衰検出回数=$(snap.intact_ood_triggers)、棄権回数=$(snap.intact_idles)。",
    ]
    if snap.applied_cue_count > 0 || snap.pending_cue_count > 0
        push!(lines, "人間介入キュー: 適用済み=$(snap.applied_cue_count) 件、次ブロック以降待機=$(snap.pending_cue_count) 件（進行中・過去ブロックは非改変）。")
    end
    if !isempty(snap.intact_last_event)
        push!(lines, "直近クエリ観測（INTACT）: $(snap.intact_last_event)")
    end
    push!(lines, "注記: 本出力は数値テレメトリの一方向要約のみであり、コア状態へ戻らず、現象的資格は未認定（not_certified）です。")

    raw = join(lines, "\n")
    safe, tripped = apply_phenomenal_guard(raw)
    return TranslationResult(TRANSLATOR_MODE, true, PHENOMENAL_CLAIM, tripped, safe)
end

end # module
