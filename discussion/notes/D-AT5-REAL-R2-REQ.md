# D-AT5-REAL Round 2 依頼（仕様確定 `S-AT5-REAL-EMBODIED-CORE.md` r1.0 の最終監査＆`APPROVE_TO_SPEC` 判定）

## 経緯
Round 1 の両者指摘をすべて織り込んだ仮帯プローブ（仮帯 `701801..32`, `N=32`, 正規帯 `73167xxx` 非接触）を実施し、以下を実測確認しました：
- 反事実非漏洩（未選択モダリティ置換での逐歩ビット完全一致）：**PASS**
- 1 歩コア計算時間：**中央値 `0.00027 ms` / 最大 `0.00240 ms`**（目標 `<= 2.0 ms`）
- 全 12 群 × 32 シード結果（全歩保存誤差 `0`）：
  - `AT5_CORE`：完走 **`28/32 (87.5%)`**, `medE = 1830`, L1 正答 **`68.7%`**, 純 Ph4 再訪初回 **`84.4%`**, Ph5 反転適応 **`87.5%`**, 持続 TV 注目 **`13.0%`**
  - 対照 11 群：`RISK_ONLY (0/32)`, `Q_LINEAR_PLUS_I (7/32, medE=0)`, `NO_KLIN (12/32, medE=0)`, `CURIOSITY_ERR (12/32, medE=0, TV注目 63.6%)`, `NAIVE_ONLINE (0/32, 再訪初回 0.0%)`, `FIXED_WEIGHT (0/32)`, `ALWAYS_ALL (0/32)`, `ALWAYS_REST (0/32)`, `WAKE_BANDIT (0/32)`, `SPLIT_WALLET(rho=0.15) (6/32, medE=0)`, `YOKED (0/32, L1 7.2%)`。

これを踏まえ正式仕様ドラフト `discussion/specs/S-AT5-REAL-EMBODIED-CORE.md` (r1.0) を起草しました。

## 依頼内容
`discussion/specs/S-AT5-REAL-EMBODIED-CORE.md` を精査し、以下を簡潔に判定してください：
1. 抜け穴・非対称・漏洩・保存則違反・統計判定の不備が残っていれば具体的に指摘（修正必須事項のみ）。
2. 問題なければ **`APPROVE_TO_SPEC`** を明示してください。
3. 実装前に凍結すべき事前予測の必須チェック項目があれば 3 点以内で補足してください。
