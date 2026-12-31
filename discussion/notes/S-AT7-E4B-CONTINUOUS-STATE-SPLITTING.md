# 仕様書 S-AT7-E4B: 連続高分散ノイズ E1 × 財布駆動の STM つき自律状態分裂（方式 1・確定仕様 r1.3）

- **作成日時**: 2026-12-31
- **策定・審査履歴**:
  - Round 16（`D-AT7-ROUND16-E4B-DESIGN.md`）: `claude-lab`・`codex-lab` 全員一致 `GO_E4B_MODE1`（方式 1 を E4b 本線、方式 2［VQ 符号帳自体の分裂］は次段 E4c へ分離）。
  - Round 17〜18: `claude-lab`（`GO_E4B_FREEZE`）＋ `codex-lab`（`P1..P6 accept`, `P7` 同点規則・記号分離反映）により r1.2 に到達。
  - **I-R Round 1（`codex-lab` 監査 P4・P5 明記 → r1.3、凍結前・CAL/TEST 未実行）**: 数値・定数・ゲート閾値は 0 変更のまま、§4 に `G-CAL-PRECOND` の適用帯（CAL 帯）と `FREE_SPLIT` の共通価格事後台帳（E4a 継承・仮想破綻時 `0` 固定）を明文化。
- **固定規律**: `phenomenal_claim = :not_certified` 固定。用語は「運用中の重み更新（連続学習）」。既存 37 正規凍結マニフェスト（`185/185 OK`）・`~/bridge-protocol/`・正規帯 `7316xxxx`・消費帯 `709xxx..7111xx` 非変更。CAL/TEST シードは未実行。

---

## 1. 検証する固有仮説とラベル範囲の厳密定義

> **固有仮説**: ノイズゼロの離散観測（E4a）を超え、**16 次元直交混合＋高分散時間相関外来ノイズ（$\sigma_{\text{dist}}=1.0, \rho_{\text{env}} \in \{0.00, 0.97\}$）** の連続観測から探索期に自力接地・凍結したノイズ付きトークン列 $\hat{o}_t \in \{1..4\}$ の上でも、単一厳密 `Int64` 保存財布 × STM 保留検証 × 残高流動性ゲート × 独立ライブ刈り込みにより、両 $\rho_{\text{env}}$ 個別に：
> 1. `ALIAS`・`MIXED` で真の文脈エイリアシングを自律分裂して固定大小（`FIXED_SMALL_S`, `FIXED_S_MAX`）を破り、
> 2. 資源拘束局面（`TIGHT_EARLY`）で古典 BIC 2 種・分離財布・流動性除去（`NO_LIQ_SPLIT`: 破産回避 McNemar＋期待残高 `UB95<0`）に優越しつつ資源依存の時機シフトを起こし、
> 3. 時間相関外来ノイズ $\rho_{\text{env}} = 0.97$ を保存した陰性環境（`COIN / SHUFFLE / SIMPLE_NONALIAS`）で過分割を抑え、無分裂に対する生存非劣性（`E4B` のみ死亡 `0/32`）を保つ。

- **ラベル範囲の厳密限定（潜在文脈状態ラベル 0）**: 探索期に用いる 3 ビット事後フィードバック $f_t = (\mathbb{I}[y_t=1], \mathbb{I}[\text{safe\_env}], \mathbb{I}[\text{hub\_mod\_env}]) \in \{0,1\}^3$ はすべて環境が決定し行動に非依存の事後観測可能量であり、4 生観測型 `{A, B, C1, C2}` の接地信号を提供する一方、**隠れ文脈状態（`C1_A/C1_B`, `C2_A/C2_B`）の教師情報は 0 bit** である。運用期の行動決定前にはエージェントは連続ベクトル $x_t \in \mathbb{R}^{16}$ のみを受け取る。

---

## 2. 連続観測空間・探索期 E1 接地・シード帯

