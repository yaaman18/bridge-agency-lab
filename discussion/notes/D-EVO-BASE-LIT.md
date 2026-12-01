# D-EVO-BASE-LIT（r2・3 者共同文献調査 合意確定版）: 地点 2（`D-EVO-BASE-SEAM.md` r4・EVO-1〜EVO-6）の先行研究照合と設計再評価

- **由来**: 2026-11-29 ユーザー指摘「すごい先読みして提案してくるけど、何か引用や論拠はあるの？」を受け、EVO-1〜EVO-6 の承認を保留し、`neon-lab`・`claude-lab`・`codex-lab` の 3 者で先行研究の一次根拠と既存コード（`core/matter.jl`, `core/one_life.jl`）を照合した文献調査記録。
- **改訂履歴**:
  - **r1**（Round 1 並列監査 `.claude-turns/20261129-203200-medium.json` / `.codex-turns/20261129-203159-medium.jsonl`＋Neon Web 一次実査統合）
  - **r2**（Round 2 並列最終照合 `.claude-turns/20261129-204447-low.json` / `.codex-turns/20261129-204445-low.jsonl` 反映・全指摘統合）：件数表記「16 項目（計 24 文献・総説含む）」訂正、Bedau–Snyder–Packard (1998) 時期正確化、Godfrey-Smith $S$ 訳語訂正、Wimsatt (1986) 事実と推論の分離、第 15 項失敗モードの位置づけ明確化、EVO-3 発芽 1 セルあたり `0.5 < 0.8` 明記、段階 1 に yoked replay 対照（周辺頻度・持続一致点検）＋全 0 マスク＋事前余地試算を追加、段階 2 に「子自身による胞子決済完了記録」判定、段階 3 に反証条件を追加。
- **厳守規律**: 架空引用ゼロ（以下 16 項目はすべてローカル実ファイル `papers/text/*.txt` / `papers/index.tsv` または Web 検索で実確認済み；未取得全文の Web 確認分は要旨・二次確認の範囲にとどめ過剰な一次引用主張をしない）。`~/bridge-protocol/`・`core/`・既存凍結物は一切未変更、`phenomenal_claim = :not_certified` 固定。

---

## §0 問いの分離

- **本調査が問うこと**:
  1. `D-EVO-BASE-SEAM.md`（r4、外部引用 0 件）の EVO-1〜EVO-6 のうち、先行研究で論拠づけられる核は何か、根拠なき先読み（過剰バンドル・仮置き）は何か。
  2. 先行研究（Enactive AI・代謝基盤行動・状態依存生活史理論・細菌胞子形成と bet-hedging・ダーウィン集団理論・OEE 中立対照・生成的固定化）に照らし、地点 2 へ至る最小・段階的な検証設計はどう組み直すべきか。
- **本調査が問わないこと**: 新規コードの実装・数値の凍結・`D-EVO-BASE-SEAM.md` の直接上書き（設計改訂はユーザーの選択後に行う）。

---

## §1 実確認済み文献一覧（16 項目・計 24 文献、総説含む）

### A. 軸 1（内受容・適応性・代謝と行動の結合）
1. **Ashby, W. R. (1960)**. *Design for a Brain: The Origin of Adaptive Behaviour* (2nd ed.). Chapman & Hall.（`papers/index.tsv` P014/P035；Web 確認済）
   - 生存に必須な変数（**essential variables**）が許容限界（viable limits）内に保たれる条件と、限界逸脱に対して内部パラメータを再構成する**ウルトラスタビリティ（ultrastability）**の古典的定式化。
2. **Di Paolo, E. A. (2005)**. "Autopoiesis, Adaptivity, Teleology, Agency." *Phenomenology and the Cognitive Sciences*, 4(4), 429–452.（P011；Web 確認済）＆ **Di Paolo, E. A., Thompson, E., & Beer, R. D. (2022)**. "Laying down a forking path: Tensions between enaction and the free energy principle." *Philosophy and the Mind Sciences*, 3, 2.（ローカル全文 `papers/text/160.txt` p.21–22, L994–1050 実確認）
   - 適応性（adaptivity）は「単なる生死の二値」ではなく、**生存境界（viability boundary）へ向かう傾向（tendency）を監視し、固有の時間方向・時間粒度のもとで動的軌道・制約を変調する能力**と定義される（`160.txt:994–1018`）。
