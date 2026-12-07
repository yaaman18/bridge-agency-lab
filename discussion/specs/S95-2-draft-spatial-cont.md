# S95-2 仕様書（r1・S-R Round 1 全指摘統合版）: Phase 2b 最小 2D 空間種 `AUE-2D`（案 P2-1）における低次元連続重み表現 `CONT_LIN30`（案 2A）の de novo 空間行動進化

- **実験 ID**: `S95-2`（Phase 2b 第 3 実験・`main` 純粋進化ライン）
- **改訂履歴**:
  - **r0**（2026-12-06、`neon-lab` 初稿）
  - **r1**（2026-12-06、S-R Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261206-210820-medium.json` S1/S2/S4 `REVISE`, S3 `BLOCK`］・`codex-lab`［`.codex-turns/20261206-210819-medium.jsonl` P1〜P5 `REVISE`, `BLOCK 0`］の全指摘および S3 BLOCK を完全解消）：
    1. **S1 解消**: `expected_p2b_sha` 64 桁全文・4 継ぎ目契約の 4 本の名称・`GS-0` 全 16 凍結ファイル（既存 15 本＋`freeze-s95-2.txt`＝計 38 件）全照合・`seed_guard` 拒否過去種子区間の明示列挙・`D-S95-2-SPATIAL-CONTINUOUS.md`（sha `bb4157e8...`）の `[unchanged_refs]`（14 件目）固定および全 18 NC 仕様の本仕様書 §5.1 への自己完結記載を実施。
    2. **S2 解消**: `mutate_lin30` 引数 `(seed, g, slot, emit_seq)` を胞子放出親の `(seed, 親世代 g, 親 slot, 確定決済 1 始まり連番)` へ一義化、1 歩あたり胞子切出し上限最大 1 回/1 個を明記、`CIRCUIT_NOCTL == W_ZERO` 等価性確認を `NC-S1` へ割当、代表 1 系統 `952001` 逆順決定性で反転軸（4 腕順・各世代独立スロット順・8 再評価条件順・各条件独立スロット順・65 世代ドナー生成順）と保持軸（世代依存順・抽選論理スロット番号）および実訪問順ログの機械検証を明記。
    3. **S3（BLOCK 含む全解消）**: ①物理絶滅 `:extinct`（`expected_len == 0`）による `INVALID` 逃げ道を完全封鎖——非絶滅プローブ不足系統数 `n_nonextinct_shortfall = count(expected_len >= 1 ∧ |T_unique| < 200)` が `>= 5`（すなわち `n_valid + n_extinct < 12`）のときのみ `INVALID [INSUFFICIENT_PROBE_STEPS]` とし、`:extinct` は `E2c` 個別不通過（FAIL）として反証へ計上する；②`predictions.toml` のプローブ閾値を整数分子・分母（`1//4`, `1//5`）正本へ改訂し `NC-S18` に `5*dsum == n`（PASS）/`n-1`（FAIL）・`4*nflip == n`/`n-1` を明記；③`flip_step`, `delta_step`, `nflip_j`, `dsum_j`, `I_contrib`, `n_contrib_ind`, 合算／個体平均の `Rational{BigInt}` 厳密算式を全明記；④`W` 行列配置（行 `1..5`＝制御 5 出力、列 `1..6`＝4 視野＋`s_intero`＋定数 1）と `mean_diag_w_g63_gt_zero` の厳密集計式（`g = 63` 発芽個体上の系統内平均→非絶滅系統 `K_alive` 均等平均、`K_alive = ∅` は `NA [all_lineages_extinct]` かつ `MISS`）を確定；⑤費用比は厳密有理数 `sum_nomut // sum_noctl_c4`＋小数 4 桁併記（分母 0 は `undefined`）へ統一。
    4. **S4 解消**: `out/neg_controls.out` の機械検査書式（`^NC-S(1[0-8]|[1-9])\tPASS\t(.+)$` 厳密 18 行＋`ALL_18_NC_PASS`）固定、`NC-S18` に両向き割れ（合算 PASS・個体平均 FAIL／個体平均 PASS・合算 FAIL）必須化、`GS-5` 合格条件（`range_ok == true` ∧ 相関 `mean|r| < 0.50`）確定、`out/smoke.fingerprint` 全 10 キー列挙と本番入口再計算照合・`NC-S11` 個別改ざん拒否、途中失敗時ロック `out/s95_2.run.lock` 非自動削除・即停止規則を明記。
