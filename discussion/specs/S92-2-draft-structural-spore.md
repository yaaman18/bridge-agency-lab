# S92-2 仕様（r2・3 者 S-R 合意・凍結版）: 段階 2 — 構造胞子（連結生セル片＋重複なし有償配線集合）の物理到達と配線機能確認

- **位置づけ**: `discussion/notes/D-S92-2-STRUCTURAL-SPORE.md`（r1・3 者 D-round 2 往復合意、ユーザー承認済）に基づく **段階 2（遺伝・変異なしの構造胞子物理到達＆配線機能確認）**。S-R Round 2（`.claude-turns/20261130-205621-low.json` / `.codex-turns/20261130-205621-low.jsonl`）両者 `ACCEPT`・凍結済み。
- **改訂履歴**:
  - **r1**（2026-11-30、`neon-lab` 初版起草）
  - **r2**（2026-11-30、S-R Round 1 `claude-lab`［`.claude-turns/20261130-205116-medium.json` `REVISE`］・`codex-lab`［`.codex-turns/20261130-205116-medium.jsonl` `REVISE`］の全 BLOCK・MINOR・OPT を統合）：
    1. （claude BLOCK-1, codex P2）無採餌 3 セルの上限 `<= 6` セルを「数学的証明」から「同歩 `BIND` 再結合・死細胞 `A` 還元を含む作業仮説・有限時間検証対象」へ格下げし、`GS-3` で `T_child = 2000` 歩全歩検証へ延長。
    2. （claude BLOCK-2, codex P8）`SHUF_22` を 144 候補（2/3 が `R` 宛てデッド辺）から、**`C→C` 4 辺（初期活動辺数 `nk = 4`・初期 `KC` を `STD_22` と厳密一致）＋残り「`dst ∈ {C, M}` かつ非 `C→C` の有効 44 辺」から重複なし 18 辺無作為抽出（計 22 辺）** へ強化し、`C→M`・`R→M`・`M→*` 本数をログ併記（`R` 宛てデッド辺 0 本）。
    3. （codex P1, claude #9/#10, codex P7）5 区分ゲートの優先順を仕様・TOML で完全統一（① 誤受理確認→`STOP_REDESIGN`、② それ以外の E0 未達・NC ログ欠損含む判定不能→`INVALID`、③ `EMPTY_0` 子再繁殖 `>= 1`→`HOLD_NO_WIRE_EFFECT`、④ E0 通過＋`parent_emitted(EMPTY_0) >= 12`＋`child_reproduced(EMPTY_0) == 0`＋`STD_22` 基準達成＋`STD_22 > SHUF_22`→`PROCEED_STAGE3`、⑤ その他→`HOLD`＋`hold_reason` 明記）。発芽 0 件時は子到達率・到達歩数を `NA` 記録。E1 は `core_gate` 下の健全性確認、配線トポロジー機能の主証拠は E3 と明記。
    4. （codex P4, claude #7）`q_i` を `Float64` 商ではなく **`BigFloat-2400` 差 `(BigFloat(B[i]) - BigFloat(THETA_EXIST)) / BigFloat(P_EDGE)` から算出し、実減算後の `B_post >= THETA_EXIST` を `Float64`/`BigFloat` 双方で検算（不足なら `q_i -= 1`）** する手順へ厳密化。
    5. （codex P5, claude #8）`port.outflow` は保存式外の累積計数器と明記しつつ、成功時は `w_cand.port.outflow === (w_pre.port.outflow + copy_cost)` とビット照合、不成立時は `reservoir`・`outflow` 双方不変を検証。先送り件数に加え、最大連続先送り歩数・最終歩まで先送り未放出件数も報告。
    6. （codex P6）決済関門 `verify_spore_settlement!` が親 `Circuit` の実辺集合から `expected_cost = BigInt(length(parent_wires)) * BigFloat(P_EDGE)` を独立再計算し、`NC-S1`（0 請求）・`NC-S5`（活動辺のみ請求）の過少請求を確実に拒否。
    7. （codex P3）`GS-2` に既知の 7 セル正例決済（実決済 `>= 1` 件成功）を追加し空合格を防止。
    8. （codex P9）`GS-4` で既死状態（`dead == true`）と生存フラグ付き空身体（`dead == false && all(==(0), w.C)`）を分離テスト。`GS-6` で `run_prechecks` の全 I/O 例外保護および `script_sha256` 欠損・重複・余剰・不一致での `INVALID` 記録を検証。
    9. （codex P10, claude #9）親初期化呼び出しを `make_s91b_initial_state(seed, AUEATabLMemAdapter(:C0_B8))` へ訂正、全腕（`STD_22` 含む）で `build_circuit_from_wires`＋`init(b)`（育成 `q/sg` リセット）＋`TabL()` を揃える旨を明記。`_live_s92_2` で `step!(w, (), Ctl(may_divide = _ -> allow_div))` を渡し、`GS-4` で `DIV` 出生 `>= 1` かつ `NODIV` 出生 `== 0` の分裂禁止正例確認を追加。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、`experiments/aue_seam/`、`experiments/onestep/`、`experiments/s90_l2l_trm/`、`experiments/s91_aue_memory/`、`experiments/s91b_online_memory/`、`experiments/s92_0_rest_headroom/`、`experiments/s92_1_divide_headroom/`、未使用主列種子（`1600–1617`, `2860–2899`）、使用済み種子（S92-0 `920001..920024`/`929001..929004`、S92-1 `921001..921024`/`921101..921148`/`929101..929104`）は 1 バイトも変更・再利用しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いの分離

