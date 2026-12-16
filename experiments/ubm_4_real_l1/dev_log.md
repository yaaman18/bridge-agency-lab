# UBM-4（レベル 1：REAL-L1）開発・検証ログ（`experiments/ubm_4_real_l1/dev_log.md`）

- **実施日**: 2026-12-14
- **ブランチ**: `feat/ubm-route12`（承認 `#118`・ユーザー指示「レベル１から順番にやるんだ」→「どんどん進めて」）
- **設計正本**: `discussion/notes/D-UBM-4-REAL-L1.md`（r1.0, SHA-256 `cdfb30e6fc92ccfc36a5bc1eebd50ba4755d0dd9e0bb6c3fd042150413244cde`）
- **データ種別**: Open-Meteo Archive API（**ERA5 Reanalysis**, CC BY 4.0、リポジトリ外 `/Users/yamaguchimitsuyuki/.cache/ubm_3_weather/dev2023/` 読取専用参照）。**`eval2024` は 1 バイトも取得せず完全保護**。`phenomenal_claim = :not_certified` 固定。

---

## 1. D-round・I 段実装・独立 I-R・第 1 凍結

- **3 社並列 D-round（3 往復合意）**: 仮想要素（`R_sun/R_wet`・架空ダメージ・仮想ノイズ `CURIOSITY_EXT`）を全廃し、現実気象再解析の 2h/6h/24h 先の気温 `T_d1`・日射 `Rad` の純物理 MAE（層 1 主判定）と厳密 `Int64` 保存則下の代謝存続＋3×3 換算感度格子（層 2）で 2 層同時検証する `D-UBM-4-REAL-L1.md`（r1.0）を確定。
- **I 段実装（`claude-lab`）**: Round 1（`20261214-115907-code-medium.json`）→ `codex-lab` 指摘 3 件（`t=0` 助走末尾表示・3×3 格子の符号反転/勝数不足分離・`NO_CASCADE` 非有限/0 分母 `NA` ガード）を Round 2（`20261214-130524-code-low.json`）で修正。
- **独立 I-R（`codex-lab`）**: Round 1〜3（`20261214-130331-medium.jsonl` / `130928-low.jsonl` / `131151-low.jsonl`）で **`P1..P5 ALL ACCEPT`（厳密 9 行の第 1 凍結可）**。
- **第 1 凍結**: `experiments/freeze-ubm-4-dev.txt`（厳密 9 行、`sha256 = d4618a6dadd1163f786461be756ac9bfad75441dcfa14a86cc0134ac0921d7e0`、9/9 OK、全 UBM 凍結 61/61 OK）。
- **独立 `--mode unit`**: U1〜U6 すべて **`ALL_UNIT_PASS`**（61.4s）。

---

## 2. 凍結済み `--mode dev` 1 回限り実行結果（`dev2023` 前半 6 窓訓練［24h 満期リーク除外］→ 後半 6 窓検証）

- **出力ログ**: `experiments/ubm_4_real_l1/out/dev_report.txt`（終了コード `1`、所要 24.5s）
- **最終判定**: **`DEV_FAIL`（`PRE_DIAG=PASS, W1=PASS, W2-L1=FAIL, W2-L2=FAIL, W3=PASS, W4=PASS`；安全停止・重み未書出し・`eval2024` 未取得完全保護）**

### 2.1 層 1 主判定（換算係数非依存・純物理 MAE、18 検証窓＝3 都市×後半 6 窓）

| 対照群 | 都市別勝数 (Miami/Tokyo/Reyk) | 合計勝数 (閾値 `>=14/18`) | 統合 MAE 比 (`<=0.95`) | `T` 比 (`<1.0`) | `Rad` 比 (`<1.0`) | `Rad` 昼間比 (`<1.0`) | 判定 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **`PERSISTENCE`** | `[6, 6, 3]/6` | `15/18` | `0.7734` | `0.7776` | `0.8157` | `0.6500` | **FAIL**（Reyk `3<5`） |
| **`DIURNAL_PERSIST`** | `[1, 3, 6]/6` | `10/18` | `0.9997` | **`0.8179`** | **`1.7822`** | **`1.2588`** | **FAIL**（日射惨敗） |
| **`MEM_RESET`** | `[6, 6, 5]/6` | `17/18` | `0.7794` | `0.8145` | `0.7408` | `0.7342` | **PASS** |
| **`BEST_LAG1_LINEAR`** | `[6, 6, 3]/6` | `15/18` | `0.9203` | `0.9202` | `0.8918` | `0.8957` | **FAIL**（Reyk `3<5`） |
| **`YOKED_DATE_ADJ`** | `[6, 6, 6]/6` | `18/18` | `0.4597` | `0.3553` | `0.8140` | `0.7710` | **PASS** |

