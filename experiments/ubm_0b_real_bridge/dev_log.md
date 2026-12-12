# UBM-0b 実行記録（dev 1 回限り検証・eval 未開封安全停止）

- **実施日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`
- **承認**: `#111` ＋ 案 A（基準無緩和、`dev` 不通過時は未見 `eval` 未開封停止）
- **凍結マニフェスト**: `experiments/freeze-ubm-0b.txt`（厳密 6 行 6/6 OK、累計 31 凍結 109/109 OK）
  - `discussion/notes/D-UBM-0b-REAL-EEG-BRIDGE.md`: `a31d3c93356deb70439f79e871b2218cddd2608063ccd9cd2aab53c93b61067b`
  - `experiments/ubm_0b_real_bridge/ubm_0b_predictions.toml`: `c63d583249fc8b6fcca413296ae40a3e36b03f051ef8e2b62c508218eb96fe7f`
  - `experiments/ubm_0b_real_bridge/ubm_compat_shim.py`: `9bcd652ebdd2f68b8d552bd9b8896a3896cae61c9d42644f999a86e63fd04901`
  - `experiments/ubm_0b_real_bridge/ubm_0b_extract.py`: `1016fa37024e0c6e95c105c63c6e647b812eff2ad7533ef84577f1325af11115`
  - `experiments/ubm_0b_real_bridge/run_ubm_0b.jl`: `dec21ff7e81f135d3682f45ff6e6d9592941acaa0548c8d222ac346e93f22c27`
  - `experiments/ubm_0a_multiscale_bridge/ubm_0a_core.jl`: `fa99e56c50da7a7c6600a8a39d89b5fc3db85d63a6f6fb1ef028182ae1f256e4`（無変更継承）
- **独立レビュー**: `codex-lab` 凍結前独立 I-R 4 往復（Round 4 `.codex-turns/20261212-191225-low.jsonl` `P1..P4 ALL ACC` 凍結可）。
- **出力ログ sha256**:
  - `experiments/ubm_0b_real_bridge/out/dev.out`: `e37ab9aa44317d8136ce1db560437fc9c13566a447fd05d91d718523eec1efc0`
- **リポジトリ外 CC BY-NC 派生物出力先**: `/Users/yamaguchimitsuyuki/universal-brain/.venv312/ubm_0b_artifacts/dev_20261212T191327`（`table_sha256 = 0c7390c2be3caac9e4ad1dc569fcca46d2430fb694f6a9395ef55ee747e578b5`、`sample_bridge` シード `882612001`→`882612201` ラウンドトリップ `true`；リポジトリ内 CC BY-NC 派生物 0 件）。

---

## 1. 封印・シード消費の記録
- **消費済みシード（再利用禁止）**: `dev` 帯 `882612201..882612232`（32 本、`calib` 18 窓のみ使用）。
- **完全未開封保護**: 未見 `eval` 後半区間（`S001R01/R02` `24.0..60.0 s` 30 窓）・未見被験者 `S002`（`S002R01/R02`）・`eval` シード帯 `882612301..882612332` は設計書 107 行どおり **`dev` FAIL により 1 サンプルも開封せず安全停止**した（`set -o pipefail` 使用、`exit 1`）。

---

## 2. 結果サマリ（`dev` 32 シード：`VERDICT: UBM_0B_FAIL [failed: B2, B4]`）
- **`B1` PASS（全 12 サブチェック true）**：
  - `weights_sha256=true`, `load_strict=true`（missing 0 / unexpected 0 / 78/78 キー一致）, `cache_bypass_3=true`, `raw_edf_prefix_exact=true`, `causal_pass_reaches_crossing=true`, `e2e_causal=true`, `leaky_negative_control=true`（`leaky_max_abs_diff = 0.65059`）, `conservation_neg_pools=true`（誤差厳密 `0`）, `collisions=true`（`0`）, `license_rows=true`（全行 `cc_by_nc_4_0` ＆ `not_certified`）, `token_causal_prefix=true`。
