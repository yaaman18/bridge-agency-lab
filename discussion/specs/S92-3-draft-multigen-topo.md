# S92-3 仕様（r2・3 者 S-R 合意・凍結版）: 段階 3 — 非パラメーター配線トポロジーの多世代継承＋点変異 vs 同コスト無継承対照

- **位置づけ**: `discussion/notes/D-S92-3-MULTIGEN-TOPO.md`（r2・3 者 D-round 2 往復合意、ユーザー承認 `S92-3-1`〜`S92-3-5` 取得済み）に基づく **段階 3（`S92-3`：多世代選別）** の実行仕様。S-R Round 2（`.claude-turns/20261201-191541-low.json` `ACCEPT` / `.codex-turns/20261201-191541-low.jsonl` 条件付き `ACCEPT`［TOML へ 21 NC ID 各ちょうど 1 回・重複 `INVALID` 明記を反映済み］）をもって凍結済み。本実験の `STAGE3_PASS` をもって `D-BRANCH-STRATEGY.md` **地点 2（`v1-evolution-base`）** 分岐マイルストーンへ到達する。
- **改訂履歴**:
  - **r1**（2026-12-01、`neon-lab` 初版起草）
  - **r2**（2026-12-01、S-R Round 1 `claude-lab`［`.claude-turns/20261201-190605-medium.json` `REVISE`］・`codex-lab`［`.codex-turns/20261201-190604-medium.jsonl` `REVISE`］の全 BLOCK・MINOR を完全統合）：
    1. （claude B1, codex P2）継代乱数鍵を **`g == 0` のみ `mut_tag`、`g >= 1` は `arm_name`** に統一し、`GS-3` で `g == 0` 同変異ペア選出一致と `g == 1` 腕別鍵を検証。
    2. （claude B3, codex P7）`spore_id` を決定的タプル `(emitted_gen, parent_slot, emit_seq)` の昇順辞書順に固定し、`SporeRegistry` の所有範囲を `(seed, arm)` ごと独立インスタンスへ限定。
    3. （claude B2, codex P4, claude P8）変異計数を `decision_calls`（不成立 `0`・成立 `1`）と `rng_calls`（NOMUT `0`、MUT `NONE`/境界不適用 `1`、有効 `ADD`/`DEL` `2`）へ分離し、`verify_spore_settlement_s92_3!` で凍結鍵から `(expected_op, expected_child_wires, expected_rng_calls)` を独立再現照合。決済失敗時の `emit_seq` 非消費ロールバックを明記。
    4. （claude B4）`cum_spores` は **`billed_edges >= 1`（実払 `> 0`）の有償決済のみ** とし、万一 `billed_edges == 0` の決済が生じた場合は `zero_cost_spores` として別計上・報告する（かつ `NC-E1c` で `n > 0` の 0 請求拒否を検証）。
    5. （codex P3, claude P8）創始担体 `FOUNDER_PATCH` 生成ラン（`929301`, `spontaneous = false`, 凍結 `TabL` 鍵, `founder_patch_sha256` 厳密直列化）と Gen 0 専用発芽契約（slot 単位の一回性＋G1 以降と共通の内部検証ヘルパー）を明確化。
    6. （codex P5）2400-bit 総和に加え、決済時の選出 3 サイトと `cell_B` の 0 ビット対応照合および発芽時の `cell_B` と子サイト `w_child.B[dst]` の 0 ビット対応照合を追加（2 セル値スワップを `NC-E6b` で拒否確認）。
    7. （codex P6, claude P9）`GS-4` に `NO_INHERIT_*` の非自明 `n ∈ {1, 11, 22, 47}` 固定鍵期待辺集合照合を追加、`NC-E3b` に `parent_n_edges` 流用注入を追加。
    8. （codex P8, claude P9）負対照を **21 小事例 ID**（`NC-E1a..NC-E6d`）へ細分化し、各小事例に正常対照＋狙った関門プレフィックス拒否＋失敗後非消費を要求、全 21 ID 揃い照合を必須化。
    9. （codex P9/P10, claude P8）`predictions.toml` へ `bigprec`, 位相式定数, `derive_u32` 全タグ, 継代鍵規則, `smoke_g_gens = 3`, 21 NC ID 配列, `hold_reasons`, Gen 0 一致対象を全量転記。`GS-6` の括弧書き削除、絶滅率分母（ブロック `/12`・合計 `/24`）と親子 Jaccard 対象（G1..G7 のみ、空集合同士 `1.0`＋件数別記）を明記。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、過去凍結物（`experiments/freeze-s90..s92-2.txt` 計 13 件）、過去実験ディレクトリ（`aue_seam`, `onestep`, `s90_l2l_trm`, `s91_aue_memory`, `s91b_online_memory`, `s92_0_rest_headroom`, `s92_1_divide_headroom`, `s92_2_structural_spore`）、未使用主列種子（`1600–1617`, `2860–2899`）、既消費種子（S92-0/1/2）は 1 バイトも変更・再利用しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いの分離（非誇張規律）

