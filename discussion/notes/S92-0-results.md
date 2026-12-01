# S92-0 結果報告（段階 0：`{forage, rest}` 2 行為空間の近視眼 Oracle 達成余地試算）

- **実行日**: 2026-11-29（3 系統手順：S-R 2 往復 → r3 凍結 `experiments/freeze-s92-0.txt` → `claude-lab` I 段実装・`neg_controls.jl`・`smoke` → `codex-lab` 独立 I-R Round 1 `REVISE` P1/P2 → 修正・再取得 → Round 2 `defer` → Round 3 **`ACCEPT`**［`.codex-turns/20261129-215733-low.jsonl`］→ 本走り `julia --project=. -t 8 experiments/s92_0_rest_headroom/s92_0_run.jl run` 完走）。
- **出力**: `experiments/s92_0_rest_headroom/out/s92_0.out`（SHA-256 `46b5fd44b09a6fb4917c020f787565825400b56f6a3f848c483faab24c3c62a7`）。
- **凍結・非変更境界**: `freeze-s92-0.txt` / `freeze-s91b.txt` / `freeze-s91a.txt` / `freeze-s90.txt` 全 9 件 OK。`core/`・`rust/`・`formal/`・`experiments/aue_seam/`・`experiments/s91_aue_memory/`・`experiments/s91b_online_memory/`・`~/bridge-protocol/` 無変更。評価種子 `920001..920024` は本試算で使用済みとし段階 1 以降で再利用禁止。`phenomenal_claim = :not_certified` 固定。

---

## §1 確認した事実：凍結予測判定と 3 区分進行ゲート

| 項目 | 判定 | 観測値（対凍結基準） |
|---|---|---|
| **E0** | **HIT** | `GH-1..GH-4`＋`KC-guard` 全 PASS、`NC-H1..NC-H5` 全 5 件想定失敗、**192/192 valid・finite**、**192/192 決定性一致**（8 スレッド vs 単スレッド逆順再走）、打ち切り記録済み。 |
| **E1** | **MISS** | `env_depl` `mean Δlife(ORACLE_THR_1 vs ALWAYS_FORAGE) = -18.5` 歩（予測 `0 < Δ < 30` に外れ）。 |
| **E2** | **MISS** | `env_depl` 全 `k ∈ {1..5}` が負（`k=1: -18.5 [pos 3/8]`, `k=2: -16.375 [4/8]`, `k=3: -15.75 [4/8]`, `k=4: -13.75 [4/8]`, `k=5: -14.125 [4/8]`；予測 `>= 10.0` かつ `>= 6/8` に外れ）。 |
| **E3** | **HIT** | `env_depl` `mean Δlife(ZERO_MCOST_REF vs ALWAYS_FORAGE) = +18.625` 歩（`pos = 7/8`, median `+5.5`, SE `12.23`；予測 `> 0` に的中）。 |
| **`stage1_gate`** | **`STOP_REDESIGN`** | `env_depl` および `env_depl_hard` の双方で、全 `k ∈ {1..5}` の `mean Δlife(ORACLE_THR_k vs BEST_FIXED) <= 0.0` → **事前凍結ゲートにより段階 1 進行を自動停止し前提を再設計**。 |

---

## §2 確認した事実：環境別サマリ（全 8 腕、`BEST_FIXED = ALWAYS_FORAGE`）

### 1. `env_depl`（種子 `920001..920008`、全腕 `dead = 8, censored = 0`）
| 腕 | `alive_mean` | `Δlife` mean (median, SE) | `pos (Δ>0)` | `mcost_total` | `kc_total` | `mean_run_kc/step` | `harvest_total` | `cell_loss_mean` |
|---|---:|---|---:|---:|---:|---:|---:|---:|
| `ALWAYS_FORAGE` | 364.375 | — | — | 7.660 | 68.284 | **0.02340** | 117.46 | 18.500 |
| `ALWAYS_REST` | 101.250 | -263.125 (-277.5, 16.58) | 0/8 | 0.000 | 21.214 | 0.02626 | 0.00 | 13.375 |
| `ORACLE_THR_1` | 345.875 | -18.500 (-9.5, 29.58) | 3/8 | 7.152 | 72.084 | **0.02608** | 116.16 | 18.125 |
| `ORACLE_THR_2` | 348.000 | -16.375 (-7.0, 29.68) | 4/8 | 6.112 | 72.528 | **0.02608** | 116.06 | 18.125 |
| `ORACLE_THR_3` | 348.625 | -15.750 (-6.0, 29.45) | 4/8 | 5.216 | 72.656 | **0.02608** | 115.98 | 18.125 |
| `ORACLE_THR_4` | 350.625 | -13.750 (-5.0, 29.93) | 4/8 | 4.892 | 73.066 | **0.02608** | 116.06 | 18.250 |
| `ORACLE_THR_5` | 350.250 | -14.125 (-4.5, 29.76) | 4/8 | 4.632 | 72.988 | **0.02608** | 115.80 | 18.625 |
| `ZERO_MCOST_REF` | 383.000 | **+18.625** (+5.5, 12.23) | **7/8** | 0.000 | 71.810 | **0.02344** | 121.24 | 18.250 |

- 事後記述：`ORACLE_BEST = ORACLE_THR_4`（`-13.75`）、`ORACLE_SEED_MAX`（`-13.375`）。種子別では `920001` のみ `+116..+121`、`920007` は `-188..-189` と大きく振れた。