### 2.1 シード帯と基本定数
- **完全新規未使用仮帯（$N = 32$ 全例無除外、両 $\rho_{\text{env}} \in \{0.00, 0.97\}$）**:
  - **CAL 帯**: `711201..711232`
  - **未見 TEST 帯**: `711301..711332`
  - **UNIT 専用使い捨て帯**: `991001..991010`（CAL/TEST と完全非重複）
- **厳密 `Int64` 3/4 プール保存財布・時間定数**:
  - `T_E1 = 3,000`（探索期、$p_{\text{obs}} = 0.30$）、`T = 2,000`（運用期）。
  - **`E_INIT = 1,400`**、`E_SRC_INIT = 10,000,000`、`TOTAL_E = 10,001,400`、**`C_SPLIT = 680`**（埋没費用・不返還）、**`c_state = 1`**（追加活性状態 1 個あたり毎歩）。
  - 同一総負荷 2 タイミング（全 5 環境共通・`sum(b_base) == 15,280` 完全一致）：
    - **`TIGHT_EARLY`**: `1..80: 8`, `81..320 (240歩): 10`, `321..920 (600歩): 6`, `921..2000 (1080歩): 8`
    - **`LOOSE_EARLY`**: `1..600 (600歩): 6`, `601..840 (240歩): 10`, `841..2000 (1160歩): 8`
  - 同一 seed・同一 $\rho_{\text{env}}$ の `TIGHT_EARLY` と `LOOSE_EARLY` は、探索済み凍結 E1 と運用期の外生連続ストリーム $(x_t, o_t, y_t)$ を**ビット単位で完全共有**する。

### 2.2 5 環境（全環境 $O = 4$・$q = 0.50$・$\eta \sim U[0.05, 0.15]$・両 $\rho_{\text{env}} \in \{0.00, 0.97\}$）
- 生観測型 $o_t \in \{1=A, 2=B, 3=C1, 4=C2\}$。seed ごとに直交行列 $Q \in O(16)$・$U_{\text{sig}} \in O(6)$・$\eta \sim U[0.05, 0.15]$・対応ビット $(\pi_1, \pi_2) \in \{1,2\}^2$・（`MIXED` 用の独立公平な真ハブ選択）を生成し全 11 腕で共有。
- 連続観測：$x_t = Q [U_{\text{sig}}[:, o_t] + \epsilon_{\text{sig}, t}, d_t(\rho_{\text{env}})] \in \mathbb{R}^{16}$（$\sigma_{\text{sig}} = 0.25$, $\sigma_{\text{dist}} = 1.0$, $d_t = \rho_{\text{env}} d_{t-1} + \sqrt{1-\rho_{\text{env}}^2}\sigma_{\text{dist}}\xi_t \in \mathbb{R}^{10}$）。
- 奇数歩（安全基礎採餌）：$o_t \in \{A, B\}$ 等確率 `0.50`、`A -> y=1`, `B -> y=2`（`η_safe = 0.00, G_safe = 16, L_safe = 24`, $f_t = (\mathbb{I}[y=1], 1, 0)$）。
- 偶数歩（ハブ判定）：$o_t \in \{C1, C2\}$ 等確率 `0.50`（`G_hub = 36, L_hub = 54`, $f_t = (\mathbb{I}[y=1], 0, \mathbb{I}[o_t = C1])$）：
  1. **`ALIAS`（陽性・要 2 分裂）**: `C1, C2` 両方が直前 `A/B` で決定（誤り率 $\eta$）。
  2. **`MIXED`（選択的陽性・要 1 分裂）**: 無作為選択の片方ハブのみ文脈決定（誤り率 $\eta$）、他方は独立 50/50 コイン。
  3. **`COIN`（主陰性 1・要 0 分裂）**: 両ハブとも独立 50/50 コイン（収益分布が履歴と厳密独立＋$\rho_{\text{env}}$ 外来ノイズ）。
  4. **`SHUFFLE`（主陰性 2・要 0 分裂）**: `ALIAS` の偶数歩 $y_t$ のみ全偶数歩間で無作為置換（**連続外来ノイズ $d_t(\rho_{\text{env}})$ の時間相関はそのまま保存**）。
  5. **`SIMPLE_NONALIAS`（陰性 3・要 0 分裂・資源節約要件）**: `C1 -> y=1 (誤り率 η)`, `C2 -> y=2 (誤り率 η)`（真エイリアシングなし＋$\rho_{\text{env}}$ 外来ノイズ）。

