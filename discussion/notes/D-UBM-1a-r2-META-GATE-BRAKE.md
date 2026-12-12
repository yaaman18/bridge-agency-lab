# D-UBM-1a-r2-META-GATE-BRAKE — 内受容失敗履歴による有償離散時定数切替＋間欠プローブ型代謝ブレーキ設計書（r2.0）

- **作成日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`（ユーザー指示「案Aでやって」・`decisions-log.md` 記帳済み）
- **D-round 履歴**: 3 社並列 D-round 2 往復（`neon-lab` / `claude-lab` / `codex-lab`、`P1..P4 ALL ACC` 条件すべて反映済み）
- **前版 `UBM-1a`（r1）の閉鎖記録**: `UBM-1a`（r1）は `dev = 882612401..882612432` で `VERDICT: UBM_1A_FAIL [failed: M2a, M2b, M5]` として安全停止・閉鎖済み（`experiments/ubm_1a_meta_gate/` および `experiments/freeze-ubm-1a.txt` は完全不変のまま保存；`experiments/ubm_1a_meta_gate/out/` に `eval` 出力は 0 件であることを確認済み）。本版 `UBM-1a-r2` は独立フォルダ `experiments/ubm_1a_r2_meta_gate/` に新設し、戻しコスト 0 を保つ。
- **不変条件**:
  - `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`~/universal-brain/`・既存 32 凍結（113/113 OK）・`experiments/ubm_0a_*`・`experiments/ubm_0b_*`・`experiments/ubm_1a_meta_gate/` は一切変更しない。
  - `phenomenal_claim = :not_certified` 固定。LLM 通訳層は読取専用・還流禁止。
  - **主張射程の誠実明記**:
    - `UBM-1a-r2` が検証するのは **「合成 iid 観測ノイズ（`p_noise = 0.06`）下の非定常隠れレジーム 7 エポック環境において、物理収穫有無 1 bit（`harvested = (ΔE_harvest > 0)`）という内受容失敗履歴による有償の離散時定数切替＋間欠プローブ型代謝ブレーキ（`INT_ERR_GATE_BRAKE`）が、固定・全開・公正時計・ランダム・時刻ずらし対照に勝るか」** に限定する。
    - 「外部ラベル不使用」とは呼ばず、**「正誤 1 bit を物理収穫有無の内受容信号として受ける」** と明記する。
    - 代謝ブレーキの寄与は **`M2b`（`vs NO_BRAKE`）が成立した範囲に限定**して主張する。`M4` の本群 `ACT_PROBE_NOISE == 0` は配線健全性検査にとどめる。
    - **事前凍結前探索の明記**: 設計時のダミーシード（`101..108`, `3456789`, `3456795`）検算は `pre-freeze exploration` に限定され、`dev`/`eval` の根拠には一切使わない。

---

## 1. `UBM-1b` 互換トークン契約と構造不変条件（P1/P2）
- **固定長入力トークン契約（`1a` / `1a-r2` / `1b` 無変更互換）**:
  - `tokens::NTuple{8, Int32} = (cue_0, cue_1, is_query, noise_obs, feat_4, feat_5, feat_6, feat_7)`（`1a-r2` では `feat_4..7 = 0`）。
  - `noise_obs` は `cue` 反転と完全独立な一様擬似乱数 `0..1023`。
  - 隠れレジーム ID・`y_true` は `eval_truth.jsonl` のみに置き、AUE コア関数 `step_aue_action!` / `step_aue_gate!` には構造的に渡さない。
- **時間・エポック長非参照の構造不変条件（P2）**:
  - `AueState` にはブロック数・エポック長カウンタを持たない。歩番号 `t` は `alive_steps = t` の記録およびエピソード終端判定 `t < T` のみに使い、`aue_decide` およびゲート切替・ブレーキ判定は `t`・ブロック長・エポック長を一切参照しない（ユニット検査で静的検証する）。

---

## 2. 厳密整数力学・収支・エポック・3×3 対角関門（P1/P2）

