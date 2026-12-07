# D-S95-2-SPATIAL-CONTINUOUS（r1.1・3 者 D-round 2 往復合意確定版）: Phase 2b 最小 2D 空間種 `AUE-2D`（案 P2-1）における低次元連続重み表現 `CONT_LIN30` の de novo 空間行動進化

- **改訂履歴**:
  - **r0**（2026-12-06、`neon-lab` 初稿）
  - **r1**（2026-12-06、Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261206-204010-medium.json` P2/P4 `ACCEPT`, P1/P6 `REVISE`, P3 `BLOCK`］・`codex-lab`［`.codex-turns/20261206-204008-medium.jsonl` P2 `ACCEPT`, P1/P4/P5/P6 `REVISE`, P3 `BLOCK`］の全 P1〜P6 指摘および 2 件の BLOCK を完全解消）：
    1. **P1 解消**: ハッシュタグを全節で 5 種（`"S95-2:mut_gate"`, `"S95-2:mut_row"`, `"S95-2:mut_val"`, `"S95-2:pick"`, `"S95-2:reeval_pick"`）へ統一。新規種子の衝突確認を `git grep main AUE-1st` に加え未追跡 `out/`・`.tmp`・全テキストを含む作業木全体 `rg` で再実施し `RG_WORKTREE_COLLISION_ZERO` を確認。`species_aue_2d_p2b.toml` の `species_id` を **`"AUE-2D-Spatial-P21-ContLin30"`** へ明示分離（`derived_from = "AUE-2D-Spatial-P21"`, `derived_from_sha256 = "1be93051..."`）し、起動時全文ハッシュ照合および 4 継ぎ目対応表を §2.1 に明記。
    2. **P2 合意（案 2A 採択）**: 両者 `ACCEPT` を受け案 2A（純連続重み進化 4 腕単独、外付け報酬ゼロ、生涯局所可塑性は次段分離）を確定。陰性結果が反証できる射程を「指定の表現（`CONT_LIN30`）・変異則（1 出力行 6 成分 Irwin-Hall 摂動）・世代数（`G = 64`）での獲得まで」に厳密限定。
    3. **P3 両 BLOCK 完全解消**:
       - ①算術修正：$2^{32} \bmod 33 = 4$ に基づき厳密拒否閾値を **`U33_LIMIT = UInt32(4294967292)`**、行選択の $2^{32} \bmod 5 = 1$ に対し **`U5_LIMIT = UInt32(4294967295)`** とし、再抽選通し番号 **`attempt = 0, 1, 2, ...`** をハッシュ入力へ明示追加（境界前後強制入力試験を `NC-S13` へ組込）。
       - ②変異様式改訂：全 30 成分同時摂動（特定獲得行への被弾率 100%・4 方向維持率約 7% の高変異負荷）を廃止し、**1 出力行（6 成分）一様選択摂動**（`o ∈ 1..5` を一様選択しその 6 成分のみ Irwin-Hall 4 変数和摂動；特定獲得行への被弾率 `100% -> 20%`、1 段での方向追従獲得かつ他方向への付随破壊ゼロ、新ハイパーパラメータ追加ゼロ）へ変更。併せて `W = ±1024` 両端 clamp と `z ∈ {-1, 0, +1}` 境界試験を `NC-S4` へ組込。
    4. **P4 解消（再評価 8 条件化と費用分解）**: `snap(seed, "CONT_LIVE_MUT")` へ同一身体・同費用 6 の純制御対照 **`REEVAL_ZERO_C6`**（`W = 0, n_cost = 6`）を追加し、従来の低コスト 4 辺対照を **`REEVAL_NOCTL_C4`**（`CIRCUIT_NOCTL, n_cost = 4`）へ改称して再評価 8 条件とした。これにより「同身体・同費用 6 の純制御効果（`E4c: REEVAL_LIVE > REEVAL_ZERO_C6`）」「同身体上の純費用差（`REEVAL_ZERO_C6 vs REEVAL_NOCTL_C4`）」「費用ハンデ込みの低コスト 4 辺突破（`E4a: REEVAL_LIVE > REEVAL_NOCTL_C4`）」「別履歴同費用 6 対照（`E4b: REEVAL_LIVE > EVOLVED_NOMUT`および `EVOLVED_NOMUT / REEVAL_NOCTL_C4` 比）」を 1 ミリの交絡なく完全分離報告する。
    5. **P5 解消**: dev の重複閾値（`+30%` と `NOCTL < 70%`）を厳しい側の単一厳密有理条件（分母 $S_{\text{ref}} > 0$、`10 * S_noctl < 7 * S_ref` および `10 * track_noctl < 7 * track_ref`、分母 0 は即 `STOP_REDESIGN`）へ一本化。`W = 0`（`n_cost = 6`）の dev 確認は `spores_paid >= 1`（Gen 0 非空保証）と明記し、1 段変異子 24 体の事前凍結記述診断（チューニング不使用）を追加。`E2c` では `s_intero` と他 3 視野ビット固定、`s_intero = 0/1` 別の適格歩数・反転数・`delta_dir` 併記、方向無関係重み対策の `delta_dir >= 1//5` 必須明記、重み飽和による非反転観測を分母に残す規則、`n_joint_causal` 定義を厳密化。
    6. **P6 解消**: 世界数合計（本走行 `102,416`＋代表 1 系統逆順 `6,401`＝**最大 `108,817` 世界**、`S95-1` 旧実測速度に基づく概算約 `1,783 s`［29.7 分］）と前段見積もり（`dev_check`・`18 NC`・`smoke`）を分離明記。全 18 件の **`NC-S1..NC-S18` 完全対応表** を §4.5 へ新設。逆順監査は代表 1 系統 `952001` の全 64 世代バンク・65 ドナー・8 再評価を正規順で照合し決定性実測範囲はこの 1 系統に限る旨を明記。承認票 `S95-2-1`〜`S95-2-5` を全改訂へ完全同期。
  - **r1.1**（2026-12-06、Round 2 最終収束：`claude-lab`［`.claude-turns/20261206-204702-low.json` **`P1〜P6 ALL ACCEPT`**, `BLOCK 0`］・`codex-lab`［`.codex-turns/20261206-204701-low.jsonl` P1/P2/P6 `ACCEPT`, P3/P4/P5 軽微表現・ゼロ割防御, `BLOCK 0`］の軽微 4 点を反映して確定）：①`attempt` は各抽選呼び出し（`mut_row` および各 `(o, j, m)` の `mut_val`）ごとに独立して `0` から数え直す旨を明記、②80% は「指定した既獲得 1 行を選ばない確率（指定した既獲得 4 行すべてが未選択となる確率は 1/5）」、「付随破壊ゼロ」の保証は「未選択 4 行の重みおよび固定入力に対するその出力に限定」と精密化、③`EVOLVED_NOMUT / REEVAL_NOCTL_C4` 比の集計単位を 16 系統合計値（および各系統対値・対差）へ固定し分母 0 は `undefined`＋元対値・対差併記とする規則を明記、④dev ヘッドルームは厳密整数不等式（`10 * S_noctl < 7 * S_ref ∧ 10 * T_noctl < 7 * T_ref`）一本化とし丸め逆比 `> 1.4286` 表記を削除。
