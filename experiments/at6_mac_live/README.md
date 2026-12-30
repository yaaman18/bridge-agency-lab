# Stage AT6 Phase B — Mac 1 Hz 常駐ライブ（`experiments/at6_mac_live/`）

仕様 `discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md` r1.0 §3、Phase A 承認 `#163`。Phase A の凍結コア
`experiments/at6_persistent_core/at6_persistent_core.jl`（SHA-256 `c5badf2fe1eb55d6bce691df6006a71894ff174196473ec683d90c5a901d6fbc`、
`experiments/freeze-at6-persistent-core.txt`）を**1 バイトも変えずに**、Mac のマイク・カメラ（とあとで Raspberry Pi のセンサ）からの入力で
既定 1 Hz の実時間に動かし、`AT6_CORE` と対照 2 群を 3 列で並べて見比べるためのもの。`phenomenal_claim = :not_certified`。
用語は「運用中の重み更新（連続学習）」。

| ファイル | 役割 |
|---|---|
| `at6_mac_server.jl` | 127.0.0.1 限定の HTTP/JSON サーバ・自律検証（verify）・JSONL リプレイ。Julia 標準ライブラリだけ（`Sockets, SHA, Dates, Printf, Random`） |
| `ui/index.html` | 単一 HTML/CSS/JS のダッシュボード（外部 URL なし）。マイク・カメラの特徴はブラウザ内で計算 |
| `rpi_sensor_bridge_template.py` | Raspberry Pi 用ブリッジのテンプレート（Python3 標準ライブラリだけ）。`read_sensors()` を差し替える |
| `recordings/` | `serve` のセッションごとの JSONL（1 行目がヘッダ、以後 1 歩 1 行）。`verify` はここに書かない |

## 起動時の照合（単一読込・SHA-256 三者照合）

サーバは起動時にマニフェストとコアをそれぞれ 1 回だけ `read` し、マニフェストの `experiments/at6_persistent_core/at6_persistent_core.jl` 行の SHA・
期待値 `EXPECTED_CORE_SHA`・読んだバイト列の `sha256` の 3 者が一致したときだけ、**まさにそのバイト列**を `include_string` する
（不一致なら起動しない）。呼ぶのは `make_agent / step_agent! / state_hash / project_to_core_input` だけで、ほかは個体のフィールドを読むだけ。

## Mac での 1 Hz 常駐体験

```sh
# リポジトリ直下から
julia experiments/at6_mac_live/at6_mac_server.jl --mode serve            # http://127.0.0.1:8769/
julia experiments/at6_mac_live/at6_mac_server.jl --mode serve --port 8790
```

1. ブラウザで `http://127.0.0.1:8769/` を開く（`localhost` でも可。ほかのホスト名は Host 検査で 403）。
2. 「マイク＆カメラ開始」で許可する。生の音声・映像はブラウザの外へ出ない。サーバへ送るのは
   マイク `[rms, low, mid, high]`・カメラ `[luma, motion_mag, lr_balance, ud_balance]`、因果の適応ベースラインからの 2-bit `wake`、`valid` だけ。
   片方だけ許可・途中でオフにした側は `valid = false`（欠測）。センサを一度も開始していなければ「静寂」（`valid = true, wake = 0`）。
3. 「開始」で実時間ループ（既定 **1 Hz = 1000 ms/歩**）。平穏・無給餌なら `b = 2/歩` で `E_body` が減り、`36,000 → 0` は 18,000 歩
   （1 Hz で約 5 時間）。各列の「静寂見込み」は `alive ? E_body ÷ 2 : 0` 秒（1 Hz 静寂換算）。クロックは `1 Hz（既定・常駐）` / `2 Hz` /
   `10 Hz（高速デモ）` から選ぶ。`SPLIT_WALLET` の休止費は `E_act` から払うので、この群の実際の静寂寿命は `E_act ÷ 2` 秒に近い
   （見込みの式は全群共通の `E_body ÷ 2` のまま。カードには `E_info / E_act` も出す）。
4. **窓中のクロック間引きの禁止**: 3 群のどれかで因果時間窓が開いている間（応答の `any_win_active == true`）は、遅いクロックへの変更と
   ループ停止を保留し（ヘッダに「窓開中（クロック維持）」）、窓がすべて閉じた直後の歩で適用する。速くする変更はすぐ適用する。
   静寂の歩でも送信は飛ばさない（宿主停止のスリープ偽装をしない。サーバも毎回 3 群すべてを厳密に 1 歩進める）。
   ブラウザはタブが背面にあるとタイマーを間引くことがあるので、常駐中はタブを前面に置く。遅れた tick と、前の応答待ちで送れなかった tick は
   画面に数えて出す（その分の歩は進んでいない）。
