# S96-0f Step 1 `GS-PRECHECK` 実行記録（`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`）

- **実行日時**: 2026-12-12
- **承認 ID**: `decisions-log.md` `#108`（`S96-0f-1`〜`S96-0f-5`、`S96-0e` 不再開記帳済み；Step 1 不通過時は規律どおり即停止・Step 2 未実行）
- **設計確定書**: `discussion/notes/D-S96-0f-CUE-HOLD-PROBE.md`（r1.1, SHA-256 `bf76526b0d75179442b5e22f6f15e47f15c58e8e48198e3dd31b87c546926260`）
- **実装・凍結前 I レビュー履歴**:
  - 2026-12-11 `claude-lab`（`20261211-223103-code-medium.json`）：`s96_0f_core.jl`（135 行）実装後にセッション上限到達により安全中断。
  - 2026-12-12 `claude-lab` 再開実装（`discussion/.claude-turns/20261212-083505-code-medium.json`）：`s96_0f_core.jl:80` の `:reset` 時 `h_eval = H0` 修正＋`dev_check.jl` 差分仕上げ、**83/83 `UNIT_PASS`**、`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0、負対照 3 件検出。
  - `codex-lab` 凍結前独立 I-R Round 1（`discussion/.codex-turns/20261212-085518-medium.jsonl`）：`P1[ACC]`, `P2[ACC]`, `P3[CHG]` 1 件（`okz=false` 時にも `pr0` reset flip > 0 を `PROBE-NULL-REJECT` へ上げるよう `if okz` の前へ移動）。
  - `claude-lab` 最小修正（`discussion/.claude-turns/20261212-090235-code-low.json`）：`dev_check.jl` に `check_emem_null_before_d1` と 4 ケース単体テスト追加、**84/84 `UNIT_PASS`**、`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0。
  - `codex-lab` 凍結前独立 I-R Round 2（`discussion/.codex-turns/20261212-095743-low.jsonl`）：**`P1..P3 ALL ACC`**（厳密 4 行凍結承認）。
- **事前凍結**: `experiments/freeze-s96-0f-gs-precheck.txt`（厳密 4 行、全 27 凍結 **87/87 `OK`**）
  - `gs_precheck_predictions.toml`: `2f5bdfa7c8045f02a5eb7ef6a7feadab47cc467ebcc31c33361b282e7025cfdf`
  - `s96_0f_core.jl`: `105474322a49bd4b3be94f606e43f3142246510eed92252c6faa458e78134910`
  - `dev_check.jl`: `19b8001f34997e3688a5e6fae7a559e09b96728e048bdb4fb41ea1161d20c3c5`
  - `D-S96-0f-CUE-HOLD-PROBE.md`: `bf76526b0d75179442b5e22f6f15e47f15c58e8e48198e3dd31b87c546926260`
- **実行ログ**: `experiments/s96_0f_p22_cue_hold/out/gs_precheck.out`（SHA-256 `10068d56e6098ae0ac4505bb18263df2f19f7a760fd72239e1b4e4c1ce070679`、所要 109 s）
- **現象的主張**: `phenomenal_claim = :not_certified`（固定）

---

## 1. 判定サマリ（確認した事実）

- **単体検証（`--mode unit`）**: **84/84 `UNIT_PASS`**（exit 0；`sh formal/check.sh` exit 0、`sh core/check/run.sh` exit 0）。
- **整合性・物理検証（`GS-INPLACE`）**: **`GS-INPLACE: PASS`**（全 113 チェック中 110 PASS / 3 FAIL［性能関門 (1)(2)(4) のみ］）
  - 24 非変更ファイル・全 26 既存凍結 83/83・Step 1 厳密 4 行凍結 4/4（計 **87/87 `OK`**）。
  - 14 条件＋2 自己記憶ドナーで `in-place == deepcopy` 100% 全ビット一致（723 胞子・2,962 移動の 2400-bit 決済ゼロ違反、ドナー 3 回再起動含む全 1,000 歩 `donor_chain_ok` 成立）。
  - 最大保存則誤差 **`4.025e-10 < 1e-9`**。
  - `REF_MEM_S4_CUE2_C8`（`:live`）全 262 歩で毎歩反対称性 `h_W == -h_E && h_N == -h_S` 厳密成立（`PASS`）。
  - 通常無遮蔽環境での非劣性参照：`NOMASK_MEM_C8 = 191` vs `NOMASK_REF_C6 = 194`（98.5%、完走 1,000 歩、`S960bCore.run_p22_mem_episode!` と全フィールド一致）。
