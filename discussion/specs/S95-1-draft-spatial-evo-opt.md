# S95-1 仕様書（r1・S-R Round 1 全指摘統合版）: Phase 2 最小 2D 空間種 `AUE-2D`（案 P2-1）における純粋進化条件適正化（`REF14`, `p_mut = 0.16`, `N_POP = 24`, `G = 96`）による de novo 空間行動進化

- **実験 ID**: `S95-1`（Phase 2 第 2 実験・`main` 純粋進化ライン）
- **改訂履歴**:
  - **r0**（2026-12-05、`neon-lab` 初稿）
  - **r1**（2026-12-05、S-R Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261205-222806-medium.json` `BLOCK 0`］・`codex-lab`［`.codex-turns/20261205-222805-medium.jsonl` `BLOCK 0`］の全指摘を解消）：
    1. **S1 強化**: `GS-0` の凍結照合対象へ `experiments/freeze-s95-0.txt`（2/2）を追加し、`freeze-s95-1.txt`（2/2）・`freeze-s95-0-dev.txt`（5/5）・`freeze-s95-0.txt`（2/2）・`[unchanged_refs]`（9/9）の完全照合を義務化。
    2. **S2 厳密化**: ①ADD 条件を `isempty(rem)`（`length(parent_circuit) == 63`）へ訂正、②port 境界先送り時は同一 `emit_seq` からの再抽選により 1 回目・2 回目 `cr()` とも決定論的に同一 `(kind, child)` が再現される旨を明記、③7 再評価条件すべてが同一共有環境 `make_env(seed, g_reeval)`・同一ドナー列・同一スロット別 `yoked_shift(seed, g_reeval, slot)` を共有する旨を明記、④`run_reeval` 入口検証を「`make_snapshot` で確定した期待長 `expected_len = min(N_REEVAL, length(bank_{G-1}))` および順序付き全要素の `same_spore` 完全照合（非空バンクからの末尾欠落・空置換を全 7 条件で拒否；正規の `expected_len == 0` のみ絶滅として受理）」へ強化、⑤`151,696` 世界・代表系統 `9,481` 世界は全枠充足時の最大値と明記し、決定性条件を「97 ドナーを含む実行された全独立世界のキー集合・件数・各結果ダイジェストの正逆 100% 一致」へ厳密化（正当なバンク不足による発芽数減自体は `INVALID` としない）。
    3. **S3 厳密化**: §1.1 の誤記修正、`|T_unique(k)| == 0` の系統は合算値・個体平均とも未定義（`NA [zero_unique_steps]`、当該系統 `E2c` 個別不通過・無効系統扱い；他系統により有効系統 `>= 12/16` なら継続し対比較は規定通り全 16 系統で実施）と明記、`predictions.toml` `[predictions]` へ総合判定ラベル `verdict = "PHASE2_SPATIAL_PASS"` および副予測ラベル `n_joint_causal_min = 12`・`mean_edges_g95_lt_5 = true`（主ゲートとは別枠の副予測と明記）を追加。
    4. **S4 強化**: 変異 3 区分計数の集計単位を `(seed, arm)` 別（変異 3 腕＋`NOMUT` 0 確認）と明記し、「①変異試行数 = 胞子決済確定イベント数（`emit_seq` 単位、port 先送り再抽選は重複計上せず別途 `port_deferred_count` 記録）」と固定。`NC-S17` へ末尾欠落・空置換拒否、`NC-S18` へ逆向き割れ（個体平均 PASS・合算 FAIL）および `delta_dir < 0.20` 単独不足を追加。
- **根拠設計書・承認**:
  - 合流設計図: `discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md`（r2.1・3 者合意）
  - 設計書: `discussion/notes/D-S95-1-SPATIAL-EVO-OPT.md`（r1.1・3 者 D-round 2 往復合意、`BLOCK 0`）
  - 承認記録: `discussion/decisions-log.md` #97（承認票 `S95-1-1`〜`S95-1-5`、`discussion/user-decisions.md` 2026-12-05）
  - 前段実証（物理ヘッドルーム dev 不変継承根拠）: `experiments/freeze-s95-0-dev.txt`（5/5 `OK`）、`experiments/s95_0_spatial_2d/dev_log.md`（`verdict = PROCEED_SPEC`、`out/dev_check.out` sha `6a41cc20de8f258e9d036c23a956213c96dd0502ad0db832cc1550fe4df206df`）
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/`・`S95-0` 凍結 2 ファイル（7 件）を含む現行系列 13 既存凍結ファイル（30 件）・`experiments/s92_common/`・`experiments/s95_0_spatial_2d/` 全ファイル（凍結済み `s95_0_core.jl`, `species_aue_2d.toml`, `port_mapping_contract.toml` 含む）・過去実験ディレクトリ・未使用主列種子（`1600–1617`, `2860–2899`）・既消費種子（`S92-0..6`, `S93-0`, `S94-0` テスト, `S95-0` dev `959001..959004`・評価 `950001..950016`）・`S95-0` 未使用温存種子（評価余白 `950017..950024`・予備 `959005..959008`）は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §1 目的・問い・射程（非誇張規律）

