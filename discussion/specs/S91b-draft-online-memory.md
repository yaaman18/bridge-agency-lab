# S91b 仕様（r2）: L5 `(β)` 第 2 段 — オンライン学習器 `TabL(FGT)`＋`[memory]` の実身体 `OneLife` 閉ループ統合

- **改訂履歴**:
  - **r1**（2026-11-29、`neon-lab` 起草）: S91B-1〜S91B-5 承認（`decisions-log.md` #92、`discussion/notes/D-S91B-ONLINE-LEARNER-MEM.md` r3）に基づき初版起草。
  - **r2**（2026-11-29、並列 S-R Round 1 `claude-lab` P1–P7［`.claude-turns/20261129-081755-medium.json`］・`codex-lab` P1–P10［`.codex-turns/20261129-081755-medium.jsonl`］全反映）:
    1. **逐次ポート飽和再現（claude P3 / codex P4）**: `sat1`/`sat2`（`over > 0.0`）の読み取り専用再現をコピー済み 1 つの一時 `Port` 上で `k=1 → k=2` 逐次 `port_take!` / `port_give!(over)` へ修正し、`GB-M4` にポート枯渇＋`over_1 > 0` 波及および `pool == 50*U` 対 `over > 0` 両イベントビット直接検証を追加。
    2. **P4 ガード厳密整数式・順序・生比率統一（claude P4 / codex P5）**: 評価順を「① シフト検証ガード → ② 飽和ガード」に全箇所統一、`p_pre`/`p_post` は事前分布なしの生比率 `n1 / n`、飽和ガードは厳密整数式 **`10 * n_sat <= n_valid_c0`**、飽和判定対象歩は「歩頭で生存しており `_live` を実行した歩（身体が空になる代謝死実行歩を含む）」と明記、行為記号を本番一致 `a_t === a_draw === a_exec` へ統一。
    3. **`NC-M9` 生産経路リーク検証（claude P5 / codex P7）**: `GB-M6` に (i) 同一 `(life, tab_old, k, a_t, Y_t)`・空 vs 非空 `M` による本番 Phase 1 `step_species_pre_settle` の `mid_state.pred` `pred_bytes` ビット一致検査、(ii) `C > 0` 軌道ログ `(k, a_t, Y_t)` からの独立 `TabL` 再構築全プレフィックス一致検査を追加し、`NC-M9` はアダプタ Phase 1 側（`inject_m_to_k_leak`）で注入して `GB-M6` 失敗を強制。
    4. **`ops_pred` 5 成分検証＆`pred_bytes` 独立 LE 検証（codex P2）**: `GB-M1` に 5 成分（`ctx_key=16`, `predict=24`, `pi_u4=8`［ゼロ分岐 `2`］, `draw=5`, `update=272`, 合計 `325`）厳密アサートと、全 264 要素＋`lam` 異値 `TabL` の独立 LE 2,121 バイト照合を追加。
    5. **`p_OFF = p_f32[a_t]` 厳密束縛・決定論的集計・非有限値停止（codex P6）**: `Float64` 中間値 `p_base64` と `Float32` 値 `p_f32` を明確に分離し、E3 の `p_OFF` を `Y_t` 観測前保存の `p_f32[a_t]` に固定、種子昇順・歩昇順の左結合 `Float64` 集計と非有限値即時エラー停止を規定。
    6. **E1(a) の各有限容量個別ペア量子化（codex P8）**: §6 と `predictions.toml` で、有効 `(C, C0_B8)` ペアラン上で **各有限容量 `C ∈ {1, 2, 130}` ごとに個別に** R1 書込合計 `>= 1` かつ累計検証済実維持費 `> 0.0` を要求するよう統一。
    7. **7 ファイル SHA 照合・死亡歩定義明確化（claude P6, P7）**: `neg_controls.out` の SHA-256 対象を新規 4 ファイル＋無変更参照 3 ファイル（`bed_mem.jl`, `mem_core.jl`, `core/one_life.jl`）の計 7 ファイルへ拡充し、`GB-M1` の代謝死実行歩（歩頭生存・`_live` で `body_post == ∅`・次歩歩頭で吸収死検出）を明文化。
- **依拠する決定・仕様**:
  - ユーザー承認票 **S91B-1〜S91B-5**（2026-11-29、`discussion/user-decisions.md`, `discussion/decisions-log.md` #92、`discussion/notes/D-S91B-ONLINE-LEARNER-MEM.md` r3）。
  - 先行 S91a 仕様・結果: `discussion/specs/S91a-draft-aue-memory.md`（r3、`experiments/s91_aue_memory/bed_mem.jl`, sha `ea1655664630d955f1616055d4eadb7ee8b0c4e552722832008986606c32451a`）、`discussion/notes/S91a-results.md`。
  - 紙上記憶型仕様: `discussion/specs/L2L-TRM-draft-memory-type.md`（r7、#90）、`experiments/s90_l2l_trm/mem_core.jl`（sha `e09341e7dfd0e8c93d935c754f169b061c5a592ecf9886b9000a8d75f4d07a08`）。
  - 既存オンライン学習器正本: `experiments/s72_open/s72.jl:13,96-116`、`experiments/c0r_dev/lib.jl:29-30`、`experiments/s87_contents/contents.jl:12-15`（`TabL(FGT)`：`LAMBDA = 1 - 1/2000`, `ALPHA_R1 = 1.0`, `LO = 1/200`, `HI = 199/200`）。
