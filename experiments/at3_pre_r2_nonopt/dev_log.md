# Stage AT3 Step -1 r2（`at3_pre_r2_nonopt`）実行・検証ログ（最終改訂、`r3` 禁止完結）

- **日付**: 2026-12-21
- **承認番号**: `#155`（`Stage AT3 Step -1` 最終最小改訂 `r2`、`r3` 禁止）
- **仕様書**: `discussion/specs/S-AT3-PRE-R2-NONOPT.md`（確定版 r2.0、`6009fdbf...`）
- **役割分離**: 実装＝Claude Code（`claude-lab`）、読取専用独立 I-R＝Codex（`codex-lab`、Round 1 P1/P2/P4 修正 → Round 2 `ACCEPT`［凍結可・残存 Must-Fix なし］）
- **凍結マニフェスト**: `experiments/freeze-at3-pre-r2-nonopt.txt`（4/4 OK）
  - `6009fdbf2b553fb9333d21359dc455f7a1badb0ec835b2b50e307b18169b8069  discussion/specs/S-AT3-PRE-R2-NONOPT.md`
  - `504b2c89244cc15f17dff3ea6c9124a1e996b23c54f75beb3b46a75481567431  experiments/at3_pre_r2_nonopt/at3_pre_r2_core.jl`
  - `162d4a8d6d54d5eb84383a054bafe11ea7485e061d419dafb56499534432e21e  experiments/at3_pre_r2_nonopt/run_at3_pre_r2.jl`
  - `5ef22846135c29231b31b6331976ca2972d44fe313ea5cb29a4e7fe82e990821  experiments/at3_pre_r2_nonopt/at3_pre_r2_predictions.toml`
- **シード帯（全帯消費済み・再利用厳禁）**:
  - `CAL 73161901..36`: 消費済み（`out/unit.log`, `UNIT: PASS 64/64 OK`）
  - `DEV 73161101..36`: 消費済み（`out/dev.log`, `dev_started.stamp`・`dev_pass.stamp` 発行）
  - `EVAL 73161201..36`: 消費済み（`out/eval.log`, `eval_started.stamp` 発行、1 回限り確認的実行）
  - 旧 r1.0 資産（`experiments/at3_pre_nonopt/`・`freeze-at3-pre-nonopt.txt` 4/4 OK・旧保護 `EVAL 73160201..36`）は 1 バイトも非変更・未開封。
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 総合公式判定（`DEV PASS` → 確認的未見 `EVAL FAIL`、`r3` 禁止により公式閉鎖）

- **独立 `--mode unit`（`out/unit.log`）**: **`UNIT: PASS`（64/64 OK, 59.2s；既存全 27 凍結 `145/145 OK`；r1.0 コア許可 7 行以外 0 差分・r1.0 TOML 定数/関門/予測 0 差分機械確認済み）**
- **`DEV 73161101..36`（`out/dev.log`）**: **`VERDICT: AT3_PRE_R2_DEV_PASS (G1..G5)`**（`dev_pass.stamp` 発行、事前予測 **`30 / 30` 全的中**）
- **完全未見 `EVAL 73161201..36`（1 回限り確認的、`out/eval.log`）**: **`VERDICT: AT3_PRE_R2_EVAL_FAIL`**（`eval_started.stamp` 発行、事前予測 **`24 / 30` 的中・外れ 6 件全件開示**；`r3` 禁止規律により現行設計での `Stage AT3 Step -1` を公式閉鎖）
  - **外れた 6 予測（`EVAL`）**:
    1. `MISS did_wins_p70`: 予測 `>= 27` → 実測 **`26`**（1 シード不足）
    2. `MISS w11_single_wins`: 予測 `>= 27` → 実測 **`26`**（逆転 `8`、1 シード不足 → 事前反証条件に従い「危機即応」の強い主張を撤回）
    3. `MISS g2_pass`: 予測 `true` → 実測 **`false`**（上記 `did_wins_p70` 1 項目のみによる連鎖）
    4. `MISS k_fail`: 予測 `<= 2` → 実測 **`4`**（失敗 4 本：`73161209 [000000]`, `73161210 [000001]`, `73161211 [111110]`, `73161220 [000000]`）
    5. `MISS g5_pass`: 予測 `true` → 実測 **`false`**（同上）
    6. `MISS verdict`: 予測 `PASS` → 実測 **`FAIL`**（同上）

### 関門別結果（`DEV` vs 完全未見 `EVAL`、`N = 36`）

