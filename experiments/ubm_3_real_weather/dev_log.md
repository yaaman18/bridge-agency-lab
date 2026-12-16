# UBM-3 開発・検証ログ（`experiments/ubm_3_real_weather/dev_log.md`）

- **実施日**: 2026-12-14
- **ブランチ**: `feat/ubm-route12`（承認 `#117`・ユーザー指示「とりあえず今やってる現実環境で進めて。」）
- **設計正本**: `discussion/notes/D-UBM-3-REAL-WEATHER-ECOSYSTEM.md`（r1.0, SHA-256 `f2fb41844834b80d23108bf7f9c4278c09ae9c27c3fa59f42d7bbf85d28e55bb`）
- **主張射程**: 実気象時系列（Open-Meteo CC BY 4.0、Miami Beach / Tokyo / Reykjavik）を駆動源とする部分観測・遅延海岸生態モデル下での厳密 `Int64` 3 尺度代謝記憶の因果優位検証。`phenomenal_claim = :not_certified` 固定。

---

## 1. D-round・実装・独立 I-R・第 1 凍結

- **3 社並列 D-round（4 往復完全合意）**:
  - Round 1〜4 を経て `claude-lab`（`P1..P4 ALL ACCEPT`）・`codex-lab`（`P1..P4` 異議ゼロ）で設計正本 r1.0 を確定。
- **I 段実装（`claude-lab`）**:
  - Round 1（`discussion/.claude-turns/20261214-104918-code-medium.json`）: 7 ファイル一式作成、`fetch_weather.py --self-test` PASS、`run_ubm_3.jl --mode unit` `ALL_UNIT_PASS`。
  - Round 2（`discussion/.claude-turns/20261214-111617-code-low.json`）: `codex-lab` Round 1 の 6 件（凍結厳密 9/10 行照合・リダイレクト接続前 URL 検証＆残存 3 種非上書き・`_d1` 負温度 `-0.1` 修正・進行中キャッシュ再読込 409 拒否・`started.stamp` `O_CREAT|O_EXCL` 排他作成・`eval` 時 `dev_cache_sha256` 厳密照合）をすべて修正し、`--mode unit` `ALL_UNIT_PASS`（Neon 独立再実行でも 21.7s `ALL_UNIT_PASS` 確認）。
- **独立 I-R（`codex-lab`）**:
  - Round 1（`discussion/.codex-turns/20261214-111320-medium.jsonl`）: 6 challenge / 2 clarify → `P5 defer`。
  - Round 2（`discussion/.codex-turns/20261214-112409-low.jsonl`）: **`P1..P5 ALL ACCEPT`（厳密 9 行の第 1 凍結可）**。
- **第 1 凍結**: `experiments/freeze-ubm-3-dev.txt`（厳密 9 行、`sha256 = 6a5167b2ab504bcb848d3be7b8fa820b74ecb22546bea594d8a0688de98196a0`、9/9 OK、全 UBM 凍結 52/52 OK）。

---

## 2. `dev2023` 実測気象初取得と `--mode dev` 1 回限り実行結果

- **初取得（第 1 凍結後）**: `fetch_weather.py --split dev2023`（Open-Meteo Archive API、CC BY 4.0、リポジトリ外 `/Users/yamaguchimitsuyuki/.cache/ubm_3_weather/dev2023/` へ隔離保存）：
  - `miami_beach`（`raw_sha256 = 18e4b69e...`）: UTC 連続 8,832h、欠測 0・重複 0
  - `tokyo`（`raw_sha256 = 8bb95bfa...`）: UTC 連続 8,832h、欠測 0・重複 0
  - `reykjavik`（`raw_sha256 = e7d20c09...`）: UTC 連続 8,832h、欠測 0・重複 0
  - **`eval2024` は 1 バイトも取得していない（`~/.cache/ubm_3_weather` 内は `dev2023` のみ）**。
- **実行出力**: `experiments/ubm_3_real_weather/out/dev_report.txt`（終了コード `1`、所要 2.5s）
- **最終判定**: **`PRE_DIAG STOP_REDESIGN`（`DEV_FAIL`・較正せず即安全停止、`eval2024` 未取得完全保護）**

| 項目 | 事前予測（`ubm_3_predictions.toml`） | 合格閾値 | 実測値（`dev2023` 36 窓, `n=25848`） | 判定 |
| :--- | :---: | :---: | :---: | :---: |
| `freeze (dev)` | 9/9 OK | 厳密 9 行一致 | `OK (9/9)` | **PASS** |
| `W1 data`（UTC 連続・欠測 0・再量子化一致） | OK | 欠測 0・一致 | `8832h × 3 OK` | **PASS** |
| `PRE-1`（state-aliased ビン被覆率） | `0.45`（外れ） | `>= 0.25` | **`0.0`（`0/64` ビン）** | **FAIL** |
| `PRE-2`（`t+2` リッジ判別精度差 `INTACT - LAG1`） | `+0.14`（外れ） | `>= +0.08` | **`0.0`（`0.9969 vs 0.9969`）** | **FAIL** |
| 参考: `pos_rate`（`R_sun(t+2) > R_wet(t+2)` 比率） | — | — | **`0.9985`（99.85%）** | 片寄り確定 |

---

## 3. 確定原因（`dev2023` 読取専用要約統計）

| 都市（2023, `n=8832h`） | 気温 (°C, min/med/max) | 湿度 (%, med) | 降水あり割合 | 全時間平均降水 (mm/h) | 日射平均 (W/m²) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| Miami Beach | `5.4 / 25.2 / 34.1` | `78%` | `24.9%` | `0.23` | `215.0` |
| Tokyo | `-6.1 / 16.5 / 39.4` | `73%` | `15.5%` | `0.16` | `176.1` |
| Reykjavik | `-16.5 / 5.1 / 18.6` | `81%` | `30.8%` | `0.19` | `84.2` |

- **原因（算術的確定・`claude-lab` 事前推論が完全的中）**:
  1. 降水正規化 `x_P = fld(Prec_d1 * 256, 50)`（`5.0 mm/h` で `256`）に対し、実測 3 都市の全時間平均降水は `0.16〜0.23 mm/h`（`x_P` 平均わずか `~8〜12`）。そのため `in_wet = (P_mid*3 + P_slow*2) >> 4 ≈ 3/h` しか湧かず、常時 `evap_wet = 12..36/h` に負けて `R_wet` がほぼ常時 `0` 付近に潰れた。
  2. 一方、`Dry_slow = 256 - P_slow ≈ 246` のため日射ゼロの夜間でも `in_sun >= (246*2) >> 4 = 30/h` が流入し続け、`wash_sun = 10` を常に上回って `R_sun` が常時上限 `1200` に張り付いた。
  3. 結果として **99.85% の時刻で `R_sun > R_wet`** となり、`PRE_DIAG` 安全弁が較正前に正しく `STOP_REDESIGN` を発動して `eval2024` を完全保護した。

---

## 4. 非変更・規律確認
- `experiments/freeze-ubm-3-dev.txt`（9/9 OK）および既存全 37 凍結（累計 38 凍結 151/151 OK）・`~/bridge-protocol/`・`~/universal-brain/`・`experiments/ubm_0a..2r2/` は一切非変更。
- `eval2024` は 1 バイトも取得していない。`git commit`/`push` なし、`phenomenal_claim = :not_certified` 固定。