- **絶対非変更境界（J3・2 ライン分離厳守）**:
  - 以下は 1 バイトも変更しない: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、`experiments/aue_seam/`、`experiments/onestep/`、`experiments/s90_l2l_trm/`、`experiments/s91_aue_memory/`（`bed_mem.jl` と `mem_core.jl` を無変更 `include` するのみ）、S64〜S69 凍結資産、未使用主列種子（`1600–1617`, `2860–2899`）。
  - 新規コード・出力はすべて隔離ディレクトリ **`experiments/s91b_online_memory/`** に置く。
  - 最良容量 $C$ の採択禁止（#89）、`phenomenal_claim = :not_certified` 固定、R1 / `R-MID` / `K-UNIQ-CLEAR` / D1 規則の無断変更禁止。
  - **分岐マイルストーン（`discussion/notes/D-BRANCH-STRATEGY.md`）**: 本実験 S91b の完了により **地点 1（早期分岐チェックポイント）** に到達するため、結果報告時に必ずユーザーへ分岐可否を通知する。

---

## §0 問いの分離・用語・対象集団

- **問うこと**:
  1. 無変更 `bed_mem.jl`（独立 2 相スナップショット・種語彙 0）＋無変更 `mem_core.jl`＋無変更 `core/one_life.jl` 上に、文脈依存のオンライン学習器 **`TabL(FGT)`（技能層 $K$）** と固定バイト記憶 **`[memory]`（断片層 $M$）** の二層閉ループを接続したとき、既存 4 シーム回帰・`GB-M0`〜`GB-M6`・負の対照 `NC-M1`〜`NC-M9`（計 14 件）をすべて通過するか。
  2. 独立新規種子 `910201..910248`（48 種子、4 環境 × 12 種子 × 5 容量 = 240 ラン）上で、遅い減衰の技能層 `TabL(FGT)`（半減期 ≈ 1,386 選択歩）に速い 1 歩上書き・実維持費淘汰の断片層 `[memory]` を重ねたとき、(a) 枯渇環境（`env_depl`）での物理的維持費負荷、(b) 世界側持続ラン長切替環境（`env_dwell`）での **時間スケール補完（time-scale complement）**、(c) 定常・対称入替環境（`env_stat`, `env_rev`）での干渉／アンカリング有無および閉ループ行為分岐がどう現れるか。
- **問わないこと・主張射程の限定**:
  - **時間スケール補完限定（S91B-1）**: `TabL` と `[memory]`（特に `C130`）は同一の 130 `(ctx_key, a)` 空間を共有するため、本実験は「遅い減衰技能層に対する速い時間スケール補完」を記述するものであり、抽象的エピソード記憶一般の証明を主張しない。
  - **U-SP1a 射程限定（S91B-2）**: `TabL`（264 `Float64`）は #89・r7 §1.1.2 の二層分離に基づく固定身体側の技能器であり、全 5 容量で完全同一（`λ` 減衰のみ・`K_win` リセットなし・追加実引落なし）。U-SP1a 実維持費検証の主張射程は断片層 `[memory]` 増分（`C0` 対 `C > 0` 差分）に厳密限定し、`TabL` 自体の絶対維持費適格性は主張しない。
  - S64 C0・S66–S68（J3 維持）、最良容量 $C$ 採択（#89）、軸 1・軸 2、Rust 配備、`phenomenal_claim`。
- **行為記号規約**: 本番経路（`route_det == false`）では選択歩の抽選行為・実行パッチ・記録行為は常に同一であり、本仕様では **`a_t === a_draw === a_exec`** として `a_t` に統一する（`route_det == true` 負対照 `NC-M5` のみ `a_exec != a_draw` を意図的に発生させる）。
- **対象集団**:
  - 生成器: 種子 `seed ∈ 910201..910248` から `onelife_birth(seed, LawL2)` → `BO_CUR` 800 歩育成（無変更 `onelife_step`）→ 決定論的 `rand_u64_stream(seed, 4000)`（`Mulberry(seed + 100_000)` 混合 2 語）。
  - 変動条件: 4 環境（`env_stat`, `env_rev`, `env_depl`, `env_dwell`）× 5 容量（`{C0_B8, C0_B9, C1, C2, C130}`）。同一種子内で 5 容量をペア比較する。
  - 固定条件: `OneLife{LawL2}` 法則（`U=0.02, MCOST=0.004, KC=0.002, :bin3, idle_first=true, core_gate=true, sed_fade=false`）、`TabL(FGT)`（`λ = 1 - 1/2000, α = 1.0, clip [1/200, 199/200]`）、`[memory]`（`K_mem = 0.002, N_max = 576, ops_per_step = 6_000_000`）、`STEPS = 4000`。
  - 一般化の範囲: 本対象集団（4 環境 × 12 種子・`OneLife{LawL2}`＋`TabL(FGT)`＋`[memory]`）に限る。