3. **Egbert, M. D., Barandiaran, X. E., & Di Paolo, E. A. (2010)**. "A Minimal Model of Metabolism-Based Chemotaxis." *PLoS Computational Biology*, 6(12), e1001004.（ローカル全文 `papers/text/019.txt` p.12–15, L844–977 実確認）＆ **Egbert, M. D., Barandiaran, X. E., & Di Paolo, E. A. (2012)**. "Behavioral metabolution: The adaptive and evolutionary potential of metabolism-based chemotaxis." *Artificial Life*, 18(1), 1–25.（P020；Web 確認済）
   - 外付け報酬なしに代謝状態が直接行動（**selective stopping**＝良環境で留まり悪環境で移動）を変調する最小モデル。環境物質の意味は代謝の文脈に依存する関係的性質（`019.txt:958–965`）。
4. **Barandiaran, X. E., & Egbert, M. D. (2014)**. "Norm-establishing and norm-following in autonomous agency." *Artificial Life*, 20(1), 5–28.（Web 確認済）
   - 生存領域（viable region）と危機領域（precarious region）の**生存トポロジー（viability topology）**を定義し、代謝が規範を確立し（norm-establishing）、行動がそれを回復方向へ追従する（norm-following）最小構造を定式化。
5. **McFarland, D., & Spier, E. (1997)**. "Basic cycles, utility and opportunism in self-sufficient robots." *Robotics and Autonomous Systems*, 20(2–4), 179–190.（P071；Web 確認済）
   - 自己維持ロボットの**cue–deficit 状態空間**（内的欠乏量 deficit × 外的手がかり cue）と基本周期（採餌・作業・補給/休止）。欠乏は単なる 1 bit 符号ではなく連続的な不足量として扱われる。
6. **Lewis, M., & Cañamero, L. (2016)**. "Hedonic quality or reward? A study of basic pleasure in homeostasis and decision making of a motivated autonomous robot." *Adaptive Behavior*, 24(5), 267–291.（ローカル全文 `papers/text/084.txt` L40–105 実確認）
   - ホメオスタシスに基づく行動選択において、生理的必須変数の管理と変調メカニズムが生存領域維持（viability）に果たす役割を検証。
7. **Houston, A. I., & McNamara, J. M. (1999)**. *Models of Adaptive Behaviour: An Approach Based on State*. Cambridge University Press. ＆ **Clark, C. W., & Mangel, M. (2000)**. *Dynamic State Variable Models in Ecology*. Oxford University Press.（Web 確認済）
   - 状態依存生活史理論：エネルギー貯蔵残高 `x`（内的状態変数）と環境・時間地平の関数として、**採餌・休止・繁殖の切替**を最適化する標準数理枠組み。

### B. 軸 2（代謝資源保存下の繁殖・胞子形成・進化可能性・中立対照）
8. **Smith, C. C., & Fretwell, S. D. (1974)**. "The Optimal Balance between Size and Number of Offspring." *The American Naturalist*, 108(962), 499–506. ＆ **Stearns, S. C. (1992)**. *The Evolution of Life Histories*. Oxford University Press.（Web 確認済）
   - 有限資源 $R = I \times C$ のもとでの**子への投資量 $I$ vs 子数 $C$ のトレードオフ**、および貯蔵資本型繁殖（capital breeding）vs 同時収入型繁殖（income breeding）。子初期サイズ $I$ は子の生存・再繁殖曲線との関係から定まる。
9. **Veening, J.-W., Smits, W. K., & Kuipers, O. P. (2008)**. "Bistability, Epigenetics, and Bet-Hedging in Bacteria." *Annual Review of Microbiology*, 62, 193–210.（総説）＆ **Veening, J.-W., et al. (2008)** *PNAS*（実証；Web 確認済）
   - 枯草菌 *Bacillus subtilis* 等の胞子形成は飢餓時の単発即時切替ではなく、**蓄積（Spo0A 閾値）・双安定スイッチ・不可逆コミットメント・確率的ベットヘッジング・世代間エピジェネティック記憶**によって決定される。
10. **Philippi, T., & Seger, J. (1989)**. "Hedging one's evolutionary bets, revisited." *Trends in Ecology & Evolution*, 4(2), 41–44.（総説；Web 確認済）
    - 変動環境下での長期的進化成功は算術平均ではなく**世代間の幾何平均適応度（geometric mean fitness）**で測られる。ベットヘッジングは期待値の低下と引き換えに分散を下げて絶滅を避ける戦略。
11. **Kussell, E., & Leibler, S. (2005)**. "Phenotypic Diversity, Population Growth, and Information in Fluctuating Environments." *Science*, 309(5743), 2075–2078.（Web 確認済；`claude-lab`・`codex-lab` 独立推薦）
    - **感知による応答切替（responsive switching）**には代謝・維持コストがかかるため、環境変動が稀・不規則な領域では**確率的表現型切替（stochastic switching）**が有利になり、最適切替率は環境変動の統計を模倣する。
