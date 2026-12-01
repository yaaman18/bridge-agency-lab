# S92-1 仕様（r2・3 者 S-R 合意・凍結版）: 段階 0b — 既存 `Ctl.may_divide`（成長／分裂 vs 維持）ゲートの生存余地試算

- **位置づけ**: `discussion/notes/D-R1-AXIS1-REDESIGN.md`（r1・3 者 D 段合意、ユーザー承認 R1-1〜R1-5 済）に基づく**段階 0b（軸 1 再設計後の物理余地試算）**。S92-0 の `STOP_REDESIGN` を受け、無改変の物質・回路物理則（`core/matter.jl` の既存公開フック `Ctl.may_divide` のみ使用、新物理定数ゼロ、新環境ゼロ）のもとで、現在の身体余裕（`min_i B[i]`・平均 `B`）に応じて分裂をゲートする診断用 `ORACLE_BODY` が、6 種の非身体・固定対照腕（`ALWAYS_DIVIDE`, `ALWAYS_NO_DIVIDE`, `FIXED_NCAP`, `FIXED_PERIOD`, `FIXED_MIX`, `ENV_ONLY`）のすべてを生存歩数で上回る余地があるかを out-of-sample で反証する。
- **改訂履歴**:
  - **r1**（2026-11-29、`neon-lab` 初版）
  - **r2**（2026-11-29、S-R Round 1 `claude-lab`［`.claude-turns/20261130-053038-medium.json` `MINOR_FIX`］・`codex-lab`［`.codex-turns/20261130-053037-medium.jsonl` `REVISE`］の全 BLOCK P1/P2/P6 および全 CHG 統合）：
    1. （codex P1/P2, claude #6）未来非漏洩試験を「供給改変（`g[50]` 以降改変、歩 `0..49` の `allow_div`/`life_digest` に加え**歩 50 供給前の `allow_div` 一致**＋歩 50 生存 assert）」と「乱数改変（1-based `rand_div_u64[51]` 以降のみ改変、歩 `0..49` の全腕一致）」の 2 別試験に厳密分離。`NC-D5` は `g[50]` 改変（例 `env_depl` `(2,1)->(0,0)`）で歩 49 の判定が実際に反転する例を必須 assert。
    2. （codex P3, claude #1/#3/#4）`E2` 注記を「少なくとも片方が非空」へ修正、`nonempty_streak` を「歩先頭で `old` により更新 → 判定」に固定（`exp_step == 0` は `BO_CUR` 末尾 `old` の全腕共通持ち越し）、`body`/`N_pre == 0` 扱い明記、`GD-4` に毎歩 `b.perm == 1:17` assert と既知片側空/両側空入力での `E2`/`E3` 照合を追加。
    3. （codex P4, claude #5）`GD-1` に `born_during_exp >= 1` assert 追加、`NC-D1` をゲート以外の分裂適格条件＋隣接空サイト成立時点での素通り注入（発火・実出生記録）に厳密化、`NC-D3` を `_live_s92_1` 内フラグ `inj_skip_mcost` として明記、`ENV_ONLY` の実判定関数シグネチャを `old` 許可 6 スロット＋`nonempty_streak` のみに物理制限し `GD-4` で `w.B`・`N_pre` 双方の改変分岐を検査。
    4. （codex P5, claude #7）16 対 16 は候補数（探索予算）一致であり規則形式差を明記、各族候補順を「寛容→制限」・固定添字順へ統一し、選択段階の最高点同率数・選択添字・`stat_ok` 通過数（全滅有無）を腕別に記録。
    5. （codex P6/P7, claude #8/#9）E3 の操作定義を本文と TOML で **`∃c ∈ C: LO(c) <= 10.0`**（G-a 主条件不成立）に完全統一（特定 3 腕の内訳は副次記述に分離）、E0 失敗時は 3 区分ゲートを `INVALID` と明記、`env_stat` 非劣化関門 2 条件の意図を明記。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、`experiments/aue_seam/`、`experiments/onestep/`、`experiments/s90_l2l_trm/`、`experiments/s91_aue_memory/`、`experiments/s91b_online_memory/`、`experiments/s92_0_rest_headroom/`、未使用主列種子（`1600–1617`, `2860–2899`）、使用済み S92-0 種子（`920001..920024`）は 1 バイトも変更・再利用しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いの分離

