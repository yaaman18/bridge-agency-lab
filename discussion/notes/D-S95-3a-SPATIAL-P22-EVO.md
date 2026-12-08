# D-S95-3a-SPATIAL-P22-EVO（r1.1・3 者 D-round 2 往復合意確定版）: Phase 2 P2-2 主連結成分保存並進 × 純連続重み進化（`CONT_LIN30`, `n_cost = 6`, 可塑性なし）

- **改訂履歴**:
  - **r0**（2026-12-07、`neon-lab` 初稿）
  - **r1**（2026-12-07、D-round Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261207-215229-medium.json` P3 `BLOCK`, P1/P2/P4/P5 `REVISE`, P6 追記］・`codex-lab`［`.codex-turns/20261207-215228-medium.jsonl` P1 `ACCEPT`, P2/P4/P6 `challenge`, P3/P5 `clarify`］の全指摘を反映）
  - **r1.1**（2026-12-07、Round 2 最終収束：`claude-lab`［`.claude-turns/20261207-220002-low.json` **`P1〜P6 ALL ACCEPT`**, 微小修正 3 点, `BLOCK 0`］・`codex-lab`［`.codex-turns/20261207-220001-low.jsonl` **`P1/P3/P4/P5/P6 ACCEPT`**, P2 軽微精密化, `BLOCK 0`］の全 5 点を反映して確定）：
    1. **数え方明記**: `PHASE2_SPATIAL_PASS` の「全 9 条件」は、前提関門 `E0`・`E1` を通過した上で評価する **`E2a..E2d, E3a..E3b, E4a..E4c` の 9 評価関門**（`E0, E1` 含め総計 11 関門）である旨を明記。
    2. **判定優先順明記**: `INVALID`（`E0`/NC 違反または `n_nonextinct_shortfall >= 5`）を常に最優先で先に判定し、非 `INVALID` のときにのみ `E1` および `E2c = FAIL`（`HOLD_NO_SPATIAL_GAIN`）を判定する順を明記。
    3. **証跡参照**: 18 凍結ファイル 48/48 `OK`（`experiments/freeze-s90.txt`..`freeze-s95-3-dev.txt` 全照合）および新規種子衝突 0（`git grep` / `rg` 確認、記録元 `experiments/s95_3_spatial_p22/dev_log.md`）を証跡参照として明記。
    4. **P2 感度集計の分母 0 規則**: `REEVAL_YOKED_MOVE` 移動率比 `[0.8, 1.25]` 感度集計において、生存歩数 0 または分母（受け手移動率）が 0 の系統は比を未定義（`NA [zero_rate_or_steps]`）として感度集計から除外し、除外件数を別途明記する。
    5. **P4 用語精密化**: 「実質独立 8 関門相当」という表記を「**同一 `W = 0` 方策の重複を除く関門数としては 8 種**」へ修正（統計的独立性の主張ではないことを明確化）。
- **位置づけ**: `S95-3` dev（`verdict = STOP_REDESIGN [D1: W_ZERO_C8_LIVE]`、`dev_log.md`）を受け、2026-12-07 ユーザー選択 **選択肢 1（P2-2 × 純連続進化 `CONT_LIN30, n_cost = 6`, 可塑性なし）** を具体化する設計書。
- **状態**: **r1.1（3 者 D-round 2 往復合意確定・`BLOCK 0`、承認票 `S95-3a-1`〜`S95-3a-5` ユーザー判断待ち；未承認・未凍結・未実装）**。
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/*.lean`（`SpatialMoveConserved.lean` 含む）・現行系列 **全 18 既存凍結ファイル（48 件）**・`experiments/s92_common/`・`experiments/s95_0`〜`s95_3` 全ファイル・未使用主列種子（`1600–1617`, `2860–2899`）・既消費種子（`S95-3` dev `959601..959604`, 合成 `959989` 含む）は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §0 確認した事実・推論・提案（反証条件つき）

### 0.1 確認した事実（`S95-3` dev 実測および既存凍結資産）
1. **P2-2 物理＋厳格環境の実証済みヘッドルーム（`experiments/s95_3_spatial_p22/out/dev_check.out`）**:
   - `formal/SpatialMoveConserved.lean` の 5 定理（`sorry` ゼロ・`sh formal/check.sh` 通過）、`sh core/check/run.sh`（exit 0）、`GS-INPLACE`（34 単体/改ざん拒否 PASS、15 ケース＋ドナー全ビット一致、最大保存則誤差 `5.280e-10 < 1e-9`）はすべて通過済み。
   - `S95-3` dev（`959601..959604`）では `D2` が全 4 対照・全 4 種子 4/4 全勝で通過した（`REF_C8` 4/4 完走 `S_ref = 765, T_ref = 4,000` vs `NOCTL_C4` `S = 103`［`0.1346`］・`OFF_C8` `S = 99`・`YOKED2D/YOKEDMOVE` `S = 63`・`RAND-WALK` `S = 14`）。
   - 同一厳格環境下の R1 対照（P2-1）は `R1_REF_TRACK_C8 S = 103` で `R1_NOCTL_C4 S = 103` と同点（完走 0/4）であり、P2-2 移動機構差だけで `+662` 胞子（7.43 倍）の差が生じた。
   - `D1` 失敗は可塑性摂動腕 `W_ZERO_C8_LIVE`（`[5, 0, 1, 1] = 7`）単独であり、純連続進化の祖先 `W_ZERO_C6` は `[8, 32, 71, 12] = 123`（4/4 非空）、種子 `959601` の単段 1 行変異子 24 体では `4/24` 体が `W_ZERO_C6 = 8` を超過（最大 `59` 胞子＝7.4 倍、`track 281`）した（残り `9/24` 体が `0..2` 胞子、`11/24` 体が `8` 胞子、`dev_check.out:259-282`）。
