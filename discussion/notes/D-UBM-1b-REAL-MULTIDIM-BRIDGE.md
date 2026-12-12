# D-UBM-1b-REAL-MULTIDIM-BRIDGE — 実 `universal-brain-xtiny`（1.6M）多次元埋め込み × 8 次元トークン契約 × ノイズ耐性代謝記憶＋確信度ブレーキ設計書（r1.0）

- **作成日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`（承認 `#114`・ユーザー指示「案１でやってくれ。それが終わったらgit commitとgit push」）
- **D-round 履歴**: 3 社並列 D-round 2 往復（`neon-lab` / `claude-lab` / `codex-lab`、`P1..P4 ALL ACC` 反映済み）
- **不変条件**:
  - `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`~/universal-brain/` 公式ソースコード・既存 34 凍結（121/121 OK）・`experiments/ubm_0a_*`・`experiments/ubm_0b_*`・`experiments/ubm_1a_*` は 1 バイトも変更しない。
  - `experiments/ubm_0b_real_bridge/ubm_compat_shim.py` を無変更継承し、凍結マニフェストへ直接含めて同一性を照合する。
  - `phenomenal_claim = :not_certified` 固定。LLM 通訳層は読取専用・還流禁止。
  - **主張射程の誠実明記**:
    - `UBM-1b` が検証するのは **「実 `universal-brain-xtiny`（1.6M）の 128 次元脳波埋め込みを `S001 calib` のみから抽出した固定 4 軸線形射影（符号付きマージン `feat_4`＋残差直交 SVD 3 軸 `feat_5..7`）として `NTuple{8, Int32}` 契約で厳密 `Int64` 多時間スケール代謝記憶＋確信度ブレーキへ接続したとき、未見 `S001` 後半（`24..60 s`）で厳密保存則・窓終了時因果性・対照優位（同一ブレーキ付き `BEST_SINGLE` 含む）・時間構造因果・`E_mem'` 反実仮想が成立するか、および 1-bit 対照に対して多次元特徴が追加寄与を示すか」** に限定する。
    - `S001R01 (EO)` と `S001R02 (EC)`（および `S002R01 / S002R02`）は別録音であり、録音セッション差・録音順交絡が残ることを明記する。
    - `S001 calib` 18 窓での LOO（Leave-One-Out）検証は先行実施済み（`LOO acc = 17/18 = 94.4%`、ただし LOO では誤答窓の `|feat_4| = 193` に対し最小正答窓が `174` であり、事前閾値 `|feat_4| < 180` の棄権は `0/1` 誤答）。したがって **`dev`（`calib` 18 窓）は配線・実装確認専用**とし、確信度ブレーキおよび多次元特徴の汎化有効性は未見 `S001` 後半・`S002` で初めて評価する。

---

## 1. 実 UBM 多次元射影・厳密分割・8 次元トークン契約（P1）

### 1.1 外部資産（リポジトリ外隔離・完全 64 桁 SHA-256 凍結）
すべて `/Users/yamaguchimitsuyuki/universal-brain/.venv312/` 配下に隔離し、`~/bridge-agency-lab` 内には一切コピー・コミットしない。
- **モデル**: `facebook/universal-brain-xtiny`（snapshot `7efc94d6b562e96b2ac4f0c1746153bc999e8488`, 6 layers, width 128, 1.6M encoder, Code MIT / Weights CC BY-NC 4.0）
  - `model.safetensors`: `57b0999d1c163b94de88ecc70562335cf16bbb06eb00045925e2d22d3e54a304`
- **公開人間 64ch 脳波データ**: PhysioNet EEGBCI（Goldberger et al. 2000; Schalk et al. 2004, ODC-By 1.0, 160 Hz, 各 60 s）
  - `S001R01.edf`（EO）: `4743b736131a7e147c150e8b37711029b6cda5e356c4b3e8261a03cdcaaf8b0c`
  - `S001R02.edf`（EC）: `31a95e0a880e6c3d89960d9d62c144f24cc4e9f5d7e93c7f864ef61cd49e847e`
  - `S002R01.edf`（EO）: `d542689b31c977838f20b1a2062865b98ecf10a7e9702f56f101000d47f2ec68`
  - `S002R02.edf`（EC）: `666a9299341ece77522df050b1ddd128179a540548d82642ba975a65b4f6d84e`

