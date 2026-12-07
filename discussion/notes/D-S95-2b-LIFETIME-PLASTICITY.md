# D-S95-2b-LIFETIME-PLASTICITY（r2.1・3 者 D-round 3 往復合意確定版）: Phase 2b-2 最小 2D 空間種 `AUE-2D` における物理代謝内発 3 因子生涯局所可塑性（Phase 3 C2 直結）

- **改訂履歴**:
  - **r0**（2026-12-07、`neon-lab` 初稿）
  - **r1**（2026-12-07、Round 1 全指摘統合：Antithetic 対ブロック化・EMA 廃止・2400-bit `upkeep_paid_full` 厳密判定・`REEVAL_LIVE` 由来 `REEVAL_YOKED_MOD`・`REEVAL_PERT_ONLY` 12 条件化・`E2c` 二重通過・`NC-P1..NC-P22`）
  - **r2**（2026-12-07、Round 2 全指摘統合：`claude-lab`［`.claude-turns/20261207-193301-low.json` P1/P3/P4/P5 `ACCEPT`, P2 `BLOCK`, P6 `REVISE`］・`codex-lab`［`.codex-turns/20261207-193300-low.jsonl` P3/P5/P6 `ACCEPT`, P2 `BLOCK`, P1/P4 `REVISE`］の全指摘と P2 BLOCK を完全解消）：
    1. **P2 BLOCK 完全解消（ペア開始歩頭入力固定 $x_j(s_0)$ による厳密ゼロドリフト化＋前提の厳密明示＋トレンド注入検証）**: ペア途中で入力 $x_j(s)$ に時間トレンドがあると旧 $e^{(1)}_j - e^{(2)}_j$ が $W = 0$ でも $\mathbb{E}_\sigma \neq 0$（残差 $(X_2 - X_1)/2$）となる両者一致反例を受け、資格トレースを **ペア開始歩頭 $s_0 = 18 p$（先攻符号 $\sigma$ 適用前の確定入力）に固定した $e^{\text{pair}}_j = x_j(s_0) \cdot (d_1 - d_2)$**（ここで $d_1 = \sum_{s \in h1} \Delta c(s)$, $d_2 = \sum_{s \in h2} \Delta c(s)$）へ改訂。`NC-P21` ①へ「$W = 0$ 上で前半 $x_j = 1$・後半 $x_j = 0$ の極端トレンド注入下での $\sigma$ 平均更新和 `== 0` 検証（反証条件：非ゼロなら不成立）」を追加。
    2. **P1 REVISE 解消（`:off` 時の完全無参照ガード）**: §2.3 ステップ 3 の純代謝ペア累積に **`plast_mode != :off && s < 990`** を明示付与し、`:off` 時は `phase`, `M_1`, `M_2`, `d_1`, `d_2`, `x0` を初歩から一切参照・更新しない一意実行順を確定。
    3. **P4 REVISE 解消（`REEVAL_YOKED_MOD` 割当列 vs 適用列の別集計・相関分布併記・未定義時判定凍結）**: `REEVAL_YOKED_MOD` 監査において、①全 55 枠の割当列（`assigned_mod_seq`：死亡後 `0` 含む全 55 枠、`REEVAL_LIVE` 全体と厳密度数一致）と ②受け手生存中の実適用列（`applied_mod_seq`）を別集計。再生符号列と自己 `M_1 - M_2` の相関 $r$ について、分布（系統別 `mean|r|, median|r|, max|r|, n_defined, n_undefined`）を必須併記し、全 `0` 列（分散 `0`）または有効ペア数 `< 2` は `r = undefined` として別計上する事前規則を凍結。
    4. **P6 REVISE 解消（保守見積もり内訳の 1 行統一）**: 全箇所で「本走行 12T（約 `26.7〜30.0 分`）＋代表 1 系統単スレッド逆順監査 1T（約 `11.0〜13.0 分`）＝合計保守見積もり **約 `37〜43 分`**」と内訳を統一明記。
  - **r2.1**（2026-12-07、Round 3 最終収束：`claude-lab`［`.claude-turns/20261207-193641-low.json` **`P1〜P6 ALL ACCEPT`**, `BLOCK 0`］・`codex-lab`［`.codex-turns/20261207-193640-low.jsonl` `P1/P3/P4/P5/P6 ACCEPT`, `P2` BLOCK 解除・表現精密化 1 点, `BLOCK 0`］の軽微 2 点を反映して確定）：①一般の $W \neq 0$ における成立条件を「入力一定・前後半対称は厳密 $\mathbb{E}_\sigma[e^{\text{pair}}_j] = 0$ の十分条件であり、途中遷移により反転条件が非対称となる場合は **非ゼロ残差が生じ得る**（次数保証なし）」へ厳密化、②`NC-P21` ①へ `W = 0`・固定 `σ ∈ {+1, -1}` での `d1 - d2 == 9σ` 直接検証 1 行を追記。
