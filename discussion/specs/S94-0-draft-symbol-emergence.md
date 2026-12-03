# S94-0 仕様書草案（r1）: `AUE-1st` 記号創発する行為 — 純粋交代 Obverter × 3×3 構成的光景空間 × 同型 2 体 TRM ペア

- **ブランチ**: `AUE-1st`（`main` `fae834f` から分岐済み）
- **版**: `r2`（S-R Round 1・Round 2 反映版：`claude-lab` ACCEPT、残り `codex-lab` DET 隣接 2 補助ジョブ統合済み、未凍結・未実装）
- **根拠決定**: `discussion/decisions-log.md` #95（`D-AUE1ST-SYMBOL-EMERGENCE.md` r2 承認票 `S94-1`〜`S94-4` および `DEV-S94-v1..v5` 開発検証後の改訂承認 `S94-1b`・`S94-2b`）。
- **厳守規律**:
  - `phenomenal_claim = :not_certified` 固定。創発・構成性・再帰優位はすべて操作的・構造的仮定 H としてのみ扱う。
  - 人工報酬スコア・2 値正誤採否フィルタ・個体間勾配逆流・個体間共有メモリ・教師符号（属性と音の固定対応）はいずれも厳密ゼロ。
  - Layer 2「心象風景」オーバーレイは完全読み取り専用（ON/OFF で全永続状態の SHA-256 ビット完全一致を関門化）。
  - **非変更境界**: `~/bridge-protocol/`, `core/`, `rust/`, `formal/`, `experiments/c0_trm/`, 既存全実験（`s90..s93_0`）, 既存全凍結ファイル（`experiments/freeze-s90.txt`〜`freeze-s93-0.txt`）を一切変更しない。
  - **非変更参照ファイル（実行時 SHA-256 照合必須）**:
    - `core/jsmath.jl`: `65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1`（`Mulberry` のみ `include`）
    - `experiments/c0_trm/TrmC0.jl`: `5b5a92b32e45870dfb11ee471ae5717e83f1c06aee78abe7a932675b2fa8f23a`（数学参照・非改変）

---

## §0. 対象集団と独立種子（事前固定・評価種子非接触）

- **生成器**:
  - `derive_u32(tag::AbstractString, parts...)::UInt32` = `SHA-256("<tag>:<part1>:...")` の先頭 4 バイト（Little-Endian `UInt32`）。
  - `mrng(tag, parts...) = Mulberry(Int64(derive_u32(tag, parts...)))`（`core/jsmath.jl`）。
- **新規独立種子区画（全リポジトリ既存種子および未使用主列 `1600..1617`, `2860..2899` と衝突 0 確認済み）**:
  - **評価ペア種子（16 ペア）**: `EVAL_SEEDS = 940001:940016`（最終凍結 `experiments/freeze-s94-0.txt` 後、独立 I-R `ACCEPT` 完了の `run` モードでのみ初開封。`smoke` モードで評価種子のモデル構築を試みた場合は例外送出）。
  - **テスト／開発種子（4 ペア）**: `TEST_SEEDS = 949001:949004`。
    - 開示: `949001`, `949002` は凍結前の開発検証（`DEV-S94-v1..v5`、`dev_log.md` 記録済み）で使用済み。`949003`, `949004` は開発未接触であり、`smoke` 関門（`GS-5` 崩壊脱出・`GS-6` 決定性）に用いる。
  - **事前固定・本番後単スレッド逆順決定性代表 3 ペア**: `DET_SEEDS = [940001, 940009, 940016]`（3 ペア × 全 5 腕＝15 主ジョブに加え、`CROSS_DIFF` の両側独立再検証のため隣接 `TRM_PAIR` 2 補助ジョブ `DET_CROSS_SUPPORT = [940002, 940010]` を含む **計 17 ジョブ** を単スレッド逆順で再実行し、17/17 ジョブの全指標＋最終永続状態 SHA-256、および両側再実行個体どうしの `CROSS_SAME`［3 ペア］・`CROSS_DIFF`［3 ペア：`940001×940002`, `940009×940010`, `940016×940001`］がすべてビット完全一致すること。1 件でも不一致なら `INVALID`）。
- **変動と固定**:
  - 変動: ペア種子 `s ∈ 940001:940016` による A/B 個体初期化重み（独立）・探索乱数（独立）・訓練光景出現系列。
  - 固定: 光景空間 `C1`（64 光景、48 訓練 / 16 留保）、プロトコル定数（`T_ROUNDS=4000`, `β=4.0`, `ε=0.05`, `RING=64`, `BATCH=16`, `UPD_EVERY=4`）、モデル形状・オプティマイザ・独立バイト台帳上限 `B_TOTAL = 266,240 B`、`BLAS.set_num_threads(1)`。
