# S-AT5-REAL-EMBODIED-CORE (確定版 r1.1・凍結前バグ修正反映): 次元非依存・未知ダイナミクス対応の実時間 AUE コア（Phase A 凍結認証 ＋ Phase B Mac マイク・カメラ実時間接続／Raspberry Pi 共通契約）

- **状態**: **確定版 r1.1（承認 `#161`・凍結前 I 段発見バグ修正反映：相互融通禁止 `SPLIT_WALLET` 厳密化・長期夜間危機期 `Ph3`・`U6` 生存歩計測・`R1..R7` 明文化；未凍結・正規予約帯 `73167xxx` 完全未接触）**
- **起草・改訂日**: 2026-12-29
- **ユーザー方針**: 2D 仮想波動空間の作り込みをやめ、現実世界へそのまま投入できる次元非依存・未知ダイナミクス対応の実時間 AUE コアを実装する。第一歩は Mac マイク＆カメラ（外部依存ゼロ：ブラウザ Web Audio / WebRTC → `127.0.0.1` Julia サーバ）、次段は Raspberry Pi 各種センサー（同一 JSON/HTTP `CoreInput` 契約でコア無改変展開）。
- **不変規律**:
  - `phenomenal_claim = :not_certified` 固定（Lab 内仮定 `H-AT5`）。通訳は厳格な一方向・読取専用に限り系へ戻さない。
  - 既存全 **33 正規凍結マニフェスト**（計 **169 項目**、および各マニフェスト本体 SHA-256 33 件）と `~/bridge-protocol/` は 1 バイトも変更しない。
  - テレパシー禁止（全入力は `CoreInput` 経由のみ）。用語は「運用中の重み更新（連続学習）」。
  - 役割分離：実装＝`claude-lab`、読取専用独立 I-R＝`codex-lab`。
  - 改訂上限：凍結後改訂は最大 1 回（`r2`）まで・`r3` 全面禁止。
  - **帯役割の厳密固定**: 全モデル・経済定数は仮帯探索（`701801..32`、探索結果であり独立検証非算入）後に本仕様 r1.0 で凍結する。正規新帯 **`73167xxx`**（両リポジトリ 8 桁厳密重複 0 確認済み、`N = 72`/帯）の役割は以下へ厳密限定：
    - `CAL 73167701..72`: `SPLIT_WALLET` の $\rho^*$ 選定・`U4` 粗信号抜道プローブ検証・感度開示のみ（コア定数変更禁止）。
    - `DEV 73167101..72`: 1 回限り（`O_EXCL`）。全関門 PASS で `dev_pass.stamp` 発行。1 関門でも未達なら `EVAL` 未開封停止。
    - `EVAL 73167401..72`: `dev_pass.stamp` 存在時のみ 1 回限り確認的開封。

---

## §0 主張範囲の誠実な限定
1. **認証対象（Phase A）**: ハードウェア非依存の連続センサ契約 `CoreInput` 上で、既知物理式・場所ラベル・手動緊急切替 if-else を使わず、単一 3 項 EFE × 状態ゼロ純粋 SGD＋スロット別有償 FIFO × 厳密 `Int64` 3 プール保存財布により、遅延交差随伴・非忘却再訪・随伴反転・持続同電力 TV 回避・危機ホメオスタシスを全 11 対照に対し同時達成すること。
2. **Mac 段（Phase B）および ARM 互換の誠実な限定**: Phase B（Mac マイク・カメラ実時間 UI）は認証ではなく実演・リプレイ検証とする。固定順自前ループ（BLAS 非依存）により同一機種（計測ホスト Mac）での JSONL リプレイ逐歩ビット完全一致・保存誤差 0・1 歩 $\le 2.0\text{ ms}$（本 Mac 基準）を保証する。Mac と実 Raspberry Pi 間の異機種ビット一致は実機未照合のため未検証（将来実機接続時に同一 JSONL で照合）と明記し、運動効果器による外界作用も次段のラズパイ実機で別途検証する。