- **本実験が問うこと**:
  1. **主仮説（自然選択による継承効果）**: S92-2 で物理到達と配線機能を確認した非パラメーター構造胞子（連結生セル片 `K_CELLS = 3`＋重複なし単位有向辺集合・全辺 `P_EDGE = 2^-7 mu/辺` 有償複製）のもとで、**外付け適応度関数ゼロ・物理生死と有償胞子決済のみ** の多世代バッチ継代（`G = 8` 世代・`T_GEN = 1000` 歩・`N_POP = 12` 個体）を回したとき、**変異あり継承腕（`INHERIT_MUT`）** が **同一変異規則・同一辺数遷移下の無継承対照（`NO_INHERIT_MUT`）** を、共通固定ホライゾンの累積有償胞子決済数（`billed_edges >= 1`、主指標）で上回るか（E2）。
  2. **副仮説（純粋選択 vs 構造点変異の分解）**: 2×2 の 4 腕設計（継承有無 × 変異有無）により、**既存多様性の純粋継承選択（`INHERIT_NOMUT` vs `NO_INHERIT_NOMUT`、E3）** と、**点変異（ADD/DEL）の上乗せ効果 vs 変異負荷（`INHERIT_MUT` vs `INHERIT_NOMUT`）** および配線トポロジー構造の世代推移を分離観測する。
- **本実験が問わないこと（射程限定、`P172`/`P173` 準拠）**:
  - 8 世代の有限適応を OEE（open-ended evolution）と主張しない（`P172`）。
  - 一定リザーブ継代系の成長量を `P173` の漸近 $\Lambda_{\text{quenched}}/\Lambda_{\text{annealed}}$ へ直接同定しない（有限時点の系統分布・絶滅率・対数成長［幾何平均側］・累積総数［算術合算側］の分離報告規律のみ採用）。
  - 144 辺空間の `R` 宛てジャンク辺淘汰、`STD_22_INIT`（完成祖先開始）、内受容結線、TRM、抽象 3 ポート（EVO-5）は本実験に含めない。

---

## §1 隔離ディレクトリ・無変更参照・種子分割・決定的乱数導出

- **隔離ディレクトリ**: `experiments/s92_3_multigen_topo/`
- **無変更参照（7 ファイルの SHA-256 厳密照合、S92-2 と同一ベースライン）**:
  - `core/LabCore.jl` (`2a687291b52d9d158bdb971e4feb333377fb4a918937bfe67b9d5d0748ade21c`)
  - `core/one_life.jl` (`c61c5a2152e47c9bb8555e4ed91e815255ebbf2560bf456d6faa1f9943fb6044`)
  - `core/circuit.jl` (`295a6e17b4d99f90a67961187911ca36270d199b5806a9acbe4be4d8a20d1473`)
  - `core/matter.jl` (`00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca`)
  - `experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl` (`a35f87830c4ca41330e9276cfc3bd9bc5b2fc4fea1339225b89efb16eda576f5`)
  - `experiments/s91_aue_memory/bed_mem.jl` (`ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a`)
  - `experiments/s90_l2l_trm/mem_core.jl` (`e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08`)
- **種子分割（リポジトリ全 `.jl`/`.toml`/`.md`/`.txt` で衝突 0 確認済み；本実験で消費し以後再利用禁止）**:
  - **本番評価用（24 系統、`run` のみで駆動、`check_seed` でテスト外使用を強制拒否）**:
    - `same_env`（12 系統）：`923001..923012`（全世代 `shift = 0`）
    - `indep_env`（12 系統）：`923013..923024`（系統×世代 `(seed, g)` ごとに確定位相 `shift(seed, g) = ((seed - 923012) * 173 + g * 271) % 999 + 1`、`1..999` の非ゼロ位相）
    - 事前固定の本番決定性代表 4 系統（計 16 系統ラン = 4 系統 × 4 腕）：`923001, 923002`（`same_env` 先頭 2 系統）および `923013, 923014`（`indep_env` 先頭 2 系統）。
  - **テストフィクスチャ・創始担体生成専用（4 種子）**: `929301..929304`（`929301..929302` は `same_env`、`929303..929304` は `indep_env` として同一位相式で駆動；`929301` は創始担体生成にも使用）。
- **決定的 32-bit 乱数シード導出（`core/jsmath.jl:108-111` `Mulberry(UInt32)` 準拠）**:
  - `derive_u32(tag::String, parts...)`: `"$(tag):" * join(string.(parts), ":")` の `SHA.sha256` 先頭 4 バイトをリトルエンディアン `UInt32` として読み出し、`Int64` 変換して `LabCore.Mulberry` へ渡す（スレッド実行順・他系統に一切非依存）。
  - **全 7 用途別タグ（`predictions.toml` へ完全転記）**:
    1. 創始担体生成 `TabL` 抽選列：`derive_u32("S92-3:founder_tabl", 929301)`
    2. Gen 0 配線生成（全 4 腕共通）：`derive_u32("S92-3:gen0_wires", seed, slot)`（`slot ∈ 1..N_POP`）
    3. 個体内部ノイズ（同一 `(seed, gen, slot)` で全 4 腕共通）：`derive_u32("S92-3:life_noise", seed, gen, slot)`
    4. 個体 `TabL` 抽選列（同一 `(seed, gen, slot)` で全 4 腕共通）：`AM.rand_u64_stream(Int(derive_u32("S92-3:tabl_draw", seed, gen, slot)), T_GEN)`
    5. 点変異抽選（同一 `(seed, gen, slot, emit_seq)` で全 4 腕共通、`emit_seq` は事前検証通過・成立の 1 起点通し番号）：`derive_u32("S92-3:mut", seed, gen, slot, emit_seq)`
    6. 世代継代一様非復元抽出（`g == 0` のみ `mut_tag`、`g >= 1` は `arm_name` に統一）：
       - `g == 0`：`derive_u32("S92-3:transfer", seed, mut_tag, 0)`（`mut_tag ∈ {"MUT", "NOMUT"}`；同変異ペアの G0→G1 選出 ID・割当順を完全一致させ、G1 発芽から純粋分岐させる）
       - `g >= 1`：`derive_u32("S92-3:transfer", seed, arm_name, g)`（腕別独立鍵）
    7. **`NO_INHERIT_*` 発芽再配線乱数（親・兄弟・バンク非参照）**：`derive_u32("S92-3:noinherit_wires", seed, arm_name, gen, slot)`（`gen >= 1`）。

