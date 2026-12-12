# S96-0g Step 1 `GS-PRECHECK` 実行記録（`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`）

- **実行日時**: 2026-12-12
- **承認 ID**: `decisions-log.md` `#109`（`S96-0g-1`〜`S96-0g-5`、`S96-0f` 不再開記帳済み；Step 1 不通過時は規律どおり即停止・Step 2 未実行）
- **設計確定書**: `discussion/notes/D-S96-0g-CUE-FADE-HOLD.md`（r1.1, SHA-256 `22e0bb1ad667e02c5210be47ea396256d870138420ef0a78de1979b633b4963f`）
- **実装・凍結前 I レビュー履歴**:
  - `claude-lab` 実装（`discussion/.claude-turns/20261212-103433-code-medium.json`）：`s96_0g_core.jl`（`d34f1e2d...`）・`dev_check.jl`（`baa1f1fe...`）、86/86 `UNIT_PASS`、整数表全 53/53 一致、`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0。
  - `codex-lab` 凍結前独立 I-R Round 1（`discussion/.codex-turns/20261212-111241-medium.jsonl`）：`P1[ACC]`, `P2[ACC]`, `P3[CHG]` 1 件（移動/胞子証人不在時の `nothing - 1` 例外回避）。
  - `claude-lab` 最小修正（`discussion/.claude-turns/20261212-111617-code-low.json`）：`dev_check.jl` に `find_witness_step`・`jh` ガード・空フィクスチャ回帰テスト追加、**88/88 `UNIT_PASS`**、`formal/check.sh` exit 0、`core/check/run.sh` exit 0。
  - `codex-lab` 凍結前独立 I-R Round 2（`discussion/.codex-turns/20261212-112554-low.jsonl`）：**`P1..P3 ALL ACC`**（厳密 6 行凍結承認）。
- **事前凍結**: `experiments/freeze-s96-0g-gs-precheck.txt`（厳密 6 行、全 28 凍結 **93/93 `OK`**）
  - `gs_precheck_predictions.toml`: `234f8cda5328aaf9a857d996ca13ff94c26618858c35d276e85ce1524c87c844`
  - `s96_0g_core.jl`: `d34f1e2d180be73b168123b36654671df71dce12b64d07f0c3202678b908b799`
  - `dev_check.jl`: `c77790435f47843cd38edfca4fdd60ac35c670481c046d9763b60a82f863336c`
  - `port_mapping_contract_p22_delayed_cue_fade.toml`: `a8251953e61d1b2d214e888a85b86fd798a546032ac545f31be1582269e979f7`
  - `species_aue_2d_p22_mem_s4_delayed_cue_fade.toml`: `4a77ccd67a61d3958eed52aaa915ab8b22473f63afd94d798a70b67dd6ceb9a4`
  - `D-S96-0g-CUE-FADE-HOLD.md`: `22e0bb1ad667e02c5210be47ea396256d870138420ef0a78de1979b633b4963f`
- **実行ログ**: `experiments/s96_0g_p22_cue_fade/out/gs_precheck.out`（SHA-256 `3604347eab68934bbfaaa4274ea981a715f62dcce9df0bdc69b8464b7398efe0`、所要 127 s）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 判定サマリ（確認した事実）

- **単体検証（`--mode unit`）**: **88/88 `UNIT_PASS`**（exit 0；`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0）。
- **整合性・物理検証（`GS-INPLACE`）**: **`GS-INPLACE: FAIL`**（全 119 チェック中 113 PASS / 6 FAIL）
  - 物理整合（`bit_eq` 14 条件＋2 ドナー全ビット一致・625 胞子・3,134 移動 2400-bit 全通過・最大保存則誤差 **`4.547e-10 < 1e-9`**・反対称性 83/83 歩成立・`NOMASK` は凍結 `S953Core` / `S960bCore` と完全一致）はすべて **PASS**。
  - `GS-INPLACE` 側の FAIL 2 件はいずれも **`REF_MEM_S4_CUE3_C8` が 83 歩で早期死亡した副次結果**：
    1. `OFF zero supply (g5)`：`REF_MEM_S4_CUE3_C8` が最初の OFF 歩 `s = 144` に到達できず `noff = 0`（ただし生存した全 12 遮蔽腕の到達 OFF 歩ではすべて `port.inflow` 増分 0.0、`MEM_RESET_C8` は 987 歩完走し全 OFF 歩通過）。
    2. `NC: no reference record past step 100`：`REF_MEM_S4_CUE3_C8` が 83 歩で終了したため歩 100 超の `h_in` 改ざん証人なし（Round 1 修正の `jh` ガードにより例外終了せず生物診断・予測 10 項目出力まで完走）。
- **性能関門（`GS-PRECHECK` on 合成種子 `969993`, `trial_dirs = EWEWNSWS`）**: **`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`**
  - **関門 (0) D1 先行関門 PASS**: `W90_ZERO_C8 = 7`（143 歩）、`W90_ZERO_C6 = 8`（162 歩）。
  - **関門 (1) FAIL**: `REF_MEM_S4_CUE3_C8 = 10` 胞子（83 歩で死亡）に対し、18 無記憶基準線すべてで `+30%` 未達（最良 `NOMEM_intero_W_C6 = 52`, `NOMEM_E_C6 = 44`, `NOMEM_intero_E_C6 = 42`, `NOMEM_W_C6 = 41`, `NOMEM_idle_C6 / NOMEM_brake_C6 = 10`；参考 `MEM_RESET_C8 = 22`［987 歩］、`MEM_YOKED_SELF_C8 = 21`［473 歩］、`NOCTL_C4 = 8`、`OFF_C8 = 7`、`NOMASK_MEM_C8 = 190` vs `NOMASK_REF_C6 = 197`）。
  - **関門 (2) FAIL**: `n_dir_match = 1/8`（関門 `>= 6/8`）。
  - **関門 (3) `E_mem'` 帰無対照 PASS**: `MEM_RESET_C8`（8 適格窓すべて `:feed`）両軸 `flip = 0/0`、`n_live_match = 8/8`。
  - **関門 (4) 暗期目標到達 FAIL**: `REF_MEM_S4_CUE3_C8 = 0/8`（vs `MEM_RESET_C8 = 0/8`）。
  - **関門 (5) 本群 `E_mem'` 非退化 FAIL**: `REF_MEM_S4_CUE3_C8`（1 適格窓 `:feed`）で `x (1,0,0,1), y (1,0,0,1)`, `nflip = 0, dsum = 0, n_live_match = 0/1`。