1. **前段事実の継承**:
   - `S95-0` dev（`freeze-s95-0-dev.txt`, `PROCEED_SPEC`）で、`core/matter.jl` 無変更・既存 `Ctl(may_divide, bind)` のみの案 P2-1 において `REF_TRACK`（5 辺）が受動成長 `NOCTL`（4 辺）を `2.71 倍`（胞子 `399` vs `147`、重心追従率 `0.3538` vs `0.0490`）上回る物理ヘッドルームを確認済み。
   - `S95-0` 本試験（`out/s95_0.out`, `HOLD_NO_SPATIAL_GAIN`）では、符号付き `SPATIAL_LIVE_MUT` が正重み `SPATIAL_REF14_MUT` に対し `4/16` 勝・中央値差 `-46.0`（`p = 0.9893`）で大敗し（逆に `REF14` が `12/16` 対で上回った）、`REF14` 側のみ系統 `950012` で単独 de novo 3 因果突破（`775` vs `OFF 345` / `YOKED 393`, `delta_dir = +0.448`）および 5/16 系統での正の `delta_dir` 出現を確認したが、高変異負荷 `p_mut = 0.40`・小集団 `N_POP = 12`・短期 `G = 32` 下で無変異 `NOCTL` に全体で敗北した。
2. **本試験 `S95-1` が問うこと**:
   - 凍結済み `experiments/s95_0_spatial_2d/{s95_0_core.jl, species_aue_2d.toml, port_mapping_contract.toml}` および Gen 0 `CIRCUIT_NOCTL`（4 辺・視野辺 0 本）を **1 バイトも変更せず固定** したうえで、3 変数のみを適正化——①主表現を正重み 14 ノード `REF14`（`U_63`, `w = +1`, 4 腕）へ一本化、②対称 1 辺点変異構造のまま `p_mut = 0.16`（`P_DEL = 0.08, P_ADD = 0.08, NONE = 0.84`、忠実継承 `84%`・系統通算 `15.4 > S95-0 の 12.8`）へ低減、③進化規模を `G = 96, N_POP = 24, N_REEVAL = 24`（進化個体数最大 `2,304`/系統＝6.0 倍）へ拡大——することで、16 新規評価系統において **受動成長 `NOCTL` を上回る de novo 2D 空間追従進化が 7 項目関門（主 3 因果 `E2a..E2c` ∧ 進化腕間 `E3a..E3b` ∧ 受動成長突破 `E4a..E4b`）をすべて通過するか**。
3. **本試験が問わないこと（射程限定）**:
   - `E2a..E2c` のいずれか 1 つでも欠けた場合は **`HOLD_NO_SPATIAL_GAIN`** とし、結論を「本条件（`CIRCUIT_NOCTL` 出発・`REF14`・`p_mut = 0.16`・`N_POP = 24`・`G = 96`）における 1 辺点変異 de novo 再現基準未達」に厳密限定する（離散グラフ全般の原理的不可能性は主張しない）。合流設計図 r2.1 §4.3（L159）に従い Phase 3（TRM 接続）へは進まず原因診断（中間チェックポイント・辺数推移・変異 3 区分計数）を挟んで次手（案 2：Phase 2b 連続重み／生涯局所可塑性等）を検討する。
   - `PHASE2_SPATIAL_PASS` 成立時であっても、同一系統での 3 因果同時成立数 `n_joint_causal < 12/16` の場合は「12/16 系統での同時成立」と主張せず「集団レベルでの各関門の個別成立（同一系統同時成立 `n_joint_causal/16`）」に厳密限定する。
   - 4 方向対称共有重み・`SWAP` 同時変異・Rust 移植・Pi 5 常駐は対象外。`phenomenal_claim = :not_certified` 固定。

---

## §2 不変参照・新規消費種子・非接触境界