- **位置づけ**: `S95-2`（`CONT_LIN30` 純連続重み進化、`HOLD_NO_SPATIAL_GAIN`）を受け、2026-12-07 ユーザー選択 **案 1（Phase 2b-2：`S95-2b` 生涯局所可塑性 — Phase 3 C2 直結）** を具体化する設計書。合流設計図 [`D-PHASE2-CONVERGENCE-BLUEPRINT.md`](D-PHASE2-CONVERGENCE-BLUEPRINT.md)（r2.1）および凍結済み物理基盤・Port 契約・`CONT_LIN30` コアを 1 バイトも変更せず継承する。
- **状態**: **3 者 D-round 3 往復合意確定（`BLOCK 0`、承認票 `S95-2b-1`〜`S95-2b-5` ユーザー判断待ち；未承認・未凍結・未実装）**。
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/`・現行系列 **全 16 既存凍結ファイル（38 件）**・`experiments/s92_common/`・`experiments/s95_0_spatial_2d/`・`experiments/s95_1_spatial_evo_opt/`・`experiments/s95_2_spatial_cont/`・未使用主列種子（`1600–1617`, `2860–2899`）・既消費および温存済み過去種子は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §0 確認した事実・推論・提案（反証条件つき）

### 0.1 確認した事実（`S95-2` 実測および実コード監査）
1. **`S95-2`（案 2A：純連続重み進化 `CONT_LIN30`）の確定結果**（`discussion/notes/S95-2-results.md`）：
   - 対角視野重みは `0.00 -> +30.79`（15/16 系統で正、対照 `OFF_MUT -3.76`）へ単調増加し、`E2a = 11/16`（`+102.0`, `p = 0.0467`）・`E2c = 5/16`・`n_joint_causal = 4/16` まで前進したが、同身体・同費用 6 の純制御対照 `REEVAL_ZERO_C6`（`21,213` 胞子）に対し `REEVAL_LIVE`（`18,341` 胞子）は `1/16` 勝（`-13.54%`）で敗北（`verdict = HOLD_NO_SPATIAL_GAIN`）。
   - 中間重み診断では、①方向バイアス `W[d, 6]` の正方向運河化（`LIVE +31.80`, `OFF +41.41`）、②非対角ノイズ重み膨張（`|offdiag| = 34.66 > diag 30.79`）、③50% 変異負荷（755 変異個体/系統）が観測された。
2. **物理層 `core/matter.jl`・`s95_0_core.jl`・Phase 3 `rust/onelife-trm/src/head_c2.rs` の実コード仕様**：
   - `core/matter.jl:100-122` では分裂自体は総結合質量 $M_B = \sum_{i: C_i \neq 0} B_i$ を保存し、`step! + kc_upkeep!` 後（`try_spore!` 前）の正味変化 $\Delta m(s) = B_{\text{mid}}(s) - B_{\text{pre}}(s)$ が純物理代謝収支（採餌結合 − 基礎代謝 − 回転 − 枯死 − 維持費）に一致する。
   - `s95_0_core.jl:537-561` の `kc_upkeep!` は維持費を全額徴収した後に `B[i] < THETA_EXIST (0.2)` のセルを枯死させるため、**完納と一部枯死は両立する**。また `core/matter.jl:107` により `kc_upkeep!` 入口の生存セルはすべて `B[i] >= 0.2` であるため、通常生存時の `B_pre_kc >= 0.2 >> 0.016 = KC_LIFE * 8` となる。
   - `D-PHASE2-CONVERGENCE-BLUEPRINT.md` §3.2 より、分裂・前線移動の物理応答時定数は **約 7〜20 歩**。
   - `rust/onelife-trm/src/head_c2.rs:110-207` の C2 オンライン頭学習は `FrozenOnDeath`・`FadedOnUpkeepShortfall`（`w0` 方向へ `7/8` fade）・`SkippedOnBudget`・`Updated` の 4 区分更新契約を持つ。

### 0.2 推論と仮説（4 つの罠の事前回避）
1. **罠 1（胞子切出しスパイクと切出し後縮小バイアス）**: `try_spore!` 前の `dm = B_mid - B_pre` を使うことで胞子切出し質量の直接混入は防げるが、切出し直後は身体が 3 セル小さくなり次歩以降の総採餌量 `dm` が下がる。
2. **罠 2（`W = 0` 片側性 × 時間トレンド・入力トレンドによる無因果ドリフト）**: `W = 0` では `ctl_1..4` は $\sigma = -1$ のみ $\Delta c = -1$、`ctl_5` は $\sigma = +1$ のみ $\Delta c = +1$ となり $\mathbb{E}[\Delta c] \neq 0$。単一ブロック＋EMA ベースラインでは成長期の遅れや胞子放出後の縮小により、また歩ごとの $\Delta c(s) x_j(s)$ 積算では入力 $x_j(s)$ の時間トレンドにより、因果と無関係なドリフトが残る。
   - **数理的解消（ペア開始入力固定 Antithetic 対ブロックと成立前提の厳密明示）**: 同一選択行 $o^*$ に対し、前半 `K_HALF = 9` 歩（$+\sigma A_{\text{pert}}$）と後半 `K_HALF = 9` 歩（$-\sigma A_{\text{pert}}$）の対ブロック（ペア長 `18` 歩、`lcm(18, 20) = 180`, `lcm(18, 250) = 2250 > 1000`）を組み、先攻符号 $\sigma \in \{-1, +1\}$ を毎回 50/50 独立抽選する。資格トレースは **ペア開始歩頭 $s_0 = 18 p$ の確定入力 $x_j(s_0)$（$\sigma$ 適用前であり $\sigma$ と統計的独立）** を用いて $e^{\text{pair}}_j = x_j(s_0) \cdot (d_1 - d_2)$（$d_1 = \sum_{h1} \Delta c, d_2 = \sum_{h2} \Delta c$）とする。
   - **厳密な成立前提**:
     - ① **$W = 0$（Gen 0 初期境界）**: 任意の $x(s)$ に対し $z(s) \equiv 0$ となるため $d_1 - d_2 = +9\sigma$ が入力トレンド非依存に成立し、任意の代謝トレンドおよび任意の入力トレンド下でも **$\mathbb{E}_\sigma[e^{\text{pair}}_j] = 0$ が厳密恒等成立** する。
     - ② **一般の $W \neq 0$**: ペア内 18 歩で入力 $x(s)$ が一定（または $\Delta c$ 発生が前後半対称）であることは厳密 $\mathbb{E}_\sigma[e^{\text{pair}}_j] = 0$ の **十分条件** であり、ペア途中で $x(s)$ が変化して前半と後半の反転条件が非対称になる場合は **非ゼロ残差が生じ得る**（次数を保証する仮定はない）。本設計ではこれを前提として明示し、実走行での残差影響は `REEVAL_YOKED_MOD`（`E5b`）および dev シャッフル対照で直接検証する。
3. **仮説（事前予測に留め、保証とはみなさない）**: 餌のある方向（$s_d = 1$）と餌のない方向（$s_d = 0$）が時間的に交替する環境上で、Antithetic 3 因子更新が $s_d = 1$ 時の分裂維持（`W[d,d] > 0`）と $s_d = 0$ 時の無駄分裂抑制（`W[d,6] < 0`）・後端撤退（`W[5,6] > 0`）を分離獲得し、純進化単独腕および `ZERO_C8` / `NOCTL_C4` を上回れるかを実験で問う（※$x_d(s_0) = 1$ のペア単体では $e_d = e_{\text{bias}}$ で同方向に動くため、逆符号分離が 1,000 歩内で成立するかは純粋な実験検証課題である）。
4. **罠 3（ダーウィン継承厳守と維持費・予算契約）**: 体細胞学習済み `W_soma` の胞子へのコピー（ラマルク継承）を禁止し、生殖系列 `W_gen` のみを継承する。可塑性器官には固定物理課金 `N_COST_PLAST = 8` を課し、`head_c2.rs` 継承の 4 区分更新契約を実装する。

### 0.3 提案と反証条件（事前拘束・非誇張射程限定）
- **本実験 `S95-2b` が問うこと**:
  - 凍結済み物理環境・`core/matter.jl`・`s95_0_core.jl`・`s95_2_core.jl`・`port_mapping_contract.toml` を 1 バイトも変更せず固定し、外付け報酬ゼロ・ラマルク継承禁止・毎歩物理課金（`N_COST_PLAST = 8`）のもとで、**Antithetic 物理代謝内発 3 因子生涯局所可塑性** を導入したとき、16 新規評価系統（`953001..953016`）で空間視野 3 因果関門（`E2a..E2c`）・進化腕間（`E3a..E3b`）・受動成長／純制御突破（`E4a`, `E4c`）・可塑性因果関門（`E5a: 同費用純進化超え`, `E5b: 同分布 YOKED_MOD 超え`）の全 9 関門を同時通過するか。
- **反証条件・撤退基準（事前拘束・非誇張限定）**:
  1. **dev 健全性関門（テスト種子 `959301..959304`、変異進化腕非実行・予測事前凍結；通過射程は当該 4 種子に限る）**: (a) `GS-INPLACE` 1 ビット不一致、(b) `W_0 = 0, n_cost = 8` の可塑性 `:off` および `:live` の Gen 0 非空保証が各 `4/4` 未満、(c) `W_REF_TRACK (n_cost = 8, :off)` 対 `CIRCUIT_NOCTL (n_cost = 4)` で `10 * S_noctl >= 7 * S_ref` または `10 * T_noctl >= 7 * T_ref`（分母 0 含む）のいずれかに該当すれば **`STOP_REDESIGN`** とし本試験へ進まない。
  2. **本試験撤退基準**: 全 9 主関門のいずれか 1 つでも未達の場合は **Phase 3（TRM 接続）へは進まない**。
  3. **陰性結果の射程限定（非過剰断定）**: `E5a` や `E4c` が `< 12/16` に留まった場合、確定するのは **「指定の 3 因子則（ペア開始入力固定 Antithetic `K_HALF = 9`, `A_PERT = 64`, `ETA_STEP = 18`, `N_COST_PLAST = 8`, `G = 48`）と現行 P2-1 環境の組合せでの 16 系統再現基準未達」** である（環境単独原因と可塑性則原因の切り分けは分解診断 `REEVAL_PERT_ONLY` / `REEVAL_PLAST_OFF` / `EVOLVED_PLAST_NOMUT`・重み凍結診断・`M_1 - M_2` 診断をもとに次手［案 3 環境再設計等］を判断する）。

---

## §1 新規未使用種子と 8 ハッシュタグ体系（衝突 0 確認済み）

`git grep -lw main AUE-1st` および全作業木 `rg -nw --no-ignore --hidden -g '!.git'` にて（`HANDOFF-20261207.md` の候補例示 1 行を除き）**衝突 0（`RG_WORKTREE_COLLISION_ZERO`）** を確認済み：
- **dev 1 回限り健全性確認用（4 種子、変異進化腕非実行）**: `959301..959304`
- **本番評価用（16 系統、1 回限り消費・再利用禁止）**: `953001..953016`（代表逆順決定性対象：`953001`）
- **評価余白（未使用温存）**: `953017..953024`
- **予備テスト種子（未開封温存）**: `959305..959308`
- **`smoke`・負対照専用合成種子**: `959995`（予備 `959994` 未使用温存）

`s95_2b` 独自ハッシュタグは以下の **8 種に厳密統一** する（環境・`YOKED-2D` 視野ドナーの `"S95-0:patch_dir"`, `"S95-0:yoked_shift"` は凍結済み `s95_0_core.jl` から無変更継承）：
1. `"S95-2b:mut_gate"`（生殖系列変異採否 50%）
2. `"S95-2b:mut_row"`（1 出力行選択、`U5_LIMIT` 拒否サンプリング）
3. `"S95-2b:mut_val"`（選択行 6 成分 Irwin-Hall 4 変数生成、`U33_LIMIT` 拒否サンプリング）
4. `"S95-2b:pick"`（世代交代非復元抽選）
5. `"S95-2b:reeval_pick"`（独立再評価スナップショット抽選）
6. `"S95-2b:plast_row"`（Antithetic ペア探索出力行 $o^* \in \{1..5\}$ 選択、`U5_LIMIT` 拒否サンプリング）
7. `"S95-2b:plast_sign"`（Antithetic ペア先攻符号 $\sigma \in \{-1, +1\}$ 選択、上位 1 ビット判定）
8. `"S95-2b:yoked_mod_shift"`（`REEVAL_YOKED_MOD` 用非零循環ペアシフト `1..54` 選択）

---

## §2 不変継承基盤・4 継ぎ目契約・Antithetic 3 因子生涯局所可塑性の厳密仕様

### 2.1 1 バイト不変継承・4 継ぎ目契約・新種 `species_aue_2d_p2b_plast.toml`
- **起動時 64 桁 SHA-256 照合対象（1 バイト不変継承ファイル）**:
  - `core/matter.jl`: `00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca`
  - `core/jsmath.jl`: `65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1`
  - `experiments/s95_0_spatial_2d/s95_0_core.jl`: `a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db`
  - `experiments/s95_0_spatial_2d/port_mapping_contract.toml`: `c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee`
  - `experiments/s95_0_spatial_2d/species_aue_2d.toml`: `1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a`
  - `experiments/s95_2_spatial_cont/s95_2_core.jl`: `82f13606a0476c81b11a9994c8ec53f817ba6701f8e067fcaf94920a04beb8e9`
  - `experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml`: `2260cd702f6093c1578e26bbee6adc79b0e1bbd005bdbe1c79eba00e0ef3696b`
- **`experiments/s95_2b_lifetime_plasticity/species_aue_2d_p2b_plast.toml`（新設・識別子分離）**:
  - `species_id = "AUE-2D-Spatial-P21-ContLin30-Plast3F"`
  - `spec_version = "0.3.0"`
  - `derived_from = "AUE-2D-Spatial-P21-ContLin30"`
  - `derived_from_sha256 = "2260cd702f6093c1578e26bbee6adc79b0e1bbd005bdbe1c79eba00e0ef3696b"`
  - `mapping_spec_hash = "c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee"`
  - `allowed_organ_types = ["spatial_cont_lin30_plast3f"]`
  - `[ports]`, `[budget]`, `[dormancy]`, `substrate`, `individual_boundary`, `phenomenal_claim = "not_certified"` は `species_aue_2d.toml` と完全同一。
- **全 18 凍結ファイル照合体制の統一明記**:
  - 現行既存 **16 本（38 件）**：`freeze-s90`, `s91a`, `s91b`, `s92-0..6`, `s92-common`, `s95-0-dev`, `s95-0`, `s95-1`, `s95-2-dev`, `s95-2`。
  - 本実験新設 **2 本**：17 本目 `experiments/freeze-s95-2b-dev.txt`（dev 実行前凍結）、18 本目 `experiments/freeze-s95-2b.txt`（本試験前凍結、厳密 2 行：`predictions.toml`・本仕様書）。
  - 本試験 `GS-0` および本番冒頭では **全 18 凍結ファイル** を 1 行も欠かさず SHA-256 実測照合する。

### 2.2 物理課金・ダーウィン継承厳守・`head_c2.rs` 4 区分更新契約
- **固定物理課金**:
  - 可塑性機構搭載系・`EVO_ONLY_LIVE_MUT`・`REEVAL_ZERO_C8`・`REEVAL_PLAST_OFF`・`REEVAL_PERT_ONLY`・`REEVAL_YOKED_MOD`：**`N_COST_PLAST = 8` 単位**（毎歩 `SC.kc_upkeep!(w, 8)` ＝ `0.016 mu/step`、胞子決済 `creq_set(8) = (8, 9)`・`billed = 8`［`8/128 = 0.0625 mu`］・2400-bit `SC.verify_settlement(..., 8)`）。
  - 低コスト受動成長対照 `REEVAL_NOCTL_C4`：`CIRCUIT_NOCTL`（`N_COST_NOCTL = 4`）。
- **ダーウィン継承厳守（ラマルク継承禁止）**:
  - 不変の生殖系列重み `W_gen::Lin30` と可変の体細胞重み `W_soma::Vector{Int16}`（発芽時 `W_soma = collect(W_gen)`）を分離保持。胞子放出確定時に次世代へ継承・変異させる元重みは **必ず `W_gen`**（`S952Core.mutate_lin30(W_gen, seed, g, slot, emit_seq; force=false, tag_prefix="S95-2b")`）。
- **維持費完納判定と `head_c2.rs` 4 区分ポストステップ契約（優先順厳密固定）**:
  - `SC.kc_upkeep!(w, n_cost)` 実行直前に、生存セル `B` 合計の 2400-bit MPFR 厳密和 $B_{\text{pre\_kc}}^{\text{exact}} = \sum_{i: C_i \neq 0}^{\text{2400-bit}} B_i$ および `died_before_kc = w.died` を取得する。
  - `SC.kc_upkeep!(w, n_cost)` 実行後に以下を独立判定する：
    - `alive_post = any(!=(0x00), w.C)`
    - **`upkeep_paid_full = (B_pre_kc_exact >= SC.bf(SC.KC_LIFE * n_cost))`**（2400-bit 厳密判定；浮動小数点 `outflow` 差分・`1e-12` 許容を一切使わない）
    - **`kc_induced_death = w.died - died_before_kc`**（独立診断カウンタであり、`upkeep_paid_full` に混ぜない）
    - **`has_budget = (step_ops <= ops_per_step)`**（`step_ops <= 100 << 10000` のため通常は常に `true` だが、契約上の独立判定口として保持し `NC-P22` で予算不足注入を検証）
    - ※`core/matter.jl:107` により `kc_upkeep!` 入口の全生存セルが `B[i] >= 0.2` であるため、通常生存時は `B_pre_kc_exact >= 0.2 > 0.016` で `upkeep_paid_full == true` となる物理的帰結を誠実に明記する（本走行では `FadedOnUpkeepShortfall` は非常保護契約として機能し、境界動作は `NC-P22` の合成低 `B` 注入で直接保証する）。
  - **4 区分優先順（`head_c2.rs:191-230` 完全対応）**:
    1. `!alive_post` ⇒ **`FrozenOnDeath`**（更新・fade ともに凍結）
    2. `!upkeep_paid_full` ⇒ **`FadedOnUpkeepShortfall`**（ペア更新フラグ `pair_upkeep_ok = false` とし、即座に全 30 成分をゼロ方向整数除算で `W_gen` へ `7/8` fade：`W_soma[k] = Int16(Int(W_gen[k]) + div(7 * (Int(W_soma[k]) - Int(W_gen[k])), 8))`）
    3. `!has_budget` ⇒ **`SkippedOnBudget`**（ペア更新フラグ `pair_budget_ok = false`、fade なし・更新なし）
    4. それ以外 ⇒ **`Updated`**（ペア末かつ `mod_sign != 0` のとき 3 因子更新を実行）

### 2.3 ペア開始入力固定 Antithetic 3 因子生涯局所可塑性則（100% 厳密整数・EMA 廃止）

- **固定ハイパーパラメータ（新規固定数値・事前凍結・チューニング禁止）**:
  - サブブロック長：**`K_HALF = 9` 歩**、ペア長 **`K_PAIR = 18` 歩**（`lcm(18, 20) = 180`, `lcm(18, 250) = 2250 > 1000`）
  - 完全ペア数：**`N_PAIRS = 55`**（ペア番号 `p = 0..54`：歩 `s = 0..989`；端数歩 **`s = 990..999` は `c = c_det`, `Δc = 0`, 摂動なし・更新なし** と厳密定義）
  - 探索摂動振幅：**`A_PERT = Int64(64)`**（`q8` で `0.25`）
  - 純代謝収支の固定小数点スケール：**`M_QSCALE = 65536`**（$2^{16}$；1 歩純代謝 `dm = B_mid - B_pre` を `dm_q = trunc(Int64, round(clamp(dm, -64.0, 64.0) * 65536.0))` と量子化）
  - ペア変調不感帯：**`M_DEADBAND = Int64(1024)`**（約 `0.0156 mu / 9 歩`、完全符号対称）
  - 学習率：**`ETA_STEP = Int64(18)`**（`ETA_STEP / K_HALF = 18 / 9 = 2`、丸め誤差ゼロ・完全符号対称）

- **1 歩 $s \in \{0..999\}$ の厳密実行順序（`plast_mode ∈ (:live, :yoked_mod, :pert_only, :off)`）**:
  1. **歩頭観測とペア開始判定（`step_head_before_matter_step`）**:
     - `SC.torus_centroid`, `SC.vision`, `SC.intero` により入力 `inp` と拡張入力 $x = (\text{inp}_1..\text{inp}_5, 1)$ を得る。
     - **`plast_mode != :off && s < 990 && s % 18 == 0` のとき（ペア開始）**:
       - ペア番号 `p = s ÷ 18`（`0..54`）。
       - **ペア開始入力固定**: `x0 = x`（6 成分、$\sigma$ 適用前の確定値として保持）。
       - 探索行 $o^* \in \{1..5\}$ を `S952Core.draw_row_from(att -> SC.derive_u32("S95-2b:plast_row", seed, g, slot, p, att))` で決定（`U5_LIMIT` 拒否サンプリング、全腕・全 `plast_mode` 共通乱数）。
       - 先攻符号 $\sigma \in \{-1, +1\}$ を `u = SC.derive_u32("S95-2b:plast_sign", seed, g, slot, p)` の上位 1 ビット（`(u >> 31) == 0 ? +1 : -1`）で決定。
       - `d1 = 0`, `d2 = 0`, `M_1 = 0`, `M_2 = 0`, `pair_upkeep_ok = true`, `pair_budget_ok = true` をリセット。
     - 現行 `W_soma` で $z_o = \sum_{j=1}^6 \text{Int64}(W_{\text{soma}}[o, j]) \cdot \text{Int64}(x_j)$ と決定論的出力 $c^{\text{det}}$ を計算。
     - `plast_mode == :off || s >= 990` のとき：実行動出力 $c = c^{\text{det}}$、$\Delta c = 0$（`:off` 時はペア状態 `phase, x0, d1, d2, M_1, M_2` を一切参照・更新しない）。
     - `plast_mode != :off && s < 990` のとき：`phase = (s % 18 < 9) ? 1 : 2`、現行符号 `cur_sign = (phase == 1 ? +σ : -σ)` として行 $o^*$ のみ $z'_{o^*} = z_{o^*} + \text{cur\_sign} \cdot A_{\text{pert}}$ で実行動出力 $c$ を計算し、$\Delta c = c_{o^*} - c^{\text{det}}_{o^*} \in \{-1, 0, +1\}$ を得る。`phase == 1` なら `d1 += Δc`、`phase == 2` なら `d2 += Δc`（$|d_1|, |d_2| \le 9$）。
     - **`E2c` 1 ビット視野反転プローブ（`REEVAL_LIVE` 併走、読取専用・状態／資格トレース非改変）**: 唯一方向 `d*` の歩頭で `inp_flip` を作り、①同一固定摂動下の実行動出力差（`c(inp)` vs `c(inp_flip)`）、②摂動なし `c_det(W_soma, inp)` vs `c_det(W_soma, inp_flip)`、③生殖系列 `c_det(W_gen, inp)` vs `c_det(W_gen, inp_flip)` の 3 系列を同時集計する。
  2. **物理ステップ・`kc_upkeep!`・4 区分判定・純代謝累積（胞子切出し前）**:
     - `B_pre = sum_live_B(w)` → `SC.step!(w, sources, ctl)` → 2400-bit `B_pre_kc_exact` ＆ `died_before_kc` 取得 → `SC.kc_upkeep!(w, n_cost)`。
     - `alive_post`, `upkeep_paid_full`, `kc_induced_death`, `has_budget` を判定。
     - **`plast_mode != :off && s < 990` のときのみ**: `B_mid = sum_live_B(w)`、`dm = B_mid - B_pre`、`dm_q = trunc(Int64, round(clamp(dm, -64.0, 64.0) * 65536.0))` とし、`phase == 1 ? (M_1 += dm_q) : (M_2 += dm_q)` を実行。
     - `!alive_post` ⇒ `FrozenOnDeath` で終了（`:off` 時はそのまま生存終了）。`plast_mode != :off` のとき、`!upkeep_paid_full` ⇒ `pair_upkeep_ok = false`＋`FadedOnUpkeepShortfall` 実行、`!has_budget` ⇒ `pair_budget_ok = false`。
  3. **ペア末 3 因子更新（`plast_mode != :off && s < 990 && s % 18 == 17 && alive_post`）**:
     - ペア変調符号 `mod_sign ∈ {-1, 0, +1}` の決定：
       - `:live`：`diff = M_1 - M_2`、`mod_sign = diff > M_DEADBAND ? +1 : diff < -M_DEADBAND ? -1 : 0`（`REEVAL_LIVE` 時は `mod_seq[slot][p + 1] = mod_sign` として記録；死亡済み未達ペアは `0`）。
       - `:yoked_mod`：`REEVAL_LIVE` 記録配列から `donor_slot = (expected_len == 1 ? 1 : mod(slot, expected_len) + 1)`、`p_shift = 1 + Int(SC.derive_u32("S95-2b:yoked_mod_shift", seed, g_reeval, slot) % UInt32(54))`（`1..54`）を用い、`mod_sign = live_mod_seq[donor_slot][mod(p + p_shift, 55) + 1]`。
       - `:pert_only`：`mod_sign = 0`（探索摂動のみ・重み更新完全停止）。
     - `pair_upkeep_ok && pair_budget_ok && mod_sign != 0` のとき、選択行 $o^*$ の 6 成分 `j = 1..6` のみ更新：
       $$e^{\text{pair}}_j = x_j(s_0) \cdot (d_1 - d_2) \in [-18, +18]$$
       $$\Delta w_j = \text{clamp}\big(\text{div}(\text{mod\_sign} \cdot 18 \cdot e^{\text{pair}}_j,\ 9),\ -18,\ +18\big)$$
       $$W_{\text{soma}}[o^*, j] \leftarrow \text{Int16}(\text{clamp}(\text{Int}(W_{\text{soma}}[o^*, j]) + \Delta w_j,\ -1024,\ +1024))$$
  4. **胞子決済と保存則検証（凍結済み `s95_0_core.jl` 無変更呼出）**:
     - `SC.try_spore!(buf, w, n_cost, s)` を実行し、決済確定時は **`W_gen`** から子胞子重みを生成（`W_soma` 非使用）。毎歩 `|SC.total(w) + exported - total0| < 1e-9`。

---

## §3 バイアスフリー 1 回限り dev 健全性確認（テスト種子 `959301..959304` のみ）

承認後・本仕様凍結前に、**評価種子 `953001..953016` 非接触・変異進化腕非実行（チューニング厳禁）** のもと、事前凍結 `experiments/freeze-s95-2b-dev.txt` を作成して 1 回限り実行する（通過の射程は当該 4 種子に限る）：
1. **`GS-INPLACE`（合成種子 `959995`）**: `W_0 = 0`・`W_REF_TRACK`, `n_cost = 8`, `plast_mode ∈ (:live, :yoked_mod, :pert_only, :off)` および合成低 `B` fade ケースで `in-place` vs `deepcopy` 参照実装が全 1,000 歩・全物理状態・全可塑性状態・全決済で 100% ビット一致。
2. **Gen 0 非空保証（`W_0 = 0, n_cost = 8`）**: テスト 4 種子 `959301..959304` すべてで `:off` および `:live` の双方が `spores_paid >= 1`（各 `4/4`）。
3. **物理ヘッドルーム維持確認（`n_cost = 8` ハンデ下・厳密整数不等式）**: 4 種子合計で `W_REF_TRACK (n_cost = 8, :off)` 対 `CIRCUIT_NOCTL (n_cost = 4)` が $S_{\text{ref}} > 0 \land T_{\text{ref}} > 0$ のもと **`10 * S_noctl < 7 * S_ref ∧ 10 * T_noctl < 7 * T_ref`**。
4. **単世代生涯可塑性記述診断＋シャッフル反証診断（チューニング不使用・事前凍結予測つき）**: テスト 4 種子上で `W_0 = 0, n_cost = 8` の 1 世代走行を `LIVE_PLAST` / `SHUF_MOD_PLAST`（`LIVE_PLAST` の実 `mod_sign` 列をペア順シャッフルして再生する同分布対照） / `PERT_ONLY` / `ZERO_C8` で比較し、胞子数・`track`・資格トレース非ゼロペア率・`mod_sign != 0` 率・最終 $W_{\text{soma}}(999)$ の対角／バイアス／撤退重み・行別反転可能入力数・最終更新歩を記述記録する（`LIVE_PLAST` と `SHUF_MOD_PLAST` でバイアス重みの符号と大きさが一致する場合は単世代変調効果なしと記録；結果を見て定数を調整することは厳禁）。
5. 項目 1〜3 のいずれか 1 つでも失敗した場合は **`STOP_REDESIGN`** とし、本仕様へ進まず D-round へ差し戻す。

---

## §4 5 腕構成・独立再評価 12 条件・関門・計算量・負対照 `NC-P1..NC-P22`

### 4.1 5 腕構成（16 系統 × 5 腕 ＝ 80 系統ラン、`G = 48, T_GEN = 1000, N_POP = 24`）
1. **`PLAST_LIVE_MUT`**（主腕：Antithetic 3 因子可塑性 `:live`, `n_cost = 8`, 自己視野, `p_mut = 0.50`）
2. **`PLAST_OFF_MUT`**（視野遮断進化：可塑性 `:live`, `n_cost = 8`, 視野 `(0,0,0,0)`, `p_mut = 0.50`）
3. **`PLAST_YOKED_MUT`**（偽視野進化：可塑性 `:live`, `n_cost = 8`, `YOKED-2D`, `p_mut = 0.50`）
4. **`EVO_ONLY_LIVE_MUT`**（**同費用純連続進化対照**：可塑性 `:off`, `n_cost = 8`, 自己視野, `p_mut = 0.50`）
5. **`PLAST_LIVE_NOMUT`**（**無進化・生涯可塑性単独腕**：$W_{\text{gen}} = 0$ 固定 ＋ 可塑性 `:live`, `n_cost = 8`, 自己視野）

- **`GS-3`（Gen 0 同一性 4 層検証）**: ①全 5 腕の Gen 0 発芽身体・$W_{\text{gen}}^{(0)} = 0$・`n_cost = 8` 完全一致、②探索を実行する 4 腕間の探索乱数列 `(o*, σ)` 完全一致、③`PLAST_LIVE_MUT` と `PLAST_LIVE_NOMUT` の `g = 0` 親物理軌跡（胞子キャリア・放出歩・最終ダイジェスト）完全一致、④`EVO_ONLY_LIVE_MUT` の `g = 0` 親物理軌跡が `ZERO_C8`（`W = 0, n_cost = 8, :off`）と完全一致。
- ドナーは凍結済み `SC.make_donor`（`REF_TRACK` 5 辺）を **`YOKED-2D` 視野供給専用** として使用（`YOKED_MOD` には一切流用しない）。

### 4.2 独立再評価 12 条件（`g_reeval = 48`, `bank_47`, `NOMUT`, 最大 `N_REEVAL = 24` 個体、192 ラン）
- `snap(seed, "PLAST_LIVE_MUT")` へ適用（8 条件）：
  1. **`REEVAL_LIVE`**（進化 $W_{\text{gen}}$ ＋ 可塑性 `:live`, 自己視野＋3 層 `E2c` プローブ＋`mod_seq` 記録, `n_cost = 8`）
  2. **`REEVAL_OFF`**（進化 $W_{\text{gen}}$ ＋ 可塑性 `:live`, 視野遮断, `n_cost = 8`）
  3. **`REEVAL_YOKED_2D`**（進化 $W_{\text{gen}}$ ＋ 可塑性 `:live`, `YOKED-2D` 視野, `n_cost = 8`）
  4. **`REEVAL_PLAST_OFF`**（進化 $W_{\text{gen}}$ のみ・可塑性 `:off`, 自己視野, `n_cost = 8`）
  5. **`REEVAL_PERT_ONLY`**（進化 $W_{\text{gen}}$ ＋ **同一探索摂動 $\xi$ あり・重み更新のみ完全停止 `:pert_only`**, 自己視野, `n_cost = 8`）
  6. **`REEVAL_YOKED_MOD`**（進化 $W_{\text{gen}}$ ＋ 可塑性 `:yoked_mod`［`REEVAL_LIVE` 完走後の同分布 `mod_seq` を別個体＋非零循環シフト `1..54` で再生］, 自己視野, `n_cost = 8`）
  7. **`REEVAL_ZERO_C8`**（同一身体上に $W = 0$, 可塑性 `:off`, `n_cost = 8`）
  8. **`REEVAL_NOCTL_C4`**（同一身体上に `CIRCUIT_NOCTL`, 可塑性 `:off`, `n_cost = 4`）
- 他進化腕スナップショットへ適用（4 条件）：
  9. **`EVOLVED_OFF`**（`snap(seed, "PLAST_OFF_MUT")`, 可塑性 `:live`, `OFF`, `n_cost = 8`）
  10. **`EVOLVED_YOKED`**（`snap(seed, "PLAST_YOKED_MUT")`, 可塑性 `:live`, `YOKED-2D`, `n_cost = 8`）
  11. **`EVOLVED_EVO_ONLY`**（`snap(seed, "EVO_ONLY_LIVE_MUT")`, 可塑性 `:off`, `LIVE`, `n_cost = 8`）
  12. **`EVOLVED_PLAST_NOMUT`**（`snap(seed, "PLAST_LIVE_NOMUT")`, 可塑性 `:live`, `LIVE`, `n_cost = 8`）

- **`REEVAL_YOKED_MOD` 実行順序と厳密監査（割当列 vs 適用列の別集計・相関分布・未定義時規則凍結）**:
  - 各 `seed` の再評価で `REEVAL_YOKED_MOD` は `REEVAL_LIVE` 完走により確定した `live_mod_seq` を入力とする（逆順決定性監査でも、`REEVAL_LIVE` の逆順スロット完走結果が本走行 `live_mod_seq` と 100% 一致することを検証したうえで `REEVAL_YOKED_MOD` を逆順スロットで実行し本走行結果と照合する）。
  - **度数監査の 2 層別集計**:
    1. **全 55 枠割当列（`assigned_mod_seq`、死亡後 `0` 含む全 `expected_len × 55` 枠）**: `REEVAL_LIVE` の全枠度数 `(-1, 0, +1)` と **厳密 100% 一致** を機械検証する。
    2. **受け手生存中の実適用列（`applied_mod_seq`、受け手が生存してペア末 `s % 18 == 17` に到達した枠のみ）**: `REEVAL_LIVE` の実適用度数と並べて別集計・報告する（受け手死亡やドナー死亡 `0` との重なりによる差分を透明開示する）。
  - **再生符号列と自己 `M_1 - M_2` の相関監査（分布併記＋未定義規則凍結）**:
    - 個体ごとに、受け手が生存到達したペア上で再生符号列と自己 `M_1 - M_2` の Pearson 相関 $r$ を計算する。有効ペア数 `< 2` またはいずれかの系列が定数（全 `0` 列など分散 `0`）の個体は **`r = undefined`** として分母から除外し、未定義個体数 `n_undef_corr` を別計上する。
    - 定義可能個体群に対し、系統ごとの **`mean|r|, median|r|, max|r|, n_defined, n_undefined`** の分布を必須報告する。定義可能個体を含む系統が `>= 12/16` かつ全体 `mean|r| < 0.50` を `GS-5` 相当の独立性確認基準とし、定義可能系統 `< 12/16` の場合は **`YOKED_MOD_CORR_UNDEF`** 警告フラグ（早期絶滅・全不感帯の原因内訳つき）を必須出力する。

### 4.3 9 主関門・`E2c` 二重通過・分解診断・総合ゲート 7 区分
- **対比較 3 要件（IUT、全対比較共通）**: 物理絶滅=`0`, 例外=`INVALID`。16 系統対差で ①`count(d_k > 0) >= 12`、②`median(d) > 0`、③厳密片側 Wilcoxon `p < 0.05` の 3 要件同時成立。
- **`E0`**: 整合・保存則 `< 1e-9`・2400-bit 決済・台帳 2 層・契約ハッシュ・22 NC 全通過・全 18 凍結ファイル照合・代表 1 系統逆順決定性完全一致。
- **`E1`（拡充・空通過封鎖）**: `PLAST_LIVE_MUT`, `EVO_ONLY_LIVE_MUT`, `PLAST_LIVE_NOMUT` の **3 腕すべて** で Gen 0 空バンク `< 4/16`。
- **空間視野 3 因果関門**:
  - `E2a`: `REEVAL_LIVE > REEVAL_OFF`
  - `E2b`: `REEVAL_LIVE > REEVAL_YOKED_2D`
  - **`E2c`（実行動＆`c_det(W_soma)` 二重通過）**: `S95-2` の厳密 `Rational{BigInt}` 算式・絶滅 `:extinct` 分離規則（`n_nonextinct_shortfall >= 5` のみ `INVALID`）・`n_contrib_ind >= 12`・合算＆個体平均 `flip >= 1//4 ∧ delta_dir >= 1//5` を、**同一固定 $\xi(s)$ 下の実行動出力差 AND 摂動なし `c_det(W_soma(s))` 差の双方**で同時成立した系統が `>= 12/16` で `E2c` 成立とする。加えて `c_det(W_gen)` 応答を必須併記し継承 vs 生涯学習を分離する（生涯更新単独への帰属は別途 `REEVAL_PERT_ONLY` 比較で行う）。