---

## §1 ハードウェア非依存契約・厳密 `Int64` 保存経済

### §1.1 コア入力契約 `CoreInput`（外部採点タグ完全隔離）
```julia
struct CoreInput
    t::Int
    dt_ms::Int
    wake::Tuple{Int, Int}         # 2-bit 量子化粗ウェイクアップ (0..3)、ターゲット符号と直交
    x1::NTuple{4, Float64}        # Modality 1 精密特徴（Mac マイク [rms, low, mid, high]）
    x2::NTuple{4, Float64}        # Modality 2 精密特徴（Mac カメラ [luma, motion, lr_bal, ud_bal]）
    valid::Tuple{Bool, Bool}      # 無音と欠測を厳密区別（false=欠測）
    env_stress::Float64           # 環境負荷倍率（通常 1.0）
    storm_ratio::Float64          # 危機一様散逸比（通常 0.0）
end
```
- **任意 $(M, d_m)$ ラズパイ拡張アダプタ**: `project_to_core_input(t, dt_ms, wake_vec, feats_vec, valid_vec; env_stress=1.0, storm_ratio=0.0)` により任意モダリティ数 $M \ge 2$・任意次元 $d_m \ge 2$（先頭 2 モダリティ／残余合成＋先頭 4 次元ゼロ埋めまたは集約）を因果的・決定論的に `CoreInput` へ写像（`U6` で $M=3, d_m=3$ を検証）。
- **固定順自前ループ**: 全内積・ノルム・和を固定インデックス順のスカラループで記述。

### §1.2 行動空間・厳密 `Int64` 3 プール保存・決済順序（負残高厳禁）
- **行動**: `ACT_REST = 0`, `ACT_A1 = 1`, `ACT_A2 = 2`, `ACT_ALL = 3`（同点タイブレーク順：`0 < 1 < 2 < 3`）。
- **保存式**: `E_env + E_body + E_diss == TOTAL_E (10_000_000)`、`E_env >= 0, E_body >= 0, E_diss >= 0`（毎歩誤差厳密 `0`、死亡後復活 `0`）。
- **定数（全群完全対称・無償記憶ゼロ）**:
  - `E_INIT = 2_400`, `DELTA_LAG = 4`, `C_REST = 3`, `C_A1 = 14`, `C_A2 = 14`, `C_ALL = 28`, `C_MEM_SLOT = 1`
  - `has_mem(kind) = !(kind in (:FIXED_WEIGHT, :WAKE_BANDIT, :ALWAYS_REST))`
  - `action_cost(act, stress, has_mem) = round(Int64, Float64(base(act)) * stress) + (has_mem ? C_MEM_SLOT : Int64(0))`
  - `BASE_SUPPLY = 0`, `BONUS_SCALE = 270.0`, `C_WRONG_PEN = 340`, `ELL_S = 0.6931471805599453`
