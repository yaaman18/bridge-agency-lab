# Stage AT3 統合本番 r1.0 (`experiments/at3_single_wallet/`) 開発・検証ログ

- **仕様**: [S-AT3-SINGLE-WALLET.md](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/discussion/specs/S-AT3-SINGLE-WALLET.md) 確定版 r1.0（承認 `#156`, 2026-12-21, 凍結後改訂上限 `r2` まで・`r3` 禁止, `phenomenal_claim = :not_certified` 固定）
- **役割分離**: 実装＝`claude-lab`、読取専用独立 I-R＝`codex-lab`（Round 1 `CHANGES_REQUESTED`［P1〜P6・P9］→ 全修正 → Round 2 `ACCEPT`）
- **4 ファイル SHA-256 凍結**: [freeze-at3-single-wallet.txt](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/freeze-at3-single-wallet.txt)（`4/4 OK`）
  - `experiments/at3_single_wallet/at3_core.jl`: `1180f5bb726e3730a9c2ef1b02ea46a38faef4dd0b1b59040cde0a3219c25e3e`
  - `experiments/at3_single_wallet/run_at3.jl`: `6cdef45dc2fafd576ce098caba604a6823dacf3942e8bb868fe5741b737f1240`
  - `experiments/at3_single_wallet/at3_predictions.toml`: `7bc27c2ce04b0cf882a083a3ff6badd25757ec69a855ba01bd39403c2f4f0d9e`
  - `discussion/specs/S-AT3-SINGLE-WALLET.md`: `dbbea0e45c63afeb857f82cc611d2a94bf85649169e622a6b8fda8c8abdd1a18`

---

## 1. 独立 `--mode unit`（`out/unit.log`、凍結前）
- **結果**: **`unit checks: 103/103 OK (93.2 s)`, `UNIT: PASS`**
- **既存正規凍結マニフェスト**: 全 28 件 **`149/149 OK`**（新規 `freeze-at3-single-wallet.txt` 4/4 と合わせ全 29 件 **`153/153 OK`**）。
- **`CAL 73162901..36`（参考、`SPLIT_WALLET` 9 点スイープ選定のみに使用）**:
  - `SPLIT_WALLET` 9 点（`10..90%`）W11 完走：`20%` のみ `2/36`（他 8 点すべて `0/36`）→ 辞書順選定 **`ρ* = 20`**（`at3_predictions.toml` `[constants] split_rho_star = 20` と一致確認）。
  - G1〜G4 PASS、G5 参考 `k_fail = 5/36`（事前予測は 1 ビットも変更せず凍結）。

---

## 2. 凍結済み `--mode dev`（`DEV 73162101..36`, 1 回限り `dev_started.stamp` `O_EXCL`, `out/dev.log`）
- **公式判定**: **`VERDICT: AT3_DEV_FAIL`**
  - `dev_started.stamp` 発行、`dev_pass.stamp` 非発行、完全未見 **`EVAL 73162201..36` は 1 バイトも開封せず完全保護**。
- **事前予測照合**: **`28 / 33` 的中**（外れ 5 件を全開示）：
  1. `verdict`: 予測 `== PASS`, 実測 `FAIL`
  2. `g5_pass`: 予測 `== true`, 実測 `false`
  3. `k_fail`: 予測 `<= 2`, 実測 `5`
  4. `oracle_ub_max`: 予測 `< 0.50`, 実測 `0.5093`（平均 `0.4182`）
  5. `split2_w11_complete`: 予測 `>= 31`, 実測 `25`（単一財布の主張射程限定は発動せず）

### 関門別詳細（`DEV 73162101..36`, `N = 36`）
- **G1（保存・漏洩・凍結・TRM ゼロショット・固着・分離・$\Delta Q>0$・`COST_DRAIN`）：PASS**
  - 3 プール＆4 プール `Int64` 保存誤差 `0`、静的＋動的反事実漏洩 `0`、凍結重み第 2 期後不変 `true`。
  - **`TRM_SHARED`（最大 `108 MAC`）**：既見 `1.0000`・**未見 `r = 3` ゼロショット `1.0000`（`36/36` 全満点）**。
  - **`NONREC_MLP_SCALAR`（`114 MAC > 108 MAC`）**：既見 `0.8796`・**未見 `r = 3` `0.1528` `[0.0278..0.3333]`**（参考 `NONREC_MLP_THERMO`: `0.0409`、`FIXED_K1`: 総合 `0.3333`）。
  - `OPT_B(W00/W10) = 0.0004 <= 0.02`、`ERR_C = 0.9867 >= 0.80`、`ERR_B = 0.0000 <= 0.05`、`zero_dq = 0 / 28,282`、`COST_DRAIN` 整合 `true`。
