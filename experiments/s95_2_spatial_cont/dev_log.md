# S95-2 Dev Sanity Check Log (`959201..959204`, one-shot frozen run)

- **実施日時**: 2026-12-06 21:02 JST
- **承認**: `decisions-log.md` #98（`S95-2-1`〜`S95-2-5`）
- **事前凍結**: `experiments/freeze-s95-2-dev.txt`（4/4 `OK`：`dev_predictions.toml` sha `32405172...`, `species_aue_2d_p2b.toml` sha `2260cd70...`, `s95_2_core.jl` sha `82f13606...`, `dev_check.jl` sha `3e980d23...`）
- **ログ**: `experiments/s95_2_spatial_cont/out/dev_check.out`, `out/gs_inplace.out`
- **評価種子非接触**: `952001..952016` 未開封・非接触。変異進化腕非実行・チューニング非実施。
- **消費済み dev 種子（再利用禁止）**: `959201..959204`（予備 `959205..959208` 未使用温存）。

## 結果要約（`verdict = PROCEED_SPEC`）
- **D0 (`GS-INPLACE`・4 継ぎ目契約・保存則)**: **`PASS`**（合成種子 `959997` で `in-place` vs `deepcopy` 参照 100% ビット一致、腕順逆転一致、`W_ZERO (c=4) == CIRCUIT_NOCTL`・`W_REF_TRACK (c=5) == REF_TRACK` 100% ビット一致、最大保存則誤差 `4.070e-10 < 1e-9`）。
- **D1 (`W_ZERO_C6` Gen 0 非空保証)**: **`PASS`**（`4/4` 種子すべて `spores_paid >= 1`：`[29, 13, 13, 97]`、計 `152`、`W_ZERO_C6 / NOCTL_C4 = 0.4951`）。
- **D2 (単一厳密整数ヘッドルーム `W_REF_TRACK_C6` vs `NOCTL_C4`)**: **`PASS`**
  - `W_REF_TRACK_C6`（`n_cost = 6`）：`S_ref = 512 > 0`, `T_ref = 1,787 > 0`（追従率 `0.4467`）
  - `NOCTL_C4`（`n_cost = 4`）：`S_noctl = 307`, `T_noctl = 502`（追従率 `0.1255`）
  - 厳密整数判定：`10 * S_noctl (3,070) < 7 * S_ref (3,584)`（`S_noctl / S_ref = 0.5996`）、`10 * T_noctl (5,020) < 7 * T_ref (12,509)`（`T_noctl / T_ref = 0.2809`）。
- **D3 (単段変異子 24 体記述診断・非チューニング、事前予測照合)**:
  - `spore_emitters`: **`24/24`**（予測 `>= 16/24` → **`HIT`**）
  - `all4_on_at_zero_vis`: **`10/24 = 0.417`**（予測 `[0.45, 0.75]` → **`MISS`**；今回の行抽選 `[7, 7, 5, 3, 2]` で行 5 が 2/24 と少なかったこと＋`s_intero ∈ {0,1}` 両入力判定による）
  - `differing_head_mutants`: **`19/24 = 0.792`**（予測 `~0.15..0.60` → **`MISS`**；`W=0` 境界上での 1 行 6 成分摂動は予測以上に高頻度で視野/内受容依存出力を発現した）
  - 付記（事実）：`W_ZERO_C6`（`959201` で `29` 胞子）に対し、単段 1 行変異子 24 体中 4 体（`slot 2, 6, 8, 21`）が `36〜37` 胞子を産出した。

## 次工程
`verdict = PROCEED_SPEC` により、`S95-2` 本試験仕様書 `discussion/specs/S95-2-draft-spatial-cont.md` および予測 `experiments/s95_2_spatial_cont/predictions.toml` を起草し、3 者並列 S-R → `experiments/freeze-s95-2.txt`（厳密 2 行 SHA-256 凍結）へ進む。