- **位置づけ**: `S95-0`・`S95-1` の 2 連続 `HOLD_NO_SPATIAL_GAIN` を受けたユーザー選択 **案 2（Phase 2b：`S95-2`）** の設計書。合流設計図 [`D-PHASE2-CONVERGENCE-BLUEPRINT.md`](D-PHASE2-CONVERGENCE-BLUEPRINT.md)（r2.1）および凍結済み物理基盤・Port 契約を 1 バイトも変更せず継承する。
- **状態**: **3 者 D-round 2 往復合意確定（`BLOCK 0`、承認票 `S95-2-1`〜`S95-2-5` ユーザー判断待ち；未承認・未凍結・未実装）**。
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/`・現行系列 **全 14 既存凍結ファイル（32 件）**・`experiments/s92_common/`・`experiments/s95_0_spatial_2d/` 全ファイル・`experiments/s95_1_spatial_evo_opt/` 全ファイル・未使用主列種子（`1600–1617`, `2860–2899`）・既消費および温存済み過去種子（`S92-0..6`, `S93-0`, `S94-0` テスト, `S95-0` `950001..950024` / `959001..959008` / `959999`, `S95-1` `951001..951024` / `959101..959108` / `959998`）は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §0 確認した事実・推論・提案（反証条件つき）

### 0.1 確認した事実（`S95-0`・`S95-1` 実測）
1. **P2-1 物理環境と Port 契約のヘッドルームは実在する**（`experiments/s95_0_spatial_2d/out/dev_check.out`）：
   - `core/matter.jl` 無変更・`Ctl(may_divide, bind)` のみで、`REF_TRACK`（5 辺）は受動成長 `NOCTL`（4 辺）に対し胞子 **`2.71 倍`**（`399` vs `147`）・重心追従率 **`7.2 倍`**（`0.3538` vs `0.0490`）を示し `PROCEED_SPEC` 通過済み。
2. **0/1 離散グラフ＋`CIRCUIT_NOCTL` 4 辺出発では 2 連続 `HOLD_NO_SPATIAL_GAIN`**（`S95-0-results.md`, `S95-1-results.md`）：
   - `S95-0`（`p_mut = 0.40, N_POP = 12, G = 32`）では正重み `REF14` の系統 `950012` が単独突破した一方、16 系統全体では高変異負荷とドリフトにより無変異 `NOCTL` に敗北。
   - `S95-1`（`p_mut = 0.16, N_POP = 24, G = 96`, `151,696` 世界・`8,038,813` 決済）では十分な変異供給（`6,025` 発芽変異個体＝`376.6`/系統）下でも `g = 16..95` 全期間で `b_const -> ctl_d` が **`3.74..3.79 / 4.00`（94%）に張り付き**、15/16 系統が 4 辺の谷へロックインされた（`n_joint_causal = 0/16`, `E4a = 0/16 [-144.0]`）。
3. **`in-place` エンジンの実測スループット**（`out/s95_1.out`）：
   - 12 スレッド本走行：`0.0130 s/世界`（`151,696` 世界 / `1,972.0 s`）；1 スレッド逆順：`0.0706 s/世界`（`9,481` 世界 / `669.7 s`）。

### 0.2 推論（離散の谷の本質と連続表現での 3 つの罠の事前回避）
1. **離散の谷の本質**: 0/1 離散グラフの `CIRCUIT_NOCTL` 出発では、`b_const -> ctl_d` を残したまま `s_d -> ctl_d` を足すと行動不変＋`KC` 増の弱有害となり、先に `b_const -> ctl_d` を抜くと方向分裂停止の強有害となる。
2. **連続表現における 3 つの罠と回避設計**:
   - **罠 1（連続版プラトー）**: 決定境界から遠い初期化（例：`b_d = +1, θ = 0.5`）では微小摂動で閾値を跨げない → 全 30 重みを **`W = 0`** 初期化し、**`ctl_d = Int(z_d >= 0)`（`d=1..4`）・`ctl_retract = Int(z_5 > 0)`** とすることで、Gen 0 は視野寄与 0・`CIRCUIT_NOCTL` と 100% 行動一致のまま全 5 出力が決定境界 `z = 0` 上に立つ。
   - **罠 2（スケール不変性による課金回避ハック）**: 閾値判定は正定数倍に不変のため、ノルム比例課金は重み縮小ハックを許す → 重み値非依存の **固定表現コスト `N_COST_CONT = 6` 単位**（`NOCTL` 4 単位より +50% 重い）によりハックを原理封鎖する。
   - **罠 3（全 30 成分同時摂動による破壊的変異負荷）**: 全 30 成分を同時摂動すると 4 方向すべてが毎回揺れ、獲得済み行への被弾率が 100%・4 方向維持率が約 7% に急落する → **1 出力行（6 成分）一様選択摂動** とすることで、選択行の `(b_o, w_{o,1..5})` は同時変化して 1 ステップで境界突破できる一方、指定した既獲得 1 行が未選択のまま維持される確率は 80%（なお指定した既獲得 4 行すべてが同時に未選択となる確率は 1/5）となり、未選択 4 行の重みおよび固定入力に対するその出力への付随破壊は厳密にゼロとなる。

### 0.3 提案と反証条件（案 2A 確定・非誇張射程限定）
- **本実験 `S95-2` が問うこと（案 2A：純連続重み進化 4 腕単独、外付け報酬ゼロ）**:
  - 凍結済み物理環境・`core/matter.jl`・`port_mapping_contract.toml`・P2-1 `Ctl`・2400-bit 決済を 1 バイトも変更せず固定し、外付け適応度・外付け強化報酬ゼロの純粋進化（物理淘汰＋胞子世代交代のみ）のもとで、表現を `CONT_LIN30`（`Int16` `q8` 30 パラメータ、`W_0 = 0`、固定課金 `N_COST_CONT = 6`、1 出力行 6 成分 Irwin-Hall 摂動）へ置き換えることで、16 新規評価系統において **受動成長 `NOCTL` を上回る de novo 2D 空間追従進化が全関門を通過するか**。
  - 生涯局所可塑性（C2 型・毎歩物理課金）は因果分離のため本実験には入れず、次段（`S95-2b` または Phase 3 TRM+C2）で独立検証する。
- **反証条件・撤退基準（事前拘束・非誇張限定）**:
  1. **dev 健全性関門（テスト種子 `959201..959204`、変異進化腕非実行・予測事前凍結）**: (a) `W = 0`（`n_cost = 6`）の Gen 0 非空保証が `4/4` 未満、または (b) 4 種子合計で `W_REF_TRACK`（`n_cost = 6`）に対し `CIRCUIT_NOCTL`（`n_cost = 4`）が `10 * S_noctl >= 7 * S_ref`（または `S_ref == 0`、または重心追従率 `10 * track_noctl >= 7 * track_ref` または `track_ref == 0`）なら **`STOP_REDESIGN`** とし本試験へ進まない。
  2. **本試験撤退基準**: 主 3 因果関門（`E2a ∧ E2b ∧ E2c`）のいずれか 1 つでも欠けた場合は **`HOLD_NO_SPATIAL_GAIN`** とし Phase 3（TRM 接続）へ進まない。なお陰性結果が反証できる射程は **「指定の表現（`CONT_LIN30`）・変異則（1 出力行 6 成分 Irwin-Hall 摂動、`p_mut = 0.50`）・世代数（`G = 64`）での de novo 獲得まで」** に厳密限定し、原因診断のうえで次手（生涯局所可塑性 `S95-2b` や環境・行動機構 P2-2 の再設計）を検討する。

---

## §1 新規未使用種子とハッシュタグ体系（全作業木衝突 0 確認済み）

`git grep main AUE-1st`（追跡済み全ファイル）および未追跡 `out/`・`.tmp`・ログを含む作業木全体 `rg -nw --no-ignore --hidden` にて **`RG_WORKTREE_COLLISION_ZERO`** を確認済み：
- **dev 1 回限り健全性確認用（4 種子、変異進化腕非実行）**: `959201..959204`
- **本番評価用（16 系統、1 回限り消費・再利用禁止）**: `952001..952016`（代表逆順決定性対象：`952001`）
- **評価余白（未使用温存）**: `952017..952024`
- **予備テスト種子（本試験では非使用・未開封温存）**: `959205..959208`
- **`smoke`・負対照専用合成種子**: `959997`（予備 `959996` 未使用温存）

新旧の入力キー集合は $K_{\text{S95-2}} \cap (K_{\text{S95-0}} \cup K_{\text{S95-1}}) = \varnothing$ と完全に交わらない。
`s95_2_run.jl` が使用する独自ハッシュタグは以下の **5 種に厳密統一** する（環境・ドナーの `"S95-0:patch_dir"`, `"S95-0:yoked_shift"` は凍結済み `s95_0_core.jl` から無変更継承）：
1. `"S95-2:mut_gate"`（変異採否 50%）
2. `"S95-2:mut_row"`（1 出力行選択、`attempt` 付き拒否サンプリング）
3. `"S95-2:mut_val"`（選択行 6 成分の Irwin-Hall 4 変数生成、`attempt` 付き拒否サンプリング）
4. `"S95-2:pick"`（世代交代非復元抽選）
5. `"S95-2:reeval_pick"`（独立再評価スナップショット抽選）

---

## §2 不変継承基盤・4 継ぎ目契約・`CONT_LIN30` 厳密仕様

### 2.1 不変継承と 4 継ぎ目契約・起動時全文ハッシュ照合
- **1 バイト不変継承ファイル（実測 SHA-256）**:
  - `experiments/s95_0_spatial_2d/s95_0_core.jl`: `a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db`
  - `experiments/s95_0_spatial_2d/port_mapping_contract.toml`: `c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee`
  - `experiments/s95_0_spatial_2d/species_aue_2d.toml`: `1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a`
- **`experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml`（新設・既存凍結非破壊・識別子分離）**:
  - `species_id = "AUE-2D-Spatial-P21-ContLin30"`（旧 `species_aue_2d.toml` の `"AUE-2D-Spatial-P21"` と明示分離し誤読を構造的に防ぐ）
  - `spec_version = "0.2.0"`
  - `derived_from = "AUE-2D-Spatial-P21"`
  - `derived_from_sha256 = "1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a"`
  - `mapping_spec_hash = "c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee"`
  - `allowed_organ_types = ["spatial_cont_lin30"]`
  - `[ports]`, `[budget]`, `[dormancy]`, `substrate`, `individual_boundary`, `phenomenal_claim = "not_certified"` は `species_aue_2d.toml` と完全同一。
- **4 継ぎ目の実呼出先・起動時照合対応表**:

| 継ぎ目 | 対象仕様・ファイル | 実呼出先（`s95_2_run.jl` / `dev_check.jl`） | 起動時・実行時照合条件 |
|---|---|---|---|
| **(1) `species_spec`** | `species_aue_2d_p2b.toml`（継承元 `species_aue_2d.toml`） | `verify_contracts!()` | 起動時に新種 TOML 全文 SHA-256、`species_id == "AUE-2D-Spatial-P21-ContLin30"`、`derived_from_sha256` と既存 `species_aue_2d.toml` 実測 SHA-256、および `s95_0_core.jl` 実測 SHA-256 を全一致照合。 |
| **(2) `Port` 宣言・入力刻印** | `port_mapping_contract.toml` | `SC.torus_centroid`, `SC.vision`, `SC.intero`, `SC.ctl_of` | 起動時に `mapping_spec_hash` と `port_mapping_contract.toml` 全文 SHA-256 一致、入力 5 / 出力 7 名集合・順序一致を照合。歩頭 `step_head_before_matter_step` で全入力・全出力の `binary_0_1` 値域検証。 |
| **(3) `Ledger` 3 区分終了・保存則** | 2400-bit MPFR 決済＋外部資本台帳 | `SC.select_spore!`, `SC.port_exact`, `SC.verify_settlement`, `SporeRegistry` | 毎歩 `|total + exported - total0| < 1e-9`、毎決済 2400-bit MPFR 厳密一致、Gen 0 資本 `|total - RESERVOIR| < 4 * eps(RESERVOIR)`＋2 層台帳照合、終了 3 区分（完走・物理絶滅・例外 `INVALID`）記録。 |
| **(4) `step(state, in, budget)`** | `CONT_LIN30` 推論＋`core/matter.jl` `step!` | `eval_lin30(W, inp)` → `SC.step!(w, sources, ctl)` → `SC.kc_upkeep!(w, n_cost)` | 1 歩演算量は `30` 積和（予算 `ops_per_step = 10000` 内）、`validate_lin30(W)` 毎起動照合、`n_cost = 6`（`REEVAL_NOCTL_C4` のみ `4`）の統一課金。 |

### 2.2 低次元連続重み表現 `CONT_LIN30`（厳密整数 `q8` 固定小数点）
- **状態表現（30 パラメータ = 60 bytes）**:
  - 5 出力 × 6 入力の整数配列 `W::NTuple{30, Int16}`（行優先 `idx(o, j) = (o - 1) * 6 + j`, $o \in 1..5, j \in 1..6$）、各要素 $W_{o,j} \in [-1024, +1024]$（実数換算 $[-4.0, +4.0]$、解像度 $2^{-8} = 1/256$ の 2,049 段階）。
- **推論規則（歩頭 `step_head_before_matter_step`）**:
  - 入力：$x = (s_E, s_W, s_S, s_N, s_{\text{intero}}, 1) \in \{0, 1\}^6$。
  - 厳密 `Int64` 積和：$z_o = \sum_{j=1}^6 \text{Int64}(W_{o,j}) \cdot \text{Int64}(x_j)$（$|z_o| \le 6144$、オーバーフロー・NaN・Inf・丸め差不能）。
  - 2 値制御出力：$o \in \{1..4\}$ は $\text{ctl}_o = \text{Int}(z_o \ge 0)$、$o = 5$（`ctl_retract`）は $\text{ctl}_5 = \text{Int}(z_5 > 0)$。
- **Gen 0 初期重み（`NOCTL` 100% 行動等価・無知識出発）**:
  - $W^{(0)} = \mathbf{0}_{30}$。全 32 入力パターンに対し常に `(1, 1, 1, 1, 0)` を出力し、`CIRCUIT_NOCTL` と 100% 行動一致かつ視野情報寄与 0。
- **表現力の実証（`W_REF_TRACK`）**:
  - $W_{d,d} = +256, W_{d,6} = -128$（$d=1..4$）、$W_{5,6} = +256$、他 $0$ とおけば全 32 入力で `REF_TRACK` と 100% 出力一致。
- **固定物理課金（スケール不変ハック完全封鎖）**:
  - `CONT_LIN30` 全腕のコストを重み値非依存の固定 **`N_COST_CONT = 6` 単位** とする（毎歩維持費 `SC.kc_upkeep!(w, 6)` ＝ `0.012 mu/step`、胞子決済 `SC.select_spore!(buf, w, 6)`・`SC.port_exact(r, m)`［`creq_set(6) = (6, 7)`］・`billed = 6`［`6/128 = 0.046875 mu`］・凍結済み `SC.verify_settlement(..., 6)` を無変更呼び出し）。
  - 対照 `REEVAL_NOCTL_C4` は `CIRCUIT_NOCTL`（`n_cost = 4`：`0.008 mu/step`, `4/128 mu`）で評価し、`REEVAL_ZERO_C6` は同一身体上の `W = 0`（`n_cost = 6`）で評価する。
- **1 出力行（6 成分）一様選択・厳密拒否サンプリング Irwin-Hall 摂動（腕非依存）**:
  - **変異採否（厳密 50%）**: `u_gate = SC.derive_u32("S95-2:mut_gate", seed, g, slot, emit_seq)`。`(u_gate >> 31) == 0`（すなわち $u_{\text{gate}} < 2^{31}$）なら変異、そうでなければ親 `W` の無変異コピー。
  - **出力行選択（厳密一様 $1/5$）**: **`U5_LIMIT = UInt32(4294967295)`**（$2^{32} = 5 \times 858993459 + 1$）。`attempt = 0, 1, 2, ...` を増分しつつ `u = SC.derive_u32("S95-2:mut_row", seed, g, slot, emit_seq, attempt)` を引き、初めて `u < U5_LIMIT` となった値で `o = Int(u % UInt32(5)) + 1`（$o \in \{1..5\}$）を確定する。
  - **選択行 6 成分の Irwin-Hall 4 変数和摂動（厳密一様 $1/33$ × 4）**: **`U33_LIMIT = UInt32(4294967292)`**（$2^{32} = 33 \times 130150524 + 4$）。選択された行 `o` の各成分 `j = 1..6` のみに対し、各 `m = 1..4` で `attempt = 0, 1, 2, ...` を増分しつつ `u = SC.derive_u32("S95-2:mut_val", seed, g, slot, emit_seq, o, j, m, attempt)` を引き、初めて `u < U33_LIMIT` となった値で $u_{j,m} = \text{Int}(u \bmod 33) - 16 \in \{-16..+16\}$ を得る。$\delta_j = \sum_{m=1}^4 u_{j,m} \in [-64, +64]$（標準偏差 $\approx 19.044 \approx 0.0744$）を加算し `Int16(clamp(Int(W[o,j]) + δ_j, -1024, 1024))` とする（非選択 4 行 24 成分は無変更）。※`attempt` は各抽選呼び出し（`mut_row` 1 回、および各 `(o, j, m)` の `mut_val` ごと）に独立して `0` から数え直す。

---

## §3 バイアスフリー 1 回限り dev 健全性確認（テスト種子 `959201..959204` のみ）

承認後・本仕様凍結前に、**評価種子 `952001..952016` 非接触・変異進化腕非実行（チューニング厳禁）** のもと、事前凍結 `experiments/freeze-s95-2-dev.txt`（`dev_predictions.toml`, `species_aue_2d_p2b.toml`, `dev_check.jl`）を作成して 1 回限り実行する：
1. **`GS-INPLACE`（合成種子 `959997`）**: `CONT_LIN30`（`W = 0` および `W_REF_TRACK`、`n_cost = 6`）の `in-place` エンジンと `deepcopy` 参照実装が全 1,000 歩・全状態・全決済で 100% ビット一致すること。
2. **Gen 0 非空保証（`W = 0`, `n_cost = 6`）**: テスト 4 種子 `959201..959204` すべてで `spores_paid >= 1`（`4/4` で Gen 0 空バンクにならないこと）。併せて `CIRCUIT_NOCTL`（`n_cost = 4`）比の産出比を記述記録する。
3. **物理ヘッドルーム維持確認（単一厳密整数不等式）**: 4 種子合計で `W_REF_TRACK`（`n_cost = 6`）の総胞子数 $S_{\text{ref}}$ と総追従歩数 $T_{\text{ref}}$ を分母とし、$S_{\text{ref}} > 0 \land T_{\text{ref}} > 0$（0 なら即 `STOP_REDESIGN`）のもと、対照 `CIRCUIT_NOCTL`（`n_cost = 4`）の総胞子数 $S_{\text{noctl}}$・総追従歩数 $T_{\text{noctl}}$ が **`10 * S_noctl < 7 * S_ref`** かつ **`10 * T_noctl < 7 * T_ref`**（合流設計図 r2.1 §4.2 の厳しい側 `NOCTL < 70%` の厳密整数不等式；逆比は丸め近似を使わず、正の分母での厳密比 $S_{\text{ref}} / S_{\text{noctl}} > 10/7$、$S_{\text{noctl}} = 0$ の場合は逆比未定義のまま通過）を満たすこと。
4. **単段変異子 24 体の事前凍結記述診断（チューニング不使用）**: テスト種子 `959201` 環境上で、`W = 0` 親から本設計の 1 出力行 6 成分摂動（`p_mut = 1.0` 強制変異タグ `"S95-2:dev_diag"`）で生成した単段変異子 24 体を 1 世代走行させ、初期 4 方向 ON 維持率・視野応答発現率・胞子産出分布を事前凍結予測のもと記述記録する（本診断は挙動の健全性確認のみであり、結果を見て `σ` や様式を調整することは禁止）。
5. 項目 1〜3 のいずれか 1 つでも失敗した場合は **`STOP_REDESIGN`** とし、本仕様へ進まず D-round へ差し戻す。

---

## §4 4 腕構成・独立再評価 8 条件・関門・計算量概算・全 18 NC 対応表

### 4.1 4 腕構成（16 系統 × 4 腕 ＝ 64 系統ラン、`G = 64, T_GEN = 1000, N_POP = 24`）
1. **`CONT_LIVE_MUT`**（`CONT_LIN30`, `W_0 = 0`, `n_cost = 6`, 自己視野, `p_mut = 0.50`）
2. **`CONT_OFF_MUT`**（`CONT_LIN30`, `W_0 = 0`, `n_cost = 6`, 視野 `(0,0,0,0)` 遮断, `p_mut = 0.50`）
3. **`CONT_YOKED_MUT`**（`CONT_LIN30`, `W_0 = 0`, `n_cost = 6`, `YOKED-2D` 置換, `p_mut = 0.50`）
4. **`CONT_LIVE_NOMUT`**（`CONT_LIN30`, `W_0 = 0` 無変異固定, `n_cost = 6`, 自己視野）

- 全腕とも自己 `s_intero = Int(mean_A_pre < 0.09)` を維持。Gen 0 同一性（`GS-3`）：`g = 0` は全 4 腕が `W = 0, n_cost = 6` の同一物理軌跡を辿り、変異 3 腕の `bank_0` 内容は 100% 一致する。ドナーは凍結済み `SC.make_donor`（`REF_TRACK` 5 辺）を使用。

### 4.2 独立再評価 8 条件（`g_reeval = 64`, `bank_63`, `NOMUT`, 最大 `N_REEVAL = 24` 個体、128 ラン）
- `snap(seed, "CONT_LIVE_MUT")` へ適用（5 条件）：
  1. **`REEVAL_LIVE`**（進化重み `W`, 自己視野＋1 ビット視野反転プローブ, `n_cost = 6`）
  2. **`REEVAL_OFF`**（進化重み `W`, 視野遮断, `n_cost = 6`）
  3. **`REEVAL_YOKED_2D`**（進化重み `W`, `YOKED-2D` 置換, `n_cost = 6`）
  4. **`REEVAL_ZERO_C6`**（同一 24 胞子の初期身体上に **`W = 0, n_cost = 6`** を適用 ＝ **同身体・同費用での純制御効果対照**）
  5. **`REEVAL_NOCTL_C4`**（同一 24 胞子の初期身体上に **`CIRCUIT_NOCTL` 4 辺, `n_cost = 4`** を適用 ＝ **+50% 費用ハンデ込みの低コスト受動成長対照**）
- 他進化腕スナップショットへ適用（3 条件）：
  6. **`EVOLVED_OFF`**（`snap(seed, "CONT_OFF_MUT")` を `OFF, n_cost = 6` で再評価）
  7. **`EVOLVED_YOKED`**（`snap(seed, "CONT_YOKED_MUT")` を `YOKED-2D, n_cost = 6` で再評価）
  8. **`EVOLVED_NOMUT`**（`snap(seed, "CONT_LIVE_NOMUT")` を `LIVE, n_cost = 6` で再評価）

### 4.3 統計検定・強化 `E2c` プローブ・8 関門・総合ゲート・費用分解
- **対比較 3 要件（IUT、`S95-1` 同一）**: 物理絶滅=`0`、例外/欠測=`INVALID`。16 系統対差 $d_k$ で ①`count(d_k > 0) >= 12`（同値非勝）、②`median(d) > 0`、③厳密片側 Wilcoxon `p < 0.05`（非ゼロ対全符号列挙、`n_nz == 0` は `p = 1.0`）の 3 要件同時成立。
- **1 ビット視野反転介入（`E2c`、`REEVAL_LIVE` 併走）**:
  - 唯一方向 `d*` のみ `s_{d*} == 1` である歩頭集合 `T_unique(k)` 上で、**`s_intero` および他の 3 視野ビットを実歩頭値のまま固定し** `s_{d*}: 1 -> 0` の単歩反事実プローブを実施する。
  - **重み飽和等で出力が反転しない有効観測（`T_unique` 内の歩）は分母から除外せず必ず残す**。方向と無関係な視野重み（$j \neq d$）による偽 `flip` を封鎖するため、**`delta_dir >= 1//5` の同時成立を必須**とする。
  - 有効系統（`|T_unique(k)| >= 200`）が `< 12/16` なら最優先で **`INVALID [INSUFFICIENT_PROBE_STEPS]`**。系統通過は `|T_unique(k)| >= 200 ∧ n_contrib_ind(k) >= 12 ∧` 合算値および寄与個体単位単純平均の双方で有理数厳密判定 `flip >= 1//4 ∧ delta_dir >= 1//5` を同時成立。`>= 12/16` 系統通過で `E2c` 成立。
  - **必須併記診断**: 各系統について `s_intero == 0` / `s_intero == 1` 別の適格歩数・反転数・`delta_dir`、方向別適格歩数 `(n_E, n_W, n_S, n_N)`、寄与個体数 `n_contrib_ind(k)` を必須出力する。
