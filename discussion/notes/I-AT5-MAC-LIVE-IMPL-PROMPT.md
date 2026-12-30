# Stage AT5-REAL Phase B（`experiments/at5_mac_live/`）隔離実装依頼（`claude-lab` I 段・承認 `#161 / #162`）

## 0. 背景と境界（厳守）
- Phase A（`Stage AT5-REAL r2`, `experiments/freeze-at5-r2-real-core.txt`）は `DEV 10/10 PASS (18/18)` → **完全未見 `EVAL 73168401..72` `10/10 PASS (16/18)`** を突破し、コア同一性 `U8`（SHA-256 = `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22`）も検証済み。
- **作成・編集してよいのは `experiments/at5_mac_live/` 配下のみ**（以下のファイル群を作成）。
- **絶対に変更しないもの**:
  - `experiments/at5_r2_real_core/at5_real_core.jl` および既存全 **35 正規凍結マニフェスト**（177 項目）と `~/bridge-protocol/` は 1 バイトも変更しない。
  - 外部パッケージの追加インストールは不要（Julia 標準ライブラリ `Sockets, SHA, Dates, Printf, Random` のみ + Python3 標準ライブラリのみ + 外部 CDN ゼロの単一 HTML/JS）。
  - `phenomenal_claim = :not_certified` 固定、用語は「運用中の重み更新（連続学習）」。通訳は厳格な一方向・読取専用（コア状態へ一切書き戻さない）。

## 1. 作成するファイル（`experiments/at5_mac_live/`）

### (1) `experiments/at5_mac_live/at5_mac_server.jl`
ローカル限定（`127.0.0.1:8768` 既定、`--port` で変更可）の実時間 HTTP/JSON サーバ＋自律検証＋JSONL リプレイ CLI。
- **起動時の認証コア単一読込＆SHA-256 厳密照合（必須）**:
  - `experiments/freeze-at5-r2-real-core.txt` を単一 `read` し、`experiments/at5_r2_real_core/at5_real_core.jl` の凍結 SHA-256（期待値 `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22`）と一致することを確認。
  - `experiments/at5_r2_real_core/at5_real_core.jl` を単一 `read` したバイト列 `CORE_BYTES` の SHA-256 を照合し、一致確認後に **まさにその `CORE_BYTES` を `include_string` して `AT5RealCore` をロード**する（不一致なら即 `error` 停止）。
  - コアファイルは 1 バイトも改変せず `AT5RealCore.make_agent / step_agent! / state_hash / project_to_core_input` のみを呼ぶ。
- **3 カラム並列稼働（リアルタイム比較）**:
  - 列 1 固定: `:AT5_CORE`
  - 列 2・列 3: UI から選択可能な対照群（既定 `:CURIOSITY_ERR` と `:NAIVE_ONLINE`；切替候補 `:CURIOSITY_ERR, :NAIVE_ONLINE, :RISK_ONLY, :Q_LINEAR_PLUS_I, :FIXED_WEIGHT, :SPLIT_WALLET`［`rho=30`］、`POST /api/reset` で新セッション・明示的別試行として切替・再開始。死亡個体の途中復活は禁止、必ず明示的別試行リスタートのみ）。
- **セキュリティ（`127.0.0.1` 限定、CSRF/Origin/Host/Body 保護）**:
  - `Sockets.listen(ip"127.0.0.1", port)` のみ（外部インタフェースへは絶対バインドしない）。
  - 起動ごとに暗号論的ランダム CSRF トークン（`bytes2hex(rand(RandomDevice(), UInt8, 24))`）を生成し、`GET /` の HTML に埋め込む（`GET /api/state` 等では返さず、同一オリジン配信 HTML 経由のみ）。
  - `Host` ヘッダ検証（`127.0.0.1:<port>` または `localhost:<port>` のみ許可）。
  - 全 `POST` エンドポイントで `Origin` 検証（存在すれば `http://127.0.0.1:<port>` または `http://localhost:<port>` のみ）および `X-AT5-CSRF` ヘッダ一致検証、かつリクエストボディ上限 **16 KB**（超過時は `413 Payload Too Large`、不正 JSON / 範囲外は `400 Bad Request`、トークン不一致は `403 Forbidden`）。
  - ※ ラズパイ Python ブリッジ等ローカル CLI からの直接 POST を可能にするため、`GET /api/session` ではなくサーバ起動時ログまたは `--allow-local-token-file`（任意、既定オフ）等の安全設計、あるいは `rpi_sensor_bridge_template.py` が `GET /` から HTML 内埋め込みトークンを読む（同一マシン `127.0.0.1` のみ接続可）方式にして、ブラウザ CSRF 保護を 100% 維持しつつ Python ブリッジからも 1 コマンドで繋がるようにすること！
