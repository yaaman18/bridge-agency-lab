# UBM-4r3（レベル 1 最終改訂：REAL-L1-FINAL）実験記録（確定・完了）

- **実験 ID**: `UBM-4r3`（承認 `#120`、ブランチ `feat/ubm-route12`、`07548d8` の上）
- **設計正本**: `discussion/notes/D-UBM-4r3-CIRCADIAN-GATE.md`（r1.0, SHA-256 `601c2ab1413f472997477d5a5656dc9d33ed5ffe64af612bf222481e9eb85508`）
- **事前予測**: `experiments/ubm_4r3_circadian_gate/ubm_4r3_predictions.toml`（全実行前に凍結・非変更）
- **第 1 凍結（dev）**: `experiments/freeze-ubm-4r3-dev.txt`（厳密 9 行, `9/9 OK`, SHA-256 `598ff2be4d2795f6b4d814700e3d410dca68262768ed37296293817f375ebf27`）
- **第 2 凍結（eval）**: `experiments/freeze-ubm-4r3-eval.txt`（厳密 10 行, `10/10 OK`, SHA-256 `771ac66c8c4069f648fb2b00c534d63dd5b3b1e33a0df894ace67bbd4a3e317d`）
- **全 UBM 凍結照合**: `89/89 OK`
- **規律**: `r4` 禁止確定、`phenomenal_claim = :not_certified` 固定、通訳読み取り専用・一方向、外部データ（Open-Meteo ERA5 Reanalysis / CC BY 4.0）リポジトリ外キャッシュ隔離。

---

## 1. 事前検証（I 段・独立 I-R・独立単体再検証）

- **3 社 D-round**: Round 1 で `claude-lab`・`codex-lab` とも BLOCK 0・完全合意。
- **I 段実装**: `claude-lab` が `experiments/ubm_4r3_circadian_gate/` に 7 ファイル実装 → `codex-lab` 独立 I-R Round 1 で 4 点指摘（`PRE-R2-MATCH` 先行順・`fetch_weather.py` の `eval2024`/`live` ハードゲート・`gate_w4` での `live_ok=false` 固定・`mode_eval` の最終 W1 表示順）→ `claude-lab` 修正（2 ファイル最小差分）→ `codex-lab` Round 2 で **`P1..P5 ALL ACCEPT`**。
- **独立再検証**:
  - `fetch_weather.py --self-test`: **`SELF_TEST_PASS`**（`fetch_gate_eval_live=OK(neg=7,http_calls=0)`）
  - `run_ubm_4r3.jl --mode unit`: **`ALL_UNIT_PASS`**（86.2s, `out/unit_report.txt`）

---

## 2. `dev2023` 実行結果（`DEV_RECHECK #2`、非確認的）

- **レポート**: `experiments/ubm_4r3_circadian_gate/out/dev_report.txt`
- **データ**: `dev2023`（Open-Meteo ERA5 Reanalysis, UTC 連続 8,832h × 3 都市, 欠測 0, `dev_cache_sha256 = 21b9c5fd...`）
- **最終判定**: **`DEV_L1_ONLY_PASS`**（43.8s）
  - `PRE-R2-MATCH`: **PASS**（r2 コア SHA `30d6ea3d...` 照合済み、`NO_DARK_GATE` vs r2 `CIRCADIAN_ONLY` 差 `0/155,520`、物理 MAE 完全一致 `T=0.77/1.249/1.547`, `Rad=34.24/46.47/45.15`）
  - `GATE-WIRING`: **PASS**（`INTACT` / `FULL_37_GATED` / `FIR_GATED` すべて Rad 以外差 0・非発火時差 0・発火時 0・mcost 差 0）
  - `PRE_DIAG` / `W1` / `W3` / `W4`: **ALL PASS**（保存誤差 0・未来改変差 0・通訳隔離違反 0・ライセンス隔離違反 0）
  - **`W2-L1`（全主関門）**: **PASS**
    - vs `PERSISTENCE`: `[6, 6, 5]/6`（`17/18`）, combined `0.5708`, T `0.7035`, Rad `0.4815`, day `0.5090`
    - vs `DIURNAL_PERSIST`: `[6, 6, 6]/6`（`18/18`）, combined `0.7377`, T `0.7280`, Rad `0.8654`, day `0.8655`
    - vs `MEM_RESET`: `18/18`, combined `0.5752`
    - vs `BEST_LAG1_LINEAR`: `18/18`（Reykjavik `6/6`）, combined `0.6792`
    - vs `YOKED_DATE_ADJ`: `18/18`, combined `0.3774`
  - **公式 `W2-L2`**: **FAIL**（独立報告・格子 `0/9` PASS、`DIURNAL_PERSIST` の無償 `mcost=0` により中心 `8/18, med=-674.0`, net `49,983 vs 61,091`）
  - **`W2-L2-SYM`（公平保持費・参考集計）**: **PASS**（全 12 対照 PASS、格子 **`9/9` PASS**、中心 `INTACT net=+49,983` vs `NO_DARK_GATE +38,734` vs `DIURNAL_PERSIST +11,772` vs `FIR_GATED +2,738` vs `FULL_37_GATED +31,910`）
