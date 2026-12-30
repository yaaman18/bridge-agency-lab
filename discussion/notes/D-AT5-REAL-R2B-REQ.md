# D-AT5-REAL Round 2b 最終確認（`S-AT5-REAL-EMBODIED-CORE.md` 確定案 r1.0）

Round 2 の全指摘（Claude F1〜F3、Codex P1〜P8）を `discussion/specs/S-AT5-REAL-EMBODIED-CORE.md` へすべて反映しました：
- **Codex P1**: `en <= 1e-12` 零入力保護と厳密スケール不変範囲（`en > 1e-12`）、`p1..p4` 全式・満杯時フォールバック・構造信号下での不変条件を明記（§2.1–2）。
- **Codex P2**: Risk/Salience/Novelty・初期値・EMA 係数・タイブレーク順（`0<1<2<3`）・全 12 群厳密差分表を一意確定（§2.3–5）。
- **Codex P3**: 毎歩決済順序（①危機散逸→②静寂解除→③行動選択→④行動費→⑤M1→⑥保留/M2→⑦補充/罰クランプ）・`SPLIT_WALLET` 支払元＆`E_info+E_act==E_body` 保存式を固定（§1.2）。
- **Codex P4**: 単一乱数排他 3 分岐＋Ph3 条件付き内訳（65%/35%）・Ph3 中の文脈 A 非出現・全群共通乱数・`YOKED` 置換範囲を確定（§3.1）。
- **Claude F1〜F3 & Codex P5〜P8**: 全指標の ITT 固定分母＆窓起点・`YOKED` 精査済み正答率補助開示・G2.2 IUT 判定＆Bonferroni 参考開示・CAL/DEV/EVAL 厳密役割固定・U4 分割採点・本 Mac 基準 `<= 2.0 ms` と異機種ビット一致の未検証限定をすべて明記（§0, §3.2–3）。

残存ブロッカーがなければ **`APPROVE_TO_SPEC`** を 5 行以内で返答してください。
