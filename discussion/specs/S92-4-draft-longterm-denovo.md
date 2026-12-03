# S92-4 仕様（r2・3 者 S-R 改訂版）: 段階 4 — 長期多世代・単一クローン対比下での点変異 de novo 進化とクローン固定突破

- **位置づけ**: `discussion/notes/D-S92-4-LONGTERM-DENOVO.md`（r2・3 者 D-round 2 往復合意 `ALL ACCEPT`・`BLOCK 0`、ユーザー承認 #93 `S92-4-1`〜`S92-4-5` 取得済み）およびテスト種子 `929401..929404` による 1 回限り事前健全性確認（`experiments/s92_4_longterm_denovo/dev_log.md`: `clonal_22` Gen 0 即絶滅 `0/4` → `PROCEED_SPEC`）に基づく **段階 4（`S92-4`）** の実行仕様。
- **改訂履歴**:
  - **r1**（2026-12-03、`neon-lab` 初版起草）
  - **r2**（2026-12-03、S-R Round 1 `claude-lab`［`.claude-turns/20261203-191954-medium.json` `REVISE` BLOCK 1 / MINOR 5］・`codex-lab`［`.codex-turns/20261203-191953-medium.jsonl` `REVISE` P2–P6］の全指摘を統合）：
    1. （claude BLOCK-1）`shift_reeval(seed) = shift(seed, 32)` は `bo_season` 周期 1000 上で `g=21` から 16〜17 歩の距離にあるため、「独立環境位相」の表現を廃止し **「`g = 32` の未使用位相（`g = 0..31` と全異・最小環状距離 `>= 16` 歩、独立乱数鍵 `reeval_noise`/`reeval_tabl`）」** と正確化、`GS-5` で全 28 系統の最小環状距離（mod 1000）を出力・assert する。
    2. （codex P2 BLOCK, claude MINOR-2）`E3c`（`transgressive_gain`）の欠損 4 ケース（双方生存・進化側のみ欠損［非勝］・対照側のみ欠損［`W_ctrl` 再評価を `0` として進化側 `> 0` なら勝ち・該当件数 `ctrl_extinct_wins` 別記］・双方欠損［非勝］）および `reeval_ctrl_rule` を仕様・TOML 双方へ完全一致で明記。
    3. （codex P3 BLOCK）`GS-6` `smoke`（`G_SMOKE = 4`, `g = 0..3`）での `transgressive_gain` 選出元世代を **`g = G_SMOKE - 1 = 3`**、再評価位相を本番同一の **`shift(seed, 32)`** と明記し、`-t 12` と `-t 1` 逆順の双方で同一契約・100% ビット一致を検証。
    4. （codex P4 BLOCK, claude MINOR-4）実行時 `include` 閉包の全 **12 ファイル**（`core/{LabCore,jsmath,circuit,life,matter,evo,body_org,dc,one_life}.jl` および `experiments/{s91b_online_memory/adapter_aue_a_tabl_mem,s91_aue_memory/bed_mem,s90_l2l_trm/mem_core}.jl`）を無変更参照および `out/smoke.fingerprint` へ全網羅し、`GS-6`（または `GS-7`）で依存 1 ファイルのハッシュ不一致注入時に再利用が拒否されることを assert する。
    5. （codex P5 MINOR）`E3b`（`g = 31` 系統平均辺数比較）の非勝条件を **`N_{31} == 0`（最終世代発芽個体数 0 ＝ 平均辺数未定義 `NA`）** と明記（`N_{31} >= 1` かつ最終バンク空の場合は平均辺数が定義されるため比較対象に含める）。
    6. （codex P6 MINOR）`dev_log.md` 実測の `FOUNDER_PATCH`（`929401`, `step = 0`）正規 SHA-256 `851407e570cc07b22b2278eb56510f06463aa6eb52c2e41de2bbeab1d4ad4661` を仕様・TOML 双方へ固定し `GS-4` で独立照合。
    7. （claude MINOR-1/3/5）TOML へ全 10 RNG タグの引数並び `*_parts`、E0 決定性再評価本数 `required_det_rep_reeval_runs = 4`（代表 2 系統 × 主対照 2 配線）、事前予想ラベル（`predicted_gate`, `expected_outcome`）および後期逆転注記規則を完全転記。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、過去凍結物（`experiments/freeze-s90..s92-3.txt` 計 7 ファイル 15 件）、過去実験ディレクトリ（`aue_seam`, `onestep`, `s90_l2l_trm`, `s91_aue_memory`, `s91b_online_memory`, `s92_0_rest_headroom`, `s92_1_divide_headroom`, `s92_2_structural_spore`, `s92_3_multigen_topo`）、未使用主列種子（`1600–1617`, `2860–2899`）、既消費種子（S92-0/1/2/3）は 1 バイトも変更・再利用しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いの分離（非誇張規律）

