# I 段実装指示書: Stage AT4 (`experiments/at4_efe_continual/`)

- **承認根拠**: `discussion/decisions-log.md #159`（2026-12-29 ユーザー承認済み）、`discussion/specs/S-AT4-EFE-CONTINUAL.md` 確定版 r1.0。
- **あなたの役割**: `claude-lab`（I 段実装者）。実装完了後、独立 I-R を `codex-lab`（読取専用）が実施する。

## 厳守すべき安全・規律境界
1. **新規隔離フォルダのみ作成・編集**: `/Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/at4_efe_continual/` 配下のみ作成すること。
2. **絶対非変更**: `~/bridge-protocol/`、既存全 **31** 正規凍結マニフェスト (`experiments/freeze-*.txt`) および既存 `experiments/` 下の他ステージファイルは 1 バイトも変更しないこと。
3. **正規予約帯 `73165xxx` 絶対未実行（厳禁）**: 凍結前のこのターンでは `CAL / DEV / EVAL`（`73165xxx`）を **1 本も実行してはならない**。動作確認は `--mode unit` および必要なら仮帯の 1 シード（例：`700501` 1 本の動作確認のみ）に限ること。`experiments/freeze-at4-efe-continual.txt` の作成もまだしない（`codex-lab` 独立 I-R `ACCEPT` 後にオーケストレーターが凍結する）。
4. **`phenomenal_claim = :not_certified` 固定**。用語は「オンライン再学習」ではなく「運用中の重み更新（連続学習）」を使用すること。

## 実装する 4 ファイル（`experiments/at4_efe_continual/` 配下）
`discussion/specs/S-AT4-EFE-CONTINUAL.md`（確定版 r1.0）および既存 `experiments/at3b_continual_trace/` の構造（`at3b_core.jl` / `run_at3b.jl` / `predictions.md` / `README.md`）に準拠し、以下 4 ファイルを実装せよ：

