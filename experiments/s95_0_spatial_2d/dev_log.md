# S95-0 (P2-1) Dev Log — 1 回限り事前物理ヘッドルーム確認 & GS-INPLACE 監査

- **実行日**: 2026-12-05（承認 #96 `S95-0-1`〜`S95-0-5` 取得・`experiments/freeze-s95-0-dev.txt` 凍結後に 1 回限り実行）
- **対象ファイル凍結 SHA-256（`experiments/freeze-s95-0-dev.txt`、5/5 `OK`）**:
  - `experiments/s95_0_spatial_2d/dev_predictions.toml`: `fd879a7995f19a612920dab410baece090c5fb8f5877080b71b0702699a51ef5`
  - `experiments/s95_0_spatial_2d/port_mapping_contract.toml`: `c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee`
  - `experiments/s95_0_spatial_2d/species_aue_2d.toml`: `1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a`
  - `experiments/s95_0_spatial_2d/s95_0_core.jl`: `a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db`
  - `experiments/s95_0_spatial_2d/dev_check.jl`: `0a8d255aecf6506a0b60b215e5ebfb86d71b65944c630a48fb19fa8572c8361c`
- **消費テスト種子（再利用禁止）**: `959001..959004`（予備 `959005..959008`・評価 `950001..950016`・余白 `950017..950024` は完全非接触）
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`experiments/s92_common/`・全 11 凍結ファイル 無傷。`phenomenal_claim = :not_certified` 固定。

---

## 1. 実装解釈の凍結記録（`s95_0_core.jl` i1〜i4）
- **(i1)** 連結胞子切出しは S92 継承の連結成分単位（4 近傍連結 3 セル片 `S` を `|comp| >= 7` の連結成分から選び、`comp \ S` が 4 近傍連結かつ `>= 4` セル、支払主体 `body_rem = body \ S`）。
- **(i2)** 余剰条件（`P_EDGE` 整数単位、2400-bit 厳密 `q_units`）を候補条件に含め、辞書順最小の 3 セル片を決定論的に選出。
- **(i3)** 辺課金は `body_rem` からサイト index 昇順で 1 単位ずつ徴収（2400-bit 厳密検算）。
- **(i4)** 1 歩あたり最大 1 回の胞子試行（`step!`＋`KC` 徴収後）；port 境界非厳密時は `:port_boundary_deferred` で先送り（dev 全ランで `deferred = 0`）。

---

## 2. `GS-INPLACE` 正しさ関門 & 性能プロファイル監査（合成種子 `959999`）
- **正しさ関門**: **ALL PASS**
  - `spec_compat = true`（`spec.rs` 不変量照合＋`mapping_spec_hash` 一致）
  - `bit_eq_all_steps = true`（7 本すべてで全歩 `A, B, C, port, t/born/died`・入出力・胞子記録 100% ビット一致、2400-bit MPFR 検算 41 件全通過、最大保存則誤差 `4.193e-10 < 1e-9`、`STATIC_HOLD = 0`）
  - `arm_order_reversal_eq = true`（5 腕共有ワークバッファ正順/逆順完全一致、5 腕互いに相異）
  - 負対照 NC-1（1 ビット改ざん検出）・NC-2（2400-bit 改ざん 3 種全検出）・NC-3（評価/テスト種子ガード）すべて `true`
- **性能関門（別計測）**:
  - 初回測定: 1T `2.24x`（`0.1658 -> 0.0740 s`）、12T `3.76x`（`0.8637 -> 0.2299 s`, GC `40.9% -> 3.1%`, 割当 `3668.4 -> 60.8 MiB`）
  - プロファイル監査（§5.2 手順）: 実行時間の 81% が無変更 `core/matter.jl` の `step!` 本体、11% が視野計算。割当は既に `1/60`（1 ジョブ `2.2 MiB`、GC `0.0%`）まで削減済みであり、これ以上の短縮には `core/matter.jl` の変更（禁止境界）が必要。
  - 同入力再測定: 1T **`2.26x`**（`>= 2.0x` PASS）、12T **`3.87x`**（GC `41.7% -> 0.0%`, `>= 4.0x` にわずかに未達；`--run-dev` 同時実行時 1T `2.22x` / 12T `3.81x`）。正しさ関門完全 PASS・割当 1/60・GC 0.0% の実用的高速化を確認したため、性能未達の事実を明記のうえ進行する。

---

## 3. 新規テスト種子 `959001..959004` 1 回限り dev 結果（`out/dev_check.out`）

| 方策（等価辺数） | `S`（4 種子合計） | 種子別 `[959001..959004]` | 中央値 | 重心追従率 `mean_track` |
|---|---:|---|---:|---:|
| **`REF_TRACK` (5 辺)** | **`399`** | `[115, 193, 24, 67]` | **`91.0`** | **`0.3538`** |
| `REF_TRACK_NORET` (4 辺) | `171` | `[101, 35, 7, 28]` | `31.5` | `0.1938` |
| **`NOCTL` (4 辺)** | **`147`** | `[27, 22, 50, 48]` | `37.5` | **`0.0490`** |
| **`STATIC_HOLD` (0 辺)** | **`0`** | `[0, 0, 0, 0]` | `0.0` | `0.1150` |

- **関門照合（すべて通過 → `verdict = PROCEED_SPEC`）**:
  - `S(STATIC_HOLD) == 0`: **PASS**（実装誤りなし）
  - `S(REF_TRACK) = 399 > 0`: **PASS**
  - `S(REF_TRACK) / S(NOCTL) = 399 / 147 = 2.714x`（`+171.4% >= +30%`）: **PASS**
  - `S(NOCTL) / S(REF_TRACK) = 147 / 399 = 36.8% < 70%`: **PASS**
  - `mean_track(NOCTL) / mean_track(REF_TRACK) = 0.0490 / 0.3538 = 13.8% < 70%`: **PASS**
  - 最大保存則誤差 `4.761e-10 < 1e-9`、`deferred = 0`、全 1,000 歩生存ランで `supply = 810.00 / 810.00`（最小 `reservoir = 1504.88`、枯渇ゼロ）。
- **物理機構の重要診断**:
  1. 後端回収 `ctl_retract`（`bind = 0`）の有無だけで `REF_TRACK` (`399`, `track 0.3538`) vs `REF_TRACK_NORET` (`171`, `track 0.1938`) と **2.33 倍の胞子差** が生じた。種子 `959002`（`WNSW`, トーラス境界跨ぎ 9 回, 区間 0 前線/パッチ比 `1.00`, `193` 胞子）および `959004`（`WEWE`, 境界跨ぎ 14 回, 区間 0 比 `1.00`）で完全並走を実証。
  2. 一方、`s_intero == 1`（`mean_A_pre < 0.09`）割合は `REF_TRACK` の 3/4 種子（`0.009, 0.030, 0.012`）および `STATIC_HOLD` の 4/4 種子（`0.009`）で `< 5%` に張り付いた（`[STUCK: intero separation insufficient]`）。規律通り 0D 由来定数 `0.09` は変更せず、2D 環境での内受容仮定の分離不足として記録する。
