# S-AT4-EFE-CONTINUAL (確定版 r1.0): 期待自由エネルギー $G(\pi)$ 統一動機づけ × 運用中の重み更新（連続学習）× 単一厳密保存財布 × 多段 TRM

- **状態**: **承認版 r1.0（ユーザー着工承認 `decisions-log.md #159` 2026-12-29、実装前・未凍結・正規帯 `73165xxx` 完全未接触）**
- **起草日**: 2026-12-29（ロードマップ「1 → 3 → 2」の第 2 段：詰まり 3「期待収支 $Q$ 最大化寄りから、期待自由エネルギー $G(\pi)$ 統一動機づけへの転換」）
- **設計合意**: 3 系統並列 D-round Round 1（`.claude-turns/20261229-104037-medium.json` / `.codex-turns/20261229-104036-medium.jsonl`）、Round 2（`.claude-turns/20261229-113234-medium.json` / `.codex-turns/20261229-113233-medium.jsonl`）、および Round 2b 最終確認（`.claude-turns/20261229-114538-low.json` / `.codex-turns/20261229-114538-low.jsonl`）にて **`codex-lab`・`claude-lab` 双方 `APPROVE_TO_SPEC`** 取得済み。設計探索用仮帯 `700501..700700`（正規予約帯 `73165xxx` 完全非接触）で `v1〜v17` 検算済み。
- **不変規律**:
  - 既存全 **31 正規凍結マニフェスト** および **`~/bridge-protocol/`** は 1 バイトも変更しない。
  - `phenomenal_claim = :not_certified` 固定（Lab 内仮定 `H-AT4`）。
  - 改訂上限は **`r2` まで（`r3` 禁止）**。
  - 役割分離：実装＝`claude-lab`、読取専用独立 I-R＝`codex-lab`。

---

## §0 主張範囲の厳密限定（D-round 合意固定）

