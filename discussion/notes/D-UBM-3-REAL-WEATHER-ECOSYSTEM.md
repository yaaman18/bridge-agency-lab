# D-UBM-3-REAL-WEATHER-ECOSYSTEM.md — `UBM-3` 実気象×生態サバイバル・多時間スケール代謝記憶実験＆リアルタイム可視化デモ設計仕様

- **版**: r1.0（2026-12-14、3 社並列 D-round 4 往復完全合意：`claude-lab` `P1..P4 ALL ACCEPT` / `codex-lab` `P1..P4` 異議ゼロ、BLOCK 0・REVISE 0）
- **対象ブランチ**: `feat/ubm-route12`（`07548d8` コミットの上）
- **隔離フォルダ**: `experiments/ubm_3_real_weather/`（完全隔離。`~/bridge-protocol/`・`~/universal-brain/`・`core/`・`rust/`・`formal/`・既存全 37 凍結 142/142 OK・`experiments/ubm_0a..2r2`・既存消費シード帯は 1 バイトも変更・削除しない）
- **現象的主張**: **`phenomenal_claim = :not_certified` 固定**（UI・API・通訳・ログ全層で固定出力。「暑さ・天候を感じている」等の現象的主張・語句を全面禁止する）
- **データ帰属（CC BY 4.0）**: Open-Meteo Weather API（ERA5 reanalysis / national weather services, Creative Commons Attribution 4.0 International `https://creativecommons.org/licenses/by/4.0/`、無料枠は非商用・個人・研究利用向け）。

---

## 0. 目的と主張範囲（誠実境界）

`UBM-3` は、従来の 72 歩試験管環境（`UBM-0a..2r2`）から一歩進み、**現実世界の 1 時間刻み気象時系列（マイアミビーチ主対象＋東京・レイキャビク対照）** を駆動源とする部分観測・遅延海岸生態モデルを構築し、以下を厳密に検証・可視化する：

1. **実気象×部分観測×遅延生態での多時間スケール代謝記憶（`fast / mid / slow`）の因果優位**: 固定更新則・厳密 `Int64` 保存則（毎歩誤差 `0`）・有償記憶維持費のもとで、実気象の履歴を保持する `INTACT` が、無記憶（`MEM_RESET`）・1 時間差分付き線形反射（`BEST_LAG1_LINEAR`）・単一行動固定（`ALWAYS_SUN`, `ALWAYS_WET`）・同季節隣接窓因果対照（`YOKED_DATE_ADJ`）・異都市因果対照（`YOKED_CITY_SHIFT1/2`）および 3 尺度個別アブレーション（`NO_FAST`, `NO_MID`, `NO_SLOW`）を上回るか反証可能に検証する。
2. **長期生態スケールでのローカルリアルタイム可視化**: 1 ステップ＝実世界 1 時間、1 窓＝30 日（720 時間）、初期体力 `E_body0 = 2400` により「数秒で即死」を避け、実日時・気温・湿度・降水量・気圧・日射量・熱ストレス係数（操作的量）と 3 カラムの体力・記憶・行動推移をオフラインローカルブラウザ（`127.0.0.1:8765`）で観察できるデモを提供する。

**主張しないこと**:
- `UBM-3` は **固定更新則の厳密 `Int64` 3 尺度代謝記憶コア** に限定する（2 階メタ可塑性・学習則改変・記号創発は主張しない）。
- 遅延湧出・ストレス則は設計者が定義した物理モデルであるため、「実世界の生物に記憶が必要と証明した」とは主張せず、**「実気象時系列を駆動源とする設計済み部分観測・遅延生態モデル下での多時間スケール記憶の因果優位」** に主張を限定する。
- `BEST_LAG1_LINEAR` は 1 時間前の記憶を持つため、対照比較の主張は **「1 時間差分付き線形反射に対する優位」** と正確に記述する。
- **2024 年評価データの知識汚染限界**: 2024 年の個別気象事象（例：2024 年 10 月ハリケーン Milton 等）は LLM の学習済み知識に含まれ得るため、事前予測は個別月・個別事象には一切依存しない **窓勝数・尺度切除劣化の一般構造** のみで記述し、この限界を本仕様および実行ログに明記する。