- **一般化の射程**: 本実験の主張は上記固定条件下の 16 独立ペア集団（`940001..940016`）に限る。

---

## §1. 共有光景空間 `C1` と純粋毎ラウンド交代 Obverter プロトコル（`S94-1b`, `S94-2b`）

### §1.1 3×3 構成的光景空間 `C1`（64/64 単射・48 訓練 / 16 内挿留保）
- 3×3 離散光格子（9 セル、値 `0=背景`, `1,2,3=3色`）を 3 行（上段 1..3、中段 4..6、下段 7..9）に分割。
- 4 種の非対称 3 セル基本帯パターン（全 4 パターン相異なる・最小ハミング距離 `1`［`ROW_P[0]` vs `ROW_P[3]`］・各パターン内 3 セルはすべて相異なる）：
  - `ROW_P[0] = (1, 2, 0)`
  - `ROW_P[1] = (2, 3, 0)`
  - `ROW_P[2] = (3, 1, 0)`
  - `ROW_P[3] = (1, 2, 3)`
- **正規順序（サンプリング・`SH` 共有固定順序）**:
  - `ALL_Z = [(z1, z2, z3) for z1 in 0:3 for z2 in 0:3 for z3 in 0:3]`（辞書順 1..64）。
  - $X(z) = (\mathrm{ROW\_P}[z_1],\; \mathrm{ROW\_P}[z_2],\; \mathrm{ROW\_P}[z_3])$（厳密 **64/64 単射**、`GS-1` で機械検証）。
  - 留保 16 光景（昇順）: `Z_HO_IDX = [i for (i, z) in enumerate(ALL_Z) if mod(z[1] + z[2] + z[3], 4) == 3]`
  - 訓練 48 光景（昇順）: `Z_TR_IDX = [i for (i, z) in enumerate(ALL_Z) if mod(z[1] + z[2] + z[3], 4) != 3]`
  - 各属性値 $0..3$ は訓練 12 回・留保 4 回ずつ均等、全 2 属性ペア $(z_1,z_2),(z_2,z_3),(z_1,z_3)$ は訓練 3 回・留保 1 回ずつ均等（外挿罠ゼロ、`GS-1` 検証）。
- **音列空間**: 長さ 3・4 値離散音列 $m = (m_1, m_2, m_3) \in \{0,1,2,3\}^3$（整数コード $m_{\text{id}} = 16 m_1 + 4 m_2 + m_3 \in \{0..63\}$、64 通り）。音列と属性 $z$ の対応は一切教えない。

### §1.2 純粋毎ラウンド交代 Obverter × 応答後開示・正誤採否ゼロ更新
- **開発検証からの設計根拠（`DEV-S94-v1..v3` 開示）**: 話し手が未学習の聞き手描画 $Y_t$ で自身の意味モデル $P(\text{light}\mid m)$ を上書きする変種は、重み共有ニューラルネット（`TRM`/`1X1`）で 8/8 条件が定数周辺分布へ Model Collapse した。一方、聞き手のみが応答後開示された $(m_t, X_t)$ で更新し毎ラウンド役割交代する純粋 Obverter は、完全対称・報酬ゼロのまま崩壊せず記号創発と崩壊吸収脱出を達成した。
- **全 RNG タグの厳密定義**:
  - 主腕 `TRM_PAIR` / `ONE_PAIR` / `TABL_PAIR`（種子 `s`）:
    - 初期化: `S94_0_INIT_A`, `S94_0_INIT_B`（`TrmS94` 本体）、`S94_0_LMR_A`, `S94_0_LMR_B`（独立ランダム `lm_head`）
    - 個体乱数（Obverter 抽出＋リプレイ抽出）: `S94_0_RNG_A`, `S94_0_RNG_B`
    - 環境光景抽出: `S94_0_ENV`
  - 独立別ペア `TRM_PAIR_ALT`（同種子 `s`）:
    - 初期化: `S94_0_INIT_A2`, `S94_0_INIT_B2`, `S94_0_LMR_A2`, `S94_0_LMR_B2`
    - 個体乱数: `S94_0_RNG_A2`, `S94_0_RNG_B2`
    - 環境光景抽出: `S94_0_ENV2`
  - 非随伴対照 `YOKED_TRM`（種子 `s`）:
    - 初期化・個体乱数・環境抽出は `TRM_PAIR` と完全同一（`S94_0_INIT_A/B`, `S94_0_LMR_A/B`, `S94_0_RNG_A/B`, `S94_0_ENV`）。
    - 毎ラウンド話し手は通常通り `emit_obverter` を実行して話し手 RNG を消費し（破棄する `m_live` により後のリプレイ抽選 RNG 消費を `TRM_PAIR` と完全同期）、聞き手へ渡す音列のみを `TRM_PAIR_ALT(s)` の発話列 $m^{\text{alt}}_t$ へ差し替える。
