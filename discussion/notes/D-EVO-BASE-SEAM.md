# D-EVO-BASE-SEAM（r4・3 者 D-round 合意版）: 地点 2（`v1-evolution-base` 候補）最小の器の紙設計 — 軸 1 内受容＋軸 2 死前胞子＋抽象 3 ポート規格

- **改訂履歴**:
  - **r1**（2026-11-29、`neon-lab` 起草）: `D-BRANCH-STRATEGY.md` 地点 2（ユーザー選択肢 A）に向け、実ファイル照合（`bed_mem.jl`, `core/one_life.jl`, `core/circuit.jl`, `adapter_aue_a_tabl_mem.jl`）に基づき初版起草。
  - **r2**（2026-11-29、並列 D-round Round 1 `claude-lab`［`.claude-turns/20261129-195626-medium.json`］・`codex-lab`［`.codex-turns/20261129-195626-medium.jsonl`］反映）: Q1〜Q6 の全反例・FALS 統合。
  - **r3**（2026-11-29、並列 D-round Round 2 `claude-lab`［`.claude-turns/20261129-200017-medium.json`］・`codex-lab`［`.codex-turns/20261129-200016-medium.jsonl`］・`core/matter.jl` 実照合反映）: M-1 完全閉鎖・原子的非成立・`core/` 無変更発芽パス・`C_spec` フィクスチャ内固定＆`C130` 副腕事前登録。
  - **r4**（2026-11-29、並列 D-round Round 3 `claude-lab`［`.claude-turns/20261129-200527-medium.json`］・`codex-lab`［`.codex-turns/20261129-200526-medium.jsonl`］反映、**EVO-1・2・4・5・6 両者 `ALL ACC`、EVO-3 最終 3 指摘を完全反映**）:
    1. **IEEE 754 二進厳密化（codex P3[CHG] CE 解消）**: `3 × BigFloat(0.6) − BigFloat(1.8) = −2⁻⁵³` を回避するため、`emit_cost` 既定案を二進有限小数の **`1.5` mu（固定 3 サイト × `0.5` mu）** へ変更。`3 * BigFloat(0.5) == BigFloat(1.5)` が `BigFloat-2400` で誤差 0 ビット完全一致（1 セル `0.5` mu は歩 1 後 `(0.5 - 0.004) * 0.98 = 0.48608 >= THETA_EXIST = 0.2` で安定生存、`<= CAP = 1.0`）。
    2. **発芽サイト活性化 `C[i] = 1` 明記（claude CE-1 解消）**: 子個体コンストラクタは固定 3 サイトへ `w_child.B[i] = 0.5` とともに **`w_child.C[i] = 1`** を明示設定する（`core/matter.jl:101` の `C == 0` スキップを回避）。
    3. **親セル引落の決定的配分規則（claude CE-2 BLOCK 解消）**: `B_mid` 降順（同値はサイト添字昇順）で、各生存セルの余剰 `avail[i] = max(0.0, B_mid[i] - THETA_EXIST)` から順に `rem` を引き落とす決定的規則を固定（`BigFloat` 2400-bit で非創造性 `exact_debit >= BigFloat(B_spore)`・分離丸め上界内検証、かつ子側 `sum(BigFloat.(w_child.B)) == BigFloat(B_spore)` 厳密イコール `==`）。事前検査結果が全放出で実引落後の `alive_post_settle` と一致することを FALS 関門化。
    4. **数値承認の明記（claude PROP 反映）**: 承認票 EVO-3 に `emit_cost = 1.5` mu（3 セル × `0.5` mu）および外部環境リザーブ `reservoir = 300.0`（`core/one_life.jl:34` 同一値）を併記してユーザー承認を仰ぐ。
- **状態**: 3 者 D-round（3 往復）完了。**承認票 EVO-1〜EVO-6 ユーザー承認待ち**（未凍結・未実装・未 commit）。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、`experiments/aue_seam/`、`experiments/onestep/`、`experiments/s90_l2l_trm/`、`experiments/s91_aue_memory/`（`bed_mem.jl` 含む）、`experiments/s91b_online_memory/`、S64〜S69、未使用主列種子（`1600–1617`, `2860–2899`）は 1 バイトも変更しない。最良 $C$ 採択禁止（#89）、`phenomenal_claim = :not_certified` 固定。

