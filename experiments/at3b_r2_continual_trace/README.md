# Stage AT3b-r2: r1.0 不合格後の最終最小改訂（`A@B` を `r = 3` の 6 入力へ・`N = 108`、`r3` 禁止）

- 仕様: `discussion/specs/S-AT3B-R2-CONTINUAL-TRACE.md` 確定版 r2.0（承認 `decisions-log.md #158`、改訂上限 `r2` 最終・`r3` 禁止）
- 状態（2026-12-22）: 実装済み・`--mode unit` PASS（81/81）・**未凍結**。正規帯 `73164xxx`（CAL / DEV / EVAL）は 1 本も走らせていない。
- 位置づけ: r1.0（`experiments/at3b_continual_trace/`）は `DEV 73163101..36` で G2.3 の `A@B_diff = 0.1358 < 0.15` だけが落ちて `AT3B_DEV_FAIL`。
  本 r2 はその結果を見たあとの改訂で、初回確認と同格には扱わない。r1.0 の `EVAL 73163201..36` は未開封のまま保護し、r2 は旧帯 `73163xxx` を常時拒否する。
- `phenomenal_claim = :not_certified` 固定。Lab 内仮定 `H-AT3B`。旧 `experiments/at3b_continual_trace/`・既存の凍結・`~/bridge-protocol` には触れていない（U9 で監査）。

## r1.0 からの変更（ホワイトリスト 2 点だけ）

1. `A@B(x) = snaps[2][1, 3] / 6`（`t = 390`、`cid = 1, r = 3` の 6 入力）。影響は G2.3・G2.4・G5（`A@B` 項が `snaps[2][1, 3] >= 5`）と P10/P15/P17/P19/P27/P28。
   旧 18 入力版 `A@B_all18` は判定外の併記診断として `report` に出す（`L2L`・`RANDOM_MEM_P03`・`NAIVE_ONLINE` の生存者平均と `nan0 − nan1` 差）。
2. `N = 36 → 108`（新帯 `CAL 73164701..808`・`DEV 73164101..208`・`EVAL 73164401..508`）。整数件数の閾値は厳密 3 倍、割合・差・中央値は不変。

`at3b_r2_core.jl` の r1.0 からの差分は、冒頭 3 行の注記・`module AT3bR2Core`・帯の定数（`OLD_RESERVED` の追加を含む）・帯ロックの分岐だけ。

## ファイル

| ファイル | 中身 |
|---|---|
| `at3b_r2_core.jl` | r1.0 の `at3b_core.jl` の写し（帯の定数と帯ロックだけ変更） |
| `run_at3b_r2.jl` | CLI（`--mode unit｜cal｜dev｜eval`）、U1〜U9 と G3 回帰、関門 G1〜G5（`N = 108`、`A@B(r=3)`）、P1〜P28 の機械照合、併記の診断、凍結の照合、O_EXCL の印 |
| `predictions.md` | 正規帯を開ける前の事前予測（P1〜P28）、改訂来歴、主張の射程、仮帯での通過率推定、反証条件 |
| `out/` | 走行の出力（`unit.log`、のちに `cal.log`・`cal_rho.txt`・`dev.log`・`eval.log`・各 `*.stamp`） |

## 手順

1. `julia --project=. experiments/at3b_r2_continual_trace/run_at3b_r2.jl --mode unit` → `UNIT: PASS`（済み、81/81）
2. 凍結: `shasum -a 256 experiments/at3b_r2_continual_trace/{at3b_r2_core.jl,run_at3b_r2.jl,predictions.md} discussion/specs/S-AT3B-R2-CONTINUAL-TRACE.md > experiments/freeze-at3b-r2-continual-trace.txt`
   （4 項目。README は凍結に入れない。cal / dev / eval はこの 4 項目の digest を照合してから走る）
3. `--mode cal`: `cal_started.stamp`（O_EXCL）→ `CAL 73164701..808` で `SPLIT_WALLET(ρ = 10..90)` → `ρ*` を `out/cal_rho.txt`。CAL は `ρ*` の選定専用で、閾値の再推定には使わない。
4. `--mode dev`: unit 再実行 → `dev_started.stamp`（O_EXCL）→ `DEV 73164101..208` を全 13 群で 1 回 → G1〜G5・P1〜P28 を `out/dev.log`。全 17 関門 PASS のときだけ `dev_pass.stamp`。
5. `--mode eval`: `dev_pass.stamp` が凍結の digest と合うときだけ → unit 再実行 → `eval_started.stamp`（O_EXCL）→ `EVAL 73164401..508` を 1 回だけ → `out/eval.log`。

DEV または EVAL で 1 関門でも落ちたら、`r3` 禁止により現行設計を公式に閉じる（事後救済なし）。

## ユニット試験（81 件）

試験の種は仮帯 `700001`・`700002`（既開封）と一時ディレクトリだけ。

- U1〜U7 と G3 回帰: r1.0 と同じ（中身は r1.0 の README を参照）。
- U8 印と照合: r1.0 と同じ項目に加え、帯ロックは `73164101`・`73164401`・`73164701`・`73164999` と旧帯 `73163101` の拒否、帯の大きさ（各 108・`73164xxx` の中・互いに素）。
- U9 r1.0 との 0 差分と旧凍結の不変（r1.0 のコアは `module R1Ref` の中に読み込むだけ）:
  - U9-1a 原文: 許した書き換えを r1.0 の文へ戻すと、冒頭 3 行以外が r1.0 の `at3b_core.jl` と全文一致。
  - U9-1b 定数: 帯以外の 46 個の定数が r1.0 と一致し、増えた名前は `OLD_RESERVED` だけ。r1.0 の帯はすべて r2 で拒否される。
  - U9-1c 走行: 仮帯 `700001` の全 13 群で、`RunRes` の全欄（`alive, surv, E_end, snaps, TB, TC, d_open2, d_max3, d_s1, writes, occ, upds` ほか）が r1.0 とビット一致。非空虚の確認つき。
  - U9-2 旧凍結: `experiments/freeze-at3b-continual-trace.txt` の 4 項目の SHA-256 が今も `4/4 OK`。

負の対照（一時ディレクトリの写しで実施。リポジトリのファイルは変えていない）: r2 コアの `C_CAP` を 29 にする → U4 の 2 件と U9-1a・1b・1c の 3 件で FAIL、
r1.0 の `predictions.md` の写しに 1 行足す → U9-2 で FAIL（`3/4 OK`）。仮帯 `700001..700004` で `report` と `judge` を走らせ、
`A@B_all18` の併記と G1〜G5・P1〜P28 の出力がエラーなく出ることも確かめた（`N = 4` なので件数の関門は落ちるのが正しい。判定の証拠にはしない）。