### 2.1 定数と収支（厳密 `Int64` 保存則・誤差厳密 `0`）
- 記憶定数（r1 不変）：`H_MAX = 1024`, `STATE_MIN = 0`, `W_IN = 384`, `INH_SH = 4`, `SHIFTS = (1, 3, 5)`、`dec(v, sh) = v==0 ? 0 : max(0, v - max(1, v >> sh))`。
- ブロック・プール定数：`B_LEN = 72`, **`E_BODY0 = 12000`**, `E_ENV0 = 600000`, `E_WASTE0 = 0`, **`TOTAL_E = 612000`**, `R_CYCLE = 40`。
- コスト・収穫定数：`C_BASE = 1`（`72/blk`）, **`C_GATE = 4`**（1 ゲート `288/blk`）, **`C_FORAGE = 888`**, **`R_HIT = 1600`**, `C_SWITCH = 120`, `C_NOISE = 20`。
- 観測ノイズ・`NOISY_TV` 定数（r1 不変）：`P_NOISE = 0.06`, `NOISE_MIN = 0`, `NOISE_MAX = 1023`, `NOISE_EMA_INIT = 512`, `NOISE_EMA_SHIFT = 2`, `ALPHA_INTACT = 0`, `ALPHA_POSCTRL = 4`。
- **収支の算術特性（記憶維持費 `((sum(h)+511)>>9) + active_cues` を引く前の理論値）**:
  - **`ALL_OPEN`（3 ゲート同時開）の期限内算術必死**：100% 正解・記憶費 0 でも支出 `72*(1 + 3*4) + 888 = 1824 > R_HIT = 1600`（**`-224/blk`**）；見送り時も維持費 `936/blk` 赤字。最小総ブロック `MIN_TOTAL_BLK = 152` で `-224 * 152 = -34048 << -E_BODY0 (-12000)` のため期限内 100% 算術必死（M2a では別枠明記）。
  - **`REFLEX`（`g=0` 出撃、50% チャンス）**：期待収支 `0.50*1600 - (72 + 888) = -160/blk`。
  - **`1-GATE` 正解レジーム（`p_noise = 0.06` → 94%）**：記憶維持費前で `0.94*1600 - (72 + 288 + 888) = +256/blk`（記憶維持費込で `r=1,2` 約 `+246/blk`、最重の限界対角セル `g=r=3` でもダミー `3456795` 28/30 hit 実測 `+158.8/blk`［`E_final = 16765`］）。
  - **`BRAKE (g=0, IDLE)`（学習不能区間）**：`-72/blk`（`C_BASE` のみ、`h=0`、`IDLE`） vs **`NO_BRAKE (g>0, 50% hit + 切替)`**：記憶費前で `0.50*1600 - 1248 - 120/3 = -488/blk`（6.8 倍の赤字差）。

### 2.2 非定常 7 エポック（分散拡大＋公正時計維持）
- 学習可能 6 エポック（`[1,2,3]` の 2 ランダム順列を境界重複なしで連結、各長は一様整数 **`18..42` ブロック**、`E[L] = 30.0`）の中盤 4 番目に **`UNLEARNABLE`（`44` ブロック、`y_true` 独立ランダム `cue`）** を挿入（`MIN_TOTAL_BLK = 6*18 + 44 = 152`、`MAX_TOTAL_BLK = 6*42 + 44 = 296`、総歩数 `10,944..21,312` 歩）。
- `CLOCK_SWITCH` を弱体化させないため、時計周期を新平均長に合わせて **`CLOCK_PERIOD_Q = 30`** に設定する。`RANDOM_SWITCH_PROB = 0.09` は r1 不変。
- ブロック内キュー配置（`r = 1, 2, 3, 4`）およびクエリ時刻 `+72` は r1 と完全同一。

### 2.3 1 歩の厳密処理順と間欠プローブ型代謝ブレーキ状態遷移表（P3）
処理順 ①〜⑥・⑧（`transfer` 厳密保存則・誤差 `0`・負残高禁止・統一 4 択 `FORAGE_0 > FORAGE_1 > IDLE > PROBE_NOISE`）は r1 と完全同一。
- **追加状態**: `last_g::Int ∈ 1..3`（初期値 `max(1, g0)`；ブレーキ進入直前のゲート番号を保持）。
- **ゲート進入関数 `_enter_gate!(st, ng, cfg)`**: 進入時に必ず `fill!(st.h, 0); st.err_bits = 0; st.q_in_gate = 0` を全消去し（前ゲートの誤りビット残存ゼロ）、`st.g = ng; st.n_switches += 1`、`ng != 0` のときのみ `C_SWITCH = 120` を `E_body -> E_waste` 移送（`E_body == 0` なら死亡確定）。
- **⑦ クエリ後 2 階ゲート更新（`is_query == 1 && t < T && E_body > 0`、内受容 `harvested::Bool` のみ使用）**:
  - **`g ∈ 1:3`** の場合、`q_in_gate += 1`, `err_bits = ((err_bits << 1) | (harvested ? 0 : 1)) & 7` を更新し、以下の排反・網羅 3 分岐を実行する：