- **独立初期化（生まれつきの共通符号ゼロ）**:
  - `TRM`/`1X1`: 本体（`emb`, `wqkv`, `wo`, `wgu`, `wd`, `hinit`, `linit`）は `TrmC0` 同一の切断正規初期化（`S94_0_INIT_A/B`）、出力層 `lm` は独立切断正規 $\sigma = 1/\sqrt{H}$（`S94_0_LMR_A/B`）、出力バイアス `b_lm::Vector{Float32}`（長さ 4）は通常腕で厳密 `0.0f0` 初期化。
  - `TABL`: `counts = fill(0.25, 4, 9, 64)`、独立乱数 `S94_0_RNG_A/B`。
  - **全ペアで $t = 0$（更新 0 回）のベースライン伝達率（Train/Heldout）を必ず計測・記録**する。
- **1 ラウンドの手順（$t = 1 \dots T_{\text{ROUNDS}}$、`T_ROUNDS = 4000`）**:
  1. 環境乱数 `r_env` が `Z_TR_IDX[floor(Int, r_env() * 48) + 1]` により $Z_{\text{tr}}$ から一様に 1 光景 $X_t$ を抽出。
  2. 役割交代：`isodd(t)` → 話し手 A・聞き手 B；`iseven(t)` → 話し手 B・聞き手 A（各個体 2,000 回ずつ話し手・聞き手を経験）。
  3. **Obverter 発信（話し手 → $m_t \in \{0..63\}$）**:
     - 話し手のみが $X_t$ を観測する。**聞き手が応答 $Y_t$ の描画を完了するまで $X_t$ に接触する経路は構造的に遮断する（`GS-3a` / `NC-S5` で監査）**。
     - 話し手は自身の聞き手モデル $P_{\text{spk}}(\text{light} \mid m)$ を用いて全 64 候補 $m$ の対数尤度 $u(m) = \sum_{c=1}^9 \log P_{\text{spk}}(X_t[c] \mid m)$ を算出し、
       $$P_{\text{emit}}(m \mid X_t) = (1 - \epsilon)\,\mathrm{softmax}(\beta u(m)) + \frac{\epsilon}{64} \quad (\beta = 4.0,\ \epsilon = 0.05)$$
       から $m_t$ を 1 つ抽出して発信する（`r < ε` なら一様抽出 `0..63`、そうでなければ `softmax(β u)` の累積和抽出；乱数は話し手自身の独立 `Mulberry` のみ使用）。
  4. **応答パネル描画（聞き手 → $Y_t$）**:
     - 音列 $m_t$（`YOKED_TRM` では $m^{\text{alt}}_t$）のみを受け取った聞き手は、各セル $c \in 1..9$ で $Y_t[c] = \arg\max_{v \in 0..3} P_{\text{lst}}(v \mid m, c)$（厳密不等号 `>`、同値時は最小値 $v \in 0..3$）を描画する。
     - （読み取り専用 Layer 2 記録が ON の場合、この時点で $\hat{P}_{\text{lst}}(\cdot \mid m)$ を外部の読み取り専用構造体へコピー記録するのみ。系内部へは一切戻さない。）
  5. **応答後開示と正誤採否ゼロの更新**:
     - $Y_t$ 描画完了後に $X_t$ を開示（Layer 2 ON なら開示後誤差 $|X_t - \hat{X}_t|$ も読み取り専用記録）。
     - 正誤フラグ・報酬・採否フィルタは一切置かず、聞き手が必ず $(m, X_t)$ を観測として学習更新する。
- **評価時の決定論的タイブレーク規則（厳密凍結）**:
  - Obverter 発信（評価時）: `argmax_{m ∈ 0..63} u(m)` において厳密不等号 `>` を用い、同値時は **最小辞書順インデックス $m \in 0..63$** を選ぶ（`emit = "strict_gt_lowest_m"`）。
  - 聞き手描画: 各セルの `argmax_{v ∈ 0..3} log P(v | m, c)` において厳密不等号 `>` を用い、同値時は **最小値 $v \in 0..3$** を選ぶ（`draw = "strict_gt_lowest_v"`）。

