# D-S95-3-SPATIAL-REDESIGN（r1.1・3 者 D-round 2 往復合意確定版）: Phase 2 環境・行動機構の再設計（P2-2 エネルギー有償・主連結成分 1 サイト保存並進＋厳格 `EROSION` 環境）

- **改訂履歴**:
  - **r0**（2026-12-07、`neon-lab` 初稿）
  - **r1**（2026-12-07、D-round Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261207-201647-medium.json` P2 `BLOCK`, P1/P3/P4/P5/P6 `REVISE`］・`codex-lab`［`.codex-turns/20261207-201646-medium.jsonl` P1 `ACCEPT`, P2/P4/P5 `BLOCK`, P3/P6 `REVISE`］の全 BLOCK 3 領域・全 REVISE を完全解消）
  - **r1.1**（2026-12-07、Round 2 最終収束：`claude-lab`［`.claude-turns/20261207-204146-low.json` `P1/P2/P3/P4/P6 ACCEPT`, `P5` 承認票文言軽微修正, `BLOCK 0`］・`codex-lab`［`.codex-turns/20261207-204145-low.jsonl` `P2/P5/P6 ACCEPT`, `P1/P3/P4` 軽微精密化 3 点, `BLOCK 0`］の全 5 点を反映して確定）：
    1. **P1 精密化**: 旧 P2-1 条件との差は `EROSION` と `INIT_OFFSET` の両方が異なるため「環境条件（`EROSION`＋`INIT_OFFSET`）の合成効果」と正確表記し、同一環境下での R1 対 R2 の差を「移動機構差」と明確分離。
    2. **P2 明確化**: 盤の端を越える並進は衝突や Port 境界ではなく **24×24 トーラス周期境界 `mod 24`** で折り返す旨を §2.3 に 1 行明記。
    3. **P3 精密化**: 即時逆行率の分母を「パッチ静止区間（非移動歩）において、連続する 2 歩 `(t-1, t)` の双方で実並進が成立した歩対の総数 `N_consec_moves`（静止・不成立を挟む歩対は除外）」、分子を「そのうち `(vx_t, vy_t) == (-vx_{t-1}, -vy_{t-1})` の回数 `N_rev`」と固定し、**`N_consec_moves == 0` は「評価不能（`NA [zero_consec_moves]`）」として `< 0.10` による懸念棄却から除外**（総成立移動回数 `n_moves` は別併記）。
    4. **P4 精密化**: `verify_move_settlement` へ **セル個別引落一致 `∀ i ∈ comp_main, bf(B_pre[i]) - bf(B_post[T(i)]) == bf(Float64(u[i]) / 256.0)`** を追加し、`GS-INPLACE` の改ざん拒否テストに「2 セル予定配分 `(1, 1)` を `(0, 2)` へすり替えた総額同一改ざんの検出拒否」を必須化。
    5. **P5 統一**: 承認票 `S95-3-4` の文言を §3 `D2` と完全一致（4 対照 `NOCTL_C4`, `OFF`, `YOKED-2D`, `YOKED-MOVE` すべてで `S`・`T` 双方優位＋種子別各 `>= 3/4` 勝、加えて `NOCTL_C4` は `10*S_noctl < 7*S_ref ∧ 10*T_noctl < 7*T_ref`）へ統一。
- **位置づけ**: 4 実験連続の収束結論（`S95-0/1/2` `HOLD_NO_SPATIAL_GAIN` および `S95-2b` dev `STOP_REDESIGN [D2: 230/325 = 0.7077 >= 0.70]`）と合流設計図 [`D-PHASE2-CONVERGENCE-BLUEPRINT.md`](D-PHASE2-CONVERGENCE-BLUEPRINT.md)（r2.1 §3.2・§4.2）を受け、2026-12-07 ユーザー選択 **案 A（Phase 2 環境・行動機構の再設計）** を具体化する設計書。
- **状態**: **3 者 D-round 2 往復合意確定（`BLOCK 0`、承認票 `S95-3-1`〜`S95-3-5` ユーザー判断待ち；未承認・未凍結・未実装）**。
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/*.lean`（新規独立ファイル `formal/SpatialMoveConserved.lean` のみ追加）・現行系列 **全 17 既存凍結ファイル（42 件）**・`experiments/s92_common/`・`experiments/s95_0..s95_2b` 全ファイル・未使用主列種子（`1600–1617`, `2860–2899`）・既消費および温存済み過去種子は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §0 確認した事実・推論・提案（反証条件つき）

