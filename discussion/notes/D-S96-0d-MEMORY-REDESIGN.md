# D-S96-0d-MEMORY-REDESIGN（r2.1・3 者合意確定版）: `S96-0d` — 明期高速度移動環境 `P22-OCCLUDE-FASTLIGHT`（`T_MOVE_LIGHT = 2` / `T_MOVE_DARK = 10`）× `CONT_LIN30_S4`・`REF_MEM_S4_ORTH0` 無変更継承

- **実験 ID**: `S96-0d`（Phase 3 第 1 実験入口・`S96-0c` Step 1 `GS_PRECHECK_FAIL [STOP_REDESIGN]`［診断類型 (b) `type_b_par_integration_shortfall`］を受けた環境速度比再設計）
- **改訂履歴**:
  - **r0**（2026-12-11、`neon-lab` 初稿：§0 問い＋候補 A1 / A2-a1 / A2-a2 / A3 中立比較）
  - **r1**（2026-12-11、Round 1 全指摘統合：`claude-lab`［`.claude-turns/20261211-191845-medium.json`］・`codex-lab`［`.codex-turns/20261211-191845-medium.jsonl`］）
  - **r2**（2026-12-11、Round 2 軽微 4 指摘統合：`claude-lab`［`.claude-turns/20261211-192336-low.json`: P1 REVISE(軽)/P2 ACCEPT/P3 REVISE(軽)/P4 ACCEPT］・`codex-lab`［`.codex-turns/20261211-192336-low.jsonl`: P1 ACCEPT/P2 REVISE/P3 ACCEPT/P4 ACCEPT］、**BLOCK 0**）
  - **r2.1**（2026-12-11、Round 3 最終合意確定：`claude-lab`［`.claude-turns/20261211-192608-low.json`］・`codex-lab`［`.codex-turns/20261211-192607-low.jsonl`］の両者が **`P1〜P4 ALL ACCEPT`（`BLOCK 0`・`REVISE 0`）**。`claude-lab` 条件つき P4/P3 提案に従い、凍結対象 `gs_precheck_predictions.toml` のコメントへ反証条件を一字一句複写すること、および `969996` 照合コマンド・出力件数を本書および凍結対象 `gs_precheck_predictions.toml` へ記録することを明記［`freeze-s96-0d-gs-precheck.txt` 本体は `shasum -a 256 -c` 厳密 6 行を維持］）
- **状態**: **3 者 D-round 3 往復完全合意確定（ユーザー承認 `#106` 待ち・未凍結・未実装・未コミット）**
- **絶対非変更境界**: `~/bridge-protocol/`・`core/`・`rust/`・既存 `formal/*.lean`・全 24 既存凍結ファイル（71 件、`freeze-s96-0c-gs-precheck.txt` 含む）・`experiments/s92_common/`・`experiments/s95_0..s95_3b/`・`experiments/s96_0_p22_memory/`・`experiments/s96_0b_p22_memory_long/`・`experiments/s96_0c_p22_memory_orth0/` 全ファイル・既消費種子（`969001..969004`, `969999`, `969998`, `969997` 等）・未使用主列種子は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §0 問い（確定した物理的事実・制約・却下記録）

- **確定した事実**:
  - `S96-0`（暗期 80 歩・移動 4 マス）：静止無記憶が通常上限の 84.4% を稼ぎヘッドルーム不足。
  - `S96-0b`（`P22-OCCLUDE-LONG` 明 40 / 暗 160・`T_MOVE = 10`）：環境ヘッドルームは成立したが、状態更新行の直交 `-128` により全 4 状態が `-1024` 底打ち。
  - `S96-0c`（同環境・直交 `0` 版 `REF_MEM_S4_ORTH0`）：直交漏れゼロ（`orth_dual_ge_256 = 0`）・毎歩反対称性 545/545 歩成立の一方、エージェント（1 マス/歩）がパッチ（1 マス/10 歩）上で高速追従ホバリングするため明期 40 歩の視覚積算が `19 vs 20 (-1)`, `19 vs 24 (-5)`, `14 vs 12 (+2)` と相殺され、類型 (b) `type_b_par_integration_shortfall`（`n_dir_match = 0/5`, `par_pos = 0/425`）で不通過。
  - 一方、同実行で暗期空腹ゲート追従を行う `NOMEM_intero_S_C6` が 129 胞子を稼いだ事実は、暗期 `T_MOVE_DARK = 10` 下での `s_intero == 1` ゲート追従自体は機能し得ることを示唆する（ただし `969997` 単独の結果であり新環境での実測を要する）。