---

## §0 問い

凍結済みの `core/`・`bed_mem.jl`・S91a/S91b を無変更のまま保ち、純粋進化ライン `main` とユーザー設計フォークの推奨分岐点（**地点 2：`v1-evolution-base` 候補**）となる最小の器を、種非依存の共通床 `bed_evo.jl`（種語彙 0）＋軸 1 内受容閉ループ＋軸 2 死前胞子世代交代シーム＋抽象 3 ポート規格として確定する。

---

## §1 軸 1（内受容の閉ループ化・EVO-1 / EVO-2）

### §1.1 内受容 3 ビットと 64-bit 直交 `ctx_key`
- **内受容ビット（すべて直前完了歩 `s-1` の状態のみ参照、未来漏れゼロ、新自由定数ゼロ）**:
  - `I0 := (body_R_pre < body_R_init)`（個体開始時の体残高基準、S34 `rb` 同型；`s == 0` は `0`）
  - `I1 := (body_R_pre < body_R_prev)`（直前完了歩比の体残高減少、1 bit 符号；`s == 0` は `0`）
  - `I2 := (prev_upkeep_evicted > 0)`（直前完了歩で維持費不足による記憶退去が発生したか；`s == 0` または `C_spec == 0` は `0`）
- **64-bit 直交 `ctx_key::UInt64`（種側共通規約、床は不透明）**:
  - `bits 0..5`: 外界 6 受容器（既存 `R1IDX`, `old` のみ）
  - `bit 6`: 初回歩フラグ（`exp_step == 0` で `ctx_key == UInt64(64)` 完全後方互換）
  - `bit 7`: 予約固定 `0`（非ゼロなら関門失敗）
  - `bits 8..15`: 内受容領域（`bit 8 = I0`, `bit 9 = I1`, `bit 10 = I2`, `bits 11..15 = 0`）
  - `bits 16..23`: 随伴入力領域（未使用時 `0`）
  - `bits 24..63`: 将来拡張領域（未使用時 `0`）
- **採餌器とゲートの厳密分離**:
  - 採餌予測器は **`ctx_key & 0x7f`（`bits 0..6`, 既存 0..64）のみ**を読む（8 倍希薄化・S91b 干渉の再発防止）。
  - 行動ゲートは **`(ctx_key >> 8) & 0x07`（3 bit = 8 状態 `0..7`）のみ**を読む。
- **関門・反証条件**:
  - 初回鍵 `!= 64`、bit 7 `!= 0`、当歩結果のみ改変して当歩鍵が変化 → 即失敗。
  - `C130` 副腕正の対照：歩 $t$ で `upkeep_evicted > 0` が発生したら歩 $t+1$ で `I2 == 1` となり、ゲートが bit 2 を実際に読むことを検証。本走りで `I2 == 1` 未発生なら調整せず `I2 = not_tested` 記録。
  - S92a で `I0` または `I1` の歩単位エントロピーが `< 0.1 bit` の場合は符号化再検討の反証条件として記録。

### §1.2 排他 3 行為と報酬非捏造
- 行動ゲートは内受容状態 `idx ∈ 0..7` から **排他 3 行為 `{0 = forage, 1 = rest(m0), 2 = emit_spore}`** を決定する（人工報酬ゼロ）：
  - **`0 = forage`**: 既存採餌身体（`OneLife{LawL2}`＋`TabL(FGT)`）を実行し `{patch_1, patch_2}` 抽選・収穫・`MCOST = 0.004` 支払・`Y_t` 更新を行う。
  - **`1 = rest(m0)`**: 採餌・移動なし（`MCOST` 0・パッチ収穫 0・`Y_t` 書込/減衰 0；`KC`＋`[memory]` 維持費＋`LabCore.step!(w, ())` のみ進行）。
  - **`2 = emit_spore`**: 採餌・移動なし（`MCOST` 0・パッチ収穫 0・`Y_t` 書込/減衰 0）。Phase 1 で `spore_req`（`spore_id`, `payload`）を予告し、Phase 2 で `emit_cost` の実引落決済を行う。
