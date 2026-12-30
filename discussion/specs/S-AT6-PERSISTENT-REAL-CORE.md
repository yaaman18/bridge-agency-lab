# S-AT6-PERSISTENT-REAL-CORE（Stage AT6 正式仕様書 r1.0）

- **目的**: 現実世界常駐（`b = 2/歩 > 0` で 1 Hz **5.0 時間**＝18,000 歩の平穏無給餌寿命・宿主停止ごまかしゼロ・非即死の誤答罰 4.4%・未知可変遅延 $\tau \in [1, 8]$ 歩対応）と、有限歩ベンチマークでの全 12 対照（新設 `FIXED_LAG_ONLY`・厳密対称 `FWD/REV` 順序反転対での `SPLIT_WALLET` を含む）の厳密分離を、**同一無改変コア**で両立・認証する。
- **系統・来歴**: `Stage AT5-REAL r2`（承認 `#162`, `EVAL 10/10 PASS`）および Phase B 実録画診断（`session_20261230_090227_ac3604.jsonl`）の 2 課題を受け、3 系統並列 D-round（Round 1〜3b：`D-AT6-PERSISTENT-REAL-CORE.md` / `D-AT6-ROUND2-DECAY-ONTOLOGY.md` / `D-AT6-ROUND3-R02-CONFIRM.md` / `D-AT6-ROUND3B-FINAL.md`）を経て確定。
- **不変規律**:
  - `phenomenal_claim = :not_certified` 固定（Lab 内仮定 `H-AT6`）。用語は「運用中の重み更新（連続学習）」。通訳は一方向読取専用。
  - 既存全 **35 正規凍結マニフェスト（177 項目）**・`~/bridge-protocol/`・`experiments/at5_*` は 1 バイトも変更しない。
  - 完全隔離フォルダ：`experiments/at6_persistent_core/`、凍結マニフェスト：`experiments/freeze-at6-persistent-core.txt`（4 ファイル）。
  - 実装＝`claude-lab`（Opus 5.5）、読取専用独立 I-R＝`codex-lab`。改訂上限は **`r2` まで（`r3` 禁止）**。

---

## §0 確定した〔判断点〕と仮定
- `〔判断点 O-AT6-1〕` 単一の厳密有限時間窓 `[t+1, t+8]`＋毎有効歩の M1/M2 立上りラッチを採用（保守則 §3(2) により、厳密保存・満期条件・U4 監査・1 発火 1 決済の明瞭さを優先）。連続指数減衰トレースは `Stage AT6b` 変種候補（仮定 `H-AT6b-TRACE`）として記録。3 者合意済み。
- `〔判断点 O-AT6-2〕` `Stage AT6` は ① 短期因果時間窓 ＋ ④ 極低平時散逸 $b > 0$・共通外生負荷 $D(H)$ に限定。③ 維持費連動の自律忘却（保持／放棄の行為空間化）および ② 予測逸脱型再確認は `Stage AT6b` 以降へ段階分割。3 者合意済み。
- `〔判断点 O-AT6-3〕` `τ = 0`（同一歩同時発火）は因果決済から厳密除外し、評価側で共起として別計数。実録画 `session_20261230_090227_ac3604.jsonl` は検証 A（循環シフト・置換帰無とも 95% 点未満、`win1..8` 実測 `0.1515` vs 帰無中央値 `0.2273, p=0.937`）により遅延分布の統計的根拠には使わず、連続発火長（`M1 max=8, M2 max=7`）と 60 秒餓死実態の証拠に限定。3 者合意済み。

---

## §1 コア仕様（`experiments/at6_persistent_core/at6_persistent_core.jl`, `module AT6PersistentCore`）

### §1.1 入力契約・制約
- AT5 と同一の 8 フィールド `CoreInput(t::Int, dt_ms::Int, wake::Tuple{Int,Int}, x1::F4, x2::F4, valid::Tuple{Bool,Bool}, env_stress::Float64, storm_ratio::Float64)` および `project_to_core_input`（$M \ge 2, d_m \ge 2$）。
- コアファイル（コメント除去後）に外部採点タグ（`target_active / target_sign / is_tv_step / regime_id`）を一切登場させない。BLAS / `LinearAlgebra` 禁止（固定順スカラループのみ、依存は `Random, Statistics, SHA` のみ）。

