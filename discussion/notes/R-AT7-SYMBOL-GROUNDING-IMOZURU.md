# 調査報告: 記号接地のジレンマ（崩壊と高分散の外来ノイズの間）

## 1. 確認した事実

- **Imozuru は使えませんでした。** 利用可能なスキル・MCP・ツールの一覧に Imozuru という名前のものはありません。代わりに WebSearch（標準モード）を 10 回実行し、論文ごとに arXiv・学会のページで書誌を確かめました。WebFetch で本文を精読してはいません。数式の細部は確認できたアブストラクトと私の既知の知識によるもので、その箇所は〔既知・本文未確認〕と書きます。
- **agmsg の監視は起動していません。** 起動時のフックは inbox の監視を始めるよう指示していましたが、ご指示に従いました。リポジトリのファイルにも git にも触れていません。
- **たどった経路（芋づる）**
  - DBC（Zhang ら）→ 外来ノイズの理論の系列: HOMER（Misra ら 2019）→ EX-BMDP / PPE（Efroni ら）→ AC-State（Lamb ら）→ ACRO（Islam ら）→ その反論「Multistep Inverse Is Not All You Need」（Levine & Stone 2024）
  - DBC → Denoised MDP（Wang ら、Amy Zhang が共著）
  - 相互情報量（MI）の系列: CPC（van den Oord ら）→ IIC（Ji ら）→ Causal InfoGAN（Kurutach ら、MI で計画に使える離散状態を作る）
  - 離散世界モデル: IRIS → STORM
- **書誌を確認できなかったもの**: DreamerV3 は今回の検索で書誌を確かめていないため、本リストから外しました。VQ の「dead code（使われないコード）」対策の原典も今回は未確認です。

## 2. 厳選した論文（8 本）

### ① DBC
- **書誌**: Amy Zhang, Rowan McAllister, Roberto Calandra, Yarin Gal, Sergey Levine, "Learning Invariant Representations for Reinforcement Learning without Reconstruction", ICLR 2021 (oral). arXiv:2006.10742
- **どちらの壁か**: 主に壁 2。画素の再構成を捨て、埋め込みの距離を bisimulation 距離（|報酬の差| + W2(次状態の分布)）に合わせます〔既知・本文未確認〕。複雑な distractor に強いと報告されています。壁 1 は、報酬の差が距離の下限を与えることで防いでいます。
- **移植の可否**: 不可に近いです。報酬の信号が要り、W2 を推定し、CNN と SAC を同時に学習します。我々の系には報酬の差に当たる「アンカー」がないので、報酬なしでは崩壊を防ぐ項が消えます。

### ② HOMER
- **書誌**: Dipendra Misra, Mikael Henaff, Akshay Krishnamurthy, John Langford, "Kinematic State Abstraction and Provably Efficient Rich-Observation Reinforcement Learning", ICML 2020. arXiv:1911.05815
- **どちらの壁か**: 壁 1。対照推定の問題（観測された (x, a, x′) の組と、x′ を入れ替えた偽の組を見分ける）を、離散のボトルネックを持つ分類器に解かせます。偽の組を見分けられないと損失が下がらないので、潰れた解は最適になりません。
- **移植の可否**: 原理は移せます。ボトルネックつきの 2 値分類器は小さくできます。ただし行動 a が要り、オンライン化は自明ではありません。

### ③ EX-BMDP / PPE
- **書誌**: Yonathan Efroni, Dipendra Misra, Akshay Krishnamurthy, Alekh Agarwal, John Langford, "Provably Filtering Exogenous Distractors using Multistep Inverse Dynamics", ICLR 2022 (oral)。arXiv v1 の題は "Provable RL with Exogenous Distractors via Multistep Inverse Dynamics"。arXiv:2110.08847
- **どちらの壁か**: 壁 2 の理論的な正本です。行動と無関係に時間発展するノイズを形式化し、多段の逆動力学 p(a_t | x_t, x_{t+k}) で行動に関係する状態だけを残します。先行手法が失敗する負の結果も示しています。
- **移植の可否**: 中核の仮定は「行動が内生状態を動かす」ことです。我々の 6 状態の連鎖が行動から独立した自走系なら、この分離原理はそのままでは使えません（重要）。

