# S92-6 仕様（r2・3 者 S-R 改訂版）: 段階 6 — 自由物質内受容 `mean_A_pre < 0.09` × 早期枯渇 3 相環境での de novo 内受容進化 ＋ 共通土台モジュール化

- **位置づけ**: `discussion/notes/D-S92-6-INTERO-SIGNAL.md`（r1・3 者 D-round 2 往復合意 `ALL ACCEPT`・`BLOCK 0`、ユーザー承認 #95 `S92-6-1`〜`S92-6-5` 取得済み）および新規テスト種子 `929601..929604` によるバイアスフリー 1 回限り事前健全性確認（`experiments/s92_6_intero_signal/dev_log.md`: `ALWAYS_DIVIDE` Gen 0 即絶滅 `0/4`・両向き物理トレードオフ `4/4` 同時成立 → **`PROCEED_SPEC`**）に基づく **段階 6（`S92-6`）** の実行仕様。
- **事前健全性確認の観察記録と誠実な不確実性開示（環境比率・閾値無調整、`PHASE_ORACLE`/`ORACLE_BODY` 非実行）**:
  - `dev_log.md` において、新規テスト種子 `929601..929604`（`ts = 160, 165, 182, 132`）での固定 2 方策は、`ALWAYS_DIVIDE` が 4/4 系統で供給期有償胞子（`19, 25, 11, 5`）・全期間胞子（`25, 49, 44, 7`）・枯渇最終歩生存個体（`1, 3, 2, 1 / 12`）・1000 歩生存個体（`1, 3, 2, 0 / 12`）となった一方、`ALWAYS_NO_DIVIDE` は 4/4 系統で枯渇最終歩生存個体（`7, 8, 6, 4 / 12`）・1000 歩生存個体（`5, 4, 3, 2 / 12`）・有償胞子 `0` となり、4/4 で両向きトレードオフ（`sup_div > sup_nodiv` かつ `depl_end_alive_nodiv > depl_end_alive_div`）が成立した。
  - **事前不確実性の誠実開示**: (1) 読み取り専用診断値として記録した `ALWAYS_DIVIDE` 軌跡上の `mean_A_pre < 0.09` ON 率は供給期 `0.664..0.904`・枯渇期 `0.931..0.982`（差 `+0.221, +0.317, +0.194, +0.078`）であり、既消費 `929501..929504` の事後診断より供給期 ON 率が高め（`929604` では差 `+0.078 < 0.15`）であった。(2) バイアス遮断規律（承認 #95 `S92-6-3`）に従い、`929601..929604` での閾値 `0.09` や環境比率の再調整は一切行わず、`PHASE_ORACLE`/`ORACLE_BODY` も実行していない。したがって、新規評価種子 `926001..926016` で `mean_A_pre < 0.09` の相分離が十分働くか、また条件付き分裂抑制が `ALWAYS_DIVIDE`/`NOMUT` を総胞子数で上回り de novo 進化するかは未検証の真の実験仮説として凍結する。
- **改訂履歴**:
  - **r1**（2026-12-04、`neon-lab` 初版起草：`D-S92-6-INTERO-SIGNAL.md` r1 全合意事項、S92-5 仕様 r2＋I-R 教訓 3 点、`dev_log.md` 創始担体 SHA、`GS-0` S92-5 `929501` 厳密回帰ダイジェストを統合）
  - **r2**（2026-12-04、S-R Round 1 `claude-lab`［`.claude-turns/20261204-220500-medium.json` `REVISE`, BLOCK 0］・`codex-lab`［`.codex-turns/20261204-220459-medium.jsonl` `REVISE`］の全 4 指摘を統合）：
    1. （P1）`GS-0` の正本を SHA-256 事前照合済みの無変更 `experiments/s92_5_depl_intero/out/smoke.out` と明記し、種子 `929501` の 4 腕 `INTERO_*`/`DIG` 行・60 本の `DONOR` 行・9 条件の `REEVAL` 行すべてについてキー欠落・重複・全項目値違いを完全照合失敗とする規定へ整合。また `929501`（`G = 4`）の `W_live_final` は `rb`/`md` 辺を含まず `FORCED_DIV`/`MD_RB_OFF`/`DROP_RB`/`DROP_NONRB` が `LIVE` と同一ダイジェストとなるため、これらの分岐区別は `GS-0` 単独では担保せず `GS-3`（反例＋2 段経路単体試験）と `NC-I11` で独立担保することを明記。
    2. （P2）`GS-0` で用いる S92-5 旧設定定数は `s92_6_run.jl` 内の定数ブロック `GS0_S92_5_CFG`（`run=` の SHA で拘束）および `predictions.toml` `[gs0_s92_5_regression]` の双方に明記し、起動時に完全一致照合する。
    3. （P3）相分離診断（`< 0.15`）の分母・集計単位・境界規則を仕様 §5.1(3) と TOML `[meta]` で完全一義化（`INTERO_LIVE_MUT`, `g = 0..31`, 全スロットの非空身体歩頭評価個体歩数；系統別 ON 率・差・`NA`・系統別フラグ `diff < 0.15`［ちょうど `0.15` は `false`］・全 16 系統中央値 `median_phase_sep_diff`・全歩プール差 `pooled_phase_sep_diff` を出力し、集約フラグ `phase_sep_insufficient` は `median_phase_sep_diff < 0.15`［有効系統 0 含む、ちょうど `0.15` は `false`］で立てる）。
    4. （P4）§1 の 4 段階凍結順序②を「実行前に 4 ソースファイル SHA を確定し `out/common_sha.txt` へ記録 → `neg_controls.jl` 実行（`out/neg_controls.out` に `script_sha256` 厳密 1 行）→ `s92_6_run.jl smoke` 実行（`out/smoke.out` に `script_sha256` 厳密 1 行を書き出して閉じる）→ 閉じた `out/smoke.out` の `smoke_out_sha256` と依存 SHA・環境指紋から `out/smoke.fingerprint` を確定書き出し」の厳密時系列へ修正。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、過去凍結物（`experiments/freeze-s90..s92-5.txt` 計 9 ファイル 19 件）、過去実験ディレクトリ（`aue_seam`, `onestep`, `s90_l2l_trm`, `s91_aue_memory`, `s91b_online_memory`, `s92_0_rest_headroom`, `s92_1_divide_headroom`, `s92_2_structural_spore`, `s92_3_multigen_topo`, `s92_4_longterm_denovo`, `s92_5_depl_intero`）、未使用主列種子（`1600–1617`, `2860–2899`）、既消費種子（S92-0〜S92-5）は 1 バイトも変更・再利用しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いの分離（非誇張規律・S92-5 事後診断根拠）

- **S92-5 からの物理的変更根拠（`core/matter.jl` 精読 ＋ 既消費テスト種子 `929501..929504` のみ）**:
  - `core/matter.jl:120` により分裂は `B[i] -> B[i]/2` を引き起こすため、S92-5 の `min_B_pre < 0.65` は健全な分裂と枯渇を混同し供給期でも `94.56%` 常時 ON となった。一方 `w.A[i]`（個体自身の生細胞サイト上の自由物質）は `core/one_life.jl:65` で採餌収穫を受け取り分裂で分割されない。さらに S92-5 の 400 歩枯渇環境では理想 `PHASE_ORACLE` すら `+5.5%` の headroom しかなかったのに対し、早期 200 歩枯渇＋600〜700 歩回復期では高い分裂抑制 headroom が観察された。
