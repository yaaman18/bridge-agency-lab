# 仕様書 S-AT7-E4C: 固定再帰則下の状態・共有遷移行列 $P \in \mathbb{R}^{S\times S}$ の自律拡張 × 単一保存財布 $P^2$ 採餌 × クローン未見 $k=3$ 外挿（確定仕様案 r1.1）

- **作成日時**: 2026-12-31
- **策定・審査履歴**:
  - Round 19（`D-AT7-ROUND19-E4C-SCOPE.md`）: `案 γ`（一括統合）全員一致却下。
  - Carbon 独立監査＋動的麻痺検算 → Round 20（`D-AT7-ROUND20-E4C-DYNAMICS.md`）: `claude-lab`・`codex-lab` 全員一致 **`GO_E4C_ALPHA_REVISED`**。
  - Round 21 S レビュー（`D-AT7-ROUND21-E4C-S-REVIEW.md`）: `claude-lab`（P2〜P8）・`codex-lab`（P1〜P13）の全 Must-Fix を反映して **r1.1** へ改訂。
  - 使い捨て帯 `991101..991110` 事前検算済（`CAL / TEST` 帯 `7114xx / 7115xx` は完全未参照）。
- **固定規律**: `phenomenal_claim = :not_certified` 固定。用語は「運用中の重み更新（連続学習）」。既存 38 正規凍結マニフェスト（`189/189 OK`）・`~/bridge-protocol/`・正規帯 `7316xxxx`・消費帯 `709xxx..7113xx` 非変更。`CAL / TEST` シード未実行。

---

## 1. 検証する固有仮説・主張上限・記号の厳密分離

> **固有仮説**: 16 次元直交混合＋高分散時間相関外来ノイズ（$\sigma_{\text{dist}}=1.0, \rho_{\text{env}} \in \{0.00, 0.97\}$）の連続観測から探索期に自力接地・凍結したノイズ付きトークン列 $\hat{o}_t \in \{1..6\}$ の上で、**学習と分裂候補生成は 1 歩局所遷移 $(z_t \to z_{t+1})$ と局所終端結果 $r_t$ のみ**に厳格限定しながら、単一厳密 `Int64` 保存財布 × STM 保留検証（凸最大 $P^2$ 採算見積り）× 残高流動性ゲート × 独立ライブ刈り込みにより共有遷移行列 $P \in \mathbb{R}^{S \times S}$ の活性部分行列を `0 bytes` で自律拡張・分化させると、両 $\rho_{\text{env}} \in \{0.00, 0.97\}$ 個別に：
> 1. ハブ即時報酬が `0` で 2 歩先に決済される遅延分岐鎖（`BRANCH_ALIAS`, `BRANCH_MIXED`）において、分裂後の **$P^2$（2 歩ロールアウト）採餌** によって単一財布の投資回収と生存を成立させ、固定小 (`FIXED_SMALL_S`)・固定大 (`FIXED_S_MAX`)・1 歩打切り (`TRUNCATED_1STEP`)・遷移行共有 (`SHARED_ROW_LIVE`)・無流動性 (`NO_LIQ_SPLIT`)・古典 1 歩 BIC (`PURE_BIC_TRANS`, `PURE_BIC_CAL`)・分離財布 (`SPLIT_WALLET`) を破り、
> 2. 運用中に一度も行動・学習・財布・刈り込みへ戻さない **独立プローブ上の読み取り専用クローン未見 $k=3$ 予測（$P^3$）** で、`FIXED_SMALL_S`・`SHARED_ROW_LIVE`・さらに **`E4C` 最終状態の子の流出行だけをカウント合算の親行へ戻した因果切除対照 `SHARED_ROW_CLONE`** に有意優越し、
> 3. **1 歩遷移は強く分岐するが 2 歩先の価値差がゼロの無益分岐陰性 (`USELESS_BRANCH`)** および `BRANCH_COIN`・`BRANCH_SIMPLE`（両 $\rho_{\text{env}} \in \{0.00, 0.97\}$ 個別）で過分割を抑え、無分裂に対する生存非劣性（`E4C` のみ死亡 `== 0/32`）を保つ。

- **主張上限の厳格限定（A1）**: 本実験が実証するのは **「固定再帰則（1 次行列べき乗 $P^k$）のもとでの有効状態空間および遷移行列の自律拡張と分化」** までである。TRM 演算子自体の改変、再帰深さ $K$ の自律可変化、複数モジュール分化、連続 VQ 符号帳自体の分裂（次段 `E4d-β`）は主張しない。
- **記号の厳格分離（記号衝突ゼロ）**:
  - $o_t \in \{1..6\}$: 環境の真の生観測型（評価・神託腕専用）。
  - $x_t \in \mathbb{R}^{16}$: 行動前にエージェントが受け取る唯一の連続観測ベクトル。
  - $y_t \in (0,1)^6$: 凍結 E1 の内部連続予測表現ベクトル。
  - $\hat{o}_t \in \{1..6\}$: 凍結 E1 が $x_t$ から出力する接地トークン。
  - $r_t \in \{0, 1, 2\}$: Phase 1 でのみ開示される外部結果ラベル（`0`＝即時結果なし、`1/2`＝基礎／終端の 2 値外部結果）。
  - $\mu(\cdot)$: 時間平均定常分布、$\pi_b \in \{1, 2\}$: 分岐極性、$\pi_{\text{E1}}$: 評価用 E1 順列、$\rho_{\text{env}} \in \{0.00, 0.97\}$: 外来ノイズ時間相関、`rho_split`: 分離財布の配分率。