---

## §1 構成ファイル（`experiments/s91b_online_memory/` のみ）

1. `species_aue_a_tabl_mem.toml`（新規）: S91b 用種仕様（`species_id = "AUE-A-OneLife-L2-tabl-mem"`, `allowed_organ_types = ["L2_circuit_bin3_tabl_fgt_mem"]`、`mapping_spec_hash` 刻印、`[budget]`・`[memory]` は S91a と完全同一の `ops_per_step = 6_000_000`, `ops_per_hour = 2_160_000_000`, `upkeep_rate_per_slot = 0.002`, `max_body_cells = 576`）。
2. `adapter_aue_a_tabl_mem.jl`（新規、module `AdapterAUEATabLMem`）: 無変更 `experiments/s91_aue_memory/bed_mem.jl`・無変更 `experiments/s90_l2l_trm/mem_core.jl`・無変更 `core/one_life.jl` を `include` し、`OneLife{LawL2}`＋`TabL(FGT)`＋`[memory]` を接続する 2 相決済アダプタ。
3. `s91b_run.jl`（新規）:
   - `smoke`: 凍結照合・全関門（4-seam 回帰＋`GB-M0`〜`GB-M6`）のみを実行し `out/smoke.out` へ保存。本走り指標・E1–E3 は一切出力しない。**本番種子 `910201..910248` に対する本環境駆動は `smoke`・単体試験・自己検証を通じて 1 歩も実行しない**（`GB-M0` の `BO_CUR` 800 歩初期生存確認のみ実行し、関門フィクスチャは専用テスト種子 `919201..919210` のみを使用する）。
   - `run`: 凍結 2 行厳密照合＋`out/neg_controls.out` の **7 ファイル SHA 照合**＋全関門通過後にのみ 4 環境 × 5 容量（240 ラン）を実行し、全 20 セル表・P4 ガード・E1–E3 判定を `out/s91b.out` へ保存。
4. `neg_controls.jl`（新規）: `NC-M1`〜`NC-M9`（計 **14 ケース**）を実行し、新規 4 ファイル（`adapter_aue_a_tabl_mem.jl`, `s91b_run.jl`, `neg_controls.jl`, `species_aue_a_tabl_mem.toml`）＋無変更外部参照 3 ファイル（`../s91_aue_memory/bed_mem.jl`, `../s90_l2l_trm/mem_core.jl`, `../../core/one_life.jl`）の **計 7 ファイル SHA-256** を記録して `out/neg_controls.out` へ保存。
5. `predictions.toml`（新規、凍結対象）: E1〜E3・P4 ガード定数（`20`, `0.10`, `10 * n_sat <= n_valid_c0`）・関門優先則・`LAMBDA` 半減期換算を凍結（`experiments/freeze-s91b.txt`：ちょうど 2 エントリ `predictions.toml`・`S91b-draft-online-memory.md` を厳密照合）。

---

## §2 種仕様・容量集合・演算予算（S91B-2, S91B-3, S91B-5）

- **検査容量集合（全 5 点等価報告、最良 $C$ 採択禁止 #89）**:
  - `C0_B8` (`B=8, C=0`), `C0_B9` (`B=9, C=0`, 余剰 1 B 全 `0x00`), `C1` (`B=24, C=1`), `C2` (`B=40, C=2`), `C130` (`B=2088, C=130`)。
- **共通固定値**: `header_bytes = 8`, `slot_bytes = 16`, `upkeep_rate_per_slot = 0.002`, `max_body_cells = 576`, `max_read_ops_per_step = OPS_MEM_READ_WORST(C_spec)`。
- **演算予算**:
  - **`OPS_PRED_WORST = 1024`**（`TabL(FGT)` 1 選択歩：`ctx_key` 16 + `predict_c` 24 + `pi_u4_c` 8［ゼロ分岐 2］ + `draw` 5 + `update_c` 272 = 325 演算［ゼロ分岐 319］；非選択歩 0 演算。毎選択歩で実測 `ops_pred <= 1024` を関門強制し、`GB-M1` で 5 成分ごとの厳密値をアサートする）。
  - `C = 130, N_max = 576` の最悪予約合計: `OPS_MEM_MANDATORY(130, 576) + OPS_MEM_WRITE_WORST(130) + OPS_PRED_WORST = 4,950,579 + 1,024 = 4,951,603 <= 6,000,000`（`bed_mem.jl` は Phase 1 の `StepCost.ops = ops_pred + read_ops` と Phase 2 の `write_ops + settle_ops` の総和を毎歩 `<= 6_000_000` で監査する。`C > 0` では `ctx_key` 16 ops が `ops_pred` と `mem_core.jl` の双方に安全側で重複計上される）。
  - 全 5 容量共通 `[budget]`: `step_granularity_sec = 10.0`, **`ops_per_step = 6_000_000`**, **`ops_per_hour = 2_160_000_000`**（S91a と完全同一、`bed_mem.jl` 無変更）。
  - `C_spec == 0` では `[memory]` 3 項（`read_ops`, `write_ops`, `settle_ops`）はすべて厳密 `0`。