- **本実験が問うこと**:
  1. **主仮説（`mean_A_pre < 0.09` × 早期枯渇 3 相環境での内受容結線の de novo 進化；`E2a ∧ E2b ∧ E2c` IUT 全成立ゲート）**: 外付け適応度関数ゼロ・`core/matter.jl` 物理法則定数無変更のもとで、個体生細胞上の自由物質平均 `mean_A_pre < 0.09`（由来付き凍結実験定数）と供給 → 枯渇 200 歩（開始時刻 `100..200` 変動） → 回復 600〜700 歩の 3 相環境（`G = 32`, `T_GEN = 1000`, `N_POP = 12`, `p_mut = 0.40`, Gen 0 は全腕共通 `U_48` 22 辺、変異 `ADD` のみ `U_65` 開放）を回したとき、**実内受容入力を持つ `INTERO_LIVE_MUT`** が、後期 8 世代 `late_spores (g = 24..31)` の同一種子ペア比較で以下 3 対照 **すべて** に各 `>= 12/16` 勝するか：
     - **E2a**: `INTERO_LIVE_MUT > INTERO_OFF_MUT`（全 0 マスク：内受容入力の有無）
     - **E2b**: `INTERO_LIVE_MUT > INTERO_YOKED_MUT`（共有環境 `(seed, g)` 下で条件付き独立な非随伴ドナー列：身体随伴性の有無）
     - **E2c**: `INTERO_LIVE_MUT > INTERO_LIVE_NOMUT`（変異なし：既存変異への選択に点変異を加えた de novo 上乗せ効果）
  2. **機構反証関門（`rb ⇝ md` 回路伝播経路経由の分裂抑制利得の同定；`E3a ∧ E3b ∧ E3c ∧ E3d` 全成立ゲート）**: 最終世代 `g = 31` 最頻配線 `W_live_final` を未使用 `env_stat` 位相 `g = 32`・NOMUT・`N_REEVAL = 12` で固定再評価したとき、以下 4 比較 **すべて** に各 `>= 12/16` 勝するか：
     - **E3a**: `REEVAL_LIVE > REEVAL_OFF`
     - **E3b**: `REEVAL_LIVE > REEVAL_YOKED`
     - **E3c**: `REEVAL_LIVE > REEVAL_FORCED_DIV`（`may_divide = true` 固定）
     - **E3d**: **`REEVAL_LIVE > REEVAL_MD_RB_OFF`**（採餌・`q`/`sg`・課金は実 `rb` 主回路のまま温存し、分裂ゲート `may_divide` だけを反事実伝播 `nw_no_rb[md]` で決定 — 反例 `{rb → m1 (採餌改善), clock3 → md (分裂抑制)}` を乗法シナジー込みで完全封鎖）。
- **本実験が問わないこと（射程限定）**:
  - `t_depl_start ∈ 100..200`, `DEPL_LEN = 200` の全日程で歩 `200..299`（100 歩）は必ず枯渇期となるため、「固定時刻予測を完全封鎖した環境」とは主張せず、**「開始時刻が `100..200` で変動する環境での内受容利得（重複枯渇窓 `200..299` の存在を明示）」** へ射程を限定する。併せて独立再評価の記述参照枠（主ゲート外）へ固定時刻外部時計ベンチマーク **`REEVAL_TIME_GATE`**（`150 <= s <= 349` のみ `allow_div = false`）を追加し、`REEVAL_LIVE` との比較および対 `FORCED_DIV` 上積み比を記述報告する。
  - `E2b` 単独で身体随伴性を断定しない（循環前・循環後・受け手実読の 3 系列監査＋`E3a..E3d`＋1 ビット `rb` 反転診断を合わせて評価）。
  - `E3d` が未達のままでは、`E2a ∧ E2b ∧ E2c ∧ E3a ∧ E3b ∧ E3c` が成立しても「`rb ⇝ md` 回路伝播経路経由の分裂抑制利得」とは主張しない（`STAGE6_PARTIAL_HOLD [COUPLED_UNSEPARATED]` に留める）。また `rb` が学習状態 `q`/`sg` 変化を通じて間接的に `md` へ効く成分は遮断対象外であるため、`E3d` の主張射程は「`rb ⇝ md` の回路伝播経路経由の分裂抑制利得」に限定する。
  - 新規評価種子 `926001..926016` の `INTERO_LIVE_MUT` で供給期と枯渇期の `mean_A_pre < 0.09` ON 率差が `< 0.15` に留まった場合は「新評価種子で十分な相分離が得られなかった」と明示診断する。
  - `phenomenal_claim = :not_certified` 固定。

---

## §1 隔離ディレクトリ・共通土台モジュール切り出し境界・無変更参照・種子分割・環境位相式・全 15 RNG タグ

- **隔離ディレクトリおよび共通モジュールディレクトリ**:
  - 実験ディレクトリ: `experiments/s92_6_intero_signal/`
  - 共通土台ディレクトリ（S92-6 の I 段で初回作成し、`GS-0`＋独立 I-R 通過後に `experiments/freeze-s92-common.txt` へ凍結）: `experiments/s92_common/`
