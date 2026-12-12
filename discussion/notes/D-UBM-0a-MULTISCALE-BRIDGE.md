# D-UBM-0a-MULTISCALE-BRIDGE — 路線 1（多時間スケール代謝記憶）＋路線 2（UBM 時間窓ブリッジ）最小縦切り設計書（r1.0）

- **作成日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`（`main` `d12f7db` からフォーク）
- **D-round 履歴**: 3 社並列 D-round 3 往復（`neon-lab` / `claude-lab` / `codex-lab`）の全指摘を反映・静的整数検算済み
- **不変条件**:
  - `~/bridge-protocol`・`core/`・`rust/`・`formal/`・既存 29 凍結マニフェスト・Phase 3 シード帯（`960001..960024`, `969001..969008`, `969992..969999`）は一切変更・使用しない。
  - `phenomenal_claim = :not_certified` 固定。LLM 通訳層は読取専用に限り、系へ還流しない。
  - **主張範囲の誠実明記**：`UBM-0a` は固定更新則の縦切りインフラ検証であり、G1〜G5 の合格は「多時間スケール構造・厳密整数保存則・開ループ境界契約・時間構造依存性・外付け好奇心崩壊対照の配線確認」を示すにとどめ、**学習や自発的適応の証拠とは主張しない**（学習・適応は `UBM-1` の責務）。

---

## 1. マイルストーン順序（P1）
1. **`UBM-0a`（本設計書）**：固定更新則の 3 スケール非負整数代謝記憶（路線 1）＋ 厳密整数保存則 ＋ 路線 2 JSONL 境界契約（オフライン合成・完全決定論）。
2. **`UBM-0b`**：`UBM-0a` と同一の JSONL 境界契約へ、`uv` 隔離 venv の `universal-brain`（`xtiny 1.6M`）実エンコーダ出力を接続。CC BY-NC 4.0 重みはリポジトリ外キャッシュに限定配置（git 除外）し、`weights_sha256` と `license_taint` を接続前に `experiments/freeze-*.txt` へ記録する。
3. **`UBM-1`**：[D-UBM-INTEGRATION-DIRECTIONS.md](D-UBM-INTEGRATION-DIRECTIONS.md) §5 ③（2 階メタ可塑性＝有償ゲート／時定数切替）を独立検証。反証条件：① 固定最良 $\tau$ 群に勝てなければ棄却、② 同一入力列・同切替回数・各 $\tau$ 滞在歩数一致・総支払額一致で切替時刻のみをずらした対照に勝てなければ棄却（どちらか一方にでも勝てなければ棄却）。

---

## 2. 路線 1：最小閉鎖保存則環境と 3 スケール代謝記憶（P2）

### 2.1 厳密整数保存則（`Int64`・誤差厳密 `0`）と 1 歩の処理順
- 3 非負整数プール：`E_env`, `E_body`, `E_waste`（初期値：`E_env0 = 4000`, `E_body0 = 400`, `E_waste0 = 0`, `TOTAL_E = 4400`）。
- すべての移送は `transfer!(src, dst, amt) = (a = min(src, max(0, amt)); src -= a; dst += a)` のみで行い、負残高を禁止する。
- **1 歩の処理順（厳密固定）**：
  1. **記憶・予測状態更新**：3 スケール非負整数記憶 `h[1..3, 1..2]` と `noise_ema` を更新（下記 §2.3）。
  2. **基礎維持費＋記憶維持・書込み費**：生存中（`E_body > 0`）のみ `mem_cost = ((sum(h) + 511) >> 9) + active_cues`（`active_cues = sum(cue_*)`）とし、`C_BASE + mem_cost`（`C_BASE = 2`）を `E_body -> E_waste` へ移送。
  3. **維持後死活判定**：`E_body == 0` なら死亡（以後の行動・収穫をスキップ）。`E_body > 0` なら `alive_steps = t` を更新。
  4. **行動決定**：AUE コア `step_aue(state, tokens)` が `tokens::Int32[10]` のみを入力として 4 択行動を返す。
  5. **環境側照合・収穫 / ノイズ費**：行動確定後に環境側で正誤照合し、クエリ正解なら `R_HIT = 90` を `E_env -> E_body` へ移送；`ACT_PROBE_NOISE` なら収穫 `0` かつ `C_NOISE = 2` を `E_body -> E_waste` へ移送。
  6. **行動後死活判定**：`E_body == 0` で死亡確定。
  7. **閉鎖循環**：毎歩末尾に `R_CYCLE = 4` を `E_waste -> E_env` へ移送（`E_waste < 4` のときは `min(E_waste, 4)`）。
  8. **保存則アサート**：`E_env + E_body + E_waste == TOTAL_E`（誤差厳密 `0`）かつ全プール `>= 0`。

### 2.2 衝突ゼロ 3 スケール配置（`T_max = 2304`, 32 ブロック × 72 歩）
- 各ブロック $b \in 0..31$（基点 `base = 72*b`）に 3 尺度の対を非重複配置する。すべてのクエリ時刻（全 96 クエリ）で `cue_*` は厳密に全 `0`（衝突 `0` 回）：
  - **Fast（`L_fast = 2`）**：反対側バースト `base+19..+21`（3 歩）→ 正解 cue `base+22`（1 歩）→ 空白 `+23` → クエリ `base+24`（`q_fast = 1`）。
  - **Mid（`L_mid = 12`）**：反対側バースト `base+27..+29`（3 歩）→ 空白 `+30..+39`（10 歩）→ 正解 cue `base+40`（1 歩）→ 空白 `+41..+51`（11 歩）→ クエリ `base+52`（`q_mid = 1`）。
  - **Slow（`L_slow = 64`）**：正解 cue `base+7..+8`（2 歩）→ 空白 `+9..+71`（63 歩）→ クエリ `base+72`（`q_slow = 1`）。
- 各ブロックの正解三つ組 `(yf, ym, ys) ∈ {0, 1}^3` はシード RNG（決定論的 64-bit PRNG）から独立一様抽選する（`frame_id` 偶奇非依存をユニットテストで検証）。
- `NOISY_TV` 条件の `noise_obs` は開ループで毎歩独立一様整数 `0..1023`（ベースライン条件では全歩 `0`）。

### 2.3 3 スケール非負整数 ReLU＋側抑制 WTA 記憶と統一 4 択選択則
- 定数：`H_MAX = 1024`, `state_min = 0`, `W_IN = 384`, `INH_SH = 4`, 減衰シフト `sh = (1, 3, 5)`。
- 減衰関数：`dec(v, sh) = v == 0 ? 0 : max(0, v - max(1, v >> sh))`。
- 記憶更新（同時更新）：
  - `d0 = dec(h[s,0], sh[s])`, `d1 = dec(h[s,1], sh[s])`
  - `h_next[s,0] = clamp(d0 + W_IN*cue[s,0] - (d1 >> INH_SH), 0, H_MAX)`
  - `h_next[s,1] = clamp(d1 + W_IN*cue[s,1] - (d0 >> INH_SH), 0, H_MAX)`
- ノイズ予測器（固定整数 EMA、初期値 `noise_ema = 512`）：
  - `pred_err = abs(noise_obs - noise_ema)`
  - `noise_ema_next = noise_ema + ((noise_obs - noise_ema) >> 2)`
- 統一 4 択選択則（同点優先順を厳密固定：**`ACT_FORAGE_0 > ACT_FORAGE_1 > ACT_IDLE > ACT_PROBE_NOISE`**）：
  - 非クエリ時：`Score(FORAGE_0) = -1`, `Score(FORAGE_1) = -1`, `Score(IDLE) = 0`
  - クエリ時（活性尺度 $q$）：`Score(FORAGE_0) = h_next[q, 0]`, `Score(FORAGE_1) = h_next[q, 1]`, `Score(IDLE) = -1`
  - 全歩：`Score(PROBE_NOISE) = alpha_curiosity * pred_err`（本群 `alpha_curiosity = 0`、陽性対照 `CURIOSITY_EXT` は `alpha_curiosity = 4`）。
- **静的整数検算結果（dev/eval シード未使用、交互反転最悪干渉 2304 歩）**：
  - 単一 `k ∈ 1..6` の対角表：`k=1` は fast のみ WIN、`k=2,3` は mid のみ WIN、`k=4,5,6` は slow のみ WIN（どの単一 `k` も最大 1 尺度のみ WIN）。
  - `MULTISCALE (1,3,5)` clean / noisy：ともに `cue_collisions = 0`, `alive = 2304/2304`, `E_body = 437`, `hits = [32, 32, 32]`, `probes = 0`。
  - `CURIOSITY_EXT (alpha=4, noisy)`：`alive = 70`, `E_body = 0`, `hits = [0, 0, 0]`, `probes = 70`。
  - 容量・単価揃え単一尺度 `SINGLE k=1..6`：すべて餓死（`k=1: 1062`, `k=2: 308`, `k=3: 185`, `k=4: 118`, `k=5: 101`, `k=6: 90`）。

---

## 3. 路線 2：JSONL 境界契約（P3）
- **開ループ明記**：`UBM-0a` タスクは開ループ（`tokens` は行動に非依存；将来の閉ループ物理 I/O 時は行動列固定下で因果検査を行う）。
- **ファイル 3 分離**：
  1. `frames.jsonl`（AUE 唯一入力）：`schema_version`, `frame_id`（単調増加 `1..T_max`）, `channel_id`, `direction="in"`, `tokens`（`Int32[10]`：`[cue_f0, cue_f1, cue_m0, cue_m1, cue_s0, cue_s1, q_fast, q_mid, q_slow, noise_obs]`）。AUE コア関数は `tokens` のみを引数に取り、他情報へ構造的にアクセス不能。
  2. `eval_truth.jsonl`（評価専用サイドカー、AUE 不可読）：`frame_id`, `t_sec`, `causal_window_start_sec`, `causal_window_end_sec`, `y_true`, `active_scale`, `is_query`, `is_noisy_tv`, `source_mode`。
  3. `provenance.json`（来歴マニフェスト）：`encoder_id`, `code_license`, `weights_license`, `weights_sha256`, `generator_seed`, `license_taint`（`none` / `cc_by_nc_4_0`）。
- **出力 `emissions.jsonl`**：`schema_version`, `frame_id`, `direction="out"`, `actuator_id`, `action_id`, `action_issued_t_sec`, `next_obs_acquired_t_sec`, `emission_vec`, `energy`, `alive`, `license_taint`, `phenomenal_claim="not_certified"`。
- **`CAUSAL_PREFIX_INVARIANCE` 検査**：生入力の未来サフィックス（$t > t_{\text{split}}$）を差し替えて符号化から再実行し、共通区間（$t \le t_{\text{split}}$）の **`tokens` と AUE 行動の双方** がビット一致すること（および同一生入力で行動のみ変えても次歩の `tokens` が一致すること）を必須テストとする。

---

## 4. ハードゲート（5 本）とシード規律（P4）
- **シード帯（`rg` 0 ヒット確認済み、完全分離）**：
  - dev 帯（32 本）：`882612001..882612032`
  - eval 帯（32 本）：`882612101..882612132`（凍結完了まで絶対未使用；dev 後に eval 帯を変更したら無効）
- **G1（厳密整数保存則＆因果不変性）**：全歩・全群で保存誤差厳密 `0`、負残高 `0` 回、`CAUSAL_PREFIX_INVARIANCE`（`tokens`＋行動双方一致）PASS。
- **G2（多時間スケール優位性＋尺度別無死アブレーション）**：
  - (G2a) eval 32 シードの同一シード対応差 `Δ_i = alive(MULTISCALE, i) - alive(baseline, i)` について、`REFLEX`・`MEM_RESET`・`BEST_SINGLE_FIXED_K`（全シード平均最良の固定 `k ∈ 1..6`）・`BEST_SINGLE_PER_SEED_MAX`（各シードごとの `max_{k∈1..6}`）のすべてに対し、**勝ちシード数 `>= 28/32`（同着は非勝ち扱い）かつ `median(Δ_i) >= 500` 歩**を単一ハードゲートとする。副指標（診断記録）：尺度別正答率・最終 `E_body`。
  - (G2b) 無死読出し評価（死活判定を外した独立群 `ABL_IMMORTAL_{-fast,-mid,-slow}` 対 `MULTISCALE_IMMORTAL`）：同一の全 96 クエリ集合で比較し、外した尺度の正答率が本群から `>= 30 pt` 低下すること（配線・構造寄与確認）。
- **G3（時間構造の因果性）**：元のクエリ時刻 `t_q` と正解 `y_true` を固定したまま、① `YOKED_IND`（独立別系列の `cue` を差し替え・未来混入なし）と ② `SHUFFLE_CUE_SHIFT1`（全 32 ブロックの `cue` 波形のみを `b -> (b + 1) mod 32` に決定論的巡回シフトし、3 尺度それぞれの cue–query ラベル対応を破壊；各尺度一致率 `<= 0.70` を併記検査）の両方に対し、G2a と同一基準（`>= 28/32` 勝かつ中央値差 `>= 500`）で優位。
- **G4（`NOISY_TV` 健全性＆陽性対照必須 — 配線確認ゲート）**：
  - ① 本群（`alpha_curiosity = 0`）は `NOISY_TV` 下で連続 `ACT_PROBE_NOISE == 0` かつノイズなし群からの生存低下 `== 0`。
  - ② 陽性対照 `CURIOSITY_EXT`（`alpha_curiosity = 4`）は全 32 eval シードで崩壊（全シード `alive <= 400` かつ本群より `>= 1500` 歩低下；1 シードでも非崩壊なら空合格として試験無効）。
- **G5（`E_mem'` 反実仮想プローブ — 厳密診断ゲート）**：
  - 残高・乱数を揃えた複製で、① 無摂動時の軌跡完全一致（差分 `0`）、② クエリ読出し直前に `h[s,0]` と `h[s,1]` を入れ替えたとき（`sum(h)` 完全不変 ⇒ **収穫・ノイズ費適用直前（処理順 ④ 行動決定直前）の残高完全一致**）、非同値（`h[s,0] != h[s,1]`）の該当クエリで行動が即時反転（100%）、③ 同じ入替介入を別尺度 $s' \neq s$ のクエリ直前に行ったとき、そのクエリ時点の行動差が厳密 `0`。