- **根拠設計書・承認・前段 dev 実証**:
  - 合流設計図: `discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md`（r2.1・3 者合意）
  - 設計書: `discussion/notes/D-S95-2-SPATIAL-CONTINUOUS.md`（r1.1・sha `bb4157e8b3f5f142085ebaacef9e6d8be276c73057d4248d82ea5a5f5d16ffad`）
  - 承認記録: `discussion/decisions-log.md` #98（承認票 `S95-2-1`〜`S95-2-5`、`discussion/user-decisions.md` 2026-12-06）
  - 前段 dev 実証: `experiments/freeze-s95-2-dev.txt`（4/4 `OK`）、`experiments/s95_2_spatial_cont/dev_log.md`（**`verdict = PROCEED_SPEC`**、`out/dev_check.out` sha `331ccbf0bb35d386264128a9a249efdf3fe424e6f0e17d15e0f95ee535b64384`）
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/`・現行系列 **全 15 既存凍結ファイル（36 件）**・`experiments/s92_common/`・`experiments/s95_0_spatial_2d/` 全ファイル・`experiments/s95_1_spatial_evo_opt/` 全ファイル・凍結済み `experiments/s95_2_spatial_cont/{s95_2_core.jl, species_aue_2d_p2b.toml, dev_predictions.toml, dev_check.jl}`・未使用主列種子（`1600–1617`, `2860–2899`）・既消費および温存済み過去種子は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §1 目的・問い・射程（非誇張規律）

1. **前段事実の継承**:
   - `S95-0`・`S95-1`（0/1 離散グラフ＋`CIRCUIT_NOCTL` 4 辺出発）では 2 連続 `HOLD_NO_SPATIAL_GAIN`（`S95-1` では全期間で `b_const -> ctl_d` が `3.74..3.79 / 4.00`［94%］に張り付き `n_joint_causal = 0/16`）。
   - `S95-2` dev（`freeze-s95-2-dev.txt`, `verdict = PROCEED_SPEC`）で、固定小数点連続線形表現 **`CONT_LIN30`**（`Int16` `q8`, 30 パラメータ, 固定課金 `N_COST_CONT = 6`）が +50% 課金ハンデ下でも `W_ZERO_C6` 非空 `4/4` および `W_REF_TRACK_C6` vs `NOCTL_C4` の厳密整数ヘッドルーム（`3070 < 3584` ∧ `5020 < 12509`）と `GS-INPLACE` 全一致を満たすことを確認済み。
2. **本試験 `S95-2` が問うこと（案 2A：純連続重み進化 4 腕単独、外付け強化報酬ゼロ）**:
   - 凍結済み物理環境・`core/matter.jl`・`s95_0_core.jl`・`port_mapping_contract.toml`・`s95_2_core.jl`・`species_aue_2d_p2b.toml` を 1 バイトも変更せず固定し、外付け適応度・外付け強化報酬・生涯可塑性ゼロの純粋進化のもとで、`CONT_LIN30`（`W_0 = 0`, 固定課金 `N_COST_CONT = 6`, `p_mut = 0.50`, 1 出力行 6 成分一様選択＋厳密拒否サンプリング Irwin-Hall 4 変数和摂動, `G = 64, N_POP = 24, N_REEVAL = 24`）が、16 新規評価系統（`952001..952016`）において **受動成長・純制御対照をすべて上回る de novo 2D 空間追従進化（全 8 関門 `E2a..E2c ∧ E3a..E3b ∧ E4a..E4c`）を通過するか**。
3. **本試験が問わないこと（射程限定）**:
   - 主 3 因果関門（`E2a..E2c`）のいずれか 1 つでも欠けた場合は **`HOLD_NO_SPATIAL_GAIN`** とし Phase 3（TRM 接続）へ進まない。陰性結果が反証できる射程は **「指定の表現（`CONT_LIN30`）・変異則（1 出力行 6 成分 Irwin-Hall 摂動、`p_mut = 0.50`）・世代数（`G = 64`）での de novo 獲得まで」** に厳密限定する。
   - `PHASE2_SPATIAL_PASS` 成立時でも同一系統同時成立数 `n_joint_causal < 12/16` の場合は集団レベル個別成立へ結論を厳密限定する。`phenomenal_claim = :not_certified` 固定。

---

## §2 不変参照・4 継ぎ目起動時照合・全 16 凍結照合・新規消費種子

1. **不変参照 `[unchanged_refs]`（14 ファイル、全 64 桁 SHA-256 を `GS-0` および本番冒頭で実測照合）**:
   - `core/matter.jl` = `00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca`
   - `core/jsmath.jl` = `65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1`
   - `rust/onelife-trm/src/spec.rs` = `cca8c1d3e291cee2994e9253dc7d02a348663fa4a94374360e36df7979df374e`
   - `rust/onelife-trm/src/bed.rs` = `679c4a2b1ca800bab4b561dcdf608c5ebfe90823489fdfb62eeba2f8ba72235e`
   - `experiments/s92_common/spore_bed_common.jl` = `9094d2b895db287a11680d8f39733520b3731df9fd1a72a4d588ab33bd118c8c`
   - `experiments/s92_common/nc_common.jl` = `ca5814951c88358b5a5e6a34cd7fc17a1ab3aca804011cd8252e657ba6be2098`
   - `experiments/s95_0_spatial_2d/s95_0_core.jl` = `a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db`
   - `experiments/s95_0_spatial_2d/port_mapping_contract.toml` = `c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee`
   - `experiments/s95_0_spatial_2d/species_aue_2d.toml` = `1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a`
   - `experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml` = `2260cd702f6093c1578e26bbee6adc79b0e1bbd005bdbe1c79eba00e0ef3696b`
   - `experiments/s95_2_spatial_cont/s95_2_core.jl` = `82f13606a0476c81b11a9994c8ec53f817ba6701f8e067fcaf94920a04beb8e9`
   - `experiments/s95_2_spatial_cont/dev_predictions.toml` = `324051729a227ee40b63c54e0754df4f91d2564fe2ca7e5289e5720ed45384a1`
   - `experiments/s95_2_spatial_cont/dev_check.jl` = `3e980d231d9babb613297323b8564203fe729832ae2646e94ec8900f9899e58e`
   - `discussion/notes/D-S95-2-SPATIAL-CONTINUOUS.md` = `bb4157e8b3f5f142085ebaacef9e6d8be276c73057d4248d82ea5a5f5d16ffad`
2. **4 継ぎ目契約（起動時照合の 4 本）**:
   - **(1) `species_spec`**: `experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml`（`S952Core.verify_contracts!(; expected_p2b_sha = "2260cd702f6093c1578e26bbee6adc79b0e1bbd005bdbe1c79eba00e0ef3696b")` にて全文 SHA-256・`species_id == "AUE-2D-Spatial-P21-ContLin30"`・`derived_from_sha256` と既存 `species_aue_2d.toml` の一致・`s95_0_core.jl` の一致を照合）。
   - **(2) `Port`**: `experiments/s95_0_spatial_2d/port_mapping_contract.toml`（`mapping_spec_hash` 一致・入出力 5/7 名順序一致・歩頭 `binary_0_1` 値域検証）。
   - **(3) `Ledger`**: 毎歩保存則 `< 1e-9`・2400-bit MPFR 決済・外部資本台帳 2 層検証・終了 3 区分（完走・物理絶滅・例外 `INVALID`）。
   - **(4) `step(state, in, budget)`**: `S952Core.eval_lin30`（30 積和 `<= 10000 ops/step`）→ `SC.step!` → `SC.kc_upkeep!(w, n_cost)`。
3. **`GS-0` 全 16 凍結ファイル完全照合（38 件）**:
   - `GS-0` および本番冒頭で、現行系列 **全 15 既存凍結ファイル（36 件）**（`freeze-s90.txt`, `freeze-s91a.txt`, `freeze-s91b.txt`, `freeze-s92-0.txt`..`freeze-s92-6.txt`, `freeze-s92-common.txt`, `freeze-s95-0-dev.txt`, `freeze-s95-0.txt`, `freeze-s95-1.txt`, `freeze-s95-2-dev.txt`）に加え、新設 **`experiments/freeze-s95-2.txt`**（厳密 2 行：`predictions.toml`・本仕様書）の **全 16 本・38 件** すべてを SHA-256 実測照合する（1 行でも不一致・欠損があれば即停止）。
4. **新規消費種子と `seed_guard`（ホワイトリスト＋過去禁止区間明示列挙）**:
   - **本番評価種子（16 系統、1 回限り消費）**: `952001..952016`（代表逆順対象：`952001`）
   - **`smoke`・負対照専用合成種子**: `959997`
   - **明示拒否区間（コード内 `seed_guard` で明示禁止＋ホワイトリスト外も全拒否）**:
     - 未使用主列：`1600..1617`, `2860..2899`
     - `S92-0..6`：`920001..920024`, `921001..921024`, `921101..921148`, `922001..922024`, `923001..923024`, `924001..924024`, `925001..925024`, `926001..926024`, `929101..929608`
     - `S95-0`：`950001..950024`, `959001..959008`, `959999`
     - `S95-1`：`951001..951024`, `959101..959108`, `959998`
     - `S95-2` 非本番区画：消費済み dev `959201..959204`、評価余白 `952017..952024`、予備テスト `959205..959208`、合成予備 `959996`
   - 独自ハッシュタグ 5 種統一：`"S95-2:mut_gate"`, `"S95-2:mut_row"`, `"S95-2:mut_val"`, `"S95-2:pick"`, `"S95-2:reeval_pick"`。

---

## §3 物理環境・`CONT_LIN30`・1 出力行摂動・多世代胞子決済・8 条件再評価

1. **`CONT_LIN30` 行列配置・推論・固定課金・2400-bit 決済**:
   - 凍結済み `experiments/s95_2_spatial_cont/s95_2_core.jl`（`82f13606...`）を無変更 `include` する。
   - **行列配置**: `W::NTuple{30, Int16}` は行優先 `idx(o, j) = (o - 1) * 6 + j`。行 `o = 1..5` は出力 `(ctl_E, ctl_W, ctl_S, ctl_N, ctl_retract)`、列 `j = 1..6` は入力 `(s_E, s_W, s_S, s_N, s_intero, 1 [定数バイアス])`。対角視野重みは `W[1,1], W[2,2], W[3,3], W[4,4]`。
   - 毎歩の胞子切出し上限は **凍結済み `s95_0_core.jl`（解釈 i4）に従い 1 歩につき最大 1 回試行・最大 1 個まで** とする。
   - `CONT_LIN30` 全腕の課金は固定 **`N_COST_CONT = 6`**（`REEVAL_NOCTL_C4` のみ **`N_COST_NOCTL = 4`**）。毎歩 `SC.step!` → `SC.kc_upkeep!(w, n_cost)` の後、生存セルがあれば凍結済み `SC.try_spore!(buf, w, n_cost, s)`（内部で `SC.select_spore!`, `SC.port_exact(r, m)` over `creq_set(n_cost)`, 2400-bit MPFR `SC.verify_settlement(..., n_cost)` を全実行）で物理決済する。`port_exact` 不成立による先送り時は `port_deferred_count` を加算し `emit_seq` は進めない。
   - **決済確定時の子重み決定**: 確定した 1 始まり連番 `emit_seq` に対し、胞子放出親の `(seed, 親の世代 g ∈ 0..G-1, 親のスロット slot ∈ 1..N_POP, emit_seq)` を用いて：
     - `is_mut == false`: `(W_parent, false, 0)`。
     - `is_mut == true`: 凍結済み `S952Core.mutate_lin30(W_parent, seed, g, slot, emit_seq; force=false, tag_prefix="S95-2")` を呼び出す（`p_mut = 0.50` 上位 1 ビット判定、1 出力行 `o ∈ 1..5`［`U5_LIMIT = 4294967295`］の 6 成分のみ Irwin-Hall 4 変数和［`U33_LIMIT = 4294967292`］、各抽選独立 `attempt = 0,1,...`）。
   - **保存則と外部資本台帳 2 層防御**: 全独立世界の毎歩最大絶対誤差 `< 1e-9`、Gen 0 資本 `|total - bf(RESERVOIR)| < 4 * eps(RESERVOIR)`、全独立世界の記録台帳総量（Gen 0 は参照 `ref_fresh` 厳密総量、発芽世界は `bf(RESERVOIR) + exsum(cell_B)`）と実際の発芽後世界 2400-bit 厳密総量の完全一致。
2. **4 腕構成・Gen 0 同一性（`GS-3`）・`SporeRegistry`（本番 `G = 64`, `smoke` `G = 4`, `N_POP = 24`）**:
   - 4 腕：`CONT_LIVE_MUT`, `CONT_OFF_MUT`, `CONT_YOKED_MUT`, `CONT_LIVE_NOMUT`（全腕 `W_0 = 0, n_cost = 6`, 自己 `s_intero` 維持）。ドナーは各 `(seed, g)`（`g = 0..G`）で凍結済み `SC.make_donor(env)` により生成し、`SC.yoked_shift(seed, g, slot)` を適用。
   - `GS-3`: `g = 0` は全 4 腕が `W = 0, n_cost = 6` の同一物理軌跡を辿り、変異 3 腕の `bank_0` 内容（所有者腕メタデータ除く全フィールド）は 100% 完全一致する。
   - `SporeRegistry`: 各胞子に一意 ID `(emitted_gen, parent_slot, emit_seq)` と所有者 `(owner_seed, owner_arm)` を付与。`g >= 1` 発芽時に `bank_{g-1}`（ID 昇順）から `SC.derive_u32("S95-2:pick", seed, g, slot)` で最大 24 胞子を非復元抽選・1 回消費・退役世代墓石管理。
3. **独立再評価 8 条件（`g_reeval = G`, `bank_{G-1}`, `NOMUT`, 最大 `N_REEVAL = 24` 個体、128 ラン）**:
   - 同一 `seed` の全 8 条件は同一共有環境 `SC.make_env(seed, g_reeval)`・同一ドナー列 `V_donor(seed, g_reeval)`・同一スロット別 `SC.yoked_shift(seed, g_reeval, slot)` を共有する。
   - 各元腕 `(seed, arm_src)` の `bank_{G-1}` から `SC.derive_u32("S95-2:reeval_pick", seed, arm_src, g_reeval, slot)` で 1 回だけ最大 24 胞子を非復元抽選・`SporeRegistry` 消費検証し、`expected_snap(seed, arm_src)`（期待長 `expected_len = min(N_REEVAL, length(bank_{G-1}))`）を確定。`run_reeval` 入口で全 8 条件とも `length(snap) == expected_len` と全要素順序一致（`seed, arm_src, G-1, slot == k, same_spore`）を厳密検証する。
   - 8 条件割当：`snap(seed, "CONT_LIVE_MUT")` へ 5 条件（`REEVAL_LIVE [c=6, probe]`, `REEVAL_OFF [c=6]`, `REEVAL_YOKED_2D [c=6]`, `REEVAL_ZERO_C6 [W=0, c=6]`, `REEVAL_NOCTL_C4 [CIRCUIT_NOCTL, c=4]`）、他進化腕 3 条件（`EVOLVED_OFF [c=6]`, `EVOLVED_YOKED [c=6]`, `EVOLVED_NOMUT [c=6]`）。

---

## §4 統計検定・`E2c` 厳密算式・絶滅分離規則・8 関門・副予測

1. **対比較 3 要件（IUT 構成）**:
   - 物理絶滅=`0`、例外/欠測=`INVALID`。16 系統対差 `d_k = score_A(k) - score_B(k)`（`score` は `g_reeval` の総 `spores_paid`）で ①`count(d_k > 0) >= 12`（同値非勝）、②`median(d) > 0`、③厳密片側 Wilcoxon（非ゼロ対 `n_nz` 平均順位・`2^{n_nz}` 全符号列挙、`n_nz == 0` は `p = 1.0`）`p < 0.05` の 3 要件同時成立。
2. **1 ビット視野反転介入プローブ（`E2c`、`REEVAL_LIVE` 走行中、厳密 `Rational{BigInt}` 算式）**:
   - 歩頭集合 `T_unique(k, j)`: 系統 `k` の再評価個体 `j ∈ 1..expected_len` について、存命かつ 4 方向視野 `(s_E, s_W, s_S, s_N)` のちょうど 1 方向 `d* ∈ {1..4}` のみが `1` である歩頭の集合。`n_j = |T_unique(k, j)|`、`N_k = |T_unique(k)| = Σ_j n_j`。
   - 単歩反事実評価: 実歩頭入力 `inp` の `s_intero` および他の 3 視野ビットを固定したまま `s_{d*}: 1 -> 0` とした `inp_flip` を作り、5 制御出力ベクトル `y_orig = eval_lin30(W, inp)` と `y_flip = eval_lin30(W, inp_flip)` を比較する（状態は進めない；重み飽和等で出力不変の歩も分母から除外しない）。
   - 1 歩ごとの量:
     - `flip_step(t) = Int(y_flip != y_orig) ∈ {0, 1}`（5 制御ビットのいずれかが変化したか）
     - `delta_step(t) = y_orig[d*] - y_flip[d*] ∈ {-1, 0, +1}`（反転した当方向 `d*` の分裂制御の正方向低下量）
   - 個体別・系統別集計（厳密有理数 `Rational{BigInt}`；Float64 は表示専用）:
     - `nflip_j = Σ_{t ∈ T_unique(k, j)} flip_step(t)`、`dsum_j = Σ_{t ∈ T_unique(k, j)} delta_step(t)`
     - 寄与個体集合 `I_contrib(k) = {j ∈ 1..expected_len | n_j >= 1}`、寄与個体数 **`n_contrib_ind(k) = |I_contrib(k)|`**
     - `N_k > 0` のとき：合算有理数 `flip_pooled_q(k) = (Σ_j nflip_j) // N_k`、`delta_pooled_q(k) = (Σ_j dsum_j) // N_k`；個体単位単純平均有理数 `flip_ind_mean_q(k) = (Σ_{j ∈ I_contrib(k)} (nflip_j // n_j)) // n_contrib_ind(k)`、`delta_ind_mean_q(k) = (Σ_{j ∈ I_contrib(k)} (dsum_j // n_j)) // n_contrib_ind(k)`。
     - `N_k == 0` のとき：`0.0` 代用せず **`NA [zero_unique_steps]`** と記録し、当該系統は `E2c` 個別不通過。
   - **絶滅 `:extinct` と `INVALID [INSUFFICIENT_PROBE_STEPS]` の厳密分離（陰性逃避封鎖）**:
     - 各系統 `k = 1..16` を排他的に 3 分類する：
       1. `valid`: `N_k >= 200`（`n_valid`）
       2. `:extinct`: `expected_len == 0`（`bank_{G-1}` 空による正当な物理絶滅；`n_extinct`）→ **正当な物理結果であり `INVALID` の原因に含めず、`E2c` 個別不通過（FAIL）として計上する**。
       3. `nonextinct_shortfall`: `expected_len >= 1 ∧ N_k < 200`（内訳 `:survival_steps`［全個体合計生存歩頭 `< 200`］または `:vision_nonunique`；`n_nonextinct_shortfall`）。
     - **`INVALID [INSUFFICIENT_PROBE_STEPS]` 発動条件**: **`n_nonextinct_shortfall >= 5`**（等価に `n_valid + n_extinct < 12`）のときのみ最優先で `INVALID [INSUFFICIENT_PROBE_STEPS]` を返す（内訳を必須開示）。
     - `n_nonextinct_shortfall <= 4` のとき、系統 `k` は ①`N_k >= 200 ∧ n_contrib_ind(k) >= 12`、②`flip_pooled_q(k) >= 1//4 ∧ delta_pooled_q(k) >= 1//5`、③`flip_ind_mean_q(k) >= 1//4 ∧ delta_ind_mean_q(k) >= 1//5` の 3 要件全成立で系統通過とし、全 16 系統中 **`>= 12/16` 系統通過** で `E2c` 成立とする。
   - **必須併記診断**: `s_intero == 0` / `s_intero == 1` 別の適格歩数・反転数・`delta_dir`、方向別適格歩数 `(n_E, n_W, n_S, n_N)`、`n_contrib_ind(k)`。
