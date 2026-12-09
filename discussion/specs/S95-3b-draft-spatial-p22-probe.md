# S95-3b 仕様書（r1・S-R Round 1 全指摘統合版）: Phase 2 P2-2 主連結成分保存並進 × 純連続重み進化における 2 軸独立空間交換プローブ `E2c'` と新規評価種子独立検証

- **実験 ID**: `S95-3b`（Phase 2 第 6 実験・`main` 純粋進化ライン）
- **改訂履歴**:
  - **r0**（2026-12-08、`neon-lab` 初稿）
  - **r1**（2026-12-08、S-R Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261208-204340-medium.json` S1〜S4 `REVISE`, `BLOCK 0`］・`codex-lab`［`.codex-turns/20261208-204338-medium.jsonl` S1/S2 `ACCEPT`, S3/S4 `REVISE`, `BLOCK 0`］の全 5 点を完全解消）：
    1. **S4 最重要修正（`NC-P22-4` 全 32 入力単個体合成専用式 `synth_32_pass` 確定）**: 全 32 入力（16 視野 × `s_intero ∈ {0, 1}`）の単個体評価では各軸非対称入力が 16 個・寄与個体 1 体のため本番の `N_act >= 100 ∧ n_contrib >= 12` は適用せず、単個体専用式 **`synth_32_pass(W) := (n_x >= 1 ∧ n_y >= 1 ∧ flip_x >= 1//4 ∧ delta_x >= 1//5 ∧ flip_y >= 1//4 ∧ delta_y >= 1//5)`**（厳密 `Rational{BigInt}`）を定義し、偽陽性 8 パターン（全 `false`）・ランダム重み 100 体（通過数 `<= 25 / 100`）・正当 4 パターン（全 `true`）の 3 群すべてへ共通適用する。ランダム幅 `W ∈ {-128..+128}^30` の注記（`eval_lin30` は非ゼロ成分の正スケーリングに対し符号不変であり、`S95-3a` `g=63` 実測平均 `|W| ≈ 24` を十分覆う）を明記。
    2. **S3 排他優先順と軸別理由記録**: `valid_env` 内の各軸 `a ∈ {x, y}` の判定理由を厳密な先勝ち排他順 **`:sym_policy`（`|T_asym_a| < 100`）→ `:inactive_policy`（`|T_act_a| < 100`）→ `:low_contrib`（`n_contrib_a < 12`）→ `:threshold_fail`（`flip` または `delta` 未達）→ `:pass`** で一意確定し、両軸理由 `(reason_x, reason_y)` と系統代表理由をすべて記録する。
    3. **S2 合算定義と帰無側評価可能件数**: `|T_asym_a(cond, k)| = Σ_{j=1}^{expected_len(k)} |T_asym_a(cond, k, j)|`（系統内全選択個体合算）を明記。`n_env_shortfall` は `REEVAL_LIVE` 側のみで数え、`EVOLVED_OFF_IN_LIVE` 側は `n_pass_null` に加え **`n_null_evaluable`**（評価可能系統数：`expected_len >= 1 ∧ |T_act_x| >= 100 ∧ |T_act_y| >= 100 ∧ n_contrib_x >= 12 ∧ n_contrib_y >= 12`）および系統別 `:extinct` / `(reason_x, reason_y)` 内訳を必須開示する。
    4. **S1 全禁止区間の `predictions.toml` 明示列挙**: `[seeds]` に全過去・非本番拒否区間（`refused_ranges`）を明示列挙し、コード内 `seed_guard` および `NC-S11` との 1 対 1 照合を凍結する。
    5. **S4 `NC-S18` 前提条件明記**: 方策由来 FAIL 試験（全歩対称）では `REEVAL_ZERO_C6` 両軸各 `>= 100` を固定、全 16 系統 `:extinct` → `HOLD_NO_SPATIAL_GAIN` 試験では Gen 0 代替 NC 含む `E0` 成立・`E1` 成立・`n_pass_null <= 4` を前提として明記。
- **根拠設計書・承認・不変継承資産**:
  - 合流設計図: `discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md`（r2.1・3 者合意）
  - 設計書: `discussion/notes/D-S95-3b-CAUSAL-PROBE-P22.md`（r1.1・sha `3f7a6ad4c51e9e0e48b7ac212f0c77fd1957f63412661be69ff434145fe5f035`・3 者 D-round 2 往復合意確定・`BLOCK 0`）
  - 承認記録: `discussion/decisions-log.md` `#102`（承認票 `S95-3b-1`〜`S95-3b-5`、`discussion/user-decisions.md` 2026-12-08）
  - 継承前段試験（不変維持）: `S95-3a`（`31a7830`, `discussion/notes/S95-3a-results.md`：行動・対照比較 8/8 関門全通過、旧 `E2c` のみ `4/16` 未達で **`HOLD_NO_SPATIAL_GAIN (failed: E2c)`** — 本判定は永久不変とし上書きしない）
  - dev 4 種子省略の根拠（`S95-3b-3`）: 物理・環境・表現・変異則は凍結済み `s95_3a_core.jl` を 1 バイト非変更継承するため、物理ヘッドルーム確認の dev 4 種子消費は行わず、合成検証専用種子 `959987` 上で全 32 入力手計算表・偽陽性 8 パターン・ランダム重み 100 体（`synth_32_pass <= 25 / 100`）・正当 4 パターン・全 22 NC（`-t 8`）・`-t 12 --mode smoke`（`GS-0..GS-5`）・`codex-lab` 独立 I-R を完全検証する。
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/*.lean`（`formal/SpatialMoveConserved.lean` 含む）・現行系列 **全 20 既存凍結ファイル（53 件）**・`experiments/s92_common/`・`experiments/s95_0`〜`s95_3a` 全ファイル・未使用主列種子（`1600–1617`, `2860–2899`）・既消費および温存済み過去種子（`S95-3a` 評価 `956001..956016`, 余白 `956017..956024`, dev `959605..959608`, 合成 `959988` 含む）は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §1 目的・問い・事後プローブ再設計の誠実開示・射程限定

1. **事後プローブ再設計の誠実開示**:
   - 本試験 `S95-3b` の新プローブ **`E2c'`**（2 軸独立空間交換 `X: E↔W` ∧ `Y: S↔N`）は、`S95-3a`（`956001..956016`）の結果（8/9 関門圧勝・旧 `E2c` 単独未達 `4/16`）を観測したのちに設計された。
   - ゴールポスト移動および事後フィッティングを完全に遮断するため、①`S95-3a` の `HOLD_NO_SPATIAL_GAIN` 判定は永久不変とし、②既消費種子 `956001..956016` を用いた閾値調整・事前確認は一切禁止し、③完全未開封の新規 16 評価種子 **`957001..957016`** での 1 回限り検証のみで合否を判定し、④非視覚進化帰無対照 `EVOLVED_OFF_IN_LIVE`（`n_pass_null >= 5` で `INVALID [PROBE_NULL_FALSE_POSITIVE]`）および合成ランダム重み 100 体上限（`synth_32_pass <= 25 / 100`）の二重の偽陽性封鎖関門を事前凍結する。
   - 有理数閾値 `1//4`, `1//5` は旧 `E2c` から数値継承するが、介入操作（2 軸独立空間交換）および分母集合（`T_act_x`, `T_act_y`）が異なるため、通過難度は旧 `E2c` と同一ではない旨を明記し、旧 `S95-3a` `E2c`（`T_unique` 1-bit flip）もゲート外記述診断として全 16 系統併記する。
2. **本試験 `S95-3b` が問うこと**:
   - 凍結済み P2-2 物理＋厳格環境および純連続進化（`CONT_LIN30, n_cost = 6, p_mut = 0.25, G = 64, N_POP = 24, N_REEVAL = 24`, 可塑性 `:off`）のもとで、完全未開封の 16 新規評価系統 `957001..957016` が、**前提 2 関門（`E0, E1`）および 9 評価関門（`E2a, E2b, E2c', E2d, E3a, E3b, E4a, E4b, E4c`）の全 11 関門を同時突破するか**。
3. **結果票の厳密区別と撤退基準**:
   - 結果票では **判定不能停止（`INVALID`：整合/決定性/同軸環境不足/帰無偽陽性）** と **有効試験での機構不支持（`HOLD_GEN0_COLLAPSE` / `HOLD_NO_SPATIAL_GAIN` / `STAGE_PARTIAL_HOLD`）** を明確に区別する。
   - 全 11 関門の 1 つでも欠ければ Phase 3 へ進まず、`CONT_LIN30` 純連続進化単独での Phase 2 通過を断念する。`PHASE2_SPATIAL_PASS` 成立時でも同一系統同時成立数 `n_joint_causal < 12` なら集団レベル個別成立へ結論を厳密限定する。`phenomenal_claim = :not_certified` 固定。

---

## §2 不変参照（24 ファイル）・4 継ぎ目契約・全 21 凍結ファイル（55 件）・種子体系・7 タグ配線

1. **不変参照 `[unchanged_refs]`（24 ファイル、全 64 桁 SHA-256 を `GS-0` および本番冒頭で実測照合）**:
   - `S95-3a` 継承 21 ファイル（`core/matter.jl` [`00e14d20...`], `core/jsmath.jl` [`65cc0230...`], `rust/onelife-trm/src/spec.rs` [`cca8c1d3...`], `rust/onelife-trm/src/bed.rs` [`679c4a2b...`], `experiments/s92_common/spore_bed_common.jl` [`9094d2b8...`], `experiments/s92_common/nc_common.jl` [`ca581495...`], `experiments/s95_0_spatial_2d/s95_0_core.jl` [`a169a87b...`], `experiments/s95_0_spatial_2d/port_mapping_contract.toml` [`c6e0cc6b...`], `experiments/s95_0_spatial_2d/species_aue_2d.toml` [`1be93051...`], `experiments/s95_2_spatial_cont/s95_2_core.jl` [`82f13606...`], `experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml` [`2260cd70...`], `experiments/s95_2b_lifetime_plasticity/s95_2b_core.jl` [`f5b3e4f7...`], `experiments/s95_2b_lifetime_plasticity/species_aue_2d_p2b_plast.toml` [`d6e521f1...`], `formal/SpatialMoveConserved.lean` [`50bc5e57...`], `experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml` [`9435f039...`], `experiments/s95_3_spatial_p22/species_aue_2d_p22.toml` [`d65b9345...`], `experiments/s95_3_spatial_p22/s95_3_core.jl` [`3cfd250a...`], `experiments/s95_3a_spatial_p22_evo/dev_predictions.toml` [`378bc3f2...`], `experiments/s95_3a_spatial_p22_evo/s95_3a_core.jl` [`8fff35c3...`], `experiments/s95_3a_spatial_p22_evo/dev_check.jl` [`7b07c774...`], `discussion/notes/D-S95-3a-SPATIAL-P22-EVO.md` [`65bc10ab...`]）
   - ＋ 3 ファイル：
     - `experiments/s95_3a_spatial_p22_evo/predictions.toml` = `c4c7cbf75cfce679f3f73dc39162e1ca24ed30f9286ac8410ebb8050d34bae9d`
     - `discussion/specs/S95-3a-draft-spatial-p22-evo.md` = `673d24e574abcbfdaed366bb178ec2dc659a41b6f9399fe4674c7b40f0828370`
     - `discussion/notes/D-S95-3b-CAUSAL-PROBE-P22.md` = `3f7a6ad4c51e9e0e48b7ac212f0c77fd1957f63412661be69ff434145fe5f035`
2. **4 継ぎ目契約と全 21 凍結ファイル（55 件）照合**:
   - `S953bCore.verify_contracts!()` は `S953aCore.verify_contracts!()`（13 不変＋P2-2 契約 2 TOML＋`"spatial_p22_cont_lin30"`）に加え、`s95_3a_core.jl`（`8fff35c3...`）の無変更を照合する。
   - `GS-0` および本番冒頭で、現行系列 **全 20 既存凍結ファイル（53 件）**（`freeze-s90`..`freeze-s95-3a`）に加え、新設 **`experiments/freeze-s95-3b.txt`**（厳密 2 行：`experiments/s95_3b_spatial_p22_probe/predictions.toml`・`discussion/specs/S95-3b-draft-spatial-p22-probe.md`）の **全 21 本・55 件** すべてを SHA-256 実測照合する（1 行でも不一致・欠損・余剰があれば世界を作らず・出力を書かず即停止）。
3. **新規消費種子と `seed_guard`（ホワイトリスト＋全過去禁止区間明示列挙、`predictions.toml [seeds].refused_ranges` と 1 対 1 照合）**:
   - **本番評価種子（16 系統、1 回限り消費、完全未開封）**: `957001..957016`（代表逆順対象：`957001`）
   - **`smoke`・負対照専用合成種子**: `959987`
   - **明示拒否区間（`predictions.toml [seeds].refused_ranges` へ全区間 `[lo, hi]` 形式列挙・`GS-0` / `NC-S11` / `NC-S12` 照合）**:
     - 未使用主列：`[1600, 1617]`, `[2860, 2899]`
     - `S92-0..6`：`[920001, 920024]`, `[921001, 921024]`, `[921101, 921148]`, `[922001, 922024]`, `[923001, 923024]`, `[924001, 924024]`, `[925001, 925024]`, `[926001, 926024]`, `[929101, 929608]`
     - `S95-0`：`[950001, 950024]`, `[959001, 959008]`, `[959999, 959999]`
     - `S95-1`：`[951001, 951024]`, `[959101, 959108]`, `[959998, 959998]`
     - `S95-2`：`[952001, 952024]`, `[959201, 959208]`, `[959996, 959997]`
     - `S95-2b`：`[953001, 953024]`, `[959301, 959308]`, `[959994, 959995]`
     - `S95-3` / `S95-3a`：`[956001, 956024]`, `[959601, 959608]`, `[959988, 959989]`
     - `S95-3b` 非本番区画：`[957017, 957024]`, `[959701, 959708]`, `[959986, 959986]`
4. **`s95_3b_core.jl` 薄ラッパーと独自ハッシュタグ 7 種（＋NC 乱数タグ 1 種）**:
   - `experiments/s95_3b_spatial_p22_probe/s95_3b_core.jl`（`module S953bCore`）は凍結済み `s95_3a_core.jl` を無変更 `include` し、以下を実装する：
     - `donor_patch_dirs_3b(seed, g)` / `make_donor_env_p22_3b(seed, g)`（タグ `"S95-3b:donor_patch_dir"`、`SC.patch_dirs` と同一抽選構造＋`C3.patch_centers_p22` 無変更利用）
     - `build_vision_donor_p22_3b(seed, g; buf = nothing)` / `build_self_move_donor_p22_3b(seed, g, W; n_cost = 6, buf = nothing)`（`make_donor_env_p22_3b(seed, g)` 上で `run_p22_episode!` / `run_p22_deepcopy_ref` を実行）
     - `yoked_shift_3b(seed, g, slot) = 250 + Int(SC.derive_u32("S95-3b:yoked_shift", seed, g, slot) % 501)`
     - `mutate_lin30_3b(W, seed, g, slot, emit_seq; force = false) = A3.mutate_lin30_3a(W, seed, g, slot, emit_seq; force = force, tag_prefix = "S95-3b")`（タグ `"S95-3b:mut_gate"`, `"S95-3b:mut_row"`, `"S95-3b:mut_val"`）
     - 2 軸独立空間交換プローブ関数：`probe_step_p22_axes(W, inp)`, `probe_heads_p22_axes(W, heads)`, `aggregate_probe_axes_p22(ind_stats)`, `synth_32_pass(W)`
   - 残る 2 タグ `"S95-3b:pick"`, `"S95-3b:reeval_pick"` は `s95_3b_run.jl` で配線する。NC ランダム重み 100 体専用タグは `"S95-3b:nc_rand"`（本番非使用）。本環境パッチ方向のみ `"S95-0:patch_dir"` を `make_env_p22` から無変更継承。

---

## §3 物理環境・発芽・進化 4 腕・独立ドナー・9 主再評価＋1 補助条件

- `S95-3a` 仕様書 r1 §3 と完全同一の物理・課金・決済・発芽規則（`germinate_p22!`・`verify_germination`）・外部資本台帳 2 層防御（実走直接観測ドナー `run_donor_audited!`、1 ドナーあたり `1 + restarts` 世界）・4 進化腕（`P22_LIVE_MUT`, `P22_OFF_MUT`, `P22_YOKED_MUT`, `P22_LIVE_NOMUT`）・`GS-3`・`SporeRegistry`（`spore_id == (emitted_gen, parent_slot, emit_seq)` 昇順＋剰余非復元抽出 `deleteat!(rem, k)`）・9 主再評価条件（`REEVAL_LIVE`, `REEVAL_OFF`, `REEVAL_YOKED_2D`, `REEVAL_YOKED_MOVE`, `REEVAL_ZERO_C6`, `REEVAL_NOCTL_C4`, `EVOLVED_OFF`, `EVOLVED_YOKED`, `EVOLVED_NOMUT`）＋補助 1 条件（`EVOLVED_OFF_IN_LIVE`）を採用する（タグのみ `S95-3b:` 7 種へ切替）。
- **`EVOLVED_OFF_IN_LIVE` の役割拡張**: 系統評価量 `S_cond` は従来どおりゲート外記述診断だが、**`E2c'` プローブの非視覚進化帰無対照（`n_pass_null` 判定および `n_null_evaluable`・内訳開示）** として全 16 系統の `EVOLVED_OFF_IN_LIVE` 走行中に同一の 2 軸空間交換プローブを同時計測する。
- **`REEVAL_ZERO_C6` の基準計測**: 系統 `k` の環境側非対称視野供給確認のため、`REEVAL_ZERO_C6` 走行中に全選択個体合算の `|T_asym_x(ZERO, k)| = Σ_{j=1}^{expected_len(k)} |T_asym_x(ZERO, k, j)|` および `|T_asym_y(ZERO, k)| = Σ_{j=1}^{expected_len(k)} |T_asym_y(ZERO, k, j)|` を同時計測する。
- **`REEVAL_YOKED_MOVE` 必須開示・系統合算 `r_move ∈ [0.8, 1.25]` 感度集計**: `S95-3a` 仕様書 r1 §3.3 と完全同一（`steps == 0 ∨ moves_live == 0` は `NA [zero_rate_or_steps]` 除外・件数明記）。

---

## §4 系統評価量・統計検定・2 軸独立空間交換プローブ `E2c'`・両プローブ NC・全 11 関門・7 区分総合ゲート

1. **系統評価量 `S_cond(k)` と対比較 3 要件（8 対比較 `E2a, E2b, E2d, E3a, E3b, E4a, E4b, E4c`）**: `S95-3a` 仕様書 r1 §4.1 と完全同一（`count(d_k > 0) >= 12` ∧ `median(d) > 0` ∧ 厳密片側 Wilcoxon `p < 0.05`）。
2. **2 軸独立空間交換プローブ `E2c'`（`REEVAL_LIVE` および帰無対照 `EVOLVED_OFF_IN_LIVE` 走行中、厳密 `Rational{BigInt}`）**:
   - 各存命歩頭 `t` の実入力 `inp = (s_E, s_W, s_S, s_N, s_intero)` と実指令 `y = (vx, vy) = ctl_to_vel(eval_lin30(W, inp))` に対し：
     - **X 軸（`s_E != s_W` → `T_asym_x`）**: `inp_x = (s_W, s_E, s_S, s_N, s_intero)`, `y_x = (vx_x, vy_x) = ctl_to_vel(eval_lin30(W, inp_x))`, `flip_x = Int(y_x != y)`, `align_x = (s_E - s_W) * (vx - vx_x)`, `dir_x = sign(align_x)`。活動分母 **`T_act_x = { t ∈ T_asym_x | y != (0,0) ∨ y_x != (0,0) }`**。
     - **Y 軸（`s_S != s_N` → `T_asym_y`）**: `inp_y = (s_E, s_W, s_N, s_S, s_intero)`, `y_y = (vx_y, vy_y) = ctl_to_vel(eval_lin30(W, inp_y))`, `flip_y = Int(y_y != y)`, `align_y = (s_S - s_N) * (vy - vy_y)`, `dir_y = sign(align_y)`。活動分母 **`T_act_y = { t ∈ T_asym_y | y != (0,0) ∨ y_y != (0,0) }`**。
   - 各軸 `a ∈ {x, y}` の系統合算量：`A_{a, k} = |T_asym_a(cond, k)| = Σ_{j=1}^{expected_len(k)} |T_asym_a(cond, k, j)|`、`N_{a, k} = Σ_{j=1}^{expected_len(k)} |T_act_a(cond, k, j)|`、`I_contrib_a = { j | n_{a, j} >= 1 }`、`n_contrib_a = |I_contrib_a|`。
   - 厳密有理数集計（`N_{a, k} > 0` 時）：`flip_pooled_a = (Σ nflip_{a, j}) // N_{a, k}`、`delta_pooled_a = (Σ dsum_{a, j}) // N_{a, k}`、`flip_ind_a = (Σ_{j ∈ I_contrib_a} (nflip_{a, j} // n_{a, j})) // n_contrib_a`、`delta_ind_a = (Σ_{j ∈ I_contrib_a} (dsum_{a, j} // n_{a, j})) // n_contrib_a`（`N_{a, k} == 0` は `NA [zero_active_steps]`）。
   - **軸 `a` の通過条件と厳密排他先勝ち理由分類（存続系統 `expected_len >= 1`）**:
     - 軸 `a` の理由 `reason_a` は以下の厳密先勝ち順で一意確定する：
       1. `A_{a, k} < 100` → **`:sym_policy`**
       2. そうでなく `N_{a, k} < 100` → **`:inactive_policy`**
       3. そうでなく `n_contrib_a < 12` → **`:low_contrib`**
       4. そうでなく `!(flip_pooled_a >= 1//4 ∧ delta_pooled_a >= 1//5 ∧ flip_ind_a >= 1//4 ∧ delta_ind_a >= 1//5)` → **`:threshold_fail`**
       5. すべて満たす → **`:pass`**
     - 系統 `k` の両軸理由 `(reason_x, reason_y)` を必ず両方記録する。
   - **系統 `k` の `E2c'` 通過条件**: `expected_len(k) >= 1` かつ **`reason_x == :pass ∧ reason_y == :pass`**（両軸同時成立）。
   - **上位排他分類と方策非依存 `INVALID` 分離（`REEVAL_LIVE` 側のみで `n_env_shortfall` を計上）**:
     1. **`:extinct`**（`expected_len(k) == 0` → `INVALID` にせず個別 FAIL）
     2. **`:env_probe_shortfall`**（「固定基準 `REEVAL_ZERO_C6` でも同軸不足」：`expected_len(k) >= 1` かつ **`(A_{x, k}(LIVE) < 100 ∧ A_{x, k}(ZERO) < 100) ∨ (A_{y, k}(LIVE) < 100 ∧ A_{y, k}(ZERO) < 100)`**）
     3. **`valid_env`**（左記以外の存続系統；通過時は `:pass`、不通過時は `(reason_x, reason_y)` と先勝ち優先順 `:sym_policy > :inactive_policy > :low_contrib > :threshold_fail` による代表理由を開示した上で正当な **`E2c'` 個別 FAIL**）
     - **`n_env_shortfall >= 5`**（全 16 系統中 5 系統以上）のとき最優先で **`INVALID [INSUFFICIENT_PROBE_STEPS]`**（判定不能停止）。
   - **非視覚進化帰無対照による識別力関門（`EVOLVED_OFF_IN_LIVE`）**:
     - `EVOLVED_OFF_IN_LIVE`（16 系統）へ全く同一の系統通過条件（`expected_len >= 1 ∧ reason_x == :pass ∧ reason_y == :pass`）を適用し通過系統数 `n_pass_null` を計測する（`n_env_shortfall` には含めない）。
     - **`n_pass_null >= 5`**（全 16 系統中 5 系統以上）のとき最優先で **`INVALID [PROBE_NULL_FALSE_POSITIVE]`**（判定不能停止・プローブ棄却）。
     - 結果票へ `n_pass_null` とともに **`n_null_evaluable`**（`expected_len >= 1 ∧ reason_x ∈ {:pass, :threshold_fail} ∧ reason_y ∈ {:pass, :threshold_fail}` を満たす評価可能系統数）および全 16 系統の `:extinct` / `(reason_x, reason_y)` / `A_{x/y}` / `N_{x/y}` 内訳を必須開示する。
   - **`E2c'` ゲート成立条件**: 非 `INVALID`（`n_env_shortfall <= 4 ∧ n_pass_null <= 4`）かつ **`n_pass_live >= 12`**（全 16 系統中 12 系統以上）。
   - **必須併記記述診断（ゲート外）**: 旧 `S95-3a` `E2c`（`T_unique` 1-bit flip）の全 16 系統通過数＆系統別値、全非対称歩 `T_asym_x/y` 分母の `flip/delta`、4 方向 `(E, W, S, N)` 別応答、`s_intero = 0/1` 別集計。
3. **実行時プローブ NC 2 種（`E0` の一部・全存命歩検査）**:
   - **`NC_PROBE_LIVE_EQ_BASE`**: `n_extinct < 16` なら `REEVAL_LIVE` の **全存命歩**（対称・非対称すべて、`N_steps_live > 0`）で `y == vel_cmd`（`diff == 0`）を検証（非対称歩数 `A_{x/y}` は別集計）。全 16 系統 `:extinct`（`n_extinct == 16`）時のみ `all_16_extinct`（かつ `N_steps_live == 0`）を開示の上、Gen 0 `P22_LIVE_MUT` 全存命歩で `n_gen0_steps > 0 ∧ diff == 0` を検証。
   - **`NC_PROBE_CONST_W_ZERO`**: 常に Gen 0 `P22_LIVE_NOMUT` 実軌跡の全存命歩・全 `T_asym_x/y` 歩で `n_const_steps > 0 ∧ n_const_x > 0 ∧ n_const_y > 0 ∧ flip_x == flip_y == 0 ∧ align_x == align_y == 0 ∧ |T_act_x| == |T_act_y| == 0`（`dir_x != 0` / `dir_y != 0` 歩頭数もともに `0`）。
4. **全 11 関門（前提 2 ＋ 評価 9）・7 区分総合ゲート・主 12 ラベル＋副 2 ラベル**:
   - 前提 2：`E0`, `E1`。評価 9：`E2a, E2b, E2c_prime (E2c'), E2d, E3a, E3b, E4a, E4b, E4c`（同一 `W = 0` 重複を除く関門数としては 8 種）。
   - **7 区分総合ゲート厳密優先順**:
     1. **`INVALID`**（判定不能停止：`E0` 失敗［プローブ NC 2 種含む］、または `n_env_shortfall >= 5` [`INSUFFICIENT_PROBE_STEPS`]、または `n_pass_null >= 5` [`PROBE_NULL_FALSE_POSITIVE`]；常に最優先）
     2. **`HOLD_GEN0_COLLAPSE`**（有効試験：`E1` 失敗）
     3. **`PHASE2_SPATIAL_PASS`**（有効試験：9 評価関門全成立）
     4. **`STAGE_PARTIAL_HOLD [NOCTL_OR_ZERO_NOT_BEATEN]`**（有効試験：`E2a..E2d ∧ E3a..E3b` 全成立、`E4a/b/c` 未達）
     5. **`STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`**（有効試験：`E2a..E2d` 全成立、`E3a/b` 未達）
     6. **`STAGE_PARTIAL_HOLD [MOVE_ONLY_UNPROVEN]`**（有効試験：`E2a ∧ E2b ∧ E2c'` 全成立、`E2d` 未達）
     7. **`HOLD_NO_SPATIAL_GAIN`**（有効試験：`E2a, E2b, E2c'` のいずれか未達）
   - 結果票では **`outcome_category = INCONCLUSIVE_INVALID` vs `VALID_TEST_PASS` vs `VALID_TEST_UNSUPPORTED`** を明示出力し、判定不能と有効試験での機構不支持を区別する。
   - **主 12 ラベル**: `E0, E1, E2a, E2b, E2c_prime, E2d, E3a, E3b, E4a, E4b, E4c, verdict`。
   - **副 2 ラベル**: `n_joint_causal_min = 12`（同一系統で `E2a ∧ E2b ∧ E2c' ∧ E2d` 同時成立 `>= 12`；`n_joint_all` も併記）、`mean_diag_w_g63_gt_zero = true`（`K_alive = ∅` 時は `NA` & `MISS`）。

---

## §5 全 22 NC・`smoke`・環境指紋 11 キー・排他ロック・代表 `957001` 逆順決定性

### 5.1 負対照 22 本（`neg_controls.jl`, 合成種子 `959987`, `-t 8` 必須, 厳密 23 非空行）
- `experiments/s95_3b_spatial_p22_probe/out/neg_controls.out` の機械検証書式は `S95-3a` と同一（**ファイル全体の非空行は厳密に 23 行**：1〜22 行目が `^NC-(S(1[0-8]|[1-9])|P22-[1-4])\tPASS\t(.+)$` 各 ID ちょうど 1 回、23 行目が `^ALL_22_NC_PASS$`）。
- `NC-S1..NC-S10, NC-S12..NC-S17, NC-P22-1..NC-P22-3` は `S95-3a` 仕様書 r1 §5.1 を `S95-3b`（`s95_3b_core.jl`, 合成 `959987`, `-t 8` マルチスレッド 8 並行バリア同期競合 `distinct_threadids >= 2 ∧ winners == 1`, タグ `"S95-3b:*"`）へ厳密適用する。
- **更新・強化する 3 本の NC**:
  - **`NC-S11`**: ①全 **21 凍結ファイル（55 件）**・`[unchanged_refs]`（**24 件**）・`[seeds].refused_ranges`（全過去拒否区間 1 対 1 照合）改ざん拒否、②`out/smoke.fingerprint` 全 11 キーの環境単独改ざん・`smoke.out` 本文単独改ざん個別拒否、③`check_nc_record` 全 22 通り欠落・重複・FAIL・余剰非空行・書式違反・`NC-P22-5` 拒否。
  - **`NC-S18`**: ①`:extinct` 先分離・同軸一致 `:env_probe_shortfall` の `4 vs 5` 件境界（`5` で `INVALID`）・**交差不足 5 系統（LIVE `(99, 100)`・ZERO `(100, 99)`）で `:env_probe_shortfall == 0` となる反例検証**・軸別排他先勝ち理由分類（`:sym_policy > :inactive_policy > :low_contrib > :threshold_fail > :pass`、LIVE X `99` / ZERO X `100` が `:sym_policy` 一意になること）、②帰無対照 `n_pass_null` 境界 **`4 vs 5`** 件（`5` で `INVALID [PROBE_NULL_FALSE_POSITIVE]`）・本群 `n_pass_live` 境界 **`11 vs 12`** 件、③各軸 `N_act = 99 vs 100`, `n_contrib = 11 vs 12`, `4*nflip == n / n-1`, `5*dsum == n / n-1`, 両向き割れ（pooled のみ / ind-mean のみ）、④全存命歩 `NC_PROBE_LIVE_EQ_BASE` と `NC_PROBE_CONST_W_ZERO` の総合判定：(a) 全 16 系統 `:extinct`（Gen 0 代替 NC 含む `E0` 成立・`E1` 成立・`n_pass_null <= 4` 前提）→ `E0 PASS`・`HOLD_NO_SPATIAL_GAIN`、(b) 非絶滅かつ全歩対称（`N_steps_live > 0, A_x = A_y = 0`、**`REEVAL_ZERO_C6` 両軸各 `>= 100` 固定**）→ `NC_PROBE_LIVE_EQ_BASE PASS`・`:env_probe_shortfall == 0`・方策由来 FAIL（`:sym_policy`）へ到達、(c) `diff >= 1` または空標本 → `INVALID`。
  - **`NC-P22-4`（単個体全 32 入力合成専用通過式 `synth_32_pass(W)` 共通適用）**:
    - **`synth_32_pass(W)` 定義**: 全 32 入力（16 視野 × `s_intero ∈ {0, 1}`、各 1 回・等重み）に対し、各軸 `a ∈ {x, y}` の 16 非対称入力上の `T_act_a`（サイズ `n_a ∈ 0..16`）について **`n_x >= 1 ∧ n_y >= 1 ∧ flip_x >= 1//4 ∧ delta_x >= 1//5 ∧ flip_y >= 1//4 ∧ delta_y >= 1//5`**（厳密 `Rational{BigInt}`；個体群用下限 `N_act >= 100`, `n_contrib >= 12` は単個体 32 入力評価には適用しない）。
    - ①**全 32 入力手計算表照合**（`probe_step_p22_axes` の全 32 入力期待値完全一致）。
    - ②**偽陽性 8 パターン全棄却（すべて `synth_32_pass == false`）**：`W_ZERO`（加えて個体群文脈で `:inactive_policy` 非 `INVALID`）、定数移動、ON 個数依存、内受容のみ依存、90° 直交回転、反追従、片軸のみ追従 `y = (s_E - s_W, 0)` / 単方向追従、拒否権つき定数移動。
    - ③**ランダム重み 100 体（タグ `"S95-3b:nc_rand"`, `U257_LIMIT = 4294967295`, `u < U257_LIMIT`, `W ∈ {-128..+128}^30`）の `synth_32_pass` 通過数 `<= 25 / 100`**（注記：`eval_lin30` は非ゼロ重みの正スケーリングに対し符号不変であり、`{-128..+128}` は `S95-3a` `g=63` 実測平均 `|W| ≈ 24` を十分覆う。上限超過時は `NC-P22-4 FAIL` として本番前に `E2c'` を差し戻す）。
    - ④**正当 4 パターン全通過（すべて `synth_32_pass == true`）**：対角追従（`W_REF_TRACK_P22`）、斜め 2 ビット協調、視覚ゲート `ctl_5` ブレーキ、空腹ゲート（`s_intero == 1` のみ追従・`s_intero == 0` 静止）＋ `ctl_5` 無視実装の拒否。

### 5.2 `smoke`（`GS-0..GS-5`）・`out/smoke.fingerprint` 全 11 キー・排他ロック・代表 `957001` 逆順決定性
- `smoke`（`-t 12 --mode smoke`, 合成種子 `959987`, `G = 4`, `g_reeval = 4`）：`GS-0`（全 21 凍結 55/55・24 不変参照・4 継ぎ目契約・`neg_controls.out` 厳密 23 非空行＋`script_sha256`）〜`GS-5`（`S95-3a` と同一厳密基準、さらに `GS-2` で `S953bCore.build_vision_donor_p22_3b` / `build_self_move_donor_p22_3b` とのビット一致および `EVOLVED_OFF_IN_LIVE` の `E2c'`・`REEVAL_ZERO_C6` の `T_asym` 計測値一致も照合）。
- **`out/smoke.fingerprint` 保存 11 キー**: `julia_version`, `arch`, `os`, `s95_3b_run_sha256`, `s95_3b_core_sha256`, `s95_3a_core_sha256`, `neg_controls_sha256`, `neg_controls_out_sha256`, `freeze_s95_3b_sha256`, `freeze_s95_3a_sha256`, `smoke_out_sha256`（本番入口で全 11 キー独立再計算照合）。
- **排他ロック**: `out/s95_3b.run.lock`（`O_CREAT | O_EXCL`、自動削除禁止）、既存ロックまたは既存 `out/s95_3b.out` 時は即停止。
- **代表 1 系統 `957001` 単スレッド逆順決定性監査**: 本走最大 `103,568` 実行枠・代表逆順最大 `6,473` 実行枠（総計最大 `110,041` 実行枠、ドナー再開別建て世界 `1 + restarts`）。4 軸訪問順厳密反転確認＋全キー集合・件数・ドナー世界件数・`final_digest`・`spores_paid`・`track`・移動統計 8 項目・`bank_g` 内容ダイジェスト・2 軸プローブ `(n_x, nflip_x, dsum_x, n_y, nflip_y, dsum_y, asym_x, asym_y)`（`REEVAL_LIVE`, `EVOLVED_OFF_IN_LIVE`, `REEVAL_ZERO_C6`）・旧 `E2c` 診断値・全 10 条件 `S_cond` の 0 不一致照合。決定性実測範囲はこの 1 系統 `957001` に限定する。
