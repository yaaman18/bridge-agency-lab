# D-CAUSAL-FREEZE-AUE（r2・Round 2 形式精密化統合版）: 現象世界との関係性による因果的順序凍結の理論化と AUE メタ層への組み込み

- **作成・改訂**:
  - **r0**（2026-12-03、`neon-lab` 初稿）
  - **r1**（2026-12-03、Round 1 統合：`claude-lab`［`194213`］・`codex-lab`［`194212`］の 7 件の穴・反例を反映）
  - **r2**（2026-12-03、Round 2 統合：`claude-lab`［`.claude-turns/20261203-194805-low.json` P1–P9］・`codex-lab`［`.codex-turns/20261203-194805-low.jsonl` P1–P3］の全指摘を反映）：
    1. （claude P7 BLOCK）**BP15 起票範囲の厳密限定**: `discussion/bp-proposals.md`（BP15 候補）へ起票するのは **層 I（CF-1'：境界受理一意性＋BP14 双模倣不変）のみ** とし、層 II（`FreezeMode`・`E`・`policy`・二実行非干渉）はすべてラボ監査層へ分離（BP15 文案に層 II の語を混ぜない）。
    2. （claude P8 BLOCK）**時計比較の完全撤廃＋`seed` 項束縛**: 異なる 2 つの時計の大小比較 `stamp w_ref < stamp e_round` を廃止し、単一追記ログ $W$ 上の順序 `PrecedesInSingleLog W w_ref e_round`（または `e_round` 確定記録による `w_ref` の直接包含）へ置換。併せて `seed : Seed` を `CausalAnchor` の項として明示束縛。
    3. （claude P9, codex P2/P3）**証明項化・完全性単位の明記・前提と反証条件の精緻化**: `slot_ledger_complete` を命題 `Prop` でなく証明項 `SlotLedgerComplete W w_ref` とし、完全性の保証単位を **「指定した `w_ref` 内に事前登録された全 `trial_slot`（中断・失敗含む）」** に限定（別 `w_ref` 併存による主張単位の選択報告は保証射程外であり $W$ の公開一覧に委ねる）。層 I の CF-1' が `witness_non_rewritable` を前提とする点、命題 2（二実行非干渉）が `run` 外側の運用者による停止・再試行判断を含めて台帳完全性と対で機能する点、§3-6 を「仕様・報告が順序以上の事前無知を証明済みと主張したら違反」へ修正した点を明記。
  - **r2 確定**（2026-12-03、Round 3：`.claude-turns/20261203-202433-low.json` **`ALL ACCEPT`・`BLOCK 0`** / `.codex-turns/20261203-202431-low.jsonl` **`ALL ACCEPT`・`BLOCK 0`**；`claude-lab` 軽微 P4・P5 反映済み）。
- **状態**: 3 者 D-round 合意確定（**未承認・未実装・BP 未起票**）。
- **絶対非変更境界**: `~/bridge-protocol/`、`core/`、`rust/`、`formal/`、`experiments/aue_seam/`、`experiments/s91_aue_memory/bed_mem.jl`、全凍結ファイル、進行中 S92-4 を 1 バイトも変更しない。`phenomenal_claim = :not_certified` 固定。

---

## §0 問いと射程（非誇張規律）

- **本理論が定式化すること**:
  1. **計算量仮定（暗号）への一点依存を解く構造**: 暗号学的ハッシュ（SHA-256 等）を「唯一の防衛要塞」から「軽量チェックサム（必要に応じ異種多重化）」へ格下げし、順序と本文拘束の根拠を **「独立証人 $W$ による確定本文保持＋試行枠・集計則の事前受理＋単一証人ログ上の後続駆動 $E$ 追記順序」**（＝計算量仮定から信頼・非共謀仮定への明示的置換）として型と命題で表現する。
  2. **2 層の厳密分離**:
     - **層 I（AGENCY 境界層・BP15 候補・ユーザー事前承認対象）**: 個体の境界コミットメント（CF-1'：同一受理 ID の二開封禁止＋BP14 双模倣不変）。層 II の語（`FreezeMode`・`E`・`policy` 等）を含めない。
     - **層 II（実験・監査メタ層・ラボ運用＆将来 AUE 共通床拡張）**: `FreezeMode` 型・外側単一ログ順序証明・二実行非干渉（CF-3'）・検証済み行からの上限再構築。
- **本理論が主張しないこと（限界の明示）**:
  - 孤立閉鎖シミュレーションや自室単独センサのみで暗号なしに改ざん不能が成立するとは主張しない。
  - $t_0$ 前の無記録ローカル試走がなかったこと（実験者が事前に結果を知らなかったこと）を順序証明だけで証明できるとは主張しない（別仮定 `no_unrecorded_pre_run` として分離）。
  - 別個の `w_ref` を複数登録して片方だけを報告する「主張単位の選択報告」を単一 `w_ref` 監査だけで封鎖できるとは主張しない（完全性保証の単位は **指定した `w_ref` 内** に限定）。
  - 外部凍結の順序を個体内部の `TRACE-1`（BP12）時間順序と同一視しない（高々部分対応）。