- **`CHANNEL` PASS**：`acc_dev_calib_18 = 17/18 (0.944)`（同一区間楽観値・配線確認用）、`cue label match = 0.944`。
- **`B2` FAIL（`B2a` 未達、`B2b` PASS）**：
  - `MULTISCALE mean alive = 1506.5`（`REFLEX 1084.1`, `MEM_RESET 817.4`, `SINGLE_K1 829.1`, `SINGLE_K2 264.8`, `SINGLE_K3 191.6`, `SINGLE_K4 127.3`, `SINGLE_K5 103.9`, `SINGLE_K6 90.8`）
  - `vs REFLEX`: `wins=22/32, ties=0, losses=10, median=+597.0`（`< 28` FAIL）
  - `vs MEM_RESET`: `wins=25/32, ties=0, losses=7, median=+775.5`（`< 28` FAIL）
  - `vs BEST_SINGLE_FIXED_K(k=1)`: `wins=27/32, ties=0, losses=5, median=+579.5`（`< 28` FAIL）
  - `vs BEST_SINGLE_PER_SEED_MAX`: `wins=27/32, ties=0, losses=5, median=+579.5`（`< 28` FAIL）
  - `B2b` 無死アブレーション（全シード `queries_seen == (32,32,32)`）：`-fast: 94.1% -> 47.9% (-46.3pt)`, `-mid: 93.7% -> 49.9% (-43.8pt)`, `-slow: 95.4% -> 48.8% (-46.6pt)` 全 PASS。
- **`B3` PASS（時間構造の因果性）**：
  - `vs YOKED_IND`: **`wins=32/32, ties=0, losses=0, median=+1320.0`**（`mean 1506.5 vs 183.9`）
  - `vs SHUFFLE_CUE_SHIFT1`: **`wins=32/32, ties=0, losses=0, median=+1319.0`**（`mean 1506.5 vs 204.6`, 一致率 `[0.512, 0.482, 0.527]`）
- **`B4` FAIL（`CURIOSITY_EXT` 全 32 崩壊だが `min drop` 未達）**：
  - 本群 `MULTISCALE_NOISY`: 連続プローブ `0`、ノイズなし群からの低下 `0`（`mean 1506.5`）。
  - 陽性対照 `CURIOSITY_EXT`: 全 32 シード崩壊（`mean 72.1`, `max alive = 100 <= 400`）だが、本群早期餓死シードにより `min drop = 249 < 1500` で FAIL。
- **`B5` PASS（`E_mem'` 反実仮想プローブ）**：
  - `unperturbed_max_diff = 0`, `pre_harvest_balance_max_diff = 0`, `n_non_tied(min) = 13`, `target_non_tied_flip_rate(min) = 1.0`, `other_scale_immediate_diff(sum) = 0`。
- **記述診断 `SYNTH_FLIP_p (p = 0.0556)`**：
  - `mean alive = 1697.4`、`MULTISCALE - SYNTH`: `wins=14, ties=1, losses=17, median Δ = -116.5`（実脳波チャネルの誤り率 `p = 5.56%` による生存低下が、同一誤り率の合成チャネルと一致することを確認）。

---

## 3. 結論と次への申し送り
- **実証できたこと**：Intel Mac 上で公式 `universal-brain-xtiny`（無変更・CC BY-NC リポジトリ外隔離）と公開人間 64ch EEG を窓終了時因果前処理で繋ぎ、凍結済み `UBM0aCore` へ JSONL 経由で駆動するエンドツーエンド経路（`B1` 全 12 項目・`B2b` アブレーション・`B3` 32/32 時間構造因果・`B5` `E_mem'` 1.0 反転）が完全に稼働することを実証した。
- **明確になった課題（外れた予測の教訓）**：`UBM-0a` の無ノイズ前提収支（3/3 正解 `+30`, 1 問外すと `-60`）では、実脳波の自然な誤り率 `p ≈ 5.6%` でも本群が稀に早期餓死し、`B2a`（22〜27/32）と `B4`（`min drop 249`）を満たさない。これは次段階 `UBM-1`（実ノイズ対応の多次元 UBM トークン＋学習進捗・代謝ゲートつき 2 階メタ可塑性）または `UBM-0b2`（実ノイズ耐性収支での未見 `eval` 30 窓・`S002` 検証）で正面から設計対象とする。