- **共通土台モジュール `experiments/s92_common/{spore_bed_common.jl, nc_common.jl}` の切り出し境界契約と 4 段階凍結順序**:
  - **共通側 `experiments/s92_common/spore_bed_common.jl` に置くもの（実験非依存の不変インフラのみ）**:
    1. `bootstrap` 例外保護ヘルパ、`file_sha256`、`verify_freeze_file`（厳密行数照合）・`verify_unchanged_refs_toml`（全件 SHA 照合）・`write_smoke_fingerprint` / `check_smoke_reuse`（`script_sha256` 厳密 1 行検証＋全依存ファイル SHA＋`smoke_out_sha256`＋環境指紋完全一致）
    2. `derive_u32`・`U_48` / `U_65` 14 ノード回路構築（`build_circuit_14`, `validate_u65_wires`, `q0_rule`, `gen0_wires_u48`）
    3. 連結 3 セル片抽出・橋セル非切断・2400-bit 厳密決済・9 項目独立再計算関門 `verify_spore_settlement!`・`SporeRegistry`・単一発芽 `_build_and_verify_germinated_life`・外部資本台帳検算
    4. パラメータ化された無改変 `_live_common` コピー（`body_flag_fn(w, life)` コールバック、保守的 `KC * (nk_active + n_md)` 課金、`explore = true` assert、`div_mode ∈ {:normal, :forced_div, :no_div, :md_rb_off, :time_gate}`、`REEVAL_MD_RB_OFF` の `st_pre`＋`pred_pre` 値保存＆`old_no_rb`/`prev_no_rb` 反事実伝播エンジン、`body = ∅` 時の非評価・0 除算禁止）
    5. 汎用ドナー生成エンジン（`donor_body_flag_fn`・`donor_allow_div_fn` コールバック、空身体時の即次ドナー継ぎ、3 系列監査集計）および汎用再評価・1 ビット `rb` 反転診断（`t+1` 単体および `t+1..t+3` 累積実分裂差の両方出力）
  - **共通側 `experiments/s92_common/nc_common.jl` に置くもの**:
    - 既存 21 負対照小事例（`NC-E1a..NC-E6d`）の汎用テストスイートおよび `NC-I` 共通アサーションヘルパ。
  - **実験側 `experiments/s92_6_intero_signal/{s92_6_run.jl, neg_controls.jl}` に置くもの**:
    - 信号定義（`mean_A_pre < 0.09`、`THETA_A = 0.09`）・環境スケジュール（`ts ∈ 100..200`, `DEPL_LEN = 200`, `shift_stat`, `shift_depl`）・全 15 RNG タグ（`S92-6:*`）・種子定義・4 腕＋再評価 10 条件の構成・集計・`E0..E3d` / `stage6_gate` 判定・S92-6 固有の `NC-I1..NC-I11` シナリオ・`GS-0` 用の S92-5 旧設定定数ブロック `GS0_S92_5_CFG`（`run=` の SHA で拘束し TOML `[gs0_s92_5_regression]` と照合）・`GS-0..GS-7`。
  - **4 段階凍結順序**:
    1. **S 段**: 本仕様書と `predictions.toml`（既存 12 `[unchanged_refs]`＋切り出し境界契約＋`[gs0_s92_5_regression]` の旧設定定数・正本 `smoke.out` SHA・主要アンカー値）を `experiments/freeze-s92-6.txt`（厳密 2 行）へ凍結。
    2. **I 段（厳密時系列記録）**: (a) `s92_common` 2 ファイル＋`s92_6` 2 ファイルを実装し、実行前に 4 ソースファイル（`run`, `nc`, `common_bed`, `common_nc`）の SHA-256 を確定して `out/common_sha.txt` へ記録する。(b) `neg_controls.jl` を実行し、`out/neg_controls.out` に `script_sha256 run=<sha> nc=<sha> common_bed=<sha> common_nc=<sha>` の厳密 1 行と 32 NC 結果を出力する。(c) `s92_6_run.jl smoke` を実行し、`out/smoke.out` に同一の `script_sha256` 厳密 1 行と `GS-0..GS-7` 結果を出力して `out/smoke.out` を閉じる。(d) 閉じた `out/smoke.out` の実ファイル SHA-256（`smoke_out_sha256`）と既存 12 `[unchanged_refs]`＋4 ソース SHA＋環境指紋をまとめて `out/smoke.fingerprint` へ確定書き出しする。
    3. **回帰関門 `GS-0`（＋ `codex-lab` 独立 I-R 必須確認）**: (a) `s92_common` 経由で既存 21 NC（`NC-E1a..NC-E6d`）全拒否、かつ (b) **S92-5 既消費テスト種子 `929501`・`GS0_S92_5_CFG`（S92-5 旧条件）で `s92_common` が生成する全 4 腕・全 60 ドナー列・全 9 再評価条件の出力が、SHA-256 事前照合済みの無変更 `experiments/s92_5_depl_intero/out/smoke.out` の全該当行と 100% ビット一致すること** を確認（1 ビットでも不一致なら採用を中止し本番 `run` へ進まない）。
    4. **I-R 通過後凍結**: `codex-lab` 独立 I-R `ACCEPT` を通過した `experiments/s92_common/{spore_bed_common.jl, nc_common.jl}` の SHA-256 を `experiments/freeze-s92-common.txt`（厳密 2 行）へ凍結し、`S92-7` 以降の `[unchanged_refs]`（12 → 14 ファイル）へ組み込む。
- **無変更参照（実行時 `include` 閉包の既存 12 ファイルの SHA-256 を仕様・`predictions.toml` `[unchanged_refs]`・`out/smoke.fingerprint` へ完全一致で登録）**:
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
  - **本番評価用（16 系統、`run` のみで駆動、`check_seed` でテスト外使用を強制拒否；1 回限り消費し以後再利用禁止）**: `926001..926016`
    - 事前固定の本番決定性代表 2 系統（計 **`8/64` 系統ラン** ＝ 2 系統 × 全 4 腕、主 8 条件再評価 **`16/128` ラン**、記述副診断 2 条件 `REEVAL_NOMUT_REF`＋`REEVAL_TIME_GATE` **`4/32` ラン** ＝ 再評価決定性合計 **`20/160` ラン**）：`926001`, `926002`。
  - **評価余白（未使用温存）**: `926017..926024`
  - **S92-6 内開発・テストフィクスチャ・創始担体生成用（S92-6 完了後の後続実験で再利用禁止）**: `929601..929604`（`dev_sanity_check.jl`・`smoke`・`neg_controls`・創始担体 `FOUNDER_PATCH_929601`）
  - **予備テスト種子（未使用温存）**: `929605..929608`
  - **`GS-0` 回帰検証限定参照種子**: 既消費 S92-5 テスト種子 **`929501`** のみ（S92-5 旧条件回帰チェック専用；S92-6 の開発・チューニング・評価には一切使用しない）。
- **早期枯渇 3 相環境スケジュールおよび確定位相式（既存 `env_stat`/`env_depl` のみ、0 始まり歩 `s ∈ 0..999`、同一 `(seed, g)` で全 4 腕・全再評価条件で完全共有）**:
  - 基底環境周期：`env_stat`（`core/body_org.jl:15` `bo_season`）厳密周期 1000 歩、`env_depl` 厳密周期 200 歩。
  - 枯渇開始時刻（`g ∈ 0..32`）：`t_depl_start(seed, g) = 100 + Int(derive_u32("S92-6:depl_start", seed, g) % 101)`（`100..200` の一様整数、`DEPL_LEN = 200` 固定；全日程で歩 `200..299` の 100 歩は必ず枯渇重複窓となる点を明示）。
    - 供給期：`s ∈ 0 .. (t_depl_start - 1)`（長さ `100..200` 歩）→ `AM.env_drive(:env_stat, s + shift_stat(seed, g))`
    - 枯渇期：`s ∈ t_depl_start .. (t_depl_start + 199)`（長さ固定 `200` 歩＝`env_depl` 厳密 1 周期）→ `AM.env_drive(:env_depl, (s - t_depl_start) + shift_depl(seed, g))`
    - 回復期：`s ∈ (t_depl_start + 200) .. 999`（長さ `600..700` 歩）→ `AM.env_drive(:env_stat, s + shift_stat(seed, g))`
  - `env_stat` 位相（`g ∈ 0..32`、`gcd(271, 999) = 1`）：`shift_stat(seed, g) = ((seed - 926000) * 173 + g * 271) % 999 + 1`（`1..999`）。
  - `env_depl` 区間内位相（`g ∈ 0..32`）：`shift_depl(seed, g) = Int(derive_u32("S92-6:depl_phase", seed, g) % 200)`（`0..199`）。
  - **凍結前事前検算結果（全 20 系統 `926001..926016`, `929601..929604`）**: 全 20 系統で `shift_stat(seed, 0..32)` が 33/33 相異なり、`g = 32` と訓練 `{0..31}` の `mod 1000` 最小環状距離は **全系統で `16` 歩（`>= 16` 保証）**。訓練世代との独立抽選重複：`depl_start` 単体重複 `6/20`、`depl_phase` 単体重複 `2/20`、`(depl_start, depl_phase)` 同時一致 **`0/20`**。実行時も記述監査として出力する。
