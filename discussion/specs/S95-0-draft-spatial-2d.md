# S95-0 仕様書（r1・S-R Round 1 全指摘統合版）: Phase 2 最小 2D 空間種 `AUE-2D`（案 P2-1）における de novo 空間行動進化

- **実験 ID**: `S95-0`（Phase 2 第 1 実験・`main` 純粋進化ライン）
- **改訂履歴**:
  - **r0**（2026-12-05、`neon-lab` 初稿）
  - **r1**（2026-12-05、S-R Round 1 統合：`claude-lab`［`.claude-turns/20261205-195658-medium.json`］・`codex-lab`［`.codex-turns/20261205-195657-medium.jsonl`］の全 BLOCK・REVISE を解消）：
    1. **S1 解消（両者 BLOCK）**: `predictions.toml` `[unchanged_refs]` の `spore_bed_common.jl` SHA-256 を実測 64 桁（`9094d2b895db287a11680d8f39733520b3731df9fd1a72a4d588ab33bd118c8c`）へ訂正（全 9 件 64 桁実測確認済み）。dev 凍結 5 ファイルのうち 3 件は `[unchanged_refs]`、残る 2 件（`dev_check.jl`, `dev_predictions.toml`）は `GS-0` の `freeze-s95-0-dev.txt` 5/5 照合で保護する区分を明記。Gen 0 同一性番号を `GS-3` へ統一。
    2. **S2 解消（codex BLOCK＋両者 REVISE）**: Gen 0 同一性（`GS-3`）を「初回胞子決済前まで全 5 腕一致、全 1,000 歩身体軌跡および `bank_0` 内容（所有者メタデータ除く）は符号付き変異 3 腕で 100% 一致」へ厳密化。各スロット個体は独立した 24×24 世界で走行し未発芽胞子物質は破棄する旨を明記。`S95-0:mut`・`S95-0:pick` の腕非依存（共通乱数による分散低減）意図と、`g_reeval` での `S95-0:reeval_pick` 1 回消費→スナップショット複製方式を固定。
    3. **S3 解消**: 世界単位 `(seed, arm, g, slot)` で初期総物質基準の最大絶対誤差を取り `>= 1e-9` を `INVALID` と明記。`INVALID [INSUFFICIENT_PROBE_STEPS]` は承認 #96 に従い主系統 `SPATIAL_LIVE_MUT` に適用（絶滅由来／生存由来内訳を必須開示、Phase 3 非昇格）する一方、`SPATIAL_REF14_MUT` 側の不足は表現比較 `E_EXPR` のみ判定不能とし主ゲートへ波及させない。`REEVAL_NOCTL`・`EVOLVED_NOMUT` は主ゲート外の記述診断参照と明記。`predictions.toml` へ `R2a..R2c`、`E_EXPR` 区分、および `E2b`/`E3a`/`E3b` の外れる筋書きを追記。
    4. **S4 解消**: 負対照を 18 件（`NC-S1..NC-S18`：`NC-S3` 同腕別 seed 拒否追加＋`NC-S15..NC-S18`［台帳改ざん・発芽位置改ざん・再評価スナップショット不一致・`INSUFFICIENT_PROBE` 境界 11 vs 12］）へ拡充。`GS-1` で正当 0 辺・課金 0 と不正非ゼロ辺・課金 0 の双方分類検査、`smoke`（`G = 4`）での `bank_3`・`g = 4` 再評価 10 条件と E2c プローブ経路確認を明記。