3. **8 関門・総合ゲート・費用分解・副予測 2 件**:
   - `E0`（整合・保存則・決済・台帳・契約・18 NC・全 16 凍結・代表決定性）、`E1`（`CONT_LIVE_MUT` Gen 0 空バンク `< 4/16`）、主 3 因果 `E2a..E2c`、進化腕間 `E3a..E3b`、受動成長・純制御突破 `E4a (REEVAL_LIVE > REEVAL_NOCTL_C4)`, `E4b (REEVAL_LIVE > EVOLVED_NOMUT)`, `E4c (REEVAL_LIVE > REEVAL_ZERO_C6)`。
   - **総合ゲート 6 区分（厳密優先順）**: `INVALID`（`E0` 失敗または `n_nonextinct_shortfall >= 5`；`HOLD_GEN0_COLLAPSE` と重複時は `INVALID` 最優先）> `HOLD_GEN0_COLLAPSE`（`E1` 失敗）> `PHASE2_SPATIAL_PASS`（`E2a..E2c ∧ E3a..E3b ∧ E4a..E4c` 全 8 成立）> `STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN]`（`E4a/E4b/E4c` いずれか未達）> `STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`（`E3a/E3b` いずれか未達）> `HOLD_NO_SPATIAL_GAIN`（`E2a..E2c` いずれか欠落）。
   - **費用分解報告**: `REEVAL_ZERO_C6 vs REEVAL_NOCTL_C4` 対差・合計、および `EVOLVED_NOMUT / REEVAL_NOCTL_C4` 比（16 系統合計値で **厳密有理数 `sum_nomut // sum_noctl_c4` と表示用小数 4 桁** を併記；`sum_noctl_c4 == 0` なら `undefined` と記録し元分子・分母・各系統対値・対差を保持）。
   - **副予測 2 件（主 11 ラベルとは別枠の診断予測）**:
     1. `n_joint_causal_min = 12`: 同一系統で `E2a (d_k > 0) ∧ E2b (d_k > 0) ∧ E2c (系統通過)` が同時成立する系統数 `n_joint_causal >= 12`（併せて `E4a ∧ E4c` 含む `n_joint_all` も報告）。
     2. `mean_diag_w_g63_gt_zero = true`: `CONT_LIVE_MUT` の最終世代 `g = G - 1`（本番 `g = 63`）で実際に発芽・実行された個体集合 `P_k`（サイズ `m_k ∈ 0..24`）について、各個体の対角視野重み平均 `diag_ind(k, j) = (W[1,1] + W[2,2] + W[3,3] + W[4,4]) // 4`、非絶滅系統集合 `K_alive = {k ∈ 1..16 | m_k >= 1}` の系統内平均 `diag_lin(k) = (Σ_{j ∈ P_k} diag_ind(k, j)) // m_k`、および **系統均等平均 `grand_mean_diag_w_g63 = (Σ_{k ∈ K_alive} diag_lin(k)) // |K_alive|`**（厳密有理数；全個体プール平均も参考併記）が厳密に `> 0` であること（`|K_alive| == 0` 全絶滅時は `NA [all_lineages_extinct]` かつ `MISS`）。