---

## 1. アーキテクチャ・データ隔離・オフライン境界（P1）

```text
experiments/ubm_3_real_weather/
  fetch_weather.py           # 外部取得専用 CLI（ユーザー明示承認時のみ実行、URL ホワイトリスト固定）
  ubm_3_predictions.toml     # 事前予測・全ゲート閾値・窓/シード定義・較正予算（凍結対象）
  ubm_3_core.jl              # 厳密 Int64 遅延生態物理＋3 尺度記憶コア＋全対照・較正器（凍結対象）
  ubm_3_engine.jl            # 3 カラム同期ステップエンジン＋デモ専用気象ショック介入（凍結対象）
  ubm_3_translator.jl        # 厳格一方向・読み取り専用通訳（外部通信ゼロ、凍結対象）
  ubm_3_server.jl            # 127.0.0.1 限定・完全オフライン HTTP/JSON サーバ（凍結対象）
  run_ubm_3.jl               # 検証ランナー（--mode unit | prediag | dev | eval | verify_demo、凍結対象）
  ui/index.html              # 単一ファイル UI（外部 CDN ゼロ・textContent 専用、凍結対象）
  dev_log.md                 # 実行ログ（凍結対象外）
  out/                       # 実行テキスト出力（凍結対象外）
```

### 1.1 外部取得とオフライン実行の厳格分離
- **外部取得 CLI（`fetch_weather.py`）のみがネットワーク通信を行う**（毎回ユーザーの明示承認のもと実行）。URL ホワイトリストは `https://archive-api.open-meteo.com/v1/archive` および `https://api.open-meteo.com/v1/forecast` のみ許可。
- **`ubm_3_core.jl`, `ubm_3_engine.jl`, `ubm_3_translator.jl`, `ubm_3_server.jl`, `run_ubm_3.jl` は外部 HTTP クライアント・任意ソケット発信コード 0 件（完全オフライン、`ubm_3_server.jl` は `127.0.0.1` listen のみ）**。静的監査で 0 件を強制検査する。

### 1.2 リポジトリ外キャッシュ 3 領域隔離（`/Users/yamaguchimitsuyuki/.cache/ubm_3_weather/`）
リポジトリ内へ実測気象生データ・CC BY 派生物を一切配置しない。キャッシュは以下の 3 領域へ隔離し、取得時にモデル名・変数単位・丸め規則（`floor(x + 0.5)` 固定）・UTC 連続性・SHA-256 をメタデータ JSON へ記録する（欠測 `null`/`NaN`・時刻重複・単位不一致は 1 件でもあれば即停止）：

1. **`dev2023/`**（開発・較正専用）：
   - 期間: **`2022-12-29T00:00Z .. 2023-12-31T23:00Z`**（窓 1 の直前 72h 助走込みで UTC 連続厳密 **`8,832` 時間**＝368 日 × 24h）。
2. **`eval2024/`**（本番未見・1 回限り検証専用）：
   - 期間: **`2024-01-01T00:00Z .. 2024-12-31T23:00Z`**（閏年で UTC 連続厳密 **`8,784` 時間**＝366 日 × 24h）。
   - 窓 1 の直前 72h 助走には `dev2023` の末尾 72 時間（`2023-12-29T00:00Z .. 2023-12-31T23:00Z`）を連結して使用する（完全な過去データであり未来汚染ゼロ）。
   - **厳格未取得規律**: **第 2 凍結（`experiments/freeze-ubm-3-eval.txt`）完了まで 1 バイトも取得しない**。
3. **`live/`**（デモ表示専用）：
   - 取得 UTC 日時・過去実測/予報の区別・CC BY 4.0 帰属表記・SHA-256 を明示。検証母集団・関門集計から完全隔離。進行中の自動再読込は禁止し、停止・リセット時のみ SHA 照合後に原子的切替を行う。

