# S レビュー Round 21 議事録（`S-AT7-E4C` r1.0 → 確定仕様案 r1.1）

- **実施日時**: 2026-12-31
- **参加者**: オーケストレーター（`neon-lab`）・`claude-lab`・`codex-lab`
- **判定**: 両者一致 **`VERDICT: REVISE_TO_R1_1`** → 全 Must-Fix を反映し **`S-AT7-E4C-TRM-TRANSITION-SPLITTING.md` r1.1** を作成完了。

---

## 反映済み Must-Fix 一覧（確認した事実）

1. **周期 3 の定常分布と両極性対称遷移表（Codex P1, Claude P7）**: 時間平均定常分布を正確な $\mu(A)=\dots=\mu(M2)=1/6$ に修正し、極性 $\pi_b \in \{1, 2\}$ 両方で反相関振動と $P^3(A \to B) = P^3(B \to A) \approx 0.8825$ が対称成立する遷移表を明記。記号衝突（$\mu / \pi_b / \pi_{\text{E1}} / \rho_{\text{env}} / \text{rho\_split}$）を完全解消。`BRANCH_SHUFFLE` は置かず `USELESS_BRANCH + BRANCH_COIN`（両 $\rho_{\text{env}}$）で代替する旨を明文化。
2. **初期化・毎歩順序・`TRUNCATED_1STEP` 式（Codex P3）**: 行動→結果更新の因果分離、初期 $\alpha = 1/|\mathcal{A}_0|$、`TRUNCATED_1STEP` の $k_{\text{eff}}^{(1)}$ と $k_{\text{eff}}$ の保守指標位置づけを明文化。
3. **STM 平滑化・片群空棄却・両端込み訪問率（Codex P4）**: 保留片群空の即棄却、Dirichlet $1/6$ 平滑化、親比較定義、$p_v = 32/\max(1, t - t_{\text{oldest}})$ を固定。
4. **自己遷移・既分裂前駆込みの厳密集約保存則（Codex P5）**: `base(u)` 射影と自己遷移質量 $P_{\text{old}}[o, o]$ の子列配分を明記し、保存許容差 `< 1e-12` を §3.3・§4 で統一。
5. **遅延ライブ刈り込み半開窓 `(t_split, t_split+330]` と `sh_alpha` 列変換（Codex P6, Claude P5）**: 対象 330 歩の予約窓・分裂前予約の非計上・他語分裂/刈込時の `sh_alpha` 列変換・親結果表シャドウ保存と復元・`P_shadow` 構成法を完全固定。
6. **`SHARED_ROW_CLONE` のカウント合算親等価行化（Claude P3, Codex P9）**: 等重み平均から $\text{normalize}_{\mathcal{A}}(\alpha[c_1, :] + \alpha[c_2, :])$ へ修正し有限標本の偏りを除去。
7. **`NO_STM_SPLIT`・`FIXED_S_MAX`・`PURE_BIC`・`SPLIT_WALLET`・`FREE_SPLIT` の厳密仕様化（Claude P4/P6, Codex P7–P8）**: わら人形防止・先読み禁止・初回前駆欠損規則・多項 BIC `df = max(1, K_obs - 1)`・仮想台帳規則を全明記。
8. **独立プローブ 299 対と正規化・§4 統計規則・2 段 `G-ENG`（Codex P10–P13, Claude P2/P8）**: `T_PROBE = 900` 内 `299` 対、$P^3$ 結果確率正規化と分母ゼロ処理、`score_E / UB95 / τ_exec` 定義、同点・両死亡＝非勝利、両生存空集合＝不合格、McNemar 0 不一致 `p = 1.0`、交差合併＋Holm 診断報告、両 $\rho_{\text{env}}$ 統一、`G-ENG-PRE / G-ENG-RUN` 分離を全反映。

## 原文ログ参照
- `claude-lab`: `discussion/.claude-turns/20261231-141557-medium.json`（`VERDICT: REVISE_TO_R1_1`）
- `codex-lab`: `discussion/.codex-turns/20261231-141555-medium.jsonl`（`VERDICT: REVISE_TO_R1_1`）
