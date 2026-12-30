# Stage AT3b: 運用中の重み更新（連続学習）× 痕跡の前順序 × 単一厳密保存財布

- 仕様: `discussion/specs/S-AT3B-CONTINUAL-TRACE.md` 確定版 r1.0（承認 `decisions-log.md #157`、改訂上限 `r2`・`r3` 禁止）
- 状態（2026-12-22）: 実装済み・`--mode unit` PASS・**未凍結**。正規帯 `73163xxx`（CAL / DEV / EVAL）は 1 本も走らせていない。
- `phenomenal_claim = :not_certified` 固定。Lab 内仮定 `H-AT3B`。`~/bridge-protocol` と既存の凍結対象には触れていない。

## ファイル

| ファイル | 中身 |
|---|---|
| `at3b_core.jl` | 環境（10 フェーズ・`T = 1,210`）、乱数 5 系統、`SharedCondTRM`（276 params、最大 342 MAC）／`NonRecMLP`（414 params、384 MAC）、状態ゼロ純粋 SGD、純粋 D1 FIFO 書庫、3 プール／4 プール財布、§3.3 の 1 歩、13 群、OPEN-2 と TRACE-1 r6 の探り、状態ハッシュ、CAL の ρ* 選定 |
| `run_at3b.jl` | CLI（`--mode unit｜cal｜dev｜eval`）、§6 のユニット試験、関門 G1〜G5、事前予測 P1〜P28 の機械照合、併記の診断、凍結の照合、O_EXCL の印 |
| `predictions.md` | 正規帯を開ける前の事前予測（P1〜P28）、探索来歴、主張の範囲、反証条件 |
| `out/` | 走行の出力（`unit.log`、のちに `cal.log`・`cal_rho.txt`・`dev.log`・`eval.log`・各 `*.stamp`） |

## 手順（切り出しまでの順）

1. `julia experiments/at3b_continual_trace/run_at3b.jl --mode unit` → `UNIT: PASS`（済み）
2. 凍結: `shasum -a 256 experiments/at3b_continual_trace/{at3b_core.jl,run_at3b.jl,predictions.md} discussion/specs/S-AT3B-CONTINUAL-TRACE.md > experiments/freeze-at3b-continual-trace.txt`
   （4 項目。README は結果を書き足すので凍結に入れない。cal / dev / eval はこの 4 項目の digest を照合してから走る）
3. `--mode cal`: `cal_started.stamp`（O_EXCL）を取り、`CAL 73163901..36` で `SPLIT_WALLET(ρ = 10..90)` を走らせ、
   `(完走数, median E_end, mean RMST)` の辞書式最大（同点は最小 ρ）を `out/cal_rho.txt`・`out/cal.log` に書く。`cal_rho.txt` があれば拒否。
4. `--mode dev`: unit を再実行 → `dev_started.stamp`（O_EXCL、既存なら即エラー）→ `DEV 73163101..36` を全 13 群で 1 回 → G1〜G5 と P1〜P28 を
   `out/dev.log` へ。全関門 PASS のときだけ `dev_pass.stamp`（中身は凍結の digest）を出す。最後に関門外の付録として `c_base ±10%`
   （198/281 と 242/343）で `AT3B_L2L / RANDOM_MEM_P03 / RANDOM_MEM_FIFO / NAIVE_ONLINE / SPLIT_WALLET` の完走数・`medE`・対 L2L 勝数を記録。
5. `--mode eval`: `dev_pass.stamp` が無い、または凍結の digest と合わなければ拒否 → unit 再実行 → `eval_started.stamp`（O_EXCL）→
   `EVAL 73163201..36` を 1 回だけ → `out/eval.log`。感度の追加探索はしない。

予約帯の種は `CAL_OPEN / DEV_OPEN / EVAL_OPEN` のロックを開けた mode の中でしか `make_streams` を通らない。それ以外の `73163xxx` は常に拒否する。

## ユニット試験（§6 の 8 項目と G3 の回帰、74 件）

試験の種は設計探索の仮帯 `700001`・`700002`（既開封）と一時ディレクトリだけを使う。全 13 群を 2 種で完走まで走らせたうえで次を当てる。

- U1 保存則: 払い不足（残高だけ払う）、丁度 0（切り捨てのない死）、E = 1..1500 の 1 歩走査、単一財布の吸収死と復活なし、分割財布の初期配分、
  `E_act == 0` の同歩で残りの `E_mem` が全額 `E_diss` へ移る吸収死、誤答罰で `E_act == 0` になった歩はその場で死んで書込・更新・維持費を走らせない（θ・M 不変）、維持費不足の `popfirst!` 縮小、OPEN-2 の財布等価化（差額の散逸）、全走行の全歩照合