- **重み確定**: `dev2023` 全 12 窓（最終満期 `2023-12-27T23Z < 2024-01-01T00Z`）で閉形式較正し、`out/dev_eval_weights.json`（SHA-256 `0baf469bdcc62bb3dd5f134b804de137999c4fcb91304f8034ebf9dc8617e304`, `sat_count=0`）および `out/dev_pass.stamp` を生成。

---

## 3. 完全未見 `eval2024` 確認的評価結果（1 回限り・再較正ゼロ）

- **初取得**: 第 2 凍結検証完了後に `fetch_weather.py --split eval2024` で初取得（Open-Meteo ERA5 Reanalysis, CC BY 4.0, 2024 年 8,784h × 3 都市）
  - `miami_beach` raw SHA: `205fc6040b816e6f37c412b53a90bc3f87c5fe42fa85bdd0791d0bd9008631cd`
  - `tokyo` raw SHA: `2efce1d29333038c7cb72285b350c75b3c5ab6633ab3d8ce7954ff418e23923c`
  - `reykjavik` raw SHA: `c8c8c27bcbc17fe4c49ca60eed5b03bca7e7cede43216cc548236aed3412b6a2`
- **レポート**: `experiments/ubm_4r3_circadian_gate/out/eval_report.txt`
- **最終判定**: **`EVAL_L1_ONLY_PASS`**（`W1=PASS, W2-L1=PASS, W2-L2=FAIL [independent], W3=PASS, W4=PASS`）

### 3.1 `W2-L1`（実測未来値 MAE・未見 36 窓）

| 対照群 | 都市別勝数 (Miami/Tokyo/Reykjavik) | 総勝数 | 結合 MAE 比 | T 比 | Rad 全時間比 | Rad 昼間比 | 判定 |
|---|---:|---:|---:|---:|---:|---:|:---:|
| `PERSISTENCE` | 12 / 12 / 11 | **35/36** | 0.6172 | 0.7242 | 0.4948 | 0.5261 | **PASS** |
| `DIURNAL_PERSIST` | 12 / 12 / 12 | **36/36** | **0.7041** | **0.6838** | **0.8199** | **0.8199** | **PASS** |
| `MEM_RESET` | 12 / 12 / 12 | **36/36** | 0.6270 | 0.7469 | 0.4669 | 0.5806 | **PASS** |
| `BEST_LAG1_LINEAR` | 12 / 12 / 12 | **36/36** | 0.7285 | 0.8400 | 0.5449 | 0.6889 | **PASS** |
| `YOKED_DATE_ADJ` | 12 / 12 / 12 | **36/36** | 0.3989 | 0.3336 | 0.6666 | 0.6725 | **PASS** |

- 物理 MAE（36 窓平均、`Δ = 2 / 6 / 24h`）:
  - `INTACT`: `T = 0.751 / 1.281 / 1.759 °C`, `Rad = 33.03 / 43.06 / 45.46 W/m²`, `Rad_day = 61.87 / 80.65 / 85.16 W/m²`
  - `DIURNAL_PERSIST`: `T = 1.850 / 1.850 / 1.846 °C`, `Rad = 49.39 / 49.40 / 49.44 W/m²`, `Rad_day = 92.52 / 92.53 / 92.62 W/m²`
  - `NO_DARK_GATE`: `T = 0.751 / 1.281 / 1.759 °C`, `Rad = 36.09 / 49.26 / 49.31 W/m²`（`INTACT` が **36/36 全勝**, Rad 比 `0.9038`）
  - `BEST_LAGK_DIURNAL_FIR`（17 特徴 48h 概日 FIR）: `INTACT` が **36/36 全勝**（combined `0.9203`, Rad `0.8056`）
  - `BEST_LAGK_DIURNAL_FIR_GATED`（17 特徴 48h 概日 FIR＋暗期ゲート）: `INTACT` が **34/36 勝**（Miami 12/12, Tokyo 12/12, Reykjavik 10/12; combined `0.9667`, Rad `0.9179`）
  - `DIURNAL_MEAN3`: `INTACT` が **36/36 全勝**（combined `0.6900`, T `0.6433`, Rad `0.8698`）
  - `FULL_37_GATED`（37 特徴・保持 73）: 層 1 では `FULL_37_GATED` が僅差優勢（`T 0.743/1.261/1.709`, `Rad 32.77/42.69/45.24`, combined `INTACT/FULL37 = 1.0141`）だが、層 2（保持費込み）では `INTACT` が **36/36 全勝**（net `+53,779` vs `+23,313`）。