---

## §5 全 18 NC 自己完結仕様・`smoke`・環境指紋・排他ロック・代表逆順決定性

### 5.1 負対照 `NC-S1..NC-S18`（`neg_controls.jl`, 合成種子 `959997`, 出力書式固定）
- `experiments/s95_2_spatial_cont/out/neg_controls.out` の機械検証書式を以下で固定する：
  - 各 NC 結果は厳密に **`^NC-S(1[0-8]|[1-9])\tPASS\t(.+)$`**（タブ区切り：`NC-S{k}\tPASS\t<summary>`）のちょうど 18 行（`k = 1..18` 各 1 回、重複・欠落・余分 ID 禁止）。
  - 最終サマリ行に **`ALL_18_NC_PASS`** を 1 行出力する。

| NC ID | 対象 | 入力・注入異常・検証内容 | 期待判定（`PASS` 条件） |
|---|---|---|---|
| `NC-S1` | `s95_2_core.jl` / `s95_0_core.jl` 無変更継承・等価性 | 合成種子 `959997` で `CONT_LIN30`（`W=0`, `W_REF_TRACK`, `c=6`）の `deepcopy` vs `in-place` 全歩一致＋1 ビット改ざん注入；さらに **`W_ZERO (c=4) == SC.CIRCUIT_NOCTL` の全 32 入力出力および全 1,000 歩軌跡ダイジェスト一致** を検証 | 無改ざん全一致・`W_ZERO == CIRCUIT_NOCTL` 一致・1 ビット改ざん検出拒否 |
| `NC-S2` | 2400-bit 胞子決済 | `port +2^-40`・キャリア `cell_B` 改ざん・非辞書順最小 3 セルの 3 種注入（`n_cost = 6` および `4`） | 3 種すべて `SC.verify_settlement` が拒否 |
| `NC-S3` | `SporeRegistry` | 二重発芽・未登録・別腕（4 腕間）・同世代・同腕別 seed・退役世代の不正注入 | 全不正パターン `consume!` が拒否 |
| `NC-S4` | `CONT_LIN30` 境界・clamp・閾値 | 次元異常（29/31 要素）・非 `Lin30` 型・範囲外 `|W| = 1025` の拒否；`W = +1024` 正摂動・`W = -1024` 負摂動の clamp 検証；`z ∈ {-1, 0, +1}` で全 5 出力 `ctl_1..4 = (0,1,1)` / `ctl_5 = (0,0,1)` 検証 | 異常全拒否、両端 clamp と `z = -1,0,+1` 全境界厳密一致 |
| `NC-S5` | `OFF` 遮断プローブ NC | 遮断前自己視野から `T_unique` 選出→`OFF` 遮断後比較（空標本 `n=0` と差 `>=1` の双方改ざん含む） | 正常時 `n_probe_nc > 0 ∧ diff == 0`；`n=0` と `diff >= 1` 双方拒否 |
| `NC-S6` | Gen 0 `W = 0` プローブ NC | `W = 0` へ `LIVE` 視野入力（空標本 `n=0` と差 `>=1` の双方改ざん含む） | 正常時 `n_probe_nc > 0 ∧ diff == 0`；`n=0` と `diff >= 1` 双方拒否 |
| `NC-S7` | `OFF` 遮断経路 | `CONT_OFF_MUT` / `REEVAL_OFF` / `EVOLVED_OFF` への自己視野リーク注入 | リーク検出拒否 |
| `NC-S8` | `YOKED-2D` 置換経路 | `CONT_YOKED_MUT` / `REEVAL_YOKED_2D` / `EVOLVED_YOKED` への自己視野リーク・`s_intero` 誤置換注入 | 両異常を検出拒否 |
| `NC-S9` | 固定課金 `N_COST_CONT = 6` | `CONT_LIN30` の `KC` 免除・`n_cost = 4` 偽装・`P_EDGE` 減額・重み縮小時の課金変化注入 | 全免除・減額・偽装を検出拒否 |
| `NC-S10` | 保守的 `C_req` ＆ 4 継ぎ目契約 | `creq_units(6) = 7` 逸脱注入、および `species_aue_2d_p2b.toml`（`species_id` 偽装・旧 TOML 誤読・`mapping_spec_hash`/`derived_from_sha256` 改ざん・`expected_p2b_sha` 不一致）注入 | 全逸脱・全契約偽装を拒否 |
| `NC-S11` | 全 16 凍結・指紋・出力・NC 記録監査 | ①全 16 凍結ファイル・`[unchanged_refs]`（14 件、`D-S95-2` 1 バイト改ざん含む）改ざん拒否、②`out/smoke.fingerprint` の **環境項目だけ改ざん**（例：`julia_version`）と **`smoke.out` 本文だけ改ざん** を個別に拒否、③`check_nc_record` へ `NC-S1..S18` 各単独欠落 18 通り・重複 18 通り・全欠落・FAIL・書式違反・余分 `NC-S19` を注入し全拒否 | 全改ざん・個別改ざん・全欠落・全重複・書式違反・余分行を拒否 |
| `NC-S12` | 種子ガード＆排他ロック | `smoke` での評価/dev/予備/過去種子、本番での合成/dev/予備/余白/過去種子拒否；`out/s95_2.run.lock`（`O_CREAT \| O_EXCL`）既存ロック/既存出力拒否＋8 並行競合 | 不正種子全拒否、8 並行競合で厳密 1 件のみ取得成功 |
| `NC-S13` | 拒否サンプリング境界・1 行摂動・決定性 | 強制入力境界試験：`U33_LIMIT` 前後（`4294967291` 受理 `[+16]`、`4294967292..4294967295` 拒否→`attempt=1`）・`U5_LIMIT` 前後（`4294967294` 受理 `[row 5]`、`4294967295` 拒否→`attempt=1`）・各抽選独立 `attempt=0` 開始；非選択 4 行 24 成分不変；`p_mut = 0.50` 上位 1 ビット判定；4 腕正逆決定性＋共通乱数腕非依存 | 全強制境界・非選択行不変・4 腕正逆完全一致 |
| `NC-S14` | 厳密 Wilcoxon・絶滅分離・ゲート優先順 | 既知解析値（同点除外・平均順位・`n_nz=0 -> p=1.0`）＋総合ゲート全 6 区分（`INVALID` と `HOLD_GEN0_COLLAPSE` 重複時 `INVALID` 優先、`E4a`/`E4b`/`E4c` 単独未達時 `STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN]`、`:extinct` 6 系統＋`valid` 10 系統が `INVALID` でなく `HOLD_NO_SPATIAL_GAIN` になること、`nonextinct_shortfall = 5` が `INVALID` になること） | 全解析値・全分岐・絶滅分離・優先順が厳密一致 |
| `NC-S15` | 外部資本台帳 2 層防御 | Gen 0 資本 `bf(RESERVOIR)` 直接比較に対する `+2^-30` 改ざんおよび許容内 `+2^-44` 改ざん注入 | `+2^-30` は直接比較、`+2^-44` は独立再計算で双方検出拒否 |
| `NC-S16` | 発芽位置・トーラス折り返し | 発芽座標ずれおよびトーラス折り返し誤り注入 | 両異常を検出拒否 |
| `NC-S17` | 再評価 8 条件スナップショット整合 | LIVE 系 5 条件（`REEVAL_ZERO_C6`, `REEVAL_NOCTL_C4` 含む）および他腕 3 条件への別腕丸ごと交換・末尾 1 件混入・末尾欠落・空置換・`slot != k` 注入 | 全 8 条件・全 5 改ざんを `run_reeval` 入口で拒否 |
| `NC-S18` | `E2c` プローブ全境界・両向き割れ・飽和・内受容 | ①非絶滅不足 `5/16` (`INVALID`) vs `4/16`・`:extinct` 扱い、`N_k = 199 vs 200`、②`n_contrib_ind = 11 vs 12`、③厳密等号境界 **`5 * dsum == n` PASS / `5 * dsum == n - 1` FAIL**・**`4 * nflip == n` PASS / `4 * nflip == n - 1` FAIL**、④**両向き割れ**（合算 PASS・個体平均 FAIL → 不通過、および 個体平均 PASS・合算 FAIL → 不通過）、⑤飽和出力不変歩の分母保持、`s_intero` 固定、方向無関係重みでの偽 `flip`（`delta_dir < 1//5`）不通過 | ①〜⑤すべて期待通り判定・全偽通過拒否 |

