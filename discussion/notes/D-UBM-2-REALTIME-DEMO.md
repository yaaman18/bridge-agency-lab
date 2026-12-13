# D-UBM-2-REALTIME-DEMO.md — 暫定ゴール第 4 段階 `UBM-2` 設計仕様（ローカル Mac ブラウザ・リアルタイム 3 カラム可視化デモ）

- 版: r1.2（2026-12-12、3 社並列 D-round 2 往復合意・全指摘反映済み）
- 対象ブランチ: `feat/ubm-route12`（`UBM-1b` 完了コミット `88db7e3` の直後）
- 対象フォルダ: `experiments/ubm_2_realtime_demo/`（完全隔離。`~/bridge-protocol/`・`core/`・`rust/`・`formal/`・既存全 35 凍結ファイル 127/127・`experiments/ubm_1b_real_multidim/ubm_1b_core.jl` は 1 バイトも変更しない）
- `phenomenal_claim = :not_certified` 固定（UI・API・通訳・ログの全層で固定出力し、意識・クオリア・感情・主観体験を示唆する表現を一切禁止する）

---

## 0. 目的と主張範囲（誠実境界）

`UBM-2` はロードマップ `#111` の暫定ゴール到達点として、以下の **1 つのローカル実行デモ** を提供する：

1. **実機 UBM 埋め込み（隔離済み `UBM-1b` 評価バンドルの固定 SHA-256 読込）＋合成 EEG フォールバック＋人間からのリアルタイム入力** に対し、凍結済み `UBM1bCore`（厳密 `Int64` 保存則・多時間スケール代謝記憶）を **1 バイト無変更で再利用** して駆動する。
2. ブラウザ画面上で **3 カラム並列ライブ比較**（**`INTACT`** vs **`MEM_RESET`** vs **`YOKED`**）を行い、エネルギー残量・短中長期記憶トレース（`fast / mid / slow`）・採餌行動と命中率・エネルギー保存則誤差（`cons_err = 0`）をリアルタイム可視化する。
3. **厳格な一方向・読み取り専用通訳（`UBM2Translator`）** を併設し、観測テレメトリの不変スナップショットのみから検証済み定型日本語サマリーを生成する（ネットワーク通信・外部 LLM 呼び出しゼロ）。通訳出力はコア状態・入力・行動・待ち行列へ一切戻らない。

**主張しないこと**: `UBM-2` は視覚化・対話実験・システム統合の実証であり、新規の学習則・クロス被験者汎化・記号創発・現象的意識を主張しない。実 EEG 再生時は `UBM-1b` の既知結果（`S001 eval 23/30 = 76.7%`, `S002 36/54 = 66.7%`, `OOD_triggers = 0`）を隠さず UI 内に併記する。また実 EEG 32 シード比較は同一 30 窓からの 32 通りの再抽選系列であり、32 名の独立被験者ではないことを明記する。

---

## 1. アーキテクチャとファイル構成

純 Julia 標準ライブラリ（`Sockets`, `SHA`, `TOML`, `Dates`, `Statistics`, `Random` は不使用・全乱数は `UBM1bCore.SplitMix64` のみ）＋単一 HTML/CSS/Canvas UI（外部 CDN・npm・ビルド工程ゼロ、完全オフライン動作）：

```text
experiments/ubm_2_realtime_demo/
  ubm_2_predictions.toml   # 事前予測・点予測・FAIL 読解・検証ゲート・シード帯（凍結対象）
  ubm_2_engine.jl          # 3 カラム同期ステップエンジン（ubm_1b_core.jl を無変更 include）
  ubm_2_translator.jl      # 厳格一方向・読み取り専用通訳モジュール（検証済み定型文のみ、外部通信ゼロ）
  ubm_2_server.jl          # 127.0.0.1 限定ローカル HTTP/JSON サーバ（Host/Origin/Token/JSON 検証）
  run_ubm_2_verify.jl      # 検証ランナー（--mode unit | verify）
  ui/index.html            # 単一ファイル 3 カラムリアルタイム可視化 UI（textContent 専用・DOM 安全）
  dev_log.md               # 実行ログ（凍結対象外）
  out/                     # unit/verify テキスト出力（凍結対象外）
```

