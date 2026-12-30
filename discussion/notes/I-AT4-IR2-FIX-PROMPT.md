# I-R Round 2 最小修正指示書: Stage AT4 (`experiments/at4_efe_continual/run_at4.jl` のみ)

`codex-lab` 独立 I-R Round 2 で残存した **P2（TOCTOU：CAL/DEV 走行中のファイル・凍結差替え防止）** のみ `experiments/at4_efe_continual/run_at4.jl` を修正せよ（P4・P5 の仕様文言 2 行はオーケストレーターが訂正済み、`at4_core.jl` / `predictions.md` / `README.md` / 既存 31 凍結 / `~/bridge-protocol/` は非変更、正規帯 `73165xxx` 絶対未実行）。

## 修正内容（P2）
1. `verify_unchanged_freeze(fd; path=FREEZE)` 相当のヘルパーを追加し、発行直前の `verify_freeze(path) == fd`（さらに DEV は開始時に記録した `at4_core.jl` / `run_at4.jl` / `FREEZE` の 3 つの SHA-256 との完全一致）を検証して、1 つでも開始時と違えば即 `error(...)` で印の発行を拒否せよ。
2. `cal_done.stamp` 発行関数（例：`issue_cal_done!(dir, rho, fd; freeze=FREEZE)`）および `dev_pass.stamp` 発行関数（例：`issue_dev_pass!(dir, rho, snap; root=ROOT, freeze=FREEZE)`、`snap = (core, run, fd)` を開始時に取得）として切り出し、`cal_body` / `pass_body` には再ハッシュ値ではなく **開始時ハッシュ `fd`（および開始時 `core/run` ハッシュ）を検証済み固定値として** 書き込むようにせよ。
3. `U8` に以下 2 件のユニット試験を追加せよ：
   - 走行途中（開始時スナップショット取得後）に一時フォルダ内のファイルと凍結マニフェストを整合する別版へ差し替えた場合、`issue_cal_done!` が拒否し `cal_done.stamp` を発行しないこと。
   - 同様に走行途中の整合差替えに対し、`issue_dev_pass!` が拒否し `dev_pass.stamp` を発行しないこと（かつ非差替え時は正常発行）。
4. 修正後、`julia experiments/at4_efe_continual/run_at4.jl --mode unit` を実行し全件 PASS（`UNIT: PASS`）を確認して簡潔に報告せよ。