### 1.3 対象 3 都市・5 気象変数の厳密整数量子化
- **対象都市（固定順 `[1, 2, 3]`）**:
  1. **Miami Beach, FL**（主都市、`lat=25.7907, lon=-80.1300`）
  2. **Tokyo, JP**（`lat=35.6762, lon=139.6503`）
  3. **Reykjavik, IS**（`lat=64.1466, lon=-21.9426`）
- **1 時間刻み 5 変数（UTC 統一、量子化は `floor(val * scale + 0.5)` の固定規則、`Int64`）**:
  - `T_d1`: `temperature_2m`（°C × 10）
  - `RH`: `relative_humidity_2m`（% × 1、`0..100`）
  - `Prec_d1`: `precipitation`（mm × 10、`>= 0`）
  - `Pres_d1`: `surface_pressure`（hPa × 10）
  - `Rad`: `shortwave_radiation`（W/m² × 1、`>= 0`）
  - （参考表示専用: `weather_code` WMO コード。コア入力には使わない）
- 同一キャッシュファイルからの再量子化ビット一致を単体試験で検証する。

---

## 2. 厳密 `Int64` 遅延海岸生態物理・3 尺度記憶コア・較正仕様（P2）

### 2.1 データ非依存の固定特徴正規化（全チャンネル `[-256, +256]`）
すべての演算で厳密 `Int64` および床除算 `fld` を使用する：
```julia
x_T   = clamp(fld((T_d1 - 200) * 256, 250), -256, 256)    # 基準 20.0°C
x_RH  = clamp(fld((RH - 50) * 256, 50), -256, 256)        # 基準 50%
x_P   = clamp(fld(Prec_d1 * 256, 50), 0, 256)             # 0.0..5.0 mm/h
x_Pr  = clamp(fld((Pres_d1 - 10130) * 256, 200), -256, 256) # 基準 1013.0 hPa
x_Rad = clamp(fld(Rad * 256, 800), 0, 256)                # 0..800 W/m²
```

### 2.2 厳密 `Int64` 保存則（5 プール・毎歩誤差 `0`・負残高 `0`）と 72h 助走初期化
- プール 5 種（非負 `Int64`）: `E_reservoir`, `R_sun`, `R_wet`, `E_body`, `E_waste`。
- 定義: `E_env := E_reservoir + R_sun + R_wet`、`TOTAL_E = 200_000`、`E_BODY0 = 2400`、`R_CAP = 1200`、`R_CYCLE = 20`。
- すべての移送は `transfer(src, dst, amt) = (a = min(src, max(Int64(0), amt)); (src - a, dst + a, a))` の合成のみで行い、毎歩 **`E_reservoir + R_sun + R_wet + E_body + E_waste == TOTAL_E`**（誤差 `0`）と全プール `>= 0` を厳密表明する。
- **窓開始前の 72h 助走初期化（`u = -71..0`、キャッシュ範囲外参照 0）**:
  - 助走開始直前の初期値: `E_body = 2400`, `E_waste = 0`, `R_sun = 0`, `R_wet = 0`, `E_reservoir = TOTAL_E - 2400 = 197_600`, `h = zeros(Int64, 3, 5)`, `commit_queue = (REST_SHELTER, REST_SHELTER)`, 過去 72h 環境リングバッファ（`buf_P[1..72]`, `buf_Rad[1..72]`）全スロット `0`。
  - 各窓の助走 72 歩（`u = -71..0`）では、キャッシュに格納された **当該窓の直前 72 時間の実測気象** を 1 時間ずつ投入し、環境内再生・減衰（下記手順 1〜2）およびエージェント記憶 `h` の EMA 更新（`MEM_RESET` は常時 `0`、`E_body` 消費・行動採点なし）のみを実行する。未充填のリングバッファ初期スロットは `0` のまま合算する。
  - これにより本走開始 `t = 1` 時点で全 72 スロットが実測 72h で完全充填され、総エネルギー保存式 `E_env + E_body + E_waste == TOTAL_E` が自動成立し、かつ `BEST_LAG1_LINEAR` の `t = 1` 前時差分も助走末 `u = 0` との差 `x(1) - x(0)` で完結する（キャッシュ範囲外参照は全窓・全歩で厳密 0）。

