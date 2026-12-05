# S92-5 仕様（r2・3 者 S-R 改訂版）: 段階 5 — 枯渇ストレス下での de novo 進化 × 内受容結線（軸 1 × 軸 2 統合）

- **位置づけ**: `discussion/notes/D-S92-5-DEPL-INTERO-DENOVO.md`（r2・3 者 D-round 3 往復合意 `ALL ACCEPT`・`BLOCK 0`、ユーザー承認 #94 `S92-5-1`〜`S92-5-5` 取得済み）およびテスト種子 `929501..929504` によるバイアスフリー 1 回限り事前健全性確認（`experiments/s92_5_depl_intero/dev_log.md`: `ALWAYS_DIVIDE` Gen 0 即絶滅 `0/4`・両向き物理トレードオフ `4/4` 同時成立 → **`PROCEED_SPEC`**）に基づく **段階 5（`S92-5`）** の実行仕様。
- **事前健全性確認の観察記録（環境比率無変更・`ORACLE_BODY` 非実行）**: `dev_log.md` において、`ALWAYS_DIVIDE` は 4/4 系統で供給期に有償胞子（22, 90, 43, 29）を決済したが枯渇最終歩までに 12/12 全滅した一方、`ALWAYS_NO_DIVIDE` は 4/4 系統で枯渇最終歩に生存個体（2, 6, 6, 8 / 12）を残したが分裂禁止により 3 細胞のまま全期間有償胞子 0 となった。ユーザー承認 #94 (`S92-5-2`) に従い、環境比率・枯渇長・開始時刻は変更せず、`ORACLE_BODY` の事前測定も行わない。条件付き分裂抑制が枯渇期を生き延びて回復期の追加繁殖で `ALWAYS_DIVIDE`/`NOMUT` の総胞子数を上回るかは未検証の真の実験仮説として凍結する。固定分裂禁止参照 `REEVAL_NO_DIV` は構造的に胞子 0 となり得るため、有償胞子数に加えて枯渇最終歩生存数・1000 歩生存数・総生存歩数を必ず併記する。
- **改訂履歴**:
  - **r1**（2026-12-04、`neon-lab` 初版起草）
  - **r2**（2026-12-04、S-R Round 1 `claude-lab`［`.claude-turns/20261204-063242-medium.json` `REVISE`, BLOCK 0］・`codex-lab`［`.codex-turns/20261204-063241-medium.jsonl` `REVISE`］の全指摘を統合）：
    1. （P1）`predictions.toml` へ `[unchanged_refs]`（全 12 実行時依存ファイルの `path = sha256`）を転記し 1 桁改変でも `E0` 失格を `GS-7` で検証。「後期逆転」注記の発火条件を各 `E2a/E2b/E2c` 比較ごとに「当該比較が `>= 12/16` 勝（通過）かつ `median(Δ_cum) <= 0`」へ統一。`[stage5_gate]` に `e3_missing` を明記。
    2. （P2）`env_stat`（`bo_season` 厳密周期 1000 歩）および `env_depl`（厳密周期 200 歩）を明記。全 20 系統（評価 16 ＋テスト 4）で事前検算済みの値（`shift_stat` 33/33 全異、`g=32` 最小環状距離 `16 >= 16`、`t_depl_start` 単体重複 `4/20`、`shift_depl` 単体重複 `6/20`、ペア同時一致 `0/20`）を記録し、実行時にも重複件数を記述出力する。
    3. （P3）`U_65` 全辺の重み `w = 1`（`(a, c, 1)`）を明記。`C_req` 上限表記を `n < 65 ? (n, n+1) : (65,)` へ一義化。`GS-4` に Gen 0 の MUT 3 腕（`rb`/`md` 辺 0・MUT 鍵＆`transfer(seed, "MUT", 0)` 共有）の `bank_0`・`g = 1` 初期状態ビット一致 assert を追加。
    4. （P4）`YOKED` 監査を (i) 循環前 1000 歩列、(ii) 循環後 1000 歩列、(iii) 受け手生存歩実読列（区間分母 0 は `NA`）の 3 系列へ厳密分離し、`LIVE` との ON 率差を実読生存歩ベース・循環後 1000 歩ベースの双方で併記。
    5. （P5）`step_s91b!` の `TabL` 抽選が歩固定 `ru[s+1]` 渡しであることを実ファイル（`adapter_aue_a_tabl_mem.jl:462-485`）確認の上で明記。`REEVAL_MD_RB_OFF` では `step_s91b!` 実行前に `st_pre`（`q, sg, h, lastM, t`）**および更新前 `pred_pre = deepcopy(pred)`** を値保存し、`drove_no_rb` からの `core_gate` 適用・`rank` の `pv` での `old_no_rb` 使用・`pred_pre` と `ru[s+1]` による `cand_no_rb` 勝者決定を一義化。`GS-3` に (a) `step_s91b!` 後の `active == nw` 確認、(b) `pred` 更新前後で勝者が逆転する単体試験、(c) 2 段経路 `{rb → c1, c1 → md}` の **2 歩遅延（`rb(t) → c1(t+1) → md(t+2)`）** における `LIVE` vs `MD_RB_OFF` 厳密期待値一致を追加。
    6. （P6）`NC-I2`/`NC-I3` を参照元識別ガード違反注入、`NC-I5` を通常ゲートモード限定、`NC-I6` を同一歩頭状態・分裂前の即時副作用比較、`NC-I11` を「反例配線 `{rb→m1, clock3→md}` の差 `!= 0` 拒否＋常に `LIVE` を返す短絡誤実装を 2 段経路正例で拒否するペア検証」へ厳密化。Gen 0 での「有償胞子 0 ⇔ `bank_0` 空」同値性（`INIT_EDGES = 22` ゆえ `billed >= 21`）と後代 0 辺発芽時の `zero_cost_spores` 分離を明記し `GS-2` で単体試験。`W_nomut_final` 再評価枠（別枠 16 ラン＋代表決定性 2 ラン＝計 `18` 決定性再評価ラン）・`transgressive_gain` 4 ケース欠損規則・1 ビット `rb` 反転診断の代表歩選定規則・`1.73` 近似基準値の仮定（各適格抽選 `0.20/(65-n)` 和）および出現/継代/最終保有の 3 段階分離集計を明記。なお `claude-lab` #10 の事前 `ORACLE_BODY` 実行提案はユーザー承認 #94 (`S92-5-2`) の禁止規定により不採用とし、検出力不確実性を事前注記へ誠実開示する。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、過去凍結物（`experiments/freeze-s90..s92-4.txt` 計 8 ファイル 17 件）、過去実験ディレクトリ（`aue_seam`, `onestep`, `s90_l2l_trm`, `s91_aue_memory`, `s91b_online_memory`, `s92_0_rest_headroom`, `s92_1_divide_headroom`, `s92_2_structural_spore`, `s92_3_multigen_topo`, `s92_4_longterm_denovo`）、未使用主列種子（`1600–1617`, `2860–2899`）、既消費種子（S92-0〜S92-4）は 1 バイトも変更・再利用しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いの分離（非誇張規律）