- **本試算が問うこと**:
  1. 既存の 3 環境（`env_depl`, `env_depl_hard`, `env_stat`）および S91b `C0_B8` 同一採餌器（`TabL(FGT)`、記憶なし）の上で、`core/matter.jl:77,112` の既存フック `Ctl.may_divide` を使った診断用 `ORACLE_BODY`（未来非予知）が、6 種の対照腕すべてに対し、非打ち切り 2 環境（`env_depl`, `env_depl_hard`）の等重み平均生存歩数で同時 95% 信頼区間下限 `> +10.0` 歩（かつ `env_stat` 非劣化）を達成できるか。
  2. 分裂数（`born_during_exp = cell_loss + N_end - N_start`）および経路上セル喪失回数（`cell_loss`）を含め、身体余裕（`B` マージン）感知の寄与が、単純なサイズ上限（`FIXED_NCAP`）・頻度（`FIXED_MIX`）・環境観測のみ（`ENV_ONLY`）と識別可能か。
- **本試算が問わないこと**: 全方策空間での大域上限証明、学習器への身体閾値の外付け（M4 保護のため `ORACLE_BODY` は診断専用に限定）、内受容符号化・yoked replay（段階 1）、胞子・遺伝（段階 2–3）、抽象 3 ポート（EVO-5 延期）。

---

## §1 隔離ディレクトリ・無変更参照・種子分割

- **隔離ディレクトリ**: `experiments/s92_1_divide_headroom/`
- **無変更参照（SHA-256 照合）**:
  - `core/LabCore.jl`、`core/one_life.jl`、`core/circuit.jl`、`core/matter.jl`
  - `experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl`
  - `experiments/s91_aue_memory/bed_mem.jl`
  - `experiments/s90_l2l_trm/mem_core.jl`
- **環境集合（既存 3 環境のみ、S92-0 と完全同一、`STEPS = 4000`）**:
  - `env_depl`: `AdapterAUEATabLMem.env_drive(:env_depl, s)`（`c=(s%200)+1`; `c<=60:(2,1)`, `c<=120:(1,2)`, `c<=200:(0,0)`）
  - `env_depl_hard`: `c=(s%200)+1`; `c<=40:(1,1)`, `c<=200:(0,0)`
  - `env_stat`: `AdapterAUEATabLMem.env_drive(:env_stat, s)`（`bo_season`）
- **種子分割（リポジトリ 1,105 ファイルと非重複 `INTERSECTION_COUNT = 0` 検証済み、使用済み `920001..920024` 除外）**:
  - **規則選択用（selection、24 種子）**: 各腕の候補格子から 1 規則を確定する専用ブロック。評価集計には一切混ぜない（本試算で消費済みとし段階 1 以降で再利用禁止）。
    - `env_depl`: `921001..921008`（8 種子）
    - `env_depl_hard`: `921009..921016`（8 種子）
    - `env_stat`: `921017..921024`（8 種子）
  - **評価用（evaluation、48 種子）**: 選択済み代表規則を一度だけ対にして評価する専用ブロック（本試算で消費済みとし段階 1 以降で再利用禁止）。
    - `env_depl`: `921101..921116`（16 種子）
    - `env_depl_hard`: `921117..921132`（16 種子）
    - `env_stat`: `921133..921148`（16 種子）
  - **テストフィクスチャ専用（4 種子）**: `929101..929104`（`smoke`・負対照のみ。選択・評価種子は `run` 以外で環境駆動しない）。

---

## §2 1 歩モデル・観測時点・7 比較腕の厳密定義