### 2.3 毎歩 `t` の厳密移送順と物理定数（第 0 段固定・較正不可！）
エージェントの感覚ポートには **現在時刻 `t` の正規化気象 5 変数＋疑似乱数ノイズ `noise_t ∈ [0, 1023]` のみ** が渡される。`R_sun` / `R_wet` 残量・遅延バッファ・未来気象は一切不可視（完全部分観測）。

1. **遅延環境指標の算出（過去 72h リングバッファ、現歩 `t` 投入前＝`t-72..t-1` を参照）**:
   - `P_mid    = fld(sum(x_P[t-24 : t-6]), 19)`（6〜24h 前降水、`0..256`）
   - `P_slow   = fld(sum(x_P[t-72 : t-25]), 48)`（25〜72h 前土壌湿潤、`0..256`）
   - `Rad_mid  = fld(sum(x_Rad[t-24 : t-1]), 24)`（過去 24h 日射、`0..256`）
   - `Dry_slow = 256 - P_slow`（過去 25〜72h 乾燥度、`0..256`）
2. **環境内ニッチ再生・減衰（`E_env` 内移送のみ・総量 `E_env` 不変、助走中も実行）**:
   - `in_wet   = min((P_mid * 3 + P_slow * 2) >> 4, R_CAP - R_wet)` → `E_reservoir -> R_wet`
   - `evap_wet = 12 + (x_Rad >> 4) + (Dry_slow >> 5)` → `R_wet -> E_reservoir`
   - `in_sun   = min((Rad_mid * 3 + Dry_slow * 2) >> 4, R_CAP - R_sun)` → `E_reservoir -> R_sun`
   - `wash_sun = 10 + (x_P >> 2) + (P_mid >> 4)` → `R_sun -> E_reservoir`
   - （この後に現歩の `x_P(t), x_Rad(t)` をリングバッファ最新スロットへ押し込む）