- **本実験が問うこと**:
  1. パラメーター（数値つまみ）を排し、**「親由来の連結生セル片（ミトコンドリア的代謝担体）」＋「重複なし単位有向辺集合（非パラメーター遺伝構造、休眠辺含む全辺有償複製）」** として胞子（子ユニットの種）を定義したとき、固定標準配線（22 辺）・無変異の条件下で発芽した子（G1）が、期限内に **自力で成長・分裂して自身の有償胞子決済（G2 胞子生成）を完了できるか**（E2）。
  2. 同一の切り出し試行条件を与えた **空配線対照（`EMPTY_0`：0 辺、健全性確認 E1）** および **同辺数・同初期活動辺数 `C→C` 4 辺・`R` 宛てデッド辺ゼロの無作為置換対照（`SHUF_22`：22 辺、配線トポロジー機能証拠 E3）** と比較し、配線構造が「採餌→成長・分裂→再繁殖」の物理閉ループに機能的に寄与しているか。
- **本実験が問わないこと**: 変異・自然選択による進化（段階 3）、内受容符号化・yoked replay（段階 1 再統合）、`ORACLE_BODY` 等のスカラー閾値最適化、抽象 3 ポート（EVO-5 延期）。

---

## §1 隔離ディレクトリ・無変更参照・種子分割

- **隔離ディレクトリ**: `experiments/s92_2_structural_spore/`
- **無変更参照（SHA-256 照合）**:
  - `core/LabCore.jl`、`core/one_life.jl`、`core/circuit.jl`、`core/matter.jl`
  - `experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl`
  - `experiments/s91_aue_memory/bed_mem.jl`
  - `experiments/s90_l2l_trm/mem_core.jl`
- **種子分割（リポジトリ全既出種子・未使用主列・S92-0/S92-1 消費種子と `INTERSECTION = 0` 確認済み）**:
  - **本番評価用（24 種子、`env_stat` 基準、`T_parent = 2000`, `T_child = 2000` 歩）**: 本実験で消費済みとし段階 3 以降で再利用禁止。
    - `same_env`（12 種子、`922001..922012`）：親・子ともに同一環境列 `g(s) = env_drive(:env_stat, s)`（`s = 0..1999`）で駆動。
    - `indep_env`（12 種子、`922013..922024`）：親は `env_drive(:env_stat, s)`、子は seed ごとの独立位相オフセット `g_child(s) = env_drive(:env_stat, s + phase_shift(seed))`（`phase_shift(seed) = ((seed - 922012) * 173) % 2000 + 1`、`1..2000` 非ゼロ確定位相）で駆動。
    - 子の内部乱数（`noise` および `TabL` 抽選 `rand_u64_stream`）は両環境ブロックとも親と独立の決定的派生シード `child_seed = seed + 500_000` を使う。
  - **テストフィクスチャ専用（4 種子）**: `929201..929204`（`smoke`・負対照のみ。評価種子は `run` 以外で環境駆動しない）。

