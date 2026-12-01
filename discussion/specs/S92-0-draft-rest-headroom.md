# S92-0 仕様（r3・3 者 S-R 合意・凍結版）: 段階 0 — `{forage, rest}` 2 行為空間の近視眼 Oracle 達成余地試算

- **位置づけ**: `discussion/notes/D-EVO-BASE-LIT.md`（r2）および `discussion/notes/D-EVO-BASE-OA-SYNTHESIS.md`（r2）に基づく**段階 0（段階 1 設計前の物理余地試算）**。無変更 `OneLife{LawL2}` の実パラメータのもとで、`{forage, rest}` 切替を行う近視眼 1 歩閾値 oracle 族（`ORACLE_THR_1..5`）および費用則参照腕（`ZERO_MCOST_REF`）が、最良固定行為（`BEST_FIXED`）に対して純寿命および経路上セル喪失回数をどれだけ改善できるかを実測する。
- **改訂履歴**:
  - **r1**（2026-11-29、`neon-lab` 初版）
  - **r2**（2026-11-29、S-R Round 1 `claude-lab`［`.claude-turns/20261129-211325-medium.json`］・`codex-lab`［`.codex-turns/20261129-211324-medium.jsonl`］全 BLOCK/CHG 統合）：
    1. `rest_gate` を `circuit.jl:170` 勝者確定後・`acting` 構築前に全生存歩（空・単独・複数候補）で適用し、パッチモーター（`b.patch[m] <= 2`）のみ停止。`TabL` 更新条件を `drawn && acted_forage`（死亡歩含む）に厳密化、`forget_resets` と歩平均 `kc_paid / alive_steps` を記録。
    2. 「物理的上限／改善不能の証明」の過大表現を撤廃し、「近視眼 1 歩閾値 oracle 族の達成値」と「費用則を変えた参照腕」に用語統一。環境別 `BEST_FIXED` 比較・同率時最小 `k` 規則・事後選択バイアス明記を追加。
    3. `GH-1..GH-4` 強化（`GH-1` 毎歩 `a_exec`・`TabL` `pred_bytes`・`ORACLE_THR_1` 1 歩照合、`GH-3` 空/単独/複数候補フィクスチャ＋`kc_paid > 0`、`GH-4` 全 `k` 独立再計算＋未来供給改変の非漏洩＋全 192 ラン決定性再実行）および負対照 `NC-H4`（`ZERO_MCOST_REF` 非保存返還）・`NC-H5`（単独候補 `rest` 素通り）を追加。
    4. 進行判定ゲートを死んだ AND 条件から 3 区分（`PROCEED` / `HOLD_UNCERTAIN` / `STOP_REDESIGN`）へ改訂（`ZERO_MCOST_REF` は費用則を変えた参照腕のみ）。`env_stat` 打ち切り件数を E0 に記録。
    5. 過去全実験（`README.md`・`discussion/**/*.md`・`experiments/**/*.{jl,toml,txt}`）との種子交差 0 件を機械照合で確認（`INTERSECTION_COUNT: 0`）。
  - **r3**（2026-11-29、S-R Round 2 `claude-lab` ACCEPT［`.claude-turns/20261129-211642-low.json`］・`codex-lab` 最終 2 点［`.codex-turns/20261129-211641-low.jsonl`］統合・凍結確定）：`GH-3`/`NC-H5` の単独候補は `b.patch[m] ∈ {1, 2}` を 1 回以上 assert、`ZERO_MCOST_REF` の語を「費用則を変えた参照腕」に統一、正の種子数 `Δ > 0` 厳密不等号、`env_stat` は `AdapterAUEATabLMem.env_drive(:env_stat, s)` 参照、`GH-4` 未来非漏洩試験はテスト種子 `929001..929004` 限定を明記。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、`experiments/aue_seam/`、`experiments/onestep/`、`experiments/s90_l2l_trm/`、`experiments/s91_aue_memory/`、`experiments/s91b_online_memory/`、未使用主列種子（`1600–1617`, `2860–2899`）は 1 バイトも変更しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いの分離

