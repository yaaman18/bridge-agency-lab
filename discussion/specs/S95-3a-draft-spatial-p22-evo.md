# S95-3a 仕様書（r1・S-R Round 1 全指摘統合版）: Phase 2 P2-2 主連結成分保存並進 × 純連続重み進化（`CONT_LIN30`, `n_cost = 6`, 可塑性なし）

- **実験 ID**: `S95-3a`（Phase 2 第 5 実験・`main` 純粋進化ライン）
- **改訂履歴**:
  - **r0**（2026-12-08、`neon-lab` 初稿）
  - **r1**（2026-12-08、S-R Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261208-185156-medium.json` S1〜S4 `REVISE`, `BLOCK 0`］・`codex-lab`［`.codex-turns/20261208-185155-medium.jsonl` S1 `ACCEPT`, S2/S4 `REVISE`, S3 `BLOCK`］の全指摘および S3 BLOCK を完全解消）：
    1. **S1 / S4 実行枠数・ドナー再開別建て整合**: 代表 1 系統の最大実行枠数を正確に **`6,473`**（`4×64×24 + 65 + (9+1)×24 + 24`）、16 系統本走最大 **`103,568`**・代表逆順込み総計最大 **`110,041` 実行枠** へ統一し、ドナー死亡再開により生成される追加世界（`1 + restarts` 世界/ドナー）は実行枠とは別建てで件数・台帳照合する旨を仕様書・`predictions.toml` 双方に明記。
    2. **S2 発芽規則・剰余非復元抽出・`spore_id`・`r_move` の完全一義化**: ①未定義名称 `SC.germinate_world!` を撤廃し、凍結済み `SC.SporeRec`・`SC.site`・`P22Buf`（`EROSION_P22 = 0.02`）に基づく発芽関数 `germinate_p22!(buf, rec; anchor = (12, 12))` および `verify_germination` の規則を直接定義；②`UInt32 % length(rem)` の呼称を「剰余による非復元抽出」へ改め、`reeval_pick` にも添字算式と `deleteat!(rem, k)` 除去順を明記；③`spore_id` は三つ組 `(emitted_gen, parent_slot, emit_seq)` と同一（通し番号禁止）と明記；④移動率比 `r_move(k)`（およびコマンド率）を系統 `k` の全再評価個体合算 `moves / steps` の比として一義化。
    3. **S3 BLOCK 解消（両プローブ NC と全 16 系統物理絶滅時の完全整合）**: ①`NC_PROBE_CONST_W_ZERO` の入力軌跡を必ず存在する Gen 0 `P22_LIVE_NOMUT`（全 16 系統 × 24 スロット）一本へ固定（空標本 `n == 0` や `flip/delta != 0` は常に `INVALID`）；②`NC_PROBE_LIVE_EQ_BASE` は非絶滅系統が 1 つ以上あれば `REEVAL_LIVE` 全適格歩頭で `N_live_total > 0 ∧ diff == 0` を厳格強制（`N_live_total == 0` または `diff >= 1` で即 `INVALID`）、全 16 系統が物理絶滅（`expected_len == 0`）の場合に限り `REEVAL_LIVE` 0 歩（`all_16_extinct`）を開示した上で Gen 0 `P22_LIVE_MUT`（16 系統 × 24 スロット）の実軌跡で `n_gen0 > 0 ∧ diff == 0` を検証し、`E0` 偽失敗による `HOLD` 隠蔽を封鎖；③両プローブ NC を通した総合判定（全 16 系統 `:extinct` → `E0 PASS`・`HOLD_NO_SPATIAL_GAIN`、非絶滅ありで `N_live_total == 0` → `INVALID` 等）を `NC-S18` へ追加。
    4. **S4 出力書式厳密化・逆順照合拡張**: ①`out/neg_controls.out` を「空でない行がちょうど 23 行（先頭 22 行が厳密書式の全 22 NC 各 1 回＋23 行目が `ALL_22_NC_PASS`、その他の非空行は一切拒否）」へ厳密化；②代表 `956001` 逆順決定性の 0 不一致照合対象へ、各世代 `bank_g` 内容ダイジェスト（`spore_id, rec, W_child, mutated, row, n_cost`）・プローブ `(n_j, nflip_j, dsum_j)`・系統評価量 `S_cond`・ドナー再開別建て世界件数を追加明記。
- **根拠設計書・承認・前段 dev 実証**:
  - 合流設計図: `discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md`（r2.1・3 者合意）
  - 設計書: `discussion/notes/D-S95-3a-SPATIAL-P22-EVO.md`（r1.1・sha `65bc10abee631332e341a3ec1539a2912bf370d9963a959ebc39177e50b2d41e`）
  - 承認記録: `discussion/decisions-log.md` `#101`（承認票 `S95-3a-1`〜`S95-3a-5`、`discussion/user-decisions.md` 2026-12-08）
  - 前段 dev 実証: `experiments/freeze-s95-3a-dev.txt`（3/3 `OK`、既存 18 凍結含む 51/51 `OK`）、`experiments/s95_3a_spatial_p22_evo/dev_log.md`（未消費予備 4 種子 `959605..959608` 1 回限り実行・**`verdict = PROCEED_SPEC`**、`out/dev_check.out` sha `e3839805a1c8fe85f30733f292652ad886fd184ba1bd520c5f6f0d64d3343994`）
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/*.lean`（`formal/SpatialMoveConserved.lean` 含む）・現行系列 **全 19 既存凍結ファイル（51 件）**・`experiments/s92_common/`・`experiments/s95_0`〜`s95_3` 全ファイル・凍結済み `experiments/s95_3a_spatial_p22_evo/{dev_predictions.toml, s95_3a_core.jl, dev_check.jl}`・未使用主列種子（`1600–1617`, `2860–2899`）・既消費および温存済み過去種子（`S95-3` dev `959601..959604`, 合成 `959989` 含む）は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §1 目的・問い・事後選定パラメータの誠実開示・射程限定

1. **前段事実の継承**:
   - `S95-3`（P2-2 保存並進＋可塑性）で `formal/SpatialMoveConserved.lean` の 5 定理（`sorry` ゼロ・標準公理のみ）・`port_mapping_contract_p22.toml`・`species_aue_2d_p22.toml`・`s95_3_core.jl` を凍結し、P2-2 移動機構差のみで同一厳格環境下の P2-1 より `+662` 胞子（7.43 倍）高いヘッドルームを確認した（一方 `S95-3` dev 自体は可塑性摂動腕 `W_ZERO_C8_LIVE` の `D1` 失敗で `STOP_REDESIGN`）。
   - これを受けた独立試験 `S95-3a` dev（未消費予備 4 種子 `959605..959608`、`freeze-s95-3a-dev.txt` 凍結後 1 回限り実行）は **`verdict = PROCEED_SPEC`**（事前予測 4/4 HIT）：`D0 PASS`（保存則最大誤差 `3.824e-10 < 1e-9`）、`D1 PASS`（`W_ZERO_C6` `[71, 8, 68, 55] = 202`, `4/4` 非空）、`D2 PASS`（`REF_C6` 4/4 全 1,000 歩完走 `S_ref = 789, T_ref = 4,000` vs `NOCTL_C4 [102, 534]`・`OFF_C6 [202, 1385]`・`YOKED2D_C6 / YOKEDMOVE_C6 [53, 408]` 全 4 対照 `S 4/4, T 4/4` 全勝）。
2. **事後選定パラメータの誠実開示**:
   - `N_COST_CONT = 6` および `p_mut = 0.25`（`(u >> 30) == 0`）は旧 `S95-3` dev 観測後に選定した事前固定値であり、`p_mut = 0.50` だった `S95-2` との直接比較は行わない。また本試験は未消費予備 `959605..959608` が保護する新規独立試験であり、旧 `S95-3` の `STOP_REDESIGN` 判定を上書きしない。
3. **本試験 `S95-3a` が問うこと（純粋進化 4 腕・可塑性なし・外付け強化報酬ゼロ）**:
   - 凍結済み P2-2 物理＋厳格環境（`EROSION_P22 = 0.02`, `INIT_OFFSET_P22 = 1`, 主連結成分保存並進 `MOVE_COST_CELL = 1/256`）および `CONT_LIN30`（`W_0 = 0`, 固定課金 `N_COST_CONT = 6`, `p_mut = 0.25`, 1 出力行 6 成分 Irwin-Hall 4 変数和摂動, `G = 64, N_POP = 24, N_REEVAL = 24`, 可塑性 `:off`）のもとで、16 新規評価系統（`956001..956016`）が **受動成長・無視覚・独立視野・自己方策開ループ移動・純制御対照をすべて上回る de novo 2D 空間並進追従（前提 2 関門 `E0, E1` ＋ 9 評価関門 `E2a..E2d, E3a..E3b, E4a..E4c` 全成立）** を達成するか。
4. **射程限定・非誇張規律**:
   - 主 3 因果関門（`E2a, E2b, E2c`）のいずれか 1 つでも欠ければ `HOLD_NO_SPATIAL_GAIN`、9 評価関門のいずれか 1 つでも欠ければ該当 `STAGE_PARTIAL_HOLD` とし Phase 3 へ進まない。
   - 陰性結果が反証できる射程は **「指定の P2-2 物理・表現（`CONT_LIN30`, `n_cost = 6`, 可塑性なし）・変異則（`p_mut = 0.25`, 1 行 Irwin-Hall）・世代数（`G = 64`）での de novo 獲得まで」** に厳密限定する。
   - `PHASE2_SPATIAL_PASS` 成立時でも同一系統同時成立数 `n_joint_causal < 12/16` なら集団レベル個別成立へ結論を厳密限定する。`phenomenal_claim = :not_certified` 固定。

---

## §2 不変参照（21 ファイル）・4 継ぎ目契約・全 20 凍結ファイル（53 件）・種子体系

1. **不変参照 `[unchanged_refs]`（21 ファイル、全 64 桁 SHA-256 を `GS-0` および本番冒頭で実測照合）**:
   - `core/matter.jl` = `00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca`
   - `core/jsmath.jl` = `65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1`
   - `rust/onelife-trm/src/spec.rs` = `cca8c1d3e291cee2994e9253dc7d02a348663fa4a94374360e36df7979df374e`
   - `rust/onelife-trm/src/bed.rs` = `679c4a2b1ca800bab4b561dcdf608c5ebfe90823489fdfb62eeba2f8ba72235e`
   - `experiments/s92_common/spore_bed_common.jl` = `9094d2b895db287a11680d8f39733520b3731df9fd1a72a4d588ab33bd118c8c`
   - `experiments/s92_common/nc_common.jl` = `ca5814951c88358b5a5e6a34cd7fc17a1ab3aca804011cd8252e657ba6be2098`
   - `experiments/s95_0_spatial_2d/s95_0_core.jl` = `a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db`
   - `experiments/s95_0_spatial_2d/port_mapping_contract.toml` = `c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee`
   - `experiments/s95_0_spatial_2d/species_aue_2d.toml` = `1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a`
   - `experiments/s95_2_spatial_cont/s95_2_core.jl` = `82f13606a0476c81b11a9994c8ec53f817ba6701f8e067fcaf94920a04beb8e9`
   - `experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml` = `2260cd702f6093c1578e26bbee6adc79b0e1bbd005bdbe1c79eba00e0ef3696b`
   - `experiments/s95_2b_lifetime_plasticity/s95_2b_core.jl` = `f5b3e4f74147833405c82fb3458ac11c571241ce4de98303c7b8c7b43261ab29`
   - `experiments/s95_2b_lifetime_plasticity/species_aue_2d_p2b_plast.toml` = `d6e521f1f1e01e5dfac0a7be4879197327d4f392b77f92b1a4078779ca21ab33`
   - `formal/SpatialMoveConserved.lean` = `50bc5e572f75937d144ecb195402dad8f268a30e5aadefa8a3a148ee3f234bca`
   - `experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml` = `9435f039fea583e0883d2a14dc512a9af654fe19db29b9890d96fa4e2e34ebf4`
   - `experiments/s95_3_spatial_p22/species_aue_2d_p22.toml` = `d65b93452bed96a4cf7a06ad62db6b352e4fe2fa0c109270c454c7c082d194b8`
   - `experiments/s95_3_spatial_p22/s95_3_core.jl` = `3cfd250ac1383398a6d053f24b560e14c33a1ea2ce84f7cfb217d081129a3108`
   - `experiments/s95_3a_spatial_p22_evo/dev_predictions.toml` = `378bc3f24865a642c1c24471de7641ef6381ffb1545ece143164050a0ed7e0ba`
   - `experiments/s95_3a_spatial_p22_evo/s95_3a_core.jl` = `8fff35c3752bfdd80bc6720a45adc68408af96b8bb34651a5c98824f0961f8be`
   - `experiments/s95_3a_spatial_p22_evo/dev_check.jl` = `7b07c7744aea404832013a2c3a77076beda661403424cd750dca8e484855c15e`
   - `discussion/notes/D-S95-3a-SPATIAL-P22-EVO.md` = `65bc10abee631332e341a3ec1539a2912bf370d9963a959ebc39177e50b2d41e`
2. **4 継ぎ目契約の起動時検証**:
   - **(1) `species_spec`**: `S953aCore.verify_contracts!()` により 13 不変ファイル＋`species_aue_2d_p22.toml`（`species_id == "AUE-2D-Spatial-P22-MoveConserved"`, `allowed_organ_types` に `"spatial_p22_cont_lin30"` 含有, `spec_version == "0.4.0"`, `derived_from_sha256` 一致）を照合。
   - **(2) `Port`**: `port_mapping_contract_p22.toml`（`mapping_spec_hash == 9435f039...`, `ctl_mapping_p22` 11 項目完全一致, 歩頭 `binary_0_1` 値域検証）。
   - **(3) `Ledger`**: 全独立世界（進化・ドナー［開始＋死亡再開後の各世界］・再評価すべて実走直接観測）の毎歩保存則 `< 1e-9`・2400-bit MPFR 移動/胞子全決済・外部資本台帳 2 層検証・終了 3 区分（完走・物理絶滅・例外 `INVALID`）。
   - **(4) `step(state, in, budget)`**: `eval_lin30`（30 積和 `<= 10000 ops/step`, `plast_mode = :off`）→ `ctl_to_vel` → `SC.step!(w, sources, SC.NOCTL)` → `move_main_comp_conserved!` → `SC.kc_upkeep!(w, n_cost)` → `SC.try_spore!`。
3. **全 20 凍結ファイル（53 件）完全照合（`GS-0` および本番冒頭）**:
   - 現行系列 **全 19 既存凍結ファイル（51 件）**（`S953aCore.verify_existing_freezes!()` 18 本・48 件 ＋ `experiments/freeze-s95-3a-dev.txt` 厳密 3 行）に加え、新設 **`experiments/freeze-s95-3a.txt`**（厳密 2 行：`experiments/s95_3a_spatial_p22_evo/predictions.toml`・`discussion/specs/S95-3a-draft-spatial-p22-evo.md`）の **全 20 本・53 件** すべてを SHA-256 実測照合する（1 行でも不一致・欠損・余剰があれば即停止）。
   - （注：設計書 `D-S95-3a-SPATIAL-P22-EVO.md` 起草時点は `freeze-s95-3a-dev.txt` 凍結前のため既存 18 本＋新 1 本＝19 本と記していたが、承認 `#101` に従い dev 凍結 `freeze-s95-3a-dev.txt` 3 行と本試験凍結 `freeze-s95-3a.txt` 2 行を分離凍結するため、本試験時点の総凍結数は **20 ファイル・53 エントリ** となる。）
4. **新規消費種子と `seed_guard`（ホワイトリスト＋禁止区間明示列挙）**:
   - **本番評価種子（16 系統、1 回限り消費）**: `956001..956016`（代表逆順対象：`956001`）
   - **`smoke`・負対照専用合成種子**: `959988`
   - **明示拒否区間（コード内 `seed_guard` で明示禁止＋ホワイトリスト外も全拒否）**:
     - 未使用主列：`1600..1617`, `2860..2899`
     - `S92-0..6`：`920001..920024`, `921001..921024`, `921101..921148`, `922001..922024`, `923001..923024`, `924001..924024`, `925001..925024`, `926001..926024`, `929101..929608`
     - `S95-0`：`950001..950024`, `959001..959008`, `959999`
     - `S95-1`：`951001..951024`, `959101..959108`, `959998`
     - `S95-2`：`952001..952024`, `959201..959208`, `959996..959997`
     - `S95-2b`：`953001..953024`, `959301..959308`, `959994..959995`
     - `S95-3` / `S95-3a` 非本番区画：消費済み dev `959601..959604`（`S95-3`）・`959605..959608`（`S95-3a`）、消費済み合成 `959989`、評価余白 `956017..956024`
   - **独自ハッシュタグ 8 種**: `"S95-3a:donor_patch_dir"`, `"S95-3a:yoked_shift"`, `"S95-3a:mut_gate"`, `"S95-3a:mut_row"`, `"S95-3a:mut_val"`, `"S95-3a:pick"`, `"S95-3a:reeval_pick"`（本番使用 7 種）、`"S95-3a:dev_diag"`（dev 専用）。本環境パッチ方向のみ `"S95-0:patch_dir"` を `make_env_p22` 経由で無変更継承。

---

## §3 物理環境・`CONT_LIN30 (P2-2)`・発芽規則・多世代進化 4 腕・独立ドナー・9 再評価条件

1. **物理・課金・変異・決済・発芽規則**:
   - 凍結済み `experiments/s95_3a_spatial_p22_evo/s95_3a_core.jl`（`8fff35c3...`）を無変更 `include` する。
   - **行列配置**: `W::NTuple{30, Int16}`、行優先 `lin_idx(o, j) = (o - 1) * 6 + j`（行 `o = 1..5`: `ctl_E, ctl_W, ctl_S, ctl_N, ctl_5 [brake]`；列 `j = 1..6`: `s_E, s_W, s_S, s_N, s_intero, 1 [bias]`）。
   - **固定課金**: 進化 4 腕・`REEVAL_LIVE/OFF/YOKED_2D/YOKED_MOVE/ZERO_C6`・`EVOLVED_OFF/YOKED/NOMUT`・補助 `EVOLVED_OFF_IN_LIVE` はすべて **`N_COST_CONT = 6`**。**`REEVAL_NOCTL_C4`** のみ `W = W_ZERO, n_cost = 4`（`ctl_to_vel == (0,0)`、`SC.step!` へ `SC.NOCTL` 渡し、P2-2 契約どおり `CIRCUIT_NOCTL (n_cost=4)` と全歩ビット一致）。可塑性は全腕・全再評価で **`plast_mode = :off`**。
   - **胞子切出し・2400-bit 決済・変異確定**: 1 歩あたり胞子切出し上限は最大 1 回試行・最大 1 個まで。`port_exact` 先送り時は `port_deferred_count` を加算し `emit_seq` は進めない。2400-bit MPFR 決済確定時（1 始まり連番 `emit_seq` 確定時）に親の `(seed, 親世代 g ∈ 0..G-1, 親スロット slot ∈ 1..N_POP, emit_seq)` を用いて：
     - `is_mut == false`: `(W_parent, false, 0)`
     - `is_mut == true`: `S953aCore.mutate_lin30_3a(W_parent, seed, g, slot, emit_seq; force = false)`（`(u_gate >> 30) == 0` なら 1 行 6 成分 Irwin-Hall 4 変数和摂動、`p_mut = 0.25`）。
   - **発芽規則（一義定義：`germinate_p22!` および `verify_germination`）**:
     - `s95_3a_run.jl` 内に定義する `germinate_p22!(buf::SC.SimBuf, rec::SC.SporeRec; anchor = (12, 12))` を単一の発芽正本とする（`buf` は `P22Buf()` であり `buf.w.p.EROSION === EROSION_P22 == 0.02` を保持する）。
     - 発芽手順：①`w.A .= 0.0; w.B .= 0.0; w.C .= 0x00`、②`w.port.reservoir = SC.RESERVOIR (2000.0); w.port.inflow = 0.0; w.port.outflow = 0.0; w.t = 0; w.born = 0; w.died = 0`、③`k = 1..3` について相対座標 `dx, dy = rec.cell_rel[k]` からトーラス座標 **`i_k = SC.site(anchor[1] + dx, anchor[2] + dy)`**（`mod(y, 24) * 24 + mod(x, 24) + 1`）を算出し、`w.B[i_k] = rec.cell_B[k]; w.C[i_k] = 0x01` を配置する。
     - `verify_germination(w, rec; anchor = (12, 12))` により ①3 サイトの一意性、②全 576 サイトの `w.A[i] === 0.0`、③配置 3 サイトの `C == 0x01 ∧ B === rec.cell_B[k]` と他 573 サイトの `C == 0x00 ∧ B === 0.0`、④`port`・`t, born, died`・`w.p.EROSION === 0.02` を厳密検証する（`NC-S15`・`NC-S16` の直接基準）。
   - **外部資本台帳 2 層防御（進化・再評価・ドナー全世界実走直接観測）**:
     - 全独立世界（ドナーの開始＋死亡再開後の各世界を含む：1 ドナーあたり `1 + restarts` 世界）について、毎歩最大保存則誤差 `< 1e-9`、Gen 0 / ドナー初期世界の初期総量 `|total - bf(RESERVOIR)| < 4 * eps(RESERVOIR)`、発芽世界の記録台帳総量 `bf(RESERVOIR) + SC.exsum(rec.cell_B)` と実世界 2400-bit 厳密総量の完全一致を実走時に直接検証する。
2. **4 進化腕・`GS-3`・`SporeRegistry`（本番 `G = 64`, `smoke` `G = 4`, `N_POP = 24`）**:
   - 4 腕：`P22_LIVE_MUT`（自己視野, `p_mut = 0.25`）、`P22_OFF_MUT`（視野 `(0,0,0,0)`, `p_mut = 0.25`）、`P22_YOKED_MUT`（独立ドナー視野シフト, `p_mut = 0.25`）、`P22_LIVE_NOMUT`（自己視野, 無変異 `W_0 = 0`）。全腕 `W_0 = 0, n_cost = 6`, 自己 `s_intero` 維持。
   - **系統自己完結視野ドナー（世代 `g = 0..G` 各 1 本）**: `S953aCore.build_vision_donor_p22(seed, g; buf = ...)`（独立環境 `make_donor_env_p22(seed, g)`［タグ `"S95-3a:donor_patch_dir"`］上で `W_REF_TRACK_P22, n_cost = 6, :live, :off, donor = true` を 1,000 歩走行；実走直接観測で全 `1 + restarts` 世界の台帳・保存則を検証）。シフトは `S953aCore.yoked_shift_3a(seed, g, slot)`（`[250, 750]`）。
   - **`GS-3`（Gen 0 同一性）**: `g = 0` の全 4 腕は `W_0 = 0` の同一物理軌跡を辿り、`owner_arm` を除いた胞子内容 `(spore_id, emitted_gen, parent_slot, emit_seq, rec, W_child, mutated, mutated_row, n_cost)` は変異 3 腕 `bank_0` 間で 100% 完全一致する（`P22_LIVE_NOMUT` とは `W_child = W_0, mutated = false, row = 0` のみ異なり物理フィールド完全一致）。
   - **`SporeRegistry` と世代交代（剰余による非復元抽出）**:
     - 各胞子の識別子 **`spore_id`** は三つ組 **`(emitted_gen, parent_slot, emit_seq)`** と厳密に同一とし（通し番号は用いない）、所有者 `(owner_seed, owner_arm)` を付与して登録する。
     - `g >= 1` 発芽時は `bank_{g-1}` を `spore_id = (emitted_gen, parent_slot, emit_seq)` 昇順に整列した作業配列 `rem` に対し、`slot = 1..min(N_POP, length(bank_{g-1}))` の順に `k = Int(SC.derive_u32("S95-3a:pick", seed, g, slot) % UInt32(length(rem))) + 1` を選び `deleteat!(rem, k)` で取り出す **剰余による非復元抽出**（親別均等化なし、1 回消費、`retire!` 墓石管理）を行う。
3. **独立再評価 9 主条件 ＋ 1 補助診断条件（`g_reeval = G`, `bank_{G-1}`, `NOMUT`, 最大 `N_REEVAL = 24` 個体）**:
   - 各元腕 `(seed, arm_src)` の `bank_{G-1}` を `spore_id = (emitted_gen, parent_slot, emit_seq)` 昇順に整列した作業配列 `rem` に対し、`slot = 1..min(N_REEVAL, length(bank_{G-1}))` の順に **`k = Int(SC.derive_u32("S95-3a:reeval_pick", seed, arm_src, g_reeval, slot) % UInt32(length(rem))) + 1`** を取り出して **`deleteat!(rem, k)`** で除去する **剰余による非復元抽出** を 1 回だけ行い、`SporeRegistry` 消費検証を経て `expected_snap(seed, arm_src)`（期待長 `expected_len = min(N_REEVAL, length(bank_{G-1}))`）を確定する。全再評価条件の入口で `length(snap) == expected_len` と全要素順序一致（`seed, arm_src, G-1, slot == k, same_spore`）を厳密検証する。
   - **主 9 条件（同一 `seed` で本環境 `make_env_p22(seed, g_reeval)`・視野ドナー `build_vision_donor_p22(seed, g_reeval)`・スロットシフト `yoked_shift_3a(seed, g_reeval, slot)` 共有）**:
     - `snap(seed, "P22_LIVE_MUT")` へ 6 条件：
       1. **`REEVAL_LIVE`**（自己視野, `c = 6`, プローブ同時測定）
       2. **`REEVAL_OFF`**（視野 `(0,0,0,0)`, `c = 6`）
       3. **`REEVAL_YOKED_2D`**（視野ドナーシフト, `c = 6`）
       4. **`REEVAL_YOKED_MOVE`**（自己方策開ループ再生：`snap[slot]` の個体 `W_i` 自身を `build_self_move_donor_p22(seed, g_reeval, W_i; n_cost = 6)` で 1,000 歩走行［実走直接観測で全 `1 + restarts` 世界の台帳・保存則検証］して得た `vel` を `shifted_vel(vel, yoked_shift_3a(seed, g_reeval, slot))` で本環境・同一進化初期身体上へ `move_override_seq` 再生、支払い・衝突・2400-bit 検証は受け手身体上、`c = 6`）
       5. **`REEVAL_ZERO_C6`**（`W = W_ZERO`, `c = 6`）
       6. **`REEVAL_NOCTL_C4`**（`W = W_ZERO`, `c = 4`［`CIRCUIT_NOCTL` 等価］）
     - 対照進化腕へ 3 条件：
       7. **`EVOLVED_OFF`**（`snap(seed, "P22_OFF_MUT")`, 視野 `(0,0,0,0)`, `c = 6`）
       8. **`EVOLVED_YOKED`**（`snap(seed, "P22_YOKED_MUT")`, 視野ドナーシフト, `c = 6`）
       9. **`EVOLVED_NOMUT`**（`snap(seed, "P22_LIVE_NOMUT")`, 自己視野, `c = 6`）
   - **補助記述診断 1 条件（ゲート外）**:
     - **`EVOLVED_OFF_IN_LIVE`**（`snap(seed, "P22_OFF_MUT")` を自己視野 `:live`, `c = 6` で評価）。
   - **重複対照の誠実開示**: `EVOLVED_NOMUT` と `REEVAL_ZERO_C6` は初期身体集合が異なるが制御方策・費用としては同一 `W = 0, n_cost = 6`（同一 `W = 0` 方策の重複を除く関門数としては 8 種）。
   - **`REEVAL_YOKED_MOVE` 必須開示と移動率比 `[0.8, 1.25]` 感度集計（ゲート外・系統合算定義）**:
     - 系統 `k` の全再評価個体 `j = 1..expected_len(k)` の合算値として `steps_live(k) = Σ_j steps_live(k, j)`, `cmd_live(k) = Σ_j cmd_live(k, j)`, `moves_live(k) = Σ_j moves_live(k, j)`（`REEVAL_YOKED_MOVE` も同様の `steps_ym(k), cmd_ym(k), moves_ym(k)`）を定義する。
     - コマンド率は `cmd / steps`、実移動率は `rate_live(k) = moves_live(k) / steps_live(k)`, `rate_ym(k) = moves_ym(k) / steps_ym(k)`（いずれも系統合算）。
     - 系統ごとに ①自己移動ドナー `expected_len(k)` 個体の総死亡再開回数・`restarts >= 1` 個体数、②両区間のコマンド率・実移動率・L1 分布・L1 差を開示する。
     - `steps_live(k) == 0 ∨ steps_ym(k) == 0 ∨ moves_live(k) == 0` の系統は **`NA [zero_rate_or_steps]`** として `[0.8, 1.25]` 感度集計から除外し、除外件数・内訳を明記する。それ以外の系統について **`r_move(k) = rate_ym(k) / rate_live(k)`** を算出し、`0.8 <= r_move(k) <= 1.25` を満たす系統集合に限定した `E2d` 補助感度集計（勝数・中央値差・参考 Wilcoxon p）を併記する。

---

## §4 系統評価量・統計検定・P2-2 プローブ `E2c`・プローブ NC 2 種・全 11 関門・7 区分総合ゲート・副予測

1. **系統評価量 `S_cond(k)` と対比較 3 要件（IUT 構成）**:
   - 全 8 対比較（`E2a, E2b, E2d, E3a, E3b, E4a, E4b, E4c`）の評価量は、当該再評価条件 `cond` で選択された `expected_len(k)` 個体（`0..24`）の合計支払済み胞子数 **`S_cond(k) = Σ_{j=1}^{expected_len(k)} spores_paid(k, j)`**（空バンク `expected_len(k) == 0` 時は `S_cond(k) = 0`）とする（記述参考値として `expected_len(k) >= 1` 時の 1 個体平均 `S_cond(k) / expected_len(k)` も併記）。
   - 物理絶滅＝`0`、例外/欠測＝`INVALID`。16 系統対差 `d_k = S_A(k) - S_B(k)` で ①`count(d_k > 0) >= 12`（同値非勝）、②`median(d) > 0`（16 系統の偶数標本中央値 `(d_(8) + d_(9)) / 2 > 0`）、③厳密片側 Wilcoxon（非ゼロ対 `n_nz` の絶対値平均順位・`2^{n_nz}` 全符号列挙、`n_nz == 0` は `p = 1.0`）`p < 0.05` の 3 要件同時成立。
2. **P2-2 軸整合 1 ビット視野反転プローブ（`E2c`、`REEVAL_LIVE` 走行中、厳密 `Rational{BigInt}` 算式）**:
   - 凍結済み `S953aCore.probe_step_p22` / `probe_heads_p22` / `aggregate_probe_p22` を使用（`T_unique(k, j)`：`expected_len` 個体について存命かつ 4 視野ビットのちょうど 1 方向 `d* ∈ {1..4}` のみが `1` である歩頭集合、`n_j = |T_unique(k, j)|`, `N_k = Σ_j n_j`, `I_contrib(k) = {j | n_j >= 1}`, `n_contrib_ind(k) = |I_contrib(k)|`）。
   - 反転評価（`s_{d*}: 1 -> 0`、他 3 視野ビット＆`s_intero` 固定）：`y = ctl_to_vel(eval_lin30(W, inp))`, `y' = ctl_to_vel(eval_lin30(W, inp_flip))`, `flip_step = Int(y' != y)`, `Δp = proj_dir(d*, y') - proj_dir(d*, y)`, `dir_score = sign(-Δp) ∈ {-1, 0, +1}`。
   - **厳密有理数集計（分母＝変化ゼロを含む全 `T_unique` 歩）**:
     - `flip_pooled_q(k) = (Σ nflip_j) // N_k`、`delta_pooled_q(k) = (Σ dsum_j) // N_k`
     - `flip_ind_mean_q(k) = (Σ_{j ∈ I_contrib} (nflip_j // n_j)) // n_contrib_ind`、`delta_ind_mean_q(k) = (Σ_{j ∈ I_contrib} (dsum_j // n_j)) // n_contrib_ind`
     - `N_k == 0` のときは `0.0` 代用せず **`NA [zero_unique_steps]`** と記録し `E2c` 個別不通過。
   - **3 排他分類と `INVALID` 最優先判定**:
     - 各系統 `k = 1..16` を ①`valid`（`N_k >= 200`）、②`:extinct`（`expected_len == 0`）、③`nonextinct_shortfall`（`expected_len >= 1 ∧ N_k < 200`、内訳 `:survival_steps`［全個体合計生存歩頭 `< 200`］または `:vision_nonunique`）へ分類。
     - **`n_nonextinct_shortfall >= 5`**（等価に `n_valid + n_extinct < 12`）のとき最優先で **`INVALID [INSUFFICIENT_PROBE_STEPS]`** を返す。`:extinct` および `n_contrib_ind < 12` は `INVALID` にせず個別不通過（FAIL）として計上する。
     - 系統通過条件：`N_k >= 200 ∧ n_contrib_ind(k) >= 12` ∧ `flip_pooled_q >= 1//4 ∧ delta_pooled_q >= 1//5` ∧ `flip_ind_mean_q >= 1//4 ∧ delta_ind_mean_q >= 1//5`。全 16 系統中 **`>= 12/16` 系統通過** で `E2c` 成立。
   - **プローブ専用実行時 NC 2 種（`E0` の一部・1 件違反で即 `INVALID`、全 16 系統物理絶滅時の一貫規則確定）**:
     1. **`NC_PROBE_LIVE_EQ_BASE`**:
        - `n_extinct < 16`（非絶滅系統が 1 つ以上存在）のとき：全 `REEVAL_LIVE` 適格歩頭（総数 `N_live_total = Σ_k N_k`）について、**`N_live_total > 0` かつ全歩で `y == vel_cmd`（`diff == 0`）** を必須とする（`N_live_total == 0` または `diff >= 1` で即 `INVALID`）。
        - **`n_extinct == 16`（全 16 系統が `bank_{G-1}` 空で物理絶滅）** の場合に限り：`REEVAL_LIVE` 自体に評価個体が存在しないため比較歩数 `0`（`all_16_extinct`）を開示した上で、必ず存在する **Gen 0 の `P22_LIVE_MUT`（全 16 系統 × 24 スロット）の実軌跡** 上で `n_gen0_live > 0 ∧ diff == 0` を実行時検証する（`n_gen0_live == 0` または `diff >= 1` で即 `INVALID`）。これにより、全 16 系統物理絶滅時もプローブ実装の一致検証を 0 歩に落とさず実行しつつ、`E0` 偽失敗で正当な `HOLD_NO_SPATIAL_GAIN`（または `E1` 失敗時 `HOLD_GEN0_COLLAPSE`）を隠蔽しない。
     2. **`NC_PROBE_CONST_W_ZERO`**:
        - 入力軌跡の出どころを、全 16 系統物理絶滅の有無にかかわらず必ず存在する **Gen 0 の `P22_LIVE_NOMUT`（全 16 系統 × 24 スロット）の実軌跡一本** に固定する。
        - 全 `T_unique` 歩頭総数 `n_const_zero` について **`n_const_zero > 0` かつ `flip == 0 ∧ delta_dir == 0`** を必須とする（`n_const_zero == 0` または `flip != 0` または `delta_dir != 0` で即 `INVALID`）。
   - **必須併記診断**: 系統ごとに `N_k`, `n_contrib_ind(k)`, `expected_len - n_contrib_ind(k)`（`n_j == 0` 除外個体数）, `n_j < 200` 個体数, `s_intero = 0/1` 別, 方向 `(E, W, S, N)` 別。
3. **全 11 関門（前提 2 ＋ 評価 9）と 7 区分総合ゲート厳密優先順**:
   - **前提 2 関門**:
     - `E0`: 整合・全独立世界（ドナー［開始＋再開］含む）保存則 `< 1e-9`・2400-bit 移動/胞子全決済・不正 0 課金 `0`・台帳 2 層一致・契約＆全 20 凍結ファイル（53 件）OK・全 22 NC PASS・プローブ NC 2 種 PASS・代表 `956001` 単スレッド逆順決定性 0 不一致。
     - `E1`: `P22_LIVE_MUT` Gen 0 空バンク `< 4/16`（`<= 3/16`）。
   - **9 評価関門（`PHASE2_SPATIAL_PASS` を決定；同一 `W = 0` 重複を除く関門数としては 8 種）**:
     - 主 4 因果：`E2a`（`REEVAL_LIVE > REEVAL_OFF`）、`E2b`（`REEVAL_LIVE > REEVAL_YOKED_2D`）、`E2c`（1 ビット視野反転プローブ `>= 12/16`）、`E2d`（`REEVAL_LIVE > REEVAL_YOKED_MOVE`）
     - 進化腕間 2 関門：`E3a`（`REEVAL_LIVE > EVOLVED_OFF`）、`E3b`（`REEVAL_LIVE > EVOLVED_YOKED`）
     - 突破 3 関門：`E4a`（`REEVAL_LIVE > REEVAL_NOCTL_C4`）、`E4b`（`REEVAL_LIVE > EVOLVED_NOMUT`）、`E4c`（`REEVAL_LIVE > REEVAL_ZERO_C6`）
   - **総合ゲート 7 区分（厳密優先順・排他網羅）**:
     1. **`INVALID`**: `E0` 失敗（プローブ NC 2 種含む）または `n_nonextinct_shortfall >= 5`（他より常に最優先）
     2. **`HOLD_GEN0_COLLAPSE`**: 非 `INVALID` かつ `E1` 失敗
     3. **`PHASE2_SPATIAL_PASS`**: 非 `INVALID` かつ `E1` 通過かつ 9 評価関門全成立
     4. **`STAGE_PARTIAL_HOLD [NOCTL_OR_ZERO_NOT_BEATEN]`**: `E2a..E2d ∧ E3a..E3b` 全成立、かつ `E4a/E4b/E4c` のいずれか未達
     5. **`STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`**: `E2a..E2d` 全成立、かつ `E3a/E3b` のいずれか未達
     6. **`STAGE_PARTIAL_HOLD [MOVE_ONLY_UNPROVEN]`**: `E2a ∧ E2b ∧ E2c` 全成立、かつ `E2d` 未達
     7. **`HOLD_NO_SPATIAL_GAIN`**: `E2a, E2b, E2c` のいずれか未達
4. **副予測 2 件（主 12 ラベルとは別枠の診断予測）**:
   - `n_joint_causal_min = 12`: 同一系統で `E2a (d_k > 0) ∧ E2b (d_k > 0) ∧ E2c (系統通過) ∧ E2d (d_k > 0)` が同時成立する系統数 `n_joint_causal >= 12`（併せて全 9 関門同時成立系統数 `n_joint_all` も報告）。
   - `mean_diag_w_g63_gt_zero = true`: `P22_LIVE_MUT` 最終世代 `g = G - 1`（`63`）の発芽個体集合 `P_k`（`m_k ∈ 0..24`）について、`diag_ind = (W[1,1]+W[2,2]+W[3,3]+W[4,4]) // 4` の系統内平均 `diag_lin(k)` の非絶滅系統 `K_alive` 上均等平均 **`grand_mean_diag_w_g63 > 0`**（厳密有理数；全個体プール平均も併記、`K_alive = ∅` 時は `NA [all_lineages_extinct]` かつ `MISS`）。

---

## §5 全 22 NC 自己完結仕様・`smoke`・環境指紋・排他ロック・代表 `956001` 逆順決定性

### 5.1 負対照 22 本（`neg_controls.jl`, 合成種子 `959988`, 出力書式厳密固定）
- `experiments/s95_3a_spatial_p22_evo/out/neg_controls.out` の機械検証書式を以下で固定する：
  - **ファイル全体の非空行は厳密に 23 行のみ**（その他の非空行・FAIL 行・余剰コメント行が 1 行でもあれば即拒否）：
    - 1〜22 行目：各行が **`^NC-(S(1[0-8]|[1-9])|P22-[1-4])\tPASS\t(.+)$`** に一致し、`NC-S1..NC-S18` および `NC-P22-1..NC-P22-4` の全 22 ID が各ちょうど 1 回ずつ出現する（重複・欠落・余分 ID 禁止）。
    - 23 行目：厳密に **`^ALL_22_NC_PASS$`** の 1 行。

| NC ID | 対象 | 入力・注入異常・検証内容 | 期待判定（`PASS` 条件） |
|---|---|---|---|
| `NC-S1` | `s95_3a_core.jl` / `s95_3_core.jl` 無変更継承・等価性 | 合成 `959988` で `CONT_LIN30`（`W_ZERO`, `W_REF_TRACK_P22`, `c=6`）の `deepcopy` vs `in-place` 全歩一致＋1 bit 改ざん検出；さらに `W_ZERO (c=4)` と `CIRCUIT_NOCTL (c=4)` の P2-2 全 1,000 歩軌跡・ダイジェスト一致 | 無改ざん全一致・`W_ZERO == CIRCUIT_NOCTL` 一致・1 bit 改ざん拒否 |
| `NC-S2` | 2400-bit 胞子決済 | `port +2^-40`・キャリア `cell_B` 改ざん・非辞書順最小 3 セルの 3 種注入（`n_cost = 6` および `4`） | 3 種すべて `SC.verify_settlement` が拒否 |
| `NC-S3` | `SporeRegistry` | 二重発芽・未登録・別腕（4 腕間）・同世代・同腕別 seed・退役世代の不正注入 | 全不正パターン `consume!` が拒否 |
| `NC-S4` | `CONT_LIN30` 境界・clamp・閾値 | 次元異常（29/31 要素）・非 `Lin30` 型・範囲外 `|W| = 1025` 拒否；`±1024` クランプ；`z ∈ {-1, 0, +1}` で `ctl_1..4 = (0,1,1)` / `ctl_5 = (0,0,1)` | 全異常拒否、両端クランプと全閾値境界厳密一致 |
| `NC-S5` | `OFF` 遮断プローブ NC | 遮断前自己視野から `T_unique` 選出→`OFF` 遮断後比較（空標本 `n=0` と差 `>=1` の双方改ざん含む） | 正常時 `n > 0 ∧ diff == 0`；`n=0` と `diff >= 1` 双方拒否 |
| `NC-S6` | Gen 0 `W = 0` プローブ NC（`NC_PROBE_CONST_W_ZERO`） | Gen 0 `P22_LIVE_NOMUT` 実軌跡で `W = 0` を評価（空標本 `n=0` と `flip != 0` / `delta != 0` の改ざん含む） | 正常時 `n > 0 ∧ flip == 0 ∧ delta == 0`；両改ざん拒否 |
| `NC-S7` | `OFF` 遮断経路 | `P22_OFF_MUT` / `REEVAL_OFF` / `EVOLVED_OFF` への自己視野リーク注入 | リーク検出拒否 |
| `NC-S8` | `YOKED-2D` 置換経路 | `P22_YOKED_MUT` / `REEVAL_YOKED_2D` / `EVOLVED_YOKED` への自己視野リーク・`s_intero` 誤置換注入 | 両異常を検出拒否 |
| `NC-S9` | 固定課金 `N_COST_CONT = 6` | `CONT_LIN30` の `KC` 免除・`n_cost = 4` 偽装・`P_EDGE` 減額・重み縮小時の課金変化注入 | 全免除・減額・偽装を検出拒否 |
| `NC-S10` | 保守的 `C_req` ＆ 13 不変契約 | `creq_units(6) = 7` 逸脱注入、および `port_mapping_contract_p22.toml`・`species_aue_2d_p22.toml`（`organ_type` 欠落含む）・13 不変ファイル SHA 改ざん注入 | 全逸脱・全契約偽装を拒否 |
| `NC-S11` | 全 20 凍結・指紋・NC 記録監査 | ①全 20 凍結ファイル（53 件）・`[unchanged_refs]`（21 件）改ざん拒否、②`out/smoke.fingerprint` の環境項目単独改ざんと `smoke.out` 本文単独改ざんを個別拒否、③`check_nc_record` へ全 22 NC 各単独欠落 22 通り・重複 22 通り・全欠落・FAIL 行・余剰非空行（24 行目混入）・書式違反・余分 `NC-P22-5` を注入し全拒否 | 全改ざん・個別改ざん・全欠落・全重複・余剰行・書式違反・余分行を拒否 |
| `NC-S12` | 種子ガード＆排他ロック | `smoke` での評価/dev/予備/消費/過去種子、本番での合成/dev/予備/余白/消費/過去種子拒否；`out/s95_3a.run.lock`（`O_CREAT \| O_EXCL`）既存ロック/既存出力拒否＋8 並行競合 | 不正種子全拒否、8 並行競合で厳密 1 件のみ取得成功 |
| `NC-S13` | `p_mut = 0.25`・拒否サンプリング境界・決定性 | `(u >> 30) == 0` 2 ビット判定境界（`2^30-1` 変異 vs `2^30` 非変異）・`U33_LIMIT`/`U5_LIMIT` 強制境界・各抽選独立 `attempt=0`・非選択 4 行 24 成分不変・`port_deferred` 時 `emit_seq` 非進行・4 腕正逆決定性 | 全強制境界・非選択行不変・4 腕正逆完全一致 |
| `NC-S14` | 厳密 Wilcoxon・絶滅分離・7 区分ゲート優先順 | 既知解析値（同点除外・平均順位・`n_nz=0 -> p=1.0`）＋総合ゲート全 7 区分（`INVALID` 最優先、`E1` 失敗、`PHASE2_SPATIAL_PASS`、`NOCTL_OR_ZERO_NOT_BEATEN`、`EVOL_GAP_UNPROVEN`、`MOVE_ONLY_UNPROVEN`、`HOLD_NO_SPATIAL_GAIN`、`:extinct` 6 系統＋`valid` 10 系統→非 `INVALID`、`nonextinct_shortfall = 5`→`INVALID`） | 全解析値・全 7 区分・絶滅分離・優先順が厳密一致 |
| `NC-S15` | 外部資本台帳 2 層防御 | Gen 0 / `germinate_p22!` 発芽 / ドナー世界の資本に対する `+2^-30` 改ざんおよび許容内 `+2^-44` 改ざん注入 | `+2^-30` は直接比較、`+2^-44` は独立再計算で双方検出拒否 |
| `NC-S16` | 発芽位置・トーラス折り返し（`germinate_p22!`） | `germinate_p22!` の発芽座標ずれおよびトーラス非折り返し誤り注入を `verify_germination` で検出 | 両異常を検出拒否 |
| `NC-S17` | 再評価 9 主条件＋1 補助スナップショット整合 | 全 10 条件への別腕丸ごと交換・末尾 1 件混入・末尾欠落・空置換・`slot != k` 注入 | 全 10 条件・全 5 改ざんを `run_reeval` 入口で拒否 |
| `NC-S18` | `E2c` プローブ全境界・両向き割れ・両プローブ NC 総合判定 | ①`nonextinct_shortfall = 5` (`INVALID`) vs `4`・`:extinct` 非 `INVALID`・`N_k = 199 vs 200`、②`n_contrib_ind = 11`（非 `INVALID` 個別 FAIL）vs `12`、③厳密等号境界 `5*dsum == n / n-1`・`4*nflip == n / n-1`、④両向き割れ（合算 PASS・個体平均 FAIL および逆）、⑤飽和出力不変歩の分母保持・`s_intero` 固定、⑥**両プローブ NC を通した総合判定**：(a) 全 16 系統 `:extinct`（`E1` 通過・Gen 0 両 NC PASS）→ `E0 PASS`・`HOLD_NO_SPATIAL_GAIN`、(b) 非絶滅系統ありで `N_live_total == 0` → `INVALID`、(c) `NC_PROBE_LIVE_EQ_BASE` 差 `>= 1` → `INVALID`、(d) `NC_PROBE_CONST_W_ZERO` 空標本または `flip/delta != 0` → `INVALID` | ①〜⑥すべて期待通り判定・全偽通過拒否 |
| `NC-P22-1` | P2-2 2400-bit 移動改ざん 7 種＆`W_ZERO == P22_NOMUT` | `move_main_comp_conserved!` 2400-bit 移動検証へ 7 種改ざん（`(1,1)->(0,2)` 総額同一配分・記録込み改ざん・Port `+2^-20`・非対象成分・`A` 改ざん・移動元 `C` 未消去・総額 `-2^-20`）注入＋同一初期身体上の `W_ZERO (c=6) == P22_LIVE_NOMUT` 全 1,000 歩ビット一致 | 7 種すべて拒否、同一身体 1,000 歩完全一致 |
| `NC-P22-2` | 独立ドナー環境タグ分離 | `"S95-3a:donor_patch_dir"` ≠ `"S95-0:patch_dir"` 検証、および本環境をドナー環境として混入注入する検出ガード | タグ分離成立、同一環境混入を検出拒否 |
| `NC-P22-3` | `REEVAL_YOKED_MOVE` 自己方策ドナー整合 | 自己移動ドナーへ ①別個体重み注入、②無シフト（`shift = 0`）注入、③受け手身体上の移動物理支払い漏れ（無徴収移動）注入 | 3 種すべて検出拒否 |
| `NC-P22-4` | P2-2 軸整合プローブのブレーキ反映 | 東ビット反転で北進 `(0,-1)`→`ctl_5 = 1` ブレーキ停止 `(0,0)` のとき `flip = 1, dir_score = 0`；同軸正方向応答のみ `dir_score = +1`、逆方向は `-1`（`ctl_5` 無視実装の偽通過を拒否） | ブレーキ反映・直交 0・軸整合 ±1 が厳密一致 |

### 5.2 `smoke`（`GS-0..GS-5`）・`out/smoke.fingerprint` 全 11 キー・本番入口照合
- `smoke`（`--mode smoke`, 合成種子 `959988`, `G = 4`, `g_reeval = 4`）：
  - `GS-0`: 全 20 凍結ファイル（53 件）・`[unchanged_refs]`（21 件）・4 継ぎ目契約照合・`out/neg_controls.out` 厳密 23 非空行（22 NC ＋ `ALL_22_NC_PASS`）検証。
  - `GS-1`: 全独立世界（進化・ドナー［開始＋再開］・再評価）の 2400-bit 移動/胞子全決済・不正 0 課金 `0`・保存則 `< 1e-9`・台帳 2 層一致。
  - `GS-2`: `smoke` 全量での `-t 1` vs `-t 12` 100% ビット一致＋逆順訪問順＆ダイジェスト一致。
  - `GS-3`: Gen 0 4 腕同一軌跡および変異 3 腕 `bank_0`（`owner_arm` 除く全フィールド）完全一致。
  - `GS-4`: `NC_PROBE_LIVE_EQ_BASE`・`NC_PROBE_CONST_W_ZERO`（Gen 0 `P22_LIVE_NOMUT`）・`OFF` プローブ NC の全通過。
  - `GS-5`: 全スロット `250 <= shift <= 750`（`range_ok == true`）かつシフト前後ドナー残存相関 `mean|r| < 0.50` かつ YOKED vs 自己視野相関 `mean|r| < 0.50`。
- **`out/smoke.fingerprint` 保存 11 キーと本番入口照合**:
  - 保存キー：`julia_version`, `arch`, `os`, `s95_3a_run_sha256`, `s95_3a_core_sha256`, `s95_3_core_sha256`, `neg_controls_sha256`, `neg_controls_out_sha256`, `freeze_s95_3a_sha256`, `freeze_s95_3a_dev_sha256`, `smoke_out_sha256`。
  - `--mode run` 冒頭で現実行環境 3 項目および 8 ファイルの実測 SHA-256 を独立再計算し、全 11 キーの完全一致を検証する（1 項目でも不一致なら即停止）。

### 5.3 排他ロック・途中失敗時規則・代表 1 系統 `956001` 単スレッド逆順決定性監査
- **排他ロック**: `--mode run` は `out/s95_3a.run.lock` を `O_CREAT | O_EXCL` で排他取得し、既存ロックまたは既存 `out/s95_3a.out` がある場合は即拒否終了する。`out/s95_3a.run.lock` は正常・異常を問わず **自動削除しない**。
- **代表 1 系統 `956001` 単スレッド逆順決定性監査**:
  - **最大実行枠数（ドナー死亡再開による追加世界は別建て計上）**:
    - 16 系統本走最大 **`103,568` 実行枠**（進化 `16×4×64×24 = 98,304`＋視野ドナー `16×65 = 1,040`＋主 9 再評価 `16×9×24 = 3,456`＋補助 `EVOLVED_OFF_IN_LIVE` `16×24 = 384`＋自己移動ドナー `16×24 = 384`）。
    - 代表 1 系統 `956001` 単スレッド逆順再実行最大 **`6,473` 実行枠**（`4×64×24 + 65 + (9+1)×24 + 24`；本走と合わせ総計最大 **`110,041` 実行枠**）。
    - 各ドナー（視野ドナー・自己移動ドナー）の死亡再開で生成される追加世界（`1 + restarts` 世界/ドナー）は、実行枠とは別建てで `total_donor_worlds` および台帳エントリ件数として記録・照合する。
  - **反転する軸**: ①4 腕順（`reverse(ARMS)`）、②各世代 `g` 内の独立スロット順（`slot = n_ind:-1:1`）、③再評価 10 条件（主 9 ＋補助 1）順および各条件内独立スロット順（`slot = n_ind:-1:1`）、④視野ドナー生成世代順（`g = G:-1:0`）および自己移動ドナー個体順（`slot = expected_len:-1:1`）。
  - **保持する軸**: ①進化世代依存順 `g = 0..G-1`（`sort!(bank; by=spore_id)` 正規化；`spore_id == (emitted_gen, parent_slot, emit_seq)`）、②論理スロット番号 `slot` と各独立乱数タグ。
  - **2 重機械検証**:
    - (a) 記録した実訪問順ログが正順と反転していることの機械確認。
    - (b) 実行された全独立実行枠（最大 `6,473` 枠）およびドナー再開別建て世界件数について、①キー集合・件数、②各世界の `final_digest`・`spores_paid`・`track`・移動統計（`moves, cmd, blocked_collision, blocked_energy, blocked_port, total_units, n_consec_moves, n_rev`）、③各世代 `bank_g` の内容ダイジェスト（全胞子の `spore_id, rec, W_child, mutated, mutated_row, n_cost`）、④`E2c` プローブの個体別 `(n_j, nflip_j, dsum_j)`、⑤全 10 再評価条件の系統評価量 `S_cond` がすべて 0 不一致であることを検証する。決定性実測範囲はこの 1 系統 `956001` に限定する。

### 5.4 必須診断出力
- 中間世代チェックポイント（`g = 0, 8, 16, 32, 48, 63`）：平均 `||W||_1`・対角視野重み平均 `mean_{d=1..4} W[d,d]`（系統均等平均および全個体プール平均）・非対角視野重み絶対値平均・方向バイアス平均 `mean_{d=1..4} W[d,6]`・ブレーキバイアス `W[5,6]`・飽和率（`|W| == 1024`）・`centroid_track_rate`・移動成立率・非移動区間即時逆行率（`N_consec_moves == 0` は `NA [zero_consec_moves]`）。
- `(seed, arm)` 別変異 3 区分計数：①確定決済試行数（`port_deferred_count` 別記）、②変異発生胞子数（行 `1..5` 内訳含む）、③発芽採択変異個体数（`P22_LIVE_NOMUT` は 0 確認）。
- 再評価 9 主条件＋補助 `EVOLVED_OFF_IN_LIVE` の系統別 `S_cond(k)` ＆ 1 個体平均・`REEVAL_YOKED_MOVE` ドナー再開回数／系統合算移動率比 `[0.8, 1.25]` 感度集計（`NA [zero_rate_or_steps]` 除外件数明記）・費用分解（`REEVAL_ZERO_C6 vs REEVAL_NOCTL_C4`、`EVOLVED_NOMUT / REEVAL_NOCTL_C4` 厳密有理数＆小数 4 桁）・`E2c` 全系統詳細・`n_joint_causal` / `n_joint_all`・副予測 `grand_mean_diag_w_g63`。