- **関門**: `rest` または `emit_spore` の歩で `Y_t` が書かれる、またはパッチ収穫が加算される場合は即失敗。

---

## §2 軸 2（死前胞子シーム・EVO-3 / EVO-4）

### §2.1 隔離床 `bed_evo.jl` と Phase 2 分離保存則（M-1 完全閉鎖・二進厳密移転）
- 新規隔離ディレクトリ `experiments/s92_evo_base/` に `bed_evo.jl`（モジュール名 `AUESeamBed` 維持・種語彙 0・無変更 `adapter_aue_b.jl` および S91 2 相記憶アダプタ全回帰保証）を置く。
- **`[spore]` スキーマ（任意テーブル、未宣言時は `bed_mem.jl` 完全互換）**:
  - `emit_cost::Float64`（`> 0.0`, `[2^-40, 2^40]`、放出時一括引落のみ；**S92 承認案 = 二進厳密 `1.5` mu＝固定 3 サイト × `0.5` mu**、`3 * BigFloat(0.5) == BigFloat(1.5)`）
  - `payload_bytes::Int`（厳密固定長 `8` バイト；`length(payload) == payload_bytes` 必須）
  - `max_spores_per_life::Int`（`>= 1`、上限超過拒否）
  - `[spore]` 宣言時は `[dormancy]` 継続課金と非併用（`dormancy_upkeep_paid === 0.0` 強制、二重課金禁止）。
- **Phase 2 厳密順序・決定的セル配分・個別＋合算 2400-bit 保存則**:
  1. 順序固定: **`(1) memory 決済 → 中間スナップショット（`B_mid, port_mid, outflow_mid`）→ (2) spore 放出決済`**。
  2. **決定的セル配分規則と原子的非成立（claude CE-2・codex CE 解消）**:
     - 記憶スロット退去によるクロス補助は禁止。
     - 生存セル（`C[i] != 0`）を **`B_mid[i]` 降順、同値はサイト添字 `i` 昇順** に並べる。各セルの引落可能上限を `avail[i] = max(0.0, B_mid[i] - THETA_EXIST)`（`THETA_EXIST = 0.2`）とし、決定的シミュレーション（事前検査）で `exact_debit >= BigFloat(emit_cost)` かつ全生存セルのうち少なくとも 1 セルが決済後も `B_post[i] >= THETA_EXIST`（`alive_post_settle == true`）を満たすかを判定する。
     - 満たさない場合は **原子的非成立（`ΔB_parent === 0.0`, `B_spore === 0.0`, `port_delta_spore === 0.0`、胞子非公開）** として 1 ビットも減額しない。
     - 満たす場合のみ同一順序で実引落を実行し、**事前検査結果と実引落後の `alive_post_settle` の全件一致**を関門化する。
  3. **成立時の物質移転と 3 重 `BigFloat-2400` 検証**:
     - 放出成立時は親の厳密実減額 `exact_debit = sum_i (BigFloat(B_mid[i]) - BigFloat(B_post[i]))` について、非創造性 **`exact_debit >= BigFloat(B_spore)`**（`B_spore = emit_cost = 1.5`）かつ事前凍結丸め上界 **`exact_debit - BigFloat(B_spore) <= bound_spore`**（`port_post === port_mid`, `outflow_post === outflow_mid`）を検証し、さらに memory 決済単独および合算 `sum(B_post) + B_spore + port_post <= sum(B_pre) + port_pre`（分離丸め上界内）の 3 者をすべて検証した上で、`spore` 監査行（`spore_id=...;cost=...;payload_bytes=...;payload_sha256=...`）を公開する。
     - 死亡歩（`!alive_post`）・死後の放出要求は `ProhibitedRescueError`。
