# S96-0c Step 1 `GS-PRECHECK` 実行記録（`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`）

- **実行日時**: 2026-12-11
- **承認 ID**: `decisions-log.md` `#105`（`S96-0c-1`〜`S96-0c-5`、`S96-0b` 不再開記帳済み、ユーザー指示「step2まで一気にやってくれ」；ただし Step 1 不通過時は規律どおり即停止・Step 2 未実行）
- **設計確定書**: `discussion/notes/D-S96-0c-ORTH0-REFMEM.md`（r1.1, SHA-256 `5c3af73f5b04e30eb0886a0e643bb8a5f1ba8ad8b98f9fee6a30bd127e49074e`）
- **事前凍結**: `experiments/freeze-s96-0c-gs-precheck.txt`（厳密 4 行、全 24 凍結 **71/71 `OK`**）
  - `gs_precheck_predictions.toml`: `9caddc5fffebbfbc24ae90867f3f13f83b766462d80058d59c1c9f2b2480530c`
  - `s96_0c_core.jl`: `75212add823c146e91741670217cb59be7d357b386cb4d53f61b333b134076bd`
  - `dev_check.jl`: `a4730fa0cbbd0555bccb127bf3f2f71de0c1857a2a7b9416a5c7d03ce5e0f80a`
  - `D-S96-0c-ORTH0-REFMEM.md`: `5c3af73f5b04e30eb0886a0e643bb8a5f1ba8ad8b98f9fee6a30bd127e49074e`
