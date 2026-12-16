# S-AUE-U1v4-SHELTER-CIRCADIAN — Stage U1-v4 単体統合 AUE（残高代理存続選好 `pref_safe` × `probe!` 帰還枝 × `rest!` 屋内純休眠枝 × 有償感覚処理費 `c_sense`）仕様書（確定版 r1.0）

- **作成日**: 2026-12-16（3 系統並列 D-round 2 往復：Round 1 `medium`・Round 2 `medium` 両者 `CONDITIONALLY ACCEPT`、全 Must-Fix 4 点反映、`dev`/`eval` 未接触）
- **出典**: `discussion/specs/S-AUE-U1v3r2-SHELTER-CIRCADIAN.md`（r2.0）、`experiments/aue_u1v3r2_shelter_circadian/dev_log.md`、`discussion/decisions-log.md` `#137`・`#142`。
- **役割分担（`#137`）**: 物理・モデリングコア（`aue_u1v4_core.jl`）＝**Codex（`gpt-6.3-astra`）**、ランナー・予測ファイル（`run_aue_u1v4.jl`, `aue_u1v4_predictions.toml`）＝**Claude Code（`claude-lab`）**、最終 I-R・バグ監査＝**読取専用 Codex（主担当・別新規セッション）**。
- **運用境界**: 既存全 15 凍結（57/57 OK）・`experiments/aue_u1v3*`・`experiments/aue_u1v2*`・`experiments/aue_u1*`・`experiments/efe_*`・`art/efe-p4-cpc-live`・`~/bridge-protocol/` 非変更、`phenomenal_claim = :not_certified` 固定、改訂上限最大 1 回（`v4r2` まで、`r3` 禁止）。

---

## 1. 隔離フォルダ・新規未使用シード帯

- **隔離フォルダ**: `experiments/aue_u1v4_shelter_circadian/`（`aue_u1v4_core.jl`, `run_aue_u1v4.jl`, `aue_u1v4_predictions.toml`, `dev_log.md`）
- **凍結ファイル**: `experiments/freeze-aue-u1v4.txt`（4 ファイル：本仕様書・core・run・predictions）
- **新規未使用シード帯（既存全帯×全派生オフセット `+0/+1000/+5000/+6000` 非重複を U5 で機械検証）**:
  - 校正シード：`12345`
  - **U2b 5 群校正・SHA 専用帯**: **`73146901..73146932`**（32 シード；凍結後のパラメータ再調整には一切使用禁止）
  - **開発帯（`DEV`）**: **`73146101..73146132`**（32 シード）
  - **完全未見確認評価帯（`EVAL`）**: **`73146201..73146232`**（32 シード、`DEV` 全 6 関門 PASS 後 1 回限り；旧未見 `eval` 帯 `73124201..`, `73125201..`, `73136201..` は一切不接触のまま完全保護）
  - `OLD_BANDS` には旧 v2（`73125{1,2,3,9}01..32`）・v3 r1.0 破棄（`73126{9,1,2}01..32`）・v3/v3r2（`73136{9,1,2,3}01..32`）の全帯を登録し、U5 で **新 v4 3 帯（および全派生オフセット `+0/+1000/+5000/+6000`）と全旧帯（および全派生オフセット）の完全非重複** および新 3 帯相互の完全非重複をアサートする（なお旧 v3 r1.0 破棄帯 `73126xxx` と旧 v2 `+1000` 派生帯の既知重複は `#140` で廃棄済みの履歴事実であり、U5 保証対象は新 v4 3 帯の独立性である）。

---

## 2. 物理世界・収支定数（`S-AUE-U1v3r2` からの厳密差分、全群共通・全期間不変）