1. **`experiments/at4_efe_continual/at4_core.jl`**
   - 共有条件付き 1 歩遷移 TRM（`SharedCondTRM`, `H=6`, 276 params, max 342 MAC, 非直交対称単位文脈 `CTX = ((1.0, 1.0, 0.0) ./ sqrt(2.0), (1.0, 0.0, 1.0) ./ sqrt(2.0), (0.0, 1.0, 1.0) ./ sqrt(2.0))`［相互内積 `+0.5`、`Stage AT3b` と完全同一］）＋ 非再帰 MLP（`NonRecMLP`, `H=24`, 414 params, 384 MAC `>= 342`）＋ 状態ゼロ純粋 SGD（隠しオプティマイザ状態完全 0、`lr_trm = 3.5`, `lr_mlp = 0.6`, `grad_steps = 14`, `wd = 0.0003`, `clip = 5.0`）。
   - **重要（`Stage AT3b` コアとの互換）**: `experiments/at3b_continual_trace/at3b_core.jl` の `CYCLES`, `CTX`, `init_trm`, `trm_build`, `sgd_trm!`, `init_mlp`, `mlp_fwd`, `sgd_mlp!` 定義を読み、TRM・MLP・6-cycle 置換生成の完全互換を確保すること。
   - **厳密 `Int64` 4 プール保存財布**（`E_init + E_in == E_agent + E_diss` 毎歩誤差 0）：
     - 仕様 §1.2・§1.3 の定数・1 歩内 6 段支出順序・学習費不足時のスキップ（書込も SGD も支出もしない！無償書込禁止！）・死亡時即時打切り＆分割財布 `E_mem -> E_diss` 一括散逸・床除算端数・嵐 `t=161, storm_cap=1100` の単一/分割厳密同等上限化を 1 行の曖昧さもなく実装すること。
   - **計画器＝実行器 単一核共有 & 1 歩 1 回ベイズ更新 & 相番号非漏洩**:
     - `model_lik(θ, x0, r, n_ok, kfix, is_mlp, P)` と 1 歩残高遷移核 `step_next_energy(...)` を計画器と実行器で完全共有。
     - 計画器へ渡す引数に `cid_true`・`ph`（相番号）・`t`（時刻、ただし `UCB1_MF` の探索項の歩数 `t` のみ例外として分離）・未来の切替スケジュールを一切含めないこと（現在観測された `cbase::Int64` のみ渡す）。
     - `eval_1step` の Novelty 項：仕様 §2.3 どおり `max(0.0, ent(L[:, z_hat]) - h_noise(P.eta_obs))`（`h_noise(eta) = -((1 - eta + eta/6)*log(1 - eta + eta/6) + 5*(eta/6)*log(eta/6))`、`eta = 0.008` で `≈ 0.0508 nat`）。
     - 2 歩計画器 `Q_LOGUTIL_2STEP` / `Q_LINEAR_2STEP` および補助診断 2 群 `DIAG_A_KNOWN_LOGUTIL_2STEP` / `DIAG_OPT_PRIOR_2STEP` は、事前計算 `precompute_Ltable` を用いて高速かつ厳密に評価すること。
   - **全 16 群 + 開示用補助診断 2 群**（仕様 §3 の名称どおり）：
     - 主 16 群: `:AT4_EFE`, `:NO_SALIENCE`, `:NO_NOVELTY`, `:Q_LINEAR_PLUS_I`, `:Q_LOGUTIL_2STEP`, `:Q_LINEAR_2STEP`, `:PRAG_ONLY`, `:EPI_ONLY`, `:CURIOSITY_ERR`, `:Q_1STEP`, `:UCB1_MF`, `:FROZEN_TRM`, `:NAIVE_ONLINE`, `:NONREC_MLP_EFE`, `:FIXED_K1_EFE`, `:SPLIT_WALLET`
     - 開示用補助診断 2 群: `:DIAG_A_KNOWN_LOGUTIL_2STEP`, `:DIAG_OPT_PRIOR_2STEP`
   - **監査カウンタ全実装**:
     - `r3_teacher_uses`（直接教師利用回数、全群 `0` 厳密検証）
     - `max_cons_err`（毎歩 `abs((E_init + E_in) - (E_agent + E_diss))` の最大値、全群 `0`）
     - `writes`, `pollutes`（誤帰属書込数）, `nok_inc`, `nok_mis`（`z_hat != cid_true` 時の `n_ok` 上昇数）
     - `n_sw, n_pctx_sw, n_cm, n_pctx_cm, n_can_probe, n_pnoisy, n_lo, n_safe_lo, n_hi, n_safe_hi`
     - `a_ab`（`t = PH_END[2] = 410` で凍結コピー上の `cid=1, r=3` 全 6 入力ゼロショット正答率）, `b_r3`（同 `cid=2, r=3`）, `c_r3`（`t = PH_END[5] = 790` で凍結コピー上の `cid=3, r=3`）
     - 1 歩あたりベイズ更新回数カウンタ（`<= 1` 厳密検証）