### 0.1 確認した事実（`S95-0..S95-2b` 実測および実コード確認）
1. **現行 P2-1 環境での `NOCTL` 産出と理想解の限界（実測値）**:
   - `S95-0/out/dev_check.out`（L41, L45, L49, L53）：受動成長 `NOCTL` は 3×3 餌パッチとの接触率が `contact = 0.007`（7 歩 / 1,000 歩）のまま 1,000 歩完走して `48〜50` 胞子を産出した（`S95-2` 本番では `22,537` 胞子）。
   - `S95-2` 本番の `REF_TRACK` ドナーは 1,040 軌跡で `3,526` 回死亡リスタート（平均 3.4 回/軌跡）。
   - `S95-2b` dev（`dev_log.md`）：`n_cost = 8` の理想解 `W_REF_TRACK_C8`（`S_ref = 325`）は `NOCTL_C4`（`S_noctl = 230`）に対し `230/325 = 0.7077 >= 0.70` で `D2 FAIL`（`STOP_REDESIGN`）。さらに `D3` で Antithetic ゼロドリフト生涯可塑性（`SHUF` バイアス `-2.125`）が実 $\Delta M_B$ に従った結果、4/4 種子すべてで `bias > 0`（平均 `+14.125`）・3/4 で `retract < 0`（平均 `-26.5`）へ自発学習し、`S95-2` 純連続進化（`W[d,6] = +31.80`）と同一方向へ収束した。
2. **実コードの拡張境界（直接確認済み）**:
   - `core/matter.jl:49-51` の `make_world(; reservoir = 2000.0, spontaneous = false, kw...)` は `MATTER_DEF` 定数（`EROSION` 等）をキーワード引数で設定する公式 API を持ち、`core/matter.jl` 本体を 1 バイトも変更せずに環境侵食率を設定できる。
   - `s95_0_core.jl:45, 82` の `INIT_OFFSET` は `const` のため、`s95_0_core.jl` を変更せず隔離モジュール側に新規 `patch_centers_p22` / `make_env_p22` を定義する必要がある。
   - `s95_0_core.jl:170-175` の `sector4` は引き分け（`|dx| == |dy|`）を E/W 側へ寄せるため、距離 1 の輪で E/W が 3 サイト・S/N が 1 サイトとなる。
   - `formal/check.sh:12-15` は `formal/*.lean` を全自動検査するため、既存 `formal/*.lean` 非変更のまま新規独立 Lean ファイルを追加・検証できる。

### 0.2 推論（背景スープ収支の理論目安と候補 R1 vs 主提案 R2）
1. **背景スープ収支の理論目安（細胞結合・移流を無視した供給/侵食比の上限見積もり）**:
   - 現行 `EROSION = 0.002`（半減期 $\approx 347$ 歩）× `0.81 mu/step` では供給/侵食収支上限が `0.81 / 0.002 = 405 mu` と極めて高く、場全体に残留した自由物質 $A$ が静止 `NOCTL` を養う要因と推論される。`EROSION_P22 = 0.02`（半減期 $\approx 34.7$ 歩）では同収支上限が `40.5 mu`（1/10）へ縮むが、これは収支目安に過ぎず、実際の局所濃度・Gen 0 初回胞子確保・`NOCTL` 低下は `D1`/`D2` で実測判定する。
2. **候補 R2（P2-2 主連結成分保存並進 M1 ＋ 厳格 `EROSION`）を単一主提案とする根拠と識別限界の明示**:
   - P2-1 は「前縁分裂＋後端 `bind = 0` 溶解」という自爆型移動のため、侵食率だけを上げる R1 では `REF_TRACK` 自身の自爆死リスクが残る懸念がある。一方 R2 は「エネルギー有償の主連結成分 1 サイト保存並進」と厳格環境条件（`EROSION = 0.02, INIT_OFFSET = 1`）を同時に変えるため、**dev 通過しても環境条件の合成効果と並進機構単独の効果は R2 単独では一意識別できない**。この切り分けのため、`D3`（判定非使用の記述診断）に **R1 記述対照（P2-1 × `EROSION = 0.02, INIT_OFFSET = 1`）** を併記し、同一環境下での R1 対 R2 の差を「移動機構差」、旧 P2-1 条件との差を「環境条件（`EROSION`＋`INIT_OFFSET`）の合成効果」として分離報告する。