2. **既知の挙動開示**:
   - `REF_C8` のパッチ静止・非移動区間の即時逆行率は `0.5991〜0.6512`（静止パッチ単体 `0.6616`, `>= 0.10`）であり、パッチ縁での毎歩 1 マス往復ホバリングが起きる。
3. **既存凍結契約の互換性と 18 凍結ファイル実測**:
   - `experiments/s95_3_spatial_p22/species_aue_2d_p22.toml`（sha `d65b9345...`）は既に `allowed_organ_types = ["spatial_p22_cont_lin30", "spatial_p22_cont_lin30_plast3f"]` を宣言済みのため、`S95-3a` は新種 TOML や Lean を増やさず凍結済み契約をそのまま不変継承できる。
   - 現行系列 18 凍結ファイル（`freeze-s90`, `s91a`, `s91b`, `s92-0..6`, `s92-common`, `s95-0-dev`, `s95-0`, `s95-1`, `s95-2-dev`, `s95-2`, `s95-2b-dev`, `s95-3-dev`；`experiments/s95_3_spatial_p22/dev_log.md` 参照）の全 48 件は `shasum -a 256 -c` にて 48/48 `OK` を実測確認済み。

### 0.2 推論・事後パラメータ設定の誠実な開示（バイアス遮断規則）
1. **パラメータ選定の事後性と独立 dev 再保護**:
   - **`N_COST_CONT = 6`（dev 参照 `REF_C6` 含む）および `p_mut = 0.25` の採用は、旧 `S95-3` dev（`959601..959604`）の結果を観測したあとに人間が選んだ事前固定値** である（`p_mut = 0.50` だった `S95-2` との直接比較は交絡するため行わない）。また旧 1 種子（`959601`）上の 24 体診断は `p_mut = 0.25` の最適性の根拠にはせず、単なる事前固定値として凍結後に用いる。
   - 旧 `S95-3` dev 参照 `REF_C8` から **`REF_C6`** への変更理由は、純連続進化 `CONT_LIN30` の物理課金 `N_COST_CONT = 6` と同費用に揃えて `W_REF_TRACK_P22` のヘッドルームを評価するためである（`NOCTL_C4` は `n_cost = 4` を維持）。
   - `S95-3` の旧 `STOP_REDESIGN` 判定はそのまま保存し、本設計 `S95-3a` は **未消費予備 dev 種子 `959605..959608` による 1 回限り健全性確認が保護する新規独立試験** として実施する（`959605..959608` 通過が保証するのは新試験 `S95-3a` の健全性のみであり、旧 `S95-3` 判定を上書きしない）。本試験（`956001..956016`）の全評価式・失敗時処理も新 dev 実行前に本設計書 §4 へ事前固定する。
2. **ホバリングによる `E2d` 検出力リスクの事前開示**:
   - `REF` 系方策で観測された高頻度ホバリング（即時逆行率 `0.60〜0.65`）のもとでは、開ループ再生 `REEVAL_YOKED_MOVE` と閉ループ `REEVAL_LIVE` との移動量・胞子数差が圧縮され `E2d` で偽陰性（あるいは逆に移動タイミングずれ）が出やすいリスクがある。これは §4 の事前固定通りに測定・開示し、事後基準変更は行わない。

### 0.3 提案と反証条件（事前拘束）
- **2 段階検証**:
  - **第 1 段（未消費予備 dev 種子 `959605..959608` 1 回限り健全性確認）**: `experiments/freeze-s95-3a-dev.txt` 凍結後、合成検証種子 `959988` の `GS-INPLACE` および `959605..959608` の `D0`〜`D2`（`W_ZERO_C6` `4/4` 非空、`REF_C6` vs `NOCTL_C4`, `OFF_C6`, `YOKED2D_C6`, `YOKEDMOVE_C6` 全勝）を 1 回限り実行。1 つでも失敗なら **`STOP_REDESIGN`** とし本試験へ進まない。
  - **第 2 段（本試験：評価種子 `956001..956016`, 16 系統 × 4 腕, `G = 64, N_POP = 24, N_REEVAL = 24`）**: 仕様書＋予測 TOML 3 者 S-R → `experiments/freeze-s95-3a.txt` 凍結 → 全 22 NC＋`smoke`（`G = 4`, 合成 `959988`）→ `codex-lab` 独立 I-R → 排他ロック本番 1 回限り実行＋代表 1 系統 `956001` 単スレッド逆順決定性監査。