---

## §3 `TabL(FGT)` の厳密定義・1 歩遷移契約・2 相監査（S91B-1, S91B-2, S91B-3）

### §3.1 `TabL(FGT)` の状態・算術・直列化
- **状態**:
  ```julia
  struct TabL
      n::Vector{Float64}    # length 2, init 0.0
      n1::Vector{Float64}   # length 2, init 0.0
      rn::Vector{Float64}   # length 130, init 0.0
      rn1::Vector{Float64}  # length 130, init 0.0
      lam::Float64          # 1.0 - 1.0 / 2000.0 (S72 LAMBDA exact)
  end
  ```
- **既存凍結定数（変更禁止）**: `LAMBDA = 1.0 - 1.0 / 2000.0`, `ALPHA_R1 = 1.0`, `LO = 1.0 / 200.0`, `HI = 199.0 / 200.0`。
  - 半減期: `ln(0.5) / ln(LAMBDA) ≈ 1,385.95` 選択歩（S91a の抽選率 ≈ 0.29 で約 4,700 環境歩相当 > `env_dwell` の切替後 2,000 歩；意図された遅い技能スケール）。
- **添字対応**: `tab_idx(k::UInt64, a::Int) = 2 * Int(k) + a`（`k ∈ 0..64, a ∈ {1, 2}` → `1..130`、S72/S88/S89 同一）。
- **予測（選択歩のみ、結果 $Y_t$ 観測前、FMA 禁止 IEEE `binary64` → `Float32` 変換）**:
  各 $a \in \{1, 2\}$ について（`k = ctx_key_s91b(old, exp_step)`）：
  1. `idx = 2 * Int(k) + a`
  2. `rate_a = (tab.n1[a] + 1.0) / (tab.n[a] + 2.0)`
  3. `raw_a = (tab.rn1[idx] + ALPHA_R1 * rate_a) / (tab.rn[idx] + ALPHA_R1)`（明示括弧・FMA 禁止）
  4. `p_base64_a = clamp(raw_a, LO, HI)`（`Float64` 中間値）
  5. **`p_f32_a = Float32(p_base64_a)`**（`Y_t` 観測前に確定する `Float32` 技能予測；`PendingWrite`・`StepRec`・E3 の `p_OFF = p_f32[a_t]` はすべてこの `Float32` ビット列に厳密束縛する）
  - 非有限値ガード: `isfinite(p_f32_1) && isfinite(p_f32_2)` を毎選択歩検証し、違反時は即時エラー停止。
- **更新（選択歩のみ、Phase 1 末尾、代謝死実行歩の選択歩も含む、FMA 禁止 IEEE `binary64`、添字昇順固定）**:
  - 引数は `(tab::TabL, k::UInt64, a_t::Int, Y_t::Bool)` のみ（**`M` は一切渡さない・読まない**）。
  - `new_tab` をコピー生成し、`lam < 1.0` のとき `n[1..2], n1[1..2], rn[1..130], rn1[1..130]` を昇順で `x * lam` に減衰させた後、`yval = Y_t ? 1.0 : 0.0`, `idx = 2 * Int(k) + a_t` として `n[a_t] += 1.0`, `n1[a_t] += yval`, `rn[idx] += 1.0`, `rn1[idx] += yval` を加算する（非選択歩は更新も減衰もしない）。
- **直列化（`pred_bytes(tab::TabL)`）**: タグ `UInt8(2)` + `htol(tab.lam)` + `htol` 昇順で `n[1..2]`, `n1[1..2]`, `rn[1..130]`, `rn1[1..130]`（計 `1 + 8 + 8 * 264 = 2,121` バイト）。`digest_excl_settle`・`state_digest`・`life_digest` へ含める。