### 5.2 `smoke`（`GS-0..GS-5`）・`out/smoke.fingerprint` 全 10 キー・本番入口照合
- `smoke`（`--mode smoke`, 合成種子 `959997`, `G = 4`, `g_reeval = 4`）：
  - `GS-0`: 全 16 凍結ファイル（38 件）・`[unchanged_refs]`（14 件）・4 継ぎ目契約照合・`out/neg_controls.out` 厳密 18 行＋`ALL_18_NC_PASS` 検証。
  - `GS-1`: 全決済 2400-bit 通過・不正 0 課金 `0`・保存則 `< 1e-9`・台帳 2 層一致。
  - `GS-2`: `smoke` 全量での `-t 1` vs `-t 12` 100% ビット一致＋逆順訪問順＆ダイジェスト一致。
  - `GS-3`: Gen 0 4 腕同一軌跡および変異 3 腕 `bank_0` 完全一致。
  - `GS-4`: `NC-S5`（`OFF` プローブ NC）および `NC-S6`（`W = 0` プローブ NC）の `n_probe_nc > 0 ∧ diff == 0`。
  - `GS-5`: 全スロット `250 <= shift <= 750`（`range_ok == true`）かつシフト前後ドナー残存相関 `mean|r| < 0.50` かつ YOKED vs 自己視野相関 `mean|r| < 0.50`（いずれか違反で `GS-5 FAIL`）。
