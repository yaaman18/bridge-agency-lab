# Stage AT6 Phase A（`experiments/at6_persistent_core/`）隔離実装依頼（`claude-lab` I 段・承認 `#163`）

## 0. 背景・範囲・厳守事項
- 確定仕様書：`discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md`（r1.0、3 系統全会一致 `APPROVE_TO_SPEC`、承認 `decisions-log.md #163`）。
- 構造の参考テンプレート：`experiments/at5_r2_real_core/at5_real_core.jl`・`experiments/at5_r2_real_core/run_at5_r2_real.jl`・`experiments/at5_r2_real_core/predictions.md`（読むだけ。**1 バイトも変更しないこと**）。
- **作成・編集してよいのは `experiments/at6_persistent_core/` 配下のみ**（以下の 3 ファイル）：
  1. `experiments/at6_persistent_core/at6_persistent_core.jl`
  2. `experiments/at6_persistent_core/run_at6.jl`
  3. `experiments/at6_persistent_core/predictions.md`
- **絶対禁止**:
  - 既存全 **35 正規凍結マニフェスト（177 項目）**・`experiments/at5_*`・`~/bridge-protocol/`・`core/`・`rust/`・`formal/` は 1 バイトも変更しない。
  - **凍結ファイル `experiments/freeze-at6-persistent-core.txt` はまだ作らない**（I-R `ACCEPT` 後に `neon-lab` が凍結する）。
  - **正規予約帯 `73169xxx`（`cal / dev / eval`）は絶対に実行しない**。今回走らせてよいのは `--mode unit`（仮帯 `701901..701908` / `708801..708872` のみ使用）まで。
  - `git commit / git push`・ファイル削除禁止。`phenomenal_claim = :not_certified` 固定、用語は「運用中の重み更新（連続学習）」。

---

## 1. `experiments/at6_persistent_core/at6_persistent_core.jl`（`module AT6PersistentCore`）
仕様書 `S-AT6-PERSISTENT-REAL-CORE.md` §1 を 1 項目も漏らさず実装する。
- 依存は標準ライブラリ `Random, Statistics, SHA` のみ（BLAS / `LinearAlgebra` 禁止、固定順スカラループのみ）。
- コメント除去後のソースに外部採点タグ（`target_active / target_sign / is_tv_step / regime_id`）を一切書かない。
- `CoreInput`（8 フィールド）・`project_to_core_input`（$M \ge 2, d_m \ge 2$）・`Params` / `BASE_P`・`make_agent`・`step_agent!`・`state_hash`（全状態・ラッチ・窓・重み `reinterpret(UInt64)` をハッシュ化）を export。
- 定数・式（§1.2 / §1.3）：
  - `TOTAL_E = Int64(10_000_000)`, `E_INIT = Int64(36_000)`, `BASE_SUPPLY = Int64(0)`, `LAG_MIN = 1`, `LAG_MAX = 8`, `FIXED_LAG = 4`
  - `C_REST = Int64(1)`, `C_MEM_SLOT = Int64(1)`, `C_A1 = Int64(150)`, `C_A2 = Int64(60)`, `C_ALL = Int64(210)`
  - `BONUS_SCALE = 1_500.0`, `C_WRONG_PEN = Int64(1_600)`, `ELL_S = 0.6931471805599453`, `K_SLOTS = 6`, `FIFO_PER_SLOT = 8`
  - `K_LIN = 0.00045`, `W_SURV = 22.0`, `E_REF = 19_000.0`, `TAU_SURV = 2_800.0`, `W_SAL = 1.35`, `W_NOV = 4.20`
  - `ALL_GROUPS = (:AT6_CORE, :FIXED_LAG_ONLY, :RISK_ONLY, :Q_LINEAR_PLUS_I, :NO_KLIN, :CURIOSITY_ERR, :NAIVE_ONLINE, :FIXED_WEIGHT, :ALWAYS_ALL, :ALWAYS_REST, :WAKE_BANDIT, :SPLIT_WALLET, :YOKED)`（13 群）
  - `has_mem(kind) = !(kind in (:FIXED_WEIGHT, :WAKE_BANDIT, :ALWAYS_REST))`
  - `action_cost(act, stress, hm) = round(Int64, Float64(C_REST) * stress) + round(Int64, Float64(active_cost(act)) * (1.0 + 0.05 * max(0.0, stress - 1.0))) + (hm ? C_MEM_SLOT : Int64(0))`
  - `ACT_A1` 備蓄期待項（線形のみ）：`exp_risk -= 0.90 * a.k_lin * Float64(max(Int64(0), Int64(680) - C_A2))`
  - 無音時微小項：`(att1 || att2) && !m1_trig && !m2_edge` で `sal += 0.01`。既習スロット M1 床：`any_young ? 0.55 : 0.08`。