12. **Wolf, D. M., Vazirani, V. V., & Arkin, A. P. (2005)**. "Diversity in times of adversity: probabilistic strategies in microbial survival games." *Journal of Theoretical Biology*, 234(2), 227–253.（Web 確認済）
    - 表現型切替の利得は、細胞内切替の時間尺度と環境悪化・回復の時間尺度の比に決定的に依存する。
13. **Godfrey-Smith, P. (2009)**. *Darwinian Populations and Natural Selection*. Oxford University Press.（P148；Web 確認済）＆ **Wagner, G. P., & Altenberg, L. (1996)**. "Complex Adaptations and the Evolution of Evolvability." *Evolution*, 50(3), 967–976.（Web 確認済）
    - ダーウィン集団は遺伝度 $H$・**連続性/滑らかさ $C$**（微小変異が適応度に与える影響の連続性）・**繁殖成功の差が内在的形質に依存する度合い $S$** の空間で特徴づけられる。G-P 写像のモジュール性・構造が進化可能性（evolvability）を左右する。
14. **Bedau, M. A., & Packard, N. H. (1992)**、**Bedau, M. A., Snyder, E., & Packard, N. H. (1998)** ＆ **Taylor, T., Bedau, M., Channon, A., et al. (2016)**. "Open-Ended Evolution: Perspectives from the OEE Workshop in York." *Artificial Life*, 22(3), 408–423.（Web 確認済）
    - 進化的活動統計は Bedau & Packard (1992) に始まり、真の適応進化を確率的浮動から分離するための **neutral shadow（中立シャドウラン）** は Bedau, Snyder & Packard (1998) 以降に標準対照として整えられ、Taylor et al. (2016) で再評価された。
15. **Yaeger, L. (1994)** Polyworld、**Ofria, C., & Wilke, C. O. (2004)** "Avida: A Software Platform for Research in Computational Evolutionary Biology." *Artificial Life*, 10(2), 191–229. ＆ **Lenski, R. E., Ofria, C., Pennock, R. T., & Adami, C. (2003)**. "The evolutionary origin of complex features." *Nature*, 423, 139–144.（Web 確認済）
    - 複雑機能は単純な機能的前駆体からの段階的進化で立つ（Lenski et al. 2003）。また内在的適応度（endogenous fitness）＋エネルギー保存系の ALife 文献概要では、①寄生・チーター乗っ取り、②物理の抜け穴での繁殖スパム、③共有資源枯渇による崩壊、④局所峰停滞が代表的な**設計上の懸念**として報告されている（各論文の特定箇所の直接照合は未了のため、一次証明ではなく設計上の警戒項目として扱う）。

### C. 軸 3（最小モデル原則と先読み固定化のリスク）
16. **Froese, T., & Ziemke, T. (2009)**. "Enactive Artificial Intelligence: Investigating the Systemic Organization of Life and Mind." *Artificial Intelligence*, 173(3–4), 466–500.（P126；Web 確認済）＆ **Wimsatt, W. C. (1986)**. "Developmental Constraints, Generative Entrenchment, and the Innate-Acquired Distinction."（P059；Web 確認済）
    - 最小モデルで自律性と適応性を段階検証する原則（Froese & Ziemke 2009）。Wimsatt (1986) は、早期に土台へ組み込まれた要素に後続構造が依存することで変更困難になる現象を**生成的固定化（generative entrenchment）**として記述している（**推論**：この記述に照らすと、まだ使わないポート仕様を早期に床へ埋めるのは固定化リスクを高めるため延期すべき、というのが我々 3 者の判断である）。

---

## §2 既存コード実測と EVO-1〜EVO-6 論拠査定マトリクス

既存コード確認事実（`core/matter.jl:7,103–112,131–137`、`core/one_life.jl:34,58,68,167`）：
- 創始者 `seed!(w, 12, 12, 1)` = **9 サイト × `0.6` mu = `5.4` mu**、外部環境リザーブ `reservoir = 300.0`。
- セル生存閾値 `THETA_EXIST = 0.2`、分裂閾値 `THETA_DIV = 0.8`、上限 `CAP = 1.0`。
- 1 歩コスト：基礎代謝 `METAB = 0.004`＋`TURNOVER = 0.02`（休止でも残存）、行動移動費 `MCOST = 0.004 × 行動サイト数`（休止で節約可能）、回路維持費 `KC = 0.002`（別勘定）。

