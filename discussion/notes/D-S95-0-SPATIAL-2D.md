# D-S95-0-SPATIAL-2D（r1.1・3 者 D-round 2 往復合意確定版）: Phase 2 最小 2D 空間種 `AUE-2D`（案 P2-1）の物理ヘッドルーム dev 関門 ＋ de novo 空間行動進化本試験

- **作成・改訂**:
  - **r0**（2026-12-05、`neon-lab` 初稿）
  - **r1**（2026-12-05、Round 1 統合：`claude-lab`［`.claude-turns/20261205-191650-medium.json`］・`codex-lab`［`.codex-turns/20261205-191649-medium.jsonl`］の全 BLOCK・REVISE を解消）：
    1. **P1 解消**: 初期 3 セル片を `d_0` 直交一直線 3 セル（重心厳密 `(12.0, 12.0)`、4 方向完全対称・初期重なり 0）に変更。移動周期を `T_MOVE = 20`（49 回移動、区間 0 のみで 14 サイト到達し全系統・全世代でトーラス境界跨ぎを数学的保証）、初期貯蔵量を `core/matter.jl:49` 既定の **`RESERVOIR = 2000.0`**（要求供給 810 mu に対する枯渇を防止）へ修正し、要求/実供給量・最小 `reservoir`・方向別初期接触を dev 診断へ追加。
    2. **P2 解消（codex BLOCK）**: `rust/onelife-trm/src/spec.rs:17-18` は `BTreeSet<String>` 読込のため配列順を保持しない事実を明記し、Port 名集合は `spec.rs` で検証、名前→固定添字の対応表（入力 5・出力 7＝制御 5＋観測 2）は `mapping_spec_hash` 凍結契約で担保する形に統一。`s_intero` ON 率張り付き診断（`<5%` / `>95%`）・指令方向 vs 実重心変位の分離記録を追加。
    3. **P3 解消（claude BLOCK）**: 全腕で自己の `s_intero` を維持し、**`OFF` と `YOKED-2D` の両方で置換／遮断対象を視野 4 ビット `(s_E, s_W, s_S, s_N)` のみに完全統一**。循環オフセットは個体スロット `(seed, g, slot)` ごとに `derive_u32("S95-0:yoked_shift", seed, g, slot)` から **`[250, 750]`**（501 通り、同一移動区間 250 歩の同期相関を遮断）を一様抽選、ドナー死亡時の再開条件と方向別頻度・ラン長・区間別 ON 率の比較報告を固定。
    4. **P4 解消**: `b_const` 辺を含む全非ゼロ辺への課金（胞子 `P_EDGE = 1/128`・保守的 `C_req`・毎歩 `KC_LIFE = 0.002`［S92 継承］の身体 `B` からの保存徴収規則）、胞子 1 個単位の変異（`ADD` は未存在辺 `U_63 \ current` のみ、不能時 `:NONE`）、および dev 固定方策の等価回路辺数課金（`REF_TRACK`=5 辺, `REF_TRACK_NORET`=4 辺, `NOCTL`=4 辺, `STATIC_HOLD`=0 辺）を完全固定。
    5. **P5 解消（claude BLOCK）**: dev 実行単位を **「新規テスト種子 4 個 × 各 1 個体 × 1,000 歩（Gen 0 単世代、胞子決済あり・再発芽なし）」** へ一義化。`STATIC_HOLD` は 3 セル非分裂で `S=0` となる物理事実を明記し `S(REF_TRACK) > 0` を必須化。`NOCTL` 膨張バイアスを防ぐため (b) の空間追従率を **重心追従率 `centroid_track_rate`**（重心とパッチ中心のトーラス・チェビシェフ距離 `<= 3` の歩割合）で定義し、生 `contact_rate` とパッチ実供給取込率を併記。
    6. **P6 解消（codex BLOCK×2）**: 主ゲートを同一最終集団 `g = 32` 独立再評価 3 条件 AND（`REEVAL_LIVE > REEVAL_OFF` ∧ `REEVAL_LIVE > REEVAL_YOKED_2D` ∧ 1 ビット反転）と進化腕間 2 条件 AND（`EVOLVED_LIVE > EVOLVED_OFF` ∧ `> EVOLVED_YOKED`）に明示区分（絶滅=`0`、実行欠測=`INVALID`）。厳密 Wilcoxon は非ゼロ対 `n_nz` の平均順位＋`2^{n_nz}` 全符号割当列挙で固定。1 ビット反転は正方向接近仮説と明記のうえ最低適格歩数 **`|T_unique(k)| >= 100`**（12 個体合算）を必須化し、NC 2 種（遮断前視野選出→遮断後比較の `OFF` NC ＋ Gen 0 無接続回路 NC）を定義。`SPATIAL_REF14_MUT` 最終集団にも同一の 3 独立再評価と反転プローブを実施し表現比較関門を論理完結。
    7. **P7 解消**: `GS-INPLACE` の参照を「無変更 `core/matter.jl` `step!` の毎歩 `deepcopy` 参照実装（評価外固定入力）」と厳密定義し、正しさ関門（ビット一致＋腕順逆転一致）と性能関門（速度測定・再監査手順）を分離。`decisions-log.md` 記録 → `freeze-s95-0-dev.txt` 凍結 → dev 1 回 → 通過時のみ S 段 `freeze-s95-0.txt` 凍結 → 本試験の 2 段階手順を確定。
  - **r1.1（2026-12-05、Round 2 最終収束：`claude-lab`［`.claude-turns/20261205-192206-low.json` 7/7 `ACCEPT`・`BLOCK 0`］・`codex-lab`［`.codex-turns/20261205-192205-low.jsonl` P1/P2/P4/P5/P7 `ACCEPT`・P3/P6 軽微文言明確化・`BLOCK 0`］の軽微 6 点を反映して確定）**: ①一直線 3 セルは `d_0` に応じた回転配置により 4 方向等価となる旨を明記、②`% 501` を「剰余選択」へ正確化し区間跨ぎ残存相関を監査対象化、③dev 等価辺数 `5/4/4/0`・`centroid_track_rate` 距離閾値 `3.0` を台帳記録対象へ明示＆`STATIC_HOLD` で `S != 0` なら実装誤り（反証）と明記、④有効系統（`|T_unique| >= 100`）が `< 12/16` 系統のとき判定不能 `INVALID [INSUFFICIENT_PROBE_STEPS]` とする優先規則、⑤介入プローブ NC で比較歩数 `n_probe_nc == 0` は未検証 `INVALID`・出力差 1 件でも即 `INVALID` とする優先規則、⑥`REF14` 採択時の結論を「優位未検出のため簡素な表現を採る設計判断」へ限定。