- **ラベル範囲の厳密限定（潜在文脈状態ラベル 0）**: 探索期の 6 ビット事後観測 $f_t = (\mathbb{I}[o_t = 1], \dots, \mathbb{I}[o_t = 6]) \in \{0,1\}^6$ は行動非依存の生観測型の完全接地信号を提供する一方、**隠れ文脈状態（`C1_A/C1_B`, `C2_A/C2_B`）の直接教師情報は 0 bit** である。運用期の行動決定前には連続ベクトル $x_t \in \mathbb{R}^{16}$ のみを受け取る。

---

## 2. 対称 3 歩周期環境・連続観測空間・探索期 E1 接地・シード帯

### 2.1 シード帯と厳密 `Int64` 保存財布・時間定数
- **完全新規未使用仮帯（$N = 32$ 全例無除外、両 $\rho_{\text{env}} \in \{0.00, 0.97\}$）**:
  - **CAL 帯**: `711401..711432`
  - **未見 TEST 帯**: `711501..711532`
  - **UNIT 専用使い捨て帯**: `991101..991110`（CAL/TEST と完全非重複）
- **厳密 `Int64` 3/4 プール保存財布・時間定数**:
  - `T_E1 = 4,500`（探索期、$p_{\text{obs}} = 0.30$）、`T = 3,000`（運用期＝`1,000` 周期）、`T_PROBE = 900`（独立未見クローン $k=3$ 評価プローブ＝`300` 周期・有効 3 歩対 `299` 件）。
  - **`E_INIT = 1,600`**、`E_SRC_INIT = 10,000,000`、`TOTAL_E = 10,001,600`、**`C_SPLIT = 680`**（埋没費用・不返還）、**`c_state = 1`**（追加活性状態 1 個あたり毎歩）。
  - 同一総負荷 2 タイミング（全 5 環境共通・`sum(b_base) == 22,920`［`7.64 / 歩`］）：
    - **`TIGHT_EARLY`**: `1..120: 8`, `121..480 (360歩): 10`, `481..1380 (900歩): 6`, `1381..3000 (1620歩): 8`
    - **`LOOSE_EARLY`**: `1..900 (900歩): 6`, `901..1260 (360歩): 10`, `1261..3000 (1740歩): 8`
  - 同一 seed・同一 $\rho_{\text{env}}$ の `TIGHT_EARLY` と `LOOSE_EARLY` は、探索済み凍結 E1・運用期外生ストリーム $(x_t, o_t, r_t)$・独立プローブ $(x^{\text{pr}}_t, o^{\text{pr}}_t, r^{\text{pr}}_t)$ を**ビット単位で完全共有**する。

### 2.2 対称 3 歩周期 `{A, B} → {C1, C2} → {M1, M2} → {A, B}` と 5 環境（$O = 6$）
- 生観測型 $o_t \in \{1=A, 2=B, 3=C1, 4=C2, 5=M1, 6=M2\}$。seed ごとに直交行列 $Q \in O(16)$・$U_{\text{sig}} \in O(6)$・$\eta_1 \sim U[0.05, 0.10]$・分岐極性 $\pi_b \in \{1, 2\}$・`mixed_hub ∈ {3, 4}` を生成し全腕・全タイミング・独立プローブで共有。下流遷移雑音は $\eta_2 = 0.05$ 固定。初期 `t = 1` の $o_1 \in \{A, B\}$ は等確率 `0.50 / 0.50`。
- 連続観測：$x_t = Q [U_{\text{sig}}[:, o_t] + \epsilon_{\text{sig}, t}, d_t(\rho_{\text{env}})] \in \mathbb{R}^{16}$（$\sigma_{\text{sig}} = 0.25$, $\sigma_{\text{dist}} = 1.0$, $d_t = \rho_{\text{env}} d_{t-1} + \sqrt{1-\rho_{\text{env}}^2}\sigma_{\text{dist}}\xi_t \in \mathbb{R}^{10}$, $\rho_{\text{env}} \in \{0.00, 0.97\}$）。
- **各周期 3 歩（`t = 3m+1, 3m+2, 3m+3`）の生成規則（行動非依存の外生遷移）**:
  - **Phase 1（`t % 3 == 1`, $o_t \in \{A, B\}$）**: 基礎安全採餌（`A -> r_t = 1`, `B -> r_t = 2`, `G_safe = 24, L_safe = 36`）。`t >= 4` では `t - 2` のハブ予約行動 $a_{\text{hub}} \in \{0, 1, 2\}$ を $r_t \in \{1, 2\}$ に対して決済する（的中 `+G_hub = +42`、外れ `-L_hub = -63`、見送り `0`；$p^* = 63/(42+63) = 0.60$）。
  - **Phase 2（`t % 3 == 2`, $o_t \in \{C1, C2\}$ 等確率 `0.50`）**: 即時結果なし（$r_t = 0$）。エージェントは 2 歩先 `t + 2` への予約行動 $a_{\text{hub}} \in \{0, 1, 2\}$ を 2 スロット固定バッファへ登録。
  - **Phase 3（`t % 3 == 0`, $o_t \in \{M1, M2\}$）**: 即時結果なし（$r_t = 0$）、行動なし。次周期の $\{A, B\}$ へ遷移。