- **8 関門と総合ゲート（厳密優先順）**:
  - `E0`: 物理・保存則・2400-bit 決済・台帳 2 層一致・契約ハッシュ一致・18 NC 全通過・凍結照合・代表 1 系統逆順決定性完全一致。
  - `E1`: `CONT_LIVE_MUT` Gen 0 空バンク `< 4/16`。
  - **主 3 因果条件**: `E2a: REEVAL_LIVE > REEVAL_OFF`、`E2b: REEVAL_LIVE > REEVAL_YOKED_2D`、`E2c: 1 ビット反転成立`。
  - **進化腕間 2 条件**: `E3a: REEVAL_LIVE > EVOLVED_OFF`、`E3b: REEVAL_LIVE > EVOLVED_YOKED`。
  - **受動成長・純制御突破 3 条件（費用と制御の完全分離）**:
    - `E4a`: `REEVAL_LIVE > REEVAL_NOCTL_C4`（**+50% 費用ハンデ込み**での低コスト 4 辺 `NOCTL` 突破）
    - `E4b`: `REEVAL_LIVE > EVOLVED_NOMUT`（同費用 6・別履歴 64 世代無変異腕の突破）
    - `E4c`: `REEVAL_LIVE > REEVAL_ZERO_C6`（**同身体・同費用 6** での純制御利得）
  - **必須費用分解報告**: `REEVAL_ZERO_C6 vs REEVAL_NOCTL_C4`（同身体上の純費用差 `6 vs 4` の 16 系統対差・合計）および `EVOLVED_NOMUT / REEVAL_NOCTL_C4` 比（集計単位は 16 系統合計値に固定し、各系統別の元対値・対差も必須併記；分母 0 の場合は比を `undefined` と記録し元対値・対差を保持する）を必ず併記する。
  - **総合ゲート 6 区分（優先順：`INVALID > HOLD_GEN0_COLLAPSE > PHASE2_SPATIAL_PASS > STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] > STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] > HOLD_NO_SPATIAL_GAIN`）**:
    - `PHASE2_SPATIAL_PASS`: `E2a..E2c ∧ E3a..E3b ∧ E4a..E4c` 全 8 条件成立（Phase 3 候補）。
    - `STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN]`: `E2a..E2c ∧ E3a..E3b` 成立だが `E4a`/`E4b`/`E4c` のいずれか未達（失敗関門名と再評価個体数を必須記録）。
    - `STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`: `E2a..E2c` 成立だが `E3a` または `E3b` 未達。
    - `HOLD_NO_SPATIAL_GAIN`: `E2a..E2c` のいずれか 1 つでも欠落。
  - **同一系統同時成立数**: `n_joint_causal`（同一系統で `E2a ∧ E2b ∧ E2c` 同時成立した系統数）および `n_joint_all`（さらに `E4a ∧ E4c` を含む同時成立数）を必須報告し、`n_joint_causal < 12/16` の場合は集団レベル個別成立へ結論を厳密限定する。

