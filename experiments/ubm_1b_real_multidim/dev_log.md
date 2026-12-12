# UBM-1b 開発・検証ログ（`experiments/ubm_1b_real_multidim/dev_log.md`）

- **実施日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`（承認 `#114`・ユーザー指示「案１でやってくれ。それが終わったらgit commitとgit push」）
- **主張射程**: 実 `facebook/universal-brain-xtiny`（1.6M）の 128 次元脳波埋め込みを `S001 calib` 18 窓のみから抽出した 4 軸線形射影（符号付きマージン `feat_4`＋残差直交 SVD 3 軸 `feat_5..7`）として `NTuple{8, Int32}` 契約で厳密 `Int64` 多時間スケール代謝記憶＋確信度ブレーキへ接続した検証。`phenomenal_claim = :not_certified` 固定、CC BY-NC 派生物はすべてリポジトリ外（`/Users/yamaguchimitsuyuki/universal-brain/.venv312/ubm_1b_artifacts/`）へ隔離。`S001R01/R02`・`S002R01/R02` の EO/EC 録音セッション・録音順交絡を明記。

---

## 1. 事前凍結と独立レビュー

- **設計正本**: `discussion/notes/D-UBM-1b-REAL-MULTIDIM-BRIDGE.md`（r1.0、3 社並列 D-round 2 往復合意；実測 `mem ≈ 133/blk` 反映済みの厳密収支 `E_BODY0=1000, TOTAL_E=41000, C_BASE=3, C_FORAGE=100, R_HIT=260, C_NOISE=6`）。
- **単体検証**: `--mode unit` **`ALL_UNIT_PASS`**（Python 15 検査 `PY_UNIT_PASS`［78/78 重み一致、RMSNorm シム一致、決定性 2× バイト一致、半窓分散比 `0.858 ∈ [0.5, 2.0]`、生 160 Hz 未来改変因果一致 `split=2560`、漏洩陰性対照差 `0.6334` 検出、非正規予測・欠損凍結・`--freeze-file`・空行・`dev_pass.stamp` 拒否］＋Julia E2E 因果・合成 OOD `>3000` 発火・72 歩状態持越し再生・`E_mem'` 92/92 FORAGE 反転＆4/4 IDLE 不変・`FORAGE→IDLE` 分岐・NEG1〜NEG_STAMP 全通過）。
- **独立 I-R（`codex-lab`）**: 2 往復で **`P1..P5 ALL ACCEPT`（厳密 6 行凍結可、コード修正 0 件）**（`20261212-212302-medium` → `20261212-212510-low`）。
- **凍結ファイル**: `experiments/freeze-ubm-1b.txt`（厳密 6 行、`freeze_sha256 = 16c5e1bbc9aa82ba08cdceeeafb2e6bfbd12435400bfe4deed49e61cf7d45192`）：
  - `ae4804efb509b03f4cb48bfc80467c755cb14130869f28f84f023214b820bb5b  discussion/notes/D-UBM-1b-REAL-MULTIDIM-BRIDGE.md`
  - `11bc979ba3b4d00c46f038897af3d8c49983742c61aac845696256a0cbcaace3  experiments/ubm_1b_real_multidim/ubm_1b_predictions.toml`
  - `9bcd652ebdd2f68b8d552bd9b8896a3896cae61c9d42644f999a86e63fd04901  experiments/ubm_0b_real_bridge/ubm_compat_shim.py`
  - `8977de6e196055de4c8e85327155367826489b43268193727a059a3b7da659d8  experiments/ubm_1b_real_multidim/ubm_1b_extract.py`
  - `85da45c49a0063ec90d9566e348fa8f5ddfa5c42a8b49801f4ee5a46eaf1955a  experiments/ubm_1b_real_multidim/ubm_1b_core.jl`
  - `f982b3161b8a3e73f0f6b96f08e2c548b00d80fce7a24daa57d44c76d6316169  experiments/ubm_1b_real_multidim/run_ubm_1b.jl`
- **全凍結整合性**: `freeze-s9*.txt`＋`freeze-ubm-*.txt` 累計 35 凍結 **127/127 OK**。