---

## §2 世界の不変法則・構造胞子・創始担体

### §2.1 世界の不変法則（固定・遺伝対象外）
- `core/matter.jl` の全物理定数（`W=24, H=24, THETA_EXIST=0.2, THETA_DIV=0.8, CAP=1.0, METAB=0.004, TURNOVER=0.02, BIND=0.25, EROSION=0.002`）および **`spontaneous = false`** 強制。
- `core/one_life.jl` の `U=0.02, MCOST=0.004, KC=0.002`、`LabCore.step_s91b!`＋`TabL(FGT)`（記憶なし、`C0_B8` 同型）。1 歩実行関数 `_live_s92_3` は S92-2 と同一の `_live` ソースコピー（`allow_div = true` 固定、`core/` 無変更）。
- `core/body_org.jl:15` の `bo_season(t)`（厳密周期 1000 歩：`[3,2]` 300 歩 → `[0,5]` 300 歩 → `[5,0]` 400 歩）。`T_GEN = 1000` 歩により、任意の位相 `shift ∈ 0..999` で各世代の環境入力列が 3 季節すべてを 1 周期含むことを保証する（途中物理死した個体の全季節経験は意味しない）。
- **固定ノード集合（12 ノード）** と **`q0` 付与則**: S92-2 と完全同一（`1..8: r1..r8 ('R')`, `9..10: c1,c2 ('C')`, `11..12: m1,m2 ('M')`、`C→C` のみ `q0 = 4`、他 `q0 = 0`、辺重み 1、`theta`・`perm` 固定）。
- **配線宇宙 `U_48`（世界の物理法則）**: 12 ノード上の **`dst ∈ {9, 10, 11, 12}`（`C` または `M`）の有向辺 48 本** を昇順ソートした定数集合（受容器 `R` への入力辺は存在しない物理法則として固定）。重複辺・範囲外ノード・`dst ∈ {1..8}` は `canon_wires` および回路・決済関門で即拒否。
- **胞子・継代の世界側凍結定数**:
  - `K_CELLS = 3`, `K_REM_MIN = 4`（連結成分サイズ `>= 7`）, `P_EDGE = 1.0 / 128.0 = 2.0^-7` mu/辺, `CHILD_RESERVOIR = 300.0`, `BIGPREC = 2400`
  - `G_GENS = 8`（`g = 0..7`）, `T_GEN = 1000`, `N_POP = 12`, `INIT_EDGES = 22`, `P_MUT = 0.40`（`P_DEL = 0.20`, `P_ADD = 0.20`, `P_NONE = 0.60`）。

### §2.2 構造胞子（2 層実体）と創始担体 `FOUNDER_PATCH`
- **層 1（代謝担体）**: S92-2 と同一の連結生セル片選出（`w.C[i] == 1 && w.B[i] >= THETA_EXIST`、4 近傍連結、残部 `>= 4` かつ連結［橋セル切断禁止］、ソート済み 3 サイト添字タプルの **辞書順最小** を決定的選出、相対座標 `(dx, dy)` と `B[i]` を算術せず値ごとコピー）。
- **層 2（非パラメーター遺伝構造）**: `U_48` の重複なし昇順部分集合 `WireList`。`build_circuit_from_wires(wires)` は `wires` の辺のみから `Circuit` を構築し、空集合でも標準辺を 1 本も補完しない。
- **創始代謝担体 `FOUNDER_PATCH`（Gen 0 共通物理実体）**:
  - 評価外テスト種子 `929301` で `make_s91b_initial_state(929301, AUEATabLMemAdapter(:C0_B8))` を作り、`w.spontaneous === false` を確認した上で、`build_circuit_from_wires(STD22)`・`init(b)`・`TabL()`・`TabL` 抽選列 `AM.rand_u64_stream(Int(derive_u32("S92-3:founder_tabl", 929301)), T_GEN)` を用い、`env_drive(:env_stat, s)`（`s = 0..999`）で最大 `T_GEN = 1000` 歩走らせ、本仕様 §3.1 の決済規則（NOMUT）で最初に決済された実胞子 1 個の `(cell_rel, cell_B)` を不変の `FOUNDER_PATCH` として取得する（決済できなければ起動時エラー）。
  - **正規直列化ハッシュ `founder_patch_sha256`**: `SHA-256` 対象を `join(["$(dx),$(dy),$(bytes2hex(reinterpret(UInt8, [htol(b)])))" for ((dx, dy), b) in zip(cell_rel, cell_B)], ";")` の UTF-8 バイト列として定義し、出力ログおよび `GS-4` で記録・照合する。
  - Gen 0 の発芽契約は §3.2 の `germinate_founder_s92_3!` による（`BO_CUR` 800 歩育成は評価系に含めない）。

---

## §3 バイアス完全封鎖の事前検証・点変異・2400-bit 厳密決済・単一発芽

### §3.1 全 4 腕統一の事前支払能力＆`port` 境界検証と 1 回限り点変異
生存歩末（`OneLife` 1 歩＋`TabL` 更新完了後；死亡歩 `life.dead || _empty_body(life)` および死後要求は即拒否）の胞子切り出し試行 `try_emit_structural_spore_s92_3!` は、以下の厳密順序で実行する：