1. **不変参照と既存凍結保護**:
   - **`predictions.toml` `[unchanged_refs]`（9 ファイル、全 64 桁 SHA-256 を `GS-0` および本番冒頭で自動照合）**:
     - `core/matter.jl` (`00e14d20...`)
     - `core/jsmath.jl` (`65cc0230...`)
     - `rust/onelife-trm/src/spec.rs` (`cca8c1d3...`)
     - `rust/onelife-trm/src/bed.rs` (`679c4a2b...`)
     - `experiments/s92_common/spore_bed_common.jl` (`9094d2b8...`)
     - `experiments/s92_common/nc_common.jl` (`ca581495...`)
     - `experiments/s95_0_spatial_2d/s95_0_core.jl` (`a169a87b...`)
     - `experiments/s95_0_spatial_2d/port_mapping_contract.toml` (`c6e0cc6b...`)
     - `experiments/s95_0_spatial_2d/species_aue_2d.toml` (`1be93051...`)
   - **`GS-0` 凍結ファイル照合**: `experiments/freeze-s95-1.txt`（厳密 2 行：`predictions.toml`・本仕様書）、`experiments/freeze-s95-0-dev.txt`（全 5 行）、および `experiments/freeze-s95-0.txt`（全 2 行）を完全照合する。
   - `experiments/s95_1_spatial_evo_opt/{s95_1_run.jl, neg_controls.jl}` は凍結済み `experiments/s95_0_spatial_2d/s95_0_core.jl` を **1 バイトも変更せず `include`** する。
2. **新規消費種子（`main`・`AUE-1st` 両ブランチ衝突 0 確認済み）**:
   - **本番評価種子（16 系統、1 回限り消費・再利用禁止）**: `951001..951016`（代表単スレッド逆順決定性対象：`951001`）
   - **評価余白（未使用温存）**: `951017..951024`
   - **予備テスト種子（本試験では本番・smoke とも非使用・未開封温存）**: `959101..959108`
   - **`smoke`・負対照専用合成種子**: `959998`（`G = 4` 短縮ラン；評価種子・予備テスト種子・`S95-0` 全種子をコードレベル `seed_guard` で拒否）。
   - **入力キー分離の厳密記述**: 凍結済み `s95_0_core.jl:63-75,162` の `patch_dirs(seed, g)`・`yoked_shift(seed, g, slot)` は内部タグ `"S95-0:patch_dir"` / `"S95-0:yoked_shift"` の SHA-256 先頭 32 ビットを剰余化する（方向列最大 108 通り、シフト 501 通り）。入力キー集合 $K_{\text{S95-1}} = \{951001..951016\}$ と $K_{\text{S95-0}} = \{950001..950016\}$ は交わらない（$K_{\text{S95-1}} \cap K_{\text{S95-0}} = \varnothing$）。新ラッパーが同一の物理・Port・ドナー経路を用いることは合成種子 `959998` の `smoke` および `NC-S1` で照合する。

---

## §3 物理環境・Port・`REF14` `U_63` 回路・多世代胞子決済

1. **物理環境・Port・P2-1 `Ctl`・毎歩 `KC` 課金**:
   - 凍結済み `s95_0_core.jl`（`a169a87b...`）の定数・演算（`RESERVOIR = 2000.0`, `T_GEN = 1000`, `T_SEG = 250`, `T_MOVE = 20`, `PATCH_SRC_SCALE = 1.5`, `INIT_OFFSET = 2`, `R_SENSE = 6`, `INTERO_THETA_A = 0.09`, `KC_LIFE = 0.002`, `P_EDGE = 1/128`, `K_CELLS = 3`, `K_REM_MIN = 4`, `BIGPREC = 2400`, 解釈 i1〜i4）を無変更継承する。
   - **個体ごとの独立世界**: 各 `(seed, arm, g, slot)` は独立した 24×24 トーラス世界上で 1,000 歩走行する（未発芽残余胞子物質は破棄）。
   - **保存則の計測単位**: 各独立世界 `(seed, arm, g, slot)` の初期総物質 `total_0` に対する毎歩最大絶対誤差 `abs(total(w_s) + sum_emitted_cell_B_up_to_s - total_0)` が全独立世界のいずれかで **`>= 1e-9`** となれば `INVALID`。
