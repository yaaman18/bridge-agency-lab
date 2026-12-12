# S96-0e Step 1 `GS-PRECHECK` 実行記録（`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`）

- **実行日時**: 2026-12-11
- **承認 ID**: `decisions-log.md` `#107`（`S96-0e-1`〜`S96-0e-5`、`S96-0d` 不再開記帳済み、ユーザー指示「stap2まで一気にやって」→「じゃあ承認する」；ただし Step 1 不通過時は規律どおり即停止・Step 2 未実行）
- **設計確定書**: `discussion/notes/D-S96-0e-DELAYED-CUE-MEMORY.md`（r1.2, SHA-256 `9ca7372b2daccd925fdfedf0b58008640ceb5566fb76081c4020e35c1439a765`）
- **実装・凍結前 I レビュー履歴**:
  - `claude-lab` 初回実装: `discussion/.claude-turns/20261211-212012-code-medium.json`（68/68 `UNIT_PASS`, `sh formal/check.sh` exit 0, `sh core/check/run.sh` exit 0）
  - `codex-lab` 凍結前独立 I-R Round 1: `discussion/.codex-turns/20261211-214543-medium.jsonl`（`P1[ACC]`, `P3[ACC]`, `P2[CHG]` 1 件［ドナー再起動時の通常歩 `rs_chain` 厳密化］）
  - `claude-lab` 最小修正: `discussion/.claude-turns/20261211-214930-code-medium.json`（`dev_check.jl` のみ修正、`donor_chain_ok` 追加、**69/69 `UNIT_PASS`**、`/tmp` 作成 0）
  - `codex-lab` 凍結前独立 I-R Round 2: `discussion/.codex-turns/20261211-215509-low.jsonl`（**`P1..P3 ALL ACC`**）
- **事前凍結**: `experiments/freeze-s96-0e-gs-precheck.txt`（厳密 6 行、全 26 凍結 **83/83 `OK`**）
  - `gs_precheck_predictions.toml`: `7e02ea9a80403c6bc0b228a1fc9f9fc4894df0e70a0a14a8d8d591052ed4edc9`
  - `s96_0e_core.jl`: `9281a0a16c5b47f9ef78f5b9328e864f4141a182d7f9e909b971a03b69159b46`
  - `dev_check.jl`: `06974512df4f2d28d54088141729f929e8e781c2f5744335a650b72a3d1ff5ef`
  - `port_mapping_contract_p22_delayed_cue.toml`: `99d3f711445126746eca68e00cf68b3b4ed2bb74238564dece92a162ead69f43`
  - `species_aue_2d_p22_mem_s4_delayed_cue.toml`: `b0aebf6110698dac8ea9026ee03b0af709325d8b30efa7424fb8c479bc2c30d1`
  - `D-S96-0e-DELAYED-CUE-MEMORY.md`: `9ca7372b2daccd925fdfedf0b58008640ceb5566fb76081c4020e35c1439a765`
- **実行ログ**: `experiments/s96_0e_p22_delayed_cue/out/gs_precheck.out`（SHA-256 `9f8aa7cf32f72b7a3bbd58a5331aae0df95639a52402a2477b0cb1c8cf075759`、所要 101 s）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 判定サマリ（確認した事実）