### 0.3 提案と反証条件（事前拘束・全節統一）
- **単一主提案**: 選択バイアス防止のため、候補 R2（P2-2 エネルギー有償・主連結成分 1 サイト保存並進 M1 ＋ `EROSION_P22 = 0.02, INIT_OFFSET_P22 = 1`）を事前固定する。
- **2 段階検証**:
  - **第 1 段（Lean 証明 ＋ バイアスフリー dev 1 回限り検証）**: `formal/SpatialMoveConserved.lean`（`sh formal/check.sh` 通過・`sorry` ゼロ）→ Julia 実装 → `sh core/check/run.sh`（既存コア回帰無傷）＆`GS-INPLACE`（合成種子 `959989`）→ `experiments/freeze-s95-3-dev.txt` 凍結 → 新規 dev 種子 `959601..959604` 1 回限り実行。
  - **第 2 段（dev `PROCEED_SPEC` 通過後）**: 評価種子 `956001..956016` による本試験（`CONT_LIN30` 純連続進化 vs Antithetic 3 因子生涯可塑性）を別途 S-R・凍結・I-R で実施する。
- **反証条件・撤退基準（§3 `D0`〜`D2`・承認票と完全統一）**:
  1. `formal/SpatialMoveConserved.lean` の `sh formal/check.sh` 失敗、または既存 `formal/*.lean`・`core/`・既存 17 凍結ファイルへの 1 バイト差分。
  2. `GS-INPLACE` 不一致、または移動・胞子の 2400-bit MPFR 厳密決済の 1 件以上の失敗、または歩全体保存則 `>= 1e-9`。
  3. dev 4 種子 `959601..959604` において、以下のいずれか 1 つでも未達なら **`STOP_REDESIGN`** とし本試験へ進まない：
     - (`D1`) `W_ZERO_C6`, `W_ZERO_C8_OFF`, `W_ZERO_C8_LIVE` の Gen 0 非空保証（`spores_paid >= 1`）が各 `4/4` 未満。
     - (`D2a` 対 `NOCTL_C4`) 4 種子合計で `S_ref <= 0` または `T_ref <= 0` または `10 * S_noctl >= 7 * S_ref` または `10 * T_noctl >= 7 * T_ref`、あるいは種子別で `S_ref(seed) > S_noctl(seed)` が `< 3/4` または `T_ref(seed) > T_noctl(seed)` が `< 3/4`。
     - (`D2b` 対 `OFF` / `YOKED-2D` / `YOKED-MOVE`, 全対照 `n_cost = 8`) 3 対照それぞれについて、4 種子合計で `S_ctrl >= S_ref` または `T_ctrl >= T_ref`、あるいは種子別で `S_ref(seed) > S_ctrl(seed)` が `< 3/4` または `T_ref(seed) > T_ctrl(seed)` が `< 3/4`（特に `YOKED-MOVE` が `S_ref` 以上を出した場合、視覚因果の主張は成り立たない）。

---

## §1 新規未使用種子とハッシュタグ体系（両ブランチ＋全作業木衝突 0 確認済み）

`git grep -lw main AUE-1st` および全作業木 `rg -nw --no-ignore --hidden -g '!.git'` にて **完全 0 ヒット（`RG_WORKTREE_COLLISION_ZERO` かつ `GIT_BRANCH_COLLISION_ZERO`）** を確認済み：
- **dev 1 回限り健全性確認用（4 種子、変異進化腕非実行）**: `959601..959604`
- **本番評価用（16 系統、dev 段階では完全未開封・再利用禁止）**: `956001..956016`（代表逆順対象：`956001`）
- **評価余白（未使用温存）**: `956017..956024`
- **予備テスト種子（未開封温存）**: `959605..959608`
- **`smoke`・負対照・`GS-INPLACE` 専用合成種子**: `959989`（予備 `959988` 未使用温存）
- **dev 段階独自ハッシュタグ**:
  - `"S95-3:yoked_shift"`（`YOKED-2D`・`YOKED-MOVE` 循環シフト `[250, 750]`）
  - `"S95-3:rand_walk"`（`D3` 乱歩対照の方向抽選）
  - `"S95-3:dev_shuf"`（`D3` 単世代可塑性ペア順シャッフル）
  - `"S95-3:dev_diag"`（`D3` 単段 1 行変異子 24 体診断）
  - 可塑性ペア抽選タグ `"S95-3:plast_row"`, `"S95-3:plast_sign"`（環境パッチ方向タグ `"S95-0:patch_dir"` は `s95_0_core.jl` 継承）