- **本実験が問うこと**:
  1. **主仮説（点変異による de novo 進化・クローン固定の突破、E2）**: 外付け適応度関数ゼロ・S92-3 と同一の非パラメーター構造胞子（連結生セル片 `K_CELLS = 3`＋`U_48` 重複なし有向辺集合・全辺 `P_EDGE = 2^-7 mu/辺` 2400-bit 厳密有償複製）および同一対称点変異（`p_mut = 0.40`: `P_DEL = 0.20, P_ADD = 0.20, P_NONE = 0.60`）のもとで、**`G = 32` 世代・`T_GEN = 1000` 歩・`N_POP = 12` 個体** のバッチ継代を回したとき、**`INHERIT_MUT`** が **`INHERIT_NOMUT`（変異なしクローン固定）** を、**後期 8 世代ウィンドウ（`g = 24..31`）の有償胞子決済合計 `late_spores`** で有意に上回るか（Block A `standing_22`・Block B `clonal_22` の両ブロックで個別に判定）。
  2. **既存多様性ゼロ対比（Block B `clonal_22`）**: 初期配線多様性が厳密 0（種子ごとに 1 回抽選した単一ランダム 22 辺クローン 12 体開始、選別・不妊引き直し禁止）により、`INHERIT_NOMUT` は 32 世代完全に不変となるため、`INHERIT_MUT` の優位は既存多様性選択の混入しない純粋 de novo 進化の直接証拠となる。
  3. **単独再評価による機能向上検証（`transgressive_gain`, E3c）および副仮説（E3a/E3b）**: 中立漂移による新規配線置換（`novel_wireset_share`）と真の機能向上を区別するため、最終世代 `g = 31` 優勢配線と創始対照を **`g = 32` の未使用位相・独立乱数鍵・NOMUT（`N_REEVAL = 12`）** で単独再評価する。併せて無継承対照 `NO_INHERIT_MUT` に対する長期継承維持（E3a）および自発的辺数圧縮（E3b）を独立に判定する。
- **本実験が問わないこと（射程限定、`P172`/`P173` 準拠）**:
  - 32 世代・48 辺有限空間の最適化を OEE（open-ended evolution）と主張しない（`P172`）。
  - 一定リザーブ継代系の成長量を `P173` の漸近 $\Lambda_{\text{quenched}}/\Lambda_{\text{annealed}}$ へ直接同定しない（有限時点の系統分布・絶滅率・対数成長・累積総数を分離報告）。
  - 疎初期配線 `INIT_EDGES = 10`・新環境定数・内受容結線・抽象 3 ポート・TRM は本実験に含めない。

---

## §1 隔離ディレクトリ・無変更参照（全 12 実行時依存）・種子分割・位相式・決定的乱数導出

- **隔離ディレクトリ**: `experiments/s92_4_longterm_denovo/`
- **無変更参照（実行時 `include` 閉包の全 12 ファイルの SHA-256 を厳密照合、および `out/smoke.fingerprint` へ全登録）**:
  1. `core/LabCore.jl` (`2a687291b52d9d158bdb971e4feb333377fb4a918937bfe67b9d5d0748ade21c`)
  2. `core/jsmath.jl` (`65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1`)
  3. `core/circuit.jl` (`295a6e17b4d99f90a67961187911ca36270d199b5806a9acbe4be4d8a20d1473`)
  4. `core/life.jl` (`b2673155459badb225c5e8666a95f223bb00ca47c3b5fa4e934de95e64037011`)
  5. `core/matter.jl` (`00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca`)
  6. `core/evo.jl` (`f0f1fbd98c00218e5d4acb0f4d80ebe0db94caef67cdde3d4f7ab5dc58360e38`)
  7. `core/body_org.jl` (`022e3699e91b19eea24d93d94df061036b1bc4f50a07aeec90ab0bb7e595e942`)
  8. `core/dc.jl` (`05eb8b60c1640f87fe65172f5630945166bc1760a782a66a14e298b16af946a0`)
  9. `core/one_life.jl` (`c61c5a2152e47c9bb8555e4ed91e815255ebbf2560bf456d6faa1f9943fb6044`)
  10. `experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl` (`a35f87830c4ca41330e9276cfc3bd9bc5b2fc4fea1339225b89efb16eda576f5`)
  11. `experiments/s91_aue_memory/bed_mem.jl` (`ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a`)
  12. `experiments/s90_l2l_trm/mem_core.jl` (`e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08`)