- **反証条件・撤退基準**: §4.4 定義の全関門（`E0`, `E1`, `E2a..E2d`, `E3a..E3b`, `E4a..E4c`）の 1 つでも欠ければ該当ステータス（`INVALID` / `HOLD_GEN0_COLLAPSE` / `STAGE_PARTIAL_HOLD` / `HOLD_NO_SPATIAL_GAIN`）とし Phase 3 へ進まない。

---

## §1 新規未使用種子と独立ハッシュタグ体系

両ブランチ（`main`, `AUE-1st`）および全作業木（`D-S95-3*`・`s95_3_spatial_p22`・決定ログ・turn ログ除く）で衝突 0（`git grep -lw` → `GIT_ZERO_MATCH`、`rg -nw` → `RG_WORKTREE_CLEAN`、設計時点 `dev_log.md` 継承）を確認済み（既消費 `959601..959604`, `959989` 再利用禁止）：
- **dev 1 回限り健全性確認用（未消費予備 4 種子・1 回限り消費）**: `959605..959608`
- **合成検証専用種子（`GS-INPLACE`・全 22 NC・`smoke` 専用；反復検証のみ可、dev/eval 非消費、評価系隔離）**: `959988`
- **本番評価用（16 系統・1 回限り消費；dev 段階完全未開封）**: `956001..956016`（代表逆順決定性対象：`956001`）
- **評価余白（未使用温存）**: `956017..956024`
- **`S95-3a` 独自ハッシュタグ（8 種）**:
  1. `"S95-3a:donor_patch_dir"`（系統自己完結の独立ドナー環境パッチ方向抽選）
  2. `"S95-3a:yoked_shift"`（`YOKED-2D`・`YOKED-MOVE` の循環シフト `[250, 750]`）
  3. `"S95-3a:mut_gate"`（変異採否 `p_mut = 0.25`、`(u >> 30) == 0`）
  4. `"S95-3a:mut_row"`（1 出力行一様選択、`U5_LIMIT = 4294967295`）
  5. `"S95-3a:mut_val"`（選択行 6 成分 Irwin-Hall 4 変数和、`U33_LIMIT = 4294967292`）
  6. `"S95-3a:pick"`（世代交代非復元抽選）
  7. `"S95-3a:reeval_pick"`（独立再評価 `bank_63` 非復元抽選）
  8. `"S95-3a:dev_diag"`（dev 単段 1 行変異子診断）
  （※本環境パッチ方向タグ `"S95-0:patch_dir"` は `s95_3_core.jl` / `s95_0_core.jl` から無変更継承）

---

## §2 不変継承基盤・独立ドナー・`CONT_LIN30 (P2-2)` 厳密仕様

### 2.1 1 バイト不変継承（起動時 64 桁 SHA-256 照合対象 13 ファイル）
1. `core/matter.jl` (`00e14d20...`), `core/jsmath.jl` (`65cc0230...`)
2. `experiments/s95_0_spatial_2d/{s95_0_core.jl, port_mapping_contract.toml, species_aue_2d.toml}`
3. `experiments/s95_2_spatial_cont/{s95_2_core.jl, species_aue_2d_p2b.toml}`
4. `experiments/s95_2b_lifetime_plasticity/{s95_2b_core.jl, species_aue_2d_p2b_plast.toml}`
5. `formal/SpatialMoveConserved.lean` (`50bc5e57...`)
6. `experiments/s95_3_spatial_p22/{port_mapping_contract_p22.toml [9435f039...], species_aue_2d_p22.toml [d65b9345...], s95_3_core.jl [3cfd250a...]}`

- 種契約は凍結済み `species_aue_2d_p22.toml`（`allowed_organ_types = ["spatial_p22_cont_lin30", "spatial_p22_cont_lin30_plast3f"]`）の **`"spatial_p22_cont_lin30"`** を使用し、全 18 既存凍結ファイル（48 件）の無傷を起動時照合する。

### 2.2 進化表現・変異・`SporeRegistry` 抽出規則・`GS-3`（可塑性完全オフ `plast_mode = :off`）
- **表現・物理・課金**: `CONT_LIN30`（`Int16` `q8` 30 パラメータ、`W_max = 1024`, `W_0 = 0`）を `S953Core.run_p22_episode!(...; plast_mode = :off)` で実行。進化 4 腕および `REEVAL_ZERO_C6` は **`N_COST_CONT = 6`**、`REEVAL_NOCTL_C4` のみ `CIRCUIT_NOCTL (n_cost = 4)`。
- **胞子決済確定・変異規則（`p_mut = 0.25`）**:
  - 胞子決済確定時（1 歩最大 1 回、2400-bit MPFR 決済完了後、1 始まり連番 `emit_seq` 確定時）に子重み `W_child` を決定する。
  - `u_gate = SC.derive_u32("S95-3a:mut_gate", seed, g, slot, emit_seq)`。**`(u_gate >> 30) == 0`** なら変異（`S952Core.mutate_lin30` と同一アルゴリズム、独立タグ `"S95-3a:mut_row"`, `"S95-3a:mut_val"`）、それ以外は親 `W` 無変異コピー。