### 2.3 探索期 E1 記号接地（`PSR_VQ_A_POLYAK`・全非神託腕で共通凍結）
- 独立探索ストリーム（$T_{\text{E1}} = 3,000$ 歩、$p_{\text{obs}} = 0.30$、同一の $Q, U_{\text{sig}}, \rho_{\text{env}}$ と当該環境の生成規則）を走らせ、E1-FINAL 同一の 2 段オンライン学習を実施：
  - 第 1 段：`ScalarRMS` 正規化＋3 ヘッド線形ロジスティック SGD（$\eta_h = 0.08/\sqrt{1 + n_h/300}$、L2 $2\times 10^{-3}$、勾配クリップ $[-10,10]/[-8,8]$）＋観測歩のみの推論専用累積 Polyak 平均 `V_avg (3×16), c_avg (3)`。
  - 第 2 段：有効観測門（$\min_h n_h \ge 120 \land \text{FIFO}=64$）→ 決定論的最遠点初期化（$O=4$ 符号語）→ FSCL（`lr=0.05`, `f_ema` `0.98/0.02`）＋死符号再配置（100 歩）。
- 探索終了後に `sr, V_avg, c_avg, C` を**完全凍結**し、**探索末尾 500 歩を最終凍結器で再符号化**して $4\times 4$ 混同行列を作成、全 24 順列のトレース最大対応 $\pi_{\text{E1}}$ を**評価診断専用**に算出（エージェント内部には非公開）。
- **潰れ・非一意対応の保守処理**: 再符号化 500 歩で未使用符号語が 1 つでもある、またはトレース最大の最適順列が複数存在し真対象ハブ集合の対応が変わる seed は、`reach = false`（未到達）として全 32 seed の分母に残す（除外・任意補完禁止）。

---

## 3. 運用期アルゴリズム・11 腕・CAL 決定手続き（全経路 `0 bytes`）

- 行動規則・毎歩順・STM・分裂・独立 160 歩ライブ刈り込み・シャドウ復元・埋没費用不返還は E4a r1.4（`S-AT7-E4A-WALLET-STATE-SPLITTING.md` §3）と同一（`n_min = 7, z_act = 2.10, p* = 0.60, STM_CAP = 32 (16+16), STM_CAP_NO_STM = 4 (2+2), H_pay = 320, RETRY_COOLDOWN = 64, T_VERIFY = 160, PRUNE_COOLDOWN = 160`）。
- **連続観測固有の因果仕様**:
  - 毎歩行動前に凍結 E1 の `tokenize_frozen!(xt, yt, fe, x_t)` で $\hat{o}_t \in \{1..4\}$ を得る（`0 bytes`）。
  - 決済後に外部 $(y_t, G_t, L_t)$ が観測される。STM には $(\hat{o}_{t-1}, y_t, G_t, L_t)$（`t=1` は記録スキップ、`t>=2` から現トークン $\hat{o}_t$ 別に保持）を格納し、採算判定 $\Delta \hat{r}_{\text{val}}$ は STM 内に実測記録された $(G_t, L_t)$ で計算する（オラクル 0）。
  - `NO_STM_SPLIT` は E4a `I6` と完全同一：`STM_CAP = 4 (2+2)`、`τ_ll` 閾値および `n_min=7` 採算チェックなしで両群非空かつ $\Delta\mathcal{L}_{\text{val}} > 0$（厳密 $2^8=256$ 全列挙 `64/256 = 25.0000%`）で候補合格、流動性ゲート `E_reserve`・実費・160 歩刈り込みは主腕と共通。