---

## §2 世界の不変法則と構造胞子（2 層定義）

### §2.1 世界の不変法則（固定・系が改変不可）
- `core/matter.jl` の全物理定数（`W=24, H=24, THETA_EXIST=0.2, THETA_DIV=0.8, CAP=1.0, METAB=0.004, TURNOVER=0.02, BIND=0.25, EROSION=0.002`）および **`spontaneous = false`** 強制。
- `core/one_life.jl` の `U=0.02, MCOST=0.004, KC=0.002`（1 歩最大収穫上限 `5 * 0.02 = 0.10 mu`）および `LabCore.step_s91b!`＋`TabL(FGT)`（記憶なし、`C0_B8` 同型）。
- 1 歩実行関数 `_live_s92_2` は `core/one_life.jl:48-78` の `_live` をソースコピーし、(1) `step!` を `LabCore.step_s91b!`（`draw` フック付き）へ、(2) `step!(w, ())` を `step!(w, (), Ctl(may_divide = _ -> allow_div))`（主評価・`DIV` では `allow_div = true`、副診断 `PARENT_MULTI_NODIV` および `GS-4` 分裂抑止検証でのみ `allow_div = false`）へ置換したものを用いる（`core/` 無変更）。
- **固定ノード集合（12 ノード）**: `newborn(false; extra=Int[])` と同一のノード列（`1..8: r1..r8 ('R', theta=0)`, `9..10: c1,c2 ('C', theta=1)`, `11..12: m1,m2 ('M', theta=2, patch=1,2)`、`perm = collect(1:length(FEATURES))` 固定）。
- **`q0` 付与則（固定法則）**: 存在辺 `(src, dst)` について、`kind[src] == 'C' && kind[dst] == 'C'` ならば `q0 = 4`、それ以外は `q0 = 0`（辺重みは常に `1`）。`q0`・`theta`・`perm` は遺伝対象外。
- **世界側凍結定数（胞子物理則）**:
  - 切り出し連結生セル数: **`K_CELLS = 3`**
  - 同一連結成分内の最小残部セル数: **`K_REM_MIN = K_CELLS + 1 = 4`**（すなわち切り出し前の対象連結成分サイズ `>= 2 * K_CELLS + 1 = 7`）。
    - **作業仮説と有限時間検証（r2 修正）**: 初期 `B <= CAP = 1.0, A = 0` の 3 セル無採餌子は、歩 1 で同歩 `BIND` 再結合（`matter.jl:104-106`）を含めても分裂直後は約 `0.49048` へ半減し、以後 `METAB`・`EROSION` による散逸（および死細胞 `A` 還元・拡散）のもとで 7 セル以上へ到達しないと見込まれる。これは解析証明ではなく作業仮説とし、`GS-3` で `B = 1.0` の 3 セル無採餌子を **`T_child = 2000` 歩** 全歩走らせてセル数 `<= 6`・再繁殖 0 を実測検証する（7 セル以上になれば `K_REM_MIN` 封鎖は無効）。
  - 1 辺あたりコピー費単価: **`P_EDGE = 1.0 / 128.0 = 0.0078125` mu/辺**（二進厳密 `2^-7`；標準 22 辺で `22/128 = 0.171875 mu`、1 歩最大収穫 `0.10 mu` の 1.72 倍、既存 `KC = 0.002` の約 3.9 倍）。

### §2.2 構造胞子（`StructuralSpore`）の 2 層実体
1. **層 1（代謝担体）：連結生セル片 `k = 3` セル**
   - 親の身体 `w.C != 0` の 4 近傍トーラス連結成分（`w.nb4`）のうちサイズ `>= 7` の成分を対象とし、サイズ `k = 3` の部分集合 `S` で以下 3 条件をすべて満たす候補を列挙する：
     1. `S` の全セルが `w.C[i] == 1 && w.B[i] >= THETA_EXIST`
     2. `S` 自身が 4 近傍で連結
     3. 同一連結成分の残部 `Comp \ S` がサイズ `>= 4` かつ **4 近傍で連結**（橋セル切断による親の分断を禁止）
   - 有効候補の中から、**ソート済みサイト添字 3 タプル `(i1, i2, i3)` の辞書順最小**（副診断 `STD_22_ALT_PATCH` のみ **辞書順最大**）を決定的に 1 つ選ぶ。候補なしなら不成立。
   - 選ばれた `S` について、アンカー `i1`（最小添字セルの `(x0, y0)`）からのトーラス最短相対座標 `(dx, dy)`（`dx, dy ∈ {-12..11}`、一意表現）と、各セルの浮動小数点値 `B_i = w.B[i]` を **算術せず値ごとコピー** して `cell_rel`, `cell_B` に格納し、親側を `w.C[i] = 0, w.B[i] = 0.0` にする。