- **却下した候補（Round 1 3 者合意）**:
  - **A1（遠心性コピー `prev_move` 追加）**: S/N ≈ 1/10・飽和ラチェット・暗期自己帰還ラッチ（偽記憶）・パラメータ 90→126 増により **却下（BLOCK）**。
  - **A2-a1（短明期フラッシュ＋遠方出現）**: 静止源への 5 歩追いつき・反転歩数不足・エージェント位置依存配置の物理的ズル懸念により **却下**。
  - **A3（現行環境維持・参照解変更）**: パッチ真上往復の相対視覚積算が 0 へ潰れるため `D3` 到達見込みなく **却下**。
  - **`T_MOVE_LIGHT = 1`**: エージェントと同速で 1 マス遅れ挽回不能・24×24 周回（40 マス＞24 マス）の残留 `A` 干渉・`W_ZERO` 即餓死リスクにより **却下**。

---

## §1 確定設計詳細（P1〜P4）

### P1. 新環境 `P22-OCCLUDE-FASTLIGHT` と無変更器官継承
- **新規隔離フォルダ**: `experiments/s96_0d_p22_memory_fastlight/`
- **環境改訂（実在する `A` の供給位置の移動周期のみ変更、器官入力・物理法則 `core/matter.jl`・2400-bit 決済は一切不変）**:
  - 新設契約 2 TOML（既存 `s96_0b` 契約は 1 バイト非変更、新契約へ整合リンク）：
    1. `experiments/s96_0d_p22_memory_fastlight/port_mapping_contract_p22_occ_fastlight.toml`（schema `aue_2d_port_mapping_p22_occ_fastlight_v1`, `derived_from_mapping = "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml"`）
    2. `experiments/s96_0d_p22_memory_fastlight/species_aue_2d_p22_mem_s4_fastlight.toml`（`species_id = "AUE-2D-Spatial-P22-MoveConserved-MemS4-FastLight"`, `mapping_spec_hash` = 上記新契約 SHA-256、器官・予算・休眠・ポート定義は `S96-0b` と完全同一）
  - **環境スケジュール `P22-OCCLUDE-FASTLIGHT`**:
    - `T_GEN = 1000`, `N_SEG = 5`, `T_SEG = 200`, `T_ON = 40`, `T_OFF = 160`、`light(s) = (s % 200) < 40 ? 1 : 0`、`sum(light) = 200`, `sum(dark) = 800`。
    - `INIT_OFFSET_P22 = 1`（`S95-3` 継承、ステップ 0 に初期中心から `d_0` 方向へ 1 マス）。
    - **5 セグメント方向抽選規則（`S96-0b` 継承・連続同方向禁止）**: `d_0 ∈ {1..4}` 一様、各 `k ∈ 1..4` で `d_k ∈ {1..4} \ {d_{k-1}}`（必ず `d_k != d_{k-1}`、タグ `"S96-0d:patch_dir"` / ドナー `"S96-0d:donor_patch_dir"`）。
    - **ステップ頭パッチ移動条件（`s >= 1`）**:
      - 明期（`light(s) == 1`）：**`s % 2 == 0`**（`T_MOVE_LIGHT = 2`、2 歩に 1 マス）で `d[div(s, 200) + 1]` 方向へ 1 マス移動。
        - seg 0 明期（`s = 2, 4, ..., 38`）：**`19` 回**（明期単体 19 マス `< 24`、周回なし）。
        - seg 1..4 明期（`s = 200k, 200k+2, ..., 200k+38`）：各 **`20` 回**（明期単体 20 マス `< 24`、周回なし；境界 `s = 200, 400, 600, 800` は新方向 `d_k != d_{k-1}` で移動）。
      - 暗期（`light(s) == 0`）：**`s % 10 == 0`**（`T_MOVE_DARK = 10`、10 歩に 1 マス）で `d[div(s, 200) + 1]` 方向へ 1 マス移動。
        - 各暗期（`s = 200k+40, 200k+50, ..., 200k+190`）：各 **`16` 回**。
      - **全 1,000 歩合計移動回数**: 明期 `19 + 20×4 = 99` 回 ＋ 暗期 `16×5 = 80` 回 ＝ **厳密 `179` 回**。
      - **周回射程の明記**: 「周回なし」は明期単体（19〜20 マス `< 24`）かつ隣接セグメント連続同方向なし（`d_k != d_{k-1}`）の性質である。同一セグメント通算（明 19〜20 ＋暗 16 ＝ 35〜36 マス）は 160 歩の暗期をかけてトーラス周回する（暗期は `T_MOVE_DARK = 10` のため明期残留 `A` は既に減衰済み）。セグメント内および境界跨ぎ累積移動は診断で開示する。
    - **物理的狙い**: エージェント速度 `1.0` マス/歩に対し明期パッチ速度 `0.5` マス/歩（臨界比 1:2）とすることで、追い越し逆行ホバリングを構造的に抑制し、明期 40 歩で正味片側視覚（`vis_par_pos >> vis_par_neg`）を物理的に生み出す（環境がエージェント位置を参照するズルはゼロ）。
  - **独立ハッシュタグ（11 タグ完全分離）**:
    - 新環境のため全 11 タグを **`"S96-0d:*"`**（`S96-0d:patch_dir`, `S96-0d:donor_patch_dir`, `S96-0d:yoked_k`, `S96-0d:mut_act_gate/row/val`, `S96-0d:mut_mem_gate/row/val`, `S96-0d:pick`, `S96-0d:reeval_pick`）へ独立配線する（`S96-0b/0c` とタグ衝突ゼロ）。
  - **無変更コア継承と起動時照合**:
    - `experiments/s96_0c_p22_memory_orth0/s96_0c_core.jl`（内部で `s96_0b_core.jl` → `s95_3a_core.jl` → `s95_3_core.jl` 等を無変更 `include`）を 1 バイト非変更のまま `include` する。
    - 起動時照合で **18 非変更ファイル**（`S96-0c` の 17 ファイル＋`s96_0c_core.jl` sha `75212add...`）＋新設契約 2 TOML＋**全 24 既存凍結（71/71 `OK`）** を機械検証する。

