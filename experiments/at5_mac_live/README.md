# Stage AT5-REAL Phase B — Mac ライブ（`experiments/at5_mac_live/`）

承認 #161 / #162。Phase A の凍結コア `experiments/at5_r2_real_core/at5_real_core.jl`
（SHA-256 `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22`、`experiments/freeze-at5-r2-real-core.txt`）を
**1 バイトも変えずに**、Mac のマイク・カメラ（とあとで Raspberry Pi のセンサ）からの入力で実時間に動かし、
`AT5_CORE` と対照 2 群を 3 列で並べて見比べるためのもの。`phenomenal_claim = :not_certified`。
用語は「運用中の重み更新（連続学習）」。

| ファイル | 役割 |
|---|---|
| `at5_mac_server.jl` | 127.0.0.1 限定の HTTP/JSON サーバ・自律検証（verify）・JSONL リプレイ。Julia 標準ライブラリだけ |
| `ui/index.html` | 単一 HTML/CSS/JS のダッシュボード（外部 CDN なし）。マイク・カメラの特徴はブラウザ内で計算 |
| `rpi_sensor_bridge_template.py` | Raspberry Pi 用ブリッジのテンプレート（Python3 標準ライブラリだけ）。`read_sensors()` を差し替える |
| `recordings/` | セッションごとの JSONL（1 行目がヘッダ、以後 1 歩 1 行） |

## 起動時の照合

サーバは起動時にマニフェストとコアをそれぞれ 1 回だけ `read` し、マニフェストの行・期待値・コアのバイト列の SHA-256 の
3 者が一致したときだけ、**まさにそのバイト列**を `include_string` する（不一致なら起動しない）。呼ぶのは
`make_agent / step_agent! / state_hash / project_to_core_input` だけで、ほかは個体のフィールドを読むだけ。

## Mac での体験

```sh
# リポジトリ直下から
julia experiments/at5_mac_live/at5_mac_server.jl --mode serve            # http://127.0.0.1:8768/
julia experiments/at5_mac_live/at5_mac_server.jl --mode serve --port 8790
```

1. ブラウザで `http://127.0.0.1:8768/` を開く（`localhost` でも可。ほかのホスト名は Host 検査で 403）。
2. 「マイク＆カメラ開始」で許可する。生の音声・映像はブラウザの外へ出ない。サーバへ送るのは
   マイク `[rms, low, mid, high]`・カメラ `[luma, motion_mag, lr_balance, ud_balance]` と、適応ベースラインからの 2-bit `wake` だけ。
   片方だけ許可・途中でオフにした側は `valid = false`（欠測）になる。センサを一度も開始していなければ「静寂」（`valid = true, wake = 0`）で走る。
3. 「10 Hz 開始」で実時間ループ、「1 歩」で 1 歩ずつ。
4. 試験信号（現実のセンサに重ねてよい）:
   - **随伴テスト**: 「随伴パルス」（または「自動」）で、音の型（低域寄り = 右、高域寄り = 左）の 4 歩後に視覚の右/左の動き
     （`x2[3]` の符号）が来る。各列のスロット表の `p_assoc`・`‖w‖` の変化を見る。
     「随伴反転」で視覚の側を逆にすると、運用中の重み更新（連続学習）での再適応を観察できる。
   - **TV 回避テスト**: 「持続 Noisy TV バースト」で 10 歩続く聴覚の雑音（視覚は従わない）。`AT5_CORE` の「既知 TV 判定」と
     行動を、`CURIOSITY_ERR` の列と比べる。
   - 「環境嵐ショック」（次の 1 歩に `storm_ratio = 0.62`）、「負荷ストレス」（`env_stress` 1.0x / 1.5x）。
5. 対照 2 群は `CURIOSITY_ERR, NAIVE_ONLINE, RISK_ONLY, Q_LINEAR_PLUS_I, FIXED_WEIGHT, SPLIT_WALLET`（`rho = 30`）から選び、
   「別試行でリスタート」（`POST /api/reset`）で新しい session・新しい JSONL として始め直す。死んだ個体を途中で戻す手段はない。

各列には生存・`E_body`・保存誤差（`E_env + E_body + E_diss - TOTAL_E`、常に 0）・行動・EFE 3 項（Risk / Salience / Novelty）・
スロット 1..6 の `p_assoc / g_gain / n_assoc / ‖w‖`・通訳・`state_hash` を出す。通訳は一方向・読取専用の表示で、
生成前後の `state_hash` がビット一致することを毎歩確かめて返している（`interp_noninterference`）。

## リプレイと自律検証

```sh
julia experiments/at5_mac_live/at5_mac_server.jl --mode replay experiments/at5_mac_live/recordings/session_<...>.jsonl   # REPLAY: PASS / FAIL
julia experiments/at5_mac_live/at5_mac_server.jl --mode verify                                                          # VERIFY: PASS / FAIL
```