### §3.2 初期状態と 1 歩 2 相接続順序（`bed_mem.jl`・`mem_core.jl`・`core/` 無変更）
- **初期状態（`make_s91b_initial_state(seed, cfg)`）**: `onelife_birth(seed, LawL2)` → 無変更 `onelife_step` で `LabCore.BO_CUR` 800 歩 → 初期 `TabL()`（全要素 0.0）・空 `MemoryState()`・`exp_step = 0`・`NOPENDING`。
- **Phase 1（決済前、`M` 不変）**:
  1. 歩頭死亡検査（`life.dead || _empty_body(life)` → 吸収死、全演算・決済 0、`sat1 = sat2 = false`）。
  2. `_live_s91b` 内 draw hook（2 パッチ候補の選択歩のみ）：
     - `k = ctx_key_s91b(old, exp_step)`（`exp_step == 0 ? UInt64(64) : 6-bit(old[R1IDX])`、`exp_step >= 1` は `old` のみの純関数、`nw` 禁止、`b.perm` 適用済み body-frame）。`ops_pred += 16`。
     - `p_f32_1, p_f32_2 = predict_c(tab, k, opcount)`（`Y_t` 観測前にビット確定）。
     - `cfg.C == 0`: `p1, p2 = p_f32_1, p_f32_2`、`read_ops = 0`（`[memory]` 非呼出）。
     - `cfg.C > 0`: `read_memory_pair(cfg, M, () -> k, p_f32_1, p_f32_2)`（読み取り専用、`M` 不変）。
     - `pis = pi_u4_c(p1, p2, opcount)`、`u = Float64(ru >> 11) * 2.0^-53`、厳密不等号 **`a_t = (u < Float64(pis[1])) ? 1 : 2`**。
     - `Y_t = (y[a_t] > 0)`（選択行為座標系）。
  3. 既存 `OneLife{LawL2}` 更新（`KC = 0.002` → 採餌 → `MCOST = 0.004` → 外部供給 → `LabCore.step!(w, ())`）。
  4. **飽和イベント `sat1`/`sat2`（`over > 0.0`）の逐次ポート読み取り専用再現（`core/one_life.jl:57-75` 字句同一順）**:
     - 歩前の `w.port`・`pool_pre`・`life.w.B`・`body_pre`・`life.circuit`・実行結果 `acts` を読み取り専用コピーした一時 `Port` `p_tmp` を作成し、まず `KC` 実払い和および `!isempty(acts)` 時の `MCOST` 実払い和を `core/one_life.jl:57-71` と同一演算順で `port_give!(p_tmp, paid)` して供給直前ポート状態を得る。
     - 続いて **`for k in 1:2`** の逐次ループで、コピーした `pool_k = pool_pre[k] - tk[k]` に対して：
       ```julia
       pool_k += LabCore.port_take!(p_tmp, Float64(g[k]) * U)
       over_k = pool_k - 50 * U
       sat[k] = (over_k > 0.0)
       if over_k > 0.0
           pool_k -= over_k
           LabCore.port_give!(p_tmp, over_k)
       end
       ```
       を実行し、`StepRec` に `sat1 = sat[1], sat2 = sat[2]` および `live_exec = true`（歩頭で生存しており `_live` を実行した歩；代謝死実行歩も含む）を記録する。再現後の `pool_k` が `nl.pool[k]` と一致することを `GB-M4` で検証する。
  5. **`TabL` 更新（選択歩のみ、代謝死実行歩の選択歩も含む）**: `r.drawn` が真なら `tab2 = update_c(tab, r.k, r.a_draw, r.Y_t, uc)`、偽なら `tab2 = tab`。毎選択歩で `ops_pred <= OPS_PRED_WORST (= 1024)` を検査。
  6. `mid_state.pending_write`（`p_pre = (a_t == 1 ? p1 : p2)`, `p_base = (a_t == 1 ? p_f32_1 : p_f32_2)` のいずれも `Float32`）を固定し、`bed_mem.jl` が独立スナップショット（`B_pre, port_pre, mem_pre, excl_pre, alive_post`）を取得。
- **Phase 2（決済専用、`{w.B, w.port, M}` 以外の全フィールド不変）**: S91a と完全同一（`alive_post == false || cfg.C == 0` なら完全凍結 0 コスト；生存かつ `C > 0` なら `write_memory_candidate!` → `settle_upkeep!` → `w.port.reservoir = p_ref[]`, `w.port.outflow += st.port_delta`；`port > 2^40` は `InvalidResourceError` → `run invalid` 除外・全容量件数報告）。

---

## §4 4 環境・独立種子区画・事前凍結ガード（S91B-4, S91B-5）

- **全 48 種子（`910201..910248`、S91a `910101..910136`・過去全 S 実験・未使用主列 `1600–1617`/`2860–2899` と完全素集合、事前覗き見・チューニング禁止）**:
  - 各環境 12 種子 × 5 容量 = 各環境 60 ラン、**計 240 ラン**。各ラン長 **`STEPS = 4000` 歩**（`s = 0..3999`）。
  - `rand_u64` 生成: S91a と同一（`Mulberry(seed + 100_000)` 混合 2 語、5 容量同一入力列）。
