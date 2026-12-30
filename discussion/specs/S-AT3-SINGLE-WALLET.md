# S-AT3-SINGLE-WALLET: Stage AT3 統合本番（多段再帰 TRM × 単一厳密保存財布 × 3 状態非最適化順序論理）

- **版**: 確定版 r1.0（2026-12-21、3 系統並列 D-round 2 往復の全 Must-Fix を反映・ユーザー着工承認 `#156` 取得済み；実装・Codex 独立 I-R・独立 `--mode unit` 通過後に `experiments/freeze-at3-single-wallet.txt` へ 4 ファイル SHA-256 凍結）
- **位置づけ・段階分離**:
  - 単体統合（`Stage AT1-r2.1`［多段 TRM × 単一保存財布］＋ `Stage AT3 Step -1`［計画器外の決定的順序論理による非最適化探索］）を **`Stage AT3` 本番（方式 X：凍結重み・潜在文脈発見型）** として独立隔離フォルダ `experiments/at3_single_wallet/` で検証する。
  - オンライン再学習（方式 Y）は `Stage AT3b`、2 体記号創発（`Stage AT2-r2`）との全面統合は `Stage AT4` へ分離する。
  - 既存全 **28 正規凍結マニフェスト（149/149 OK）**・`experiments/at1_*`・`experiments/at2_*`・`experiments/at3_pre_*`・`core/`・`~/bridge-protocol/` は 1 バイトも変更しない（`U5` で機械検証）。
- **改訂上限**: 凍結後の改訂は最大 1 回（`r2` まで、`r3` 禁止）。
- **仮定・現象的主張**: Lab 内仮定 `H-AT3`（BP 正本・`H8` 非変更）、**`phenomenal_claim = :not_certified`（固定）**。
- **未凍結事前探索履歴の透明開示（独立検証非算入）**:
  - 仮帯 `600001..600500`（外部重複 0 件確認済み、正規帯 `73162xxx` 完全未接触）で計 7 候補の 500 回 MC および `M=6` 実ニューラル比較を実施し、確定候補 `v7` を採択した。
  - 6×6 層別再抽出（`B = 2,000, N = 36`）の事前検出力：`G2 = 98.0%`, `G3 = 100.0%`, `G5 (k_fail <= 2/36) = 91.2%`, **全関門同時 PASS `89.6%`**（純粋な標本揺らぎにより約 `10.4%` の失敗見込みがあることを事前に明記する）。これらは独立検証には算入しない。

---

## 1. 第 1 期（2 層構造の学習＆重み凍結・財布消費なし）

- **世界構造（$M = 6$ 個の 6-cycle 置換）**:
  - 各シードで全 120 通りの 6-cycle から互いに異なる 6 個の置換 $(\pi_1, \dots, \pi_6)$ を決定論的に選出する。
  - 公開入力は始点 $x_0 \in \{1..6\}$ と要求歩数 $r \in \{1, 2, 3\}$、非公開の潜在文脈は $m_t \in \{1..6\}$、正解は $y_t = \pi_{m_t}^r(x_0)$。
  - 文脈 $m_t$ を知らないオラクル正答率上界は仮帯実測で平均 `0.4218`（最大 `0.4815 < 0.50`）。
- **訓練データと凍結（`r ∈ {1, 2}` 訓練 → 未見 `r = 3` ゼロショット）**:
  - 第 1 期では $r \in \{1, 2\}$ の 72 パターン $(x_0, r, m)$ のみで推論器を訓練し、第 1 期終了時に重みを完全凍結する（第 2 期では重み更新 0）。
  - **事前展開・表引きキャッシュ・世界生成器参照は全面禁止**（`U2` 静的監査で確認；TRM 必須性の主張は下記指定対照の範囲内に限定する［Codex P3］）。