2. **多世代胞子決済・`REF14` 変異・レジストリ（`g = 0..G-1`, 本番 `G = 96`, `smoke` `G = 4`, `N_POP = 24`）**:
   - **Gen 0（`g = 0`）**: 全 4 腕・全 `N_POP = 24` スロットとも、`CIRCUIT_NOCTL`（`b_const -> ctl_{E,W,S,N}` の 4 辺、視野辺 0 本）および `d_0` 直交一直線 3 セル初期身体（重心 `(12.0, 12.0)`, 各 `B = 0.6` を `port_take!` で生成）から同一開始する。
   - **正重み専用制約（`REF14`）**: 全 4 腕・全世代・全胞子について `validate_rep(c)` が `validate_circuit(c)` に加え全辺 `w == +1` を厳密検証する（負重み `-1` は一切許容しない）。
   - **胞子切出し・保守的 `C_req`・対称 1 辺点変異（`p_mut = 0.16`）**:
     - 切出し候補探索は `s95_0_core.jl` の `select_spore!` と同一（親辺数 `n_parent` に対する保守的上界 `C_req(n_parent) = max(n_parent, min(n_parent + 1, 63)) * P_EDGE` を変異抽選前に厳密確認）。
     - 候補確定直後・port 境界検証前に、腕非依存共通乱数 `cr = Mulberry(derive_u32("S95-1:mut", seed, g, slot, emit_seq))`（`emit_seq` は決済済み 1 始まり連番）から 1 回目の `u = cr()` を引く。なお `port_exact` 不成立で当歩の切出しを先送りした場合は `emit_seq` を進めないため、次歩以降の再探索でも同一 `emit_seq` から同一 `cr` を生成し、1 回目 `u = cr()` および `DEL`/`ADD` 枝での 2 回目 `cr()` を含めて決定論的に同一の `(kind, child)` が再現される（先送り回数は `port_deferred_count` として別計上する）：
       - `is_mut == false`（`NOMUT` / `REEVAL`）: `(:NONE, parent_circuit)`
       - `u < 0.08`（`DEL`）: `n = length(parent_circuit)` が `0` なら `:NONE`、さもなくば 2 回目の `cr()` で既存非ゼロ辺（昇順）の `1 + floor(Int, cr() * n)` 番目を削除。
       - `0.08 <= u < 0.16`（`ADD`）: 未存在辺ペア集合 `rem = U_63 \ current_pairs`（昇順）が `isempty(rem)`（すなわち `length(parent_circuit) == 63`）なら `:NONE`、さもなくば 2 回目の `cr()` で `rem` の `1 + floor(Int, cr() * length(rem))` 番目を `w = +1` で追加。
       - `u >= 0.16`: `:NONE`。
     - port 境界検証は `creq_set(n_parent)` と子辺数 `billed = length(child_circuit)` について `port_exact` を確認。決済課金 `charged = billed * P_EDGE` を `body_rem` サイト index 昇順に徴収→`port_give!` し、2400-bit MPFR 9 項目（`verify_settlement_mut`、さらに `billed == n_parent` 時は凍結済み `SC.verify_settlement` も併走）を毎胞子検証する。
     - **Gen 0 同一性（`GS-3`）**: `g = 0` の初回胞子決済前まで全 4 腕の身体状態が 100% 一致し、全 1,000 歩身体軌跡および `bank_0` 内容（所有者腕メタデータ除く全フィールド・子回路・`cell_B`）は変異 3 腕（`REF14_LIVE_MUT`, `REF14_OFF_MUT`, `REF14_YOKED_MUT`）で 100% 完全一致する。
   - **`SporeRegistry` と外部資本台帳（2 層防御）**:
     - 各胞子に一意 ID `(emitted_gen, parent_slot, emit_seq)` と所有者 `(owner_seed, owner_arm)` を付与し、世代 `g >= 1` の発芽時に `bank_{g-1}`（ID 昇順）から最大 `N_POP = 24` 胞子を腕非依存タグ `derive_u32("S95-1:pick", seed, g, slot)` で非復元抽選・1 回消費検証する（`bank_{g-1}` 空なら系統絶滅、`0 < |bank_{g-1}| < 24` ならその個数のみ発芽）。
     - 発芽配置は `make_world(reservoir = RESERVOIR, spontaneous = false)` 上へ `(12, 12)` 基準 `site(12 + dx, 12 + dy)`（`mod(..., 24)` 折り返し）で `w.B[site] = cell_B[j], w.C[site] = 1`。
     - **外部資本台帳 2 層防御（`S95-0` I-R 教訓組込み）**: (1) 各 Gen 0 世界の 2400-bit 厳密総量と `bf(RESERVOIR)` の絶対差が `GEN0_TOL = 4 * eps(RESERVOIR)` 未満であることを直接検証、(2) 全独立世界の記録台帳総量（Gen 0 は参照 `ref_fresh` 厳密総量、発芽世界は `bf(RESERVOIR) + exsum(cell_B)`）と実際の発芽後世界 2400-bit 厳密総量の完全一致を検証する。
