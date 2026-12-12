# S96-0d Step 1 `GS-PRECHECK` 実行記録（`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`）

- **実行日時**: 2026-12-11
- **承認 ID**: `decisions-log.md` `#106`（`S96-0d-1`〜`S96-0d-5`、`S96-0c` 不再開記帳済み、ユーザー指示「どんどん進めていいよ」；ただし Step 1 不通過時は規律どおり即停止・Step 2 未実行）
- **設計確定書**: `discussion/notes/D-S96-0d-MEMORY-REDESIGN.md`（r2.1, SHA-256 `339c170662548dc44ccd745fcff184319dce39709ca1cef0cb12e8dd815d3a42`）
- **実装・凍結前 I レビュー履歴**:
  - `claude-lab` 初回実装: `discussion/.claude-turns/20261211-193428-code-medium.json`（70/70 `UNIT_PASS`, `sh formal/check.sh` exit 0, `sh core/check/run.sh` exit 0）
  - `codex-lab` 凍結前独立 I-R Round 1: `discussion/.codex-turns/20261211-195613-medium.jsonl`（`P1[ACC]`, `P2[CHG]×2`［終盤例外時の `try` 完走ガード・`okz` 短絡順］, `P3[ACC/CHG]`［`run_dev` の `try` 完走ガード］）
  - `claude-lab` 最小修正: `discussion/.claude-turns/20261211-200426-code-medium.json`（`dev_check.jl` のみ修正、**71/71 `UNIT_PASS`**）
  - `codex-lab` 凍結前独立 I-R Round 2: `discussion/.codex-turns/20261211-200955-low.jsonl`（**`P1..P3 ALL ACC`**）
- **事前凍結**: `experiments/freeze-s96-0d-gs-precheck.txt`（厳密 6 行、全 25 凍結 **77/77 `OK`**）
  - `gs_precheck_predictions.toml`: `2ef9eeb97f031f08b853aae6b805953746289b10037736f5c2af83c772de7d74`
  - `s96_0d_core.jl`: `9545a5ff2edf09a5ced9ac17ac9f51cd888a2af681705a8cad1998dd94920fe8`
  - `dev_check.jl`: `afc0c53dd29cdbbb71f1a7f7d29ca3c3d0326299591740f7c465ef36ff1223da`
  - `port_mapping_contract_p22_occ_fastlight.toml`: `a3cf603cbb74e15ec03c657fe9111af158a6cdda5d8a60718897dc626715d1a1`
  - `species_aue_2d_p22_mem_s4_fastlight.toml`: `e145889b5258259818b3b5f561ac4f43a81429795e5e03a678e25968ecffafde`
  - `D-S96-0d-MEMORY-REDESIGN.md`: `339c170662548dc44ccd745fcff184319dce39709ca1cef0cb12e8dd815d3a42`
- **実行ログ**: `experiments/s96_0d_p22_memory_fastlight/out/gs_precheck.out`（SHA-256 `9eb0af308c44db3b1e5098815fb4382bc7796fa7d9e5dcefa6f3ec21a0fa8da9`、所要 98 s）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 判定サマリ（確認した事実）