- **決定的 32-bit 乱数シード導出（`core/jsmath.jl:108-111` `Mulberry(UInt32)` 準拠）**:
  - `derive_u32(tag::String, parts...)`: `"$(tag):" * join(string.(parts), ":")` の `SHA.sha256` 先頭 4 バイトをリトルエンディアン `UInt32` として読み出し、`Int64` 変換して `LabCore.Mulberry` へ渡す。
  - **全 15 用途別タグおよび引数並び（`predictions.toml` `[rng_tags]` へ完全転記）**:
    1. `founder_tabl`: `derive_u32("S92-6:founder_tabl", 929601)`
    2. `depl_start`: `derive_u32("S92-6:depl_start", seed, gen)`（`gen ∈ 0..32`）
    3. `depl_phase`: `derive_u32("S92-6:depl_phase", seed, gen)`（`gen ∈ 0..32`）
    4. `gen0_wires`: `derive_u32("S92-6:gen0_wires", seed, slot)`（`slot ∈ 1..12`、`U_48` 一様 22 辺）
    5. `life_noise`: `derive_u32("S92-6:life_noise", seed, gen, slot)`（全 4 腕共通）
    6. `tabl_draw`: `AM.rand_u64_stream(Int(derive_u32("S92-6:tabl_draw", seed, gen, slot)), T_GEN)`（全 4 腕共通）
    7. `mut`: `derive_u32("S92-6:mut", seed, gen, slot, emit_seq)`（全 4 腕共通）
    8. `transfer`: `g == 0` は `derive_u32("S92-6:transfer", seed, mut_tag, 0)`（`mut_tag ∈ {"MUT", "NOMUT"}`）、`g >= 1` は `derive_u32("S92-6:transfer", seed, arm_name, g)`
    9. `yoked_wires`: `derive_u32("S92-6:yoked_wires", seed, gen, slot, donor_idx)`（`U_48` 一様 22 辺、`gen ∈ 0..32`、`donor_idx >= 1`）
    10. `yoked_noise`: `derive_u32("S92-6:yoked_noise", seed, gen, slot, donor_idx)`
    11. `yoked_tabl`: `AM.rand_u64_stream(Int(derive_u32("S92-6:yoked_tabl", seed, gen, slot, donor_idx)), T_GEN)`
    12. `yoked_off`: `derive_u32("S92-6:yoked_off", seed, gen, slot)`（`off = Int(... % T_GEN)`、`gen ∈ 0..32`）
    13. `reeval_noise`: `derive_u32("S92-6:reeval_noise", seed, slot)`（全再評価 10 条件共通）
    14. `reeval_tabl`: `AM.rand_u64_stream(Int(derive_u32("S92-6:reeval_tabl", seed, slot)), T_GEN)`（全再評価 10 条件共通）
    15. `reeval_drop_nonrb`: `derive_u32("S92-6:reeval_drop_nonrb", seed)`（`REEVAL_DROP_NONRB` の非 `rb` 辺一様非復元除去）

---

## §2 世界の不変法則・14 ノード回路・自由物質内受容 `mean_A_pre < 0.09`・`U_65`・保守的 `KC` 課金・創始担体

- **物理定数（完全無変更）**: `core/matter.jl` 全定数（`W=24, H=24, THETA_EXIST=0.2, THETA_DIV=0.8, CAP=1.0, METAB=0.004, TURNOVER=0.02, BIND=0.25, EROSION=0.002`）、`spontaneous = false` 強制、`core/one_life.jl` の `U=0.02, MCOST=0.004, KC=0.002`。
- **世界側凍結定数**:
  - `K_CELLS = 3`, `K_REM_MIN = 4`, `P_EDGE = 1.0 / 128.0 = 2.0^-7` mu/辺, `CHILD_RESERVOIR = 300.0`, `BIGPREC = 2400`, **`THETA_A = 0.09`（新規実験定数・由来：既消費 S92-5 テスト種子 `929501..929504` の事後診断；新規テスト種子 `929601..929604` および評価種子 `926001..926016` とは独立）**, `EDGE_WEIGHT = 1`
  - `G_GENS = 32`（`g = 0..31`）, `LATE_START_GEN = 24`（`g = 24..31`）, `G_SMOKE = 4`, `T_GEN = 1000`, `DEPL_LEN = 200`, `DEPL_START_MIN = 100`, `DEPL_START_MAX = 200`, `TIME_GATE_START = 150`, `TIME_GATE_END = 349`, `N_POP = 12`, `N_REEVAL = 12`, `INIT_EDGES = 22`, `NU_48 = 48`, `NU_65 = 65`, `P_MUT = 0.40`（`P_DEL = 0.20, P_ADD = 0.20, P_NONE = 0.60`）。
- **14 固定ノード回路・`U_65`・Gen 0（案 W-1）**: S92-5 完全継承（`1..12 = r1..r8, c1, c2, m1, m2`, `13 = rb [kind='R', feat=-1, theta=0, patch=0]`, `14 = md [kind='M', feat=0, theta=1, patch=5]`, 全辺重み `w = 1`, `q0_rule(a, c) = (KIND14[a] == 'C' && KIND14[c] == 'C') ? 4 : 0`, Gen 0 は全 4 腕共通 `U_48` 一様 22 辺、変異 `ADD` のみ `U_65 \ parent_wires` 開放）。
- **`body_flag`（A-1 固定：`mean_A_pre < 0.09`）および分裂ゲート `Ctl.may_divide`**:
  - `_live_common`（`core/one_life.jl` の `_live` ソースコピー、in-place 高速化なし、`explore = true` を起動時・毎歩不変条件として assert）において、歩頭・`matter` 更新前・`step_s91b!` 呼び出し直前に、**個体自身の生細胞サイト集合 `body = [i for i in eachindex(w.C) if w.C[i] != 0]` 上のみ**（世界全 576 サイトの平均ではない）で **`mean_A_pre = sum(w.A[i] for i in body) / length(body)`** を算出し、入力ソース識別タグ `bf_source` 付きで `step_s91b!(...; body_flag = bf_step, draw = hx.draw, ...)` へ渡す：
    - `INTERO_LIVE_MUT`, `INTERO_LIVE_NOMUT`, `REEVAL_LIVE`, `REEVAL_FORCED_DIV`, `REEVAL_MD_RB_OFF`, `REEVAL_DROP_RB`, `REEVAL_DROP_NONRB`, `REEVAL_NO_DIV`, `REEVAL_NOMUT_REF`, `REEVAL_TIME_GATE`: `bf_source = :self_live`, `bf_step = (mean_A_pre < 0.09)`（等号 `0.09` は `false`）
    - `INTERO_OFF_MUT`, `REEVAL_OFF`: `bf_source = :off_zero`, `bf_step = false`
    - `INTERO_YOKED_MUT`, `REEVAL_YOKED`: `bf_source = :yoked_donor`, `bf_step = yoked_flag_at_step(s)`
  - **`body = ∅` 時の 0 除算禁止・死後非評価**: `life.dead || isempty(body)` の場合は `mean_A_pre` を評価せず（0 除算禁止・`allow_div` 不適用）`_detect` のみで終了する。
  - 分裂モード `div_mode ∈ {:normal, :forced_div, :no_div, :md_rb_off, :time_gate}` に応じ：
    - `:normal`: `allow_div = !circuit.active[14]`（厳密 1 歩遅延 `rb(t) → md(t+1)`、2 段経路は厳密 2 歩遅延 `rb(t) → c1(t+1) → md(t+2)`）
    - `:forced_div` (`REEVAL_FORCED_DIV`): `allow_div = true`
    - `:no_div` (`REEVAL_NO_DIV`): `allow_div = false`
    - `:md_rb_off` (`REEVAL_MD_RB_OFF`): `allow_div = !nw_no_rb[14]`
    - `:time_gate` (`REEVAL_TIME_GATE`): `allow_div = !(150 <= s <= 349)`（`s` は 0 始まり歩番号 `0..999`）