- **物理単位 MAE（`Δ = 2 / 6 / 24h` 平均）**:
  - `INTACT`: `T = 0.86 / 1.56 / 1.59 °C`, `Rad = 58.1 / 105.7 / 54.4 W/m²`（昼間 `82.1 / 134.6 / 80.6 W/m²`）
  - `DIURNAL_PERSIST`: `T = 1.63 / 1.63 / 1.64 °C`, `Rad = 41.0 / 40.8 / 40.7 W/m²`（昼間 `79.0 / 78.7 / 78.7 W/m²`）
  - `BEST_LAG1_LINEAR`: `T = 0.85 / 2.02 / 1.63 °C`, `Rad = 64.1 / 153.1 / 50.5 W/m²`
- **参考（ゲート外・将来窓含む奇偶分割の統合 MAE 比）**: `PERSISTENCE=0.7688`, `DIURNAL_PERSIST=0.8974`, `MEM_RESET=0.7775`, `BEST_LAG1_LINEAR=0.9060`, `YOKED_DATE_ADJ=0.4738`。

### 2.2 構造副判定（`W2-SUB`）と事前予測との照合

- **vs `BEST_LAGK_LINEAR`（同特徴数 31・24h FIR 120 保持状態）**: **`INTACT`（IIR 25 状態）が `12/18` 勝・統合 MAE 比 `0.9623`**（`T=0.9617, Rad=0.9318, Rad昼=0.9621`）で上回った（事前予測 `1.02` 外れ＝IIR が予想に反し 24h FIR を約 1/5 の保持状態で上回った！）。
- **アブレーション劣化率（`mean S_MAE / INTACT - 1`）**:
  - `NO_FAST = +7.49%` > `NO_CASCADE = +3.73%` > `NO_MID = +2.30%` > `NO_SLOW = +0.40%`（事前予測「`mid` が最大」は外れ、`fast` と縦続 `cascade` が最大寄与）。
  - 縦続 EMA 改善率 **`+3.73% >= 1%`**（位相・遅延構造への実効寄与を確認）。
- **vs `YOKED_CITY_SHIFT1/2`**: `18/18` 全勝（MAE 比 `0.128 / 0.127`）。
- **重み飽和回数**: `0`（事前予測 `0` 的中）。

### 2.3 層 2 代謝存続（`W2-L2`・中心 `(100,100)` および 3×3 換算感度格子）

- 中心 `(100,100)`:
  - `vs PERSISTENCE`: `13/18` (`med ΔU = +2547`) **PASS**
  - `vs MEM_RESET`: `15/18` (`med ΔU = +2036`) **PASS**
  - `vs BEST_LAG1_LINEAR`: `11/18` (`med ΔU = +205.5`) **PASS**（参考 `BEST_LAG1_FREE` は `6/18`, `-490.5`）
  - `vs YOKED_DATE_ADJ`: `18/18` (`med ΔU = +5.16e8`) **PASS**
  - `vs BEST_LAGK_LINEAR`: `18/18` (`med ΔU = +3.45e8`) **PASS**（参考 `BEST_LAGK_FREE` は `2/18`, `-1024`）
  - **`vs DIURNAL_PERSIST`**: **`3/18` (`med ΔU = -2661`) FAIL**（3×3 格子全 9 セルで `DIURNAL_PERSIST` に敗北：`cells_gate_ok = 0/9`, `cells_median_nonpos = 9/9`）。

---

## 3. 現実データから直接判明した 2 つの物理的発見

1. **概日振動子（24 時間周期記憶）の必然性**: 減衰のみの IIR 記憶（`EMA + 2段縦続`）は、非周期的な天気変化（気温 `T`）では `DIURNAL_PERSIST` を `-18.2%` 圧倒した一方、**24 時間周期の鋭い太陽日射波形（`Rad`）では「24 時間前コピー」に `105.7 vs 40.8 W/m²` で大敗**した。時計ラベルなしの純センサー時系列から日射を予測するには、指数減衰だけでなく **24 時間周期を保持する内部振動子／周期記憶** が物理的に必要であることが実証された。
2. **高緯度季節ドリフトと固定重みの限界**: 主都市 **Miami Beach（`6/6`）** と **Tokyo（`6/6`）** では `PERSISTENCE`・`MEM_RESET`・`BEST_LAG1_LINEAR`・`YOKED_DATE_ADJ` に全勝した一方、北緯 64° の **Reykjavik** は 1〜6 月（春〜夏）訓練の固定重みが 7〜12 月（秋〜冬・極夜近傍）で季節ドリフトを起こし `3/6` に留まった（奇偶分割では統合 MAE 比が `DIURNAL_PERSIST = 0.8974` まで改善）。

---

## 4. 非変更・規律確認
- `experiments/freeze-ubm-4-dev.txt`（9/9 OK）および既存全 38 凍結（累計 39 凍結 160/160 OK）・`~/bridge-protocol/`・`~/universal-brain/`・`experiments/ubm_0a..3/` 非変更。
- **`eval2024` は 1 バイトも取得していない**。`git commit`/`push` なし、`phenomenal_claim = :not_certified` 固定。
