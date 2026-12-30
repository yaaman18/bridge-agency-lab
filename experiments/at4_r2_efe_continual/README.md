# Stage AT4-r2: `tau_surv` 1 点改訂（175.0 → 140.0）・新帯 `73166xxx`・`r3` 禁止

- 仕様: `discussion/specs/S-AT4-R2-EFE-CONTINUAL.md` 確定版 r2.0（承認 `decisions-log.md #160`、**最終改訂・`r3` 全面禁止**）
- 状態（2026-12-29）: 実装済み・`--mode unit` のみ実行・**未凍結**。正規帯 `73166xxx`（CAL / DEV / EVAL）は 1 本も走らせていない。
  r1.0 の未開封 `EVAL 73165401..72` は永久退役（開けない）。
- `phenomenal_claim = :not_certified` 固定。Lab 内仮定 `H-AT4`。`~/bridge-protocol` と既存の正規凍結 32 件 165 項目（r1.0 の
  `freeze-at4-efe-continual.txt` を含む）には触れていない（U8 で照合）。
- r1.0 の経緯（`DEV 73165101..72` で `AT4_DEV_FAIL`、G2.4 `C(0) = 0.8472 < 0.85` のみ未達）・原因仮説・`tau = 140` の選定来歴は `predictions.md` §0。

## r1.0 との差分（この 1 点以外は 0 差分）

| 項目 | r1.0 (`at4_efe_continual/`) | r2.0（ここ） |
|---|---|---|
| **`BASE_P.tau`（`tau_surv`）** | `175.0` | **`140.0`**（唯一のモデル定数の変更） |
| モジュール・ファイル | `AT4Core`・`at4_core.jl`・`run_at4.jl` | `AT4R2Core`・`at4_r2_core.jl`・`run_at4_r2.jl` |
| 予約帯 | `73165xxx`（消費・退役） | `CAL 73166701..72`・`DEV 73166101..72`・`EVAL 73166401..72`。ほかの `73166xxx` と旧 `73165xxx` は常に拒否 |
| 凍結名 | `freeze-at4-efe-continual.txt` | `freeze-at4-r2-efe-continual.txt`（未作成） |
| 判定ラベル | `AT4_DEV_PASS/FAIL`・`AT4_EVAL_PASS/FAIL` | `AT4_R2_DEV_PASS/FAIL`・`AT4_R2_EVAL_PASS/FAIL` |
| U8 | 31 件・161 項目 | **32 件・165 項目**（r1.0 の凍結マニフェスト本体 `5bdf33dd…7807` を追加） |
| U9 | なし | **新設**: r1.0 とのビット完全一致の互換監査（下） |
| 関門 G1〜G5・閾値・P1〜P24・`verify_freeze`・`cal_done.stamp`・`dev_pass.stamp`・`band_g14`・18 群・支出順・監査 | — | r1.0 のまま（差分なし） |

`diff ../at4_efe_continual/at4_core.jl at4_r2_core.jl` は先頭の説明 3 行・`module` 名・`BASE_P` の 1 行・帯の定数と拒否の 4 か所だけ。

## U8・U9

- **U8**: 既存の正規凍結 32 件の本体 SHA-256 が基準値と 32/32 一致し、各マニフェストの `shasum -a 256 -c` が計 165/165 OK。
  r2 の凍結が未作成。帯ロック（新帯の CAL / DEV / EVAL と端、旧 `73165xxx` の CAL / DEV / 未開封 EVAL / 端の拒否）。印・凍結照合・1 回限りの見張りは r1.0 のまま。
- **U9**（Codex P4）: 凍結済み r1.0 の `experiments/at4_efe_continual/at4_core.jl` を `AT4Core` として読み込み（読むだけ）、仮帯種 `700501`（`idx = 1`）で
  `AT4R2Core` を `P_r1 = Params(0.00075, 12.0, 460.0, 175.0, 0.90, 0.008, 1.5, 0.005, 0.98)` で走らせた全 18 群（主 16 群＋診断 2 群、
  `SPLIT_WALLET` は `rho = 10`、ほかは既定 `rho = 50`）の `RunRes` 全フィールド（`isequal`）と `state_hash` が r1.0 と 18/18 一致すること。
  併せて `AT4R2Core.BASE_P.tau == 140.0`、`tau` 以外の 8 フィールドが r1.0 と厳密一致、`P_r1` が r1.0 の `BASE_P` と一致、群の並びが同一。
  1 群でも違えば FAIL。

