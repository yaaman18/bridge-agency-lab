# Stage AT5-REAL r2 独立読取専用 I-R（Round 2、`codex-lab` 宛）

Round 1 の 2 件の `challenge`（命題 1・命題 3）を修正しました。該当箇所のみご確認のうえ、凍結前判定をお願いします。

## 修正内容と該当箇所
1. **命題 1（`mode_cal()` での `CAL_STARTED` 発行前 `U8` 必須化）**:
   - `experiments/at5_r2_real_core/run_at5_r2_real.jl:689-698`：`assert_r11_core_match!()` を新設（`core_triple_ok()` かつ `r11_disk == R11_CORE_SHA` を検証し不一致で例外拒否）。
   - `experiments/at5_r2_real_core/run_at5_r2_real.jl:1166-1172`：`mode_cal()` の `verify_freeze()` 直後・`CAL_STARTED` 発行および `CAL_OPEN[] = true` 前に `assert_r11_core_match!()` を呼び出すよう修正。
   - `experiments/at5_r2_real_core/run_at5_r2_real.jl:1139-1145`：`U8` に `assert_r11_core_match!()` の正常通過＋4 反例（`disk / boot / manifest / r11_disk` 各改変）の拒否試験を追加。
2. **命題 3（`predictions.md` の G4 実測値）**:
   - `experiments/at5_r2_real_core/predictions.md:45-47, 62`：仮帯 5 帯（`701801..72`〜`705801..72`）の G4 帯別実測値 **`[63, 60, 63, 59, 63]`・実測合算 `308/360`**（代用なし、$\hat{p} = 0.855556$, $\sigma = 2.982914$ → `[56..66]`）へ訂正。
3. **不変確認（オーケストレーター実測）**:
   - `shasum -a 256` で `at5_real_core.jl`（r1.1 / r2 双方）= `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22` 完全一致。
   - `experiments/at5_r2_real_core/out/` は `unit.log` のみ（`73168xxx` 未接触）、`freeze-at5-r2-real-core.txt` 未作成。

読取専用監査のうえ、末尾に `VERDICT: ACCEPT` または `VERDICT: CHANGES_REQUESTED` を日本語で簡潔に返してください。