- **位置づけ**: 合流設計図 [`D-PHASE2-CONVERGENCE-BLUEPRINT.md`](D-PHASE2-CONVERGENCE-BLUEPRINT.md)（r2.1・3 者合意済み）および `main` チェックポイント（`f779269`）に基づく Phase 2 第 1 実験（**`S95-0`**）設計書。
- **状態**: **3 者 D-round 2 往復合意確定（`BLOCK 0`、承認票 `S95-0-1`〜`S95-0-5` ユーザー判断待ち；未承認・未凍結・未実装）**。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、既存 `formal/`、全 11 凍結ファイル（23 件）、過去実験ディレクトリ、`experiments/s92_common/`、未使用主列種子（`1600–1617`, `2860–2899`）、既消費種子（`S92-0..6`, `S93-0`, `S94-0` テスト）は **1 バイトも変更・再利用しない**。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いと射程（事実・推論・提案の分離と非誇張規律）

- **確認した事実（前提）**:
  1. `core/matter.jl` は 24×24 トーラス保存場（`n=576, nk=20, MATTER_DEF`）と `sources`・`Ctl(activity, bind, may_divide, on_divide, on_death)` を備える。娘セル配置先は空き 4 近傍のうち `A` 最大（同値時は `nb4` 走査順 `E,W,S,N`）で固定、`TURNOVER = 0.02` は `activity` 非依存。
  2. `rust/onelife-trm/src/spec.rs:17-18` は `ports_in` / `ports_out` を `BTreeSet<String>` として検証する（集合一致を保証、配列順はプロトコル契約側で固定）。
  3. 同一生存軌跡（1,000 歩・`bit_eq = true`）ベンチマークにより Julia `in-place` 化で 1T `2.36x`・12T `5.26x`（GC `32.5% -> 3.8%`）を確認済み。
- **本実験が問うこと（2 段階）**:
  1. **第 1 関門（P2-1 dev 物理ヘッドルーム確認・新規テスト種子 4 個のみ）**: `core/matter.jl` 無変更・既存 `Ctl`（`may_divide`＋`bind`）のみの案 **P2-1** で、参照方策 `REF_TRACK` が `NOCTL`・`STATIC_HOLD` を上回り（`S(REF_TRACK) > 0` かつ対 `NOCTL`/`STATIC_HOLD` で `+30%` 以上）、かつ `NOCTL` が `REF_TRACK` の `70%` 未満（主適応度および重心追従率の双方で独立適用）に収まるか。
  2. **第 2 関門（本試験 `S95-0`・dev 通過後のみ実施）**: 外付け適応度ゼロ・物理的連結 3 セル胞子世代交代・4 方向局所視野 Port 契約のもとで、空間追従行動が de novo 進化し、3 条件 AND（`LIVE > OFF` ∧ `LIVE > YOKED-2D` ∧ 1 ビット視野反転介入成立）を通過するか。
- **本実験が問わないこと（射程限定）**:
  - dev 関門の反証条件に該当したら P2-1 本試験は即中止し、評価種子 `950001..950016` 未開封のまま **P2-2（有向保存移流＝新規物理則として分離）** を別設計として D-round 審議する。
  - 本試験で通過条件を 1 つでも欠けば `HOLD_NO_SPATIAL_GAIN`（または `PARTIAL_HOLD`）とし Phase 3（TRM 接続）へ進まない。
  - 本承認票は Julia `in-place` 正本（サブ案 A1）に限定し、Rust 移植・言語変更・Pi 5 常駐はフェーズ移行時に別途ユーザー明示承認を得る。`phenomenal_claim = :not_certified` 固定。

---

## §1 新規未使用種子（`main`・`AUE-1st` 両ブランチ衝突 0 確認済み）

`git grep`（`.jl`/`.toml`/`.md`/`.txt`/`.rs`、両ブランチ）で **`COLLISION_ZERO`** 確認済み：
- **本番評価用（16 系統、1 回限り消費・再利用禁止）**: `950001..950016`（代表決定性 `950001, 950002`）
- **評価余白（未使用温存）**: `950017..950024`
- **`S95-0` dev・テスト用（再利用禁止）**: `959001..959004`
- **予備テスト種子（未使用温存）**: `959005..959008`

---

## §2 24×24 2D 移動局所餌パッチ環境（`core/matter.jl` 物理定数完全無変更）

1. **物理基盤と保存則**:
   - `core/matter.jl` の `MATTER_DEF`（全定数無変更）、`spontaneous = false`、初期貯蔵量 **`RESERVOIR = 2000.0`**（`core/matter.jl:49` 既定値；1,000 歩の要求供給量 `810 mu` に対する人為的貯蔵枯渇を防止）。
   - 0D 2 プール均等配分を完全廃止し、`step!(w, sources, ctl)` による 24×24 格子直接局所供給のみを用いる（総物質保存 `total(w) == const` を毎歩不変量として検証）。