### 4.4 計算量・所要時間概算（`S95-1` 旧実測速度基準・前段別枠明記）
- **本番走行（最大 `108,817` 世界）**:
  - 12 スレッド本走行：進化 `98,304`（`16×4×64×24`）＋ドナー `1,040`（`16×65`）＋再評価 `3,072`（`16×8×24`）＝ **`102,416` 世界** × `0.0130 s/世界` ≈ **`1,331 s`（22.2 分）**。
  - 代表 1 系統（`952001`）単スレッド逆順決定性監査：全 4 腕 `6,144`＋全 `65` 世代ドナー＋全 8 再評価 `192` ＝ **`6,401` 世界** × `0.0706 s/世界` ≈ **`452 s`（7.5 分）**。全 64 世代バンク・65 ドナー・8 再評価結果を正規順（昇順キー・件数・全ダイジェスト）で完全照合する。**決定性の実測範囲はこの代表 1 系統に限る**と結果報告へ明記する。
  - 本番合計概算：**約 `1,783 s`（29.7 分）**（`S95-1` 旧実測速度に基づく概算）。
- **前段検証（別枠概算）**: `dev_check`（4 種子×3 条件＋24 変異子診断＋`GS-INPLACE` ≈ 約 `30 s`）、`18 NC`（≈ 約 `20〜30 s`）、`smoke`（`G = 4`, 合成種子 `959997` ≈ 約 `1〜2 分`）。