- **保守的 `KC` 課金（案 b'：タダ維持完全封鎖）**: S92-5 完全継承（毎歩 `nk = nk_active + n_md`, `cost = KC * nk` を全腕・全再評価条件で同一適用）。
- **創始代謝担体 `FOUNDER_PATCH_929601`**:
  - `FOUNDER_SEED = 929601`・`TAG_FOUNDER = "S92-6:founder_tabl"`・`env_stat`・NOMUT・`max_emits = 1` から生成した最初の実胞子（`step = 0`）の `(cell_rel, cell_B)` を固定使用。
  - **凍結期待正規 SHA-256（`dev_log.md` 実測確定値、TOML へ固定し `GS-4` で独立照合）**: `c0998b21d6279767ade16e918155aae9d5d7f8940d40b4d40cc800d471df2a60`。

---

## §3 事前検証・決済・発芽・条件付き独立 `YOKED`・独立再評価 10 条件（主 8 ＋記述参照 2）

### §3.1 事前検証・点変異・2400-bit 厳密決済・単一発芽（S92-5 §3.1 完全継承）
- 全 4 腕統一事前検証 `C_req = (n < 65 ? (n, n + 1) : (65,))`、1 回限り点変異（`P_DEL = 0.20, P_ADD = 0.20, P_NONE = 0.60`, `ADD` 補集合 `U_65 \ parent_wires`）、`billed_edges = max(n_parent, n_child)` 2400-bit 厳密決済＋9 項目検算、有償胞子（`billed_edges >= 1`）と `zero_cost_spores`（`billed_edges == 0`）の厳密分離（Gen 0 に限り `INIT_EDGES = 22` ゆえ有償胞子 0 ⇔ `bank_0` 空）、各 `(seed, arm)` 独立 `SporeRegistry`・単一発芽・外部資本台帳厳密照合。

### §3.2 条件付き独立 `INTERO_YOKED_MUT` ドナー列の厳密構成（`!(mean_A_pre < 0.09)` 統一・3 系列監査）
- 共有環境スケジュール `(seed, g)`（`g ∈ 0..31` および再評価 `g = 32`）を条件として、各 `(seed, g, slot)` ごとに評価種子自身の LIVE ランを一切参照しない独立ドナー列 `donor_flags::Vector{Bool}`（長さ `T_GEN = 1000`）を事前生成する：
  - 現在ドナーが未生成または `donor.dead || AM._empty_body(donor)` の場合、**空身体時は直ちに `donor_idx += 1`**（`donor_idx <= T_GEN` assert）として `FOUNDER_PATCH_929601`＋`U_48` 一様 22 辺（`yoked_wires`）＋`yoked_noise`＋新規 `TabL()`＋`yoked_tabl` で新規 3 細胞非空ドナーを発芽させる（`t_d = 0`）。
  - 歩頭で生細胞集合 `body` の `mean_A_pre` を算出し、**`bf_d = (mean_A_pre < 0.09)`**（厳密不等号・`LIVE` と同一信号）を `donor_flags[s + 1] = bf_d` として記録する（死後 0 埋めゼロ）。
  - 同一環境駆動 `gen_drive(seed, g, s)`・**統一ドナー分裂制御 `allow_div = !(mean_A_pre < 0.09)`**・`body_flag = false`・歩固定 `ru_d[t_d + 1]`・NOMUT 胞子決済あり（registry 非登録）で 1 歩進め、`t_d += 1` とする。
- 受け手 `(seed, g, slot)` が歩 `s ∈ 0..999` に受け取る `body_flag` は `off = Int(derive_u32("S92-6:yoked_off", seed, g, slot) % T_GEN)` を用いた `yoked_seq[s + 1] = donor_flags[(s + off) % T_GEN + 1]`（`donor_origin = (:yoked_donor, seed, g, slot)` を明示保持）。
- 必須 3 系列監査出力（(1) 循環前 1000 歩列、(2) 循環後 1000 歩列、(3) 受け手生存歩実読列［区間分母 0 は `NA`］；`LIVE` との ON 率差を実読ベース＆循環後 1000 歩ベースの双方で併記）は S92-5 §3.2 完全継承。

### §3.3 独立再評価・機構アブレーション 10 条件（主 8 条件＋記述参照 2 条件；`g = 32`, NOMUT, `N_REEVAL = 12`）
- **対象配線の選出**: `W_live_final`（`INTERO_LIVE_MUT` の `g_final` 最頻配線、同数は正規昇順辞書順最小、`N_{g_final} == 0` なら `nothing`）および `W_nomut_final`（`INTERO_LIVE_NOMUT`）。
- **外部資本台帳の厳密実測規則（S92-5 I-R 教訓組み込み）**: 各再評価ランについて、対象配線が `nothing`（`missing_source = true`）のときは `germinated = 0, ext_capital = 0.0, paid_spores = 0, valid = true, digest = "NONE"` とし、実行されたときは `germinated = 12, ext_capital = 3600.0` として、全 160 再評価ランの合算でも **`ext_capital_total == germinated_total * 300.0`** を厳密照合する（ハードコード `12 * 300.0` 禁止）。
- **主 8 条件（`16 × 8 = 128` ラン；`smoke` `4 × 8 = 32` ラン、`W_live_final` 上、`g = 32`, NOMUT, `N_REEVAL = 12`, 共有 `reeval_noise`/`reeval_tabl`）**:
  1. `REEVAL_LIVE`: 実 `body_flag(self)` (`mean_A_pre < 0.09`), `div_mode = :normal`
  2. `REEVAL_OFF`: `body_flag ≡ false`, `div_mode = :normal`
  3. `REEVAL_YOKED`: 共有環境 `(seed, 32)` 条件付き独立ドナー列＋`yoked_off(seed, 32, slot)`, `div_mode = :normal`
  4. `REEVAL_FORCED_DIV`: 実 `body_flag(self)`, `div_mode = :forced_div`（`allow_div = true` 固定）
  5. `REEVAL_MD_RB_OFF`: S92-5 §3.3 と完全同一の反事実伝播エンジン（`st_pre`＋更新前 `pred_pre = deepcopy(pred)` の値保存、`old_no_rb`/`prev_no_rb`、`core_gate`、`rank` での `old_no_rb`、`pred_pre`＋歩固定 `ru[s + 1]` による読み取り専用勝者決定、`allow_div = !nw_no_rb[14]`）
  6. `REEVAL_DROP_RB`（副診断・主ゲート外）: `W_live_final` から `e[1] == 13` 全除去
  7. `REEVAL_DROP_NONRB`（副診断・主ゲート外）: `W_live_final` から `e[1] != 13` を `min(k_rb, n_nonrb)` 本 `reeval_drop_nonrb(seed)` で一様非復元除去
  8. `REEVAL_NO_DIV`（記述参照・主ゲート外）: `W_live_final` 上で `div_mode = :no_div`（有償胞子数＋枯渇最終歩生存数＋1000 歩生存数＋総生存歩数を必ず併記）