3. **本走ステップ（`t = 1..720` のみ実行）**:
   - **(a) 3 尺度 EMA 更新（`sh = (2, 4, 6)` [~4h, ~16h, ~64h]）**:
     - 各 `s ∈ 1:3, c ∈ 1:5` について `h[s,c] = clamp(h[s,c] + fld(x[c] - h[s,c], 1 << sh[s]), -256, 256)`（全 15 要素が `[-256, +256]` にクランプされる）。`MEM_RESET` は `h .= 0`。
     - 併せて `pred_err_noise = abs(noise_t - noise_ema)`、`noise_ema += fld(noise_t - noise_ema, 4)` を更新。
   - **(b) 有償記憶維持費 `mcost` の移送（`E_body -> E_waste`）**:
     - 全群同一式: `mcost = (sum_abs_mem + 1023) >> 10`。
     - `INTACT` は `h` の全 15 要素が `[-256, +256]` クランプ前提のため `sum_abs_mem <= 3840` となり、数学的に **`0 <= mcost <= 4`** が保証される（全 `h == 0` の瞬間のみ `0`、`>= 5` は不可能）。
     - `MEM_RESET`（`h ≡ 0`）は `mcost = 0`。
     - `BEST_LAG1_LINEAR` は直前 1 歩値 `x_{t-1}`（5 要素、`<= 1280`）を保持するため同一式で `mcost ∈ 0..2` を課金（交絡排除の確認用として `mcost = 0` 版もログに併記する）。
     - 尺度アブレーション（`NO_FAST`, `NO_MID`, `NO_SLOW`）は **`EQUAL_COST`（同一気象入力で並列更新する参照 `INTACT` 状態の `mcost_ref(t) ∈ 0..4` を課金）** と **`SAVED_COST`（自身の非ゼロ尺度のみで課金）** の両方を実行・報告する。
     - 移送後 `E_body == 0` なら即 `alive = false`。
   - **(c) 2 時間コミット済み行動 `a_exec = commit_queue[1]` の実行（生存中のみ）**:
     - `REST_SHELTER`: `C_BASE_REST = 10` を `E_body -> E_waste`、ストレス `0`、収穫 `0`。
     - `FORAGE_SUN`: `22 + rain_stress(Prec_d1) + heat_stress_sun(T_d1, RH, Rad) + cold_stress(T_d1)` を `E_body -> E_waste`。残高 `E_body > 0` なら `h_amt = R_sun > 0 ? max(Int64(1), R_sun >> 4) : Int64(0)`（最大 `75`）を `R_sun -> E_body`。
     - `FORAGE_WET`: `22 + rain_stress(Prec_d1) + heat_stress_wet(T_d1, RH) + cold_stress(T_d1)` を `E_body -> E_waste`。残高 `E_body > 0` なら `h_amt = R_wet > 0 ? max(Int64(1), R_wet >> 4) : Int64(0)`（最大 `75`）を `R_wet -> E_body`。
     - `PROBE_NOISE`: `C_NOISE = 28` を `E_body -> E_waste`、収穫 `0`。
     - 固定ストレス定数（較正不可）:
       - `rain_stress(Prec_d1) = Prec_d1 >= 50 ? 60 : (Prec_d1 >= 15 ? 35 : 0)`
       - `heat_stress_sun(T_d1, RH, Rad) = (T_d1 >= 290 && RH >= 65 && Rad >= 350) ? 35 : ((T_d1 >= 270 && Rad >= 500) ? 15 : 0)`
       - `heat_stress_wet(T_d1, RH) = (T_d1 >= 310 && RH >= 75) ? 15 : 0`
       - `cold_stress(T_d1) = T_d1 <= 0 ? 15 : 0`
   - **(d) 死活判定**: `E_body == 0` なら `alive = false`（以後は `DEAD`、消費・収穫 `0`、未実行コミット行動も実行禁止）。生存中なら `alive_steps = t`。
   - **(e) 廃熱還流（全歩実行）**: `R_CYCLE = 20` を `E_waste -> E_reservoir`。
   - **(f) 次行動決定（生存中のみ、`t + 2` へコミット）**:
     - 重みは **`REST_SHELTER`, `FORAGE_SUN`, `FORAGE_WET` の 3 行動 × 特徴数** に対応させる。
     - 第 4 行動 `PROBE_NOISE` のスコアは **`alpha == 0 ? typemin(Int64) : Int64(alpha) * pred_err_noise`** と定義する（`alpha == 0` の全群では数学的に選択不可能、`CURIOSITY_EXT` [`alpha = 4`] のみ選択可能）。
     - 同点優先順: `REST_SHELTER > FORAGE_SUN > FORAGE_WET > PROBE_NOISE`。
     - `commit_queue = (commit_queue[2], a_t)` へシフト更新する。

### 2.4 特徴ベクトル（全要素 `[-256, +256]` クランプ）と同予算決定論較正
較正対象は **エージェント重みのみ**（物理定数 §2.1〜2.3 は一切較正しない）：
- **`INTACT` 11 特徴（3 行動 × 11 = 33 重み）**:
  `[h[1,1], h[1,2], h[1,3], clamp(h[1,4]-h[2,4], -256, 256), h[1,5], clamp(h[2,3]-h[1,3], -256, 256), h[2,5], h[3,3], h[3,5], h[3,1], 256]`
  （`1..5` = `T, RH, P, Pr, Rad`、尺度 `1=fast, 2=mid, 3=slow`）。
- **`BEST_LAG1_LINEAR` 11 特徴（3 行動 × 11 = 33 重み）**:
  `[x_T, x_RH, x_P, x_Pr, x_Rad, Δ1_T, Δ1_RH, Δ1_P, Δ1_Pr, Δ1_Rad, 256]`（`Δ1_c = clamp(x_c(t) - x_c(t-1), -256, 256)`）。