- **性能関門（`GS-PRECHECK` on 合成種子 `969994`, `trial_dirs = NESNSWEW`）**: **`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`**
  - **関門 (0) D1 先行関門 PASS**: `W90_ZERO_C8 = 8`（121 歩、初胞子 8 歩）、`W90_ZERO_C6 = 8`（122 歩、初胞子 8 歩）。
  - **関門 (1) FAIL**: `REF_MEM_S4_CUE2_C8 = 25` 胞子（262 歩で死亡）に対し、18 通り無記憶基準線中 6 本で `+30%` 未達：
    - 最良 `NOMEM_idle_C6 = 57`、`NOMEM_brake_C6 = 57`（1,000 歩完走）、`NOMEM_intero_S_C6 = 28`、`NOMEM_intero_N_C6 = 28`、`NOMEM_N_C6 = 22`、`NOMEM_S_C6 = 21`（他 12 本は `9..13`；参考 `MEM_RESET_C8 = 12`［150 歩死］、`MEM_YOKED_SELF_C8 = 33`［380 歩死］、`NOCTL_C4 = 7`、`OFF_C8 = 8`、`MUT1_C8 = 25`）。
  - **関門 (2) FAIL**: 明期末方向一致 **`n_dir_match = 1/8`**（関門 `>= 6/8`；`n_on_prev = 2`, `n_dir_match_given_on_prev = 1`）。
  - **関門 (3) `E_mem'` 帰無対照 PASS**: `MEM_RESET_C8`（`probe_mem_run_cue_hungry`, `:reset`）両軸 `flip = 0`（`x (0,0,0,0), y (1,0,0,1)`, `n_eligible = 1`, `n_live_match = 1/1`）。
  - **関門 (4) 暗期目標到達 FAIL**: `REF_MEM_S4_CUE2_C8 = 1/8`（関門 `>= 6/8`；ただし **`MEM_RESET_C8 = 0/8` を上回る史上初の暗期目標到達**を達成）。
  - **関門 (5) 本群 `E_mem'` 非退化 PASS**: `REF_MEM_S4_CUE2_C8`（`probe_mem_run_cue_hungry`）で `x (1,0,0,1), y (2,2,2,2)`、**`nflip x+y = 2 >= 1 && dsum x+y = 2 >= 1`**（`n_eligible = 2`, `n_live_match = 2/2`）。
- **同族再調整停止線（`META-STOP`, §1 P3.2）**:
  - `n_eligible_windows = 2`, `max_first_hungry_rel = 14 <= 48`, `min live h_at_first_hungry = 219 < 280` → **`not triggered`**（ただし下記の通り、失敗原因は単純な係数微調整で解決する単一軸保持時間ではなく、90° 転換時の直交軸残留再増幅＋明期 Cue の視覚誤差相殺にある）。
- **事前予測（`gs_precheck_predictions.toml`）との照合（結果を見て書き換えていない）**:
  - `gs_inplace = PASS`: **HIT**
  - `gs_precheck_d1_zero = PASS`: **HIT**
  - `gs_precheck_headroom_18 = PASS`: **MISS**
  - `gs_precheck_dir_match = PASS`: **MISS**
  - `gs_precheck_emem_null_zero = PASS`: **HIT**
  - `gs_precheck_dark_arrivals = PASS`: **MISS**
  - `gs_precheck_intact_emem = PASS`: **HIT**
  - `verdict = GS_PRECHECK_PASS`: **MISS**
  - 記述診断予測（**3/8 HIT**）：
    - `predicted_min_dir_match 6 vs 1` (**MISS**)
    - `predicted_min_dark_target_arrivals 6 vs 1` (**MISS**)
    - `predicted_max_reset_dark_arrivals 1 vs 0` (**HIT**)
    - `predicted_max_redeparture_count 0 vs 1` (**MISS**)
    - `predicted_max_dark_end_h_dk 275 vs 246` (**HIT**)
    - `predicted_max_first_hungry_rel 48 vs 14` (**HIT**)
    - `predicted_min_h_at_first_hungry 280 vs 219` (**MISS**)
    - `predicted_full_survival_steps 1000 vs 262` (**MISS**)

---

## 2. 追加診断と決定的原因（確認した事実＋推論）

### 試行別診断（`REF_MEM_S4_CUE2_C8`, `trial_dirs = NESNSWEW`, 262 歩で死亡）