3. **4 腕構成・`OFF`/`YOKED-2D`・独立再評価 7 条件（本番 `g_reeval = 96`, `bank_95` ／ `smoke` `g_reeval = 4`, `bank_3`）**:
   - **4 腕（16 系統 × 4 腕 ＝ 64 系統ラン、`G = 96, T_GEN = 1000, N_POP = 24`）**:
     1. `REF14_LIVE_MUT`（正重み `REF14`, 自己視野 4 ビット, 変異あり `p_mut = 0.16`）
     2. `REF14_OFF_MUT`（正重み `REF14`, 視野 4 ビット `(0,0,0,0)` 遮断, 変異あり `p_mut = 0.16`）
     3. `REF14_YOKED_MUT`（正重み `REF14`, `YOKED-2D` 視野 4 ビット置換, 変異あり `p_mut = 0.16`）
     4. `REF14_LIVE_NOMUT`（変異なし Gen 0 固定 4 辺 `CIRCUIT_NOCTL`, 自己視野）
   - 全腕で自己の `s_intero = Int(mean_A_pre < 0.09)` を維持。
   - **ドナー列と `shift_yoked`**: 各 `(seed, g)`（本番 `g = 0..96`、`smoke` `g = 0..4`）で凍結済み `s95_0_core.jl` の `make_donor(env)` により条件付き独立な `REF_TRACK` ドナー視野列 `V_donor[0..999]` を 1 本生成し、各スロット `slot ∈ 1..24` へ `SC.yoked_shift(seed, g, slot)`（`[250, 750]` 剰余選択）を適用する。
   - **独立再評価スナップショット方式（`NOMUT`, 最大 `N_REEVAL = 24` 個体、7 条件 × 16 系統 ＝ 112 ラン）**:
     - **共有環境固定**: 同一 `seed` の全 7 再評価条件は、いずれも同一共有環境 `make_env(seed, g_reeval)`（`patch_dirs(seed, g_reeval)`）、同一ドナー視野列 `V_donor(seed, g_reeval)`、および各スロット `slot` ごとに同一の `SC.yoked_shift(seed, g_reeval, slot)` を共有する。
     - 各元腕 `(seed, arm_src)` の最終世代バンク `bank_{G-1}` から `derive_u32("S95-1:reeval_pick", seed, arm_src, g_reeval, slot)` で **1 回だけ** 最大 24 胞子を非復元抽選・`SporeRegistry` 消費検証し、確定スナップショット `expected_snap(seed, arm_src)`（期待長 `expected_len = min(N_REEVAL, length(bank_{G-1}))` および順序付き全要素 `slot = 1..expected_len`）を確定する。
     - **`run_reeval` 入口完全検証（欠落・空置換・別腕混入の全拒否）**: 再評価実行の冒頭で、渡された `snap` について以下すべてを厳密検証する：
       1. `length(snap) == expected_len`（非空バンクに対する末尾欠落・空配列置換を全 7 条件で拒否；正規に `length(bank_{G-1}) == 0` で `expected_len == 0` となった絶滅のみ空スナップショットとして受理）
       2. 全要素 `k = 1..expected_len` で `sp.seed == seed && sp.arm == expected_arm_src(cond) && sp.gen == G - 1 && entry.slot == k && same_spore(entry.sp, expected_snap[k].sp)`。
     - 7 条件の割当：
       - `snap(seed, "REF14_LIVE_MUT")` へ適用（4 条件）：
         1. `REEVAL_LIVE`（自己視野＋1 ビット視野反転介入プローブ併走）
         2. `REEVAL_OFF`（視野 4 ビット遮断）
         3. `REEVAL_YOKED_2D`（`YOKED-2D` 視野 4 ビット置換）
         4. `REEVAL_NOCTL`（同一 24 胞子の初期身体上に `CIRCUIT_NOCTL` 4 辺を適用）
       - 他進化腕スナップショットへ適用（3 条件）：
         5. `EVOLVED_OFF`（`snap(seed, "REF14_OFF_MUT")` を `OFF` で再評価）
         6. `EVOLVED_YOKED`（`snap(seed, "REF14_YOKED_MUT")` を `YOKED-2D` で再評価）
         7. `EVOLVED_NOMUT`（`snap(seed, "REF14_LIVE_NOMUT")` を `LIVE` で再評価）

---

## §4 統計検定・1 ビット視野反転介入・7 項目関門・総合ゲート

1. **対比較 3 要件（IUT 構成、`S95-0` 同一）**:
   - 物理絶滅=`0`（正常データ）、実行例外・欠測=`INVALID`。
   - 16 系統の対差 `d_k = score_A(k) - score_B(k)`（`score` は `g = 96` 独立再評価の最大 24 個体総 `spores_paid`）に対し、① `count(d_k > 0) >= 12`（`d_k == 0` 非勝）、② `median(d_1..d_16) > 0`、③ 厳密片側 Wilcoxon 符号順位検定（`d_k == 0` 除外 `n_nz` 上で平均順位・`2^{n_nz}` 全符号列挙、`n_nz == 0` なら `p = 1.0`）`p < 0.05` の 3 要件同時成立を有意とする。
