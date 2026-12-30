# Stage AT6 Phase B（`experiments/at6_mac_live/`）独立読取専用 I-R Round 2 依頼

Round 1 のご指摘（P2/P3/P4/P6/P7）に対し、`claude-lab` が `experiments/at6_mac_live/` 内だけで修正し、オーケストレーター独立実行でも `--mode verify`（**95/95 PASS**）・凍結照合（`4/4 OK`）を確認しました。
読取専用で修正箇所を独立監査し、`VERDICT: ACCEPT` または残存ブロッカーがあれば `VERDICT: CHANGES_REQUESTED` を返してください。

## 修正内容の要約
1. **P4（サーバ側強制ガード＋生存限定 `any_win_active`）**: `at6_mac_server.jl` で `any_win_active(sess) = any(a -> a.alive && a.win_active, sess.agents)`（死亡個体の `win_active` 残留によるデッドロック防止）とし、`sess.last_dt_ms` を導入。開窓中は `/api/step`・`/api/step_multi` の `dt_ms > last_dt_ms` と `/api/reset` を **`409 Conflict`** で拒否（歩を進めず録画もしない）。窓閉鎖後・全群死亡後は `200` で受理。`--mode verify` の `V8a..V8k` で実 HTTP 反証検証済み。
2. **P3（UI の in-flight 応答待ち中競合解消）**: `ui/index.html` で `inFlight` 送信中の減速・停止を必ず保留キューに入れ、応答で `lastAnyWin` を更新した直後に `applyPending()` で再判定（開窓中は継続維持・表示「窓開中（変更保留）」）。リスタートも `lastAnyWin || inFlight` 中は無効化＆クリック拒否、409 応答でも状態破綻なし。
3. **P6（`Bool <: Integer` 抜け穴修正）**: `at6_mac_server.jl` のリプレイ内側 `input`（`t`, `dt_ms`, `wake`, `valid`, 表示値）で厳密な非 `Bool` 整数/数値型検査を徹底。`V5d` に `input.t=true`, `input.dt_ms=true`, `wake=[true,0]`, `valid=[1,1]`, `x1[1]=true` の改竄拒否を追加検証済み。
4. **P2 / P7（`README.md` 明確化）**: `Origin` の仕様（ある場合は同一オリジン必須 403、CLI/Python の `Origin` なし POST は `Host` + `X-AT6-CSRF` で保護）および「未検証の境界」5 点（認証対象外・Mac〜RPi 異機種ビット一致未検証・運動効果器未検証・5 時間実時間常駐未実測・UI 操作は手動確認要／API 側 409 は実測済）を明記。