2. **層 2（非パラメーター遺伝構造）：重複なし単位有向辺集合 `WireSet`**
   - `wires::Vector{Tuple{Int,Int}}`: 親の `Circuit` に実在する `(src, dst)`（`1 <= src, dst <= 12`）の重複なし昇順ソート列。多重辺はコンストラクタおよび検証関門で即エラー拒否。
   - **全辺有償複製**: 活動辺・休眠辺（`q[k] < 1 && sg[k] < 1`）を問わず、親の実辺数 `n_edges = length(parent_wires)` に対し **`copy_cost = Float64(n_edges) * P_EDGE`**（`BigFloat-2400` で厳密 `BigInt(n_edges) * BigFloat(2)^-7`）を課金。
   - **無料新品回路の完全廃止**: `build_circuit_from_wires(wires)` は `wires` に含まれる辺 **のみ** から `Circuit` を生成する。`wires` が空なら `edges = []`, `q0 = []` となり、標準辺を 1 本も補完しない。

---

## §3 原子的決済・2400-bit 厳密保存則・単一発芽

### §3.1 歩末の原子的決済（`try_emit_structural_spore!`）と独立再計算関門
- **実行時点**: 生存歩 `exp_step` の歩末（`OneLife` 1 歩＋`TabL` 更新完了後）。死亡歩（`life.dead || _empty_body(life)`）および死後の要求は禁止（負対照で即拒否）。
- **引落し規則（`BigFloat-2400` 厳密 `q_i` 算出・二進厳密 `2^-7` 刻み）**:
  - 残部生セル `body_rem = [i for i in eachindex(w.C) if w.C[i] != 0 && !(i in S)]` を **`w.B[i]` 降順、同値は添字 `i` 昇順** に並べる。
  - 各残部セル `i` について、`setprecision(BigFloat, 2400)` 上で `diff_bf = BigFloat(w.B[i]) - BigFloat(THETA_EXIST)` を計算し、`q_i = diff_bf <= 0 ? 0 : Int(floor(BigInt, diff_bf / BigFloat(P_EDGE)))` とする。さらに検算として `q_i > 0` かつ（`w.B[i] - Float64(q_i) * P_EDGE < THETA_EXIST` または `BigFloat(w.B[i] - Float64(q_i) * P_EDGE) < BigFloat(THETA_EXIST)`）なら `q_i -= 1` とする（`B = Float64(0.95)` で `q = 95` を確実に得る）。
  - 親の実際の辺集合 `parent_wires = canonical_wires(life.b)` から独立に `n_edges = length(parent_wires)` と `expected_cost_bf = BigInt(n_edges) * BigFloat(P_EDGE)` を算出する。
  - `sum(q_i) < n_edges` なら原子的不成立（親状態 1 ビットも変更せず `Δ = 0`）。
  - 満たす場合、コピー `w_cand` 上で `S` を除去し、上記順序で合計 `n_edges` 単位（`charged_cost = Float64(n_edges) * P_EDGE`）を残部セルから `P_EDGE` 整数倍ずつ引き落とし、`port_give!(w_cand.port, charged_cost)` を実行する。