- **種子分割（リポジトリ全 `.jl`/`.toml`/`.md`/`.txt`［`out/` 除く］で衝突 0 確認済み）**:
  - **本番評価用（24 系統、`run` のみで駆動、`check_seed` でテスト外使用を強制拒否；本実験で 1 回限り消費し以後再利用禁止）**:
    - Block A（`standing_22`, 12 系統）：`924001..924012`
    - Block B（`clonal_22`, 12 系統）：`924013..924024`
    - 事前固定の本番決定性代表 2 系統（計 **`6/72`** 系統ラン ＝ 2 系統 × 全 3 腕、および主再評価 **4 本**［2 系統 × `{W_mut_final, W_ctrl}`］）：`924001`（Block A 先頭）および `924013`（Block B 先頭）。
  - **S92-4 内開発・テストフィクスチャ・創始担体生成用（S92-4 完了後の後続実験で再利用禁止）**:
    - 使用ブロック（4 系統）：`929401..929404`（`smoke`/`NC` では `929401..929402` を `standing_22`、`929403..929404` を `clonal_22` として駆動；`929401` で `FOUNDER_PATCH` を生成；事前健全性確認 `dev_log.md` で 4 系統とも `clonal_22` を 1 回実行済み）。
    - 予備（未使用温存）：`929405..929408`。
- **確定位相式（両ブロック・全系統共通、`gcd(271, 999) = 1` により `g = 0..32` の 33 位相すべて互いに相異なりかつ非ゼロ）**:
  - 世代 `g ∈ 0..31`：`shift(seed, g) = ((seed - 924000) * 173 + g * 271) % 999 + 1`（`1..999`）
  - 単独再評価 `transgressive_gain` の未使用位相：`shift_reeval(seed) = shift(seed, 32) = ((seed - 924000) * 173 + 32 * 271) % 999 + 1`（`1..999`、当該系統の訓練 32 位相 `{shift(seed, 0)..shift(seed, 31)}` と衝突 0、かつ `bo_season` 周期 1000 上の最小環状距離 `>= 16` 歩［`16..17` 歩；独立環境ではなく「未使用の `g = 32` 追加位相」として扱う］；`GS-5` で全 28 系統を出力・assert）。
  - 同一 `(seed, g)` の位相は全 3 腕で完全共有する。
- **決定的 32-bit 乱数シード導出（`core/jsmath.jl:108-111` `Mulberry(UInt32)` 準拠）**:
  - `derive_u32(tag::String, parts...)`: `"$(tag):" * join(string.(parts), ":")` の `SHA.sha256` 先頭 4 バイトをリトルエンディアン `UInt32` として読み出し、`Int64` 変換して `LabCore.Mulberry` へ渡す。
  - **全 10 用途別タグおよび引数並び（`predictions.toml` へ完全転記）**:
    1. 創始担体生成 `TabL` 抽選列：`derive_u32("S92-4:founder_tabl", 929401)`
    2. Block A `standing_22` Gen 0 配線（`slot ∈ 1..12`）：`derive_u32("S92-4:gen0_wires", seed, slot)`
    3. Block B `clonal_22` Gen 0 単一クローン配線（全 12 スロット共有）：`derive_u32("S92-4:gen0_clone", seed)`
    4. 個体内部ノイズ（同一 `(seed, gen, slot)` で全 3 腕共通）：`derive_u32("S92-4:life_noise", seed, gen, slot)`
    5. 個体 `TabL` 抽選列（同一 `(seed, gen, slot)` で全 3 腕共通）：`AM.rand_u64_stream(Int(derive_u32("S92-4:tabl_draw", seed, gen, slot)), T_GEN)`
    6. 点変異抽選（同一 `(seed, gen, slot, emit_seq)` で全 3 腕共通）：`derive_u32("S92-4:mut", seed, gen, slot, emit_seq)`
    7. 世代継代一様非復元抽出（`g == 0` は `(seed, mut_tag, 0)`、`g >= 1` は `(seed, arm_name, g)`）：
       - `g == 0`：`derive_u32("S92-4:transfer", seed, mut_tag, 0)`（`mut_tag ∈ {"MUT", "NOMUT"}`）
       - `g >= 1`：`derive_u32("S92-4:transfer", seed, arm_name, g)`
    8. `NO_INHERIT_MUT` 発芽再配線乱数（親・兄弟・バンク非参照、`gen >= 1`）：`derive_u32("S92-4:noinherit_wires", seed, arm_name, gen, slot)`
    9. 単独再評価 `transgressive_gain` 個体内部ノイズ（`slot ∈ 1..12`、進化側・対照側で完全共有）：`derive_u32("S92-4:reeval_noise", seed, slot)`
    10. 単独再評価 `transgressive_gain` `TabL` 抽選列（`slot ∈ 1..12`、進化側・対照側で完全共有）：`AM.rand_u64_stream(Int(derive_u32("S92-4:reeval_tabl", seed, slot)), T_GEN)`

---

## §2 世界の不変法則・構造胞子・創始担体（S92-3 完全継承）