### P2. 器官 `CONT_LIN30_S4`・参照解 `REF_MEM_S4_ORTH0` の厳密整数仕様（無変更継承）
- **器官契約**: `CONT_LIN30_S4`（`Int16 q8`, `h_t ∈ [-1024..+1024]^4`, `H0 = (0,0,0,0)`, 90 パラメータ, `n_cost = 8`, 行動 5 行＋記憶 4 行独立 1 行変異 `p_mut = 1/4`）を完全無変更継承。
- **閉形式参照解**: **`REF_MEM_S4_ORTH0`**（40 非ゼロ重み、`s96_0c_core.jl` 完全無変更継承）：
  - 状態更新 4 行（`r = 5+d`）：`W[5+d, d] = +128`, `W[5+d, opp(d)] = -128`, 直交 2 軸 `0`, 自己保持 **`W[5+d, 6+d] = +255`**。
  - 行動出力 5 行（`o = 1..4`）：`W[d, d] = +1024`, 他 3 視覚 `-128`, `W[d, 5] = +192`, `W[d, 6] = -224`, `W[d, 6+d] = +32`, 行 5 全 `0`。
- **厳密丸め順・判定規則（`s96_0b_core.jl:312-327` 固定）**:
  - Exact `Int64` 和：`u_r = sum_{j=1..6} 256 * W[r, j] * x6[j] + sum_{m=1..4} W[r, 6+m] * h_prev[m]`
  - 行動判定（`div` なし直接判定）：`o ∈ 1..4: Int(u_o >= 0)`（同点 `0` は `1`）、`o == 5: Int(u_5 > 0)`（同点 `0` は `0`）。
    - 暗期空腹（`vis = 0, s_intero = 1`）：`u_d = -8192 + 32 * h_d` → 厳密境界 **`h_d = 255 ⇒ u_d = -32 < 0 (0)`、`h_d = 256 ⇒ u_d = 0 >= 0 (1)`**。
  - 状態更新：`h_next_d = Int16(clamp(div(u_{5+d}, 256), -1024, 1024))`（Julia 0 方向切捨て；`eval_lin90_s4_ref` の `fld` 補正と全ビット一致）。