- **実行ログ**: `experiments/s96_0c_p22_memory_orth0/out/gs_precheck.out`（SHA-256 `fab44b79528a189b30a53b3e3233a7f2ca1fbd86ffb29b5c78c69f9798e19daf`、所要 89 s）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 判定サマリ（確認した事実）
- **単体検証（`--mode unit`）**: **61/61 `UNIT_PASS`**（exit 0；`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0）。
- **整合性・物理検証（`GS-INPLACE`）**: **`GS-INPLACE: PASS`**（85 項目中 83 PASS / 2 FAIL［性能関門 2 件のみ］）
  - 17 非変更ファイル・全 23 既存凍結 67/67・Step 1 厳密 4 行凍結 4/4（計 **71/71 `OK`**）。
  - 14 条件＋2 自己記憶ドナーで `in-place == deepcopy` 100% 全ビット一致（894 胞子・2,972 移動の 2400-bit 決済ゼロ違反）。
  - 最大保存則誤差 **`5.359e-10 < 1e-9`**。
  - `REF_MEM_S4_ORTH0_C8`（`:live`）全 545 歩で毎歩反対称性 `h_W == -h_E && h_N == -h_S` 厳密成立（`PASS`）。
  - 通常無遮蔽環境での非劣性参照：`NOMASK_MEM_C8 = 194` vs `NOMASK_REF_C6 = 195`（99.5%、完走 1,000 歩）。
- **性能関門（`GS-PRECHECK` on 合成種子 `969997`, `seg_dirs = SNENS`）**: **`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`**
  - **関門 (1) FAIL**: `REF_MEM_S4_ORTH0_C8 = 57` 胞子（545 歩で死亡）に対し、18 通り無記憶基準線中 5 本で `+30%` 未達：
    - `NOMEM_intero_S_C6 = 129`（最良、570 < 1677）
    - `NOMEM_intero_N_C6 = 78`（570 < 1014）
    - `NOMEM_S_C6 = 50`（570 < 650）
    - `NOMEM_N_C6 = 46`（570 < 598）
    - `NOMEM_intero_NW_C6 = 46`（570 < 598）
    - （参考：`NOMEM_idle_C6 = 28`, `MEM_RESET_C8 = 41`, `MEM_YOKED_SELF_C8 = 53`, `NOCTL_C4 = 45`, `OFF_C8 = 28`）
  - **関門 (2) FAIL**: 明期末方向一致 **`n_dir_match = 0/5`**（関門 `>= 3/5`）。
- **事前予測（`gs_precheck_predictions.toml`）との照合（結果を見て書き換えていない）**:
  - `gs_inplace = PASS`: **HIT**
  - `gs_precheck_headroom_18 = PASS`: **MISS**
  - `gs_precheck_dir_match = PASS`: **MISS**
  - `verdict = GS_PRECHECK_PASS`: **MISS**
  - 診断事前予測：`predicted_min_dir_match = 3` vs 実測 `0`（**MISS**）、`predicted_net_par_pos_segments = 3` vs 実測 `1`（**MISS**）、`predicted_orth_dual_max = 2` vs 実測 `0`（**HIT**）。

---

## 2. 追加診断と決定的原因（類型 (b) `type_b_par_integration_shortfall`）

`REF_MEM_S4_ORTH0_C8`（`seg_dirs = SNENS`、到達セグメント 3/5、545 歩で死亡）の明期 40 歩視覚積算と明期末状態：

| seg | `d_k` | `vis_par_pos` | `vis_par_neg` | `net_par` | `net_perp` | 明期末 `h = (E, W, S, N)` | `dir_match` | `orth_dual_ge_256` |
|---:|:---:|---:|---:|---:|---:|:---:|:---:|:---:|
| 1 | `S` | 19 | 20 | **`-1`** | `0` | `(7, -7, -129, 129)` | `0` | `0` |
| 2 | `N` | 19 | 24 | **`-5`** | `1` | `(127, -127, 429, -429)` | `0` | `0` |
| 3 | `E` | 14 | 12 | **`+2`** | `-14` | `(253, -253, -1016, 1016)` | `0` | `0` |
| 4 | `N` | — | — | — | — | 未到達 | `0` | — |
| 5 | `S` | — | — | — | — | 未到達 | `0` | — |

- 暗期 425 到達歩の指令内訳：`diag = 0`, **`par_pos = 0`**, `par_neg = 17`, `perp_only = 55`, `zero = 353`（暗期正方向追従コマンドが **1 歩も出なかった**）。
- **記述診断分類**: **`type_b_par_integration_shortfall`（進行方向積分不足）**。
- **物理メカニズム（推論）**:
  - `P22-OCCLUDE-LONG` では餌パッチが 10 歩に 1 マス（明期 40 歩で 3〜4 マス）移動するのに対し、エージェントは 1 歩で 1 マス移動できる（10 倍速い）。
  - 明期中、エージェントは視覚閉ループ追従によりパッチ中心の周囲へ素早く貼り付いて前後ホバリング（振動）するため、相対誤差である視覚入力 `vis_par_pos` と `vis_par_neg` がほぼ相殺され（`19 vs 20`, `19 vs 24`, `14 vs 12`）、**相対視覚 `vis(t)` の単純漏れ積分ではパッチ進行方向 $d_k$ の正味信号が消える（定常追従誤差 $\approx 0$ の帰結）**。
  - 直交漏れ（`orth_dual_ge_256 = 0`）ではなく進行軸信号そのものの消失が原因であることが、事前設定の 4 類型診断で一意に切り分けられた。
- **反証射程と交絡の明記**:
  - 本判定は **合成種子 `969997` 上の当該参照解 `REF_MEM_S4_ORTH0`** に厳密限定される。`S96-0b` は既消費 `969998`（再利用禁止）での結果であるため、改訂効果と環境／種子差（例：`969997` は `SNENS` で `S`/`N` が計 4 セグメントを占め `NOMEM_intero_S_C6 = 129` が有利）の交絡がある。`net_par` は入力順・減衰・飽和を捨てる集計量であり、分類は記述診断補助にとどまる。

---

## 3. 種子保護・非変更境界・規律開示
- **消費済み（再利用厳禁）**: 合成種子 **`969997`**（および既消費 `969001..969004`, `969999`, `969998` 等）。
- **完全未開封保護（安全弁発動により Step 2 未実行）**:
  - `experiments/freeze-s96-0c-dev.txt`：未作成。
  - dev 予備 4 種子：**`969005..969008`**（完全未開封）。
  - Phase 3 本番評価 16 種子：**`960001..960016`**（余白 `960017..960024`、完全未開封）。
- **非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`experiments/s96_0b_p22_memory_long/` 全ファイル・全 23 既存凍結 67 件＋Step 1 凍結 4 件（**71/71 `OK`**）すべて無傷。
- **規律逸脱の誠実開示**: `claude-lab` 実行ターン（`.claude-turns/20261211-184756-code-medium.json`）中、作業過程で一時ファイル `/tmp/s96c_unit.log` を 1 回作成し自ら削除した旨の申告あり（現在残存なし。ファイル削除禁止規律への接触として記録）。
