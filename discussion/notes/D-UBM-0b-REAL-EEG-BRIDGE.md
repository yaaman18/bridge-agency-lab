# D-UBM-0b-REAL-EEG-BRIDGE — 実 `universal-brain-xtiny`（1.6M）× 公開人間 EEG 因果ブリッジ設計書（r1.1）

- **作成日**: 2026-12-12
- **ブランチ**: `feat/ubm-route12`
- **D-round 履歴**: 3 社並列 D-round 2 往復（`neon-lab` / `claude-lab` / `codex-lab`）の全指摘を反映済み
- **不変条件**:
  - `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・既存 30 凍結（`freeze-ubm-0a.txt` 含む 103/103 OK）・`~/universal-brain/` 公式ソースコードは一切変更しない。
  - `experiments/ubm_0a_multiscale_bridge/ubm_0a_core.jl`（sha `fa99e56c50da7a7c6600a8a39d89b5fc3db85d63a6f6fb1ef028182ae1f256e4`）を **1 バイトも変更せず `include` 継承**する。
  - `phenomenal_claim = :not_certified` 固定。LLM 通訳層は読取専用・還流禁止。
  - **主張範囲の誠実明記**：`UBM0aCore` が受け取る入力は 1 bit の `cue` 射影であるため、`UBM-0b` の合格は **「実 `universal-brain-xtiny`（1.6M）の 1-bit 射影チャネル＋凍結 `UBM0aCore` のエンドツーエンド疎通・厳密保存則・窓終了時因果性・耐性確認」** に限定する。`SYNTH_FLIP_p`（実誤り率 `p` の合成対照）との生存差が 0 と区別できなければ「UBM 固有の高次表現寄与」とは主張しない。また `EO`（`S001R01.edf`）と `EC`（`S001R02.edf`）は別録音であり、録音セッション差・録音順との交絡があることを明記する（`S002` でも条件と録音順は対応するため、`S002` 転移成功だけで録音順交絡の解消とは主張しない）。

---

## 1. 全体構成・データ分割・リーク遮断（P1）

### 1.1 対象モデル・外部データ（リポジトリ外隔離・完全 64 桁 SHA-256 凍結）
すべて `/Users/yamaguchimitsuyuki/universal-brain/.venv312/` 配下に隔離し、`~/bridge-agency-lab` にはコピー・コミットしない。
- **モデル**: `facebook/universal-brain-xtiny`（snapshot `7efc94d6b562e96b2ac4f0c1746153bc999e8488`, 6 layers, width 128, 1.6M encoder, Code MIT / Weights CC BY-NC 4.0）
  - `model.safetensors` (`184,541,024` bytes): `57b0999d1c163b94de88ecc70562335cf16bbb06eb00045925e2d22d3e54a304`
- **公開人間 64ch 脳波データ**: PhysioNet EEGBCI（Goldberger et al. 2000; Schalk et al. 2004, ODC-By 1.0, 160 Hz, 各 60 s）
  - `S001R01.edf`（被験者 1 開眼安静 EO）: `4743b736131a7e147c150e8b37711029b6cda5e356c4b3e8261a03cdcaaf8b0c`
  - `S001R02.edf`（被験者 1 閉眼安静 EC）: `31a95e0a880e6c3d89960d9d62c144f24cc4e9f5d7e93c7f864ef61cd49e847e`
  - `S002R01.edf`（被験者 2 開眼安静 EO）: `d542689b31c977838f20b1a2062865b98ecf10a7e9702f56f101000d47f2ec68`
  - `S002R02.edf`（被験者 2 閉眼安静 EC）: `666a9299341ece77522df050b1ddd128179a540548d82642ba975a65b4f6d84e`

### 1.2 時間分割と封印規律（dev → eval リーク完全遮断）
- `S001` 録音（60 s, 160 Hz, 9600 samples）をサンプル重複ゼロで厳密分割する：
  - **`calib` 区間（`[0.0, 24.0 s)` = サンプル `[0, 3840)`）**：8 s 窓（1280 samples）を 2 s 刻み（開始 `0, 2, 4, ..., 16 s`、最大終了 `24.0 s`、EO 9 窓・EC 9 窓 = 18 窓）。
    - 重心差ベクトル `v = (mu_EC - mu_EO) / ||mu_EC - mu_EO||` と中点閾値 `b = 0.5 * v · (mu_EO + mu_EC)` を算出する（`||mu_EC - mu_EO|| == 0` なら `CALIB_FAIL` で即停止）。
    - **`--mode unit` と `--mode dev`（シード `882612201..882612232`）は `calib` 区間（`[0, 3840)`）のみを読み、18 窓のみ使用する**（同一区間評価のため楽観的であり、配線・疎通確認専用と明記）。
  - **`eval` 区間（`[24.0, 60.0 s)` = サンプル `[3840, 9600)`）および `S002`（`S002R01.edf`, `S002R02.edf`）**：
    - **`experiments/freeze-ubm-0b.txt` の凍結完了まで、`unit` も `dev` もコードから一切アクセス・ハッシュ読込・開封しない**（全 EDF の 64 桁 sha256 実測照合は、凍結後の初回 `--mode eval` 抽出直前に行う）。
    - 評価窓：開始 `24, 26, ..., 52 s`（最小開始 `24.0 s`、EO 15 窓・EC 15 窓 = 30 窓、`calib` と 0 サンプル重複）。非重複部分集合：開始 `24, 32, 40, 48 s`（EO 4 窓・EC 4 窓 = 8 窓、終了 `<= 56.0 s`）。
- **真値 `y` の用途限定**：
  - `calib` の真値 `y` は `mu_EO, mu_EC` の校正と `dev` 窓抽選・採点に使う。
  - `eval` の真値 `y` は対象クラスの窓抽選と環境側採点のみに使い、AUE 入力 `frames.jsonl` の `cue` には固定射影判定 `ŷ = (dot(e, v) >= b ? 1 : 0)` のみを出力する。
- **埋め込み表とキャッシュ迂回検証**：
  - 各窓を `(edf_id, start_sample, end_sample, extract_cfg_sha256)` でキー付けした埋め込み表としてリポジトリ外（`.venv312/ubm_0b_artifacts/`）に 1 回抽出し、表の sha256 を来歴に記録する。
  - ランダム選択した 3 窓をキャッシュ迂回で生 EDF から再抽出し、有限性確認後に埋め込み表とバイト列完全一致することを必須関門とする。
- **独立性の記述**：EEG 窓精度は固有 30 窓（重複あり）と非重複 8 窓の各 1 回採点で 2 通り報告する。32 シードの生存比較はこの固定窓集合に条件づけた抽選反復（288 cue 歩は独立標本ではない）と明記する。

---

## 2. 窓終了時因果性・前処理・決定性・互換シム監査（P2）

### 2.1 窓単位前処理（過渡回避＆窓終了時因果性）
1. 生 160 Hz 配列から 8 s 窓 `[start, start + 1280)` を切り出す（読み込みは必ず対象区間切り出し後に処理）。
2. 窓内先頭減算：`seg = seg - seg[:, :1]`
3. 窓内リサンプリング：`scipy.signal.resample_poly(seg, 5, 4, axis=-1, padtype="line")` → `(C, 1600)`（200 Hz）
4. 窓内ゼロ位相フィルタ：`sosfiltfilt(butter(4, [0.1, 75.0], 'bandpass', fs=200.0, output='sos'))` → `filtfilt` notch 50 Hz (`Q=30`) → `filtfilt` notch 60 Hz (`Q=30`)（0.1 Hz 立ち上がり過渡による前半支配を回避）。
5. 窓内 robust scaling：チャネル毎 median/IQR で正規化し `±20.0` クリップ、`float32` 変換。
- **半窓分散比チェック（過渡・偏り診断）**：`calib` 18 窓の中央値について前半（`0..800`）対後半（`800..1600`）のチャネル平均分散比が `[0.5, 2.0]` 内に収まることを `--mode unit` の必須チェックとし、ハイパスなし対照の半窓分散比も記述並記する（※実測では `hp = 0.858` 対 `no-hp = 0.965` とわずかに比が開くが `[0.5, 2.0]` 内であり、両端に同程度の強い過渡があれば比は 1 になり得るため、通過から過渡の完全不在は結論しない）。

### 2.2 生 EDF 因果不変性テスト（キャッシュ完全迂回）
- 定義：**窓終了時刻 $t_{\text{end}}$ 基準の因果性**（`[0, split_sample)` を保存し `i >= split_sample` をノイズ改変したとき、終了添字（排他的）`<= split_sample` の全窓が影響を受けないこと）。
  - `--mode unit` では `calib` 内の `split_sample = 2560`（`16.0 s`、終了 `<= 2560` の窓：`[0, 1280)`, `[320, 1600)`, `[640, 1920)`, `[960, 2240)`, `[1280, 2560)` の 5 窓）を用いて `eval` 区間非接触を保つ。
  - `--mode eval` では `split_sample = 5120`（`32.0 s`）でも追加検証する。
- 検証項目（すべてキャッシュ迂回・生 EDF から再抽出）：
  1. 終了添字 `<= split_sample` の全窓の埋め込みが、有限性確認後に**バイト列完全一致**。
  2. 同一抽選列（前半に非改変窓のみ、後半に改変域と交わる窓を配置）で、最初に改変域と交わる窓を投入する直前ステップまでの `tokens` および Julia `UBM0aCore` 行動が完全一致。
  3. **漏洩陰性対照**：区間全体一括 `resample_poly`＋一括 robust scaling を行うリーク版で、過去窓の埋め込み差（`max_abs_diff > 0`）を必ず検出すること。

### 2.3 決定性固定と互換シム監査（`ubm_compat_shim.py`）
- `OMP_NUM_THREADS=1`, `MKL_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `torch.set_num_threads(1)`, `torch.use_deterministic_algorithms(True)`, `enc.eval()`, `dtype=float32`, `HF_HUB_OFFLINE=1` を強制固定。
- 互換シム単体テスト（`--mode unit`）：
  1. 公式 `model.safetensors` ロード時に `missing_keys == []` かつ `unexpected_keys == []`。
  2. `RMSNorm` の `eps=None`（`torch.finfo(x.dtype).eps` 使用）と `eps=1e-5` の厳密参照式一致（`max_abs_diff < 1e-6`）。
  3. 固定シード合成入力に対する `enc` の 2 回連続推論のバイト列完全一致。