---

## 2. 凍結済み `--mode dev`（`882612801..882612832`, `S001 calib` 18 窓・配線確認）

- **出力ログ**: `experiments/ubm_1b_real_multidim/out/dev.out`（SHA-256 `eb8f499b9c6c3bb3e01a17c9b5f49a8f480be38dfbca192f1c114eab57bd3a7a`、終了コード `0`）
- **最終判定**: **`VERDICT: UBM_1B_PASS`**（`DEV_PASS_FREEZE_SHA256=16c5e1bb...` 書出、全 5 関門完全通過）：
  - `CHANNEL`: `17/18 = 94.44%`（LOO も `17/18`）。
  - `B1`: PASS（weights・cache bypass・E2E 因果・漏洩検出・保存誤差 0・衝突 0・リポジトリ外隔離・JSONL 往復一致）。
  - `B2`: PASS（`REFLEX 32/32 +1847`, `MEM_RESET 32/32 +1848`, `BEST_SINGLE_FIXED_K(BS_FAST) 32/32 +1560`, `BEST_SINGLE_PER_SEED_MAX 32/32 +1560`［すべて同一確信度ブレーキ付き公正比較］；無死アブレーション `-96.88 / -93.75 / -93.75 pt`；実測 `mem/blk = 128.25`）。
  - `B3`: PASS（`YOKED_IND 32/32 +2053.5`, `SHUFFLE_CUE_SHIFT1 32/32 +2063.0`, `match = 0.493`）。
  - `B4`: PASS（連続プローブ `0`、`CLEAN_NOISY_OFF` 32/32 完全一致、`CURIOSITY_EXT max = 121`, `min drop = 2183`）。
  - `B5`: PASS（全 32 本で `unperturbed=0`, `bal=0`, `n_forage_elig >= 87`, `forage_flip = 1.0`, `idle_flip = 0`, `other_diff = 0`）。
  - 記述 2×2（in-sample `calib` 参考値）: `MULTIDIM_FULL`（`med_E=4476.5, prec=99.48%, idles=161`） vs `ONEBIT_NO_BRAKE`（`med_E=4117.0, prec=94.27%, idles=0`、中央値差 `+391.5`）。

---

## 3. 本番 `--mode eval` 1 回限り実行結果（未見 `S001` 後半 `24..60 s`＋未見被験者 `S002`）

- **シード帯**: `eval = 882612901..882612932`（32 本・消費済み・再利用禁止）
- **出力ログ**: `experiments/ubm_1b_real_multidim/out/eval.out`（SHA-256 `5eff4e8137c74f1dcccf19ed8cc768622d38b44edf34fcffaa8d3d26b680a592`、終了コード `1`）
- **最終判定（判定優先順 §4）**: **`VERDICT: UBM_1B_CHANNEL_FAIL [acc=23/30 < 0.80]`**

| 項目 | 判定 | 本番 `eval` 実測値（未見 `S001` `[24, 60 s)` 30 窓・32 シード） | 事前登録閾値 |
| :--- | :---: | :--- | :--- |
| **B1**（来歴・保存則・実 UBM 因果） | **PASS** | 全 4 EDF 64 桁 sha256 一致・78/78 重み一致・CC BY-NC リポジトリ外隔離＆全行 taint・キャッシュ迂回 3 窓バイト一致・生 160 Hz 未来改変 E2E 因果（`split=5120`）PASS・漏洩陰性対照検出・保存誤差 `0`・衝突 `0` | 全通過 |
| **CHANNEL**（未見脳波チャネル精度） | **FAIL** | **`23/30 = 76.67%`**（非重複 8 窓: **`6/8 = 75.00%`**；閾値 `24/30` に 1 窓未達） | `>= 24/30 (80.0%)` |
| **B2**（多時間スケール優位＆アブレーション） | **FAIL** | `REFLEX`: 23/32 (+403.5) / `MEM_RESET`: 24/32 (+419.0) / `BS_FIXED(BS_FAST)`: 28/32 (+343.0) / `BS_MAX`: 28/32 (+338.5) / **無死アブレーション `-fast/-mid/-slow`: `-59.38 / -60.94 / -62.50 pt` PASS** / 実測 `mem/blk = 110.68`（`p* = 0.7634`） | `>=28/32`, `>=500`, `>=30pt` |
| **B3**（時間構造因果） | **FAIL** | `YOKED_IND`: **32/32 (+458.0)**（中央値差のみ 42 歩不足） / **`SHUFFLE_CUE_SHIFT1`: 31/32 (+501.0, match=0.506) PASS** | `>=28/32`, `>=500` |
| **B4**（NOISY_TV＆陽性対照） | **FAIL** | 連続プローブ `0`・`CLEAN_NOISY_OFF` 32/32 完全一致・`CURIOSITY_EXT max = 113 <= 400` だが本群早期餓死シードで `min_drop = 73 < 1500` | `<=400`, `drop>=1500` |
| **B5**（`E_mem'` 反実仮想） | **PASS** | 全 32 本で `unperturbed=0`, `bal=0`, `n_forage_elig >= 5`, **`forage_flip = 1.0`**, **`idle_flip = 0`**, `other_diff = 0` | 全 32 本厳密一致 |

