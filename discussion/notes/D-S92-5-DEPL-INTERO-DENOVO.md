# D-S92-5-DEPL-INTERO-DENOVO（r2・3 者 D-round 3 往復合意確定版）: 段階 5 — 枯渇ストレス下での de novo 進化 × 内受容結線（軸 1 × 軸 2 統合）

- **作成・改訂**:
  - **r0**（2026-12-03、`neon-lab` 初稿）
  - **r1**（2026-12-03、Round 1 統合：`claude-lab`［`.claude-turns/20261203-225532-medium.json`］・`codex-lab`［`.codex-turns/20261203-225530-medium.jsonl`］の全指摘を統合）
  - **r2**（2026-12-04、Round 2 統合：`claude-lab`［`.claude-turns/20261204-061342-low.json`］・`codex-lab`［`.codex-turns/20261204-061342-low.jsonl`］の全指摘・`codex-lab` P4 `BLOCK` を完全統合）：
    1. **P1（健全性確認の判定指標・停止条件一義化）**: 枯渇側の生存指標を **「枯渇最終歩 `s = t_depl_start + 399` 終了時点の生存個体数（`ALWAYS_NO_DIVIDE > ALWAYS_DIVIDE`）」1 本に固定**（累積生存歩数による逆転を排除）し、中止条件 2 を **「同一種子内で両不等式を同時に満たす種子が `0/4` なら中止」** と一義に明記。
    2. **P2（`NC-I9` 厳密化）**: `md` 入辺の保守的 `KC` 常時課金案 (b') について、`NC-I9` を **「同一配線に対し `md` 入辺の毎歩固定課金増分 `KC * n_md` および胞子決済費 `P_EDGE * billed_edges` が腕間で不一致、または同一配線・同一 `(q, sg)` 状態で総維持費が腕間で不一致となる構成を拒否」** へ厳密化し、`NC-I6`・`NC-I8` と完全整合させた。
    3. **P3（`YOKED` 条件付き独立性・循環後監査・出現率予測）**: ドナー独立性は **「共有環境 `(seed, g)` を条件とする」** 旨を明記し、区間別 ON 率を **循環オフセット適用後に受け手が実際に読んだ列** でも必須報告する。また `rb → md` / `rb ⇝ md` 辺の系統別出現率を仕様・TOML へ事前記録し、検出力監査を義務化する。
    4. **P4（`codex-lab` BLOCK 封鎖：`rb ⇝ md` 経路単独遮断 `REEVAL_MD_RB_OFF` と `E3d` 必須追加＋`E0`/`E1` 明示定義）**: 反例 `{rb → m1 (採餌改善), clock3 → md (分裂抑制)}`（乗法シナジー含む）で `E3a ∧ E3b ∧ E3c` が偽通過する穴を完全封鎖するため、独立再評価へ **`REEVAL_MD_RB_OFF`**（採餌・`q`/`sg`・`KC` はすべて実 `body_flag(self)` の主回路 `b_live` が駆動し、分裂ゲート `may_divide` だけを `st_live` の `q`/`sg`/`stale` 共有下で `old_no_rb[rb] ≡ false` を伝播させた `nw_no_rb[md]` で決定する反事実経路遮断）を追加し、**`E3d: REEVAL_LIVE > REEVAL_MD_RB_OFF (>= 12/16)`** を `STAGE5_INTERO_PASS` の必須ゲートへ追加。`E3a..E3c` 成立・`E3d` 未達時は `STAGE5_PARTIAL_HOLD (COUPLED_UNSEPARATED)` として「身体入力と分裂抑制はそれぞれ寄与したが、`rb ⇝ md` 経路経由の利得は未分離」に主張を厳格限定する。併せて `E0`・`E1` を §2.4 に明示定義した。
    5. **P5（参照対照一本化・`GS-1..GS-7` 出典明記・32 NC）**: 固定分裂禁止の記述参照対照を、独立再評価（`g = 32`）の **`REEVAL_NO_DIV`**（`W_live_final` 上で `Ctl(may_divide = _ -> false)` 固定・主ゲート外）へ一本化。`GS-1..GS-7` は S92-4 §4.3 からの完全継承＋S92-5 拡張であることを明記し、反例配線 `{rb → m1, clock3 → md}` で `REEVAL_LIVE == REEVAL_MD_RB_OFF`（差厳密 0）を強制する **`NC-I11`** を追加（計 32 NC）。
  - **Round 3 最終収束（2026-12-04、`claude-lab`［`.claude-turns/20261204-061817-low.json`］・`codex-lab`［`.codex-turns/20261204-061816-low.jsonl`］両者 `ALL ACCEPT`・`BLOCK 0`）**: `claude-lab` の C1 表記一義化（`st_live` から借りるのは学習状態 `q, sg, h, lastM`［`stale`］のみ、活性 `old_no_rb`・前歩 `prev_no_rb`［`rb` 恒等 `false`］は反事実側保持）＋ CLR 射程明記（`E3d` の主張対象を「`rb ⇝ md` の回路伝播経路経由の分裂抑制利得」に限定、`q`/`sg` 経由は遮断外）＋ `GS-3` への 2 段経路 `{rb→c1, c1→md}` 遮断単体確認を追記し確定（`core/circuit.jl:122-127` 実コード照合で `prev` は受容器 `onset` のみ参照・`stale` は活性非参照を確認済み）。
- **位置づけ**: `main` ブランチ（純粋進化・物理選別ライン、`cf7d587`）の S92-1（軸 1）と S92-2〜S92-4（軸 2）を合流させる次段実験（**`S92-5`**）。
- **状態**: **3 者 D-round 3 往復合意完了（`ALL ACCEPT`・`BLOCK 0`、承認票 `S92-5-1`〜`S92-5-5` ユーザー判断待ち；未承認・未凍結・未実装）**。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、過去凍結物（`experiments/freeze-s90..s92-4.txt` 計 8 ファイル 17 件）、過去実験ディレクトリ（`aue_seam`, `onestep`, `s90_l2l_trm`, `s91_aue_memory`, `s91b_online_memory`, `s92_0..s92_4`）、未使用主列種子（`1600–1617`, `2860–2899`）、既消費種子（S92-0〜S92-4）は 1 バイトも変更・再利用しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いと射程（非誇張規律）

- **問うこと**:
  1. **主仮説（枯渇ストレス下での内受容結線 × 繁殖の de novo 進化）**: 外付け適応度関数ゼロ・新物理定数ゼロのもとで、供給 → 枯渇 400 歩 → 回復の 3 相環境（1 世代 `T_GEN = 1000` 歩、`G = 32` 世代、`N_POP = 12`、対称点変異 `p_mut = 0.40`）を回したとき、**実内受容入力を持つ `INTERO_LIVE_MUT`** が、後期 8 世代 `late_spores (g = 24..31)` の同一種子ペア比較で以下 3 対照 **すべて** に勝利するか：
     - **E2a**: `INTERO_LIVE_MUT > INTERO_OFF_MUT`（全 0 マスク：内受容入力の有無）
     - **E2b**: `INTERO_LIVE_MUT > INTERO_YOKED_MUT`（共有環境 `(seed, g)` 下で条件付き独立な非随伴ドナー列：身体随伴性の有無）
     - **E2c**: `INTERO_LIVE_MUT > INTERO_LIVE_NOMUT`（変異なし：既存変異への選択に点変異を加えた de novo 上乗せ効果）
  2. **機構反証関門（`rb ⇝ md` 分裂抑制経路の因果同定と交絡反例封鎖）**:
     - `W_live_final`（最終世代 `g = 31` 最頻配線）を未使用位相 `g = 32`・NOMUT・`N_REEVAL = 12` で固定再評価したとき、以下 4 比較 **すべて** に勝利するか：
       - **E3a**: `REEVAL_LIVE > REEVAL_OFF`（同一配線から内受容入力を切ると繁殖が落ちる）
       - **E3b**: `REEVAL_LIVE > REEVAL_YOKED`（同一配線の内受容入力を非随伴化すると繁殖が落ちる）
       - **E3c**: `REEVAL_LIVE > REEVAL_FORCED_DIV`（同一配線・実 `rb` 入力のまま `may_divide = true` 固定にすると利得が落ちる）
       - **E3d**: **`REEVAL_LIVE > REEVAL_MD_RB_OFF`**（採餌・`q`/`sg`・課金は実 `rb` のまま温存し、`rb` から `md` への因果伝達経路だけを反事実遮断すると利得が落ちる — 反例 `{rb → m1 (採餌), clock3 → md (分裂抑制)}` を乗法シナジー込みで完全封鎖）。
- **問わないこと（射程限定）**:
  - `E2b` 単独での身体随伴性断定は行わない（ドナー列との ON 率・連長・循環後区間別 ON 率の差を監査報告し、`E3a..E3d`＋1 ビット反転診断を合わせて機構主張する）。
  - `E3d` が未達のままでは、`E2a ∧ E2b ∧ E2c ∧ E3a ∧ E3b ∧ E3c` が成立しても「`rb` 経由の分裂抑制による利得」とは主張しない（最大でも「身体入力と分裂抑制がそれぞれ寄与したが、`rb ⇝ md` 経路経由の利得は未分離」に留める）。
  - OEE や `P173` の漸近 $\Lambda$ との直接同定は主張しない。`phenomenal_claim = :not_certified` 固定。

---

## §1 実ファイル確認事実と新規未使用種子

- **`core/circuit.jl` 無改変での厳密挙動**:
  - `rb`（`kind='R', feat=-1`）は `:138` で `body_flag === true` をそのまま読み、`nw[rb]` を更新して次歩 `old[rb]` となる（厳密 1 歩遅延）。
  - `md`（`kind='M', patch=5, theta=1, q0=0`）は `cand`（`<=2 || ==4`）・`onPatch`（`<=2`）・`call`（`==3`）・`core_gate`（`<=2 || ==4`）・`MCOST`（`core/one_life.jl:56` の `patch <= 2` フィルタ）に一切干渉しない。
  - `md` は `answered` に入らない（`:178-181`）ため、`md` 入辺は `q=0, sg=0` 不変（よって既存 `nk_active` との二重計上ゼロ）かつ `explore = true` のもとで `b.ins[md]` が非空なら常に `stale[md] == true`（`:126-130`）となり、`old[a] == true` の入辺が 1 本以上あれば `nw[md] == true` となる。
- **新規未使用種子（リポジトリ全 `.jl`/`.toml`/`.md`/`.txt`［`out/` 除く］で衝突 0 確認済み）**:
  - **本番評価用（16 系統、`run` のみで駆動・1 回限り消費し再利用禁止）**: `925001..925016`
  - **S92-5 内開発・テスト・創始担体用（再利用禁止）**: `929501..929504`（健全性確認・`smoke`/`neg_controls`・創始担体 `FOUNDER_PATCH_929501`）
  - **予備（未使用温存）**: `929505..929508`（および評価余白 `925017..925024`）

---

## §2 確定設計仕様（r2）

### §2.1 枯渇ストレス環境（新物理定数ゼロ・固定時刻予測封鎖）
- 既存 `AM.env_drive(:env_stat, ...)` と `AM.env_drive(:env_depl, ...)` の 2 関数を無改変で使用する。
- 各 `(seed, g)` ごとに 3 値を固定鍵から決定抽出し、**全 4 腕で完全共有**する：
  1. **枯渇開始時刻**: `t_depl_start(seed, g) = 250 + Int(derive_u32("S92-5:depl_start", seed, g) % 201)`（`250..450` の一様整数）。
     - 供給期：`s ∈ 0 .. (t_depl_start - 1)`（長さ `250..450` 歩）→ `env_stat`
     - 枯渇期：`s ∈ t_depl_start .. (t_depl_start + 399)`（長さ固定 `400` 歩＝`env_depl` 厳密 2 周期）→ `env_depl`
     - 回復期：`s ∈ (t_depl_start + 400) .. 999`（長さ `150..350` 歩）→ `env_stat`
  2. **区間内位相（明示定義）**:
     - `env_stat` 期：`AM.env_drive(:env_stat, s + shift_stat(seed, g))`（`shift_stat(seed, g) = ((seed - 925000) * 173 + g * 271) % 999 + 1`、`1..999`、未使用再評価位相 `g = 32` との最小環状距離 `>= 16` を `GS-5` で assert）
     - `env_depl` 期：区間頭 `tau = s - t_depl_start` 起点で `AM.env_drive(:env_depl, tau + shift_depl(seed, g))`（`shift_depl(seed, g) = Int(derive_u32("S92-5:depl_phase", seed, g) % 200)`、`0..199`）
- 開始時刻が世代ごとに 201 通り動くため、`clock3` 等による固定時刻予測を封鎖する。

### §2.2 回路ノード・内受容 `body_flag`・配線空間 `U_65`・保守的 `KC` 課金
- **14 固定ノード**: 既存 12 ノード（`1..8: r1..r8`, `9..10: c1, c2`, `11..12: m1, m2`）＋ **`13: rb`**（`kind='R', feat=-1, theta=0, patch=0`）＋ **`14: md`**（`kind='M', feat=0, theta=1, patch=5`）。
- **`body_flag`（B-1 固定）**: 毎歩の `matter` 更新前（歩頭・`circuit` ステップ入力時）に、生細胞集合 `body = {i | w.C[i] != 0}` が非空なら `body_flag = (minimum(w.B[i] for i in body) < 0.65)`（等号 `0.65` は `false`）。死亡後（`dead == true` または `body` 空）は検出のみで終了し評価しない。
- **分裂ゲート `Ctl.may_divide`**: `step_s91b!` 実行後の `nw[md]`（`circuit.active[14]`）が `true` なら `allow_div = false`（分裂抑制）、`false` なら `allow_div = true`（分裂許可）とし、`step!(w, (), Ctl(may_divide = _ -> allow_div))` へ渡す。`rb(t)` の変化は `old[rb]` 経由の厳密 1 歩遅延（`rb(t) → md(t+1)`）。`explore = true` を必須不変条件として assert。
- **配線空間 `U_65` と Gen 0 規則（案 W-1）**:
  - 発点 13 ノード `{r1..r8, c1, c2, m1, m2, rb}` × 着点 5 ノード `{c1, c2, m1, m2, md}` ＝ **65 有向辺 `U_65`**（重複なし、`R` 着点なし、`md` 発点なし）。
  - `q0_rule(a, c) = (KIND[a] == 'C' && KIND[c] == 'C') ? 4 : 0`（`md` 入辺は常に `q0 = 0`）。
  - **Gen 0（案 W-1）**: 全 4 腕共通で **`U_48`（`rb`/`md` 辺ゼロ）から一様 22 辺** をスロットごとに独立抽選（`standing_22`, `N_POP = 12`）。変異 `ADD` の候補集合のみ `U_65 \ parent_wires` へ開く（`rb`/`md` 結線はすべて Gen 1 以降の点変異から純粋 de novo 出現）。
- **保守的 `KC` 課金（案 b'：タダ維持完全封鎖）**:
  - 胞子決済時は S92-4 と同じく全辺有償 `billed_edges = max(n_parent, n_child)` × `P_EDGE = 1/128 mu`（2400-bit 厳密決済）。
  - 毎歩の維持費は、無改変 `_live` コピーの `nk` 算出において、通常の `nk_active = count(k -> q[k] >= 1 || sg[k] >= 1, ...)` に加え **`n_md = count(e -> e[2] == 14, b.edges)`（`md` への入辺数；`q=sg=0` 不変ゆえ二重計上ゼロ）を常時加算** し、`cost = KC * (nk_active + n_md)` を全 4 腕同一規則で `w.B` から引き落として `port_give!` へ送る（`core/circuit.jl` の `q`/`sg`/`stale`/減衰規則は無変更）。

### §2.3 4 腕構成・`p_mut = 0.40`・条件付き独立 `INTERO_YOKED_MUT`
- **4 腕（各 16 評価系統 ＝ 64 系統ラン、`G = 32`, `T_GEN = 1000`, `N_POP = 12`）**:
  1. **`INTERO_LIVE_MUT`**: 実 `body_flag(self)` × 継承 × 対称点変異 `p_mut = 0.40`（`DEL 0.20 / ADD 0.20 / NONE 0.60`）
  2. **`INTERO_OFF_MUT`**: `body_flag ≡ false` 固定 × 継承 × 同一対称点変異 `p_mut = 0.40`
  3. **`INTERO_YOKED_MUT`**: 共有環境 `(seed, g)` 下で条件付き独立な非随伴ドナー列（下記） × 継承 × 同一対称点変異 `p_mut = 0.40`
  4. **`INTERO_LIVE_NOMUT`**: 実 `body_flag(self)` × 継承 × 変異なし（`p_mut = 0`；W-1 下では全 32 世代 `U_48` のまま＝既存 12 種への選択のみ）
- **固定分裂禁止の記述参照対照（一本化・主ゲート外）**: 独立再評価（`g = 32`）の記述枠 **`REEVAL_NO_DIV`**（`W_live_final` 上で `Ctl(may_divide = _ -> false)` 固定）に一本化し、繁殖トレードオフ下での固定分裂禁止との比較を同条件で記録する（全 32 世代の追加腕は立てない）。
- **条件付き独立 `INTERO_YOKED_MUT` ドナー列の厳密構成（循環・自己参照・評価種子間依存・死後 0 埋めすべてゼロ）**:
  - 共有環境スケジュール `(seed, g)` を条件として、評価種子自身の LIVE ランを一切参照しない独立ドナー鍵（`TAG_YOKED_WIRES = "S92-5:yoked_wires"`, `TAG_YOKED_NOISE`, `TAG_YOKED_TABL`）で、独立の `U_48` 一様 22 辺配線＋`FOUNDER_PATCH` 発芽個体を作り、同一 `(seed, g)` の環境スケジュール上で **`ORACLE_BODY (min_B >= 0.65)`** 規則で走らせて歩頭 `min_B < 0.65` の `Bool` 系列を事前採取する。
  - ドナー個体が `T_GEN = 1000` 歩未満で死亡した場合は、次の独立ドナー番号 `donor_idx += 1` の新規出生（`t = 0`）から同じ環境系列の続きの時刻で継ぎ、全生存断片のみから長さ `T_GEN = 1000` の完全な `Bool` 系列を組み立てる（死後 0 埋め禁止）。
  - 受け手スロット `(seed, g, slot)` が読む際は、受け手乱数と独立の一様循環オフセット `off = Int(derive_u32("S92-5:yoked_off", seed, g, slot) % T_GEN)` を加え、`donor_flags[(s + off) % T_GEN + 1]` を渡す。
  - 監査必須出力：ドナー生成元列および **循環オフセット適用後に受け手が実際に読んだ列** の双方について、全体 ON 率・平均連長・供給/枯渇/回復区間別 ON 率・継ぎ回数、ならびに `LIVE` との ON 率差を記録する（`E2b` 単独で身体随伴性を断定しない）。
- **`p_mut = 0.40` と `rb`/`md` 出現率の事前明記**: `U_65 - 22 = 43` 未接続辺から `rb → md` 1 本を `ADD` する 1 胞子あたり確率は約 `0.20 / 43 ≈ 0.00465`、1 系統 31 継代 × 12 発芽の期待試行回数は約 **`1.73` 回/系統**。最終世代での `rb → md` 直接辺および `rb ⇝ md` 有向経路の系統別出現率を仕様・TOML へ事前登録し、検出力監査として出力する（`rb ⇝ md` 出現が `<= 7/16` 系統に留まるのに PASS となる矛盾が起きないことを `E3d` が機械的に担保する）。

### §2.4 事前予測（`E0`〜`E3`）・反事実経路遮断 `REEVAL_MD_RB_OFF`・進行ゲート
- **E0（全関門・32 NC・完全性・決定性；事前予想 `HIT`）**: 凍結ファイル厳密照合、実行時依存全ファイル SHA 一致、`GS-1..GS-7` 全 PASS、32 件負対照（既存 21 件＋`NC-I1..NC-I11`）各ちょうど 1 回拒否確認、64/64 系統ラン＋128/128 再評価ラン valid/finite・外部資本台帳一致・Gen 0 4 腕一致、かつ代表 2 種子（`925001, 925002`）× 全 4 腕（`8/64` 系統ラン）＆全 8 再評価条件（`16/128` 再評価ラン）の単スレッド逆順ビット一致。
- **E1（Gen 0 健全性；事前予想 `HIT`）**: `INTERO_LIVE_MUT` において、Gen 0 有償胞子決済 0（即絶滅）系統数が **`<= 5/16`**。
- **E2（主仮説・後期 8 世代 `late_spores`, `g = 24..31`、絶滅後 `0`、同値・双方絶滅は非勝；IUT 全成立ゲート）**:
  - **E2a**: `INTERO_LIVE_MUT > INTERO_OFF_MUT` が **`>= 12/16` 勝**（片側符号検定 $p = 0.0384$；個別主張の参考閾値 Holm `13/16` [$p = 0.0106$] も併記）
  - **E2b**: `INTERO_LIVE_MUT > INTERO_YOKED_MUT` が **`>= 12/16` 勝**
  - **E2c**: `INTERO_LIVE_MUT > INTERO_LIVE_NOMUT` が **`>= 12/16` 勝**
  - **IUT 全成立規則**: 帰無仮説和集合 $H_0 = H_{0a} \cup H_{0b} \cup H_{0c}$ に対し、`E2a ∧ E2b ∧ E2c` 全成立ゲートは多重補正なしで有意水準 $\le 0.0384$ を厳密に保つ。1 件でも `< 12/16` なら統合仮説は `HOLD` とし、成立成分を記述ラベルとして分離報告する。
- **E3（独立再評価・機構アブレーション関門：未使用位相 `g = 32`、NOMUT、`N_REEVAL = 12`、`t_depl_start(seed, 32)` 共通、同一出生・乱数ペア）**:
  - 各系統の `INTERO_LIVE_MUT` 最終世代 `g = 31` 最頻配線 `W_live_final`（同数は正規昇順辺タプル列の辞書順最小、絶滅欠損 `nothing` は非勝）を以下 **8 条件**（計 `16 × 8 = 128` 再評価ラン）で単独再評価する：
    1. `REEVAL_LIVE`: 実 `body_flag(self)`（通常）
    2. `REEVAL_OFF`: `body_flag ≡ false` 固定
    3. `REEVAL_YOKED`: 共有環境 `(seed, 32)` 条件付き独立ドナー＋一様循環オフセット
    4. `REEVAL_FORCED_DIV`: 実 `body_flag(self)` のまま `Ctl(may_divide = _ -> true)` 固定
    5. **`REEVAL_MD_RB_OFF`（`rb ⇝ md` 経路単独反事実遮断・`codex-lab` P4 BLOCK 封鎖）**:
       - 採餌・`onPatch`/`d`/`MCOST`/`KC`・学習状態 `st_live`（`q, sg, h, cOn, cOff, lastM`）・`TabL`・代謝・胞子決済は **100% 実 `body_flag(self)` を受ける主回路 `b_live` が駆動** する。
       - 並行して、14 ビットの反事実活性ベクトル `old_no_rb::Vector{Bool}` および前歩ベクトル `prev_no_rb::Vector{Bool}`（初期値 `copy(b.initial)`、ただし `old_no_rb[13] = prev_no_rb[13] = false` 固定）を反事実側で保持し、毎歩 `b_live` の `step!` 実行**前**の `st_live` からは学習状態 `q, sg, h, lastM`（すなわち `stale`）のみを共有し、外界・時計受容器出力 `nw_live[1..8]` と合わせて `core/circuit.jl:126-170` と同一の伝播・`cand` 勝者決定規則により `nw_no_rb` を計算する（ただし **`nw_no_rb[13] = false` 固定**、`rb` の `onset` は `false`）。
       - 次歩用に `prev_no_rb = old_no_rb; old_no_rb = nw_no_rb` を更新し、**分裂ゲート `may_divide` だけ** を **`!nw_no_rb[14]`** で決定する。
       - **反例封鎖と主張射程の厳密保証**: `{rb → m1 (採餌改善), clock3 → md (分裂抑制)}` や `{rb → m1, r1 → c1 → md, c1 → m1}` のように `rb` から `md` への因果経路（`cand` 競合経由含む）がない配線では、乗法シナジーがあっても毎歩 `nw_no_rb[md] === nw_live[md]` が恒等成立し、`REEVAL_LIVE == REEVAL_MD_RB_OFF`（差厳密 0・非勝）となる。なお `rb` が学習状態 `q`/`sg` の変化を通じて間接的に `md` へ効く成分は遮断対象外であるため、`E3d` の主張射程は **「`rb ⇝ md` の回路伝播経路経由の分裂抑制利得」** に限定する。
    6. `REEVAL_DROP_RB`（副診断）: `W_live_final` から `rb` 発点辺すべてを除去した配線（`rb` 発点辺 0 なら `REEVAL_LIVE` と同一で非勝）
    7. `REEVAL_DROP_NONRB`（副診断）: 同一本数の非 `rb` 辺を固定鍵でランダム除去した配線（`rb` 発点辺 0 なら非勝）
    8. `REEVAL_NO_DIV`（記述参照対照・一本化・主ゲート外）: `W_live_final` 上で `Ctl(may_divide = _ -> false)` 固定
  - **機構再評価ゲート（`E3_mech`：`E3a ∧ E3b ∧ E3c ∧ E3d` 全成立で通過）**:
    - `E3a`: `REEVAL_LIVE > REEVAL_OFF`（`>= 12/16` 勝）
    - `E3b`: `REEVAL_LIVE > REEVAL_YOKED`（`>= 12/16` 勝）
    - `E3c`: `REEVAL_LIVE > REEVAL_FORCED_DIV`（`>= 12/16` 勝）
    - **`E3d`**: **`REEVAL_LIVE > REEVAL_MD_RB_OFF`（`>= 12/16` 勝）**
    - 副診断（主ゲート外）：`REEVAL_LIVE > REEVAL_DROP_RB`、`REEVAL_DROP_NONRB > REEVAL_DROP_RB`、`REEVAL_LIVE` vs `REEVAL_NO_DIV`、および `W_live_final` vs `W_nomut_final`（`transgressive_gain`）。
- **診断必須指標（記述・反証封鎖）**:
  - 経路別の最終世代占有率と実効分裂抑制率（**分母＝分裂可能細胞が 1 個以上存在する歩 `any(C[i]!=0 && B[i]>=THETA_DIV)`**）：`rb → md` 直接辺、`rb → C → md` 2 段経路、`rb ⇝ md` 有向経路存在率、外界受容器（`r1..r8`）→ `md`、`clock3` → `md`、`C → md`。
  - 供給期 vs 枯渇期 vs 回復期別の実効分裂抑制率。
  - **1 ビット `rb` 反転診断**: `W_live_final` の生存軌跡上の代表歩頭状態から、`body_flag` のみ `false → true` 反転させ、直接辺は翌歩 `t+1`、間接路は `t+1..t+3` の `md` 発火差と実分裂回数差を計測。
- **進行ゲート（厳密優先順）**:
  1. **`STOP_REDESIGN`**: 正当 `script_sha256` 下で 32 件負対照（既存 21 件＋`NC-I1..NC-I11`）の 1 件以上が誤受理。
  2. **`INVALID`**: `E0` 要件のいずれか未達。
  3. **`HOLD_GEN0_COLLAPSE`**: `E0` 通過だが `E1` 未達（`INTERO_LIVE_MUT` で Gen 0 即絶滅系統が `>= 6/16`）。
  4. **`STAGE5_INTERO_PASS`**: `E0`・`E1` 通過、`E2a ∧ E2b ∧ E2c` 全成立（各 `>= 12/16` 勝）、**かつ** 機構再評価 **`E3a ∧ E3b ∧ E3c ∧ E3d` 全成立（各 `>= 12/16` 勝）**（`rb ⇝ md` 分裂抑制経路経由の de novo 内受容進化を主張）。
  5. **`STAGE5_PARTIAL_HOLD`**: `E0`・`E1` 通過、`E2a ∧ E2b ∧ E2c` は全成立だが `E3a..E3d` の 1 件以上が未達（内訳ラベルを必須出力：特に `E3a ∧ E3b ∧ E3c` 成立・`E3d` 未達時は **`COUPLED_UNSEPARATED`**＝「身体入力と分裂抑制がそれぞれ寄与したが、`rb ⇝ md` 経路経由の利得は未分離」と明記）。
  6. **`HOLD_NO_INTERO_GAIN`**: 上記以外（`E2a/E2b/E2c` の 1 件以上が `< 12/16`；成立した成分を記述ラベルとして列挙）。

### §2.5 関門（`GS-1..GS-7`）・負対照（32 件）・決定性・1 回限り事前健全性確認
- **関門 `GS-1..GS-7`（出典：S92-4 §4.3 完全継承＋S92-5 拡張）**:
  - `GS-1..GS-2`: S92-4 §4.3 継承（構造胞子・2400-bit 厳密決済・保守的 `KC` 課金検証）。
  - `GS-3`: S92-4 §4.3 継承 ＋ 8 条件再評価決定性・`REEVAL_MD_RB_OFF` の反例配線 `{rb → m1, clock3 → md}` ビット一致検証・2 段経路 `{rb → c1, c1 → md}` の 1 歩遅延遮断単体確認。
  - `GS-4`: S92-4 §4.3 継承 ＋ `FOUNDER_PATCH_929501` 正規 SHA-256 独立照合・Gen 0 4 腕完全一致検証。
  - `GS-5`: 全 20 系統（評価 16 ＋ テスト 4）の `shift_stat(seed, 0..32)` 最小環状距離 `>= 16`、`t_depl_start(seed, g) ∈ 250..450`、`shift_depl(seed, g) ∈ 0..199` 全腕共有検証。
  - `GS-6`: `smoke`（テスト種子 `929501..929504` × 4 腕、`G_SMOKE = 4` ＋ `g_final = 3` 優勢配線の 8 条件再評価を `-t 12` vs `-t 1` 逆順サブプロセスで全量ビット一致検証、完全環境指紋 `out/smoke.fingerprint` 再利用契約）。
  - `GS-7`: S92-4 §4.3 継承（例外保護・隔離コピー CLI テスト・32 NC 揃い・種子交差 0・`GS-6` 再利用拒否自己検証）。
- **負対照（32 件）**: S92-4 の 21 件（`NC-E1a..NC-E6d`）全継承 ＋ S92-5 固有 **11 件（`NC-I1..NC-I11`）**:
  - `NC-I1`: `INTERO_OFF_MUT` で `body_flag = true` 混入
  - `NC-I2`: `INTERO_YOKED_MUT` で自個体の `body_flag` リーク
  - `NC-I3`: `INTERO_YOKED_MUT` で同一種子・同一腕の LIVE 記録を参照（ドナー独立性違反）
  - `NC-I4`: `body_flag` を `matter` 更新後の未来状態から算出（因果順序違反）
  - `NC-I5`: `md` 非発火（`active[14] == false`）なのに `may_divide = false` を発動
  - `NC-I6`: `md` 発火時に `may_divide` 以外の状態（採餌 `acting`/`d`・`MCOST`・`q`/`sg`・毎歩維持費）が変化
  - `NC-I7`: `U_65` 外の辺（`rb` 着点辺または `md` 発点辺）を受理
  - `NC-I8`: `md` 入辺の毎歩 `KC` 課金を免除（タダ維持）
  - `NC-I9`: 同一配線に対し `md` 入辺の毎歩固定課金増分 `KC * n_md` または胞子決済費 `P_EDGE * billed_edges` が腕間で不一致（あるいは同一配線・同一 `(q, sg)` 状態で総維持費が腕間で不一致）
  - `NC-I10`: `explore = false` で `md` 経路がサイレント無効化される構成を受理
  - **`NC-I11`**: `rb ⇝ md` 経路のない反例配線 `{rb → m1, clock3 → md}` において、`REEVAL_LIVE` と `REEVAL_MD_RB_OFF` の軌跡/胞子数が一致しない（差 `!= 0`）または `E3d` で誤って勝ちと判定される構成を受理
- **決定性・実行時間見積もり（`-t 12`）**:
  - 本番逆順単スレッド決定性監査：代表 2 種子（`925001, 925002`）× 全 4 腕 ＝ **`8/64` 系統ラン** ＋ 同 2 種子の全 8 再評価条件（**`16/128`**）を単スレッド逆順で完全ビット一致検証。
  - 所要時間見積もり：ドナー事前生成約 1 分 ＋ 64 系統ラン約 20 分 ＋ 128 再評価約 2.5 分 ＋ 代表決定性監査約 9.5 分 ＝ **計約 33 分**（各フェーズ個別計時して出力）。
- **評価種子非接触の 1 回限り事前健全性確認（テスト種子 `929501..929504` のみ・バイアスフリー版）**:
  - ユーザー承認後・仕様書/TOML 凍結前に、事前 SHA を `experiments/s92_5_depl_intero/dev_log.md` へ凍結記録した上で、`929501..929504`（4 系統）の `Gen 0`（`U_48` 22 辺 × `N_POP = 12`, `T_GEN = 1000`）を **`ALWAYS_DIVIDE` と `ALWAYS_NO_DIVIDE` の 2 固定方策のみ** で 1 世代だけ走らせる（**`ORACLE_BODY` や変異腕は一切走らせない＝環境比率チューニング完全禁止**）。
  - **事前凍結の中止条件（一義化）**:
    1. `ALWAYS_DIVIDE` で Gen 0 有償胞子 0（即絶滅）が **`>= 2/4` 系統**（または全方策 0）、または
    2. 同一種子内で **「供給期（`s < t_depl_start`）の `ALWAYS_DIVIDE` 有償胞子数 > `ALWAYS_NO_DIVIDE` 有償胞子数」かつ「枯渇最終歩（`s = t_depl_start + 399`）終了時点の `ALWAYS_NO_DIVIDE` 生存個体数 > `ALWAYS_DIVIDE` 生存個体数」** の両不等式を同時に満たす種子が **`0/4`** の場合、評価種子 `925001..925016` に一切触れず即中止して D 段へ差し戻す（同じテスト種子で比率を選び直すことは禁止）。

---

## §3 ユーザー承認票（`S92-5-1`〜`S92-5-5`・3 者合意確定・ユーザー判断待ち）

1. **`S92-5-1`（規模・4 腕・`p_mut = 0.40` 維持）**: `G = 32`・`T_GEN = 1000`・`N_POP = 12`・`16` 評価系統（`925001..925016`）× 4 腕（`INTERO_LIVE_MUT`, `INTERO_OFF_MUT`, `INTERO_YOKED_MUT`, `INTERO_LIVE_NOMUT`）＝ 64 系統ラン、S92-3/S92-4 同一 `p_mut = 0.40`（`DEL 0.20 / ADD 0.20`）・無改変 `_live` コピー。
2. **`S92-5-2`（新定数ゼロの枯渇 3 相環境＋バイアスフリー 1 回限り健全性確認）**: 既存 `env_stat`＋`env_depl` の世代内 3 相切替（`t_depl_start(seed, g) ∈ 250..450`、枯渇 400 歩、区間内位相明示・全腕共有）。承認後・凍結前にテスト種子 `929501..929504` のみで `ALWAYS_DIVIDE` vs `ALWAYS_NO_DIVIDE` の基礎物理トレードオフ（供給期有償胞子数 vs 枯渇最終歩終了時点の生存個体数：同一種子両成立 `0/4` または `ALWAYS_DIVIDE` Gen 0 即絶滅 `>= 2/4` で中止）を事前 SHA 記録つき 1 回限り確認（`ORACLE_BODY` 非実行・同種子比率調整禁止）。
3. **`S92-5-3`（14 ノード `rb`/`md`・`U_65`・案 W-1・保守的 `KC` 課金・条件付き独立 `YOKED`）**: `body_flag = (min_B_pre < 0.65)`（B-1 固定）、Gen 0 は全腕共通 `U_48` 一様 22 辺、変異 `ADD` のみ `U_65` 開放、`md` 入辺は `q0 = 0` のまま `_live` 維持費 `nk` へ `n_md` を常時加算して毎歩 `KC` 課金＋胞子 `P_EDGE` 課金、`INTERO_YOKED_MUT` は共有環境 `(seed, g)` 下で条件付き独立なドナー列（`ORACLE_BODY` 生存断片連結＋一様循環オフセット；循環前後の区間別 ON 率監査必須）。
4. **`S92-5-4`（IUT 全成立ゲート・`rb ⇝ md` 単独遮断 `E3d` 含む 4 機構関門・32 NC）**: 主ゲートは `E0`・`E1` 通過のうえ `E2a ∧ E2b ∧ E2c` 全成立（各 `>= 12/16` 勝、Holm `13/16` 参考併記）＋ 独立再評価 4 機構関門 **`E3a ∧ E3b ∧ E3c ∧ E3d`**（`LIVE > OFF`, `LIVE > YOKED`, `LIVE > FORCED_DIV`, **`LIVE > MD_RB_OFF`** 各 `>= 12/16` 勝）全成立で `STAGE5_INTERO_PASS`（`E3d` 未達時は `STAGE5_PARTIAL_HOLD [COUPLED_UNSEPARATED]` として `rb ⇝ md` 分裂抑制利得を主張しない）。固定分裂禁止参照は独立再評価 `REEVAL_NO_DIV` へ一本化。32 NC（既存 21 ＋ `NC-I1..NC-I11`）＋ `GS-1..GS-7`（S92-4 §4.3 継承拡張）＋ 代表 `8/64` 系統＆`16/128` 再評価の単スレッド逆順決定性。
5. **`S92-5-5`（新規消費種子と非変更境界）**: 評価 `925001..925016`・dev `929501..929504`（予備 `929505..929508`・評価余白 `925017..925024` 未使用、衝突 0・消費後再利用禁止）。絶対非変更境界および `phenomenal_claim = :not_certified` 固定。