### 1.1 `UBM1bCore` 無変更継承と 3 カラム因果契約
- `ubm_2_engine.jl` は `../ubm_1b_real_multidim/ubm_1b_core.jl` をそのまま `include` し、`freeze-ubm-1b.txt` 記載の SHA-256（`85da45c49a0063ec90d9566e348fa8f5ddfa5c42a8b49801f4ee5a46eaf1955a`）と一致することを起動検証で確認する。
- 3 カラム設定（事前検証 `verify` は `use_brake = false` に固定。UI 上でリセット時に `use_brake = true` へ切り替えた場合は画面上部に **`UNVERIFIED_UI_MODE (brake=ON)`** バッジを明示表示する）：
  - **Column 1 (`INTACT`)**: `AueConfig(; mode=:normal, feat_mode=:full, use_brake=use_brake)` — アクティブ観測 `frames[t]` を受領。
  - **Column 2 (`MEM_RESET`)**: `AueConfig(; mode=:mem_reset, feat_mode=:full, use_brake=use_brake)` — `INTACT` と同一の `frames[t]` を受領し毎歩 `h` を消去。
  - **Column 3 (`YOKED`)**: `AueConfig(; mode=:normal, feat_mode=:full, use_brake=use_brake)` — **観測トークンのみ**独立シード（`seed + 1_000_000`）の `yoked_frames[t]` から受領し、行動確定後（`step_env_feedback!`）の採点とエネルギー収支のみ共通のアクティブ環境真値 `truth[t]` を使用する。
- **リーク禁止検査（P2）**: `YOKED`（および `INTACT`/`MEM_RESET`）の現在歩観測と直前状態を固定し、現在歩の `truth[t].y_true` だけを `0 <-> 1` 反転したとき、`step_aue_action!` の返却行動 `act` が 100% 不変であることを単体テストで検証する。
- **V1 バッチ一致の契約**: エンジンは実際に適用した `applied_frames[1..t]`・`applied_yoked_frames[1..t]`・`applied_truth[1..t]` を記録し、人間介入後であっても `UBM1bCore.run_episode(applied_frames, applied_truth, cfg)`（および `YOKED` の `applied_yoked_frames, applied_truth`）とステップ単位でビット完全一致（`diff == 0`）であることを検証する。

### 1.2 データソース・固定バンドル SHA-256・人間リアルタイム入力の因果性
4 つのソースモードを提供する：
1. `real_eeg_s001_eval`: リポジトリ外固定パス `/Users/yamaguchimitsuyuki/universal-brain/.venv312/ubm_1b_artifacts/eval_20261212T212734/eval_bundle.json`（固定 SHA-256 `b1e30f8fd08e9d42aacd55abd6ccca0ca82f7641fd61d96b63f5cd7e5da638e0`）の `eval` プール（30 窓）を読み取り専用参照。
   - `--mode verify` ではバンドル不在または SHA 不一致で **即 FAIL（skip 禁止）**。
   - ライブサーバ（`ubm_2_server.jl`）起動時に他環境等で不在の場合のみ、`synthetic_fallback` モードで起動し UI 上に明示バナーを表示する。
2. `real_eeg_s002` / `real_eeg_s001_dev`: 同一固定 SHA-256 バンドルの `s002`（54 窓）または `calib`（18 窓）を読み取り専用参照。
3. `synthetic`: `UBM1bCore` 互換の決定論合成プール（`p_err = 0.12`, 連続マージン `feat_4 ∈ [180, 480]`, 直交残差 `|feat_5..7| <= 200`）。
4. `human_interactive`: 人間のリアルタイム操作で次未開始ブロックへキューを差し込む対話モード（`real_eeg_*` / `synthetic` 再生中も同様に次未開始ブロックへの差し込みを受付）。

#### 人間入力の正確な因果境界・重複規則・暗期間記憶の意味
- `t ∈ 0..2304` を **完了歩数**（エピソード終端は `t == 2304` で停止し、明示 `POST /api/reset` で新エピソード開始）とする。
- 次未開始ブロック番号を **`next_block(t) = cld(t, 72) + 1`**（`= (t + 71) ÷ 72 + 1`）と厳密定義する：
  - `t = 0 → 1`、`t = 1..72 → 2`（`t=71 → 2`, `t=72 → 2`）、`t = 73 → 3`、`t = 2232 → 32`、`t = 2233..2304 → 33`（`> N_BLOCKS = 32` のため **HTTP 409 `block_out_of_range` で拒否し待ち行列不変**）。
- **尺度選択と重複上書き規則**:
  - `scale ∈ {"all", "fast", "mid", "slow"}`。待ち行列は `(block::Int, scale_idx::Int) => HumanCue` のマップとする（`scale == "all"` は `(b,1),(b,2),(b,3)` すべてへ登録、単一尺度指定は該当 `scale_idx` のみを登録し **対象外尺度はベース系列のまま 1 ビットも変更しない**）。
  - 同一 `(block, scale_idx)` へ複数回入力が来た場合は **後着上書き（last-write-wins）** とし、受信順の監査カウンタ `seq` を記録する。
  - 適用タイミングは厳密に **`step!` がブロック `b` の先頭歩 `t_step = 72*(b-1) + 1` に入る直前** とし、現在進行中ブロックおよび過去ブロックの `frames` / `truth` は絶対に書き換えない。