### 1.2 厳密分割・サンプル非共有・`calib` 固定 4 軸射影
- **厳密窓切出し（フィルタ履歴の完全非共有）**: 各 8 s 窓（1280 samples）は、`resample_poly`・ゼロ位相フィルタ・robust scaling の**前**に対象区間からのみ生配列を切り出す（`S001 calib` は `[0, 3840)`、`S001 eval` は `[3840, 9600)` からのみ切出し、両者間でフィルタ履歴を含め共有サンプル厳密 `0`）。前処理 5 段（先頭減算 → `resample_poly(5,4)` → `0.1–75 Hz` ゼロ位相 bandpass + 50/60 Hz notch → 窓内 robust scaling `±20.0` クリップ → `float32`）および決定性設定（単スレッド・`HF_HUB_OFFLINE=1`）は `UBM-0b` と完全同一。
- **`calib` 18 窓のみからの 4 軸射影算出（凍結後は不変）**:
  1. 1 次重心差軸：`v_0 = (mu_EC - mu_EO) / ||mu_EC - mu_EO||`、`b_0 = 0.5 * v_0 · (mu_EO + mu_EC)`、`proj0(e) = e · v_0 - b_0`、`s_0 = median_calib(|proj0|)`（`||mu_EC - mu_EO|| == 0` または `s_0 == 0` なら `CALIB_FAIL` 即停止）。
  2. 1-bit 復号：`y_hat = 1 if proj0 >= 0.0 else 0`（`proj0 == 0.0` は `1` で固定）。
  3. 符号付きマージン量子化：`feat_4 = clamp(round(512.0 * proj0 / s_0), -1024, 1024)::Int32`。
  4. 残差直交 SVD 3 軸：`X_orth = (E_calib - mu_all) - ((E_calib - mu_all) v_0) v_0` の SVD から上位 3 右特異ベクトル `V_orth = [v_1; v_2; v_3]`（各行の最大絶対値成分を正とする決定論符号規約）、`s_k = median_calib(|X_orth · v_k|)`（`s_k == 0` なら `CALIB_FAIL`）。任意埋め込み `e` に対し `x_orth = (e - mu_all) - ((e - mu_all)·v_0) v_0`、`feat_{4+k} = clamp(round(512.0 * (x_orth · v_k) / s_k), -1024, 1024)::Int32`（`k = 1, 2, 3`）。
- **固定長 8 次元トークン契約 `tokens::NTuple{8, Int32} = (cue_0, cue_1, is_query, noise_obs, feat_4, feat_5, feat_6, feat_7)`**:
  - 3 時間尺度のブロック内オフセット（`BLOCK_LEN = 72`, `N_BLOCKS = 32`, `T_MAX = 2304`, 計 96 クエリ）は `UBM-0a`/`0b` と完全同一（全オフセット非重複・衝突 0）：
    - `fast (s=1)`: `opp = 19, 20, 21`, `cue = 22`, `query = 24`
    - `mid (s=2)`: `opp = 27, 28, 29`, `cue = 40`, `query = 52`
    - `slow (s=3)`: `cue = 7, 8`, `query = 72`
  - **正 cue 歩（尺度 `s ∈ {1, 2, 3}`）**: `cue_0 = (y_hat == 0 ? s : 0)`, `cue_1 = (y_hat == 1 ? s : 0)`, `feat_4 = feat_4_win`, `feat_5..7 = feat_5..7_win`。
  - **反対妨害 `opp` 歩（尺度 `s ∈ {1, 2}`、復号ビットの合成反転）**: `cue_0 = (1 - y_hat == 0 ? s : 0)`, `cue_1 = (1 - y_hat == 1 ? s : 0)`, `feat_4 = -feat_4_win`, `feat_5..7 = feat_5..7_win`（振幅 `|feat_4|` と `feat_5..7` を実 cue と完全同一とし、妨害だけ弱めるズルを禁止；`CLEAN_NOISY_OFF` も同一 `opp` 列を共有）。
  - **クエリ歩（尺度 `s ∈ {1, 2, 3}`）**: `is_query = s`, `cue_0 = cue_1 = 0`, `feat_4..7 = 0`。
  - **非クエリ・非 cue 歩**: `noise_obs` のみ、`cue_0 = cue_1 = is_query = feat_4..7 = 0`。`y_true` は評価側 `eval_truth.jsonl` にのみ置く。