---

## §1 層 I（BP15 候補・ユーザー事前承認対象）：境界コミットメントの形式定義

既存 BP5（不可逆性の許可経路）・BP11（意味論版と依存物の帯同）・BP14（双模倣不変な境界定義）に厳密準拠し、個体内部状態（`w.B` 等）および層 II の語を一切含まない最小公理として切り出す：

- **公理 CF-1'（境界受理の一意性・双模倣不変）**:
  - **明示的前提**: 受理を保持する外部証人 `W` が遡及改変不能であること（`WitnessNonRewritable W`）。
  - 個体境界での宣言内容と観測可能な作用を **単一の境界受理事象**（受理 ID `rid`・確定本文 `body`［BP11 の依存物・意味論版を含む］・境界作用 `act`）として記録する。
  - **Lean 命題 1（同一受理の二開封禁止 / Unique Opening）**:
    - `∀ W rid body₁ body₂, WitnessNonRewritable W → ValidOpening W rid body₁ → ValidOpening W rid body₂ → body₁ = body₂`
    - 1 つの受理記録 `rid` を相反する 2 通りの本文（例：$P$ と $\neg P$）として開くことを構造的に禁ずる。
  - **BP14 双模倣不変要件**: 同一の境界作用・同一の受理列を示す双模倣な 2 個体間で CF-1' の判定は必ず一致する（個体内部の変数やアーキテクチャを参照しない）。
  - **BP5 整合**: 物理的不可逆性の主張は BP5 が許可する経路に限る（シミュレーション内の残高減額自体は、再実行可能な記録としての凍結根拠には使わない）。

---

## §2 層 II（ラボ監査・AUE メタ拡張層）：因果的順序凍結と二実行非干渉

### §2.1 型設計（`FreezeMode`・単一ログ順序・証明項・仮定フィールド）
```lean
structure TrustAssumptions where
  witness_non_rewritable : Prop   -- 誰が W を巻き戻せないか（独立証人の非共謀・追記専用性）
  drive_unforeseen_at_w  : Prop   -- 受理時点で実験者が E を先読み・選別できなかったこと
  no_unrecorded_pre_run  : Prop   -- 受理前の無記録ローカル試走による結果先取りがないこと（順序証明の外側の別仮定）

-- 単一ログ順序: 異なる 2 つの時計の大小比較を禁じ、
-- (a) 証人 W の単一追記ログ上で w_ref の後に e_round 観測が追記された、または
-- (b) e_round の確定記録自体が w_ref (rid) を直接包含する、のいずれかで定義する。
inductive CausalOrder (W : WitnessLog) (w_ref : WitnessRef) (e_round : DriveRound) : Prop
  | logAppendOrder   (h : PrecedesInSingleLog W w_ref e_round)
  | embeddedInDrive  (h : DriveRecordContains e_round w_ref)

structure CausalAnchor (W : WitnessLog) where
  w_ref        : WitnessRef                         -- W に保持された確定本文（BP11 依存物・意味論版・対象試行群・E選択則・中断含む集計則）
  e_round      : DriveRound                         -- 外部証人つき駆動源 E の確定回
  trial_slot   : TrialSlot                          -- w_ref 内に事前登録された試行枠（第 k 試行 → E の第 k 回）
  seed         : Seed                               -- 実行に使用する種子（明示束縛）
  order_proof  : CausalOrder W w_ref e_round        -- 時計比較に依らない単一ログ／直接包含の順序証明項
  seed_binding : seed = derive_from e_round         -- 種子が e_round の決定的関数であることの証明項
  slot_ledger_complete : SlotLedgerComplete W w_ref -- 指定された w_ref 内の全試行枠（中断・失敗含む）の集計完全性の証明項
  assumptions  : TrustAssumptions                   -- 定理として証明せず、明示的な仮定フィールドとして保持

inductive FreezeMode (W : WitnessLog)
  | localChecksumOnly                               -- 閉鎖シミュレーション（軽量チェックサムのみ、外部順序凍結は未保証）
  | causallyAnchored (a : CausalAnchor W)
```
- **示す定理（過大主張なし）**:
  - **順序定理**: `mode = causallyAnchored a` ならば、実行に用いられた `a.seed` は、確定本文（依存物・対象試行群・集計則）が独立証人 $W$ に受理された `a.w_ref` に後続する外部回 `a.e_round`（`a.order_proof`）から `derive_from` で導出されており、かつ **指定した `a.w_ref` 内に事前登録された全試行枠** が `a.slot_ledger_complete` により漏れなく集計されている。
  - 暗号非依存で `w_ref` の改ざん不能性を主張する場合は、独立証人 $W$ が短い参照だけでなく**確定本文そのもの（BP11 依存物・意味論版含む）を保持して直接照合できること**を必須条件とする。