- **暗期間記憶テストとしての人間入力の正しい解釈**:
  - `UBM1bCore` では、キューは `FAST_CUE=(22,)`, `MID_CUE=(40,)`, `SLOW_CUE=(7,8)` にのみ出現し、クエリ歩 `FAST_Q=24`（暗期間 2 歩）, `MID_Q=52`（暗期間 12 歩）, `SLOW_Q=72`（暗期間 64 歩）には **`tk[1] == 0, tk[2] == 0`（手掛かりゼロ）** が与えられる。
  - したがって人間が環境レジーム `regime ∈ {0, 1}` と手掛かり強度 `margin ∈ 64..512`（および任意 `ood_spike::Bool`）を注入しても、**クエリ歩には正解情報が存在しない**。`MEM_RESET` は毎歩 `h` を消去するため暗期間で手掛かりを忘れクエリ歩では `h=(0,0)` の同点規則（常に `FORAGE_0`）へ落ち、交互レジーム `0/1` に対する命中率は約 `0.50` にとどまる一方、`INTACT` のみが多時間スケール記憶 `h[fast/mid/slow]` で暗期間を保持して高命中率を維持できる。
  - **V2③（人間対話シナリオ）の凍結スケジュール**（`human_scenario_seed = 882613099`）:
    - 16 個の偶数ブロック `b ∈ {2,4,6,8,10,12,14,16,18,20,22,24,26,28,30,32}` に対し、各ブロック開始直前（`t = 72*(b-1)`）に交互レジーム `regime = (b ÷ 2) % 2`（計 8 回 `0`、8 回 `1`）、`margin = 320` を注入する。
    - 尺度指定: `b ∈ {2,4}` は `scale = "fast"` のみ、`b ∈ {6,8}` は `scale = "mid"` のみ、`b ∈ {10,12}` は `scale = "slow"` のみ（対象外 2 尺度の完全不変性を検査）、`b ∈ {14,16,...,32}` は `scale = "all"`（計 `2+2+2 + 10*3 = 36` 個の注入クエリ）。
    - OOD スパイク: `b ∈ {6, 14, 22, 30}` で `ood_spike = true`（`feat5=feat6=feat7=1200`, `ood_l1 = 3600 > 3000`）。
    - 分母固定（厳密 `36` 件）: 両列とも死亡後の予定クエリは未命中扱いとし `命中数 / 36` で採点する（`INTACT` 命中率 `>= 0.90` かつ `INTACT - MEM_RESET >= 0.30`）。併せて暗期間の記憶差を生存差と区別するため、**両列が生存して迎えた共通注入クエリの件数と命中数（`joint_alive_queries`, `intact_joint_hits`, `mem_reset_joint_hits`）** を併記する。さらに `INTACT.alive_steps >= 2 * MEM_RESET.alive_steps` かつ `>= 2 * YOKED.alive_steps`、`ood_triggers >= 1`、`brake_idles == 0`（OOD 検出数と制動回数を別欄記録）。

### 1.3 厳格一方向・読み取り専用通訳（`ubm_2_translator.jl`）
- **完全オフライン・検証済み定型文のみ**:
  - `UBM-2` の凍結範囲では外部 HTTP / Ollama 呼出を **実装しない（ネットワーク・サブプロセス・ファイル I/O ゼロ）**。これにより SSRF・自由文による現象的主張言い換え抜け・CC BY-NC データの外部送信リスクを構造的にゼロにする。
  - 将来的なローカル LLM 連携は `UBM-2` 完了後の別提案として分離し、UI には `READ-ONLY DETERMINISTIC TELEMETRY (NETWORK=OFF)` を明示する。
- **厳格なモジュール分離と静的監査（V3）**:
  - `UBM2Translator` は値コピー構造体 `TelemetrySnapshot` のみを受け取り、検証済み日本語定型文とメタデータ（`phenomenal_claim = "not_certified"`, `read_only = true`, `mode = "deterministic_readonly"`）を返す。
  - 静的監査で `ubm_2_translator.jl` 内に `AueState`, `Pools`, `DemoSession`, `step_aue_action!`, `step_env_feedback!`, `UBM1bCore`, `UBM2Engine`, `Main.`, `@eval`, `Core.eval`, `eval(`, `getfield`, `setfield!`, `include(`, `ccall`, `unsafe_`, `Random`, `Sockets`, `Downloads`, `run(`, `open(` が **0 件** であることを強制検査する。
