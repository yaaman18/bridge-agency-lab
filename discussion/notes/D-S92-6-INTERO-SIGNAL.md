# D-S92-6-INTERO-SIGNAL（r1・3 者 D-round 2 往復合意確定版）: 段階 6 — 自由物質内受容 `mean_A_pre` × 早期枯渇 3 相環境での de novo 内受容進化 ＋ 共通土台モジュール化

- **作成・改訂**:
  - **r0**（2026-12-04、`neon-lab` 初稿）
  - **r1**（2026-12-04、Round 1 統合：`claude-lab`［`.claude-turns/20261204-214323-medium.json`］・`codex-lab`［`.codex-turns/20261204-214321-medium.jsonl`］の全指摘を統合）：
    1. **P1（`mean_A_pre < 0.09` の由来開示・個体生細胞限定・YOKED 統一）**: `core/matter.jl` の物理法則定数は完全無変更だが、受容器 `rb` の閾値 `THETA_A = 0.09` は既消費 S92-5 テスト種子 `929501..929504` の事後診断に由来する新規実験定数（仮定として由来付き凍結）であることを明記。`mean_A_pre` の平均範囲は **個体自身の生細胞サイト集合 `body = {i | w.C[i] != 0}` 上のみ**（世界全 576 サイトの平均ではない）と一義化。`INTERO_YOKED_MUT` のドナー制御も同じ `!(mean_A_pre < 0.09)`（厳密不等号）へ統一。新規評価種子での供給期/枯渇期 ON 率差 `< 0.15` 時は信号分離不足として診断明記。
    2. **P2（重複枯渇窓 `200..299` の射程限定 ＋ 記述参照 `REEVAL_TIME_GATE`）**: `ts ∈ 100..200, depl = 200` の全日程で歩 `200..299`（100 歩）は必ず枯渇期となるため、「固定時刻予測を完全封鎖」とは主張せず、主張射程を **「開始時刻が `100..200` で変動する環境での内受容利得（重複枯渇窓 `200..299` の存在を明示）」** へ限定。独立再評価の記述参照枠（主ゲート外）へ固定時刻時計ベンチマーク **`REEVAL_TIME_GATE`**（`ts` 分布中央値 `150` 固定：`150 <= s <= 349` で `allow_div = false`）を追加し、`REEVAL_LIVE` との相対位置づけを併記する。
    3. **P3（規模・`p_mut = 0.40`・IUT＋4 機構関門）**: 両者 `ACCEPT` により S92-5 構成（16 評価系統 `926001..926016` × 4 腕、`G = 32, T_GEN = 1000, N_POP = 12`、`p_mut = 0.40`、`U_65`・案 W-1・保守的 `KC`、`E2a..E2c` 各 `>= 12/16` ＋ `E3a..E3d` 各 `>= 12/16`）を完全継承。
    4. **P4（共通土台モジュール `experiments/s92_common/` の切り出し境界と 4 段階凍結順序）**: S 段凍結（仕様・予測・既存 12 `[unchanged_refs]`・切り出し境界契約を `freeze-s92-6.txt` 厳密 2 行へ凍結）→ I 段で `experiments/s92_common/{spore_bed_common.jl, nc_common.jl}` を初回実装し SHA を `out/common_sha.txt`・`smoke.fingerprint`・`neg_controls.out` の `script_sha256` 行へ記録 → 回帰関門（既存 21 NC 全拒否＋S92-5 既消費テスト種子 `929501`・S92-5 旧条件で無変更 `s92_5_run.jl` の `smoke.out` ダイジェストと 100% ビット一致；1 ビットでもズレれば採用中止）→ `S92-6` 独立 I-R 通過後の SHA を `experiments/freeze-s92-common.txt` へ固定し `S92-7` 以降の `[unchanged_refs]`（12 → 14 ファイル）へ組み込む。
    5. **P5（バイアスフリー事前健全性確認：`929601..929604` 固定 2 方策のみ）**: 保守的バイアス遮断（`codex-lab` P5 採択・S92-5 踏襲）により、新規テスト種子 `929601..929604` では `ALWAYS_DIVIDE` と `ALWAYS_NO_DIVIDE` の固定 2 方策のみを 1 回限り実行（`PHASE_ORACLE`・`ORACLE_BODY`・変異腕は非実行）。中止条件は事前 SHA 記録済みの 2 点（①`ALWAYS_DIVIDE` Gen 0 有償胞子 0 が `>= 2/4` 系統または全方策 0、②同一種子内で供給期有償胞子 `DIV > NODIV` かつ枯渇最終歩 `s = t_depl_start + 199` 終了時点の生存個体数 `NODIV > DIV` の両成立が `0/4`）に厳密限定（相別 ON 率は採否に使わず診断記録のみ）。
  - **Round 2 最終収束（2026-12-04、`claude-lab`［`.claude-turns/20261204-215012-low.json`］・`codex-lab`［`.codex-turns/20261204-215011-low.jsonl`］両者 `ALL ACCEPT`・`BLOCK 0`）**: `claude-lab` の 1 行補足（`body = ∅` 時の 0 除算禁止・死後非評価および YOKED ドナー側の即次ドナー継ぎ）を §2.1 へ追記し確定。