- 録画は凍結コアへ渡した `CoreInput` そのもの（浮動小数は読める値と `*_bits` の 64 bit 16 進の両方、`step_multi` は射影後の値）と、
  3 群の `act / alive / state_hash / E_env / E_body / E_diss` を持つ。replay は凍結コアで最初から走らせ直し、全歩・全群で
  これらのビット一致、保存誤差 0、全プール非負、不復活を確かめる。
- verify は空きポートで実サーバを立て、実 HTTP で次を確かめる（36 項目）: コア SHA 一致と 1 バイト改変コア・改変マニフェストの拒否／
  `GET /` のトークン埋め込み・外部 URL なし・`phenomenal_claim = not_certified`・status がトークンを返さないこと／
  CSRF なし・誤 CSRF・不正 Origin・不正 Host の 403、16 KB 超の 413、不正 JSON・範囲外の 400、拒否された要求で歩が進まないこと／
  `/api/step` 40 歩（随伴・持続 TV・欠測・嵐・負荷・枯渇と不復活）＋`/api/step_multi` 10 歩（M = 3, d_m = 3）の保存誤差 0・
  通訳の非干渉・非負／その録画の replay の 50 歩 × 3 群のビット一致と、改竄した録画（メモリ上）が replay で落ちること／
  `/api/reset` の新 session・新 JSONL・初期 `state_hash` への一致。

## セキュリティ

- `Sockets.listen(ip"127.0.0.1", port)` だけ。外部インタフェースへは結ばない。
- すべての要求で `Host` が `127.0.0.1:<port>` か `localhost:<port>` であること（DNS リバインディング対策）。
- すべての `POST` で、`Origin` があれば `http://127.0.0.1:<port>` / `http://localhost:<port>` であること、`X-AT5-CSRF` が
  起動ごとの乱数トークン（`RandomDevice` の 24 バイト）と一致すること、本体が 16 KB 以下であること。
- トークンは `GET /` の HTML の `<meta name="at5-csrf">` にだけ入る（`/api/status` などは返さない）。別オリジンのページは
  同一生成元方針で `GET /` を読めず、カスタムヘッダ付きの `POST` は CORS を許していないので送れない。同じマシンの CLI
  （Python ブリッジ）は `GET /` から読む。
- HTML は CSP（`default-src 'none'`、スクリプトと CSS は応答ごとの nonce、`connect-src 'self'`、`frame-ancestors 'none'`）付きで返す。

## Raspberry Pi への移行

```sh
python3 experiments/at5_mac_live/rpi_sensor_bridge_template.py --dry-run --steps 5                       # 合成 M=3, d_m=3 を表示
python3 experiments/at5_mac_live/rpi_sensor_bridge_template.py --url http://127.0.0.1:8768 --steps 20    # 実サーバへ送る
```

- 差し替えるのは `read_sensors(t)` の 1 箇所だけ。`(wake_vec, feats_vec, valid_vec)` を返す（`2 <= M <= 16`、各 `2 <= d_m <= 64`、1 リクエストの JSON 本文 `<= 16 KiB`。コアの `project_to_core_input` 自体は任意の M ≥ 2, d_m ≥ 2 を受け取るが、ローカル HTTP ブリッジでは DoS 防止のため上記上限を課す。wake は 0..3、
  読めなかったセンサは `valid = False`）。`WakeQuantizer` は強度から 2-bit wake を因果に作る補助。
- コアに渡るのは先頭 2 モダリティだけ（4 次元未満はゼロ埋め、4 次元超は先頭 3 次元＋残りの L2 ノルム。`project_to_core_input`）。
  どのセンサを先頭 2 つに置くかは利用者の選択で、随伴の学習は「M1 の型 → 4 歩後の M2 の `x2[3]` の符号」で行われる。
- サーバとブリッジは同じ Pi の上で動かす（サーバは 127.0.0.1 にしか結ばない。ブリッジも 127.0.0.1 / localhost 以外を拒む）。
- **未検証**: Mac と Raspberry Pi（ARM）のあいだのビット一致は確かめていない。実機をつないだら、同じ JSONL を両方の機械で
  `--mode replay` して `state_hash` が一致することを照合すること（それまでは機種をまたぐ一致を主張しない）。
- **位置づけ**: Phase B は実演とリプレイ検証であって、Phase A のような認証の対象ではない。
- **未検証**: 運動効果器による外界への作用は、Raspberry Pi の実機をつなぐまで確かめていない。

`phenomenal_claim = :not_certified`。このダッシュボードの表示や通訳は、どれも系の内部状態の読み出しであって、
経験についての主張ではない。