1. **事前資格検証（変異抽選の前、同一事前状態 `w_pre`、全 4 腕共通）**:
   - (a) 連結生セル片 `S`（橋セル非切断・残部連結 `>= K_REM_MIN`・辞書順最小）が存在すること。
   - (b) 親の実際の配線集合 `parent_wires = canonical_wires(life.b)`（`n = length(parent_wires)`、`0 <= n <= 48`）から、**全 4 腕共通の資格確認集合 `C_req = (n < 48 ? (n, n + 1) : (48,))`** を作る。
   - (c) 残部生セル `body_rem`（`w.B[i]` 降順、同値は添字 `i` 昇順）に対し、`BigFloat-2400` 厳密 `q_i`（S92-2 §3.1 と同一の `floor`＋実減算検算 `q_i -= 1`）を算出し、`sum(q_i) >= maximum(C_req)` を確認する。
   - (d) **`C_req` のすべての要素 `m`** について、`w_pre.port.reservoir` での 2400-bit 厳密加算 `BigFloat(w_pre.port.reservoir + Float64(m) * P_EDGE) - BigFloat(w_pre.port.reservoir) == BigInt(m) * BigFloat(P_EDGE)` を事前確認する。
   - (e) 上記 (a)〜(d) のいずれか 1 つでも不成立ならば、**`decision_calls = 0`, `rng_calls = 0`（変異乱数未消費）・`emit_seq` 不変・親状態 1 ビットも不変（`Δ = 0`）** として原子的不成立を返す（(a)〜(c) を満たすが (d) のみ不成立の場合は `port_boundary_deferred` を計上）。
2. **1 回限りの構造点変異（事前検証通過後のみ、引き直し禁止）**:
   - 候補番号 `next_seq = emit_seq + 1` に対し、乱数 `rng = LabCore.Mulberry(derive_u32("S92-3:mut", seed, gen, slot, next_seq))` を用い、純粋関数 `draw_mutation_s92_3(parent_wires, is_mut, seed, gen, slot, next_seq)` で `(op, child_wires, rng_calls)` を **1 回だけ** 決定する（`decision_calls = 1`）：
     - **NOMUT 腕（`is_mut == false`）**: `op = :NONE`, `child_wires = copy(parent_wires)`, `rng_calls = 0`。
     - **MUT 腕（`is_mut == true`）**: `u = rng()` を 1 回引き（`rng_calls = 1`）、
       - `u < 0.20`（`P_DEL`）：`n > 0` なら `idx = 1 + floor(Int, rng() * n)`（`rng_calls = 2`）で 1 辺削除し `op = :DEL`；`n == 0` なら **`op = :NONE`, `child_wires = copy(parent_wires)`, `rng_calls = 1`**（引き直さない）。
       - `0.20 <= u < 0.40`（`P_ADD`）：`n < 48` なら昇順補集合 `rem = setdiff(U_48, parent_wires)` から `idx = 1 + floor(Int, rng() * length(rem))`（`rng_calls = 2`）で 1 辺追加・昇順正規化し `op = :ADD`；`n == 48` なら **`op = :NONE`, `child_wires = copy(parent_wires)`, `rng_calls = 1`**（引き直さない）。
       - `u >= 0.40`：`op = :NONE`, `child_wires = copy(parent_wires)`, `rng_calls = 1`。
3. **2400-bit 厳密決済と独立再計算関門（`verify_spore_settlement_s92_3!`）**:
   - 課金辺数 `billed_edges = max(length(parent_wires), length(child_wires))`、`charged_cost = Float64(billed_edges) * P_EDGE`。
   - コピー `w_cand` 上で `S` を除去し、`body_rem` から `billed_edges` 単位を `P_EDGE` 整数倍ずつ引き落とし、`port_give!(w_cand.port, charged_cost)` を実行する。
   - `setprecision(BigFloat, 2400)` 上で `verify_spore_settlement_s92_3!` が以下 **9 項目すべて** を独立検証する（違反時は即エラー拒否し、親状態および `emit_seq` はコミットしない）：
     1. **事前資格・決定回数・乱数呼出し回数**: 事前状態 `w_pre` で `C_req` 全要素が支払可能かつ `port` 境界通過、`decision_calls == 1`、`rng_calls == expected_rng_calls`。
     2. **凍結鍵からの完全再現＆親子辺集合対称差照合**: `parent_wires`, `child_wires` とも `U_48` 重複なし正規形であり、凍結鍵 `(seed, gen, slot, next_seq)` から独立再計算した `(exp_op, exp_child, exp_rng_calls)` と **`op === exp_op && child_wires == exp_child && rng_calls == exp_rng_calls`** が完全一致すること。併せて対称差不変条件（`NONE` 同一、`ADD` 追加 1 辺のみ、`DEL` 削除 1 辺のみ）を確認。
     3. **担体セル値のサイト対応 0 ビット照合**: 選出 3 サイト `S = [i1, i2, i3]` について、各 `m = 1..3` で **`spore.cell_B[m] === w_pre.B[S[m]]`** かつ `spore.cell_rel[m] == rel_coords(S)[m]`（2 セル値スワップを封鎖）。
     4. **独立期待額照合**: `expected_cost_bf = BigInt(max(length(parent_wires), length(child_wires))) * BigFloat(P_EDGE)` に対し `BigFloat(charged_cost) == expected_cost_bf`。
     5. 全残部セル `i ∈ body_rem` で `w_cand.B[i] >= THETA_EXIST` かつ `BigFloat(w_cand.B[i]) >= BigFloat(THETA_EXIST)`。
     6. 残部実減額 `exact_debit == expected_cost_bf`（2400-bit 厳密 0 ビット等号）。
     7. 物質口実増額 `exact_port_inc == expected_cost_bf`（2400-bit 厳密 0 ビット等号）。
     8. 累積計数器 `w_cand.port.outflow === (w_pre.port.outflow + Float64(expected_cost_bf))`（ビット一致）。
     9. 総量 2400-bit 厳密保存（`A + B + reservoir + sum(cell_B)` 不変）および残部連結セル数 `>= K_REM_MIN`。
   - 全検証通過時のみ一括コミット（親状態更新、`emit_seq = next_seq`）し、決定的 ID **`spore_id = (gen, slot, emit_seq)`** の `SporeRecord` を `(seed, arm)` 専有の `SporeRegistry`（不変 `deepcopy` 保存）へ登録する。
   - **有償決済計上の厳密定義**: `cum_spores`（主指標）へ計上するのは **`billed_edges >= 1`（実払 `> 0`）** の決済のみとする。万一 `billed_edges == 0` の決済が発生した場合は `zero_cost_spores` として別計上・明示報告し `cum_spores` には含めない。