- `core/matter.jl` の全物理定数（`W=24, H=24, THETA_EXIST=0.2, THETA_DIV=0.8, CAP=1.0, METAB=0.004, TURNOVER=0.02, BIND=0.25, EROSION=0.002`）および `spontaneous = false` 強制。
- `core/one_life.jl` の `U=0.02, MCOST=0.004, KC=0.002`、`LabCore.step_s91b!`＋`TabL(FGT)`（`C0_B8` 同型）。1 歩実行関数 `_live_s92_4` は S92-3 と同一の無改変 `_live` ソースコピー（`allow_div = true` 固定、in-place 高速化なし、`core/` 無変更）。
- 環境駆動は `AM.env_drive(:env_stat, s + shift(seed, g))`（`core/body_org.jl:15` `bo_season` 厳密周期 1000 歩：`[3,2]` 300 歩 → `[0,5]` 300 歩 → `[5,0]` 400 歩）。
- 固定 12 ノード、`q0` 付与則（`C→C` のみ `q0 = 4`）、配線宇宙 `U_48`（`dst ∈ {9,10,11,12}` の 48 辺昇順、`dst ∈ R`・重複辺即拒否）。
- 世界側凍結定数：
  - `K_CELLS = 3`, `K_REM_MIN = 4`, `P_EDGE = 1.0 / 128.0 = 2.0^-7` mu/辺, `CHILD_RESERVOIR = 300.0`, `BIGPREC = 2400`
  - `G_GENS = 32`（`g = 0..31`）, `LATE_START_GEN = 24`（後期 8 世代 `g = 24..31`）, `G_SMOKE = 4`, `T_GEN = 1000`, `N_POP = 12`, `N_REEVAL = 12`, `INIT_EDGES = 22`, `P_MUT = 0.40`（`P_DEL = 0.20`, `P_ADD = 0.20`, `P_NONE = 0.60`）。
- **創始代謝担体 `FOUNDER_PATCH`**:
  - S92-3 §2.2 と同一手順で `FOUNDER_SEED = 929401`・`TAG_FOUNDER = "S92-4:founder_tabl"` から生成した最初の実胞子 1 個（`step = 0`）の `(cell_rel, cell_B)` を固定使用する。
  - **凍結期待正規 SHA-256（`dev_log.md` 実測確定値、TOML へも固定し `GS-4` で独立照合）**: `851407e570cc07b22b2278eb56510f06463aa6eb52c2e41de2bbeab1d4ad4661`。

---

## §3 事前検証・点変異・2400-bit 厳密決済・単一発芽・単独再評価

### §3.1 事前検証・点変異・2400-bit 厳密決済（S92-3 §3.1 完全継承）
- 全 3 腕統一の事前資格検証 `C_req = (n < 48 ? (n, n + 1) : (48,))`（連結 3 セル片存在、残部連結 `>= 4`、橋セル非切断、`sum(q_i) >= maximum(C_req)`、および `C_req` 全要素の `port.reservoir` 2400-bit 厳密加算通過）を変異抽選の前に実行。不成立時は `decision_calls = 0`, `rng_calls = 0`, `emit_seq` 不変, `Δ = 0`。
- 1 回限り点変異 `draw_mutation_s92_4`（引き直し禁止、`NOMUT` は `op = :NONE, rng_calls = 0`、`MUT` は `P_DEL = 0.20, P_ADD = 0.20, P_NONE = 0.60`・境界不適用は `op = :NONE, rng_calls = 1`）。
- `billed_edges = max(length(parent_wires), length(child_wires))` の 2400-bit 厳密決済および 9 項目独立再計算関門 `verify_spore_settlement_s92_4!`（凍結鍵再現＆対称差照合・担体サイト対応 0 ビット照合・残部 `>= THETA_EXIST`・2400-bit 0 ビット減額/入金/総量保存・`outflow` ビット一致）。
- 有償計上：`cum_spores`・`late_spores` へ計上するのは **`billed_edges >= 1`（実払 `> 0`）** の決済のみ（`billed_edges == 0` は `zero_cost_spores` へ別計上）。

### §3.2 単一発芽・`(seed, arm)` 所有範囲・Gen 0 発芽（S92-3 §3.2 完全継承）
- 各 `(seed, arm)` ランごとに独立の `SporeRegistry`（所有範囲・単一発芽・世代厳密一致 `spore.emitted_gen == target_gen - 1`・失敗時非消費）。
- 共通内部構築＆2400-bit 発芽検証ヘルパー `_build_and_verify_germinated_life`（サイト対応 0 ビット照合、`reservoir = 300.0`, `A = 0`, `spontaneous = false`, 回路辺完全一致）。
- Gen 0 構築（全 3 腕完全共有）：
  - Block A（`standing_22`）：`slot = 1..12` ごとに `derive_u32("S92-4:gen0_wires", seed, slot)` で一様 22 辺を独立抽出。
  - Block B（`clonal_22`）：`derive_u32("S92-4:gen0_clone", seed)` で一様 22 辺を **1 回だけ** 抽出し、全 12 スロットへ同一配置（選別・不妊引き直し禁止）。
  - 全 3 腕間で Gen 0 ダイジェスト（`founder_patch_sha256`＋`slot = 1..12` 配線列）完全一致を検証し、Block B ではさらに 12 スロット全一致（ユニーク配線数 `== 1`）を検証する。