- **独立再計算＋2400-bit 厳密検算関門（`verify_spore_settlement!`）**:
  - `setprecision(BigFloat, 2400)` で以下すべてを検証する：
    1. 請求額の独立照合（`NC-S1`/`NC-S5` 封鎖）：`BigFloat(charged_cost) == expected_cost_bf`（親の実辺集合から独立再計算した期待額と完全一致；負対照注入で請求額・減額・入金を丸ごと 0 や活動辺分へ改変した場合も必ず拒否）。
    2. 全残部セル `i ∈ body_rem` で `w_cand.B[i] >= THETA_EXIST` かつ `BigFloat(w_cand.B[i]) >= BigFloat(THETA_EXIST)`。
    3. 残部実減額 `exact_debit = sum(BigFloat(w_pre.B[i]) - BigFloat(w_cand.B[i]) for i in body_rem)` が **`exact_debit == expected_cost_bf`**（0 ビット厳密等号）。
    4. 物質口実増額 `exact_port_inc = BigFloat(w_cand.port.reservoir) - BigFloat(w_pre.port.reservoir)` が **`exact_port_inc == expected_cost_bf`**（0 ビット厳密等号；過払い・消失・創造を 1 ビットも許さない）。
    5. 累積計数器 `port.outflow`（保存式外の計数器）が既定 `Float64` 加算とビット一致：`w_cand.port.outflow === (w_pre.port.outflow + Float64(expected_cost_bf))`。
    6. 総量 2400-bit 厳密保存：
       $$\sum_i \text{BigFloat}(w_{\text{cand}}.A[i]) + \sum_i \text{BigFloat}(w_{\text{cand}}.B[i]) + \text{BigFloat}(w_{\text{cand}}.port.reservoir) + \sum_{m=1}^{k} \text{BigFloat}(\text{spore.cell\_B}[m]) == \sum_i \text{BigFloat}(w_{\text{pre}}.A[i]) + \sum_i \text{BigFloat}(w_{\text{pre}}.B[i]) + \text{BigFloat}(w_{\text{pre}}.port.reservoir)$$
    7. 親の残存セル数 `nconstituents(w_cand) >= K_REM_MIN`（かつ対象連結成分残部が連結）。
  - 本番経路において項目 (4) のみ `port.reservoir` の `2^n` 指数境界跨ぎ 1 ULP 丸めで失敗した場合は「境界先送り（`port_boundary_deferred`）」として原子的不成立（`w_pre` の `B`・`reservoir`・`outflow` すべて不変 `===`、次歩へ回す）を記録する。その他の違反（特に負対照注入）は即拒否エラーを返す。
  - 全検証通過時のみ一括コミットし、`SporeRecord`（`spore_id`, `parent_id`, `emitted_step`, `n_edges`, `copy_cost`, `cell_rel`, `cell_B`, `wires`, `wires_sha256`）を発行する。

### §3.2 単一発芽保証（`SporeRegistry`＋`germinate_structural_spore!`）
- 胞子 ID `(parent_id, spore_id)` は `SporeRegistry` に登録され、発芽は **(1) 親が登録済み有効胞子を持ち、(2) 担体セル数 `length(cell_B) == K_CELLS` かつ全 `B >= THETA_EXIST` かつ連結、(3) `wires` が重複なし正規形かつ `wires_sha256` 一致、(4) 未発芽であること** をすべて検証した上で、**消費マークと子生成を原子的・1 回限りで確定**する（二重発芽拒否、失敗時は非消費）。
- 子ワールドは `LabCore.make_world(; reservoir = 300.0, spontaneous = false)`（外部供給資本 `300.0` を監査明記）で初期化し、アンカー `(12, 12)` 基準で `cell_rel` へ `w_child.B[dst] = cell_B[m]`, `w_child.C[dst] = 0x01` を直接設定する。
  - **2400-bit 発芽保存関門**: `sum(BigFloat.(w_child.B)) == sum(BigFloat.(spore.cell_B))` かつ `BigFloat(w_child.port.reservoir) == BigFloat(300.0)` かつ `sum(BigFloat.(w_child.A)) == 0` かつ `w_child.spontaneous === false`。
- 子回路は `b_child = build_circuit_from_wires(spore.wires)` で構築し、`length(b_child.edges) == length(spore.wires)` および辺集合一致を assert（空配線からの標準辺復活を禁止）。
- 子は `TabL()`（記憶なし）・`pool = [0.0, 0.0]`・`noise = Mulberry(child_seed)` で `T_child = 2000` 歩を走り、**同一の `try_emit_structural_spore!` 規則**で自力の胞子決済（G2 胞子生成、`max_spores_per_life = 1`）に到達できるかを観測する。