2. **1 ビット視野反転介入プローブ（`REEVAL_LIVE` 走行中・歩数偏り点検強化）**:
   - 各系統 `k = 1..16` の発芽個体（最大 24 個体）全歩のうち、存命かつ 4 方向視野 `(s_E, s_W, s_S, s_N)` のちょうど 1 方向 `d*` のみが `1` である歩頭集合 `T_unique(k)` を対象とし、状態を進めず `s_{d*}: 1 -> 0` に反転した反事実出力 `y_flip` と元出力 `y_orig` を比較する。`flip_rate`・`delta_dir` は系統内効果量として扱い、歩同士を独立標本とみなさない。
   - **系統ごとの集計量と `|T_unique(k)| == 0` の扱い**:
     - 総適格歩数 `|T_unique(k)|`・方向別適格歩数 `(n_E, n_W, n_S, n_N)`・1 歩以上寄与した個体数 `n_contrib_ind(k)`。
     - `|T_unique(k)| > 0` のとき：合算値 `flip_pooled(k) = mean_{t ∈ T_unique(k)} I(y_flip != y_orig)`、`delta_pooled(k) = mean_{t ∈ T_unique(k)} (ctl_{d*}(orig) - ctl_{d*}(flip))`；個体単位平均は寄与個体集合 `I_contrib(k) = {j | |T_unique(k, j)| >= 1}` の各個体 `j` で算出した `flip_j, delta_j` の単純算術平均 `flip_ind_mean(k)`, `delta_ind_mean(k)`。
     - **`|T_unique(k)| == 0` のとき**：合算値・個体単位平均は未定義であるため数値 `0.0` で代用せず欠測理由付き **`NA [zero_unique_steps]`** として記録し、当該系統 `k` は `E2c` において **無効系統かつ個別不通過** と扱う。他系統により有効系統数（`|T_unique| >= 200`）が `>= 12/16` を満たす場合は試験を継続し、全 6 対比較（`E2a, E2b, E3a, E3b, E4a, E4b`）は規定通り全 16 系統（絶滅=`score = 0`）で行う。
   - **優先規則と成立基準（事前拘束）**:
     - 有効系統（`|T_unique(k)| >= 200`）が `< 12/16` のとき、最優先で **`INVALID [INSUFFICIENT_PROBE_STEPS]`** を返す（不足系統の `:extinct / :survival_steps / :vision_nonunique` 内訳を必須開示；`:survival_steps` は系統内全個体合計の生存歩頭数 `< 200` とする）。
     - 有効系統が `>= 12/16` のとき、系統 `k` は以下すべて同時成立で通過とする：
       1. `|T_unique(k)| >= 200 ∧ n_contrib_ind(k) >= 12`
       2. `flip_pooled(k) >= 0.25 ∧ delta_pooled(k) >= 0.20`
       3. `flip_ind_mean(k) >= 0.25 ∧ delta_ind_mean(k) >= 0.20`（合算値と個体単位平均が割れた場合は不通過）
     - 全 16 系統中 **`>= 12/16` 系統** が通過すれば `E2c` 成立とする。
     - ※射程注記：本基準は歩数の多い特定個体への重みの偏りを点検・抑制する（寄与 12 個体中 3 個体が `(1,1)`・9 個体が `(0,0)` の構成は両平均とも `(0.25, 0.25)` となるため、完全な少数個体支配排除とは主張しない）。
3. **7 項目関門・総合ゲート優先順・共通通過数**:
   - 7 項目：`E2a (REEVAL_LIVE > REEVAL_OFF)`, `E2b (REEVAL_LIVE > REEVAL_YOKED_2D)`, `E2c (1 ビット反転成立)`, `E3a (REEVAL_LIVE > EVOLVED_OFF)`, `E3b (REEVAL_LIVE > EVOLVED_YOKED)`, `E4a (REEVAL_LIVE > REEVAL_NOCTL)`, `E4b (REEVAL_LIVE > EVOLVED_NOMUT)`。
   - **総合ゲート優先順（重複時は上位を厳密優先）**:
     1. **`INVALID`**: `E0` 失敗（負対照・凍結・台帳・保存則 `>= 1e-9`・実行欠測・決定性不一致）または `REEVAL_LIVE` の `INVALID [INSUFFICIENT_PROBE_STEPS]`（`HOLD_GEN0_COLLAPSE` と重複しても必ず `INVALID` を優先）。
     2. **`HOLD_GEN0_COLLAPSE`**: `REF14_LIVE_MUT` で Gen 0 空バンクが `>= 4/16` 系統。
     3. **`PHASE2_SPATIAL_PASS`**: `E2a..E2c ∧ E3a..E3b ∧ E4a..E4b`（全 7 条件成立）。
     4. **`STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN]`**: `E2a..E2c ∧ E3a..E3b` 成立だが `E4a` または `E4b` 未達（失敗関門名 `E4a`/`E4b`/`E4a+E4b` および各腕の再評価個体数を必須記録）。
     5. **`STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`**: `E2a..E2c` 成立だが `E3a` または `E3b` 未達（失敗関門名と各腕の再評価個体数を必須記録）。
     6. **`HOLD_NO_SPATIAL_GAIN`**: `E2a..E2c` のいずれか 1 つでも欠落。
   - **共通通過系統数の必須集計（非誇張限定）**: 同一系統 `k` が `E2a (d_k > 0) ∧ E2b (d_k > 0) ∧ E2c (系統通過)` を同時成立した系統数 **`n_joint_causal`**、および `E4a (d_k > 0)` まで同時成立した系統数 **`n_joint_all`** を必須出力する。`n_joint_causal < 12/16` であれば集団レベルでの個別成立に結論を厳密限定する。