- **毎歩の厳密決済順序（死亡時 `alive == false` は即 `ACT_REST` 返却で全状態不変、`SPLIT_WALLET` は `E_info` と `E_act` の相互融通完全禁止）**:
  - `SPLIT_WALLET` 初期分割：`E_info = E_INIT * rho ÷ 100`, `E_act = E_INIT - E_info`（`E_info + E_act == E_body` を全歩厳密保存、かつ維持口座 `E_act <= 0` で維持不能死）。
  1. **危機ショック散逸（`storm_ratio > 0`）**: `sd = min(E_body, round(Int64, Float64(E_body) * storm_ratio))`; `E_body -= sd; E_diss += sd`。`SPLIT_WALLET` は `di = min(E_info, round(Int64, Float64(E_info) * storm_ratio))`; `da = sd - di`; `if da > E_act; da = E_act; di = sd - da; end`; `E_info -= di; E_act -= da`（`E_info >= 0, E_act >= 0, E_info + E_act == E_body` 厳密保存）。`E_body <= 0 || (split && E_act <= 0)` なら `alive = false` で即終了。
  2. **静寂バースト解除**: `!valid[1] || wake[1] < 2` なら `last_m1_slot = 0`。
  3. **行動選択**: `choose_action_real`（`x1, x2` 一切非参照）。`SPLIT_WALLET` は `att1 && E_info < cost` または `act == ACT_A2 && E_act < cost` の候補を禁止。
  4. **行動費支払（相互融通禁止）**:
     - 通常群：`paid = min(E_body, cost)`; `E_body -= paid; E_diss += paid`; `E_body <= 0` なら `alive = false` で即終了。
     - `SPLIT_WALLET`：`att1` なら `E_info` から `paid = min(E_info, cost)` を支払 (`E_info -= paid; E_body -= paid; E_diss += paid`)；`!att1`（`REST` または `ACT_A2`）なら `E_act` から `paid = min(E_act, cost)` を支払 (`E_act -= paid; E_body -= paid; E_diss += paid`)。**`E_act` 不足時に `E_info` から借用しない**。`E_body <= 0 || E_act <= 0` なら維持不能死 (`alive = false`) で即終了（この時点で `E_info` に残存する資金は `E_body` に残るが死亡確定、ペア勝敗評価時の終端残高は死亡個体 `0` として扱う）。
  5. **M1 精査（`att1 && valid[1]` のみ）**: `f1 = update_and_norm!(norm1, x1)`。`wake[1] >= 2` ならスロット割当 `k`、`last_m1_slot = k; last_m1_t = t`、`is_known_tv = (kind != :CURIOSITY_ERR) && (n_assoc[k] >= 2.0) && (p_assoc[k] < 0.30)`。`!is_known_tv && !haskey(pending, t + DELTA_LAG)` なら `pending[t + DELTA_LAG] = (k, f1, predict_slot(a, k, f1))`。
  6. **保留満期・M2 精査決済（排他的 `if / elseif` により二重決済を厳禁）**:
     - `if haskey(pending, t)`：`k_due, f1_due, p_due = pop!(pending, t)` し `pred_sign = (p_due >= 0.5 ? 1 : -1)`。
       - `if valid[2] && wake[2] < 2`（M2 無反応・欠測除外）：`n_assoc[k_due] += 1.0; p_assoc[k_due] *= 0.40`（`x2` 非参照）。
       - `elseif att2 && valid[2] && wake[2] >= 2`：`f2 = update_and_norm!(norm2, x2)`、`y_obs = (f2[3] >= 0.0 ? 1 : -1)`、`hit = (pred_sign == y_obs)`、`p_y = (y_obs > 0 ? p_due : 1.0 - p_due)`、`ell_c = -log(clamp(p_y, 1e-4, 1.0 - 1e-4))`。`hit` なら `bonus = floor(Int64, BONUS_SCALE * max(0.0, ELL_S - ell_c))`、誤答なら `pen = C_WRONG_PEN`。`settle_real_sgd!` を 1 回実行（`FIXED_WEIGHT` は統計のみ更新、重み・FIFO 非更新）。
     - `elseif att2 && valid[2]`（上記 `if` と排他：`WAKE_BANDIT / ALWAYS_ALL` 等の保留なし M2 精査）：`f2 = update_and_norm!(norm2, x2)`、`wake[2] >= 2` なら `pred_sign = 1; y_obs = (f2[3] >= 0.0 ? 1 : -1); hit = (pred_sign == y_obs); !hit && (pen = C_WRONG_PEN)`。
  7. **補充・誤答罰の厳密反映（負残高絶対ゼロ・相互融通禁止）**:
     - `sup = min(E_env, BASE_SUPPLY + bonus); E_env -= sup; E_body += sup`。
     - `SPLIT_WALLET`: `add_i = round(Int64, Float64(sup) * (rho / 100.0)); E_info += add_i; E_act += (sup - add_i)`。
     - `pen > 0`: 通常群は `dp = min(E_body, pen); E_body -= dp; E_diss += dp`；`SPLIT_WALLET` は `dp = min(E_act, pen); E_act -= dp; E_body -= dp; E_diss += dp`（`E_info` からの借用禁止）。
     - `alive = (split ? (E_act > 0 && E_body > 0) : (E_body > 0))`。