- **`SporeRegistry` と世代交代抽出規則（`s95_2_run.jl:220-227` `pick_spores` 継承）**:
  - 各胞子に `(emitted_gen, parent_slot, emit_seq)` を ID 付与して登録し、`g >= 1` 発芽時は `bank_{g-1}` を `(emitted_gen, parent_slot, emit_seq)` 昇順に整列後、`slot = 1..min(N_POP, length(bank_{g-1}))` の順に `rem` 個から `k = Int(SC.derive_u32("S95-3a:pick", seed, g, slot) % UInt32(length(rem))) + 1` を選んで `deleteat!(rem, k)` で非復元一様抽出する（親別均等化なし、1 回消費、`retire!` 墓石管理）。`g = 64` 独立再評価のスナップショット抽出は `"S95-3a:reeval_pick"` を用い、最大 `N_REEVAL = 24` 個体を 1 回だけ抽出する。
- **`GS-3`（Gen 0 `bank_0` 同一性の厳密仕様）**:
  - `W_0 = 0` は全 32 入力に対し `(1, 1, 1, 1, 0)`（入力非依存）を出力するため、`g = 0`（Gen 0）の全 4 腕は 1,000 歩すべて同一の物理軌跡・胞子切出し時点 `emit_seq` を辿る。
  - 胞子に格納されるフィールドのうち所有者腕メタデータ `owner_arm` のみを除いた全内容 **`(spore_id, emitted_gen, parent_slot, emit_seq, rec, W_child, mutated, mutated_row, n_cost)`**（変異適用時点は胞子決済確定時）が、変異 3 腕 `bank_0` 間で 100% 完全一致することを検証する（無変異腕 `P22_LIVE_NOMUT` とは `W_child = W_0`, `mutated = false`, `row = 0` の点のみ異なり物理フィールド `spore_id, rec, n_cost` は完全一致）。

### 2.3 系統自己完結・暗号学的独立ドナー環境（リーク 0 ＆ 開ループ再生の位置づけ）
- **独立ドナー環境 `make_donor_env_p22(seed, g)`**: パッチ移動方向のみ独立タグ **`"S95-3a:donor_patch_dir"`** を用いる（他は `make_env_p22` と同一構造）。本環境（`"S95-0:patch_dir"`）と完全独立であり、かつ系統 `seed` 単体で閉じる。
- **2 種の反事実ドナー**:
  1. **`YOKED-2D` 用視野ドナー（世代 `g = 0..64` 各 1 本）**: `make_donor_env_p22(seed, g)` 上で `W_REF_TRACK_P22 (n_cost = 6, :live, :off)` を 1,000 歩走行（死亡次歩は `(12, 12)` 初期 3 セル・`RESERVOIR = 2000.0`・当歩パッチ継続で再開）。`shift = 250 + Int(SC.derive_u32("S95-3a:yoked_shift", seed, g, slot) % 501)` で循環シフトした視野 4 ビットのみ置換し自己 `s_intero` 維持。
  2. **`REEVAL_YOKED_MOVE` 用自己方策開ループ再生（再評価 `g = 64` 各個体 `i = 1..expected_len`）**:
     - 個体 `W_i` **自身** を独立ドナー環境 `make_donor_env_p22(seed, 64)`（ドナー側は `make_env_p22` 標準初期 3 セル身体＋死亡時は初期 3 セル・`RESERVOIR = 2000.0` で次歩再開）上で 1,000 歩走行して全 1,000 歩分の指令ベクトル列 `vel_donor(W_i)` を取得し、`shift` で循環シフトして本環境 `make_env_p22(seed, 64)` の同一進化初期身体上へ `move_override_seq` として再生する（支払い・衝突・2400-bit 検証は受け手身体上）。
     - **厳密な位置づけと限界開示**: 保存されるのはドナー 1,000 歩全体の指令分布のみであり、死亡再開時の立ち上がり区間混入・循環シフトつなぎ目での 1 歩不連続・内受容 `s_intero` の同期切断が生じ得る。よって `E2d` は **「自己方策の独立環境開ループ再生に対する、本環境パッチとのリアルタイム閉ループ視覚連動の優位」** を測る関門と位置づける。
     - **必須開示＆感度集計**：系統ごとに ①ドナー 24 個体の総死亡再開回数・`restarts >= 1` 個体数、②本走 `REEVAL_LIVE` 生存区間と `REEVAL_YOKED_MOVE` 受け手生存区間のコマンド率・実移動率・L1 分布・L1 差を必須開示し、さらに **両区間の生存歩数 `> 0` かつ実移動率比（`REEVAL_YOKED_MOVE / REEVAL_LIVE`）が定義でき `[0.8, 1.25]` 内にある系統に限定した `E2d` 補助感度集計（ゲート非使用参考値）** を併記する（生存歩数 0 または分母となる移動率が 0 の系統は `NA [zero_rate_or_steps]` として感度集計から除外し、除外件数を別途明記する）。

