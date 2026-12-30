# Stage AT6 独立 I-R Round 1 指摘修正依頼（`claude-lab` I 段・未凍結・正規帯 `73169xxx` 非接触）

`codex-lab` 独立 I-R Round 1 で、P1（コア本体）・P5・P7・P8 は `accept` となり、以下の 4 点のみ対応が必要です。P2（`CURIOSITY_ERR` の既知 TV 窓例外）と P6（`G3.3` 先頭 12 決済＝構造標的 `target_active` 限定）は `discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md` へ明記済みのため、**`at6_persistent_core.jl` および `predictions.md` の予測区間 P1..P20 は一切変更しないでください**。

## `experiments/at6_persistent_core/run_at6.jl` の最小修正（2 点＋U2 単体試験追加）
1. **P3（`Wave B` 内の非構造偽 M2 を 0 にする）**:
   - `gen_wave` の背景偽 M2 混入条件へ `w != 3` を追加し、`Wave B (w == 3)` では静寂と `C3` ランダム罠のみにする。
   - `U2` に、`Wave B` で非構造 M2（`!target_active && wake[2] >= 2`）が 0 件であることを検証する試験を追加。
2. **P4（`YOKED` の M2 元波 ID `m2_wave_id` 移送と両 L1 除外）**:
   - `EvalFrame` に `m2_wave_id::Int` を追加（通常列は `m2_wave_id = w`、`yoke(fr)` では `m2_wave_id = b.wave_id` を移送）。
   - `L1(ITT)` および `L1(settled)` の `Wave B` 除外判定を `ef.wave_id != 3` ではなく **`ef.m2_wave_id != 3`** に変更する（`FWD` の `t=1791` 等へシフトされた `Wave B` 由来 `C3` が `Ph4` 扱いで採点されないようにする）。
   - `U2` に、`yoked` で `FWD t=1791`（シフト元 `t=1754` ∈ `Wave B`）の `m2_wave_id == 3` となること、および `m2_wave_id == 3` が両 L1 から除外されることを検証する試験を追加。
   - 冒頭コメント E5〜E7 を整合更新。

## 確認と報告
- 修正後に `julia experiments/at6_persistent_core/run_at6.jl --mode unit` を実行し `UNIT: PASS`（`out/unit.log` 更新）を確認。
- 既存の `U1_BAND (701901..08)` 回帰確認（`AT6_CORE` vs `Q_LINEAR_PLUS_I / SPLIT_WALLET / YOKED` 等）の結果と修正箇所（`ファイル:行`）を簡潔に報告してください（`at6_persistent_core.jl`・`predictions.md`・既存 35 凍結・`~/bridge-protocol/` 非変更、凍結ファイル作成・`cal/dev/eval`・`git commit` 禁止）。