- **進化腕間 2 関門**: `E3a (REEVAL_LIVE > EVOLVED_OFF)`, `E3b (REEVAL_LIVE > EVOLVED_YOKED)`。
- **受動成長・純制御突破 2 関門**: `E4a (REEVAL_LIVE > REEVAL_NOCTL_C4)`, `E4c (REEVAL_LIVE > REEVAL_ZERO_C8)`。
- **可塑性固有因果 2 主関門**: `E5a (REEVAL_LIVE > EVOLVED_EVO_ONLY)`、`E5b (REEVAL_LIVE > REEVAL_YOKED_MOD)`。
- **必須分解診断（主ゲート外・機構解釈と事前凍結副予測対象）**:
  - `D_UPDATE_ONLY`: `REEVAL_LIVE vs REEVAL_PERT_ONLY`（純粋な 3 因子重み更新の単独効果）
  - `D_PERT_ONLY`: `REEVAL_PERT_ONLY vs REEVAL_PLAST_OFF`（純粋な探索摂動 $\xi$ の単独効果）
  - `D_PLAST_TOTAL`: `REEVAL_LIVE vs REEVAL_PLAST_OFF`（同一 $W_{\text{gen}}$ 上の探索＋更新トータル）
  - `D_EVO_UNDER_PLAST`: `REEVAL_LIVE vs EVOLVED_PLAST_NOMUT`（可塑性下での生殖系列進化差 ※身体も異なるため純交互作用とは区別して報告）
  - `D_COST`: `REEVAL_ZERO_C8 vs REEVAL_NOCTL_C4`（同身体上の純費用差 `8 vs 4`）