---

## §2. モデル構造・オプティマイザ・独立バイト台帳（隠れ記憶ゼロ）

### §2.1 `TrmS94`（`TrmC0` 同一の数理構造＋出力バイアス `b_lm`）
- シーケンス長 `S = 12`（位置 `1..3` = 音列トークン $m_1, m_2, m_3 \in \{0..3\}$、位置 `4..12` = 光セルクエリトークン `4`）、語彙 `V = 5`、出力クラス `C = 4`。
- `H = 32`, `NH = 4`, `HD = 8`, `IM = 64`, `NL = 2`, `RMS_EPS = 1e-5`, `ROPE_BASE = 10000.0`（post-norm RMSNorm, RoPE, 4-head attention, SwiGLU, H/L cycles, 出力 logits `p.lm * zH .+ p.b_lm`）。
- パラメータ総数（全 13 配列）: `N_PARAMS = 20,836`（`emb 160` + `2*(wqkv 3072 + wo 1024 + wgu 4096 + wd 2048)` + `lm 128` + `b_lm 4` + `hinit 32` + `linit 32`；`Float32` = `83,344 B`）。
- 再帰構成:
  - **`TRM_PAIR`**: `CFG_TRM = (Hc=1, Lc=3, hmax=1)`
  - **`ONE_PAIR`**: `CFG_1X1 = (Hc=1, Lc=1, hmax=1)`（同一パラメータ数・同一台帳）
- 学習則（`TRM_PAIR` / `ONE_PAIR` / `TRM_PAIR_ALT` / `YOKED_TRM` 共通）:
  - 固定バイト内リングバッファ: `RING = 64` 件（各件 `m::UInt8` 1 B + `scene::NTuple{9,UInt8}` 9 B = `10 B`、計 `640 B`）。
  - 聞き手観測ごとにリングへ 1 件追加し、`UPD_EVERY = 4` 観測ごと（計 `2000 ÷ 4 = 500` 更新 / 個体）にミニバッチ `BATCH = 16` を構成：先頭 `min(4, ring_len)` 件は直近観測（`ring_pos` から遡る）、残り `BATCH - min(4, ring_len)` 件はリング全体 `1..ring_len` から独立 `Mulberry` により一様復元抽出（直近 4 件を含みうる）。
  - 損失: バッチ内 `9 * BATCH` セルの平均 4 クラス交差エントロピー（nats）。
  - **AdamW + global L2 gradient clipping**: `lr = 3e-3`, `wd = 1e-2`, `b1 = 0.9`, `b2 = 0.99`, `eps = 1e-8`, `clip = 1.0`（全 13 配列連結の L2 ノルムが `1.0` を超えるときスケーリング）。

### §2.2 `TABL_PAIR`（同プロトコル・同台帳上限内の独立表引き対照）
- 各個体独立の指数減衰カウント表 `counts::Array{Float64,3}`（サイズ `(4, 9, 64)` = `2,304` 要素 = `18,432 B`、初期値 `0.25`、`decay = 0.995`、床定数 `floor_val = 0.01`）。
- 聞き手観測 $(m, X_t)$ ごとに、該当スライス `mi = m + 1` の全 9 セル×全 4 クラスに対して `counts[v, cell, mi] = decay * counts[v, cell, mi] + (1 - decay) * floor_val` を適用したのち、観測クラス `v = Int(X_t[cell]) + 1` へ `+1.0` を加算する。
- 話し手・聞き手確率モデル: $P(v \mid m, c) = \text{counts}[v, c, m+1] / \sum_{u=1}^4 \text{counts}[u, c, m+1]$。

### §2.3 独立バイト台帳上限（`B_TOTAL = 266,240 B` / 個体、共有メモリ `0 B`）
各個体が次ラウンドへ持ち越す全永続状態を 1 バイト単位で厳密計上し、個体ごとに `ledger_bytes <= B_TOTAL` を強制する：
- **メタ領域 64 B の厳密内訳**: `step::Int64` (8 B) + `rng_state::UInt64` (8 B) + `ring_pos::Int64` (8 B) + `ring_len::Int64` (8 B) + `obs_cnt::Int64` (8 B) + `reserved::NTuple{3,Int64}` (24 B) = **`64 B`**。
- `TRM` / `1X1`（1 個体あたり）: `params 83,344 B` + `AdamW (m, v) 166,688 B` + `ring 640 B` + `meta 64 B` = **`250,736 B <= 266,240 B`**。
- `TABL`（1 個体あたり）: `counts 18,432 B` + `meta 64 B` = **`18,496 B <= 266,240 B`**。
- 個体 A と個体 B の共有メモリ: **`0 B`**（`GS-4` で Agent ブロック静的監査に加え、**A と B の全可変配列のオブジェクト ID / ポインタが完全に素であること**を実行時検証）。