---

## §4 比較腕・副診断・集計・反証条件

### §4.1 主評価 3 腕（各 24 種子：`same_env` 12 + `indep_env` 12）
全腕共通で、親は `make_s91b_initial_state(seed, AUEATabLMemAdapter(:C0_B8))`（`BO_CUR` 800 歩育成済み状態；`seed`＋コードハッシュ鍵でキャッシュし各腕へ独立 `deepcopy`）を起点とする。**`STD_22` を含む全腕共通**で、実験開始直前（`exp_step == 0` 前）に親の回路を `build_circuit_from_wires(arm_wires)` へ組み替え、`CState` を `LabCore.init(b)`（800 歩育成で学習した `q/sg` は全腕共通でリセット）、`TabL()` を新品に揃えた上で、共通切り出し試行規則（`max_spores_per_life = 1`）で `T_parent = 2000` 歩走る。最初に決済された親胞子（G1 胞子）を発芽させて子（G1）を `T_child = 2000` 歩走らせる。

1. **`STD_22`**（主腕）：標準 22 辺（`C→C` 4 辺＋`c1→m1, c2→m2` 2 辺＋`r1..r8→m1,m2` 16 辺；`copy_cost = 22/128 = 0.171875 mu`）。
2. **`EMPTY_0`**（空配線対照・健全性確認）：空集合 0 辺（`copy_cost = 0.0 mu`）。
3. **`SHUF_22`**（同辺数・同初期活動辺数・有効構造無作為置換対照）：
   - **`C→C` 4 辺（初期 `q0 = 4`、初期活動辺数 `nk = 4` および初期 `KC` を `STD_22` と厳密一致）を保持**した上で、
   - 残りの **「`dst ∈ {9, 10, 11, 12}`（`C` または `M`）かつ非 `C→C` の有効 44 候補辺」**（`R` 宛てデッド辺 0 本）から、`LabCore.Mulberry(seed + 700_000)` による Fisher-Yates 部分シャッフルで重複なし 18 辺を非復元抽出（計 22 辺、`copy_cost = 22/128 = 0.171875 mu`；`STD_22` と非一致かつ `C→C` 本数 `== 4`・`R` 宛て本数 `== 0` を assert）。
   - ログには各 seed の `SHUF_22` の `C→M` 本数・`R→M` 本数・`R→C` 本数・`M→C`/`M→M` 本数を併記し、E3 差の解釈可能性を担保する。

### §4.2 副診断 2 種（主ゲートには混ぜず併記報告；副診断の実行エラー・非有限値は E0 失敗に含める）
1. **`STD_22_ALT_PATCH`**（配置依存診断、`claude-lab` 反証条件）：`STD_22` と完全同一の 22 辺で、連結 `k=3` 片選出のみ **辞書順最大** に切り替えた 24 種子走行。`STD_22` との到達率・到達歩数差を報告し、配置が隠れ遺伝子化していないかを診断する。
2. **`PARENT_MULTI`（`DIV` vs `NODIV`）**（分裂 vs 累積繁殖の物理トレードオフ観測、`codex-lab` 提案）：`STD_22` の親（`same_env` 12 種子、`T_parent = 2000` 歩）で `max_spores_per_life = typemax(Int)` とし、`_live_s92_2` の `allow_div = true`（`DIV`）vs `allow_div = false`（`NODIV`）の親累積胞子決済回数を比較記録する。

### §4.3 関門（`smoke`：`GS-1..GS-6`）および負対照（`NC-S1..NC-S8`、すべてテスト種子 `929201..929204` のみ）
- **`GS-1`（連結片選出＆橋セル非切断＆値ごと移植）**: 既知の橋セル含む格子およびテスト種子で、橋セルを含む分断片が拒否され、有効片の `cell_B` が親値と 0 ビット一致することを検証。
- **`GS-2`（既知 7 セル正例＋2400-bit 厳密保存則＋`q_i` `0.95` 境界＋`port` 境界先送り）**:
  - 既知の 7 セル連結格子（全セル `B = 0.6`）＋標準 22 辺で実決済が **`>= 1` 回成功**（空合格防止）し、全 2400-bit 等号および `outflow` ビット一致を通過することを検証。
  - `B = Float64(0.95)` に対し `q_i == 95`（`96` ではない）を単体 assert。
  - `port.reservoir = prevfloat(256.0)` 境界跨ぎを作って原子的不成立（`B`・`reservoir`・`outflow` 全不変 `===`）となることを確認。