---

## §2 主提案 R2（P2-2 主連結成分 1 サイト保存並進 M1 ＋ 厳格 `EROSION` 環境）の厳密仕様

### 2.1 不変継承・新設写像契約 `port_mapping_contract_p22.toml`・新種 `species_aue_2d_p22.toml`
- **1 バイト不変継承（起動時 64 桁 SHA-256 照合対象 9 ファイル）**:
  - `core/matter.jl` (`00e14d20...`), `core/jsmath.jl` (`65cc0230...`)
  - `experiments/s95_0_spatial_2d/{s95_0_core.jl, port_mapping_contract.toml, species_aue_2d.toml}`
  - `experiments/s95_2_spatial_cont/{s95_2_core.jl, species_aue_2d_p2b.toml}`
  - `experiments/s95_2b_lifetime_plasticity/{s95_2b_core.jl, species_aue_2d_p2b_plast.toml}`
- **新設写像契約 `experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml`（P2-2 出力意味論の明文化）**:
  - 旧 `port_mapping_contract.toml` は 1 バイトも変更せず保持し、`derived_from_mapping_sha256 = "c6e0cc6b..."` として参照する。
  - Port 名集合・添字・値域・歩頭読取時点（入力 5：`s_E, s_W, s_S, s_N, s_intero`、出力 7：`ctl_E, ctl_W, ctl_S, ctl_N, ctl_retract, alive, constituents`）を継承しつつ、**P2-2 出力意味論**（`ctl_1..4`＝正味並進指令 `vx = ctl_E - ctl_W, vy = ctl_S - ctl_N`、`ctl_5`＝停止ブレーキ `hold`、`SC.step!` へは `SC.NOCTL` を渡す）を明文化して独立の SHA-256 を確定する。
- **新設種契約 `experiments/s95_3_spatial_p22/species_aue_2d_p22.toml`**:
  - `species_id = "AUE-2D-Spatial-P22-MoveConserved"`, `spec_version = "0.4.0"`
  - `derived_from = "AUE-2D-Spatial-P21-ContLin30-Plast3F"`, `derived_from_sha256 = "d6e521f1..."`
  - `mapping_spec_hash = <sha256(port_mapping_contract_p22.toml)>`（起動時全文照合）
  - `allowed_organ_types = ["spatial_p22_cont_lin30", "spatial_p22_cont_lin30_plast3f"]`
  - `[ports]`, `[budget]`, `[dormancy]`, `substrate`, `individual_boundary`, `phenomenal_claim = "not_certified"` は `species_aue_2d.toml` と完全同一。

### 2.2 厳格環境候補定数（`core/matter.jl`・`s95_0_core.jl` 無変更）
- **`EROSION_P22 = 0.02`**（`SC.make_world(; reservoir = 2000.0, spontaneous = false, EROSION = 0.02)` 経由で指定）
- **`INIT_OFFSET_P22 = 1`**（隔離モジュール `s95_3_core.jl` に新規 `patch_centers_p22(dirs)` / `make_env_p22(seed, g)` を定義し `s95_0_core.jl` の `const INIT_OFFSET` は変更しない；区間 0 移動 12＋初期 1＝13 `> 12` で全 4 方向トーラス境界跨ぎを数学的保証）
- パッチ形状 3×3、`PATCH_AMT = 0.09`, `T_MOVE = 20`, `T_SEG = 250`, `T_GEN = 1000`, `RESERVOIR = 2000.0`, `R_SENSE = 6`, `INTERO_THETA_A = 0.09` は `s95_0_core.jl` から無変更継承。

