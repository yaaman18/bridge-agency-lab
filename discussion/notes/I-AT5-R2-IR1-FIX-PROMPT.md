# Stage AT5-REAL r2 I-R Round 1 指摘 2 点の最小修正依頼（`claude-lab`）

`codex-lab` 独立 I-R Round 1（`.codex-turns/20261230-080905-medium.jsonl.last`）で以下 2 点の `challenge` を受けました。`experiments/at5_r2_real_core/run_at5_r2_real.jl` と `experiments/at5_r2_real_core/predictions.md` のみを最小修正してください（`at5_real_core.jl` および既存凍結・仕様ファイル・正規帯 `73168xxx` には一切触れないこと）。

## 修正 1（命題 1: `mode_cal()` の `U8` 必須化）
- `run_at5_r2_real.jl` の `mode_cal()`（1153〜1163 行付近）では、`CAL_STARTED` stamp を発行して `CAL_OPEN[] = true` にする前に **`U8` の三者一致検査（`r11_core_sha() == R11_CORE_SHA && core_triple_ok()` および r1.1 実ファイル一致）** を必ず実行し、不一致なら `CAL_STARTED` を発行せずに拒否終了（`error(...)` または `VERDICT: AT5_R2_CAL_REFUSED` で非 0 終了）するようにすること。
- あわせて `U8` のユニットテストにも、`mode_cal` が使うガード関数（例: `assert_r11_core_match!()`）が正常時に通過し、1 バイト改変・別 SHA の反例で例外を出して拒否することを 1 件追加すること。
- （小整理）`U7` の一時テスト用ダミーファイル名も紛らわしくないよう `freeze-at5-r2-real-core.txt` 相当に揃えてよい（任意、既存の挙動を壊さない範囲で）。

## 修正 2（命題 3: `predictions.md` §1・§2 の G4 帯別実測値・実測合算の明記）
- 仮帯 5 帯（`701801..72`〜`705801..72`, `ph3_end=600`）の G4 実測値は代用ではなく実際に **`[63, 60, 63, 59, 63]`（実測合算 `308/360`）** である（実測ログ確認済み）。
- `predictions.md` の §1 と §2 の G4 行から「帯別は 59..63 のみ記録」「代用した」の記述を削り、**帯別実測 `[63, 60, 63, 59, 63]`・実測合算 `308/360`・$\hat{p} = 0.855556$・$\sigma = 2.982914$ → `[56..66]`** と実測値どおり正確に記載すること。

## 完了条件
- 修正後 `julia --project=. experiments/at5_r2_real_core/run_at5_r2_real.jl --mode unit` を実行し全項目 PASS を確認。
- `at5_real_core.jl` の SHA-256 が `e2ea05cd...` 不変であること・正規帯 `73168xxx` 非接触であることを報告すること。
