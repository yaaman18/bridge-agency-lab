# S-AUE-U1v3-SHELTER-CIRCADIAN — Stage U1-v3 単体統合 AUE（強化屋外散逸 `c_expose=16` × 無隙間幾何 `[34,93]` × 144 歩休止地平 × 1,920 状態）仕様書（確定版 r1.1）

- **作成日**: 2026-12-15（D-round `medium` r1.0 → 凍結前 U5 シード帯隔離・反射閾値・自己消費済み当期枯渇 3 系統確認 r1.1、`dev`/`eval` 未接触）
- **出典**: `discussion/notes/D-AUE-U1v3-SHELTER-CIRCADIAN.md`（r1.0）、`discussion/specs/S-AUE-U1v2-SHELTER-CIRCADIAN.md`（r1.3）、`discussion/decisions-log.md` `#137`・`#139`。
- **役割分担（`#137`）**: 物理・モデリングコア（`aue_u1v3_core.jl`）＝**Codex（`gpt-6.3-astra`）**、ランナー・予測ファイル（`run_aue_u1v3.jl`, `aue_u1v3_predictions.toml`）＝**Claude Code（`claude-lab`）**、最終 I-R・バグ監査＝**読取専用 Codex（主担当・別新規セッション）＋ `claude-lab` 併走**。
- **運用境界**: 既存全凍結・`experiments/aue_u1*`・`experiments/aue_u1v2*`・`experiments/efe_*`・`art/efe-p4-cpc-live`・`~/bridge-protocol/` 非変更、`phenomenal_claim = :not_certified` 固定、`r3` 禁止（改訂は最大 1 回まで）。

---

## 1. 隔離フォルダ・新規未使用シード帯

- **隔離フォルダ**: `experiments/aue_u1v3_shelter_circadian/`（`aue_u1v3_core.jl`, `run_aue_u1v3.jl`, `aue_u1v3_predictions.toml`, `dev_log.md`）
- **凍結ファイル**: `experiments/freeze-aue-u1v3.txt`（4 ファイル：本仕様書・core・run・predictions）
- **新規未使用シード帯（既存全凍結・旧実験帯と非重複監査済み）**:
  - 校正シード：`12345`
  - U2b 5 群校正帯：**`73136901..73136932`**（32 シード）
  - `dev` 帯：**`73136101..73136132`**（32 シード）
  - `eval` 帯（完全未開封保護）：**`73136201..73136232`**（32 シード、`dev` 全 6 関門 PASS 後 1 回限り）
  - `+1000` / `+5000` / `+6000` 全派生オフセットおよび旧 `aue_u1v2*` 帯（`73125101..32, 73125201..32, 73125301..32, 73125901..32` の全派生オフセット含む）との完全非重複を U5 でアサート。

---

## 2. 物理世界（`S-AUE-U1v2` r1.3 からの差分 4 点のみ、他は 100% 継承）

1. **無隙間幾何（`T_env = 240`, `T_life = 3,600`）**:
   - 予兆窓：$\phi \in [0, 29]$（30 歩）
   - 緩衝：$\phi \in [30, 33]$（4 歩）
   - **収穫窓：$\phi \in [34, 93]$（60 歩）**（初期位相が `[34, 93]` の場合は $\phi(1) - 34$ 回事前拡散；`ph = 0..23` のプローブ到着全域で `ph + 34 = 34..57 ∈ [34, 93]`、`hits=0` 罠 0 歩）
   - **長休止窓：$\phi \in [94, 239]$（146 歩）**
   - `advance!(b, t)` の通過境界：区間 $(\phi_{\text{old}}, \phi_{\text{old}} + \Delta]$ 内の全境界 `mod(h, 240) ∈ {0 (Z 0.75/0.25 遷移), 34 (資源湧出), 94 (残資源回収)}` を絶対時刻昇順ですべて処理（`t = 1,440` の `+120` ジャンプで 3 境界を跨ぐ例 `230 → 350` 等を含む全 240 開始位相を U1 で独立 1 歩参照と厳密照合）。
   - 非重複評価 3 窓は不変：通常期 `720..1,439`（3 周期）、再同期 `1,920..2,399`（2 周期）、飢饉期 `2,400..3,599`（5 周期、`t >= 2,400` で `R_famine`）。
2. **強化屋外散逸と収支定数（`damage = 5`, `M_max = 100` 据え置き）**:
   - 配置 B（`(0,±3), (±6,0), (0,0)`, `r_sh = 1.5`, シェルター内波遮蔽 `w_here === 0.0`）不変。
   - 屋外散逸負荷：**`c_expose = 16`/歩**（`r > 1.5` のみ、純空間・厳密 `Int64` 保存 `E_body → E_diss`）。
   - 資源・財布定数：**`R_normal = 3,800`, `R_famine = 3,100`, `I_max = 110`, `E_body_init = 4,800`, `E_max = 6,000`, `E_env = 200,000`**（総保存量 `TOTAL = 204,800`）。
   - 毎歩固定費：`c_base = 3, c_move = 4, c_mem = 1, c_circ = 1`（再計画回数には非依存、`NO_CIRC_FREE` は `c_circ = 0`、`SIMPLE_BASELINE` は `c_mem = c_circ = 0`）。計画器内 `B_fix = 5`・`reserve_steps = 80`（`B_fix * 80 = 400`）。
   - 飢饉期の探索間引きはプローブによる飢饉検知ではなく、収入減に伴う内受容残高 `E_body` の低下と `reserve(e, c_var)` の非線形リスク上昇のみから自動発現する。