- **単体検証（`--mode unit`）**: **69/69 `UNIT_PASS`**（exit 0；独立再検証済み、`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0）。
- **整合性・物理検証（`GS-INPLACE`）**: **`GS-INPLACE: PASS`**（全 98 チェック中 94 PASS / 4 FAIL［性能関門 4 件のみ］）
  - 21 非変更ファイル＋2 新契約 TOML・全 25 既存凍結 77/77・Step 1 厳密 6 行凍結 6/6（計 **83/83 `OK`**）。
  - 14 条件＋2 自己記憶ドナーで `in-place == deepcopy` 100% 全ビット一致（616 胞子・2,596 移動の 2400-bit 決済ゼロ違反、ドナー 12 回再起動含む全 1,000 歩 `donor_chain_ok` 成立）。
  - 最大保存則誤差 **`5.357e-10 < 1e-9`**。
  - `REF_MEM_S4_CUE_C8`（`:live`）全 260 歩で毎歩反対称性 `h_W == -h_E && h_N == -h_S` 厳密成立（`PASS`）。
  - 通常無遮蔽環境での非劣性参照：`NOMASK_MEM_C8 = 191` vs `NOMASK_REF_C6 = 197`（97.0%、完走 1,000 歩、`S960bCore.run_p22_mem_episode!` と全フィールド一致）。
- **性能関門（`GS-PRECHECK` on 合成種子 `969995`, `trial_dirs = NWNESNSE`）**: **`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`**
  - **関門 (0) D1 先行関門 PASS**: `W90_ZERO_C8 = 8`（121 歩、初胞子 8 歩）、`W90_ZERO_C6 = 8`（122 歩、初胞子 8 歩）。
  - **関門 (1) FAIL**: `REF_MEM_S4_CUE_C8 = 21` 胞子（260 歩で死亡）に対し、18 通り無記憶基準線中 6 本で `+30%` 未達：
    - 最良 `NOMEM_intero_S_C6 = 31`、`NOMEM_intero_N_C6 = 27`、`NOMEM_idle_C6 = 25`、`NOMEM_brake_C6 = 25`、`NOMEM_N_C6 = 23`、`NOMEM_S_C6 = 20`（他 12 本は `9..13`；参考 `MEM_RESET_C8 = 12`［150 歩死］、`MEM_YOKED_SELF_C8 = 12`［150 歩死］、`NOCTL_C4 = 7`、`OFF_C8 = 8`）。
    - **重要**: 18 無記憶基準線の最良上限自体が `S96-0c (129)` / `S96-0d (102)` から **`31` 胞子（通常環境 197 の 15.7%）へ劇的に低下**した。
  - **関門 (2) FAIL**: 明期末方向一致 **`n_dir_match = 1/8`**（関門 `>= 6/8`；ただし前目標上にいた試行に限れば `n_dir_match_given_on_prev = 1/1`）。
  - **関門 (3) `E_mem'` 帰無対照 PASS**: `MEM_RESET_C8` 両軸 `flip = 0`。
  - **関門 (4) 暗期目標到達 FAIL**: `REF_MEM_S4_CUE_C8 = 0/8`（関門 `>= 6/8` かつ `> MEM_RESET_C8 = 0`）。
  - **関門 (5) 本群 `E_mem'` 非退化 FAIL**: `REF_MEM_S4_CUE_C8` で `x (1, 0, 0, 1)`, `y (2, 0, 0, 2)`（`nflip = 0, dsum = 0`）。
- **事前予測（`gs_precheck_predictions.toml`）との照合（結果を見て書き換えていない）**:
  - `gs_inplace = PASS`: **HIT**
  - `gs_precheck_d1_zero = PASS`: **HIT**
  - `gs_precheck_headroom_18 = PASS`: **MISS**
  - `gs_precheck_dir_match = PASS`: **MISS**
  - `gs_precheck_emem_null_zero = PASS`: **HIT**
  - `gs_precheck_dark_arrivals = PASS`: **MISS**
  - `gs_precheck_intact_emem = PASS`: **MISS**
  - `verdict = GS_PRECHECK_PASS`: **MISS**
  - 記述診断予測：`min_dir_match 6 vs 1`（**MISS**）、`min_dark_target_arrivals 6 vs 0`（**MISS**）、`max_reset_dark_arrivals 1 vs 0`（**HIT**）、`max_redeparture_count 0 vs 0`（**HIT**）、`max_dark_end_h_dk 100 vs 53`（**HIT**）。

---

## 2. 追加診断と決定的原因（確認した事実＋推論）

### 試行別診断（`REF_MEM_S4_CUE_C8`, `trial_dirs = NWNESNSE`, 260 歩で死亡）