### 2. `env_depl_hard`（種子 `920009..920016`、全腕 `dead = 8, censored = 0`）
- `ALWAYS_FORAGE`: `alive_mean = 146.75`、`mean_run_kc/step = 0.02216`。
- `ORACLE_THR_1..5`: `alive_mean = 136.625..136.875`、`Δlife = -10.125..-9.875`、**全 `k` で `pos = 0/8`（全種子で悪化）**、`mean_run_kc/step = 0.02544`。
- `ZERO_MCOST_REF`: `alive_mean = 148.50`、`Δlife = +1.75`（`pos = 7/8`, median `+3.0`）、`mean_run_kc/step = 0.02214`。

### 3. `env_stat`（種子 `920017..920024`）
- `ALWAYS_FORAGE`: **8/8 完走（`alive_mean = 4000, censored = 8`）**、`rest_steps = 0`, `mean_run_kc/step = 0.02423`, `cell_loss_mean = 401.875`。
- `ZERO_MCOST_REF`: **8/8 完走（`alive_mean = 4000, censored = 8`）**、`mean_run_kc/step = 0.02423`, `cell_loss_mean = 374.25`（`-27.625` 減少）。
- `ORACLE_THR_1..5`: **8/8 全滅（`alive_mean = 494.875..497.875`, `censored = 0`, `Δlife = -3505..-3502` 歩！）**、`rest_steps = 997..1257`, `mean_run_kc/step = 0.02705`。

---

## §3 推論：なぜ近視眼 Oracle が全面敗北したか（2 つの構造的メカニズム）

1. **メカニズム①（`KC` 剪定阻害による逆赤字）**:
   - 全 3 環境で、`ORACLE_THR_1..5` の `mean_run_kc_per_step` は `ALWAYS_FORAGE` より毎歩 **`+0.00268〜+0.00328` mu 高い**（`env_depl`: `0.02340 → 0.02608`、`env_depl_hard`: `0.02216 → 0.02544`、`env_stat`: `0.02423 → 0.02705`）。
   - 現行 `core/circuit.jl`（`LawL2`）では、パッチ行動が空振りした歩に辺の弱化・剪定が起きて `nk`（＝`KC * nk`）が下がるが、空振り歩を `:rest` で回避すると `onPatch` が空になり剪定が止まって高 `nk` のまま固定される。
   - 結果として、毎歩の余剰 `KC` 支払（`env_depl` で `ORACLE_THR_1` は `MCOST` 節約 `-0.51` mu に対し `KC` 増 `+3.80` mu）が `MCOST` 節約を完全に食い潰して寿命を縮めた。
2. **メカニズム②（`:rest` による `TabL` 負学習の遮断→`env_stat` での餓死）**:
   - `env_stat`（`bo_season`）で季節が切り替わって片パッチが空になっても、`ORACLE_THR_1` は空パッチを引いた歩を `:rest` に変えて `TabL` を更新しないため、**「そのパッチが空になった（`Y_t = 0`）」という学習信号が `TabL` に入らず、季節切替へ追従できなくなって空パッチを引き続け、495 歩前後で 8/8 全滅した**（推論：`env_depl` 種子 `920007` の `-189` 歩急落も同根の可能性が高い）。

---

## §4 提案（`STOP_REDESIGN` を受けた段階 1 再設計の方向・反証条件つき）

段階 0 を先に走らせたことで、EVO-1〜EVO-6 をそのまま S92a へ実装していたら埋もれていた **2 つの致命的な構造罠（`rest` による `KC` 剪定阻害と `TabL` 負学習遮断）** を本実験前に特定できました。

`STOP_REDESIGN` に従い、段階 1（軸 1 内受容）へ進む前に以下の再設計案から方向を選ぶ必要があります：
1. **案 R1（`rest` の物理意味を見直す：休止中に低代謝・低維持費モードを許すか、別行為空間を採るか）**:
   - 現行 `OneLife{LawL2}` では `rest` で `MCOST=0.004` しか減らず、逆に `KC` 剪定阻害で `+0.003/歩` 損する。`rest` を行為空間として機能させるには、たとえば (a) 休止歩でも `KC` 剪定や休眠低代謝（`activity < 1`、`core/matter.jl:74-75` の既存 `Ctl.activity` フック相当）を伴う隔離変種を検証するか、あるいは (b) **軸 1 の行為空間を `{forage, rest}` ではなく「探索率 $\epsilon$／パッチ切替・投資強度・（軸 2 接続後の）胞子放出タイミング」の変調**へ切り替える。
2. **案 R2（`rest` 時の学習遮断バグの切り分け）**:
   - もし `{forage, rest}` を続ける場合でも、`rest` が「見込み空振りの回避」ではなく「外的観測なし・低コスト待機」として機能するには、まず `ZERO_MCOST_REF`（`+18.6` 歩）級の利得が `KC` 剪定阻害なしに実現できる条件（反証条件：段階 0 再設計版で `env_depl` の `ORACLE_THR_k` が `PROCEED` 条件 `mean >= +10` 歩かつ `>= 6/8` 正を満たすこと）を先に確認してから段階 1 へ進む。
3. **案 R3（軸 1 の `{forage, rest}` を飛ばし、段階 2＝遺伝なし単一胞子・再繁殖到達の物理検証を先に測る）**:
   - 「今の `OneLife{LawL2}` 基体でそもそも `{forage, rest}` 切替より、死前胞子による世代交代（軸 2）のほうが先に物理的余地を持つか」を確認する。