- **無変更継承**: 配置 B（`(0,±3), (±6,0), (0,0)`, `r_sh = 1.5`, シェルター内波遮蔽 `w_here === 0.0`）、無隙間幾何（予兆 `[0,29]`, 緩衝 `[30,33]`, 収穫 `[34,93]`, 休止 `[94,239]`, 境界 `{0, 34, 94}`）、`T_env = 240`, `T_life = 3,600`, ジャンプ `(1440, +120)`, `p_stay_Z = 0.75`, 飢饉開始 `t = 2,400`, 非重複 3 窓（`720..1439`, `1920..2399`, `2400..3599`）、`c_base = 3`, `c_expose = 16`, `c_mem = 1`, `c_circ = 1`, `damage = 5`, `M_max = 100`, `STAY = 6` 歩、移動完遂 `clamp(max(12, d_exact+2), 12, 80)`, 固定反射閾値 `>= 25`, 休止地平 `extra = 0:24:144`, `ORACLE` 出発窓 `9 <= b.phase < 80`。
- **変更定数（全群共通・厳密 `Int64` 保存則維持）**:
  - **移動推進費**: **`c_move = 8`/歩**（旧 4；`varcost(f, r) = 8*f + 16*r`、`BEST_STATIC_SPLIT` 推進費 `800`［100 倍単位］）
  - **有償感覚処理費（新設・物理的経路課金）**: **`c_sense = 30`/歩**（`!calibrated && a.sample > 0 && paid` の 6 歩対観測中に毎歩課金、1 対観測あたり計 `180`、全実験群共通、`E_body → E_diss` 厳密保存）。
    - `BEST_STATIC_SPLIT` では既存の公平 `debit!` 規則（`base + expose` は `ρ : (1-ρ)` 比例控除＋基礎生存費のみ補填、`info` は脳費 `200`＋プローブ推進 `800`＋感覚処理費 `3000`、`motor` は `GO/SHELTER` 推進 `800`）を適用する。`debit!` で `sense > 0` のとき `paid && a.info >= 3000` なら `a.info -= 3000`、不足なら `a.sample = 0`（対観測打ち切り・`sense = 0`）とする。`budget()` でも `k in (1, 2)` の末尾 6 歩（`step_i > n - 6`）で `info -= 3000` を事前控除する。毎歩 `a.info + a.motor == 100 * b.e && min(a.info, a.motor) >= 0` を厳密アサートする。
  - **資源・財布定数**: **`R_normal = 4,800`, `R_famine = 3,600`, `I_max = 140`, `E_body_init = 4,400`, `E_max = 6,400`, `E_env = 220,000`**（総保存量 `TOTAL = 224,400`）。
  - **U1d の `ORACLE` 初期残高**: 満腹天井 `E_max = 6,400` クリップ回避のため U1d のみ `ORACLE start_e = 1,000`（`E_env + 3,400` で `TOTAL` 保存維持、v2 r1.3 `#136`・v3 r1.1 と同一根拠）。他群は既定 `4,400`。

---

## 3. 計画器設計（残高代理存続選好 `pref_safe` × `probe!` 帰還枝 × `rest!` 屋内純休眠枝）

1. **残高代理存続選好 `pref_safe(e_end, t_used)` の定義**:
   ```julia
   @inline pref_safe(e_end, t_used) =
       e_end <= 0 ? 0.0 : 0.12 * clamp((e_end - 5 * max(0, 220 - t_used) + 1200) / 6400.0, 1e-4, 1.0)
   ```
   - **性格の明記（Codex P2 反映）**: 本関数は「220 歩後の厳密な存続確率」ではなく、計画終端残高 `e_end` と 220 歩基準のシェルター維持費（`5 * max(0, 220 - t_used)`）にオフセット `+1200` を加えて滑らかに評価する **物理的存続の代理選好** である（`e_end <= 0` で厳密 `0.0`、`e_end > 0` で残高単調増加；`t_used > 220` では追加減算 `0` の近似）。
2. **`probe!`（`t_base::Int = 0` 追加・シェルター帰還枝・`c_sense` 反映）**:
   - `c = varcost(f + f6, r + r6) + 180`（`6 * 30 = 180` の感覚処理費を事前計上）、`rem_e = e - 5*(d + 6) - c`。
   - 観測終端 `(x6, y6, u, v)` からシェルター `(0, 0)` への帰還経路 `ret_path = travel_exact(x6, y6, u, v, 0, 0)` を算出し、`ret_e = rem_e - 5*ret_path[1] - varcost(ret_path[2], ret_path[3])`、`ret_safe = pref_safe(ret_e, t_base + d + 6 + ret_path[1])` を得る。
   - 各出力 `id = 1..9` について、出力周辺質量 `mass_id = sum(w[cls] * like(cls, id))` に対し **`best = mass_id * ret_safe`** を初期値として `max(RETURN_SHELTER, GO_L, GO_R)` を計算する（空振り枝 `(0,0)` の盲目博打偽ピークを除去）。
3. **`rest!`・`continuation!`・`plan!` の整合**:
   - `continuation!` は `t_base::Int = 0` を受け取り `probe!` へ渡す。対数下限は `1e-4`（`score = -log(max(factor * surv, 1e-4)) - (epi ? mi : 0.)`、`pref_safe` の低残高勾配を潰さないため）。
   - `rest!` は屋内またはシェルター帰還時（`sh || !outside(x, y)`）に純休眠選択肢 `best = -log(max(pref_safe(e, d), 1e-4))` を初期値とし、`extra = 0:24:144` を評価する（`t_base = d + h`）。`already_ate` 継続因子および `sh` 到達不能時の `e <= 0 && return Inf` は v3r2 から完全継承。
   - `plan!` の床同点タイブレークは新床 `floor_score = -log(1e-4)` に整合する（`if score < best || (score <= best && best >= floor_score - 1e-12 && isfinite(score))`）。
   - `reversal()`（U3b）は `e_high = 4,800`, `e_low = 1,600`（`c_move = 8, c_sense = 30` 下の支払可能域）で `high == 1, low == 3, offhigh == 3, offlow == 3` を検証する。

