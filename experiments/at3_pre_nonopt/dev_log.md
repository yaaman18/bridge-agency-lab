# Stage AT3 Step -1（`at3_pre_nonopt` r1.0）実行・検証ログ

- **日付**: 2026-12-21
- **承認番号**: `#154`（`Stage AT3 Step -1` r1.0、凍結後改訂上限は `r2` まで 1 回限り、`r3` 禁止）
- **仕様書**: `discussion/specs/S-AT3-PRE-NONOPT.md`（確定版 r1.0、`91dbe9c1...`）
- **役割分離**: 実装＝Claude Code（`claude-lab`）、読取専用独立 I-R＝Codex（`codex-lab`、Round 1 Must-Fix P1〜P7 全修正 → Round 2 `ACCEPT`［凍結可・残存 Must-Fix なし］）
- **凍結マニフェスト**: `experiments/freeze-at3-pre-nonopt.txt`（4/4 OK）
  - `91dbe9c1246ef5ec450288fcbfa1d0a51409fe788f63afb948fbd7fd48253a66  discussion/specs/S-AT3-PRE-NONOPT.md`
  - `053cfd0ee960df6ac2f3f7320efea6aaf6d3a6bcf3efcaf0ab582969e6ff8c33  experiments/at3_pre_nonopt/at3_pre_core.jl`
  - `36e6e5fc2223dc5ce127a52957aab5342d321858df09ab5161bb6de9b223f1c8  experiments/at3_pre_nonopt/run_at3_pre.jl`
  - `ca1d42dba056a76d542d6844df8173d41b9d131c39daaa2aa7f6456d173a75aa  experiments/at3_pre_nonopt/at3_pre_predictions.toml`
- **シード帯の状態**:
  - `CAL 73160901..36`: 消費済み（`out/unit.log`、再利用禁止）
  - `DEV 73160101..36`: 消費済み（`out/dev.log`、`dev_started.stamp` 発行済み、`dev_pass.stamp` 非発行、再利用禁止）
  - **`EVAL 73160201..36`: 完全未開封保護**（`eval_started.stamp` 不在・1 バイトも実行していない）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 公式判定（`DEV 73160101..36`）

- **独立 `--mode unit`（`out/unit.log`）**: **`UNIT: PASS`（50/50 OK, 56.6s；既存全 26 正規凍結 `141/141 OK`）**
- **`DEV 73160101..36`（`out/dev.log`）**: **`VERDICT: AT3_PRE_DEV_FAIL`**（`DEV_RC = 1`、`dev_pass.stamp` 非発行、`EVAL 73160201..36` 完全未開封保護）
- **事前予測照合（`DEV`）**: **`27 / 30` 的中（外れ 3 件・全件開示）**
  - `MISS did_median_p140`: 予測 `> 300`、実測 **`+220.0`**
  - `MISS g2_pass`: 予測 `true`、実測 **`false`**（上記 `P_ext = 140` 1 項目のみにより連鎖未達）
  - `MISS verdict`: 予測 `PASS`、実測 **`FAIL`**（同上）
  - なお参考照合 `CAL 73160901..36` は `27/30`（G1〜G4 PASS・G5 `k_fail = 4/36`；的中率には非算入）。

### 関門別結果（`DEV 73160101..36`, `N = 36`）