### 2.3 P2-2 主連結成分 1 サイト保存並進 `move_main_comp_conserved!` の厳密仕様
1. **制御出力 `c = (ctl_E, ctl_W, ctl_S, ctl_N, ctl_5) ∈ {0, 1}^5` から指令ベクトル `(vx, vy)`**:
   - `SC.step!(w, sources, SC.NOCTL)` を実行（分裂・結合は `core/matter.jl` の局所物理 `NOCTL` に委ねる）。
   - `ctl_5 == 1`（停止ブレーキ）のとき `(vx, vy) = (0, 0)`；`ctl_5 == 0` のとき `vx = ctl_E - ctl_W ∈ {-1, 0, +1}`, `vy = ctl_S - ctl_N ∈ {-1, 0, +1}`。
   - `W = 0` / `CIRCUIT_NOCTL`（`1,1,1,1,0`）および `STATIC_HOLD`（`0,0,0,0,0`）はいずれも `(vx, vy) = (0, 0)`（恒等遷移・移動費 `0`）。
   - 理想参照方策 **`W_REF_TRACK_P22`**: `W[d, d] = +256, W[d, 6] = -128`（`d = 1..4`）、行 5 は全 `0`（`ctl_5 = 0`）。
2. **`move_main_comp_conserved!(w, vx, vy)`（`SC.step!` 直後・`SC.kc_upkeep!` 直前に実行）**:
   - **主連結成分 `comp_main` の一意特定**: `step!` 直後の生存サイト集合 `body = {i | w.C[i] != 0}` を 4 近傍連結成分分解し、**サイズ最大（同サイズ時は最小サイト index `minimum(comp)` が最小）の単一 4 連結成分を `comp_main`** とする（`body = ∅` なら何もしない）。併せて `n_components > 1` となった歩数を `multi_comp_steps` として記録する。
   - **盤端の扱い（周期境界）**: 24×24 格子はトーラスであるため、盤の端を越える並進は衝突や Port 境界ではなく **周期境界 `((x + vx) mod 24, (y + vy) mod 24)`** により反対側へ折り返す（折り返し先が他成分 `body \ comp_main` と重なる場合のみ下記衝突条件が発動する）。
   - **恒等遷移条件（以下のいずれか 1 つでも該当すれば無徴収・状態完全不変）**:
     1. `l1 = abs(vx) + abs(vy) == 0` または `isempty(comp_main)`（指令静止）
     2. **他成分衝突**: 移動先集合 `T(comp_main) = {shift(i, vx, vy) | i ∈ comp_main}` が他成分 `body \ comp_main` と 1 サイトでも重なる場合（`move_blocked_collision += 1`）
     3. **エネルギー不足**: `MOVE_COST_CELL = 1.0 / 256.0`（$2^{-8}$）、`need_units = l1 * length(comp_main)`。`comp_main` 内各セル $i$ の 2400-bit 厳密支払可能 `1/256` 単位数 `q256(B[i])`（`B - u/256 >= THETA_EXIST` かつ `bf(B - u/256) == bf(B) - bf(u/256)` 厳密保証）の合計が `need_units` 未満の場合（`move_blocked_energy += 1`）
     4. **Port 厳密加算境界**: `port_exact_256(w.port.reservoir, need_units)`（`bf(r + need_units/256) - bf(r) == bf(need_units/256)`）不成立の場合（`move_blocked_port += 1`）
   - **成立時の 2 パス配分・並進・2400-bit 許容差ゼロ検証**:
     1. **2 パス配分（`comp_main` サイト昇順）**: 1 パス目 `u1[i] = min(q256[i], l1)`、残額 `rem = need_units - Σ u1` を 2 パス目で昇順サイトから `u2[i] = min(q256[i] - u1[i], rem)` 回収し、`u[i] = u1[i] + u2[i]` とする（`i ∉ comp_main` は `u[i] = 0`）。
     2. **徴収と返還**: `comp_main` のみ `w.B[i] -= Float64(u[i]) / 256.0`、`port_give!(w.port, Float64(need_units) / 256.0)`。
     3. **非衝突並進**: `comp_main` の `(C[i], B[i])` を `T(i)` へ移し、`comp_main \ T(comp_main)` を `(0x00, 0.0)` へクリア（`body \ comp_main` および `w.A` は 1 ビットも触らない）。
     4. **独立 2400-bit MPFR 許容差ゼロ検証 (`verify_move_settlement`)**: ①**セル個別引落一致 `∀ i ∈ comp_main, bf(B_pre[i]) - bf(B_post[T(i)]) == bf(Float64(u[i]) / 256.0)`**（予定配分 `(1, 1)` を `(0, 2)` へすり替える総額同一改ざんを含む一切の配分逸脱を検出）、②総引落和 `debit_exact == bf(need_units / 256.0)`、③Port 増分 `bf(port_post) - bf(port_pre) == bf(need_units / 256.0)`、④総物質 `exsum(A_post) + exsum(B_post) + bf(port_post) == exsum(A_pre) + exsum(B_pre) + bf(port_pre)`、⑤全 `i ∈ comp_main` の `bf(B_post[T(i)]) >= bf(THETA_EXIST)`、⑥非対象サイト・`A` のビット不変を **許容差ゼロ（`==`）** で毎移動検証する。

