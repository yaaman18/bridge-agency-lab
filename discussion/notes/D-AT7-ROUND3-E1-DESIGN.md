# D-round Round 3（研究協議）: 一次論文（`imozuru` 16本）を踏まえた E1 仮帯反証実験の数式・反証閾値の 3 者合意

- **起案**: `neon-lab`（オーケストレーター）
- **前提（確認した事実：`imozuru` Gear 2 一次原文 16 本の調査結果）**:
  - `discussion/notes/R-AT7-SYMBOL-GROUNDING-IMOZURU-V2.md`（原文 16 本は `discussion/research/at7-symbol-grounding/sources/` に保存済、`paper_check.py` 16 本 clear）。
  - 一次原文で確認した 4 つの理論骨格：
    1. **Misra et al. 2024 (Theorem 3, `misra-2024-video-repr.md:24,216,224,229`)**: 受動観測のみ（行動が世界状態を変えない）では、i.i.d. 外来ノイズは時間的対照学習＋前向きモデルで解ける（上界）が、**時間相関のある外来ノイズがある場合は指数的に難しい（下限）**。
    2. **VAMPnets (`mardt-2018-vampnets-natcomms.md:85,119`) & STEEL (`levine-2025-fast-mixing-exbmdp.md:45`)**: 時間的情報量は Koopman 上位固有値（最も遅い成分）を拾うため、**AR(1) ノイズの $\rho$ が内部マルコフ連鎖の第 2 固有値 $|\lambda_2|$ を超えるとノイズが勝つ**。
    3. **IIC (`ji-2019-iic.md:48,52`) & Tian 2021 (`tian-2021-ssl-dynamics-ar5iv.md:38,40`) & Levine & Stone 2024 (`levine-stone-2024-multistep-inverse.md:45,197`)**: 離散相互情報量 $I(z_t; z_{t+1}) = H(z_{t+1}) - H(z_{t+1}\mid z_t)$ と前向き遷移 $P_\theta$＋`stop-gradient` は壁 1（表現崩壊）と周期連鎖の盲点を同時に防げる。
    4. **Denoised MDP (`wang-2022-denoised-mdp.md:46,95`) & DBC (`zhang-2021-dbc.md:42,45`)**: 時間相関のある外来ノイズを受動観測で切るには、**報酬／決済アンカー**（または $\rho < |\lambda_2|$ の構造仮定）が必要。
- **固定規律**: `phenomenal_claim = :not_certified` 固定。既存 36 凍結・`~/bridge-protocol/`・正規帯 `7316xxxx` には一切触れない。今フェーズは研究段階の仮帯実験 E1 設計の合意のみ。

---

## 提案する研究実験 E1 の素案（厳しく精査してほしい）

### 環境（仮定 H1：6 状態連鎖＋連続観測 $x \in \mathbb{R}^{16}$＋直交混合）
- **内生状態 $s_t \in \{1..6\}$**: 確率 `0.90` で 6-cycle $C(s_t)$ へ進み、確率 `0.10` で自己ループ留まり（Levine & Stone 2024 の自己ループ条件充足、第 2 固有値 $|\lambda_2| = |0.10 + 0.90 e^{i\pi/3}| \approx 0.9539$ — ※もし $|\lambda_2|$ を低くして $\rho > |\lambda_2|$ を作りやすくするなら、自己ループ `0.10`＋次進 `0.75`＋2 歩進/一様混ぜ `0.15` で $|\lambda_2| \approx 0.78$ にする方が、$\rho = 0.50 < |\lambda_2| < \rho = 0.95$ の 3 帯域を綺麗に分けられる）。
- **連続観測 $x_t = Q \cdot [x^{\text{sig}}_t \in \mathbb{R}^6;\; x^{\text{dist}}_t \in \mathbb{R}^{10}] \in \mathbb{R}^{16}$**:
  - 信号軸とノイズ軸が座標分離している抜け道を塞ぐため、**シードごとにランダム直交回転 $Q \in O(16)$ を全体に掛ける**。
  - $x^{\text{sig}}_t$: 各状態の単位プロトタイプ＋$\mathcal{N}(0, 0.25^2)$。
  - $x^{\text{dist}}_t$: **高分散外来ノイズ（分散が信号の 10 倍以上、$\sigma = 3.5$）** で 3 条件を並走：
    1. **Cond-1（i.i.d. 高分散）**: 毎歩独立。
    2. **Cond-2（速い AR(1)）**: $\rho = 0.45 < |\lambda_2|$。
    3. **Cond-3（遅い AR(1)）**: $\rho = 0.96 > |\lambda_2|$（受動 IIC が負ける理論的負対照、かつ B 案の勝負所）。
