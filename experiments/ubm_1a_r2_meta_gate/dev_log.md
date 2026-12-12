# UBM-1a-r2 開発・検証ログ（`experiments/ubm_1a_r2_meta_gate/dev_log.md`）

- **実施日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`（承認 `#112`・ユーザー指示「案Aでやって」により実施）
- **主張射程**: 合成 iid 観測ノイズ（`p_noise = 0.06`）下の非定常 7 エポック環境において、物理収穫有無 1 bit（`harvested`）の内受容失敗履歴による有償離散時定数切替＋間欠プローブ型代謝ブレーキ（`INT_ERR_GATE_BRAKE`）が、固定・全開・公正時計（`Q=30`）・ランダム・時刻ずらし対照に勝るかの検証。`phenomenal_claim = :not_certified` 固定。

---

## 1. 事前凍結と独立レビュー

- **設計正本**: `discussion/notes/D-UBM-1a-r2-META-GATE-BRAKE.md`（r2.0、3 社並列 D-round 2 往復合意；`M1〜M5` 閾値は `UBM-1a` r1 から一切緩和なし）。
- **独立 I-R（`codex-lab`）**: 2 往復で **`P1..P4 ALL ACCEPT`（4 行凍結可）**。
  - 1 往復目（`20261212-202139-medium`）：`P1/P3 ACC`、`P2/P4` 確認点（`_enter_gate!` 全文提示、`gate_branch_class` 静的タイマー検査追加、`probes` 32 件蓄積＆r1/r2 関門差分 0 提示）→ 修正・`--mode unit` `ALL_UNIT_PASS`。
  - 2 往復目（`20261212-202401-low`）：**`P1..P4 ALL ACCEPT`（4 行凍結可）**。
- **凍結ファイル**: `experiments/freeze-ubm-1a-r2.txt`（厳密 4 行、`freeze_sha256 = 20d1daa3ef330025d3c2dde6b3d92e9acac9d2aef1dfdf6de2e6c8bea04bfd7b`）：
  - `ec472e13bcc5789d2e93035d03e8497e08e930604833e4691034daa842e33371  discussion/notes/D-UBM-1a-r2-META-GATE-BRAKE.md`
  - `064e2eccc8a8fe45bdf0c010cb6538a2c076e883e3f209a65ddbab89256eb430  experiments/ubm_1a_r2_meta_gate/ubm_1a_r2_predictions.toml`
  - `6f271f08ffa853d150b0e9285029a5ed6b92acab7d49cf80d8898949d58537c2  experiments/ubm_1a_r2_meta_gate/ubm_1a_r2_core.jl`
  - `e80c639f90be8e7bee00db6c03637fc104ba37bf219c2e4d99805640eed22357  experiments/ubm_1a_r2_meta_gate/run_ubm_1a_r2.jl`
- **全凍結整合性**: `freeze-s9*.txt`＋`freeze-ubm-*.txt` 累計 33 凍結 **117/117 OK**。

---

## 2. 凍結済み `--mode dev` 1 回限り実行結果（安全停止）

- **シード帯**: `dev = 882612601..882612632`（32 本・消費済み・再利用禁止）
- **未見 `eval` シード帯**: `eval = 882612501..882612532`（**完全未開封・保護**、`out/dev_pass.stamp` = `DEV_FAIL_FREEZE_SHA256=20d1daa3...` により機械的に実行不可）
- **出力ログ**: `experiments/ubm_1a_r2_meta_gate/out/dev.out`（SHA-256: `4fc31103d473a20bdce0f690bff34fdda6942c0c70dbf2bae8b49db214729654`、終了コード `1`）
- **最終判定**: **`VERDICT: UBM_1A_R2_FAIL [failed: M2a, M5]`**