---

## 3. ライセンス隔離・来歴・凍結ガード（P3）
- **CC BY-NC 派生物のリポジトリ外隔離**：`model.safetensors`・`.edf`・抽出済み埋め込み表・`frames.jsonl`・`eval_truth.jsonl`・`provenance.json`・`emissions.jsonl`（重み派生物 `license_taint = "cc_by_nc_4_0"`）はすべて `/Users/yamaguchimitsuyuki/universal-brain/.venv312/ubm_0b_artifacts/` に書き出し、`~/bridge-agency-lab` 内には置かない。
- **外側ラッパーによる `license_taint` 付与**：凍結済み `ubm_0a_core.jl` の `write_emissions_jsonl` は `"license_taint" => "none"` 固定のため、`UBM-0b` は凍結 `UBM0aCore.read_frames_jsonl` と `UBM0aCore.run_episode` を無変更で通した結果を、外側ラッパー `write_emissions_ubm0b_jsonl` が `provenance.json` の `license_taint = "cc_by_nc_4_0"` を明示的に**付与**して書き出し、全行で `license_taint == "cc_by_nc_4_0"` および `phenomenal_claim == "not_certified"` の一致を検証する。
- **ODC-By / CC BY-NC 帰属表示**：`provenance.json` に PhysioNet EEGBCI（Goldberger et al. 2000; Schalk et al. 2004, ODC-By 1.0）、Meta FAIR Universal Brain Model（Banville et al. 2026, Code MIT / Weights CC BY-NC 4.0）、依存ライブラリ版、`ubm_compat_shim.py` sha256、`weights_sha256`、EDF sha256 を記録する。
- **凍結マニフェスト `experiments/freeze-ubm-0b.txt`（厳密 6 行）**：
  1. `discussion/notes/D-UBM-0b-REAL-EEG-BRIDGE.md`
  2. `experiments/ubm_0b_real_bridge/ubm_0b_predictions.toml`
  3. `experiments/ubm_0b_real_bridge/ubm_compat_shim.py`
  4. `experiments/ubm_0b_real_bridge/ubm_0b_extract.py`
  5. `experiments/ubm_0b_real_bridge/run_ubm_0b.jl`
  6. `experiments/ubm_0a_multiscale_bridge/ubm_0a_core.jl`（無変更継承の照合）
  - `dev` / `eval` 起動時に `freeze-ubm-0b.txt` 6 行＋`weights_sha256` の完全一致を必須検証（`eval` では全 4 EDF の 64 桁 sha256 も必須照合；`dev` は `S001R01/R02` の `calib` 区間のみ読込し未見区間へ非接触）。不一致時は `FREEZE_GUARD_FAIL` で exit 2。