- **API エンドポイント（自前軽量 JSON パーサ＆エンコーダ、外部パッケージゼロ）**:
  - `GET /`: `ui/index.html` を CSRF トークン置換して `text/html; charset=utf-8` で返却。
  - `GET /api/status`: サーバ情報・`core_sha256`・`phenomenal_claim = "not_certified"`・現在の 3 群スナップショット・JSONL 録画パス・歩数。
  - `POST /api/step`: `CoreInput` JSON（`dt_ms, wake:[w1,w2], x1:[4], x2:[4], valid:[v1,v2], env_stress, storm_ratio`）を受信 → 3 群それぞれに `step_agent!` を 1 歩実行 → 受信 `CoreInput` と 3 群の `act / state_hash / E_env / E_body / E_diss` をセッション JSONL ファイル（`experiments/at5_mac_live/recordings/session_<timestamp>.jsonl`）へ 1 行追記 → 3 群の詳細テレメトリ＋保存誤差（`E_env + E_body + E_diss - TOTAL_E`）＋一方向読取専用通訳（日本語の短い状態解説、コアには絶対戻さない）を JSON 返却。
  - `POST /api/step_multi`: 任意 $(M \ge 2, d_m \ge 2)$ の `wake_vec, feats_vec, valid_vec, env_stress, storm_ratio` を受け取り、`AT5RealCore.project_to_core_input` 経由で `CoreInput` 化して同様に 3 群実行＆録画（Raspberry Pi 多センサ直結用！）。
  - `POST /api/reset`: 対照 2 群の選択（任意）を受け取り、明示的別試行（新 `session_id`・新 JSONL ファイル）で 3 群を初期化。
- **CLI モード（3 モード）**:
  - `--mode serve [--port 8768]`: 実時間 HTTP サーバ起動（`http://127.0.0.1:8768/`）。
  - `--mode replay <jsonl_path>`: 録画 JSONL を先頭から読み込み、凍結コア `AT5RealCore` を最初から再実行し、**全歩・全 3 群で `act`・`state_hash`・`E_body` が録画時とビット完全一致し、全歩で保存誤差 `0`・非負・不復活であること**を検証して `REPLAY: PASS` / `FAIL` を返す。
  - `--mode verify`: ポート自動選択（または空きポート）で実サーバをタスク起動し、実 HTTP 通信で以下を自律 E2E 検証して終了する：
    1. コア SHA-256 一致確認（`U8` 相当）＋ 1 バイト改変コア拒否反例。
    2. `GET /` 成功・CSRF トークン取得・`phenomenal_claim == "not_certified"` 確認。
    3. CSRF なし / 誤 CSRF / 不正 `Origin` / 16KB 超過ボディの各拒否（403 / 413）確認。
    4. `POST /api/step`（通常随伴・持続 TV・欠測・嵐ショック・枯渇後不復活を含む 40 歩）＋ `POST /api/step_multi`（$M=3, d_m=3$ ラズパイ契約 10 歩）を実行し、全歩で保存誤差 `0`・読取専用通訳の非干渉（通訳生成前後の `state_hash` ビット完全一致）を確認。
    5. 上記セッションで生成された JSONL に対し `--mode replay` 相当の関数を走らせ、全 50 歩 × 3 群で **`state_hash` ビット完全一致・保存誤差 `0`** を確認。
    6. `POST /api/reset` で明示的別試行リスタート後、`state_hash` が初期状態へ戻ることを確認。
    - 全項目通過で **`VERIFY: PASS`**（終了コード 0）。

