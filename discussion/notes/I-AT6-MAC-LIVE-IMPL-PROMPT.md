# Stage AT6 Phase B 実装依頼（`experiments/at6_mac_live/`）

Stage AT6 Phase A（`experiments/at6_persistent_core/`、承認 `#163`、仕様 `discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md` r1.0）は、凍結マニフェスト `experiments/freeze-at6-persistent-core.txt`（4/4 OK、本体 SHA-256 `b98df8d03d1486247713da898c398dc838f43080bcc0460af6ad763571539732`）のもとで **`DEV PASS`（10/10 両側）→ 完全未見 `EVAL PASS`（10/10 両側、`VERDICT: AT6_EVAL_PASS`）** を初回 r1.0 で一発認証した。

仕様 §3 に従い、認証済み凍結コア `experiments/at6_persistent_core/at6_persistent_core.jl` を **1 バイトも改変せず** に Mac マイク・カメラ（および Raspberry Pi センサ）へ直結する Phase B（`experiments/at6_mac_live/`）を実装してほしい。参考実装は既存の `experiments/at5_mac_live/`。

## 0. 厳守境界
- 作成・変更してよいのは **`experiments/at6_mac_live/` 配下のみ**。
- **`experiments/at6_persistent_core/`・`experiments/freeze-at6-persistent-core.txt`・既存 35 凍結・`experiments/at5_*`・`~/bridge-protocol/`・`discussion/` は 1 バイトも変更しない**。
- `git commit` / `git push` / ファイル削除禁止。
- `phenomenal_claim = :not_certified` 固定。用語は「運用中の重み更新（連続学習）」。生命比喩なし。

## 1. 作成する 4 ファイル（`experiments/at6_mac_live/`）

1. **`experiments/at6_mac_live/at6_mac_server.jl`**
   - 凍結コアの単一読込・三者 SHA-256 照合ゲート：
     - `MANIFEST_PATH = joinpath(EXP_DIR, "freeze-at6-persistent-core.txt")`
     - `CORE_REL = "experiments/at6_persistent_core/at6_persistent_core.jl"`
     - `EXPECTED_CORE_SHA = "c5badf2fe1eb55d6bce691df6006a71894ff174196473ec683d90c5a901d6fbc"`
     - マニフェストとコアをそれぞれ 1 回だけ `read` し、マニフェスト記載 SHA・期待 SHA・`sha256(CORE_BYTES)` の 3 者一致を確認した上で、まさにその `CORE_BYTES` を `include_string` する（不一致は即 error で起動拒否）。
     - `using .AT6PersistentCore` とし、呼ぶのは `make_agent / step_agent! / state_hash / project_to_core_input` のみ。ほかは読取専用フィールド参照。
   - モード：
     - `--mode serve [--port 8769]`（既定ポート **`8769`**、`127.0.0.1` 限定バインド）
     - `--mode replay <path/to/session.jsonl>`（全歩・全群で `act / alive / state_hash / E_env / E_body / E_diss / E_info / E_act` ビット一致、保存誤差 0、非負、不復活を確認し `REPLAY: PASS` / `FAIL`）
     - `--mode verify`（空きポートで実サーバ起動し実 HTTP＋リプレイ＋改竄拒否を自己検証、`VERIFY: PASS`）
   - 依存は Julia 標準ライブラリのみ（`Sockets, SHA, Dates, Printf, Random`）。自前軽量 JSON。
   - セキュリティ（`at5_mac_live` と同等の厳格さ）：
     - `127.0.0.1` 限定バインド。
     - 全リクエストで `Host` が `127.0.0.1:<port>` または `localhost:<port>` のみ（403）。
     - 全 `POST` で `Origin`（ある場合）が `http://127.0.0.1:<port>` / `http://localhost:<port>` のみ（403）、`X-AT6-CSRF` が起動ごとの `RandomDevice` 24 バイト hex トークンと一致（403）、本文 `<= 16 KiB`（413）、JSON・範囲不正（400）、拒否時は一切歩を進めない。
     - CSRF トークンは `GET /` の `<meta name="at6-csrf">` にのみ埋め込み、`/api/status` 等の JSON には返さない。
     - HTML 応答に CSP（`default-src 'none'`、応答ごと nonce、`connect-src 'self'`、`frame-ancestors 'none'`）を付与。
   - 3 列比較セッション：
     - 左列：`AT6_CORE` 固定。
     - 中・右列：`CURIOSITY_ERR, SPLIT_WALLET, FIXED_LAG_ONLY, NAIVE_ONLINE, RISK_ONLY, Q_LINEAR_PLUS_I, NO_KLIN, FIXED_WEIGHT` から選択可（既定：`CURIOSITY_ERR` と `SPLIT_WALLET`、`SPLIT_WALLET` は CAL 確定の `rho = 20`）。
     - `/api/status`, `/api/step`, `/api/step_multi`（`2 <= M <= 16, 2 <= d_m <= 64`、JSON 本文 `<= 16 KiB`）, `/api/reset`。
     - 各列の応答 JSON に AT6 固有の読取専用テレメトリを含める：`alive`, `E_body`, `E_env`, `E_diss`, `E_info`, `E_act`, `cons_err`（常に 0）, `idle_eta_sec`（`alive ? div(E_body, 2) : 0`, 1 Hz 静寂換算見込み秒）, `act`, `efe`（Risk / Salience / Novelty）, `win`（`active, open, expire, slot, p`）, `latches`（`m1_armed, m2_armed`）, `slots`（1..6 の `proto_init, p_assoc, g_gain, n_assoc, n_law, w_norm`）, `interp`（一方向読取専用日本語通訳）, `interp_noninterference`（通訳生成前後の `state_hash` ビット一致 Bool）, `state_hash`。
     - セッション共通フィールドとして `any_win_active::Bool`（3 群のいずれかで `win_active == true`）と `phenomenal_claim = "not_certified"` を返す。
     - 宿主停止スリープ偽装は行わない（毎 `/api/step`・`/api/step_multi` で必ず全 3 群を厳密に 1 歩進める）。
   - JSONL 録画（`experiments/at6_mac_live/recordings/`）：
     - 1 行目ヘッダ（`core_sha`, `manifest_sha`, `groups`, `rho`, `phenomenal_claim`, `session_id`）、以後毎歩 `CoreInput`（読取値＋`*_bits` 64-bit hex）と全 3 群の `act / alive / state_hash / E_env / E_body / E_diss / E_info / E_act`。
     - `--mode verify` 実行時は一時ディレクトリ（`mktempdir()`）に録画し、`recordings/` を汚さない。