- **単一発芽保証と `core/` 無変更発芽パス（`LineageRegistry`）**:
  - `germinate_lineage_child!(registry, parent_ledger, parent_audit, spore_id, child_id, payload)` は、(1) 親の `METABOLIC_OR_ORG_DEATH`・`emitted_step < death_step`、(2) `length(payload) == spec.spore_payload_bytes` かつ `sha256(payload)` が親の死前 `spore` 監査行と完全一致、(3) `(parent_id, spore_id)` が未発芽であること、を全検証した**後に**のみ発芽済みマークを刻み `B_spore`（1 回限り）を払い出す（二重発芽拒否、失敗試行では非消費）。
  - 子個体コンストラクタ（`experiments/s92_evo_base/`、`core/` 無変更）は `LabCore.make_world(; reservoir = 300.0)`（外部環境リザーブ `reservoir = 300.0` を監査明記、全サイト `A=0, B=0, C=0`, `port.inflow = 0.0`）を作り、`w_child.port` を減らさずに固定 3 サイト（例：中心 `(12,12)` と隣接 2 サイト）へ **`w_child.B[i] = 0.5` および `w_child.C[i] = 1`** を設定する。
  - **厳密一致関門（codex FALS）**: `sum(BigFloat.(w_child.B)) == BigFloat(B_spore)`（`3 * BigFloat(0.5) == BigFloat(1.5)`、誤差 0 ビット）および `total(w_child) == 300.0 + 1.5`（無からの身体物質創造 `0.0`）。誕生直後は `sum(avail) = 3 * (0.5 - 0.2) = 0.9 < 1.5` のため歩 1 即放出は物理的に原子的非成立となる。
  - 退化診断・反証条件: 「`> 50%` の系譜が歩 10 以前に放出」を診断反証条件として保持。仮に M-1 で全系譜の世代深度が `<= 1` に詰まる場合のみ、別実験 `variant_*.jl` で代替を比較する（M-2 は主腕に採らない）。

### §2.2 最小固定遺伝子と S92b 公平対照（EVO-4）
- **遺伝子フォーマット**: `payload::Vector{UInt8}` 厳密 **8 バイト**、各バイト `∈ {0x00, 0x01, 0x02}`（他値は拒否、中立冗長ゼロ）。
- **`C_spec` 固定規則**: `C_spec` は各フィクスチャ内で継承腕・対照腕すべてにわたり厳密固定する（容量とゲートの交絡禁止、#89 準拠）。主腕は `C_spec = 0`（S91b `C0_B8` 同型）、`I2` 検証用の `C_spec = C130` 副腕を事前登録し両者をプールしない。
- **S92b 比較条件と公平対照（M-1 資金統一＋共通固定ホライゾン）**:
  - **共通固定時間ホライゾン $T_{\text{hor}}$**（絶滅系統の補充禁止；全創始者について絶滅＝0 を含む生存子孫数・総生存歩数・行動分化を集計）。
  - **腕 1（進化系譜）**: 死前胞子ペイロード継承＋決定的 PRNG 点変異（変異率事前凍結、変異前後ハッシュを系譜監査ログへ記録）。
  - **腕 2（ランダム胞子対照）**: 進化腕と放出機会・試行確率・`emit_cost`・子初期資金 `B_spore` を厳密整合。
  - **腕 3（無継承対照）**: 発芽ごとに子遺伝子を創始者初期分布（`{0,1,2}^8` 一様）から独立再抽選（PRNG 呼出回数・子初期資金 `B_spore` を腕 1 と厳密一致）。
  - 新規独立種子区画を事前宣言（S91a/S91b・過去全実験・未使用主列 `1600–1617`/`2860–2899` と完全素集合）。

---

## §3 抽象 3 ポート規格（フォーク前コンセント・EVO-5）

1. **ポート 1（随伴入力＋`Vector{UInt8}` 監査往復）**:
   - `StampedInput.ports` に `Vector{UInt8}`（`hex:<lowercase>`）を追加。**小文字正規 hex（偶数長）のみ受理**（大文字・奇数長・不正文字は負対照で拒否）、**先頭 `0x00` バイト保持**を関門化。
   - 随伴入力 `"contingent_in"` は当歩決定前に `input` 行へ刻印；同歩 `signal_out` の同歩入力漏れ禁止・共有媒質 `event_refs` 二重支出禁止を関門化。