- **位置づけ**: `main` ブランチ（純粋進化ライン）の `S92-5`（`HOLD_NO_INTERO_GAIN`）を受け、ユーザー選択（案 A＋共通土台モジュール化承認）に基づき起草する次段実験（**`S92-6`**）。
- **状態**: **3 者 D-round 2 往復合意完了（`ALL ACCEPT`・`BLOCK 0`、承認票 `S92-6-1`〜`S92-6-5` ユーザー判断待ち；未承認・未凍結・未実装）**。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、過去凍結物（`experiments/freeze-s90..s92-5.txt` 計 9 ファイル 19 件）、過去実験ディレクトリ（`s92_0..s92_5` 等）、未使用主列種子（`1600–1617`, `2860–2899`）、既消費種子（S92-0〜S92-5）は 1 バイトも変更・再利用しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いと射程（非誇張規律・S92-5 事後診断根拠）

- **S92-5 事後診断の確認事実（`core/matter.jl` 精読 ＋ 既消費テスト種子 `929501..929504` のみ）**:
  1. `core/matter.jl:120` により分裂は `B[i] -> B[i]/2` を起こすため、`B` ベースの指標（`min_B`, `mean_B`）は分裂と枯渇を混同する（分裂候補歩 `maxB >= 0.72` で供給期 `meanB` `0.621` vs 枯渇期 `0.633`）。
  2. `w.A[i]`（生細胞サイト上の自由物質）は `core/one_life.jl:65` で採餌収穫を受け取り分裂では分割されないため、分裂候補歩で供給期 `0.0936` vs 枯渇期 `0.0752` と明確分離する。
  3. S92-5 環境（`ts=250..450, depl=400`）では理想 `PHASE_ORACLE` すら `+5.5%`（`198 → 209`）しか headroom がなかったのに対し、早期枯渇 1 周期＋長い回復期（`ts=100..200, depl=200, T=1000`）では `ALWAYS_DIVIDE 107` に対し `PHASE_ORACLE 176 (+64.5%)`、`mean_A_pre < 0.09` が `146 (+36.4%)`（回復期胞子 `19 → 70` の 3.7 倍、ON 率 供給 `0.62` / 枯渇 `0.94`）を示した。
- **本実験が問うこと**:
  - 外付け適応度ゼロ・`core/matter.jl` 物理法則定数無変更のもとで、個体生細胞上の自由物質平均 `mean_A_pre < 0.09`（由来付き凍結実験定数）と開始時刻変動型 3 相環境（`ts ∈ 100..200, depl = 200, T = 1000`）において、点変異 `p_mut = 0.40` から **`rb ⇝ md` 回路伝播経路経由の分裂抑制が de novo 進化し、`E2a ∧ E2b ∧ E2c`（各 `>= 12/16`）および 4 機構関門 `E3a ∧ E3b ∧ E3c ∧ E3d`（`REEVAL_MD_RB_OFF` 含む、各 `>= 12/16`）を通過するか**。