- **本実験が問うこと**:
  1. **主仮説（枯渇ストレス下での内受容結線 × 繁殖の de novo 進化；`E2a ∧ E2b ∧ E2c` IUT 全成立ゲート）**: 外付け適応度関数ゼロ・新物理定数ゼロのもとで、供給 → 枯渇 400 歩 → 回復の 3 相環境（`G = 32` 世代、`T_GEN = 1000` 歩、`N_POP = 12`、`p_mut = 0.40`、Gen 0 は全腕共通 `U_48` 22 辺、変異 `ADD` のみ `U_65` 開放）を回したとき、**実内受容入力を持つ `INTERO_LIVE_MUT`** が、後期 8 世代 `late_spores (g = 24..31)` の同一種子ペア比較で以下 3 対照 **すべて** に各 `>= 12/16` 勝するか：
     - **E2a**: `INTERO_LIVE_MUT > INTERO_OFF_MUT`（全 0 マスク：内受容入力の有無）
     - **E2b**: `INTERO_LIVE_MUT > INTERO_YOKED_MUT`（共有環境 `(seed, g)` 下で条件付き独立な非随伴ドナー列：身体随伴性の有無）
     - **E2c**: `INTERO_LIVE_MUT > INTERO_LIVE_NOMUT`（変異なし：既存変異への選択に点変異を加えた de novo 上乗せ効果）
  2. **機構反証関門（`rb ⇝ md` 回路伝播経路経由の分裂抑制利得の同定；`E3a ∧ E3b ∧ E3c ∧ E3d` 全成立ゲート）**: 最終世代 `g = 31` 最頻配線 `W_live_final` を未使用 `env_stat` 位相 `g = 32`・NOMUT・`N_REEVAL = 12` で固定再評価したとき、以下 4 比較 **すべて** に各 `>= 12/16` 勝するか：
     - **E3a**: `REEVAL_LIVE > REEVAL_OFF`
     - **E3b**: `REEVAL_LIVE > REEVAL_YOKED`
     - **E3c**: `REEVAL_LIVE > REEVAL_FORCED_DIV`（`may_divide = true` 固定）
     - **E3d**: **`REEVAL_LIVE > REEVAL_MD_RB_OFF`**（採餌・`q`/`sg`・課金は実 `rb` 主回路のまま温存し、分裂ゲート `may_divide` だけを反事実伝播 `nw_no_rb[md]` で決定 — 反例 `{rb → m1 (採餌改善), clock3 → md (分裂抑制)}` を乗法シナジー込みで完全封鎖）。
- **本実験が問わないこと（射程限定）**:
  - `E2b` 単独で身体随伴性を断定しない（循環前・循環後・受け手実読の 3 系列監査を出力し、`E3a..E3d`＋1 ビット `rb` 反転診断を合わせて機構主張する）。
  - `E3d` が未達のままでは、`E2a ∧ E2b ∧ E2c ∧ E3a ∧ E3b ∧ E3c` が成立しても「`rb ⇝ md` 回路伝播経路経由の分裂抑制による利得」とは主張しない（`STAGE5_PARTIAL_HOLD [COUPLED_UNSEPARATED]` に留める）。また `rb` が学習状態 `q`/`sg` 変化を通じて間接的に `md` へ効く成分は遮断対象外であるため、`E3d` の主張射程は **「`rb ⇝ md` の回路伝播経路経由の分裂抑制利得」** に限定する。
  - OEE（`P172`）や `P173` の漸近 $\Lambda$ との直接同定は主張しない。`phenomenal_claim = :not_certified` 固定。

---

## §1 隔離ディレクトリ・無変更参照（全 12 実行時依存）・種子分割・環境位相式・全 15 RNG タグ

- **隔離ディレクトリ**: `experiments/s92_5_depl_intero/`
- **無変更参照（実行時 `include` 閉包の全 12 ファイルの SHA-256 を仕様・`predictions.toml` `[unchanged_refs]`・`out/smoke.fingerprint` へ完全一致で登録）**:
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
  - **本番評価用（16 系統、`run` のみで駆動、`check_seed` でテスト外使用を強制拒否；1 回限り消費し以後再利用禁止）**: `925001..925016`
    - 事前固定の本番決定性代表 2 系統（計 **`8/64` 系統ラン** ＝ 2 系統 × 全 4 腕、主 8 条件再評価 **`16/128` ラン**、および記述副診断 `W_nomut_final` 再評価 **`2/16` ラン** ＝ 再評価決定性合計 **`18/144` ラン**）：`925001`, `925002`。
  - **評価余白（未使用温存）**: `925017..925024`
  - **S92-5 内開発・テストフィクスチャ・創始担体生成用（S92-5 完了後の後続実験で再利用禁止）**: `929501..929504`（`dev_sanity_check.jl`・`smoke`・`neg_controls`・創始担体 `FOUNDER_PATCH_929501`）
  - **予備テスト種子（未使用温存）**: `929505..929508`
- **枯渇 3 相環境スケジュールおよび確定位相式（新物理定数ゼロ、0 始まり歩 `s ∈ 0..999`、同一 `(seed, g)` で全 4 腕・全再評価条件で完全共有）**:
  - 基底環境周期：`env_stat`（`core/body_org.jl:15` `bo_season`）は **厳密周期 1000 歩**、`env_depl` は **厳密周期 200 歩**。
  - 枯渇開始時刻（`g ∈ 0..32`）：`t_depl_start(seed, g) = 250 + Int(derive_u32("S92-5:depl_start", seed, g) % 201)`（`250..450`、`DEPL_LEN = 400` 固定）
    - 供給期：`s ∈ 0 .. (t_depl_start - 1)`（長さ `250..450` 歩）→ `AM.env_drive(:env_stat, s + shift_stat(seed, g))`
    - 枯渇期：`s ∈ t_depl_start .. (t_depl_start + 399)`（長さ固定 `400` 歩＝`env_depl` 厳密 2 周期）→ `AM.env_drive(:env_depl, (s - t_depl_start) + shift_depl(seed, g))`
    - 回復期：`s ∈ (t_depl_start + 400) .. 999`（長さ `150..350` 歩）→ `AM.env_drive(:env_stat, s + shift_stat(seed, g))`
  - `env_stat` 位相（`g ∈ 0..32`、`gcd(271, 999) = 1`）：`shift_stat(seed, g) = ((seed - 925000) * 173 + g * 271) % 999 + 1`（`1..999`）。
  - `env_depl` 区間内位相（`g ∈ 0..32`）：`shift_depl(seed, g) = Int(derive_u32("S92-5:depl_phase", seed, g) % 200)`（`0..199`）。
  - **凍結前事前検算結果（全 20 系統 `925001..925016`, `929501..929504`）**: 全 20 系統で `shift_stat(seed, 0..32)` が 33/33 相異なり、`g = 32` と訓練 `{0..31}` の `mod 1000` 最小環状距離は **全系統で `16` 歩（`>= 16` 保証）**。一方、`t_depl_start` と `shift_depl` は訓練世代と独立抽選のため単体重複が起こり得る（事前検算：`depl_start` 単体重複 `4/20`、`depl_phase` 単体重複 `6/20`、`(depl_start, depl_phase)` 同時一致 **`0/20`**）。実行時もこれらの重複件数を記述監査として出力する。
