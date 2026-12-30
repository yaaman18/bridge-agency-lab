# Stage AT4: 期待自由エネルギー G(π) 統一動機づけ × 運用中の重み更新（連続学習）× 単一厳密保存財布 × 多段 TRM

- 仕様: `discussion/specs/S-AT4-EFE-CONTINUAL.md` 確定版 r1.0（承認 `decisions-log.md #159`、改訂上限 `r2`・`r3` 禁止）
- 状態（2026-12-29）: 実装済み・`--mode unit` のみ実行・**未凍結**。正規帯 `73165xxx`（CAL / DEV / EVAL）は 1 本も走らせていない。
- `phenomenal_claim = :not_certified` 固定。Lab 内仮定 `H-AT4`。`~/bridge-protocol` と既存の正規凍結 31 件には触れていない（U8 で照合）。

## ファイル

| ファイル | 中身 |
|---|---|
| `at4_core.jl` | 環境（8 フェーズ・`T = 1,090`）、乱数 4 系統、`SharedCondTRM`（276 params・最大 342 MAC）／`NonRecMLP`（414 params・384 MAC）と状態ゼロ純粋 SGD（`at3b_core.jl` 90-108・172-242・256-343 行を 1 字も変えずに写した）、単一／分割の厳密 `Int64` 財布、計画器＝実行器の共有区間（`model_lik`・`step_next_energy`・`act_outcome`・`foreach_branch`・Salience・Novelty・`eval_1step`・`eval_2step`）、主 16 群＋診断 2 群、監査の計数、ρ* 選定 |
| `run_at4.jl` | CLI（`--mode unit｜cal｜dev｜eval`）、U1〜U8、関門 G1〜G5、事前予測 P1〜P24 の機械照合、開示、凍結の照合、O_EXCL の印、1 回限りの見張り |
| `predictions.md` | 正規帯を開ける前の事前予測（P1〜P24）、探索来歴、主張の範囲、反証条件 |
| `out/` | 走行の出力（`unit.log`、のちに `cal.log`・`cal_rho_star.txt`・`cal_done.stamp`・`dev.log`・`eval.log`・各 `*.stamp`） |

## 手順

1. `julia experiments/at4_efe_continual/run_at4.jl --mode unit` → `UNIT: PASS`
2. codex-lab の読取専用 I-R で `ACCEPT` の後、オーケストレーターが凍結:
   `shasum -a 256 experiments/at4_efe_continual/{at4_core.jl,run_at4.jl,predictions.md} discussion/specs/S-AT4-EFE-CONTINUAL.md > experiments/freeze-at4-efe-continual.txt`
   （4 項目。README は結果を書き足すので凍結に入れない）
3. `--mode cal`: 凍結 4/4 OK → `cal_started.stamp`（O_EXCL）→ `CAL 73165701..72` で `SPLIT_WALLET(ρ = 10..90)` 9 点 →
   `(完走数, 中央終端残高, 平均 RMST)` の辞書式最大（同点は最小 ρ）を選ぶ。続けて感度 9 点（`AT4_EFE`・`Q_LINEAR_PLUS_I`）、
   Claude 8 比の各シード分布、診断 2 群を `out/cal.log` へ（開示のみ、関門外）。**全段の完了後にだけ** `out/cal_rho_star.txt` と
   `out/cal_done.stamp`（O_EXCL、中身 `CAL_DONE` / `rho_star <ρ>` / `freeze-at4-efe-continual.txt <SHA-256>`）を書く。どちらかがあれば拒否。
4. `--mode dev`: 凍結 4/4 OK・`cal_done.stamp` 必須（凍結の SHA-256 一致・ρ* の検証、`cal_rho_star.txt` があれば同値）・`out/dev.log` があれば拒否 → unit 再実行 → `dev_started.stamp`（O_EXCL）→
   `DEV 73165101..72` を 18 群で 1 回 → 開示・G1〜G5・P1〜P24 を `out/dev.log` へ。全関門 PASS のときだけ `dev_pass.stamp`
   （`at4_core.jl`・`run_at4.jl`・凍結マニフェストの SHA-256 と `rho_star <ρ>`）を出して `VERDICT: AT4_DEV_PASS`。
5. `--mode eval`: 凍結 4/4 OK・`dev_pass.stamp` の 3 つの SHA-256（`at4_core.jl`・`run_at4.jl`・凍結）が現在と一致し、その `rho_star` が `cal_done.stamp` と完全一致・`out/eval.log` が無いことを確かめ → unit 再実行 →
   `eval_started.stamp`（O_EXCL）→ `EVAL 73165401..72` を 1 回 → `out/eval.log`、`VERDICT: AT4_EVAL_PASS / FAIL`。

予約帯の種は `CAL_OPEN / DEV_OPEN / EVAL_OPEN` のロックを開けた mode の中でしか `make_streams` を通らない。ほかの `73165xxx` は常に拒否する。

## 定数（仕様 §1.2・§2）

| 量 | 値 | 量 | 値 |
|---|---:|---|---:|
| `E_init` | 12,000 | `c_probe` | 120 |
| `Y_act` / `D_act` | 540 / 550 | `c_learn` | 600 |
| `Y_safe` | 320 | `c_mem` / 容量 `C` | 1 / 36 |
| `c_think` | 16 × `k`（`k = r`、`FIXED_K1` は 1） | `c_base` lo / hi | 160（t ≤ 410）/ 460 |
| `p_ctx` | 0.98 | 嵐 | `t = 161`、`storm_cap = 1,100` |
| `k_lin` / `w_surv` | 0.00075 / 12.0 | `E_ref` / `τ_surv` | 460.0 / 175.0 |
| `θ_conf` | 0.90 | `η_obs` / `n0` / `ε_sw` | 0.008 / 1.5 / 0.005 |
| SGD | 14 歩、lr 3.5（MLP 0.6）、wd 0.0003、clip 5.0 | UCB 探索定数 | 500.0 |