### §2.4 5 腕の構成（各評価種子 `s ∈ 940001:940016`、全 80 ジョブ）
1. **`TRM_PAIR`**: 主腕 `TRM(1,3,1) × TRM(1,3,1)`（Live 対話）
2. **`TRM_PAIR_ALT`**: 同種子 `s` の独立別ペア `TRM(1,3,1) × TRM(1,3,1)`（タグ `*_A2/*_B2/*_ENV2`、**同種子別ペア Cross-pair swap** 用）
3. **`ONE_PAIR`**: 再帰なし対照 `1X1(1,1,1) × 1X1(1,1,1)`（同パラメータ・同台帳・同プロトコル）
4. **`TABL_PAIR`**: 表引き対照 `TABL × TABL`（同プロトコル・同台帳上限内）
5. **`YOKED_TRM`**: 非随伴対照 `TRM(1,3,1) × TRM(1,3,1)`。実行順独立性を保証するため、`YOKED_TRM(s)` は自身の内部で `TRM_PAIR_ALT(s)` の発話列 $m^{\text{alt}}[1..T]$ を独立生成し（本番・`DET` 監査時に `TRM_PAIR_ALT(s)` ジョブが生成した $m^{\text{alt}}$ の SHA-256 と完全一致することを検証）、役割・時刻・音列長・観測回数・話し手 RNG 消費すべて `TRM_PAIR` と同一のまま聞き手入力音列のみ $m^{\text{alt}}_t$ へ差し替える。

---

## §3. 評価プロトコル（学習停止）・4 評価軸・予測 `E0..E3`・3 値機械ゲート

学習完了後、両個体の更新を完全停止し、決定論的 Obverter 発信＋決定論的 argmax 描画（§1.2 タイブレーク）で以下を計測（すべて `A→B` と `B→A` の平均）。演算量メータ（`ops_train`: 訓練中全 GEMM＋注意内積 MACs＋AdamW パラメータ更新回数［`TABL` はテーブル更新セル数］、`ops_eval`: 評価時推論 MACs［`TABL` はテーブル参照数］）を併記：
1. **訓練 48 光景 (`Z_TR_IDX`)**: `TR_exact`（全 9 セル一致率）、`TR_pix`（ピクセル正答率）、`TR_ll`（1 光景あたり対数尤度 bits）、`uniq`（使用ユニーク音列数）、`Hm`（発話エントロピー bits；決定論的発信ゆえ $I(X; m) = H(m)$）。$t=0$ 基準線 `t0_TR_exact`, `t0_HO_exact` も併記。
2. **留保 16 光景ゼロショット (`Z_HO_IDX`)**: `HO_exact`, `HO_pix`, `HO_ll`。
3. **音列シャッフル (`SH`)**: `Z_TR_IDX`（昇順 48 光景）の評価時に発信音列列を巡回 1 シフト `ms[mod(k, 48) + 1]` して聞き手へ渡し `SH_exact` を計測（`A→B`・`B→A` 平均）。
4. **Cross-pair swap（方言性 2 種、`Z_TR_IDX` 48 光景、4 方向平均）**:
   - **同種子別ペア交換 (`CROSS_SAME(s)`)**: `TRM_PAIR(s)` `(A1, B1)` と `TRM_PAIR_ALT(s)` `(A2, B2)` の 4 方向平均 `0.25 * (eval(A1,B2) + eval(A2,B1) + eval(B1,A2) + eval(B2,A1))`。
   - **別種子ペア交換 (`CROSS_DIFF(s)`)**: `i = s - 940000 ∈ 1..16`、相手種子 `s2 = 940000 + mod(i, 16) + 1` とし、`TRM_PAIR(s)` `(A1, B1)` と `TRM_PAIR(s2)` `(A2, B2)` の 4 方向平均 `0.25 * (eval(A1,B2) + eval(A2,B1) + eval(B1,A2) + eval(B2,A1))`。