- **本実験が問わないこと（射程限定）**:
  - `ts ∈ 100..200, depl = 200` では歩 `200..299` が全日程で必ず枯渇するため、「固定時刻予測を完全封鎖した環境」とは主張せず、「開始時刻が `100..200` で変動する環境での内受容利得」に射程を限定する（併せて固定時刻外部時計参照 `REEVAL_TIME_GATE` との比較を記述報告する）。
  - `E3b` (`REEVAL_LIVE > REEVAL_YOKED`) が `< 12/16` なら自己の身体信号を使う利得は支持しない。`E3d` が `< 12/16` なら `rb ⇝ md` 回路伝播経路経由の分裂抑制利得は主張しない（`COUPLED_UNSEPARATED`）。`phenomenal_claim = :not_certified` 固定。

---

## §1 新規未使用種子（衝突 0 確認済み）
- リポジトリ全 `.jl`/`.toml`/`.md`/`.txt`（`out/` 除く）で **`COLLISION_ZERO`** 確認済み：
  - **本番評価用（16 系統、1 回限り消費し再利用禁止）**: `926001..926016`（代表決定性 `926001, 926002`）
  - **評価余白（未使用温存）**: `926017..926024`
  - **S92-6 内開発・テスト・創始担体用（再利用禁止）**: `929601..929604`（創始担体 `FOUNDER_PATCH_929601`）
  - **予備テスト種子（未使用温存）**: `929605..929608`

---

## §2 確定設計仕様（r1）

### §2.1 内受容信号 `mean_A_pre < 0.09`・14 ノード・`U_65`・保守的 `KC` 課金
- **内受容信号（A-1 固定）**: 毎歩の `matter` 更新前（歩頭・`step_s91b!` 呼出前）に、**個体自身の生細胞サイト集合 `body = {i | w.C[i] != 0}` 上のみ** の自由物質平均 **`mean_A_pre = sum(w.A[i] for i in body) / length(body)`** を算出し、**`body_flag = (mean_A_pre < 0.09)`**（等号 `0.09` は `false`）とする。`life.dead || isempty(body)`（`body = ∅`）の場合は `mean_A_pre` を評価せず（0 除算禁止・`allow_div` 不適用）`_detect` のみで終了し、`YOKED` ドナー生成側でも空身体時は直ちに次ドナー（3 細胞非空）へ継ぐ。
  - **由来明記**: `core/matter.jl` の物理法則定数は完全無変更。閾値 `THETA_A = 0.09` は既消費 S92-5 テスト種子 `929501..929504` の事後診断から選定した新規実験定数として仕様・TOML へ由来付き凍結する（新規テスト種子 `929601..929604`・評価種子 `926001..926016` とは完全独立）。
  - 診断反証条件：本番評価種子 `926001..926016` の `INTERO_LIVE_MUT` で供給期と枯渇期の ON 率差が `< 0.15` に留まった場合は「新評価種子で十分な相分離が得られなかった」と明示報告する。
- **14 ノード・`U_65`・保守的 `KC` 課金**: S92-5 完全継承（`rb=13 [feat=-1]`, `md=14 [patch=5, theta=1, q0=0]`、全辺重み `w = 1`、Gen 0 は全 4 腕共通 `U_48` 一様 22 辺、変異 `ADD` のみ `U_65` 開放、`C_req(n < 65 ? (n,n+1) : (65,))`、毎歩 `nk = nk_active + n_md` 課金、`explore = true` assert）。