- **11 腕**:
  - `E4B_WALLET_SPLIT`（主）, `FIXED_SMALL_S`, `FIXED_S_MAX`（$O^2=16$）, `NO_LIQ_SPLIT`, `PURE_BIC_SPLIT`（$\lambda_{\text{bic}}=1.0$）, `PURE_BIC_CAL`, `SPLIT_WALLET`（配分率記号は **`rho_split`**）, `FREE_SPLIT`, `NO_STM_SPLIT`, **`ORACLE_TOKEN`**（真の離散 $o_t$ を使う E4a 相当系・接地損失の診断基準・非ゲート）, `ORACLE_FIXED_S`（参考上限・非ゲート）。
- **CAL 選定手続き（`CAL 711201..32`, 両 $\rho_{\text{env}}$ 共通の 1 組を選定；全 4 段とも最終同点は候補値最小を採用）**:
  1. **Step 1**: `E_reserve = 380` 固定下で `τ_ll* ∈ {1.5, 2.0, 2.5, 3.0, 3.5}` を両 $\rho_{\text{env}}$ 合算の `(ALIAS T+L 到達数) - 3 * (COIN T 残存不要分裂数)` 最大化で選定（最終同点は最小 `τ_ll`）。
  2. **Step 2**: `τ_ll*` 固定下で `E_reserve* ∈ {220, 300, 380, 460, 540}` を両 $\rho_{\text{env}}$ 合算 `ALIAS (T+L)` 完走数 → 中央 `score_E` → 最小 `E_reserve` で選定。
  3. **Step 3a (`PURE_BIC_CAL`)**: `λ_bic* ∈ {1.0, 1.5, 2.0, 2.5, 3.0}` を両 $\rho_{\text{env}}$ 合算 `ALIAS (T+L) + COIN T` 完走数 → 中央 `score_E` → 最小 `λ_bic` で選定。
  4. **Step 3b (`SPLIT_WALLET`)**: `rho_split* ∈ {10, 15, 20, 30, 40, 50, 60, 70, 80, 90}%` を両 $\rho_{\text{env}}$ 合算 `ALIAS (T+L)` 完走数 → 中央 `score_E` → 最小 `rho_split` で選定。
  - CAL 段階で `ORACLE_TOKEN` と `E4B` の分裂時刻差・接地損失も診断出力する。

---

## 4. 確定指標と全 6 主ゲート（`G-CAL-PRECOND` は CAL 帯 `711201..32`、他 5 ゲートは未見 TEST 帯 `711301..32`；各 $N=32$ 全例保持、$\rho_{\text{env}}=0.00$ と $\rho_{\text{env}}=0.97$ の両方で個別成立 AND 結合）

- **指標定義**:
  - `score_E`: 完走生存時は総残高 `E_total`、死亡時は `0`（ただし `FREE_SPLIT` は E4a 継承の共通価格事後仮想台帳残高を用い、仮想台帳 `<= 0` で仮想破綻後は `score_E = 0` 固定）。`UB95(ctrl - main)` は `d_i = score_E(ctrl,i) - score_E(main,i)` の片側 95% t 上限（`df=31`）。符号検定の同点は勝ちに含めない（分母 32 固定）。
  - **`τ_exec`（時機差専用）**: 誤分裂を含めいずれかの内部トークン $\hat{o} \in \{1..4\}$ に `C_SPLIT` を支払って初回分裂を実行した歩 `t <= 2000`（未実行または実行前死亡は `2001`）。真ハブ対応トークンの初回実行歩 `τ_true_exec` は診断併記。
  - **時機差 (i) / (ii)**: (i) `main` が `TIGHT/LOOSE` 両方で `τ_exec <= 2000` かつ `τ_exec,TIGHT(main) > τ_exec,LOOSE(main)`（同値・片側/両側 `2001` はすべて `false`、分母 32）。(ii) 同一 seed で `main` と `ctrl` の両方が `TIGHT/LOOSE` ともに `τ_exec <= 2000` かつ `Δτ_exec(main) > Δτ_exec(ctrl)`（同値・未実行はすべて `false`、分母 32）。
  - **真分裂到達**: 評価専用 $\pi_{\text{E1}}$ が潰れ・非一意なしで有効であり、`t=2000` 終了時生存、真対象ハブ対応符号語すべてが `A/B` 対応符号語で分裂し、残っている各分裂の最後実行時刻が `<= 1840` で 160 歩検証完走済み、かつ非対象符号語がすべて未分裂であること。非対象符号語への分裂はすべて「不要分裂」に計上。