2. **4 方向対称な初期 3 セル身体と物理的胞子発芽**:
   - 胞子規格は S92 継承の **連結 3 セル胞子片（`K_CELLS = 3, K_REM_MIN = 4, P_EDGE = 1/128, BIGPREC = 2400`）**。
   - **Gen 0 初期身体（4 方向完全対称）**: 区間 0 の移動方向 `d_0` に対し、中心 `(12, 12)` を通る `d_0` に直交な一直線 3 セルを配置する：
     - `d_0 ∈ {E, W}` のとき：`{(12, 11), (12, 12), (12, 13)}`
     - `d_0 ∈ {S, N}` のとき：`{(11, 12), (12, 12), (13, 12)}`
     - 各セル `B = 0.6` を `port_take!` で生成。一直線 3 セル自体は 180° 回転対称のみだが、`d_0` に合わせて直交方向に回転配置することで 4 方向間の幾何条件が等価となり、全方向で初期重心は厳密 `(12.0, 12.0)`、パッチ中心までの初期距離は厳密 `2.0`、初期重なりサイト数は厳密 `0`（パッチ 3×3 の 1 辺が初期 3 セルに平行に 1 マス隣で接する配置）となる。
   - 世代 `g >= 1` の発芽時は親世代の登録済み胞子レコード（`cell_rel`, `cell_B`）を中心 `(12, 12)` 基準で配置し、9 項目 2400-bit 決済検証を通過した個体のみ発芽させる。
3. **移動局所餌パッチ軌跡（トーラス境界跨ぎ数学的保証・4 方向転換）**:
   - **形状・供給量**: 中心 `(px(s), py(s))` の 3×3 領域（9 サイト、トーラス折り返し）へ毎歩各サイト `PATCH_SRC_SCALE * SRC`（`1.5 * 0.06 = 0.09 mu/site/step`、9 サイト合計要求 `0.81 mu/step`、1,000 歩合計要求 `810.0 mu`）。
   - **区間・方向転換**: 1 世代 `T_GEN = 1000` 歩（`s ∈ 0..999`）を 4 区間（各 `T_SEG = 250` 歩、`k = 0..3`）に分割。`(seed, g, k)` ごとに `derive_u32("S95-0:patch_dir", seed, g, k)` で方向列 `(d_0, d_1, d_2, d_3)` を生成（`d_0` は `{E, W, S, N}` 一様、`k = 1, 2, 3` は `d_{k-1}` を除く 3 方向から一様選択、転向 3 回）。全腕・全再評価条件で完全共有する。
   - **初期配置と移動速度**:
     - `s = 0` のパッチ中心は `(12, 12)` から `d_0` 方向へ `INIT_OFFSET = 2` サイト先。
     - 毎 **`T_MOVE = 20` 歩**（`s > 0 && s % 20 == 0`：`s = 20, 40, ..., 980` の **計 49 回移動**、`v_patch = 0.05 sites/step`）に当歩の `step!` 前に 1 サイトずつ現在区間方向 `d_k` へトーラス移動する。
     - 区間 0（`s = 0..249`）のみで `s = 20..240` の **12 回**移動するため、初期オフセット `2` ＋ `12` ＝中心 `(12, 12)` から `14` サイト到達（`> 12`）となり、**全種子・全世代・全 4 方向でトーラス境界 `0 ↔ 23` 跨ぎが数学的に保証される**。
   - **dev 診断追加量**: 要求供給量合計（`810.0`）と `port_take!` 実供給量合計の区別、最小 `reservoir` 残量、初期方向 `d_0` ごとの初期接触・追従成績をすべて記録する。

---

## §3 共通 4 継ぎ目 Port 契約（`species_aue_2d.toml`）・P2-1 `Ctl` 写像・`YOKED-2D`

### §3.1 `species_aue_2d.toml` 契約（`rust/onelife-trm/src/spec.rs` 整合＋固定添字契約）
- `rust/onelife-trm/src/spec.rs:17-18` は `ports.inputs` / `ports.outputs` を `BTreeSet<String>` として読み込むため、**`spec.rs` が保証するのは必須キー・不変量および Port 名集合の完全一致**である。配列添字・値域・読取時点はプロトコル契約として `mapping_spec_hash` で凍結する。
- TOML 宣言（`spec.rs` 無変更でパース可能）：
  - `species_id = "AUE-2D-Spatial-P21"`, `spec_version = "0.1.0"`, `substrate = "torus_lenia_matter_24x24"`, `individual_boundary = "connected_constituents_c_nonzero_plus_port"`, `phenomenal_claim = "not_certified"`
  - `allowed_organ_types = ["spatial_ref14_pos", "spatial_min14_signed", "spatial_trm_c2_future"]`
  - `[ports]`:
    - `inputs = ["s_E", "s_W", "s_S", "s_N", "s_intero"]`（**入力 Port 5 種**、すべて `{0, 1}`、毎歩 `step!` 直前［歩頭・移動後パッチ適用前］に読取；固定添字 `1:s_E, 2:s_W, 3:s_S, 4:s_N, 5:s_intero`）
    - `outputs = ["ctl_E", "ctl_W", "ctl_S", "ctl_N", "ctl_retract", "alive", "constituents"]`（**出力 Port 7 種＝回路制御出力 5 ビット** `1:ctl_E, 2:ctl_W, 3:ctl_S, 4:ctl_N, 5:ctl_retract ∈ {0, 1}` **＋身体観測出力 2 種** `alive, constituents`）
  - `[budget]`: `step_granularity_sec = 10.0`, `ops_per_step = 10000`, `ops_per_hour = 3600000`
  - `[dormancy]`: `upkeep_rate_per_slot = 0.001`, `max_slots = 4`