### §2.1 `_live_s92_1` と `Ctl.may_divide` 適用時点
- 起点は全腕共通で `make_s91b_initial_state(seed, :C0_B8)`（`BO_CUR` 800 歩育成後、記憶なし；育成中は現行無改変 `onelife_step` そのまま）。
- `core/one_life.jl:48-78` の `_live` をソースコピーした `_live_s92_1` を用い、採餌回路は S91b と完全同一の `LabCore.step_s91b!`（`draw` フック無変更、`TabL(FGT)` 無変更）を使う。
- 物理則の唯一の変更点は `one_life.jl:76` の `step!(w, ())` を **`step!(w, (), Ctl(may_divide = _ -> allow_div))`** に置換する点のみ（`core/matter.jl:112` の既存公開フックそのまま、`activity/bind/on_divide/on_death` は `nothing`）。
  - 負対照専用フラグ（`inj_skip_mcost`, `inj_nonconserving`, `inj_nc_d1_bypass` 等）は `_live_s92_1` のオプション引数として既定 `false` に置き、本番経路では常に `false`（`core/` は一切変更しない）。
- **意思決定時点・更新順序の完全統一（未来非予知）**:
  - `body := [i for i in eachindex(w.C) if w.C[i] != 0]`、`N_pre := length(body)` と定義する。`life.dead || N_pre == 0` の歩は `_detect`（死亡検知）のみを実行し、`_live_s92_1` および分裂ゲート判定は呼ばれない。
  - 毎生存歩 `exp_step = 0, 1, ..., STEPS-1` の**ステップ先頭（`_live_s92_1` 呼び出し前、すなわち今歩の供給 `g[exp_step]`・収穫・`nw` 更新より前）**に、全腕共通で以下の順序を実行する：
    1. 前歩受容器ベクトル `old = life.circuit.active` を読む（`exp_step == 0` の `old` は `BO_CUR` 育成最終歩の持ち越しであり全腕共通）。`old_env6 = (old[1], old[2], old[3], old[4], old[7], old[8])` を抽出する。
    2. `nonempty_streak` を**判定前に更新**する：初期値 `0` から、`nonempty_streak = !(old[3] && old[4]) ? nonempty_streak + 1 : 0`（`exp_step == 0` では `0 -> Int(!(old[3] && old[4]))`）。
    3. 当該歩の `allow_div::Bool` を 1 回決定する。
  - 各腕が参照する情報：
    - `ENV_ONLY` の実判定関数 `eval_env_only(rule_idx::Int, old_env6::NTuple{6,Bool}, nonempty_streak::Int)::Bool` は**シグネチャ自体が身体状態（`w`, `N_pre`, `B`）を受け取らない**。
    - `FIXED_MIX` の専用乱数配列 `rand_div_u64`（長さ `STEPS`、1-based）は `LabCore.Mulberry(seed + 200_000)` から独立生成（S91b 採餌抽選の `seed + 100_000` と完全分離）。歩 `exp_step`（0-based）は **`rand_div_u64[exp_step + 1]`** を読み、`u_div = Float64(rand_div_u64[exp_step + 1] >> 11) * 2.0^-53` を使う。
    - `FIXED_NCAP` は `N_pre` のみ、`ORACLE_BODY` は `old_env6` に加え `min_B = minimum(w.B[i] for i in body)` および `mean_B = sum(w.B[i] for i in body) / N_pre` を読む。**全腕とも今歩供給 `g[exp_step]` および未来の供給・未来の乱数を一切参照しない**。
- **分裂数・細胞喪失の厳密計数**:
  - 実験開始時（`exp_step == 0` 直前）の `N_start = nconstituents(w)`, `born0 = w.born`, `died0 = w.died` を記録。
  - 終了時の `N_end = nconstituents(w)`, `born_during_exp = w.born - born0`, `cell_loss = w.died - died0` を記録し、全ランで整数恒等式 **`born_during_exp == cell_loss + N_end - N_start`** を assert する。

### §2.2 比較する 7 腕と候補格子（候補数一致・固定添字順）

候補数 16 対 16（`ENV_ONLY` 対 `ORACLE_BODY`）は**探索予算（候補数）の一致**であり、規則形式（環境述語×反転 対 身体残高閾値／環境非枯渇との積）が異なることを明記する。各族内の並び順は**寛容（分裂しやすい）→ 制限（分裂しにくい）**の向きに揃え、添字順を固定する：