- **決定的 32-bit 乱数シード導出（`core/jsmath.jl:108-111` `Mulberry(UInt32)` 準拠）**:
  - `derive_u32(tag::String, parts...)`: `"$(tag):" * join(string.(parts), ":")` の `SHA.sha256` 先頭 4 バイトをリトルエンディアン `UInt32` として読み出し、`Int64` 変換して `LabCore.Mulberry` へ渡す。
  - **全 15 用途別タグおよび引数並び（`predictions.toml` `[rng_tags]` へ完全転記）**:
    1. `founder_tabl`: `derive_u32("S92-5:founder_tabl", 929501)`
    2. `depl_start`: `derive_u32("S92-5:depl_start", seed, gen)`（`gen ∈ 0..32`）
    3. `depl_phase`: `derive_u32("S92-5:depl_phase", seed, gen)`（`gen ∈ 0..32`）
    4. `gen0_wires`: `derive_u32("S92-5:gen0_wires", seed, slot)`（`slot ∈ 1..12`、`U_48` 一様 22 辺）
    5. `life_noise`: `derive_u32("S92-5:life_noise", seed, gen, slot)`（全 4 腕共通）
    6. `tabl_draw`: `AM.rand_u64_stream(Int(derive_u32("S92-5:tabl_draw", seed, gen, slot)), T_GEN)`（全 4 腕共通）
    7. `mut`: `derive_u32("S92-5:mut", seed, gen, slot, emit_seq)`（全 4 腕共通）
    8. `transfer`: `g == 0` は `derive_u32("S92-5:transfer", seed, mut_tag, 0)`（`mut_tag ∈ {"MUT", "NOMUT"}`）、`g >= 1` は `derive_u32("S92-5:transfer", seed, arm_name, g)`
    9. `yoked_wires`: `derive_u32("S92-5:yoked_wires", seed, gen, slot, donor_idx)`（`U_48` 一様 22 辺、`gen ∈ 0..32`、`donor_idx >= 1`）
    10. `yoked_noise`: `derive_u32("S92-5:yoked_noise", seed, gen, slot, donor_idx)`
    11. `yoked_tabl`: `AM.rand_u64_stream(Int(derive_u32("S92-5:yoked_tabl", seed, gen, slot, donor_idx)), T_GEN)`
    12. `yoked_off`: `derive_u32("S92-5:yoked_off", seed, gen, slot)`（`off = Int(... % T_GEN)`、`gen ∈ 0..32`）
    13. `reeval_noise`: `derive_u32("S92-5:reeval_noise", seed, slot)`（全再評価条件共通）
    14. `reeval_tabl`: `AM.rand_u64_stream(Int(derive_u32("S92-5:reeval_tabl", seed, slot)), T_GEN)`（全再評価条件共通）
    15. `reeval_drop_nonrb`: `derive_u32("S92-5:reeval_drop_nonrb", seed)`（`REEVAL_DROP_NONRB` の非 `rb` 辺一様非復元除去）

---

## §2 世界の不変法則・14 ノード回路・`body_flag`・`U_65`・保守的 `KC` 課金・創始担体

- **物理定数（完全無変更）**: `core/matter.jl` 全定数（`W=24, H=24, THETA_EXIST=0.2, THETA_DIV=0.8, CAP=1.0, METAB=0.004, TURNOVER=0.02, BIND=0.25, EROSION=0.002`）、`spontaneous = false` 強制、`core/one_life.jl` の `U=0.02, MCOST=0.004, KC=0.002`。
- **世界側凍結定数**:
  - `K_CELLS = 3`, `K_REM_MIN = 4`, `P_EDGE = 1.0 / 128.0 = 2.0^-7` mu/辺, `CHILD_RESERVOIR = 300.0`, `BIGPREC = 2400`, `BODY_FLAG_THRESH = 0.65`, `EDGE_WEIGHT = 1`
  - `G_GENS = 32`（`g = 0..31`）, `LATE_START_GEN = 24`（`g = 24..31`）, `G_SMOKE = 4`, `T_GEN = 1000`, `DEPL_LEN = 400`, `N_POP = 12`, `N_REEVAL = 12`, `INIT_EDGES = 22`, `NU_48 = 48`, `NU_65 = 65`, `P_MUT = 0.40`（`P_DEL = 0.20, P_ADD = 0.20, P_NONE = 0.60`）。
- **14 固定ノード回路（`core/circuit.jl` 無改変 `Circuit` 構築）**:
  - `1..12`: `LabCore.newborn(false)` の `r1..r8, c1, c2, m1, m2` と完全同一。
  - `13`: `name = "rb", kind = 'R', feat = -1, theta = 0, patch = 0, initial = false`。
  - `14`: `name = "md", kind = 'M', feat = 0, theta = 1, patch = 5, initial = false`。
  - **辺重みおよび `q0` 付与則**: `U_65` のすべての有向辺 `(a, c)` は **`edges` の第 3 成分（重み）を `w = 1`（`(a, c, 1)`）に固定** する。`q0_rule(a, c) = (KIND14[a] == 'C' && KIND14[c] == 'C') ? 4 : 0`（`md` 入辺は常に `q0 = 0`）。
  - **配線空間 `U_65`**: 発点 `1..13`（`{r1..r8, c1, c2, m1, m2, rb}`）× 着点 `{9, 10, 11, 12, 14}`（`{c1, c2, m1, m2, md}`）＝ **65 有向辺** 昇順正規列。重複辺・着点 `∈ {1..8, 13}`（`R` 着点）・発点 `14`（`md` 発点）は即拒否。
  - **Gen 0 規則（案 W-1）**: 全 4 腕共通で **`U_48`（発点 `1..12` × 着点 `9..12`、`rb`/`md` 辺ゼロ）から一様 22 辺** をスロットごとに独立抽選（`standing_22`）。変異 `ADD` の候補集合のみ `U_65 \ parent_wires` へ開く。