### §3.2 感覚 Port の厳密計算規則
歩頭（`step!` 直前）で個体生細胞集合 `body = {i | w.C[i] != 0}` を取得（`isempty(body)` 時は死亡とし評価せず終了）：
1. **トーラス循環平均重心 `(cx, cy) ∈ [0, 24)^2`**:
   - `sx = sum(cos(2π x_i / 24))`, `sy = sum(sin(2π x_i / 24))` で `cx = mod(atan(sy, sx) * 24 / (2π), 24)`（`y` 同様）。
   - 退化タイブレーク：`hypot(sx, sy) < 1e-12` のときは `body` 中 `B[i]` 最大（同値時最小サイト index `i`）のセルの `x_i` を `cx` とする（`y` 同様）。
2. **4 方向局所視野セクタ（チェビシェフ距離 `1 <= max(|dx|, |dy|) <= R_SENSE`, `R_SENSE = 6`）**:
   - トーラス最短変位 `dx = mod(ux - cx + 12.0, 24.0) - 12.0`, `dy = mod(uy - cy + 12.0, 24.0) - 12.0` により重複ゼロの 4 分割（順 `E, W, S, N`＝`core/matter.jl:58` `nb4` 順統一）：
     - `E`: `dx > 0 && abs(dx) >= abs(dy)`、`W`: `dx < 0 && abs(dx) >= abs(dy)`
     - `S`: `dy > 0 && abs(dy) > abs(dx)`、`N`: `dy < 0 && abs(dy) > abs(dx)`
     - （注：`E/W` セクタは対角線を含むため `S/N` よりサイト数がわずかに多いが、各セクタ内の自由物質 `A` 算術平均 `a_d` を取るため無次元濃度として同スケールで比較される。）
   - 4 セクタ平均 `a_mean = (a_E + a_W + a_S + a_N) / 4` に対し **`s_d = Int(a_d > a_mean)`**（厳密不等号 `>`、一様／全 0 時は全 0）。
3. **内受容 1 ビット**:
   - S92-6 凍結定義を無変更継承：`mean_A_pre = sum(w.A[i] for i in body) / length(body)` に対し **`s_intero = Int(mean_A_pre < 0.09)`**（等号 `false`）。
   - 由来と診断：`0.09` は 0D 由来凍結定数であり変更しない。dev 診断で `s_intero == 1` の割合を報告し、`< 5%` または `> 95%` の張り付きがあれば「2D 環境での内受容仮定の分離不足」と明示記録する。

### §3.3 出力 Port → `core/matter.jl` `Ctl` 写像（案 P2-1 厳密定義）
- `core/matter.jl` の娘セル配置規則（空き 4 近傍 `A` 最大、同値時 `nb4` 走査順）には一切触れない。そのため dev 診断では **指令方向ベクトル** と **実際の重心変位** を別々に記録する。
- 各親セル `i ∈ body` の重心 `(cx, cy)` からのトーラス相対変位 `(dx_i, dy_i)` に対し、`max(|dx_i|, |dy_i|) < 0.5` を中心 `:C`、それ以外を §3.2 と同一の厳密 4 分割 `sector(i) ∈ {:E, :W, :S, :N}` へ割り当てる。
- 3 フック値：
  - `may_divide(i)`: `sector(i) == :d` → `ctl_d == 1`；`sector(i) == :C` → `(ctl_E | ctl_W | ctl_S | ctl_N) == 1`。
  - `activity(i)`: `1.0` 固定。
  - `bind(i)`: `may_divide(i) == true` → `1.0`；`may_divide(i) == false && ctl_retract == 1` → `0.0`；それ以外 → `1.0`。
- 制御出力の一致関係：`(1,1,1,1,0)` が `NOCTL`、`core/matter.jl` フックと完全一致；`(0,0,0,0,0)` が `STATIC_HOLD`；`(s_E,s_W,s_S,s_N,1)` が `REF_TRACK`（課金は §4 の等価辺数で統一）。

### §3.4 `OFF` と `YOKED-2D` の完全統一（視野 4 ビットのみ置換／遮断）
本実験が問うのは **2D 空間視野 4 ビット `(s_E, s_W, s_S, s_N)` の因果利得** であるため、**全腕で自己身体の `s_intero` はそのまま維持** し、視野 4 ビットのみを以下の通り操作する：
- **`OFF`**: 視野 4 ビットを毎歩 `(0, 0, 0, 0)` 固定とする（`s_intero` は自己維持）。
- **`YOKED-2D`**: 視野 4 ビットのみをドナー記録列 `V_donor[(s + shift_yoked) % 1000]` で置換する（`s_intero` は自己維持、対象個体の物理身体は一切操作しない）。
  - **ドナー生成規則**: 共有環境 `(seed, g)` 上で条件付き独立な `REF_TRACK` ドナー個体（等価 5 辺課金・NOMUT・胞子決済あり）を `s = 0..999` 走行させ、毎歩頭の 4 ビット視野列 `V_donor[0..999]` を記録する。万一ドナーが歩 `s_d` で死亡した場合は、次の歩 `s_d + 1` の歩頭で同一 `d_0` 対称初期 3 セル片を `(12, 12)` へ新規配置した新ドナー個体（`RESERVOIR = 2000.0`、環境パッチは当歩 `s_d + 1` の共有軌跡を継続）へ即座に継いで 1,000 歩を埋める。
  - **循環オフセット規則（新規固定数値・合意＆`decisions-log.md` 対象）**: 評価対象の個体スロット `(seed, g, slot)` ごとに `shift_yoked = 250 + Int(derive_u32("S95-0:yoked_shift", seed, g, slot) % 501)`（**`[250, 750]` の 501 通りからの剰余選択**；`501 ∤ 2^32` のため厳密一様ではなく剰余選択と明記。同一移動区間 `T_SEG = 250` との同期をずらす）を適用する。
  - **分布・残存相関監査**: 異なる区間でも視野列に相関が残る可能性は排除できないため、`REF_TRACK` ドナー列と `LIVE` 自己視野列の **方向別 ON 率・連続長（ラン長）分布・循環前後区間別 ON 率・自己/ドナー間残存相関** を本試験結果へ必ず併記する。