| 分岐 | 条件（`q = q_in_gate`, `e = count_ones(err_bits)`） | 網羅する `(q, e)` セル | 遷移と支払 |
| :---: | :--- | :--- | :--- |
| **1（安定復帰）** | `q >= 3 && e == 0` | `(≥3, 0)` | 現ゲート `g` 維持、`sw_no_stable = 0`, `consec_brakes = 0` |
| **2（切替／ブレーキ）** | `q >= 2 && e >= 2` | `(2, 2)`, `(≥3, 2)`, `(≥3, 3)` | `sw_no_stable += 1`；`pol == :meta_brake && sw_no_stable >= 3` なら `last_g = g`, `consec_brakes += 1`, `cool_q = BRAKE_COOL (12)` として `_enter_gate!(st, 0, cfg)`（切替費 `0`）；それ以外は `_enter_gate!(st, (g % 3) + 1, cfg)`（切替費 `120`） |
| **3（継続 `else`）** | `¬(分岐 1 ∨ 分岐 2)` | `(1, 0)`, `(1, 1)`, **`(2, 0)`**, `(2, 1)`, `(≥3, 1)` | 現ゲート `g` 維持（スライド 3-bit 窓で次クエリへ継続） |

  - **`g == 0`（代謝ブレーキ待機中）** の挙動と `cool_q` 減算単位：
    - `g == 0` の各歩は `h = 0`・`IDLE`・維持費 `C_BASE = 1` のみ（1 ブロック = 72 歩で `-72`、クエリ歩でも出撃せず `IDLE`）。
    - `cool_q` は **クエリ歩ごと（`is_query == 1` ごと、すなわち 1 ブロック = 72 歩ごと）に `1` 減算**される（`BRAKE_COOL = 12` は 12 クエリ = 12 ブロック = 864 歩の待機）。
    - `cool_q <= 0` で **`sw_no_stable` はリセットせず**に `_enter_gate!(st, (st.last_g % 3) + 1, cfg)`（`C_SWITCH = 120` 支払、`h=0, err_bits=0, q_in_gate=0`）を実行し、次ゲート 1 本だけをプローブする（安定すれば分岐 1 で `sw_no_stable = 0` 復帰、2/3 誤りなら分岐 2 で即 `g = 0` へ再進入）。
- **巡回順依存性の記述診断**: 解除時プローブ先を独立 RNG（`_SALT_PROBE`、主 RNG 非消費）で `1..3` から選ぶ `RANDOM_PROBE_ORDER` の生存中央値・個別恒等再生一致も記述診断として併記する（巡回順と大きく乖離した場合は依存性ありと報告する）。

---

## 3. ハードゲート（M1〜M5、r1 から一切緩和なし）とシード規律（P4）
- **シード帯**:
  - `dev = 882612601..882612632`（32 本、`rg` 0 ヒット確認済み新規未使用帯）。
  - `eval = 882612501..882612532`（32 本、`UBM-1a` r1 で完全未開封保護された帯を継承）。
  - 実行ガード：`experiments/freeze-ubm-1a-r2.txt`（厳密 4 行）の一致を `dev`/`eval` 前に確認し、`dev` 全関門 PASS 時のみ `experiments/ubm_1a_r2_meta_gate/out/dev_pass.stamp` に `DEV_PASS_FREEZE_SHA256=<freeze_sha256>` を書出。`eval` はシード生成前に同一凍結 SHA-256 の PASS スタンプを必須照合する。
- **M1〜M5 閾値（UBM-1a r1 から緩和ゼロ・完全据え置き）**:
  - **M1**: 保存誤差 `0`・負残高 `0`・衝突 `0`・`CAUSAL_PREFIX_INVARIANCE`・恒等再生（ブレーキ進入/解除跨ぎ全歩・3 支払項目ビット一致）・3×3 対角（`p=0`, `p=0.06`, 実反転 `[2,2,2]` `seed=3456795`）・`ALL_OPEN` 算術必死証明・JSONL 4 ファイル往復一致。
  - **M2a**: `REFLEX`, `MEM_RESET`, `BEST_FIXED_PER_SEED_MAX`, `CLOCK_SWITCH (Q=30)`, `RANDOM_SWITCH` すべてに `>= 28/32` 勝（同着非勝ち）かつ中央値差 `>= 1500` 歩（`ALL_OPEN` は自明枠で `32/32` 全勝確認）。
  - **M2b**: `vs NO_BRAKE` に `>= 24/32` 勝（同着非勝ち）かつ中央値差 `>= 500` 歩（未達時は代謝ブレーキ寄与を棄却）。
  - **M3**: `vs SHIFTED_SWITCH_CTRL`（無死台帳・3 項目支払一致下 `ΔE_eff >= 28/32`・中央値 `>= 10000`、通常生存 `>= 28/32`・中央値差 `>= 1500`、候補なし/不一致は `-1` 扱い）かつ `vs YOKED_IND`（`>= 28/32`・中央値差 `>= 1500`）。
  - **M4**: 連続プローブ `0`、`CLEAN_NOISY_OFF` 全 32 本要素別等値（最大絶対差 `0`）、`CURIOSITY_EXT (alpha=4)` 全 32 本崩壊（全シード `<= 600` かつ本群比 `>= 2000` 低下）。
  - **M5（`E_meta'`、緩和ゼロ・全 32 シード厳格維持）**: 全 32 シードそれぞれで `unperturbed_max_diff == 0`, `pre_harvest_balance_max_diff == 0`（摂動直後残高照合）, `n_eligible >= 1`, `gate_branch_rate == 1.0`, **`followup_action_diff_rate >= 0.50`**, `first_order_swap_pre_harvest_gate_diff == 0`。適格分母は `g ∈ 1:3 && q_in_gate >= 1 && !harvested && (err_bits & 3) == 0 && st.alive && qafter[t] >= 3`（`g == 0` 待機中は除外、プローブ解除後 `g ∈ 1:3` 走行中は含む、3 クエリ追跡中の死亡は `ACT_DEAD (0)` として決定論比較）。全 32 シードの `(n_fu, n_el)` および合算率も併記する。
