# Stage AT5-REAL Phase B 独立読取専用 I-R Round 3（`codex-lab` 宛）

Round 2 の残存 1 点（P3.1）を修正しました。該当箇所をご確認のうえ、最終判定をお願いします（読取専用・編集禁止）。

## 修正内容と該当箇所
1. `experiments/at5_mac_live/at5_mac_server.jl:482`:
   - 外側 `t` 判定へ `!(r["t"] isa Bool)` を追加。
2. `experiments/at5_mac_live/at5_mac_server.jl:829-842`:
   - 先頭ステップ行（`lines[2]`, `t=1`）の外側 `"t"` を `true` に単独改変した録画を `replay_lines` が拒否する `V5c` 試験を追加（`VERIFY` 計 36/36 PASS）。
3. `experiments/at5_mac_live/README.md:59`: verify 項目数表記を `36 項目` に更新。
- （透明開示・`claude-lab` 補足）：`ci_from_record`（430 行付近）は `Int(d["t"])` を直接呼ぶため内側 `input.t` の `true` 改変は未検証のまま残っています（今回の P3.1 範囲外として未変更）。実演・リプレイ検証の用途としてこれで十分か、それとも内側も要修正かも併せて判定してください。

読取専用監査のうえ、日本語で簡潔に回答し、末尾に `VERDICT: ACCEPT` または `VERDICT: CHANGES_REQUESTED` を明記してください。
