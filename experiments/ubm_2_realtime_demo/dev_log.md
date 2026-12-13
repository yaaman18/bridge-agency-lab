# UBM-2 開発・検証ログ（`experiments/ubm_2_realtime_demo/dev_log.md`）

- **実施日**: 2026-12-12（検証実行 `2026-12-12T21:58:13`、記録追記 `2026-12-13`）
- **ブランチ**: `feat/ubm-route12`（`UBM-1b` コミット `88db7e3` の直後）
- **主張射程**: 暫定ゴール第 4 段階（ローカル Mac ブラウザ・リアルタイム 3 カラム比較デモ：`INTACT` vs `MEM_RESET` vs `YOKED`）。凍結済み `UBM1bCore`（`experiments/ubm_1b_real_multidim/ubm_1b_core.jl`, SHA-256 `85da45c49a0063ec90d9566e348fa8f5ddfa5c42a8b49801f4ee5a46eaf1955a`）を 1 バイト無変更で継承し、厳格一方向・読み取り専用通訳（ネットワーク・外部 LLM 呼び出しゼロ）および `127.0.0.1` 限定ローカル HTTP/JSON サーバ＋単一 HTML UI を統合検証。新規の学習則・クロス被験者汎化・記号創発・現象的意識は主張しない（`phenomenal_claim = :not_certified` 固定）。

---

## 1. 事前凍結と独立レビュー

- **設計正本**: `discussion/notes/D-UBM-2-REALTIME-DEMO.md`（r1.2、3 社並列 D-round 2 往復合意：`discussion/.claude-turns/20261212-213817-medium` → `20261212-214300-low`）。
- **独立 I-R（`codex-lab`）**: `discussion/.codex-turns/20261212-215227-medium` → `215339-medium` → `215541-medium` → `215639-medium` にて **`P1..P5 ALL ACCEPT`（厳密 7 行凍結可）**。
- **凍結ファイル**: `experiments/freeze-ubm-2.txt`（厳密 7 行、`freeze_sha256 = c0f6b5a3cfaed5bcdb96ec21838b3aaf91e3c8b1818ae2ba94d6a03955a89bf8`）：
  - `cff378b35e21c3618370ff7003145f3efac4ef8646d0c267b176ea82e65a1bbe  discussion/notes/D-UBM-2-REALTIME-DEMO.md`
  - `e21d84f1597592f711f8cd71d069575fdda96b44615ce0254e1f2b20b94fa095  experiments/ubm_2_realtime_demo/ubm_2_predictions.toml`
  - `e680ff1412566b6b4fc507fe429c15d24b482228636bc38396399703aacde1fe  experiments/ubm_2_realtime_demo/ubm_2_engine.jl`
  - `d311ad930de8405f42f6800f27587ace5194478bf47730ebf48a8125008eb78c  experiments/ubm_2_realtime_demo/ubm_2_translator.jl`
  - `e9f12058e9eb9e1e7c6b6b2a2cb9727fab6872d2a68b8e7ddef5ca5052c43675  experiments/ubm_2_realtime_demo/ubm_2_server.jl`
  - `96455b94e13536da0485b3bf0f45cfac0c829fcaf8d48d324e1a634a94621e3d  experiments/ubm_2_realtime_demo/ui/index.html`
  - `6403b16e1a2902cd1a8e1f64b65d84b6a761849cbd1aef326156a0dca3af5c86  experiments/ubm_2_realtime_demo/run_ubm_2_verify.jl`
- **全凍結整合性**: `freeze-s9*.txt`＋`freeze-ubm-*.txt` 累計 36 凍結 **134/134 OK**（`freeze-ubm-2.txt` 7/7 OK）。

---

## 2. 凍結済み `--mode verify` 1 回限り実行結果

- **消費シード帯（再利用禁止）**:
  - 合成 32 本: `882613001..882613032`
  - 実 EEG `S001 eval` 32 本: `882613101..882613132`（同一 30 窓からの 32 通り再抽選系列。32 名の独立被験者ではない）
  - 人間対話シナリオ 1 本: `882613099`
- **出力ログ**: `experiments/ubm_2_realtime_demo/out/verify.out`（SHA-256 `403db5a2686ba7295750e7daafdbda37c71b78f267f6b2ba5f7468dd15e3b04e`）
- **最終判定**: **`VERDICT: UBM_2_FAIL [failed: V4]`**（設計書 §2.2 の `V4 FAIL` 読解に従い、安全停止・デモ未起動）