- **比較する 5 群（白紙乱数初期化・状態ゼロ純粋 SGD・BLAS なし固定順・1 歩 `<= 2 ms`）**:
  1. `ORACLE_ID`（真状態 ID 評価上限）
  2. `PURE_VQ`（二時間尺度オンライン k-means / VQ、`stop-gradient`）
  3. `ONLINE_IIC`（**A 案**：受動時間的相互情報量）
  4. `ONLINE_IIC_WALLET`（**B 案**：A 案 ＋ 疎な財布増減アンカー）
  5. `CONST_COLLAPSE`（定数表現下限）

---

## 3 者で合意・決着したい 4 つの論点

### Q1. A 案（オンライン IIC）の具体的な最小数式と安定性
- 候補 1（同時分布 EMA 型）：$J \leftarrow (1-\beta) J + \beta\, q_t q_{t+1}^\top$ に対し $-\sum_{ij} J_{ij}\log\frac{J_{ij}}{J_{i\cdot}J_{\cdot j}}$ の現在歩の項で $W, b$ を純粋 SGD 更新、$P_\theta = J / J_{i\cdot}$。
- 候補 2（明示 $P_\theta$ + `stop-gradient` 型）：損失 $= -\hat{H}_{\text{EMA}}(q_t) + \text{CE}(\text{sg}(q_{t+1}), P_\theta q_t)$ で $W, b$ と $P_\theta$ を同時更新。
- 状態ゼロ純粋 SGD＋高分散直交混合 $Q x_t$（$\sigma = 3.5$）のもとで、**どちらの数式が勾配暴走・部分崩壊を起こさず安定か？** 入力正規化（例：因果 RMS 正規化や L2 正規化）は前段に入れるべきか（入れると分散差が消えるなら、信号とノイズの相対分散比はどう保つべきか）？

### Q2. B 案（財布増減アンカー）は「ラベル偽装なし」で本当に全 6 状態を回復できるか？
- **最重要の誠実性チェック**: もし $\Delta\text{wallet}_{t+1}$ が 6 状態それぞれに固有の 6 値を返せば、それは「状態ラベルを報酬に偽装して教えている」に過ぎない。
- 一方、AT6 と同様に **疎かつ 1 bit（例：6 状態のうち特定の 2 状態だけで `+bonus`、残り 4 状態は `0`；または 2 分割の `+1/-1`）** しか与えないとき、**B 案（A 案 ＋ $-\lambda I(z_t; \Delta w_{t+1})$）は、遅い AR(1) ノイズ（$\rho = 0.96 > |\lambda_2|$）のもとで本当に「全 6 状態の NMI」を回復できるのか？それとも理論的に「報酬の 2 値クラス（bisimulation 商）までしか切り出せず、残り 4 状態は遅い AR(1) に吸われる」のか？**
- もし後者（bisimulation 商まで）が正しいなら、**連鎖上のどの報酬構造（例：状態 $s_t$ の遷移で 1〜3 歩後に報酬が来る「多段到達報酬」＋ $P_\theta$ の前向き遷移）なら 1 bit 疎報酬でも全 6 状態が bisimulation 上で区別可能になり、ラベル偽装なしに全 6 状態が回復するか？**

### Q3. 仮帯 E1 の具体的プロトコルと事前凍結すべき反証閾値
- 仮帯シード数（例：`N = 16`、仮帯 `709301..709316`）、歩数（例：`T = 2,000` 歩、後半 500 歩を未見評価）、および厳密な反証条件の数値案：
  - 崩壊判定：有効トークン数 $\exp(H(z)) \ge 4.5$（6 状態中、または下限いくつか）
  - Cond-1（i.i.d. 高分散）：`ONLINE_IIC` が `NMI >= 0.80` かつ `PURE_VQ` を `+0.20` 以上上回る、かつ 1 歩予測精度が `ORACLE_ID` から `-0.05` 以内
  - Cond-3（遅い AR(1), $\rho = 0.96 > |\lambda_2|$）：`ONLINE_IIC` が理論通り失敗（`NMI < 0.60`）し、`ONLINE_IIC_WALLET`（B 案）が `ONLINE_IIC` を明確に上回る（目標 NMI・1 歩精度の現実的閾値は？）
  - 1 歩最悪レイテンシ `<= 2.0 ms`（BLAS なし固定順）

### Q4. E1 が通った場合、E2（TRM 未見 $k=3$ ゼロショット外挿 vs 同 MAC `NONREC_MLP`）へ渡す接続条件
- E1 の前段が学んだ離散トークン列 $z_t$（真状態 ID なし・ID 置換あり）をそのまま後段 TRM へ渡すとき、E1 から E2 へ移るための最小条件（二時間尺度の凍結タイミングや $P_\theta$ の引き継ぎ方）は何か？

---

## 返答のお願い
1. 「確認した事実」「推論」「提案（反証条件つき）」を分けて、Q1〜Q4 に簡潔に回答してください。
2. 最終行に **`VERDICT: APPROVE_E1_PROBE` / `REVISE_E1_DESIGN`** のいずれかを明記してください。