- **遅延影響を含む実行時ビット不変性（V3）**:
  - セッション全体の完全ダイジェスト `session_digest(sess)`（全 3 カラムの `h`, `noise_ema`, `pred_err`, `pools`, `alive`, `alive_steps`, `t`, `ood_triggers`, `mem_cost_total` ＋ 待ち行列 `pending_human_cues` ＋ `applied_frames/yoked/truth` ＋ `seq`）を定義。
  - 216 歩（3 ブロック）の間 **毎歩** 通訳を呼び出し（OFF vs 決定的 ON vs 敵対的モック通訳）、さらにその後 **72 歩以上前進** して全歩の `actions / E_traj / session_digest` 差が **厳密 0** であることを検証する。
- **現象的主張ガード＋DOM XSS 防止**:
  - 決定的テンプレート出力も含め全通訳出力に対し、日本語・英語双方の禁止語句正規表現（`意識|クオリア|感情|痛み|苦しみ|喜び|感じ|気持ち|意志|主観|心[がをは]|conscious|qualia|feel|pain|emotion|sentient|subjective|mind`）を検査し、検出時は安全定型エラーへ置換（`verify` では検出 0 件が必須）。
  - `ui/index.html` では通訳出力・ログ描画に `innerHTML` を一切使わず **`textContent` のみ** を使用することを静的監査で検証する。

### 1.4 ローカル HTTP サーバとセキュリティ・ライセンス隔離（V4）
- **バインド＆HTTP セキュリティ**:
  - `Sockets.localhost` (`127.0.0.1`) のみにバインド。
  - 全リクエストで `Host` ヘッダが `127.0.0.1:<port>` または `localhost:<port>` と完全一致することを検証（不一致は `403 Forbidden`）。
  - 起動ごとに暗号学的強度を持つランダムトークン（`SHA.sha256` ベース、32 桁 hex）を生成し、`GET /` で配信する `ui/index.html` の `<meta name="ubm2-token" content="...">` に埋め込む（HTTP レスポンスに `Access-Control-Allow-Origin` は一切出さない）。
  - 全 `POST` エンドポイント（`/api/step`, `/api/reset`, `/api/human_input`, `/api/translate`）で以下を必須検証し、1 つでも違反すれば **`403` または `415`/`413` を返してセッション状態を 1 ビットも変更しない**：
    1. `Host` が `127.0.0.1:<port>` または `localhost:<port>`
    2. `Content-Type` が `application/json`（パラメータ許容）
    3. `X-UBM2-Token` がサーバトークンと一致
    4. `Origin` ヘッダを **必須** とし、`http://127.0.0.1:<port>` または `http://localhost:<port>` と完全一致すること（欠落・別オリジンとも HTTP `403` 拒否）
    5. ボディサイズ `<= 16384` バイト（超過は `413`）
  - `GET` は固定 3 ルート（`/`, `/api/health`, `/api/state`）のみ許可し、任意のファイルパス参照は一切行わない。
- **ライセンス隔離・カナリア検査（V4）**:
  - リポジトリ全体（`.git/` 除外）で拡張子（`.edf`, `.safetensors`, `.npy`, `.npz`, `.pt`, `.pth`, `.ckpt`, `embedding_table*.bin`, `*_bundle.json`）が 0 件、かつ `experiments/ubm_2_realtime_demo/` および `experiments/ubm_*/out/` に `cc_by_nc_4_0` 文字列・128 次元ベクトル・生 EEG 配列が 0 件であることを検証。
  - **カナリア検査（`NEG_LICENSE`）**: 模擬バンドルにカナリア識別文字列 `"CANARY_CC_BY_NC_9917"` を埋め込み、(a) リネーム済みファイルであっても走査器が検出すること、(b) HTTP API 応答（`/api/health`, `/api/state`, `/api/step`, `/api/translate`）および通訳出力にカナリア文字列と許可外キー（raw embedding/edf 等）が 0 件であることを検証する。

---

## 2. 事前登録の点予測・合格ゲート・FAIL 読解

### 2.1 勝敗定義（全比較共通）
- 主指標: `alive_steps`（`INTACT.alive_steps > CTRL.alive_steps` を厳密 1 勝、同点 `==` は 0 勝）。
- 併記統計: 対ごとの差の中央値 `median(INTACT.alive_steps - CTRL.alive_steps)`（`>= 1` 必須）、平均生存歩数、尺度別命中率。
- 根拠: `UBM-1b` 封印 `eval` 実測では `MULTIDIM_NO_BRAKE` が `mean_alive = 1388.6`、`MEM_RESET` が `~460`、`YOKED_IND` が `~410` であったため、`real_eeg` 32 シードでの `INTACT` 勝ち数は `30〜32/32`（閾値 `>= 28/32`）、`synthetic` 32 シードでは `32/32`（閾値 `>= 30/32`）と予測する。