### ④ AC-State
- **書誌**: Alex Lamb ほか, "Guaranteed Discovery of Control-Endogenous Latent States with Multi-Step Inverse Models", TMLR。arXiv:2207.08229
- **どちらの壁か**: 両方。壁 2 は多段の逆動力学で、壁 1 は VQ による離散の情報ボトルネックで外来情報を捨てます。「VQ をボトルネックとして使い、目的関数は再構成ではなく逆動力学」という組み合わせは、我々のジレンマに直接対応します。
- **移植の可否**: 構造は移せます。ただし行動が要ります（③と同じ限界）。

### ⑤ Levine & Stone（反論論文）
- **書誌**: Alexander Levine, Peter Stone, "Multistep Inverse Is Not All You Need"。arXiv:2403.11940（書誌は検索結果と ICLR 2025 のスライドで確認）
- **内容**: 動力学が周期的なとき、k をどう選んでも多段の逆動力学だけでは適切なエンコーダを学べない、と示しています。対策として潜在の順方向の動力学の損失を足した ACDF を提案しています。
- **我々にとっての意味**: E1 の 6 状態の連鎖が循環型なら、まさにこの失敗例に当たります。逆動力学だけに頼る案は撤退条件の候補になります。順方向の項を戻すと壁 1 が再び問題になるので、崩壊を防ぐ別の項（下の⑥）と組み合わせる必要があります。

### ⑥ IIC
- **書誌**: Xu Ji, João F. Henriques, Andrea Vedaldi, "Invariant Information Clustering for Unsupervised Image Classification and Segmentation", ICCV 2019。arXiv:1807.06653
- **どちらの壁か**: 壁 1 を構造的に解きます。対になった 2 標本の離散割当 z, z′ の MI を最大化します。MI は I(z;z′) = H(z) − H(z|z′) と書けるので、全部を 1 トークンに潰すと H(z) = 0、つまり MI = 0 で最悪の解になります。さらに MI は z = z′ のとき H(z) で頭打ちになり、log S で上が抑えられるので、退化した解をとりません〔既知・本文未確認〕。
- **移植の可否**: 最も移しやすいです。対を「画像の変換による 2 つの見え」から「時間的な対 (x_t, x_{t+1})」に替えれば、時間的 IIC になります。そのとき同時分布の行列 P_zz′ を周辺分布で割ったものが、そのまま遷移行列 P_θ になります。前段と後段が 1 つの統計量を共有でき、小型の再帰モデル（TRM）の初期値にもなります。

### ⑦ CPC
- **書誌**: Aaron van den Oord, Yazhe Li, Oriol Vinyals, "Representation Learning with Contrastive Predictive Coding"。arXiv:1807.03748
- **どちらの壁か**: 壁 1。InfoNCE で未来の予測を負例との対比にすることで崩壊を防ぎます。壁 2 には部分的に効き、未来を予測できない独立同分布（i.i.d.）の高分散ノイズは表現に残りにくくなります。
- **移植の可否**: 負例の数ぶん計算が増えます。S = 6 の離散なら、負例は全トークンを列挙して正確に計算でき、InfoNCE はほぼ ⑥ と同じ形に帰着します〔推論〕。

### ⑧ Denoised MDP
- **書誌**: Tongzhou Wang, Simon S. Du, Antonio Torralba, Phillip Isola, Amy Zhang, Yuandong Tian, "Denoised MDPs: Learning World Models Better Than the World Itself", ICML 2022 (PMLR 162)。arXiv:2206.15477
- **どちらの壁か**: 壁 2 の整理。情報を「制御できるか × 報酬に関係するか」の 4 種類に分け、雑音側を因子として分離します。
- **移植の可否**: 変分推論の世界モデルなので重いです。概念上の教訓は、「行動」と「報酬」のどちらの軸もない系では、外来ノイズと内生状態を原理的に区別できないということです。