- **必須機構診断（P1/P2 指摘対応）**:
  - 行別反転可能入力数（32 入力中、負/正摂動で出力が変わる入力数）・最終更新ペア番号・早期凍結率（`|z| > 64` 張り付き率）
  - 胞子放出後の経過歩数区分別・歩頭セル数区分別の `M_1 - M_2` 分布と `mod_sign` 分布
  - `kc_induced_death` 総数・`FadedOnUpkeepShortfall` 回数・`SkippedOnBudget` 回数
- **総合ゲート 7 区分（厳密優先順）**:
  1. `INVALID`（`E0` 失敗または `n_nonextinct_shortfall >= 5`）
  2. `HOLD_GEN0_COLLAPSE`（`E1` 失敗）
  3. `PHASE2_PLAST_PASS`（`E2a..E2c ∧ E3a..E3b ∧ E4a ∧ E4c ∧ E5a ∧ E5b` 全 9 関門成立 → Phase 3 候補）
  4. `STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN]`（`E2a..E2c ∧ E5a ∧ E5b` 成立だが `E4a` または `E4c` 未達）
  5. `STAGE_PARTIAL_HOLD [PLAST_CAUSAL_UNPROVEN]`（`E2a..E2c` 成立だが `E5a` または `E5b` 未達）
  6. `STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`（`E2a..E2c ∧ E4a ∧ E4c ∧ E5a ∧ E5b` 成立だが `E3a` または `E3b` 未達）
  7. `HOLD_NO_SPATIAL_GAIN`（`E2a..E2c` のいずれか 1 つでも欠落）