| 関門 | 判定 | 実測値 | 事前登録閾値 |
| :--- | :---: | :--- | :--- |
| **FREEZE** | **PASS** | `OK (7/7)`, `freeze_sha256=c0f6b5a3...` | 厳密 7 行・SHA 完全一致 |
| **BUNDLE** | **PASS** | リポジトリ外固定バンドル SHA-256 `b1e30f8f...` 一致、`S001_eval=(23, 30)`, `S002=(36, 54)` | 存在・SHA 完全一致 |
| **V1**（物理・保存則・バッチ一致） | **PASS** | `core_sha_ok=true`, `cons_err_max=0`, `neg_pool=0`, `batch_diff=0` | 全 0・SHA 一致 |
| **V2①**（合成 32 シード） | **PASS** | `INTACT=2304.0` vs `MEM_RESET=396.4`（**`32/32`**, `med=+1951.0`）, `YOKED=293.3`（**`32/32`**, `med=+2036.0`） | `>=30/32`, `med>=1` |
| **V2②**（実 EEG `S001 eval` 32 シード） | **PASS** | `INTACT=1533.5` vs `MEM_RESET=431.8`（**`28/32`**, `med=+972.0`）, `YOKED=341.6`（**`31/32`**, `med=+1158.5`） | `>=28/32`, `med>=1` |
| **V2③**（人間対話シナリオ 36q 固定分母） | **PASS** | `INTACT=36/36 (100.0%)` vs `MEM_RESET=1/36 (2.8%)`（`gap=+97.2pt`, `joint_alive_q=3 [I=3, M=1]`）, `alive I=2304 M=456 Y=538`, `ood=34`, `brake_idles=0`, `untouched_diff=0` | `>=90%`, `gap>=30pt`, `alive>=2x`, `ood>=1`, `brake=0` |
| **V3**（通訳一方向隔離・DOM 安全） | **PASS** | `static_tr=0`, `static_ui_srv=0`, `det_digest_eq=true`, `adv_digest_eq=true`, `guard_hits=0` | 全違反 0・完全一致 |
| **V4**（ライセンス隔離・HTTP E2E） | **FAIL** | **`repo_taint=30`**, `http_e2e=ALL_7_OK_AND_7_REJECTIONS_INVARIANT` | `repo_taint=0`, HTTP 全通過 |

### 2.1 事前点予測との照合（誠実開示）
- 合成 32 シード: 予測 `32/32` (`med=1500`) → 実測 `32/32` (`med=1951.0` / `2036.0`) **的中**。
- 実 EEG `S001 eval` 32 シード: 予測 `vs MEM_RESET 31/32` (`med=800`) → 実測 **`28/32`**（閾値 `>=28/32` ギリギリ通過、`med=972.0`）、`vs YOKED` 予測 `31/32` → 実測 **`31/32`**（`med=1158.5`）。
- 人間対話シナリオ: 予測 `INTACT 100%` / `MEM_RESET 50%` → 実測 `INTACT 100.0% (36/36)` / `MEM_RESET 2.8% (1/36)`（`MEM_RESET` が 456 歩で早期餓死し固定分母 36 件の後半 33 件が未命中になったため；両列生存共通クエリ `joint_alive_q=3` では `INTACT 3/3` vs `MEM_RESET 1/3`）。

---

## 3. `V4 FAIL (repo_taint=30)` の確定原因（読取専用診断）

- `run_ubm_2_verify.jl` の `check_repo_license_isolation` を同一ロジックで読取専用再走査したところ、検出された 30 件は **すべて UBM 以前の旧実験データ `experiments/trm-data/{IR,IRC}/{confirm,explore,train}/all__*.npy`（2026-11-09 作成、`.gitignore:21` により git 追跡外）** であった。
- 一方、以下を別途読取専用で確認済み：
  - `git ls-files`（リポジトリ追跡対象ファイル全体）における禁止拡張子・バンドル名: **0 件**。
  - `experiments/ubm_*/out/` 内における `cc_by_nc_4_0` 文字列: **0 件**。
  - `http_e2e`（正常 7 ルート＋拒否 7 系＋カナリア境界＋`/api/translate` 状態不変）: **全通過（`ALL_7_OK_AND_7_REJECTIONS_INVARIANT`）**。
- **構造原因**: 設計仕様 `D-UBM-2-REALTIME-DEMO.md` §1.4 自体が既存の `.gitignore` 済み旧 TRM 実験データ（`experiments/trm-data/*.npy`）を見落とし、「リポジトリ全体（`.git/` 除外）で `.npy` 0 件」と記載したまま凍結・実装した仕様上の見落とし。

---

## 4. 非変更・規律確認

- `experiments/freeze-ubm-2.txt`（7/7 OK）および既存全 35 凍結（累計 36 凍結 134/134 OK）は一切変更していない。
- `~/bridge-protocol/`・`~/universal-brain/`・`core/`・`rust/`・`formal/`・`experiments/ubm_1b_real_multidim/ubm_1b_core.jl`・`experiments/trm-data/` は一切変更・削除していない。
- 消費シード `882613001..882613032`, `882613101..882613132`, `882613099` は再利用禁止。
- `phenomenal_claim = :not_certified` 固定。