## 実装上の読み（仕様の文が一意に決めない点。codex-lab の I-R の対象）

- R1 初期信念は一様 `q0 = (1/3, 1/3, 1/3)`、`n_ok = (0, 0, 0)`。エージェントの枠 `z` は文脈ベクトル `CTX[z]` と診断観測 `o_ctx = z` に結びつく。
  汚染・`nMis` は `ẑ ≠ cid_true` で数える（`cid_true` は監査だけが読む）。初手の診断が 2% の誤診に当たると法則がほかの枠に入り、そのシードは汚染率 100% になる。
- R2 計画器の `E'` は死の境界の口座 `purse`（単一 `E_body`、分割 `E_act`）、死は `E' = 0`。分割財布の Novelty の資金条件は `E_act > c_thk かつ E_mem > c_learn`
  （単一財布は仕様どおり `E > c_learn + c_thk`）。
- R3 ACT の枝の学習ゲートは、実行器と同じく観測後の `q_post` と `ẑ = argmax q_post` で評価する（`act_outcome` を共有）。Novelty は §2.3 どおり事前の `q` の `ẑ`。
- R4 推論費を払えない ACT は一様推測 `yguess[t]`（計画器は正答 1/6 の期待で扱う）。ベイズ更新は払えなくても `L` で行う。
- R5 SGD の束は Stage AT3b と同じ `vcat([ex], M)`（`ex` は書込直後なので 2 回入る）。`NAIVE_ONLINE` は `[ex]` だけで書庫を持たない。
- R6 2 歩計画器: 第 1 歩の各観測枝の後に切替拡散を 1 回入れ、第 2 歩は一様な 18 課題 `(x0, r)` の期待の上で行動を最大化する。`c_base` は現在値のまま、
  `γ`・`θ`・書庫の内容は固定（書庫の件数と財布は核が進める）。死の枝の効用は `U(0)`。認識論的項は 0。
- R7 `UCB1_MF` の報酬はその歩の `ΔE_agent`、未試行の行動を番号順に先に試す。予測・学習は実行器の共有機構をそのまま使う。
- R8 `FROZEN_TRM` は `t > 160` で実行器が内部の `frozen` を立てる（計画器が見るのはこの真偽値だけ）。凍結中も `n_ok` の更新は続く。
- R9 `DIAG_A_KNOWN_LOGUTIL_2STEP` の初期条件: 枠 1 に法則 A の `r = 1` 全 6 入力を書庫へ置き、全 6 入力が正答になるまで最大 20 回まで無償で SGD、`n_ok[1] = 20`。
  G1.4 の既知状態（U4）も同じ手順（Codex P1 は法則 B を枠 2、Claude 8 は法則 A を枠 1）。
- R10 G1.4: U4（試験の種）に加え、DEV・EVAL の本走の全 72 シードの法則組それぞれで判定する。Codex P1 は `canon_agent` の slot 1（A 既習・B 未習）と
  slot 2（B 既習）の両方、`x0 = 1`・`r = 1`・`c_base = 160`（嵐時の実負荷）と `460`（高負荷）の両方で `E = 1,100 → (SAFE_ACT, ACT)`・`E = 10,000 → (ACT, ACT)`
  が全 72 シードで成立すること（U4 は `x0 = 1..6` を両 `c_base` で併記）。Claude 8 の比（slot 1、`I(Z;Y|ACT)` は `r = 1` の `x0 = 1..6` の平均）は
  関門が全 72 シードの最大 `< 0.50`、予測 P4 が全 72 シードの平均 `0.34..0.40`。`(min, mean, max)` を開示する。
- R11 `p_cm` は切替後 15 歩の窓の外で `max q ≥ 0.90`（決定時の拡散後の `q`、感度で `θ` を動かしても 0.90 のまま）。`sLo`・`sHi` は決定時の `E_agent`。
- R12 率（`p_sw`・`p_cm`・`tv`・`sLo`・`sHi`）はシードごとに出し、分母 0 のシードを保守値で埋めてから全シード平均。ただし G3 は、平均の条件に加えて
  分母が全シードで正であることを AND で課す（G3.1: AT4 の `n_sw`・`n_cm`、G3.2: AT4 と `CURIOSITY_ERR` の `n_can_probe`、G3.3: AT4 の `n_lo`・`n_hi` と
  `Q_LINEAR_PLUS_I` の `n_lo`。1 シードでも 0 なら FAIL、U7 で 72 件中 1 件の反例を試験）。予測 P19〜P21 は保守値を埋めた平均のまま。汚染率・`nMis` は全シードの合計の比。
- R13 Salience は浮動小数の丸めで負にならないよう `max(0, ·)`。`PROBE_NOISY` は尤度一定なので信念を更新せず、ベイズ更新の回数にも数えない。
- R14 ゼロショット評価は推論器の生の出力 `V` の argmax（`γ` を混ぜない）、`r = 3`、`k = 3`（`FIXED_K1_EFE` は `k = 1`）。死亡シードは `NaN`。

## 反証条件と主張の範囲

`predictions.md` §2・§4 を正とする。要点: 関門が 1 本でも DEV で未達なら EVAL を開けない。`DIAG_OPT_PRIOR_2STEP` の完走率 `≥ 0.50` なら
「Novelty 必須」を `γ = 0` の事前分布の下へ限定する。主張はこの基体・この課題の 15 対照に対する同時優位に限る。