2. **`experiments/at6_mac_live/ui/index.html`**
   - 単一 HTML/CSS/JS（外部 CDN・外部 URL ゼロ、`nonce="__CSP_NONCE__"` 置換、`<meta name="at6-csrf" content="__AT6_CSRF__">`）。
   - **既定 1 Hz（1000 ms/step）** で平穏無給餌 5 時間常駐をそのまま体感できる設計。手動切替で `1 Hz（既定・常駐）` / `2 Hz` / `10 Hz（高速デモ）` を選択可能。
   - **窓開中（`any_win_active == true`）のクロック間引き禁止**：ループ実行中に `any_win_active === true` のときは、より遅いレートへの変更（または間引き）を即座に適用せず保留し、窓が閉じた直後に適用するガードを実装し、UI 上にも「窓開中（クロック維持）」状態を表示する。静寂時に送信を飛ばすスリープ偽装も一切しない。
   - Mac マイク＆カメラ（WebRTC `getUserMedia`、生音声・生映像はブラウザ外へ送らない）：マイク `[rms, low, mid, high]`・カメラ `[luma, motion_mag, lr_balance, ud_balance]` と因果適応ベースラインからの 2-bit `wake`、`valid` フラグ。
   - 試験信号（現実センサに重ねて送信可能）：
     - **随伴パルス**（遅延 `τ` を `可変 2..6` または固定 `2/4/6` から選択、「随伴反転」トグル付き、自動発生スイッチ付き）
     - **持続 Noisy TV バースト**（6 歩連続 M1、M2 なし）
     - **環境嵐ショック**（次の 1 歩に `storm_ratio = 0.60`）
     - **負荷ストレス**（`env_stress`: `1.0x（平時）` / `6.0x（軽負荷）` / `32.5x（Wave B 負荷）`）
   - 3 列並列カード表示：生存・`E_body`（`SPLIT_WALLET` は `E_info / E_act`）・1 Hz 静寂換算残り見込み時間・保存誤差・行動・EFE 3 項・因果時間窓 `[open..expire]`・立上りラッチ・スロット表 1..6・通訳・`state_hash`・`phenomenal_claim = :not_certified` 明示。

3. **`experiments/at6_mac_live/rpi_sensor_bridge_template.py`**
   - Python3 標準ライブラリのみ（プロキシ無効 `ProxyHandler({})`・リダイレクト全面拒否 `HTTPRedirectHandler` の専用 `Opener`、`127.0.0.1` / `localhost` 以外拒否）。
   - `GET /` から `<meta name="at6-csrf">` を取得して `POST /api/step_multi` へ `X-AT6-CSRF` 付きで送信。
   - `read_sensors(t)` 1 箇所を差し替えるだけで実センサ投入可（`2 <= M <= 16, 2 <= d_m <= 64, <= 16 KiB`、`WakeQuantizer` 付き）。
   - 既定 `--url http://127.0.0.1:8769`、`--hz 1.0`、`--dry-run --steps 5` 対応。

4. **`experiments/at6_mac_live/README.md`**
   - 構成・単一読込 SHA-256 三者照合・Mac 1 Hz 常駐体験手順・試験信号・セキュリティ・`--mode replay` / `--mode verify`・Raspberry Pi ブリッジ・未検証の境界（Mac〜RPi 異機種ビット一致未検証、効果器未検証、Phase B は実演・リプレイ検証であり認証対象外、`phenomenal_claim = :not_certified`）を簡潔正確に記述。

## 2. 完了条件（実装後に自分で確認して報告）
1. `julia experiments/at6_mac_live/at6_mac_server.jl --mode verify` が全項目 **`VERIFY: PASS`**（40 項目以上：コア SHA 一致＋1 バイト改変コア＆改変マニフェスト拒否・セキュリティ全項・1 Hz 平穏歩の厳密 `b=2` 減衰確認・`τ=2` 随伴の `AT6_CORE` vs `FIXED_LAG_ONLY` 動作差確認・`any_win_active` 確認・通訳非干渉・`step_multi`・`replay` ビット一致＋複数改竄拒否・UI 既定 1 Hz ＆窓中クロック低下ブロック＆外部 URL ゼロ確認）。
2. `python3 experiments/at6_mac_live/rpi_sensor_bridge_template.py --dry-run --steps 5` が正常終了（終了コード 0）。
3. `shasum -a 256 -c experiments/freeze-at6-persistent-core.txt` が `4/4 OK` のままで、`experiments/at6_persistent_core/` および `~/bridge-protocol/` に一切変更がないこと。