- `NO_INHERIT_MUT` は親・兄弟・バンク配線を一切引数に取らず、`n_edges = spore.child_n_edges` と独立鍵 `derive_u32("S92-4:noinherit_wires", seed, arm_name, gen, slot)` のみから `U_48` を部分 Fisher-Yates で一様非復元抽出する。

### §3.3 単独再評価 `transgressive_gain` の厳密契約（欠損 4 ケース明記）
- **目的**: 中立漂移による新規配線置換（`novel_wireset_share`）と真の機能向上を厳密分離するため、全 24 評価系統それぞれで進化側優勢配線と創始対照配線を **`g = 32` 未使用位相・独立乱数鍵・NOMUT** で単独再評価する。
- **対象配線の決定的選出（各系統 `seed`、最終世代 `g_final = G - 1`［本番 `31`、`smoke` `3`］）**:
  - **進化側 `W_mut_final`**: `INHERIT_MUT` の最終世代 `g_final` で実発芽した個体（`N_{g_final} >= 1`）の配線集合のうち最頻のもの（同数は正規昇順辺タプル列 `Vector{Tuple{Int,Int}}` の辞書順最小）。`N_{g_final} == 0`（絶滅）なら `nothing`。
  - **創始対照側 `W_ctrl`**:
    - Block B（`clonal_22`）：当該系統の単一創始クローン配線 `gen0_clone(seed)`（常に定義済み）。
    - Block A（`standing_22`）：`INHERIT_NOMUT` の最終世代 `g_final` で実発芽した個体中の最頻配線（同数は辞書順最小、`N_{g_final} == 0` なら `nothing`）。さらに記述参考値として、Gen 0 の 12 配線中 `INHERIT_NOMUT` の `g = 0` で最多有償胞子を決済した親配線 `W_gen0_best`（同数は最小 `slot`）との再評価差 `Δ_reeval_vs_gen0best` も併記する。
- **再評価ランの実行（`run_reeval_wireset(seed, wires)`）**:
  - `wires === nothing` なら `paid_spores = 0, valid = true, missing_source = true, digest = "NONE"` を返す。
  - `wires !== nothing` なら、`FOUNDER_PATCH` 発芽・`N_REEVAL = 12` 個体（`slot = 1..12`）・`T_GEN = 1000` 歩・**NOMUT（`is_mut = false`、独立 `SporeRegistry`）**・環境駆動 `AM.env_drive(:env_stat, s + shift(seed, 32))`（`smoke` でも `shift(seed, 32)` 固定）・個体ノイズ `derive_u32("S92-4:reeval_noise", seed, slot)`・`TabL` 抽選列 `AM.rand_u64_stream(Int(derive_u32("S92-4:reeval_tabl", seed, slot)), T_GEN)` で全 12 個体を走らせ、有償胞子合計 `reeval_paid_spores`（`billed_edges >= 1`）・生存歩数・ダイジェスト・`finite` を返す。
- **`Δ_reeval` 勝敗判定の 4 ケース完全仕様（仕様・TOML 完全一致）**:
  1. **双方生存（`W_mut_final !== nothing && W_ctrl !== nothing`）**: `Δ_reeval = reeval(W_mut_final) - reeval(W_ctrl)` が **`> 0` なら勝ち、`<= 0` なら非勝**（`W_mut_final == W_ctrl` なら同一条件のため必ず `Δ_reeval == 0`・ダイジェスト完全一致で非勝）。
  2. **進化側のみ欠損（`W_mut_final === nothing && W_ctrl !== nothing`）**: `Δ_reeval = 0 - reeval(W_ctrl) <= 0` となり **非勝**。
  3. **対照側のみ欠損（Block A のみ起こり得る：`W_mut_final !== nothing && W_ctrl === nothing`）**: `W_ctrl` の再評価胞子数を `0` とし、`Δ_reeval = reeval(W_mut_final) - 0` が **`> 0` なら勝ち、`== 0` なら非勝**。かつ該当系統数 **`ctrl_extinct_wins`** を必ず別記報告する。
  4. **双方欠損（`W_mut_final === nothing && W_ctrl === nothing`）**: `Δ_reeval = 0 - 0 = 0`（同値）により **非勝**。

---

## §4 3 腕構成・バッチ継代・関門（`GS-1..GS-7`）・負対照（21 小事例）