- **Julia 厳密検算表（`w_self = +255`, `div` 0 方向切捨て、機械検算確認済み）**:
  - **暗期 160 歩減衰（`v = 0`）**:
    - `1024 → 490`（暗期 160 歩末でも `490 >= 256`、`+234` 余裕；**初めて `256` を切るのは暗期 278 歩目 `255`** → 160 歩暗期では全歩駆動可能、失速ゼロ！）
    - `768 → 362 (>= 256)`、`512 → 224 (< 256)`
  - **前セグメント逆向き暗期末 `-490` からの反転（片側 `+128/歩`）**:
    - `step 3 = -101`, **`step 4 = +27`（符号反転）**, `step 5 = +154`, **`step 6 = +281`（`>= 256` 閾値到達）**, **`step 12 = +1024`（完全飽和）**。
  - **理論最悪 `-1024` からの反転（片側 `+128/歩`）**:
    - `step 5 = -368`, **`step 8 = +19`（符号反転）**, **`step 10 = +273`（`>= 256` 閾値到達）**, `step 16 = +1023`, **`step 17 = +1024`（飽和）**。
  - **`0` からの立ち上げ（`+128/歩`）**: `step 2 = +255`, **`step 3 = +382 (>= 256)`**, **`step 9 = +1024`（飽和）**。
  - **反対称性不変量**: 任意入力列の全歩で `h_W === -h_E && h_N === -h_S` 厳密保存（`--mode gs` / `--mode dev` 毎歩表明）。

### P3. `GS-PRECHECK`・`D0..D3` 関門と追加診断（緩和ゼロ＋強化）
- **Step 1（事前凍結 `experiments/freeze-s96-0d-gs-precheck.txt`［厳密 6 行］→ 合成種子 `969996` 1 回限り `--mode gs`）**:
  - **厳密 6 行凍結（新規 6 ファイル、重複なし）**:
    1. `experiments/s96_0d_p22_memory_fastlight/gs_precheck_predictions.toml`
    2. `experiments/s96_0d_p22_memory_fastlight/s96_0d_core.jl`
    3. `experiments/s96_0d_p22_memory_fastlight/dev_check.jl`
    4. `experiments/s96_0d_p22_memory_fastlight/port_mapping_contract_p22_occ_fastlight.toml`
    5. `experiments/s96_0d_p22_memory_fastlight/species_aue_2d_p22_mem_s4_fastlight.toml`
    6. `discussion/notes/D-S96-0d-MEMORY-REDESIGN.md`
  - **通過条件（すべて AND 必須、緩和ゼロ＋`D1` 先行関門強化）**:
    1. 新規 6 行凍結＋18 非変更ファイル＋全 24 既存凍結 71/71＋全単体/境界/2 軸独立/移動回数 179 回検証＋`GS-INPLACE`（`in-place == deepcopy` 全ビット一致・2400-bit 決済ゼロ違反・毎歩反対称性表明・保存則 `< 1e-9`）の全通過。
    2. **`D1` 先行関門（新規強化）**: 合成 `969996` 上で **`W90_ZERO_C8 >= 1 && W90_ZERO_C6 >= 1`**（`T_MOVE_LIGHT = 2` により `W_ZERO` が Gen 0 餓死する場合はここで即停止）。
    3. **18 通り無記憶 `+30%` 関門**: `REF_MEM_S4_ORTH0_C8 > 0` かつ 18 通り無記憶基準線すべてに対し **`10 * S_mem >= 13 * S_ctrl`**。
    4. **明期末方向一致関門**: **`n_dir_match >= 3/5`**。
    5. **`E_mem'` 帰無厳密拒否（新規明文化）**: 帰無対照 `MEM_RESET_C8` で `E_mem'` の `flip > 0` が 1 件でも出たら即エラー停止（プローブ棄却）。
  - **追加診断（判定外の記述開示・事前予測も `gs_precheck_predictions.toml` へ凍結）**:
    - `S96-0c` 拡張診断（セグメント別 `vis_par_pos/neg`, `net_par`, `net_perp`, `h_end`, `dir_match`, `orth_dual_ge_256`, 暗期指令 5 分類, 不通過 4 類型 `(a)〜(d)`）を完全継承。
    - 新規診断 5 項目および事前予測を追加（すべて `gs_precheck_predictions.toml` へ事前記録・凍結）：
      1. セグメント別 **片側視覚割合** `one_sided_pos_frac = count(s_{d_k}==1 && s_{opp}==0) / 40`・**初視認時刻**・**最長連続片側入力長**・**`h_{d_k} >= 256` 到達時刻**。
      2. **明期末強度帯の事前予測**: **`predicted_min_h_dk_ge_768_segments = 3`**（`h_{d_k} >= 768` なら 160 歩暗期末で `>= 362 >= 256` を維持；反証条件：明期末 `h_{d_k} < 768` が 3 セグメント以上なら P2 の暗期余裕 `+234` は成り立たない）。
      3. **暗期移動比** `dark_move_ratio = dark_agent_moves / dark_patch_moves`（到達暗期歩の合計）および **セグメント内／境界跨ぎ累積移動量**。
      4. **新環境無遮蔽 `NOMASK_FASTLIGHT_REF_C6` の 5 セグメント別明期 `net_par`**（事前予測 **`predicted_nomask_fastlight_net_par_ge10_segments = 3`**；類型 (b) 再発時の環境 vs 器官切り分け診断。通常 P2-2 無遮蔽 `NOMASK_P22_MEM_C8` vs `NOMASK_P22_REF_C6` の非干渉チェックも従来どおり両方維持）。
      5. `W90_ZERO_C8` / `W90_ZERO_C6` の生存歩数・初胞子ステップ。
  - **不通過時の安全停止と反証射程**:
    - いずれか不通過なら **`VERDICT: GS_PRECHECK_FAIL [STOP_REDESIGN]`** として **dev 予備 `969005..969008`・本番評価 `960001..960016` を 1 粒も開封せず即停止**。
    - もし `W90_ZERO` 餓死（`D1` 先行不通過）なら `T_MOVE_LIGHT = 3` または初期滞留（`INIT_OFFSET = 0` 等）への再設計、もし `net_par` がなお不足なら予備案（幅広帯状パッチ等）または環境課題転換へ進む。
    - 判定は合成 `969996` 上の `REF_MEM_S4_ORTH0` に限定され、既消費 `969998/969997` との種子差交絡を明記する。