- **`out/smoke.fingerprint` 保存 10 キーと本番入口照合**:
  - 保存キー：`julia_version`, `arch`, `os`, `s95_2_run_sha256`, `s95_2_core_sha256`, `neg_controls_sha256`, `neg_controls_out_sha256`, `freeze_s95_2_sha256`, `freeze_s95_2_dev_sha256`, `smoke_out_sha256`。
  - `--mode run` 冒頭で、現実行環境（`string(VERSION)`, `string(Sys.ARCH)`, `string(Sys.KERNEL)`）および 7 ファイル（`smoke.out` 含む）の実測 SHA-256 をすべて独立再計算し、`out/smoke.fingerprint` の全 10 キーと 1 項目も漏れなく完全一致することを検証する（不一致時は即停止）。

### 5.3 排他ロック・途中失敗時規則・代表 1 系統 `952001` 逆順決定性（訪問順検査つき）
- **排他ロックと途中失敗時扱い**: `--mode run` は `out/s95_2.run.lock` を `O_CREAT | O_EXCL` で排他取得し、既存ロックまたは既存 `out/s95_2.out` がある場合は即拒否終了する。`out/s95_2.run.lock` は正常終了・途中失敗を問わず **自動削除しない**（削除禁止規律・1 回限り本番実行の証跡）。途中失敗によりロックが残留した場合は自動再実行を拒否して即停止し、原因調査のうえユーザーへ報告・指示を仰ぐ。
- **代表 1 系統 `952001` 単スレッド逆順決定性監査（訪問順実測検査つき）**:
  - 本走行（全枠充足時最大 `102,416` 世界）完走後、`952001` について単スレッドで独立逆順再実行（全枠充足時最大 `6,401` 世界、本番総計最大 `108,817` 世界）を行う。
  - **反転する軸**: ①4 腕の実行順（`reverse(ARMS)`）、②各世代 `g` 内の独立スロット実行順（`slot = n_ind:-1:1`）、③8 再評価条件の実行順（`reverse(REEVALS)`）および各条件内の独立スロット実行順（`slot = n_ind:-1:1`）、④ドナー生成の世代順（`g = G:-1:0`）。
  - **保持する軸**: ①進化世代依存順（`g = 0..G-1`、各世代バンクは `sort!(bank; by=spore_id)` で正規化）、②発芽・変異・ドナーシフトの論理スロット番号 `slot`（`1..n_ind`）。
  - **2 重機械検証**: (a) 実行時に記録した訪問順ログ（`(arm, g, slot)`・`(cond, slot)`・`donor_g`）が正順と実際に反転していることを機械検証（正順 2 回走行による偽通過を封鎖）、(b) 全 64 世代バンク・65 ドナー・8 再評価を含む **実行された全独立世界のキー集合・件数・各世界ダイジェストが正規順と 0 不一致（100% ビット一致）** であることを検証。決定性実測範囲はこの代表 1 系統 `952001` に限る旨を結果報告へ明記する。

