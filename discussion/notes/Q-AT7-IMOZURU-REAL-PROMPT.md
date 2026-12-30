`/imozuru` スキル（本セッションにプラグインとしてロード済みの `MaryCache/imozuru`、実体パス: `/Users/yamaguchimitsuyuki/.gemini/antigravity-cli/brain/04e68b05-e5de-4340-81c2-e22fd38b280b/scratch/imozuru/skills/imozuru/`）を使って、**「記号接地のジレンマ（連続観測からの自己組織化離散状態発見における表現崩壊 vs 高分散外来ノイズ吸着）」**に関する一次論文を **Gear 2（条件比較・反証引用込み）** で本格的に芋づる調査してください。

## 厳守規律（必ず守ること）
1. **必ず `imozuru` スキルの手順と付属スクリプト群を使うこと**：
   - まず `SKILL.md`・`references/gear2.md`・`references/paper-check.md`・`references/tools.md` 等を確認し、`scripts/scholar.py`・`scripts/biblio.py`・`scripts/fetch.py`・`scripts/paper_check.py` 等を実際に実行して、**原文（arXiv HTML / 一次 PDF・アブストラクト・引用グラフ）を要約せず保存**し、**`paper_check.py` で撤回・データ整合性を検査**してください。
   - 単なる WebSearch や記憶による要約で終わらせないでください。本文・原典に届かなかった項目は `imozuru` の規律どおり「届かなかった（探索範囲）」と明記してください。
2. **保存先の厳格制限（ホーム直下 `~/research/` には絶対に書かないこと！）**：
   - すべての保存先・作業ディレクトリは **`/Users/yamaguchimitsuyuki/bridge-agency-lab/discussion/research/at7-symbol-grounding/`** に限定してください（`~/research/` や `experiments/` や `~/bridge-protocol/` には 1 バイトも書き込まないこと）。
   - `git commit` / `git push` / ファイル削除もしないでください。
3. **`agmsg` や待機フックは起動しないでください**（回答し終えたら即座に終了）。
4. `phenomenal_claim = :not_certified` 固定。用語は「運用中の重み更新（連続学習）」。

## 調査テーマ（記号接地のジレンマ — ルート B 成立条件の一次文献検証）
連続観測 $x \in \mathbb{R}^d$ から前段で離散状態トークン $z \in \{1..S\}$ を自己組織化し、後段で共有 1 歩遷移行列 $P_\theta$ を $k$ 段回す小型再帰モデル（TRM, 事前学習 GPU なし・白紙オンライン純粋 SGD・単一保存財布・1 歩 <= 2 ms）で多段先読み（観測購入 vs 内部再帰 $P_\theta^k$）を行う際の、次の **2 つの壁のジレンマ** に関する一次論文と反証論文を掘ってください：

- **壁 1（表現崩壊 / Representation Collapse）**: 次状態予測損失 $L(z_{t+1}, P_\theta z_t)$ を前段エンコーダへ直接逆伝播すると、全入力が 1 トークン（$z \equiv 1$）に潰れて損失 0 になる自明解へ崩壊する。
- **壁 2（高分散の外来ノイズ吸着 / Exogenous Distractor Trap）**: 崩壊防止のため前段を純粋 VQ（入力再構成・歪み最小化）だけで切り離すと、高分散の無関係ノイズ（i.i.d. および時間相関あり AR(1)）に全スロットを吸われ、遷移決定因子を落とす。

### 特に一次原文で確かめたい論点
1. **崩壊防止と時間的相互情報量 / 対照学習**（IIC, CPC, HOMER, Barlow/VICReg 系の離散版など）：具体的にどの数式・仮定のもとで壁 1 を防ぎ、i.i.d. 高分散ノイズを落とせるか？
2. **外来ノイズ（特に時間相関のある distractor）分離の理論限界と突破条件**（EX-BMDP / PPE, AC-State, ACRO, Denoised MDP, DBC, および Levine & Stone "Multistep Inverse Is Not All You Need" の反論）：受動観測のみ（行動が世界の状態を変えない） vs 行動制御あり vs 報酬/決済アンカーありで、定理の前提条件が原文でどう書かれているか？
3. **二時間尺度オンライン離散化（Online VQ / Codebook Collapse 対策 / Bisimulation / Predictive State Representations）**：小規模オンライン純粋 SGD（GPU なし）へ落とせる機構と、落ちない前提（バッチサイズ・負例・行動制御・非周期性など）を原文根拠つきで切り分けてほしい。

## 最終返答に含めること（日本語）
1. **実行した `imozuru` コマンド・保存した原文ファイル一覧（`discussion/research/at7-symbol-grounding/` 内）・`paper_check.py` のデータ整合性検査結果**（確認した事実）。
2. **原文根拠つき主要論文整理**（各論文の一次ソース・定理/主張の原文根拠・壁 1/壁 2 への効き方・撤回/データ整合性・我々の超小型オンライン条件への移植可否）。
3. **推論（2 つの壁の間を通す条件の最新整理 — 特に時間相関 distractor と循環連鎖の扱い）**。
4. **提案（反証条件つき）**: 研究ステップ E1 で真っ先に実験検証すべき最小・最軽量の前段アルゴリズム案（1〜2 案）と、事前凍結すべき反証条件。