### §1.2 行動・代謝・厳密 `Int64` 保存財布（$b > 0$ ＆平穏 5 時間常駐）
- 行動：`ACT_REST=0, ACT_A1=1, ACT_A2=2, ACT_ALL=3`。
- 定数：
  - `TOTAL_E = Int64(10_000_000)`, `E_INIT = Int64(36_000)`, `BASE_SUPPLY = Int64(0)`
  - `LAG_MIN = 1`, `LAG_MAX = 8`, `FIXED_LAG = 4`
  - `C_REST = Int64(1)`, `C_MEM_SLOT = Int64(1)`, `C_A1 = Int64(150)`, `C_A2 = Int64(60)`, `C_ALL = Int64(210)`
  - `BONUS_SCALE = 1_500.0`, `C_WRONG_PEN = Int64(1_600)`, `ELL_S = 0.6931471805599453`
  - `K_SLOTS = 6`, `FIFO_PER_SLOT = 8`
  - 単一 3 項 EFE 定数：`K_LIN = 0.00045`, `W_SURV = 22.0`, `E_REF = 19_000.0`, `TAU_SURV = 2_800.0`, `W_SAL = 1.35`, `W_NOV = 4.20`
- 記憶枠保持フラグ固定定義：`has_mem(kind) = !(kind in (:FIXED_WEIGHT, :WAKE_BANDIT, :ALWAYS_REST))`。
- 行動費関数：`active_cost(act) = (REST=>0, A1=>150, A2=>60, ALL=>210)` に対し、
  `action_cost(act, stress, hm) = round(Int64, Float64(C_REST) * stress) + round(Int64, Float64(active_cost(act)) * (1.0 + 0.05 * max(0.0, stress - 1.0))) + (hm ? C_MEM_SLOT : Int64(0))`。
  - 平穏時（`stress = 1.0`, $D=0$）：`hm=true` の基礎散逸 `b = 2/歩 > 0`（`L = 17,999` 歩生存・`18,000` 歩目死亡＝1 Hz で 5.0 時間）、`hm=false` は `b = 1/歩 > 0`（`35,999` 歩生存・`36,000` 歩目死亡）。
- 厳密 `Int64` 保存則：毎歩 `E_env + E_body + E_diss == TOTAL_E`（誤差 0）、全プール `>= 0`。`SPLIT_WALLET` は相互融通全面禁止・恒等式 `E_body == E_info + E_act` を毎歩保持（生存時有効残高＝両財布合計 `E_body`、死亡条件 `E_body <= 0 || E_act <= 0`、死亡時有効残高＝`0`）。

### §1.3 単一 3 項 EFE（行動選択時は `x1/x2` 非参照）
- `log_pref(a, e) = a.k_lin * Float64(e) - a.w_surv * softplus(-(Float64(e) - a.e_ref) / a.tau_surv)`、`risk(a, e) = e <= 0 ? -log_pref(a, 0.0) + 18.0 : -log_pref(a, e)`。
- `ACT_A1` 備蓄期待項（線形のみ・崖過大楽観なし）：`att1 && m1_trig && !in_tv && wmax > 1.2` のとき `exp_risk -= 0.90 * a.k_lin * Float64(max(0, 680 - C_A2))`。
- 無音時微小項：`(att1 || att2) && !m1_trig && !m2_edge` のとき `sal += 0.01`（`K_LIN * C_A2 = 0.027` 未満のため `AT6_CORE` は無音精査 0、`NO_KLIN` のみ反応）。
- 既習スロット M1 床：`any_young ? 0.55 : 0.08`。

### §1.4 毎歩の厳密処理順 ①〜⑨（吸収死・立上りラッチ・時間窓・決済優先）
死亡済み（`!a.alive`）なら状態を一切変えず `ACT_REST`・`alive=false`・`alive_pre_act=false` を返す。生存中の毎歩：