### 4.4 計算量・ドナー実世界数・保守所要時間概算（内訳統一明記）
- **本走行（12 スレッド）**: 論理 `97,552` 件（進化 `92,160`＋ドナー `784`＋再評価 `4,608`；ドナーのリスタート込み実走約 `3,440` 世界を見込んだ実走合計約 **`100,208` 世界**）× `0.016〜0.018 s/世界` ＝ **約 `1,600〜1,800 s`（26.7〜30.0 分）**。
- **代表 1 系統（`953001`）単スレッド逆順決定性監査（本走行完了後に再比較実行）**: 論理 `6,097` 件（進化 `5,760`＋ドナー `49`［実走約 `215` 世界］＋再評価 `288` ＝ 実走約 **`6,263` 世界**）＝ **約 `660〜780 s`（11.0〜13.0 分）**（決定性実測範囲はこの 1 系統限定と結果報告へ明記）。
- **本番合計保守見積もり**: 本走行 12T（約 `26.7〜30.0 分`）＋代表 1 系統単スレッド逆順監査 1T（約 `11.0〜13.0 分`）＝ **約 `37〜43 分`**（前段別枠：`dev_check` ≈ `40 s`、`22 NC` ≈ `40 s`、`smoke (G=4)` ≈ `1〜2 分`）。

