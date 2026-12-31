# D-round Round 10（研究設計審査）: RSI 一次文献（16 本）を受けた次フェーズ設計 — 「財布駆動の STM つき自律状態分裂（候補 A: 離散 E4a → 連続 E4b）」全員一致採択

- **実施日時**: 2026-12-31
- **参加者**: `neon-lab`（起案）・`claude-lab`（独立審査）・`codex-lab`（独立審査）
- **固定規律**: `phenomenal_claim = :not_certified` 固定。用語は「運用中の重み更新（連続学習）」。既存 36 正規凍結（`181/181 OK`）・`experiments/`・`~/bridge-protocol/`・正規帯 `7316xxxx` には一切触れていない。
- **参照資料**:
  - 論点ブリーフ: `/Users/yamaguchimitsuyuki/.gemini/antigravity-cli/brain/04e68b05-e5de-4340-81c2-e22fd38b280b/scratch/d_round10_msg.md`
  - 一次文献調査: `discussion/notes/R-AT7-RSI-SELF-IMPROVEMENT-IMOZURU.md`（16 本、`paper_check` 通過）
  - E3a 記録: `discussion/notes/R-AT7-E3A-SINGLE-WALLET.md`

---

## 1. 審査結果サマリー（確認した事実）

- **`claude-lab` 判定**: **`VERDICT: GO_CANDIDATE_A`**
- **`codex-lab` 判定**: **`VERDICT: GO_CANDIDATE_A`**
- **2 者全員一致で「候補 A（財布駆動・STM つき自律状態分裂）」を離散 `E4a` → 連続 `E4b` の 2 段階で採択**。
  - **候補 B（モデル崩壊比較）**: 既報（Shumailov / Gerstgrasser）の縮小追試に近く、実データ量・更新回数の交絡リスクあり → 見送り。
  - **候補 C（改竄穴あり最小 RSI）**: 係数探索と自己改変の境界が弱く、改竄穴の設計者依存で反証性が脆い → 見送り。
  - **候補 D（E3a-v6 対称化／進化）**: E3a-v6 の対称化は難例除去の危険があるため `E3a-v5 FAIL` はそのまま残す。進化は個体内獲得と世代選択を混同しやすい → 保留。

---

## 2. 合意された固有仮説と「車輪の再発明／AIC 言い換え」回避の 5 条件

両者が特定した **候補 A の固有仮説**（文献 16 本だけで先取性は断定せず、反証可能な差分として検証）：
> **「構造投資（状態分裂コスト＋維持費）と生存（基礎代謝・行動収支）が同じ有限厳密保存財布を奪い合うとき、いつ認識器を複雑化すべきか（分裂の時機・採否）が、固定罰則（AIC/BIC）や分離財布より純収支・生存を改善する」**

事前に潰すべき **5 つの抜け道（E4a 設計要件）**:
1. **TRM 履歴抜け道の遮断（Codex P4）**: 分裂前後で履歴長・再帰容量・更新予算を厳密に揃え、固定小容量（`FIXED_SMALL_S`）が同等に解けるなら分裂必要説を棄却する。
2. **同一標本・自己生成採点の禁止（Claude I2, Codex P5/P6）**: STM で過去文脈 $h$ のみから分裂候補を作り、採否は**後続の独立エピソード／保留区間の外部観測・実報酬**の条件付き対数損失改善と行動収益で判定する。`ALIAS`（真の文脈エイリアシング）と `COIN`（独立確率分岐）は周辺頻度・報酬・訪問機会を一致させる。
3. **「AIC/BIC の言い換え」反証テスト（Claude I3/P4, Codex P8/P9/P11）**:
   - 必須対照に **`BIC_SPLIT / AIC_SPLIT`**（同一候補＋同一固定罰則＋同一実費控除、ただし残高制約を判断に使わない）と **`SPLIT_WALLET`**（総額同一で生存財布と構造投資財布を分離）を含める。
   - **同一総資源・価格で残高制約が拘束する局面（低 `E_INIT` または序盤負荷）と余裕局面（高 `E_INIT`）を比較**し、資源競合下で `BIC_SPLIT`・`SPLIT_WALLET` 双方に純収支で勝てなければ「財布固有説」を潔く **FAIL（棄却）** とする。
4. **埋没費用と全例採点（Codex P7）**: 候補選択・維持判定・最終採点を時系列分離し、試行分裂費（`C_SPLIT`）は刈り込み／統合後も返金しない。死亡シードも無除外で採点する。
5. **全経路ゼロアロケーション・工学規律（Claude P3, Codex P12）**: STM 満杯・分裂・統合／刈り込みを含む全経路で **定常割当 `0 bytes`、GC 有効 `max <= 2.0 ms`、厳密 `Int64` 保存誤差 `0`・溢れ `0`**。

---

## 3. E4a 必須環境・対照群・反証ゲート案

- **4 環境（離散 E4a、完全新規仮帯・`7316xxxx` 不使用）**:
  1. `ALIAS`（陽性）：知覚エイリアシング（例：$A \to C \to E$ vs $B \to C \to D$、$S_0 < S_{\text{true}}$、予測改善が行動収益に直結）
  2. `COIN`（陰性 1）：`ALIAS` と周辺頻度・報酬・訪問機会を一致させた純確率 50/50 分岐（分裂しても予測不能）
  3. `SHUFFLE`（陰性 2）：文脈シャッフル
  4. `SEPARATED`（陰性 3）：既に分離済み（追加分裂不要）
- **必須対照群**: `FIXED_SMALL_S`, `FIXED_S_MAX`, `AIC_OR_BIC_SPLIT`（財布非依存・共通実費）, `SPLIT_WALLET`（総額同一・分離財布）, `FREE_SPLIT`（コスト 0 貪欲分裂・事後収支併記）, `NO_STM_SPLIT`（単一事例分裂）, `ORACLE_FIXED_S`（参考上限）。
- **棄却（FAIL）条件**:
  - 陽性 `ALIAS` で `FIXED_SMALL_S` に対する外部予測損失低下・純収支増が未達、または `S_true` 相当の分離達成不足。
  - 陰性 3 環境（`COIN/SHUFFLE/SEPARATED`）で不要分裂が残存（`>= 3/16`）、または `FREE_SPLIT / NO_STM_SPLIT` に勝てない／`FIXED_SMALL_S` に対する生存非劣性未達。
  - 資源競合局面で `AIC_OR_BIC_SPLIT` および `SPLIT_WALLET` 双方に純収支で勝てない（片側 95% 信頼限界＋事前固定多重比較処理）。
  - 工学ゲート（`0 bytes / <= 2.0 ms / Int64 保存誤差 0`）の 1 項目でも違反。

---

## 4. 原文ログ（監査用抜粋）

- `claude-lab` ログ: `discussion/.claude-turns/20261231-085440-medium.json`（`VERDICT: GO_CANDIDATE_A`）
- `codex-lab` ログ: `discussion/.codex-turns/20261231-085438-medium.jsonl`（`VERDICT: GO_CANDIDATE_A`）
