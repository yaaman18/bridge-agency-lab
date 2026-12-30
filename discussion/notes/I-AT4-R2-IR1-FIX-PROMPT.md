# I-R Round 1 最小 1 点修正指示書: Stage AT4-r2 (`experiments/at4_r2_efe_continual/run_at4_r2.jl` のみ)

`codex-lab` 独立 I-R（r2 Round 1）で残存した **P3（`U9` の `RunRes` `Float64` フィールドのビット完全一致照合）** のみ `experiments/at4_r2_efe_continual/run_at4_r2.jl` を修正せよ（他ファイル非変更、新正規帯 `73166xxx` 絶対未実行）。

## 修正内容
1. `U9` の `RunRes` 比較ヘルパー（例：`runres_bit_eq(a, b)`）で、`Float64` フィールド（`a_ab`, `b_r3`, `c_r3` および型が `Float64` の任意フィールド）を `isequal` ではなく **`reinterpret(UInt64, va) === reinterpret(UInt64, vb)`** で厳密ビット比較せよ（その他フィールドと `state_hash` 照合は維持）。
2. `U9` に負の対照テスト 1 件を追加せよ：異なるペイロードを持つ 2 つの `Float64` NaN（例：`reinterpret(Float64, 0x7ff8000000000001)` vs `reinterpret(Float64, 0x7ff8000000000002)`）を `a_ab` に入れた `RunRes` 対に対し、`runres_bit_eq` が確実に `false` を返すこと（同じビット列の NaN 同士は `true`）。
3. 修正後、`julia experiments/at4_r2_efe_continual/run_at4_r2.jl --mode unit` を実行し全件 PASS（`UNIT: PASS`）を確認して報告せよ。
