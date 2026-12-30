# Stage AT6 Phase A 独立読取専用 I-R Round 1（`codex-lab` 宛・凍結前・正規帯 `73169xxx` 未開封）

承認 `#163`・確定仕様 `discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md`（r1.0＋§2.1 波内事象規則明記）に基づき、`claude-lab` が隔離実装した 3 ファイルを**読取専用**で独立監査してください（ファイル編集・削除・`cal/dev/eval` 実行禁止）。

## 監査対象ファイル
1. `experiments/at6_persistent_core/at6_persistent_core.jl`（565 行、冒頭 R1〜R9 明記）
2. `experiments/at6_persistent_core/run_at6.jl`（約 1,400 行、冒頭 E1〜E8 明記、`--mode unit` `85/85 PASS` → `experiments/at6_persistent_core/out/unit.log`）
3. `experiments/at6_persistent_core/predictions.md`（P1〜P20、`73169xxx` 未開封、U1 診断後に区間未改変）
4. `discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md`

## 重点監査ポイント（ブロッカー／反例がないか）
1. **コア厳密性（`at6_persistent_core.jl`）**:
   - 処理順 **①〜⑨**：①嵐直後・④行動費直後・⑧罰則直後の各吸収死（④死亡で⑤〜⑨ゼロ・⑧死亡で⑨補充ゼロ）と、③直前の `alive_pre_act` 記録が厳密か。
   - 立上りラッチ `m1_armed / m2_armed`（毎有効歩更新・欠測非変更）、窓決済優先→満期負更新（`win_all_valid` は M2 のみ・全歩有効かつ未発火時のみ）、`FIXED_LAG_ONLY` の 1 歩評価（`t == win_open + 4`）、`τ = 0` 非決済、外部採点タグ 0・BLAS 0、`Int64` 3/4 プール保存＆`SPLIT_WALLET` 相互融通禁止、`state_hash` 網羅性。
2. **ランナー＆生成過程（`run_at6.jl`）**:
   - 単一読込ブート（`AT6_BOOT_RUNNER_SHA` / `CORE_BOOT_BYTES` / `verify_freeze` の単一 `read` ＆ Julia `SHA.sha256` 直接照合・`O_EXCL` 印・予約帯 `73160000..73169999` 保護）。
   - 厳密対称 `FWD / REV` 波単位独立移送（`Ph4=1791, Ph5=2151`、境界跨ぎ 0、`Wave B` 収益イベント 0・`C3` 罠のみ）。
   - 全 10 関門（`Int128` 交差積・`G3.4 tv_alive` 分母=`alive_pre_act && is_tv` ＆分母 0 強制 FAIL・`SPLIT_WALLET` 生存時 `E_body == E_info + E_act` 両財布合計比較・`U1..U8` 網羅性・既存 35 正規凍結 177 項目照合）。
   - `claude-lab` 確認事項 2 点：① `L1(settled)` 分母からも `Wave B` を除いた点、② 偽 M2 の前歩発火判定を欠測前で見ている点、の妥当性。
3. **予測ファイル整合（`predictions.md` vs `run_at6.jl` の `predictions()` / `say_p20`）**:
   - `P1..P20` の式が文面と 1 対 1 一致し、`P20` が stamp 発行後に評価されているか。

日本語で簡潔に回答（命題番号つき、ブロッカーがあれば `ファイル:行` と反例・修正案を明記）し、末尾に **`VERDICT: ACCEPT`** または **`VERDICT: CHANGES_REQUESTED`** を明記してください。