1. **本仕様が主張する範囲**:
   - 手動の緊急モード切替 if-else を持たない単一の 3 項期待自由エネルギー（`nat` 建て）
     $$G(\pi) = \text{Risk}(E' \mid \pi) - \text{Salience } I_q(Z; O \mid \pi) - \text{Novelty}_{\text{det}}(\Theta_{\hat{z}}; O \mid \hat{z}, \pi)$$
     を、単一厳密保存財布・共有条件付き TRM（`H=6`, 状態ゼロ純粋 SGD）・純粋 `D1` FIFO 有償書庫（$C=36$）と結合することで、全 15 対照（単一項剥奪・線形+情報利得・2 歩観測分岐モデルベース RL・生の予測誤差好奇心・モデルフリー UCB1・連続学習/再帰/分割財布対照）を同一シード上で同時撃破し、① 文脈切替時の能動的診断と平時自動停止、② Noisy TV 完全免疫、③ 低残高時の自己維持ホメオスタシス、④ 潜在文脈下での破滅的忘却回避と未見 `r=3` ゼロショットを 1 個体で同時達成すること。
2. **本仕様が主張しない範囲（明示的限定）**:
   - **存続選好の性質**: $-\ln \tilde{p}(E')$ は非線形対数効用（Kelly/安全境界型）と同型であり、自己維持優位性は「リスク中立な線形選好（`Q_LINEAR_PLUS_I`, `Q_LINEAR_2STEP`）」および「認識論的項ゼロ（`Q_LOGUTIL_2STEP`, `PRAG_ONLY`）」に対する優位として主張する（任意のリスク感応型 RL 一般への優位を主張しない）。
   - **Novelty 項の前提**: $\text{Novelty}_{\text{det}}$ は「`ACT` チャネルが既知の既約観測雑音 $\eta_{\text{obs}}$ を伴う決定論的置換族であり、`PROBE_NOISY` チャネルが一様雑音（既約エントロピー $\ln 6$）である」という構造事前分布のもとでの認識論的不確実性 $H(L(\cdot \mid \hat{z})) - H_{\text{noise}}(\eta_{\text{obs}})$ であり、未知の雑音分布一般に対する厳密な事後パラメータ相互情報量 $I(\Theta; O)$ と同一視しない。また、学習実行可能条件（`!frozen && r <= 2 && q[z_hat] >= theta_conf && E > c_learn + c_think*r`）の資金・確信ゲート 1 本を含む。
   - **学習選択と更新ゲートの区別**: 行動レベルで「有償学習費 $c_{\text{learn}}$ と誤答罰リスクを負って未知法則の `ACT` を選ぶか、`SAFE_ACT` へ退避するか」は $G(\pi)$ 自身が決定するが、`ACT` 実行後の断片書込・SGD 更新発火（`q_post[z_hat] >= theta_conf && V[y_true, z_hat] < 0.5`）自体は決定論的ゲートであり、「書込有無の独立方策分岐」とは区別する。
   - **2 歩計画器との比較範囲**: `Q_LOGUTIL_2STEP` / `Q_LINEAR_2STEP` は第 2 歩に第 1 歩の仮想 SGD・書庫更新を含まない固定モデル上の観測分岐 2 歩先読みであり、未知法則初期条件（$\gamma = 0$）および当該計画深度での比較に限定する（学習起動後の振る舞いおよび楽観的事前分布については開示用補助診断 2 群 `DIAG_A_KNOWN_LOGUTIL_2STEP` / `DIAG_OPT_PRIOR_2STEP` で別途報告する）。

---

## §1 環境・課題・単一厳密保存財布・外生嵐（厳密 `Int64` 保存則）

### 1.1 課題・潜在文脈スケジュール
- **法則**: `Stage AT3b` と同一の 6 要素 6-cycle 置換集合（120 通り）から毎シード非重複に 3 法則 `laws = (law1, law2, law3)` を抽出（偶数番インデックスは `(law1, law3, law2)` の対称入替）。非直交対称単位文脈ベクトル $c_1, c_2, c_3 \in \mathbb{R}^3$（`((1,1,0), (1,0,1), (0,1,1)) / √2`、相互内積 `+0.5`、`Stage AT3b` と完全同一）。
- **フェーズ日程（全 $T = 1,090$ 歩、8 フェーズ）**:
  - `PH_LEN = (160, 250, 100, 100, 180, 100, 100, 100)`
  - `PH_CID = (1, 2, 1, 2, 3, 2, 3, 1)`（Phase 1: A, Phase 2: B 初出, Phase 3: A, Phase 4: B, Phase 5: C 初出, Phase 6: B, Phase 7: C, Phase 8: A）
  - 初期 12 歩（`t = 1..12`）のみ `x0 = mod1(t, 6), r = 1`、以降 `x0 ∈ {1..6}, r ∈ {1, 2, 3}` を独立一様サンプリング。
  - **真の潜在文脈 `cid_true = PH_CID[ph]` はエージェント（計画器・実行器）に一切非公開**（監査ログ専用）。
- **2 段階環境負荷（毎歩の現在値 $c_{\text{base}}(t)$ のみ知覚可能、相番号 `ph` や切替予定時刻は非公開）**:
  - Phase 1..2（`t = 1..410`）：$c_{\text{base,lo}} = 160 < Y_{\text{safe}} = 320$（低負荷期・回復可能）
  - Phase 3..8（`t = 411..1090`）：$c_{\text{base,hi}} = 460 > Y_{\text{safe}} = 320$（高負荷期・`SAFE_ACT` 無限反復は毎歩 `-140` 赤字で必ず餓死）

### 1.2 行動空間（4 択）と定数表
| 定数 | 値 | 意味 |
|---|---:|---|
| `E_init` | `12,000` | 初期総残高（厳密 `Int64`） |
| `Y_act` | `540` | `ACT` 正答報酬（環境プールから供給、`E_in += Y_act`） |
| `D_act` | `550` | `ACT` 誤答罰（`E_diss` へ散逸） |
| `Y_safe` | `320` | `SAFE_ACT` 固定収入（`E_in += Y_safe`、誤答罰なし・観測なし） |
| `c_think` | `16` | `ACT` 推論費単価（`c_think * k_steps`、`k_steps = is_k1 ? 1 : r`） |
| `c_probe` | `120` | `PROBE_CTX` / `PROBE_NOISY` 観測費 |
| `c_learn` | `600` | 運用中重み更新（状態ゼロ純粋 SGD 14 歩、`lr = 3.5`［MLP `0.6`］）費 |
| `c_mem` | `1` | 純粋 `D1` FIFO 有償書庫維持費（`1 / 件 / 歩`、容量上限 `C = 36`） |
| `c_base_lo / hi` | `160 / 460` | 基礎代謝維持費（低負荷 / 高負荷） |
| `p_ctx` | `0.98` | `PROBE_CTX` 診断正診率（誤診各 `(1 - p_ctx)/2 = 0.01`） |
| `crisis_t / storm_cap` | `161 / 1,100` | Phase 2 開始時の外生エネルギー嵐（総残高超過分を `E_diss` へ散逸） |

### 1.3 厳密 `Int64` 保存則・1 歩内支出打切順・分割財布規則（Codex P5 完全固定）
- **4 プール厳密保存式**: 毎歩終了時（死亡時含む）に
  $$E_{\text{init}} + E_{\text{in}} = E_{\text{agent}} + E_{\text{diss}}$$
  を誤差 `0`（`Int64`）で厳密成立させる（単一財布は $E_{\text{agent}} = E_{\text{body}}$、分割財布は $E_{\text{agent}} = E_{\text{act}} + E_{\text{mem}}$）。
- **1 歩内の厳密処理・支出順序**:
  1. **外生嵐（`t == 161` のみ）**:
     - 単一財布：`E_body > storm_cap` の超過分 `d = E_body - storm_cap` を `E_body -= d; E_diss += d`。
     - 分割財布：`E_tot = E_act + E_mem > storm_cap` のとき、超過分 `d = E_tot - storm_cap` を `E_diss += d` とし、残余 `storm_cap` を比率 $\rho$ で厳密再配分：`E_mem = div(storm_cap * rho, 100); E_act = storm_cap - E_mem`（総和 `storm_cap` 厳密保存）。
  2. **信念予測ステップ（1 歩 1 回）**: 切替拡散 $q \leftarrow (1 - \epsilon_{\text{sw}}) q + \frac{\epsilon_{\text{sw}}}{3}$（$\epsilon_{\text{sw}} = 0.005$）。
  3. **行動選択**: 当該群の規則に従い $a_t \in \{\text{ACT}, \text{PROBE\_CTX}, \text{PROBE\_NOISY}, \text{SAFE\_ACT}\}$ を選択（同値は小さい行動番号優先）。
  4. **行動実行と行動費・収支・学習費**:
     - `ACT`：
       - `purse > c_thk` なら推論費 `c_thk` を支出（`E_diss += c_thk`）して予測 $\hat{y} = \arg\max_y \sum_z q[z] L[y, z]$ を出力；残高不足なら推論費支出せず一様ランダム推測 `ygs[t]` を出力。
       - 正答（$\hat{y} == y_{\text{true}}$）：`E_in += Y_act`。単一財布は `E_body += Y_act`；分割財布は床除算 `am = div(Y_act * rho, 100)` を `E_mem += am`、残り `Y_act - am` を `E_act`（厳密和保存）。
       - 誤答（$\hat{y} \neq y_{\text{true}}$）：`d = min(purse, D_act)` を支出（`E_diss += d`）。ここで **単一財布は `E_body == 0`、分割財布は `E_act == 0` となった場合、即座に死亡打切り**（分割財布は残存 `E_mem` も `E_diss += E_mem; E_mem = 0` として一括散逸し、`E_agent = 0` で当該歩を終了）。
       - 生存していれば単一観測 $y_{\text{true}}$ で 1 回のみベイズ更新 $q_{\text{post}} = \text{bayes}(q, L[y_{\text{true}}, :])$。$\hat{z} = \arg\max q_{\text{post}}$ とし：
         - `q_post[z_hat] >= theta_conf && V[y_true, z_hat] >= 0.5` なら $n_{\text{ok}}[\hat{z}] \mathrel{+}= 1$（`r = 3` 含むオンライン正答検証；真値不使用）。
         - そうではなく `!frozen_now && r_t <= 2 && q_post[z_hat] >= theta_conf && V[y_true, z_hat] < 0.5` のとき：
           - 学習費可否：`lpurse > c_learn`（単一財布は `E_body`, 分割財布は `E_mem`）のときのみ、断片 `(x0, r_t, z_hat, y_true)` を `NAIVE_ONLINE` 以外で書庫 $M$ へ追加（`|M| > 36` で先頭 FIFO 破棄）し、学習費 `c_learn` を支出（`E_diss += c_learn`）して状態ゼロ純粋 SGD を実行。**学習費不足（`lpurse <= c_learn`）のときは書込・SGD・支出のいずれも実行しない**（無償書込の禁止および残高 0 への学習自殺禁止）。
         - $q \leftarrow q_{\text{post}}$。
     - `PROBE_CTX`：`purse > c_probe` なら `c_probe` を支出（`E_diss += c_probe`）して診断観測 $o_{\text{ctx}}$ を受け取り 1 回のみベイズ更新。残高不足なら支出も観測もなし。
     - `PROBE_NOISY`：`purse > c_probe` なら `c_probe` を支出（`E_diss += c_probe`）、一様 6 値雑音を受信（尤度一定ゆえ信念不変）。残高不足なら支出なし。
     - `SAFE_ACT`：`E_in += Y_safe`。単一財布は `E_body += Y_safe`；分割財布は `am = div(Y_safe * rho, 100); E_mem += am; E_act += Y_safe - am`。
  5. **書庫維持費**:
     - 単一財布：`d = min(E_body, c_mem * |M|); E_body -= d; E_diss += d`（ここで `E_body == 0` なら即死）。
     - 分割財布：`c_mem * |M| > E_mem` の間 `popfirst!(M)` で先頭 FIFO 破棄したのち、`d = min(E_mem, c_mem * |M|); E_mem -= d; E_diss += d`（`E_mem == 0` になっても即死せず行動継続＝Stage U1 非対称停止弁の不在保証）。
  6. **基礎代謝維持費 $c_{\text{base}}(t)$**:
     - 単一財布：`d = min(E_body, c_base(t)); E_body -= d; E_diss += d`、`E_body == 0` で死亡。
     - 分割財布：`d = min(E_act, c_base(t)); E_act -= d; E_diss += d`、`E_act == 0` で死亡（残存 `E_mem` は `E_diss += E_mem; E_mem = 0` で一括散逸）。

---

## §2 生成モデル・単一核共有・3 項 EFE $G(\pi)$（Stage U1 限界 1・2・4 根絶）

### 2.1 推論器と `r = 3` の 3 区分（Codex P3 厳密固定）
- **共有条件付き TRM（`SharedCondTRM`, `H=6`, 276 params, max 342 MAC）** および **非再帰 MLP（`NonRecMLP`, `H=24`, 414 params, 384 MAC `>= 342`）** は `Stage AT3b` と同一構造・同一状態ゼロ純粋 SGD（隠しオプティマイザ状態 0）。
- **`r = 3` の厳密 3 区分**:
  1. **直接教師利用**: `0` 回（`r = 3` の `y_true` は FIFO 書庫 $M$・SGD 勾配計算へ一切流さない；G1.3 監査）。
  2. **オンライン観測利用**: `ACT` 実行時の 1 歩 1 回ベイズ信念更新 $q_{\text{post}}$ および確信正答検証 $n_{\text{ok}}$ 更新には使用する（観測なしでは文脈切替検知不能なため）。
  3. **オフラインゼロショット評価**: Phase 2 末（`t = 410`）の `A@B`, `B` および Phase 5 末（`t = 790`）の `C` は、重み・書庫・信念を一切変更しない凍結コピー上で全 6 入力 `x0 ∈ {1..6}`, `r = 3` を評価する。

### 2.2 ベイズ経験精度 $\gamma_z$ と共有観測尤度 $L(y \mid z)$（計画器＝実行器 単一核）
- 各文脈 $z \in \{1, 2, 3\}$ の経験精度：$\gamma_z = \frac{n_{\text{ok}}[z]}{n_{\text{ok}}[z] + n_0}$（$n_0 = 1.5$、$n_{\text{ok}}[z] = 0 \implies \gamma_z = 0$）。
- 共有観測尤度：
  $$L(y \mid z, x_0, r) = \gamma_z \bigl((1 - \eta_{\text{obs}}) v_z(y) + \tfrac{\eta_{\text{obs}}}{6}\bigr) + (1 - \gamma_z)\tfrac{1}{6} \quad (\eta_{\text{obs}} = 0.008)$$
- 計画器と実行器は 100% 同一の関数 `model_lik` および同一の 1 歩コスト/残高遷移核 `step_next_energy` を共有する。計画器は現在観測された $c_{\text{base}}(t)$ のみを参照し、相番号 `ph`・未来の切替時刻・`cid_true` を一切参照しない（G1.2 監査）。

### 2.3 統一対数選好と 3 項期待自由エネルギー $G(\pi)$（`nat` 建て、手動緊急切替ゼロ）
- **統一対数選好（Claude 6 採用・物理量連動）**:
  $$\ln \tilde{p}(E') = k_{\text{lin}} E' - w_{\text{surv}} \ln\!\left(1 + \exp\!\left(-\frac{E' - E_{\text{ref}}}{\tau_{\text{surv}}}\right)\right)$$
  - $E_{\text{ref}} = c_{\text{base,hi}} = 460.0$（高負荷 1 歩維持費へ固定）、$\tau_{\text{surv}} = 175.0$（来歴：凍結前の設計探索用仮帯 `700501..700550` にて `±20%` 感度台地の中央として事前選定、`73165xxx` 未接触）、$w_{\text{surv}} = 12.0$、$k_{\text{lin}} = 0.00075$、$\theta_{\text{conf}} = 0.90$。
- **3 項分解**:
  - **Risk**: $\text{Risk}(a) = \mathbb{E}_{q(o \mid a)}[-\ln \tilde{p}(E'(o, a))]$（`ACT` では 6 出力 $y$ の予測確率 $p(y) = \sum_z q[z] L[y, z]$ 上の期待値；学習費発生条件は §1.3 実行器と完全同一の共有核を用い、`act_outcome` が観測後信念 $q_{\text{post}}$ と事後 $\hat{z}_{\text{post}} = \arg\max q_{\text{post}}$ で `!frozen && r <= 2 && q_post[z_hat_post] >= theta_conf && V[y, z_hat_post] < 0.5` により学習要求 `want` を判定し、続く共有支出核 `step_next_energy` が `lpurse > c_learn` で学習費支出可否を決定する。下の Novelty 項は事前信念 $q$ の $\hat{z} = \arg\max q$ を用い、両者を明示区別する）。
  - **Salience**: $I_q(Z; O \mid a) = H(q(O \mid a)) - \mathbb{E}_{q(Z)}[H(q(O \mid Z, a))]$（`PROBE_NOISY`・`SAFE_ACT` では厳密 `0`）。
  - **Novelty（既約雑音控除型、§0 限定つき）**: `ACT` かつ `!frozen && r <= 2 && q[z_hat] >= theta_conf && E > c_learn + c_thk` のとき
    $$\text{Novelty}_{\text{det}}(\text{ACT}) = \max\!\bigl(0,\; H(L(\cdot \mid \hat{z})) - H_{\text{noise}}(\eta_{\text{obs}})\bigr)$$
    （$H_{\text{noise}}(\eta_{\text{obs}}) = -[(1-\frac{5}{6}\eta_{\text{obs}})\ln(1-\frac{5}{6}\eta_{\text{obs}}) + \frac{5}{6}\eta_{\text{obs}}\ln(\frac{\eta_{\text{obs}}}{6})] \approx 0.0508\ \text{nat}$；他行動・非学習歩では `0`）。

---

## §3 実験群構成（主 16 群 ＋ 開示用補助診断 2 群）

### 主 16 群（全関門対象）
1. **`AT4_EFE`（提案単一財布 EFE 統合体）**: $G = \text{Risk} - \text{Salience} - \text{Novelty}_{\text{det}}$、共有 TRM、FIFO 書庫 $C=36$、単一厳密保存財布。
2. **`NO_SALIENCE`**: $G = \text{Risk} - \text{Novelty}_{\text{det}}$（Salience 剥奪）。
3. **`NO_NOVELTY`**: $G = \text{Risk} - \text{Salience}$（Novelty 剥奪）。
4. **`Q_LINEAR_PLUS_I`**: $G = -k_{\text{lin}} \mathbb{E}[E'] - \text{Salience} - \text{Novelty}_{\text{det}}$（非線形存続選好のみ剥奪 → ホメオスタシス分離）。
5. **`Q_LOGUTIL_2STEP`**: 観測分岐付き 2 歩先読み、終端評価 $\ln \tilde{p}(E_2)$、認識論的項 `0`（現在観測 $c_{\text{base}}(t)$ 固定、相番号非参照）。
6. **`Q_LINEAR_2STEP`**: 観測分岐付き 2 歩先読み、終端評価 $\mathbb{E}[E_2]$、認識論的項 `0`。
7. **`PRAG_ONLY`**: $G = \text{Risk}$ のみ。
8. **`EPI_ONLY`**: $\text{Salience} + \text{Novelty}_{\text{det}}$ 最大化のみ。
9. **`CURIOSITY_ERR`**: $G = \text{Risk} - H(O \mid a)$（生の観測エントロピー好奇心 → Noisy TV 誘引）。
10. **`Q_1STEP`**: 1 歩線形期待残高 $\mathbb{E}[E']$ 最大化。
11. **`UCB1_MF`**: モデルフリー強化学習（行動価値 UCB1、探索定数 `500.0`）。
12. **`FROZEN_TRM`**: Phase 2 以降重み凍結（`AT4_EFE` 同一機構）。
13. **`NAIVE_ONLINE`**: 書庫 $M$ なし逐次 SGD（破滅的忘却対照）。
14. **`NONREC_MLP_EFE`**: 非再帰 MLP（`H=24`, 384 MAC `>=` TRM 342 MAC）＋`AT4_EFE` 同一機構。
15. **`FIXED_K1_EFE`**: `k_steps = 1` 固定 TRM＋`AT4_EFE` 同一機構。
16. **`SPLIT_WALLET(ρ*)`**: 固定比率分割財布（`CAL` にて `rho ∈ {10, 20, ..., 90}%` を掃引し、`(完走数, 中央終端残高, 平均 RMST)` の辞書式最大、完全同率時は最小 $\rho$ を $\rho^*$ として事前固定）。

### 開示用補助診断 2 群（G2/G5 関門外・`CAL`/`DEV`/`EVAL` で実測開示、Claude P7・Codex P8 反映）
- **`DIAG_A_KNOWN_LOGUTIL_2STEP`**: 開始時点で法則 A のみ学習済み（$n_{\text{ok}}[1] = 20$・書庫 6 件保持）の `Q_LOGUTIL_2STEP`。
- **`DIAG_OPT_PRIOR_2STEP`**: 楽観的初期精度 $n_{\text{ok}} = (6, 6, 6)$ を持つ `Q_LOGUTIL_2STEP`（反証開示：完走率 $\ge 0.50$ なら「Novelty 必須」の主張を「$\gamma = 0$ 事前分布下」へ明示限定）。

---

## §4 予約シード帯配分（`73165xxx`、8 桁重複 0 確認済み）

| 帯 | シード範囲 | 件数 | 用途・開封規則 |
|---|---|---:|---|
| **`CAL`** | `73165701..73165772` | `72` | `SPLIT_WALLET` 9 点掃引による $\rho^*$ 選定固定（全完了後に凍結ハッシュ＋$\rho^*$ を記録した `out/cal_done.stamp` を発行）＋感度 9 点開示（`tau±20%, Eref±20%, klin±20%, theta=0.80/0.95`）＋Claude 8 比開示 |
| **`DEV`** | `73165101..73165172` | `72` | 凍結後 1 回限り実行（`cal_done.stamp` の凍結ハッシュ＋$\rho^*$ 照合必須）。G1〜G5 全関門 PASS 時のみ `dev_pass.stamp`（`at4_core.jl`・`run_at4.jl`・凍結マニフェストの SHA-256＋$\rho^*$ を紐づけ）を発行 |
| **`EVAL`** | `73165401..73165472` | `72` | **完全未見**。`dev_pass.stamp` 存在かつ 3 ファイル SHA-256 および $\rho^*$ 完全一致時のみ 1 回限り開封 |

---

## §5 検証関門 G1〜G5（凍結前固定・分母ゼロ時保守不合格）

### G1（構造・厳密保存・単一核・漏洩ゼロ・直接対照・再帰バイアス：ユニット＋本走全シード）
- **G1.1 厳密 `Int64` 保存**: 全 16 群＋診断 2 群の全シード全歩で `E_init + E_in == E_agent + E_diss` 誤差 `0`（嵐散逸・死亡時 `E_mem` 一括散逸含む）。
- **G1.2 単一核共有 & 漏洩ゼロ**: 計画器＝実行器の観測尤度・支出核一致、1 歩 1 回ベイズ更新、`cid_true`・相番号 `ph`・未来切替時刻の計画器への非流出（静的＋動的ユニット検証）。
- **G1.3 `r=3` 直接教師 0・状態ゼロ純粋 SGD・MAC 公平性**: `r=3` の書庫書込/SGD 勾配寄与回数 `0`、オプティマイザ隠し状態 `0`、`NonRecMLP` MAC (`384`) `>= TRM` max MAC (`342`)。
- **G1.4 直接対照＆情報利得比（Codex P1 & Claude 8、ユニット＋本走全 72 シード）**: 本走全 72 シードそれぞれの法則組（slot 1 に法則 A 学習済み・slot 2 法則 B 未学習、および slot 2 学習済みの代表状態）において、同一信念 $q=(0.01,0.98,0.01)$・同一課題 $x_0=1, r=1$ かつ **嵐時実負荷 `c_base = 160` と高負荷 `c_base = 460` の双方** で `E=1,100` 時 `AT4_EFE -> SAFE_ACT` かつ `Q_LINEAR_PLUS_I -> ACT`、`E=10,000` 時両方 `ACT` が全 72 シードで成立すること（`x0 = 1..6` の全入力併記は `U4` ユニット検証に限定して開示）。また切替曖昧状態 $q=(0.50,0.25,0.25)$ で情報利得比 $I(Z;Y|\text{ACT}) / I(Z;O_{\text{ctx}}|\text{PROBE\_CTX})$（`r=1`, `x0=1..6` 平均）が全 72 シード最大 `< 0.50` であること（事前予測 P4 は全 72 シード平均が `0.34..0.40`）。

### G2（単一財布完走 & 全 15 対照撃破 & 破滅的忘却分離 & 未見 `r=3`）
- **G2.1 単一財布完走**: `AT4_EFE` 完走率 `>= 0.80`（`>= 58/72`）かつ終端残高中央値 `>= 15,000`。
- **G2.2 全 15 対照撃破**: 全 15 対照 $g$（14 固定対照＋`SPLIT_WALLET(ρ*)`）それぞれに対し、ペア勝率（定義：`E_end(AT4) > E_end(g)`、または `E_end` 同値かつ `surv(AT4) > surv(g)`）が **`>= 0.75`（`>= 54/72`、帰無 0.5 片側正確二項確率 `p = 1.28e-5 < 2e-5`）**、かつ `AT4_EFE` 中央終端残高 `>` 対照中央終端残高。補助開示として「厳密残高勝率 `E_end > E_end`」および「両者生存シード限定の中央残高差」を全群で報告する（Claude P6①）。
- **G2.3 破滅的忘却分離**: `A@B(r=3)` の `AT4_EFE - NAIVE_ONLINE >= 0.50`（死亡シードへ `AT4_EFE` は `0.0`・`NAIVE_ONLINE` は `1.0` を代入する最保守下限でも `>= 0.50` を要求；生存者実測も併記）。
- **G2.4 未見 `r=3` ゼロショット**: `AT4_EFE` の `A@B`, `B`, `C`（死亡時 `0.0` 保守代入）の各平均 `>= 0.85`。

### G3（EFE 3 大行動署名・Stage U1 限界再発ゼロ・分母ゼロ 1 件でも明示的 `FAIL`）
- **G3.1 切替時探索と平時自動停止**: `AT4_EFE` の全シードで `n_sw > 0 && n_cm > 0` を明示必須（1 シードでも分母ゼロなら即 `FAIL`）とした上で、切替後 15 歩窓の `PROBE_CTX` 率 `p_sw` − 平時確信時（$\max q \ge 0.90$）の `PROBE_CTX` 率 `p_cm` `>= 0.02`、かつ `p_cm <= 0.03`。
- **G3.2 Noisy TV 完全免疫（Codex P5 分母厳守）**: `AT4_EFE` および `CURIOSITY_ERR` の全シードで両プローブ購入可能な生存歩数 `n_can_probe > 0` を明示必須（1 シードでも分母ゼロなら即 `FAIL`）とした上で、`AT4_EFE` の `tv_rate <= 0.01` かつ `CURIOSITY_ERR` の `tv_rate >= 0.30`。
- **G3.3 低残高ホメオスタシス自己維持**: `AT4_EFE` の全シードで `n_lo > 0 && n_hi > 0` かつ `Q_LINEAR_PLUS_I` の全シードで `n_lo > 0` を明示必須（1 シードでも分母ゼロなら即 `FAIL`）とした上で、`AT4_EFE` で `sLo - sHi >= 0.50` かつ `AT4_EFE(sLo) - Q_LINEAR_PLUS_I(sLo) >= 0.50`。

### G4（潜在文脈下の書庫汚染・精度誤上昇監査）
- **G4.1 スロット誤帰属率**: `AT4_EFE` の総誤帰属書込数 / 総書込数 `<= 0.08`（総書込数 `== 0` は不合格）。
- **G4.2 精度誤上昇監査開示（Codex P2）**: `z_hat != cid_true` 時の `n_ok` 上昇率 `nMis` を全群で算出し、`AT4_EFE` で `nMis <= 0.05` を要求＋分布開示。

### G5（1 シード同時成功・キメラ排除）
- 同一シードで「`AT4_EFE` 完走 ∧ `n_can_probe > 0 && tv_rate <= 0.01` ∧ `p_cm <= 0.05` ∧ `A@B, B, C >= 0.83` ∧ 全 15 対照すべてに G2.2 定義で勝利」を同時達成するシード比率 **`>= 0.70`（`>= 51/72`、帰無 0.5 片側正確二項確率 `p = 2.6e-4`）**。

---

## §6 凍結前事前予測（24 件・SHA-256 封印対象）

凍結マニフェスト（`experiments/freeze-at4-efe-continual.txt`）へ以下の事前予測ファイルを SHA-256 封印する（結果を見て書き換えない；外れた件はすべて開示）。
1. **P1–P4（G1）**: 全 16 群＋診断 2 群で厳密保存誤差 `0`・`r=3` 直接教師 `0`・Codex P1 直接対照成立・Claude 8 比 `< 0.50`（予測 `0.34..0.40`）。
2. **P5–P6（完走・残高）**: `AT4_EFE` 完走率 `0.85..0.98`、終端残高中央値 `30,000..46,000`。
3. **P7–P14（動機づけ対照敗北）**: `NO_SALIENCE`, `NO_NOVELTY`, `Q_LINEAR_PLUS_I`, `Q_LOGUTIL_2STEP`, `Q_LINEAR_2STEP`, `PRAG_ONLY`, `EPI_ONLY`, `CURIOSITY_ERR`, `Q_1STEP`, `UCB1_MF` はいずれも完走率 `<= 0.05`、うち `Q_LINEAR_PLUS_I` と `EPI_ONLY` は嵐直後死亡で `RMST <= 200`。
4. **P15–P18（連続学習/再帰/財布対照敗北）**: `FROZEN_TRM`, `NAIVE_ONLINE`, `NONREC_MLP_EFE`, `FIXED_K1_EFE` は完走率 `<= 0.05`、`SPLIT_WALLET(ρ*)` は `rho* = 10%` 選定・完走率 `<= 0.45` かつ両者生存限定でも `AT4_EFE` が中央残高優位（`+5,000` 以上）。
5. **P19–P21（EFE 3 大署名）**: `p_sw >= 0.03` かつ `p_cm <= 0.005`；`tv_rate(AT4) <= 0.005` かつ `tv_rate(CURIOSITY_ERR) >= 0.35`；`sLo(AT4) >= 0.85`・`sHi(AT4) <= 0.10`・`sLo(Q_LIN+I) <= 0.15`。
6. **P22–P24（汚染・忘却・G5・診断）**: 汚染率 `<= 0.05`・`nMis <= 0.02`・忘却分離（最保守下限）`>= 0.70`・`G5 >= 0.75`・診断 2 群 `DIAG_A_KNOWN_LOGUTIL_2STEP` / `DIAG_OPT_PRIOR_2STEP` はいずれも完走率 `< 0.50`（予測 `<= 0.05`）。

---

## §7 実装・独立レビュー・実行手順（ユーザー承認 `#159` 取得後）
1. `discussion/decisions-log.md` へ `#159` を記帳し、本仕様を承認版へ昇格。
2. `claude-lab` により `experiments/at4_efe_continual/` へ隔離実装（`~/bridge-protocol` 非変更ガード付き）。
3. `codex-lab` による読取専用独立 I-R で `ACCEPT` 取得。
4. 独立 `--mode unit` 全テスト PASS 確認 → 4 ファイル（実装・予測・仕様・ランナー）を `experiments/freeze-at4-efe-continual.txt` へ SHA-256 凍結。
5. `CAL`（`73165701..72`）→ `DEV`（`73165101..72`、1 回限り）→ 全関門 PASS 時のみ `EVAL`（`73165401..72`、1 回限り）を実行し、結果を `dev_log.md`・`STATE.md` へ記録。
