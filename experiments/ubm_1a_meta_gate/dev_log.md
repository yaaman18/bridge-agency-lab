# UBM-1a 開発・検証ログ（`experiments/ubm_1a_meta_gate/dev_log.md`）

- **実施日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`（承認 `#111`・ユーザー指示「選択 1」により実施）
- **主張射程**: 合成 iid 観測ノイズ（`p_noise = 0.06`）下の非定常隠れレジーム 7 エポック環境において、物理収穫有無 1 bit（`harvested = (ΔE_harvest > 0)`）という内受容失敗履歴による有償離散時定数切替＋代謝ブレーキ（`INT_ERR_GATE_BRAKE`）が、固定・全開・時計・ランダム・時刻ずらし対照に勝るかの検証。`phenomenal_claim = :not_certified` 固定。

---

## 1. 事前凍結と独立レビュー

- **設計正本**: `discussion/notes/D-UBM-1a-META-GATE-BRAKE.md`（r1.0、3 社 D-round 2 往復合意）
- **独立 I-R（`codex-lab`）**: 3 往復で `P1..P4 ALL ACCEPT`（4 行凍結可）。
  - 1 往復目（`20261212-195027-medium`）：4 件 `CHG`（`:mem_reset` ブレーキ進入禁止、実反転あり 3×3 対角関門追加、`CLEAN_NOISY_OFF` 全 32 本要素別等値、`dev_pass.stamp` 連動ガード）→ 修正・`--mode unit` `ALL_UNIT_PASS`。
  - 2 往復目（`20261212-195620-low`）：`P1..P3 ACC`、`P4 CHG` 1 件（M5 `hook7` の残高取得を `perturb7!(s)` の**直後**へ修正＋NEG8 負例追加）→ 修正・`--mode unit` `ALL_UNIT_PASS`（`E_body_diff=1, E_pre_diff=1` 検出）。
  - 3 往復目（`20261212-195838-low`）：**`P1..P4 ALL ACCEPT`（4 行凍結可）**。
- **凍結ファイル**: `experiments/freeze-ubm-1a.txt`（厳密 4 行、`freeze_sha256 = 12a4686984321635ee7e263fbf3c0a8acfd89002aaf0dbc63307a4f557f92318`）：
  - `480006629bb9b5a19dd6bb2b7b5328f0b12930672fff41543295adb16d0e2666  discussion/notes/D-UBM-1a-META-GATE-BRAKE.md`
  - `0e935982664c016d285214223ec7d15d3a0b8e2cfdf412ea0b054317583cee9f  experiments/ubm_1a_meta_gate/ubm_1a_predictions.toml`
  - `45e942ca48f50699e78a6f4410382acdeef2e78f4767b531c7e47d55404d035d  experiments/ubm_1a_meta_gate/ubm_1a_core.jl`
  - `cde0fa1687e40e16de6c5fd1a45684839c8446bcd25785d6033f3b36f7eba505  experiments/ubm_1a_meta_gate/run_ubm_1a.jl`
- **全凍結整合性**: `freeze-s9*.txt`＋`freeze-ubm-*.txt` 累計 32 凍結 **113/113 OK**。

---

## 2. 凍結済み `--mode dev` 1 回限り実行結果（安全停止）

- **実行コマンド**: `bash -o pipefail -c '... julia run_ubm_1a.jl --mode dev | tee out/dev.out'`
- **シード帯**: `dev = 882612401..882612432`（32 本・消費済み・再利用禁止）
- **未見 `eval` シード帯**: `eval = 882612501..882612532`（**完全未開封・保護**、`out/dev_pass.stamp` = `DEV_FAIL_FREEZE_SHA256=12a46869...` により機械的に実行不可）
- **出力ログ**: `experiments/ubm_1a_meta_gate/out/dev.out`（SHA-256: `7fbb577d36d28c586caf436ae1b81fa72eff7161f4f9c803f54016eb0fd2628a`、終了コード `1`）
- **最終判定**: **`VERDICT: UBM_1A_FAIL [failed: M2a, M2b, M5]`**

