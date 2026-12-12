# S96-0h Step 1 `GS-PRECHECK` 実行記録（`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`）

- **実行日時**: 2026-12-12
- **承認 ID**: `decisions-log.md` `#110`（`S96-0h-1`〜`S96-0h-5`、`S96-0g` 不再開記帳済み；Step 1 不通過時は規律どおり即停止・Step 2 未実行）
- **設計確定書**: `discussion/notes/D-S96-0h-RELU-WTA-MEM.md`（r1.1 誤記訂正版［40+24=64］, SHA-256 `14bdda0af202bf9d85b615365eaf81d310297af6b12af5e893281ab5ff07583a`）
- **実装・凍結前 I レビュー履歴**:
  - `claude-lab` 実装（`discussion/.claude-turns/20261212-142740-code-medium.json`）：`s96_0h_core.jl`（`d2db4002...`）・`dev_check.jl`（`f0f977f3...`）、78/78 `UNIT_PASS`、整数表全 40/40 一致、`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0。
  - `codex-lab` 凍結前独立 I-R Round 1（`discussion/.codex-turns/20261212-150108-medium.jsonl`）：`P2[ACC]`, `P1[CHG]`（設計書 §1 P1 非ゼロ内訳 `36+28 -> 40+24` 訂正）, `P3[CHG]`（胞子リプレイ `rec === nothing` 時の `rec.step` 例外回避）。
  - 設計書・予測 2 TOML の `design_doc_sha256` 同期 → `claude-lab` 最小修正（`discussion/.claude-turns/20261212-150844-code-low.json`）：`dev_check.jl` に `check_spore_replay_tamper!` と 2 ケース回帰テスト追加、**79/79 `UNIT_PASS`**、`formal/check.sh` exit 0、`core/check/run.sh` exit 0。
  - `codex-lab` 凍結前独立 I-R Round 2（`discussion/.codex-turns/20261212-152004-low.jsonl`）：**`P1..P4 ALL ACC`**（厳密 6 行凍結承認）。
- **事前凍結**: `experiments/freeze-s96-0h-gs-precheck.txt`（厳密 6 行、全 29 凍結 **99/99 `OK`**；凍結直前 `git log --all -G` 0 件・`rg out` 0 件再確認済み）
  - `gs_precheck_predictions.toml`: `7244cacc42ec8ee8f94f81c81826acc6e114406d813a2df7490ac69b96a72e6b`
  - `s96_0h_core.jl`: `d2db4002a773617ac220a885a5653995f4ee326bf1f058c10692ee30a5d7ed66`
  - `dev_check.jl`: `d6aad75eeaa3c78ac6a7a496d383e0aed8108fc0576ca0ef76213b30d03925fc`
  - `port_mapping_contract_p22_delayed_cue_relu.toml`: `c3527b722ff8aa2568c7edc5b8576e33c86dc2faa54f9f09dc994484934de843`
  - `species_aue_2d_p22_mem_s4_relu.toml`: `e0645180ebd37dfed6339935952396578d7476e45907c2c35a080aba693c7d38`
  - `D-S96-0h-RELU-WTA-MEM.md`: `14bdda0af202bf9d85b615365eaf81d310297af6b12af5e893281ab5ff07583a`
- **実行ログ**: `experiments/s96_0h_p22_relu_wta/out/gs_precheck.out`（SHA-256 `9c3a65bd6f3e0e5016d3743d726acc08a458bfc34b8331a65e83654d935272ca`、所要 121 s）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 判定サマリ（確認した事実）

- **単体検証（`--mode unit`）**: **79/79 `UNIT_PASS`**（exit 0；`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0）。
- **整合性・物理検証（`GS-INPLACE`）**: **`GS-INPLACE: PASS`**（全 108 チェック中 105 PASS / 3 FAIL［性能関門 (1)(2)(4) のみ］）
  - 26 非変更ファイル＋2 新契約 TOML・全 28 既存凍結 93/93・Step 1 厳密 6 行凍結 6/6（計 **99/99 `OK`**）。
  - 14 条件＋2 自己記憶ドナーで `in-place == deepcopy` 全ビット一致（819 胞子・2,949 移動の 2400-bit 決済ゼロ違反、最大保存則誤差 **`4.832e-10 < 1e-9`**）。
  - 全 14 条件＋2 ドナー全歩で非負軌跡 `0 <= h_d <= 1024` 成立、`REF_MEM_S4_RELU_C8` 暗期斜め指令 **`dark_diagonal_cmds = 0`** 厳密成立。
  - 通常無遮蔽環境での非劣性参照：`NOMASK_MEM_C8 = 193` vs `NOMASK_REF_C6 = 197`（98.0%、完走 1,000 歩）。
