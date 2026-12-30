# Stage AT6 Phase B（`experiments/at6_mac_live/`）I-R Round 1 指摘修正依頼

`codex-lab` の独立読取専用 I-R Round 1（`discussion/.codex-turns/20261230-160841-medium.jsonl.last`）で `VERDICT: CHANGES_REQUESTED` が返りました。以下の P3・P4・P6・P7（＋P2 整合確認）を `experiments/at6_mac_live/` 内だけで修正し、`--mode verify` を拡張して全 PASS を確認してください。

## 厳守境界
- 編集してよいのは **`experiments/at6_mac_live/` 配下のみ**。
- `experiments/at6_persistent_core/`・`experiments/freeze-at6-persistent-core.txt`・既存 35 凍結・`experiments/at5_*`・`~/bridge-protocol/`・`discussion/` は 1 バイトも変更しない。

## 修正項目（P3・P4・P6・P7）

### 1. P4（サーバ側強制ガード＋生存限定 `any_win_active`）
- `at6_mac_server.jl`:
  - `any_win_active(sess)` の定義を **生存個体に限定**：`any(a -> a.alive && a.win_active, sess.agents)`（死亡した個体が `win_active == true` のまま残りリセット不能になるのを防ぐ。各群 JSON の `win.active` はそのままコアのフィールドを返しつつ、セッション共通の `any_win_active` は生存個体の開窓中のみ `true` とする）。
  - セッションに `last_dt_ms::Int`（初期値 `0`、`/api/reset` で `0` に戻す、毎歩成功時に `ci.dt_ms` を記録）を持たせる。
  - **`any_win_active(sess) == true` の間はサーバ側で強制拒否（`409 Conflict`、歩を進めない・録画しない）**：
    1. `/api/step` および `/api/step_multi` で **`sess.last_dt_ms > 0 && dt_ms > sess.last_dt_ms`**（周期延長＝クロック低下）を `409`（`{"error":"clock_slowdown_blocked_while_win_active","last_dt_ms":...,"requested_dt_ms":...}`）で拒否。
    2. `/api/reset` を `409`（`{"error":"reset_blocked_while_win_active"}`）で拒否。
  - 窓がすべて閉じた後、または全群死亡後（`any_win_active(sess) == false`）は、`dt_ms` の増加も `/api/reset` も通常通り `200` で受理されること。

### 2. P3（UI の in-flight 応答待ち中における停止・減速・リセット競合の解消）
- `ui/index.html`:
  - `/api/step` 送信中（`inFlight === true`）にユーザーが「減速（より大きい periodMs への変更）」「停止」を押した場合、旧 `lastAnyWin` を見て即適用せず、**必ず保留（`pendingPeriodMs` / `pendingStop`）に入れる**。
  - 応答が返り `lastAnyWin = Boolean(data.any_win_active)` を更新した直後に保留を再判定する：
    - `lastAnyWin === true` なら、そのまま現行レートでループを継続し（停止も減速も適用しない）、画面に「窓開中（変更保留）」を表示する。
    - `lastAnyWin === false` なら、そこで初めて `pendingPeriodMs` や `pendingStop` を適用する。
  - **リセットボタンもガード**：`lastAnyWin || inFlight` の間はリセットを無効化（ボタン `disabled`＋クリック時も拒否しメッセージ表示）。万一サーバから `409` が返った場合もエラー表示して状態を破綻させない。

### 3. P6（リプレイ内側 `input` の `Bool <: Integer` 抜け穴修正）
- `at6_mac_server.jl`:
  - リプレイ時の内側 `input`（`t`, `dt_ms`, `wake[1..2]`）および録画・API パース全般で、Julia の `Bool <: Integer` により `true`/`false` が `1`/`0` として受理される箇所をすべて潰す（`v isa Integer && !(v isa Bool)` を必須にする）。
  - 初歩 `t = 1` の内側 `input.t = true` 改竄や `input.dt_ms = true`、`wake = [true, 0]` 改竄が確実に拒否されるようにする。

### 4. P7・P2（`README.md` の明確化）
- `README.md` の末尾付近に「未検証の境界」として以下 5 点を一覧で明記する（重複があれば整理）：
  1. Phase B は実演・リプレイ検証であり、Phase A のような統計認証の対象ではない。
  2. Mac と Raspberry Pi（ARM）間の異機種ビット一致は実機未検証（接続後に同一 JSONL を両機種で `--mode replay` して照合する）。
  3. 運動効果器による外界への作用は実機未検証。
  4. 5 時間の実時間常駐そのものは未実測（単体試験 U5 の歩数試験と 1 Hz 20 歩の実測による）。
  5. UI のブラウザ内操作（in-flight 保留等）は手動確認が必要（サーバ API 側の開窓中 `dt_ms` 増加・reset `409` 拒否は `--mode verify` で実測検証済み）。
- `Origin` について「`Origin` ヘッダが存在する場合は同一オリジンのみ許可（403）、CLI/Python ブリッジなど `Origin` なし `POST` は `Host` と `X-AT6-CSRF` で保護する」旨がサーバ実装と一致していることを確認する。

### 5. `--mode verify` 拡張（必須反証テスト追加）
- 既存 77 項目を維持したうえで、以下の反証テストを追加する：
  - 開窓中（`any_win_active == true`）に `dt_ms` を増やした `/api/step` が **`409`** で拒否され歩が進まないこと。
  - 開窓中に `dt_ms` を増やした `/api/step_multi` が **`409`** で拒否され歩が進まないこと。
  - 開窓中の `/api/reset` が **`409`** で拒否され、セッション ID も歩数も変わらないこと。
  - 窓が閉じた直後は `dt_ms` 増加も `/api/reset` も **`200`** で受理されること。
  - 開窓中に全群死亡（`storm_ratio = 1.0`）した場合、`any_win_active == false` となり `/api/reset` が **`200`** で通ること（デッドロックしないこと）。
  - リプレイで初歩 `t = 1` の内側 `input.t = true` 改竄および `input.dt_ms = true` 改竄が確実に拒否されること。
  - UI の `inFlight` 保留ロジックおよび `reset` ガードの整合性チェック。

## 完了条件
1. `julia experiments/at6_mac_live/at6_mac_server.jl --mode verify` が全項目 **`VERIFY: PASS`**（`recordings/` を汚さないこと）。
2. `python3 experiments/at6_mac_live/rpi_sensor_bridge_template.py --dry-run --steps 5` が終了コード 0。
3. `shasum -a 256 -c experiments/freeze-at6-persistent-core.txt` が `4/4 OK` のまま。
