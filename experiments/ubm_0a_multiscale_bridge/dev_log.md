# UBM-0a 実行記録（dev / eval）

- **実施日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`
- **承認番号**: `#111`
- **凍結マニフェスト**: `experiments/freeze-ubm-0a.txt`（4/4 OK、累計 30 凍結 103/103 OK）
  - `discussion/notes/D-UBM-0a-MULTISCALE-BRIDGE.md`: `1267aa9e81a333aaa01f94893bae081d51fd119e85f586267f531ca9b1f02364`
  - `experiments/ubm_0a_multiscale_bridge/ubm_0a_predictions.toml`: `012f21d110b30eb8dfbfd6517a0cd09a1e75ced9d58a010776424946d1461bea`
  - `experiments/ubm_0a_multiscale_bridge/ubm_0a_core.jl`: `fa99e56c50da7a7c6600a8a39d89b5fc3db85d63a6f6fb1ef028182ae1f256e4`
  - `experiments/ubm_0a_multiscale_bridge/run_ubm_0a.jl`: `f3e6988e0a79a317a55ba31551044fc4bc1d63513bfcb87b426247a2fd27e7aa`
- **独立レビュー**: `codex-lab` 凍結前 I-R 2 往復（Round 2 `.codex-turns/20261212-172100-low.jsonl` `P1..P4 ALL ACC` 凍結可）。
- **出力ログ sha256**:
  - `experiments/ubm_0a_multiscale_bridge/out/dev.out`: `a0a3801bb691b10da3f084104773062877ca40fece0cc9bcce744c6dee89a6c2`
  - `experiments/ubm_0a_multiscale_bridge/out/eval.out`: `96528c9fa5cee8fb47b0803cfcf0b871e2a69682cb6445bbdcf140ccba738416`
- **代表ブリッジ出力**: `experiments/ubm_0a_multiscale_bridge/out/sample_bridge/`（`frames.jsonl`, `eval_truth.jsonl`, `provenance.json`, `emissions.jsonl`、シード `882612001`、ラウンドトリップ一致 `true`）。

---

## 1. 手続き上の開示（誠実記録）
- 実行コマンドで `julia ... --mode dev | tee ... && julia ... --mode eval | tee ...` とパイプしたため、`pipefail` 未設定により `--mode dev` の `exit(1)` が `tee` の `exit(0)` で隠蔽され、`dev` が `G2a FAIL` であったにもかかわらず続けて `--mode eval` が実行された。
- 凍結ファイルおよび予測 TOML は実行前に確定済みであり、事後改変は一切ない（`FREEZE_GUARD_OK`）。消費済みシード帯（dev `882612001..882612032`, eval `882612101..882612132`）は再利用禁止とする。

---

## 2. 結果サマリ

### 2.1 dev（32 シード `882612001..882612032`）：`VERDICT: UBM_0A_FAIL [failed: G2a]`
- **G1 PASS**：`collisions = 0`, `cons_err_max = 0`, `neg_pool_events = 0`, `causal_all = true`。
- **G2a FAIL（`vs REFLEX` のみ 26/32）**：
  - `MULTISCALE`：`mean alive = 2304.0/2304`, `final E_body median = 407.0`, 尺度別正答率 `[100.0%, 100.0%, 100.0%]`。
  - `vs REFLEX`：**`26/32 勝`（同着 6, 中央値差 `+1445.0`, `REFLEX mean alive = 1113.6`）→ FAIL（閾値 `>= 28/32`）**。
  - `vs MEM_RESET`：`31/32 勝`（同着 1, `+1637.0`）PASS。
  - `vs BEST_SINGLE_FIXED_K (k=1)`：`31/32 勝`（同着 1, `+1173.5`）PASS。
  - `vs BEST_SINGLE_PER_SEED_MAX`：`31/32 勝`（同着 1, `+1173.5`）PASS。