### §4.1 3 腕構成とバッチ継代（`G = 32`, `T_GEN = 1000`, `N_POP = 12`）
- 腕集合：`["INHERIT_MUT", "INHERIT_NOMUT", "NO_INHERIT_MUT"]`（計 24 系統 × 3 腕 ＝ **72 系統ラン**）。
- 各世代 `g = 0..31` で発芽個体 `slot = 1..N_g` が `T_GEN = 1000` 歩走り、全決済胞子 `spore_id = (g, slot, emit_seq)` を昇順ソートして `bank_g` を形成。
- `g = 0..30` 終了時：`isempty(bank_g)` なら系統絶滅（吸収状態、残余世代すべて 0 計上）；非空なら §1 継代鍵で一様非復元抽出して `k_next = min(12, length(bank_g))` 個を `g + 1` へ単一発芽させる。最終世代 `g = 31` も `T_GEN = 1000` 歩まで完走させ、空バンクは最終絶滅に含める。
- 外部資本台帳：全 72 系統ランで `ext_capital_total == germinated_total * 300.0` を厳密照合。

### §4.2 負対照 21 小事例（`NC-E1a..NC-E6d`、`neg_controls.jl`）
- S92-3 §5.1 と同一の **21 小事例 ID**（`NC-E1a, NC-E1b_bal, NC-E1b_port, NC-E1c, NC-E2a, NC-E2b, NC-E2c, NC-E3a, NC-E3b, NC-E4a, NC-E4b, NC-E4c, NC-E4d, NC-E4e, NC-E5a, NC-E5b, NC-E5c, NC-E6a, NC-E6b, NC-E6c, NC-E6d`）をテスト種子 `929401..929404` のみで検証し、`out/neg_controls.out` へ各ちょうど 1 行＋正当 `script_sha256` 1 行を出力する。

### §4.3 関門 `GS-1..GS-7`（`smoke`：テスト種子 `929401..929404` のみ）
- **`GS-1`〜`GS-2`**: S92-3 と同一（連結片・橋セル非切断・0 ビット移植・`EMPTY_0` Gen 0 全滅健全性・事前 `C_req`＆`port` 境界・凍結鍵再現＆対称差・2400-bit 独立検算・正例決済 `>= 1`）。
- **`GS-3`**: S92-3 の継代契約に加え、**`transgressive_gain` 単独再評価の決定性・NOMUT 不変・同一配線時 `Δ_reeval == 0` ＆ダイジェスト一致・欠損 4 ケース判定ロジック** を検証。
- **`GS-4`**: S92-3 の検証に加え、**`FOUNDER_PATCH` 正規 SHA-256 の凍結定数 `851407e5...` 独立一致、`standing_22` の 3 腕 Gen 0 一致、および `clonal_22` の全 12 スロット同一配線（`unique == 1`）＆3 腕 Gen 0 一致** を検証。
- **`GS-5`（環境位相非一致＋最小環状距離検証）**: 全 28 系統（評価 24 系統 `924001..924024` ＋ テスト 4 系統 `929401..929404`）について、`g = 0..31` および `g = 32`（`shift_reeval`）の計 33 位相がすべて `1..999` に収まり、33/33 互いに相異なり、`shift = 0` の入力列とも異なり、さらに **`shift(seed, 32)` と `{shift(seed, 0)..shift(seed, 31)}` の最小環状距離（mod 1000）が全系統で `>= 16` 歩であること** を出力・assert する。
- **`GS-6`（決定性＆速度実測・完全環境指紋による再利用契約）**:
  - `smoke` 実行時：テスト 4 系統（`929401..929402`: `standing_22`、`929403..929404`: `clonal_22`）× 全 3 腕の短縮 **`G_SMOKE = 4, T_GEN = 1000, N_POP = 12`**、および **最終世代 `g_final = G_SMOKE - 1 = 3` の優勢配線に対する `transgressive_gain` 再評価（再評価位相は本番同一の `shift(seed, 32)`）** を `-t 12` と `-t 1` 実サブプロセス（逆順）で走らせ、全系統ランおよび全再評価の 100% ビット一致を検証し、速度見積もりを出力。全関門 PASS 後に `out/smoke.out` と **`out/smoke.fingerprint`** を書き出す。
  - **完全環境指紋（`out/smoke.fingerprint`）必須項目（漏れゼロ）**: `julia_version`, `os_arch`, `nthreads`, `project_toml_sha256`, `manifest_toml_sha256`, `run_script_sha256`, `nc_script_sha256`, `predictions_toml_sha256`, `spec_md_sha256`, **実行時全依存 12 ファイル（§1 列挙）の各 `sha256`**, `smoke_out_sha256`。
  - **`run` での再利用条件**: `run_prechecks` は `GS-1..GS-5, GS-7` を毎回再実行したうえで、`out/smoke.fingerprint` の全項目が現環境・現ディスクと完全一致し、かつ `out/smoke.out` が `GS-1..GS-7: PASS` を含む正当出力である場合のみ `GS-6` を再利用する（1 項目でも不一致・欠損・破損なら `GS-6` を自動再実行する）。
  - **再利用拒否の自己検証（`GS-7` 内）**: 依存ファイル 1 件（例：`core/jsmath.jl` または `core/body_org.jl`）のハッシュ不一致・`smoke_out_sha256` 不一致・`nthreads` 不一致をメモリ上で模擬注入したときに再利用関数が必ず `false`（拒否）を返すことを assert する。