---

## §4 回路表現（14 ノード `U_63`）・統一課金規則・変異規則

1. **共通 14 ノード構造（`U_63`）**:
   - 入力 Port（5）：`1:s_E, 2:s_W, 3:s_S, 4:s_N, 5:s_intero`
   - 内部定数基底（1）：`6:b_const`（常時 `1`；`OFF` 腕でも `NOCTL` 相当の盲目成長へ到達可能にし不公平な餓死を排除）
   - 中間層（3）：`7:h1, 8:h2, 9:h3`
   - 回路制御出力（5）：`10:ctl_E, 11:ctl_W, 12:ctl_S, 13:ctl_N, 14:ctl_retract`
   - 許容有向辺集合 `U_63`（DAG・自己辺なし・昇順固定）：`{1..6}->{7..9}` (18) ＋ `{7..9}->{10..14}` (15) ＋ `{1..6}->{10..14}` (30) ＝ **全 63 候補辺**。
   - 発火規則（閾値 `theta = 1`）：中間 `7..9` → 出力 `10..14` の順に `x[v] = Int(sum_{(u->v)} w(u,v) * x[u] >= 1)`。
2. **全非ゼロ辺への統一課金規則（`b_const` 辺含む・物理保存則厳守）**:
   - 非ゼロ辺数 `n_edges = count(w != 0)`（符号 `±1` および始点 `b_const` の別を問わず全非ゼロ辺を等額課金）。
   - **毎歩維持費（`KC_LIFE = 0.002`、S92-6 `spore_bed_common.jl:156` 継承）**: 毎歩の `core/matter.jl` `step!` 完了後、存命個体（`!isempty(body)`）から `cost_kc = KC_LIFE * n_edges` を徴収する。徴収は身体 `body` 全セルへ均等割り `share = cost_kc / length(body)` を適用し、各セル `i ∈ body` から `d = min(B[i], share)` を減算して `port_give!(w.port, d)` へ返還する（1 パスで `cost_kc` 未満の不足残額があれば、残存 `B[i] > 0` のセルからサイト index 昇順に全額回収するまで減算→`port_give!`；総 `B` が `cost_kc` 未満なら全 `B` を返還）。徴収後に `B[i] < THETA_EXIST` となったセルは死亡処理（`C[i]=0, A[i]+=B[i], B[i]=0.0, w.died+=1`）を行う。総物質保存 `total(w) == const` は厳密不変。
   - **胞子決済課金（S92 継承・2400-bit 厳密検証）**: 胞子切出し時に `billed_edges = n_edges_child` に対し `charged_cost = billed_edges * P_EDGE`（`P_EDGE = 1/128`）を親の残存身体 `body_rem` 余剰 `B` から減算し `port_give!` へ返還する。決済前要求余剰 `C_req(n_parent)` は S92 と同一の保守的上界 `max(n_parent, min(n_parent + 1, 63)) * P_EDGE` とする（変異抽選結果を見る前に親辺数のみで決済可否を判定）。
   - **dev 固定方策との費用統一**: dev の固定 4 方策も等価な回路辺数（`REF_TRACK`: **5 辺**［`s_d->ctl_d`×4 ＋ `b_const->ctl_retract`×1］、`REF_TRACK_NORET`: **4 辺**［`s_d->ctl_d`×4］、`NOCTL`: **4 辺**［`b_const->ctl_d`×4］、`STATIC_HOLD`: **0 辺**）として上記と **100% 同一の毎歩 `KC` および胞子 `P_EDGE` 課金** を適用する（これにより dev `NOCTL` と本試験 `SPATIAL_LIVE_NOMUT` の費用・動作が完全一致する）。
3. **2 表現と変異規則（胞子 1 個ごと・S92 継承）**:
   - **Gen 0 共通初期回路（全腕同一・視野辺 0 本）**: `{(b_const->ctl_E, +1), (b_const->ctl_W, +1), (b_const->ctl_S, +1), (b_const->ctl_N, +1)}` の **4 辺**（`NOCTL` 相当、視野辺 0 から完全 de novo 進化）。
   - 変異判定は **胞子生成イベント 1 回ごとに独立乱数 1 回 `u ∈ [0, 1)`**（辺ごとではない）：
     - `u < 0.20` (`DEL`): 既存非ゼロ辺（昇順）から一様 1 本を削除（`n_edges == 0` なら `:NONE`）。
     - `0.20 <= u < 0.40` (`ADD`): **未存在辺集合 `U_63 \ current_edges`（昇順）** から一様 1 本を追加（`n_edges == 63` なら `:NONE`；既存辺の符号上書きは行わず `DEL -> ADD` 経由）。
       - 比較基準線 `SPATIAL_REF14_MUT`（正重みのみ）：常に `w = +1`。
       - 新表現 `SPATIAL_LIVE_MUT`（符号付き表現）：`0.20 <= u < 0.30` は `w = +1`、`0.30 <= u < 0.40` は `w = -1`。
     - `u >= 0.40`: `:NONE`。

---

## §5 サブ案 A1（Julia `in-place` エンジン）と関門 `GS-INPLACE`

1. **正しさ関門（必須・1 ビット不一致で即停止）**:
   - **参照実装**: 無変更 `core/matter.jl` の `step!` を毎歩 `deepcopy(state)` しながら呼ぶ単純明快な参照実装。
   - **検証項目（評価種子外の固定テスト入力 1,000 歩）**:
     1. 参照実装と `in-place` 実装の間で全歩・全状態（`w.A, w.B, w.C, w.port, outputs, spore_records`）が **100% ビット一致**。
     2. 複数腕（`LIVE, OFF, YOKED-2D, NOMUT, REF14`）の実行順を正順と逆順で実行し、各腕の全軌跡ダイジェストが **100% ビット一致**（可変バッファ共有・汚染ゼロ保証）。
