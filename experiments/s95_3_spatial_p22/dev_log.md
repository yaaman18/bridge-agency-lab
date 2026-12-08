# S95-3 Dev Log（Phase 2 環境・行動機構再設計 R2: P2-2 主連結成分保存並進 M1 ＋ 厳格 `EROSION = 0.02, INIT_OFFSET = 1`）

- **実施日**: 2026-12-07
- **承認**: `discussion/decisions-log.md` `#100`（`S95-3-1`〜`S95-3-5`）
- **設計書**: `discussion/notes/D-S95-3-SPATIAL-REDESIGN.md` r1.1（sha `82911686a1381fb15f654d55185f81e5399ab631c467a8c43433d5d05231bfde`）
- **事前凍結**: `experiments/freeze-s95-3-dev.txt`（6 行 SHA-256；既存 17 凍結ファイル 42 件と合わせ全 18 凍結ファイル 48/48 `OK`）
- **正本 Lean 検証**: `formal/SpatialMoveConserved.lean`（sha `50bc5e572f75937d144ecb195402dad8f268a30e5aadefa8a3a148ee3f234bca`、`sh formal/check.sh` 通過、5 定理 `sorry` ゼロ・警告 0）
- **既存コア回帰**: `sh core/check/run.sh` exit 0（JS 42/42, Rust 29/29, wasm 1/1, L2/L2+SF 不一致 0）
- **出力ファイル**:
  - `experiments/s95_3_spatial_p22/out/gs_inplace.out`（sha `fb16be18c1b9cc3bdd653a101958e94ed46e58260bc3a5610f9e49bdb579f80f`）
  - `experiments/s95_3_spatial_p22/out/dev_check.out`（sha `36a5fb392fffdeffdf968019e63546c5c2f7c4d3a54f3a83c8bc5af6df8ea8cb`）
- **評価種子 `956001..956016`**: **完全未開封・非接触**（`STOP_REDESIGN` に従い即停止）。`phenomenal_claim = :not_certified` 固定。

---

## 1. 最終判定

- **`verdict = STOP_REDESIGN  [D1: a W_ZERO arm is empty on some seed]`**
- **ゲート別結果**:
  - **`D0`（Lean・全 18 凍結ファイル・`GS-INPLACE`・2400-bit 移動/胞子決済・保存則）**: **PASS**（最大保存則誤差 `5.280e-10 < 1e-9`、34 単体/改ざん拒否テスト全 PASS、15 ケース＋ドナー全 1,000 歩ビット一致、2400-bit 胞子 1,027 件・移動 4,421 件検証）
  - **`D1`（Gen 0 非空保証、各 `4/4` 種子で `spores_paid >= 1`）**: **FAIL**
    - `W_ZERO_C6`: `[8, 32, 71, 12]`（計 `123`、`4/4` 非空）
    - `W_ZERO_C8_OFF`: `[8, 10, 70, 11]`（計 `99`、`4/4` 非空）
    - **`W_ZERO_C8_LIVE`**: `[5, 0, 1, 1]`（計 `7`、`3/4` — **種子 `959602` で `0` 胞子・30 歩死**）
  - **`D2`（`REF_C8` vs 4 対照、合計＋種子別各 `>= 3/4` 勝＋`NOCTL_C4` 厳密 70% 不等式）**: **PASS（全 4 対照・全 4 種子 4/4 全勝）**
    - `REF_C8 (W_REF_TRACK_P22, n_cost = 8, :off)`: **`S_ref = 765`（`[192, 188, 196, 189]`）、`T_ref = 4,000 / 4,000`（全 4 種子 1,000 歩完走、ドナー再開 0 回）**
    - vs `NOCTL_C4`（`S = 103`, `T = 515`）：`10*S_c (1030) < 7*S_ref (5355)`（`S_noctl / S_ref = 0.1346 <= 0.50`）、`10*T_c (5150) < 7*T_ref (28000)`（`T_noctl / T_ref = 0.1288`）、種子別 **`S 4/4, T 4/4` PASS**
    - vs `OFF_C8`（`S = 99`, `T = 596`）：合計・種子別 **`S 4/4, T 4/4` PASS**
    - vs `YOKED2D_C8`（`S = 63`, `T = 431`）：合計・種子別 **`S 4/4, T 4/4` PASS**
    - vs `YOKEDMOVE_C8`（`S = 63`, `T = 431`）：合計・種子別 **`S 4/4, T 4/4` PASS**（開示：`W_REF_TRACK_P22` は内受容重み 0 のため同一ドナー・同一シフトで `YOKED2D_C8` と指令列・結果が一致）

---

## 2. 事前予測との照合（外れた予測の正直な記録）