- **事前診断予測（非関門、結果を見て書き換えていない）**: **5/10 HIT**（`max_reset_dark_arrivals`, `max_redeparture_count`, `max_first_hungry_rel` [5<=35], `min_h_at_first_hungry` [769>=280], `max_trial2_8_sk_opp_on` [0/0] HIT；他 5 件 MISS）。

---

## 2. 決定的原因の特定（確認した事実＋推論）

### 試行 1 診断（`REF_MEM_S4_CUE3_C8`, `trial_dirs = EWEWNSWS`, 83 歩で死亡）
- Trial 1 (`E`, `s = 40..47`): `on_prev = 1`, `sk_opp_on = 1`, `vis_par = +6/-5 (net +1)`, `one_sided = 3`, `both_on = 3`, `cue_start_delay = 2`, `p_cue_arrival = -1`, **明期末 `h_end = (+851, -851, -432, +432)`**（`dir_match = 1`）。
- 暗期初空腹歩 `s_h = 53`（`first_hungry_rel = 5`, `:feed`）：**実軌跡 `live r.h_in[54][E] = +769`** に対し、**`H0` リプレイ `replay_h_eval_dk = +220`（`< 256`、`live_match = 0`）**。
- 暗期 35 到達歩のうち `s_intero == 1` が `23` 歩、暗期非ゼロ指令が `23` 歩。

### 原因の完全特定（推論）

1. **83 歩即死の直接原因＝「`s < 40` 初期ホーム期のホバリング視覚誤差が、記憶 `h`（特に直交軸 `h_N = +432` と `h_E`）を事前汚染し、暗期空腹時に真東 `(1,0)` ではなく北東斜め `(1,-1)` へ 23 歩暴走した」**：
   - 試行 1 明期 8 歩だけの `vis_par` は `net = +1` であり、`H0` からのリプレイは `h_E = +220 < 256` に過ぎなかった（そのため本群 `E_mem'` も `nflip = 0`・`n_live_match = 0/1` となった）。
   - それにもかかわらず実軌跡の `h_end` が `(+851, -851, -432, +432)` と異常に大きかったのは、**`s < 40` の満腹ホーム滞在中に、エージェントの体とパッチ中心の微細なズレ視覚誤差を `w_vis = +224, w_self = +251` が 40 歩かけてそのまま積分してしまったため**である。
   - 結果、暗期 `s_h = 53` で空腹になった瞬間、`h_E = +769 >= 256` と直交軸 `h_N >= 256` が同時に発火して斜め北東 `(1, -1)` へ離脱し、目標 `(22, 12)` を完全に外して 83 歩で即死した。
2. **試行 1（`D_CUE = 5, T_CUE = 8`）での視覚不足（`sk_opp_on = 1, cue_start_delay = 2, net = +1`）**：
   - `T_START = 40` で `P_0` に溜まった巨大な `A` 山に対し、`D_CUE = 5` の 1〜2 歩目の供給（`0.09/歩`）が弱く、`s_k = 40` で即 `sk_opp_on = 1`・`cue_start_delay = 2`・`both_on = 3` が起きて `H0` からの正味信号が `+1`（`h_E = +220 < 256`）しか乗らなかった。
3. **副次所見（`NOMEM_idle/brake = 10` 圧縮は成功、ただし往復列で定方向走査が `41..52`）**：
   - `T_CUE = 8`＋`OFF = 16` により `NOMEM_idle_C6 / NOMEM_brake_C6` は `S96-0f` の `57` から **`10` 胞子へ劇的に圧縮された**。一方、`969993` の `EWEWNSWS` は東西往復のため定方向走査 `NOMEM_intero_W_C6 = 52` が最良基準線となった（通常環境 `197` の 26% でヘッドルーム 3.8 倍は維持）。

---

## 3. 種子保護・非変更境界・規律開示

- **消費済み（再利用厳禁）**: 合成種子 **`969993`**（Phase 3 合成種子 7 個目；既消費 `969001..969004`, `969999..969994` も再利用禁止）。
- **完全未開封保護（安全弁発動により Step 2 未実行）**:
  - `experiments/freeze-s96-0g-dev.txt`：未作成。
  - dev 予備 4 種子：**`969005..969008`**（完全未開封）。
  - Phase 3 本番評価 16 種子：**`960001..960016`**（余白 `960017..960024`、完全未開封）。
- **非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`experiments/s96_0b..s96_0f/` 全ファイル・全 28 凍結ファイル（**93/93 `OK`**）すべて無傷。
- **規律開示**: `claude-lab` 最小修正時に Claude Code タスクログ 1 件が `/private/tmp/claude-501/.../tasks/` に自動残置された旨の申告あり（削除せず開示）。`git commit` / `git push` 未実施。
