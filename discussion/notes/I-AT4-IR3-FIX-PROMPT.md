# I-R Round 3 最終 1 点修正指示書: Stage AT4 (`experiments/at4_efe_continual/run_at4.jl` のみ)

`codex-lab` 独立 I-R Round 3 で残存した **P2 の 1 箇所（`verify_freeze` の単一読込バイト列共用）** のみ `experiments/at4_efe_continual/run_at4.jl` を修正せよ（他ファイル非変更、正規帯 `73165xxx` 絶対未実行）。

## 修正内容（`run_at4.jl:53-61` と `U8`）
1. `verify_freeze(path = FREEZE; root = ROOT, spec = SPEC, repo = REPO, hook = nothing)`（または同等のテスト可能な最小フック/関数）を、**`raw = read(path)` で 1 回だけ読み取った同一バイト列 `raw`** を用いて以下 3 段すべてを実行する形に改めよ：
   - ① `verify_manifest(String(copy(raw)); root = root, spec = spec, repo = repo)`
   - ② `shasum -a 256 -c -` へ `IOBuffer(raw)` を標準入力（`pipeline(Cmd(\`shasum -a 256 -c -\`; dir = repo); stdin = IOBuffer(raw))`）として渡して 4/4 OK 確認
   - ③ `fd = bytes2hex(sha256(raw))`（ファイルから再読込せず、同一バイト列 `raw` から算出！）
   - （もし `hook !== nothing` なら ①② の直後・③ の直前に `hook()` を呼べるようにし、`U8` で「照合後・ダイジェスト算出直前にファイル＋マニフェストを整合する別版 B へ差し替えても、`verify_freeze` は依然として A の `fd` を返し、続く `issue_cal_done!` / `issue_dev_pass!` が B の印発行を確実に拒否すること」をユニット試験せよ！）
2. 修正後、`julia experiments/at4_efe_continual/run_at4.jl --mode unit` を実行し全件 PASS（`UNIT: PASS`）を確認して報告せよ。