- **`body_flag`（B-1 固定）および分裂ゲート `Ctl.may_divide`**:
  - `_live_s92_5`（`core/one_life.jl` の `_live` ソースコピー、in-place 高速化なし、`explore = true` を起動時・毎歩不変条件として assert）において、歩頭・`matter` 更新前・`step_s91b!` 呼び出し直前に、生細胞集合 `body = [i for i in eachindex(w.C) if w.C[i] != 0]` から **`min_B_pre = minimum(w.B[i] for i in body)`** を算出し、腕・モードに応じた入力ソース識別タグ `bf_source` 付きで `step_s91b!(...; body_flag = bf_step, draw = hx.draw, ...)` へ渡す：
    - `INTERO_LIVE_MUT`, `INTERO_LIVE_NOMUT`, `REEVAL_LIVE`, `REEVAL_FORCED_DIV`, `REEVAL_MD_RB_OFF`, `REEVAL_DROP_RB`, `REEVAL_DROP_NONRB`, `REEVAL_NO_DIV`, `REEVAL_NOMUT_REF`: `bf_source = :self_live`, `bf_step = (min_B_pre < 0.65)`（等号 `0.65` は `false`）
    - `INTERO_OFF_MUT`, `REEVAL_OFF`: `bf_source = :off_zero`, `bf_step = false`
    - `INTERO_YOKED_MUT`, `REEVAL_YOKED`: `bf_source = :yoked_donor`, `bf_step = yoked_flag_at_step(s)`
  - 死亡後（`life.dead == true` または `_empty_body(life)`）は検出のみで終了し `body_flag` は評価しない。
  - 分裂モード `div_mode ∈ {:normal, :forced_div, :no_div, :md_rb_off}` に応じ：
    - `:normal`: `allow_div = !circuit.active[14]`（厳密 1 歩遅延 `rb(t) → md(t+1)`、2 段経路は厳密 2 歩遅延 `rb(t) → c1(t+1) → md(t+2)`）
    - `:forced_div` (`REEVAL_FORCED_DIV`): `allow_div = true`
    - `:no_div` (`REEVAL_NO_DIV`): `allow_div = false`
    - `:md_rb_off` (`REEVAL_MD_RB_OFF`): `allow_div = !nw_no_rb[14]`
- **保守的 `KC` 課金（案 b'：タダ維持完全封鎖）**:
  - `_live_s92_5` の毎歩維持費算出において、`nk_active = count(k -> circuit.q[k] >= 1 || circuit.sg[k] >= 1, eachindex(circuit.q))` に **`n_md = count(e -> e[2] == 14, b.edges)`** を常時加算し、`nk = nk_active + n_md`、`cost = KC * nk` を全 4 腕同一規則で `w.B` から引き落として `port_give!` へ送る（`md` 入辺は `q = sg = 0` 不変ゆえ二重計上ゼロ、`core/circuit.jl` の `q`/`sg`/`stale`/減衰規則は無変更）。
- **創始代謝担体 `FOUNDER_PATCH_929501`**:
  - `FOUNDER_SEED = 929501`・`TAG_FOUNDER = "S92-5:founder_tabl"`・`env_stat`・NOMUT・`max_emits = 1` から生成した最初の実胞子（`step = 0`）の `(cell_rel, cell_B)` を固定使用。
  - **凍結期待正規 SHA-256（`dev_log.md` 実測確定値、TOML へ固定し `GS-4` で独立照合）**: `b6ba529a84f37473a91df148350d08ca1ed92f1ac518a0a0221be2c749c77fbc`。

---

## §3 事前検証・決済・発芽・条件付き独立 `YOKED`・独立再評価 8 条件＋副参照（`REEVAL_MD_RB_OFF` 含む）

### §3.1 事前検証・点変異・2400-bit 厳密決済・単一発芽（S92-4 §3.1–§3.2 継承、`U_65` 拡張）
- 全 4 腕統一の事前資格検証 **`C_req = (n < 65 ? (n, n + 1) : (65,))`** を変異抽選の前に実行（不成立時は `decision_calls = 0, rng_calls = 0, emit_seq` 不変, `Δ = 0`）。
- 1 回限り点変異 `draw_mutation_s92_5`（引き直し禁止、`NOMUT` は `op = :NONE, rng_calls = 0`、`MUT` は `P_DEL = 0.20, P_ADD = 0.20, P_NONE = 0.60`、`ADD` の補集合は **`U_65 \ parent_wires`** 昇順、境界不適用は `op = :NONE, rng_calls = 1`）。
- `billed_edges = max(n_parent, n_child)` の 2400-bit 厳密決済＋9 項目独立再計算関門 `verify_spore_settlement_s92_5!`。
- **有償計上と 0 円胞子・空バンクの区別**: `cum_spores`・`late_spores` へ算入するのは **`billed_edges >= 1`（実払 `> 0`）のみ**。後代 `g >= 1` で辺数 0 へ縮退した場合、`billed_edges == 0` の胞子は `bank_g` に入り次世代へ発芽し得るが、`late_spores`/`cum_spores` には算入せず `zero_cost_spores` へ別計上する（`GS-2` で 0 辺発芽の分離を単体検証）。一方 **Gen 0 は全個体が `INIT_EDGES = 22` 辺** のため `billed_edges = max(22, child_n) >= 21 >= 1` となり、Gen 0 に限り 0 円胞子は構造的に存在せず「Gen 0 有償胞子 0」と「`bank_0` 空（即絶滅）」は厳密同値である。
- 各 `(seed, arm)` 独立 `SporeRegistry`・単一発芽・世代厳密一致 `emitted_gen == target_gen - 1`・`_build_and_verify_germinated_life`（`U_65` 正規辺・14 ノード回路・2400-bit 保存則・`reservoir = 300.0`・`spontaneous = false`）。全 4 腕間で Gen 0 ダイジェスト完全一致を検証し、さらに Gen 0 の MUT 3 腕（`INTERO_LIVE_MUT`, `INTERO_OFF_MUT`, `INTERO_YOKED_MUT`）は `rb`/`md` 辺 0・MUT 鍵＆`transfer(seed, "MUT", 0)` 共有により `bank_0` と `g = 1` 発芽初期状態がビット一致することを `GS-4` で検証する。

### §3.2 条件付き独立 `INTERO_YOKED_MUT` ドナー列の厳密構成（事前生成・循環オフセット・3 系列監査）
- 共有環境スケジュール `(seed, g)`（`g ∈ 0..31` および再評価 `g = 32`）を条件として、各 `(seed, g, slot)`（`slot ∈ 1..12`）ごとに評価種子自身の LIVE ランを一切参照しない独立ドナー列 `donor_flags::Vector{Bool}`（長さ `T_GEN = 1000`）を事前生成する：
  - `donor_idx = 0`、現在ドナーなしから開始し、`s = 0 .. T_GEN - 1` を順に進める：
    1. 現在ドナーが未生成または `donor.dead || AM._empty_body(donor)` の場合、`donor_idx += 1`（`donor_idx <= T_GEN` を assert）とし、`FOUNDER_PATCH_929501`＋`U_48` 一様 22 辺（`yoked_wires(seed, g, slot, donor_idx)`）＋`yoked_noise(seed, g, slot, donor_idx)`＋新規 `TabL()`＋`yoked_tabl(seed, g, slot, donor_idx)` で新規ドナーを発芽させる（ドナー内部歩数 `t_d = 0`）。
    2. 歩頭で生細胞集合の `min_B_pre < 0.65` を算出し、`donor_flags[s + 1] = (min_B_pre < 0.65)` として記録する（死後 0 埋めゼロ）。
    3. 同一環境駆動 `gen_drive(seed, g, s)`・`ORACLE_BODY` 分裂制御（`allow_div = !(min_B_pre < 0.65)`）・`body_flag = false`（`U_48` ゆえ `rb`/`md` 辺なし）・`TabL` 歩固定乱数 `ru_d[t_d + 1]`・NOMUT 胞子決済あり（`LIVE` 個体と同一の身体/決済物理、registry 非登録）で 1 歩進め、`t_d += 1` とする。死亡歩は `_detect` を実行し、次歩 `s + 1` で新規ドナーへ継ぐ。