- **記述参照 2 条件（主 8 条件 128 ランの外、主ゲート外、`16 × 2 = 32` ラン；`smoke` `4 × 2 = 8` ラン → 再評価総計 `160` ラン、代表決定性 `20/160` ラン）**:
  9. **`REEVAL_NOMUT_REF`**: 各系統の `W_nomut_final` を `REEVAL_LIVE` と同一条件（`div_mode = :normal`）で再評価し、`transgressive_gain`（4 ケース欠損規則・`nomut_extinct_wins` 別記）を報告。
  10. **`REEVAL_TIME_GATE`**: 各系統の `W_live_final` を `REEVAL_LIVE` と同一の共有環境・共有乱数・実 `body_flag(self)` 上で `div_mode = :time_gate`（固定外部時計 `150 <= s <= 349` のみ `allow_div = false`、それ以外は `allow_div = true`）で再評価する。`REEVAL_LIVE` との勝数・中央値差、および対 `REEVAL_FORCED_DIV` 上積み比 `(median(LIVE) - median(FORCED_DIV)) / (median(TIME_GATE) - median(FORCED_DIV))`（分母 `<= 0` なら `NA`）を記述報告する。

---

## §4 4 腕構成・負対照 32 小事例・関門 `GS-0..GS-7`

### §4.1 4 腕構成とバッチ継代（`G = 32`, `T_GEN = 1000`, `N_POP = 12`）
- 腕集合：`["INTERO_LIVE_MUT", "INTERO_OFF_MUT", "INTERO_YOKED_MUT", "INTERO_LIVE_NOMUT"]`（計 16 系統 × 4 腕 ＝ **64 系統ラン**）。外部資本台帳 `ext_capital_total == germinated_total * 300.0` を全 64 系統ラン＋全 160 再評価ランで厳密照合。

### §4.2 負対照 32 小事例（`neg_controls.jl`、テスト種子 `929601..929604` のみ）
- `s92_common/nc_common.jl` 経由の既存 21 小事例（`NC-E1a..NC-E6d`）全継承 ＋ S92-6 固有 **11 小事例（`NC-I1..NC-I11`）** ＝ **計 32 小事例**。`out/neg_controls.out` へ各 ID ちょうど 1 行＋正当 `script_sha256` 厳密 1 行（`run=`, `nc=`, `common_bed=`, `common_nc=` の 4 値）を出力：
  - `NC-I1`〜`NC-I4`, `NC-I6`〜`NC-I11`: S92-5 §4.2 完全継承（ただし `mean_A_pre < 0.09`・`S92-6` 種子 `929601..929604` 上で実施；`NC-I4` は `matter` 更新後の `mean_A` を未来参照する因果順序違反を拒否）。
  - `NC-I5`: **通常ゲートモード（`div_mode === :normal`）限定** で、`md` 非発火（`active[14] == false`）なのに `allow_div = false` を発動 → 拒否（正当な `REEVAL_NO_DIV` の `:no_div` および `REEVAL_TIME_GATE` の `:time_gate` は誤拒否しない）。

### §4.3 関門 `GS-0..GS-7`（`smoke`：テスト種子 `929601..929604` ＋ `GS-0` 回帰限定で既消費 `929501`）
- **`GS-0`（共通土台モジュール `s92_common` ビット一致回帰関門・採用可否決定ゲート）**:
  - `s92_6_run.jl` 内に明記する定数ブロック `GS0_S92_5_CFG`（`body_flag_thresh = 0.65`, `depl_start_min = 250`, `depl_start_max = 450`, `depl_len = 400`, `base_seed = 925000`, `rng_prefix = "S92-5"`, `g_smoke = 4`, `seed = 929501`, `founder_patch_sha256 = "b6ba529a84f37473a91df148350d08ca1ed92f1ac518a0a0221be2c749c77fbc"`）が `predictions.toml` `[gs0_s92_5_regression]` と完全一致すること、かつ正本ファイル `experiments/s92_5_depl_intero/out/smoke.out` の SHA-256 が凍結値 `d2692fa777f4004a25bcdce754286068114abb12369bcd99574547bd112a365f` と一致することを最初に照合する。
  - その上で `experiments/s92_common/spore_bed_common.jl` のエンジンを `GS0_S92_5_CFG` で既消費テスト種子 **`929501`** に適用し、**SHA-256 照合済みの `experiments/s92_5_depl_intero/out/smoke.out` を全項目の正本として**、種子 `929501` に関する以下すべてが **キー欠落 0・重複 0・全項目 100% ビット一致** することを検証する（1 ビット・1 項目でも不一致なら `GS-0 FAIL` として即停止し採用を中止する）：
    1. 創始担体 `FOUNDER_PATCH_929501` の正規 SHA-256。
    2. 全 4 腕（`INTERO_LIVE_MUT`, `INTERO_OFF_MUT`, `INTERO_YOKED_MUT`, `INTERO_LIVE_NOMUT`）の `INTERO_*` 行（`cum_spores`, `zero_cost`, `gen_spores`, `gen_germinated`, `gen_paid`, `first_extinct`, `alive_steps`, `dig1`）および `DIG` 行（`dig1`, `dig2`, `env_dig`）。
    3. 全 60 本の `DONOR 929501` 行（`g ∈ {0, 1, 2, 3, 32}` × `slot ∈ 1..12` の各キーにつき `donor_count` と `donor_digest`）。
    4. 全 9 条件の `REEVAL 929501` 行（`REEVAL_LIVE`, `REEVAL_OFF`, `REEVAL_YOKED`, `REEVAL_FORCED_DIV`, `REEVAL_MD_RB_OFF`, `REEVAL_DROP_RB`, `REEVAL_DROP_NONRB`, `REEVAL_NO_DIV`, `REEVAL_NOMUT_REF` の各条件名につき `wires_sha`, `paid_spores`, `alive_steps`, `end_alive`, `depl_end_alive`, `digest`, `env_digest` の全 7 項目；さらに `REEVAL_LIVE` の `flip[...]` ベクトルも含む）。
  - **回帰範囲の正直な注記**: 種子 `929501`（`G = 4`）の `W_live_final` は `rb`/`md` 辺を含まないため、`REEVAL_FORCED_DIV`・`REEVAL_MD_RB_OFF`・`REEVAL_DROP_RB`・`REEVAL_DROP_NONRB` は `REEVAL_LIVE` と同一ダイジェスト（`b4c46075...`）になる。これら反事実分岐間の区別自体は `GS-0` 単独では検出できないため、`GS-3`（反例 `{rb→m1, clock3→md}` ＋ 2 段経路 `{rb→c1, c1→md}` 単体試験）および `NC-I11` で独立担保する。