| trial | `d_k` | `on_prev` | `vis_par` (`net`) | `one_sided` | `cue_delay` | `early_both` | `p_cue_arr` | 明期末 `h = (E, W, S, N)` | `dir_match` | `dark_arr` | `harvest` | `dark_end_h` |
|---:|:---:|:---:|:---:|---:|---:|---:|---:|:---:|:---:|---:|---:|---:|
| 1 | `N` | `1` | `+16/-12 (+4)` | `4` | `0` | `2` | `+9` | **`(177, -177, -848, +848)`** | **`1`** | `-1` | `5` | `53` |
| 2 | `W` | `0` | `+14/-10 (+4)` | `6` | `0` | `0` | `+11` | `(-591, +591, -602, +602)` | `0` | `-1` | `1` | `—` |
| 3..8 | — | — | 未到達 | — | — | — | — | 未到達 | `0` | — | — | — |

- 暗期 188 到達歩のうち **`s_intero == 1` は `102/188` 歩（＝`86` 歩は満腹 `s_intero == 0`）**、一方 **暗期非ゼロ指令は合計わずか `14` 歩**。

### 原因の完全特定（推論）

1. **環境設計 `P22-DELAYED-CUE` 自体は狙いどおり機能した**:
   - 全 18 無記憶基準線の最良を **`31` 胞子**（`W90_ZERO = 8`, `MEM_RESET = 12`, `MEM_YOKED_SELF = 12`）まで圧縮し、通常環境 `197` に対し **6 倍超のヘッドルーム** を創出した。
   - 試行 1 の明期 Cue で `cue_start_delay = 0`, `p_cue_arrival = +9`, **`h_N = +848`**（`dir_match = 1`）が綺麗に立ち上がり、暗期末には `53`（`<< 256`）へ綺麗にクリアされた。
2. **暗期目標未到達（`0/8`）の単一原因＝「`P_cue` 上での満腹持続時間（~40〜45 歩）が、`w_self = 250` の保持寿命（`848 -> <256` まで 49 歩）を食い潰した」**:
   - 16 歩静止した `P_cue(1)` の 3×3 パッチ＋拡散ハローに `A` が厚く溜まったため、`s = 56` のパッチ離脱後も約 40〜45 歩にわたり `s_intero == 0`（満腹静止）が続いた（裏付け：`MEM_RESET_C8` も `P_cue(1)` で 94 歩生存し暗期胞子を 2 個産出、`W90_ZERO_C8` もホーム離脱後 81 歩生存）。
   - その結果、`s_intero` がようやく `1`（空腹）に転じた暗期歩 ~44 の時点で、`w_self = 250` により減衰した `h_N` は `>= 256` の残り寿命が約 4〜5 歩しか残っておらず、**7 マス先の `P_target(1)` にわずか 2〜3 マス届かずに途中停止した**（ただしハローには届いて `dark harvest = 5` vs `MEM_RESET = 2`、生存 260 歩 vs 150 歩と明確な差をつけた）。
3. **関門 (5) `E_mem'` の `nflip = 0` の単一原因**:
   - `probe_segments_cue` が暗期先頭歩 `s0 = 56` の `s_intero(56)` で評価したため、満腹 `s_intero(56) == 0` では行動行の厳密ゲートにより全方策が `(0, 0)` を返し必然的に `flip = 0` になった（暗期で初めて空腹 `s_intero == 1` になる歩で評価すべきだった）。

---

## 3. 種子保護・非変更境界・規律開示

- **消費済み（再利用厳禁）**: 合成種子 **`969995`**（および既消費 `969001..969004`, `969999`, `969998`, `969997`, `969996` 等）。
- **完全未開封保護（安全弁発動により Step 2 未実行）**:
  - `experiments/freeze-s96-0e-dev.txt`：未作成。
  - dev 予備 4 種子：**`969005..969008`**（完全未開封）。
  - Phase 3 本番評価 16 種子：**`960001..960016`**（余白 `960017..960024`、完全未開封）。
- **非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`experiments/s96_0b..s96_0d/` 全ファイル・全 26 凍結ファイル（**83/83 `OK`**）すべて無傷。
- **規律開示**: `claude-lab` 自身は `/tmp` ファイルを作成・削除せず（初回実装で `formal/check.sh` が 120 秒超過により実行環境のバックグラウンドタスクログを自動生成した旨のみ申告）。