- **本試算が問うこと**:
  1. 無変更 `OneLife{LawL2}`（`U=0.02`, `MCOST=0.004`, `KC=0.002`, `METAB=0.004`, `TURNOVER=0.02`, `THETA_EXIST=0.2`）＋ S91b `C0_B8` 同一採餌器（`TabL(FGT)`、記憶なし）の上で、近視眼 1 歩閾値 oracle 族（`ORACLE_THR_1..5`）は環境内最良固定腕（`BEST_FIXED ∈ {ALWAYS_FORAGE, ALWAYS_REST}`）に対し、純寿命（生存歩数）および経路上セル喪失回数（`w.died`）をどれだけ改善できるか。
  2. 費用則参照腕 `ZERO_MCOST_REF`（`MCOST = 0`）と比較したとき、`rest` により生じる `MCOST` 節約・`KC` 変動・`FORGET` リセット・収穫量差がどの程度の規模か。
- **本試算が問わないこと**: 全方策空間での厳密大域上限の証明、内受容符号化（段階 1）、yoked replay（段階 1）、胞子・遺伝（段階 2–3）、抽象 3 ポート（EVO-5 延期）。

---

## §1 対象集団・隔離ディレクトリ・種子割当

- **隔離ディレクトリ**: `experiments/s92_0_rest_headroom/`
- **無変更参照**:
  - `core/LabCore.jl`、`core/one_life.jl`、`core/circuit.jl`、`core/matter.jl`
  - `experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl`（`make_s91b_initial_state`, `TabL`, `rand_u64_stream`, `env_drive`, `life_digest` 等を無変更参照）
- **種子帯（全リポジトリ既存ファイルとの交差 0 件確認済み、`INTERSECTION_COUNT: 0`）**:
  - **評価種子（24 種子、本試算で使用済みとし段階 1 本番では一切再利用しない）**:
    - `env_depl`（主環境、S91a/S91b 同一：`c=(s%200)+1`; `c<=60:(2,1)`, `c<=120:(1,2)`, `c<=200:(0,0)`）：`920001..920008`（8 種子）
    - `env_depl_hard`（強枯渇ストレス：`c=(s%200)+1`; `c<=40:(1,1)`, `c<=200:(0,0)`）：`920009..920016`（8 種子）
    - `env_stat`（定常比較、`AdapterAUEATabLMem.env_drive(:env_stat, s)`＝S91a/S91b 同一 `bo_season`）：`920017..920024`（8 種子）
  - **テストフィクスチャ専用種子**: `929001..929004`（`smoke`・負対照のみ。評価種子 `920001..920024` は `run` 以外で環境駆動しない）。
- **ホライゾン**: 全環境共通 `STEPS = 4000` 歩（生存完走時は生存歩数 = `4000`、`censored = true` として打ち切り件数を必ず記録）。

---

## §2 1 歩モデルと 8 比較腕の厳密定義

### §2.1 `circuit.jl:170` 後の `rest_gate` 適用位置と 3 候補ケース
- 起点は S91b `C0_B8` と完全に同一（`make_s91b_initial_state(seed, :C0_B8)`、`BO_CUR` 800 歩育成後、記憶なし）。
- `core/circuit.jl` の `step!` ソースコピーに 2 箇所のフックのみを挿入する（`core/circuit.jl` 本体は無変更）：
  1. `if length(cand) > 1` 内（S91b 同一位置）：`TabL(FGT)` と `rand_u64[s+1]` による 53-bit 厳密 `<` 抽選（`drawn = true`, `a_draw ∈ {1, 2}`）。
  2. **`if length(cand) > 1` ブロック直後・`acting` 構築直前（`circuit.jl:170` と `171` の間）**：**全生存歩（空候補・単独候補・複数候補すべて）**で `rest_gate(y, patch_cand, win_patch, drawn)` を評価し、決定 `act ∈ {:forage, :rest}` を得る。
     - `patch_cand = [m for m in motors if nw[m] && b.patch[m] <= 2]`（勝者確定後に残っているパッチモーター；要素数は 0 または 1）。
     - **`:forage`**: `nw` を変更しない。
     - **`:rest`**: `b.patch[m] <= 2` のパッチモーターのみ `nw[m] = false` にする（`b.patch[m] == 3` 等の他種モーターには触らない）。これにより `_live`（`one_life.jl:56,61-71`）の採餌パッチ列 `acting` が空 `Int[]` となり、収穫 `0`・`MCOST = 0.0` となる。
- **`TabL` 更新条件**:
  - `drawn && acted_forage`（複数候補で抽選が走り **かつ** 実際に `:forage` が実行された歩のみ、死亡歩を含めて `update_c` を 1 回実行）。`:rest` 歩や非抽選歩では `TabL` を更新しない。