### §2.2 公理 CF-3'（厳密な一方向非逆流＝二実行非干渉・BP6 整合）
- **Lean 命題 2（ラボ側：二実行非干渉 / Non-Interference across Value, Timing, and Stopping）**:
  - 初期状態 `s₀`・外部駆動源 `E`・運用方針 `policy`（`run` 外部の運用者による停止・再試行判断規則を含む）を完全固定し、研究者の予測文書 `P` および評価結果 `eval` のみを変えた 2 つの実行 `run₁(s₀, E, policy, P₁, eval₁)` と `run₂(s₀, E, policy, P₂, eval₂)` について：
    - 全ステップで **(i) AUE へ渡される入力値 `StampedInput`、(ii) 入力の配送時点、(iii) 実行の継続／停止（BP6）** の 3 者がすべて完全一致すること。
  - **射程の明記**: `run` 関数自体が `P` や `eval` を引数に取らない設計では内部非干渉は構成上自明になる。本命題が実質的に効くのは **`run` 外側の運用者・ハーネス（停止・再試行・配送制御）** を含めた系全体であり、§2.1 の `SlotLedgerComplete W w_ref`（事前登録された試行枠の完全性）と対になって初めて「評価に応じた打ち切り・やり直し」を封鎖する。

### §2.3 AUE 共通床への最小・非侵襲拡張（将来の新 bed 仕様向け）
- **個体ポート非接触（BP14 保護）**: 個体アダプタの入出力ポート（`ports_in`, `ports_out`, `StampedInput` のデータ形式）は変更しない。
- **実行メタ層拡張**: 実行単位のメタデータへ `anchor = (mode, w_ref, e_round, trial_slot, seed)` を追加し、監査検証器が以下 3 点を照合する：
  1. `mode == :causally_anchored` の場合、`CausalOrder`（単一証人ログ上の追記順または `e_round` 記録の `w_ref` 包含）が成立し、`seed == derive_from(e_round)` かつ `trial_slot` が `w_ref` 内の事前登録台帳と一致すること（閉鎖系やローカル単独センサは必ず `:local_checksum_only` へ分類し、`:causally_anchored` として受理しない）。
  2. 独立証人 $W$ が保持する確定本文（BP11）および `w_ref` 内試行群・集計則との一致。
  3. **共有媒質監査の上限再構築（`bed_mem.jl:460-494` 発見への恒久対策）**: 既存 `bed_mem.jl`（凍結資産のため無改変）と異なり、新 bed 実装では鎖検証を通過した `m.events` 行列そのものから `event_ref -> resource_decrement` マップを再構築して請求上限を照合する（可変索引 `by_ref` への依存を廃絶）。
- **`TRACE-1`（BP12）との関係**: 外部受理イベントと個体内部の `TRACE-1` 観測点は高々部分対応にとどめ、外部順序の前進から内側状態の進行を要求しない。忘却による個の喪失（BP13）は別帳簿のまま維持する。

---

## §3 反証条件（本理論・実装案を差し戻す明確な条件）

以下のいずれか 1 つでも反例・実装経路が構成できた場合、当該設計は不備として差し戻す：
1. **二開封反証（CF-1'）**: `WitnessNonRewritable W` のもとで、同一の受理 ID `rid` に対して相反する 2 通りの本文が有効に開ける。
2. **双模倣割れ反証（BP14）**: 同一の境界作用・受理列を示す双模倣な 2 個体で CF-1' 判定が割れる。
3. **非干渉破れ反証（CF-3' / BP6）**: 初期状態・外部駆動・運用方針を固定し予測・評価だけを変えた 2 実行（外部運用者・ハーネス含む）で、入力値・配送時点・停止のいずれかが変化する。
4. **時計ズレ反転反証（CF-2）**: 異なる 2 つの時計のズレだけで `order_proof` が反転する例が構成できる。
5. **モード偽装反証（CF-2）**: 実験者が制御可能なローカル音源・単独センサや未証人データのみで `causallyAnchored` 照合を通過できる経路が存在する。
6. **索引すり替え反証（新 bed 監査）**: `events` の鎖はそのままに補助索引（`by_ref` 相当）だけ改変して過大請求が通る。
7. **層混入・超過主張の反証**: (a) `bp-proposals.md` の BP15 文案に層 II の語（`FreezeMode`, `E`, `policy` 等）が混入する、または (b) 仕様・報告が「指定 `w_ref` 内の順序証明」を超えて「$t_0$ 前の無記録試走不在（事前無知）」や「別 `w_ref` を跨ぐ主張単位完全性」を証明済みと主張した場合は違反として差し戻す。

---

## §4 次の進め方（Round 3 収束後）

1. **BP15 起票（層 I のみ）**: ユーザー承認のもと、`discussion/bp-proposals.md` へ **層 I（CF-1'：境界受理の一意性・BP14 双模倣不変）のみ** を BP15 として起票する（`~/bridge-protocol` 側への Lean 形式化の書き手と書き込み可否はユーザーが決める）。
2. **Lab 側実装（層 II）**: `FreezeMode`・単一ログ順序・`anchor` メタ層・二実行非干渉・検証済み `events` 行からの上限再構築を、Lab 側の次段抽象ポート実装（`D-BRANCH-STRATEGY.md §3.1` または Pi 5 実稼働シーム）へ組み込む。
