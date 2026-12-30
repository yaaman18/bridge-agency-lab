# Stage AT5-REAL r2 Phase A（確定版 r2.0・最終改訂）CAL / DEV / 完全未見 EVAL 実行記録

- 仕様: [`S-AT5-R2-REAL-EMBODIED-CORE.md`](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/discussion/specs/S-AT5-R2-REAL-EMBODIED-CORE.md) 確定版 r2.0（承認 `decisions-log.md #162`、最終改訂・`r3` 禁止、r1.1 不合格後の改訂であり初回確認と同格に扱わない）
- 実装: `claude-lab`（Opus 5.5）／読取専用独立 I-R: `codex-lab`（Round 2 `ACCEPT`）
- 凍結マニフェスト: [`experiments/freeze-at5-r2-real-core.txt`](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/freeze-at5-r2-real-core.txt)（4/4 OK、本体 SHA-256 = `297f4404e2fccf685a0ebdce67a11269fa2df661bb1ba5b6a208c8ff3c0f2977`）
- コア同一性（`U8`）: `experiments/at5_r2_real_core/at5_real_core.jl` = r1.1 凍結 `at5_real_core.jl`（SHA-256 = `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22` 完全一致）
- `phenomenal_claim = :not_certified` 固定（Lab 内仮定 `H-AT5`）。用語は「運用中の重み更新（連続学習）」。
- 予約帯（すべて消費済み・再利用厳禁）:
  - `CAL 73168701..73168772`（`N=72`）: `cal_started.stamp` / `cal_done.stamp` 発行済み
  - `DEV 73168101..73168172`（`N=72`）: `dev_started.stamp` / `dev_pass.stamp` 発行済み
  - `EVAL 73168401..73168472`（`N=72`, 完全未見 1 回限り確認的）: `eval_started.stamp` 発行済み

---

## 1. `--mode unit` および `--mode cal`（[`out/cal.log`](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/at5_r2_real_core/out/cal.log)）

- 独立 `--mode unit`: **`UNIT: PASS (78/78)`**（`DEV / EVAL` 起動前チェックは `77/77`；既存全 34 正規凍結 `34/34`・`173/173 OK`、`U8` 三者一致＋反例拒否、`U6` 最悪生存歩 `0.0019〜0.0029 ms <= 2.0 ms`）
- `--mode cal`:
  - `SPLIT_WALLET` 掃引: `rho=10: 0/72`, `20: 19/72`, **`30: 49/72 (medE 1768.0)`**, `40: 11/72`, `50..90: 0/72` → **`rho_star = 30`**
  - `U4 on CAL`: **`PASS`**（5,818 標本、wake-only ridge `0.4972` / kNN `0.4972` ∈ `0.44..0.56`；診断正対照 `1.0`）
  - 感度開示（関門外）: `baseline AT5_CORE 61/72 (medE 1964.0, L1 0.7603, Ph4 0.7917, Ph5 0.8333, TV 0.1251)` vs `SPLIT(30) 49/72 (medE 1768.0)`；`tau±20% / klin±20% / Eref-20%` は `60..61/72` の平坦台地（`Eref+20%` のみ `53/72`）。

---

## 2. 本番 `--mode dev`（`DEV 73168101..72`, `N=72`, [`out/dev.log`](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/at5_r2_real_core/out/dev.log)）

- **公式判定**: **`VERDICT: AT5_R2_DEV_PASS`**（`dev_pass.stamp` 発行・**全 10/10 関門 PASS**・**事前予測 `18/18` 完全的中［外れ 0 件］**・参考 Bonferroni **`11/11`** 全勝・`over_relaxation_flag = false`）
- 主指標: `AT5_CORE` 完走 **`62/72 (86.1%)`**, `medE = 2,031.5`, `L1(ITT) = 0.7595`（精査済 `0.8285`, `hit_obs agree 1.0000`）, `Ph4 = 0.8611`, `Ph5 = 0.8611`, `TV = 0.1280` (vs `CURIOSITY_ERR 0.5831`), `G4 = 62/72`, `YOKED = 0/72`（精査済 `0.5080`）。
- G2.2 ペア終端残高（全 11 対照全勝・参考 Bonferroni `11/11`）：
  - `SPLIT_WALLET(30)` (`52/72, medE 1,949.5`): **`12 / 0 / 60`** (`p = 2.441e-04`, PASS, Bonf yes)
  - `Q_LINEAR_PLUS_I` (`22/72`): `52 / 9 / 11` (`p = 9.014e-09`, Bonf yes)
  - `NO_KLIN` (`22/72`): `61 / 1 / 10` (`p = 1.366e-17`, Bonf yes)
  - `CURIOSITY_ERR` (`19/72`): `62 / 0 / 10` (`p = 2.168e-19`, Bonf yes)
  - 残り 7 固定対照（全 `0/72`）：各 `62 / 0 / 10` (`p = 2.168e-19`, Bonf yes)
- 環境緩和過多監査（関門外）：`SPLIT +9.7pt`（CORE 差 `+6.9 -> +13.9pt`）、`Q_LIN +8.3pt`（差 `+47.2 -> +55.6pt`）、`NO_KLIN +5.6pt`（差 `+44.4 -> +55.6pt`）、`CUR +2.8pt`（差 `+45.8 -> +59.7pt`）→ **`over_relaxation_flag = false`**（全 4 対照とも `+15pt` 未満かつ差拡大）。