| 関門 | `DEV 73161101..36` | 完全未見 `EVAL 73161201..36`（1 回限り確認的） |
|---|---|---|
| **G1**（保存・無漏洩・固着・分離・$\Delta Q>0$・`COST_DRAIN` 整合） | **PASS**（保存誤差 `0`、漏洩 `0`、`OPT_B=0.0002`, `ERR_C=1.0000`, `ERR_B=0.0000`, `zero_dq=0/20,307`, `drain-align=true`） | **PASS**（保存誤差 `0`、漏洩 `0`、`OPT_B=0.0002`, `ERR_C=0.9961`, `ERR_B=0.0000`, `zero_dq=0/20,145`, `drain-align=true`） |
| **G2**（W11 優位・主 `EXT_70` DiD・全 4 周期スイープ） | **PASS**（vs 4 対照 **`36/36×4`**；主 `EXT_70` DiD `+715.0 [31/36]`・集団 RMST DiD `+35.61`・生存時間 DiD `+24.5`・W11 単独 `31/36`［逆転 `3`］；全 4 周期 `+1,605 / +715 / +605 / +770`；`ext140_lockon=12/36`） | **FAIL**（vs 4 対照 **`33/33/33/33`** PASS；全 4 周期 DiD 中央値 **`+1,430 / +660 / +495 / +495` 全 PASS**；主 `EXT_70` 集団 RMST DiD **`+6.61 > 0`**・生存時間 DiD **`+7.0 >= 0`** PASS；**`did_wins_p70 = 26/36`［閾値 `>= 27` に 1 本不足］および副指標 W11 単独 `26/36`［逆転 `8`］のみ未達**；`ext140_lockon=12/36`） |
| **G3**（2×2 二重解離 `Z_DEFICIT` vs `Z_SURPLUS`） | **PASS**（W11 `Z_DEF>Z_SUR 32/36`［`2,800` vs `0`］；W01 `Z_SUR>Z_DEF 35/36`［`8,440` vs `5,470`］；W01 `Z_SUR>OPT 36/36`） | **PASS**（W11 `Z_DEF>Z_SUR` **`33/36`**［`2,500, RMST 477.6` vs `0, 366.1`］；W01 `Z_SUR>Z_DEF` **`35/36`**［`8,055` vs `5,195`］；W01 `Z_SUR>OPT` **`35/36`**） |
| **G4**（順序論理優位 `Z_DEFICIT` vs `COMB_TRIGGER`） | **PASS**（W11 `Z_DEF>COMB` **`36/36`**［`500.0` vs `39.4`］） | **PASS**（W11 `Z_DEF>COMB` **`33/36`**［`477.6` vs `38.4`］） |
| **G5**（1 シード同時成功 `k_fail <= 2/36`） | **PASS**（**`k_fail = 1/36`**, CP 上界参考 `0.125`, 層別 `perm 1/0/0/0/0/0`・`T_shift 0/0/0/0/0/1`） | **FAIL**（**`k_fail = 4/36`**, CP 上界参考 `0.236`, 層別 `perm 0/1/1/1/1/0`・`T_shift 0/3/0/1/0/0`；3 本が W11 `Z_DEFICIT` 死亡、1 本が条件⑥のみ） |

- **副対照・診断（`DEV` / `EVAL`）**:
  - `TIE_BREAK`: `eps=0` 同点率 `0.00000 / 0.00000`（上書き `0/0`）、`eps=10` 近接同点率 `0.00257 / 0.00176`（上書き `107/72`）
  - `EXT_YOKED_COUNT`（W11 突入数共用）: W11 完走 `2/36`（`DEV`）・`3/36`（`EVAL`）
  - `EXT_ORACLE_T1`（上限参照）: W11 完走 `35/36`（`DEV`, med `3,765`）・`36/36`（`EVAL`, med `3,405`）

---

## 2. 確定した科学的結論と主張射程の限定

- **完全未見 `EVAL` で再現された事実**:
  1. 厳密 `Int64` 3 プール単一保存財布・計画器への内部状態漏洩 0・Noisy TV 分離（`ERR_C = 99.6%`, `ERR_B = 0.0%`）・厳密劣位上書き（`zero_dq = 0 / 20,145`）をすべて満たした（**G1 PASS**）。
  2. 危機発火型 `Z_DEFICIT` と余裕発火型 `Z_SURPLUS` の **2×2 二重解離**（W11 `Z_DEF > Z_SUR 33/36`、W01 `Z_SUR > Z_DEF 35/36`, `Z_SUR > OPT 35/36`）が集団レベルで再現した（**G3 PASS**）。
  3. 順序論理フリップフロップ `Z_DEFICIT` は記憶なし組合せ論理 `COMB_TRIGGER` を `33/36`（`RMST 477.6 vs 38.4`）で圧倒した（**G4 PASS**）。
  4. 位相均等化により `EXT_140` 切替直後ロックオンは `18/36 -> 12/36`（理論一様 `11.6`）へ解消され、`DEV`・`EVAL` ともに **全 4 周期スイープ（`40/70/100/140`）の最終残高 DiD 中央値 `> +300`**（`EVAL: +1,430 / +660 / +495 / +495`）および主 `EXT_70` の集団 RMST DiD `> 0`（`+6.61`）を再現した。
- **未認証・撤回された主張（`EVAL FAIL` により公式閉鎖）**:
  - 現行の単一漏洩積分 `z_def` 設計では、`EVAL` において `Z_DEFICIT` の W11 完走率が `33/36 (91.7%)` に留まり（`W00` でも 1 本死亡）、**1 シード同時成功保証（G5 `k_fail <= 2/36`、実測 `4/36`）** および **主外部対照 `EXT_70` に対するシード勝数下限（`>= 27/36`、実測 `26/36`）** を達成できなかった。
  - したがって事前反証条件に従い、現行設計での `Stage AT3 Step -1` の公式認証および「危機即応」の強い主張は撤回し、`r3` 禁止により本設計を公式閉鎖する。`phenomenal_claim = :not_certified` 固定。