### 3.2 ゲート診断（未見 `eval2024`）

- 全体正味 MAE 改善: **`+4.368 W/m²`**（漏れ削減 `Σ = +314,341`、誤閉鎖損失 `Σ = -25,285`）
- Reykjavik 冬（発報 UTC 月 12/1/2 月, `steps = 6,120`）発火率: **`0.782`**
- `INTACT` vs `FIR_GATED` ゲート不一致率: **`0.009`**（Miami `0.0043`, Tokyo `0.0096`, Reykjavik `0.0130`）— ゲート挙動が 99.1% 同じでも、53 要素 IIR コーム記憶そのものの表現効率により層 1（34/36）・層 2（36/36, net `+53,779 vs -29,038`）とも `INTACT` が圧倒。

### 3.3 層 2 生存・エネルギー変換（独立報告）

- **公式 `W2-L2`**: **FAIL**（3×3 格子 `3/9` PASS［`r_num = 115` の 3 セルのみ PASS］、`r_num = 85/100` の 6 セルで無償記憶 `DIURNAL_PERSIST`［`mcost = 0`, net `+64,723`］に対し median `ΔU <= 0`［中心 (100,100) `15/36, med = -111.0`］）。他 4 主対照（`PERSISTENCE 28/36`, `MEM_RESET 28/36`, `BEST_LAG1 26/36`, `YOKED_DATE_ADJ 36/36`）には中心で全勝。
- **`W2-L2-SYM`（公平保持費・参考集計、公式を上書きしない）**: **PASS**（全 12 対照すべて PASS、3×3 格子 **`9/9` PASS**；中心 36 窓合計 net: `INTACT +53,779`, `NO_DARK_GATE +38,924`, `FULL_37_GATED +23,313`, `BEST_LAG1 +3,734`, `PERSISTENCE -16,670`, `DIURNAL_PERSIST -18,629 [35/36勝]`, `MEM_RESET -28,926`, `FIR_GATED -29,038 [36/36勝]`, `FIR -44,082`, `YOKED_DATE_ADJ -83,583`, `DIURNAL_MEAN3 -83,638`）。

---

## 4. 事前凍結予測との照合（外れ・保守的乖離を含む）

| 項目 | 区分 | 事前予測 | 実測 | 評価 |
|---|---|---:|---:|---|
| `rad_ratio_vs_diurnal_persist` | dev | 0.89 | 0.8654 | 予測よりやや良好（的中） |
| `rad_daytime_ratio_vs_diurnal_persist` | dev | 0.88 | 0.8655 | 的中 |
| `combined_ratio_vs_diurnal_persist` | dev | 0.74 | 0.7377 | 極めて高精度に的中 |
| `reykjavik_wins_vs_persistence / diurnal / lag1` | dev | 5 / 6 / 6 | 5 / 6 / 6 | 完全的中 |
| `reykjavik_winter_gate_fire_rate` | dev | 0.65 | **0.8611** | **過小予測（外れ）**：dev 検証窓 7–12 の冬は 12 月単独で暗期比率が極めて高かった（通年冬 3 ヶ月の eval では `0.782`） |
| `gate_net_mae_gain_wm2` | dev | 6.5 | 6.6388 | 的中 |
| `combined_ratio_vs_fir_gated` | dev | 0.96 | 0.9614 | 的中 |
| `eval_wins_vs_persistence` | eval | 32 | **35** | 予測を上回る好成績 |
| `eval_wins_vs_diurnal_persist` | eval | 34 | **36** | 全勝（予測を上回る） |
| `eval_wins_vs_best_lag1` | eval | 35 | **36** | 全勝（予測を上回る） |
| `eval_combined_ratio_vs_diurnal_persist` | eval | 0.76 | **0.7041** | 予測より 0.056 良好 |
| `eval_rad_ratio_vs_diurnal_persist` | eval | 0.91 | **0.8199** | 予測より 0.090 良好 |
| `eval_l2_sym_grid_cells_ok` | eval | 9 | 9 | 完全的中 |
| `weight_saturation_count` | dev/eval | 0 | 0 | 完全的中 |