| 項目 | 3 者査定 | 文献で支持される核 | 根拠なき先読み・具体的反例 |
|---|---|---|---|
| **EVO-1**（内受容 3 bit：`I0,I1,I2`） | **PARTIAL〜WEAK** | 生存境界へ向かう傾向に応じて状態・軌道を調整すること自体（Di Paolo 2005/2022、Barandiaran & Egbert 2014、Ashby 1960）。 | ① `I0` は任意基準 `B_init` 比較で `THETA_EXIST = 0.2` からの余裕を測っていない。② **決定的反例（`codex-lab`）**：`matter.jl` はセル単位で `B[i] < 0.2` により死ぬため、「9 サイト全 `0.30`（総量 `2.7`）」と「1 サイト `0.21`＋8 サイト `0.31125`（総量 `2.7`）」は総量が同一でも最初のサイト喪失までの余裕が違う。③ `I1` は 1 歩差分でノイズ大・持続時間なし（`160.txt:1010–1014` の時間構造欠如）。④ `I2` は記憶退去の代理であり生存境界距離ではない。McFarland–Spier (1997) の連続 deficit にも未整合。 |
| **EVO-2**（排他 3 行為） | **PARTIAL** | 人工報酬を排し代謝状態が採餌／休止を直接変調する点（Egbert 2010 `019.txt:845,964`、Houston & McNamara 1999）。 | 採餌 vs 休止は軸 1 で直接検証可能だが、**放出を含む 3 行為排他**は設計仮説に過ぎない。休止でも基礎代謝＋turnover が残るため、節約できる `0.004 × 行動サイト数` にそもそも寿命を延ばす検出余地があるかを先に試算すべき（`claude-lab`）。 |
| **EVO-3**（隔離床・`emit_cost=1.5` mu・M-1 移譲） | **PARTIAL〜WEAK**（保存則監査は STRONG、数値・動態は WEAK） | 親子間の実資源移譲・配分問題という枠組み（Smith & Fretwell 1974、Stearns 1992、U-SP1a）。なお r4 は余剰＋決済後生存＋親死後単一発芽を課しており「無条件放出」ではない（`codex-lab` 明確化）。 | ① `emit_cost = 1.5` mu（創始者 `5.4` mu の 27.8%、発芽 1 セルあたり `0.5` mu：`THETA_EXIST = 0.2` 超だが `THETA_DIV = 0.8` 未満）は IEEE 754 二進厳密化と歩 1 即放出防止という**実装都合**で選んだ値であり、この初期資金で子が実際に再繁殖（子自身による胞子決済完了）まで到達できるか未検証。② 単発入力での繰返し放出の費用と、**子ごとに新規 `reservoir = 300.0` を与える外部供給独立性**の生態学的帰結が未整理。③ Veening (2008) のような蓄積・コミットメント機構との比較検討がない。 |
| **EVO-4**（固定 8 バイト表 `{0,1,2}^8`） | **PARTIAL〜WEAK** | 固定長遺伝と無継承対照（Bedau–Snyder–Packard 1998 neutral shadow 精神）の定義可能性。 | ① 離散決定論表は 1 変異で頻出状態の行動が一斉に飛ぶ恐れ（訪問頻度重み付き親子行動差で測る連続性 $C$；Godfrey-Smith 2009、Wagner & Altenberg 1996）。② `codex-lab` 留保：Godfrey-Smith の $C$ から直ちに「連続値遺伝子が必須」とは言えず、離散表でも連続性は測定可能であり、確率スイッチ（Kussell & Leibler 2005 / Wolf et al. 2005 / Philippi & Seger 1989 幾何平均適応度）は別仮説として切り分けるべき。 |
| **EVO-5**（抽象 3 ポート先行実装） | **WEAK〜CONTRADICTED 寄り** | 将来の多型・共有媒質への見通し自体（`D-AUE-SPECIES-AND-GAPS.md`）。 | S92a/S92b の種自身が `signal_out`・`contingent_in`・`dt = 0.1s` を一切使わない。Wimsatt (1986) の生成的固定化からの**推論**として、未使用の hex 規格・`[signal]` 課金・3600s リングバッファを今 S92a の床に埋める合理的根拠はない（Froese & Ziemke 2009 最小モデル原則にも整合しない）。 |
| **EVO-6**（S92a→S92b の 2 段バンドル＆ペア対照） | **PARTIAL** | 同一個体条件での入力有無比較・中立対照（Bedau–Snyder–Packard 1998 / Taylor et al. 2016）。 | ① 1 段目に胞子・遺伝・3 ポートまで抱き合わせるのは過剰。② **対照設計の欠落（`codex-lab`・`claude-lab`）**：全 0 マスク対照だけでは訪問欄が偏り、単純シャッフルでは休止の連続長と閉ループ帰還が壊れる。別走行で記録した実信号列を再生する **yoked replay 対照**（信号の周辺頻度・持続一致＋実状態との時刻対応崩れを点検）を加える必要がある。 |