- 受け手 `(seed, g, slot)` が歩 `s ∈ 0..999` に受け取る `body_flag` は、受け手乱数と独立の一様循環オフセット `off = Int(derive_u32("S92-5:yoked_off", seed, g, slot) % T_GEN)` を用いた **`yoked_seq[s + 1] = donor_flags[(s + off) % T_GEN + 1]`** とする（ドナー生成元のメタデータ `donor_origin = (:yoked_donor, seed, g, slot)` を明示保持し、`LIVE` 腕由来のデータ混入を構造的に遮断する）。
- **必須 3 系列監査出力（分母・観測窓の完全固定）**:
  1. **循環前 1000 歩列**（`donor_flags[1..1000]`、全 1000 歩）：全体 ON 率・平均 ON 連長・供給/枯渇/回復区間別 ON 率・継ぎ回数（`donor_idx - 1` の平均/最大）。
  2. **循環後 1000 歩列**（`yoked_seq[1..1000]`、全 1000 歩）：全体 ON 率・平均 ON 連長・供給/枯渇/回復区間別 ON 率（受け手死亡に依存せず全区間分母正）。
  3. **受け手生存歩実読列**（受け手が生存して実際に歩頭で読んだ歩 `s` のみ）：全体・供給/枯渇/回復区間別 ON 率（区間分母 0 の場合は `NA`）。`INTERO_LIVE_MUT`（実読生存歩）との ON 率差は、**実読生存歩ベース（区間別・全体）および循環後 1000 歩ベース（区間別・全体）の双方** で必ず併記する。

### §3.3 独立再評価・機構アブレーション 8 条件＋記述副参照（`g = 32`, NOMUT, `N_REEVAL = 12`）
- **対象配線の選出**: 各評価系統 `seed`（`smoke` では `g_final = G_SMOKE - 1 = 3`、本番では `g_final = G_GENS - 1 = 31`）について、`INTERO_LIVE_MUT` の `g_final` 実発芽個体中の最頻配線 **`W_live_final`**（同数は正規昇順辺タプル列の辞書順最小、`N_{g_final} == 0` なら `nothing`）を選出。同様に記述副比較 `transgressive_gain` 用に `INTERO_LIVE_NOMUT` の **`W_nomut_final`** を選出する。
- **共通実行条件**: `W_live_final === nothing` なら主 8 条件すべて `paid_spores = 0, valid = true, missing_source = true, digest = "NONE"` とし全比較非勝。`W_live_final !== nothing` なら `FOUNDER_PATCH_929501` 発芽・`N_REEVAL = 12` 個体（`slot = 1..12`）・`T_GEN = 1000` 歩・NOMUT・環境 `gen_drive(seed, 32, s)`・共有乱数 `reeval_noise(seed, slot)` / `reeval_tabl(seed, slot)` で以下 **主 8 条件（`16 × 8 = 128` ラン；`smoke` `4 × 8 = 32` ラン）** を実行する：
  1. **`REEVAL_LIVE`**: 実 `body_flag(self)`、`div_mode = :normal`
  2. **`REEVAL_OFF`**: `body_flag ≡ false`、`div_mode = :normal`
  3. **`REEVAL_YOKED`**: 共有環境 `(seed, 32)` 条件付き独立ドナー列＋循環オフセット `yoked_off(seed, 32, slot)`、`div_mode = :normal`
  4. **`REEVAL_FORCED_DIV`**: 実 `body_flag(self)`、`div_mode = :forced_div`（`allow_div = true` 固定）
  5. **`REEVAL_MD_RB_OFF`（`rb ⇝ md` 回路伝播経路の単独反事実遮断、`div_mode = :md_rb_off`）**:
     - 主回路 `b_live` は `REEVAL_LIVE` と完全に同一に実 `body_flag(self)` を受けて `step_s91b!`（採餌・`onPatch`/`d`/`MCOST`/`KC`・学習状態 `q, sg, h, cOn, cOff, lastM`・`TabL` 更新・胞子決済）を 100% 駆動する（なお `adapter_aue_a_tabl_mem.jl:462-485` 実確認のとおり、`step_s91b!` の `TabL` 抽選は呼び出し回数消費ではなく歩番号固定の `ru[s + 1]` を渡す方式である）。
     - 並行して、反事実側で 14 ビット活性ベクトル `old_no_rb = copy(b.initial)` および前歩ベクトル `prev_no_rb = copy(b.initial)`（常に `old_no_rb[13] == false && prev_no_rb[13] == false`）を保持する。
     - 毎歩 `s` の `step_s91b!` 実行**前**に、**`st_pre = (q = copy(st.q), sg = copy(st.sg), h = copy(st.h), lastM = st.lastM === nothing ? nothing : copy(st.lastM), t = st.t)` および更新前の `pred_pre = deepcopy(pred)` を値保存** する。
     - `step_s91b!` 実行後に得た外界・時計受容器出力 `nw_live[1..8]` と上記 `st_pre`・`pred_pre` を用いて、`core/circuit.jl:122-170` および `step_s91b!` の `draw` 規則と同一の計算で `nw_no_rb` を算出する：
       - `onset_no_rb[u] = (b.kind[u] == 'R') && (u != 13) && old_no_rb[u] && !prev_no_rb[u]`
       - `stale_no_rb[u]` は `st_pre` の `q, sg, lastM`（`ct = :bin3, explore = true, memory = true`）のみから算出。
       - `old_no_rb[a]` と `st_pre` から `total_no_rb, conf_no_rb, habit_no_rb` および **`drove_no_rb`**（`:128-135`）を算出。
       - `nw_no_rb[1..8] = nw_live[1..8]`、`nw_no_rb[13] = false`（固定）、`u ∈ {9,10,11,12,14}` は `total_no_rb[u] >= b.theta[u]`。
       - **`core_gate = true`（`:142-146`）**: `b.kind[u] == 'M' && (b.patch[u] <= 2 || b.patch[u] == 4) && nw_no_rb[u]` に対し `any(k -> drove_no_rb[k] && b.kind[b.edges[k][1]] == 'C', b.ins[u])` でなければ `nw_no_rb[u] = false`（`md` は `patch == 5` ゆえ非対象）。
       - **`cand_no_rb` 競合解決（`:151-170` ＋ `step_s91b!` `draw`）**: `length(cand_no_rb) > 1` の場合、`rank(cand_no_rb)` の `pv`（`:159`）には **`old_no_rb`** を使用し、`idle_first`（`st_pre.lastM` 使用）に続き、**更新前値保存 `pred_pre`・歩固定 `ru[s + 1]`・`old_no_rb`・`exp_step = s`** を渡して読み取り専用に `TabL` 勝者決定を適用（`pred_pre` は破棄、主回路 `pred` へ一切影響させない）、勝者以外の `nw_no_rb[m]` を `false` にする。
     - 次歩用に `prev_no_rb = old_no_rb; old_no_rb = nw_no_rb` を更新し、**分裂ゲート `may_divide` だけ** を **`allow_div = !nw_no_rb[14]`** で決定する。
     - **数学的性質・主張射程**: `rb` から `md` への回路伝播経路（`cand` 競合経由含む）がない配線（例：`{rb → m1, clock3 → md}`）では毎歩 `nw_no_rb[14] === nw_live[14]` が恒等成立し、`REEVAL_LIVE == REEVAL_MD_RB_OFF`（差厳密 0・ビット一致）となる。`E3d` の主張射程は「`rb ⇝ md` の回路伝播経路経由の分裂抑制利得」に限定する（`q`/`sg` 変化経由の成分は遮断対象外）。
  6. **`REEVAL_DROP_RB`**（副診断・主ゲート外）: `W_live_final` から `e[1] == 13`（`rb` 発点辺）を全除去した配線（`k_rb == 0` なら `W_live_final` と同一のため非勝）。
  7. **`REEVAL_DROP_NONRB`**（副診断・主ゲート外）: `W_live_final` から `e[1] != 13` の辺を `min(k_rb, n_nonrb)` 本だけ `derive_u32("S92-5:reeval_drop_nonrb", seed)` で一様非復元除去した配線（`k_rb == 0` なら非勝；`n_nonrb < k_rb` 件数は別記）。
  8. **`REEVAL_NO_DIV`**（記述参照対照・一本化・主ゲート外）: `W_live_final` 上で `div_mode = :no_div`（`allow_div = false` 固定）。有償胞子数に加え、枯渇最終歩生存個体数・1000 歩生存個体数・総生存歩数を必ず併記する。