| 関門 | 判定 | 実測サマリ |
|---|---|---|
| **G1**（保存・無漏洩・固着・分離・$\Delta Q>0$・`COST_DRAIN` 整合） | **PASS** | 3 プール `Int64` 保存誤差 `0`、静的＋動的反事実漏洩 `0`、`OPT_B(W00/W10) = 0.0002`、`ERR_C = 1.0000 / ERR_B = 0.0000`、`zero_dq = 0 / 19,423`、`drain-align = true` |
| **G2**（W11 優位・主 `EXT_70` DiD・全 4 周期スイープ） | **FAIL**（1/7 副項目のみ） | vs `OPT/COMB/ERR/COST_DRAIN` 全 **`36/36・36/36・36/36・36/36`**（RMST 全優位）。主 `EXT_70` DiD: `endE med = +770.0`（`32/36` 勝 `>= 27`）、集団 `RMST DiD = +33.64 > 0`、シード別生存時間 DiD 中央値 `+13.5 >= 0`、副指標 W11 単独 `32/36`（逆転 `3`）。全周期スイープ: `P=40: +1540.0 (36/36)`・`P=70: +770.0 (32/36)`・`P=100: +990.0 (29/36)` は全 PASS、**`P=140: +220.0 (23/36)` のみ `> 300` 未達**（ただし `RMST DiD = +79.89`, シード別生存時間 DiD `+50.0`） |
| **G3**（2×2 二重解離 `Z_DEFICIT` vs `Z_SURPLUS`） | **PASS** | W11 `Z_DEF > Z_SUR`: **`36/36`**（`Z_DEF 36/36 [med 2,400, RMST 500.0]` vs `Z_SUR 2/36 [0, 354.0]`）；W01 `Z_SUR > Z_DEF`: **`36/36`**（`7,670` vs `5,085`）；W01 `Z_SUR > OPT`: **`36/36`** |
| **G4**（順序論理優位 `Z_DEFICIT` vs `COMB_TRIGGER`） | **PASS** | W11 `Z_DEF > COMB`: **`36/36`**（`36/36 [2,400, RMST 500.0]` vs `0/36 [0, RMST 36.0]`） |
| **G5**（1 シード同時成功 `k_fail <= 2/36`） | **PASS** | **`k_fail = 0 / 36`（全 36 シード `111111` 完全通過）**、片側 95% CP 上界参考 `0.080`、層別失敗数 `perm 0/0/0/0/0/0`・`T_shift 0/0/0/0/0/0` |

- **副対照・診断（`DEV`）**:
  - `TIE_BREAK`: `eps=0` 同点率 `0.00007`（上書き `0` 回）、`eps=10` 近接同点率 `0.00278`（上書き `137` 回）
  - `EXT_YOKED_COUNT`（W11 突入数共用）: W11 完走 `7/36`（`RMST 356.4`）
  - `EXT_ORACLE_T1`（上限参照）: W11 完走 `35/36`（`med 3,290`, `RMST 494.6`）

---

## 2. 消費済み `DEV` 原因診断（単一未達 `P_ext = 140` の構造原因）

- **特定した構造欠陥（`phase_ext` の未均等被覆＋`T_shift` 層との構造エイリアシング）**:
  - 仕様 §1 の位相決定則 `phase_ext(idx, P_ext) = mod(idx - 1, P_ext)`（`idx ∈ 1..36`）は、`P_ext = 140 > 36` のとき位相空間 `0..139` のうち **`0..35`（全体の 25.7% 帯域）のみしか標本せず、`36..139`（74.3%）を 1 回も標本しない**。
  - さらに `idx` が増えるほど `T_shift`（`120 -> 220`）も `phase_140`（`0 -> 35`）も単調増加するため、発火時刻 `t = 13 - phase_140 + 140*k` が、`T_shift = 120` 層（`t = 148..153`, 切替後 `+28..33`）・`T_shift = 140` 層（`t = 142..147`, 切替後 **`+2..7`**）・`T_shift = 220` 層（`t = 258..263`, 切替後 `+38..43`）の **36 シード中 18 シード（半数）に構造的エイリアシングでロックオン** した。
  - 一方、事前 500 回 MC では `idx = 1..500` で `mod(idx-1, 140)` が全位相 `0..139` を 3.5 周均等に覆っていたため `P_ext = 140` の `endE DiD` 中央値は `+770.0` であった。
- **改訂候補（r2 承認待ち・未着工）**: 物理定数・8 群・全 5 関門閾値 G1〜G5 は 0 差分据え置きのまま、位相割当規則 1 点のみを全位相帯 `[0, P_ext)` 均等被覆かつ `T_shift`・`perm` 層と直交な決定則（例：`phase_ext(idx, P_ext) = div((mod(7 * (idx - 1), 36)) * P_ext, 36)` あるいは 6×6 各層内で `[0, P_ext)` を等間隔分散する固定表）へ最小改訂し、完全未使用新帯 `73161xxx` で最終 1 回限り（`r2`、`r3` 禁止）検証する案。