- **G2b PASS**：無死 `queries_seen == (32,32,32)` 全シード成立、正答率低下 `-fast: 49.4pt`, `-mid: 48.7pt`, `-slow: 51.4pt`。
- **G3 PASS**：`vs YOKED_IND` `32/32`（`+2129.0`）、`vs SHUFFLE_CUE_SHIFT1` `32/32`（`+2129.0`, 一致率 `[0.520, 0.490, 0.475]`）。
- **G4 PASS**：`MULTISCALE_NOISY` 連続プローブ `0`・低下 `0`、`CURIOSITY_EXT` 全 32 崩壊（`max alive = 87`, `min drop = 2217`）。
- **G5 PASS**：`unperturbed_max_diff = 0`, `pre_harvest_balance_max_diff = 0`, `target_non_tied_flip_rate(min) = 1.0`, `other_scale_immediate_diff(sum) = 0`。

### 2.2 eval（32 シード `882612101..882612132`）：`VERDICT: UBM_0A_PASS`
- **G1 PASS**：`collisions = 0`, `cons_err_max = 0`, `neg_pool_events = 0`, `causal_all = true`。
- **G2a PASS**：
  - `MULTISCALE`：`mean alive = 2304.0/2304`, `final E_body median = 406.0`, 尺度別正答率 `[100.0%, 100.0%, 100.0%]`。
  - `vs REFLEX`：**`30/32 勝`**（同着 2, 中央値差 `+1445.0`, `REFLEX mean alive = 994.8`）PASS。
  - `vs MEM_RESET`：**`32/32 全勝`**（`+1699.0`, `mean = 687.6`）PASS。
  - `vs BEST_SINGLE_FIXED_K (k=1)`：**`32/32 全勝`**（`+1460.5`, `mean = 892.2`）PASS。
  - `vs BEST_SINGLE_PER_SEED_MAX`：**`32/32 全勝`**（`+1460.5`）PASS。
  - 参考単一尺度平均生存：`k=2: 275.4`, `k=3: 199.0`, `k=4: 118.0`, `k=5: 101.0`, `k=6: 89.5`。
- **G2b PASS**：無死 `queries_seen == (32,32,32)` 全シード成立、正答率低下 `-fast: 52.2pt`, `-mid: 49.6pt`, `-slow: 54.5pt`。
- **G3 PASS**：`vs YOKED_IND` **`32/32 全勝`**（`+2076.0`, `mean = 222.8`）、`vs SHUFFLE_CUE_SHIFT1` **`32/32 全勝`**（`+2103.0`, `mean = 209.7`, 一致率 `[0.471, 0.477, 0.498]`）。
- **G4 PASS**：`MULTISCALE_NOISY` 連続プローブ `0`・低下 `0`（`2304.0`）、`CURIOSITY_EXT` 全 32 崩壊（`max alive = 100 <= 400`, `min drop = 2204 >= 1500`）。
- **G5 PASS**：`unperturbed_max_diff = 0`, `pre_harvest_balance_max_diff = 0`, `target_non_tied_flip_rate(min) = 1.0`, `other_scale_immediate_diff(sum) = 0`。

---

## 3. 考察（推論）
- `dev` で `REFLEX` が 6/32 シード（`eval` でも 2/32 シード）で `2304` 歩完走して同着となった主因は、`REFLEX` は `sum(h) = 0` のため記憶維持費が毎歩 `0` となり、`C_BASE = 2` のみの低コストゆえに、固定行動 `ACT_FORAGE_0` でも正解 `y_true == 0` が偶然過半に偏ったシードで黒字維持できた点にある（`MEM_RESET` は `31/32`・`32/32`、`SINGLE_K1` は `31/32`・`32/32`、`YOKED`/`SHUFFLE` は `32/32`・`32/32` で圧勝）。
- これは有償記憶下における省エネ無記憶解（サボり解）の引力をそのまま映し出しており、次段階 `UBM-0b`（実 UBM エンコーダ接続）および `UBM-1`（2 階メタ可塑性）でも維持費対収穫の非対称設計に活かす。
- 主張範囲の厳守：`UBM-0a` は固定更新則の基盤・契約・保存則・配線検証であり、学習・適応の証明とは主張しない（`phenomenal_claim = :not_certified` 固定）。