- **記述副比較 `transgressive_gain` 用別枠再評価（`REEVAL_NOMUT_REF`、16 ラン［`smoke` 4 ラン］、主 8 条件 128 ランの外、主ゲート外）**:
  - 各系統の `W_nomut_final` を `REEVAL_LIVE` と同一条件（`g = 32`, NOMUT, `N_REEVAL = 12`, `reeval_noise`/`reeval_tabl`, `div_mode = :normal`）で単独再評価する（全 16 ラン valid/finite・外部資本台帳一致を検証し、代表 2 系統 `925001, 925002` の `2/16` ランも単スレッド逆順決定性対象へ含める＝再評価決定性合計 **`18/144` ラン**）。
  - `Δ_transgressive(seed) = reeval(W_live_final, REEVAL_LIVE) - reeval(W_nomut_final, REEVAL_NOMUT_REF)` の勝敗判定は S92-4 §3.3 の 4 ケース欠損規則を完全継承する：双方生存は `> 0` 勝ち、`W_live_final` のみ欠損は非勝、`W_nomut_final` のみ欠損は `reeval(W_live_final) > 0` で勝ち（該当件数 `nomut_extinct_wins` 別記）、双方欠損は非勝。

---

## §4 4 腕構成・バッチ継代・負対照 32 小事例・関門 `GS-1..GS-7`

### §4.1 4 腕構成とバッチ継代（`G = 32`, `T_GEN = 1000`, `N_POP = 12`）
- 腕集合：`["INTERO_LIVE_MUT", "INTERO_OFF_MUT", "INTERO_YOKED_MUT", "INTERO_LIVE_NOMUT"]`（計 16 系統 × 4 腕 ＝ **64 系統ラン**）。
- 各世代 `g = 0..31` で `slot = 1..N_g` が `T_GEN = 1000` 歩走り、全決済胞子 `spore_id = (g, slot, emit_seq)` を昇順ソートして `bank_g` を形成。`g = 0..30` 終了時に空なら絶滅（吸収状態、残余世代 0 計上）、非空なら `transfer` 鍵で一様非復元抽出して `k_next = min(12, length(bank_g))` 個を `g + 1` へ単一発芽。外部資本台帳 `ext_capital_total == germinated_total * 300.0` を全 64 系統ラン＋全 144 再評価ラン（主 128 ＋副参照 16）で厳密照合。

### §4.2 負対照 32 小事例（`neg_controls.jl`、テスト種子 `929501..929504` のみ）
- S92-4 §4.2 の 21 小事例（`NC-E1a..NC-E6d`）全継承 ＋ S92-5 固有 **11 小事例（`NC-I1..NC-I11`）** ＝ **計 32 小事例**。`out/neg_controls.out` へ各 ID ちょうど 1 行＋正当 `script_sha256` 1 行を出力：
  - `NC-I1`: `INTERO_OFF_MUT` で `body_flag = true` または `bf_source !== :off_zero` 混入 → 拒否
  - `NC-I2`: `INTERO_YOKED_MUT` で自個体の `body_flag` リーク（値偶然一致に依らず、入力ソース識別ガード `bf_source === :yoked_donor` 違反または自個体 `self_live` 参照注入）→ 拒否
  - `NC-I3`: `INTERO_YOKED_MUT` で同一種子・同一腕（`INTERO_LIVE_MUT`）記録を参照（ドナー起源メタデータ `donor_origin_arm == "YOKED_DONOR"` 違反注入）→ 拒否
  - `NC-I4`: `body_flag` を `matter` 更新後の未来状態から算出（因果順序違反）→ 拒否
  - `NC-I5`: **通常ゲートモード（`div_mode === :normal`）限定** で、`md` 非発火（`active[14] == false`）なのに `allow_div = false` を発動（正当な `REEVAL_NO_DIV` の `:no_div` は誤拒否しない）→ 拒否
  - `NC-I6`: **同一歩頭状態（同一 `OneLife`・同一 `gd`・同一 `ru`）かつ `step!(w, ...)` 分裂処理前** において、`md` 発火有無のみ異なる 1 歩の即時副作用（`acting`, `d`, `MCOST`, `q`, `sg`, 毎歩維持費 `kc`）に差が生じる構成（正当な分裂後の身体差は誤拒否しない）→ 拒否
  - `NC-I7`: `U_65` 外の辺（`rb` 着点辺 `(a, 13)` または `md` 発点辺 `(14, c)`）を受理 → 拒否
  - `NC-I8`: `md` 入辺の毎歩 `KC` 課金を免除（タダ維持）→ 拒否
  - `NC-I9`: 同一配線に対し `md` 入辺の毎歩固定課金増分 `KC * n_md` または胞子決済費 `P_EDGE * billed_edges` が腕間で不一致、あるいは同一配線・同一 `(q, sg)` 状態で総維持費が腕間で不一致 → 拒否
  - `NC-I10`: `explore = false` で `md` 経路がサイレント無効化される構成を受理 → 拒否
  - `NC-I11`: **ペア検証**：(a) `rb ⇝ md` 経路のない反例配線 `{rb → m1, clock3 → md}` で `REEVAL_LIVE` と `REEVAL_MD_RB_OFF` に差が生じる構成を拒否、**かつ** (b) 常に `LIVE` を返す短絡誤実装（`nw_no_rb[14] := nw_live[14]`）が、2 段経路正例 `{rb → c1, c1 → md}`（`rb` 発火あり）において遮断失敗として確実に拒否されることを両方確認（どちらか一方でも誤受理なら失格）