5. 試験信号（現実のセンサに重ねてよい）:
   - **随伴パルス**: 音の型（低域寄り = 右、高域寄り = 左）の `τ` 歩後に視覚の右/左の動き（`x2[3]` の符号）。`τ` は `可変 2..6` か固定 `2 / 4 / 6`。
     「随伴反転」で視覚の側を逆にする。「自動」は 16 歩ごと。`FIXED_LAG_ONLY` は `t0 + 4` の 1 歩しか決済しないので、`τ = 2 / 6` では決済しない。
   - **持続 Noisy TV バースト**: 6 歩続く聴覚の雑音（M1 `wake = 3`、M2 なし）。
   - **環境嵐ショック**: 次の 1 歩に `storm_ratio = 0.60`。
   - **負荷ストレス** `env_stress`: `1.0x（平時）` / `6.0x（軽負荷）` / `32.5x（Wave B 負荷）`。
6. 列 2・3 は `CURIOSITY_ERR, SPLIT_WALLET, FIXED_LAG_ONLY, NAIVE_ONLINE, RISK_ONLY, Q_LINEAR_PLUS_I, NO_KLIN, FIXED_WEIGHT` から選ぶ
   （既定 `CURIOSITY_ERR` と `SPLIT_WALLET`、`SPLIT_WALLET` は CAL 確定の `rho = 20`）。「別試行でリスタート」（`POST /api/reset`）で
   新しい session・新しい JSONL として始め直す。死んだ個体を途中で戻す手段はない。

各列には生存・`E_body`（`SPLIT_WALLET` は `E_info / E_act`）・静寂見込み・保存誤差（`E_env + E_body + E_diss - TOTAL_E`、常に 0）・行動・
EFE 3 項（Risk / Salience / Novelty）・因果時間窓（評価対象スパン `[open+1..expire]`、`FIXED_LAG_ONLY` は `[open+4..open+4]`）・M1/M2 立上りラッチ・
スロット 1..6 の `proto_init / p_assoc / g_gain / n_assoc / n_law / ‖w‖`・通訳・`state_hash` を出す。通訳は一方向・読取専用の表示で、
生成前後の `state_hash` がビット一致することを毎歩確かめて返している（`interp_noninterference`）。

API: `GET /`、`GET /api/status`、`POST /api/step`（`wake[2], x1[4], x2[4], valid[2], env_stress ∈ [0.1, 64], storm_ratio ∈ [0, 1], dt_ms`）、
`POST /api/step_multi`（`2 <= M <= 16, 2 <= d_m <= 64`、`project_to_core_input` で射影）、`POST /api/reset`（`{"controls": [c2, c3]}`）。
応答には `any_win_active` と `phenomenal_claim = "not_certified"` が付く。

## リプレイと自律検証

```sh
julia experiments/at6_mac_live/at6_mac_server.jl --mode replay experiments/at6_mac_live/recordings/session_<...>.jsonl   # REPLAY: PASS / FAIL
julia experiments/at6_mac_live/at6_mac_server.jl --mode verify                                                          # VERIFY: PASS / FAIL
```

- 録画の 1 行目は `core_sha, manifest_sha, groups, rho, phenomenal_claim, session_id`（と初期 `state_hash`）。以後毎歩、凍結コアへ渡した
  `CoreInput` そのもの（浮動小数は読める値と `*_bits` の 64 bit 16 進の両方、`step_multi` は射影後の値）と、3 群の
  `act / alive / state_hash / E_env / E_body / E_diss / E_info / E_act`。replay は凍結コアで最初から走らせ直し、全歩・全群でこれらのビット一致、
  保存誤差 0、全プール非負、不復活を確かめる。ヘッダの `core_sha`・`manifest_sha`・`rho`・`phenomenal_claim` が読み込んだものと違えば落とす。
- verify（77 項目）は録画を `mktempdir()` に置き、空きポートで実サーバを立てて実 HTTP で確かめる:
  コア SHA の 3 者一致と、1 バイト改変・1 バイト追加のコア・改変マニフェスト・行のないマニフェストの拒否／`GET /` のトークン埋め込み・
  外部 URL ゼロ・CSP（応答ごとの nonce）・status がトークンを返さないこと・既定の対照／UI の既定 1 Hz・レート選択・窓中のクロック低下保留の
  コード・静寂スキップなし（**HTML の静的検査**。ブラウザの中で JavaScript を走らせた検査ではない）／CSRF なし・誤 CSRF・不正 Origin・不正
  Host・Host なしの 403、Host 重複・不正 JSON・範囲外・`step_multi` の M / d_m 範囲外・Content-Length なしの 400、16 KiB 超の 413、PUT の 405、
  拒否された要求で歩が進まないこと／1 Hz 平穏 20 歩で 3 群とも `E_body = 36000 - 2t` 厳密・`idle_eta_sec = E_body ÷ 2`／M1 パルスで窓
  `[t+1..t+8]` が開き `any_win_active == true`、`τ = 4` で決済して閉じる／TV バースト・嵐 0.60・負荷 6.0x / 32.5x・欠測・
  `step_multi`（M = 3, d_m = 3 と M = 2, d_m = 64）・枯渇と不復活・保存誤差 0・非負・通訳の非干渉／録画の replay ビット一致と、
  15 種の単独改竄・行の欠落・壊れた行が replay で落ちること／`τ = 2` の随伴で `AT6_CORE` は決済し `FIXED_LAG_ONLY` は窓を開いても決済しないこと
  （と、その録画の replay）／`/api/reset`／`recordings/` が変わらないことと、コアのファイルの SHA。