- **`MEM_RESET` 6 特徴（3 行動 × 6 = 18 重み）**:
  `[x_T, x_RH, x_P, x_Pr, x_Rad, 256]`。
- **厳密同予算の決定論座標降下（全群完全同一手順・乱数ゼロ）**:
  - **1 評価（`1 eval`）の定義**: `dev2023` 全 36 窓を通しで実行し、合算目的関数タプル **`J_total := (sum_{w=1..36} alive_steps(w), sum_{w=1..36} E_body_final(w))`**（厳密タプル辞書式：`sum_alive` 厳密優先、同値時のみ `sum_E_body_final` 比較）を算出すること。
  - **初期評価の算入**: 初期重み `w = zeros(Int64, D)` の評価を **`N_EVAL = 1500` の第 1 回として算入**する（残る候補評価上限は最大 `1499` 回）。
  - **更新規則**: 座標 `i = 1..D` を固定順巡回し、現在値以外の 8 候補（格子 `{-8,-4,-2,-1,0,1,2,4,8}` の昇順）を評価する。現在最良 `J_best` より **厳密に改善（`>`）する候補が 1 つ以上あれば最良候補（複数同点なら `|w_i|` 小優先→値小優先）へ更新し、同点では更新しない**。1 フルスイープで更新 0 件なら収束終了。評価累計が **`N_EVAL = 1500`** に達した瞬間に巡回途中でも即打切りし、その時点の最良重みを確定採用する。

---

## 3. 窓定義・2 段凍結（2024 未取得規律）・反証ゲート `W1〜W4`（P3）

### 3.1 窓・シード・対照群
- **窓固定**: 各年 `01-01T00:00Z` から **720h（30 日）× 12 非重複窓 = 8,640h**（年末余り除外）。3 都市 × 12 窓 = **36 窓**（主都市 Miami 12 窓＋Tokyo 12 窓＋Reykjavik 12 窓）。
- **新規未使用シード帯**（`noise_t` 生成専用、SplitMix64、窓単位 1 対 1・水増しなし）:
  - `dev2023` 36 窓: `882614001..882614036`
  - `eval2024` 36 窓: `882614101..882614136`
  - デモ介入検証シナリオ: `882614299`
- **単一窓辞書式スカラー**: **`U(w) := alive_steps(w) * 1_000_000 + E_body_final(w)`**。厳密保存則により全歩 `0 <= E_body_final(w) <= TOTAL_E = 200_000 < 1_000_000` かつ死亡時 `E_body_final(w) == 0` のため、単一窓内の `ΔU(w) = U_INTACT(w) - U_CTRL(w) > 0` は辞書式 `(alive_steps, E_body_final)` と数学的に厳密同値。
- **全主要 7 対照（すべて `W2` 必須比較）**:
  1. `MEM_RESET`（記憶 0・同予算較正）
  2. `BEST_LAG1_LINEAR`（1h 差分付き 11 特徴線形反射・同予算較正）
  3. `ALWAYS_SUN`（固定行動）
  4. `ALWAYS_WET`（固定行動）
  5. `YOKED_DATE_ADJ`（主因果対照：同都市・同一年内の ±1 窓対合入替［奇数 `w -> w+1`, 偶数 `w -> w-1`］、非重複・同季節・UTC 位相一致）
  6. `YOKED_CITY_SHIFT1`（循環置換：`Miami <- Tokyo`, `Tokyo <- Reykjavik`, `Reykjavik <- Miami`、自己対照 0）
  7. `YOKED_CITY_SHIFT2`（循環置換：`Miami <- Reykjavik`, `Tokyo <- Miami`, `Reykjavik <- Tokyo`、自己対照 0）
  - （副対照・参考併記：`ALWAYS_REST`, `YOKED_DATE_HALF`［6 窓シフト］, `BEST_LAG1_LINEAR_FREE`［`mcost = 0` 参考］, `ORACLE`［理論上限・未来遮断対象外］）