### §4.3 関門 `GS-1..GS-7`（出典：S92-4 §4.3 完全継承＋S92-5 拡張、`smoke`：テスト種子 `929501..929504` のみ）
- **`GS-1`〜`GS-2`**: S92-4 §4.3 継承（連結 3 セル片・橋セル非切断・0 ビット移植・`EMPTY_0` Gen 0 全滅健全性・事前 `C_req`［`n < 65 ? (n, n+1) : (65,)`］＆`port` 境界・凍結鍵再現＆対称差・2400-bit 独立検算・正例決済 `>= 1`）＋ `md` 入辺の毎歩 `KC * n_md` 課金＆二重計上ゼロ検証 ＋ 単発入力 `rb(t) → md(t+1)` 厳密 1 歩遅延検証 ＋ **0 辺発芽個体での `zero_cost_spores` 分離と `late_spores` 有償限定単体検証**。
- **`GS-3`**: S92-4 §4.3 継承 ＋ 主 8 条件＋副参照 `REEVAL_NOMUT_REF` の決定性・NOMUT 不変・欠損処理 ＋ (a) `step_s91b!` 後に `circuit.active == nw` 確認、(b) `pred` 更新前後で同一 `ru[s+1]` に対する `cand_no_rb` 勝者が逆転する単体試験で値保存 `pred_pre` が更新前勝者を選ぶ確認、(c) 反例配線 `{rb → m1, clock3 → md}` での `REEVAL_LIVE === REEVAL_MD_RB_OFF` ビット一致、(d) **2 段経路 `{rb → c1, c1 → md}` の 2 歩遅延（`rb(t) → c1(t+1) → md(t+2)`）** における `LIVE`（`c1(t+1)=true, md(t+2)=true`）vs `MD_RB_OFF`（`c1(t+1)=false, md(t+2)=false`）の厳密期待値一致。
- **`GS-4`**: S92-4 §4.3 継承 ＋ `FOUNDER_PATCH_929501` 正規 SHA-256 凍結定数 `b6ba529a...` 独立一致 ＋ Gen 0 4 腕完全一致（`U_48` 22 辺、`rb`/`md` 辺 0） ＋ **Gen 0 MUT 3 腕（`LIVE_MUT`, `OFF_MUT`, `YOKED_MUT`）の `bank_0` および `g = 1` 発芽初期状態ビット一致 assert**。
- **`GS-5`**: 全 20 系統（評価 16 ＋ テスト 4）で `shift_stat(seed, 0..32)` が 33/33 相異なり `g = 32` 最小環状距離 `>= 16`、`t_depl_start(seed, 0..32) ∈ 250..450`、`shift_depl(seed, 0..32) ∈ 0..199` 全腕共有、訓練世代との `depl_start`/`depl_phase`/同時重複件数出力、さらにドナー生成の独立性＆継ぎ回数有限（`donor_idx <= T_GEN`）＆死後 0 埋めゼロを検証。
- **`GS-6`（決定性＆速度実測・完全環境指紋による再利用契約）**:
  - `smoke` 実行時：テスト 4 系統（`929501..929504`）× 全 4 腕の短縮 **`G_SMOKE = 4, T_GEN = 1000, N_POP = 12`**、および **`g_final = G_SMOKE - 1 = 3` の優勢配線に対する主 8 条件＋副参照 `REEVAL_NOMUT_REF` 再評価（再評価環境は本番同一 `g = 32`）** を `-t 12` と `-t 1` 逆順実サブプロセスで走らせ、全 16 系統ラン＋全 36 再評価ラン＋ドナー列ダイジェストの 100% ビット一致を検証し、`out/smoke.out` と `out/smoke.fingerprint`（全 12 実行時依存ファイル SHA 含む）を書き出す。
  - `run` での再利用条件および `GS-7` 内での再利用拒否自己検証（`[unchanged_refs]` 1 桁改変による `E0` 失格テスト含む）は S92-4 §4.3 完全継承。
- **`GS-7`**: S92-4 §4.3 継承（例外保護・隔離コピー CLI 実起動テスト・`script_sha256` 厳密 1 行一致・32 NC ID 厳密揃い・評価/余白/テスト/予備/既消費/未使用主列種子の交差 0・`NA`/`isfinite` 検証・`GS-6` 再利用拒否自己検証・`[unchanged_refs]` 1 桁改変拒否テスト）。

---

## §5 集計指標・事前予測（`E0`〜`E3d`）・6 区分進行ゲート

### §5.1 必須報告指標（全 4 腕・世代推移 `g = 0..31`・各フェーズ個別計時）
1. **主指標・副指標**: 後期 8 世代 `late_spores (g = 24..31)`・全 32 世代 `cum_spores`・`zero_cost_spores`・ペア比較勝数（`E2a`, `E2b`, `E2c`；Holm `13/16` 参考併記）。**「後期逆転（late reversal）」注記発火規則（仕様・TOML 完全一致）**: `E2a`, `E2b`, `E2c` の各比較ごとに独立に判定し、**当該比較で `late_spores` が `>= 12/16` 勝（通過）かつ `median(Δ_cum) <= 0` のとき必須明記** する。
2. **機構再評価 8 条件＋記述副参照（`g = 32`, `N_REEVAL = 12`）**: `E3a..E3d` の各勝数・中央値差、副診断 `DROP_RB`/`DROP_NONRB`、`transgressive_gain`（`W_live_final` vs `W_nomut_final`、4 ケース欠損規則・`nomut_extinct_wins` 別記）、および参照対照 `REEVAL_NO_DIV`（有償胞子数・枯渇最終歩生存個体数・1000 歩生存個体数・総生存歩数）。
3. **経路別占有率・実効分裂抑制率・3 段階出現率検出力監査**:
   - 分母＝**分裂可能細胞が 1 個以上存在する歩 `any(w.C[i] != 0 && w.B[i] >= THETA_DIV)`** とした実効分裂抑制率（全体および供給期/枯渇期/回復期別、経路別：`rb → md` 直接辺、`rb → C → md` 2 段経路、`rb ⇝ md` 有向経路、外界受容器 `r1..r8 → md`、`clock3 → md`、`C → md`）。
   - **3 段階出現率・検出力監査**: `rb → md` 直接辺および `rb ⇝ md` 有向経路について、**(a) 全世代を通じた適格 `ADD` 変異出現回数（理論期待値＝未接続な各適格変異抽選に対する `0.20 / (65 - n)` の総和；`n = 22`・12 発芽×31 継代の近似基準値 `≈ 1.73` 回/系統）、(b) 次世代へ継代・発芽した個体数、(c) 最終世代 `g = 31` での保有系統数 `/16`** を分離集計する。
   - **1 ビット `rb` 反転診断（代表歩選定規則の凍結）**: `W_live_final` の `REEVAL_LIVE`（`slot = 1..12` 昇順）の生存軌跡において、**歩頭で `body_flag == false` かつ分裂可能細胞が存在する歩（`any(w.C[i] != 0 && w.B[i] >= THETA_DIV)`）** のうち、各スロットから時間順（`s` 昇順）で最初の最大 5 歩（系統あたり最大 60 歩；該当 0 歩なら `NA`）を代表歩頭状態とする。各代表歩頭から同一状態・外界入力・時計・ノイズ・`TabL` のまま `body_flag` のみ `false → true` 反転させ、直接辺は翌歩 `t+1`、間接路は `t+1..t+3` の `md` 発火差と実分裂回数差を計測・報告する。