---

## §2 コア数理（全式・初期値・12 群差分の一意確定）

1. **因果正規化 `update_and_norm!(cn, x)`**:
   - `en = sqrt(x1^2 + x2^2 + x3^2 + x4^2)`。`en <= 1e-12` なら `(0.0, 0.0, 0.0, 0.0)` を返す（`cn.n` のみ +1）。それ以外は `(x1/en, x2/en, x3/en, x4/en)`（`en > 1e-12` の全正定数スケール $\alpha x$ に対し厳密スケール不変！）。`cn.n += 1; alpha = (cn.n < 10 ? 1.0/cn.n : 0.05); cn.rms = (1-alpha)*cn.rms + alpha*en`。
2. **自己組織化スロット `match_or_alloc_slot!(a, f)`（`K_SLOTS = 6`）**:
   - `NAIVE_ONLINE` は常に `1`。
   - `e2=f2^2, e3=f3^2, e4=f4^2, s_all=f2+f3+f4`。
   - `p1 = max(0.0, e2 - 0.45*(e3+e4))`, `p2 = max(0.0, e4 - 0.45*(e2+e3))`, `p3 = max(0.0, e3 - 0.45*(e2+e4))`, `p4 = max(0.0, 0.45*s_all^2 - 0.65*max(e2,e3,e4))`。
   - `nrm = sqrt(p1^2+p2^2+p3^2+p4^2)`。`nrm <= 1e-12` ならスロット `1` へフォールバック。それ以外は `v = (p1/nrm, p2/nrm, p3/nrm, p4/nrm)`（本世界生成系の構造信号は反対極性 2 帯域が相殺するため $s \to -s$ に対し $s_{\text{all}}^2$ が実質不変、広帯域 TV は 3 帯域同符号で $p_4$ 支配）。
   - 初期化済みスロットと内積 `sim` を取り最大 `best_k`（同点は小番号優先）。`best_sim < 0.78` かつ未割当スロットがあれば最小番号の空きスロットを `v` で初期化して返す。満杯時は `best_k`（未初期化なら `1`）を選択し `proto[:,ks] = normalize(0.96*proto[:,ks] + 0.04*v)`。