3. **1,920 状態フィルタ・`STAY = 6` 歩・144 歩休止地平・移動完遂（全群共通）**:
   - `harvest(p) = 34 <= p < 94` に合わせて `update!`（拠点観測・`ate_site` クリア `sum(q[:, 35:94]) < 0.10`）・`gofuture`（`p = 34:93`）・`probe!`（`harvest(mod(p + n, 240))`）・`lost(q, d)`（`p = 34:93` で `p + d >= 94` 判定）を整合。
   - `act!` において、資源勾配反射の固定閾値を **`maximum(resources(o)) >= 25`**（全実験群共通固定、24/25 境界を U3 で試験）とし、`STAY(0)` は **`a.left = 6`**、移動マクロ `dest in (1..5)` は **`a.left = clamp(max(12, d_exact + 2), 12, 80)`**、`dest == 5 && inshelter_stable` で即時再計画。
   - `gofuture` において、自己消費済み拠点（`a.ate_site == site_j`）は当期収穫窓（境界 `239→0` 非跨ぎ `w == 0`）を既消費として `0` と評価し次周期以降（`w >= 1`）のみ通常評価する（位相情報を持たない `NO_CIRC_*` では `a.ate_site == site_j` のとき一律 `0` として位相漏洩を完全遮断し、同一観測・同一内部状態での位相不変性を U3 で検証）。
   - `continuation!` の休止地平は **`extra ∈ 0:24:144`**（`STAY` は `h ∈ {6, 30, 54, 78, 102, 126, 150}`、`SHELTER` は帰還後 `Δ ∈ {0, 24, 48, 72, 96, 120, 144}`；全 146 歩休止窓をカバー、`NO_CIRC_*` は非シフト `q` 維持）。
   - `BEST_STATIC_SPLIT` の物理不可避費は `c_base + c_expose = 3 + 16*ex` を比例控除（基礎生存費に限り他口座補填、記憶費 `200`・プローブ推進 `400` は `info` 専用、`GO`/`SHELTER` 推進 `400` は `motor` 専用、`a.info + a.motor == 100 * b.e` 厳密保存）。
4. **校正専用 `ORACLE` 出発窓と U1d / U2b / M4 / U3b 検証**:
   - 校正専用 `ORACLE` は収穫窓 `[34, 93]` に合わせ **`9 <= b.phase < 80`**（`9 + 25 = 34` 到着、収穫後帰還）とする。
   - **U1d（校正シード `12345`、2 周期）**: `ORACLE`（`start_e = 1,000`, `E_env + 3,800` 保存維持）各周期 `net >= +100`、`CAMP_PROBE`（`start_e = 4,800`）各周期 `net < 0`、`SHELTER_PEEK`（`start_e = 4,800`）各周期 `net < 0`（第 2 周期も含め赤字確認！）、および `UNIFIED` の 0.75/0.85/0.95 摂取率感度予測との照合を出力。
   - **U1c**（`velocity!` 復元込み）・**U2**（シェルター遮蔽 `0.0`）・**U2b 5 群校正**（`ORACLE >= 28/32`, `CAMP_PROBE <= 4/32`, `SHELTER_PEEK <= 4/32`, `BLIND_HARVEST <= 10/32`, `RANDOM <= 4/32`）・**U3**（跨年更新参照誤差 `< 1e-12`・`allocations 0/0/0/0`・`ph=0,1` 到着時 `hits > 0` 検証）・**U3b**（高残高 `4,800` → `PROBE_N` vs 低残高 `1,400`［支払可能域］ → `GO_L`、`I_epi` オフ時両残高 `GO_L`）・**M4**（校正シード `12345` 5 周期完了中央値 `>= 1`）・**C4**・**U4**（全関数 LLVM FMA 0・ブランケット 0・SHA 3/3）・**U5**（`10/90` 端拡張・全帯非重複・4 ファイル凍結・排他ロック）。

---

## 3. 全 11 実験群・必須 6 関門（U-G1〜U-G6・一切非緩和）
- `S-AUE-U1v2-SHELTER-CIRCADIAN.md`（r1.3）§4.1・§4.2 の全 11 群および全 6 関門 U-G1〜U-G6（数値・符号・整数 Wilcoxon `5*normal_total - 3*famine_total`・未到達誤差 `120`/正答率 `0.0`・端 `1/99` 失格・`DECOUPLED_ROT80` / `DECOUPLED_YOKED` 両撃破・`BEST_STATIC_SPLIT` 主指標単独）を 100% 同一のまま適用する。
- **反証条件**: 凍結 `eval` で U-G1〜U-G6 の 1 つでも落ちれば「単体統合不成立」として誠実に棄却する。