- **Step 2（Step 1 通過時のみ：`experiments/freeze-s96-0d-dev.txt`［厳密 6 行］凍結 → dev 予備 4 種子 `969005..969008` 1 回限り `--mode dev`）**:
  - `D0..D3` 関門は `S96-0b/0c` と完全同一（緩和ゼロ：`D1` 4/4 非空、`D2` 18 通り合計最良 $b^*$ ＆ 種子別最良 $M_i$ AND で `+30% ∧ 4/4` 全勝、4 対照 `4/4` 全勝、通常 P2-2 無遮蔽非干渉 `90%`、`D3` `G_dev = 24` 短世代進化＋`P22_MEM_RESET_MUT` 比較＋`E_mem'` 帰無 `flip == 0` 厳密表明）。

### P4. 種子割当と非変更境界
- **消費済み（再利用厳禁）**: `S96-0`（dev `969001..969004`, 合成 `969999`）・`S96-0b`（合成 `969998`）・`S96-0c`（合成 `969997`）および過去全消費種子。
- **`S96-0d` 割当（以下の機械照合コマンドにより単語一致の消費記録 0 件を確定済み；同コマンドと件数を凍結対象 `gs_precheck_predictions.toml` へも記録する）**:
  - 作業木照合 1：`rg -lw -g '!.git' -g '!.claude-turns' -g '!.codex-turns' -g '!target' -g '!node_modules' '969996' .` → 2 件（`discussion/HANDOFF-20261210.md:73`, 本書；消費記録 **0 件**）
  - 作業木照合 2：`grep -rnlw --exclude-dir=.git --exclude-dir=.claude-turns --exclude-dir=.codex-turns --exclude-dir=target --exclude-dir=node_modules "969996" .` → 上記同一 2 件（消費記録 **0 件**）
  - Git 全履歴照合：`git log -G '(^|[^0-9])969996([^0-9]|$)' --oneline` → **0 件**（`git log -S 969996` でヒットした初期 S1〜S49 3 コミットは浮動小数点桁の部分一致のみ）
  - Step 1 合成先行検算（`--mode gs`）：新規未使用合成予備 **`969996`**
  - Step 2 dev 健全性確認（`--mode dev`, Step 1 通過時のみ開封）：温存済み dev 予備 **`969005..969008`**
  - Phase 3 本番評価（dev `PROCEED_SPEC`＋本試験仕様 S-R・凍結後のみ開封）：**`960001..960016`**（余白 `960017..960024`）
  - `--mode unit` は `include` 時含めエピソード起動 0・全種子引数を拒否（負の対照テストで機械確認）。

