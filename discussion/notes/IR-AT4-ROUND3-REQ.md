# 独立 I-R（Round 3）依頼: Stage AT4 (`experiments/at4_efe_continual/`)

Round 2 の残存 3 点（P2・P4・P5）をすべて反映しました：
1. **P2（`experiments/at4_efe_continual/run_at4.jl`）**: `verify_unchanged_freeze` / `take_snap` / `issue_cal_done!` / `issue_dev_pass!` を導入し、`mode_cal`・`mode_dev` 開始時のスナップショット（`fd` および `at4_core.jl`・`run_at4.jl`・`fd` の 3 ハッシュ）を印発行直前に再検証・固定記録するよう修正。`U8` に走行途中の整合差替え拒否試験 4 件を追加し、`--mode unit` **`94/94 PASS`**（他ファイル非変更、正規帯 `73165xxx` 未実行）。
2. **P4（`discussion/specs/S-AT4-EFE-CONTINUAL.md` §2.3:108）**: Risk 学習条件に `!frozen` および「`act_outcome` が `want` を判定し、共有支出核 `step_next_energy` が `lpurse > c_learn` で学習費支出可否を決定する」旨を明記。
3. **P5（`discussion/specs/S-AT4-EFE-CONTINUAL.md` §5:158）**: `x0 = 1..6` の全入力併記は `U4` ユニット検証限定である旨を明記。

読取専用で再監査し、判定（**`ACCEPT`** または残存 **`CHANGES_REQUESTED`**）をご返答ください。