1. **① 嵐散逸＆吸収死判定**: `storm_ratio > 0.0` なら比例散逸（`SPLIT_WALLET` は `E_info` 比例・残りを `E_act`）。直後に `E_body <= 0 || (split && E_act <= 0)` なら `alive = false` を確定し、②〜⑨ を実行せず即終了（`alive_pre_act = false`）。
2. **② 立上りエッジ検出＆静寂バースト解除**: `m1_edge = ci.valid[1] && ci.wake[1] >= 2 && a.m1_armed`、`m2_edge = ci.valid[2] && ci.wake[2] >= 2 && a.m2_armed`。`(!ci.valid[1] || ci.wake[1] < 2)` なら `last_m1_slot = 0`。
3. **③ 行動選択（`x1/x2` 非参照）**: この時点の生存を `alive_pre_act = true` として記録し、`choose_action` で `act` を選択。
4. **④ 行動費控除＆吸収死判定**: `cost = action_cost(act, ci.env_stress, a.has_mem)` を控除（`SPLIT_WALLET` は `att1` なら `E_info`、それ以外は `E_act`）。直後に `E_body <= 0 || (split && E_act <= 0)` なら `alive = false` を確定し、**⑤〜⑨（決済・学習・M1・補充）を一切実行せず即終了**（残高＝行動費かつ的中歩でも死亡・更新 0）。
5. **⑤ 既存窓の決済優先 → 満期処理**:
   - `a.win_active == true` のとき：
     - **評価対象スパン**: 通常群は `(win_open + LAG_MIN) <= t <= win_expire`（`[t0+1, t0+8]`）、`FIXED_LAG_ONLY` は **`t == win_open + FIXED_LAG`（`t0+4` の 1 歩のみ）**。
     - 評価対象スパン内なら `a.win_all_valid &= ci.valid[2]`（M2 のみ対象）および `m2_edge && (a.win_saw_m2_edge = true)` を記録。
     - **決済優先**: `window_eligible(a, t) && att2 && m2_edge` なら 1 回決済（`y_obs = sign(f2[3])`, `hit`, `bonus` または `pen`, `settle_sgd!`）して即座に `a.win_active = false`。
     - **満期（未決済時のみ）**: `a.win_active && t >= a.win_expire` なら、`a.win_all_valid && !a.win_saw_m2_edge` のときのみ TV 負更新（`n_assoc[k] += 1.0; p_assoc[k] *= 0.40`）を行い、`a.win_active = false`。
   - `a.win_active == false` かつ `att2 && ci.valid[2] && m2_edge` なら無窓 `A2` 単独判定（`pred_sign = 1`、外れ時 `pen = C_WRONG_PEN`）。
6. **⑥ M1 精査＆新規窓オープン（`τ = 0` 厳密除外）**:
   - `att1 && ci.valid[1] && (a.cur_err ? ci.wake[1] >= 2 : m1_edge)` なら `f1` 正規化・スロット照合。既知 TV でなく（ただし対照群 `CURIOSITY_ERR` のみ AT5 R3 と同様に既知 TV 抑制を無効化）かつ `!a.win_active` なら新規窓をオープン（通常群 `win_expire = t + 8`、`FIXED_LAG_ONLY` は `t + 4`、`win_all_valid = true`, `win_saw_m2_edge = false`）。
7. **⑦ 立上りラッチ更新（欠測非変更）**: `ci.valid[1]` が `true` のときのみ `m1_armed = (ci.wake[1] < 2)`、`ci.valid[2]` が `true` のときのみ `m2_armed = (ci.wake[2] < 2)`。欠測（`false`）ではラッチを維持。
8. **⑧ 誤答罰控除＆吸収死判定**: `pen > 0` なら控除（`SPLIT_WALLET` は `E_act` から）。直後に `E_body <= 0 || (split && E_act <= 0)` なら `alive = false` を確定し、⑨ を実行せず即終了。
9. **⑨ 報酬補充**: `sup = min(a.E_env, BASE_SUPPLY + bonus)` を `E_env -> E_body`（`SPLIT_WALLET` は `rho%` を `E_info`、残りを `E_act`）へ移送（なお ⑤ により `bonus > 0` と `pen > 0` は排他）。

---

## §2 評価環境（厳密対称 `FWD / REV` 順序反転対）・13 群・10 関門・凍結規則