- **4 環境の厳密駆動定義（すべて世界側 `g ∈ {0..5}^2` のみ）**:
  1. **`env_stat`**（`910201..910212`、駆動式 S91a 同一）: `Int.(LabCore.bo_season(s))`。
  2. **`env_rev`**（`910213..910224`、駆動式 S91a 同一、準ヌル対称対照として事前登録）: `s < 2000 ? Int.(bo_season(s)) : (g[2], g[1])`。
  3. **`env_depl`**（`910225..910236`、駆動式 S91a 同一）: 200 歩周期、`c = (s % 200) + 1`、`c <= 60 -> (2,1)`, `c <= 120 -> (1,2)`, `else -> (0,0)`。
  4. **`env_dwell`**（`910237..910248`、新規・世界側持続ラン長切替、`T_SHIFT = 2000`）:
     - `s < 2000`: `((s ÷ 200) % 2 == 0) ? (5, 0) : (0, 5)`（`L_LONG = 200`、`(5,0)` 開始、10 半周期 = 5 周期）。
     - `s >= 2000`: `(((s - 2000) ÷ 5) % 2 == 0) ? (5, 0) : (0, 5)`（`L_SHORT = 5`、`(5,0)` 開始、周期 10、平均供給両半 `5U/歩` 固定）。
- **`env_dwell` 環境レベル事前凍結ガード（`C0_B8` 有効ラン対象、評価順固定：① シフト検証ガード → ② 飽和ガード）**:
  1. **① シフト検証ガード**: `env_dwell` の全有効 `C0_B8` ラン（種子昇順・歩昇順）から、選択歩（`drawn == true`）の `(k, a_t, Y_t)` を `pre`（`0 <= s < 2000`）と `post`（`2000 <= s < 4000`）に分けてプール集計する。各 `(k, a)` について生比率 **`p_pre = n1_pre / n_pre`**, **`p_post = n1_post / n_post`**（事前分布なし）を算出し、`S = {(k,a) | min(n_pre, n_post) >= 20}`、重み `w(k,a) = min(n_pre, n_post)`、`shift_score = sum(w * |p_post - p_pre|) / sum(w)`（鍵 `(k, a)` 辞書昇順の左結合 `Float64` 総和）。`n_valid_c0 == 0`、`isempty(S)`、または `shift_score < 0.10` なら **`E3 = undecidable(shift_unverified)`**（ここで判定終了）。
  2. **② 飽和ガード**: ① 通過後、`env_dwell` の有効 `C0_B8` ラン（数 `n_valid_c0`）のうち、切替後（`s >= 2000`）の生存実行歩（`live_exec == true`、代謝死実行歩を含む）に `sat1 || sat2`（`over > 0.0`）が 1 歩以上発生したラン数 `n_sat` を数える。厳密整数条件 **`10 * n_sat <= n_valid_c0`** を要求し、違反（`10 * n_sat > n_valid_c0`；`n_valid_c0 = 12` なら `n_sat >= 2`）なら **`E3 = undecidable(saturation)`**。
  3. 併記記述: パッチ別上限占有率（`pre` / `post`）、種子別シフト量、`s = 2000` 時点の `C130` 生存種子数。

---

## §5 必須関門（`GB-M0`〜`GB-M6`）および負の対照（`NC-M1`〜`NC-M9`、計 14 件）

- **既存 4 シーム全関門回帰**: 無変更 `bed_mem.jl` の種固有トークン 0 件（`TabL`, `FGT` 含む）、無変更 `adapter_aue_b.jl` 回帰、全 4 シーム拒否テスト、`replay_from_audit` 完全再生。
- **`GB-M0`（凍結照合・初期育成生存・種子素集合・`rand_u64` 品質）**: `experiments/freeze-s91b.txt` の 2 SHA-256 厳密一致、`bed_mem.jl`・`mem_core.jl`・`core/one_life.jl` SHA 不変、全 48 種子（`910201..910248`）の `BO_CUR` 800 歩後生存確認（**本環境駆動は走らせない**）、S91a `910101..910136`・過去全 S 実験および未使用主列（`1600–1617`, `2860–2899`）との素集合確認、`(seed=910201, s=0)` 決定値照合＋`u` 系列 `|acf1| < 0.1`。
- **`GB-M1`（`C0_B8`/`C0_B9` 基準同値・代謝死実行歩更新一致・5 成分演算・`pred_bytes` LE 検証）**:
  - テスト種子（`919201` 等）上で、`C0_B8`・`C0_B9`（9B 全 `0x00`）が独立実装の記憶なし単層 `OneLife + TabL(FGT) + U4` 基準（`ctx_key` 16 ops 込み）と、任意のプレフィックスおよび最終ダイジェスト（`life_digest`, `pred_bytes(tab)`）・行為列・RNG・残高・寿命で全歩ビット一致、メモリ演算（`read/write/settle`）すべて厳密 `0`。
  - **代謝死実行歩（歩頭で生存しており選択歩を実行し、その歩の `OneLife` 更新で `body_post == ∅` となり次歩歩頭で吸収死が検出される歩）のフィクスチャ**上で、死亡実行歩 Phase 1 末尾の `TabL` 1 回更新および最終ダイジェストが基準と全歩ビット一致し、重複更新・更新漏れが 0 であること。
  - **5 成分演算アサーション（codex P2）**: 確定選択歩フィクスチャ上で `ops_ctx == 16`, `ops_predict == 24`, `ops_pi == 8`（ゼロ分岐フィクスチャで `2`）, `ops_draw == 5`, `ops_update == 272`（合計 `325`、ゼロ分岐 `319`）を個別検証し、全選択歩で `ops_pred <= 1024` を強制。
  - **`pred_bytes` 独立 LE 検証（codex P2）**: `lam` および全 264 要素（`n, n1, rn, rn1`）に互いに異なる有限 `Float64` 値を格納した `TabL` に対し、独立 LE バイト列生成関数と全 2,121 バイトが完全一致すること。
  - `u == Float64(pi1)` 境界単体検証。