1. **`ALWAYS_DIVIDE`**（対照 1・現行無改変既定、候補 1）：常に `allow_div = true`。
2. **`ALWAYS_NO_DIVIDE`**（対照 2、候補 1）：常に `allow_div = false`。
3. **`FIXED_NCAP`**（対照 3、候補 12、寛容→制限）：`N_pre < N_cap`、`N_cap ∈ (28, 24, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10)`（添字 1..12）。
4. **`FIXED_PERIOD`**（対照 4、候補 12、寛容→制限）：`(exp_step % P) == 0`、`P ∈ (2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 30, 50)`（添字 1..12）。
5. **`FIXED_MIX`**（対照 5、候補 12、寛容→制限）：`u_div < p`、`p ∈ (0.90, 0.80, 0.70, 0.60, 0.50, 0.40, 0.30, 0.20, 0.15, 0.10, 0.05, 0.02)`（添字 1..12）。
6. **`ENV_ONLY`**（対照 6・身体状態完全非参照、**候補 16**、固定添字順 `(E1,:pos), (E1,:neg), (E2,:pos), (E2,:neg), ..., (E8,:pos), (E8,:neg)` の 1..16）：
   - `E1`: `old[1] || old[2]`（いずれか `y >= 3`）
   - `E2`: `!(old[3] && old[4])`（**少なくとも片方のパッチが非空**）
   - `E3`: `!old[3] && !old[4]`（**両パッチとも非空**）
   - `E4`: `old[1] && old[2]`（両パッチとも `y >= 3`）
   - `E5`: `old[7] || old[8]`（パッチ収量非対称 `y1 != y2`）
   - `E6`: `nonempty_streak >= 5`
   - `E7`: `nonempty_streak >= 10`
   - `E8`: `nonempty_streak >= 20`
   （`:pos` は `cond_e`、`:neg` は `!cond_e`。）
7. **`ORACLE_BODY`**（診断腕・**候補 16**、`ENV_ONLY` と探索予算一致；外部閾値は診断専用で学習器に外付けしない；各副族内は寛容→制限の固定添字順 1..16）：
   - 添字 1..6（最小残高閾値）：`B_MIN_k`: `min_B >= θ`、`θ ∈ (0.30, 0.40, 0.50, 0.55, 0.60, 0.65)`
   - 添字 7..12（平均残高閾値）：`B_MEAN_k`: `mean_B >= θ`、`θ ∈ (0.45, 0.55, 0.60, 0.65, 0.70, 0.75)`
   - 添字 13..16（少なくとも片方非空×最小残高複合）：`B_ENV_k`: `!(old[3] && old[4]) && (min_B >= θ)`、`θ ∈ (0.35, 0.45, 0.55, 0.65)`

### §2.3 選択段階（selection seeds `921001..921024`）の規則確定手続き
- 複数候補を持つ 5 腕（`FIXED_NCAP`, `FIXED_PERIOD`, `FIXED_MIX`, `ENV_ONLY`, `ORACLE_BODY`）について、選択用種子 24 本（各環境 8 種子）上で全候補を走らせる。
- 各候補 $r$ について：
  - `score_main(r) = 0.5 * (mean_alive(r, env_depl_sel) + mean_alive(r, env_depl_hard_sel))`（左結合 Float64 畳み込み）
  - `stat_ok(r) = (mean_alive(r, env_stat_sel) >= mean_alive(ALWAYS_DIVIDE, env_stat_sel))`
- **選定規則（決定的・タイブレーク固定）**:
  - `stat_ok(r) == true` を満たす候補集合 $F$ が非空なら $F$ の中から `score_main(r)` 最大の候補を選ぶ；$F$ が空なら全候補の中から `score_main(r)` 最大の候補を選ぶ。
  - 同率時は固定添字順の**最小インデックス**を選ぶ（完全決定的）。
