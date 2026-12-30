# Stage AT6 Phase B（`experiments/at6_mac_live/`）独立読取専用 I-R Round 3 依頼

Round 2 で残っていた 3 点（P2 交差組 403、P3-a 通信失敗時の保留維持＆再同期、P3-b `/api/status` への `last_dt_ms` 返却と再読込・409 後の周期復元）を `claude-lab` が修正し、オーケストレーター独立実行で `--mode verify` **103/103 PASS（`VERIFY: PASS`）** および凍結照合 `4/4 OK` を確認しました。
読取専用で修正 3 点を最終確認し、残存ブロッカーがなければ `VERDICT: ACCEPT` を返してください。

## 確認対象（Round 2 残 3 点）
1. **P2 (`at6_mac_server.jl`)**: `Host` 検証後、`Origin` がある場合は `lowercase(origin) == "http://" * lowercase(host)` を要求。`Host=localhost:<port>` + `Origin=http://127.0.0.1:<port>` および逆の交差組は 403 で歩を進めない（`V3s, V3t, V3u` で実 HTTP 検証済み）。
2. **P3-a (`ui/index.html`)**: `stepOnce` は 200 成功時のみ `lastAnyWin` 更新直後に `applyPending()` を呼び、通信失敗や 409 時は保留を残したまま `syncStatus()`（`/api/status` 再読込）で再同期して確定状態を得てから `applyPending()` を判定（再同期失敗時は保留を維持）。
3. **P3-b (`at6_mac_server.jl`, `ui/index.html`)**: `status_json` および歩の応答の双方に `last_dt_ms` を返却（`V8l, V8m, V8n` 実 HTTP 検証済み）。`syncStatus()` で `any_win_active && last_dt_ms > 0 && last_dt_ms < periodMs` なら `periodMs` を `last_dt_ms` に復元（選択肢外なら動的に選択肢追加）し、リロード・409 後の自動進行不能を解消。