---

## 2. ノイズ耐性厳密 `Int64` 多時間スケール記憶＋確信度代謝ブレーキ（P2）

### 2.1 定数と収支（厳密 `Int64` 保存則・誤差厳密 `0`）
- 記憶定数：`H_MAX = 1024`, `STATE_MIN = 0`, `W_IN_1BIT = 384`, `W_MIN = 64`, `W_MAX = 512`, `INH_SH = 4`, `SHIFTS_MULTISCALE = (1, 3, 5)`、`dec(v, sh) = v==0 ? 0 : max(0, v - max(1, v >> sh))`。
- 確信度・OOD 定数（事前固定、in-sample 誤答合わせ禁止）：
  - `OOD_THRESH = 3000`（`ood_l1 = abs(feat_5) + abs(feat_6) + abs(feat_7) > 3000` で `w_eff = w_raw >> 1`）。
  - `IDLE_THRESH = (36, 28, 56)`（`w = 180`［`0.35 × 512`］の事前理論減衰値から導出）。
- プール・収支定数：`E_ENV0 = 40000`, `E_BODY0 = 1000`, `E_WASTE0 = 0`, `TOTAL_E = 41000`, **`R_CYCLE = 10`**（毎歩 `E_waste -> E_env` の閉鎖還流上限、`E_body` 支出ではない）、`C_BASE = 3`（`216/blk`）, `C_FORAGE = 100`, `R_HIT = 260`（正解純益 `+160` / 誤答純損 `-100` / `ACT_IDLE` `0`）, `C_NOISE = 6`（`act == ACT_PROBE_NOISE` の歩にのみ課金）。
- 記憶維持・書込み費：`((sum(h) + 511) >> 9) + active_cues`（`active_cues = Int(cue_0 > 0) + Int(cue_1 > 0)`、全群同一式、3 尺度同時稼働時の実測約 `133/blk`）。
- **`E_env` 非枯渇の厳密保証**: 全 96 クエリ全問正解でも総払出は `96 * 260 = 24,960 << E_ENV0 = 40,000`（還流 0 でも枯渇不能）。
- **収支の理論予測（実測記憶費 `mem ≈ 133/blk` 込み、保証ではなく事前登録予測として扱う）**:
  - **`BEST_SINGLE_BRAKE`（本群と同一の確信度ブレーキを付与、非担当 2 尺度は `h=0 < IDLE_THRESH` で `IDLE`、担当 1 尺度 100% 正解でも）**: `1*(+160) + 2*(0) - 216 - mem(~15..85) <= -71/blk` → 予測寿命 `~528..1,014 歩`（完走 `2304` との予測差 `>= +1,290 歩 >> 500`）。
  - **`REFLEX` / `MEM_RESET` / `YOKED` / `SHUFFLE`（50% hit）**: `3*(130 - 100) - 216 = -126/blk` → 予測寿命 `~432..576 歩`（予測差 `~+1,730 歩`）。
  - **`MULTISCALE` 終端残高均衡点 `p*(mem)`**: 全出撃時 `3*(260*p - 100) - (216 + mem) = -1000/32 = -31.25` より **`p*(mem) = (484.75 + mem) / 780`**（実測 `mem = 133/blk` で **`p* = 0.7920`**）。`0.80` 付近は完走非保証の境界帯（序盤の連続誤りでも 1000 を割り得る）であることを明記し、`dev`/`eval` の実測 `mem/blk` を報告する。
  - **`CURIOSITY_EXT`（`alpha = 4`）**: 毎歩 `C_BASE (3) + C_NOISE (6) = 9` 消費 → `1000/9 = 111.1 <= 400` 歩で崩壊（予測低下 `>= 2,190 >= 1,500`）。