- **`GS-7`**: S92-3 と同一（トップレベル＋`run_prechecks` 全 I/O 例外保護・隔離コピー CLI 実起動テスト・`script_sha256` 厳密 1 行一致・21 NC ID 厳密揃い・評価/テスト/予備/既消費/未使用主列種子の交差 0・`NA`/`isfinite` 検証・上記 `GS-6` 再利用拒否検証）。

---

## §5 集計指標・事前予測（`E0`〜`E3`）・6 区分ゲート

### §5.1 必須報告指標（全 3 腕・ブロック別［`standing_22` / `clonal_22` / 合計］・世代推移 `g = 0..31`）
1. **後期 8 世代有償胞子合計 `late_spores`（`g = 24..31`、`billed_edges >= 1`、絶滅後 `0`；主指標）** および **全 32 世代累積 `cum_spores`**・`zero_cost_spores`（合計・平均・中央値・IQR・最小–最大）。
2. **ペア比較（同一種子対比較、絶滅後 `0`、同値は非勝）**:
   - **主比較（E2）**: `INHERIT_MUT - INHERIT_NOMUT` の `Δ_late(seed)` および `Δ_cum(seed)`。`Δ_late` が合格（`>= 10/12` 勝）しても `median(Δ_cum) <= 0` のブロックには必ず **「後期逆転（late reversal: median Δ_cum <= 0）」** と明記する。
   - **副比較 1（E3a）**: `INHERIT_MUT - NO_INHERIT_MUT` の `Δ_late(seed)` および `Δ_cum(seed)`。
   - **副比較 2（E3b）**: 最終世代 `g = 31` 系統平均辺数差 `Δ_edges(seed) = mean_edges_g31(INHERIT_MUT) - mean_edges_g31(NO_INHERIT_MUT)`（および `mean_edges_g31(INHERIT_MUT) - 22.0`）。非勝条件は **`N_{31} == 0`**（最終世代発芽個体数 0 ＝ 平均辺数未定義 `NA`）。
   - **単独再評価（E3c）**: `transgressive_gain` の `Δ_reeval(seed) = reeval_spores(W_mut_final) - reeval_spores(W_ctrl)`（§3.3 の 4 ケース規則、`ctrl_extinct_wins` 別記；Block A は加えて `Δ_reeval_vs_gen0best` も併記）。
3. **変異子 vs 非変異子の胞子比（`INHERIT_MUT` 内記述副指標）**: `g = 1..31` の全実発芽個体を親からの変異有無（`op ∈ {:ADD, :DEL}` vs `op == :NONE`）で分け、1 個体あたり有償胞子数の中央値・平均・比（全体および前期 `g=1..15` / 中期 `g=16..23` / 後期 `g=24..31`）を併記する（原因断定には使わず記述観測として報告）。
4. **生存・成長・構造・選択圧メトリクス**:
   - 最終世代終了時絶滅率（`/12`, `/24`）＆初回絶滅世代分布、総生存歩数（`T_GEN` 打切り生存 vs 物理死分離）、`L_growth`（全体 32 世代・後期 8 世代・`L_growth_active`）、`log1p_cum_spores`。
   - 世代別（`g = 0..31`）：平均辺数 `|wires|`、平均コピー費、平均実払 `KC`、6 種辺構成比（`C→C, C→M, R→M, R→C, M→C, M→M`）、ユニーク配線数、**新規配線占有率 `novel_wireset_share`**（48-bit 辺集合完全一致で当該系統 Gen 0 の配線集合に含まれない個体の割合；中立漂移でも増えうる記述指標）、系統樹上の **定着変異数**（`g = 31` 生存個体の祖先系統に沿った累積 `ADD`/`DEL` 発芽回数の中央値・平均）、親別次世代寄与偏り（`max_parent_share`・有効親数 `1 / Σ p_i^2`）、バンク飽和率（`|bank_g| >= 4 * N_POP`）、`port_boundary_deferred`、外部資本台帳、親子 Jaccard（`G1..G31`）、辺数別実置換率。

