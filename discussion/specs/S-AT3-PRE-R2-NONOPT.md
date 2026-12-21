# S-AT3-PRE-R2-NONOPT: Stage AT3 Step -1 r2（最終最小改訂・外部対照位相割当の均等被覆化、`r3` 禁止）

- **版**: **確定版 r2.0（最終改訂、`r3` 禁止）**（2026-12-21、ユーザー承認 `#155`「じゃあ案Aで進めていって」取得済み、3 系統並列 D-round 1 往復［Codex 総合 `ACCEPT`・Claude 条件付き `ACCEPT`］の全指摘を反映）
- **継承元・既存資産保護**:
  - 継承元：`discussion/specs/S-AT3-PRE-NONOPT.md`（確定版 r1.0、`91dbe9c1...`）、`experiments/at3_pre_nonopt/`、`experiments/freeze-at3-pre-nonopt.txt`（4/4 OK）。
  - **r1.0 消費済み `DEV 73160101..36` 診断**: G1 PASS・G3 PASS（`36/36×3`）・G4 PASS（`36/36`）・G5 PASS（`k_fail = 0/36`）・G2 主対照 `EXT_70`（`+770 [32/36]`, RMST DiD `+33.64`, W11 単独 `32/36`）・`EXT_40 (+1540)`・`EXT_100 (+990)` がすべて PASS した一方、副スイープ `EXT_140` のみ `endE DiD = +220.0 <= 300` で未達（`AT3_PRE_DEV_FAIL`, `EVAL 73160201..36` 完全未開封保護）。原因は `phase_ext(idx, 140) = mod(idx - 1, 140)` が `N = 36` で位相帯 `0..35`（全体の 25.7%）のみに偏在し、`T_shift` 層（`120..220`）と単調相関したため 18/36 シードで切替直後へロックオンしたことにある。
  - **既存資産完全保護**: 旧 `experiments/at3_pre_nonopt/`・旧凍結 `experiments/freeze-at3-pre-nonopt.txt`（4/4 OK）を含む既存全 **27 正規凍結マニフェスト（145/145 OK）** および `~/bridge-protocol/` は 1 バイトも変更しない（`U5` で機械検証）。
- **改訂上限・反証条件（`r3` 禁止）**:
  - 本 r2 が最終改訂であり **`r3` は禁止** する。
  - 新 `DEV 73161101..36` 未達時は新旧 `EVAL` とも 1 バイトも開封せず封印・保護停止し、新 `EVAL 73161201..36` 未達時も現行設計での `Stage AT3 Step -1` を公式閉鎖する（別原因での事後救済なし）。
- **仮定の位置づけ・現象的主張**: `H-AT3`（Lab 内仮定、`~/bridge-protocol/`・`H8` 非変更）、`phenomenal_claim = :not_certified`（固定）。

---

## 1. r1.0 からの唯一の設計変更点（外部対照位相割当規則 1 点のみ）

- **変更点（`phase_rank` / `phase_ext`）**:
  - 帯内連番 `idx ∈ 1..36` に対し `p = perm_idx(idx) - 1 ∈ 0..5`、`s = shift_idx(idx) - 1 ∈ 0..5` から直交全単射ランクを定義する：
    - **`phase_rank(idx) = 6 * mod(p + s, 6) + s`**（`0..35` の全単射：逆写像 `s = mod(r, 6)`, `q = div(r, 6)`, `p = mod(q - s, 6)`）
    - **`phase_ext(idx, P) = div(phase_rank(idx) * P, 36)`**
  - **性質と射程の明記（Codex P2 / Claude 5）**:
    - 対象全 4 周期 `P ∈ {40, 70, 100, 140}` はすべて `P >= 36` のため、`phase_ext(idx, P)` は各周期で `36/36` 一意となり `[0, P)` 全体を均等被覆する（`P=40: 0..38`, `P=70: 0..68`, `P=100: 0..97`, `P=140: 0..136`）。
    - 任意の `T_shift` 層（`s` 固定）でも任意の `perm` 層（`p` 固定）でも、ランクの 6 ブロック `0..5, 6..11, ..., 30..35` に厳密 1 本ずつ配置される（6 ブロック均衡）。
    - 注記：`mod(phase_rank, 6) = s` であるため、ブロック内の微細位相端数（`s * P / 36`）には `T_shift` 層との弱い単調相関が残る（エイリアシング「完全排除」とは記述せず、「全位相帯均等被覆＋6 ブロック均衡」と正確に記述する）。
    - 校正シード `CALIB_SEED = 12345`（`idx = 1`）では `phase_rank(1) = 0, phase_ext(1, P) = 0`。
    - 主周期 `P = 70` および `P = 40, 100, 140` すべてで位相が変わるため、r1.0 の結果は r2 の根拠に流用せず、新 `DEV 73161101..36`・新 `EVAL 73161201..36` の実測のみを判定根拠とする。