### 2.4 新規独立 Lean 形式検証（正本順序厳守：`formal/SpatialMoveConserved.lean`）
- 既存 `formal/*.lean` は 1 バイトも変更せず、新規独立ファイル **`formal/SpatialMoveConserved.lean`** を作成し、**`statement → sh formal/check.sh → sorry ゼロ証明 → Julia 実装 → sh core/check/run.sh ＆ GS-INPLACE`** の正本順序を守る。
- **証明すべき 5 定理（整数/有理数モデル、空サイト・他成分・全分岐を明示）**:
  1. **`torus_shift_bijective`**: $T_{vx, vy}$ の全単射性（逆写像 $T_{-vx, -vy}$）および 4 近傍隣接関係保存。
  2. **`two_pass_allocation_valid`**: `comp_main` 上で `Σ q_i >= need`（`q_i >= 0`）のとき、2 パス配分アルゴリズムが `∀ i ∈ comp_main, 0 <= u_i <= q_i`・`∀ i ∉ comp_main, u_i = 0`・`Σ_{i ∈ comp_main} u_i = need` を満たすこと。
  3. **`move_step_conserves_total_matter`**: 成立分岐（非衝突・支払可能・Port 厳密加算可）および全不成立分岐（静止・衝突・エネルギー不足・Port 境界＝恒等遷移）を統合した単一遷移関数について、`sum A + sum B' + port' = sum A + sum B + port` が厳密成立すること。
  4. **`move_step_preserves_support_and_exist`**: 成立分岐では `i ∈ comp_main` のみ `0 <= d_i <= B_i - θ`（他は `d_i = 0`）のもとで、移動後の `B'` が `T(comp_main)` 上で `>= θ`・他成分 `body \ comp_main` 上で不変・空サイト上で `= 0` を保つこと（不成立分岐は恒等）。
  5. **`noctl_and_brake_identity`**: `c = (1,1,1,1,0)`, `(0,0,0,0,0)`, `ctl_5 = 1` のいずれでも `vx = vy = 0` かつ恒等遷移・徴収 `0` となること。

---

## §3 バイアスフリー 1 回限り dev 健全性確認（テスト種子 `959601..959604` のみ）

**必須実行順序（チューニング厳禁・評価種子 `956001..956016` 完全非接触）**:
1. `formal/SpatialMoveConserved.lean` 作成・`sorry` ゼロ証明・`sh formal/check.sh` 通過。
2. `experiments/s95_3_spatial_p22/{port_mapping_contract_p22.toml, species_aue_2d_p22.toml, dev_predictions.toml, s95_3_core.jl, dev_check.jl}` を整備し、`sh core/check/run.sh`（既存コア回帰無傷）および合成種子 `959989` の `--mode gs_inplace` を通過。
   - **`GS-INPLACE` 必須試験**: ①全 9 不変ファイル＋新設 2 TOML 照合＋改ざん拒否、②2400-bit 移動決済検証＋改ざん拒否（衝突・エネルギー不足・Port 境界・他成分無傷・`q256` 境界・**2 セル予定配分 `(1, 1)` を `(0, 2)` へすり替えた総額同一改ざんの検出拒否**）、③**静止パッチ真上合成単体試験での即時逆行率計測**（分母 `N_consec_moves`＝パッチ静止区間で連続 2 歩 `(t-1, t)` ともに実並進成立した歩対数［静止・不成立を挟む歩対除外］、分子 `N_rev`＝そのうち `(vx_t, vy_t) == (-vx_{t-1}, -vy_{t-1})` の回数；**`N_consec_moves == 0` は「評価不能 `NA [zero_consec_moves]`」として `< 0.10` 懸念棄却から除外**し、総成立移動回数 `n_moves` を別併記；`N_consec_moves >= 1 ∧ N_rev / N_consec_moves < 0.10` なら P3 往復懸念を棄却、`>= 0.10` なら開示）、④`in-place` vs `deepcopy` 全 1,000 歩・全状態・全移動・全胞子決済 100% ビット一致、⑤腕順逆転一致。