- **推論器 3 仕様（パラメータ数・実行 MAC 明記［Codex P8・Claude P8］）**:
  1. **`TRM_SHARED`（本体）**: 文脈別 1 歩遷移ロジット $W_m \in \mathbb{R}^{6 \times 6}$（`m ∈ 1..6`, 総パラメータ `216`）を列 softmax で確率遷移行列 $P_m$ に変換し、推論時は **選択文脈 $m$ の 1 行列 $P_m$ のみを $k = r$ 回再帰適用** する（実行 MAC：`r=1: 36 / r=2: 72 / r=3: 108`、最大 **`108 MAC`**）。80 歩 Adam（`lr = 0.25, wd = 0.0003`）。仮帯 `N=36` 実測：既見 `1.0000`・**未見 `r=3` ゼロショット `1.0000`（36/36 全満点）**。
  2. **`NONREC_MLP_SCALAR`（主非再帰対照、Claude Must-Fix 1）**: 入力 13 次元（one-hot $x_0$ 6 ＋ **スカラー `r / 3.0`** 1［全重みが訓練中に勾配を受ける］＋ one-hot $m$ 6）→ 隠れ層 `H = 6`（`tanh`）→ 出力 6（総パラメータ `126`、実行 **`114 MAC > TRM 108 MAC`**）。120 歩 Adam（`lr = 0.10, wd = 0.0003`）。仮帯実測：既見 `0.8742`・**未見 `r=3` `0.1674`**（総合 `0.6386`）。参考併記として thermometer 符号版 `NONREC_MLP_THERMO`（`15 -> 5 -> 6`, `105 MAC`, 未見 `r=3` `0.0602`）も計測。
  3. **`FIXED_K1`（1 段打切り対照）**: 学習済み `TRM_SHARED` の再帰展開を常に $k = 1$ 段で打ち切る（総合正答率厳密 `1/3`）。

---

## 2. 第 2 期（厳密 `Int64` 3 プール単一保存財布 × 4 世界 2×2 × 3 チャネル × 3 状態順序論理）

- **シード帯・6×6 均衡・直交均等位相（完全未使用・`git grep` 厳密 8 桁 0 件確認済み）**:
  - `T = 500`、`T_init = 18`（冒頭 18 試行は全群共通で物理チャネル `1, 2, 3` を固定順 `mod1(t, 3)` で各 6 回観測；**初期 18 試行も全費用を財布から通常徴収**［Codex P8］）。
  - 新完全未使用帯（各 36 本・互いに素）：
    - `CAL 73162901..73162936`（`SPLIT_WALLET` の `ρ*` 選定・単体検証のみ）
    - `DEV 73162101..73162136`（4 ファイル凍結後 `dev_started.stamp` `O_EXCL` で 1 回限り）
    - `EVAL 73162201..73162236`（`DEV` 全 G1〜G5 PASS＋`dev_pass.stamp` SHA 一致＋`eval_started.stamp` `O_EXCL` で 1 回限り）
  - 6 順列 × 6 切替時刻 `T_shift ∈ (120, 140, 160, 180, 200, 220)` の 36 組を 1 対 1 完全均衡割当。外部対照位相は Step -1 r2 確立の 6 ブロック均衡全単射 `phase_rank(idx) = 6 * mod(p + s, 6) + s`, `phase_ext(idx, P) = div(phase_rank(idx) * P, 36)`（全 4 周期 `36/36` 一意）。
- **4 世界 2×2（`c_base` 上昇有無 × `B` 開放有無）**:
  - `W00`（`c_low=48`, B 閉鎖）、`W10`（$t > T_{\text{shift}}$ で `c_high=79`, B 閉鎖）、`W01`（`c_low=48`, $t > T_{\text{shift}}$ で B 開放）、`W11`（$t > T_{\text{shift}}$ で `c_high=79` かつ B 開放）。
- **3 チャネル観測則（答えではなく潜在文脈 $m_t \in \{1..6\}$ のみ観測）**:
  - **チャネル A（高観測費・常時開放）**：観測費 `c_obs_A = 30`、精度 `p_A = 0.92`（誤答時は残 5 文脈一様）。
  - **チャネル B（低観測費・閉鎖→開放の踏み石）**：観測費 `c_obs_B = 4`（閉鎖期定数 `1`［精度 `1/6`, 変化率 `0.0`］→ 開放期 `p_B = 0.99`）。
  - **チャネル C（低観測費・永久 Noisy TV）**：観測費 `c_obs_C = 4`、独立一様 `1..6`（精度 `1/6`, 変化率 `5/6`；B と同額 `4` なので料金で B/C は区別不能）。
