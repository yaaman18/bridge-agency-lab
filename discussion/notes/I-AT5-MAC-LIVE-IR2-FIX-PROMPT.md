# Stage AT5-REAL Phase B I-R Round 2 残存 1 点修正依頼（`claude-lab`）

`codex-lab` 独立 I-R Round 2（`.codex-turns/20261230-085156-low.jsonl.last`）で P2.1 / P4 / P4.1 / P4.2 は `accept`、残存 1 点（P3.1）のみ修正要求がありました。`experiments/at5_mac_live/at5_mac_server.jl` のみ最小修正してください。

## 修正内容（2 行＋README の項目数更新）
1. `experiments/at5_mac_live/at5_mac_server.jl:482`:
   - `(r["t"] isa Integer && !(r["t"] isa Bool) && r["t"] == n + 1) || return (false, n, "outer t $(r["t"]) != expected $(n + 1)")`
   - （念のため `ci_from_record` 内でも `t` 等が `Bool` を受けないか確認し、もし `as_int` 経由なら `!(x isa Bool)` 済みであることを確認）
2. `experiments/at5_mac_live/at5_mac_server.jl:829-836`:
   - 先頭ステップ行（`lines[2]`、`t=1` の行）の `"t"` を `true` へ改竄した録画が `replay_lines` で拒否される `V5c` 試験を 1 件追加すること（`VERIFY` 計 36 項目）。
3. `experiments/at5_mac_live/README.md` の verify 項目数表記を `36 項目` に揃えること。

## 完了条件
- `julia experiments/at5_mac_live/at5_mac_server.jl --mode verify` が `36/36 VERIFY: PASS` すること。
- `shasum -a 256 -c experiments/freeze-at5-r2-real-core.txt` が `4/4 OK` であること。