5. **構成的 1 成分介入 (`IV`、分母固定 `576`、A・B 平均)**: 学習済み聞き手の全 64 音列 $m$ に対し、3 桁のうちちょうど 1 桁を他 3 値へ変更（`64 × 9 = 576` 介入）：
   - `IV_chg`: 描画光景 $Y$ が変化した件数 `/ 576`
   - `IV_val`: 変化後の $Y$ が空間 `C1` の妥当 64 光景のいずれかに一致した件数 `/ 576`
   - `IV_1at`: 変化前・変化後ともに妥当光景であり、かつ潜在属性 $z=(z_1,z_2,z_3)$ がちょうど 1 成分だけ変化した件数 `/ 576`
6. **補助指標**: 置換不変 `TopSim`（`Z_TR_IDX` 48 光景のペア間音列 Hamming 距離と属性 $z$ Hamming 距離の Pearson 相関、分散 0 なら `0.0`；A・B 平均）。

### 事前凍結予測 `E0..E3`（`predictions.toml` へ演算子込みで完全ミラー）
- **`E0`（整合性・全関門・負対照・決定性）**:
  - `experiments/freeze-s94-0.txt` 厳密 2 行一致、非変更参照 2 ファイル SHA 一致、`out/neg_controls.out`（先頭 1 行目 `script_sha256` 厳密 1 行一致・`NC-S1..NC-S11` 全 11 件各 1 回 `REJECTED_AS_EXPECTED`）、`GS-1..GS-7` 全 PASS、本番 80 ジョブ全件 `valid`・`finite`・`ledger <= 266,240 B`、`YOKED` の $m^{\text{alt}}$ SHA が全 16 種子で `TRM_PAIR_ALT` と一致、代表 3 ペア＋隣接 2 補助 `TRM_PAIR`（計 17 ジョブ）の単スレッド逆順決定性 17/17 ビット一致＋両側独立 `CROSS_SAME` (3/3)・`CROSS_DIFF` (3/3) ビット一致、Layer 2 ON/OFF 全永続状態 SHA 一致。
- **`E1`（随伴性＋方言創発、`TRM_PAIR` 16 ペア）**:
  - 訓練獲得: `median(TR_exact - t0_TR_exact) >= 0.25` かつ `count(TR_exact - t0_TR_exact > 0.10) >= 12`（/16）
  - 随伴性: `median(TRM_TR_exact - YOKED_TR_exact) >= 0.20` かつ `count(TRM_TR_exact > YOKED_TR_exact) >= 13`（/16）
  - 方言性: `median(CROSS_SAME_exact) < 0.80 * median(TR_exact)` かつ `median(CROSS_DIFF_exact) < 0.80 * median(TR_exact)`
  - 音列依存: `median(SH_exact) < 0.20 * median(TR_exact)` かつ `median(Hm) >= 3.5`
- **`E2`（構成的ゼロショット創発、`TRM_PAIR` vs `TABL_PAIR` 16 ペア）**:
  - 留保ゼロショット: `median(TRM_HO_exact - TABL_HO_exact) >= 0.0625` かつ `median(TRM_HO_pix - TABL_HO_pix) >= 0.05` かつ `count(TRM_HO_ll > TABL_HO_ll) >= 12`（/16）
  - 構成的介入: `median(TRM_IV_chg) >= 0.70` かつ `median(TRM_IV_1at - TABL_IV_1at) > 0.0` かつ `count(TRM_IV_1at > TABL_IV_1at) >= 12`（/16）
- **`E3`（案 B 再帰優位、`TRM_PAIR` vs `ONE_PAIR` 16 ペア、独立ゲート）**:
  - ペア差中央値 `median(TRM_HO_ll - ONE_HO_ll) > 0.0` かつ `count(TRM_HO_ll > ONE_HO_ll) >= 10`（/16）かつ `median(TRM_HO_exact - ONE_HO_exact) >= 0.0`（あわせて中央値の差・`HO_pix`・`IV_1at`・`TopSim` ペア差をすべて併記）。
- **機械ゲート `s94_0_gate` の評価優先順（厳密凍結）**:
  1. 確認済み NC 予期外受理 → **`STOP_REDESIGN`**（最優先、トップレベルガード）
  2. `!E0` → **`INVALID`**
  3. `E0 && E1 && E2 && E3` → **`PROCEED_S94_1`**
  4. `E0 && E1 && E2 && !E3` → **`SYMBOL_EMERGED_NO_RECURSION_GAIN`**
  5. その他 → **`REDESIGN_EMERGENCE`**