### 2.2 合格ゲート（V1〜V4 全 AND・緩和ゼロ）と FAIL 時の読解
- **V1（物理・保存則・バッチ一致・真値非リーク）**: `ubm_1b_core.jl` SHA 一致、`cons_err_max == 0`, `neg_pool == 0`, バッチ一致 `diff == 0`（全モード＋人間介入）、真値反転非リーク `0`。
  - *FAIL 読解*: `UBM-2` エンジンのステップ順序または人間介入ログ記録に実装バグあり。デモ公開不可・原因修正して再検証。
- **V2（3 カラム分離・人間対話応答）**:
  - 合成 32 シード（`882613001..882613032`）: `vs MEM_RESET >= 30/32`（中央値差 `>= 1`）かつ `vs YOKED >= 30/32`（中央値差 `>= 1`）。
  - 実 EEG `S001 eval` 32 シード（`882613101..882613132`、固定 SHA バンドル必須）: `vs MEM_RESET >= 28/32`（中央値差 `>= 1`）かつ `vs YOKED >= 28/32`（中央値差 `>= 1`）。
  - 人間対話シナリオ（`882613099`）: 固定分母 36 件（死亡後未命中扱い）で `INTACT` 命中率 `>= 0.90`、かつ `INTACT - MEM_RESET` 命中率差 `>= 0.30`（両列生存共通クエリ件数・命中数を併記）、対象外尺度ビット完全不変、`INTACT.alive_steps >= 2.0 * MEM_RESET.alive_steps` かつ `>= 2.0 * YOKED.alive_steps`、`ood_triggers >= 1`、`brake_idles == 0`。
  - *FAIL 読解*: 実 EEG 分離未達なら `S001 eval` 窓精度（76.7%）下で記憶維持費が利得を上回ったことを意味し、デモの「実 EEG での生存優位」主張を取り下げる。
- **V3（通訳一方向隔離・DOM 安全・現象的主張ガード）**: 静的違反 `0`、`ui/index.html` `innerHTML` `0`、遅延影響込み実行時ビット差 `== 0`、現象的主張語句ヒット `0`。
  - *FAIL 読解*: 通訳境界の漏洩あり。デモ公開不可。
- **V4（ライセンス隔離・HTTP セキュリティ・E2E）**: リポジトリ内 CC BY-NC 汚染 `0`、カナリア漏洩 `0`、正常系 7 ルート HTTP `200`、拒否系（悪意 `Host`・別 `Origin`・不正トークン・終端超過 `409`）すべて期待コード返却＋状態ハッシュ完全不変、`/api/translate` 前後の状態ハッシュ完全一致。
  - *FAIL 読解*: セキュリティまたはライセンス境界の欠陥。修正までデモ起動不可。

### 2.3 必須単体テスト＆陰性対照（`--mode unit`）
1. `next_block` 境界 7 点（`t = 0, 71, 72, 73, 2232, 2233, 2304` → `1, 2, 2, 3, 32, 409, 409`）＋進行中ブロック非改変（`NEG_CAUSAL`）＋重複後着上書き＋単一尺度指定時の他尺度不変。
2. `YOKED`（および全 3 カラム）真値反転非リーク（`step_aue_action!` 行動不変）。
3. `NEG_CONS`: `tamper_cons_at = 50` で `V1` が確実に FAIL。
4. `NEG_FEEDBACK`: 敵対的通訳が次ブロック待ち行列または `h` を 1 だけ変える擬似バグを注入したとき、`V3` 遅延再生検査が確実に FAIL。
5. `NEG_PHENOM`: 日本語（`"意識を持った"`）および英語（`"it feels pain"`）の禁止語句で `V3` ガードが確実に検出・置換。
6. `NEG_LICENSE`: 拡張子偽装（`.txt` にリネーム）＋カナリア文字列入りのダミーファイルを一時走査対象へ置いたとき `V4` 走査器が確実に FAIL。
7. `NEG_HTTP`: 悪意 `Host`（`evil.example:8765`）・別 `Origin`（`http://evil.example`）・不正 `X-UBM2-Token`・非 JSON `Content-Type`・超過ボディ（>16KiB）がそれぞれ `403`/`415`/`413` で拒否され、`session_digest` が 1 ビットも変わらないこと。
