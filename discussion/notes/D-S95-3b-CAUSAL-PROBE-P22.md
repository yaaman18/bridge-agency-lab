# D-S95-3b-CAUSAL-PROBE-P22（r1.1・3 者 D-round 2 往復合意確定版）: Phase 2 P2-2 純連続進化における 2 軸独立空間交換プローブ再設計と新規評価種子独立検証

- **改訂履歴**:
  - **r0**（2026-12-08、`neon-lab` 初稿）
  - **r1**（2026-12-08、D-round Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261208-202859-medium.json`］・`codex-lab`［`.codex-turns/20261208-202858-medium.jsonl`］の全指摘・反例を反映：2 軸独立空間交換 `X: E↔W` ∧ `Y: S↔N` 化、帰無識別力関門、`REEVAL_ZERO_C6` 照合による方策非依存 `INVALID` 分離、`NC_PROBE_LIVE_EQ_BASE` 全存命歩化、`s95_3b_core.jl` 薄ラッパー 7 タグ配線）
  - **r1.1**（2026-12-08、Round 2 最終収束：`claude-lab`［`.claude-turns/20261208-203205-low.json` **`P1〜P6 ALL ACCEPT`**（条件 1 点）, `BLOCK 0`］・`codex-lab`［`.codex-turns/20261208-203205-low.jsonl` **`P1/P3/P4/P5 ACCEPT`**, P2/P6 精密化, `BLOCK 0`］の全 4 点を反映して確定）：
    1. **P2 同軸結合精密化**: `:extinct`（`expected_len == 0`）を先に個別 FAIL として分離した上で、非絶滅系統のうち **同一軸で双方不足する `∃a ∈ {x, y}: |T_asym_a(LIVE)| < 100 ∧ |T_asym_a(ZERO)| < 100`** の系統のみを `:env_probe_shortfall`（結果票に「固定基準 `REEVAL_ZERO_C6` でも同軸不足」と明記）として計上する（交差不足 LIVE `(99, 100)`・ZERO `(100, 99)` は環境不足に数えない）。
    2. **P6 整数件数表記統一＆`NC-S18` 境界固定**: 系統数条件を整数件数 **`n_pass_null >= 5`**（全 16 系統中 5 系統以上で `INVALID [PROBE_NULL_FALSE_POSITIVE]`）・**`n_pass_live >= 12`**（全 16 系統中 12 系統以上で `E2c'` 通過）へ統一し、`NC-S18` に帰無 `4 vs 5` 件・本群 `11 vs 12` 件・交差不足 5 系統で `:env_probe_shortfall == 0` となる検証を必須固定。
    3. **P2 ランダム重み 100 体の偽陽性上限数値固定**: 合成 `959987` `NC-P22-4` で評価するランダム `CONT_LIN30` 重み 100 体（`W ∈ {-128..+128}^30`、独立抽選）の 2 軸同時通過数上限を **`<= 25 / 100`** と事前数値固定し `predictions.toml` へ凍結する（反証条件：`> 25 / 100` なら本番前に `E2c'` を差し戻す）。
    4. **I1 帰無側内訳開示**: 結果票へ `EVOLVED_OFF_IN_LIVE` 側の `|T_asym_x/y|`, `|T_act_x/y|`, `:extinct`, `:inactive_policy` 内訳を併記する。