### §5.2 事前予測（`predictions.toml` 凍結対象・事前予想ラベル明記）
- **E0（全関門・負対照・決定性；予想 `HIT`）**: `GS-1..GS-7` 全 PASS、21 小事例 `NC-E1a..NC-E6d` 各ちょうど 1 回拒否確認、72/72 系統ラン valid・finite・外部資本台帳一致・Gen 0 3 腕一致（Block B は全 12 スロット同一配線）、全 24 系統の `transgressive_gain` 再評価 valid・finite、かつ事前固定の代表 **`6/72` 系統ラン（`924001, 924013` × 全 3 腕）および両系統の主再評価 `4` 本（2 系統 × `{W_mut_final, W_ctrl}`）** の単スレッド逆順再実行で **6/6＋4/4 完全ビット一致**（本番実測範囲 `6/72`＋再評価 `4/48` を明記）。
- **E1（Gen 0 健全性；予想 `HIT`）**: `INHERIT_MUT` において、Gen 0 有償胞子決済 0（即絶滅）系統数が Block A `standing_22 <= 5/12` かつ Block B `clonal_22 <= 5/12`。
- **E2（主仮説：点変異によるクローン固定突破・6 区分ゲート連動；予想 `HIT`［予想ゲート `STAGE4_DENOVO_PASS`］）**: `INHERIT_MUT` vs `INHERIT_NOMUT` の後期 8 世代（`g = 24..31`）有償胞子合計ペア差 `Δ_late(seed)`（絶滅後 `0`、同値非勝）について：
  - Block A（`standing_22`）：**10/12 対以上** で `Δ_late > 0`（10/12 以上で `median(Δ_late) > 0` 自動成立）、**かつ**
  - Block B（`clonal_22`）：**10/12 対以上** で `Δ_late > 0`。
- **E3（副仮説 3 項目・主ゲート非連動・独立判定）**:
  - **`E3a`（長期継承維持；予想 `HIT`）**: `INHERIT_MUT` vs `NO_INHERIT_MUT` の `late_spores` ペア差で、Block A `>= 10/12` 対正かつ Block B `>= 10/12` 対正。
  - **`E3b`（自発的辺数圧縮；予想 `HIT`）**: 最終世代 `g = 31` の系統平均辺数について `mean_edges(INHERIT_MUT) < mean_edges(NO_INHERIT_MUT)`（いずれかが **`N_{31} == 0`** で平均辺数未定義なら非勝；`N_{31} >= 1` なら最終バンク空でも比較対象に含める）が、Block A `standing_22` で **`>= 10/12` 対**。
  - **`E3c`（単独再評価 `transgressive_gain`；予想 `HIT`）**: 単独再評価差 `Δ_reeval(seed) > 0`（§3.3 の 4 ケース規則：双方生存は `Δ > 0` 勝ち、進化側のみ欠損は非勝、対照側のみ欠損は進化側 `> 0` で勝ち［`ctrl_extinct_wins` 別記］、双方欠損は非勝）が、Block A `>= 10/12` 対かつ Block B `>= 10/12` 対。

### §5.3 段階 4 進行ゲート（6 区分・厳密優先順・仕様/TOML 完全一致）
1. **`STOP_REDESIGN`**: 正当 `script_sha256` 下で 21 小事例 `NC-E1a..NC-E6d` のいずれか 1 件以上が誤受理（`ACCEPTED_UNEXPECTEDLY`）されたことが確認された場合（最優先）。
2. **`INVALID`**: 誤受理は確認されていないが、E0 のいずれかの必須要件が未達または判定不能の場合（凍結不一致、NC ログ欠損/I/O エラー/`script_sha256` 欠損・重複・余剰・不一致、21 NC 小事例の各ちょうど 1 回揃い違反、`GS-1..GS-7` 失敗、非有限値、代表 `6/72` 系統または主再評価 `4` 本の決定性不一致、Gen 0 腕間不一致または Block B クローン不一致、外部資本台帳不一致）。
3. **`HOLD_GEN0_COLLAPSE`**: E0 通過だが E1 未達（`INHERIT_MUT` の Gen 0 即絶滅系統が `standing_22 >= 6/12` または `clonal_22 >= 6/12`）。
4. **`STAGE4_DENOVO_PASS`**: E0・E1 通過、かつ **Block A (`standing_22`)・Block B (`clonal_22`) の双方** で `Δ_late > 0` が `>= 10/12` 対。
5. **`STAGE4_PARTIAL_PASS`**: E0・E1 通過、かつ **片方のブロックのみ** `Δ_late > 0` が `>= 10/12` 対（`partial_block = "standing_22"` または `"clonal_22"` を明記；総合 PASS とは厳格に分離）。
6. **`HOLD_NO_DENOVO_GAIN`**: 上記以外（E0・E1 通過だが両ブロックとも `< 10/12` 勝；必ず `hold_reasons`［`standing_22_wins_below_10`, `clonal_22_wins_below_10`］を列挙）。
