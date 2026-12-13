# D-UBM-2r2-REALTIME-DEMO.md — 暫定ゴール第 4 段階 `UBM-2r2` 最小仕様改訂（`V4` ライセンス走査境界の厳密化＋新規未使用シード帯再検証）

- 版: r2.0（2026-12-13、承認 `#115` に基づく `D-UBM-2-REALTIME-DEMO.md` r1.2 からの最小差分仕様）
- 対象ブランチ: `feat/ubm-route12`（`UBM-1b` コミット `88db7e3` の上、`UBM-2` r1 `V4 FAIL` 正式閉鎖後）
- 対象フォルダ: `experiments/ubm_2r2_realtime_demo/`（完全隔離。`experiments/ubm_2_realtime_demo/`・`experiments/freeze-ubm-2.txt`・`experiments/trm-data/`・`~/bridge-protocol/`・`~/universal-brain/`・`core/`・`rust/`・`formal/`・既存全 36 凍結ファイル 134/134 は 1 バイトも変更・削除しない）
- `phenomenal_claim = :not_certified` 固定（UI・API・通訳・ログの全層で固定出力）。

---

## 0. `UBM-2` r1 の正式閉鎖と改訂理由（事実の記録）

`UBM-2` r1（`experiments/freeze-ubm-2.txt` 7/7 OK、`experiments/ubm_2_realtime_demo/out/verify.out`）は `FREEZE / BUNDLE / V1 / V2 / V3 / V4(http_e2e)` をすべて通過した一方、`V4` のリポジトリ走査で `repo_taint = 30` を検出し `VERDICT: UBM_2_FAIL [failed: V4]` として安全停止した（消費シード `882613001..032`, `882613101..132`, `882613099` は再利用禁止）。

読取専用診断により、検出 30 件はすべて UBM 以前の旧 TRM 実験データ `experiments/trm-data/{IR,IRC}/{confirm,explore,train}/all__*.npy`（2026-11-09 作成、`.gitignore:21` で git 追跡外）であり、`git ls-files` 追跡対象および `experiments/ubm_*` 内の汚染は 0 件であった。これは `D-UBM-2-REALTIME-DEMO.md` r1.2 §1.4 が既存の `.gitignore` 済み旧 TRM データを見落とした仕様上の不備である。

よって `UBM-2` r1 は `V4 FAIL` としてそのまま凍結保存・正式閉鎖し、本版 `UBM-2r2` で **`V4` のリポジトリ走査対象のみを厳密再定義** し、**完全未使用の新規シード帯** で再凍結・1 回限り再検証を行う。

---

## 1. 1 バイト無変更継承ファイル（SHA-256 固定・凍結対象）

`UBM-2r2` は以下の 5 ファイルを **1 バイトも変更せずそのまま継承** し、`experiments/freeze-ubm-2r2.txt`（厳密 8 行）に SHA-256 を固定して実行時にも検証する：

1. `experiments/ubm_1b_real_multidim/ubm_1b_core.jl` (`85da45c49a0063ec90d9566e348fa8f5ddfa5c42a8b49801f4ee5a46eaf1955a`)
2. `experiments/ubm_2_realtime_demo/ubm_2_engine.jl` (`e680ff1412566b6b4fc507fe429c15d24b482228636bc38396399703aacde1fe`)
3. `experiments/ubm_2_realtime_demo/ubm_2_translator.jl` (`d311ad930de8405f42f6800f27587ace5194478bf47730ebf48a8125008eb78c`)
4. `experiments/ubm_2_realtime_demo/ubm_2_server.jl` (`e9f12058e9eb9e1e7c6b6b2a2cb9727fab6872d2a68b8e7ddef5ca5052c43675`)
5. `experiments/ubm_2_realtime_demo/ui/index.html` (`96455b94e13536da0485b3bf0f45cfac0c829fcaf8d48d324e1a634a94621e3d`)

`UBM-2r2` が新設するファイルは以下のみ：
```text
experiments/ubm_2r2_realtime_demo/
  ubm_2r2_predictions.toml   # 事前予測・新シード帯・全ゲート仕様（凍結対象）
  run_ubm_2r2_verify.jl      # 検証ランナー（--mode unit | verify、凍結対象）
  dev_log.md                 # 実行ログ（凍結対象外）
  out/                       # unit/verify 出力（凍結対象外）
```

---

## 2. `V4` ライセンス隔離走査の厳密定義（r1.2 §1.4 からの唯一の仕様改訂）

`V4` は以下の 4 層すべてを AND で検証する（緩和ゼロ、追跡対象検査の追加により実質強化）：

1. **追跡対象ファイル全走査（`git ls-files`）**:
   - リポジトリの全 git 追跡ファイルに対し、禁止拡張子（`.edf`, `.safetensors`, `.npy`, `.npz`, `.pt`, `.pth`, `.ckpt`）および禁止ファイル名（`embedding_table*.bin`, `*_bundle.json`）が **0 件** であること（`git` 実行失敗時は即 FAIL）。