---

## §2 承認票（Round 2 合意後にユーザー承認 `#106` を仰ぐ 5 項目）
- **`S96-0d-1`**: 新環境 `P22-OCCLUDE-FASTLIGHT`（明 40 `T_MOVE_LIGHT = 2`・暗 160 `T_MOVE_DARK = 10`・移動計 179 回［seg 0 明 19, seg 1..4 明 20, 各暗 16］・`INIT_OFFSET = 1`・新設契約 2 TOML・独立 11 タグ `"S96-0d:*"`）と `s96_0c_core.jl`（器官 `CONT_LIN30_S4` 90 パラメータ＆`REF_MEM_S4_ORTH0`）の完全無変更継承（18 非変更ファイル＋全 24 既存凍結 71/71 検証）
- **`S96-0d-2`**: `REF_MEM_S4_ORTH0`（`w_self = +255`・Julia 0 方向切捨て・暗期 160 歩減衰 `1024→490`［**277 歩目まで `>= 256`、278 歩目で `255`**］・`-490` 反転 4/6/12 歩・`-1024` 反転 8/10/17 歩・行動 `u_d = -8192 + 32*h_d >= 0` 境界 `255→0/256→1`）の厳密整数仕様継承と、新規診断 5 項目（片側視覚割合/初視認/最長連続/到達時刻・明期末 `h_{d_k} >= 768` 予測帯・暗期移動比＆累積移動・新環境無遮蔽 `net_par` 切り分け・`W_ZERO` 生存）の開示
- **`S96-0d-3`**: 緩和ゼロ＋強化の `GS-PRECHECK`（`D1` 先行関門 `W90_ZERO_C8 >= 1 && W90_ZERO_C6 >= 1` 追加・18 通り `+30%`・`n_dir_match >= 3/5`・`E_mem'` 帰無 `flip == 0` 厳密表明）および `D0..D3` 関門
- **`S96-0d-4`**: 2 段厳密 6 行凍結・保護手順（`--mode unit`［エピソード起動 0・全種子拒否］通過 → `experiments/freeze-s96-0d-gs-precheck.txt` 厳密 6 行事前凍結 → 合成 `969996` `--mode gs` 1 回限り → 通過時のみ `experiments/freeze-s96-0d-dev.txt` 厳密 6 行凍結 → dev 予備 `969005..969008` 1 回限り；不通過時は即停止）
- **`S96-0d-5`**: 新規種子割当（合成 `969996` / dev `969005..969008` / 本番評価 `960001..960016` 未開封温存、`decisions-log.md` に「`S96-0c` 不再開」記帳）、絶対非変更境界、`phenomenal_claim = :not_certified` 固定

---

## §3 判断点記録
- `〔判断点 O-S96-0d-1〕` 選んだもの：A2-a2（`P22-OCCLUDE-FASTLIGHT`, `T_MOVE_LIGHT = 2`, `T_MOVE_DARK = 10` × 器官 `CONT_LIN30_S4`・`REF_MEM_S4_ORTH0` 無変更継承） ／ 捨てた案と理由：A1（遠心性コピー：S/N≈1/10・飽和ラチェット・暗期自己帰還ラッチ・126 パラメータ増）、A2-a1（短明期遠方出現：追いつき・反転不足・位置参照ズル懸念）、A3（現行維持：正味視覚相殺で `D3` 不可）、`T_MOVE_LIGHT = 1`（同速挽回不能・24×24 周回干渉・`W_ZERO` 餓死） ／ 確信度：中（`GS-PRECHECK` で `D1`・`net_par`・暗期追従を事前凍結実測し、不通過時は即撤退） ／ 他 2 者の立場：**合意**（Round 3 両者 `P1〜P4 ALL ACCEPT`, `BLOCK 0`, `REVISE 0`）
