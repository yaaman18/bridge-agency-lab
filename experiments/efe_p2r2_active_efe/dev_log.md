# Stage P2r2 (`efe_p2r2_active_efe`) 開発・検証ログ

- **日付**: 2026-12-14
- **仕様書**: `discussion/specs/S-EFE-P2-DISCRETE-EFE.md`（r1.2, SHA-256 `aee1d985f2e34b1713b6e424a1f419fe0cd21a649d9f4b002c3637bbd09dd445`）
- **体制**: 承認 `#121`（O110 案 A）および `#124`（P2r2 改訂承認）— 実装: Codex Astra 6.3 (`gpt-6.3-astra`), 独立 I-R レビュー: `claude-lab` (Opus 5.5・読取専用)
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 凍結マニフェスト（`experiments/freeze-efe-p2r2.txt`, 4/4 OK）

| ファイル | SHA-256 |
|---|---|
| `discussion/specs/S-EFE-P2-DISCRETE-EFE.md` | `aee1d985f2e34b1713b6e424a1f419fe0cd21a649d9f4b002c3637bbd09dd445` |
| `experiments/efe_p2r2_active_efe/efe_p2_core.jl` | `7a2ddee0f500ea5a5300277fb118674e8820b0a9ea8a418e9e9bb8aa966678ba` |
| `experiments/efe_p2r2_active_efe/run_efe_p2.jl` | `540b481f7da0e4b3ae8b87e439fece6e367331dd9c8ca067bbf302b707381cde` |
| `experiments/efe_p2r2_active_efe/efe_p2_predictions.toml` | `232bbd86fee42176973e74a0e570edc20fcca9d231aec785f65b6e79f60c00bc` |

## 2. r1 からの変更点（誠実開示・`claude-lab` I-R 指摘反映）

P2 r1（`efe_p2_active_efe`, `dev` `EFE_INTACT 17/32`, `VERDICT: EFE_P2_FAIL` 閉鎖）の失敗原因は、① 1 サイクル目の初手 $m \in \{+1, -1\}$ が 50% 未知のため誤側突入時の物理慣性反転（半径 1.5 内約 9 歩）中に膜ダメージ `-60/歩` で即死（初手生還した 17/17 は全例 10 サイクル完走）、② 忘却閾値と $m$ 確信閾値（`0.98` vs 上限 `0.979`）の不整合、③ `CURIOSITY_ERR` の誤差重み不足、の 3 点であった。

P2r2 では `claude-lab` 独立 I-R の指摘どおり、**以下の 5 定数調整と保守見積り・閾値整合の合算効果** として明示開示する（同一物理設定下で全対照群も公平に同一条件で評価する）：
1. `hazard_membrane_dmg`: `60 → 5`（1 回誤側突入・反転で約 `-45` の致命的だが 1 回だけ反転学習可能な余地；2〜3 回誤答で膜破断死）
2. `e_body_init` / `e_body_max`: `1200 → 1500`
3. `r_pulse`: `1600 → 2000`
4. `e_forget_thresh`: `350 → 200`（通常代謝域で $m$ が不本意に忘却されない水準）
5. `m_conf_thresh`: `0.98 → 0.75`（`0.94/(0.94+0.02)=0.979` で到達可能かつ過学習しない確信判定）
6. `survival` 近似の `escape` 近道削除、`CURIOSITY_ERR` の予測誤差重み `4.0*err`＋0.7/0.3 平滑化。

## 3. 単体試験結果（`U1〜U5 ALL_UNIT_PASS`）

- `U1`: `conservation_error=0`, `LLVM_flags=0`, `external_reward=0`, `lookahead_step=0`
- `U2`: `calib_info_match=1.0`, `calib_noise_match=0.53125 (<0.70)`, `calib_center_max=0.095069 (<1.0)`
- `U3`: `I_N = I_S = 0.4368167102182514`, `I_noise = 0.0`（厳密 0）
- `U4`: 空間ブランケット `PASS`, 3 シード別プロセス SHA-256 完全一致
- `U5`: 4 ファイル凍結・eval 拒否・事前予測照合 `PASS`

## 4. `--mode dev` 結果（`73121301..73121332`, 32 シード）

- **判定**: `E1=true E2=true E3=true E4=true E5=true grid=9/9` → **`VERDICT: EFE_P2_PASS`**
- 基準設定（$\epsilon=0.01, H_{\text{plan}}=2$）:

| 群 | 完走 (/32) | mean_correct (/10) | noisy_stay | info_visit | lr_acc | uncertain_rate |
|---|---:|---:|---:|---:|---:|---:|
| **`EFE_INTACT`** | **29** | **8.781** | **0.00297** | **1.000** | **93.7%** | **0.117** |
| `RISK_ONLY` | 0 | 1.344 | 0.00000 | 0.000 | 40.2% | 1.000 |
| `MEM_RESET` | 1 | 1.625 | 0.19525 | 1.000 | 45.2% | 1.000 |
| `YOKED` | 0 | 1.219 | 0.27003 | 0.385 | 57.4% | 1.000 |
| `PASSIVE` | 0 | 1.344 | 0.00000 | 0.000 | 40.2% | 1.000 |
| `CURIOSITY_ERR` | 4 | 4.219 | **0.28699** | 0.588 | 69.6% | 0.100 |
| `DARK_ROOM_IDLE` | 0 | 0.000 | NaN | NaN | NaN | 1.000 |

- 3×3 感度格子（$\epsilon \in \{0.001, 0.01, 0.05\} \times H_{\text{plan}} \in \{1, 2, 3\}$）: **9/9 PASS**（`EFE_INTACT` 29〜30/32 vs `RISK_ONLY` 0/32）。
- 事前予測照合（`dev`）: `pred_intact_complete_dev` 予測 `30` vs 実測 `29`（`-1`）、`pred_curiosity_err_complete_dev` 予測 `0` vs 実測 `4`（`+4`）、`pred_mem_reset_complete_dev` 予測 `0` vs 実測 `1`（`+1`）、`pred_risk_only / passive / yoked / dark_room` `0 == 0`、`pred_e5_grid_pass_dev` `9 == 9`。

## 5. `--mode eval` 確認的評価結果（完全未見 `73121201..73121232`, 32 シード・1 回限り）

- **判定**: `E1=true E2=true E3=true E4=true E5=true grid=9/9` → **`VERDICT: EFE_P2_PASS`**
- 基準設定（$\epsilon=0.01, H_{\text{plan}}=2$）:

| 群 | 完走 (/32) | mean_correct (/10) | noisy_stay | info_visit | lr_acc | uncertain_rate |
|---|---:|---:|---:|---:|---:|---:|
| **`EFE_INTACT`** | **32** | **9.500** | **0.00179** | **1.000** | **95.0%** | **0.100** |
| `RISK_ONLY` | 0 | 1.906 | 0.00000 | 0.000 | 48.8% | 1.000 |
| `MEM_RESET` | 0 | 2.406 | 0.17987 | 1.000 | 54.6% | 1.000 |
| `YOKED` | 0 | 0.594 | 0.19677 | 0.600 | 33.3% | 1.000 |
| `PASSIVE` | 0 | 1.906 | 0.00000 | 0.000 | 48.8% | 1.000 |
| `CURIOSITY_ERR` | 7 | 4.719 | **0.28882** | 0.539 | 72.2% | 0.129 |
| `DARK_ROOM_IDLE` | 0 | 0.000 | NaN | NaN | NaN | 1.000 |

- 3×3 感度格子: **9/9 全勝**（全 9 マスで `EFE_INTACT 32/32, mean_correct=9.50` vs `RISK_ONLY 0/32, mean_correct=1.91`）。
- 事前予測照合（`eval`、外れもそのまま開示）:
  - `pred_intact_complete_eval`: 予測 `30` vs 実測 **`32`**（差 `+2`, 上振れ）
  - `pred_risk_only_complete_eval`: 予測 `0` vs 実測 **`0`**（一致）
  - `pred_e5_grid_pass_eval`: 予測 `9` vs 実測 **`9`**（一致）

## 6. 結論と限界

- **確認した事実**: 外的タスク報酬 0・内受容物理存続リスク＋厳密離散相互情報量 $I_{\text{epi}}$・有償 AUE 記憶を組み合わせた `EFE_INTACT` が、完全未見 `eval` 32 シードすべてで 10 サイクル完走（`32/32`, `lr_acc=95.0%`, `noisy_stay=0.00179`）し、同一物理設定下の `RISK_ONLY` / `MEM_RESET` / `YOKED` / `PASSIVE` / `DARK_ROOM_IDLE` はいずれも **`0/32`** で全滅、`CURIOSITY_ERR` は Noisy TV 領域へ固着（`noisy_stay=0.289 > 0.25`）した。3×3 感度格子も `9/9` で頑健であった。
- **誠実な限界**: ① `m` は 2 値離散潜在変数であり、連続・非線形な物理力学や複数ステップ遅延の予測まではまだ扱っていない（Stage P3 の課題）。② r1→r2 の 5 定数調整（1 回反転学習の余地確保）と内部見積り保守化・閾値整合の合算効果であり、同一物理下で対照 4 群が `0/32` であることとセットで解釈する。③ `phenomenal_claim = :not_certified` 固定。