- **選択段階の必須ログ出力（腕別）**: 選択添字・ルール名・`stat_ok` 通過候補数（および全滅フラグ `stat_ok_empty`）・選択対象集合内の最高点同率数（`tie_count`）・選択時の `env_depl`/`env_depl_hard`/`env_stat` 平均生存歩数。
- 選択段階で確定した 5 規則＋`ALWAYS_DIVIDE`＋`ALWAYS_NO_DIVIDE` の計 7 腕を、そのまま**変更せず**評価種子 48 本（`921101..921148`、336 ラン）で一度だけ評価する。

---

## §3 関門（`smoke`）および負対照（全 5 件、`929101..929104` のみ）

1. **`GD-1`（`ALWAYS_DIVIDE` ビット一致＋空合格防止）**:
   - テスト種子 `929101..929102`（`env_depl`, `env_stat`、各 300 歩）で、`ALWAYS_DIVIDE` が無変更 `AdapterAUEATabLMem(:C0_B8)` と毎歩 `a_exec`・`TabL` `pred_bytes`・最終 `life_digest`・`alive_steps`・`w.born`・`w.died` で完全ビット一致し、かつ **`born_during_exp >= 1`**（実際に分裂が発生）を assert する。
2. **`GD-2`（物質保存則＋分裂恒等式）**:
   - 全 7 腕（テスト種子 `929101..929102`、各 300 歩、固定代表候補使用）で毎歩 `abs((total(w) + pool[1] + pool[2]) - init_total) <= 1e-9`、かつ終了時 `born_during_exp == cell_loss + N_end - N_start` 厳密一致。
3. **`GD-3`（`ALWAYS_NO_DIVIDE` 不変条件＋空合格防止）**:
   - テスト種子 `929101..929104`（`env_depl`・`env_stat`、各 300 歩）で、`ALWAYS_DIVIDE` の `born_during_exp >= 1`（実際に分裂が発生）を assert した上で、同じ種子・環境の `ALWAYS_NO_DIVIDE` が全ラン `born_during_exp == 0` かつ `N_end <= N_start` を満たす。
4. **`GD-4`（`b.perm`＆受容器照合＋`ENV_ONLY` 身体非依存＋未来非漏洩 2 別試験＋独立再計算＋決定性）**:
   - **`b.perm`＆受容器照合**: 全テスト歩で `b.perm == collect(1:length(FEATURES))` を assert し、既知の片側空（例 `y=[2,0]`）・両側空（`y=[0,0]`）・両側非空（`y=[2,2]`）入力に対して `old[3], old[4]` と `E2`/`E3` の評価結果を照合する。
   - **身体非依存試験（`ENV_ONLY`）**: `eval_env_only` はシグネチャ上身体状態を受け取らず、さらにテスト種子 `929101..929102` の途中状態から (a) `w.B` のみ改変（例 `0.35` 対 `0.75`）および (b) `w.C`（`N_pre`）を改変した同一 `old_env6`・同一 `nonempty_streak` ペア上で、全 16 候補の `ENV_ONLY` 出力が 100% 一致し、かつ `ORACLE_BODY` の出力が少なくとも 1 候補以上で変化することを assert。
   - **未来非漏洩試験 A（供給改変、テスト種子 `929101..929104` のみ）**: `env_depl` 等で `exp_step >= 50`（`g[50]` 以降、例 `g[50] = (2,1) -> (0,0)`）のみを差し替えた 2 走行で、`exp_step == 50` が生存歩であることを assert しつつ、**`exp_step = 0..49` の全歩の `allow_div`・`life_digest` および歩 50 供給前（`exp_step == 50` 先頭）の `allow_div`** が全 7 腕で完全一致することを確認。
   - **未来非漏洩試験 B（乱数改変、供給改変とは別試験、テスト種子 `929101..929104` のみ）**: 1-based 配列 `rand_div_u64[51]` 以降（`exp_step >= 50` 用の乱数）のみを差し替えた 2 走行で、`exp_step = 0..49` の全歩の `allow_div`・`life_digest` が全 7 腕で完全一致することを確認。
   - **独立再計算**: 全 7 腕の歩ごとの `allow_div` を独立参照関数で全歩再計算し 100% 一致。
   - **決定性**: `smoke` ではテスト種子で単スレッド vs マルチスレッド完全一致；`run`（E0）では選択段階の再選定一致および評価全 336 ランの単スレッド逆順再実行 336/336 ダイジェスト完全一致。
