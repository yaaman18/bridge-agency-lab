# Stage U1 (`aue_u1_unified_single`, r1) 実行・閉鎖記録（`dev`: `AUE_U1_FAIL`）

- **実施日**: 2026-12-15
- **仕様書**: `discussion/specs/S-AUE-U1-UNIFIED-SINGLE.md`（確定版 r1.2）
- **追補記帳**: `discussion/decisions-log.md` `#131`・`#132`（`claude-lab` 独立 I-R Round 2 `ACCEPT`）
- **凍結ファイル**: `experiments/freeze-aue-u1.txt`（4/4 OK、非変更保存）
- **実行帯**: `dev` = `73124101..73124132`（消費済み）、**`eval` = `73124201..73124232`（未開封保護）**
- **総合判定**: **`AUE_U1_FAIL`（r1 正式閉鎖）**
- **主張境界**: `phenomenal_claim = :not_certified` 固定。

---

## 1. 単体試験結果（`--mode unit`）
- `U1〜U5 ALL_UNIT_PASS`（`M4 median=2.0`, `U2b ORACLE 32/32, BLIND_HARVEST 0/32, RANDOM 0/32`, `U3 max_abs_error=9.99e-16`, `U3b high=1, low=3, offhigh=3, offlow=3`, `U4 blanket=0, FMA=0, SHA 3/3`）。

---

## 2. `dev`（`73124101..32`）全 11 群実測結果（所要 43 秒）

| 群 | 平均生存時間（歩） | 完走 (/32) | 平均 $\ln(\text{life})$ | Noisy TV 滞在率 |
|---|---:|---:|---:|---:|
| `UNIFIED` | **617.78** | **0** | 6.264 | 0.184 |
| `NO_CIRC_SAME_COST` | 884.84 | 0 | 6.645 | 0.277 |
| `NO_CIRC_FREE` | 1707.47 | 2 | 7.225 | 0.256 |
| `RISK_ONLY` | 658.22 | 0 | 6.332 | 0.038 |
| `NO_CIRC_RISK_ONLY` | 398.16 | 0 | 5.865 | 0.000 |
| `MEM_RESET` | 555.81 | 0 | 6.196 | 0.191 |
| `DECOUPLED_ROT90` | 598.59 | 0 | 6.223 | 0.191 |
| `DECOUPLED_YOKED` | 568.91 | 0 | 6.211 | 0.187 |
| `BEST_STATIC_SPLIT`（選定 $\rho = 0.6$） | 804.50 | 0 | 6.519 | 0.132 |
| `SIMPLE_BASELINE` | 398.31 | 0 | 5.503 | 0.000 |
| `CURIOSITY_ERR` | 486.00 | 0 | 6.186 | 0.508 |

- `BEST_STATIC_SPLIT` 格子平均寿命：`0.1→402.8`, `0.2→456.1`, `0.3→451.8`, `0.4→685.9`, `0.5→696.7`, **`0.6→804.5`**, `0.7→743.7`, `0.8→672.2`, `0.9→477.0`。
- 全 11 群終了後の `dev` 専用補助診断（`a.elapsed` 付き `NO_CIRC_SAME_COST`）で `AssertionError: mass > 0`（`aue_u1_core.jl:281`）が発生し異常終了。
- **事前予測との照合（外れもそのまま記録）**:
  - `U-G1`: 予測 `true` → 実測 `true`（的中）
  - `U-G2`: 予測 `false` → 実測 `false`（的中：`UNIFIED` が `NO_CIRC_SAME_COST / FREE`・`RISK_ONLY` に敗北）
  - `U-G3`: 予測 `true` → 実測 `false`（**外れ**：`UNIFIED` の休止窓往復死により `ROT90`/`YOKED` との差がほぼ消失）
  - `U-G4`: 予測 `false` → 実測 `false`（的中：`UNIFIED < BEST_STATIC_SPLIT`）
  - `U-G5`: 予測 `false` → 実測 `false`（的中：完走 `0/32`）
  - `U-G6`: 予測 `true` → 実測 `false`（**外れ**：`UNIFIED` TV 滞在率 `0.184 >= 0.10`、往復死ループによりプローブ間を往復）

---

## 3. 読取専用診断で確定した 3 件の純粋コード・計画器バグ（`seed = 73124101`）

1. **H=2 `stay()` 継続候補の `PROBE_N/S` 欠落による休止窓往復死ループ（主因）**:
   - `stay()` が 12 歩後の継続行動として `GO_L/GO_R` のみを評価し `PROBE_N/PROBE_S` を除外していたため、休止窓で `PROBE_N`（`d=0`）にいる `UNIFIED` は `I_epi(STAY) = 0`・`I_epi(PROBE_N, d=0) ≈ 0` となる一方、16 歩先の `PROBE_S`（`d=16`）は移動中に予兆窓へ近づくため `I_epi(PROBE_S) > 0` となり、休止窓 120 歩のあいだ南北プローブ間を往復し続けて餓死した。
   - 一方、位相周辺が一様 `1/180` に固定された `NO_CIRC_*` は距離差で `I_epi` が増加しないため `PROBE_N` に静止待機でき、`UNIFIED` を大きく上回った。なお `t=306` で一度波の立ち上がりを受信した後は、`UNIFIED` は 1 周期で位相誤差 `0` 歩（`p=0.85`）および構造源同定へ収束していた。
2. **`steer()` の自由惰走停止閾値 `< 0.5` のゼノン漸近バグ**:
   - 無限時間停止予測 `y + 3.5*vy` の閾値が `arrived` と同一の `< 0.5` だったため、`y = -3.4927`（`arrived = false`）へ指数漸近（`0.875^t`）して 60 歩以上セル外で停止し、予兆窓丸ごとを逃した（`t=140..180`）。
3. **`update!` の拠点ハード `0.0` 尤度による補助診断クラッシュ**:
   - `r_here > 0` / `shock` 時の逆拠点尤度が厳密 `0.0` であったため、`diagnostic=true`（単一位相集中）で `mass == 0` 崩壊を起こした。

---

## 4. 次手（最小改訂 r2 へ）
- 本フォルダ（`aue_u1_unified_single/`）と `freeze-aue-u1.txt` はこのまま永久保存・非変更とする。
- 世界定数・全 6 関門 U-G1〜U-G6 を一切緩和せず、上記 3 バグ修正のみを行う最小改訂 **Stage U1 r2（`experiments/aue_u1r2_unified_single/`、新規未使用 `dev` 帯 `73124301..32`、未開封 `eval` 帯 `73124201..32` 保護、`r3` 禁止）** を 3 系統確認のうえ実施する。