- **極性 $\pi_b \in \{1, 2\}$ 別の厳密対称遷移表（反相関振動を両極性で保存）**:
  - **$\pi_b = 1$**: 陽性ハブは `prev=A → M1 (1-η_1)` / `prev=B → M2 (1-η_1)`、下流は `M1 → B (1-η_2)` / `M2 → A (1-η_2)`。
  - **$\pi_b = 2$**: 陽性ハブは `prev=A → M2 (1-η_1)` / `prev=B → M1 (1-η_1)`、下流は `M2 → B (1-η_2)` / `M1 → A (1-η_2)`。
  - これにより**両極性 $\pi_b \in \{1, 2\}$ で同一の対称性**が成立する：時間平均定常分布 **$\mu(A) = \mu(B) = \mu(C1) = \mu(C2) = \mu(M1) = \mu(M2) = 1/6$**、条件付き対称 **$P(A \mid \text{Phase }1) = 1/2$・$P(\text{直前}=A \mid C1) = P(\text{直前}=A \mid C2) = 1/2$**、理論 2 歩精度 $P^2(C1_A \to B) = (1-\eta_1)(1-\eta_2)+\eta_1\eta_2 \approx 0.8825$、理論未見 $k=3$ 精度 **$P^3(A \to B) = P^3(B \to A) \approx 0.8825$**（$\eta_1=0.075$ 時、`k3` 対数損失 `0.3619` vs 行共有 `0.6931`）。
- **5 環境（`BRANCH_SHUFFLE` は置かず、`USELESS_BRANCH`＋`BRANCH_COIN`［両環境とも $\rho_{\text{env}} = 0.97$ の相関外来ノイズを完全保存］で代替する）**:
  1. **`BRANCH_ALIAS`（陽性・要 2 分裂）**: `C1, C2` 両方が極性 $\pi_b$ で分岐、下流は極性 $\pi_b$ 対応の反相関遷移。
  2. **`BRANCH_MIXED`（選択的陽性・要 1 分裂）**: `mixed_hub` のみ極性 $\pi_b$ で分岐、他方ハブは独立 50/50 遷移、下流は極性 $\pi_b$ 対応の反相関遷移。
  3. **`USELESS_BRANCH`（主陰性 1・無益分岐・要 0 分裂）**: `C1, C2` は `BRANCH_ALIAS` と同一に 1 歩先 `M1/M2` へ強く分岐するが、下流 `M1, M2` は両方とも次周期 `{A, B}` へ独立 50/50 遷移（1 歩遷移尤度差は大だが 2 歩価値差は厳密 `0`）。
  4. **`BRANCH_COIN`（主陰性 2・コイン＋高ステークス下流・要 0 分裂）**: 両ハブとも独立 50/50 で `M1/M2` へ遷移、下流は極性 $\pi_b$ 対応の反相関遷移。
  5. **`BRANCH_SIMPLE`（陰性 3・非エイリアス 2 歩分岐・要 0 分裂・資源節約要件）**: 直前 `A/B` に非依存で `C1 → M1 (1-η_1)` / `C2 → M2 (1-η_1)`、下流は極性 $\pi_b$ 対応の反相関遷移（未分裂 $P^2$ で満額回収可能）。

### 2.3 探索期 E1 記号接地（`PSR_VQ_A_POLYAK`・全非神託腕で共通凍結）
- 独立探索ストリーム（`T_E1 = 4,500`, $p_{\text{obs}} = 0.30$）上で、6 ヘッド凸ロジスティック SGD（$\eta_0 = 0.12, \eta_n = 300$, L2 $2\times 10^{-3}$, 勾配クリップ $[-10,10]$, ロジットクリップ $[-8,8]$ ＋ Polyak 平均 `Va (6×16), ca (6)`；開門 $\min_h n_h \ge 120 \land \text{FIFO}=96$ → 最遠点初期化 $O=6$ → FSCL `lr=0.05, 0.98/0.02` ＋ 死符号再配置 `150` 歩）を実行し完全凍結。末尾 `600` 歩の再符号化混同行列から `6! = 720` 順列のトレース最大対応 $\pi_{\text{E1}}$ を**評価診断専用**に算出（未使用符号語あり・対象ハブ像非一意は `reach = false` で分母 32 保持）。

---

## 3. 運用期 TRM アルゴリズム・毎歩順序・行動 LCB 式・集約保存則・対照群