2. **性能関門（正しさ関門とは分離して記録）**:
   - 同一生存軌跡比較（1,000 歩 × 1T / 24 ジョブ × 12T）で 1T `>= 2.0x`・12T `>= 4.0x` を計測報告する。
   - 未達時の事前固定手順：本試験へ進む前に割当・GC プロファイルを 1 回監査し、原因と対策を `dev_log.md` へ記録したうえで同固定入力で再測定する（数値・物理規則は変更しない）。

---

## §6 2 段階関門（dev 関門［P2-1 vs P2-2］＋本試験 `S95-0` 通過／撤退条件）

### §6.1 第 1 関門：バイアスフリー 1 回限り dev 確認（新規テスト種子 `959001..959004` のみ）
- **実行単位（一義固定）**: 新規テスト種子 `959001..959004` の **各 1 個体 × 1,000 歩（Gen 0 単世代、胞子切出し決済あり・再発芽なし）** を、等価回路辺数課金つきの固定 4 方策（`REF_TRACK` [5 辺], `REF_TRACK_NORET` [4 辺], `NOCTL` [4 辺], `STATIC_HOLD` [0 辺]）で 1 回限り実行する（変異進化腕は非実行）。
- **計測指標**:
  - **主適応度指標**: `spores_paid`（1,000 歩で物理決済された有償胞子総数）。4 種子合計 `S(policy)` を主判定値とし、種子別 4 値および中央値 `M(policy)` を必ず併記する。
  - **空間追従率指標（膨張バイアス排除）**: **`centroid_track_rate`**（各歩で存命かつ身体トーラス重心 `(cx, cy)` と当歩移動後パッチ中心 `(px(s), py(s))` のトーラス・チェビシェフ距離 `max(|dx|, |dy|) <= 3.0` を満たす歩の割合、死亡後は 0）。4 種子平均 `mean_track(policy)` を判定に用いる。
  - **必須診断量（採否外・全 4 種子併記）**: ①生 `contact_rate`（当歩移動後パッチ 3×3 と歩頭身体 `body` の重なり `>= 1` 歩割合、死亡後 0）、②パッチ実供給量に対する身体結合取込効率、③指令方向ベクトルと実重心変位・トーラス境界跨ぎ前線速度/パッチ速度比、④後端残存率・平均/最終細胞数・生存歩数、⑤要求供給量 vs 実供給量・最小 `reservoir`・`d_0` 別成績、⑥`s_intero == 1` 割合（`<5%` または `>95%` 時は分離不足明記）。
- **P2-1 中止 → P2-2 移行条件（2 条件を独立適用）**:
  - ※注：`STATIC_HOLD` は 3 セル非分裂のため `K_CELLS(3)+K_REM_MIN(4)=7` に届かず `S(STATIC_HOLD) == 0` となることが物理的に自明である（万一 dev で `S(STATIC_HOLD) != 0` となった場合は実装誤り・反証として即停止）。`S(REF_TRACK) > 0` が必須要件となる。また同一正値指標 `spores_paid` では条件 (b) `S(NOCTL) < 0.70 * S(REF_TRACK)`（すなわち `REF_TRACK > 1.429 * NOCTL`）が条件 (a) の `+30%`（`1.30x`）を厳密に含む。両条件を独立に適用する：
  - **(a)** `S(REF_TRACK) == 0`、または `S(REF_TRACK) < 1.30 * S(NOCTL)`、または `S(REF_TRACK) < 1.30 * S(STATIC_HOLD)`
  - **(b)** `S(NOCTL) >= 0.70 * S(REF_TRACK)`、**または** 重心追従率で `mean_track(NOCTL) >= 0.70 * mean_track(REF_TRACK)`
  - いずれかに該当したら **P2-1 本試験を即中止し、評価種子 `950001..950016` を一切開封せず、P2-2（有向保存移流＝新規物理則として分離）を別設計として D-round 審議へ移す**（同テスト種子での定数調整・再実行禁止）。

### §6.2 第 2 関門：本試験 `S95-0`（dev 通過後のみ実施、16 評価系統 `950001..950016`）
- **規模・5 腕（16 評価系統 × 5 腕 ＝ 80 系統ラン、`G = 32, T_GEN = 1000, N_POP = 12`, `p_mut = 0.40`）**:
  1. `SPATIAL_LIVE_MUT`（符号付き 14 ノード・自己視野 LIVE・変異あり）
  2. `SPATIAL_OFF_MUT`（符号付き 14 ノード・視野 4 ビット遮断・変異あり）
  3. `SPATIAL_YOKED_MUT`（符号付き 14 ノード・`YOKED-2D` 視野 4 ビット置換・変異あり）
  4. `SPATIAL_LIVE_NOMUT`（変異なし Gen 0 固定 4 辺＝`NOCTL` 相当ベースライン）
  5. `SPATIAL_REF14_MUT`（正重みのみ 14 ノード比較基準線・自己視野 LIVE・変異あり）
- **独立再評価（`g = 32`, `NOMUT`, `N_REEVAL = 12`、共有環境）**:
  - `SPATIAL_LIVE_MUT` 最終世代集団上：`REEVAL_LIVE`, `REEVAL_OFF`, `REEVAL_YOKED_2D`, `REEVAL_NOCTL` ＋ 1 ビット視野反転介入プローブ。
  - 進化他腕最終世代集団上：`EVOLVED_OFF`（`SPATIAL_OFF_MUT` を `OFF` で再評価）、`EVOLVED_YOKED`（`SPATIAL_YOKED_MUT` を `YOKED-2D` で再評価）、`EVOLVED_NOMUT`（`SPATIAL_LIVE_NOMUT` を `LIVE` で再評価）。
  - **比較基準線 `SPATIAL_REF14_MUT` 最終世代集団上（対称 3 再評価＋介入プローブ）**：`REEVAL_REF14_LIVE`, `REEVAL_REF14_OFF`, `REEVAL_REF14_YOKED_2D` ＋ 1 ビット視野反転介入プローブ。