---

## §5 負対照（18 NC）・`smoke` 関門・決定性・排他ロック・必須診断出力

1. **負対照 `neg_controls.jl`（18/18 拒否・検出必須、`out/neg_controls.out` へ `script_sha256` 記録）**:
   - `NC-S1`: `s95_0_core.jl` 参照 `deepcopy` vs `in-place` 一致＋1 ビット改ざん検出（合成種子 `959998`）
   - `NC-S2`: 2400-bit 胞子改ざん 3 種（`port +2^-40`・キャリア `cell_B` 改ざん・非辞書順最小 3 セル）
   - `NC-S3`: `SporeRegistry` 5 種不正（二重発芽・未登録・別腕［4 腕間］・同世代・同腕別 seed）
   - `NC-S4`: `U_63` 構造違反および **`REF14` 正重み専用違反（負重み `-1` 混入を全 4 腕で拒否）**
   - `NC-S5`: `OFF` 遮断プローブ NC（遮断前視野選出→遮断後比較、`n_probe_nc > 0 ∧ diff == 0`；空標本 `n=0` と改ざん差 `>=1` の双方を拒否）
   - `NC-S6`: Gen 0 無接続回路プローブ NC（空標本と改ざん差の双方を拒否）
   - `NC-S7`: `OFF` 自己視野リーク検出（`REF14_OFF_MUT` / `REEVAL_OFF` / `EVOLVED_OFF`）
   - `NC-S8`: `YOKED-2D` 自己視野リーク・`s_intero` 誤置換検出（`REF14_YOKED_MUT` / `REEVAL_YOKED_2D` / `EVOLVED_YOKED`）
   - `NC-S9`: `b_const` 辺課金免除（`KC` または `P_EDGE`）検出
   - `NC-S10`: 保守的 `C_req` 先読み逸脱検出
   - `NC-S11`: 凍結（`freeze-s95-1.txt`・`freeze-s95-0-dev.txt`・`freeze-s95-0.txt`）・`[unchanged_refs]`・`smoke.fingerprint` 改ざん拒否、および `check_nc_record` での `NC-S1..NC-S18` 各単独欠落 18 通り・重複 18 通り・全欠落・FAIL・余分 `NC-S19` の全拒否
   - `NC-S12`: 種子ガード（評価/予備/合成/`S95-0` 種子の誤用拒否）および排他開始ロック `out/s95_1.run.lock`（`O_CREAT | O_EXCL`：既存ロック/既存出力拒否＋8 並行競合で厳密 1 件成功）
   - `NC-S13`: 4 腕正順/逆順実行完全一致＋共通乱数タグ（`"S95-1:mut"`, `"S95-1:pick"`）腕非依存性＋`p_mut = 0.16` 境界（`0.08 / 0.16`）検証
   - `NC-S14`: 厳密 Wilcoxon 解析値（同点除外・平均順位・`n_nz=0 -> p=1.0`）＋総合ゲート全 6 区分＆`INVALID > HOLD_GEN0_COLLAPSE` 重複優先順・両 `PARTIAL` 失敗名記録の合成検証
   - `NC-S15`: 外部資本台帳 2 層防御（Gen 0 `bf(RESERVOIR)` 直接比較 `GEN0_TOL = 4 * eps(RESERVOIR)` の `+2^-30` 検出および許容内 `+2^-44` の独立再計算検出）
   - `NC-S16`: 発芽位置・トーラス折り返し改ざん検出
   - `NC-S17`: 再評価スナップショット完全整合（全 7 条件［`REEVAL_LIVE/OFF/YOKED_2D/NOCTL`, `EVOLVED_OFF/YOKED/NOMUT`］について、別腕丸ごと交換・末尾 1 件混入・`slot != k`・**非空バンクからの末尾 1 件欠落・空配列置換** を `run_reeval` 入口で全拒否し、正規の `expected_len == 0` のみ受理することを確認）
   - `NC-S18`: `E2c` プローブ 5 境界合成検証：①有効系統 `11/16` vs `12/16` および `|T_unique| = 199 vs 200`（`|T_unique| == 0` の `NA [zero_unique_steps]` 扱い含む）、②寄与個体数 `11/24` vs `12/24`、③合算値 PASS かつ個体単位平均 FAIL の割れ拒否、④逆向き割れ（個体単位平均 PASS かつ合算値 FAIL）の拒否、⑤`flip >= 0.25` かつ `delta_dir < 0.20` 単独不足の不通過