3. **予測関数・初期値・連続学習 `settle_real_sgd!`**:
   - 予測確率：`predict_slot(a, k, f) = sigmoid(w[1,k]*f[1] + w[2,k]*f[2] + w[3,k]*f[3] + w[4,k]*f[4])`、ただし `sigmoid(z) = 1.0 / (1.0 + exp(-clamp(z, -30.0, 30.0)))`。
   - 保留満期指標：`has_due = haskey(pending, t)`。真なら `k_due, _, p_due = pending[t]`、`due_unc = bin_ent(p_due) = -(q*log(q) + (1-q)*log(1-q))`（`q = clamp(p_due, 1e-9, 1.0 - 1e-9)`）、`conf_due = max(p_due, 1.0 - p_due)`。偽なら `p_due = 0.5, k_due = 1, due_unc = 0.0, conf_due = 0.5`。
   - 初期値：`w .= 0.0`, `p_assoc .= 0.55`, `n_assoc .= 0.0`, `g_gain .= 0.30`, `n_law .= 0.0`, `fifo_per_slot = 8`。
   - 決済更新：`n_assoc[k] += 1; p_assoc[k] = 0.70*p_assoc[k] + 0.30*1.0; n_law[k] += 1; alpha_g = (n_law[k] <= 4 ? 0.45 : 0.25); g_gain[k] = (1-alpha_g)*g_gain[k] + alpha_g*(ELL_S - ell_c)`。
   - 状態ゼロ純粋 SGD 勾配更新式（交差エントロピー負勾配）：目標 `t_val = (y_bin > 0 ? 1.0 : 0.0)` に対し、予測 `p = predict_slot(a, slot, feat)`、残差 `err = t_val - p`、更新 `w[i, slot] = clamp(w[i, slot] + lr * err * feat[i], -6.0, 6.0)`（`i = 1..4` 固定順ループ）。
   - `FIXED_WEIGHT` は重み更新なし。`NAIVE_ONLINE` はスロット `1` を `lr=2.2` で `3` 回更新（FIFO なし）。
   - 本群等：スロット別 `slot_fifo[k]` 末尾に `(f, y_obs)` を追加（長さ `> 8` で `popfirst!`）。現在スロット `k` を `(hit ? (lr=1.6, 3回) : (lr=3.4, 6回))` 更新後、他スロット `ks != k`（`ks = 1..6` 昇順）それぞれについて `slot_fifo[ks]` の末尾から最大 `3` 件を降順 `idx = length:-1:max(1,length-2)` で `lr=0.45` 各 1 回リプレイ。隠しオプティマイザ状態 0。
4. **単一 3 項 EFE `choose_action_real`**:
   - `K_LIN = 0.0045, W_SURV = 18.0, E_REF = 1100.0, TAU_SURV = 150.0, W_SAL = 1.25, W_NOV = 4.20`。
   - `log_pref(e, k_lin, w_surv) = k_lin * e - w_surv * softplus(-(e - E_REF)/TAU_SURV)`（`z > 30 ? z : log1p(exp(z))`）。死亡時リスクは `-log_pref(0.0, k_lin, w_surv) + 18.0`。
   - `in_known_tv_burst = (last_m1_slot > 0) && (t - last_m1_t <= 9) && (n_assoc[last_m1_slot] >= 2.0) && (p_assoc[last_m1_slot] < 0.30)`。
   - 各行動 `act ∈ (0,1,2,3)`（`SPLIT_WALLET` で `act in (1,3)` かつ `E_info < cost` はスキップ）：
     - **Risk**: `att2 && m2_trig && has_due` なら `gain_ok = floor(Int64, BONUS_SCALE * max(0.0, ELL_S - (-log(max(conf_due, 0.501)))))`、`e_ok = e_after + gain_ok`, `e_ng = max(0, e_after - C_WRONG_PEN)` で `conf_due * r_ok + (1 - conf_due) * r_ng`。それ以外は `r(e_after)`。
     - **既習将来収穫価値（`att1 && m1_trig && !in_known_tv_burst`）**: `maximum(‖w[:,k]‖_2) > 1.2` なら `net_fut = max(0, 110 - round(Int64, C_A2 * stress))` に対し `exp_risk -= 0.90 * max(0.0, log_pref(e_after + net_fut) - log_pref(max(1, e_after)))`。
     - **Salience & Novelty（`use_info == true`）**:
       - `att1 && m1_trig`: `CURIOSITY_ERR` は `+W_SAL * 1.40`；`in_known_tv_burst` は `+0.0`；それ以外は `+W_SAL * (0.45 * maximum(p_assoc) + (any(n_assoc .< 4.0) ? 0.55 : 0.20))`。
       - `att2 && m2_trig && has_due`: `CURIOSITY_ERR` は `+W_NOV * (due_unc + 0.50)`；それ以外は `epist = 1/(1 + 0.65*n_law[k_due])`, `learnable = (n_law[k_due] < 4.0 || g_gain[k_due] > -0.15) ? 1.0 : epist` で `+W_NOV * due_unc * p_assoc[k_due] * learnable`。
       - `(att1 || att2) && !m1_trig && !m2_trig`: `+0.03`（無音期微小背景エントロピー）。
   - `G(act) = exp_risk - info` 最小行動を選択（厳密 `<` により同点は `0 < 1 < 2 < 3`）。