---

## §4. 関門 `GS-1..GS-7`・負対照 `NC-S1..NC-S11`・高速監査（`S94-4`）

### §4.1 関門（`smoke` および `run` 事前監査）
- **`GS-1`（空間 `C1` 正本検証）**: `ROW_P` 全 4 パターン相異なる（各パターン内 3 セル相異なる・最小ハミング距離 1）、64/64 単射、48/16 分割、単体属性 12/4 均等・2 属性ペア 3/1 均等を厳密検証。
- **`GS-2`（`TrmS94` 逆伝播数値微分検証）**: 全 13 パラメータ配列（`b_lm` 含む）で中心差分（`Float64`, `eps = 1e-5`）との相対 L2 誤差 `< 1e-4`。かつ `MUT[] = :sign`（RMSNorm 逆伝播符号反転変異）で誤差 `> 1e-3` 検出を確認。
- **`GS-3`（応答前 $X_t$ 遮断・Yoked 独立性検証）**:
  - `GS-3a`: `listener_draw` が $X_t$ を受け取らず、同一 $m_t$ に対し異なる $X_t$ でも出力ビット一致すること（漏洩注入フック `LEAK_X[] = true` で必ず失敗）。
  - `GS-3b`: Yoked 腕が現在発話 $m_t$ を聞き手更新へ使わず、現在発話を差し替えても聞き手更新がビット一致すること（漏洩注入フック `YOKE_LEAK[] = true` で必ず失敗）。
- **`GS-4`（バイト台帳・静的隔離・配列独立性・スクラッチ `NaN` 汚染・Layer 2 ON/OFF ビット一致）**:
  - 台帳上限 `<= 266,240 B`（`LEDGER_OVERFLOW[] = true` 注入を拒否）、`AGENT BLOCK` 静的テキスト監査、A/B 全可変配列オブジェクト非共有（`disjoint_storage`）実行時検証、`Work` スクラッチ `NaN` 汚染後の推論・勾配ビット一致。
  - **Layer 2 読み取り専用境界テスト**: テスト種子 `949003` 上で 200 ラウンド実行し、Layer 2 記録 ON/OFF で A/B 全永続状態（重み・`b_lm`・AdamW `m,v`・リングバッファ・`rng_state`・メタ）の SHA-256 ダイジェストおよび全評価値がビット完全一致すること（`L2_LEAK[] = true` で必ず失敗）。
- **`GS-5`（崩壊吸収状態からの脱出関門、テスト種子 `949003`）**:
  - `bg_collapse` 初期状態：`TRM_PAIR` / `ONE_PAIR` は `b_lm = Float32[2.0, -0.67, -0.67, -0.67]` かつ `lm = 0.0f0`（または微乱数 `σ = 0.02` により全 64 音列の初期 logit 差が `< 0.5`）、`TABL_PAIR` は `counts[1,:,:] = 10.0, counts[2:4,:,:] = 0.5`。
  - **初期吸収状態の事前検証**: 訓練開始前（`t = 0`）に、両個体 A/B ともに全 64 音列すべてで `listener_draw(ag, m) == (0,0,0,0,0,0,0,0,0)`（100% 全ゼロ背景描画）であることを厳密確認。
  - `T_ROUNDS = 4000` 実行後の凍結合格閾値（`TRM_PAIR`・`ONE_PAIR` 両方に要求：`TR_exact >= 0.25`, `TR_pix >= 0.80`, `IV_chg >= 0.70`, `uniq >= 20.0`；`TABL_PAIR`: `TR_pix >= 0.75`, `IV_chg >= 0.40`）。
  - **失敗時の扱い**: `GS-5` 不合格は `E0: MISS / s94_0_gate: INVALID`（本番実行禁止、閾値事後変更禁止、プロトコル再設計）。