- **`GS-1`〜`GS-2`**: S92-5 §4.3 継承（連結 3 セル片・橋セル非切断・0 ビット移植・`EMPTY_0`・事前 `C_req`＆`port`・凍結鍵・2400-bit 独立検算・`md` 入辺 `KC * n_md` 課金＆二重計上ゼロ・`rb(t) → md(t+1)` 厳密 1 歩遅延・0 辺発芽 `zero_cost_spores` 分離）＋ **`mean_A_pre < 0.09` の個体生細胞限定（非生細胞サイトの `w.A` 改変不変）・等号 `0.09` が `false`・`body = ∅` で 0 除算を起こさず終了する単体検証**。
- **`GS-3`**: S92-5 §4.3 継承（主 8 条件＋記述 2 条件 `REEVAL_NOMUT_REF`, `REEVAL_TIME_GATE` の決定性・NOMUT 不変・欠損時 `germinated = 0 / ext_capital = 0.0` 台帳一致、`step_s91b!` 後の `active == nw`、`pred_pre` 値保存による勝者逆転テスト、反例 `{rb→m1, clock3→md}` の `LIVE === MD_RB_OFF` ビット一致、2 段経路 `{rb→c1, c1→md}` の 2 歩遅延 `LIVE` vs `MD_RB_OFF` 厳密一致）＋ **`REEVAL_TIME_GATE` の歩境界（`s = 149` `true`, `s = 150` `false`, `s = 349` `false`, `s = 350` `true`）単体検証** ＋ **1 ビット `rb` 反転診断 `flip_branches` が `t+1` 単体と `t+1..t+3` 累積の実分裂回数差を両方出力することの単体検証（S92-5 I-R 教訓）**。
- **`GS-4`**: S92-5 §4.3 継承 ＋ `FOUNDER_PATCH_929601` 正規 SHA-256 凍結定数 `c0998b21d6279767ade16e918155aae9d5d7f8940d40b4d40cc800d471df2a60` 独立一致 ＋ Gen 0 4 腕完全一致 ＋ Gen 0 MUT 3 腕 `bank_0` および `g = 1` 発芽初期状態ビット一致 assert。
- **`GS-5`**: 全 20 系統（評価 16 `926001..926016` ＋ テスト 4 `929601..929604`）で `shift_stat(seed, 0..32)` 33/33 全異＆`g = 32` 最小環状距離 `>= 16`、`t_depl_start(seed, 0..32) ∈ 100..200`、`shift_depl(seed, 0..32) ∈ 0..199` 全腕共有、訓練世代との重複件数出力（事前検算値 `6/20, 2/20, 0/20`）、さらにドナー生成の独立性・統一分裂制御 `!(mean_A_pre < 0.09)`・空身体即継ぎ・継ぎ回数有限・死後 0 埋めゼロを検証。
- **`GS-6`（決定性＆速度実測・完全環境指紋＋4 ファイル SHA 再利用契約）**:
  - `smoke` 実行時：テスト 4 系統（`929601..929604`）× 全 4 腕（`G_SMOKE = 4, T_GEN = 1000, N_POP = 12`）および `g_final = 3` の優勢配線に対する **全 10 再評価条件（主 8 ＋ `REEVAL_NOMUT_REF` ＋ `REEVAL_TIME_GATE` ＝ 40 ラン）** を `-t 12` と `-t 1` 逆順実サブプロセスで走らせ、全 16 系統ラン＋全 40 再評価ラン＋ドナー列ダイジェストの 100% ビット一致を検証し、`out/common_sha.txt`・`out/smoke.out`・`out/smoke.fingerprint`（既存 12 `[unchanged_refs]`＋4 スクリプト SHA＋環境指紋＋`smoke_out_sha256`）を書き出す。
  - **`gs6_reuse_check` 厳密 1 行検証（S92-5 I-R 教訓）**: `out/smoke.out` 内の `script_sha256` 行が **厳密に 1 行のみ** であり、かつ現在のディスク上 4 ファイル SHA 行と完全一致することを必須条件とする。
- **`GS-7`**: S92-5 §4.3 継承（例外保護・隔離コピー CLI 実起動・`neg_controls.out` の `script_sha256` 厳密 1 行 4 値一致・32 NC ID 厳密揃い・評価/余白/テスト/予備/既消費/未使用主列種子の交差 0・`NA`/`isfinite`・`[unchanged_refs]` 1 桁改変拒否・`GS-6` 再利用拒否自己検証［**`smoke.out` への `script_sha256` 2 行注入（`smoke_out_sha256` 一致状態含む）および `s92_common` 1 桁改変の両拒否テストを含む**］）。

---

## §5 集計指標・事前予測（`E0`〜`E3d`）・6 区分進行ゲート

### §5.1 必須報告指標（全 4 腕・世代推移 `g = 0..31`・各フェーズ個別計時）
1. **主指標・副指標**: 後期 8 世代 `late_spores (g = 24..31)`・全 32 世代 `cum_spores`・`zero_cost_spores`・ペア比較勝数（`E2a`, `E2b`, `E2c`；Holm `13/16` 参考併記）。「後期逆転」注記は各 `E2a/E2b/E2c` ごとに独立判定（当該比較が `>= 12/16` 勝かつ `median(Δ_cum) <= 0`）。
2. **機構再評価 10 条件（`g = 32`, `N_REEVAL = 12`）**: `E3a..E3d` 各勝数・中央値差、副診断 `DROP_RB`/`DROP_NONRB`、`transgressive_gain`（`W_live_final` vs `W_nomut_final`、4 ケース欠損規則・`nomut_extinct_wins` 別記）、記述参照 `REEVAL_NO_DIV`（胞子＋枯渇最終歩生存数＋1000 歩生存数＋総生存歩数）、および固定時刻外部時計ベンチマーク **`REEVAL_TIME_GATE`**（`REEVAL_LIVE` との勝数・中央値差、対 `FORCED_DIV` 上積み比、重複枯渇窓 `200..299` を踏まえた相対位置づけ）。
3. **相別 ON 率分離診断（`mean_A_pre < 0.09`、集計単位・境界規則の完全固定）**:
   - 対象：`INTERO_LIVE_MUT` の全評価系統（`926001..926016`）、世代 `g = 0..31`・全スロットにおいて、**歩頭で非空身体を評価した個体歩数（`!life.dead && !isempty(body)`）** を分母、そのうち `body_flag == true`（`mean_A_pre < 0.09`）となった個体歩数を分子とする。
   - **系統別（per-seed）出力**: 各評価系統ごとに供給期・枯渇期・回復期の ON 率（分母 0 の相は `NA`）、相分離差 `diff(seed) = ON_depl(seed) - ON_supply(seed)`（いずれかが `NA` なら `NA`）、および系統別低分離フラグ `low_sep(seed) = (diff(seed) < 0.15)`（差がちょうど `0.15` は `false`、`NA` 件数は別記）を出力する。
   - **集約出力と診断フラグ**: 全 16 系統の有効 `diff(seed)` の中央値 `median_phase_sep_diff`、`low_sep_seed_count`（`/16`、`NA` 系統数別記）、および全 16 系統の全評価個体歩を合算したプール相別 ON 率・差 `pooled_phase_sep_diff` を併記する。集約診断フラグ **`phase_sep_insufficient`** は **「`median_phase_sep_diff < 0.15`（有効系統 0 を含む；ちょうど `0.15` は `false`）」** で立て、`true` の場合は「新評価種子で十分な相分離が得られなかった」と明示出力する。