2. **作業ツリー全走査（既存旧 TRM `.npy` のみピンポイント明示除外）**:
   - リポジトリ全体（`.git/` 除外）をファイルシステム走査し、禁止拡張子・禁止ファイル名を検出する。
   - 例外は **「相対パスが `experiments/trm-data/` で始まり、かつ拡張子が `.npy` であるファイル」のみ**（2026-11-09 作成・`.gitignore:21` の旧 TRM データ 30 件）に厳密限定する。
   - したがって、`experiments/trm-data/` 内であっても `.edf` / `.safetensors` / `*_bundle.json` / `embedding_table*.bin` 等は除外せず検出する。また、`experiments/ubm_*` 配下は `.npy` を含め **一切除外せず全走査**（`.gitignore` 対象であっても検出）する。
3. **内容・カナリア走査**:
   - `experiments/ubm_*/out/` および `experiments/ubm_2r2_realtime_demo/out/` に `cc_by_nc_4_0` 文字列およびカナリア文字列（`CANARY_CC_BY_NC_9917`）が **0 件** であること。
4. **HTTP セキュリティ・カナリア E2E**:
   - r1.2 と 100% 同一（正常系 7 ルート HTTP `200`、拒否系 7 系統［`NEG_HOST`, `NEG_ORIGIN`, `NEG_MISSING_ORIGIN`, `NEG_TOKEN`, `NEG_CT`, `NEG_BODY_CAP`, `NEG_404`］＋終端超過 `409` すべて期待コード返却＆`session_digest` 完全不変、`/api/translate` 前後の `session_digest` 完全一致、API 応答の禁止キー・カナリア 0 件）。

### 2.1 `U5` 陰性対照の強化（`--mode unit`）
1. **U5a（拡張子偽装＋カナリア）**: 一時ディレクトリに `innocent_renamed.txt`（カナリア入り）と `sneaky.edf` を置いたとき厳密に 2 件検出。
2. **U5b（ピンポイント除外境界）**: 一時ディレクトリに以下の 3 ファイルを置いたとき、厳密に **2 件のみ** 検出すること：
   - `experiments/trm-data/IR/train/all__inputs.npy` → 許可除外（0 件）
   - `experiments/trm-data/IR/train/sneaky.edf` → 除外されず検出（1 件）
   - `experiments/ubm_fake/leak.npy` → UBM 配下のため除外されず検出（1 件）
3. **U5c（厳密 8 行凍結照合）**: 正規 8 行を受理し、空行付き 9 行・不足 7 行を確実に拒否すること。

---

## 3. 新規未使用シード帯・事前点予測・合格ゲート（緩和ゼロ）

- **新規未使用シード帯**（`rg` 0 ヒット確認済み、`UBM-2` r1 の `882613001..032` / `882613101..132` / `882613099` は一切使用しない）：
  - 合成 32 本: `882613201..882613232`
  - 実 EEG `S001 eval` 32 本: `882613301..882613332`（同一 30 窓からの 32 通り再抽選系列。32 名の独立被験者ではない）
  - 人間対話シナリオ 1 本: `882613299`（スケジュールは r1.2 と同一：16 偶数ブロック・全 36 注入クエリ・4 ブロック OOD スパイク）
- **合格ゲート（V1〜V4 全 AND・r1.2 から緩和ゼロ）**:
  - **FREEZE**: `experiments/freeze-ubm-2r2.txt` 厳密 8 行完全一致。
  - **BUNDLE**: 固定パス `/Users/yamaguchimitsuyuki/universal-brain/.venv312/ubm_1b_artifacts/eval_20261212T212734/eval_bundle.json`（SHA-256 `b1e30f8fd08e9d42aacd55abd6ccca0ca82f7641fd61d96b63f5cd7e5da638e0`）必須。
  - **V1**: 無変更継承 5 ファイル SHA 一致、`cons_err_max == 0`、`neg_pool == 0`、`batch_diff == 0`。
  - **V2**: 合成 `vs MEM_RESET >= 30/32` & `vs YOKED >= 30/32`（`med >= 1`）、実 EEG `S001 eval` `vs MEM_RESET >= 28/32` & `vs YOKED >= 28/32`（`med >= 1`）、人間対話 36q 固定分母 `INTACT >= 0.90` & `INTACT - MEM_RESET >= 0.30`（`joint_alive_q` 併記）& `alive >= 2.0x` & `ood_triggers >= 1` & `brake_idles == 0` & `untouched_scale_diffs == 0`。
  - **V3**: 静的違反 `0`、`ui/index.html` `innerHTML` `0`、遅延影響込みビット差 `0`、現象的主張語句ヒット `0`。
  - **V4**: `git ls-files` 違反 `0`、作業ツリー走査違反 `0`（`experiments/trm-data/**/*.npy` のみ限定除外）、`out/` 汚染 `0`、HTTP E2E 正常 7 ルート＋拒否 7 系＋`409` 全通過＆状態不変。
- **反証条件・停止規律**:
  - `V1〜V4` のいずれか 1 つでも未達なら `VERDICT: UBM_2_R2_FAIL [failed: ...]` で即停止し、ローカルデモを起動しない。特に新シード帯の実 EEG 32 本で `vs MEM_RESET < 28/32` または `vs YOKED < 28/32` となれば「実 EEG での 32 シード生存分離」主張を取り下げる。
  - 全関門通過（`VERDICT: UBM_2_R2_PASS`）時のみ、`julia experiments/ubm_2_realtime_demo/ubm_2_server.jl --port 8765` を `127.0.0.1:8765` 限定で起動する。