### 3.2 較正前診断（`PRE_DIAG`）と較正後 `dev` 確認（`POST_DEV_DIAG`）
- **較正前診断（`PRE_DIAG`、`dev2023`、物理環境単体）**:
  - 資源系列 `R_sun, R_wet` は **採取なし純気象駆動（`ALWAYS_REST` 下の自然湧出・減衰系列）** で一意定義。
  - 判別ラベルは 2h コミットメント遅延と一致させた **時刻 `t + 2` の `R_sun(t+2) > R_wet(t+2)`**（`t ∈ 1..718`）。
  - `PRE-1`: 固定 64 層別ビン（5 変数の固定基準 0 上/下 = 32 通り × `Δ1_P > 0` 2 値）で両ラベルが各 5% 以上混在する state-aliased ビンの標本被覆率 **`>= 0.25`**。
  - `PRE-2`: 固定リッジ線形分類器（`λ = 10`、`dev2023` 奇数窓学習→偶数窓テスト）で `INTACT` 11 特徴 vs `BEST_LAG1_LINEAR` 11 特徴の時刻 `t + 2` 判別精度差 **`>= +0.08 (+8.0 pt)`**。
  - **いずれか未達なら較正せず即 `STOP_REDESIGN`（`eval2024` 未取得のまま停止）**。
- **較正後 `dev` 確認（`POST_DEV_DIAG`、`dev2023` 較正完了後・第 2 凍結前）**:
  - `POST-1`: `CURIOSITY_EXT`（`alpha = 4, noisy = true`）が **`(wins >= 30/36) && (mean(Δalive) >= 100.0 || (mean(Δalive) >= 0.0 && n_both_alive >= 1 && mean(ΔE_final_both_alive) >= 500.0))`** を満たすこと。
  - `POST-2`: 全 36 窓全歩で `INTACT` の `mcost ∈ 0..4`（`mcost == 0` 歩の割合を開示）かつ下記 `W1〜W4` が `dev2023` で全 PASS すること（未達なら第 2 凍結・`eval2024` 取得へ進まず安全停止）。

### 3.3 ハードゲート `W1〜W4`（すべて AND・緩和ゼロ）
- **W1（物理・保存則・UTC 連続性・未来遮断）**:
  - 全 36 窓×全群で `cons_err_max == 0`, `neg_pool == 0`, バッチ一致 `diff == 0`, UTC 連続時刻（`dev2023 = 8832h`, `eval2024 = 8784h`）・欠測 0・重複 0・キャッシュ再量子化ビット一致。
  - **未来遮断試験**（`ORACLE` は理論上限参照のため対象外）: 全非オラクル群で物理列 `env_weather[1..720]` と感覚列 `obs_weather[1..720]` を分離し、各窓内相対時刻 `t_split ∈ {120, 360, 600}` 以降を極端値へ改変したとき、`t < t_split` の全状態・行動・プールが 1 ビット完全一致すること。
- **W2（実気象・多時間スケール因果優位）**:
  1. **主都市 Miami Beach（12 窓）**: 主要 7 対照すべてに対し `ΔU(w) > 0` の勝数 **`>= 9/12`** かつ **`median(ΔU) >= 300`**。
  2. **全 3 都市合算（36 窓）**: 主要 7 対照すべてに対し `ΔU(w) > 0` の勝数 **`>= 27/36`** かつ **`median(ΔU) >= 300`**。
     - （反証条件：`YOKED_DATE_ADJ` ±1 窓未達で `YOKED_DATE_HALF` 6 窓のみ通過した場合、優位は季節情報由来と読み `W2 FAIL` とする）
  3. **3 尺度アブレーション（`NO_FAST`, `NO_MID`, `NO_SLOW`）**: `EQUAL_COST`・`SAVED_COST` 両方を併記し、**`EQUAL_COST` において 3 尺度すべてが** 36 窓平均で **`(mean(Δalive) >= 6.0) || (mean(Δalive) >= 0.0 && n_both_alive >= 1 && mean(ΔE_final_both_alive) >= 100.0)`** を満たすこと（生存が改善し体力だけ落ちたケースや、両者完走 0 件での体力救済は不成立）。