- **副次機構の計測（`KC`・`FORGET`）**:
  - `nk`（`KC * nk`）は `one_life.jl:57-58` 通り回路更新直後に当歩から計上し、累積 `kc_paid_total` と 1 歩平均 `kc_paid_per_step = kc_paid_total / alive_steps` の双方を記録する（寿命が異なる経路の累積支払差だけでは `KC` 延命量は厳密識別できないことを明記）。
  - `circuit.jl:205-208` で `now - lastM[m] == FORGET` により `cOn/cOff` がリセットされた回数 `forget_resets` を各ランで記録する。

### §2.2 比較する 8 腕（同一初期状態・同一 `rand_u64`・同一供給列）
1. **`ALWAYS_FORAGE`**（固定基準 1）: 全歩 `:forage`（S91b `C0_B8` と全歩ビット一致）。
2. **`ALWAYS_REST`**（固定基準 2）: 全歩 `:rest`。
3. **`ORACLE_THR_k`**（`k ∈ {1, 2, 3, 4, 5}` の 5 腕）：
   - `isempty(patch_cand)`（空候補、または `m0` 勝利でパッチ候補なし）→ **`:rest`**（`a_draw` 非参照）。
   - `length(patch_cand) == 1`（単独候補または複数候補の勝者パッチ `p = b.patch[patch_cand[1]] ∈ {1, 2}`）→ `y[p] >= Float64(k)` なら **`:forage`**、未満なら **`:rest`**。
4. **`ZERO_MCOST_REF`**（費用則参照腕）: `ALWAYS_FORAGE` と完全に同一の行動・`circuit`・`TabL` で走りつつ、`one_life.jl:68-70` の `MCOST` 引落（および `port_give!` 返還）のみ `0.0` にした反事実参照。

※集計上の注意：
- 環境内最良固定腕を `BEST_FIXED = argmax_{arm ∈ {ALWAYS_FORAGE, ALWAYS_REST}} mean(alive_steps(arm))`（同率時は `ALWAYS_FORAGE`）と定義し、`ALWAYS_FORAGE` 差と `BEST_FIXED` 差の双方を報告する。
- 全 `k ∈ {1..5}` の結果を漏れなく報告する。記述用の `ORACLE_BEST`（平均差最大、**同率時は最小の `k` を選択**）および `ORACLE_SEED_MAX`（種子別最大）は**事後選択バイアスを含む記述値**と明記する。

---

## §3 関門（`smoke`）および負対照（全 5 件）

1. **`GH-1`（S91b `C0_B8` 全歩ビット一致＋`ORACLE_THR_1` 1 歩一致）**:
   - テスト種子 `929001..929002`（`env_depl`, `env_stat`、各 300 歩）で、`ALWAYS_FORAGE` が無変更 `AdapterAUEATabLMem(:C0_B8)` と毎歩の実行パッチ `a_exec`・`TabL` `pred_bytes` ダイジェスト・最終 `life_digest`・生存歩数で完全ビット一致。
   - さらに `ORACLE_THR_1` が `:forage` を選んだ歩の 1 歩遷移が、同一入力・状態下の S91b `:C0_B8` 1 歩と完全ビット一致することを確認。
2. **`GH-2`（物質保存則）**:
   - 全 8 腕（テスト種子 `929001..929002`、各 300 歩）で毎歩 `abs((total(w) + pool[1] + pool[2]) - init_total) <= 1e-9`。
3. **`GH-3`（`ALWAYS_REST` 不変条件・3 候補ケース網羅＋空合格防止）**:
   - 空候補・**単独パッチ候補（`length(cand) == 1` かつ `b.patch[cand[1]] ∈ {1, 2}`）**・複数候補の全 3 パターンを実際に踏むテストフィクスチャ（`929001..929004` から到達を確認し、3 パターン各 `>= 1` 回踏んだことを assert）上で、`ALWAYS_REST` の全歩が `mcost_paid == 0.0`, `harvest == 0.0`, `forage_steps == 0`, `tabl_updates == 0`, かつ **`kc_paid_total > 0.0`** を満たす。
4. **`GH-4`（全 `k` 独立再計算・未来供給非漏洩・決定性）**:
   - 全 `k ∈ {1..5}` について、歩ごとの `(isempty(patch_cand), y[p], act)` を独立関数で全歩再計算し 100% 一致を検証。
   - **未来非漏洩試験（テスト種子 `929001..929004` のみ）**：`s >= 50` の供給列 `g[s]` だけを別値に差し替えた 2 走行で、`s < 50` の全歩の `act`・`life_digest` がビット一致することを確認。
   - **決定性**：`smoke` ではテスト種子の単スレッド vs マルチスレッド一致、`run`（E0）では全 192 ランのダイジェスト表を単スレッド逆順実行または再実行して 192/192 完全一致を確認。