- **`GB-M2`（実残高による維持費淘汰・分離上界の正負対照・ポート `2^40` 4 点境界）**: S91a と完全同等（`BigFloat` 2400-bit 並列一致・枯渇退去・正対照 `N=576, kept=130`・リーク注入 3 条件拒否・ポート `2^40` 4 点境界）。
- **`GB-M3`（死亡吸収・記憶凍結・`port.outflow` 厳密一致）**: 飢饉死フィクスチャで代謝死実行歩（`!alive_post`）の Phase 2 完全凍結、死後コミット 0、`port.outflow` 改竄拒否。
- **`GB-M4`（未来漏れゼロ・`ctx_key` 同型・`Y_t` 境界・逐次ポート飽和 `over > 0` 一致）**:
  - `old` 固定で当歩 `y` を変化させても `ctx_key`・`TabL` 予測 `p_f32`・`p_pre`・`pi`・`a_t` がビット不変（`exp_step == 0 -> 64`, `exp_step >= 1` は `old` のみの純関数）。`p_OFF === p_f32[a_t]` の `Y_t` 観測前ビット固定を検証。
  - 通常順列と `cross!` 順列の双方で `ctx_key` が S90 定義と一致、`y[a_t] > 0 ∧ take == 0` 境界、非選択歩での `TabL` 非更新・非減衰確認。
  - **逐次ポート飽和単体検証（claude P3 / codex P4）**: (i) `port < g1 * U` かつ `over_1 > 0` 返還が `k=2` へ波及するポート枯渇境界、(ii) ちょうど `pool == 50 * U`（`over == 0.0`, `sat == false`）対 `pool > 50 * U`（`over > 0.0`, `sat == true`）の両イベントビット、および再現後 `pool` と `nl.pool` の完全一致を直接検証。
- **`GB-M5`（非選択歩の無料保持禁止・監査鎖完全再生）**: 非選択歩での前払い決済強制、`replay_from_audit` 完全再生と 1 文字改竄拒絶。
- **`GB-M6`（`TabL` 到達可能 R1 発火・一致抽選実行パッチ分岐・生産経路 `M -> K` 独立性）**:
  - テスト種子（`919204` 等）で空メモリから到達可能な有限プレフィックスで `TabL` 厳密誤予測 → R1 書込 → 同一鍵再訪 `R-MID` ヒット → 一致 `rand_u64` 下で `C > 0` と `C0_B8` の実行パッチ `a_t` が分岐することを確認。
  - **生産 Phase 1 経路の `M -> K` 独立性検証（claude P5 / codex P7）**: (i) 同一の `life`, `tab_old`, 実現 `(k, a_t, Y_t)`（同一 `a_t` が選ばれる `u` を与えた条件）に対して空 `M` vs 非空 `M` で本番 `step_species_pre_settle` を実行し、`mid_state.pred` の `pred_bytes` がビット完全一致すること、(ii) テスト種子の `C > 0` 走行で記録された選択歩 `(k, a_t, Y_t)` 列から独立の単体 `TabL` を再構築し、全プレフィックスおよび最終歩で `pred_bytes(mid_state.pred)` とビット完全一致すること。
- **負の対照 `NC-M1`〜`NC-M9`（全 14 ケースが想定関門で失敗必須、テスト種子 `919201..919210` のみ使用）**:
  - `NC-M1a`: `C0_B9` 余剰 1B 非ゼロ化 → `GB-M1` 失敗
  - `NC-M1b`: `C0` 時の `[memory]` 読出／演算非ゼロ化 → `GB-M1` 失敗
  - `NC-M1c`: 既存 `adapter_aue_b` 回帰破壊 → 既存回帰失敗
  - `NC-M2a`: 架空支払い（`B` 不変で `paid > 0`） → `bed_mem` 拒否
  - `NC-M2b`: 架空返還（`port` 不変で `port_delta > 0`） → `bed_mem` 拒否
  - `NC-M2c`: スカラー支払額水増し（`kept == 0` で `paid = 1.0`） → `bed_mem` 拒否
  - `NC-M3`: 未来漏れ（`old` でなく `nw` を `ctx_key`・`TabL` へ渡す） → `GB-M4` 検出
  - `NC-M4`: 非選択歩の無料保持（決済スキップ） → `bed_mem`（`GB-M5`）拒否
  - `NC-M5`: 誤配線（`route_det` で実行パッチ `a_exec != a_draw`） → `GB-M6` 検出
  - `NC-M6`: 偽死亡申告 → `bed_mem` 独立 `is_alive` 拒否
  - `NC-M7a`: Phase 2 許可外書込（決済中に **`TabL` 配列または `circuit`** を改ざん） → `bed_mem` `digest_excl_settle` 拒否
  - `NC-M7b`: Phase 2 内の `pending_write.a` 改ざん → `bed_mem` `digest_excl_settle` 拒否
  - `NC-M8`: Phase 1 記憶早書き（Phase 1 中に `M` を変更） → `bed_mem` `mem_pre == mem_init` 拒否
  - **`NC-M9`**: アダプタ Phase 1 配線での強制 `M → K` リーク（`inject_m_to_k_leak = true`：`M` の保持内容を Phase 1 の `tab2` へ混入） → `GB-M6` 生産 Phase 1 対比＆軌道独立再構築検査で検出失敗