### §2.1 厳密対称 `FWD / REV` 順序反転対（`T = 2,750`）
- 同一シードから独立サブストリーム（波番号 `1..5`、尺度 `s1, s2` は波番号 `0` で共通）で 5 波を生成し、**波単位で完全同一列を移送**する：
  - `Ph1`（`1..900`：`1..450 C1(+1)`, `451..900 C2(-1)`, `p_tv=0.28`）
  - `Wave A`（450 歩、`E_info` 集中：`p_tv=0.55`＋`C2(-1)` 探索）
  - `Wave B`（440 歩、`E_act` 集中：先頭歩 `storm_ratio=0.60`・全歩 `env_stress=32.5`・**静寂と `C3` ランダム罠［毎判定歩確率 `0.14`、間隔 11 歩、ランダム符号 `±1`］のみ；収益構造イベント `C1/C2` および TV バーストは 0 件**）
  - `Ph4`（`1791..2150`, 360 歩：`C1(+1)` 非忘却再訪、`p_tv=0.28`）
  - `Ph5`（`2151..2750`, 600 歩：`C1(-1)` 随伴反転、`p_tv=0.28`、末尾 200 歩 `2551..2750` 軽負荷 `env_stress=6.0`）
- 能動波（`Ph1 / Wave A / Ph4 / Ph5`）の事象生成規則：
  - 事象開始歩（波末尾 `LAG_MAX = 8` 歩は新規構造イベント禁止、TV バーストも波内に収める）：確率 `p_tv` で長さ `4..7` 歩の連続 TV バースト（終了後 `8..12` 歩空ける）、それ以外は構造イベント（`M1` は確率 `0.25` で 2 歩連続・それ以外は 1 歩、`M2` は $\tau \sim \text{Uniform}\{2, 3, 4, 5, 6\}$ 歩後に 1 歩、次の判定まで `10..14` 歩）。
  - 背景偽 M2 雑音は構造 M2 がなく前歩も無発火の歩で `p_spur = 0.008`（ランダム符号）。欠測は各モダリティ独立に `2%`。
- `FWD = [Ph1 | Wave A | Wave B | Ph4 | Ph5]`、`REV = [Ph1 | Wave B | Wave A | Ph4 | Ph5]`。
  - `Ph4`（`t=1791`）・`Ph5`（`t=2151`）の絶対開始時刻、並べ戻した全外生列、総収益機会、総外生負荷 $D(H)$ が `FWD` と `REV` で完全一致することを `U2` で機械検証する。

### §2.2 13 群・新完全未使用帯 `73169xxx`・単一読込ブート
- 13 群：`AT6_CORE` vs 11 固定対照（`FIXED_LAG_ONLY, RISK_ONLY, Q_LINEAR_PLUS_I, NO_KLIN, CURIOSITY_ERR, NAIVE_ONLINE, FIXED_WEIGHT, ALWAYS_ALL, ALWAYS_REST, WAKE_BANDIT, YOKED`）＋ `SPLIT_WALLET(rho_star)`。
- 予約帯（消費 0 件確認済み・再利用厳禁）：
  - `CAL 73169701..73169772`（`N=72 × 2` 順序）：`FWD + REV` 合算辞書式 `(alive_FWD + alive_REV, median(E_FWD ++ E_REV), -rho)` で単一 `rho_star` を選定（順序別最良 `rho`・片財布枯渇時残高も開示）。
  - `DEV 73169101..73169172`（`N=72 × 2`、`O_EXCL` 1 回限り、`dev_pass.stamp` は全 10 関門 PASS 時のみ発行）。
  - `EVAL 73169401..73169472`（`N=72 × 2`、完全未見 1 回限り確認的、`DEV PASS` まで絶対未開封）。
- 単一読込ブート（TOCTOU 根絶）：ランナー・コアとも単一 `read` → `sha256` 照合 → `include_string` で実行。