---

## 4. ハードゲート（B1〜B5）・判定優先順・シード規律（P4）
- **シード帯（`rg` 0 ヒット確認済み）**：
  - `dev`: `882612201..882612232`（32 本、`calib` 18 窓のみ使用・疎通確認用）
  - `eval`: `882612301..882612332`（32 本、未見 `eval` 30 窓使用・凍結後 1 回限り）
- **判定優先順（厳密固定）**：
  1. **凍結・B1 不成立時**：`VERDICT: UBM_0B_INVALID [failed: B1]`（試験無効を最優先；`CHANNEL_FAIL` へ誤分類しない）
  2. **B1 成立 かつ `acc_eval_30 < 0.80`（23/30 以下）**：B2〜B5 および全記述診断は完走して全数値を開示したうえで、最終判定は **`VERDICT: UBM_0B_CHANNEL_FAIL`** を優先する。
  3. **B1 成立 かつ `acc_eval_30 >= 0.80`（24/30 以上） かつ B2〜B5 のいずれか未達**：`VERDICT: UBM_0B_FAIL [failed: ...]`（exit 1）。
  4. **B1 成立 かつ `acc_eval_30 >= 0.80` かつ B2〜B5 全成立**：`VERDICT: UBM_0B_PASS`（exit 0）。