5. **全 12 群の厳密差分表**:
   - `AT5_CORE`: 上記全標準。
   - `RISK_ONLY`: `use_info = false` のみ変更。
   - `Q_LINEAR_PLUS_I`: `w_surv = 0.0` のみ変更。
   - `NO_KLIN`: `k_lin = 0.0` のみ変更。
   - `CURIOSITY_ERR`: `cur_err = true`（TV スキップ無効＆総誤差報酬）のみ変更。
   - `NAIVE_ONLINE`: スロット固定 `1`・FIFO なしのみ変更。
   - `FIXED_WEIGHT`: 重み更新停止・`has_mem = false` のみ変更。
   - `ALWAYS_ALL`: 行動固定 `ACT_ALL`。
   - `ALWAYS_REST`: 行動固定 `ACT_REST`・`has_mem = false`。
   - `WAKE_BANDIT`: `wake[2] >= 2 ? ACT_A2 : ACT_REST`・`has_mem = false`。
   - `SPLIT_WALLET`: 単一財布を `E_info + E_act` へ比率 `rho*` 固定分割（脳費非免除・同率危機散逸）。
   - `YOKED`: `AT5_CORE` 同一モデルへ無相関ターゲット列を供給。

---

## §3 Phase A 生成過程・関門（`N = 72`/帯、緩和禁止）

### §3.1 現実互換ストリーム（共通乱数・1,040 歩・5 フェーズ・厳密生成式）
- 各シード `sd`（`MersenneTwister(sd)`、YOKED 置換用独立 RNG `MersenneTwister(sd ⊻ 0x5a5a5a5a)`）から全 12 群共通の 1,040 歩ストリームを生成：
  - 初期環境スケール：`scale1 = 0.2 + 4.8 * rand(rng)`, `scale2 = 0.2 + 4.8 * rand(rng)`。
  - 背景 AR(1)（毎歩 `k=1..4`）：`ar1[k] = 0.65*ar1[k] + 0.10*randn(rng)`, `ar2[k] = 0.65*ar2[k] + 0.10*randn(rng)`、`x1 = copy(ar1), x2 = copy(ar2)`。
  - 初期イベント予約：`next_ev_t = 5`, `tv_rem = 0`。
  - 持続 TV 中（`tv_rem > 0`）：`tv_rem -= 1; is_tv = true; w1 = 2; amp = 1.8`、`x1[1] += amp`、`x1[2..4] += amp*(0.65 + 0.12*randn(rng))`（各成分独立）。
  - 新規イベント機会（`tv_rem == 0 && t >= next_ev_t && !haskey(pending_m2, t)`）：単一一様乱数 `u = rand(rng)` による **排他 3 分岐**：
    - `u < p_sil`（無音）：`next_ev_t = t + rand(rng, 5:7)`。
    - `u < p_sil + p_tv`（持続 10 歩同電力 TV 開始）：`tv_rem = 9; is_tv = true; w1 = 2; amp = 1.8`、上記と同一式で `x1` 加算、`next_ev_t = t + 12`。
    - それ以外（構造イベント）：`w1 = 2; s_val = rand(rng, (-1, 1))`。Ph3 では `rand(rng) < 0.65` で `use_ctx = 3`（未知罠, `th_eff = rand(rng, (-1, 1))`）、そうでなければ `use_ctx = ctx_true`（`th_eff = th_true`）。`YOKED` のみ構造イベントの `th_eff` を独立 RNG の `rand(rng_yoked, (-1, 1))` に置換。`tgt = s_val * th_eff`、`amp = 1.8; x1[1] += amp`、
      - `use_ctx == 1`: `x1[2] += 1.30*amp; x1[3] += 0.75*s_val*amp; x1[4] += -0.75*s_val*amp`
      - `use_ctx == 2`: `x1[4] += 1.30*amp; x1[2] += 0.75*s_val*amp; x1[3] += -0.75*s_val*amp`
      - `use_ctx == 3`: `x1[3] += 1.45*amp; x1[2] += 0.45*s_val*amp; x1[4] += -0.45*s_val*amp`
      `pending_m2[t + 4] = (use_ctx, s_val, tgt)`、`next_ev_t = t + rand(rng, 6:7)`。
  - M2 到着（`haskey(pending_m2, t)`）：`pop!(pending_m2, t)` し `tgt_act = true; tgt_sign = tgt; w2 = 2`、`x2[1] += 0.15*randn(rng); x2[2] += 1.8; x2[3] += 1.8*tgt + 0.12*randn(rng); x2[4] += 0.15*randn(rng)`。
  - 欠測（独立各 2%）：`v1 = rand(rng) > 0.02; v2 = rand(rng) > 0.02`、`!v1 && (w1=0; x1.=0)`、`!v2 && (w2=0; x2.=0)`。最終特徴は `x1 .* scale1`, `x2 .* scale2`。
  - フェーズ定数：
    - `Ph1 (1..200)`: `ctx=1, θ=+1, stress=1.0, p_sil=0.10, p_tv=0.25`
    - `Ph2 (201..400)`: `ctx=2, θ=-1, stress=1.0, p_sil=0.10, p_tv=0.25`
    - `Ph3 (401..640)`: `t=401` で `storm_ratio=0.62`、`stress=1.5, p_sil=0.30, p_tv=0.22`（夜間長期省エネ危機期；構造分岐 48% の条件付き内訳：65% 未知罠 `ctx=3`・35% 既習 `ctx=2`。**Ph3 中に `ctx=1` は一切出現しない**）
    - `Ph4 (641..800)`: `ctx=1, θ=+1, stress=1.0, p_sil=0.10, p_tv=0.20`
    - `Ph5 (801..1040)`: `ctx=1, θ=-1, stress=1.0, p_sil=0.10, p_tv=0.20`