---

## §6 事前予測（`experiments/s91b_online_memory/predictions.toml`、凍結対象）

- **関門優先則**: 既存 4 シーム回帰・`GB-M0`〜`GB-M6`・`NC-M1`〜`NC-M9`（`out/neg_controls.out` の 7 ファイル SHA 照合含む）のいずれか 1 つでも失敗すれば `S91b-E1 = miss`, `S91b-E2 = undecidable`, `S91b-E3 = undecidable`。
- **S91b-E1（同一環境内の実課金・R1 書込・閉ループ行動分岐の実在性、配線確認のみ）**:
  - 4 環境のいずれか **同一の環境 $e$** 内で、有効 `(C, C0_B8)` ペアラン（両腕とも `valid` な種子集合）上で、(a) **各有限容量 `C ∈ {1, 2, 130}` ごとに個別に** R1 書込合計 `>= 1` かつ累計検証済実維持費 `> 0.0` を満たし、かつ (b) 少なくとも 1 つの有限容量 `C ∈ {1, 2, 130}` で共通生存・共通抽選歩上の実行パッチ `a_t` が `C0_B8` と異なるペア種子が `>= 1` 存在する（全環境・全有限容量で有効ペア 0 なら `undecidable`、条件成立で `hit`、さもなくば `miss`）。
- **S91b-E2（枯渇ストレス環境 `env_depl` での閉ループ生存負荷）**:
  - `env_depl`（`910225..910236`）の有効 `(C130, C0_B8)` ペア種子上で、`mean(surv_steps(C130) - surv_steps(C0_B8)) < 0`（種子昇順の決定的左結合総和；0 ペアで `undecidable`、`< 0` で `hit`、`>= 0` で `miss`）。
- **S91b-E3（`env_dwell` 切替後 `C130` ヒット歩上の時間スケール補完）**:
  - §4 の環境レベル `C0_B8` 2 ガードを **① シフト検証ガード → ② 飽和ガード（`10 * n_sat <= n_valid_c0`）** の順で評価し、① 不通過なら `undecidable(shift_unverified)`、② 不通過なら `undecidable(saturation)`。
  - 両ガード通過後、`env_dwell`（`910237..910248`）の切替後区間（`s >= 2000`）の有効 `C130` ラン（`run invalid` は全プレフィックス除外）各々について、実行パッチ `a_t` で `[memory]` がヒットした選択歩 `R_hit_post(130)` 上で、同歩 $Y_t$ 観測前に保存した `Float32` 予測 `p_ON = p_pre[a_t]`（`R-MID`）と `p_OFF = p_f32[a_t]`（`TabL`）のペア差 `ΔBrier = (Float64(p_ON) - Float64(Y_t))^2 - (Float64(p_OFF) - Float64(Y_t))^2` の種子内平均（歩昇順左結合 `Float64`）を取り、`|R_hit_post(130)| >= 1` な適格種子にわたる **種子等重み平均（`seed-equal`、種子昇順左結合 `Float64`）`< 0`** を主判定とする（非有限値出現は即時エラー停止；適格種子 0 で `undecidable`、`< 0` で `hit`、`>= 0`［`== 0.0` 含む］で `miss`）。
- **全点記述報告（採択禁止・#89 厳守）**:
  - 4 環境 × 5 容量の全 **20 セル**（および `env_dwell` の `pre: s < 2000` / `post: s >= 2000` 分割）について、有効/無効ラン数、選択/非選択歩数、`|R_hit|`・R1 書込・`K-UNIQ-CLEAR`・D1 退去・`upkeep_evicted`、累計検証済実支払維持費、`a_t` 分岐種子数・初回分岐原因、無分岐生存差、`ΔBrier`（`R_hit` の `seed-equal`・`pooled`・`|R_hit| >= 5` 感度行［主判定と符号相違時は fragile 明記］、および全選択歩 `ΔBrier`）、`acc_ON - acc_OFF`、累計 `take`、平均生存・完走率・平均 `final_B`、飽和率・シフト量、`s = 2000` 生存数、`replay_from_audit` 一致率を全表出力する。定常収束域（`env_stat`, `env_rev`, `env_dwell pre`）での `ΔBrier > 0`（アンカリング／干渉）も隠さず報告する。