### §3.2 単一発芽・世代一致・`(seed, arm)` 所有範囲・Gen 0 発芽契約
- **`SporeRegistry` 所有範囲**: 各 `(seed, arm)` ランごとに独立インスタンス（`owner_seed::Int`, `owner_arm::String`, `records::Dict{SporeId, SporeRecord}`, `consumed::Set{SporeId}`, `founder_slots_used::Set{Int}`）を生成する。
- **共通内部構築＆2400-bit 発芽検証ヘルパー `_build_and_verify_germinated_life`**:
  - 担体セル数 `length(cell_B) == K_CELLS` かつ全 `B >= THETA_EXIST` かつ連結を検証。
  - `w_child = LabCore.make_world(; reservoir = 300.0, spontaneous = false)` のアンカー `(12, 12)` 基準で `dst = site(12 + dx, 12 + dy)` に `w_child.B[dst] = cell_B[m]`, `w_child.C[dst] = 0x01` を設定。
  - **サイト対応 0 ビット照合＋2400-bit 発芽保存関門**: 各 `m = 1..3` で **`w_child.B[dst] === cell_B[m]`** かつ `w_child.C[dst] === 0x01`、かつ `sum(BigFloat.(w_child.B)) == sum(BigFloat.(cell_B))`、`BigFloat(w_child.port.reservoir) == BigFloat(300.0)`、`sum(BigFloat.(w_child.A)) == 0`、`w_child.spontaneous === false`、`length(b_child.edges) == length(germ_wires)`・辺集合完全一致を検証。
- **Gen 0 専用発芽 `germinate_founder_s92_3!(registry, slot, founder_patch, gen0_wires)`**:
  - `1 <= slot <= N_POP`、`!(slot in registry.founder_slots_used)`、`founder_patch` 正規ハッシュ一致、`gen0_wires` が `U_48` 正規形（通常 `22` 辺、`GS-1` 空配線健全性テストのみ `0` 辺許可フラグ明示）を検証し、内部ヘルパー通過後に `push!(registry.founder_slots_used, slot)` を原子的確定する（同一 slot 二重発芽拒否）。
- **G1〜G7 発芽 `germinate_structural_spore_s92_3!(registry, spore_id, target_gen, target_slot, ...)`**:
  - 以下 5 条件をすべて検証した上で、内部ヘルパー通過後にのみ `push!(registry.consumed, spore_id)` を原子的確定する（失敗時は一切消費しない）：
    1. `(spore.owner_seed == registry.owner_seed && spore.owner_arm == registry.owner_arm)` かつ `haskey(registry.records, spore_id)`（未登録・他系統・他腕 ID を拒否）。
    2. `!(spore_id in registry.consumed)`（二重発芽拒否）。
    3. **世代厳密一致**: `target_gen >= 1` かつ **`spore.emitted_gen == target_gen - 1`**（`emitted_gen <= target_gen - 2` の前世代以前未発芽 ID、および `emitted_gen == target_gen` の同世代 ID を拒否）。
    4. 発芽配線 `germ_wires`：
       - **継承腕（`INHERIT_MUT`, `INHERIT_NOMUT`）**: `germ_wires == spore.wires` かつ `sha256(germ_wires) == spore.wires_sha256`。
       - **無継承腕（`NO_INHERIT_MUT`, `NO_INHERIT_NOMUT`）**: 専用関数 `sample_noinherit_wires(n_edges::Int, seed::Int, arm_name::String, gen::Int, slot::Int)` が **親・兄弟・バンクの配線集合を一切引数に取らず**、`n_edges = spore.child_n_edges` と独立乱数 `derive_u32("S92-3:noinherit_wires", seed, arm_name, gen, slot)` のみから `U_48` を部分 Fisher-Yates で一様非復元抽出する（偶然一致も再抽選しない）。
    5. 内部ヘルパーのサイト対応 0 ビット照合・2400-bit 発芽保存関門・回路辺一致を通過。

---

## §4 2×2 の 4 腕・バッチ継代・環境駆動

### §4.1 2×2 の 4 腕構成
- **`INHERIT_MUT`**（主腕）：継承あり × MUT（`p_mut = 0.40`）
- **`NO_INHERIT_MUT`**（主対照）：無継承 × MUT（`p_mut = 0.40`、担体と `child_n_edges` のみ維持し発芽時に独立一様再配線）
- **`INHERIT_NOMUT`**（副腕）：継承あり × NOMUT（`p_mut = 0`、22 辺固定）
- **`NO_INHERIT_NOMUT`**（副対照）：無継承 × NOMUT（`p_mut = 0`、22 辺固定・発芽時に独立一様再配線）

