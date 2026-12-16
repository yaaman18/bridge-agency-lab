# S-AUE-U1v3r2-SHELTER-CIRCADIAN — Stage U1-v3r2 単体統合 AUE（世界物理・全 6 関門 0 差分 × 計画器確定 2 点最小修正）仕様書（確定版 r2.0）

- **作成日**: 2026-12-16（3 系統並列 D-round 2 往復：Round 1 `medium` 両者 `CONDITIONALLY ACCEPT` → Round 2 `low` 両者 `ACCEPT`、`dev`/`eval` 未接触）
- **出典**: `discussion/specs/S-AUE-U1v3-SHELTER-CIRCADIAN.md`（確定版 r1.1）、`experiments/aue_u1v3_shelter_circadian/dev_log.md`、`discussion/decisions-log.md` `#137`・`#139`・`#141`。
- **役割分担（`#137`）**: 物理・モデリングコア（`aue_u1v3r2_core.jl`）＝**Codex（`gpt-6.3-astra`）**、ランナー・予測ファイル（`run_aue_u1v3r2.jl`, `aue_u1v3r2_predictions.toml`）＝**Claude Code（`claude-lab`）**、最終 I-R・バグ監査＝**読取専用 Codex（主担当・別新規セッション）＋ `claude-lab` 併走**。
- **運用境界**: 既存全凍結（53/53 OK）・`experiments/aue_u1v3_shelter_circadian/`・`experiments/aue_u1v2*`・`experiments/aue_u1*`・`experiments/efe_*`・`art/efe-p4-cpc-live`・`~/bridge-protocol/` 非変更、`phenomenal_claim = :not_certified` 固定、**`r3` 絶対禁止**（本版が Stage U1-v3 系の最終改訂）。

---

## 1. 隔離フォルダ・新規未使用シード帯

- **隔離フォルダ**: `experiments/aue_u1v3r2_shelter_circadian/`（`aue_u1v3r2_core.jl`, `run_aue_u1v3r2.jl`, `aue_u1v3r2_predictions.toml`, `dev_log.md`）
- **凍結ファイル**: `experiments/freeze-aue-u1v3r2.txt`（4 ファイル：本仕様書・core・run・predictions）
- **シード帯（既存全帯×全派生オフセット `+0/+1000/+5000/+6000` 非重複を U5 で機械検証）**:
  - 校正シード：`12345`
  - U2b 5 群校正帯：`73136901..73136932`（32 シード、世界定数 0 差分のため継承）
  - **新規未使用 `dev` 帯**: **`73136301..73136332`**（32 シード；旧 v3 消費 `dev` 帯 `73136101..32` は `OLD_BANDS` へ追加して再利用禁止）
  - **未開封継承 `eval` 帯**: **`73136201..73136232`**（32 シード、v3 未開封保護を確認済み；本版 `dev` 全 6 関門 PASS 後 1 回限り確認的実行）

---

## 2. 物理世界・実験群・全 6 関門（`S-AUE-U1v3` r1.1 から 0 差分・完全据え置き）

- 配置 B・シェルター `r_sh = 1.5` 波遮蔽 `w_here === 0.0`・無隙間幾何 `[0,29] / [30,33] / [34,93] / [94,239]`・通過境界 `{0, 34, 94}`・強化屋外散逸 `c_expose = 16`・`R_normal = 3,800`・`R_famine = 3,100`・`I_max = 110`・`E_body_init = 4,800`・`E_max = 6,000`・`E_env = 200,000`・`damage = 5`・`M_max = 100`・`STAY = 6` 歩・移動完遂 `clamp(max(12, d_exact+2), 12, 80)`・固定反射閾値 `>= 25`・休止地平 `extra ∈ 0:24:144`・全 11 実験群・全 6 関門 U-G1〜U-G6（数値・符号・整数 Wilcoxon・未到達 120/0・端 1/99 失格）は **`S-AUE-U1v3` r1.1 から 1 定数も変えない（0 差分）**。

---

## 3. 計画器 2 点最小修正（`aue_u1v3_core.jl` からの厳密差分）

### 3.1 修正 ①：`go()` 空振り撤廃＋毒ペナルティ単調化＋到達不能 `SHELTER` 除外＋床同点タイブレーク
1. **`go()`（未使用 `mass` 引数を削除し 6 引数統一）**:
   ```julia
   function go(e,m,d,c,hit,haz)
       e<=5d+c && return 0.
       reserve(e,c)*max(0.,hit-haz*(m>50 ? .25 : .80))
   end
   ```
   - `hit = 0, haz = 0`（空振り）および `hit = 0, haz > 0`（純毒）はいずれも厳密 `0.0` となり、拠点上 `d = 0, c = 0` のゼロ距離ハルシネーションと毒が空振りに勝つ逆転の双方を解消する。
   - 毒リスク増加に対して非増加、かつ `hit = 0.5, haz = 0.5` では `m > 50 → 0.375`, `m <= 50 → 0.10`（プローブ確定 `hit = 1.0, haz = 0.0 → 1.0` の認識的・実用的価値が正しく反映される）。
   - `probe!` からの `go(...)` 呼び出しも 6 引数 `go(rem_e, m, dg, varcost(fg, rg), target_hit, h*haz + jump)` へ統一する（`gofuture` 側も 6 引数）。
2. **到達不能 `SHELTER` の除外（`rest!` `sh == true` 分岐）**:
   - `e -= 5d + varcost(f, r)` の直後に **`e <= 0 && return Inf`** を追加し、往路で残高が尽きる到達不能シェルターを確実に却下する（`best` が `Inf` のまま `-log(0.01)` にフォールバックするのを防ぐ）。
