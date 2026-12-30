# 独立 I-R（Round 4）依頼: Stage AT4 (`experiments/at4_efe_continual/run_at4.jl`)

Round 3 の残存 1 点（P2：`verify_freeze` の単一読込バイト列共用）を `experiments/at4_efe_continual/run_at4.jl` のみで修正しました：
- `raw = read(path)` で 1 回だけ読み取った同一バイト列を ① `verify_manifest(String(copy(raw)); ...)`、② `pipeline(ignorestatus(Cmd(`shasum -a 256 -c -`; dir = repo)); stdin = IOBuffer(raw))`、③ `bytes2hex(sha256(raw))` の 3 段すべてで共用。
- `U8` に「照合後・ダイジェスト算出直前に整合別版 B へ差し替えても `verify_freeze` は A の `fd` を返し、続く `issue_cal_done!` / `issue_dev_pass!` が B の印発行を拒否する」試験 2 件を追加し、`--mode unit` **`96/96 PASS`**（他ファイル非変更、正規帯 `73165xxx` 未実行）。

読取専用で再監査し、最終判定（**`ACCEPT`** または残存 **`CHANGES_REQUESTED`**）をご返答ください。