2. **`experiments/at4_efe_continual/run_at4.jl`**
   - CLI モード：`--mode unit | cal | dev | eval`
   - **`--mode unit`**:
     - `U1`: 厳密 `Int64` 4 プール保存則（全 16 群＋診断 2 群の代表シード全歩で誤差 `0`、嵐散逸・死亡時 `E_mem` 散逸含む、吸収死後の復活 `0`）
     - `U2`: 静的＆動的漏洩監査（`eval_1step` / `eval_2step` に `cid_true`・`phase`・`PH_CID`・`PH_LEN` が渡されない静的構文検査＋1 歩 1 回ベイズ更新検証＋計画器＝実行器単一核一致検証）
     - `U3`: `r = 3` 直接教師利用 `0` 回・状態ゼロ純粋 SGD（隠し状態 0）・`NonRecMLP` MAC (`384`) `>= TRM` max MAC (`342`)・既知一様雑音での `Salience === 0`・`H_noise(0.008)` 数値検証（`abs(h_noise(0.008) - 0.050798) < 1e-4`）
     - `U4`: Codex P1 同一信念・同一課題・低/高残高直接対照（`E=1100` で `AT4_EFE -> SAFE_ACT` & `Q_LINEAR_PLUS_I -> ACT`、`E=10000` で両方 `ACT`）＋ Claude 8 情報利得比 `< 0.50`
     - `U5`: 決定論再現性（同一シード 2 回実行のビット一致、RNG 独立 4 ストリーム確認）
     - `U6`: 学習費不足時（`lpurse <= c_learn`）に書込・SGD・支出すべてスキップされる境界単体テスト＋分割財布の床除算端数厳密和＆`E_mem == 0` 非即死テスト
     - `U7`: 分母ゼロ時の保守 `FAIL` 判定単体テスト（G3.1/G3.2/G3.3/G4）
     - `U8`: 既存全 31 正規凍結マニフェスト（`experiments/freeze-*.txt`）の `shasum -a 256 -c` 全 OK 確認
   - **`--mode cal`（`73165701..73165772`, `N=72`）**:
     - `SPLIT_WALLET` 9 点掃引（`10..90%`）で `(完走数, 中央終端残高, 平均 RMST)` 辞書式最大（同率最小 $\rho$）を $\rho^*$ として選定し `out/cal_rho_star.txt` へ保存。
     - 感度 9 点開示（`baseline, tau±20%, Eref±20%, klin±20%, theta=0.80/0.95`、`AT4_EFE` と `Q_LINEAR_PLUS_I` の完走・汚染・`nMis`・`A@B, B, C`）＋ Claude 8 比開示＋補助診断 2 群開示。
     - ログを `out/cal.log` へ保存。
   - **`--mode dev`（`73165101..73165172`, `N=72`）**:
     - 凍結チェック（`freeze-at4-efe-continual.txt` 存在＆ `shasum -a 256 -c` 4/4 OK、`out/cal_rho_star.txt` 存在）を必須とし、1 回限りガード（既存 `out/dev.log` がある場合は上書き拒否して終了！）。
     - 全 16 群＋補助診断 2 群を実行し、G1〜G5 全関門・事前予測 P1〜P24 の機械的中判定・両者生存限定中央残高差・厳密残高勝率・`nMis` 分布・死亡打切り統計を出力し `out/dev.log` へ保存。
     - **全関門 PASS 時のみ** `out/dev_pass.stamp`（`run_at4.jl` / `at4_core.jl` / `freeze-at4-efe-continual.txt` の SHA-256 を記録）を発行し `VERDICT: AT4_DEV_PASS` を出力（1 本でも未達なら stamp 未発行で `VERDICT: AT4_DEV_FAIL`）。
   - **`--mode eval`（`73165401..73165472`, `N=72`）**:
     - 凍結チェック（4/4 OK）＋ `out/dev_pass.stamp` 存在＆ハッシュ一致＋1 回限りガード（既存 `out/eval.log` 拒否）を必須とする。
     - 全 16 群＋補助診断 2 群を実行し、G1〜G5・P1〜P24・全補助開示を `out/eval.log` へ保存し `VERDICT: AT4_EVAL_PASS` / `VERDICT: AT4_EVAL_FAIL` を出力。

3. **`experiments/at4_efe_continual/predictions.md`**
   - 仕様 §6 の事前予測 **P1〜P24** を機械検証可能な明快な表で記載（正規帯 `73165xxx` 未開封・仮帯探索来歴の透明開示・主張範囲の限定・反証条件・`r3` 禁止・`phenomenal_claim = :not_certified`）。

4. **`experiments/at4_efe_continual/README.md`**
   - 実行手順・定数表・ファイル一覧・設計上の読み・反証条件の簡潔な手引き。

## 重要チェック（実装前に必ず確認すること）
- `experiments/at3b_continual_trace/at3b_core.jl` の `CTX`（文脈ベクトル）の数値と `S-AT4-EFE-CONTINUAL.md` §1.1 の記述（相互内積）に食い違いがないか最初に確認し、もし食い違いがあれば **`probe_at4_mc_v1.jl`（すなわち `at3b_core.jl` の `CTX` と同一か）と一致させて** 報告すること（必要なら実装時の差分として明記してオーケストレーターへ返すこと）。
- 実装完了後、`julia experiments/at4_efe_continual/run_at4.jl --mode unit` を 1 回だけ走らせて全 unit テストが通ることを確認し、その結果と変更ファイル一覧を報告せよ（**正規帯 `cal/dev/eval` は絶対実行禁止**）。