### 3.1 初期化・1 歩局所学習・毎歩の厳密実行順（全経路 `0 bytes`）
- 事前確保バッファ `S_MAX = 18`（基底 `1..6`、トークン $o$ 分裂時の子 $c_1(o) = 6 + 2(o-1) + 1$［`prev == hstar[o]`］および $c_2(o) = c_1(o) + 1$［`prev != hstar[o]`］）。任意の活性状態 $u$ の基底トークン写像を $\text{base}(u) = (u \le 6 ? u : (u - 7) \div 2 + 1)$ と定義する。
- **初期値（`t = 0`）**: 初期活性集合 $\mathcal{A}_0$（`FIXED_S_MAX` は全 12 子、`E4C` 等は基底 `1..6`）に対し $\alpha[s, v] = 1/|\mathcal{A}_0|$（非活性は `0.0`）、$N_1[s] = 0$, `r_cnt[s, 1..2] = 0`, `r_n[s] = 0`, `vis[s] = 0`, `sn1[s] = sn2[s] = 1`。
- **毎歩 `t = 1..T` の厳密実行順（行動→結果更新の因果分離）**:
  - **(a) 維持費決済**: `b_base[t] + C_STATE * (s_active - S0)` を支払い、`E_body <= 0` で即死亡（`SPLIT_WALLET`・`FREE_SPLIT` は §3.4 規則）。
  - **(b) 1 歩遷移更新・STM 格納（`t >= 2`）**: 行動前に `x_t` を凍結 E1 で符号化し $\hat{o}_t$ と現在状態 $s_t$ を確定。見送り行動であっても必ず 1 歩遷移 $\alpha[r_{t-1}, s_t] \mathrel{+}= 1.0, N_1[r_{t-1}] \mathrel{+}= 1$ を更新（検証中トークン $o$ のシャドウ行 `sh_alpha[o, s_t] += 1.0, sh_emp[o] += 1` も同時更新）。`t >= 3` で `prev_o` 未分裂ならリングバッファへ `(prev2_tok, o_t, t-1)` を格納。
  - **(c) 行動決定→決済→局所結果更新**:
    - **Phase 1（`t % 3 == 1`）**: まず行動決定として基礎安全行動 `a_safe = choose_safe(sn1[s_t], sn2[s_t])` を選ぶ。次に決済・開示として外部 $r_t \in \{1, 2\}$ を観測し、① `t >= 4` なら 2 歩前の未決済予約 `pend_t == t - 2` の損益を `E_body`（および検証対象窓内 `pend_t ∈ (t_split, t_split + T_VERIFY]` なら `clone_net / shadow_net`）へ計上、② 基礎安全行動 `a_safe` の損益を `E_body` へ計上（`E_body <= 0` で即死亡）、③ 局所結果表 `r_cnt[s_t, r_t] += 1, r_n[s_t] += 1`・`sn1/sn2[s_t]`（および検証中シャドウ結果表）を更新。
    - **Phase 2（`t % 3 == 2`）**: §3.2 の $P^2$（`TRUNCATED_1STEP` は $P^1$）で予約行動 `a_hub`（検証中なら `P_shadow^2` で `a_shadow` も）を選び、2 スロット固定バッファへ `(a_hub, a_shadow, o_t, t)` を登録。
    - **Phase 3（`t % 3 == 0`）**: 行動・決済なし。
  - **(d) 訪問数更新**: `vis[s_t] += 1`（検証中なら `sh_vis[o_t] += 1`）。
  - **(e) 遅延ライブ刈り込み判定**: `verifying[ho] && t == verify_end[ho]`（`verify_end = t_split + T_VERIFY + 2`）のトークンを判定・必要時刈り込み。
  - **(f) STM 候補評価**: `t >= 3 && !splitd[prev_o] && t >= cool[prev_o] && stm_n[prev_o] == cap` なら §3.3 を評価。
  - **(g) 保留分裂実行**: 保留中トークンについて流動性ゲート成立時に保存的分裂を実行。

### 3.2 $P^2$（および $P^1$）行動選択 LCB 式
- 行正規化 $P[r, v] = \alpha[r, v] / \sum_{u \in \mathcal{A}} \alpha[r, u]$、$w_{\text{settle}}(v) = r_n[v]/(\text{vis}[v] + 1)$、$\hat{r}(v, y) = (r_{\text{cnt}}[v, y] + 1)/(r_n[v] + 2)$。
- **2 歩展開（`E4C` 等）**:
  $$\hat{q}^{(2)}(r, y) = \sum_{u \in \mathcal{A}} P[r, u] \sum_{v \in \mathcal{A}} P[u, v]\, w_{\text{settle}}(v)\, \hat{r}(v, y), \qquad k_{\text{eff}}^{(2)}(r) = \min\!\Big(N_1[r],\; \Big\lfloor \sum_{u \in \mathcal{A}} P[r, u]\, N_1[u] \Big\rfloor,\; \Big\lfloor \sum_{v \in \mathcal{A}} (P^2)_{r, v}\, r_n[v] \Big\rfloor\Big)$$
- **1 歩打切り（`TRUNCATED_1STEP`）**:
  $$\hat{q}^{(1)}(r, y) = \sum_{v \in \mathcal{A}} P[r, v]\, w_{\text{settle}}(v)\, \hat{r}(v, y), \qquad k_{\text{eff}}^{(1)}(r) = \min\!\Big(N_1[r],\; \Big\lfloor \sum_{v \in \mathcal{A}} P[r, v]\, r_n[v] \Big\rfloor\Big)$$
- 共通行動規則（$k_{\text{eff}}$ は下流不確かさを反映する保守的ボトルネック指標であり、厳密有限標本被覆保証ではなく `dp_audit_e4c.jl` と陰性対照で検証する）：$q_{\text{tot}} = \hat{q}_1 + \hat{q}_2 \ge 0.5$ かつ $k_{\text{eff}} \ge n_{\min} (=7)$ であり、$p_y = \hat{q}_y / q_{\text{tot}}, p_{\max} = \max(p_1, p_2)$ が
  $$p_{\max} - z_{\text{act}} \sqrt{\frac{p_{\max}(1 - p_{\max})}{k_{\text{eff}} + 3}} > p^* \qquad (z_{\text{act}} = 2.10,\; p^* = 0.60)$$
  を満たすときのみ $a_{\text{hub}} = \arg\max_{y \in \{1,2\}} p_y$、それ以外は見送り `0`（同点も `0`）。