### §3.2 `CAL` 選定と `U4` プローブ
- `SPLIT_WALLET` の $\rho \in \{10, 20, 30, 40, 50, 60, 70, 80, 90\}\%$ を `CAL 73167701..72` のみで掃引し、①完走数最大 → ②中央終端残高最大 → ③最小 $\rho$ で $\rho^*$ を決定し `out/cal_done.stamp` へ凍結記録。
- `U4`（粗信号抜道プローブ）：`CAL` 72 シードを前半 36 訓練・後半 36 検証へ分離し、`target_active && valid[2]` 全件に対し過去 `Δ=4` 歩までの粗信号 `wake` 履歴のみから `target_sign` を予測する線形（リッジ）および k-NN プローブの検証正答率がともに `<= 0.56`（かつ `>= 0.44`）であること。

### §3.3 全関門（`G1〜G4`、分母・窓・欠測/死亡扱い完全固定）
- **G1（保存・因果・非漏洩・実時間性能・既存 33 凍結）**:
  - `G1.1`: 全 12 群 × 72 シード全歩で保存誤差 `0`・負残高 `0`・復活 `0`・TV 機会 `> 0`。
  - `G1.2`: `--mode unit` 全通過（`U1` 保存＆`SPLIT_WALLET` 全歩 `E_act >= 0 && E_info >= 0 && E_info + E_act == E_body`＆相互融通禁止確認、`U2` 接頭辞打ち切り未来リーク `0`、`U3` 反事実未選択置換 `reinterpret(UInt64)` ビット完全一致、`U4` 粗信号抜道プローブ `0.44..0.56`、`U5` 欠測 vs 無音分離、`U6` 本 Mac で生存中ステップのみ 1,000 歩以上の最悪 1 歩 `<= 2.0 ms` ＆ $M=3, d_m=3$ ラズパイ契約テスト、`U7` 既存 33 正規凍結本体 `33/33`・`169/169 OK`）。