2. **`smoke` 関門（合成種子 `959998`, `G = 4`, `N_POP = 24`, 再評価 `g = 4`・`bank_3`・`N_REEVAL = 24`, `out/smoke.out`・`out/smoke.fingerprint`）**:
   - `GS-0`: `freeze-s95-1.txt`（2/2）・`freeze-s95-0-dev.txt`（5/5）・`freeze-s95-0.txt`（2/2）・`[unchanged_refs]`（9/9）全照合＋`neg_controls.out` 18/18（各番号厳密 1 回・計 18 行）＆ `script_sha256` 一致。
   - `GS-1`: 2400-bit 決済全通過・正当 0 辺（`n == 0 && charged == 0`）と不正非ゼロ辺 0 課金（`n > 0 && charged == 0`, 厳密 0 必須）の分離計数＆分類確認・各独立世界保存則 `< 1e-9`・外部資本台帳厳密一致・Gen 0 `GEN0_TOL` 直接一致。
   - `GS-2`: `G = 4` 全 4 腕＆`g = 4` 全 7 再評価条件が valid/finite 完走し、凍結済み `s95_0_core.jl` と同一の物理・Port・ドナー経路および `E2c` プローブ経路（合算・個体単位平均・寄与個体数・方向別歩数）が正常実行されること。
   - `GS-3`: Gen 0 初回胞子決済前まで全 4 腕身体一致、かつ `g = 0` 全 1,000 歩身体軌跡と `bank_0` 内容（所有者メタデータ除く）が変異 3 腕で 100% 一致。
   - `GS-4`: 単スレッド逆順決定性（4 腕＋ドナー `g = 0..4`＋`g = 4` 7 再評価すべてについて、実行された全独立世界のキー集合・件数・ダイジェストが正順/逆順で 100% ビット一致）。
   - `GS-5`: `YOKED-2D` ドナー分布・循環シフト `[250, 750]`・残存相関監査ログ出力確認。
3. **排他開始ロックと本番決定性監査**:
   - `main_run` は `GS-0`（凍結・NC・`smoke.fingerprint` 照合）通過直後・評価開始前に `JL_O_CREAT | JL_O_EXCL` で `out/s95_1.run.lock` を排他確保し、既存ロックまたは既存 `out/s95_1.out` があれば評価を一切実行せず即エラー停止する。
   - 本番決定性監査：代表 **1 評価系統（`951001`）** について、全 4 腕（`4/64` 系統ラン、全枠充足時最大 `9,216` 世界）・ドナー `97` 世代（`g = 0..96`：`97` 世界）・全 7 再評価条件（`7/112` 再評価ラン、最大 `168` 世界；全枠充足時合計最大 `9,481` 世界）を単スレッド逆順で独立再実行し、**97 ドナーを含む実行された全独立世界のキー集合・件数・各世界の結果ダイジェストが正順と 100% ビット一致すること** を検証・記録する（正当なバンク不足・絶滅による発芽数減自体は `INVALID` としない）。
4. **必須診断出力（`out/s95_1.out` および結果報告書）**:
   - 系統別 `spores_paid`・`centroid_track_rate`・生存歩数・再評価個体数 `n_ind`・最終平均辺数・視野辺／`ctl_retract` 保有率・`YOKED-2D` 分布＆残存相関監査・`s_intero == 1` 割合・代表獲得回路。
   - **中間世代チェックポイント（`g = 0, 16, 32, 48, 64, 80, 95`）**: 平均辺数・`b_const -> ctl_d` 残存辺数・視野直接辺 `s_d -> ctl_d` 保有数・`ctl_retract` 保有率・`centroid_track_rate`（`g = 95` 平均辺数が `5..11` に留まる場合の反証記録含む）。
   - **変異 3 区分計数（`(seed, arm)` 別・全 4 腕出力、`NOMUT` は 0 確認）**:
     1. 変異試行数（胞子決済確定イベント数＝`emit_seq` 単位；port 境界先送りによる同一 `emit_seq` 再抽選は重複計上せず、別途 `port_deferred_count` として独立出力）
     2. 支払済み変異胞子数（`DEL` / `ADD` 別）
     3. 次世代へ発芽採択された変異個体数（`g = 1..G-1` 累計）
   - **`E2c` 詳細および共通通過数**: `|T_unique(k)|`・方向別歩数 `(n_E, n_W, n_S, n_N)`・`n_contrib_ind(k)`・`(flip_pooled, delta_pooled)`・`(flip_ind_mean, delta_ind_mean)`（`|T_unique| == 0` 時は `NA [zero_unique_steps]`）・`n_joint_causal`・`n_joint_all`。
