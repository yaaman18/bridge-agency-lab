# Stage AT6 Phase A 独立読取専用 I-R Round 2（`codex-lab` 宛・凍結前・正規帯 `73169xxx` 未開封）

Round 1 の指摘 4 点（P2・P3・P4・P6）をすべて反映しました。該当箇所を読取専用で監査し、残存ブロッカーがなければ **`VERDICT: ACCEPT`** を返答してください。

## 修正内容と該当箇所
1. **P2（`CURIOSITY_ERR` 既知 TV 窓例外の仕様明記）**:
   - `discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md` §1.4 ⑥ に「ただし対照群 `CURIOSITY_ERR` のみ AT5 R3 と同様に既知 TV 抑制を無効化」と明記（`at6_persistent_core.jl` 非変更）。
2. **P3（`Wave B` 内の非構造偽 M2 を 0 にする）**:
   - `experiments/at6_persistent_core/run_at6.jl:194`：背景偽 M2 の混入条件へ `&& w != 3` を追加。
   - `run_at6.jl:987-999`：`U2` に `Wave B` 全 7,040 歩で `!target_active && wake[2] >= 2` が 0 件の試験を追加（PASS）。
3. **P4（`YOKED` の M2 元波 ID `m2_wave_id` 移送と両 L1 除外）**:
   - `run_at6.jl:81, 225, 237, 773-776`：`EvalFrame` へ `m2_wave_id::Int` を追加し、`yoke` で `b.m2_wave_id` を移送。
   - `run_at6.jl:305`：L1(ITT)・L1(settled) の除外条件を `ef.m2_wave_id != 3` へ統一（`run_at6.jl:16-20` の E5〜E7 コメントも更新）。
   - `run_at6.jl:987-999`：`U2` に `YOKED` の `FWD t=1791`（シフト元 `t=1754` ∈ `Wave B`）で `m2_wave_id == 3` かつ `n_tgt` が `target_active && m2_wave_id != 3` 件数と一致する試験を追加（PASS）。
4. **P6（`G3.3` 先頭 12 決済の対象明記）**:
   - `discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md` §2.3 `G3.3` に「`Ph5` 内の構造標的 `target_active` に対する先頭 12 決済（`settled`）」と明記。
5. **非変更・回帰確認**:
   - `at6_persistent_core.jl`・`predictions.md`（P1..P20）・既存 35 正規凍結・`~/bridge-protocol/` すべて非変更。`--mode unit` は **`UNIT: PASS (88/88)`**（`out/unit.log` 更新済み）。

日本語で簡潔に回答し、末尾に `VERDICT: ACCEPT` または `VERDICT: CHANGES_REQUESTED` を明記してください。