- **`GS-3`（空配線無補完＆多重辺拒否＆`T=2000` 無採餌上界確認＆`SHUF_22` 構造検証）**:
  - `build_circuit_from_wires(Tuple{Int,Int}[])` が 0 辺でエラーなく動き採餌収穫 0・再繁殖 0 であること、多重辺 `[(9,9),(9,9)]` が拒否されること。
  - 最大 `B = 1.0, A = 0` の 3 セル無採餌子を **`T_child = 2000` 歩** 全歩走らせ、全歩でセル数 `<= 6`・再繁殖 0 を検証。
  - `SHUF_22` が `C→C == 4`・`R` 宛て `== 0`・総辺数 `== 22`・`STD_22` 非一致を満たすことを検証。
- **`GS-4`（単一発芽・既死/空身体の分離テスト・分裂禁止正例・親放出確認）**:
  - 同一胞子の 2 回目発芽拒否、発芽直後（`exp_step = 0` 歩前）の再放出不成立。
  - **(a) 既死状態（`dead == true`）** は即返却（`_detect` 0 回・`_live` 0 回・切り出し 0 回）と **(b) 生存フラグ付き空身体（`dead == false && all(==(0), w.C)`）** は `_detect` のみ実行（`_live` 0 回・切り出し 0 回）を別々にテスト。
  - 分裂禁止正例：テスト種子 `929201` で `DIV`（`allow_div=true`）が `born_during_exp >= 1` であるのに対し `NODIV`（`allow_div=false`）が `born_during_exp == 0` となることを assert。
  - smoke テスト種子 `929201..929204` の `STD_22` で親が `>= 1` 回胞子を放出することを確認（親放出 0 なら本番前に見直し）。
- **`GS-5`（決定性・直列 vs `-t 12..16` ビット一致）**: テスト種子 4 本×全 3 主腕で、直列（1 スレッド）とマルチスレッド（`-t` 実行）の親/子決済記録・最終ダイジェストが 1 ビットも違わず一致することを検証。
- **`GS-6`（`PRECHECK` I/O 例外保護＆厳密 `script_sha256` 検査）**: `run_prechecks` 内で NC ログ読込を含む全ファイル I/O を `try` 保護し、NC ログ欠損・読込 I/O エラー・`script_sha256` 欠損・重複・余剰行・値不一致のすべてで例外終了せず `E0: MISS`・`stage2_gate: INVALID` が記録されることを単体テストで検証。
- **負対照 `NC-S1..NC-S8`（全 8 件が関門で想定どおり拒否されること）**:
  - `NC-S1`（無料複製）: 22 辺の複製時に請求・減額・入金を丸ごと `0.0` にする注入 → 親実辺からの独立期待額再計算関門で拒否。
  - `NC-S2`（死後切り出し）: 死亡歩／死後に切り出し要求を注入 → 死後禁止関門で拒否。
  - `NC-S3`（二重発芽）: 既に発芽済みの `(parent_id, spore_id)` を再発芽要求 → `SporeRegistry` で拒否。
  - `NC-S4`（2400-bit 物質創造／過払い消失）: (a) 残部減額より `port` 増額が `+1e-6` 多い（創造）および (b) `-1e-6` 少ない（消失／過払い）の双方を注入 → 2400-bit 厳密等号関門で双方拒否。
  - `NC-S5`（休眠辺コピー費漏れ）: 活動辺 `nk`（4 辺）分だけを請求・減額・入金し休眠 18 辺を無料化する注入 → 親実辺からの独立期待額再計算関門で拒否。
  - `NC-S6`（担体抜き発芽）: セル 0 個（`cell_B = []`）で発芽を注入 → 担体関門で拒否。
  - `NC-S7`（`spontaneous` 自然出生偽装）: 子ワールドに `spontaneous = true`＋`A` 注入して空セルから自然出生させる注入 → 発芽不変条件関門で拒否。
  - `NC-S8`（空配線からの標準辺復活）: `wires = []` の胞子から `newborn(false)` の 22 辺を補完する注入 → 回路辺一致関門で拒否。