4. **経路別占有率・実効分裂抑制率・3 段階出現率検出力監査・1 ビット `rb` 反転診断**: S92-5 §5.1 完全継承。1 ビット `rb` 反転診断は各代表歩頭（`slot 1..12` 昇順・各スロット最大 5 歩・系統最大 60 歩）について、**翌歩 `t+1` 単体および `t+1..t+3` 累積の両方の `md` 発火差と実分裂回数差** を必ず出力する。
5. **`YOKED` 3 系列監査・基本進化統計・各フェーズ個別計時**: S92-5 §5.1 完全継承（外部資本台帳は実 `germinated` ベース）。

### §5.2 事前予測（`predictions.toml` 凍結対象・事前予想ラベル明記）
- **`E0`（全関門・32 NC・完全性・決定性；予想 `HIT`）**: 凍結ファイル・既存 12 `[unchanged_refs]` 一致、`GS-0..GS-7` 全 PASS（`GS-0` S92-5 `929501` 100% ビット一致含む）、32 NC 各ちょうど 1 回拒否確認（正当 4 値 `script_sha256` 厳密 1 行）、64/64 系統ラン＋160/160 再評価ラン（主 128 ＋記述参照 32）valid/finite・外部資本台帳（実 `germinated * 300.0`）一致・Gen 0 4 腕一致（MUT 3 腕 `bank_0` 一致）、かつ代表 2 種子（`926001, 926002`）の **`8/64` 系統ラン＋`20/160` 再評価ラン（主 16 ＋記述参照 4）** が単スレッド逆順で完全ビット一致。
- **`E1`（Gen 0 健全性；予想 `HIT`）**: `INTERO_LIVE_MUT` で Gen 0 有償胞子 0（＝`bank_0` 空・即絶滅）系統数が **`<= 5/16`**。
- **`E2a`（主仮説 A・対 `OFF`；予想 `HIT`）**: 後期 `late_spores (g = 24..31)` で `INTERO_LIVE_MUT > INTERO_OFF_MUT` が **`>= 12/16` 勝**（片側 $p = 0.0384$、Holm `13/16` 参考併記）。
- **`E2b`（主仮説 B・対 `YOKED`；予想 `HIT`）**: 後期 `late_spores (g = 24..31)` で `INTERO_LIVE_MUT > INTERO_YOKED_MUT` が **`>= 12/16` 勝**。
- **`E2c`（主仮説 C・対 `NOMUT`；予想 `HIT`）**: 後期 `late_spores (g = 24..31)` で `INTERO_LIVE_MUT > INTERO_LIVE_NOMUT` が **`>= 12/16` 勝**。
- **`E3a`（機構再評価 A・対 `OFF`；予想 `HIT`）**: `g = 32` で `REEVAL_LIVE > REEVAL_OFF` が **`>= 12/16` 勝**。
- **`E3b`（機構再評価 B・対 `YOKED`；予想 `HIT`）**: `g = 32` で `REEVAL_LIVE > REEVAL_YOKED` が **`>= 12/16` 勝**。
- **`E3c`（機構再評価 C・対 `FORCED_DIV`；予想 `HIT`）**: `g = 32` で `REEVAL_LIVE > REEVAL_FORCED_DIV` が **`>= 12/16` 勝**。
- **`E3d`（機構再評価 D・対 `MD_RB_OFF`；予想 `HIT`）**: `g = 32` で `REEVAL_LIVE > REEVAL_MD_RB_OFF` が **`>= 12/16` 勝**。
- **事前予想ゲートと不確実性の誠実開示**: 事前予想ゲートは `STAGE6_INTERO_PASS` として凍結するが、`dev_log.md` での供給期 ON 率上昇（`0.66..0.90`、`929604` 差 `+0.078`）および `PHASE_ORACLE`/`ORACLE_BODY` 非実行により、新評価種子での相分離不足・`MISS`・`STAGE6_PARTIAL_HOLD`・`HOLD_NO_INTERO_GAIN` に終わる可能性は十分にあり、外れた予測は事後書き換えなくそのまま報告する。

### §5.3 段階 6 進行ゲート（6 区分・厳密優先順・仕様/TOML 完全一致）
1. **`STOP_REDESIGN`**: 正当 `script_sha256` 下で 32 小事例（`NC-E1a..NC-E6d` ＋ `NC-I1..NC-I11`）の 1 件以上が誤受理（`ACCEPTED_UNEXPECTEDLY`）。
2. **`INVALID`**: 誤受理は確認されていないが、`E0` 要件のいずれかが未達または判定不能（`GS-0` 不一致を含む）。
3. **`HOLD_GEN0_COLLAPSE`**: `E0` 通過だが `E1` 未達（`INTERO_LIVE_MUT` で Gen 0 即絶滅系統が `>= 6/16`）。
4. **`STAGE6_INTERO_PASS`**: `E0` 通過 かつ `E1` 通過 かつ `E2a ∧ E2b ∧ E2c`（各 `>= 12/16`）かつ `E3a ∧ E3b ∧ E3c ∧ E3d`（各 `>= 12/16`）。
5. **`STAGE6_PARTIAL_HOLD`**: `E0` 通過 かつ `E1` 通過 かつ `E2a ∧ E2b ∧ E2c`（各 `>= 12/16`）だが、`E3a..E3d` のうち 1 つ以上が `< 12/16`。必ず `partial_label`（`E3a ∧ E3b ∧ E3c` 通過かつ `E3d` のみ未達なら `COUPLED_UNSEPARATED`、それ以外は `E3_INCOMPLETE`）および `e3_missing` を併記する。
6. **`HOLD_NO_INTERO_GAIN`**: `E0` 通過 かつ `E1` 通過 だが、`E2a`, `E2b`, `E2c` のうち 1 つ以上が `< 12/16`。必ず `e2_passed_components`（例：`E2a,E2b` や `none`）を併記する。
