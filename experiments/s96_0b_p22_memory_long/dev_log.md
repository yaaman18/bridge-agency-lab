# S96-0b Step 1 記録（`GS-PRECHECK` 合成種子 `969998` 1 回限り検証 — `VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`）

- **日時**: 2026-12-09
- **承認**: `decisions-log.md` `#104`（`S96-0b-1`〜`S96-0b-5`）
- **設計書**: `discussion/notes/D-S96-0b-MEMORY-ENV-REDESIGN.md`（r2.1, sha `632877b045958de1b14e1d890dc1b06af11d479437a1c38e63ff5ead3a61a28e`）
- **事前凍結**: `experiments/freeze-s96-0b-gs-precheck.txt`（6/6 OK、`--mode gs` 実行前に凍結）
- **出力**: `experiments/s96_0b_p22_memory_long/out/gs_precheck.out`（sha `09a955db4475795c2ac7acfbcfe0cb1da98bce9df8ba75b15224bb0dcc148acd`、実行時間 `83 s`）
- **総合判定**: **`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`**（`GS-INPLACE: PASS`［70/72 PASS］、Step 1 安全弁発動により **dev 予備 `969005..969008` および本番評価 `960001..960016` は一切未開封で温存**）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 確認した事実

### 1.1 凍結・単体・`GS-INPLACE`（70/72 PASS）
- 全 22 既存凍結（61/61 OK）＋`freeze-s96-0b-gs-precheck.txt`（6/6 OK）＝全 23 凍結 **67/67 `OK`**。
- `--mode unit`: `49/49 PASS`（`UNIT_PASS`, exit 0）。`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0。
- `REF_MEM_S4` 厳密整数表 13 項目・全 512 極値行動出力・18 通り基準線 46,080 評価・324 通り全方向列 99 回移動・`light` / `MEM_YOKED_SELF` 1 歩ずらし拒否すべて PASS。
- `GS-INPLACE`（合成 `969998`）: `in-place == deepcopy` 全ビット一致・2400-bit 移動/胞子決済ゼロ違反・腕順逆転一致・最大保存則誤差 **`4.673e-10 < 1e-9`** → **`GS-INPLACE: PASS`**。

### 1.2 `GS-PRECHECK`（合成種子 `969998`, `seg_dirs = NWNWE`, `S = spores paid`）
| 条件 | 胞子数 `S` | `10*S_mem >= 13*S` 判定 |
|---|---:|---|
| **`REF_MEM_S4_C8`** | **11** | 対象 |
| `NOMEM_idle_C6` | 14 | `110 >= 182` false |
| `NOMEM_brake_C6` | 14 | `110 >= 182` false |
| `NOMEM_E_C6` | 10 | `110 >= 130` false |
| `NOMEM_W_C6` | 9 | `110 >= 117` false |
| `NOMEM_S_C6` | 29 | `110 >= 377` false |
| `NOMEM_N_C6` | 27 | `110 >= 351` false |
| `NOMEM_NE_C6` / `NW` / `SE` / `SW` | 8 / 8 / 8 / 8 | `110 >= 104` true（4 通りとも斜め輪封鎖） |
| `NOMEM_intero_E_C6` | 13 | `110 >= 169` false |
| `NOMEM_intero_W_C6` | 13 | `110 >= 169` false |
| `NOMEM_intero_S_C6` | 32 | `110 >= 416` false |
| **`NOMEM_intero_N_C6`**（最良） | **41** | `110 >= 533` false |
| `NOMEM_intero_NE/NW/SE/SW` | 9 / 16 / 13 / 11 | false |
| （参考）`MEM_RESET_C8` | 11 | `REF_MEM_S4_C8` と完全同値 |
| （参考）`MEM_YOKED_SELF_C8` | 11 | 同上 |
| （参考）`NOCTL_C4` / `OFF_C8` / `W90_ZERO_C8` / `W90_ZERO_C6` | 6 / 5 / 5 / 3 | — |
| （参考）遮蔽なし `NOMASK_MEM_C8` / `NOMASK_REF_C6` | **195 / 197** | 通常環境非干渉は良好（99.0%） |

- **診断ログ（`REF_MEM_S4_C8`）**:
  - `seg_dirs = NWNWE`
  - 明期最終歩 `s = 39` の状態: **`h = (-1024, -1020, -1020, -1024)`**（第 1〜4 セグメントは第 0 暗期で死亡のため未到達）
  - 方向一致数: **`n_dir_match = 0/5`**（関門 `>= 3/5`・事前予測 `>= 4/5` を外した）
  - `dark_overshoot_count = 0`, `dark_ahead_steps = 1`, `dark_satiated_idle_steps = 24`（`MEM_RESET_C8` と完全同一）

---

## 2. 原因分析（推論・確定メカニズム）

1. **環境 `P22-OCCLUDE-LONG` 自体は狙い通り成功している**:
   - 無遮蔽上限 `NOMASK_REF_C6 = 197` に対し、暗期静止 `NOMEM_idle_C6 = 14`（**7.1%**：`S96-0` の 84.4% から劇的に低下）、斜め輪スキャン `NE..SW` はすべて **`8`**（完全封鎖）。
   - 第 0 セグメント方向 `N` を当てた `NOMEM_intero_N_C6` が **`41`**（`idle` の 2.93 倍）まで伸びており、多セグメント切替に記憶で追随できれば十分なヘッドルームが存在する。
2. **`REF_MEM_S4` 不通過の決定的原因（状態更新行の直交抑制による `-1024` 底打ち）**:
   - `REF_MEM_S4` の状態更新行 `r = 5 + d` は、自方向 `+128` に対し **他 3 視覚列すべてを `-128`** とした。
   - 一方 `s95_0_core.jl` の 4 セクタ相対平均視覚 `Int(a_k > am)` は、2 方向または 3 方向が同時に `1` になる歩が多い（2 方向 ON で `+128 - 128 = 0`、3 方向 ON で `+128 - 256 = -128`）。
   - その結果、明期 40 歩のあいだに **全 4 状態が負方向へ押しつぶされ `h = (-1024, -1020, -1020, -1024)` へ底打ち**し、暗期追尾閾値 `+256` に 1 軸も届かず `MEM_RESET_C8`（11 胞子）と同一挙動で第 0 暗期に餓死した。

---

## 3. 種子管理・非変更境界

- **今回消費（再利用禁止）**: 合成予備種子 **`969998`**（`GS-PRECHECK` で 1 回消費）
- **完全未開封温存（安全弁により保護）**:
  - dev 予備種子 **`969005..969008`**（1 粒も開封せず温存）
  - 本番評価種子 **`960001..960016`**（余白 `960017..960024`）
- **既存非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・全 22 既存凍結（61 件）・`s92_common/`・`s95_0..s95_3b/`・`s96_0_p22_memory/` すべて無傷。

---

## 4. 次手提案（反証条件つき・ユーザー判断待ち）

- **提案（`S96-0c`：状態更新行の対向軸のみ抑制版 `REF_MEM_S4_ORTH0`）**:
  - 環境 `P22-OCCLUDE-LONG` と器官表現 `CONT_LIN30_S4` の枠組みはそのまま活かし、閉形式参照解 `REF_MEM_S4` の状態更新行のみ「**対向軸のみ `-128`、直交 2 軸は `0`**」（例：`E` 行は `s_E: +128, s_W: -128, s_S: 0, s_N: 0, h_E: +255`）へ改訂する（これで 2 軸独立の純差動積分 `s_E - s_W`・`s_S - s_N` となり、2〜3 方向同時 ON でも正の純移動方向が底打ちしない）。
  - **反証条件**: 新規合成種子（例 `969997`）での事前凍結つき `GS-PRECHECK` において、なお `n_dir_match < 3/5` または 18 通り最良に `+30%` 届かない場合、単純な視覚積分ではパッチ進行方向を抽出できないと結論し、遠心コピー `prev_vel` または明期 2 時点差分設計へ切り替える。