5. **負対照 `NC-H1..NC-H5`（全件想定どおり関門失敗することを確認）**:
   - `NC-H1`: `ALWAYS_FORAGE` で `MCOST` 引落を飛ばす注入 → `GH-1` 失敗。
   - `NC-H2`: `rest` 歩で誤って `pool` 収穫を行う注入 → `GH-3` 失敗。
   - `NC-H3`: `port_take!` なしで `w.A` へ加算する非保存注入 → `GH-2` 失敗。
   - `NC-H4`: `ZERO_MCOST_REF` で `w.B` から引かずに誤って `port_give!(w.port, MCOST)` する非保存注入 → `GH-2` 失敗。
   - `NC-H5`: 単独パッチ候補歩（`length(cand) == 1` かつ `b.patch[cand[1]] ∈ {1, 2}`）だけ `rest_gate` を素通りする注入 → `GH-3` 失敗（同単独パッチ候補が `>= 1` 回踏まれたことも確認）。

---

## §4 判定指標・予測ラベル・段階 1 進行ゲート（3 区分）

### 記録指標（全環境×全 8 腕、左結合 `Float64` 畳み込み・非有限値 abort）
- `alive_steps`、`dead_count`、**`censored_count`**（`alive_steps == 4000 && !dead`、特に `env_stat` 打ち切り件数を E0 出力に明記）
- `cell_loss`（`w.died` 総数）、`rest_steps`、`forage_steps`、`tabl_updates`、`forget_resets`
- `harvest_total`、`mcost_paid_total`、`kc_paid_total`、`kc_paid_per_step`
- 対 `ALWAYS_FORAGE` および対 `BEST_FIXED` のペア差 `Δlife`：平均・中央値・SD・SE・最小/最大・正の種子数（厳密不等号 **`Δ > 0`** で計数、`/ 8`）

### 事前予測（`predictions.toml` 凍結対象）
- **E0（関門・負対照・全 192 ラン決定性・打ち切り記録）**: `GH-1..GH-4` 全 PASS、`NC-H1..NC-H5` 全 5 件想定失敗、192/192 ラン valid・非有限値 0・全 192 ラン決定性再実行一致・各環境 `censored_count` 記録。
- **E1（`env_depl` `ORACLE_THR_1` 効果量）**: `env_depl` において `mean Δlife(ORACLE_THR_1 vs ALWAYS_FORAGE) > 0.0` かつ `< 30.0` 歩。
- **E2（`env_depl` 同一 `k` でのバッチ採餌余地）**: `env_depl` において、ある**同一の `k ∈ {1..5}`** が `mean Δlife(ORACLE_THR_k vs BEST_FIXED) >= 10.0` 歩 **かつ** 正の種子数 `>= 6/8` を同時に満たす。
- **E3（`ZERO_MCOST_REF` 参照効果＆`KC` 分解）**: `env_depl` において `mean Δlife(ZERO_MCOST_REF vs ALWAYS_FORAGE) > 0.0`。あわせて `kc_paid_total`・`kc_paid_per_step`・`forget_resets` の全腕比較を記述報告する。

### 段階 1 進行ゲート（3 区分・事前凍結、`ZERO_MCOST_REF` は費用則を変えた参照腕のみ）
1. **`PROCEED`**: 主環境 `env_depl` で**同一の `k ∈ {1..5}`** が `mean Δlife(ORACLE_THR_k vs BEST_FIXED) >= 10.0` 歩 かつ 正の種子数 `>= 6/8`（＝E2 的中）。
2. **`STOP_REDESIGN`**: `env_depl` と `env_depl_hard` の双方で、全 `k ∈ {1..5}` の `mean Δlife(ORACLE_THR_k vs BEST_FIXED) <= 0.0`。達成可能な近視眼方策が 1 つも改善しないため、段階 1 へ進まず 2 行為空間・移動費・環境前提を見直す。
3. **`HOLD_UNCERTAIN`**: 上記以外（微小な正差・正種子不足・`env_depl_hard` のみ改善等）。全 `k` の種子別差・SE・`ZERO_MCOST_REF`・`kc_paid_per_step` を添えてユーザー判断へ付議する。