---

## §3 バイアスフリー 1 回限り dev 健全性確認（未消費予備種子 `959605..959608`）

承認後・本試験仕様凍結前に、未消費予備 4 種子 `959605..959608`（評価種子 `956001..956016` 非接触・変異進化腕非実行・チューニング禁止）で、`experiments/freeze-s95-3a-dev.txt` 凍結後に 1 回限り実行する：
- **`D0`**: 13 不変ファイル＋全 18 既存凍結ファイル（48 件）照合・合成種子 `959988` の `GS-INPLACE`（独立ドナー環境・`REEVAL_YOKED_MOVE` 自己方策ドナー・`p_mut = 0.25` 変異関数・P2-2 反転プローブの単体＆ビット一致含む）・2400-bit 移動/胞子全決済・保存則 `< 1e-9`。
- **`D1`**: `W_ZERO_C6` が `4/4` 種子で `spores_paid >= 1`。
- **`D2`**（`ref = W_REF_TRACK_P22 (n_cost = 6, :off)`, `S_ref > 0 ∧ T_ref > 0`）：
  - 対 `NOCTL_C4`（`n_cost = 4`）：`10 * S_noctl < 7 * S_ref ∧ 10 * T_noctl < 7 * T_ref` かつ種子別 `S >= 3/4`・`T >= 3/4`。
  - 対 `OFF_C6`・`YOKED2D_C6`・`YOKEDMOVE_C6`（各 `n_cost = 6`, 独立 `"S95-3a:donor_patch_dir"` ドナー）：各対照について合計 `S_ctrl < S_ref ∧ T_ctrl < T_ref` かつ種子別 `S >= 3/4`・`T >= 3/4`。
- **`D3`（記述診断・ゲート非影響）**: `W_ZERO_C6` からの単段 1 行変異子 24 体（種子 `959605`, タグ `"S95-3a:dev_diag"`）、および `REF_C6` の移動成立率・非移動区間即時逆行率。
- `D0`〜`D2` のいずれか 1 つでも失敗なら即 **`STOP_REDESIGN`**（本新試験 `S95-3a` のみ中止判定）。

---

## §4 本試験構成（16 系統 × 4 腕・9 再評価条件・9 関門・22 NC・代表決定性）

### 4.1 4 進化腕（`956001..956016`, `G = 64, T_GEN = 1000, N_POP = 24, p_mut = 0.25, n_cost = 6`）
1. **`P22_LIVE_MUT`**（自己視野、`p_mut = 0.25`）、2. **`P22_OFF_MUT`**（視野遮断 `(0,0,0,0)`、`p_mut = 0.25`）、3. **`P22_YOKED_MUT`**（独立ドナー視野シフト、`p_mut = 0.25`）、4. **`P22_LIVE_NOMUT`**（自己視野、無変異固定 `W_0 = 0`）。全腕とも自己 `s_intero` 維持、`n_cost = 6`。

### 4.2 独立再評価 9 条件（`g_reeval = 64`, `bank_63`, `NOMUT`, 最大 `N_REEVAL = 24` 個体）
- `snap(seed, "P22_LIVE_MUT")` へ 6 条件：**`REEVAL_LIVE`**, **`REEVAL_OFF`**, **`REEVAL_YOKED_2D`**, **`REEVAL_YOKED_MOVE`**, **`REEVAL_ZERO_C6`**（`W = 0, n_cost = 6`）, **`REEVAL_NOCTL_C4`**（`CIRCUIT_NOCTL, n_cost = 4`）。
- 対照進化腕へ 3 条件：**`EVOLVED_OFF`**, **`EVOLVED_YOKED`**, **`EVOLVED_NOMUT`**。
- **重複の誠実開示**: `EVOLVED_NOMUT` と `REEVAL_ZERO_C6` は異なる初期身体集合（`P22_LIVE_NOMUT` 最終集団 vs `P22_LIVE_MUT` 最終集団）を用いるが、制御方策・費用としては **同一 `W = 0, n_cost = 6` の重複対照** である（同一 `W = 0` 方策の重複を除く関門数としては 8 種；同一身体上でビット一致することを `NC-P22-1` で検証）。
- 補助記述診断（ゲート外）：`EVOLVED_OFF_IN_LIVE`、`W` 統計（`mean_diag_w_g63` 等）、移動成立率・非移動区間即時逆行率（`N_consec_moves == 0` は `NA [zero_consec_moves]`）。

