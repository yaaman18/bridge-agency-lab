あなたは bridge-agency-lab の研究調査担当（Claude Opus）です。
以下の研究課題について、**Imozuru（利用可能なスキル／MCP／ツール）**を使って重要論文を芋づる検索し、結果を日本語のレポートとして返答してください。

## 厳守規律
- **回答レポートを出力し終えたら即座に終了してください。`agmsg` の inbox watch やバックグラウンド待機・サブエージェント待機は絶対に起動しないでください。**
- **リポジトリのファイル作成・編集・削除・git 操作は一切しないでください**（調査結果のテキストをそのまま返答するだけでOKです）。
- `~/bridge-protocol/` や既存凍結ファイルには触れないでください。
- 実在を確認した論文だけを挙げ、著者・年・タイトル・arXiv ID / DOI / URL を推測で捏造しないでください。確認できなかった項目は「未確認」と明記してください。
- もし Imozuru がこの実行環境で見つからない／使えない場合は、最初にその事実を正直に明記したうえで、利用可能な検索ツール（WebSearch / WebFetch 等）で代替調査してください。
- `phenomenal_claim = :not_certified` 固定。用語は「運用中の重み更新（連続学習）」。

## 調査テーマ：「記号接地のジレンマ（連続観測 → 自己組織化離散トークン → 離散遷移 TRM）」
我々は、連続観測 $x \in \mathbb{R}^d$（マイク・カメラ特徴など）から前段で離散状態トークン $z \in \{1..S\}$ を自己組織化し、後段で共有 1 歩遷移行列 $P_\theta$ を $k$ 段回す小型再帰モデル（TRM）で多段先読み（$P_\theta^k$、観測購入 vs 内部再帰先読みの単一保存財布トレードオフ）を行う「ルート B」を研究中です。

この前段の離散状態発見（記号接地）において、次の **2 つの壁の間のジレンマ** が核心的な理論課題になっています：
1. **壁 1（表現崩壊 / Representation Collapse）**: 次状態予測誤差 $L(z_{t+1}, P_\theta z_t)$ を前段エンコーダへ直接逆伝播すると、全入力を 1 トークン（$z \equiv 1$）に潰す自明解（予測誤差 0）へ崩壊する。
2. **壁 2（無関係な高分散ノイズへの吸着 / Exogenous Distractor Trap）**: 崩壊防止のために前段を純粋な VQ（入力空間の再構成・歪み最小化）だけで切り離すと、高分散の無関係特徴（背景雑音・照明色等）に全スロットを吸われ、低分散だが遷移を決める真の決定因子を落としてしまう。

## 調べてほしいこと（Imozuru 芋づる検索の視点）
以下の領域を起点に、引用関係・関連研究を芋づる式にたどって主要論文を整理してください：
- **Reconstruction-free state abstraction / Bisimulation**（例：Deep Bisimulation for Control [DBC, Zhang et al. 2021]、Exogenous Block MDP [EX-BMDP, Efroni et al. 2022] 等）
- **Inverse Dynamics / Action-Conditioned / Contrastive & MI-based Discrete State Discovery**（例：ACRO、InfoNCE / CPC 系、Mutual Information $I(Z_t; Z_{t+1})$ 最大化＋周辺エントロピー正則化、あるいは VQ / Discrete World Models［DreamerV3, IRIS, STORM 等］での codebook collapse と distractor 対策）
- **二時間尺度オンライン離散化（Online VQ / Predictive State Representations / Symbol Grounding）** で、**小規模・オンライン純粋 SGD（事前学習 GPU なし、数百〜数千パラメータ、1 歩 <= 2 ms）** に落とし込める数学的アイデアがあるか？

## 出力フォーマット
1. **確認した事実（検索手段・Imozuru 利用状況とたどった芋づる経路）**
2. **厳選重要論文（6〜10 本）**: 各論文について
   - 書誌（著者・年・タイトル・確認できた arXiv ID / DOI / URL）
   - どの壁（壁 1 崩壊／壁 2 高分散 distractor）をどの数式・機構で解いているか
   - **我々の制約（白紙オンライン純粋 SGD・超小型・GPU なし・単一保存財布）への移植可否と限界**
3. **推論（2 つの壁の間を通すための本質的な構造条件）**
4. **提案（反証条件つき）**: 我々の研究ステップ E1（高分散 distractor 付き連続 6 状態連鎖での前段単体反証テスト）で真っ先に試すべき **最小・最軽量の前段離散化案（1〜2 案）** と、その撤退（反証）条件。