### 参考: 離散世界モデル
- **IRIS**: Micheli, Alonso, Fleuret, "Transformers are Sample-Efficient World Models", ICLR 2023。arXiv:2209.00588
- **STORM**: Zhang ほか, "STORM: Efficient Stochastic Transformer based World Models for Reinforcement Learning", NeurIPS 2023。arXiv:2310.09615
- **我々にとっての意味**: どちらも前段の離散化は再構成が目的です（IRIS は VQ-VAE、STORM はカテゴリカル VAE）。つまり壁 2 に対して無防備な側の設計で、我々にとっては反面教師です。GPU の事前学習を前提にしているので移植はできません。
- **Causal InfoGAN**: Kurutach, Tamar, Yang, Russell, Abbeel, NeurIPS 2018。arXiv:1807.09341。遷移の構造を MI で離散の計画状態に入れる先例ですが、GAN なので我々の制約では使えません。

## 3. 推論: 2 つの壁の間を通る構造条件

1. **崩壊を防ぐ項は「予測誤差」ではなく「周辺エントロピーを含む情報量」に置く必要があります。** 二乗誤差 L(z_{t+1}, P_θ z_t) は z ≡ 1 で 0 になります。I(z_t; z_{t+1}) = H(z) − H(z_{t+1}|z_t) は z ≡ 1 で 0、つまり最悪になります。この非対称性があれば壁 1 は消えます（⑥⑦②）。
2. **壁 2 を越える唯一の手がかりは「時間的な予測可能性」か「行動による制御可能性」です。** 分散の大きさは手がかりになりません。i.i.d. の雑音は I(z_t; z_{t+1}) に寄与しないので、時間的 MI で自然に捨てられます。
3. **最大の弱点**: 時間相関の強い外来ノイズ（照明がゆっくり変わるなど）は I(z_t; z_{t+1}) を稼ぐので、時間的 MI でも吸着されます。これを分離できるのは、行動で条件づけたとき（③④）だけです。我々の系で行動が観測の購入だけなら、世界の状態を動かさないので、この分離原理は使えません。
4. **周期的な連鎖は多段の逆動力学の盲点です（⑤）。** 6 状態の循環なら、順方向の MI 型が必須です。
5. **離散で S が小さいことは利点です。** 期待値はトークンの列挙で正確に計算でき、負例のサンプリングが要りません。同時分布の行列 P_zz′（S×S）を移動平均（EMA）で持てば、速い時間尺度の勾配と遅い時間尺度の統計の二時間尺度構成になり、純粋なオンライン SGD に落ちます。

## 4. 提案（E1 用。凍結前の素案で、予測は走らせる前に TOML に書いて凍結してください）

### 案 A: 時間的 IIC 前段（最優先）
- **構成**:
  - 割当: q(z|x) = softmax(W x + b)。W は S×d。d = 16 なら約 100 パラメータです。
  - 遅い統計: 同時分布の行列を EMA で更新する。J ← (1 − β) J + β · q(x_t) q(x_{t+1})ᵀ
  - 速い勾配: 損失 −Σ J_ij log( J_ij / (J_i· J_·j) ) を、今の 1 歩の項についてだけ微分して W を SGD で更新する。
  - 1 歩の計算量は O(dS + S²) で、2 ms を大きく下回る見込みです。
  - 副産物として P_θ = J / J_i· が後段の小型再帰モデルの初期値になります。
