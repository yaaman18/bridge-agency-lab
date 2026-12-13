# UBM-2r2 開発・検証ログ（`experiments/ubm_2r2_realtime_demo/dev_log.md`）

- **実施日**: 2026-12-13（検証実行 `2026-12-13T08:29:56`）
- **ブランチ**: `feat/ubm-route12`（承認 `#115`・ユーザー指示「案Aで一気にやってくれ」）
- **主張射程**: `UBM-2` r1（`VERDICT: UBM_2_FAIL [failed: V4]` 正式閉鎖）からの最小仕様改訂版。無変更継承 5 ファイル（`ubm_1b_core.jl`, `ubm_2_engine.jl`, `ubm_2_translator.jl`, `ubm_2_server.jl`, `ui/index.html`）を SHA-256 固定で継承し、`V4` のライセンス隔離走査のみを厳密定義（`git ls-files` 全追跡対象 0 件＋既存 `experiments/trm-data/*.npy` のみピンポイント除外＋全 `experiments/ubm_*/out/` 無上限 64KB ストリーミング分割走査＆読取例外違反計上）したうえで、完全未使用の新規シード帯で 1 回限り検証を実施。`phenomenal_claim = :not_certified` 固定。

---

## 1. 事前凍結・実装・独立レビュー

- **設計正本**: `discussion/notes/D-UBM-2r2-REALTIME-DEMO.md`（r2.0）。
- **I 段実装（`claude-lab`）**:
  - Round 1（`discussion/.claude-turns/20261213-082153-code-medium.json`）: `run_ubm_2r2_verify.jl` 実装、`--mode unit` 14/14 `ALL_UNIT_PASS`。
  - Round 2（`discussion/.claude-turns/20261213-082610-code-low.json`）: `codex-lab` Round 1 の P2/P3 指摘を受け、2MB サイズ上限撤廃・64KB ストリーミング分割走査（境界またぎ `overlap` 結合・raw bytes 一致）・読取例外の `"read_error:"` 違反計上・陰性対照 `U5d_NEG_LARGE_AND_UNREADABLE` を追加、`--mode unit` **15/15 `ALL_UNIT_PASS`**。
- **独立 I-R（`codex-lab`）**:
  - Round 1（`discussion/.codex-turns/20261213-082449-medium.jsonl`）: `P1[ACC], P2[CHG], P3[CHG], P4[CLR], P5[DEF]`（2MB 上限・読取例外握りつぶし指摘）。
  - Round 2（`discussion/.codex-turns/20261213-082812-low.jsonl`）: **`P1..P5 ALL ACCEPT`（厳密 8 行凍結可）**。
- **凍結ファイル**: `experiments/freeze-ubm-2r2.txt`（厳密 8 行、`freeze_sha256 = 2605cb4f827b5c86218cf6f601e7bac549174a260f6993de14b3b84bbd2731b4`）：
  - `discussion/notes/D-UBM-2r2-REALTIME-DEMO.md`
  - `experiments/ubm_2r2_realtime_demo/ubm_2r2_predictions.toml`
  - `experiments/ubm_2r2_realtime_demo/run_ubm_2r2_verify.jl` (`6c16542b1b03727935e214800b7801e595fc13046a1360ea93bb856f08794049`)
  - 無変更継承 5 ファイル（`ubm_1b_core.jl`, `ubm_2_engine.jl`, `ubm_2_translator.jl`, `ubm_2_server.jl`, `ui/index.html`）
- **全凍結整合性**: 累計 37 凍結 **142/142 OK**（`freeze-ubm-2r2.txt` 8/8 OK、`freeze-ubm-2.txt` 7/7 OK）。

---

## 2. 凍結済み `--mode verify` 1 回限り実行結果

- **消費シード帯（再利用禁止）**:
  - 合成 32 本: `882613201..882613232`
  - 実 EEG `S001 eval` 32 本: `882613301..882613332`（同一 30 窓からの 32 通り再抽選系列。32 名の独立被験者ではない）
  - 人間対話シナリオ 1 本: `882613299`
- **実行経緯（誠実開示）**: 最初のサンドボックス実行で `V4` の `127.0.0.1` HTTP 接続が `EPERM` で中断されたため、凍結・コード・シードを一切変更せず同一コマンドをサンドボックス外で完走させて `out/verify.out` を確定（決定論により `V1..V3` は両実行で 1 ビット完全一致）。
- **出力ログ**: `experiments/ubm_2r2_realtime_demo/out/verify.out`（SHA-256 `d5a930c4709cfe8c2cda17a4479d8a5e76510fadf68a0c7886f8e18b72db327f`、終了コード `1`）
- **最終判定**: **`VERDICT: UBM_2_R2_FAIL [failed: V2]`**（設計書 §3 の停止規律に従い、**ローカルデモ未起動で安全停止**）