### 4.3 P2-2 1 ビット視野反転プローブ（`E2c`、厳密 `Rational{BigInt}` 算式）
- **測定対象限定**: 本プローブは **「反転した視野ビット `d*` の軸方向（`proj(d*)`）に整合する並進指令応答」** を測定する（直交成分やブレーキのみによる方向非整合応答は `dir_score = 0` となる）。
- 歩頭集合 `T_unique(k, j)`：再評価個体 `j ∈ 1..expected_len` について、存命かつ 4 視野ビット `(s_E, s_W, s_S, s_N)` のちょうど 1 方向 `d* ∈ {1..4}` のみが `1` である歩頭集合。`n_j = |T_unique(k, j)|`、`N_k = Σ_j n_j`、`I_contrib(k) = {j | n_j >= 1}`、`n_contrib_ind(k) = |I_contrib(k)|`。
- 反転評価（`inp_flip`：`s_{d*}: 1 -> 0`、他 3 視野ビット＆`s_intero` 固定、`y = ctl_to_vel(eval_lin30(W, inp))`, `y' = ctl_to_vel(eval_lin30(W, inp_flip))`）：
  - `flip_step(t) = Int(y' != y) ∈ {0, 1}`
  - 軸射影 `proj(1, (vx, vy)) = vx`, `proj(2) = -vx`, `proj(3) = vy`, `proj(4) = -vy`、`Δp(t) = proj(d*, y') - proj(d*, y)`、`Δb(t) = inp_flip[d*] - inp[d*] = -1`、`dir_score(t) = sign(Δb(t) * Δp(t)) ∈ {-1, 0, +1}`。
- **集計式（分母＝変化ゼロを含む寄与個体全 `T_unique` 反転歩）**:
  - `flip_pooled_q(k) = (Σ nflip_j) // N_k`、**`delta_pooled_q(k) = (Σ dsum_j) // N_k`**
  - `flip_ind_mean_q(k) = (Σ_{j ∈ I_contrib} (nflip_j // n_j)) // n_contrib_ind`、**`delta_ind_mean_q(k) = (Σ_{j ∈ I_contrib} (dsum_j // n_j)) // n_contrib_ind`**
- **絶滅 `:extinct`・`n_contrib_ind`・`INVALID` 分離（偽棄却・陰性逃避の双方を封鎖）**:
  - 各系統 `k = 1..16` を ①`valid`（`N_k >= 200`）、②`:extinct`（`expected_len == 0`）、③`nonextinct_shortfall`（`expected_len >= 1 ∧ N_k < 200`、内訳 `:survival_steps` / `:vision_nonunique`）へ分類。
  - **`INVALID` の最優先判定順**: 総合ゲート判定ではまず最初に `E0`/NC 違反および `n_nonextinct_shortfall >= 5`（すなわち `n_valid + n_extinct < 12`）による **`INVALID` を最優先で判定** する。`INVALID` でない場合にのみ、続いて `E1` および `E2c = FAIL` を判定する。`:extinct` および `n_contrib_ind < 12` は `INVALID` にせず、当該系統 `k` の **`E2c` 個別不通過（FAIL）** として計上する（`:extinct` や `n_contrib_ind < 12` により通過系統が `< 12/16` に留まった場合は **`E2c = FAIL` として `HOLD_NO_SPATIAL_GAIN`** を返す）。
  - 系統 `k` の通過条件：`N_k >= 200 ∧ n_contrib_ind(k) >= 12` ∧ 合算と個体平均の双方が `flip >= 1//4 ∧ delta_dir >= 1//5`。系統ごとに `N_k`, `n_contrib_ind(k)`, `expected_len - n_contrib_ind(k)`（`n_j == 0` 除外個体数）、`< 200` 個体数を開示する。
- **プローブ専用 NC 2 種**：`NC_PROBE_LIVE_EQ_BASE`（`REEVAL_LIVE` 実行動とプローブ元の差 `>= 1` または比較歩数 `0` で即 `INVALID`）、`NC_PROBE_CONST_W_ZERO`（`W = 0` で `flip_rate != 0` または `delta_dir != 0` で即 `INVALID`）。