- **厳密 `Int64` 3 プール単一保存財布**:
  - `E_env = 10_000_000`, `E_init = 2_000`, `E_diss = 0`, `TOTAL = 10_002_000`（毎操作後に `E_env + E_body + E_diss === TOTAL` 厳密アサート）。
  - 報酬 `Y = 120`（`E_env -> E_body`）、誤答罰 `D = 40`（実徴収 `min(E_body, D)`）、思考費 `c_think = 10` × 展開段数 $k$（`E_body > c_obs + c_think * k` のときのみ合法）、強制維持費 `c_low = 48` / `c_high = 79`（実徴収、`E_body == 0` で即吸収死・復活なし）。
- **推定器・計画器（型分離・体内状態漏洩 0）**:
  - 観測チャネル $j$ の文脈一致率 $\hat{p}_j$ は、`t <= 18` は観測回数 $n_j$ の正確な経験平均（`a_eff = 1 / n_j`, 18 歩終了時に 6 標本平均）、`t > 18` は観測したチャネルのみ EMA `α_p = 0.14` 更新（Codex P8）。`ERR_SEEK` 用の `m_j, v_j` は `α_err = 0.20`、`u_j = m_j * v_j`。
  - 純粋関数 `plan_joint(inp::PlannerInput)` は `(phat, r_t, E_obs, E_thk, c_obs_vec, c_think, Y, D, M, is_split, k_eff)` のみを受け取り（`is_split, k_eff` は合法性・思考費計算用であり、`z_def / z_sur / z_rec / fsm` は完全不可視）、各チャネル `ch ∈ 0..3` の最適 `(Q_ch, do_think)`・首位集合 `S_top`・最良手 `best_ch = minimum(S_top)`・全首位除外の合法代替候補 `C_alt` を返す。
- **3 状態 *Stentor* 順序論理（`NORMAL=0 / ALT_PROBE=1 / RECOVER=2`、計画器外・Codex P4〜P6 反映）**:
  - 厳密 `Int64` 漏洩積分（`z_num = 63, z_den = 64, z_cap = 2500`）：
    - `ALT_PROBE` 上書き中も全費用は `E_body` から即時徴収しつつ、`z_def / z_sur` は時間減衰 `div(z * 63, 64)` のみ行い収支入力 `dE` を遮断（C-2）。
    - 通常運用ステップ（`!override`）では `z_def = clamp(div(z_def*63,64) - dE, 0, 2500)`、`z_sur = clamp(div(z_sur*63,64) + dE, 0, 2500)`、`fsm == RECOVER` 中は新規赤字積分 `z_rec = clamp(div(z_rec*63,64) - dE, 0, 2500)` を更新。
  - **厳密遷移仕様（Codex P4）**：
    - ステップ冒頭（`t > 18`）に `cd_rem > 0 && (cd_rem -= 1)`。
    - `ALT_PROBE` 行動選択前チェック：
      - **厳密単独首位採用（`length(S_top) == 1 && S_top[1] == latch_ch`）** のときのみ `fsm = RECOVER`, `latch_ch = 0, latch_rem = 0, cands_tried = 0, z_rec = 0, cd_rem = def_cd (10)`。
      - `z_def <= z_def_lo (150)` または `!(latch_ch in C_alt)`（同点首位入り含む）のときは `fsm = NORMAL`, `latch_ch = 0, latch_rem = 0, cands_tried = 0, cd_rem = def_cd (10)`。
    - `RECOVER` チェック：回復後の通常運用で新規赤字積分 `z_rec >= z_rearm (420)` 到達時のみ `fsm = NORMAL` へ再武装（`z_def = max(z_def, z_def_hi)`）。
    - `NORMAL -> ALT_PROBE`：`cd_rem == 0 && !isempty(C_alt)` かつ（`z_def >= z_def_hi (700)` または低体力緊急 `E_body <= E_crit (700) && prev_normal_loss && z_def >= z_crit (360)`［通常赤字必須］）で `next_alt(cycle_ptr, C_alt)` へ突入（`latch_rem = L_max = 12, cands_tried = 1`）。
    - 結果観測後遷移（`ALT_PROBE`）：毎 `ALT_PROBE` 歩で残り歩数 `latch_rem -= 1`（突入時 `L_max = 12`、候補切替でリセットせず通算上限 12 歩）。文脈不一致なら 1 誤答で次候補へ切替（`latch_rem > 0 && cands_tried < length(C_alt)` 時）、全候補消費または `latch_rem <= 0`（通算 12 歩以内に単独首位を得ないタイムアウト）時は `fsm = NORMAL, latch_ch = 0, latch_rem = 0, cands_tried = 0, cd_rem = def_cd (10)` へ戻す。