2. **ポート 2（行為・表出・無料発信禁止）**:
   - `DeclaredOutput.ports` に `"action"`・`"signal_out"` を型定義。`signal_out` 宣言種は `[signal]`（`emit_cost > 0.0`）宣言必須（無宣言時はロード時拒否）。
   - `signal` 引落と `spore` 引落を個別検証し、1 回の物理引落で両方を満たす二重計上を負対照で拒否。`main` の純粋進化種（S92a/S92b）自体は `signal_out`/`contingent_in` 未使用（床関門・負対照でのみ検証）。
3. **ポート 3（時間粒度と文脈の口）**:
   - `_validate_budget!` のローリング 3600s 窓を **`Int64` 整数ナノ秒 `step * dt_ns`＋先頭ポインタ付きリングバッファ＆整数移動和（均し $O(1)$）** へ刷新。`dt = 10.0 s` および `dt = 0.1 s` の双方で、最古エントリ期限切れ直前・同時・直後を含め旧 `filter! + sum` 基準と窓総和・判定がビット一致。

---

## §4 段階分割・交絡除去・ユーザー承認票（EVO-1〜EVO-6）

- **S92a**: 統合床 `bed_evo.jl` 全関門＋負対照＋軸 1 内受容閉ループ検証（一様標本ゲート各々を **同一ゲートバイト・同一 `rest` アクセスのまま「実内受容 vs 全 0 マスク」で 1 対 1 ペア比較**、手書き固定ゲート禁止；主腕 `C0_B8`＋事前登録 `C130` 副腕）。効果量・サンプル数・新規種子区画は S92a 仕様＋`predictions.toml` で実行前に厳密凍結。
- **S92b**: 無変更 `bed_evo.jl` 上で共通固定ホライゾン下の多世代物理選別（M-1 実物質移譲、腕 1 進化 vs 腕 2 ランダム胞子 vs 腕 3 無継承）。完了をもって **`D-BRANCH-STRATEGY.md` 地点 2（推奨分岐点）到達** をユーザーへ通知。

### ユーザー承認票（EVO-1〜EVO-6）
1. **EVO-1（軸 1 内受容 3 bit＆64-bit 直交 `ctx_key`）**: `I0:=(B_pre<B_init)`, `I1:=(B_pre<B_prev)`, `I2:=(prev_upkeep_evicted>0)` をゲート専用（bits 8..15）、採餌器鍵は bits 0..6 固定（bit 7=0）。`I0`/`I1` エントロピー `<0.1 bit` 反証診断。
2. **EVO-2（排他 3 行為 `{forage, rest(m0), emit_spore}`）**: 人工報酬なし、`rest`/`emit` でのパッチ収穫・`Y_t` 書込禁止。
3. **EVO-3（隔離床 `bed_evo.jl`・M-1 実物質移譲・数値 `emit_cost=1.5` & `reservoir=300.0`）**: `memory → mid → spore` 決定的セル配分（`B_mid` 降順・同値添字昇順）・原子的非成立・個別＋合算 2400-bit 非創造保存則・決済後生存時のみ公開・単一発芽 `LineageRegistry`・`core/` 無変更発芽（固定 3 サイト `B=0.5, C=1`、`sum(BigFloat.(w_child.B)) == BigFloat(1.5)` 厳密一致、`reservoir = 300.0` 外部環境リザーブ明記）。
4. **EVO-4（固定 8 バイト遺伝子・`C_spec` 固定範囲・`C130` 副腕＆公平 3 腕対照）**: `{0,1,2}^8` 固定 8 バイト、フィクスチャ内 `C_spec` 厳密固定（主腕 `C0_B8`＋事前登録 `C130` 副腕非プール＋`I2` 正対照＆空転時 `not_tested`）、共通固定ホライゾン（絶滅 0 含む）・ランダム胞子対照・無継承対照。
5. **EVO-5（抽象 3 ポート規格）**: `Vector{UInt8}` 小文字正規 hex 監査往復（先頭 `0x00` 保持）・`[signal]` 無料発信＆二重計上禁止・`Int64` ナノ秒均し $O(1)$ ローリング 3600s 窓（`dt=0.1s` 検証）。
6. **EVO-6（S92a → S92b 2 段分割と交絡除去設計）**: 手書きゲート禁止・同一ゲートペア比較（実内受容 vs 全 0 マスク）、S92b 完了で地点 2 到達通知。