3. **`experiments/freeze-s95-3-dev.txt` 凍結（厳密 6 行 SHA-256）**: `formal/SpatialMoveConserved.lean`, `port_mapping_contract_p22.toml`, `species_aue_2d_p22.toml`, `dev_predictions.toml`, `s95_3_core.jl`, `dev_check.jl` の全 6 ファイルを事前凍結し、既存 17 凍結ファイルと合わせ全 18 凍結ファイルを照合。
4. **dev 4 種子 `959601..959604` 1 回限り実行（`--mode run`）**:
   - **独立ドナー仕様（事前凍結）**: 受け手 `DEV_SEEDS[i]` のドナー環境は別種子 `donor_seed = DEV_SEEDS[mod(i, 4) + 1]`（`g = 0`）上で `W_REF_TRACK_P22 (n_cost = 8, :live, :off)` を 1,000 歩走行（死亡次歩は `(12, 12)` 初期 3 セル・`RESERVOIR = 2000.0`・当歩パッチ継続で再開）。シフトは `shift = 250 + Int(derive_u32("S95-3:yoked_shift", seed, 0, 1) % 501)`（`[250, 750]`）。`YOKED-2D` は視野 4 ビットのみ置換（自己 `s_intero` 維持）、`YOKED-MOVE` はドナー指令 `(vx, vy)` 列のみ再生（支払い・衝突は受け手身体上）。
   - **`D0`**: Lean 証明確認・`GS-INPLACE PASS`・2400-bit 移動＆胞子決済全通過・歩全体保存則 `< 1e-9`。
   - **`D1`**: `W_ZERO_C6`, `W_ZERO_C8_OFF`, `W_ZERO_C8_LIVE` が各 `4/4` 種子で `spores_paid >= 1`。
   - **`D2`**（`ref = W_REF_TRACK_P22 (n_cost = 8, :off)`、`S_ref > 0 ∧ T_ref > 0`）：
     - 対 `NOCTL_C4`（`n_cost = 4`）：`10 * S_noctl < 7 * S_ref ∧ 10 * T_noctl < 7 * T_ref` かつ種子別 `S_ref > S_noctl` `>= 3/4` かつ `T_ref > T_noctl` `>= 3/4`（`S_noctl / S_ref <= 0.50` 目安併記）。
     - 対 `OFF`・`YOKED-2D`・`YOKED-MOVE`（各 `n_cost = 8`）：それぞれ合計 `S_ctrl < S_ref ∧ T_ctrl < T_ref` かつ種子別 `S_ref > S_ctrl` `>= 3/4` かつ `T_ref > T_ctrl` `>= 3/4`。
   - **`D3`（記述診断・ゲート非影響・チューニング厳禁）**:
     1. **R1 記述対照（P2-1 × `EROSION = 0.02, INIT_OFFSET = 1`）**: `R1_REF_TRACK_C8`, `R1_NOCTL_C4` を記録し、同一環境下での R1 対 R2 の差（移動機構差）と旧 P2-1 条件との差（`EROSION`＋`INIT_OFFSET` 環境条件の合成効果）を分離報告。
     2. **`RAND-WALK` 対照（`n_cost = 8`）**: `ref` の移動回数・L1 量を揃えた無指向ランダム並進（タグ `"S95-3:rand_walk"`）の胞子数・`track`。
     3. **P2-2 挙動診断**: 身体サイズ区分別（`<=4`, `5..8`, `>=9`）移動成立率・エネルギー/衝突/Port ブロック率、パッチ非移動区間（`s % 20 != 0`）での連続移動歩対数 `N_consec_moves`・即時逆行回数 `N_rev`・即時逆行率（`N_consec_moves == 0` は `NA [zero_consec_moves]`）・総成立移動回数 `n_moves`・総移動費、`multi_comp_steps`、ドナー再開回数・方向別 ON 率。
     4. **単世代生涯可塑性診断（`W_0 = 0, n_cost = 8`）**: `LIVE_PLAST` vs `SHUF_MOD_PLAST`（タグ `"S95-3:dev_shuf"`）vs `PERT_ONLY` vs `ZERO_C8` の胞子数・`track`・`W_soma_final`（`diag`, `bias`, `brake`）。
     5. **単段 1 行変異子 24 体診断（種子 `959601`, `W_0 = 0, n_cost = 6`, タグ `"S95-3:dev_diag"`）**。
   - `D0`〜`D2` のいずれか 1 つでも失敗なら **`STOP_REDESIGN`** とし本試験へ進まない。