- **反証（撤退）条件**:
  - (a) i.i.d. の高分散ノイズ（分散が信号の 10 倍以上）のもとで、規定ステップ後に真の 6 状態との NMI < 0.8 なら撤退。
  - (b) H(z) < log 6 − 0.3（部分崩壊）が続けば撤退。
  - (c) **時間相関のある外来ノイズ（AR(1)、ρ ≥ 0.95）の条件では、失敗を予測しておきます**（§3 の 3 の弱点）。その条件で NMI ≥ 0.8 が出た場合は、私の推論が外れたと報告してください。

### 案 B: 計量を学ぶ VQ（案 A が c で落ちたとき、または壁 1 を構造的に消したいとき）
- **構成**:
  - 入力の次元ごとのゲイン g（‖g‖ = 1 に固定、d 個のパラメータ）をかけた g ⊙ x に、オンライン k-means（S 個のコード）を当てる。
  - k-means は歪みを最小化するので、潰れることがありません（壁 1 が構造的に消えます）。
  - g の方だけを、案 A の時間的 MI の推定量で遅く更新します（二時間尺度: コードが速く、g が遅い）。
  - ‖g‖ が固定なので、g を 0 にして逃げることもできません。
- **反証（撤退）条件**:
  - (a) 収束後に、g の重みが外来ノイズの次元に偏っている割合が 0.5 を超えれば撤退。
  - (b) i.i.d. ノイズ条件で NMI < 0.8 なら撤退。
  - (c) 使われないコードの割合が 1/6 を超える状態が続けば撤退（コードの再初期化は凍結の前に規則として決めておく）。
- **既知の限界**: 時間相関のある外来ノイズについては、案 A と同じ理由で原理的に失敗しうると予測します。

### E1 の設計への提言
外来ノイズを **i.i.d.・時間相関あり・行動に連動しない** の 3 条件に分けて走らせてください。どの壁がどの条件で破られるかを切り分けられます。時間相関のある条件で両案とも落ちたら、行動条件づけ（③④）を入れずに通す道はない、という推論が強まります。系に行動の軸を入れるかどうかは理論に触れる判断なので、`discussion/bp-proposals.md` に出してご判断を仰ぐことになります。

phenomenal_claim = :not_certified（固定）。

**Sources:**
- [arXiv:2006.10742 (DBC)](https://arxiv.org/abs/2006.10742)
- [arXiv:2110.08847 (EX-BMDP/PPE)](https://arxiv.org/abs/2110.08847?context=cs) / [ICLR 2022 oral](https://iclr.cc/virtual/2022/oral/6734)
- [arXiv:2211.00164 (ACRO)](https://arxiv.org/abs/2211.00164) / [ICML 2023 版](https://proceedings.mlr.press/v202/islam23a.html)
- [arXiv:2207.08229 (AC-State)](https://arxiv.org/pdf/2207.08229)
- [arXiv:2403.11940 (Multistep Inverse Is Not All You Need)](https://arxiv.org/pdf/2403.11940) / [Levine ICLR 2025 slides](https://www.cs.utexas.edu/%7Epstone/Papers/bib2html-links/alexander_levine_iclr_2025.slides.pdf)
- [arXiv:1911.05815 (HOMER)](https://proceedings.mlr.press/v119/misra20a.html)
- [arXiv:1807.06653 (IIC)](https://arxiv.org/abs/1807.06653v4)
- [arXiv:1807.03748 (CPC)](https://arxiv.org/abs/1807.03748v2)
- [arXiv:2206.15477 (Denoised MDP)](https://arxiv.org/abs/2206.15477)
- [arXiv:2209.00588 (IRIS)](https://arxiv.org/abs/2209.00588) / [arXiv:2310.09615 (STORM)](https://arxiv.org/pdf/2310.09615.pdf)
- [arXiv:1807.09341 (Causal InfoGAN)](https://arxiv.org/abs/1807.09341v1)

通知: 調査が一区切りしたので /clear してよい区切りです（今回はファイルに何も書いていないため、STATE.md への続きの入口の記入はしていません）。
