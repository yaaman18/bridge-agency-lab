# I 段隔離実装指示書: Stage AT4-r2 (`experiments/at4_r2_efe_continual/`)

- **承認根拠**: `discussion/decisions-log.md #160`（2026-12-29 ユーザー承認済み）、`discussion/specs/S-AT4-R2-EFE-CONTINUAL.md` 確定版 r2.0（`r3` 禁止）。
- **厳守境界**:
  1. 新規隔離フォルダ `experiments/at4_r2_efe_continual/` 配下のみ作成せよ。
  2. **既存全 32 正規凍結マニフェスト（r1.0 `experiments/at4_efe_continual/` および `experiments/freeze-at4-efe-continual.txt` 含む）および `~/bridge-protocol/` は 1 バイトも変更禁止**。
  3. **新正規帯 `73166xxx`（CAL / DEV / EVAL）は 1 本も実行禁止**（`--mode unit` のみ実行）。`freeze-at4-r2-efe-continual.txt` もまだ作成しない（`codex-lab` 独立 I-R `ACCEPT` 後にオーケストレーターが凍結する）。

## 実装する 4 ファイル（r1.0 から最小 1 点改訂のみ、他は厳密 0 差分据え置き）
`experiments/at4_efe_continual/{at4_core.jl, run_at4.jl, predictions.md, README.md}` をベースに、`experiments/at4_r2_efe_continual/` 配下へ以下 4 ファイルを作成せよ：

1. **`experiments/at4_r2_efe_continual/at4_r2_core.jl`**（モジュール名 `AT4R2Core`）
   - `at4_core.jl` から変更してよいのは以下のみ：
     - モジュール名 `AT4Core` -> `AT4R2Core`
     - **`BASE_P` の `tau` のみ `175.0 -> 140.0`**（他の全定数・数式・乱数・単一核・18 群・支出順・監査は 100% 同一！）
     - 予約帯定数のみ：`CAL_BAND = 73166701:73166772`, `DEV_BAND = 73166101:73166172`, `EVAL_BAND = 73166401:73166472`、および帯ロック拒否範囲を `73166000..73166999`（旧 `73165000..73165999` も誤用防止のため併せて拒否してよい、ただし `U9` では r1.0 と同じ仮帯 `700501` を使うので仮帯 `700501` は通すこと）。

2. **`experiments/at4_r2_efe_continual/run_at4_r2.jl`**
   - `run_at4.jl` をベースに、パス・モジュール・凍結名・ラベルを r2 へ切替（`at4_r2_core.jl`, `run_at4_r2.jl`, `predictions.md`, `S-AT4-R2-EFE-CONTINUAL.md`, `freeze-at4-r2-efe-continual.txt`, `AT4_R2_DEV_PASS/FAIL`, `AT4_R2_EVAL_PASS/FAIL`）。
   - **r1.0 からの関門 G1〜G5・閾値・事前予測 P1〜P24・`verify_freeze` 単一読込バイト列・`cal_done.stamp`・`dev_pass.stamp`（`rho_star`＋開始時スナップショット固定）・`band_g14` は 1 ミリも緩めず完全継承せよ**。
   - **`U8` 更新（既存 32 件・165 項目）**: `LEGACY_FREEZES` に r1.0 の 32 件目として以下を追加し、`32/32` 本体 SHA-256 一致＋`165/165` `shasum -a 256 -c` OK を検証せよ：
     - `("freeze-at4-efe-continual.txt", 4, "5bdf33dd9f3b18706a02c9ef2741e83ed2b45e8e23f364fab767c3c34e037807")`
   - **新設 `U9`（r1.0 ビット完全一致互換監査、Codex P4 厳守）**:
     - `experiments/at4_efe_continual/at4_core.jl` を別モジュール（または `include`）で読み込み、仮帯種 `UNIT_SEED = 700501`（`idx = 1`）において、`AT4R2Core` を **`P_r1 = AT4R2Core.Params(0.00075, 12.0, 460.0, 175.0, 0.90, 0.008, 1.5, 0.005, 0.98)`** で実行した **全 18 群**（`GROUPS` 16 群＋`DIAG` 2 群、`SPLIT_WALLET` は `rho = 10`）の `RunRes`（全フィールド厳密一致）および `state_hash` が、凍結済み r1.0 `AT4Core` の結果と **18/18 群すべてビット完全一致** することを検証せよ（1 群でも不一致なら即 `FAIL`）。
     - 併せて `AT4R2Core.BASE_P.tau == 140.0` であり、`tau` 以外の `BASE_P` 8 フィールドすべてが `AT4Core.BASE_P` と厳密一致することも `U9` で検証せよ。

3. **`experiments/at4_r2_efe_continual/predictions.md`**
   - 仕様確定版 r2.0（`#160`, `r3` 禁止, `phenomenal_claim = :not_certified`）に準拠し、以下を明記：
     - Claude C1：旧 `EVAL 73165401..72` の未開封永久退役・r2 は新帯 `73166xxx` のみ使用。
     - Claude C3：`tau_surv = 140.0` の選定来歴（r1.0 `CAL` 感度 `71/72`＋仮帯 150 シード台地掃引 `95..140`＋`±20%` 台地 `112: 67/72, 140: 61/72, 168: 62/72`）。
     - Claude C2：P1〜P24 の表に「`tau` 依存の有無と据え置き理由」列を追加（P1〜P24 の数値条件自体は r1.0 と厳密同一；`tau=140` 仮帯実測が全レンジ内に入るため据え置き、依存する P3/P5/P6/P9/P12/P18/P19/P20/P21/P22/P23 と非依存の P1/P2/P4/P7/P8/P10/P11/P13/P14/P15/P16/P17/P24 を明示区別）。
     - Codex P3：安全崖勾配は原因仮説として明記。

4. **`experiments/at4_r2_efe_continual/README.md`**
   - r2.0 手順・r1.0 との 1 点差分表・`U8/U9`・反証条件（`r3` 禁止）。

## 完了条件
- 実装後、`julia experiments/at4_r2_efe_continual/run_at4_r2.jl --mode unit` を実行し、`U1〜U9` 全件 PASS（`UNIT: PASS`）を確認して簡潔に報告せよ（新正規帯 `73166xxx` は一切実行禁止）。