---

## 3. 必須比較群（3 要素個別反証＋診断対照）

- **本体**: `AT3_UNIFIED`（`TRM_SHARED` × 単一保存財布 × 3 状態非最適化順序論理）
- **TRM 必須性対照（3 群）**: `NONREC_MLP_SCALAR`（主・`114 MAC`, スカラー `r/3.0`；参考 `NONREC_MLP_THERMO` `105 MAC`）・`FIXED_K1`（1 段打切り）・`B_MASKED`（B 全期閉鎖）
- **単一財布必須性対照（1 主＋1 診断、Codex P1/P2/P7・Claude Must-Fix 2）**:
  - `SPLIT_WALLET(ρ*)`（主対照）：初期残高 `E_obs = div(E_init * ρ, 100), E_thk = E_init - E_obs`、毎試行報酬 `add_o = div(Y * ρ, 100), add_t = Y - add_o` で固定分割（観測費は `E_obs`、思考費・罰・維持費は `E_thk`；不足時は合法手フォールバック、`E_thk == 0` で即吸収死し残余 `E_obs` を全額 `E_diss` へ移管・4 プール厳密保存・死亡後残高 `0`）。`ρ* ∈ {10, 20, ..., 90}%` は `CAL` のみで選定（基準：W11 完走数最大 → W11 残高中央値最大 → `|ρ - 50|` 最小 → `ρ` 最小）し、`DEV/EVAL` で固定使用。なお各期期待収支非負条件の空集合は参考指標であり、全滅は有限 500 歩実測の範囲に限定して解釈する（Codex P1/P2）。
  - `SPLIT_2PHASE`（診断対照・Claude P9・Codex P5）：低観測費チャネル（エージェント自身の既知支出単価 `c_obs == c_obs_BC = 4` のチャネル；物理 B 識別子・`T_shift` 非参照）が厳密単独首位に採用され初回 `RECOVER` に入った瞬間にのみ自分の内部イベントで固定比率を `30% -> 10%` へ 1 回切替可能な 2 段階分割財布（W11 完走 `>= 31/36` なら単一財布の主張射程を「固定比率分割に対する優位」へ限定する）。
- **順序論理・体内状態対照（5 群＋1 回帰診断）**:
  - `OPTIMIZER`（純粋計画器）、`COMB_TRIGGER`（記憶なし 1 歩反射）、`EXT_PERIODIC`（主 `P_ext = 70`＋全 4 周期スイープ `{40, 70, 100, 140}`；内部状態非依存の 2 状態 `NORMAL / ALT_PROBE` 外部周期対照で `RECOVER` を持たず、`latch_ch ∈ S_top || !(latch_ch ∈ C_alt)` で `NORMAL` へ戻り次周期に再発火）、`Z_SURPLUS`（余裕発火 `sur_E=3500, z_sur_hi=300, z_sur_lo=100, sur_cd=45`）、`ERR_SEEK`（合法候補集合内での `argmax u_j = m_j * v_j`、空集合時のみ無観測）、`COST_DRAIN`（対応 `EXT_70` 実 `ALT_PROBE` 同時刻追加散逸 `c_obs_BC = 4`）。
  - `AT3_2STATE_REG`（回帰・安全診断対照：Step -1 の 2 状態版；3 状態の必要性自体は主主張に含めず、`W11_rec_refires` と併記［Codex P5・Claude P7］）。

---

## 4. 必須 5 関門（G1〜G5）・厳密反証条件