- **位置づけ**: `S95-3a` 本試験（`31a7830`, `discussion/notes/S95-3a-results.md`）を受けたユーザー選択「案 1（`S95-3b`）」の確定設計書。
- **状態**: **r1.1（3 者 D-round 2 往復合意確定・`BLOCK 0`、承認票 `S95-3b-1`〜`S95-3b-5` ユーザー判断待ち；未承認・未凍結・未実装）**。
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/*.lean`（`SpatialMoveConserved.lean` 含む）・現行系列 **全 20 既存凍結ファイル（53 件）**・`experiments/s92_common/`・`experiments/s95_0`〜`s95_3a` 全ファイル・未使用主列種子（`1600–1617`, `2860–2899`）・既消費および温存済み過去種子（`S95-3a` 評価 `956001..956016`, 余白 `956017..956024`, dev `959605..959608`, 合成 `959988` 含む）は **1 バイトも変更・再利用しない**。`S95-3a` の正式判定 `HOLD_NO_SPATIAL_GAIN (failed: E2c)` は永久に上書きしない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問い（確認した事実・制約・問題設定）

### 0.1 確認した事実
1. **`S95-3a` 本試験（`956001..956016`, `G = 64, N_POP = 24, p_mut = 0.25, n_cost = 6`, 可塑性なし）**:
   - `E0`・`E1` 完全通過（全 20 凍結 53/53 OK・胞子 `3,965,454` 件＆移動 `5,248,539` 件 2400-bit 全決済・最大保存則誤差 `4.566e-10`・代表 `956001` 決定性 0 不一致・Gen 0 空バンク `0/16`・絶滅 `0/16`）。
   - 行動・対照比較 8/8 関門が全通過：`E2a/E2b/E2d` **16/16 全勝**、`E3a/E3b/E4a/E4b/E4c` **15/16 勝**（合計 `REEVAL_LIVE 42,507` vs `NOCTL_C4 12,009 [3.54x]`・`ZERO_C6 11,443 [3.71x]`・`OFF 9,190 [4.63x]`・`YOKED_MOVE 6,240 [6.81x]`・`YOKED_2D 916 [46.41x]`）。
   - 一方、旧 `E2c`（単一ビット `T_unique` 限定・軸射影単調性）のみ通過 `4/16` で `verdict = HOLD_NO_SPATIAL_GAIN (failed: E2c)`。出力診断上、残りの系統では「空腹時 `intero1` のみ視覚追従し満腹時 `intero0` は省エネ静止」「行 5 ブレーキ `ctl_5` の視覚ゲート制御」「単一視野でのエッジ張り付き静止」が観測された。
2. **解くべき問い**:
   - 凍結済み P2-2 物理・環境・進化則を 1 バイトも変えずに固定したとき、**「(i) 視覚無視・ON 個数依存・`s_intero` のみ依存・90° 直交回転・反追従・片軸のみ追従・単一方向追従・拒否権つき定数移動のいずれも確実に棄却し、かつ非視覚進化帰無対照およびランダム重み 100 体でも偽陽性が出ず、(ii) 多ビット視野・視覚ブレーキ制御（`ctl_5`）・省エネ満腹静止を含む正当な 2 軸方向整合視覚制御を捕捉できる反事実介入プローブ `E2c'`」** を事前固定し、完全未開封の新規 16 評価種子 **`957001..957016`** で独立検証したとき、全 11 関門が成立するか。

---

## §1 確定設計：2 軸独立空間交換プローブ `E2c'`（X 軸 `E↔W` 交換 ∧ Y 軸 `S↔N` 交換）

### 1.1 プローブ定義（純 Port 閉包・厳密整数・`Rational{BigInt}`）
`REEVAL_LIVE` 走行中の各存命歩頭 `t` について、実供給入力 `inp = (s_E, s_W, s_S, s_N, s_intero)` から実指令 `y = (vx, vy) = ctl_to_vel(eval_lin30(W, inp))` を得る。他軸・`s_intero`・総 ON ビット数を完全保存する 2 つの独立空間交換を定義する（状態は進めない 1 歩反事実評価）：

1. **X 軸（東西）空間交換プローブ**:
   - **非対称歩頭集合 `T_asym_x(k, j)`**: `s_E != s_W` を満たす全存命歩頭（`s_S, s_N` の組合せ 4 通りすべてを含む 8/16 視野状態）。
   - **介入入力**: `inp_x = (s_W, s_E, s_S, s_N, s_intero)`、`y_x = (vx_x, vy_x) = ctl_to_vel(eval_lin30(W, inp_x))`。
   - **厳密整数スコア**: `flip_x(t) = Int(y_x != y) ∈ {0, 1}`、`align_x(t) = (s_E - s_W) * (vx - vx_x) ∈ {-2, -1, 0, +1, +2}`、`dir_x(t) = sign(align_x(t)) ∈ {-1, 0, +1}`。
   - **活動歩頭分母集合 `T_act_x(k, j)`**: **`{ t ∈ T_asym_x(k, j) | y(t) != (0, 0) ∨ y_x(t) != (0, 0) }`**。
2. **Y 軸（南北）空間交換プローブ**:
   - **非対称歩頭集合 `T_asym_y(k, j)`**: `s_S != s_N` を満たす全存命歩頭（`s_E, s_W` の組合せ 4 通りすべてを含む 8/16 視野状態）。
   - **介入入力**: `inp_y = (s_E, s_W, s_N, s_S, s_intero)`、`y_y = (vx_y, vy_y) = ctl_to_vel(eval_lin30(W, inp_y))`。
   - **厳密整数スコア**: `flip_y(t) = Int(y_y != y) ∈ {0, 1}`、`align_y(t) = (s_S - s_N) * (vy - vy_y) ∈ {-2, -1, 0, +1, +2}`、`dir_y(t) = sign(align_y(t)) ∈ {-1, 0, +1}`。
   - **活動歩頭分母集合 `T_act_y(k, j)`**: **`{ t ∈ T_asym_y(k, j) | y(t) != (0, 0) ∨ y_y(t) != (0, 0) }`**。
3. **厳密 `Rational{BigInt}` 集計と系統通過条件（2 軸同時成立）**:
   - 各軸 `a ∈ {x, y}` について `n_{a, j} = |T_act_a(k, j)|`、`N_{a, k} = Σ_j n_{a, j}`、`I_contrib_a(k) = { j | n_{a, j} >= 1 }`、`n_contrib_a(k) = |I_contrib_a(k)|`。
   - `N_{a, k} > 0` のとき：`flip_pooled_a = (Σ nflip_{a, j}) // N_{a, k}`、`delta_pooled_a = (Σ dsum_{a, j}) // N_{a, k}`、`flip_ind_a = (Σ_{j ∈ I_contrib_a} (nflip_{a, j} // n_{a, j})) // n_contrib_a`、`delta_ind_a = (Σ_{j ∈ I_contrib_a} (dsum_{a, j} // n_{a, j})) // n_contrib_a`（`N_{a, k} == 0` は `NA [zero_active_steps]`）。
   - **軸 `a` の通過条件**: `N_{a, k} >= 100 ∧ n_contrib_a(k) >= 12` ∧ `flip_pooled_a >= 1//4 ∧ delta_pooled_a >= 1//5` ∧ `flip_ind_a >= 1//4 ∧ delta_ind_a >= 1//5`。
   - **系統 `k` の `E2c'` 通過条件**: **X 軸通過 ∧ Y 軸通過**（両軸同時成立；計 `N_x + N_y >= 200`）。
   - **注記（閾値の意味の違い）**: 有理数閾値 `1//4, 1//5` は旧 `E2c` から数値継承するが、介入操作（2 軸空間交換）および分母集合（`T_act_x`, `T_act_y`）が異なるため、通過難度は旧 `E2c` と同一ではない。比較透明性のため、旧 `S95-3a` `E2c`（`T_unique` 1-bit flip）・全非対称歩 `T_asym_x/y` 集計・4 方向 `(E, W, S, N)` 別応答・`s_intero = 0/1` 別集計をすべてゲート外記述診断として全 16 系統併記する。
4. **同軸一致による方策非依存 `INVALID` 分離と帰無識別力関門**:
   - **同軸一致 `:env_probe_shortfall`（「固定基準 `REEVAL_ZERO_C6` でも同軸不足」）**:
     - 各系統 `k` について、まず **`:extinct`（`expected_len(k) == 0`）を先に分離し、`INVALID` にせず正当な `E2c'` 個別 FAIL** として計上する。
     - 存続系統（`expected_len(k) >= 1`）のうち、同種子・同環境の固定基準方策 `REEVAL_ZERO_C6`（`W = 0, c = 6`）と照合して **同一軸で双方不足する `∃a ∈ {x, y}: |T_asym_a(LIVE, k)| < 100 ∧ |T_asym_a(ZERO, k)| < 100`** を満たす系統のみを `:env_probe_shortfall` として計上する（例：LIVE `(99, 100)`・ZERO `(100, 99)` のような交差不足は `:env_probe_shortfall` に数えない）。
     - **`n_env_shortfall >= 5`**（全 16 系統中 5 系統以上）のときのみ最優先で **`INVALID [INSUFFICIENT_PROBE_STEPS]`**（判定不能停止）を返す。それ以外の不足（`:extinct`, `:inactive_policy`, `:sym_policy`, `:short_lived_policy`）はすべて `INVALID` にせず正当な **`E2c'` 個別不通過（FAIL）** として計上する（有効試験での機構不支持 → `HOLD_NO_SPATIAL_GAIN`）。
   - **非視覚進化帰無対照による識別力関門（`PROBE_NULL_FALSE_POSITIVE`）**:
     - 本試験に既含の補助再評価 **`EVOLVED_OFF_IN_LIVE`**（視覚遮断で進化した `P22_OFF_MUT` 最終集団を `:live` 視野で評価、16 系統）に対して全く同一の `E2c'` 系統通過判定を適用し、通過系統数 `n_pass_null` および `EVOLVED_OFF_IN_LIVE` 側の `|T_asym_x/y|`, `|T_act_x/y|`, `:extinct`, `:inactive_policy` 内訳を結果票へ開示する。
     - 整数件数 **`n_pass_null >= 5`**（全 16 系統中 5 系統以上）のときは、帰無集団に対する偽陽性率が高すぎる（識別力欠如）と判定し、最優先で **`INVALID [PROBE_NULL_FALSE_POSITIVE]`**（判定不能停止・プローブ棄却）を返す。
   - **`E2c'` ゲート成立条件**: 非 `INVALID`（`n_env_shortfall <= 4 ∧ n_pass_null <= 4`）かつ **`REEVAL_LIVE` での 2 軸同時通過系統数 `n_pass_live >= 12`**（全 16 系統中 12 系統以上；自動的に `n_pass_live >= 12 > 4 >= n_pass_null`）。

### 1.2 反例 8 パターン ＋ ランダム 100 体帰無に対する完全耐性（すべて `NC-P22-4` で実測検証）
| 対象 | X 交換 / Y 交換での挙動 | `NC-P22-4` 検証判定 |
|---|---|---|
| 1. `W_ZERO` / `OFF` / 常時ブレーキ静止 | `y == y_x == y_y == (0,0)` → `|T_act_x| == |T_act_y| == 0` (`:inactive_policy`) | **個別 FAIL（非 `INVALID`）** |
| 2. 定数移動（視覚無視で常に東等） | `y == y_x == y_y != (0,0)` → `flip = 0, delta = 0`（両軸） | **棄却** |
| 3. ON ビット個数依存（方向無視） | X/Y 交換は `sum(vis)` を保存 → `flip = 0, delta = 0` | **棄却** |
| 4. `s_intero` のみ依存（視覚無視） | `s_intero` 固定 → `flip = 0, delta = 0` | **棄却** |
| 5. 90° 直交回転 | `align_x = align_y = 0` | **`delta = 0` で棄却** |
| 6. 反追従（餌から逃げる） | `align_x < 0, align_y < 0` | **`delta < 0` で棄却** |
| 7. 片軸のみ追従 `y = (s_E - s_W, 0)` / 単一方向追従 | Y 軸で `y == y_y` → `flip_y = 0, delta_y = 0` | **Y 軸で 100% 棄却** |
| 8. 拒否権つき定数移動（常に西、`s_E = 1` のみ停止） | Y 軸で `y == y_y = (-1, 0)` → `flip_y = 0, delta_y = 0` | **Y 軸で 100% 棄却** |
| 9. **ランダム重み 100 体（`W ∈ {-128..+128}^30`）** | 全 32 入力上の 2 軸同時通過数 **`<= 25 / 100`**（`predictions.toml` 事前凍結；超過時は本番前に `E2c'` 差し戻し） | **数値上限 `<= 25 / 100` 機械確認** |
| 10. 正当 4 パターン（対角追従・斜め 2 ビット協調・`ctl_5` 視覚ブレーキ・空腹ゲート追従）＋全 32 入力手計算表 | 全 32 入力（16 視野 × 内受容 2 値）手計算表完全一致、両軸捕捉、`ctl_5` 無視実装を拒否 | **捕捉・改ざん拒否** |

### 1.3 判断点一覧（3 者合意確定 `〔判断点 O101〕`〜`〔判断点 O105〕`）
- **`〔判断点 O101〕` 2 軸独立空間交換（`X: E↔W` ∧ `Y: S↔N`）**: 両者合意。実閉ループ `REEVAL_ROT180` は主関門に入れない。
- **`〔判断点 O102〕` 分母 `T_act_x`/`T_act_y`・同軸 `:env_probe_shortfall`・帰無識別力関門 `n_pass_null >= 5` & ランダム 100 体 `<= 25 / 100`**: 両者合意。
- **`〔判断点 O103〕` 純 Port 厳密整数 `align_x`, `align_y`**: 両者合意。
- **`〔判断点 O104〕` dev 4 種子省略と合成 `959987` 網羅検証（全 32 入力手計算表・8 反例・100 体ランダム `<= 25`・正当 4 パターン・`smoke`・独立 I-R）**: 両者合意。
- **`〔判断点 O105〕` 事後設計の透明性・結果票区別（判定不能 `INVALID` vs 有効機構不支持 `HOLD_*`）・撤退基準**: 両者合意。

---

## §2 新規未使用種子・7 タグ実配線（`s95_3b_core.jl`）・不変継承

- **種子（両ブランチ＋全作業木衝突 0 機械確認済み）**:
  - 本番評価（16 系統・1 回限り消費、完全未開封）：`957001..957016`（代表逆順対象：`957001`）
  - 評価余白（未使用温存）：`957017..957024`
  - 合成検証専用（NC・`smoke` 専用）：`959987`（予備 `959986` 未使用温存）
- **凍結済み `s95_3a_core.jl` 不変継承と 7 タグ実配線**:
  - `experiments/s95_3a_spatial_p22_evo/s95_3a_core.jl`（sha `8fff35c3...`）および全 20 既存凍結ファイル（53 件）は **1 バイトも変更しない**。
  - 新規隔離ディレクトリ `experiments/s95_3b_spatial_p22_probe/` に薄ラッパー **`s95_3b_core.jl`**（`module S953bCore`）を配置し、`s95_3a_core.jl` を無変更 `include` した上で `donor_patch_dirs_3b`, `make_donor_env_p22_3b`, `yoked_shift_3b`, `mutate_lin30_3b`, `probe_step_p22_axes`, `probe_heads_p22_axes`, `aggregate_probe_axes_p22` を実装する（本環境パッチ方向のみ `"S95-0:patch_dir"` を `make_env_p22` から無変更継承）。

---

## §3 実行時プローブ NC 2 種・全 22 NC・全 21 凍結（55 件）

- **実行時プローブ NC 2 種（`E0` の一部・全存命歩検査）**:
  1. **`NC_PROBE_LIVE_EQ_BASE`**: 非絶滅系統あり（`n_extinct < 16`）なら `REEVAL_LIVE` の **全存命歩**（対称・非対称すべて、`N_steps_live > 0`）で `y == vel_cmd`（`diff == 0`）を検証（非対称歩数 `|T_asym_x|`, `|T_asym_y|` は別集計）。全 16 系統 `:extinct` 時のみ Gen 0 `P22_LIVE_MUT` の全存命歩で `n_gen0_steps > 0 ∧ diff == 0` を検証。
  2. **`NC_PROBE_CONST_W_ZERO`**: 常に Gen 0 `P22_LIVE_NOMUT` 実軌跡の全存命歩・全 `T_asym_x/y` 歩で `n_const_x > 0 ∧ n_const_y > 0 ∧ flip_x == flip_y == 0 ∧ align_x == align_y == 0 ∧ |T_act_x| == |T_act_y| == 0`。
- **全 22 NC（合成 `959987`, `-t 8` 必須, `out/neg_controls.out` 厳密 23 非空行＋`ALL_22_NC_PASS`）**:
  - 全 21 凍結ファイル（55 件＝既存 20 本 [53] ＋ `freeze-s95-3b.txt` [2]）照合。
  - `NC-S18`: ①`:extinct` 先分離＋同軸一致 `:env_probe_shortfall >= 5`（交差不足 LIVE `(99,100)`・ZERO `(100,99)` 5 系統で `:env_probe_shortfall == 0` となる反例必須）②帰無 `n_pass_null` 境界 **`4 vs 5`** 件（`5` で `INVALID [PROBE_NULL_FALSE_POSITIVE]`）・本群 `n_pass_live` 境界 **`11 vs 12`** 件 ③各軸 `N_act = 99 vs 100`, `n_contrib = 11 vs 12`, `4*nflip == n / n-1`, `5*dsum == n / n-1`, 両向き割れ ④全 16 系統 `:extinct` 総合判定。
  - `NC-P22-4`: 全 32 入力手計算表照合、偽陽性 8 パターン完全棄却、ランダム重み 100 体 `<= 25 / 100` 上限検証、正当 4 パターン捕捉、`ctl_5` 無視実装拒否。

---

## §4 ユーザー承認票（確定案 `S95-3b-1`〜`S95-3b-5`）

1. **`S95-3b-1`（不変継承・`s95_3b_core.jl` ラッパー・7 タグ独立配線）**: 既存全 20 凍結ファイル（53 件）および `s95_3a_core.jl` 等を 1 バイト非変更継承し、`S95-3a` の `HOLD_NO_SPATIAL_GAIN` 判定を永久不変維持した上で、`experiments/s95_3b_spatial_p22_probe/` に薄ラッパー `s95_3b_core.jl` と本試験ランナーを隔離構築し、`S95-3b:` 7 タグを独立配線する。
2. **`S95-3b-2`（2 軸独立空間交換プローブ `E2c'`・同軸方策非依存 `INVALID`・帰無識別力関門）**: 検証対象を「視野入力への 2 軸独立相対応答（X: `E↔W` 交換 ∧ Y: `S↔N` 交換、他軸・`s_intero`・ON 個数保存、純 Port 厳密整数 `align_x`, `align_y`）」と固定し、各軸分母 `T_act_x`/`T_act_y` で両軸同時成立（各軸 `N_act >= 100 ∧ n_contrib >= 12` ∧ pooled/ind-mean 双方 `flip >= 1//4 ∧ delta >= 1//5`；数値は継承するが分母・介入変更により通過難度は旧 `E2c` と同一でない旨を明記）、`:extinct` 先分離＋同軸一致 `∃a: L_a < 100 ∧ Z_a < 100`（「固定基準 `REEVAL_ZERO_C6` でも同軸不足」）による `:env_probe_shortfall >= 5` のみ `INVALID`、帰無対照 `EVOLVED_OFF_IN_LIVE` の **`n_pass_null >= 5`** で `INVALID [PROBE_NULL_FALSE_POSITIVE]`（`shortfall` 内訳開示）、本群 **`n_pass_live >= 12`** で `E2c'` 通過、ランダム重み 100 体上限 **`<= 25 / 100`**（超過時は本番前差し戻し）、全存命歩 `NC_PROBE_LIVE_EQ_BASE` を採択し、`decisions-log.md` へ戻し方つき記帳する。
3. **`S95-3b-3`（dev 4 種子省略と合成 `959987` 網羅検証・凍結・独立 I-R）**: 物理・進化則不変継承により dev 4 種子を省略し、仕様書＋予測 TOML 3 者 S-R → `experiments/freeze-s95-3b.txt`（2 行、全 21 凍結 55 件）凍結 → 合成 `959987` での全 22 NC（`-t 8` 必須、全 32 入力手計算表・偽陽性 8 パターン・ランダム 100 体 `<= 25 / 100`・正当 4 パターン・交差不足 0 件検証含む）・`-t 12 --mode smoke`（`GS-0..GS-5`）・`codex-lab` 独立 I-R を経て本番へ進む。
4. **`S95-3b-4`（本試験 16 系統・代表 `957001` 決定性・判定区別と撤退基準）**: 完全未開封評価種子 `957001..957016` で 1 回限り本番実行（12T）＋代表 `957001` 単スレッド逆順決定性監査を実施する。結果票では判定不能停止（`INVALID`：整合/決定性/同軸環境不足/帰無偽陽性）と有効試験での機構不支持（`HOLD_*` / `STAGE_PARTIAL_HOLD`）を明確に区別し、全 11 関門の 1 つでも欠ければ Phase 3 へ進まず `CONT_LIN30` 純連続進化単独通過を断念する。
5. **`S95-3b-5`（種子区分と絶対非変更境界）**: 評価 `957001..957016`（1 回限り消費）・合成 `959987`（NC/`smoke` 専用）・余白 `957017..957024` ＆予備 `959986` 未使用温存。既消費 `956001..956016` での事後閾値調整厳禁・`phenomenal_claim = :not_certified` 固定。