- **単体検証（`--mode unit`）**: **71/71 `UNIT_PASS`**（exit 0；独立再検証済み、`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0）。
- **整合性・物理検証（`GS-INPLACE`）**: **`GS-INPLACE: PASS`**（全 98 チェック中 96 PASS / 2 FAIL［性能関門 2 件のみ］）
  - 18 非変更ファイル＋2 新契約 TOML・全 24 既存凍結 71/71・Step 1 厳密 6 行凍結 6/6（計 **77/77 `OK`**）。
  - 15 条件＋2 自己記憶ドナーで `in-place == deepcopy` 100% 全ビット一致（843 胞子・3,044 移動の 2400-bit 決済ゼロ違反）。
  - 最大保存則誤差 **`5.030e-10 < 1e-9`**。
  - `REF_MEM_S4_ORTH0_C8`（`:live`）全 271 歩で毎歩反対称性 `h_W == -h_E && h_N == -h_S` 厳密成立（`PASS`）。
  - 通常無遮蔽環境での非劣性参照：`NOMASK_MEM_C8 = 190` vs `NOMASK_REF_C6 = 195`（97.4%、完走 1,000 歩）。
- **性能関門（`GS-PRECHECK` on 合成種子 `969996`, `seg_dirs = SNENS`）**: **`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`**
  - **関門 (0) D1 先行関門 PASS**: `W90_ZERO_C8 = 42`（482 歩生存、初胞子 71 歩）、`W90_ZERO_C6 = 48`（463 歩生存、初胞子 67 歩）。
  - **関門 (1) FAIL**: `REF_MEM_S4_ORTH0_C8 = 21` 胞子（271 歩で死亡）に対し、18 通り無記憶基準線中 4 本で `+30%` 未達：
    - `NOMEM_intero_S_C6 = 102`（最良、210 < 1326）
    - `NOMEM_S_C6 = 74`（210 < 962）
    - `NOMEM_intero_N_C6 = 67`（210 < 871）
    - `NOMEM_N_C6 = 40`（210 < 520）
    - （その他 14 基準線は 4〜6 胞子；参考：`MEM_RESET_C8 = 5`［115 歩死］、`MEM_YOKED_SELF_C8 = 3`［86 歩死］、`NOMEM_idle_C6 = 5`、`NOMEM_brake_C6 = 5`、`NOCTL_C4 = 50`［493 歩］、`OFF_C8 = 42`［482 歩］、`NOMASK_FASTLIGHT_REF_C6 = 132`［1,000 歩完走］）
  - **関門 (2) FAIL**: 明期末方向一致 **`n_dir_match = 1/5`**（関門 `>= 3/5`）。
  - **関門 (3) `E_mem'` 帰無対照 PASS**: `MEM_RESET_C8` 軌跡上で `x flip = 0`, `y flip = 0`（`PROBE-NULL-REJECT` 非発火）。
- **事前予測（`gs_precheck_predictions.toml`）との照合（結果を見て書き換えていない）**:
  - `gs_inplace = PASS`: **HIT**
  - `gs_precheck_d1_zero = PASS`: **HIT**
  - `gs_precheck_headroom_18 = PASS`: **MISS**
  - `gs_precheck_dir_match = PASS`: **MISS**
  - `gs_precheck_emem_null_zero = PASS`: **HIT**
  - `verdict = GS_PRECHECK_PASS`: **MISS**
  - 記述診断事前予測：
    - `predicted_min_dir_match = 3` vs 実測 `1`: **MISS**
    - `predicted_net_par_pos_segments = 4` vs 実測 `1`: **MISS**
    - `predicted_orth_dual_max = 2` vs 実測 `0`: **HIT**
    - `predicted_min_h_dk_ge_768_segments = 3` vs 実測 `1`: **MISS**
    - `predicted_nomask_fastlight_net_par_ge10_segments = 3` vs 実測 `1`: **MISS**

---

## 2. 追加診断と決定的原因（確認した事実＋推論）

### セグメント別診断（`REF_MEM_S4_ORTH0_C8`, `seg_dirs = SNENS`, 271 歩で死亡）

| seg | `d_k` | `vis_par_pos` | `vis_par_neg` | `net_par` | `one_sided` | `first_seen` | `h>=256` | 明期末 `h = (E, W, S, N)` | `dir_match` | `h_end>=768` | 累積 `(dx, dy)` |
|---:|:---:|---:|---:|---:|---:|---:|---:|:---:|:---:|:---:|:---:|
| 1 | `S` | 37 | 28 | **`+9`** | `11/40 (0.275)` | `+1` | `+5` | **`(0, 0, +1004, -1004)`** | **`1`** | **`1`** | `(0, +35)` |
| 2 | `N` | 31 | 38 | **`-7`** | `2/40 (0.050)` | `+9` | `-1` | `(442, -442, 660, -660)` | `0` | `0` | `(0, -1)` |
| 3 | `E` | — | — | — | 未到達 | — | — | 未到達 | `0` | — | `(36, -1)` |
| 4 | `N` | — | — | — | 未到達 | — | — | 未到達 | `0` | — | `(36, -37)` |
| 5 | `S` | — | — | — | 未到達 | — | — | 未到達 | `0` | — | `(36, -1)` |

- 暗期 191 到達歩の指令内訳：`diag = 17`, **`par_pos = 30`**, `par_neg = 0`, `perp_only = 0`, `zero = 144`（`dark_move_ratio = 47 / 20 = 2.35`）。
- 暗期 1（歩 40..199）のパッチ移動に対する再接触遅延：`s 40: hungry+8 recontact+9`, `s 50: +2/+3`, `s 60: +1/+2`, `s 70: +3/+4`, `s 80: +6/+7`, `s 90: +1/+2`、`dark-end h_S = +480`（理論値 `~490` と整合）。
- 無遮蔽参照 **`NOMASK_FASTLIGHT_REF_C6`**（1,000 歩完走・132 胞子・496 移動）の明期 40 歩 `net_par`：**`[10, 2, 1, 3, 1]`**（`>= 10` は **1/5 セグメントのみ**）。
- 記述診断分類：`type_d_undetermined`（到達セグメント数 `< 3` のため）。