---

## §4 ユーザー承認票（`S95-3-1`〜`S95-3-5`、3 者合意確定版 r1.1）

1. **`S95-3-1`（不変境界・P2-2 路線採択・新設写像契約＆新種契約）**: `core/{matter,jsmath}.jl`・`s95_0_core.jl`・`port_mapping_contract.toml`・`species_aue_2d.toml`・`s95_2_core.jl`・`species_aue_2d_p2b.toml`・`s95_2b_core.jl`・`species_aue_2d_p2b_plast.toml`・既存 `formal/*.lean`・既存全 17 凍結ファイル（42 件）を 1 バイト非変更継承し、主提案 R2（P2-2 主連結成分保存並進＋厳格 `EROSION`）と新設 `port_mapping_contract_p22.toml`（独立 `mapping_spec_hash`）・`species_aue_2d_p22.toml` を採択する。
2. **`S95-3-2`（正本順序：新規独立 Lean 形式検証の先行実施）**: 新規独立ファイル `formal/SpatialMoveConserved.lean` で 5 定理（全単射・2 パス配分正当性・全分岐総物質保存・`comp_main` 限定 `B >= θ` ＆支持保存・`NOCTL`/ブレーキ恒等）を **`statement → sh formal/check.sh → sorry ゼロ証明 → Julia 実装 → sh core/check/run.sh ＆ GS-INPLACE`** の正本順序で実施する。
3. **`S95-3-3`（P2-2 M1 行動機構・厳格環境・独立ドナーの新規固定数値）**: 候補定数 `EROSION_P22 = 0.02`, `INIT_OFFSET_P22 = 1`（隔離 `patch_centers_p22`）、`MOVE_COST_CELL = 1/256`、`comp_main` 限定徴収＆トーラス周期境界非衝突並進（衝突・不足・Port 境界時は恒等遷移）・2400-bit MPFR 許容差ゼロ移動検証（セル個別引落一致含む）、`ctl_5 == 1` 停止ブレーキ、`SC.step!` へ `SC.NOCTL` 渡し、別種子巡回ドナー割当＋新タグ `"S95-3:yoked_shift"` を新規固定数値として `decisions-log.md` へ戻し方つき記録する。
4. **`S95-3-4`（事前凍結 dev 1 回限り健全性確認と統一撤退基準）**: 予測・契約・Lean・実行物の全 6 ファイルを `experiments/freeze-s95-3-dev.txt` へ SHA-256 凍結後、テスト 4 種子 `959601..959604`（評価種子 `956001..956016` 非接触・チューニング禁止）で 1 回限り `D0`〜`D2`（`W_ZERO` 3 条件各 `4/4` 非空、`W_REF_TRACK_P22 (n_cost=8)` が全 4 対照 `NOCTL_C4`, `OFF`, `YOKED-2D`, `YOKED-MOVE` のすべてに対し合計 `S`・`T` 双方優位かつ種子別各 `>= 3/4` 勝、さらに `NOCTL_C4` に対しては `10*S_noctl < 7*S_ref ∧ 10*T_noctl < 7*T_ref`）および記述診断 `D3`（R1 対照・`RAND-WALK`・サイズ別移動率・即時逆行・単世代可塑性・単段変異子）を実施し、通過時のみ第 2 段本試験の仕様・S-R・凍結へ進む。
5. **`S95-3-5`（新規消費種子と絶対非変更境界）**: dev `959601..959604`・合成 `959989`（両ブランチ＋全作業木衝突 0 確認済み・1 回限り消費）、評価 `956001..956016`（dev 段階完全未開封）・余白 `956017..956024`・予備 `959605..959608`・`959988` 未使用温存。絶対非変更境界・`phenomenal_claim = :not_certified` 固定。
