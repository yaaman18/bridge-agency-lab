# Stage AT6 Phase B（`experiments/at6_mac_live/`）I-R Round 3 残 1 点修正依頼（P3-a のみ）

`codex-lab` 独立 I-R Round 3（`discussion/.codex-turns/20261230-172228-low.jsonl.last`）で P2・P3-b も `accept` となり、残存は **P3-a 1 点（`ui/index.html` の再同期競合＋再同期失敗後の状態不明フラグ）のみ** です。`experiments/at6_mac_live/` 内だけで修正し、`--mode verify` を更新して全 PASS を確認してください。

## 厳守境界
- 編集してよいのは **`experiments/at6_mac_live/` 配下のみ**（実質 `ui/index.html` と `at6_mac_server.jl` の verify 静的検査のみ）。
- `experiments/at6_persistent_core/`・`experiments/freeze-at6-persistent-core.txt`・既存 35 凍結・`experiments/at5_*`・`~/bridge-protocol/`・`discussion/` は 1 バイトも変更しない。

## 修正内容（P3-a のみ）
1. **`ui/index.html`**:
   - 状態不明フラグ `let stateUnknown = false;` を追加する（起動時・`stepOnce` 失敗/非200 時・`syncStatus` 失敗時は `stateUnknown = true`、`stepOnce` 200 成功または `syncStatus` 成功で確定したときだけ `stateUnknown = false` に戻す）。
   - `stepOnce()` 内で失敗または非 200 応答（409 等）になったとき、**`inFlight = true` を維持したまま `await syncStatus()` を完了させ、その後に初めて `inFlight = false` に戻す**（これにより、`syncStatus()` の応答が遅延している間に次の tick の `stepOnce()` が並行送出されて古い status が新しい開窓状態を上書きする競合を根絶する）。
   - 減速（`periodMs` 増加）・停止・リセットの各操作および `applyPending()`・UI ボタン無効化の判定条件を **`lastAnyWin || inFlight || stateUnknown`** とする。
     - 再同期が失敗した（`stateUnknown === true`）間は、旧 `lastAnyWin === false` が残っていても停止・減速・リセットを即適用せず保留・ブロックし、次に 200 応答または `syncStatus()` 成功で状態が確定したときに初めて `applyPending()` で再判定する。
   - 初回読込の `syncStatus()` が走っている間も `inFlight` または `stateUnknown` で守られ、並列歩進が起きないこと。
2. **`at6_mac_server.jl`（`--mode verify`）**:
   - `V2k / V2l / V2m` 等の静的検査を、① `await syncStatus()` 完了後に `inFlight = false` となる順序、② `stateUnknown` により再同期失敗後も旧 `lastAnyWin` で停止・減速・リセットが実行されないこと、を確認する形へ更新・追加する。

## 完了条件
1. `julia experiments/at6_mac_live/at6_mac_server.jl --mode verify` が全項目 **`VERIFY: PASS`**（`recordings/` を汚さないこと）。
2. `shasum -a 256 -c experiments/freeze-at6-persistent-core.txt` が `4/4 OK` のまま。