### (2) `experiments/at5_mac_live/ui/index.html`
外部 CDN・外部 JS ライブラリゼロの単一 HTML/CSS/JS ダッシュボード（見やすく実用的なダーク UI・日本語）：
- **Mac マイク＆カメラ実時間キャプチャ（外部送信 0・ブラウザ内完結）**:
  - 「マイク＆カメラ開始」ボタンで `navigator.mediaDevices.getUserMedia({ audio: true, video: { width: 160, height: 120, facingMode: "user" } })` を取得。
  - **マイク（Modality 1）**: Web Audio `AnalyserNode` (FFT 256) から毎 100 ms（10 Hz）で 4 特徴 `[rms, low, mid, high]` と適応ベースライン超過による 2-bit `wake1 (0..3)` を因果算出（音声生データは外部送信しない）。
  - **カメラ（Modality 2）**: 非表示 `<canvas>`（`64x48`）で前フレーム差分を計算し、`[luma, motion_mag, lr_balance, ud_balance]`（左右・上下の動き重心差）と 2-bit `wake2 (0..3)` を因果算出（映像プレビューをローカル表示、生映像は一切外部送信しない）。
  - マイクのみ／カメラのみ／両方オフ（権限拒否時やテスト時）でも `valid: [v1, v2]` を正確に分離して動作。
- **手動実験・体験パネル（マイク／カメラと併用可・未許可時でも即体験可能）**:
  - 10 Hz 実時間ループの開始／一時停止／1 歩ステップ。
  - テスト信号インジェクションボタン（現実センサに重ねて動作を直感確認できる）：
    - 「随伴パルス（音→4 歩後 視覚右/左）」
    - 「随伴反転トグル（法則を逆転させて運用中の重み更新［連続学習］の再適応を観察）」
    - 「持続 Noisy TV バースト（10 歩連続雑音：AT5_CORE が無視し CURIOSITY_ERR が釘付けになる差を観察）」
    - 「環境嵐ショック（`storm_ratio = 0.62`）」／「負荷ストレス切替（`1.0x / 1.5x`）」
  - 比較対照 2 群のセレクタ ＋「別試行でリスタート（`/api/reset`）」ボタン。
- **3 カラム並列リアルタイム表示（`AT5_CORE` vs 対照 2 群）**:
  - 生存状態・残高 `E_body` バー・厳密保存誤差（常に `0` 表示）・現在行動（`REST / M1聴覚 / M2視覚 / ALL`）・EFE 3 項内訳（`Risk / Salience / Novelty`）・使用スロット `1..6` と各スロットの `p_assoc / g_gain / ‖w‖`・一方向読取専用通訳ログ・録画 JSONL パス・`phenomenal_claim = :not_certified` とコア SHA-256 バッジ常時表示。

### (3) `experiments/at5_mac_live/rpi_sensor_bridge_template.py`
Python3 標準ライブラリ（`urllib.request, json, time, math, argparse, re`）のみ。外部パッケージ依存ゼロ。
- 任意 $(M \ge 2, d_m \ge 2)$ の Raspberry Pi センサ（例：I2C 光センサ・超音波距離・IMU・マイク RMS 等）を `read_sensors()` フック関数 1 箇所を差し替えるだけで `POST /api/step_multi` へ 10 Hz 送信できるテンプレート。
- `--dry-run` モード（合成 3 モダリティ $M=3, d_m=3$ センサ列を標準出力確認）と `--url http://127.0.0.1:8768 --steps 20` モード（実サーバへ `GET /` で CSRF トークン取得 → `POST /api/step_multi` 実行・応答表示）を実装。

### (4) `experiments/at5_mac_live/README.md`
- Mac での起動・体験手順（マイク＆カメラ許可・随伴テスト・TV 回避テスト・JSONL リプレイ検証コマンド）と、Raspberry Pi への移行手順（`rpi_sensor_bridge_template.py` の差し替え箇所・異機種ビット一致は実機接続時に同一 JSONL リプレイで照合すべき未検証事項であること・`phenomenal_claim = :not_certified` の明記）。

## 2. 完了条件（報告内容）
1. 上記 4 ファイルを作成し、`julia experiments/at5_mac_live/at5_mac_server.jl --mode verify` を実行して **`VERIFY: PASS`** を確認。
2. `python3 experiments/at5_mac_live/rpi_sensor_bridge_template.py --dry-run --steps 5` の正常終了を確認。
3. `shasum -a 256 -c experiments/freeze-at5-r2-real-core.txt` が `4/4 OK` であること、既存 35 正規凍結および `~/bridge-protocol/` に一切変更がないことを確認し、簡潔に報告すること。