| 項目 | 事前予測 (`dev_predictions.toml`) | 実測 | 照合 |
|---|---|---|---|
| `d0_lean_and_gs_inplace` | `PASS` | `PASS` (`5.280e-10`) | 一致 |
| `d1_zero_nonempty` | `PASS` | **`FAIL`**（`W_ZERO_C8_LIVE` 種子 `959602` が `0` 胞子） | **外れ** |
| `d2_p22_headroom_all_4_controls` | `PASS` | `PASS`（全 4 対照 4/4 全勝、`S_noctl/S_ref = 0.1346`） | 一致 |
| `verdict` | `PROCEED_SPEC` | **`STOP_REDESIGN`** | **外れ** |
| `d3_r2_s_ref_gt_r1_s_ref` | `true` | `true`（`R2 765` vs `R1 103`, `+662` 胞子） | 一致 |
| `d3_ref_gt_rand_walk` | `true` | `true`（`REF 765, T 4000` vs `RAND-WALK 14, T 143`） | 一致 |
| `d3_live_plast_diag_gt_shuf` | `true` | `true`（`+1.125` vs `+0.000`） | 一致 |
| `d3_live_plast_s_gt_shuf` | `true` | **`false`**（`LIVE 7` vs `SHUF 7` 同点） | **外れ** |
| `d3_mutant_beats_zero_c6` | `true` | `true`（`4/24` 体が `W_ZERO_C6 = 8` 超過、最大 `59` 胞子） | 一致 |

---

## 3. `D3` 記述診断の主要発見（チューニング非使用）

1. **R1 vs R2 分解（`D3.1`）**:
   - 同一厳格環境（`EROSION = 0.02, INIT_OFFSET = 1`）下で、旧 P2-1 自爆型移動 `R1_REF_TRACK_C8` は `S = 103, T = 928`（完走 0/4）と **`R1_NOCTL_C4`（`S = 103, T = 515`）と胞子数同点** に沈んだ。
   - 一方、新 P2-2 主連結成分保存並進 `R2 REF_C8` は同一環境で **`S = 765, T = 4,000`（完走 4/4）** を達成し、純粋な移動機構差だけで `+662` 胞子（7.43 倍）・`+3,072` 追従歩（4.31 倍）の決定的ヘッドルームを生み出した。
2. **`RAND-WALK` 対照（`D3.2`）**: `S = 14, T = 143` vs `REF_C8 S = 765, T = 4,000`（胞子 54.6 倍）。
3. **P2-2 挙動・往復開示（`D3.3`）**:
   - `REF_C8` の移動成立率は 4 種子合計 `3,831 / 3,831 = 100.0%`（衝突 0・不足 0・Port ブロック 0・`multi_comp_steps = 0`）、1,000 歩移動費 `35.11〜36.41 mu`。
   - **P3 往復懸念の開示**: 静止パッチ単体試験で即時逆行率 `0.6616`（`647 / 978`）、dev 4 種子非移動区間でも `0.5991〜0.6512`（すべて `>= 0.10`）。パッチ縁での毎歩 1 マス往復ホバリングが起きていることを明確に開示する（`W_ZERO` では移動 0 回で `NA [zero_consec_moves]`）。
4. **`D1` 失敗（`W_ZERO_C8_LIVE` 激減）の原因診断（`D3.4`）**:
   - `ZERO_C8`（静止 `moves = 0`）は 4 種子計 `99` 胞子（`[8, 10, 70, 11]`）を出したのに対し、`LIVE_PLAST`, `SHUF_MOD_PLAST`, `PERT_ONLY` の 3 腕はいずれも **`[5, 0, 1, 1]`＝計 `7` 胞子** へ激減した。
   - 原因は可塑性更新ではなく、**`W = 0`（境界ちょうど `z = 0`）へペア 0 の `K_HALF = 9` 歩連続摂動（`A_PERT = ±64`）を加えることで初期 30〜55 歩に 9〜27 マス自発並進して餌パッチから飛び出し、`EROSION = 0.02` の領域で早期餓死した** ためと確認された。
5. **単段 1 行変異子 24 体診断（`D3.5`, 種子 `959601`, `W_0 = 0, n_cost = 6`）**:
   - `W_ZERO_C6 = 8` 胞子（142 歩）に対し、**4/24 体** が大幅超過（mutant 16: `59` 胞子 / 404 歩 / `track 281`、mutant 14: `35` 胞子、mutant 18: `24` 胞子、mutant 23: `20` 胞子）。P2-2 × `CONT_LIN30 (n_cost = 6)` では `W_0 = 0` から 1 変異で最大 7.4 倍の選択勾配が存在する。