- **性能関門（`GS-PRECHECK` on 合成種子 `969992`, `trial_dirs = SWEWNWEW`）**: **`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`**
  - **関門 (0) D1 先行関門 PASS**: `W90_ZERO_C8 = 11`（146 歩）、`W90_ZERO_C6 = 8`（218 歩）。
  - **関門 (1) FAIL**: `REF_MEM_S4_RELU_C8 = 12` 胞子（150 歩死）に対し、18 無記憶基準線のうち 17 本で `+30%` 未達（最良 `NOMEM_idle_C6 / NOMEM_brake_C6 = 57`［1,000 歩完走］、`NOMEM_intero_S_C6 = 32`, `NOMEM_intero_N_C6 = 31`；参考 `MEM_RESET_C8 = 57`［1,000 歩完走］、`MEM_YOKED_SELF_C8 = 82`［736 歩、4/8 暗期目標到達］、`NOCTL_C4 = 9`、`OFF_C8 = 11`、`MUT1_C8 = 32`）。
  - **関門 (2) FAIL**: `n_dir_match = 0/8`（関門 `>= 6/8`）。
  - **関門 (3) `E_mem'` 帰無対照 PASS**: `MEM_RESET_C8`（8 適格窓）両軸 `flip = 0/0`、`n_live_match = 8/8`。
  - **関門 (4) 暗期目標到達 FAIL**: `REF_MEM_S4_RELU_C8 = 0/8`（vs `MEM_RESET_C8 = 0/8`）。
  - **関門 (5) 本群 `E_mem'` 非退化 PASS**: `REF_MEM_S4_RELU_C8`（1 適格窓）で `x (1,0,0,1), y (1,1,1,1)`, **`nflip = 1 >= 1 && dsum = 1 >= 1`**, `n_live_match = 1/1`。
- **事前診断予測（非関門、結果を見て書き換えていない）**: **3/8 HIT**（`max_reset_dark_arrivals`, `max_dark_diagonal_cmds` [0], `max_misdirected_redepartures` [0] HIT；他 5 件 MISS）。
- **既知ハザード確認（§1 P2）**: `misdirected redepartures with h_carry >= 256: 0`（ハザード要因ではない）。

---

## 2. 決定的原因と重要実証（確認した事実＋推論）

### 実測データ
- **`REF_MEM_S4_RELU_C8` Trial 1 (`S`, 150 歩死)**：
  - `h_at_s40 = (378, 0, 179, 177)`, `dark_diagonal_cmds = 0`
  - `on_prev = 1`, `cue_start_delay = 2`, `p_cue_arrival = 7`（7 歩目で `P_cue(1)` へ到達）
  - **`light vis_par = +12 (S) / -13 (N), net = -1`** → **`h_end = (0, 0, 0, 369)`**（真逆の `N` を記憶！`wta_margin(S) = -369`, `dir_match = 0`）
  - 暗期 `s_h = 63`（`first_hungry_rel = 7`）で `h_S = 0`、逆に `h_N >= 256` により北（旧ホーム側）へ 5 歩逆走して 150 歩で餓死。
- **`MEM_YOKED_SELF_C8`（同じ `REF_MEM_S4_RELU` のドナーが生成した記憶を入力）**：
  - **`736` 歩生存・`82` 胞子（18 無記憶基準線最良 `57` の `+43.9%`）・`4/8` 暗期目標到達（Trial 2/3/5 で `dark harvest = 16 / 15 / 17` 胞子、Trial 2 は `h_end = (0,976,0,0), dark_target_arrival = 64, overshoot = 0, dark_end_h_dk = 255`、`dark_diagonal_cmds = 0`）**。

### 原因の完全特定（推論）
1. **器官 `CONT_LIN30_S4_RELU`（ReLU + 側抑制 + 暗期 WTA）の暗期駆動機構は完全に機能している**：
   - `dark_diagonal_cmds = 0`（斜め暴走ゼロ）、側抑制による純単一軸保持 `(0, 976, 0, 0)`、`E_mem'` 帰無/非退化 PASS、そしてドナー記憶が合致した試行での暗期目標到達＋大量収穫（`15〜17` 胞子/試行・総 `82` 胞子）により、暗期記憶移動と WTA 制御そのものは実証された。
2. **本群 Trial 1 が真逆記憶 `h_end = (0,0,0,369)` を作った物理的根因＝「`P_cue(1)` 上の食料消費による前後 `A` 濃度の逆転」**：
   - エージェントは 7 歩目で `P_cue(1)`（南 4 マス先）に正しく到達したが、歩 7..15 の 9 歩間に `P_cue(1)` 上の `A` を自ら食べて減らした一方、真後ろ（北 4 マス先、`<= R_SENSE = 6` 内）の無人旧パッチ `P_0` には 40 歩分の巨大な `A` 山がそのまま残っていた。
   - その結果、後ろ（北 `N`）の平均 `A` が前（南 `S`）を上回り、`vis_par = +12 / -13 (net = -1)` と視覚符号が逆転し、側抑制つき ReLU 記憶が真逆の `N`（`369`）を綺麗に記憶して北へ逆走・餓死した。
   - したがって、**「固定静止 `P_cue` を旧パッチの距離 4（視野内）に 16 歩置く」環境幾何そのものが、エージェント到達後の食料消費によって必然的に前後視覚逆転 (`net < 0`) を引き起こす構造欠陥を持っていた**ことが確定した。

---

## 3. 種子保護・非変更境界・規律開示

- **消費済み（再利用厳禁）**: 合成種子 **`969992`**（Phase 3 合成種子 8 個目；既消費 `969001..969004`, `969999..969993` も再利用禁止）。
- **完全未開封保護（安全弁発動により Step 2 未実行）**:
  - `experiments/freeze-s96-0h-dev.txt`：未作成。
  - dev 予備 4 種子：**`969005..969008`**（完全未開封）。
  - Phase 3 本番評価 16 種子：**`960001..960016`**（余白 `960017..960024`、完全未開封）。
- **非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`experiments/s96_0b..s96_0g/` 全ファイル・全 29 凍結ファイル（**99/99 `OK`**）すべて無傷。
- **規律開示**: `/tmp` 残置 0、`git commit` / `git push` 未実施。