5. **負対照 `NC-D1..NC-D5`（全 5 件想定どおり関門失敗）**:
   - `NC-D1`: `ALWAYS_NO_DIVIDE` でゲート以外の分裂適格条件（`C[i] != 0 && B[i] >= THETA_DIV` かつ隣接空サイト `j != 0` が成立した最初の歩）でゲートを素通りさせる注入（注入発火 `>= 1` と実出生 `born_during_exp >= 1` を記録） → `GD-3` 失敗。
   - `NC-D2`: `_live_s92_1` の `inj_nonconserving = true` で `step!(w, (), ctl)` 後に `w.A[1] += 0.01` の非保存加算注入 → `GD-2` 失敗。
   - `NC-D3`: `_live_s92_1` の `inj_skip_mcost = true` で `ALWAYS_DIVIDE` の `MCOST` 引落を飛ばす注入（`core/` 無変更） → `GD-1` 失敗。
   - `NC-D4`: `ENV_ONLY` 判定に `min_B >= 0.5` を誤混入する注入 → `GD-4`（身体非依存試験）失敗。
   - `NC-D5`: 歩 `exp_step` のゲート判定に次歩供給 `g[exp_step + 1]`（あるいは今歩供給 `g[exp_step]`）を誤参照させ、`g[50]` 差し替え（`(2,1) -> (0,0)`）により歩 49（または歩 50 供給前）の `allow_div` が実際に反転することを assert した上で → `GD-4`（未来非漏洩試験 A）失敗。

---

## §4 評価統計・事前予測・3 区分進行ゲート

### §4.1 評価統計（評価種子 `921101..921148`、左結合 Float64 畳み込み・非有限値 abort）
- 全環境×全 7 腕で記録：`alive_steps`（平均・中央値・SD・SE・最小/最大）、`dead_count`、`censored_count`（`alive_steps == 4000 && !dead`）、`cell_loss`（平均）、`born_during_exp`（平均）、`divide_allowed_steps`、`N_start` / `N_end`、`harvest_total`、`kc_paid_per_step`。
- **主指標（G-a：非打ち切り 2 環境等重み平均、対照 6 腕 $c \in \mathcal{C}$）**:
  - 各環境 $e \in \{\text{env\_depl}, \text{env\_depl\_hard}\}$、各評価種子 $i \in \{1..16\}$ での対応あり差 $d_{e,i}^{(c)} = \text{alive}(\text{ORACLE\_BODY}, e, i) - \text{alive}(c, e, i)$。
  - 環境平均 $\bar{d}_e^{(c)}$、不偏分散 $s_{e,c}^2 = \frac{1}{15}\sum_{i=1}^{16}(d_{e,i}^{(c)} - \bar{d}_e^{(c)})^2$。
  - 2 環境等重み平均 $\hat{\Delta}^{(c)} = \frac{1}{2}(\bar{d}_{\text{depl}}^{(c)} + \bar{d}_{\text{hard}}^{(c)})$、標準誤差 $\text{SE}^{(c)} = \frac{1}{2}\sqrt{s_{\text{depl},c}^2 / 16 + s_{\text{hard},c}^2 / 16}$。
  - **同時 95% 信頼区間（6 対照 Bonferroni 調整、保守的固定自由度 $\nu = 15$、臨界値 $t_{\text{crit}} = t_{15, 1 - 0.05/12} = 3.0362832228$）**:
    $$\text{LO}^{(c)} = \hat{\Delta}^{(c)} - t_{\text{crit}} \cdot \text{SE}^{(c)}, \qquad \text{HI}^{(c)} = \hat{\Delta}^{(c)} + t_{\text{crit}} \cdot \text{SE}^{(c)}$$
    （$\text{SE}^{(c)} == 0$ の退化時は点区間 $[\hat{\Delta}^{(c)}, \hat{\Delta}^{(c)}]$ としゼロ除算を回避。）