- **根拠設計書・承認**:
  - 合流設計図: `discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md`（r2.1・3 者合意）
  - 設計書: `discussion/notes/D-S95-0-SPATIAL-2D.md`（r1.1・3 者合意、`BLOCK 0`）
  - 承認記録: `discussion/decisions-log.md` #96（承認票 `S95-0-1`〜`S95-0-5`、`discussion/user-decisions.md` 2026-12-05）
  - dev 関門通過記録: `experiments/s95_0_spatial_2d/dev_log.md`（`experiments/freeze-s95-0-dev.txt` 5/5 `OK`、`verdict = PROCEED_SPEC`、`out/dev_check.out` sha `6a41cc20de8f258e9d036c23a956213c96dd0502ad0db832cc1550fe4df206df`）
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/`・全 11 既存凍結ファイル（23 件）・`experiments/freeze-s95-0-dev.txt` 凍結対象 5 ファイル・`experiments/s92_common/`・過去実験ディレクトリ・未使用主列種子（`1600–1617`, `2860–2899`）・既消費種子（`S92-0..6`, `S93-0`, `S94-0` テスト, `S95-0` dev `959001..959004`）は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §1 目的・問い・射程（非誇張規律）

1. **dev 関門（確認済み事実）**: 新規テスト種子 `959001..959004` の 1 回限り dev（`out/dev_check.out`）で、`core/matter.jl` 無変更かつ既存 `Ctl`（`may_divide`＋`bind`, `activity = 1.0`）のみの案 **P2-1** は、`REF_TRACK` `S = 399` 胞子・重心追従率 `0.3538` 対 `NOCTL` `S = 147` 胞子（`36.8%`, `2.714x >= 1.30x`）・重心追従率 `0.0490`（`13.8% < 70%`）、`STATIC_HOLD` `S = 0` で全関門を通過した（`PROCEED_SPEC`）。併せて `s_intero == 1`（`mean_A_pre < 0.09`）は 2D 環境で `< 5%` 張り付き（分離不足）となる事実を確認した（数値無変更・診断記録継続）。
2. **本試験 `S95-0` が問うこと**:
   - 外付け適応度ゼロ・物理的連結 3 セル胞子世代交代・4 方向局所視野 Port 契約（`species_aue_2d.toml`＋`port_mapping_contract.toml`）・Gen 0 視野辺 0 本（`NOCTL` 相当 4 辺）出発のもとで、点変異 `p_mut = 0.40` から **2D 空間追従行動が de novo 進化し、同一最終集団因果関門 3 条件 AND（`E2a: REEVAL_LIVE > REEVAL_OFF` ∧ `E2b: REEVAL_LIVE > REEVAL_YOKED_2D` ∧ `E2c: 1 ビット視野反転介入成立`）および進化腕間 2 条件 AND（`E3a: REEVAL_LIVE > EVOLVED_OFF` ∧ `E3b: REEVAL_LIVE > EVOLVED_YOKED`）を通過するか**。
   - 併せて、符号付き最小 14 ノード表現（`SPATIAL_LIVE_MUT`, `w ∈ {+1, -1}`）と正重みのみ 14 ノード比較基準線（`SPATIAL_REF14_MUT`, `w = +1`）を同予算・同課金・対称再評価（`R2a..R2c`）で比較する。
3. **本試験が問わないこと（射程限定）**:
   - 主 3 条件のいずれか 1 つでも欠けた場合は **`HOLD_NO_SPATIAL_GAIN`** とし Phase 3（TRM 接続）へ進まない。主 3 条件のみ成立・進化腕間未達は **`STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`** とし Phase 3 へ進まない。
   - 符号付き新表現が正重み 14 ノード基準線を対比較 3 要件で上回らない場合（かつ基準線が単独で `R2a ∧ R2b ∧ R2c` を満たす場合）は「優位未検出のため簡素な正重み 14 ノード表現を採る設計判断」に限定する（不要性の証明は主張しない）。
   - Rust 移植・Pi 5 常駐は本仕様の対象外。`phenomenal_claim = :not_certified` 固定。

---

## §2 不変参照・新規消費種子・非接触境界

1. **不変参照と dev 凍結保護の区分**:
   - **`predictions.toml` `[unchanged_refs]`（9 ファイル、全 64 桁 SHA-256 を実行前自動照合）**:
     - `core/matter.jl`, `core/jsmath.jl`, `rust/onelife-trm/src/spec.rs`, `rust/onelife-trm/src/bed.rs`, `experiments/s92_common/spore_bed_common.jl`, `experiments/s92_common/nc_common.jl`, `experiments/s95_0_spatial_2d/s95_0_core.jl`, `experiments/s95_0_spatial_2d/port_mapping_contract.toml`, `experiments/s95_0_spatial_2d/species_aue_2d.toml`。
   - **dev 凍結残余 2 ファイルの保護**: `experiments/freeze-s95-0-dev.txt` の全 5 行（上記 3 ファイル＋`dev_check.jl`＋`dev_predictions.toml`）を `GS-0` および本番冒頭で 5/5 照合し完全不変を保証する。
   - `s95_0_run.jl` と `neg_controls.jl` は凍結済み `experiments/s95_0_spatial_2d/s95_0_core.jl` を **1 バイトも変更せず `include`** する。
2. **新規消費種子（`main`・`AUE-1st` 両ブランチ衝突 0 確認済み）**:
   - **本番評価種子（16 系統、1 回限り消費・再利用禁止）**: `950001..950016`（代表逆順決定性対象：`950001, 950002`）
   - **評価余白（未使用温存）**: `950017..950024`
   - **既消費 dev 種子（本試験では本番・smoke とも非使用）**: `959001..959004`（予備 `959005..959008` 未使用温存）
   - **`smoke` 専用合成種子**: `959999`（`G = 4` 短縮ラン、予備テスト種子・評価種子を一切消費しない）。

---

## §3 物理環境・Port・14 ノード `U_63` 回路・多世代胞子決済

1. **物理環境・Port・P2-1 `Ctl`・毎歩 `KC` 課金**:
   - 凍結済み `s95_0_core.jl`（`a169a87b...`）の定数・演算（`RESERVOIR = 2000.0`, `T_GEN = 1000`, `T_SEG = 250`, `T_MOVE = 20`, `PATCH_SRC_SCALE = 1.5`, `INIT_OFFSET = 2`, `R_SENSE = 6`, `INTERO_THETA_A = 0.09`, `KC_LIFE = 0.002`, `P_EDGE = 1/128`, `K_CELLS = 3`, `K_REM_MIN = 4`, `BIGPREC = 2400`, 解釈 i1〜i4）を無変更継承する。
   - **個体ごとの独立世界**: 各世代・各スロットの個体 `(seed, arm, g, slot)` はそれぞれ **独立した 24×24 トーラス世界** 上で 1,000 歩走行する（複数個体の同一世界同居は行わない）。
   - **保存則の計測単位**: 各独立世界 `(seed, arm, g, slot)` の初期総物質 `total_0`（Gen 0 は `RESERVOIR`、発芽時は `RESERVOIR + sum(cell_B)`）を基準とし、毎歩の `abs(total(w_s) + sum_emitted_cell_B_up_to_s - total_0)` の最大値を世界ごとに記録する。全独立世界の最大値が **`>= 1e-9`** となった場合は `INVALID` とする（世代間累積ではない）。
2. **多世代胞子決済・変異・レジストリ（`g = 0..G-1`）**:
   - **Gen 0（`g = 0`）**: 全 5 腕・全 `N_POP = 12` スロットとも、`CIRCUIT_NOCTL`（`b_const -> ctl_{E,W,S,N}` の 4 辺、視野辺 0 本）および `d_0` 回転対称一直線 3 セル初期身体（重心 `(12.0, 12.0)`, 各 `B = 0.6` を `port_take!` で生成）から同一開始する。
   - **胞子切出し・保守的 `C_req`・点変異（`p_mut = 0.40`）**:
     - 切出し候補探索は `s95_0_core.jl` の `select_spore!` と同一（親辺数 `n_parent` に対する保守的上界 `C_req(n_parent) = max(n_parent, min(n_parent + 1, 63)) * P_EDGE` を変異抽選前に厳密確認）。
     - 候補確定直後に、胞子イベント単位の決定論的乱数 `cr = Mulberry(derive_u32("S95-0:mut", seed, g, slot, emit_seq))` から 1 回 `u = cr()` を引く（腕非依存の共通乱数により腕間対比較の不要分散を抑える意図を明記）：
       - `is_mut == false`（`NOMUT` / `REEVAL`）: `(:NONE, parent_circuit)`
       - `u < 0.20`（`DEL`）: 既存非ゼロ辺（昇順）から `1 + floor(Int, cr() * n)` 番目を削除（`n == 0` なら `:NONE`）。
       - `0.20 <= u < 0.40`（`ADD`）: 未存在辺ペア集合 `U_63 \ current_pairs`（昇順）から `1 + floor(Int, cr() * length(rem))` 番目を追加（`n == 63` なら `:NONE`）。`REF14` は常に `w = +1`、`SIGNED` は `u < 0.30 ? +1 : -1`。
       - `u >= 0.40`: `:NONE`。
     - 決済課金は子回路の辺数 `billed = length(child_circuit)` に対して `charged = billed * P_EDGE` を `body_rem` からサイト index 昇順で 1 単位ずつ徴収→`port_give!` し、2400-bit MPFR で全不変量（`C_req >= charged`、連結性、残存 `>= 4`、全 `B >= THETA_EXIST`、総物質保存 `total(w_post) + sum(cell_B) == total(w_pre)`、`port` 増分 `== charged`）を毎胞子検証する。
     - **Gen 0 同一性（`GS-3`）**: `g = 0` の初回胞子決済前（最初の切出し歩の歩頭まで）は全 5 腕の身体状態が 100% 一致する（初回 `DEL` 等で子辺数が変わると決済徴収額が `NOMUT`/`REF14` と `1/128` 異なり得るため）。また `g = 0` 全 1,000 歩の身体軌跡および産出胞子バンク `bank_0` 内容（所有者腕メタデータを除く全フィールド・子回路・`cell_B`）は、符号付き変異 3 腕（`SPATIAL_LIVE_MUT`, `SPATIAL_OFF_MUT`, `SPATIAL_YOKED_MUT`）で 100% 完全一致する。
   - **`SporeRegistry`（1 胞子 1 回消費・非復元発芽・外部資本台帳）**:
     - 各胞子に一意 ID `(emitted_gen, parent_slot, emit_seq)` と所有者 `(owner_seed, owner_arm)` を付与して登録する。
     - 世代 `g >= 1` の発芽時、`bank_{g-1}`（ID 昇順）から最大 `N_POP = 12` 胞子を腕非依存タグ `derive_u32("S95-0:pick", seed, g, slot)`（共通乱数）により非復元抽選する（残余バンク長で剰余選択；`bank_{g-1}` が空なら系統絶滅、`0 < |bank_{g-1}| < 12` ならその個数のみ発芽）。
     - 発芽時は `SporeRegistry` が「登録済み・未消費・`owner_seed == seed`・`owner_arm == arm`・`emitted_gen == g - 1`」を厳密検証して消費済みマークを付ける。発芽に選ばれなかった `bank_{g-1}` 残余胞子の物質は新世界へ持ち込まず破棄する。
     - 新規独立世界は `make_world(reservoir = RESERVOIR, spontaneous = false)` とし、選んだ胞子の 3 セルを `(12, 12)` 基準 `site(12 + dx, 12 + dy)`（`mod(..., 24)` 折り返し）へ `w.B[site] = cell_B[j], w.C[site] = 1` として配置する。外部資本台帳は、全発芽独立世界の初期総物質 `RESERVOIR + sum(cell_B)` の合計（および Gen 0 は `RESERVOIR` × 発芽数）が実際の発芽世界の初期総物質合計と厳密一致することを検証する。
3. **5 腕構成・`OFF`/`YOKED-2D`・独立再評価（本番 `g = 32` / `smoke` `g = 4`）**:
   - **5 腕（16 系統 × 5 腕 ＝ 80 系統ラン、`G = 32, T_GEN = 1000, N_POP = 12`）**:
     1. `SPATIAL_LIVE_MUT`（符号付き `SIGNED`, 自己視野 4 ビット, 変異あり）
     2. `SPATIAL_OFF_MUT`（符号付き `SIGNED`, 視野 4 ビット `(0,0,0,0)` 遮断, 変異あり）
     3. `SPATIAL_YOKED_MUT`（符号付き `SIGNED`, 視野 4 ビットのみドナー置換, 変異あり）
     4. `SPATIAL_LIVE_NOMUT`（変異なし Gen 0 固定 4 辺, 自己視野）
     5. `SPATIAL_REF14_MUT`（正重みのみ `REF14`, 自己視野 4 ビット, 変異あり）
   - 全腕で自己の `s_intero = Int(mean_A_pre < 0.09)` は維持する。
   - **ドナー列と `shift_yoked`**: 各 `(seed, g)`（本番 `g = 0..32`、`smoke` `g = 0..4`）で `s95_0_core.jl` の `make_donor(env)` により条件付き独立な `REF_TRACK` ドナー視野列 `V_donor[0..999]` を 1 本生成し、各スロット `(seed, g, slot)` へ `shift_yoked = 250 + Int(derive_u32("S95-0:yoked_shift", seed, g, slot) % 501)`（`[250, 750]` 剰余選択）を適用する。
   - **独立再評価スナップショット方式（本番 `g_reeval = 32`, `bank_31` ／ `smoke` `g_reeval = 4`, `bank_3`、`NOMUT`, 最大 `N_REEVAL = 12` 個体、10 条件 × 16 系統 ＝ 160 ラン）**:
     - 各元腕 `(seed, arm_src)` の最終世代バンク `bank_{G-1}` から、新設タグ **`derive_u32("S95-0:reeval_pick", seed, arm_src, g_reeval, slot)`** で **1 回だけ** 最大 `12` 胞子を非復元抽選し、`SporeRegistry` で消費検証したうえで、消費済みスナップショット配列 `snap(seed, arm_src)`（各胞子の `spore_id, cell_rel, cell_B, circuit, slot`）を確定する。
     - 同一条件群の独立世界へはこの同一スナップショットをそのまま複製投入する（二重発芽拒否と同一胞子対比較の両立）：
       - `snap(seed, "SPATIAL_LIVE_MUT")` へ適用（4 条件）：
         1. `REEVAL_LIVE`（自己視野＋1 ビット視野反転介入プローブ併走）
         2. `REEVAL_OFF`（視野 4 ビット遮断）
         3. `REEVAL_YOKED_2D`（`YOKED-2D` 視野 4 ビット置換）
         4. `REEVAL_NOCTL`（**記述診断参照・主ゲート外**：同一 12 胞子の初期身体上に `CIRCUIT_NOCTL` 4 辺を適用）
       - 他進化腕スナップショットへ適用（3 条件）：
         5. `EVOLVED_OFF`（`snap(seed, "SPATIAL_OFF_MUT")` を `OFF` で再評価）
         6. `EVOLVED_YOKED`（`snap(seed, "SPATIAL_YOKED_MUT")` を `YOKED-2D` で再評価）
         7. `EVOLVED_NOMUT`（**記述診断参照・主ゲート外**：`snap(seed, "SPATIAL_LIVE_NOMUT")` を `LIVE` で再評価）
       - `snap(seed, "SPATIAL_REF14_MUT")` へ適用（対称 3 再評価＋反転プローブ）：
         8. `REEVAL_REF14_LIVE`（自己視野＋1 ビット視野反転介入プローブ併走）
         9. `REEVAL_REF14_OFF`（視野 4 ビット遮断）
         10. `REEVAL_REF14_YOKED_2D`（`YOKED-2D` 視野 4 ビット置換）

---

## §4 統計検定・1 ビット視野反転介入・総合ゲート

1. **対比較 3 要件（IUT 構成、各対比較で 3 要件すべて同時成立を有意とする）**:
   - 物理的絶滅は `score = 0`（正常データ）、実行例外・欠測は即 `INVALID`。
   - 16 系統の対差 `d_k = score_A(k) - score_B(k)`（`score` は `g = 32` 独立再評価の総 `spores_paid`）に対し：
     1. 勝敗：`count(d_k > 0) >= 12`（`d_k == 0` は非勝）
     2. 中央値差：`median(d_1..d_16) > 0`（昇順 8 番目と 9 番目の平均が厳密に `> 0`）
     3. 厳密片側 Wilcoxon 符号順位検定：`d_k == 0` を除外した非ゼロ対数 `n_nz` 上で `|d_k|` 昇順順位（同値は平均順位）の正側和 `W+_{obs}` に対し、`2^{n_nz}` 通りの全符号割当を列挙して `p = count(W+ >= W+_{obs}) / 2^{n_nz}` を算出（`n_nz == 0` なら `p = 1.0`）。`p < 0.05` 必須。
2. **1 ビット視野反転介入プローブ（`REEVAL_LIVE` および `REEVAL_REF14_LIVE` 走行中）**:
   - 各系統 `k = 1..16` の発芽個体全歩のうち、存命かつ 4 方向視野 `(s_E, s_W, s_S, s_N)` の **ちょうど 1 方向 `d*` のみが `1`** である歩頭集合 `T_unique(k)`（最大 12 個体合算）を対象とする。
   - 各 `t ∈ T_unique(k)` で状態を進めず `s_{d*}` のみ `1 -> 0` に反転した反事実入力に対する出力 `y_flip` と元出力 `y_orig` を比較し、`flip_rate(k) = mean I(y_flip != y_orig)`、`delta_dir(k) = mean (ctl_{d*}(orig) - ctl_{d*}(flip))` を算出する（正方向接近仮説）。
   - **優先規則（承認 #96 準拠・主系統と REF14 の分離）**:
     - 主系統 `REEVAL_LIVE` で `|T_unique(k)| >= 100` を満たす有効系統数が `< 12/16` なら、承認 #96 に従い **`INVALID [INSUFFICIENT_PROBE_STEPS]`** を適用する（ただし反証逃れを防ぐため、不足した全系統について「絶滅由来／生存歩数由来／視野非一意由来」の内訳を必須開示し、Phase 3 へは一切進まない）。
     - 有効系統数が `>= 12/16` のとき、全 16 系統中 **`>= 12/16` 系統で `|T_unique(k)| >= 100 ∧ flip_rate(k) >= 0.25 ∧ delta_dir(k) >= 0.20`** なら `E2c` 成立とする。
     - **`REF14` 側の分離**: `REEVAL_REF14_LIVE` のみ有効系統数が `< 12/16` となった場合は、主ゲート全体へ波及させず表現比較関門のみ **`E_EXPR = REF14_PROBE_INSUFFICIENT`** と記録する。
3. **総合ゲート（優先順：`INVALID` > `HOLD_GEN0_COLLAPSE` > `PHASE2_SPATIAL_PASS` > `STAGE_PARTIAL_HOLD` > `HOLD_NO_SPATIAL_GAIN`）**:
   - `INVALID`: 負対照未通過・凍結不一致・外部資本台帳不一致・世界単位保存則 `>= 1e-9`・実行欠測・`REEVAL_LIVE` の `INVALID [INSUFFICIENT_PROBE_STEPS]`・決定性不一致のいずれか。
   - `HOLD_GEN0_COLLAPSE`: `SPATIAL_LIVE_MUT` で Gen 0 絶滅（`bank_0` 空）が `>= 4/16` 系統。
   - **`PHASE2_SPATIAL_PASS`**: 主 3 条件（`E2a: REEVAL_LIVE > REEVAL_OFF`, `E2b: REEVAL_LIVE > REEVAL_YOKED_2D`, `E2c: 1 ビット反転成立`）**かつ** 進化腕間 2 条件（`E3a: REEVAL_LIVE > EVOLVED_OFF`, `E3b: REEVAL_LIVE > EVOLVED_YOKED`）の 5 条件すべて成立。
   - **`STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`**: 主 3 条件（`E2a ∧ E2b ∧ E2c`）は成立するが進化腕間（`E3a` または `E3b`）が未達。
   - **`HOLD_NO_SPATIAL_GAIN`**: 主 3 条件（`E2a ∧ E2b ∧ E2c`）のいずれか 1 つでも欠けた場合。
4. **表現比較関門（対称判定・4 区分・非誇張限定）**:
   - `SPATIAL_REF14_MUT` に対し対称 3 条件 `R2a: REEVAL_REF14_LIVE > REEVAL_REF14_OFF`、`R2b: REEVAL_REF14_LIVE > REEVAL_REF14_YOKED_2D`、`R2c: REF14 1 ビット反転成立` を判定する。
   - `E_EXPR` 結果区分（予測的中判定は `REEVAL_LIVE > REEVAL_REF14_LIVE` の対比較 3 要件で行い、設計採択区分は以下 4 値で記録）：
     - `SIGNED_BEATS`: `REEVAL_LIVE > REEVAL_REF14_LIVE` が対比較 3 要件成立。
     - `NOT_DETECTED_ADOPT_REF14`: `R2a ∧ R2b ∧ R2c` 全成立かつ `REEVAL_LIVE > REEVAL_REF14_LIVE` 未成立 → 符号付き表現の優位未検出のため **「簡素な正重み 14 ノード表現を採る設計判断」**（不要性の証明は主張しない）。
     - `REF14_R2_FAIL`: `REEVAL_LIVE > REEVAL_REF14_LIVE` 未成立かつ `REF14` 自体も `R2a..R2c` 未達。
     - `REF14_PROBE_INSUFFICIENT`: `REF14` のみ有効プローブ系統 `< 12/16`。

---

## §5 負対照（18 NC）・`smoke` 関門・決定性・監査出力

1. **負対照 `neg_controls.jl`（18/18 拒否・検出必須、`out/neg_controls.out` へ `script_sha256` 記録）**:
   - `NC-S1`: 1 ビット改ざん検出（`s95_0_core.jl` 参照 vs `in-place`）
   - `NC-S2`: 2400-bit 胞子改ざん 3 種検出（`port +2^-40`・キャリア `cell_B` 改ざん・非辞書順最小 3 セル）
   - `NC-S3`: `SporeRegistry` 5 種不正（二重発芽・未登録・別腕・同世代・**同腕別 seed 胞子**）拒否
   - `NC-S4`: `U_63` 構造違反＆`REF14` 負重み混入拒否
   - `NC-S5`: `OFF` 遮断プローブ NC（遮断前自己視野から `T_unique` 選出→遮断後比較、`n_probe_nc > 0` かつ差 `0`；`n_probe_nc == 0` または差 `>= 1` は `INVALID`）
   - `NC-S6`: Gen 0 無接続回路プローブ NC（`n_probe_nc > 0` かつ差 `0`；`n_probe_nc == 0` または差 `>= 1` は `INVALID`）
   - `NC-S7`: `OFF` 自己視野リーク検出
   - `NC-S8`: `YOKED-2D` 自己視野リーク・`s_intero` 誤置換検出
   - `NC-S9`: `b_const` 辺課金免除（`KC` または `P_EDGE`）検出
   - `NC-S10`: 保守的 `C_req` 先読み逸脱検出
   - `NC-S11`: 凍結・`[unchanged_refs]`・`smoke.fingerprint` 改ざん拒否
   - `NC-S12`: 種子ガード（`smoke` 評価種子拒否・本番テスト種子拒否）
   - `NC-S13`: 5 腕正順/逆順実行完全一致 ＋ 腕非依存共通乱数タグ（`S95-0:mut`, `S95-0:pick`）同一性確認
   - `NC-S14`: 厳密 Wilcoxon 全列挙の既知解析値（同点除外・平均順位・`n_nz = 0 -> p = 1.0`）検証
   - `NC-S15`: 外部資本台帳改ざん検出
   - `NC-S16`: 発芽位置改ざん（ずれ・トーラス折り返し誤り）検出
   - `NC-S17`: 再評価スナップショット不一致（LIVE 系 4 条件／REF14 系 3 条件への異胞子混入）検出
   - `NC-S18`: `INSUFFICIENT_PROBE_STEPS` 境界（有効系統 `11/16` → `INVALID`、`12/16` → 正常判定）の合成検証
2. **`smoke` 関門（合成種子 `959999`, `G = 4`, 再評価 `g = 4`・`bank_3`, `out/smoke.out`・`out/smoke.fingerprint`）**:
   - `GS-0`: `freeze-s95-0.txt`・`freeze-s95-0-dev.txt`（全 5 行）・`[unchanged_refs]`（全 9 件）全照合＋`neg_controls.out` 18/18 PASS ＆ `script_sha256` 一致。
   - `GS-1`: 2400-bit 決済全通過・正当 0 辺（`n_edges == 0 && charged == 0`）と不正非ゼロ辺 0 課金（`n_edges > 0 && charged == 0`、厳密 0 必須）の分離計数＆両方分類確認・各独立世界保存則誤差 `< 1e-9`・外部資本台帳厳密一致。
   - `GS-2`: `G = 4` の全 5 腕＆`g = 4`（`bank_3`）全 10 再評価条件が valid/finite 完走し、E2c/R2c 1 ビット視野反転プローブ経路（`n_unique`, `flip_rate`, `delta_dir` 出力）が正常実行されること。
   - `GS-3`: Gen 0 初回胞子決済前まで全 5 腕身体一致、かつ `g = 0` 全 1,000 歩身体軌跡と `bank_0` 内容（所有者メタデータ除く）が符号付き変異 3 腕で 100% 一致。
   - `GS-4`: 単スレッド逆順決定性（5 腕＋`g = 4` 10 再評価すべて正順/逆順ダイジェスト 100% ビット一致）。
   - `GS-5`: `YOKED-2D` ドナー分布・循環シフト `[250,750]`・残存相関監査ログ出力確認。
3. **本番決定性監査**:
   - 代表 2 評価系統（`950001, 950002`）× 全 5 腕（`10/80` 系統ラン）および代表 2 系統 × 全 10 再評価条件（`20/160` 再評価ラン）について、単スレッド逆順再実行との 100% ビット一致を検証・記録する。
4. **必須診断併記（`out/s95_0.out` および結果報告）**:
   - 系統別 `spores_paid`・`centroid_track_rate`・生存歩数・最終世代平均辺数・視野辺（`s_E..s_N -> *`）および `ctl_retract` 辺保有率・`REEVAL_NOCTL`/`EVOLVED_NOMUT` 記述参照値・`YOKED-2D` ドナー vs `LIVE` 自己視野の方向別 ON 率／ラン長／循環前後区間別 ON 率／残存相関・`s_intero == 1` 割合（分離不足注記）・代表系統の獲得回路トポロジ。