- 毎歩の処理順 **①〜⑨（§1.4 厳守）**：
  - 死亡済みなら状態不変・`ACT_REST`・`alive=false`・`alive_pre_act=false` を返す。
  - ① 嵐散逸 → 吸収死判定（`E_body <= 0 || (split && E_act <= 0)` なら `alive=false`、`alive_pre_act=false` で即終了）。
  - ② 立上りエッジ検出（`m1_edge`, `m2_edge`）＆静寂バースト解除（`!valid[1] || wake[1] < 2` で `last_m1_slot = 0`）。
  - ③ 行動選択（`x1/x2` 非参照、`alive_pre_act = true` を確定）。`choose_action` で `CURIOSITY_ERR` は `m1_trig = valid[1] && wake[1] >= 2`、他群は `m1_trig = m1_edge && !win_active`。`WAKE_BANDIT` は `m2_edge ? ACT_A2 : ACT_REST`。
  - ④ 行動費控除 → 吸収死判定（死亡なら ⑤〜⑨ を一切実行せず、`alive_pre_act=true, alive=false` のテレメトリで即終了）。
  - ⑤ 既存窓の決済優先 → 満期処理：
    - 評価対象スパン：通常群は `(win_open + LAG_MIN) <= t <= win_expire`、`FIXED_LAG_ONLY` は `t == win_open + FIXED_LAG` の 1 歩のみ。
    - 評価対象スパン内なら `win_all_valid &= ci.valid[2]` と `m2_edge && (win_saw_m2_edge = true)` を記録。
    - `window_eligible && att2 && m2_edge` なら 1 回決済（`y_obs = f2[3] >= 0 ? 1 : -1`, `bonus` または `pen`, `settle_sgd!`）し `win_active = false`。
    - 未決済のまま `t >= win_expire` なら `win_all_valid && !win_saw_m2_edge` のときのみ `n_assoc[k] += 1; p_assoc[k] *= 0.40`、そして `win_active = false`。
    - 無窓で `att2 && valid[2] && m2_edge` なら単独 A2 判定（`pred_sign = 1`, 外れ時 `pen = C_WRONG_PEN`）。
  - ⑥ M1 精査＆新規窓オープン（`!win_active` のみ、`τ=0` 除外）。
  - ⑦ ラッチ更新（`ci.valid[1]` が `true` のときのみ `m1_armed = (ci.wake[1] < 2)`、`ci.valid[2]` が `true` のときのみ `m2_armed = (ci.wake[2] < 2)`；欠測では非変更）。
  - ⑧ 誤答罰控除（`pen > 0`）→ 吸収死判定（死亡なら ⑨ を実行せず即終了）。
  - ⑨ 報酬補充（`bonus > 0`、`E_env -> E_body`、`SPLIT_WALLET` は `rho%` を `E_info`・残りを `E_act`）。
- テレメトリには `act, pred_sign, settled, hit_obs, bonus, pen, risk_val, sal_val, nov_val, slot_used, e_body, alive_pre_act, alive, m1_edge, m2_edge, dropped_m1_edge, win_open_at_settle` 等を含め、評価側の `tv_alive`・棄却 M1 数・誤帰属率集計を支えること（外部採点タグは一切含めない）。

---

## 2. `experiments/at6_persistent_core/run_at6.jl`
仕様書 §2 を完全実装し、`experiments/at5_r2_real_core/run_at5_r2_real.jl` と同等の堅牢性を持たせる：
- **単一読込ブート（TOCTOU 根絶）**:
  - 外部ブート定数 `AT6_BOOT_RUNNER_SHA`（未定義時は警告なしで `--mode unit` のみ自己読込可、`cal/dev/eval` は外部単一読込ブート必須）と、`CORE_BOOT_BYTES = read(CORE_PATH)` → `CORE_BOOT_SHA = bytes2hex(sha256(CORE_BOOT_BYTES))` → `include_string(Main, String(copy(CORE_BOOT_BYTES)), abspath(CORE_PATH))`。
  - `verify_freeze` は `experiments/freeze-at6-persistent-core.txt` を単一 `read` し、4 項目すべてのディスク照合＋`CORE_BOOT_SHA`・`RUNNER_BOOT_SHA` 照合を Julia `SHA.sha256` で直接行う。
- **厳密対称 `FWD / REV` 波単位移送生成器（`T = 2,750`）**:
  - 同一シード `seed` から 5 つの独立サブストリーム（`Ph1: 900歩`, `Wave A: 450歩`, `Wave B: 440歩`, `Ph4: 360歩`, `Ph5: 600歩`）を独立生成し、`FWD = [Ph1, A, B, Ph4, Ph5]`・`REV = [Ph1, B, A, Ph4, Ph5]` として組み立てる（各波末尾 `LAG_MAX = 8` 歩は新規構造イベントを開始しないため境界跨ぎイベント 0；`Ph4` は常に `1791..2150`、`Ph5` は常に `2151..2750`）。
  - `EvalFrame` に `event_id`（構造イベント固有 ID、M1 発生時と対応 M2 発生時で一致、偽 M2 や TV は `0`）を持たせ、評価側で `AT6_CORE` 等の誤帰属決済率（開窓時 `event_id` と決済時 `event_id` の不一致率）と `τ = 0` 共起件数を独立集計・開示する（コアへは `CoreInput` しか渡さない）。
  - `YOKED` は M2 列を 37 歩循環シフトして随伴を断つ。
