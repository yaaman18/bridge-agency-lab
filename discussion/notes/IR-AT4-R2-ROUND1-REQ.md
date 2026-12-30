# 独立 I-R（Round 1）依頼: Stage AT4-r2 (`experiments/at4_r2_efe_continual/`)

- **仕様正本**: `discussion/specs/S-AT4-R2-EFE-CONTINUAL.md` 確定版 r2.0（承認 `discussion/decisions-log.md #160`、`r3` 禁止）
- **レビュー対象ファイル（読取専用監査・新帯 `73166xxx` 絶対未実行）**:
  1. `experiments/at4_r2_efe_continual/at4_r2_core.jl`（r1.0 `at4_core.jl` との diff 監査）
  2. `experiments/at4_r2_efe_continual/run_at4_r2.jl`（r1.0 `run_at4.jl` との diff 監査＋`U8/U9` 監査）
  3. `experiments/at4_r2_efe_continual/predictions.md`（P1〜P24 条件列 0 差分＋C1〜C3・P3 記載監査）
  4. `experiments/at4_r2_efe_continual/README.md`

## 重点監査項目
1. **r1.0 からの厳密 1 点改訂（`tau_surv: 175.0 -> 140.0`）と 0 差分据え置き**:
   - `diff -u experiments/at4_efe_continual/at4_core.jl experiments/at4_r2_efe_continual/at4_r2_core.jl` で、先頭コメント・モジュール名・`BASE_P.tau`（`175.0 -> 140.0`）・帯定数（`73165 -> 73166`＋旧 `73165xxx` 拒否）以外の差分が一切ないこと。
   - `run_at4_r2.jl` で G1〜G5・閾値・P1〜P24・`verify_freeze` 単一読込バイト列・`cal_done.stamp`・`dev_pass.stamp`（`rho_star`＋開始時スナップショット固定）・`band_g14` が r1.0 と厳密同一であること。
2. **`U8`（既存 32 凍結本体 32/32＋165/165 OK）および `U9`（r1.0 全 18 群 `RunRes`・`state_hash` ビット完全一致）**:
   - `U9` が `tau = 175.0` で全 18 群すべての `RunRes` 全フィールドと `state_hash` を比較し、1 件でもズレれば即 `FAIL` になる実装か。
3. **`predictions.md` の C1〜C3・Codex P3 記載と P1〜P24 条件整合**:
   - 旧 `EVAL 73165401..72` の未開封退役、選定来歴・台地数値、安全崖勾配の原因仮説表記、P1〜P24 条件の機械照合一致。

## 回答形式
- **判定**: **`ACCEPT`** または **`CHANGES_REQUESTED`** を冒頭に明記してください。