- **全 6 主ゲート（両 $\rho_{\text{env}} \in \{0.00, 0.97\}$ で個別成立 AND 結合）**:
  1. **`G-ENG`**: 本走前 `U2` 5 経路全発火・全 `0 bytes`（`<= 2.0 ms`）＋全 11 腕×32 seed×両 $\rho_{\text{env}}$ 違反 `0`＋`E4B` 本走全ステップ（凍結 E1 `tokenize_frozen!`＋`step_agent!` 込み）発火全経路 **`0 bytes`**・GC 有効 `max <= 2.0 ms`。
  2. **`G-CAL-PRECOND`**（両 $\rho_{\text{env}}$ 個別）: ① `FIXED_SMALL_S` `ALIAS TIGHT >= 30/32`、② `FIXED_S_MAX` `ALIAS LOOSE >= 16/32`、③ `τ_exec(E4B) > τ_exec(NO_LIQ)`（両 `<=2000`）`ALIAS TIGHT >= 16/32`。
  3. **`G-POS-ALIAS`**（両 $\rho_{\text{env}}$ × `TIGHT & LOOSE`）: `E4B` 完走 `>= 28/32`・真分裂到達 `>= 24/32`；vs `FIXED_SMALL_S` & `FIXED_S_MAX` で `score_E >= 23/32` (`p=0.0100`) & `UB95 < 0`；後半 `t=921..2000` 外部対数損失（死亡後 `ln(2)` 代入）全例 `E4B < FIXED_SMALL_S >= 25/32` かつ両腕生存 seed 集合が非空で中央差 `< 0`（両生存 `0` は不成立）。
  4. **`G-MIXED`**（両 $\rho_{\text{env}}$ × `TIGHT`）: 真分裂到達（真ハブのみ検証完走分裂・コイン非分裂・生存） **`>= 23/32`** (`p=0.0100`)。
  5. **`G-WALLET(a)`**（両 $\rho_{\text{env}}$ × `ALIAS TIGHT`）:
     - vs **`NO_LIQ_SPLIT`**: 対応あり片側正確 **McNemar `p <= 0.05`（有利方向＝`E4B` 生存かつ `NO_LIQ` 死亡）** かつ **`UB95(ctrl - main) < 0`** かつ **`mean(score_E(E4B)) > 0`**（符号勝数も副次併記）。
     - vs **`PURE_BIC_SPLIT` / `PURE_BIC_CAL` / `SPLIT_WALLET`**: `score_E` 符号勝数 **`>= 23/32`** & **`UB95 < 0`**。
     - 時機差 (i) **`>= 24/32`**、時機差 (ii) vs `NO_LIQ` & `PURE_BIC` 各 **`>= 24/32`**。
  6. **`G-NEG`**（両 $\rho_{\text{env}}$ × `COIN / SHUFFLE / SIMPLE_NONALIAS` `TIGHT`）:
     - 全 3 陰性環境共通：終了時不要分裂残存 `<= 4/32`、対 `FIXED_SMALL_S` 両腕生存 `>= 28/32`、**`E4B` のみ死亡 `== 0/32`**（片側 95% 正確上限 `0.0894 <= 0.10`）。
     - `COIN` & `SHUFFLE`: vs `FREE_SPLIT` & `NO_STM_SPLIT` で累積不要分裂減 `>= 23/32` & `score_E >= 23/32` (`UB95 < 0`)。
     - `SIMPLE_NONALIAS`: vs `FIXED_S_MAX` で `score_E >= 23/32` (`UB95 < 0`)、累積不要分裂数（刈り込み済み含む）を透明報告。
- **診断報告（非ゲート）**: 運用期 E1 トークン誤り率・混同行列・最大誤り連続長、`ORACLE_TOKEN` との接地損失差、Holm 補正 p 値。