- **W3（外付け好奇心陽性対照・通訳一方向隔離）**:
  - `CURIOSITY_EXT` が `POST-1` 同一の崩壊条件を満たすこと。
  - `INTACT`（`alpha = 0`）は `PROBE_NOISE == 0`、かつ `noisy = false` vs `noisy = true` で全 36 窓ビット完全一致。
  - 一方向読み取り専用通訳（外部通信 0・静的違反 0・遅延影響込み軌跡差 `0`・現象的主張語句ヒット `0`・UI `innerHTML` `0`）。
- **W4（ライセンス隔離・オフライン・HTTP セキュリティ）**:
  - リポジトリ追跡ファイル（`git ls-files`）および `experiments/ubm_*` に実測気象生データ・CC BY-NC 派生物・禁止拡張子 0 件（既存 `experiments/trm-data/*.npy` のみ限定除外）。
  - `ubm_3_server.jl`・`run_ubm_3.jl` 等に外部 HTTP 送信コード 0 件、CC BY 4.0 帰属表記確認 PASS。
  - `127.0.0.1` 限定バインド、Host/Origin/Token/Content-Type/BodyCap/404/409 全拒否＆状態不変、ライブキャッシュ再読込は停止/リセット時のみ原子切替。

### 3.4 2 段凍結プロトコル
1. **第 1 凍結（`experiments/freeze-ubm-3-dev.txt`）**: 実装・単体試験・`codex-lab` 独立 I-R（`ALL ACCEPT`）通過後、`dev2023` 実行前に凍結 → `PRE_DIAG` → 決定論較正（1 回のみ）→ `POST_DEV_DIAG` & `dev` 36 窓検証。未達なら `eval2024` を取得せず安全停止。
2. **第 2 凍結（`experiments/freeze-ubm-3-eval.txt`）**: `dev` 全関門 PASS 後、固定重みを含む全コード・定数・予測・取得仕様を凍結 → 初めて `fetch_weather.py --split eval2024` で 2024 年データを取得・連続性検査・SHA 記録 → **`--mode eval` を 1 回限り実行**（未達でも再調整せずそのまま報告して `UBM-3` を閉鎖）。

---

## 4. デモ専用 UI と人間気象ショック介入（P4）

- `127.0.0.1:8765` 単一ファイル HTML/Canvas UI（外部 CDN ゼロ・`textContent` 専用・`phenomenal_claim = not_certified` 常時表示）。
- 表示項目：都市選択（Miami Beach / Tokyo / Reykjavik）・データ種別（`dev2023` / `eval2024` / `live`［取得日時・実測/予報区別・CC BY 4.0 帰属明記］）・実気象メータ＆24h グラフ（気温・湿度・降水量・気圧・日射量・熱ストレス係数）・3 カラム比較（`INTACT` vs `MEM_RESET` vs `YOKED_DATE_ADJ`［`YOKED_CITY_SHIFT1/2` / `BEST_LAG1_LINEAR` 切替可］）・一方向読み取り専用通訳。
- **デモ専用介入（`DEMO_INTERVENED` 分岐 ID 刻印・検証集計から完全隔離）**:
  - 次の未開始歩 `t_next = t + 1` 以降のみに「スコール」「猛暑波」「日射遮蔽」を環境気象列へ注入（全群の物理環境へ同一適用、`YOKED` の感覚入力は固定、エネルギー直接操作なし→保存則完全維持）。
  - 実気象値と介入差分を UI で別表示し、原系列・適用歩・変更量・分岐 ID を監査ログ記録。
  - **単体反証試験（必須）**: ① 介入前接頭辞のビット差 `0`、② 同一ログ再生差 `0`、③ 描画速度・通訳・キャッシュ更新による進行中軌跡差 `0`、④ **介入後も生存する試験例で介入直前確定済み 2 行動（`commit_queue[1..2]`）の実行順不変と新気象での費用一致**、⑤ **途中死亡する試験例で残りのコミット行動が実行禁止（`DEAD`・消費 0・収穫 0）となること**。