| trial | `d_k` | `on_prev` | `vis_par` (`net`) | `one_sided` | `cue_delay` | `p_cue_arr` | 明期末 `h = (E, W, S, N)` | `dir_match` | `dark_arr` | `overshoot/redepart` | `harvest` | `dark_end_h` | `first_hungry_rel` | `live h_d` / `H0 replay` |
|---:|:---:|:---:|:---:|---:|---:|---:|:---:|:---:|---:|:---:|---:|---:|---:|:---:|
| 1 | `N` | `1` | `+16/-12 (+4)` | `4` | `0` | `+9` | **`(215,-215,-940,+940)`** | **`1`** | **`69`** | `1 / 1` | **`10`** | `246` | `13` (`s_h=69`) | `801` / `662` |
| 2 | `E` | `1` | `+13/-12 (+1)` | `4` | `2` | `-1` | `(263,-263,-578,+578)` | `0` | `-1` | `-1 / 0` | `3` | `—` | `14` (`s_h=190`) | `219` / `192` |
| 3..8 | — | — | 未到達 | — | — | — | 未到達 | `0` | — | — | — | — | — | — |

- 暗期 190 到達歩のうち `s_intero == 1` は `57/190` 歩、暗期非ゼロ指令は `33` 歩。

### 原因の完全特定（推論）

1. **時定数整合＋暗期初空腹歩 `E_mem'` 自体は試行 1 で完全実証された**:
   - 試行 1（`N`）で `first_hungry_rel = 13` 歩、`h_at_first_hungry = +801` により暗期目標 `P_target(1)` に**史上初到達**し、`dark harvest = 10` 胞子（vs `MEM_RESET = 2`）、本群 `E_mem'` 非退化も `2/2`（`nflip=2, dsum=2`）で完全通過した。
2. **試行 2（`E`, 90° 直交転換）で破綻した 2 つの構造的原因**:
   - **(原因 A) 試行 1 での `redepart = 1` と直交軸残留 `h_N` の再増幅**:
     - 試行 1 で `P_target(1)` 到達後、`w_self = 253` の記憶がまだ `>= 256` で残っていたため空腹時に 1 歩通り過ぎ（`overshoot = 1, redepart = 1`）、さらに暗期末に残留していた **`h_N = +246`** が試行 2 明期の位置ズレ視覚入力を拾って **`h_N = +578`** まで再増幅した。
   - **(原因 B) 明期 `P_cue` への追従による `vis_par` 相殺（`+13/-12, net = +1`）**:
     - `P_cue(2)` が 4 マス先に現れるため、エージェントが追いつく過程・斜め位置ズレにより `s_E` と `s_W` が同時 ON して打ち消し合い（`cue_start_delay = 2, p_cue_arrival = -1`）、`h_E` は明期末で `+263`（初空腹歩 `s_h = 190` で `219 < 256`）止まりになった。
     - 結果、試行 2 暗期空腹時に正しい方向 `E` の指令が消えた一方で、再増幅した直交軸 `N`（`h_N >= 256`）へ暴走して 262 歩で餓死した。
3. **副次所見（`NOMEM_idle_C6 / NOMEM_brake_C6 = 57`）**:
   - 種子 `969994` の方向列 `NESNSWEW` は `P_target` が `(12,12)` 付近へ何度も往復するため、暗期完全静止の `NOMEM_idle_C6 / NOMEM_brake_C6` が 1,000 歩完走し `57` 胞子を稼いだ（通常環境 `194` の 29% なので依然 3.4 倍のヘッドルームはあるが、`S96-0e` の `25` 胞子より高い）。また `MEM_YOKED_SELF_C8` もドナーとの偶然位相一致で `2/8` 到達・`33` 胞子を記録。

---

## 3. 種子保護・非変更境界・規律開示

- **消費済み（再利用厳禁）**: 合成種子 **`969994`**（および既消費 `969001..969004`, `969999`, `969998`, `969997`, `969996`, `969995` 等）。
- **完全未開封保護（安全弁発動により Step 2 未実行）**:
  - `experiments/freeze-s96-0f-dev.txt`：未作成。
  - dev 予備 4 種子：**`969005..969008`**（完全未開封）。
  - Phase 3 本番評価 16 種子：**`960001..960016`**（余白 `960017..960024`、完全未開封）。
- **非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・`formal/`・`experiments/s96_0b..s96_0e/` 全ファイル・全 27 凍結ファイル（**87/87 `OK`**）すべて無傷。
- **規律開示**: `/tmp` 残置ファイル 0 件、`git commit` / `git push` 未実施。