### 4.4 評価量・対比較式・全 9 関門・総合ゲート優先順・計算量
- **系統評価量の式固定**: 全 8 対比較（`E2a, E2b, E2d, E3a, E3b, E4a, E4b, E4c`）で用いる系統 `k ∈ 1..16` の評価量は、当該再評価条件 `cond` で選択された `expected_len(k)` 個体（`0..24`, 空バンク時 `0`）の合計支払済み胞子数 **`S_cond(k) = Σ_{j=1}^{expected_len(k)} spores_paid(k, j)`**（空バンク時は `S_cond(k) = 0`）とする（記述参考値として `expected_len(k) >= 1` 時の 1 個体平均 `S_cond(k) / expected_len(k)` も併記）。
- **対比較 3 要件**: 対差 `d_k = S_A(k) - S_B(k)` について ①`count(d_k > 0) >= 12`（同値非勝）、②`median(d) > 0`、③厳密片側 Wilcoxon（非ゼロ対 `n_nz` 平均順位・`2^{n_nz}` 全符号列挙、`n_nz == 0` 時 `p = 1.0`）`p < 0.05` の 3 要件同時成立。
- **関門一覧（総計 11 関門 ＝ 前提 2 ＋ 評価 9）**: 前提 2 関門 `E0`（整合・保存則 `< 1e-9`・2400-bit 移動/胞子全決済・台帳 2 層一致・契約＆全 19 凍結ファイル OK・全 22 NC PASS・プローブ NC 2 種 PASS・代表決定性 0 不一致）、`E1`（`P22_LIVE_MUT` Gen 0 空バンク `< 4/16`）、および `PHASE2_SPATIAL_PASS` を決める **9 評価関門**（主 4 因果 `E2a..E2d`、進化腕間 `E3a..E3b`、突破 `E4a..E4c`；うち `E4b`/`E4c` は同一 `W=0` 重複を開示、重複を除く関門数としては 8 種）。
- **総合ゲート 7 区分優先順**: `INVALID`（`E0` 失敗または `n_nonextinct_shortfall >= 5`；他より常に最優先） > `HOLD_GEN0_COLLAPSE`（`E1` 失敗） > `PHASE2_SPATIAL_PASS`（9 評価関門全成立） > `STAGE_PARTIAL_HOLD [NOCTL_OR_ZERO_NOT_BEATEN]` > `STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]` > `STAGE_PARTIAL_HOLD [MOVE_ONLY_UNPROVEN]` > `HOLD_NO_SPATIAL_GAIN`。同一系統同時成立数 **`n_joint_causal`**（`E2a ∧ E2b ∧ E2c ∧ E2d`）および **`n_joint_all`** を報告。
- **計算量**: 最大約 `103,568` 世界（進化 `98,304`＋ドナー `1,040`＋再評価＋自己移動ドナー `4,224`；12T 保守見積もり **25〜38 分**＋代表 `956001` 単スレッド逆順 **10〜14 分**＝**計 35〜52 分**）。

### 4.5 全 22 NC・`smoke`・代表系統 `956001` 単スレッド逆順決定性監査
- **全 22 NC（合成種子 `959988`, `out/neg_controls.out` に `NC-S1..S18` ＋ `NC-P22-1..P22-4` 厳密 22 行＋`ALL_22_NC_PASS`）**:
  - 既存 `S95-2` 継承 18 本（`S95-2` 仕様書 §5.1 準拠で P2-2 化）：`NC-S1`（`in-place == deepcopy` 一致＋1 bit 改ざん拒否＋`W_ZERO == CIRCUIT_NOCTL` 一致）, `NC-S2`（2400-bit 胞子改ざん 3 種拒否）, `NC-S3`（`SporeRegistry` 二重/未登録/別腕/同世代/別種子/退役拒否）, `NC-S4`（`CONT_LIN30` 次元/型/境界 `±1024`/閾値 `z∈{-1,0,1}`）, `NC-S5`（`OFF` プローブ NC＋改ざん拒否）, `NC-S6`（Gen 0 `W=0` プローブ NC＋改ざん拒否）, `NC-S7`（`OFF` リーク拒否）, `NC-S8`（`YOKED-2D` リーク・`s_intero` 誤置換拒否）, `NC-S9`（`n_cost = 6` 免除/偽装拒否）, `NC-S10`（`C_req` 逸脱＋13 不変契約改ざん拒否）, `NC-S11`（全 19 凍結・`smoke.fingerprint`・`NC` 欠落/重複/過剰拒否）, `NC-S12`（種子ガード＋`O_CREAT|O_EXCL` ロック 8 並行競合）, `NC-S13`（`p_mut = 0.25` 2 ビット判定＋`U33`/`U5` 拒否サンプリング境界＋非選択行不変＋`try_spore!` 遅延）, `NC-S14`（Wilcoxon 解析値・`:extinct` vs `nonextinct_shortfall >= 5`・7 区分優先順）, `NC-S15`（外部資本台帳 2 層防御 `+2^-30 / +2^-44` 拒否）, `NC-S16`（発芽位置・トーラス境界異常拒否）, `NC-S17`（再評価 9 条件スナップショット改ざん 5 種拒否）, `NC-S18`（`E2c` 境界・両向き割れ・`n_contrib_ind < 12` 非 `INVALID` 検証）。
  - P2-2 固有 4 本：
    - `NC-P22-1`: `move_main_comp_conserved!` 2400-bit 移動改ざん 7 種拒否（`(1,1)->(0,2)` 総額同一配分改ざん含む）＋同一初期身体上の `W_ZERO (c=6) == P22_NOMUT` 全 1,000 歩ビット一致。
    - `NC-P22-2`: 独立ドナー環境タグ分離（`"S95-3a:donor_patch_dir"` ≠ `"S95-0:patch_dir"`、同一環境混入注入を拒否）。
    - `NC-P22-3`: `REEVAL_YOKED_MOVE` 自己方策ドナー整合（別個体重み・無シフト・`YOKED` 自身の物理支払い漏れを検出拒否）。
    - `NC-P22-4`: P2-2 1 ビット反転プローブの `ctl_5 = 1` ブレーキ反映（東ビット反転で北進→停止時 `flip=1, dir_score=0` 等）。