| 関門 | 判定 | 主要実測値（32 シード） | 事前登録閾値（r1 不変） |
| :--- | :---: | :--- | :--- |
| **M1** | **PASS** | 保存誤差 `0`・負残高 `0`・衝突 `0`・因果不変性・恒等再生（`RANDOM_PROBE_ORDER` 含む）・3×3（`p=0`, `p=0.06`, 実反転 `[2,2,2]`）・`ALL_OPEN` 必死証明・JSONL 往復 すべて通過 | 全通過 |
| **M2a** | **FAIL** | `MEM_RESET`: **32/32 (+7488.0)** PASS / `RANDOM_SWITCH`: **32/32 (+7430.0)** PASS / `CLOCK_SWITCH (Q=30)`: **31/32 (+5429.5)** PASS / `BEST_FIXED_PER_SEED_MAX`: **28/32 (+4599.5)** PASS / `[自明] ALL_OPEN`: **32/32 (+8478.5, max 2016)** PASS / **`REFLEX`: 26/32 (ties 0, +5112.0)** FAIL | 全対照 `>=28/32` かつ中央値差 `>=1500` |
| **M2b** | **PASS** | **`vs NO_BRAKE`: 24/32 (ties 4, +1250.5)** PASS（`RANDOM_PROBE_ORDER` 記述診断：中央値 `9795.0` vs 巡回 `META` `9782.5`、差の中央値 `0.0` → 巡回順依存なし） | `>=24/32` かつ中央値差 `>=500` |
| **M3** | **PASS** | 候補なし `0`・支払不一致 `0` / `vs SHIFTED ΔE_eff`: **32/32 (+84022.0)** / `vs SHIFTED alive`: **31/32 (+7125.5)** / `vs YOKED_IND`: **30/32 (+7380.0)** | `>=28/32`, `ΔE>=10000`, `alive>=1500` |
| **M4** | **PASS** | 連続プローブ `0`・`CLEAN_NOISY_OFF` 全 32 本完全一致（最大差 `0`）・`CURIOSITY_EXT` 全 32 崩壊（`max=488`, `min drop=2700`） | `0`・差 `0`・`<=600`・`drop>=2000` |
| **M5** | **FAIL** | `unperturbed=0`, `pre_harvest_bal=0`, `n_eligible(min)=3`, `gate_branch_rate(min)=1.0`, `swap_diff=0` PASS。`followup_action_diff_rate`: **31/32 シード通過・合算 `284/339 (83.8%)`・中央値 `88.9%`** だが、1 本（`882612607`）のみ **`3/7 = 0.4286`** で `<0.50` | 全 32 本 `>=0.50` |

- **平均生存歩数**: `META=9330.7`, `NO_BRAKE=7343.3`, `REFLEX=4545.8`, `CLOCK_SWITCH=3201.8`, `FIXED_1=2986.1`, `YOKED_IND=2588.8`, `FIXED_2=2073.3`, `RANDOM_SWITCH=2007.8`, `MEM_RESET=1728.4`, `FIXED_3=1725.9`, `ALL_OPEN=999.6`, `CURIOSITY_EXT=449.1`。
- **記述診断**: 定常期偽切替率 `0.0053 (8/1515)`（予測 `0.0104`）、エポック切替平均追従遅延 `6.2` ブロック（到達 `74`・打ち切り `86`）。

---

## 3. 開封済み `dev` 32 本の読取専用原因診断

- `vs REFLEX` 6 敗のうち **4 本が `ep1 = 3`**（`882612605/607/608/614`；`ep1=1`: 1、`ep1=2`: 1）。
- `REFLEX` の期待赤字 `-160/blk` に対し `E_BODY0 = 12000`（平均寿命 75 ブロック）のため、`y_true = 0` が `52〜54%` 偏ったシードで `REFLEX` が `6408〜8856` 歩まで延命し、`ep1 = 3` の初期探索で消耗した `META`（`3164〜4104` 歩）を上回った。
- `M5` 唯一の未達シード `882612607`（`3/7 = 0.4286`）も、まさにその `ep1 = 3` 早期餓死シード（`META = 4104` 歩、第 4 エポック未到達）と一致していた。