### §4.2 Gen 0 共有とバッチ継代（`G = 8`, `T_GEN = 1000`, `N_POP = 12`）
- **Gen 0 構築（4 腕完全共有）**: 各系統 `seed` で、`slot = 1..12` ごとに `derive_u32("S92-3:gen0_wires", seed, slot)` を用いて `U_48` から部分 Fisher-Yates で一様 22 辺（`C→C` 非固定）を抽出し、`FOUNDER_PATCH` と組み合わせて `germinate_founder_s92_3!` で発芽させる。4 腕間の **Gen 0 ダイジェスト（`founder_patch_sha256`＋`slot = 1..12` の昇順配線列）完全一致** を必須検証する。
- **各世代 `g = 0..7` の実行**:
  - 発芽した全個体 `slot = 1..N_g` が `T_GEN = 1000` 歩（環境 `env_drive(:env_stat, s + shift(seed, g))`、`s = 0..999`）を走る（物理死後は `_detect` のみ・決済 0；既死と空身体は厳密分離）。
  - 決済された全胞子 ID `spore_id = (g, slot, emit_seq)` を世代 `g` の胞子バンク `bank_g` へ登録し、**`spore_id` 昇順ソート** して固定順序化する。
- **世代継代（`g = 0..6` 終了時）**:
  - `isempty(bank_g)` なら **系統絶滅（吸収状態）** とし、残余世代 `g+1..7` は `N = 0`, `spores = 0`, `alive_steps = 0`, `germinated = 0` として計上する。
  - 非空なら、昇順ソート済み `bank_g` に対し、§1 の継代鍵（`g == 0` は `mut_tag`、`g >= 1` は `arm_name`）による部分 Fisher-Yates で **親別に均さず一様・非復元抽出** を行い、`k_next = min(N_POP, length(bank_g))` 個を抽出順そのまま `g + 1` の `slot = 1..k_next` へ単一発芽させる。
- 最終世代 `g = 7` も `T_GEN = 1000` 歩の決済まで完走させ、`isempty(bank_7)` も最終絶滅に含める。
- **外部資本台帳**: 各系統ランで `ext_capital_total == germinated_total * 300.0`（Gen 0 の 12 個体＋G1..G7 の実発芽総数 × `300.0`）を厳密照合・記録する。

---

## §5 関門（`GS-1..GS-7`）および負対照（21 小事例 `NC-E1a..NC-E6d`）

### §5.1 負対照 21 小事例（テスト種子 `929301..929304` のみ、`neg_controls.jl`）
各小事例は **(i) 同一前提の正常対照 PASS** と **(ii) 注入時に狙った関門の期待エラープレフィックスで拒否（＋登録簿失敗時は非消費確認）** の双方を検証し、`out/neg_controls.out` へ 1 行ずつ `NC_ID: REJECTED_AS_EXPECTED (gate=..., normal_control=PASS)` または `ACCEPTED_UNEXPECTEDLY` を出力する：

1. **`NC-E1a`**: ADD 変異で `n+1` 辺になったのに `n` 辺分だけ請求・減額・入金 → 独立期待額関門で拒否。
2. **`NC-E1b_bal`**: 残高が `n` 辺分のみ（`n+1` 不可）の状態で事前 `C_req` を迂回し抽選・決済を実行 → 事前支払能力関門で拒否。
3. **`NC-E1b_port`**: `port.reservoir` が `n+1` 辺分で境界跨ぎする状態で事前 `C_req` を迂回し抽選・決済を実行 → 事前 `port` 境界関門で拒否。
4. **`NC-E1c`**: `n > 0` の親で請求・減額・入金を丸ごと `0.0`（無料複製）に注入 → 独立期待額関門で拒否。
5. **`NC-E2a`**: 事前不成立時に変異乱数を消費／再抽選する注入 → 抽選回数・原子性関門で拒否。
6. **`NC-E2b`**: `op === :NONE` のまま 1 辺スワップした `child_wires` を注入 → 凍結鍵再現＆対称差関門で拒否。
7. **`NC-E2c`**: `op === :ADD` で凍結鍵が指定した辺とは異なる有効 1 辺を追加した `child_wires` を注入 → 凍結鍵独立再現照合関門で拒否。
8. **`NC-E3a`**: `NO_INHERIT_*` 発芽時に親配線をコピーする注入 → 非参照独立性監査関門で拒否。
9. **`NC-E3b`**: `NO_INHERIT_MUT` 発芽時に `child_n_edges` でなく `parent_n_edges`（`ADD`/`DEL` で不一致）を流用する注入 → 辺数一致関門で拒否。
10. **`NC-E4a`**: 既発芽 ID の再発芽注入 → `SporeRegistry` 二重発芽関門で拒否。
11. **`NC-E4b`**: 未登録 ID の発芽注入 → `SporeRegistry` 存在関門で拒否。
12. **`NC-E4c`**: 決済済み・未発芽だが前世代以前（`emitted_gen = g - 2`）の ID 発芽注入 → 世代一致関門で拒否＋失敗後非消費を確認。
13. **`NC-E4d`**: 決済済み・未発芽の同世代（`emitted_gen = g`）ID 発芽注入 → 世代一致関門で拒否＋失敗後非消費を確認。
14. **`NC-E4e`**: 同世代・未発芽だが別 `(seed, arm)` 登録簿の ID 発芽注入 → 所有範囲関門で拒否＋元登録簿での非消費を確認。
15. **`NC-E5a`**: 多重辺 `[(9,9),(9,9)]` の注入 → 重複辺関門で拒否。
16. **`NC-E5b`**: `dst ∈ R` の違法辺 `(9,1)` の注入 → `U_48` 宇宙関門で拒否。
17. **`NC-E5c`**: 0 辺胞子からの標準 22 辺復活注入 → 回路辺一致関門で拒否。
18. **`NC-E6a`**: 2400-bit 物質創造（`+1e-6`）および過払い消失（`-1e-6`）の双方注入 → 2400-bit 厳密等号関門で双方拒否。
19. **`NC-E6b`**: 担体 2 セルの `B` 値スワップ注入（決済時および発芽時の双方）→ サイト対応 0 ビット照合関門で双方拒否。
20. **`NC-E6c`**: 死亡歩／死後切り出し注入 → 死後禁止関門で拒否。
21. **`NC-E6d`**: 担体抜き 0 セル発芽および `spontaneous = true` 自然出生偽装の双方注入 → 発芽不変条件関門で双方拒否。