3. **床同点タイブレーク（`plan!`）**:
   - `floor_score = -log(.01)` とし、`SHELTER(5)` 候補の更新条件を
     ```julia
     if score < best || (score <= best && best >= floor_score - 1e-12 && isfinite(score))
         best, chosen = score, 5
     end
     ```
     とする。床より良い候補がある通常の局面では厳密 `<` 比較を維持し、全候補が床 `-log(0.01)` で同点の極限低残高・屋外局面でのみ到達可能な `SHELTER(5)` を棒立ち `STAY(0)` より優先する（屋内 `inshelter_stable` では `SHELTER` 非評価のため `STAY(0)` を維持）。

### 3.2 修正 ②：当期収穫済み `already_ate` 時の `keep` 二重ペナルティ解消
- `rest!` の `continuation!` 呼び出しにおいて、`active_depleted` と完全同一の条件
  ```julia
  already_ate = (a.ate_site != 0) && (nocirc(a.group) || sum(@view q[:, 35:94]) >= 0.10)
  ```
  を評価し、継続因子を **`already_ate ? 1.0 : keep(q, d + h)`** とする。
- **全群の `ate_site` リセット契機の明文化**:
  - **位相非依存の共通経路（全群・`NO_CIRC_*` 含む）**: ① `update!` において `k > 0 && y != 0 && a.afterfood`（プローブで次期の波を観測）時に `a.ate_site = 0`、② `simulate` において `!paid`（維持費未払い）時に `a.ate_site = 0`。
  - **体内時計あり群のみの追加経路（`!nocirc(a.group)`）**: `update!` において `sum(@view q[:, 35:94]) < 0.10`（信念 `q` が収穫窓 `[34,93]` を通過）時に `a.ate_site = 0`（`NO_CIRC_*` は常に `project!` により位相一様 `sum(q[:,35:94]) = 60/240 = 0.25 >= 0.10` のためこの経路は発火せず位相漏洩 0）。
  - `MEM_RESET` は `k > 0 && y != 0 && a.afterfood` で `forget!(a, 1.0)` と同時に `a.ate_site = 0`、`DECOUPLED_ROT80` / `DECOUPLED_YOKED` は `planningbelief!` の出力 `q` に基づき `already_ate` を評価する。

---

## 4. 追加単体回帰試験（U3 追加 6 項目 (a)〜(f) ＋ U4 / U5 同期）

`S-AUE-U1v3` r1.1 の全 U1〜U5 試験に加え、以下 (a)〜(f) を U3 に追加して自動検証する：
- **(a) 欠陥 ① 回帰（`regA`）**: 休止窓 `q`（`ph=100`, `q[1,101]=q[2,101]=0.5`）、屋外 `(6,0)`、`e ∈ {1000, 1400, 1800}` の全 3 点で `plan!` が `SHELTER(5)` を選択（`STAY(0)`・`GO(4)` に勝つ）。
- **(b) 欠陥 ② 回帰（`regB`）**: 収穫済み `q`（`ph=75`, `q[1,76]=1.0`）、`ate_site = 1`、屋外 `(-6,0)`、`e = 5000` で `plan!` が `SHELTER(5)` を選択。
- **(c) シェルター内待機（`regC`）**: シェルター内 `(0,0)`、`ph=150`（`q[1,151]=q[2,151]=0.5`）、`e = 1500` で `plan!` が `STAY(0)` を選択。
- **(d) 全候補床同点・到達不能除外（`regD`）**: 休止窓 `ph=100`（`q[1,101]=1.0`）、屋外 `(6,0)` で、到達可能低残高 `e = 900` → `SHELTER(5)`、到達不能極低残高 `e = 400` → `STAY(0)`。
- **(e) 毒逆転防止・単調性（`miss/pois`）**: `go(4800, 100, 20, 400, 0.0, 1.0) === 0.0 <= go(4800, 100, 20, 400, 0.0, 0.0)`、および `hit = 0.5, haz = 0.5` で `go(4800, 100, 20, 400, 0.5, 0.5) > go(4800, 40, 20, 400, 0.5, 0.5) > 0.0`。
- **(f) `NO_CIRC_*` 位相非依存 `ate_site` リセット**: `NO_CIRC_SAME_COST` で `ate_site = 1, afterfood = true` からプローブ波観測 `k = 1, y = 1`（`LocalObs(0., 3., 1., ...)`）後に `ate_site == 0` へリセットされ、かつ真位相のみ異なる 2 状況の `plan!` / `act!` が不変であること。
- **U4 / U5 同期**: `go` 6 引数型の LLVM 監査へ更新（7 引数削除）、旧 `DEV 73136101..32` を `OLD_BANDS` へ追加、4 ファイル凍結対象を v3r2 へ更新。

---

## 5. 反証条件

- `DEV 73136301..32` において `integration = false`（U-G1〜U-G6 のいずれか 1 つでも未達）となった場合は、未見 `eval` 帯（`73136201..32`）を開封せず、**`r3` 禁止規律により Stage U1-v3 系を正式打ち切り（`STOP_REDESIGN`）** とする。
- さらに、`DEV 73136301..32` の `UNIFIED` で「餓死 `>= 20/32`」「毒死 `> 10/32`」「U-G6 FAIL」「`RISK_ONLY` 未満」のいずれかが生じた場合、「2 欠陥で敗因を一意特定できた」という仮説を誠実に撤回する。
- `DEV` 全 6 関門 PASS 時のみ完全未見 `EVAL 73136201..32` を 1 回限り実行し、1 関門でも未達なら「単体統合不成立」として誠実に棄却する。