| 関門 | 判定 | 実測値 | 事前登録閾値 |
| :--- | :---: | :--- | :--- |
| **FREEZE** | **PASS** | `OK (8/8)`, `freeze_sha256=2605cb4f...` | 厳密 8 行・SHA 完全一致 |
| **BUNDLE** | **PASS** | リポジトリ外固定バンドル SHA-256 `b1e30f8f...` 一致、`S001_eval=(23, 30)`, `S002=(36, 54)` | 存在・SHA 完全一致 |
| **V1**（継承 SHA・保存則・バッチ一致） | **PASS** | `inherited_5_sha_ok=true`, `cons_err_max=0`, `neg_pool=0`, `batch_diff=0` | 全 0・全 5 ファイル SHA 一致 |
| **V2①**（合成 32 シード） | **PASS** | `INTACT=2304.0` vs `MEM_RESET=439.9`（**`32/32`**, `med=+1920.0`）, `YOKED=240.8`（**`32/32`**, `med=+2076.0`） | `>=30/32`, `med>=1` |
| **V2②**（実 EEG `S001 eval` 32 シード） | **FAIL** | `INTACT=1345.2` vs `MEM_RESET=419.9`（**`25/32`**, `med=+894.5` **[FAIL]**）, `YOKED=316.3`（**`30/32`**, `med=+922.0`） | `>=28/32`, `med>=1` |
| **V2③**（人間対話シナリオ 36q 固定分母） | **PASS** | `INTACT=36/36 (100.0%)` vs `MEM_RESET=1/36 (2.8%)`（`gap=+97.2pt`, `joint_alive_q=2 [I=2, M=1]`）, `alive I=2304 M=384 Y=240`, `ood=34`, `brake_idles=0`, `untouched_diff=0` | `>=90%`, `gap>=30pt`, `alive>=2x`, `ood>=1`, `brake=0` |
| **V3**（通訳一方向隔離・DOM 安全） | **PASS** | `static_tr=0`, `static_ui_srv=0`, `det_digest_eq=true`, `adv_digest_eq=true`, `guard_hits=0` | 全違反 0・完全一致 |
| **V4**（ライセンス隔離・HTTP E2E） | **PASS** | `repo_taint=0 (tracked_taint=0, worktree_taint=0, worktree_out_taint=0)`, `http_e2e=ALL_7_OK_AND_7_REJECTIONS_INVARIANT` | `repo_taint=0`, HTTP 全通過 |

---

## 3. 事前予測との照合・2 帯合算（64 シード）の発見

- **外れた予測（誠実開示）**:
  - 実 EEG `S001 eval` 対 `MEM_RESET` 勝数: 事前予測 **`29/32`**（閾値 `>= 28/32`）に対し実測 **`25/32`**（`MISS`、閾値に 3 勝不足）。
  - 対 `MEM_RESET` 中央値差: 予測 `+950` vs 実測 `+894.5`。
  - 対 `YOKED` 勝数: 予測 `31/32` vs 実測 `30/32`（閾値 `>= 28/32` は通過）。
  - 合成 32 本（予測 `32/32` → 実測 `32/32`）・人間対話（予測 `INTACT 100% / MEM_RESET 5%` → 実測 `100.0% / 2.8%`）は的中。
- **独立 2 帯合算（`UBM-2` r1 `882613101..132` ＋ `UBM-2r2` `882613301..332`、計 64 本）の定量事実**:
  - `vs MEM_RESET`: **`53/64 = 82.8%`**（`28/32 + 25/32`）、平均生存 `1439.4 vs 425.9` 歩（約 3.38 倍）、中央値差 `+894.5〜+972.0` 歩。
  - `vs YOKED`: **`61/64 = 95.3%`**（`31/32 + 30/32`）、平均生存 `1439.4 vs 329.0` 歩（約 4.37 倍）、中央値差 `+922.0〜+1158.5` 歩。
  - **結論**: 基盤システム（`V1` 物理保存則、`V2①` 合成分離、`V2③` 人間対話暗期間記憶、`V3` 通訳一方向隔離、`V4` ライセンス隔離＆ローカル HTTP セキュリティ）は **すべて完全 PASS** した一方、未見 `S001 eval`（30 窓精度 `23/30 = 76.7%`, 誤り率 `23.3%`）下における `UBM1bCore`（`use_brake=false`）の対 `MEM_RESET` 1 対 1 勝率は **約 82.8%** であり、`>= 28/32 (87.5%)` の厳格ゲートを安定して越えないことが新シード帯の反証実験により実証された（r1 の `28/32` は上振れ境界通過）。

---

## 4. 非変更・規律確認

- `experiments/freeze-ubm-2r2.txt`（8/8 OK）・`experiments/freeze-ubm-2.txt`（7/7 OK）および既存全 35 凍結（累計 37 凍結 142/142 OK）は一切変更していない。
- `~/bridge-protocol/`・`~/universal-brain/`・`experiments/ubm_2_realtime_demo/`・`experiments/trm-data/` は一切変更・削除していない。
- 消費シード `882613201..882613232`, `882613301..882613332`, `882613299` は再利用禁止。
- `git commit` / `git push` なし、ローカルデモ未起動、`phenomenal_claim = :not_certified` 固定。