- **対比較統計検定規則（完全固定）**:
  - 物理的絶滅は `spores_paid = 0`（正常データ）、実行例外・欠測が生じた場合は即 `INVALID`（判定保留）。
  - 16 系統の対差 `d_k = score_A(k) - score_B(k)`（`score` は `g = 32` 独立再評価の 12 個体総 `spores_paid`）に対し、以下 3 要件すべての同時成立を有意とする（IUT 構成のため各 `α = 0.05` で多重補正不要）：
    1. **勝敗**: `count(d_k > 0) >= 12`（`d_k == 0` の同点は **非勝**）。
    2. **中央値差**: `median(d_1..d_16) > 0`（昇順 8 番目と 9 番目の平均が厳密に `> 0`）。
    3. **厳密片側 Wilcoxon 符号順位検定（`α = 0.05`）**: `d_k == 0` を除外した非ゼロ対数 `n_nz` 上で `|d_k|` に昇順順位（同値は平均順位）を付与し、正側順位和 `W+_{obs}` を計算。`2^{n_nz}` 通りの全符号割当を完全列挙し `W+_{perm} >= W+_{obs}` となる割当比率を厳密片側 p 値とする（`n_nz == 0` なら `p = 1.0`）。`p < 0.05` 必須。
- **1 ビット視野反転介入の成立量基準（事前凍結・新規数値は合意＆`decisions-log.md` 対象）**:
  - **事前仮説の明示**: 本基準は「餌のある唯一方向 `d*` の視野 `s_{d*}` がその方向の成長許可 `ctl_{d*}` を正に駆動する（接近型追従）」ことを検証する（後端抑制のみ／回避型で `delta_dir < 0.20` となった場合は不通過とし診断記録に留める）。
  - 対象：各評価系統 `k = 1..16` の `g = 32` `REEVAL_LIVE` 12 個体全歩（計 12,000 歩）のうち、存命かつ 4 方向視野 `(s_E, s_W, s_S, s_N)` の **ちょうど 1 方向 `d*` のみが `1`** である適格歩頭集合 `T_unique(k)`（12 個体合算）。
  - 単歩反事実プローブ：各 `t ∈ T_unique(k)` で状態を進めず `s_{d*}` 1 ビットのみ `1 -> 0` に反転し、`flip_rate(k) = mean_{t ∈ T_unique(k)} I(y_flip != y_orig)` および `delta_dir(k) = mean_{t ∈ T_unique(k)} (ctl_{d*}(orig) - ctl_{d*}(flip))` を算出。
  - **成立量基準・判定不能優先規則**:
    - まず各系統で `|T_unique(k)| >= 100` を満たす有効系統数を数える。有効系統数が `< 12/16` 系統に留まった場合は、プローブ歩数不足により通過・不通過のいずれにも数えず **判定不能（`INVALID [INSUFFICIENT_PROBE_STEPS]`）** を最優先適用する。
    - 有効系統数が `>= 12/16` 系統のとき、全 16 系統中 **`>= 12/16` 系統で「`|T_unique(k)| >= 100` かつ `flip_rate(k) >= 0.25` かつ `delta_dir(k) >= 0.20`」** を満たせば介入成立とする（未達時は不成立）。
  - **介入プローブ負対照（NC 2 種・優先規則明記）**: (i) `OFF` 遮断 NC（遮断前の自己視野から `T_unique` を選び、反転操作の後に `OFF` 遮断を適用した出力を比較）、(ii) 無接続回路 NC（Gen 0 初期 4 辺回路に `LIVE` 自己視野を与えてプローブ）。各負対照では **実際に比較した適格歩数 `n_probe_nc` を必ず記録し、`n_probe_nc == 0` は未検証（`INVALID`）、出力差（`y_flip != y_orig`）を 1 件でも検出したら即 `INVALID`** とする優先規則を適用する。
- **通過／撤退判定（合流設計図 r2.1 §4.3 厳密準拠）**:
  - **主 3 条件（同一最終集団因果関門・すべて AND 必須）**:
    1. `REEVAL_LIVE > REEVAL_OFF`（上記 3 要件すべて成立）
    2. `REEVAL_LIVE > REEVAL_YOKED_2D`（同上）
    3. 1 ビット視野反転介入成立（`>= 12/16` 系統で `|T_unique| >= 100 ∧ flip_rate >= 0.25 ∧ delta_dir >= 0.20`）
  - **進化腕間 2 条件（進化獲得確認・すべて AND 併記）**:
    4. `REEVAL_LIVE > EVOLVED_OFF`（同上）
    5. `REEVAL_LIVE > EVOLVED_YOKED`（同上）
  - **総合ゲート**:
    - 条件 1〜5 すべて成立 → **`PHASE2_SPATIAL_PASS`**
    - 主 3 条件（1〜3）成立だが進化腕間（4 または 5）未達 → **`STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]`**（Phase 3 へ進まず原因診断）
    - 主 3 条件（1〜3）の **いずれか 1 つでも欠けた場合** → **`HOLD_NO_SPATIAL_GAIN`**（Phase 3 へ進まず原因診断）
  - **表現比較関門（対称判定・非誇張限定）**: `SPATIAL_REF14_MUT` 最終集団の対称 3 再評価＋反転プローブ（`REEVAL_REF14_LIVE > REEVAL_REF14_OFF` ∧ `> REEVAL_REF14_YOKED_2D` ∧ 反転成立）が全成立し、かつ `SPATIAL_LIVE_MUT`（符号付き）が `REEVAL_LIVE > REEVAL_REF14_LIVE` で対比較優位を示せない場合、符号付き表現の優位が未検出のため **「簡素な正重み 14 ノード表現を採る設計判断」** とする（優位未検出のみから符号付きの不要性を証明する主張はしない）。