### 物理メカニズムの切り分け（推論）

1. **第 1 セグメント（`S`）では記憶駆動の暗期追尾が史上初めて完全成立した**:
   - 明期 1 で `h_S = +1004` が立ち上がり（`dir_match = 1`）、160 歩の全暗期を通じてパッチを追い続け（`dark-end h_S = +480`, `par_pos = 30`, `par_neg = 0`）、無記憶対照 `MEM_RESET_C8`（5 胞子・115 歩死）・`MEM_YOKED_SELF_C8`（3 胞子・86 歩死）・`NOMEM_idle_C6`（5 胞子）を大きく引き離して第 2 セグメントへ生還した。
2. **しかし第 2 セグメント以降で相対視覚 `net_par` が本質的に崩壊することを、`NOMASK_FASTLIGHT_REF_C6` の結果が一意に証明した**:
   - 無遮蔽で 1,000 歩完走する参照追尾器 `NOMASK_FASTLIGHT_REF_C6` でさえ、明期 40 歩の正味視覚差 `net_par` は第 1 セグメント（初期オフセット `INIT_OFFSET = 1` あり）のみ `+10` で、**第 2〜5 セグメントは `+2, +1, +3, +1`** に落ち込んだ。
   - 理由：`T_MOVE_LIGHT = 2`（速度比 2:1）でもエージェントは依然パッチより 2 倍速いため、一度パッチに追いつくと明期の大半でパッチ上に重なって **`s_{d_k} = 1` と `s_{opp} = 1` が同時 ON** となり（seg 1 でも 37 vs 28、seg 2 では 31 vs 38）、さらに個体形状・胞子放出・前後振動により相対誤差 `s_{d_k} - s_{opp}` の平均が 0 近傍へ潰れる。
   - 特に第 2 セグメント（反転方向 `N`）では、前セグメントの残留 `h_S = +480` と初期位置関係（`first_seen = +9` で冒頭 9 歩 `s_S = 1, s_N = 0` を浴びた）が重なり `net_par = -7` となって **`h_S` が反転せず `+660` に留まり、`h_E = +442` と合わせて暗期 2 に南東斜め離脱（`diag = 17`）して 271 歩で餓死**した。
3. **副次要因（24 マストーラス周回と軸固定基準線）**:
   - `T_MOVE_LIGHT = 2` の 1 セグメント 35〜36 移動が 24 マストーラスを周回し、`SNENS` の反転で第 2 セグメント末に `cum (dx, dy) = (0, -1)` と原点へ回帰するため、静止 `W90_ZERO_C8 = 42`・`NOCTL_C4 = 50`・軸固定 `NOMEM_intero_S_C6 = 102` が大きな副次収量を得た。
4. **反証射程の明記**:
   - 本判定は合成種子 `969996` 上の `REF_MEM_S4_ORTH0` に厳密限定される。`S96-0b`（`969998`）・`S96-0c`（`969997`）とは種子差の交絡がある。

---

## 3. 種子保護・非変更境界・規律開示

- **消費済み（再利用厳禁）**: 合成種子 **`969996`**（および既消費 `969001..969004`, `969999`, `969998`, `969997` 等）。
- **完全未開封保護（安全弁発動により Step 2 未実行）**:
  - `experiments/freeze-s96-0d-dev.txt`：未作成。
  - dev 予備 4 種子：**`969005..969008`**（完全未開封）。
  - Phase 3 本番評価 16 種子：**`960001..960016`**（余白 `960017..960024`、完全未開封）。
- **非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`experiments/s96_0b_p22_memory_long/`・`experiments/s96_0c_p22_memory_orth0/` 全ファイル・全 25 凍結ファイル（**77/77 `OK`**）すべて無傷。
- **規律逸脱の誠実開示**: `claude-lab` 修正ターン（`.claude-turns/20261211-200426-code-medium.json`）中、単体テスト出力を一時ファイル `/tmp/ignore_none` へ書き出した旨の申告あり（削除禁止規律に従い未削除のまま残置；削除可否はユーザー判断に委ねる）。