### 2.2 1 歩処理順と多次元入力・確信度ブレーキ
1. **記憶・`noise_ema` 更新**:
   - `cue` 歩（尺度 `s = max(cue_0, cue_1) ∈ 1:3`）の有効書込み量 `w_eff`:
     - `feat_mode == :full`（本群）: `w_raw = clamp(abs(Int64(feat_4)), 64, 512)`、`ood_l1 = abs(feat_5)+abs(feat_6)+abs(feat_7)`、`w_eff = ood_l1 > 3000 ? (w_raw >> 1) : w_raw`。
     - `feat_mode == :f4_only`（直交軸アブレーション）: `w_eff = clamp(abs(Int64(feat_4)), 64, 512)`（`feat_5..7` 無視）。
     - `feat_mode == :onebit`（1-bit アブレーション）: `w_eff = W_IN_1BIT (384)`（`feat_4..7` 無視）。
   - `h[s, c]` を `SHIFTS`・`INH_SH=4` で非負更新（`:reflex` は常時 0、`:mem_reset` は更新前 0、`ablate_scale` は該当行 0）。`noise_ema`/`pred_err` 更新。
2. **維持費＆維持後死活判定**: `C_BASE + ((sum(h) + 511) >> 9) + active_cues` を `E_body -> E_waste` 移送。`E_body == 0` なら死亡（`alive_steps` 停止）。
3. **統一 4 択行動決定**（同点優先 `FORAGE_0 > FORAGE_1 > IDLE > PROBE_NOISE`）:
   - 非クエリ歩（`is_query == 0`）: `(-1, -1, 0, alpha*pred_err)`。
   - クエリ歩（`is_query = q ∈ 1:3`）:
     - `use_brake == true`（本群・`BEST_SINGLE_BRAKE`・`1bit+brake`・`F4_ONLY`）かつ `(max(h[q,1], h[q,2]) < IDLE_THRESH[q] || h[q,1] == h[q,2])` → `(-1, -1, 0, alpha*pred_err)`（`ACT_IDLE` 棄権；`REFLEX` は `use_brake = false` で常に `(0, 0, -1, ...)` 出撃）。
     - それ以外 → `(h[q, 1], h[q, 2], -1, alpha*pred_err)`。
4. **出撃費・照合・収穫 / ノイズ費**: `FORAGE` かつ `is_query > 0` で `C_FORAGE = 100` を `E_body -> E_waste` 移送し、移送後 `E_body > 0` かつ環境側正誤一致時のみ `R_HIT = 260` を `E_env -> E_body` 移送。`ACT_PROBE_NOISE` で `C_NOISE = 6` を移送。
5. **行動後死活判定＆閉鎖循環保存則アサート**: `R_CYCLE = 10` を `E_waste -> E_env` 移送、`E_env + E_body + E_waste == 41000`（誤差 `0`）かつ全プール `>= 0`。

---

## 3. ライセンス隔離・厳密 6 行凍結・実行ガード（P3）
- CC BY-NC 派生物（埋め込み表・`calib_bundle.json`・JSONL 4 ファイル、`license_taint = "cc_by_nc_4_0"` 全行付与）は `/Users/yamaguchimitsuyuki/universal-brain/.venv312/ubm_1b_artifacts/` に隔離し、`~/bridge-agency-lab` 内へ一切書かない。
- **厳密 6 行凍結マニフェスト `experiments/freeze-ubm-1b.txt`**:
  1. `discussion/notes/D-UBM-1b-REAL-MULTIDIM-BRIDGE.md`
  2. `experiments/ubm_1b_real_multidim/ubm_1b_predictions.toml`
  3. `experiments/ubm_0b_real_bridge/ubm_compat_shim.py`（無変更継承の直接照合）
  4. `experiments/ubm_1b_real_multidim/ubm_1b_extract.py`
  5. `experiments/ubm_1b_real_multidim/ubm_1b_core.jl`
  6. `experiments/ubm_1b_real_multidim/run_ubm_1b.jl`
- `experiments/ubm_1b_real_multidim/out/dev_pass.stamp` に `freeze-ubm-1b.txt` の SHA-256 を紐づけ、`dev` 全関門 PASS 時は `DEV_PASS_FREEZE_SHA256=<sha>`、FAIL 時は `DEV_FAIL_FREEZE_SHA256=<sha>` を書出。`eval` はシード生成・EDF 開封前に 6 行凍結および同一 SHA-256 の `DEV_PASS` を必須照合し、不成立時は exit 2 で停止する。