## 手順

1. `julia --project=. experiments/at4_r2_efe_continual/run_at4_r2.jl --mode unit` → `UNIT: PASS`
2. codex-lab の読取専用 I-R で `ACCEPT` の後、オーケストレーターが凍結:
   `shasum -a 256 experiments/at4_r2_efe_continual/{at4_r2_core.jl,run_at4_r2.jl,predictions.md} discussion/specs/S-AT4-R2-EFE-CONTINUAL.md > experiments/freeze-at4-r2-efe-continual.txt`
   （4 項目。README は結果を書き足すので凍結に入れない）
3. `--mode cal`: 凍結 4/4 OK → `cal_started.stamp`（O_EXCL）→ `CAL 73166701..72` で `SPLIT_WALLET(ρ = 10..90)` 9 点 → ρ* 選定。
   感度 9 点は新基準 `tau = 140` 中心（`112.0 / 168.0`）・`E_ref ±20%`・`k_lin ±20%`・`theta ∈ {0.80, 0.95}`（開示のみ）。全段の完了後にだけ `cal_rho_star.txt` と `cal_done.stamp`。
4. `--mode dev`: r1.0 と同じ入口の検証 → unit 再実行 → `DEV 73166101..72` を 18 群で 1 回。全関門 PASS のときだけ `dev_pass.stamp` と `VERDICT: AT4_R2_DEV_PASS`。
5. `--mode eval`: `dev_pass.stamp` の照合 → unit 再実行 → `EVAL 73166401..72` を 1 回 → `VERDICT: AT4_R2_EVAL_PASS / FAIL`。

## 反証条件（`r3` 禁止）

- `DEV 73166101..72`（1 回限り）で 14 関門中 1 本でも未達なら `dev_pass.stamp` を出さず、`EVAL 73166401..72` を 1 バイトも開けずに `Stage AT4` を公式閉鎖する。
- DEV 全 PASS 後の `EVAL 73166401..72`（1 回限り）で 1 本でも未達なら、対応する主張を撤回・格下げして公式閉鎖する（事後救済なし）。
- 診断 2 群のいずれかが完走率 `≥ 0.50` なら、r1.0 のとおり該当の主張を事前分布・初期条件へ明示限定する。
- 原因仮説（安全崖勾配）は、DEV で嵐直後の即死の型が残れば反証されたと記録する。主張の範囲は `predictions.md` §2・§4 を正とする。

## 定数（仕様 §1.2・§2）

| 量 | 値 | 量 | 値 |
|---|---:|---|---:|
| `E_init` | 12,000 | `c_probe` | 120 |
| `Y_act` / `D_act` | 540 / 550 | `c_learn` | 600 |
| `Y_safe` | 320 | `c_mem` / 容量 `C` | 1 / 36 |
| `c_think` | 16 × `k`（`k = r`、`FIXED_K1` は 1） | `c_base` lo / hi | 160（t ≤ 410）/ 460 |
| `p_ctx` | 0.98 | 嵐 | `t = 161`、`storm_cap = 1,100` |
| `k_lin` / `w_surv` | 0.00075 / 12.0 | `E_ref` / `τ_surv` | 460.0 / **140.0**（r1.0: 175.0） |
| `θ_conf` | 0.90 | `η_obs` / `n0` / `ε_sw` | 0.008 / 1.5 / 0.005 |
| SGD | 14 歩、lr 3.5（MLP 0.6）、wd 0.0003、clip 5.0 | UCB 探索定数 | 500.0 |

## 実装上の読み（r1.0 から 1 字も変えずに継承。U9 で機械照合）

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