- **予約帯保護＆`O_EXCL` スタンプ**:
  - `73160000..73169999` は通常モードで拒否（`CAL 73169701..72 / DEV 73169101..72 / EVAL 73169401..72` のみ認可モード＋凍結照合＋`O_EXCL` スタンプ通過後に開錠）。
- **全 10 関門（`Int128` 交差積・`FWD` と `REV` 両側同時達成）**:
  - `G1.1`, `G1.2` (`CAL U4` ridge & k-NN 両方 `0.44..0.56`), `G2.1` (`>=54/72`), `G2.2` (全 12 対照 片側正確符号検定 `p < 0.01`, Bonferroni `0.01/12`・`0.01/24` と `SPLIT_WALLET` 片財布枯渇時他方残高も開示), `G3.1` (`L1 >= 0.65`, vs `WAKE/FIXED >= +0.40`), `G3.2` (`Ph4 >= 0.70`, `NAIVE <= 0.20`), `G3.3` (`Ph5 >= 0.70`), `G3.4` (`tv_alive` 分母 0 強制 FAIL, `CORE <= 0.25`, `CUR - CORE >= +0.30`; ITT TV 率も併記), `G3.5` (`YOKED <= 10/72`, `CORE L1 - YOKED L1 >= +0.40`, `YOKED` 精査済 L1 監査 `0.45..0.55`), `G4` (同時成功 `>= 48/72`)。
- **`--mode unit`（`U1..U8` すべて実装・実行確認）**:
  - `U1`（保存・`SPLIT` 恒等式・同残高引分・①④⑧各吸収死＆④的中死亡時更新 0・⑧罰則死補充 0）
  - `U2`（未来差替え反事実一致・`FWD/REV` 波移送完全一致・`Ph4=1791/Ph5=2151`・境界跨ぎイベント 0）
  - `U3`（`P1` 窓前持続→欠測→復帰=決済 0・`P2` 7 欠測＋1 無発火=TV 負更新 0・最終歩決済優先・`FIXED_LAG_ONLY` `τ=2` 発火/`τ=4` 無発火負更新・`τ=0` 非決済・`G3.4` 分母 0⇒FAIL＆④行動費死亡歩の `alive_pre_act` 算入＆①嵐死亡歩の除外）
  - `U4`（仮帯 `708801..72` での全候補歩粗信号＋窓齢 ridge & k-NN 両方 `0.44..0.56` on `FWD & REV`、正対照 `diag_pos_acc` 併記）
  - `U5`（平穏常駐 `hm=true, b=2`: `L=17,999` 生存・`18,000` 死亡；`hm=false, b=1`: `35,999` 生存・`36,000` 死亡）
  - `U6`（最悪生存歩 `<= 2.0 ms`, ホスト環境明記）
  - `U7`（既存全 **35 正規凍結マニフェスト・177 項目** — `run_at5_r2_real.jl` の 34 件＋`freeze-at5-r2-real-core.txt`［`297f4404e2fccf685a0ebdce67a11269fa2df661bb1ba5b6a208c8ff3c0f2977`, 4 項目］— を単一 `read`・Julia `SHA.sha256` で全照合）
  - `U8`（予約帯拒否、`O_EXCL` 競合、単一読込ブート不一致拒否、コアソース外部タグ 0・BLAS 0・`phenomenal_claim == :not_certified`）

---

## 3. `experiments/at6_persistent_core/predictions.md`
事前予測 `P1..P20`（凍結後に結果で書き換えない。`run_at6.jl` が自動で `hit / MISS` を機械採点し、`P20` は stamp 発行後に評価する）：
- 仮帯（`706801..72`, `707801..72`）の参考値に基づく現実的な区間を設定し、探索資料からの設定来歴を透明開示する。
- `FWD` と `REV` それぞれの `AT6_CORE` 完走・`L1`・`Ph4`・`Ph5`・`tv_alive`・`CURIOSITY_ERR tv_alive`・全 11 固定対照完走上限・`SPLIT_WALLET(rho_star)` ペア勝利数・`G4` 同時成功・誤帰属決済率 `<= 5%`・全 10 関門 PASS＆stamp 発行までを機械判定可能に定義する。

---

## 4. 完了条件（報告内容）
実装後、`julia experiments/at6_persistent_core/run_at6.jl --mode unit` を実行して `UNIT: PASS`（および `experiments/at6_persistent_core/out/unit.log` 出力）を確認し、変更ファイル一覧・全チェック件数・`U4/U5/U6/U7` 実測値・既存 35 凍結と `~/bridge-protocol/` 非変更を簡潔に報告してください（`cal/dev/eval`・凍結ファイル作成・`git commit` は行わないこと）。