### §2.2 早期枯渇 3 相環境スケジュール（既存 `env_stat`/`env_depl` のみ）
- 各 `(seed, g)`（`g ∈ 0..32`）で全 4 腕・全再評価条件が完全共有する 3 相環境（0 始まり歩 `s ∈ 0..999`）：
  - `t_depl_start(seed, g) = 100 + Int(derive_u32("S92-6:depl_start", seed, g) % 101)`（`100..200` の一様整数；全日程で歩 `200..299` が枯渇重複窓になる点を明示）
  - 供給期：`s ∈ 0 .. (t_depl_start - 1)`（長さ `100..200` 歩）→ `AM.env_drive(:env_stat, s + shift_stat(seed, g))`
  - 枯渇期：`s ∈ t_depl_start .. (t_depl_start + 199)`（長さ固定 `DEPL_LEN = 200` 歩＝`env_depl` 厳密 1 周期）→ `AM.env_drive(:env_depl, (s - t_depl_start) + shift_depl(seed, g))`
  - 回復期：`s ∈ (t_depl_start + 200) .. 999`（長さ `600..700` 歩）→ `AM.env_drive(:env_stat, s + shift_stat(seed, g))`
  - `shift_stat(seed, g) = ((seed - 926000) * 173 + g * 271) % 999 + 1`（`1..999`、全 20 系統で 33/33 全異＆`g=32` 最小環状距離 `>= 16`）、`shift_depl(seed, g) = Int(derive_u32("S92-6:depl_phase", seed, g) % 200)`（`0..199`）。

### §2.3 4 腕・`p_mut = 0.40`・条件付き独立 `YOKED`・IUT＋4 機構関門＋記述参照 `REEVAL_TIME_GATE`
- **4 腕（16 評価系統 `926001..926016` × 4 腕 ＝ 64 系統ラン、`G = 32, T_GEN = 1000, N_POP = 12`, `p_mut = 0.40`）**:
  - `INTERO_LIVE_MUT`, `INTERO_OFF_MUT`, `INTERO_YOKED_MUT`, `INTERO_LIVE_NOMUT`。
  - `INTERO_YOKED_MUT` の独立ドナー列（共有環境 `(seed, g)` 下で条件付き独立、NOMUT 胞子決済あり、死亡時 `donor_idx += 1` 継ぎ、一様循環オフセット、3 系列監査）の分裂制御は **`LIVE` と同一の `allow_div = !(mean_A_pre < 0.09)`（厳密不等号）** へ統一する。
- **主ゲート・機構再評価（`g = 32`, NOMUT, `N_REEVAL = 12`）**:
  - S92-5 と完全同一の 6 区分進行ゲート（`STOP_REDESIGN` > `INVALID` > `HOLD_GEN0_COLLAPSE` > **`STAGE6_INTERO_PASS`**［`E0`・`E1` 通過、`E2a ∧ E2b ∧ E2c` 各 `>= 12/16` 勝、`E3a ∧ E3b ∧ E3c ∧ E3d` 各 `>= 12/16` 勝］ > `STAGE6_PARTIAL_HOLD`［`COUPLED_UNSEPARATED` / `E3_INCOMPLETE`］ > `HOLD_NO_INTERO_GAIN`）。同値・欠損は非勝。
  - **独立再評価条件（主 8 条件＋記述参照 2 条件 ＝ 10 条件、`16 × 10 = 160` ラン、代表決定性 `2 × 10 = 20/160` ラン）**:
    - 主 8 条件（S92-5 同一）：`REEVAL_LIVE`, `REEVAL_OFF`, `REEVAL_YOKED`, `REEVAL_FORCED_DIV`, `REEVAL_MD_RB_OFF`（`st_pre`＋`pred_pre` 値保存・`old_no_rb`/`prev_no_rb` 伝播）, `REEVAL_DROP_RB`, `REEVAL_DROP_NONRB`, `REEVAL_NO_DIV`（胞子＋生存数併記）。
    - 記述参照 2 条件（主ゲート外）：`REEVAL_NOMUT_REF`（`W_nomut_final` による `transgressive_gain`）および **`REEVAL_TIME_GATE`**（`W_live_final` 上で `ts` 中央値 `150` 固定の外部時計規則：`150 <= s <= 349` のみ `allow_div = false`；`REEVAL_LIVE` との比較および対 `FORCED_DIV` 上積み比を記述報告）。