- **厳密 0 差分据え置き（`U5` で r1.0 との機械比較を実施）**:
  - 物理・エネルギー・学習・順序論理定数 29 項目すべて（`K=10, T=500, T_init=12, E_env_init=10_000_000, E_init=1_600, E_diss_init=0, TOTAL=10_001_600, Y=100, D=10, c_obs=4, c_low=70, c_high=91, pA=0.84, pB=0.99, alpha_p=0.22, alpha_err=0.20, L_max=14, z_num=63, z_den=64, z_cap=2500, z_def_hi=520, z_def_lo=120, def_cd=10, sur_E=3000, z_sur_hi=300, z_sur_lo=100, sur_cd=45, P_ext_main=70, P_ext_sweep=(40,70,100,140), eps_tie_near=10.0`）。
  - 4 世界 2×2（`W00/W10/W01/W11`）、3 チャネル観測則、厳密 `Int64` 3 プール財布、型分離計画器、対称漏洩積分、順序論理ラッチ `ALT_PROBE`、8 比較群＋副対照 2 群、CRN 生成則、G1〜G5 全関門閾値、`predictions.dev / eval` 30 項目すべて。

---

## 2. 隔離フォルダ・完全未使用新帯・未凍結事前検出力（独立検証へ非算入）

- **隔離フォルダ・凍結マニフェスト**:
  - `experiments/at3_pre_r2_nonopt/{at3_pre_r2_core.jl, run_at3_pre_r2.jl, at3_pre_r2_predictions.toml}`
  - 凍結：`experiments/freeze-at3-pre-r2-nonopt.txt`（上記 3 ファイル＋本仕様書 `discussion/specs/S-AT3-PRE-R2-NONOPT.md` の 4 ファイル）
- **完全未使用新帯 `73161xxx`（厳密 8 桁外部 `grep` 0 件確認済み・各 36 本・互いに素）**:
  - `CAL 73161901..73161936`、`DEV 73161101..73161136`（`dev_started.stamp` `O_EXCL` 1 回限り）、`EVAL 73161201..73161236`（`DEV` 全 G1〜G5 PASS＋`dev_pass.stamp` SHA 一致＋`eval_started.stamp` `O_EXCL` 1 回限り）。
  - 旧帯 `73160xxx`・`73150000..73159999`・仮帯 `500001..500500` は再利用禁止。
- **未凍結事前検出力（仮帯 `500001..500500`, 6×6 層別再抽出 `B = 2,000, N = 36`、独立検証非算入）**:
  - `P140 > 300`: `98.2%`、G2 `96.4%`、G3 `98.2%`、G4 `100.0%`、G5 `87.7%`、全関門同時 PASS `85.0%`（すなわち純粋な標本揺らぎによる失敗見込みが約 `15%` 存在することを事前に明記する）。

---

## 3. 単体検証 `U1〜U6` 追加要件（D-round Must-Fix 反映）

r1.0 の `U1〜U6` 全項目に加え、以下を機械検証する：
1. **U3 追加（位相全単射・6 ブロック均衡・4 周期一意性・CRN 共用）**:
   - `phase_rank(1..36)` が `0..35` 全単射・各 `T_shift` 層および各 `perm` 層で 6 ブロック各 1 本であること。
   - `P ∈ {40, 70, 100, 140}` の各周期で 36 本の `phase_ext` が `36/36` 一意であり、かつ同一シード内の `EXT_PERIODIC` / `COST_DRAIN`（`P=70` 連動）が同一位相を参照していること。
2. **U5 追加（r1.0 とのホワイトリスト 0 差分比較＋既存全 27 凍結 145/145 OK）**:
   - 旧 `experiments/at3_pre_nonopt/at3_pre_core.jl` と新 `at3_pre_r2_core.jl` の行差分を機械抽出し、許可ホワイトリスト（モジュール名・TOML ファイル名・シード帯 `73161xxx`・`phase_rank` / `phase_ext` 定義・コメント行）以外の実行ロジック差分が **厳密 0 行** であることをアサート。
   - 旧 `at3_pre_predictions.toml` と新 `at3_pre_r2_predictions.toml` の `[constants]`・`[gates]`・`[nontrivial]`・`[predictions.dev]`・`[predictions.eval]` が **厳密 0 差分** であることを機械比較。
   - 既存全 **27 正規凍結マニフェスト（旧 26 件 141 項目＋`freeze-at3-pre-nonopt.txt` 4 項目＝計 145/145 OK）** の欠落 0・全 OK を機械検証。
3. **診断ログ併記（関門・予測項目外、Claude 提案 9）**:
   - `EXT_140` において、初回発火（`t > T_shift`）が切替直後窓 `[T_shift + 1, T_shift + 45]` に落ちたシード数（`ext140_lockon_count / 36`）を診断として全帯で出力する（r1.0 の `DEV` では構造的に 18/36；r2 の反証指標として確認）。
