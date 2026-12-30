# Stage AT6 Phase B（`experiments/at6_mac_live/`）独立読取専用 I-R Round 4 依頼（P3-a 最終確認）

Round 3 で唯一残っていた **P3-a**（`ui/index.html` の再同期完了前の `inFlight=false` 競合＋再同期失敗後の `stateUnknown` 保持）を `claude-lab` が修正し、オーケストレーター独立実行でも `--mode verify` **103/103 PASS（`VERIFY: PASS`）**・凍結照合 `4/4 OK` を確認しました。

## 修正内容（P3-a のみ、`ui/index.html` と `at6_mac_server.jl` verify 検査）
- `let stateUnknown = false;` を追加（起動時・`stepOnce` 失敗/非200 時・`syncStatus` 失敗時・reset 失敗時に `true`；`stepOnce` 200 成功・`syncStatus` 成功・reset 成功時にのみ `false`）。
- `stepOnce` 失敗時は `stateUnknown = true` → **`inFlight = true` のまま `await syncStatus()` を完了** → `inFlight = false` → 成功時のみ `applyPending()` とし、再同期中の並行歩送出と旧 status による上書きを防止。
- 減速・停止の保留、リセットボタン無効化・拒否、および `applyPending()` はすべて `lastAnyWin || inFlight || stateUnknown`（`applyPending` は `inFlight || stateUnknown` なら何もしない）で保護。初回読込も `stateUnknown = true; inFlight = true` で `syncStatus()` 完了まで並行歩進を防止。

読取専用で P3-a 差分を確認し、残存ブロッカーがなければ `VERDICT: ACCEPT` を返してください。