### §2.4 共通土台凍結モジュール `experiments/s92_common/` の切り出し境界と 4 段階凍結順序
- **切り出し境界（厳格分離）**:
  - **共通側 `experiments/s92_common/{spore_bed_common.jl, nc_common.jl}` に置くもの**: 実験非依存の不変インフラのみ（`bootstrap` 例外保護ヘルパ、`freeze` 厳密行照合・`TOML` 照合・`smoke.fingerprint` 作成＆再利用拒否検証、`U_48`/`U_65` 14 ノード回路構築、連結 3 セル片抽出＆2400-bit 厳密決済＆9 項目検算、`SporeRegistry`・`_build_and_verify_germinated_life`、パラメータ化された無改変 `_live_common` コピー・`REEVAL_MD_RB_OFF` 反事実伝播エンジン、既存 21 負対照 `NC-E1a..NC-E6d` および共通 `NC-I` ヘルパ）。
  - **実験側 `experiments/s92_6_intero_signal/{s92_6_run.jl, neg_controls.jl}` に置くもの**: 信号定義（`mean_A_pre < 0.09`）、環境スケジュール（`ts=100..200, depl=200`）、RNG タグ、種子、腕・再評価条件・集計・判定規則（`E0..E3d`, `stage6_gate`）、S92-6 固有の `NC-I1..I11` シナリオと `GS-1..GS-7`。
- **4 段階凍結・回帰順序（S 段凍結と初回モジュール作成の完全整合）**:
  1. **S 段**: `S92-6` 仕様書・`predictions.toml`（既存 12 ファイルの `[unchanged_refs]` と切り出し境界契約）を `experiments/freeze-s92-6.txt`（厳密 2 行）へ凍結。
  2. **I 段（実行前記録）**: `s92_common` 2 ファイルと `s92_6` 2 ファイルを実装し、`s92_common` 2 ファイルの SHA-256 を `out/common_sha.txt`・`smoke.fingerprint`・`neg_controls.out` の `script_sha256` 行（`run=`, `nc=`, `common_bed=`, `common_nc=` の 4 値）へ記録。
  3. **回帰関門（`GS-0` および `codex-lab` I-R 必須確認）**: `s92_common` 経由で (a) 既存 21 負対照 `NC-E1a..NC-E6d` 全拒否、かつ (b) **S92-5 既消費テスト種子 `929501`・S92-5 旧条件（`min_B_pre < 0.65`, `ts=250..450, depl=400`, `G=4`）での `s92_common` 出力ダイジェストが、無変更の `s92_5_run.jl` の `out/smoke.out` 記録値と 100% ビット一致すること** を検証（1 ビットでも不一致なら採用を中止し本番 `run` へ進まない）。
  4. **`S92-7` 以降の不変参照化**: `S92-6` 独立 I-R を通過した `s92_common` 2 ファイルの SHA-256 を `experiments/freeze-s92-common.txt` へ凍結し、`S92-7` 以降の `[unchanged_refs]`（12 → 14 ファイル）へ組み込む（変更が必要な場合は新版ディレクトリ `s92_common_v2/` を新設し旧版は不変保持）。

### §2.5 バイアスフリー 1 回限り事前健全性確認（新規テスト種子 `929601..929604` のみ）
- ユーザー承認後・仕様凍結前に、`dev_sanity_pred.md` と `dev_sanity_check.jl` の SHA-256 を `experiments/s92_6_intero_signal/dev_log.md` へ事前記録した上で、新規テスト種子 `929601..929604` の `Gen 0`（`standing_22`, `T_GEN = 1000`, `ts=100..200, depl=200`）を **`ALWAYS_DIVIDE` と `ALWAYS_NO_DIVIDE` の固定 2 方策のみ** で 1 回限り走らせる（`PHASE_ORACLE`・`ORACLE_BODY`・変異腕は一切実行しない）。
- **事前凍結の中止条件（S92-5 同一規律）**:
  1. `ALWAYS_DIVIDE` で Gen 0 全 1000 歩の有償胞子 0（即絶滅）が **`>= 2/4` 系統**（または両固定方策とも 4/4 で 0）、または
  2. 同一種子内で **「供給期（`s < t_depl_start`）の `ALWAYS_DIVIDE` 有償胞子数 > `ALWAYS_NO_DIVIDE` 有償胞子数」かつ「枯渇最終歩（`s = t_depl_start + 199`）終了時点の `ALWAYS_NO_DIVIDE` 生存個体数 > `ALWAYS_DIVIDE` 生存個体数」** の両不等式を同時に満たす種子が **`0/4`** の場合、評価種子 `926001..926016` に触れず即中止して D 段へ差し戻す（同種子での比率・閾値再調整禁止）。