### §5.2 関門 `GS-1..GS-7`（`smoke`：テスト種子 `929301..929304` のみ）
- **`GS-1`（連結片・橋セル非切断・サイト対応 0 ビット移植・`EMPTY_0` Gen 0 全滅健全性）**: 橋セル分断片拒否、`cell_B` 0 ビット対応一致、Gen 0 全員 `EMPTY_0` で G0 決済 0・G1 絶滅を確認。
- **`GS-2`（事前 `C_req`＆`port` 境界・凍結鍵再現＆対称差・2400-bit 独立検算・既知 7 セル正例決済 `>= 1`）**: `B = 0.95` の `q_i == 95`、`prevfloat(256.0)` 境界跨ぎ原子性、ADD/DEL/NONE（境界不適用含む）の各 `decision_calls`/`rng_calls` 照合と正例決済 `>= 1` を検証。
- **`GS-3`（継代契約：単一発芽・世代一致・`g=0` 同変異ペア選出一致＆`g=1` 腕別鍵・`N_POP` 上限非復元抽出・空バンク吸収絶滅・外部資本台帳）**: `ext_capital == germinated_total * 300.0`、登録簿の不変 `deepcopy` 保存、空バンク後の残余世代 0 計上を検証。
- **`GS-4`（Gen 0 4 腕ハッシュ一致・`FOUNDER_PATCH` 妥当性・既死 vs 空身体分離・`NO_INHERIT_*` 非参照＆固定鍵期待辺照合）**:
  - 既死（`dead == true`）と生存フラグ付き空身体（`dead == false && all(==(0), w.C)`）の厳密分離テスト。
  - 同一テスト種子で全 4 腕の Gen 0 ダイジェスト（`FOUNDER_PATCH`＋`slot 1..12` 配線）完全一致。
  - 両無継承腕で、非自明な `n ∈ {1, 11, 22, 47}` に対し独立算出した期待辺集合が実発芽回路と完全一致すること、および親/兄弟配線を入れ替えても子配線が 1 ビットも変わらないことを検証。
- **`GS-5`（環境位相非一致検証）**: `same_env`（`shift = 0`）vs `indep_env` の全許容位相および連続世代間で 1000 歩入力列 `[(g1, g2)]` が実際に異なることを assert。
- **`GS-6`（決定性＆速度実測：`smoke` 全量 `-t 1` vs `-t 12` ビット一致）**: テスト 4 系統（`929301..929304`）× 4 腕の短縮 **`G = 3, T_GEN = 1000, N_POP = 12`** を `-t 1` と `-t 12` で走らせ、個体別決済記録・最終ダイジェスト 100% ビット一致を検証し、実測個体歩/秒から本番所要時間目安を出力する。
- **`GS-7`（トップレベル＋`run_prechecks` 全 I/O 例外保護・隔離コピー CLI 実起動テスト・`script_sha256` 厳密 1 行一致・21 NC ID 厳密揃い・種子非重複・ゼロ除算 `NA` / `isfinite`）**:
  - トップレベル読込失敗と `run_prechecks` 内全ファイル I/O 失敗の双方を `try` 保護し、隔離コピー CLI 実起動テストで例外落ちせず `E0: MISS; stage3_gate: INVALID` を出力することを検証。
  - `out/neg_controls.out` の `script_sha256` 厳密 1 行一致および全 21 小事例 ID 揃い（欠損・重複・余剰・不一致は `INVALID`）、正当 SHA 下での 1 件以上 `ACCEPTED_UNEXPECTEDLY` は最優先 `STOP_REDESIGN`。
  - 評価種子・テスト種子・既消費種子・未使用主列種子の交差 0 を検証。

---

## §6 集計指標・事前予測（`E0`〜`E3`）・5 区分ゲート