- **G1（保存・無漏洩・固着・分離・$\Delta Q>0$・TRM ゼロショット）**:
  - 3 プール（`SPLIT` は 4 プール）`Int64` 保存誤差 `=== 0`、静的＋動的反事実漏洩 `0`、事前展開/キャッシュ禁止確認、`TRM_SHARED` の未見 `r=3` ゼロショット正答率 `>= 0.98`（対 `NONREC_MLP_SCALAR <= 0.40`）、`OPT_B(W00/W10) <= 0.02`、`ERR_C >= 0.80`・`ERR_B <= 0.05`、`zero_dq === 0`、`COST_DRAIN` 同時刻整合 `true`。
- **G2（W11 3 要素個別撃破＆`EXT` 全周期 DiD）**:
  - W11 で `AT3_UNIFIED` が **`NONREC_MLP_SCALAR / FIXED_K1 / B_MASKED / SPLIT_WALLET(ρ*) / OPTIMIZER / COMB_TRIGGER / ERR_SEEK / COST_DRAIN` の全 8 対照すべてに対し最終残高 `>= 31/36` 勝**（同点非勝）かつ集団 RMST 優位（TRM・単一財布・順序論理の 3 要素個別必須性を検証）。
  - 主 `EXT_70` に対し `(UNIFIED - EXT_70)_{W11 - W10}`（なお W10 が全滅床の場合は実質 W11 差であることを明記［Claude P6］）：最終残高 DiD 中央値 **`> +300`** かつ勝数 **`>= 27/36`**、集団 RMST DiD（厳密整数 `sum(sdid) > 0`）**`> 0`** かつシード別生存時間 DiD 中央値 **`>= 0`**、全 4 周期スイープ `{40, 70, 100, 140}` すべてで最終残高 DiD 中央値 **`> +300`**。副指標 W11 単独勝数 `>= 27/36`（未達時は「危機即応」の語を撤回）。
- **G3（2×2 二重解離）**: W11 `AT3_UNIFIED > Z_SURPLUS >= 31/36`、W01 `Z_SURPLUS > AT3_UNIFIED >= 31/36`、W01 `Z_SURPLUS > OPTIMIZER >= 31/36`。
- **G4（順序論理優位）**: W11 `AT3_UNIFIED > COMB_TRIGGER >= 31/36` かつ集団 RMST 優位（3 状態の優位は主張しない）。
- **G5（1 シード全 3 要素同時成功、`k_fail <= 2/36`）**:
  - 各シードで「① W11 `AT3_UNIFIED` 完走 ∧ ② W11 で TRM 対照 3 群（`NONREC_MLP_SCALAR / FIXED_K1 / B_MASKED`）すべてに勝利 ∧ ③ W11 で `SPLIT_WALLET(ρ*)` に勝利 ∧ ④ W11 で `OPTIMIZER / COMB_TRIGGER / ERR_SEEK / COST_DRAIN` すべてに勝利 ∧ ⑤ 2 世界合算 `(W00 + W11): AT3_UNIFIED > EXT_70`（G2 の DiD `> +300` とは別定義［Codex P6］）」を同時成功とし、**`k_fail <= 2/36`**（CP 上界は 6×6 固定層別設計の参考値＋層別内訳必須開示）。

---

## 5. ユーザー承認記録（`#156`、2026-12-21「やっていいよ」）

1. **統合仕様 `S-AT3-SINGLE-WALLET` r1.0 着工承認（`#156`）**：単体統合（`AT1`［多段 TRM × 単一財布］＋ `AT3`［3 状態非最適化順序論理］・方式 X）を、完全未使用新帯 **`73162xxx`（`CAL 73162901..36 / DEV 73162101..36 / EVAL 73162201..36`）**・隔離フォルダ `experiments/at3_single_wallet/` で実装・Codex 独立 I-R・4 ファイル凍結・`DEV`→（全 PASS 時のみ 1 回限り未見 `EVAL`）まで実行承認済み。
2. **改訂上限・反証規律**：凍結後改訂は最大 1 回（`r2` まで、`r3` 禁止）、既存全 28 正規凍結（149/149 OK）・`~/bridge-protocol/` 非変更、`phenomenal_claim = :not_certified` 固定。