### §4.4 事前予測（`predictions.toml` 凍結対象）と 5 区分進行ゲート
- **結果分類（必須分離、`D-EVO-BASE-OA-SYNTHESIS.md` 準拠）**:
  - 各腕・環境ブロック（`same_env` 12 / `indep_env` 12 / 合計 24）ごとに、`parent_emitted`、`parent_unemitted`、`germinated`、`child_reproduced`（G2 胞子決済完了件数＋到達率［`germinated == 0` なら `NA`］＋到達歩数の中央値/平均/最小/最大［`child_reproduced == 0` なら `NA`］）、`child_dead_unreproduced`（死亡・未到達）、`child_alive_unreproduced`（期限 `T_child = 2000` 時生存・未到達）、`child_first_step_emit`（歩 1 再放出件数）、`port_boundary_deferred`（総件数＋最大連続先送り歩数＋最終歩まで先送り未放出件数）、外部供給 `reservoir = 300.0` 計上額をすべて報告する。
- **事前予測（E0〜E3）**:
  - **E0（全関門・負対照・決定性）**: `GS-1..GS-6` 全 PASS、`NC-S1..NC-S8` 全 8 件の拒否を確認済み、本番 24 種子×3 主腕（72 ペア）＋副診断（`STD_22_ALT_PATCH` 24 ペア＋`PARENT_MULTI` 24 ラン）がすべて valid・非有限値 0・直列逆順再実行で全 72 主ペアの決済記録およびダイジェスト完全一致。
  - **E1（空配線不成立・健全性確認）**: `EMPTY_0` 腕（24 種子合計）において、`parent_emitted(EMPTY_0) >= 12` で子を実際に観測した上で **`child_reproduced(EMPTY_0) == 0`**（`core_gate` 下で無収穫になる健全性確認）。
  - **E2（標準 22 辺の物理再繁殖到達）**: `STD_22` 腕（24 種子合計）において、子の自力再繁殖到達件数 **`child_reproduced(STD_22) >= 12`**（到達率 `>= 50%`）、かつ `same_env >= 6/12` および `indep_env >= 6/12`。
  - **E3（配線トポロジー優位：主たる機能証拠）**: 24 種子合計において **`child_reproduced(STD_22) > child_reproduced(SHUF_22)`**（同辺数 22 辺・同コピー費・同 `C→C` 4 辺・`R` 宛てデッド辺 0 本でも無作為置換配線より標準配線が上回る）。
- **段階 2 進行ゲート（5 区分・厳密優先順・仕様/TOML 完全一致）**:
  1. **`STOP_REDESIGN`**: `NC-S1..NC-S8` のいずれか 1 件以上が誤受理（`ACCEPTED_UNEXPECTEDLY`）されたことが確認された場合（関門無効）。
  2. **`INVALID`**: 誤受理は確認されていないが、E0 のいずれかの必須条件が未達または判定不能の場合（NC ログ欠損・読込 I/O エラー・`script_sha256` 不一致/重複/欠損・NC 8 件未揃い・`GS-1..GS-6` 失敗・非有限値・決定性不一致・副診断致命エラー）。
  3. **`HOLD_NO_WIRE_EFFECT`**: E0 全通過（全 8 件の NC 拒否を確認済み）のもとで、`child_reproduced(EMPTY_0) >= 1` の場合（配線の機能的必要性不成立）。
  4. **`PROCEED_STAGE3`**: E0 全通過、`parent_emitted(EMPTY_0) >= 12`、`child_reproduced(EMPTY_0) == 0`、`child_reproduced(STD_22) >= 12`（`same_env >= 6/12` かつ `indep_env >= 6/12`）、かつ `child_reproduced(STD_22) > child_reproduced(SHUF_22)` をすべて満たす場合。
  5. **`HOLD`**: 上記以外（E0 全通過・`EMPTY_0 == 0` だが、`PROCEED_STAGE3` の要件未達）。必ず `hold_reason`（例：`parent_emitted_std_lt_12` / `parent_emitted_empty_lt_12` / `std_repro_below_threshold` / `std_not_gt_shuf`）を併記する。