### 3.1 要因分解 2×2・`F4_ONLY`・`SYNTH_FLIP_p`・未見被験者 `S002`（誠実開示）
- **未見 `S001` 後半 2×2 要因分解（32 シード）**:
  - `MULTIDIM_FULL`: `mean_alive = 868.7`, `hits = 695/872`（**出撃精度 `79.70%`**）, `idles = 279`
  - `MULTIDIM_F4_ONLY`: `mean_alive = 868.7`, `hits = 695/872`（`79.70%`）, `idles = 279`（**`OOD_triggers = 0`** → **直交軸 `feat_5..7` OOD 寄与は未確認**）
  - **`MULTIDIM_NO_BRAKE`（`feat_4` 連続重み付け、ブレーキ OFF）**: **`mean_alive = 1388.6`**, `hits = 1401/1843`（`76.02%`）, `idles = 0` → `ONEBIT_NO_BRAKE`（`1165.6`, `75.61%`）を **`+223.0` 歩（+19.1%）**、`SYNTH_FLIP_p (p=0.2333)`（`880.8`）を **`+507.8` 歩**上回った。
  - `ONEBIT_BRAKE` / `ONEBIT_NO_BRAKE`: `mean_alive = 1165.6`, `hits = 1172/1550`（`75.61%`）, `idles = 0`。
  - **発見の要点**:
    1. `feat_4` マージンは未見脳波でも真の不確実性情報を持ち、確信度ブレーキにより出撃精度は **`75.61% → 79.70%`（`+4.09 pt`）** 向上した。
    2. しかし本予算（`C_BASE=3`, `R_HIT=260`, `C_FORAGE=100`）では、正答率 `65%` 程度の低マージン窓でも出撃期待収支は `+69 > 0` であるため、棄権（`0`）すると基礎維持費 `-216/blk` を賄えず生存が縮んだ（`868.7 vs 1388.6`）。一方、ブレーキ無しの **連続マージン重み付け記憶（`MULTIDIM_NO_BRAKE`）自体は 1-bit 対照を `+223` 歩上回った**。
    3. 直交軸 `feat_5..7` の OOD トリガは `S001 eval`・`S002` とも `0` 回であり、直交軸の追加寄与は未確認。
- **未見被験者 `S002`（`CROSS_SUBJ_DIAG`、EO/EC 録音順交絡あり）**:
  - `S002` 全 54 窓: **`36/54 = 66.67%`**（`EC: 23/27 = 85.2%`, `EO: 13/27 = 48.1%`；被験者間ベースラインシフト）。非重複 14 窓: **`9/14 = 64.29%`**（`EC: 6/7`, `EO: 3/7`）。
  - 生存平均: `ONEBIT 552.2` > `REFLEX 459.7` > `MULTIDIM_FULL 372.6` > `YOKED_IND 297.3`（`OOD_triggers = 0`、`MULTIDIM_FULL` 棄権 `230` 回）。