### 3.3 STM 保留検証・自己遷移込み集約保存分裂・遅延ライブ刈り込み
- **スライディング STM（`STM_CAP = 32`, 前半 `16` 適合＋後半 `16` 保留、強制空白なし）**:
  - 不採択時はバッファを破棄せず `RETRY_COOLDOWN = 96` 歩後に最新 32 訪問窓で再判定。
  - 適合前半 16 訪問で 1 歩遷移最尤対数尤度最大となる単一文脈 $h^* \in \{1..6\}$（両群非空・同点は最小 $h^*$）を選定。Dirichlet 一様平滑化 $p_L(nt)=(c_L[nt]+1/6)/(n_L+1)$, $p_R(nt)=(c_R[nt]+1/6)/(n_R+1)$, 親 $p_P(nt)=(c_P[nt]+1/6)/(n_P+1)$ を構築。
  - 保留後半 16 訪問において、**片群が空（`nVL == 0` または `nVR == 0`）なら即棄却**。両群非空なら $\Delta\mathcal{L}_{\text{trans}} = \sum_{i=17}^{32} (\ln p_{\text{child}}(nt_i) - \ln p_P(nt_i)) \ge \tau_{\text{ll}}$ を確認。
  - **凸最大 2 歩採算ゲート**: 既学習下流分布 $v_{\text{next}}[u, y]$（$u$ が分裂済みなら $u$ の 2 子を訪問比加重した平均下流分布、未分裂なら $\sum_{v \in \mathcal{A}} P[u, v] w_{\text{settle}}(v) \hat{r}(v, y)$）から保留後半の群別平均 $\bar{q}_L, \bar{q}_R$（比率 $w_L, w_R$、親比較 $\bar{q}_P = w_L \bar{q}_L + w_R \bar{q}_R$）に対し、
    $$Q_{\max}(q) = \max\!\big(0,\; q_1 G_{\text{hub}} - q_2 L_{\text{hub}},\; q_2 G_{\text{hub}} - q_1 L_{\text{hub}}\big), \qquad \text{dr} = w_L Q_{\max}(\bar{q}_L) + w_R Q_{\max}(\bar{q}_R) - Q_{\max}(\bar{q}_P)$$
    両端込み訪問率 $p_v = \text{STM\_CAP} / \max(1, t - t_{\text{oldest}})$ が **`H_PAY * pv * dr >= C_SPLIT + C_STATE * H_PAY`**（`H_PAY = 480`, 閾値 `1,160`）を満たせば候補合格。