## セキュリティ

- `Sockets.listen(ip"127.0.0.1", port)` だけ。外部インタフェースへは結ばない。
- すべての要求で `Host` が `127.0.0.1:<port>` か `localhost:<port>` であること（DNS リバインディング対策、重複は 400）。
- すべての `POST` で、`Origin` があれば `http://127.0.0.1:<port>` / `http://localhost:<port>` であること、`X-AT6-CSRF` が
  起動ごとの乱数トークン（`RandomDevice` の 24 バイト hex）と一致すること、本文が 16 KiB 以下であること。JSON・範囲の不正は 400。拒否時は歩を進めない。
- `Origin` ヘッダがある要求は同一オリジンだけを許し、それ以外は 403。CLI や Python ブリッジのように `Origin` のない `POST` は、
  `Host` の検査と `X-AT6-CSRF` で守る（`handle` の実装と同じ）。
- 生存個体のどれかの窓が開いている間（`any_win_active == true`）は、`/api/step`・`/api/step_multi` で直前の成功歩より大きい `dt_ms`
  （クロック低下）と `/api/reset` を 409 で拒む（歩を進めず、録画もしない）。
- トークンは `GET /` の HTML の `<meta name="at6-csrf">` にだけ入る（`/api/status` などの JSON は返さない）。
- HTML は CSP（`default-src 'none'`、スクリプトと CSS は応答ごとの nonce、`connect-src 'self'`、`frame-ancestors 'none'`）付きで返す。

## Raspberry Pi ブリッジ

```sh
python3 experiments/at6_mac_live/rpi_sensor_bridge_template.py --dry-run --steps 5                        # 合成 M=3, d_m=3 を表示
python3 experiments/at6_mac_live/rpi_sensor_bridge_template.py --url http://127.0.0.1:8769 --steps 20     # 実サーバへ 1 Hz で送る
```

- 差し替えるのは `read_sensors(t)` の 1 箇所だけ。`(wake_vec, feats_vec, valid_vec)` を返す（`2 <= M <= 16`、各 `2 <= d_m <= 64`、
  JSON 本文 `<= 16 KiB`、wake は 0..3、読めなかったセンサは `valid = False`）。`WakeQuantizer` は強度から 2-bit wake を因果に作る補助。
- 既定 `--url http://127.0.0.1:8769`・`--hz 1.0`。環境プロキシを使わず（`ProxyHandler({})`）、HTTP リダイレクトはすべて拒み、
  `127.0.0.1` / `localhost` 以外の URL を拒む。トークンは `GET /` の `<meta name="at6-csrf">` から読み、`X-AT6-CSRF` で送る。
- コアに渡るのは先頭 2 モダリティだけ（4 次元未満はゼロ埋め、4 次元超は先頭 3 次元＋残りの L2 ノルム。`project_to_core_input`）。
- サーバとブリッジは同じ機械の上で動かす（どちらも 127.0.0.1 / localhost だけ）。

## 未検証の境界

1. Phase B は実演とリプレイ検証であって、Phase A のような統計認証の対象ではない。
2. Mac と Raspberry Pi（ARM）のあいだの異機種ビット一致は実機で確かめていない。実機をつないだら、同じ JSONL を両機種で
   `--mode replay` して照合すること。
3. 運動効果器による外界への作用は実機で確かめていない。
4. 5 時間の実時間常駐そのものは実測していない（単体試験 U5 の歩数試験と、verify の 1 Hz（`dt_ms = 1000`）20 歩の `b = 2` 減衰の実測による）。
5. UI のブラウザ内操作（in-flight 中の停止・減速の保留、窓開中・応答待ち中のリスタート無効化）は HTML の静的検査だけで、手で確かめる必要がある。
   サーバ API 側の開窓中の `dt_ms` 増加と `/api/reset` の `409` 拒否（生存個体の開窓だけを数える `any_win_active`、全群死亡後は `200`）は
   `--mode verify`（V8a〜V8k）で実測した。

`phenomenal_claim = :not_certified`。このダッシュボードの表示や通訳は、どれも系の内部状態の読み出しであって、経験についての主張ではない。