4. **`YOKED` 3 系列監査**: §3.2 定義の (1) 循環前 1000 歩列、(2) 循環後 1000 歩列、(3) 受け手生存歩実読列（区間分母 0 は `NA`）について ON 率・平均連長・区間別 ON 率・継ぎ回数および `LIVE` との ON 率差（実読ベース＆循環後 1000 歩ベース双方）を報告。
5. **基本進化統計**: 絶滅率・初回絶滅世代、`L_growth`、平均辺数・コピー費・実払 `KC`（うち `KC * n_md` 分離）、ユニーク配線数、`novel_wireset_share`、変異子/非変異子胞子比、外部資本台帳、各フェーズ所要時間（ドナー生成・64 系統ラン・144 再評価・代表決定性監査・合計）。

### §5.2 事前予測（`predictions.toml` 凍結対象・事前予想ラベル明記）
- **`E0`（全関門・32 NC・完全性・決定性；予想 `HIT`）**: 凍結ファイル・`[unchanged_refs]` 12 ファイル一致、`GS-1..GS-7` 全 PASS、32 NC 各ちょうど 1 回拒否確認、64/64 系統ラン＋144/144 再評価ラン（主 128 ＋副参照 16）valid/finite・外部資本台帳一致・Gen 0 4 腕一致（MUT 3 腕 `bank_0` 一致）、かつ代表 2 種子（`925001, 925002`）の **`8/64` 系統ラン＋`18/144` 再評価ラン（主 16 ＋副参照 2）** が単スレッド逆順で完全ビット一致。
- **`E1`（Gen 0 健全性；予想 `HIT`）**: `INTERO_LIVE_MUT` で Gen 0 有償胞子 0（＝`bank_0` 空・即絶滅）系統数が **`<= 5/16`**。
- **`E2a`（主仮説 A・対 `OFF`；予想 `HIT`）**: 後期 `late_spores (g = 24..31)` で `INTERO_LIVE_MUT > INTERO_OFF_MUT` が **`>= 12/16` 勝**（同値・双方絶滅は非勝；片側 $p = 0.0384$、Holm `13/16` 参考併記）。
- **`E2b`（主仮説 B・対 `YOKED`；予想 `HIT`）**: 後期 `late_spores (g = 24..31)` で `INTERO_LIVE_MUT > INTERO_YOKED_MUT` が **`>= 12/16` 勝**。
- **`E2c`（主仮説 C・対 `NOMUT`；予想 `HIT`）**: 後期 `late_spores (g = 24..31)` で `INTERO_LIVE_MUT > INTERO_LIVE_NOMUT` が **`>= 12/16` 勝**。
- **`E3a`（機構再評価 A・対 `OFF`；予想 `HIT`）**: `g = 32` で `REEVAL_LIVE > REEVAL_OFF` が **`>= 12/16` 勝**。
- **`E3b`（機構再評価 B・対 `YOKED`；予想 `HIT`）**: `g = 32` で `REEVAL_LIVE > REEVAL_YOKED` が **`>= 12/16` 勝**。
- **`E3c`（機構再評価 C・対 `FORCED_DIV`；予想 `HIT`）**: `g = 32` で `REEVAL_LIVE > REEVAL_FORCED_DIV` が **`>= 12/16` 勝**。
- **`E3d`（機構再評価 D・対 `MD_RB_OFF`；予想 `HIT`）**: `g = 32` で `REEVAL_LIVE > REEVAL_MD_RB_OFF` が **`>= 12/16` 勝**。
- **事前検出力・物理トレードオフ不確実性の誠実開示**: (1) `dev_log.md` は両端固定方策（`ALWAYS_DIVIDE` 供給期 22–90 胞子・枯渇全滅 vs `ALWAYS_NO_DIVIDE` 生存 2–8・胞子 0）の確認に留まり、`ORACLE_BODY` 非実行規律（承認 #94 `S92-5-2`）により、条件付き分裂抑制が回復期の追加繁殖で `ALWAYS_DIVIDE`/`NOMUT` の総胞子数を上回るかは事前未測定の真の実験仮説である。(2) `p_mut = 0.40`・`U_65` 下での `rb → md` 直接辺の近似基準試行回数は `≈ 1.73` 回/系統（`n = 22` 基準、実測は各適格抽選 `0.20/(65-n)` 和で監査）である。事前予想ゲートは `STAGE5_INTERO_PASS` として凍結するが、`MISS`・`STAGE5_PARTIAL_HOLD`・`HOLD_NO_INTERO_GAIN` に終わった場合も事後書き換えなく忠実に報告する。

### §5.3 段階 5 進行ゲート（6 区分・厳密優先順・仕様/TOML 完全一致）
1. **`STOP_REDESIGN`**: 正当 `script_sha256` 下で 32 小事例（`NC-E1a..NC-E6d` ＋ `NC-I1..NC-I11`）の 1 件以上が誤受理（`ACCEPTED_UNEXPECTEDLY`）。
2. **`INVALID`**: 誤受理は確認されていないが、`E0` 要件のいずれかが未達または判定不能。
3. **`HOLD_GEN0_COLLAPSE`**: `E0` 通過だが `E1` 未達（`INTERO_LIVE_MUT` で Gen 0 即絶滅系統が `>= 6/16`）。
4. **`STAGE5_INTERO_PASS`**: `E0`・`E1` 通過、`E2a ∧ E2b ∧ E2c` 全成立（各 `>= 12/16` 勝）、**かつ** `E3a ∧ E3b ∧ E3c ∧ E3d` 全成立（各 `>= 12/16` 勝）。
5. **`STAGE5_PARTIAL_HOLD`**: `E0`・`E1` 通過、`E2a ∧ E2b ∧ E2c` は全成立だが `E3a..E3d` の 1 件以上が未達（必須出力：`partial_label`［`E3a ∧ E3b ∧ E3c` 成立・`E3d` 未達時は **`COUPLED_UNSEPARATED`**、それ以外は **`E3_INCOMPLETE`**］および未達項目一覧 **`e3_missing`**）。
6. **`HOLD_NO_INTERO_GAIN`**: 上記以外（`E0`・`E1` 通過だが `E2a/E2b/E2c` の 1 件以上が `< 12/16`；成立した成分を記述ラベル **`e2_passed_components`** として列挙）。
