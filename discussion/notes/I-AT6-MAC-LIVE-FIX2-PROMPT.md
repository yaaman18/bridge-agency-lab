# Stage AT6 Phase B（`experiments/at6_mac_live/`）I-R Round 2 指摘修正依頼（残り 3 点のみ）

`codex-lab` 独立 I-R Round 2（`discussion/.codex-turns/20261230-171507-low.jsonl.last`）で `P1, P4, P5, P6, P7` はすべて `accept` となり、残り以下の 3 点（P2 1 点・P3 2 点）だけが指摘されました。`experiments/at6_mac_live/` 内だけで修正し、`--mode verify` を拡張して全 PASS を確認してください。

## 厳守境界
- 編集してよいのは **`experiments/at6_mac_live/` 配下のみ**。
- `experiments/at6_persistent_core/`・`experiments/freeze-at6-persistent-core.txt`・既存 35 凍結・`experiments/at5_*`・`~/bridge-protocol/`・`discussion/` は 1 バイトも変更しない。

## 修正する 3 点

1. **P2: Host と Origin の交差組を 403 で拒否（`at6_mac_server.jl`）**
   - `Host` が許可値（`127.0.0.1:<port>` または `localhost:<port>`）であることを確認したうえで、`Origin` ヘッダがある場合は **`lowercase(origin) == "http://" * lowercase(host)`**（同一オリジン厳密一致）を要求する。
   - `Host=localhost:<port>` + `Origin=http://127.0.0.1:<port>` および逆の交差組はどちらも `403` で拒否し、歩を進めないこと。
   - `--mode verify` に両方向の交差組 403 テストを追加する。

2. **P3-a: 通信失敗・状態不明時に保留を即適用せず再同期後に再判定（`ui/index.html`）**
   - `/api/step` がネットワークエラーや非 200 応答で失敗したとき（`finally` 等で無条件に `applyPending()` を呼ばないこと！）、状態不明のまま旧 `lastAnyWin` で `applyPending()` を実行してはならない。
   - 正常 200 応答時のみ `lastAnyWin = Boolean(data.any_win_active)` 更新直後に `applyPending()` を呼ぶ。
   - 失敗・409 時は保留を維持したまま `/api/status` で再同期（`syncStatus()` 等）を試み、再同期で確定した `any_win_active` を得た後に初めて `applyPending()` を判定する（再同期自体も失敗した場合は安全側として保留を適用せず維持）。

3. **P3-b: `status_json` への `last_dt_ms` 返却と再読込／409 後の周期復元（`at6_mac_server.jl`, `ui/index.html`）**
   - `at6_mac_server.jl`: `status_json`（および可能ならステップ応答にも）に `"last_dt_ms" => sess.last_dt_ms` を含める。
   - `ui/index.html`: `/api/status` 受信時（ページ初回読込・再読込・409 後・エラー後の再同期すべて）に、`data.any_win_active && Number.isInteger(data.last_dt_ms) && data.last_dt_ms > 0 && data.last_dt_ms < periodMs` なら、`periodMs` を `data.last_dt_ms` へ復元（レート選択 UI にも反映、選択肢外なら最小許可値や対応値に合わせ `periodMs = data.last_dt_ms` で送信）して 409 ループを起こさず継続できるようにする。
   - `--mode verify` に `/api/status` の `last_dt_ms` 確認（初期 0、10 Hz 100 ms ステップ後 100、reset 後 0）と、UI 側のエラー時保留維持＋`last_dt_ms` 復元検査を追加する。

## 完了条件
1. `julia experiments/at6_mac_live/at6_mac_server.jl --mode verify` が全項目 **`VERIFY: PASS`**（`recordings/` を汚さないこと）。
2. `shasum -a 256 -c experiments/freeze-at6-persistent-core.txt` が `4/4 OK` のまま。