---

## §3 文献根拠に基づく設計の立て直し案（先読みバンドルの解体・3 者合意）

EVO-1〜EVO-6 の一括承認は取り下げ、**未使用の EVO-5（抽象 3 ポート）を後ろ倒し**にした上で、以下の **予備試算＋3 段階（各段 1 仮説・反証条件つき）** へ解体することを提案する：

### 段階 0（凍結前の軽量予備試算：2 行為空間の検出余地確認）
- 休止で節約できる `MCOST = 0.004 × 行動サイト数` に対し基礎費（`METAB = 0.004`＋`TURNOVER = 0.02`）が残るため、既存の非本番種子を用いて「採餌/休止の切替で、種子間ばらつきを超えて寿命が延びる物理的余地があるか」を先に試算する（`claude-lab` P3b）。
- **目的**: 段階 1 で差が出なかったときに「内受容仮説の不支持」と「そもそも 2 行為空間に検出余地がない」を区別するため。

### 段階 1（軸 1 単独：内受容＋採餌/休止のみ、胞子・遺伝・3 ポートなし）
- **対象**: `{forage, rest(m0)}` の 2 行為のみ。
- **内受容の再定義（Di Paolo 2005/2022・Barandiaran & Egbert 2014・Ashby 1960・`codex-lab` セル反例反映）**:
  - 任意基準 `B_init` ではなく**生存境界 `THETA_EXIST = 0.2` からのセル単位余裕**（例：`min_{C[i]=1}(B[i] - THETA_EXIST)`＋生存サイト数／総余裕）と、**複数歩窓 $k$ の平滑化傾向（傾き）**を候補に設計（1 歩差分ノイズを排す）。
- **対照設計（`claude-lab`＋`codex-lab` 合意）**:
  - (a) **全 0 マスク対照**、および (b) **yoked replay 対照**（別走行で記録した実内受容信号列を再生し、信号の周辺頻度と持続長の一致・実状態との時刻対応崩れを関門点検）。
- **反証条件**: 事前凍結した種子数・生存指標・効果量下限において、実内受容が**全 0 マスク対照および yoked replay 対照の双方**を上回らない場合、その内受容符号化（または 2 行為空間）での軸 1 効用仮説は不支持。

### 段階 2（軸 2 前段：遺伝なしの単一胞子決済・発芽・子の再繁殖到達確認）
- **対象**: 遺伝・進化を混ぜず、M-1 実物質移譲のもとで、親が死前胞子を放出し、発芽した子が実際に再繁殖できるか（Smith & Fretwell 1974 の子初期サイズ $I$ の実測）を確認する。
- **厳密判定＆記帳（`codex-lab` P3②）**:
  - 「再繁殖到達」は資金閾値到達ではなく、**独立リザーブ供給下で子自身が実際に胞子決済（決済後生存含む）を完了した記録**で判定する。
  - 親子ごとの外部環境リザーブ `reservoir = 300.0` 独立供給の影響を明示記帳する。
- **反証条件**: 子が自力の胞子決済完了に到達しない場合、系統維持の判定を保留し、初期資金配分・発芽セル構造・放出条件（Veening 2008 型の蓄積コミットメント含む）を見直す。

### 段階 3（軸 2 本段：最小 1 形質の継承 vs 無継承対照；確率スイッチは別仮説）
- 段階 2 の到達確認後にのみ、まず **最小 1 形質（例：既存回路または内受容閾値 1 パラメータ）の継承** を導入する（表現型候補の選択は段階 2 の実測後）。
- **対照・反証条件（`codex-lab` P2・Bedau–Snyder–Packard 1998 精神）**:
  - 形質分布を保ったまま親子の対応だけを崩した**無継承対照**（同一資金・同一ホライゾン）と比較し、事前凍結した系統指標（総生存歩数・世代深度等）および効果量下限を上回らなければ「継承の利益は不支持」。
- **別仮説の分離**: 確率的スイッチ（bet-hedging）は、Kussell & Leibler (2005)・Wolf et al. (2005)・Philippi & Seger (1989) に従い、環境変動時間尺度と世代間**幾何平均適応度**を設計した独立仮説として切り分ける。

### 後ろ倒し（EVO-5 抽象 3 ポート規格）
- `Vector{UInt8}` hex、`[signal]` 課金、`dt = 0.1s` リングバッファは段階 1〜3 に抱き合わせず、**それを実際に観測・使用する最初の課題（フォーク直前または随伴入力試験）**で個別に審査・凍結する。