- U2 `r = 3` の直接教師利用ゼロ: 書庫・勾配（TRM / MLP / sgd!）への `r = 3` は即エラー、`r = 3` の歩で書込も更新も起きない、全走行の計数 0（と `r <= 2` は使われていること）
- U3 推論時の表引き禁止: `infer_trm` / `infer_mlp` の署名に書庫が無い、TRM の予測が `M` に依らない（ビット一致）、`M_LOOKUP` だけが `M` に依る、params 276 / 414、MAC 384 > 342
- U4 純粋 D1 FIFO: 重複は消さない、容量 28 を超えたら最古が退く
- U5 `R1` は更新前の `p_y`、スナップショット・測り・探りの前後で `(θ, M, E, 5 本の RNG)` の SHA-256 が変わらない（RNG は `Serialization.serialize` で内部状態の全体を入れる）。
  非空虚: 5 本のどれでも 1 回の抽選でハッシュが変わり、スカラー整数の 2 回目の抽選（内部の退避だけが進む）でも変わる
- U6 乱数 5 系統の分離: rm / probe 系統を余分に消費しても法則・`x0`・`r`・`y_guess` はビット一致、探りの有無で本流が変わらない、割付均衡、探りの `u`（`bu` 40・`cu` 80）は `rng_probe` から引き、
  `RANDOM_MEM_P03` の探りの中の書込数が `r <= 2` かつ `u < 0.03` の歩数と一致（両種・両年齢で 1 件以上発火）
- G3 の回帰: 12 連続正答に達した後に P2 の中で死ぬと `TB = 180`、P6 の中で死ぬと `TC = 180`（`TB` は保つ）、P2 の後の死では `TB` を保つ（`run_agent` の試験用 `kill_at`）
- U7 `TRACE-1 r6` の I1〜I5: 写し 2 つ（バイトから組み直した θ を含む）は同じ列で一致、反転なしは全地平で 0、全状態の一致は一度成り立てば続く、
  痕跡集合の包含は前順序、TV の性質、証人の健全さ（D > 0 なら手前の全時刻で状態が異なる）、`RESET_ON_SWITCH` は t = 391 の切替で予測器がビット一致して 0、
  `FROZEN_TRM` は P2 以降のどの反転でも 0（後半の反転点は E_env から資金を移した試験用の器で生かして当てる）、同じ点で `AT3B_L2L` は > 0
- U8 印と照合: O_EXCL の二重取得拒否、`dev_pass.stamp` 無し／別凍結の EVAL 拒否、EVAL 開始後の DEV 拒否、凍結照合器（正・改ざん・不足・ファイル変更）、
  CAL の同点最小 ρ、帯ロック、`phenomenal_claim`

負の対照（一時ディレクトリの写しに 1 か所ずつ壊しを入れて unit を走らせた。リポジトリのファイルは変えていない）: FROZEN を凍結しない → I5 で FAIL、
`r <= 3` を学習に通す → `r = 3` の書庫流入で即エラー、分割財布の死で `E_mem` を散逸しない → U1 の 2 件で FAIL、FIFO を末尾退去にする → U4 で FAIL。
I-R Round 1 の修正分: G3 の右打切り戻しを外す → G3 回帰の 2 件で FAIL、誤答罰の即死を外す → U1 の 1 件で FAIL、
RNG を旧指紋（写しから 8 個を一括で引く）に戻す → U5 の 1 件で FAIL（旧指紋はスカラー整数の 2 回目の抽選を見逃す）、探りの `u` を `1.0` に戻す → U6 の 1 件で FAIL。

## 実装上の読み（仕様の文が一意に決めない点。レビューで確かめてほしい）

1. `RESET_ON_SWITCH` は §2.3 のとおり `batch = [ex]`・書庫 `M` を使わない（§4 の「M 空化」は空のまま満たされる）。
2. `PERIODIC_REPLAY` の P2 以降の更新は `mod(t, 15) == 0` の歩（`r <= 2` の門の内側）。書込は `R1` のまま。`ALWAYS_REPLAY` も書込は `R1`、更新は `r <= 2` の毎歩。
3. `RANDOM_MEM_*` で変えるのは書込規則だけ。更新の引き金は `R1`（`p_y < 0.5`）のまま。
4. 書き込んだ歩の `ex` は `vcat([ex], M)` の文どおりバッチに 2 回入る。
5. 重み減衰は勾配に `wd·θ` を足してからノルム上限 5.0 でクリップする。
6. 思考費を払えない歩は `p_y = 1/6` として `R1` が立つ（TRACE の候補にも入りうる）。
7. `M_LOOKUP`: 思考費は `24·r`、一致があればその出力（`p_y` は 1 か 0）、無ければ `y_guess[t]`（`p_y = 1/6`）。更新はしない。書込は `R1`。
   スナップショットでは未登録を不正答、測りの出力分布は一致なら one-hot、無ければ一様。