---

## 3. 完全未見確認的 `--mode eval`（`EVAL 73168401..72`, `N=72`, 1 回限り, [`out/eval.log`](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/at5_r2_real_core/out/eval.log)）

- **公式判定**: **`VERDICT: AT5_R2_EVAL_PASS`**（`eval_started.stamp` 発行・**全 10/10 関門 PASS**・事前予測 **`16/18` 的中［外れ 2 件全件開示：`P7, P12`］**・参考 Bonferroni **`11/11`** 全勝・`over_relaxation_flag = false`）

### 3.1 全 12 群結果（`EVAL 73168401..72`, `N=72, rho_star=30`）

| 群 | 完走 | 中央終端残高 | L1(ITT) | L1(精査済) | 純 Ph4 再訪 | Ph5 反転適応 | TV 注目 | G2.2 ペア勝敗（AT5 対比） |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| **AT5_CORE** | **56/72 (77.8%)** | **1,824.5** | **0.7204** | **0.8313** | **0.7778** | **0.7778** | **0.1221** | — |
| SPLIT_WALLET(30) | 43/72 (59.7%) | 1,423.0 | 0.6570 | 0.8323 | 0.6667 | 0.5972 | 0.1156 | **13 / 0 / 59** (`p = 1.221e-04`, PASS, Bonf yes) |
| Q_LINEAR_PLUS_I | 23/72 (31.9%) | 0.0 | 0.5458 | 0.8522 | 0.3194 | 0.3194 | 0.0998 | **47 / 10 / 15** (`p = 3.757e-07`, PASS, Bonf yes) |
| NO_KLIN | 18/72 (25.0%) | 0.0 | 0.4593 | 0.7848 | 0.2500 | 0.2500 | 0.0960 | **55 / 2 / 15** (`p = 1.148e-14`, PASS, Bonf yes) |
| CURIOSITY_ERR | 15/72 (20.8%) | 0.0 | 0.5171 | 0.8408 | 0.3611 | 0.2361 | **0.5612** | **54 / 2 / 16** (`p = 2.216e-14`, PASS, Bonf yes) |
| RISK_ONLY | 0/72 | 0.0 | 0.0000 | NaN | 0.0000 | 0.0000 | 0.0000 | **56 / 0 / 16** (`p = 1.388e-17`, PASS, Bonf yes) |
| NAIVE_ONLINE | 0/72 | 0.0 | 0.0248 | 0.7350 | 0.0000 | 0.0000 | 0.0634 | **56 / 0 / 16** (`p = 1.388e-17`, PASS, Bonf yes) |
| FIXED_WEIGHT | 0/72 | 0.0 | 0.0987 | 0.4966 | 0.0000 | 0.0000 | 0.0444 | **56 / 0 / 16** (`p = 1.388e-17`, PASS, Bonf yes) |
| ALWAYS_ALL | 0/72 | 0.0 | 0.0680 | 0.7776 | 0.0000 | 0.0000 | 0.0951 | **56 / 0 / 16** (`p = 1.388e-17`, PASS, Bonf yes) |
| ALWAYS_REST | 0/72 | 0.0 | 0.0000 | NaN | 0.0000 | 0.0000 | 0.0000 | **56 / 0 / 16** (`p = 1.388e-17`, PASS, Bonf yes) |
| WAKE_BANDIT | 0/72 | 0.0 | 0.0654 | 0.4807 | 0.0000 | 0.0000 | 0.0000 | **56 / 0 / 16** (`p = 1.388e-17`, PASS, Bonf yes) |
| YOKED | 0/72 | 0.0 | 0.1097 | **0.4928** | 0.0000 | 0.0000 | 0.0464 | **56 / 0 / 16** (`p = 1.388e-17`, PASS, Bonf yes) |

- 全群 `hit_obs agree`（精査あり群）= `1.0000`、`G4 seeds = 56/72`（完走 56 シード中 56 ＝ `100.0%`）。
- 環境緩和過多監査（関門外）：`SPLIT -2.8pt`, `Q_LIN +9.7pt`（差 `+47.2 -> +45.8pt`, ただし `rise>=15pt = false`）, `NO_KLIN +0.0pt`, `CUR -2.8pt` → **`over_relaxation_flag = false`**。

### 3.2 EVAL 外れ事前予測（2/18 全件開示）
- **`P7 (MISS)`**: 対 `CURIOSITY_ERR` 勝ち数が予測下限 `55` に対し **`54` 勝**（1 勝不足；公式 G2.2 は `54/2/16, p = 2.216e-14` で PASS）。
- **`P12 (MISS)`**: 純 Ph4 再訪初回率が予測下限 `0.78` に対し **`0.7778 (56/72)`**（`0.0022` 不足；公式 G3.2 は `>= 0.70` で PASS）。
- 的中 16 件：`P1, P2, P3, P4, P5, P6, P8, P9, P10, P11, P13, P14, P15, P16, P17, P18`。

---

## 4. Phase B 接続条件の充足
- 新 `EVAL 73168401..72` 全 10/10 関門 PASS および `U8` コア同一性（SHA-256 `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22`）を満たしたため、本凍結コアを 1 バイトも改変せず Phase B（`experiments/at5_mac_live/`：Mac マイク・カメラ実時間接続＆Raspberry Pi 共通アダプタ）へ接続する。