- **G2（W11 3 要素全 8 対照撃破＋`EXT` 全 4 周期 DiD）：PASS**
  - `AT3_UNIFIED`：**`W00 36/36 (med 7,351, RMST 500.0)`**・**`W11 36/36 (完走 100%, med 6,222, RMST 500.0)`**・`W11_rec_refires = 1` シード（2 回）。
  - W11 対 8 対照（すべて `>= 31/36` ＆ RMST 優位）：
    - vs `NONREC_MLP_SCALAR (0/36, RMST 43.4)`: **`36/36`**
    - vs `FIXED_K1 (0/36, RMST 28.7)`: **`36/36`**
    - vs `B_MASKED (0/36, RMST 293.8)`: **`36/36`**
    - vs `SPLIT_WALLET(ρ*=20%) (0/36, RMST 149.4)`: **`36/36`**（診断 `SPLIT_2PHASE`: W11 完走 `25/36 < 31`）
    - vs `OPTIMIZER (3/36, RMST 349.4)`: **`36/36`**
    - vs `COMB_TRIGGER (21/36, med 4,473, RMST 334.9)`: **`33/36`**
    - vs `ERR_SEEK (0/36, RMST 43.1)`: **`36/36`**
    - vs `COST_DRAIN (1/36, RMST 341.3)`: **`36/36`**
  - `EXT` 全 4 周期 DiD `(W11 - W10)`（W10 は全滅床）：
    - `P = 40`: **`+2,138.0` (`36/36`)**
    - `P = 70`（主）: **`+841.0` (`28/36 >= 27`)**, 集団 RMST DiD **`+617 (+17.14) > 0`**, シード別生存時間 DiD **`+15.5 >= 0`**, 副指標 W11 単独 **`28/36`**（逆転 8）
    - `P = 100`: **`+1,190.0` (`27/36`)**, RMST DiD `+916`
    - `P = 140`: **`+1,065.0` (`25/36`)**, RMST DiD `+2,380`
- **G3（2×2 二重解離）：PASS（満点）**
  - W11 `AT3_UNIFIED > Z_SURPLUS`: **`36/36`**、W01 `Z_SURPLUS > AT3_UNIFIED`: **`36/36`**、W01 `Z_SURPLUS > OPTIMIZER`: **`36/36`**。
- **G4（順序論理優位）：PASS**
  - W11 `AT3_UNIFIED > COMB_TRIGGER`: **`33/36`**（RMST `500.0 vs 334.9`）。
- **G5（1 シード全 3 要素同時成功）：FAIL（`k_fail = 5/36 > 2`, CP 参考 `0.270`）**
  - 条件 ①（W11 完走）・②（TRM 対照 3 群）・③（`SPLIT_WALLET`）は **`36/36` 全通過（失敗 0）**。
  - 失敗 5 本の内訳：
    - **条件 ④（対 `COMB_TRIGGER`）のみ 3 本**：`73162104, 73162106, 73162116`
    - **条件 ⑤（2 世界合算 対 `EXT_70`）のみ 2 本**：`73162119, 73162128`

---

## 3. 消費済み `DEV` 失敗 5 本の原因分析（`EVAL` 未開封）
- **`CAL`（`k_fail = 5/36`, 条件 ④ 3 本）と `DEV`（`k_fail = 5/36`, 条件 ④ 3 本・条件 ⑤ 2 本）で同一メカニズムが再現**：
  1. `W11` 切替後（`c_high = 79`）、A で正解しても `r_t = 2, 3` なら即 `dE < 0` となる一方、`AT3_UNIFIED` は `z_def_hi = 700` 到達まで約 50 歩待機する。
  2. 実 6-cycle の誤文脈偶発一致率（`~0.20`、MC 代理の `1/12` より大）のもとで、`COMB_TRIGGER` が切替直後から「A 赤字 → B 1 歩当たり → A 赤字 → B 1 歩当たり」のピンポン往復を生き延びて完走する割合が MC `17%` → 実測 `58%` へ上昇し、`AT3_UNIFIED` より約 30 歩早く B を首位採用した 3/36 シードで逆転した。
  3. 残り 2/36 シードは、`EXT_70` が切替直後の位相で発火して B を早期発見したため 2 世界合算で逆転した。
- 消費帯 `CAL 73162901..36 / DEV 73162101..36` は再利用禁止、`EVAL 73162201..36` は未開封保護。改訂枠は最大 1 回（`r2`, `r3` 禁止）が残存。