- **`GS-6`（並列決定性・`-t 12` 強制・BLAS=1 固定・外部 `smoke.fingerprint` 再利用）**:
  - トップレベルで `BLAS.set_num_threads(1)` を固定し、`Threads.nthreads() == 12` を要求（`-t 2` 等は拒否、`GS-7` および `NC-S10` で実起動検証）。
  - テスト種子 `949003, 949004` の短縮実行（`T = 400`）で、`-t 12` プロセス内の逐次昇順・逐次逆順・12 スレッド並列（動的キュー）の全評価値および最終永続状態 SHA が 100% ビット一致すること。
  - **外部指紋ファイル `out/smoke.fingerprint` による高速再利用**: `smoke` 完了時に `out/smoke.out` を確定書き出しした直後、外部ファイル `out/smoke.fingerprint` に完全環境指紋（`s94_0_run.jl` SHA, `neg_controls.jl` SHA, 非変更参照 2 ファイル SHA, `Project.toml` SHA, `Manifest.toml` SHA, `freeze-s94-0.txt` SHA, `VERSION`, `Threads.nthreads()`, `BLAS.get_num_threads()`, `Sys.CPU_NAME`, `JULIA_CPU_TARGET`, `JLOptions(opt_level, check_bounds, fast_math)`）および `smoke_out_sha256 = sha256(out/smoke.out)` を保存する。
  - `run` 実行時に `out/smoke.out`・`out/smoke.fingerprint` が両方存在し、全指紋項目一致・`sha256(out/smoke.out) == smoke_out_sha256`・`smoke.out` に `smoke: PASS` 確認済みのときのみ `GS-6` を再利用（欠落・1 項目でも不一致なら自動で `GS-6` を再実行し、再利用判定結果をログ明記）。
- **`GS-7`（隔離 `/tmp` CLI 実起動・評価種子遮断・書込失敗フォールバック・`STOP_REDESIGN` 優先）**:
  - `/tmp` の隔離コピー上で `smoke` の評価種子拒否、`-t 2` 拒否、書込不能出力パス時の stdout 判定行フォールバック、および `NC` `ACCEPTED_UNEXPECTEDLY` 時の最優先 `STOP_REDESIGN`（bootstrap 障害より優先）を CLI 実起動で検証。

### §4.2 負対照 `neg_controls.jl`（1 障害 1 NC・全 11 件、すべて `REJECTED_AS_EXPECTED` 必須）
各 NC は該当障害のみを単独注入し、他はすべて正常な状態で期待通りの拒否理由により拒否されることを検証する：
- `NC-S1`: 凍結ファイル改ざん（`freeze-s94-0.txt` ハッシュ不一致）
- `NC-S2`: 非変更参照 `core/jsmath.jl` SHA 不一致
- `NC-S3`: 非変更参照 `experiments/c0_trm/TrmC0.jl` SHA 不一致
- `NC-S4`: `TrmS94.MUT[] = :sign`（RMSNorm 逆伝播符号反転変異）
- `NC-S5`: `LEAK_X[] = true`（応答前 $X_t$ 聞き手漏洩）
- `NC-S6`: `YOKE_LEAK[] = true`（Yoked 腕への現在発話漏洩）
- `NC-S7`: `LEDGER_OVERFLOW[] = true`（バイト台帳上限超過・単独）
- `NC-S8`: `L2_LEAK[] = true`（Layer 2 読み取り専用境界違反・単独）
- `NC-S9`: `smoke` モードでの評価種子 `940001` モデル構築試み（単独）
- `NC-S10`: `-t 2` スレッド数不一致（隔離 CLI 実起動・単独）
- `NC-S11`: 改ざんした `smoke.fingerprint` に対して `GS-6` 再利用判定 `can_reuse_gs6` が必ず `false`（再利用拒否・再実行強制）を返すこと
- `out/neg_controls.out` は **1 行目固定** で `script_sha256: <sha256(vcat(read(s94_0_run.jl), read(neg_controls.jl)))>` を厳密 1 行、続いて `NC-S1..NC-S11` を各 1 回ずつ記録する。

---

## §5. 実装・実行手順（I 段 4 点チェックリスト事前埋込）
1. 3 者並列 S-R で本仕様書 r1 および `predictions.toml` r1 の合意を取得し、`experiments/freeze-s94-0.txt`（厳密 2 行）へ SHA-256 凍結。
2. `claude-lab`（Opus 5.5）が `experiments/s94_0_symbol_emergence/s94_0_run.jl` および `neg_controls.jl` を実装（4 点チェックリスト厳守）。
3. `neg_controls.jl`（11/11 `REJECTED_AS_EXPECTED`）および `s94_0_run.jl smoke`（`GS-1..GS-7 PASS`・`out/smoke.fingerprint` 生成）を取得し、`codex-lab` 独立 I-R で全項目 `ACCEPT` を取得するまで `run` は実行しない。
4. `ACCEPT` 後に `julia --project=. -t 12 experiments/s94_0_symbol_emergence/s94_0_run.jl run` を実行し、全凍結ファイル照合・非変更境界検証・結果報告書 `discussion/notes/S94-0-results.md` を作成する。