- **ハードゲート定義（`UBM-0a` 基準無緩和）**：
  - **B1（来歴・保存則・実 UBM 因果不変性）**：`weights_sha256`（＋`eval` 時は全 4 EDF 64 桁 sha256）一致、外側ラッパー付与 `license_taint == "cc_by_nc_4_0"` 全行一致、保存誤差厳密 `0`・負残高 `0`・衝突 `0`、キャッシュ迂回 3 窓バイト一致、生 EDF 未来改変エンドツーエンド因果検査 PASS、漏洩陰性対照検出 PASS。
  - **B2（多時間スケール優位性＋無死アブレーション）**：
    - (B2a) 32 シードで `REFLEX`, `MEM_RESET`, `BEST_SINGLE_FIXED_K`, `BEST_SINGLE_PER_SEED_MAX` のすべてに対し、**勝ちシード数 `>= 28/32`（同着は非勝ち、勝・同着・敗と中央値差を全報告）かつ `median(Δ) >= 500` 歩**（片側二項符号検定 $p = 9.65 \times 10^{-6}$、4 対照 Bonferroni 補正後 $p_{\text{adj}} < 4 \times 10^{-5}$）。
    - (B2b) 無死アブレーション（`-fast`, `-mid`, `-slow`）：全シード `queries_seen == (32,32,32)` かつ対象尺度正答率低下 `>= 30 pt`。
  - **B3（時間構造の因果性）**：同一抽選列で対にした `YOKED_IND` と `SHUFFLE_CUE_SHIFT1` の双方に対し、**各 `>= 28/32` 勝（同着非勝ち、2 対照 Bonferroni 補正後 $p_{\text{adj}} < 2 \times 10^{-5}$）かつ `median(Δ) >= 500` 歩**（シフト後一致率 `<= 0.70`）。
  - **B4（`NOISY_TV` 配線健全性＋陽性対照崩壊）**：本群連続 `PROBE_NOISE == 0` かつノイズなし群からの生存低下 `== 0`；`CURIOSITY_EXT` 全 32 シードで `alive <= 400` かつ低下 `>= 1500` 歩。
  - **B5（`E_mem'` 反実仮想プローブ）**：無摂動差 `0`、収穫前残高差 `0`、**`n_non_tied > 0`（分母 0 は FAIL）** かつ `FORAGE_0 ↔ FORAGE_1` 即時反転率 `1.0`、別尺度クエリ即時差 `0`。
- **記述診断（ゲート外・事前予測つき全報告）**：
  - `SYNTH_FLIP_p`：実誤り率 `p = 1 - acc_eval_30` で `UBM-0a` の `cue` を独立反転させた合成対照（32 シード）。本群との生存差を報告。
  - `CROSS_SUBJ_DIAG`：固定 `(v, b)` を未見被験者 `S002`（`S002R01.edf` / `S002R02.edf` 全区間 27 窓×2 条件［計 54 窓］＋非重複 7 窓×2 条件［計 14 窓］）へ転移した条件別（EO・EC 別）の正答数（分子・分母）と生存を記述する（`S002` の成績で `S001` 未達を補わない）。
- **実行規律**：必ず `set -o pipefail` を付け、`dev` 不通過時は `eval` を実行しない。