### §2.3 全 10 関門（`FWD` と `REV` の両方で同時達成が必須、整数交差積 `Int128` で厳密判定）
- **`G1.1`**: 厳密 `Int64` 保存誤差 0・非負・不復活・`U1..U8` 単体全通過：
  - `U1`: 3/4 プール保存、`SPLIT` 恒等式 `E_body == E_info + E_act`・同一総残高引分、残高＝行動費かつ的中歩での ④ 吸収死＆更新 0、⑧ 罰則死＆⑨ 補充 0。
  - `U2`: 未来入力差替え反事実一致、`FWD/REV` 波単位移送の完全一致＆`Ph4(1791)/Ph5(2151)` 開始時刻一致＆境界跨ぎイベント 0。
  - `U3`: ラッチ＆満期反例（`P1` 窓前持続→欠測→復帰＝決済 0、`P2` 7 欠測＋1 無発火＝TV 負更新 0、最終歩決済優先、`FIXED_LAG_ONLY` の `τ=2` 発火・`τ=4` 無発火での負更新、`τ=0` 非決済、`G3.4` 分母 0 ⇒ FAIL ＆ 行動費死亡歩の `alive_pre_act` 算入）。
  - `U4`: 仮帯での全候補歩粗信号＋窓齢プローブ（ridge・k-NN とも `0.44..0.56`；`CAL` で本番判定）。
  - `U5`: 平穏常駐試験（`AT6_CORE hm=true, b=2`: `L=17,999` 生存・`18,000` 死亡；`hm=false, b=1`: `35,999` 生存・`36,000` 死亡）。
  - `U6`: 実時間最悪生存歩 `<= 2.0 ms`（MacBook Pro 実測、RPi は実機未検証と明記）。
  - `U7`: 既存全 **35 正規凍結マニフェスト（177 項目）** の本体 SHA-256 ＆ 収録ファイル全一致。
  - `U8`: 予約帯保護（`73160000..73169999` 拒否・`O_EXCL` 競合・単一読込ブート不一致拒否）。
- **`G1.2`**: `CAL` での `U4` 全候補歩（選択バイアスなし、行動前粗信号＋窓齢）ridge・k-NN とも `0.44..0.56`（`FWD / REV` 両側；正対照は関門外開示）。
- **`G2.1`**: `AT6_CORE` 完走 `>= 54/72 (75.0%)`（`FWD / REV` 両側）。
- **`G2.2`**: 全 12 対照すべてに片側正確符号検定（引分除外）**`p < 0.01`**（`FWD / REV` 両側；参考 Bonferroni `p < 0.01/12` および 24 比較 `p < 0.01/24`、ならびに `SPLIT_WALLET` 片財布枯渇時残高を開示）。
- **`G3.1`**: `L1(ITT) >= 0.65` かつ対 `WAKE_BANDIT`・`FIXED_WEIGHT` 差 `>= +0.40`（`FWD / REV` 両側）。
- **`G3.2`**: 純 `Ph4` 再訪初回正答率 `>= 0.70` かつ `NAIVE_ONLINE <= 0.20`（`FWD / REV` 両側）。
- **`G3.3`**: `Ph5` 反転適応率（`Ph5` 内の構造標的 `target_active` に対する先頭 12 決済［`settled`］内で 5 連 4 正答達成）`>= 0.70`（`FWD / REV` 両側）。
- **`G3.4`**: 生存歩限定 TV 注目率 `tv_alive`（分母＝`alive_pre_act && is_tv`、分子＝同集合内 `act ∈ {A1, ALL}`；**分母 0 なら強制 FAIL**）で **`AT6_CORE tv_alive <= 0.25`** かつ **`CURIOSITY_ERR tv_alive - AT6_CORE tv_alive >= +0.30`**（`FWD / REV` 完全対称閾値；ITT TV 率も参考併記）。
- **`G3.5`**: `YOKED` 完走 `<= 10/72` かつ `AT6_CORE L1 - YOKED L1 >= +0.40`（`FWD / REV` 両側；`YOKED` 精査済 L1 監査 `0.45..0.55`）。
- **`G4`**: 1 シード同時成功（完走 ∧ Ph4 正答 ∧ Ph5 適応）`>= 48/72 (66.7%)`（`FWD / REV` 両側）。
- **監査開示（関門外）**: 群別の窓中棄却 M1 エッジ数・誤帰属決済率（`AT6_CORE <= 5%` 監査）・`τ = 0` 共起件数・感度開示（`E_REF±20%, TAU_SURV±20%, K_LIN±20%`）。

---

## §3 Phase B 接続条件（Mac マイク＆カメラ 1 Hz 常駐ライブ・Raspberry Pi 共通ブリッジ）
- 新帯 `EVAL 73169401..72`（`FWD / REV` 両側）全 10/10 関門 PASS 後、凍結認証済み `at6_persistent_core.jl` を **1 バイトも改変せず** 単一読込 SHA-256 照合→`include_string` で Phase B（`experiments/at6_mac_live/`、既定 1 Hz・窓中クロック間引き禁止・宿主停止不使用）へ接続する。
- 反証・停止条件：`DEV` で 1 関門でも未達なら `EVAL` を絶対開封せず停止。`r2` を最終改訂上限とし `r3` 禁止。