---

## 4. シード帯・ハードゲート（B1〜B5）・要因分解アブレーション（P4）
- **シード帯（`rg` 0 ヒット確認済み）**:
  - `dev = 882612801..882612832`（32 本、`S001 calib` 18 窓のみ・配線確認用）
  - `eval = 882612901..882612932`（32 本、未見 `S001` 後半 `[24, 60 s)` 30 窓＋非重複 8 窓、および記述診断 `CROSS_SUBJ_DIAG` として未見被験者 `S002` 全 54 窓＋非重複 14 窓）
- **判定優先順（UBM-0b 継承）**: `B1` 不成立 → `UBM_1B_INVALID` ＞ `acc_eval_30 < 0.80` → `UBM_1B_CHANNEL_FAIL` ＞ `B2..B5` 不成立 → `UBM_1B_FAIL` ＞ 全成立 → **`UBM_1B_PASS`**。
- **ハードゲート（UBM-0b 基準無緩和）**:
  - **B1**: `weights_sha256`（＋`eval` 時は全 4 EDF 64 桁 sha256）一致、CC BY-NC リポジトリ外隔離＆全行 `license_taint == "cc_by_nc_4_0"`、保存誤差 `0`・負残高 `0`・衝突 `0`、キャッシュ迂回 3 窓バイト一致、生 160 Hz 未来改変 E2E 因果一致、漏洩陰性対照検出 PASS。
  - **B2a**: 32 シード生存歩数で `REFLEX`, `MEM_RESET`, **`BEST_SINGLE_FIXED_K`（同一確信度ブレーキ付き）**, **`BEST_SINGLE_PER_SEED_MAX`（同一確信度ブレーキ付き）** のすべてに対し `>= 28/32` 勝（同着非勝ち）かつ中央値差 `>= 500` 歩。
  - **B2b**: 無死アブレーション（`-fast/-mid/-slow`）対象尺度正答率低下 `>= 30 pt`（棄権を含む全 32 クエリ分母、棄権回数も併記）。
  - **B3**: `YOKED_IND`, `SHUFFLE_CUE_SHIFT1` 双方に `>= 28/32` 勝かつ中央値差 `>= 500` 歩（シフト後一致率 `<= 0.70`）。
  - **B4**: 連続プローブ `0`、`CLEAN_NOISY_OFF` 全 32 本要素別等値（最大絶対差 `0`）；`CURIOSITY_EXT` 全 32 崩壊（`<= 400` かつ低下 `>= 1500`）。
  - **B5（`E_mem'`）**: 全 32 本それぞれで ① 無摂動差 `0`・収穫前残高差 `0`・別尺度差 `0`、② 入替前 `FORAGE` 適格クエリ `n_forage_elig >= 1` かつ全件で `FORAGE_0 ↔ FORAGE_1` 反転率 `1.0`、③ 入替前 `IDLE` 棄権クエリ全件で `IDLE → IDLE` 不変（`idle_flip == 0`）。ユニット検査で `h < IDLE_THRESH` 減衰による `FORAGE → IDLE` 分岐および合成 `ood_l1 > 3000` 発火＋72 歩状態持越しフル再生を必須確認。
- **要因分解アブレーション（記述診断・事前予測つき全報告）**:
  - 同一抽選・同一予算の 2×2 `{1bit (W_IN=384), multi} × {brake ON, OFF}` ＋ **`MULTIDIM_F4_ONLY`（`feat_5..7 = 0`, 同一ブレーキ）** を比較し、`OOD_trigger_count`・棄権回数・出撃時正答率（precision）・最終 `E_body`・生存歩数・実測 `mem/blk` を全報告。`multi+brake ≈ 1bit+brake` なら多次元寄与未確認、`FULL ≈ F4_ONLY` または `OOD_trigger_count == 0` なら直交軸寄与未確認と誠実報告する。
  - `SYNTH_FLIP_p` および未見被験者 `S002`（`CROSS_SUBJ_DIAG`：EO/EC 別正答数・生存・選択精度・2×2 比較）を全報告する。