- **代表 1 系統 `956001` 単スレッド逆順決定性監査**:
  - **反転軸**：4 腕順・各世代独立スロット順・9 再評価条件順＆各条件独立スロット順・ドナー生成世代順（`64:-1:0`）。
  - **保持軸**：進化世代順 `0..63`・各論理スロット番号・各独立乱数タグ。
  - **0 不一致監査対象**：実訪問順ログの正逆反転機械確認、および実行された全独立世界（最大 `6,497` 世界：64 世代バンク 4 腕＋65 視野ドナー＋9 主再評価＋1 補助 `EVOLVED_OFF_IN_LIVE`＋24 自己移動ドナー）のキー集合・件数・`final_digest`・`spores_paid`・`track`・全移動統計の 100% 完全一致（決定性実測範囲はこの 1 系統に限定）。

---

## §5 ユーザー承認票（確定案 `S95-3a-1`〜`S95-3a-5`）

1. **`S95-3a-1`（13 不変ファイル継承と純連続進化分離）**: 凍結済み `formal/SpatialMoveConserved.lean`・`port_mapping_contract_p22.toml`・`species_aue_2d_p22.toml`・`s95_3_core.jl` および現行全 18 凍結ファイル（48 件）を 1 バイト非変更継承し、可塑性なしの P2-2 純連続進化（`spatial_p22_cont_lin30`, `n_cost = 6`）を独立隔離実験 `experiments/s95_3a_spatial_p22_evo/` として構成する。
2. **`S95-3a-2`（事後設定の事前固定数値・独立ドナー・開ループ `REEVAL_YOKED_MOVE`）**: 旧 `S95-3` dev 観測後に選定した事前固定数値 `p_mut = 0.25`（`(u >> 30) == 0`）・`N_COST_CONT = 6`・`G = 64, N_POP = 24, N_REEVAL = 24`、独立タグ `"S95-3a:donor_patch_dir"` による系統自己完結ドナー、自己方策独立環境開ループ再生 `REEVAL_YOKED_MOVE`（移動率比 `[0.8, 1.25]` 感度集計、分母/歩数 0 は除外明記）、P2-2 軸整合 1 ビット反転プローブ（`E2c`：`INVALID` 最優先判定と逃げ道封鎖＋`delta_dir` 分母＝全 `T_unique` 歩）、系統評価量 `S_cond(k)` ＆ 8 対比較・重複を除く 8 種関門（全 9 評価関門＋前提 2 関門；`EVOLVED_NOMUT`/`REEVAL_ZERO_C6` 重複開示）・7 区分総合ゲート、および独自ハッシュタグ 8 種を採択し、`decisions-log.md` へ戻し方つき記録する。
3. **`S95-3a-3`（未消費予備種子 `959605..959608` 1 回限り dev 健全性確認）**: `experiments/freeze-s95-3a-dev.txt` 凍結後、未消費予備 4 種子 `959605..959608`（合成検証専用 `959988`、評価 `956001..956016` 非接触、チューニング禁止）で 1 回限り `D0`〜`D2`（`W_ZERO_C6` 4/4 非空、`REF_C6` vs 4 対照全勝）を実施し、通過時のみ本試験仕様・S-R・凍結へ進む（本判定が保護する範囲は新試験 `S95-3a` のみ）。
4. **`S95-3a-4`（本試験 4 腕・9 再評価・全 22 NC・`smoke`・代表 `956001` 決定性）**: 仕様書＋予測 TOML 3 者 S-R → `experiments/freeze-s95-3a.txt` 凍結 → 合成 `959988` 全 22 NC（`NC-S1..S18` ＋ `NC-P22-1..4`）・`smoke`（`G = 4`）・排他ロック・`codex-lab` 独立 I-R → 本番 1 回限り実行（12T）＋代表 1 系統 `956001` 単スレッド逆順決定性監査（反転軸/保持軸および全キー・ダイジェスト・`spores_paid`・`track` 0 不一致照合）。
5. **`S95-3a-5`（種子区分と絶対非変更境界）**: dev `959605..959608`（1 回限り消費）・合成 `959988`（`GS-INPLACE`/NC/`smoke` 専用、dev/eval 非消費・隔離）・評価 `956001..956016`（1 回限り消費；既消費 `959601..959604`, `959989` 再利用禁止）、余白 `956017..956024` 未使用温存。絶対非変更境界・`phenomenal_claim = :not_certified` 固定。