### 4.5 負対照 `NC-P1..NC-P22` 完全対応計画（22 件、合成種子 `959995`）
- `NC-P1..NC-P18`: `S95-2` の `NC-S1..NC-S18` を 5 腕・12 再評価条件・`n_cost = 8`・新種契約 `species_aue_2d_p2b_plast.toml`・8 ハッシュタグ・全 18 凍結ファイル照合へ完全移植（`NC-P1` に可塑性 `:live`/`:yoked_mod`/`:pert_only`/`:off`/fade の `deepcopy` vs `in-place` 一致を含む）。
- **`NC-P19`（ダーウィン継承厳守・ラマルク汚染拒否＋胞子切出しスパイク隔離）**: ①`W_soma != W_gen` を誤って胞子へコピーする注入を拒否、②胞子切出し後 `B_post_spore - B_pre` を `dm` に混入する注入を拒否。
- **`NC-P20`（Antithetic 3 因子更新・不感帯・`pert_only`・`YOKED_MOD` 2 層度数＆相関未定義検証）**: ①`M_DEADBAND` 前後（`±1024` 不感 vs `±1025` 発火）・行動不変歩（`Δc = 0`）での非加算・`W_soma` 両端 `±1024` clamp、②`:pert_only` での `W_soma == W_gen` 不変かつ探索摂動一致、③`REEVAL_YOKED_MOD` への自己 `M_1 - M_2` リーク注入拒否・`p_shift ∈ 1..54` 非零保証・割当列全 55 枠度数 `(-1, 0, +1)` 厳密一致・適用列別集計・全 `0` 列での `r = undefined` 処理。
- **`NC-P21`（ペア開始入力固定 Antithetic ゼロドリフト［トレンド注入含む］・符号対称除算・`s >= 990`・`E2c` 3 層無汚染検証）**: ①`W = 0` 上で、各固定 `σ ∈ {+1, -1}` に対し **`d1 - d2 == 9σ`** となる直接検証（反証条件：±9 以外なら P2 導出不成立）、および **前半 $x_j = 1$・後半 $x_j = 0$ の極端な入力時間トレンドを注入**した状態で固定 `mod_sign = +1` / `-1` を与え、先攻符号 `σ = +1` と `-1` の更新和が厳密 `0` になること（反証条件：非ゼロなら不成立；併せて旧歩別積算方式のドリフト発生を検出）、②ゼロ方向除算 `div` の正負完全対称性、③端数歩 `s = 990..999` での `c == c_det ∧ Δc == 0` かつ非更新、④`E2c` 3 層プローブが物理状態・`W_soma`・資格トレースを 1 ビットも改変せず視野重み 0 で `diff == 0` となること。
- **`NC-P22`（`upkeep_paid_full` 2400-bit 厳密境界・`kc_induced_death` 分離・`head_c2.rs` 4 区分全検証）**: ①合成低 `B` 状態（`B_pre_kc < KC_LIFE * n_cost`）での `FadedOnUpkeepShortfall`（ゼロ方向整数除算 `7/8` fade＋ペア末更新スキップ）発動、②`B_pre_kc >= KC_LIFE * n_cost` かつ縁セル枯死（`kc_induced_death > 0`）で誤 fade が発動しないこと、③`!has_budget` 注入での `SkippedOnBudget`（fade なし・更新なし）、④`!alive_post` 時の `FrozenOnDeath`（更新・fade とも凍結）。