8. `NONREC_MLP_L2L` の思考費は `24·r`（本体と同じ）。
9. `A@B` は `t = 390` の `cid = 1` の 18 入力（`x0 × r`）。G5 の `>= 5/6` は 15/18 以上。
10. G1.4 の対照（`NONREC_MLP_L2L`・`FIXED_K1_L2L`）の「全体 `r = 3` 正答率」は `online_r3`（36 種の全生存歩の `r_t == 3` 試行に対する正答率）。
    試行が 0 件なら NaN で FAIL。本体 `AT3B_L2L` は `B@390`（`cid 2`）・`C@900`（`cid 3`）のスナップショットで、各時点の生存（非 NaN）`>= 34/36`、
    各平均（死亡は 0）`>= 0.95`、2 点の 72 値（死亡は 0）の合算平均と対照の `online_r3` の差がそれぞれ `>= +0.70`（I-R Round 1 P2・P5、仕様 §5 G1.4）。
11. 死亡で値が無いときは「以上」の側を 0、「以下」の側を 1 として数える（保守的）。
12. OPEN-2: 探りの 2 法則は互いに異なり、そのシードの 3 法則とも異なる 6-cycle（`rng_probe` で引く）。40 歩の分岐列の `x0, r, y_guess, u` は両枝で共通で法則だけ違う。
    探りの中の `u`（`RANDOM_MEM_P03` の書込判定）は `rng_probe` から引いた `bu`（40）・`cu`（80）で、本流の `u` とは別（I-R Round 1 P11）。
    探りの中は「P1 後」として `FROZEN` は凍結、`PERIODIC / ALWAYS` は P2 以降の規則、`c_base` は分岐点の次のフェーズのもの（t = 210 → 220、t = 720 → 312）、
    時刻は分岐点から続けて数える。`RESET` は探りの中の `cid` の切替でも `MersenneTwister(seed·100 + 11..14)` で再初期化する。
    分割財布の等価化は `E_act`・`E_mem` を口座ごとに min へそろえる。
13. TRACE-1: 候補は P2（t = 211..390）の `r <= 2` かつ主側 `p_y < 0.5` の先頭 3 点。各点の直前状態を写し、主と双子を `s..s+120` の 121 歩流して
    `t = s+120` の後で 54 入力の平均 TV を測る。対照点は `t >= 260` で主 `p_y >= 0.5` かつ双子 `v[y_twin] < 0.5` の最初の 1 点。
14. G3 の到達は全 `r` の試行で数えた 12 連続正答の 12 歩目の経過歩数。`< 180` を未打切りとする。
    `surv < PH_END[2]`（t < 390）で死んだら途中で到達していても `TB = 180`、`surv < PH_END[6]`（t < 900）なら `TC = 180`（I-R Round 1 P3）。
    フェーズ最後の歩（t = 390・900）の死は打切りに戻さない（`<` の読み）。
15. CAL は `cal_started.stamp`（O_EXCL）と既存の `cal_rho.txt` の拒否で 1 回限りにした（仕様に無い追加の錠。選び直しを防ぐため）。

## 仮帯の種でのスモーク（ユニット試験の中の完走、判定に使わない）

`700001 / 700002` で: `AT3B_L2L` 完走 2/2（`E_end = 37,249 / 55,069`）、`RANDOM_MEM_FIFO` 完走 2/2（10,569 / 25,047）、`RANDOM_MEM_P03` 1/2（0 / 40,188）、
ほかの 10 群は 2/2 とも死亡（`NONREC_MLP_L2L`・`FIXED_K1_L2L` は t ≈ 31〜69、`SPLIT_WALLET(ρ = 50)` は t ≈ 148、`FROZEN_TRM` は t ≈ 320、`NAIVE_ONLINE` は t ≈ 525〜642）。
2 種だけの値で、正規帯の予測の根拠にはしない（`predictions.md` は unit を走らせる前に書いた）。

## 未決

- 上の「実装上の読み」1〜15 を codex-lab のレビュー（I-R）で確かめる。読みを変えるなら、凍結の前に変える。
- 凍結（`experiments/freeze-at3b-continual-trace.txt`）と CAL / DEV / EVAL の実行は、この実装の席の手番ではない。