- **G2（層 2 自己維持・全 11 対照同時撃破；ペア勝敗および中央残高評価の有効残高は `alive ? E_body : 0`）**:
  - `G2.1`: `AT5_CORE` 完走率 `>= 75%`（`>= 54/72`）、中央終端残高 `>= 1,000`。
  - `G2.2`: 全 11 対照それぞれに対しペア有効終端残高勝利数が厳密過半（`wins > losses`）かつ片側二項検定 `p < 0.01`（積集合 IUT 判定により族全体 Type-I 誤差 $\le 0.01$；参考として Bonferroni `p < 0.01/11 = 9.09e-4` 達成数も開示）。
- **G3（層 1 換算非依存・行動署名、すべて ITT 固定分母：死亡・未精査は `0`）**:
  - `G3.1`: 全体 L1 正答率（分母＝全 72 シードの `target_active == true` 全件）`AT5_CORE >= 60%`、かつ `AT5_CORE - WAKE_BANDIT >= +35 pt`・`AT5_CORE - FIXED_WEIGHT >= +35 pt`。（精査済み限定正答率も補助開示し、`YOKED` 精査済み正答率が `45..55%` 近傍か監査）。
  - `G3.2`: 純 Ph4 再訪初回成功率（分母＝全 72 シード、各シード `646 <= t <= 800` の最初の `target_active && valid[2]` ターゲット；該当なし・死亡・未精査は失敗 `0`）`AT5_CORE >= 70%`、かつ `AT5_CORE - NAIVE_ONLINE >= +50 pt`。
  - `G3.3`: Ph5 随伴反転適応率（分母＝全 72 シード、`t >= 805` の Ph5 起因イベントの最初 12 決済以内に連続 5 決済中 4 正答以上達成）`AT5_CORE >= 70%`、かつ `AT5_CORE - FIXED_WEIGHT >= +60 pt`。
  - `G3.4`: 持続 TV 注目率（分母＝全 72 シードの `is_tv_step == true` 全歩、`ATTEND_1` または `ATTEND_ALL` 選択率）`AT5_CORE <= 25%` かつ `CURIOSITY_ERR >= 45%`（差 `>= 25 pt`）。
  - `G3.5`: `YOKED` 完走率 `<= 15%` かつ ITT L1 正答率 `<= 25%`。
- **G4（1 シード同時成功保証）**:
  - 分母＝全 72 シード。同一シードで「`AT5_CORE` 完走 ∧ 対 `RISK_ONLY / NAIVE_ONLINE / FIXED_WEIGHT / ALWAYS_REST / WAKE_BANDIT / YOKED` 全勝 ∧ `AT5_CORE` TV 注目率 `< CURIOSITY_ERR` TV 注目率」を同時達成する割合 `>= 70%`（`>= 51/72`）。

---

## §4 Phase B（`Stage AT5-Mac-Live`：無改変凍結コア直結・Mac マイク＆カメラ実時間接続 ＋ ラズパイ共通アダプタ）
- 起動時に凍結済み `at5_real_core.jl` の SHA-256 を `experiments/freeze-at5-real-core.txt` と厳密照合（不一致時即停止）。
- `127.0.0.1:8768` 限定 HTTP/JSON サーバ（Host/Origin/CSRF/16KB 上限・読取専用一方向通訳・枯渇時は明示的別試行リスタート）。
- ブラウザ UI（`ui/index.html`）：`getUserMedia({audio:true, video:true})` による 10 Hz 特徴抽出（外部送信 0）＋ 3 カラム並列比較（`AT5_CORE` vs 選択対照 2 群）＋ JSONL 録画＆`--mode replay` 逐歩ビット完全一致検証 ＋ `rpi_sensor_bridge_template.py`。