---

## §5 ユーザー承認票（`S95-2b-1`〜`S95-2b-5`、3 者合意確定版 r2.1）

1. **`S95-2b-1`（物理・Port・Core 1 バイト不変継承と新種 `species_aue_2d_p2b_plast.toml`）**: `core/{matter,jsmath}.jl`・`experiments/s95_0_spatial_2d/{s95_0_core.jl, port_mapping_contract.toml, species_aue_2d.toml}`・`experiments/s95_2_spatial_cont/{s95_2_core.jl, species_aue_2d_p2b.toml}` を 1 バイトも変更せず起動時 64 桁 SHA-256 照合で継承し、`experiments/s95_2b_lifetime_plasticity/species_aue_2d_p2b_plast.toml` を新設・起動時全文ハッシュ照合する。
2. **`S95-2b-2`（ペア開始入力固定 Antithetic 3 因子生涯局所可塑性則・ダーウィン継承・`head_c2.rs` 4 区分契約・新規固定数値）**: 外付け報酬ゼロ・ラマルク継承禁止・純代謝収支 `dm = B_mid - B_pre`（胞子切出し前、`plast_mode != :off && s < 990` のみ累積）・固定課金 `N_COST_PLAST = 8`・ペア開始歩頭入力固定 $x_j(s_0)$ Antithetic 対ブロック（`K_HALF = 9`, `K_PAIR = 18`, `N_PAIRS = 55`, `s >= 990` 非摂動非更新）・`A_PERT = 64`・`M_QSCALE = 65536`・`M_DEADBAND = 1024`・`ETA_STEP = 18`（EMA 廃止）・2400-bit `upkeep_paid_full` と `kc_induced_death` 分離・`head_c2.rs` 4 区分更新契約（`7/8` ゼロ方向整数 fade toward `W_gen`）・`G = 48, N_POP = 24, N_REEVAL = 24` を新規固定数値として `decisions-log.md` へ戻し方つき記録する。
3. **`S95-2b-3`（バイアスフリー dev 関門・5 腕・12 再評価・9 主関門・分解診断・撤退基準）**: テスト種子 `959301..959304` 1 回限り dev 確認（`GS-INPLACE`・`:off`/`:live` 各 `4/4` 非空・厳密整数ヘッドルーム・シャッフル反証つき単世代記述診断；通過射程は当該 4 種子限定）通過後、5 腕・12 再評価条件（同分布 `REEVAL_LIVE` 由来 `REEVAL_YOKED_MOD`［割当列・適用列別集計＆相関分布・未定義規則凍結］・`REEVAL_PERT_ONLY` 含む）・`E1` 3 腕拡充・`E2c` 実行動＆`c_det(W_soma)` 二重通過・9 主関門（`E2a..E2c, E3a..E3b, E4a, E4c, E5a, E5b`）＋分解診断を実施する。9 主関門未達時は Phase 3 へ進まず、原因分解診断のうえ次手（案 3 環境再設計等）を判断する。
4. **`S95-2b-4`（仕様・予測凍結・全 22 NC・`smoke`・代表 1 系統逆順決定性再比較・独立 I-R）**: dev 通過後、仕様書と予測 TOML の 3 者 S-R を経て `experiments/freeze-s95-2b.txt`（厳密 2 行 SHA-256、既存 16 本＋dev＋本試験＝全 18 凍結ファイル照合）を凍結し、合成種子 `959995` の全 22 NC（`NC-P1..NC-P22`、トレンド注入ゼロドリフト含む）・`smoke`（`G = 4`）・排他ロック `out/s95_2b.run.lock`・`codex-lab` 独立 I-R を経て本番 1 回限り実行し、本走行（12T、約 26.7〜30.0 分）完了後に同一入力で代表 1 系統（`953001`）を単スレッド逆順実行（1T、約 11.0〜13.0 分；合計保守見積もり約 37〜43 分）して本走行結果（48 世代バンク・49 ドナー・12 再評価・`live_mod_seq`・実訪問順ログ）と 0 不一致照合する（決定性実測範囲はこの 1 系統限定と明記）。
5. **`S95-2b-5`（新規消費種子と絶対非変更境界）**: dev `959301..959304`・評価 `953001..953016`・合成 `959995`（衝突 0 確認済み・1 回限り消費）、余白 `953017..953024`・予備 `959305..959308`・`959994` 未使用温存。絶対非変更境界（全 16 既存凍結ファイル 38 件含む）・`phenomenal_claim = :not_certified` 固定。