### 4.5 負対照 `NC-S1..NC-S18` 完全対応表（4 腕・8 条件・`CONT_LIN30` 専用・合成種子 `959997`）

| NC ID | 対象 | 入力・注入する異常・検証内容 | 期待判定（`PASS` 条件） |
|---|---|---|---|
| `NC-S1` | `s95_0_core.jl` 無変更継承 | 合成種子 `959997` で `CONT_LIN30`（`W=0`, `W_REF_TRACK`）の `deepcopy` vs `in-place` 一致＋1 ビット改ざん注入 | 無改ざん全一致・改ざん検出拒否 |
| `NC-S2` | 2400-bit 胞子決済 | `port +2^-40`・キャリア `cell_B` 改ざん・非辞書順最小 3 セルの 3 種注入（`n_cost = 6` および `4`） | 3 種すべて `SC.verify_settlement` が拒否 |
| `NC-S3` | `SporeRegistry` | 二重発芽・未登録・別腕（4 腕間）・同世代・同腕別 seed・退役世代の不正注入 | 全不正パターン `consume!` が拒否 |
| `NC-S4` | `CONT_LIN30` 境界・clamp・閾値 | 次元異常（29/31 要素）・範囲外 `|W| = 1025` の拒否；**合成境界試験**：`W = +1024` へ正摂動・`W = -1024` へ負摂動の clamp 厳密検証、および `z ∈ {-1, 0, +1}` における `ctl_1..4 = (0,1,1)` 対 `ctl_5 = (0,0,1)` の全 5 出力検証 | 異常入力全拒否、両端 clamp および `z = -1, 0, +1` 全境界が仕様と厳密一致 |
| `NC-S5` | `OFF` 遮断プローブ NC | 遮断前自己視野から `T_unique` 選出→`OFF` 遮断後比較（空標本 `n=0` と差 `>=1` の双方改ざん含む） | 正常時 `n_probe_nc > 0 ∧ diff == 0`；`n=0` と `diff >= 1` をともに拒否 |
| `NC-S6` | Gen 0 `W = 0` プローブ NC | `W = 0`（視野寄与 0）へ `LIVE` 視野入力（空標本 `n=0` と差 `>=1` の双方改ざん含む） | 正常時 `n_probe_nc > 0 ∧ diff == 0`；`n=0` と `diff >= 1` をともに拒否 |
| `NC-S7` | `OFF` 遮断経路 | `CONT_OFF_MUT` / `REEVAL_OFF` / `EVOLVED_OFF` への自己視野リーク注入 | リーク検出拒否 |
| `NC-S8` | `YOKED-2D` 置換経路 | `CONT_YOKED_MUT` / `REEVAL_YOKED_2D` / `EVOLVED_YOKED` への自己視野リーク・`s_intero` 誤置換注入 | 両異常を検出拒否 |
| `NC-S9` | 固定課金 `N_COST_CONT = 6` | `CONT_LIN30` の `KC` 免除・`n_cost = 4` 偽装・`P_EDGE` 減額・スケール縮小時の課金変化注入 | 全免除・減額・偽装を検出拒否 |
| `NC-S10` | 保守的 `C_req` ＆ 4 継ぎ目契約 | `creq_units(6) = 7` の先読み逸脱注入、および `species_aue_2d_p2b.toml`（`species_id` 偽装／旧 TOML 誤読／`mapping_spec_hash`・`derived_from_sha256` 改ざん）注入 | 全逸脱・全契約偽装を起動時／決済時拒否 |
| `NC-S11` | 凍結・`smoke`・NC 記録監査 | `freeze-s95-2.txt`・`freeze-s95-2-dev.txt`・`[unchanged_refs]`・`smoke.fingerprint` 改ざん、`check_nc_record` へ `NC-S1..S18` 各単独欠落 18 通り・重複 18 通り・全欠落・FAIL・余分 `NC-S19` 注入 | 全改ざん・全欠落・全重複・余分行を拒否 |
| `NC-S12` | 種子ガード＆排他ロック | `smoke` での評価/dev/予備種子、本番での合成/dev/予備種子拒否；`out/s95_2.run.lock`（`O_CREAT \| O_EXCL`）既存ロック/出力拒否＋8 並行競合 | 不正種子全拒否、8 並行競合で厳密 1 件のみ取得成功 |
| `NC-S13` | 拒否サンプリング境界・1 行摂動・決定性 | **強制入力境界試験**：`U33_LIMIT` 前後（`u = 4294967291` 受理・`u = 4294967292..4294967295` 拒否→`attempt=1` 再抽選）および `U5_LIMIT` 前後（`u = 4294967294` 受理・`u = 4294967295` 拒否→`attempt=1` 再抽選）；変異時非選択 4 行 24 成分不変確認；`p_mut = 0.50` 上位 1 ビット判定；4 腕正順/逆順完全一致＋共通乱数腕非依存 | 全強制境界・非選択行不変・4 腕正逆完全一致 |
| `NC-S14` | 厳密 Wilcoxon ＆ ゲート優先順 | 既知解析値（同点除外・平均順位・`n_nz=0 -> p=1.0`）＋総合ゲート全 6 区分（`INVALID` と `HOLD_GEN0_COLLAPSE` 重複時の `INVALID` 優先、`E4a`/`E4b`/`E4c` 単独未達時の `STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN]` 失敗名記録含む） | 全解析値・全分岐・優先順が厳密一致 |
| `NC-S15` | 外部資本台帳 2 層防御 | Gen 0 資本 `bf(RESERVOIR)` 直接比較（`4 * eps(RESERVOIR)`）に対する `+2^-30` 改ざんおよび許容内 `+2^-44` 改ざん注入 | `+2^-30` は直接比較、`+2^-44` は独立再計算で双方検出拒否 |
| `NC-S16` | 発芽位置・トーラス折り返し | 発芽座標ずれおよびトーラス折り返し誤り注入 | 両異常を検出拒否 |
| `NC-S17` | 再評価 8 条件スナップショット整合 | LIVE 系 5 条件（`REEVAL_ZERO_C6`, `REEVAL_NOCTL_C4` 含む）および他腕 3 条件への別腕スナップショット丸ごと交換・末尾 1 件混入・`slot != k` 注入 | 全 8 条件・全 3 改ざんを `run_reeval` 入口で拒否 |
| `NC-S18` | `E2c` プローブ 3 境界・飽和・内受容固定 | ①有効系統 `11/16` (`INVALID`) vs `12/16` および `|T_unique| = 199 vs 200`、②寄与個体数 `11/24` vs `12/24`、③合算 PASS・個体平均 FAIL 割れケース、④飽和重みで出力不変歩が分母に残ること、⑤`s_intero` 非固定・方向無関係重みでの偽 `flip`（`delta_dir < 1//5`）不通過確認 | ①〜⑤すべて期待通り判定・偽通過完全拒否 |