### 5.4 必須診断出力
- 中間世代チェックポイント（`g = 0, 8, 16, 32, 48, 63`）：平均 `||W||_1`（整数単位・`q8` 換算）・対角視野重み平均 `mean_{d=1..4} W[d, d]`（系統均等平均および全個体プール平均）・非対角視野重み絶対値平均・方向バイアス平均 `mean_{d=1..4} W[d, 6]`・撤退バイアス `W[5, 6]`・飽和率（`|W| == 1024`）・`centroid_track_rate`。
- `(seed, arm)` 別変異 3 区分計数：①変異試行数（`emit_seq` 確定決済数、`port_deferred_count` 別記）、②変異発生胞子数（選択行 `1..5` 別内訳含む）、③次世代発芽採択変異個体数（`NOMUT` 腕は 0 確認）。
- 再評価 8 条件スコア・費用分解（`REEVAL_ZERO_C6 vs REEVAL_NOCTL_C4`・`EVOLVED_NOMUT / REEVAL_NOCTL_C4` 厳密有理数＆小数 4 桁［分母 0 時 `undefined`］）・`E2c` 詳細（`s_intero = 0/1` 別・方向別・寄与個体数・合算／個体平均有理数）・`n_joint_causal` / `n_joint_all`・副予測 `grand_mean_diag_w_g63`（厳密有理数＆全個体プール参考値）。