- 参考記録（採否不使用）：`ALWAYS_DIVIDE` 軌跡上の `mean_A_pre < 0.09` の供給期/枯渇期 ON 率のみ読み取り専用診断値として `dev_log.md` に記録する（中止条件には使わない）。

---

## §3 ユーザー承認票（`S92-6-1`〜`S92-6-5`・3 者合意確定・ユーザー判断待ち）

1. **`S92-6-1`（規模・4 腕・`p_mut = 0.40`・IUT＋4 機構関門継承）**: `16` 評価系統（`926001..926016`）× 4 腕（`INTERO_LIVE_MUT`, `INTERO_OFF_MUT`, `INTERO_YOKED_MUT`, `INTERO_LIVE_NOMUT`）＝ 64 系統ラン、`G = 32, T_GEN = 1000, N_POP = 12`、`p_mut = 0.40`、`U_65`・保守的 `KC`、`E2a..E2c`（各 `>= 12/16`）＋ `E3a..E3d`（`REEVAL_MD_RB_OFF` 含む、各 `>= 12/16`）全成立で `STAGE6_INTERO_PASS`、32 NC＋`GS-0..GS-7`＋代表決定性（`8/64` 系統＋`20/160` 再評価）。
2. **`S92-6-2`（個体生細胞自由物質内受容 `mean_A_pre < 0.09` と由来凍結）**: `core/matter.jl` 物理定数は無変更、個体自身の生細胞サイト集合 `body` 上の平均 `mean_A_pre < 0.09`（等号 `false`、既消費 `929501..929504` 事後診断由来として凍結）を `LIVE`・`YOKED` ドナー共通で採用。新評価種子で相別 ON 率差 `< 0.15` なら分離不足を明記。
3. **`S92-6-3`（早期枯渇 3 相環境・射程限定・`REEVAL_TIME_GATE` 参照・バイアスフリー健全性確認）**: 既存 `env_stat`＋`env_depl` で `t_depl_start ∈ 100..200, depl = 200, recovery = 600..700`（重複枯渇窓 `200..299` の存在を明示し射程限定、主ゲート外に固定時刻参照 `REEVAL_TIME_GATE` を併記）。承認後・凍結前に新規テスト種子 `929601..929604` のみで固定 2 方策（`ALWAYS_DIVIDE` vs `ALWAYS_NO_DIVIDE`）の 1 回限り健全性確認を実施。
4. **`S92-6-4`（共通土台凍結モジュール `experiments/s92_common/` の切り出しと 4 段階凍結・ビット一致回帰関門）**: `spore_bed_common.jl` / `nc_common.jl` を切り出し、I 段で `script_sha256` 4 値記録＋`GS-0`（既存 21 NC ＋ S92-5 既消費テスト種子 `929501`・S92-5 旧条件での `s92_5_run.jl` `smoke.out` ダイジェスト 100% ビット一致）通過を必須化し、I-R 通過後 SHA を `freeze-s92-common.txt` として `S92-7` 以降の不変参照へ固定。
5. **`S92-6-5`（新規消費種子と非変更境界）**: 評価 `926001..926016`・dev `929601..929604`（評価余白 `926017..926024`・予備 `929605..929608` 未使用、衝突 0・消費後再利用禁止）。絶対非変更境界・`phenomenal_claim = :not_certified` 固定。