- **`env_stat` 非劣化関門（2 条件）**: `env_stat` 評価種子 16 本で、(i) 全 6 対照に対し `mean Δlife(ORACLE_BODY vs c) >= 0.0`（全対照に対し平均寿命で負けない）、かつ (ii) 既定無改変腕 `ALWAYS_DIVIDE` に対し `censored_count(ORACLE_BODY) >= censored_count(ALWAYS_DIVIDE)`（既定腕の完走率を維持する）。全腕全種子完走時は双方とも等号で通る。
- **副次記述（G-b）**: 既存 3 環境等重み平均（`env_stat` 込み）の $\hat{\Delta}_{\text{3env}}^{(c)}$ と同時 95% CI、および各対照 $c$ ごとの `LO(c) <= 10.0` / `HI(c) <= 10.0` / `HI(c) <= 0.0` の内訳を併記する。

### §4.2 事前予測（`predictions.toml` 凍結対象）
- **E0（関門・負対照・全 336 評価ラン決定性・恒等式・打ち切り記録）**: `GD-1..GD-4` 全 PASS、`NC-D1..NC-D5` 全 5 件想定失敗、選択段階 24 種子正常確定（再選定一致）、評価 336/336 ラン valid・非有限値 0・336/336 決定性一致・全ラン `born_during_exp == cell_loss + N_end - N_start` 一致・各環境 `censored_count` 記録。
- **E1（`env_depl` における分裂抑止の生存効果）**: `env_depl` 評価 16 種子において `mean Δlife(ALWAYS_NO_DIVIDE vs ALWAYS_DIVIDE) > 0.0`（過密・半減コストが優位で、常時分裂禁止が現行既定を上回ると予測）。
- **E2（`ORACLE_BODY` 対 現行既定 `ALWAYS_DIVIDE`）**: 非打ち切り 2 環境等重み平均（G-a）において、`mean Δlife(ORACLE_BODY vs ALWAYS_DIVIDE) > 0.0`。
- **E3（厳格識別：`ORACLE_BODY` 対 全 6 対照の G-a 同時 95% CI）**: 非打ち切り 2 環境等重み平均（G-a）の 6 対照同時 95% CI において、**`∃c ∈ C: LO(c) <= 10.0`**（すなわち全 6 対照に対する G-a 主条件 `∀c: LO(c) > 10.0` を満たさない）。どの対照 $c$（特に `FIXED_NCAP`, `ALWAYS_NO_DIVIDE`, `ENV_ONLY`）が `LO(c) <= 10.0` だったかは副次記述で内訳報告する。

### §4.3 段階 1 進行ゲート（3 区分・事前凍結、最小実質利得 `δ = 10.0` 歩）
- **前提**: **E0 の必須検証が 1 つでも失敗した場合は 3 区分ゲート判定を無効（`INVALID`）とする**。
- E0 通過時の 3 区分：
  1. **`PROCEED`**: 全 6 対照 $c \in \mathcal{C}$ について $\text{LO}^{(c)} > 10.0$ **かつ** `env_stat` 非劣化関門を通過。
  2. **`STOP_REDESIGN`**: いずれか 1 つ以上の対照 $c \in \mathcal{C}$ について $\text{HI}^{(c)} \le 10.0$（出力には $\text{HI}^{(c)} \le 0.0$ か $0.0 < \text{HI}^{(c)} \le 10.0$ かを明示併記する）。※STOP の射程は凍結した規則族・既存 3 環境に限定。
  3. **`HOLD_UNCERTAIN`**: 上記以外（全対照で $\text{HI}^{(c)} > 10.0$ だが少なくとも 1 対照で $\text{LO}^{(c)} \le 10.0$、または全対照で $\text{LO}^{(c)} > 10.0$ だが `env_stat` 非劣化関門未達）。