---

## 4. 全 11 実験群・全 6 関門（U-G1〜U-G6 非緩和）・追加診断・追加単体試験

- **全 11 実験群・全 6 関門 U-G1〜U-G6**: `S-AUE-U1v2` r1.3 / `S-AUE-U1v3r2` r2.0 と 100% 同一の関門定義・閾値を維持する（一切緩和しない）。
- **Codex P3 追加診断（併記・間引き解釈の反証規律）**:
  - `simulate` の返り値に `sense_normal::Int`（`720 <= t <= 1439` の有償感覚処理歩数）・`sense_famine::Int`（`2400 <= t <= 3599` の有償感覚処理歩数）・`pairs_normal::Int`・`pairs_famine::Int`（各窓の対観測完了数）を追加し、`dev` / `eval` で併記する。
  - U-G5② の公式判定（プローブ推進費の整数 Wilcoxon `5*normal_total - 3*famine_total` `p < 0.01` および中央値低下 `>= 10%`）は据え置くが、もし推進費が下がっても有償観測歩数または対観測完了数が低下しない場合は「観測間引き」解釈を棄却する。
- **追加単体試験（U3 追加 (g)〜(j) ＋ U4 / U5 同期）**:
  - v3r2 の (a)〜(f) に加え（`regA`・`regD`・`regB`・`regC`・`miss/pois`・`regF`）：
    - **(g) 屋外プローブ帰還試験（指定 4 点限定・r1.1 膜条件明記）**: 既知波源（`rows 5..8`）・平坦位相 `[30..239]`・屋外 `(0, -2.6)` で、`e ∈ {900, 1200, 1543, 2500}` の 4 点すべてにおいて、① 実症例再現（`m = 25`）では `plan!` が `SHELTER(5)` を選ぶこと、② 膜満タン（`m = 100`）では `shelter! < stay!` かつ `plan!` が屋外棒立ち `STAY(0)`・再プローブ `PROBE(1,2)` を選ばないこと。
    - **(h) `c_sense` の `BEST_STATIC_SPLIT` 厳密保存試験**: `debit!` で `info >= 3000` なら `actual_sense == 30`・口座厳密一致、`info < 3000` なら `a.sample == 0`・`actual_sense == 0` となること、および `budget()` が末尾 6 歩の `3000/歩` を正しく控除すること。
    - **(i) 初期 24 位相スキャン**: 校正シード `12345`・初期位相 `0:10:230`（480 歩）で `UNIFIED` の早期餓死 `life < 300` が `0/24` であること。
    - **(j) U-G5② `c_move` スケール不変性試験**: `normal_total / famine_total` を `4` 倍と `8` 倍で計算したとき、Wilcoxon 片側正確 `p` 値および低下率（`Rational`）が 1 ビットも変化しないこと。
  - **U4**: 全ホットパス関数（`pref_safe`, 拡張 `probe!`, `continuation!`, `debit!` 含む）＋ `simulate` キーワード本体全実使用特殊化で LLVM FMA/contract/fast `0`、ブランケット `0`、SHA-256 `3/3`、`predict!/probe!/stay!/shelter!` 割当 `0`。
  - **U5**: 新 3 帯＋全 `OLD_BANDS`＋全派生オフセット非重複、TOML 照合、`eval` 排他ロック。

---

## 5. 反証条件・停止規律

- `DEV 73146101..32` で `UNIFIED` の `Post-Jump`（`1440..2399`）餓死が **`> 4/32`** または **全 6 関門 U-G1〜U-G6 のいずれかが未達（`integration = false`）** となった場合、未見 `EVAL 73146201..32` を開封せず停止する（改訂は最大 1 回 `v4r2` まで、`r3` 禁止）。
- `DEV` 全 6 関門 PASS（かつ `Post-Jump` 餓死 `<= 4/32` の事前基準確認・端 `1/99` 非張り付き）時のみ、完全未見 `EVAL 73146201..32` を 1 回限り実行する。`EVAL` で 1 関門でも未達なら「単体統合不成立」として誠実に棄却する。