| 関門 | 判定 | 主要実測値（32 シード） | 事前登録閾値 |
| :--- | :---: | :--- | :--- |
| **M1** | **PASS** | 保存誤差 `0`・負残高 `0`・衝突 `0`・因果不変性全一致・恒等再生全一致・3×3（`p=0`, `p=0.06`, 実反転 `[2,2,2]` `seed=3456795`）全通過・`ALL_OPEN` 必死証明通過・JSONL 4 ファイル往復一致 | 厳密全通過 |
| **M2a** | **FAIL** | `vs MEM_RESET`: **32/32 (+6120.0)** PASS / `vs BEST_FIXED_PER_SEED_MAX`: **28/32 (+3790.5)** PASS / `vs RANDOM_SWITCH`: **29/32 (+5791.5)** PASS / `[自明] vs ALL_OPEN`: **32/32 (+7210.5, max 2280)** PASS / `vs REFLEX`: **26/32 (ties 1, +4108.0)** FAIL / `vs CLOCK_SWITCH`: **24/32 (ties 0, +4644.0)** FAIL | 全対照 `>=28/32` かつ中央値差 `>=1500` |
| **M2b** | **FAIL** | `vs NO_BRAKE`: **22/32 (ties 7, +693.0)**（代謝ブレーキの寄与は本版では棄却） | `>=24/32` かつ中央値差 `>=500` |
| **M3** | **PASS** | 候補なし `0`・支払不一致 `0` / `vs SHIFTED ledger ΔE_eff`: **32/32 (+51678.0)** / `vs SHIFTED alive`: **30/32 (+5889.0)** / `vs YOKED_IND`: **32/32 (+5713.0)** | `>=28/32`, `ΔE>=10000`, `alive>=1500` |
| **M4** | **PASS** | 本群連続プローブ `0`・`CLEAN_NOISY_OFF` 全 32 本完全一致（最大絶対差 `0`）・`CURIOSITY_EXT` 全 32 崩壊（`max=299`, `min drop=2656`） | プローブ `0`・差 `0`・`<=600`・`drop>=2000` |
| **M5** | **FAIL** | `unperturbed=0`, `pre_harvest_bal=0`, `n_eligible(min)=5`, `gate_branch_rate(min)=1.0`, `swap_diff=0`, **`followup_action_diff_rate(min)=0.40`**（`30/32` シード通過、平均 `0.766`） | 全 32 シードで `followup>=0.50` |

- **平均生存歩数**: `META=7667.9`, `NO_BRAKE=7184.8`, `REFLEX=4327.3`, `CLOCK_SWITCH=3865.4`, `FIXED_1=3225.3`, `RANDOM_SWITCH=2248.4`, `YOKED_IND=2227.0`, `FIXED_2=2195.2`, `MEM_RESET=1833.8`, `FIXED_3=1248.2`, `ALL_OPEN=872.7`, `CURIOSITY_EXT=294.6`（全群とも最終残高中央値 `0.0`）。
- **記述診断**: 定常期偽切替率 `0.0075 (9/1203)`（事前予測 `0.0104`）、エポック切替平均追従遅延 `5.75` ブロック（到達 `65`・打ち切り `95`）。

---

## 3. 開封済み `dev` 32 本のみを用いた読取専用の原因診断

1. **初期探索死と学習可能期での誤ブレーキ（M2a・M2b 共通原因）**:
   - `E_BODY0 = 7200`・初期ゲート `g = 1` のため、第 1 エポックが `r = 3` だった 8 本中 **4 本（50%）** が第 4 エポック（`UNLEARNABLE`）到達前に餓死した（`ep1=1`: 1/12、`ep1=2`: 1/12、`ep1=3`: 4/8）。
   - 第 4 エポック到達前に餓死またはブレーキ未発動だったシードが `vs NO_BRAKE` の **同着 7 本中 6 本** を占めた。分岐した 25 本に限ると **`META` 22 勝 vs `NO_BRAKE` 3 勝（88%）** であり、3 敗は `BRAKE_CYCLES = 3`（1 周のみ）により学習可能エポック探索中に誤って 12 ブロック待機（誤ブレーキ）したケースだった。
2. **`CLOCK_SWITCH` の偶然同期（M2a `24/32` 原因）**:
   - `CLOCK_SWITCH` に敗れた 8 本中 **6 本が `ep1 = 1`**（`882612407/416/419/420/424/425`）。
   - 学習可能エポック長が `22..30` ブロック（平均 `26`）と狭く `CLOCK_PERIOD_Q = 26` と一致していたため、前半順列が `[1, 2, 3]` 付近に当たったシードでは `CLOCK_SWITCH` が切替遅延 0・偽切替 0 の偶然オラクルとして振る舞い、さらに `META` 側が第 4 エポックの 44 ブロック（コスト約 6,000 超）でほぼ全本餓死したため、第 5〜7 エポックで引き離す余地が消えた。
3. **M5 の小標本 2 シード割れ（`30/32` 通過・平均 `0.766`）**:
   - 未達 2 本は早期餓死により分母が極小になった `882612404`（`n_eligible = 5`, `2/5 = 0.40`, `alive = 2969`）と `882612411`（`n_eligible = 9`, `4/9 = 0.444`, `alive = 6957`）。