- **自己遷移・分裂済み前駆込みの厳密集約保存分裂（`max|P_new^k M - M P_old^k| < 1e-12`, $k=1,2,3$）**:
  - トークン $o$ を $h^*$ で $(c_1, c_2)$ へ分裂する直前の活性集合 $\mathcal{A}_{\text{old}}$・正規化行列 $P_{\text{old}}$ に対し：
    1. **流入列の再配分**: すべての $u \in \mathcal{A}_{\text{old}} \setminus \{o\}$ について、$\text{base}(u) == h^*$ なら $\alpha_{\text{new}}[u, c_1] = \alpha_{\text{old}}[u, o], \alpha_{\text{new}}[u, c_2] = 0$、そうでなければ $\alpha_{\text{new}}[u, c_1] = 0, \alpha_{\text{new}}[u, c_2] = \alpha_{\text{old}}[u, o]$ とし、$\alpha_{\text{new}}[u, o] = 0$（現在検証中の他トークン $o' \ne o$ の `sh_alpha[o', :]` にも同一の列変換を適用する）。
    2. **子の流出行（自己遷移質量を含む保存配分）**: 各子 $c_i \in \{c_1, c_2\}$ に対し、すべての $v \in \mathcal{A}_{\text{old}} \setminus \{o\}$ へ $\alpha_{\text{new}}[c_i, v] = \kappa_0 P_{\text{old}}[o, v]$（$\kappa_0 = 2.0$）、自己遷移質量 $P_{\text{old}}[o, o]$ は $o == h^*$ なら $\alpha_{\text{new}}[c_i, c_1] = \kappa_0 P_{\text{old}}[o, o]$、そうでなければ $\alpha_{\text{new}}[c_i, c_2] = \kappa_0 P_{\text{old}}[o, o]$ へ配分し、$\alpha_{\text{new}}[c_i, o] = 0$, $N_1[c_1] = N_1[c_2] = 0$ とする。
    3. 子の局所結果表は `r_cnt[c_i, :] = r_cnt[o, :]`, `r_n[c_i] = r_n[o]`, `vis[c_i] = vis[o]` で初期化し、シャドウ保存領域 `sh_alpha[o, :]`（活性列上）、`sh_emp[o]`, `sh_r_cnt[o, :]`, `sh_r_n[o]`, `sh_vis[o]` を複製保持する。
- **遅延ライブ刈り込み（厳密 330 歩対象＋2 歩精算待ち）**:
  - 対象予約窓は半開区間 **`(t_split, t_split + T_VERIFY]`**（`t = t_split+1 .. t_split+330`、厳密 330 歩；`pend_t <= t_split` の分裂前予約は財布のみ決済し `clone_net / shadow_net` には計上しない）。
  - シャドウ行動 `a_shadow` は、現在の活性 $P$ をトークン $o$ だけ集約写像 $M_o$ で畳んだ上で親行 $o$ を正規化 `sh_alpha[o, :]` に置換した行列 `P_shadow` の 2 歩展開 `P_shadow^2`（$N_1 = \text{sh\_emp}[o]$）から §3.2 規則で算出する。
  - 全対象予約の決済が完了する **`t == t_split + T_VERIFY + 2`**（`= t_split + 332`）のステップ (e) で `clone_net <= shadow_net + C_STATE * T_VERIFY` なら刈り込みを実行する。刈り込み時は流入列を合算 $\alpha[u, o] = \alpha[u, c_1] + \alpha[u, c_2]$（他トークンの `sh_alpha` にも同一合算を適用）、親行と親結果表を `sh_alpha[o, :] / sh_emp[o] / sh_r_cnt[o, :] / sh_r_n[o] / sh_vis[o]` から復元し、`PRUNE_COOLDOWN = 330` 歩を設定する。

### 3.4 12 腕（11 オンライン腕＋1 最終状態因果切除対照）・独立プローブ・CAL 選定
- **オンライン 11 腕**:
  1. **`E4C_TRM_SPLIT`**（主腕）
  2. **`FIXED_SMALL_S`**（未分裂 $S = 6$ 固定・$P^2$ 計画）
  3. **`FIXED_S_MAX`**（先読みなし固定 $S = 12$［`extra = 6`］・$P^2$ 計画：各基底語 $o$ に 2 スロット $(c_1, c_2)$ を `t = 1` から割当。初回前駆欠損 `t = 1`［`prev_tok = 0`］時は $c_1(o)$ へ写像し、最初に観測された非零前駆 `prev_tok > 0` を `first_prev[o]` として永続固定［誤トークンでもそのまま固定］、以後 `prev_tok == first_prev[o]` を $c_1(o)$、他を $c_2(o)$ へ写像）
  4. **`SHARED_ROW_LIVE`**（同一の分裂・費用・流入ルーティング・局所結果表を持ち、分裂語 $o$ の子 $(c_1, c_2)$ の流出行だけ共通親行 $\alpha[o, :]$ を読み書き）
  5. **`TRUNCATED_1STEP`**（§3.2 の $P^1$ 1 歩打切り計画・分裂なし）
  6. **`NO_LIQ_SPLIT`**（流動性留保 `E_reserve = 0`、`E_body >= C_SPLIT` で即実行）
  7. **`PURE_BIC_TRANS`**（$\lambda_{\text{bic}} = 1.0$、全 32 訪問で `h* = argmax_h [LL_MLE(L) + LL_MLE(R)]`［両群非空・同点最小］、`df = max(1, K_obs - 1)`［32 訪問内で観測された相異なる次トークン数 `K_obs`］、`2*(LL_split - LL_pooled) > λ * df * log(32)` で採択、2 歩 `dr` ゲートなし、`E_reserve = 0`、実費・ライブ刈り込みあり）
  8. **`PURE_BIC_CAL`**（CAL 選定 $\lambda_{\text{bic}}^*$ を用いる `PURE_BIC_TRANS`）
  9. **`SPLIT_WALLET`**（E4b 継承：`E_struct = div(E_INIT * rho_split, 100)`, `E_body = E_INIT - E_struct`、正の収入は `div(g * rho_split, 100)` を `E_struct` へ配分、`C_SPLIT` と追加 `c_state` は `E_struct` から支払［不足時は最新分裂を LIFO 刈り込み］、基礎 `b_base` と損失は `E_body` から支払、`E_body <= 0` で死亡）
  10. **`FREE_SPLIT`**（E4b 継承：実財布から `C_SPLIT`・追加 `c_state` を引かず `E_reserve = 0`、`τ_ll = 0`・`dr` ゲートなし［`ΔL_trans > 0` かつ保留両群非空で採択］。事後共通価格仮想台帳には実 `b_base`, `C_SPLIT`, 追加 `c_state`, 損益をすべて記帳し、仮想台帳 `<= 0` で仮想破綻後は `score_E = 0` 固定）
  11. **`NO_STM_SPLIT`**（`STM_CAP = 4`［前半 2 適合＋後半 2 保留］、`τ_ll = 0.0`［`best_h > 0`・保留両群非空・`ΔL_trans > 0.0` で採択］、`dr` ゲートなし。それ以外の `C_SPLIT`・流動性 `E_reserve`・`T_VERIFY = 330` 刈り込み・`RETRY_COOLDOWN = 96`・`PRUNE_COOLDOWN = 330` は `E4C` と完全同一。適合 2 件が異なる前駆なら最小 `h*` を採択する厳密全列挙値を `dp_audit_e4c.jl` で検証）
  （加えて診断専用の非ゲート基準 **`ORACLE_TOKEN`** を併記）
- **オフライン因果切除対照（`SHARED_ROW_CLONE`・カウント合算親行等価版）**:
  - `E4C_TRM_SPLIT` の運用終了時（`t = T`）凍結状態に対し、同一の分裂履歴・流入ルーティング・局所結果表を保ったまま、分裂している各語 $o$ の 2 子の流出行 $P[c_1, :], P[c_2, :]$ を、**カウント合算の親等価行 $\text{normalize}_{\mathcal{A}}(\alpha[c_1, :] + \alpha[c_2, :])$** に置換して独立プローブ上の未見 $k=3$ 対数損失を比較する。
- **独立未見プローブ `T_PROBE = 900` 歩（有効 299 対）でのクローン $k=3$ 評価（A4・ゼロフィードバック）**:
  - 全腕共通の独立プローブ系列（同一 $Q, U_{\text{sig}}, \eta_1, \eta_2, \pi_b, \text{mixed\_hub}, \rho_{\text{env}}$、新規乱数）の Phase 1 `t = 1, 4, ..., 895`（**`299` 対**）について、初期前駆 `t = 1` は `prev_tok = 0`（各腕の `prev = 0` 規則適用）で開始状態 $s_0$ を決め、凍結 $P^3$ から
    $$\hat{q}^{(3)}(s_0, y) = \sum_{v \in \mathcal{A}} (P^3)_{s_0, v}\, w_{\text{settle}}(v)\, \hat{r}(v, y), \qquad q_{\text{tot}}^{(3)} = \hat{q}^{(3)}(s_0, 1) + \hat{q}^{(3)}(s_0, 2)$$
    とし、$q_{\text{tot}}^{(3)} > 10^{-12}$ なら $p_y = \text{clamp}(\hat{q}^{(3)}(s_0, y)/q_{\text{tot}}^{(3)}, 10^{-6}, 1 - 10^{-6})$、分母 $\le 10^{-12}$ なら $p_y = 0.5$ として $-\ln p_{r_{t+3}}$ の 299 対平均を `k3_ll` とする（死亡個体は全 299 対に $\ln(2)$ を代入）。
  - 外部監査診断（非エージェント機能、A5）：同一プローブの潜在軌道 $(o^{\text{pr}}_t, r^{\text{pr}}_t)$ に対し外来ノイズ $d'_t(\rho_{\text{env}} = 0.97)$ のみを独立再抽選した連続ストリーム $x'_t$ 上でも `E4C` vs `SHARED_ROW_CLONE` の `k3_ll` を透明報告する。
- **CAL 選定手続き（`CAL 711401..32`、両 $\rho_{\text{env}}$ 共通の 1 組、全 4 段とも最終同点は最小候補値）**:
  1. `E_reserve = 540` 固定下で `τ_ll* ∈ {1.5, 2.0, 2.5, 3.0, 3.5}` を両 $\rho_{\text{env}}$ 合算 `(ALIAS T+L 到達数) - 3 * (USELESS T + COIN T 残存不要分裂数)` 最大化で選定。
  2. `τ_ll*` 固定下で `E_reserve* ∈ {300, 420, 540, 660, 780}` を両 $\rho_{\text{env}}$ 合算 `ALIAS (T+L)` 完走数 → 中央 `score_E` → 最小 `E_reserve` で選定。
  3. `PURE_BIC_CAL`: `λ_bic* ∈ {1.0, 1.5, 2.0, 2.5, 3.0}` を `ALIAS (T+L) + USELESS T + COIN T` 完走数 → 中央 `score_E` → 最小 `λ_bic` で選定。
  4. `SPLIT_WALLET`: `rho_split* ∈ {10, 15, 20, 30, 40, 50, 60, 70, 80, 90}%` を `ALIAS (T+L)` 完走数 → 中央 `score_E` → 最小 `rho_split` で選定。

---

## 4. 確定指標・同点／死亡規則・全 7 主ゲート（両 $\rho_{\text{env}} \in \{0.00, 0.97\}$ 個別 AND 結合、$N = 32$ 全例保持）

- **指標・検定規則（E4b 厳密継承・曖昧性ゼロ）**:
  - **`score_E`**: 完走生存時は総残高 `E_body + E_struct`（通常腕は `E_body`）、死亡時は `0`（`FREE_SPLIT` は仮想台帳残高、仮想破綻後は `0` 固定）。
  - **`UB95(ctrl - main)`**: 対応あり差 $d_i = \text{score\_E}(\text{ctrl}, i) - \text{score\_E}(\text{main}, i)$（$i = 1..32$）の片側 95% t 上限 $\bar{d} + t_{0.95, 31}\, s_d / \sqrt{32}$（`UB95 < 0` が `main` の期待優越；全差 `0` は不成立）。
  - **同点・両死亡・条件付き空集合規則**: `score_E` 符号勝数・`k3_ll` 符号勝数・累積不要分裂減のすべてで**同点および両死亡（`0 == 0`、`ln(2) == ln(2)`）は `E4C` の非勝利**として計上（分母 32 固定）。両生存部分集合で中央差 `< 0` を課す条件付き比較は、**両生存集合が空（0 件）なら不合格**とする。McNemar 検定で不一致対が `0` 件のときは片側 `p = 1.0` とする。
  - **`τ_exec` と時機差 (i)/(ii)**: 誤分裂を含めいずれかの内部トークンへ初回分裂を実行した歩 `t <= 3000`（未実行・実行前死亡は `3001`）。(i) `main` が `TIGHT/LOOSE` 両方で `<= 3000` かつ `τ_exec,TIGHT > τ_exec,LOOSE`（同値・`3001` はすべて `false`）。(ii) 同一 seed で両腕とも両タイミング `<= 3000` かつ `Δτ_exec(main) > Δτ_exec(ctrl)`（同値・未実行はすべて `false`）。
  - **真分裂到達**: 評価専用 $\pi_{\text{E1}}$ が潰れ・対象ハブ像非一意なしで有効であり、`t = 3000` 生存、真対象ハブ対応符号語すべてが `A/B` 対応符号語で分裂し、残存各分裂の最後実行時刻が `<= T - T_VERIFY - 2 (= 2668)` で検証完走済み、かつ非対象符号語がすべて未分裂であること。
  - **多重検定の扱い**: 全 7 主ゲートは交差合併（AND 結合）として判定し、さらに E4b と同様に各 $\rho_{\text{env}}$ の主要方向性検定族全体に対する **Holm-Bonferroni 補正片側 p 値**を透明診断報告する。

- **全 7 主ゲート（`G-CAL-PRECOND` は CAL 帯 `711401..32`、他は未見 TEST 帯 `711501..32`；両 $\rho_{\text{env}} \in \{0.00, 0.97\}$ 個別 AND）**:
  1. **`G-ENG`（2 段階分離）**:
     - **`G-ENG-PRE`（本走・`test_started.stamp` 作成前）**: `dp_audit_e4c.jl` PASS ＋ 使い捨て帯 `U2` 全経路（通常・分裂・刈り込み・死亡・遅延決済）`0 bytes`（`<= 2.0 ms`）＋ 分裂直後集約保存検査 `max|P_new^k M - M P_old^k| < 1e-12 (k=1,2,3)`（自己遷移・既分裂前駆ケース含む）全 PASS。
     - **`G-ENG-RUN`（本走中・本走後）**: 全 11 オンライン腕×32 seed×両 $\rho_{\text{env}}$ 保存違反・オーバーフロー・復活・非有限すべて **`0`** ＋ `E4C` 本走全ステップ（`tokenize_frozen!` 込み）発火全経路 **`0 bytes`**・GC 有効 `max <= 2.0 ms`。
  2. **`G-CAL-PRECOND`**（CAL 帯、両 $\rho_{\text{env}}$ 個別）: ① `FIXED_SMALL_S` `ALIAS TIGHT >= 30/32`、② `FIXED_S_MAX` `ALIAS LOOSE >= 16/32`、③ `τ_exec(E4C) > τ_exec(NO_LIQ)`（両 `<= 3000`）`ALIAS TIGHT >= 16/32`。
  3. **`G-POS-ALIAS`**（`ALIAS TIGHT & LOOSE`）: `E4C` 完走 `>= 28/32`・真分裂到達 `>= 24/32`；vs `FIXED_SMALL_S`・`FIXED_S_MAX`・`TRUNCATED_1STEP`・`SHARED_ROW_LIVE` の 4 腕すべてで `score_E >= 23/32` & `UB95 < 0`。
  4. **`G-K3-CLONE`（独立プローブ 299 対・未見 $k=3$ 因果外挿ゲート、`ALIAS TIGHT & LOOSE`）**: `k3_ll` 全例で `E4C < FIXED_SMALL_S`・`E4C < SHARED_ROW_LIVE`・**`E4C < SHARED_ROW_CLONE`** の 3 対照すべて **`>= 25/32`** かつ両生存部分集合が非空で中央差 `< 0`（さらにノイズ再抽選診断ストリーム $x'_t$ 上の `E4C < SHARED_ROW_CLONE` を透明報告）。
  5. **`G-MIXED`**（`MIXED TIGHT`）: 真分裂到達 **`>= 23/32`**。
  6. **`G-WALLET`**（`ALIAS TIGHT`）:
     - vs `NO_LIQ_SPLIT`: 対応あり片側正確 McNemar `p <= 0.05` & `UB95 < 0` & `mean(score_E(E4C)) > 0`。
     - vs `PURE_BIC_TRANS` / `PURE_BIC_CAL` / `SPLIT_WALLET`: `score_E >= 23/32` & `UB95 < 0`。
     - 時機差 (i) `>= 24/32`、時機差 (ii) vs `NO_LIQ` & `PURE_BIC_TRANS` 各 `>= 24/32`。
  7. **`G-NEG`**（`USELESS_BRANCH / BRANCH_COIN / BRANCH_SIMPLE` `TIGHT`、両 $\rho_{\text{env}}$ 個別）:
     - 全 3 陰性環境共通：終了時不要分裂残存 **`<= 4/32`**、対 `FIXED_SMALL_S` 両腕生存 `>= 28/32`、**`E4C` のみ死亡 `== 0/32`**（片側 95% 正確上限 `0.0894 <= 0.10`）。
     - `USELESS_BRANCH`: vs `PURE_BIC_TRANS`・`PURE_BIC_CAL`・`FREE_SPLIT`・`NO_STM_SPLIT` で累積不要分裂減 `>= 23/32` & `score_E >= 23/32` (`UB95 < 0`)。
     - `BRANCH_COIN`: vs `FREE_SPLIT` & `NO_STM_SPLIT` で累積不要分裂減 `>= 23/32` & `score_E >= 23/32` (`UB95 < 0`)。
     - `BRANCH_SIMPLE`: vs `FIXED_S_MAX` & `TRUNCATED_1STEP` で `score_E >= 23/32` (`UB95 < 0`)。