### §6.1 必須報告指標（全 4 腕・ブロック別［`same_env` / `indep_env` / 合計］・世代推移 `g = 0..7`）
- **系統レベル集計（全 96 系統ラン）**:
  1. 累積有償胞子決済数 `cum_spores`（`billed_edges >= 1`、算術合算側：合計・平均・中央値・IQR・最小–最大）および `zero_cost_spores`（別計上）
  2. 最終世代終了時の系統絶滅率（ブロック別 `/12`、両ブロック合計 `/24`、および初回絶滅世代分布）
  3. 共通固定ホライゾンの系統総生存歩数（`T_GEN` 打切り生存個体数 vs 物理死個体数を厳密分離）
  4. 系統対数成長（幾何平均側）：
     - `L_growth = (1/G) * sum_{g=0}^{G-1} log((1 + spores_g) / (1 + N_g))`（吸収絶滅後の `g` は `log(1/1) = 0` となる性質を明記）
     - `log1p_cum_spores = log(1 + cum_spores)`
     - `L_growth_active = mean_{g: N_g > 0} log((1 + spores_g) / (1 + N_g))`（`N_g > 0` が 0 世代なら `NA`）
  5. 世代別バンクサイズ `|bank_g|`、最大親占有率、**バンク飽和率**（`|bank_g| >= 4 * N_POP` の世代割合）、`port_boundary_deferred` 件数、外部供給資本台帳（`ext_capital == germinated_total * 300.0`）
  6. **構造トポロジー進化メトリクス（世代 `g = 0..7` ごと）**: 平均辺数 `|wires|`、平均コピー費、平均実払 `KC`、`C→C`/`C→M`/`R→M`/`R→C`/`M→C`/`M→M` 辺数構成比、集団内ユニーク配線数、**G1〜G7 実発芽個体のみを対象とする** 親子 Jaccard 指数分布（Gen 0 創始個体は除外；空集合同士 `∅ vs ∅` は `1.0` と定義し該当件数を別記）、辺数別実置換率（偶然一致件数・割合を含む、分母 0 は `NA`）
- **ペア比較（同一 `seed` 内の対比較、同値は勝ちに数えない）**:
  - **主比較**: `INHERIT_MUT` vs `NO_INHERIT_MUT`（`Δ_cum(seed) = cum_spores(INHERIT_MUT) - cum_spores(NO_INHERIT_MUT)`）
  - **副比較 1**: `INHERIT_NOMUT` vs `NO_INHERIT_NOMUT`（既存多様性の純粋継承選択）
  - **副比較 2**: `INHERIT_MUT` vs `INHERIT_NOMUT`（点変異効果 vs 変異負荷、および最終世代平均辺数差）

### §6.2 事前予測（`predictions.toml` 凍結対象）
- **E0（全関門・負対照・決定性）**: `GS-1..GS-7` 全 PASS、21 小事例 `NC-E1a..NC-E6d` 全 21 件の拒否を確認済み、全 96 系統ラン（24 系統 × 4 腕）がすべて valid・finite・外部資本台帳一致・Gen 0 4 腕ハッシュ一致、かつ事前固定の本番代表 16 系統ラン（`923001, 923002, 923013, 923014` × 4 腕）の単スレッド逆順再実行で個体別決済記録・最終ダイジェスト 16/16 完全ビット一致（本番実測範囲 `16/96` を明記）。
- **E1（Gen 0 健全性：即絶滅崩壊なし）**: `INHERIT_MUT` において、Gen 0 で決済 0（即絶滅）となった系統数が `same_env <= 5/12` かつ `indep_env <= 5/12`（両ブロックとも半数未満）。
- **E2（主仮説：変異あり継承の自然選択優位）**: `INHERIT_MUT` vs `NO_INHERIT_MUT` の累積有償胞子決済数ペア差 `Δ_cum(seed)` について、
  - `same_env`: **10/12 対以上** で `Δ_cum > 0`（同値非勝）かつ `median(Δ_cum) > 0`、**かつ**
  - `indep_env`: **10/12 対以上** で `Δ_cum > 0`（同値非勝）かつ `median(Δ_cum) > 0`。
- **E3（副仮説：変異なし純粋継承選択の優位、主ゲート非連動）**: `INHERIT_NOMUT` vs `NO_INHERIT_NOMUT` の累積有償胞子決済数ペア差について、全 24 対中 **18/24 対以上** で `Δ_cum > 0`（同値非勝）かつ全体 `median(Δ_cum) > 0`。

### §6.3 段階 3 進行ゲート（5 区分・厳密優先順・仕様/TOML 完全一致）
1. **`STOP_REDESIGN`**: 正当 `script_sha256` 下で 21 小事例 `NC-E1a..NC-E6d` のいずれか 1 件以上が誤受理（`ACCEPTED_UNEXPECTEDLY`）されたことが確認された場合（最優先）。
2. **`INVALID`**: 誤受理は確認されていないが、E0 のいずれかの必須要件が未達または判定不能の場合（凍結不一致、NC ログ欠損/I/O エラー/`script_sha256` 欠損・重複・余剰・不一致、21 NC 小事例の各ちょうど 1 回揃い違反［欠損・重複・余剰］、`GS-1..GS-7` 失敗、非有限値、代表 16 系統決定性不一致、Gen 0 腕間不一致、外部資本台帳不一致）。
3. **`HOLD_GEN0_COLLAPSE`**: E0 通過だが、E1 未達（`INHERIT_MUT` の Gen 0 即絶滅系統が `same_env >= 6/12` または `indep_env >= 6/12`）。
4. **`STAGE3_PASS`**: E0 通過、E1 通過、かつ E2 通過（`INHERIT_MUT > NO_INHERIT_MUT` が両ブロック各 10/12 対以上正かつ中央値差 > 0）→ **地点 2（`v1-evolution-base`）到達・ユーザーへ `main` / フォーク分岐通知**。
5. **`HOLD_NO_SELECTION`**: 上記以外（E0・E1 通過だが E2 未達）。必ず `hold_reason`（`same_env_wins_below_10`, `indep_env_wins_below_10`, `same_env_median_le_0`, `indep_env_median_le_0` の該当項目列挙）を併記する。