### 4.6 必須診断出力
- 中間世代チェックポイント（`g = 0, 8, 16, 32, 48, 63`）：平均 `||W||_1`・対角視野重み平均 `mean_{d=1..4} W[d, d]`・非対角視野重み絶対値平均・方向バイアス平均 `mean_{d=1..4} W[d, 6]`・撤退バイアス `W[5, 6]`・飽和率（`|W| == 1024`）・`centroid_track_rate`・変異 3 区分計数（試行数・支払済み変異胞子数・発芽採択変異個体数、行別内訳含む）。
- 再評価費用分解：`REEVAL_LIVE`, `REEVAL_ZERO_C6`, `REEVAL_NOCTL_C4`, `EVOLVED_NOMUT` の対差および `EVOLVED_NOMUT / REEVAL_NOCTL_C4` 比。
- `E2c` 詳細：`s_intero = 0/1` 別適格歩数・反転数・`delta_dir`、方向別適格歩数、寄与個体数、合算値、個体単位平均、`n_joint_causal` / `n_joint_all`。

---

## §5 ユーザー承認票（`S95-2-1`〜`S95-2-5`、3 者合意確定版）

1. **`S95-2-1`（物理・Port・Core 1 バイト不変継承と 4 継ぎ目新種仕様）**: 凍結済み `core/matter.jl` および `experiments/s95_0_spatial_2d/{s95_0_core.jl, port_mapping_contract.toml, species_aue_2d.toml}` を 1 バイトも変更せず継承し、`experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml`（`species_id = "AUE-2D-Spatial-P21-ContLin30"`, `derived_from_sha256`, 同一 `mapping_spec_hash`）を新設・起動時全文ハッシュ照合する。
2. **`S95-2-2`（案 2A `CONT_LIN30`・1 出力行摂動・厳密拒否サンプリング・新規固定数値）**: 案 2A（純連続重み進化 4 腕単独、外付け報酬・生涯可塑性なし）を採択し、**`Int16` `q8` 30 パラメータ（`W_max = 1024`, `W_0 = 0`, `ctl_1..4 = Int(z >= 0)`, `ctl_5 = Int(z > 0)`）・固定物理課金 `N_COST_CONT = 6`・`p_mut = 0.50`（上位 1 ビット判定）・1 出力行（6 成分）一様選択摂動（`U5_LIMIT = 4294967295`, `attempt` 付き）・Irwin-Hall 4 変数和（`u ∈ {-16..+16}`, `U33_LIMIT = 4294967292`, `attempt` 付き）・`G = 64, N_POP = 24, N_REEVAL = 24`** を新規固定数値として `decisions-log.md` へ戻し方つき記録する。
3. **`S95-2-3`（バイアスフリー dev 関門・再評価 8 条件・8 関門・非誇張反証規則）**: テスト種子 `959201..959204` のみ（評価種子非接触・変異進化腕非実行・チューニング禁止）で事前凍結 `freeze-s95-2-dev.txt` のもと 1 回限り dev 確認（`GS-INPLACE`, `W=0 (n_cost=6)` 非空 `4/4`, 単一厳密有理ヘッドルーム `10 * S_noctl < 7 * S_ref ∧ 10 * T_noctl < 7 * T_ref`, 単段変異子 24 体記述診断）を実施し、通過後に本試験 4 腕・再評価 8 条件（`REEVAL_ZERO_C6`, `REEVAL_NOCTL_C4` による純制御・費用完全分離）・8 関門（`E2a..E2c, E3a..E3b, E4a..E4c`）・総合ゲート 6 区分・`n_joint_causal` 報告へ進む。陰性結果の反証射程は本表現・変異則・世代数に厳密限定する。
4. **`S95-2-4`（仕様・予測凍結・全 18 NC・`smoke`・代表 1 系統逆順決定性監査・独立 I-R）**: dev 通過後、仕様書と予測 TOML の 3 者 S-R を経て `experiments/freeze-s95-2.txt`（厳密 2 行 SHA-256）を凍結し、合成種子 `959997` の全 18 NC（§4.5 対応表、拒否境界前後強制入力・`W=±1024`・`z=-1,0,+1` 含む）・`smoke`（`G = 4`）・排他ロック `out/s95_2.run.lock`・代表 1 系統（`952001`：`6,401` 世界、全 64 世代バンク・65 ドナー・8 再評価を正規順完全照合、決定性実測範囲はこの 1 系統限定と明記）・`codex-lab` 独立 I-R を経て本番 1 回限り実行する（本番最大 `108,817` 世界・概算約 29.7 分）。
5. **`S95-2-5`（新規消費種子と絶対非変更境界）**: dev `959201..959204`・評価 `952001..952016`・合成 `959997`（両ブランチ＋全作業木衝突 0 確認済み・1 回限り消費）、評価余白 `952017..952024`・予備 `959205..959208`・`959996` 未使用温存。絶対非変更境界（現行系列全 14 既存凍結ファイル 32 件含む）・`phenomenal_claim = :not_certified` 固定。