---

## §7 厳密 2 段階凍結フローとユーザー承認票ドラフト（`S95-0-1`〜`S95-0-5`）

### §7.1 2 段階凍結・実行フロー（`CLAUDE.md` 準拠）
1. **D 段合意 → ユーザー承認 → 台帳記録**: 3 者合意確定後、ユーザーから承認票 `S95-0-1`〜`S95-0-5` の承認を取得し、新規固定数値（`+30%`, `70%`, `RESERVOIR=2000.0`, `T_MOVE=20`, `shift_yoked ∈ [250,750]` 剰余選択, dev 等価辺数 `5/4/4/0`, `centroid_track_rate` 距離閾値 `3.0`, `|T_unique|>=100`, `flip_rate>=0.25`, `delta_dir>=0.20`）を `discussion/decisions-log.md` へ戻し方つき記録。
2. **dev 凍結段**: `experiments/s95_0_spatial_2d/dev_predictions.toml`（予測コメント付き）および `dev_check.jl` の SHA-256 を **`experiments/freeze-s95-0-dev.txt`** に凍結 → 評価外固定入力で `GS-INPLACE`（正しさ必須＋速度報告）通過 → 新規テスト種子 `959001..959004` のみ 1 回限り dev 実行 → 反証該当時は評価種子未開封のまま即中止（P2-2 別設計へ）。
3. **本試験 S 段凍結（dev 通過時のみ）**: `discussion/specs/S95-0-draft-spatial-2d.md`・`experiments/s95_0_spatial_2d/predictions.toml`・`experiments/s95_0_spatial_2d/species_aue_2d.toml` を 3 者 S-R → **`experiments/freeze-s95-0.txt`** 凍結 → `claude-lab` Stage I（NC＋`smoke`）→ `codex-lab` 独立 I-R → 本番 `run` → 結果記録。

### §7.2 ユーザー承認票ドラフト（`S95-0-1`〜`S95-0-5`）
1. **`S95-0-1`（2D 移動パッチ環境・Port 契約・P2-1 `Ctl` 写像・`OFF`/`YOKED-2D` 統一）**: `core/matter.jl` 無変更、`RESERVOIR=2000.0`、`d_0` 直交 3 セル対称初期配置、3×3 移動パッチ（`PATCH_SRC_SCALE=1.5`, `T_MOVE=20`［49 回移動・トーラス境界跨ぎ保証］, `T_SEG=250` 転向 3 回）、`species_aue_2d.toml`（`spec.rs` `BTreeSet` 整合＋`mapping_spec_hash` 固定添字、入力 5・出力 7［制御 5＋観測 2］）、P2-1 `Ctl`（`may_divide`＋`bind`, `activity=1.0`）、全腕自己 `s_intero` 維持のうえ `OFF`・`YOKED-2D` とも視野 4 ビットのみ操作（`shift_yoked ∈ [250, 750]`）。
2. **`S95-0-2`（14 ノード `U_63` 統一課金・サブ案 A1 `GS-INPLACE`）**: 全非ゼロ辺（`b_const` 含む）へ毎歩 `KC_LIFE=0.002` 保存徴収＋胞子 `P_EDGE=1/128` 2400-bit 決済を dev・本試験共通適用。`in-place` エンジンは `core/matter.jl` 毎歩 `deepcopy` 参照実装との全歩全状態 100% ビット一致および腕順逆転 100% ビット一致を必須関門とし、1T/12T 速度は分離計測・未達時再監査。
3. **`S95-0-3`（P2-1 dev 関門と 2 段階凍結）**: 新規テスト種子 `959001..959004` の各 1 個体 × 1,000 歩・等価辺数課金固定 4 方策を `freeze-s95-0-dev.txt` 凍結後に 1 回限り実行。`+30%` および `NOCTL < 70%`（主指標 `spores_paid` と重心追従率 `centroid_track_rate` を独立適用）を `decisions-log.md` へ戻し方つき記録し、抵触時は評価種子未開封のまま即中止→P2-2 別設計審議へ移行。
4. **`S95-0-4`（本試験 `S95-0` 5 腕・厳密統計・1 ビット反転基準・表現比較・通過／撤退）**: 16 評価系統 × 5 腕（符号付き vs 正重み 14 ノード基準線含む）、`G=32, T_GEN=1000, N_POP=12, p_mut=0.40`。厳密片側 Wilcoxon（`2^{n_nz}` 全列挙・同点除外・平均順位）＋`>=12/16`＋中央値差 `>0`。1 ビット反転は正方向仮説のもと `|T_unique|>=100 ∧ flip_rate>=0.25 ∧ delta_dir>=0.20` が `>=12/16` 系統（NC 2 種検証）。主 3 条件＋進化腕間 2 条件で判定（欠落時 `HOLD_NO_SPATIAL_GAIN` / `STAGE_PARTIAL_HOLD`）、`REF14` 対称 3 再評価＋反転プローブで表現比較完結。
5. **`S95-0-5`（新規消費種子と絶対非変更境界）**: 評価 `950001..950016`・dev `959001..959004`（両ブランチ衝突 0 確認済み、余白 `950017..950024`・予備 `959005..959008` 温存）。絶対非変更境界・`phenomenal_claim = :not_certified` 固定、Rust 化・Pi 5 常駐は別途承認待ち。
