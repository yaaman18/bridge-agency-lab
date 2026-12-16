# Stage P1r3 (`efe_p1r3_physics`) 実行ログ・結果記録（`DEV + EVAL COMPLETE PASS`）

- **実行日**: 2026-12-14
- **承認**: `decisions-log.md` `#123`（`efe_p1_core.jl:92` `gradient(r)` 1 行修正＋`r_pulse=1600, d_div=64`、`r4` 禁止、全関門非緩和）
- **独立 I-R レビュー**: `claude-lab`（`.claude-turns/20261214-204117-low.json`, `ALL ACCEPT`）
- **凍結ファイル**: `experiments/freeze-efe-p1r3.txt`（厳密 3/3 OK、manifest SHA-256 `96e542adcad9074396715a4973bc882de1bfbdefa49fcf6959f3aa9845953a3f`）
  - `efe_p1_core.jl`: `82a9a2fe0948dd55ecfeb62cee3d88b0a9c6a07d737832a73fd7dc72792f37e1`
  - `run_efe_p1.jl`: `4829c6b010e46abbec8f5a29803de7671f23f0c280412a88c319faab998f6f61`
  - `efe_p1_predictions.toml`: `d7ebcdd9c91c9466ae63e1cd1d2834c82bc10be18af8232bc82f6278d7580d7f`
- **単体試験**: `ALL_UNIT_PASS`（5,752/5,752 PASS、U5 3 シード合算別プロセス SHA-256 `82b0832e3d30da846c8d274e19032aff2dff14226c248ea0ebc6a390544d4b94`）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

## 1. `--mode dev`（`73120401..73120432`・32 シード）結果
- **判定**: **`VERDICT: EFE_P1_PASS`**（`G1=true, G2=true, G3=true, G4=true, gap_pct=100.0, reacquired=0`）
- 反射 6 群すべて完走 `0/32`（平均 `0.81〜1.31` サイクル）、`CUE_1BIT_MEM_RESET` `0/32`、`ORACLE` `32/32`、`CUE_1BIT_MEM` `32/32`（事前予測 9/9 全群 100% 的中）。

## 2. `--mode eval`（完全未見 `73120201..73120232`・32 シード・1 回限り確認的評価）結果
- **判定**: **`VERDICT: EFE_P1_PASS`**（`G1=true, G2=true, G3=true, G4=true, gap_pct=100.0, reacquired=0`）
- 反射 6 群すべて完走 `0/32`（平均 `0.50〜1.00` サイクル）、`CUE_1BIT_MEM_RESET` `0/32`、`ORACLE` `32/32`（平均 `8.0`）、`CUE_1BIT_MEM` `32/32`（平均 `8.0`）。
- 波動実測：`u10_diff = 0.0512`（予測差 `0.0`）、`u60_max = 1.02917e-10`（予測 `1.03e-10`）。
- 保存誤差厳密 `0`、LLVM FMA 違反 `0`、空間ブランケット漏れ `0`、別プロセス SHA-256 ビット完全一致。
