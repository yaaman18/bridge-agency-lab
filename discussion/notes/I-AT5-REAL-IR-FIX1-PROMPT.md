# I-AT5-REAL 独立 I-R Round 1 指摘修正依頼（`claude-lab` 宛て、正規帯 `73167xxx` 非接触厳守）

`codex-lab` 読取専用独立 I-R Round 1（`.codex-turns/20261229-211229-medium.jsonl`）にて、`at5_real_core.jl` 本体は P1 `accept`、`run_at5_real.jl` と `predictions.md` に対して P2・P3・P4・P6・P7・P8・P9 の修正要請が出ました。以下の 7 点をすべて正確に修正してください（`at5_real_core.jl` は変更不要、`cal / dev / eval` は依然実行禁止、`--mode unit` のみ実行可）：

1. **P2 (`U4` 正対照の分離)**:
   - `run_at5_real.jl` の `U4` 必須合格条件は仕様 §3.2 どおり「`wake` 履歴のみのリッジおよび k-NN プローブ正答率が `0.44..0.56`」のみとし、真の M2 特徴を与えた正の対照は必須判定から外して診断出力（`diag_pos_acc` 開示のみ）へ分離すること。
2. **P3 (実行中コードと凍結照合の同一性保証・TOCTOU 根絶)**:
   - `run_at5_real.jl` の先頭で `CORE_BOOT_BYTES = read(CORE_PATH)` と `RUNNER_BOOT_BYTES = read(@__FILE__)` を 1 回だけ読み込み、`CORE_BOOT_SHA = bytes2hex(sha256(CORE_BOOT_BYTES))`・`RUNNER_BOOT_SHA = bytes2hex(sha256(RUNNER_BOOT_BYTES))` を定数固定し、`include_string(Main, String(copy(CORE_BOOT_BYTES)), CORE_PATH)` により **まさにハッシュを取ったバイト列そのものから `AT5RealCore` をロード** すること。
   - `verify_freeze()` は単一読込 `raw` のマニフェスト記載ハッシュが、① ディスク上のファイル実体 SHA、② `CORE_BOOT_SHA`・`RUNNER_BOOT_SHA`（実行中コードそのもの！）の両方と一致することを検証すること。
3. **P4 (`U7` の単一 `raw` 統一＆外部 `shasum` 廃止)**:
   - `U7` の既存 33 正規凍結マニフェスト照合で、各マニフェストを `raw = read(mpath)` で 1 回だけ読み込み、① `bytes2hex(sha256(raw))` を基準本体 SHA と照合、② **同一 `raw`** から `String(copy(raw))` を行解析して収録全 169 項目それぞれのファイル実体 SHA-256 を Julia の `SHA.sha256` で直接照合すること（別読込や外部 `shasum` 呼び出しを全廃）。
4. **P6 (外部採点 `target_sign` 整合と Ph5 決済定義明文化)**:
   - `run_at5_real.jl` の外部採点（`G3.1` 全体 L1 正答率、`G3.2` 純 Ph4 再訪初回、`G3.3` Ph5 随伴反転）の正答判定を、仕様 §3.3 の外部採点器どおり **`r.pred_sign == fr.target_sign`**（`pred_sign == 0` つまり未精査・死亡は不一致 `false`）で統一し、`hit_obs` との一致率も診断開示すること。
   - Ph5 の 12 決済は `r.settled == true`（保留満期あり M2 精査決済のみ、保留なし精査は含めない）であることを `run_at5_real.jl` と `predictions.md` に明記すること。
5. **P7 (率差の厳密整数交差積判定)**:
   - `G3.1〜G3.4` の全閾値・率差比較（`>= 0.60`, `>= +0.35`, `>= 0.70`, `>= +0.50`, `>= +0.60`, `<= 0.25`, `>= 0.45`, `>= +0.25`, `<= 0.15`, `<= 0.25`）を浮動小数ではなく厳密 `Int128` 交差積（例：`a/da - b/db >= p/100` を `Int128(100) * (Int128(a)*Int128(db) - Int128(b)*Int128(da)) >= Int128(p) * Int128(da) * Int128(db)`）で判定し、浮動小数境界誤差を 100% 根絶すること。
6. **P8 (`predictions.md` 85–86 行の論理誤記修正)**:
   - `SPLIT` 6 勝 0 敗 66 分（`p = 1/64 > 0.01`）のように G2.2 が不合格でも P7 の条件を満たし得るため、「P7 も外れ」という誤記述を削除し正確な反証関係へ修正すること。
7. **P9 (`P18` の stamp 発行後判定＆DEV/EVAL 整合)**:
   - `DEV` では `dev_pass.stamp` 発行処理（全関門 PASS 時）を完了した **後** に `P18`（`DEV_PASS && isfile(dev_pass.stamp)`）を判定し、`EVAL` では `P18` を「`EVAL_PASS`（`eval_started.stamp` 発行済み、確認的評価のため `dev_pass.stamp` 再発行は不要）」として `predictions.md` 81 行と 100% 一致させること。

## 完了条件
- 修正後 `julia experiments/at5_real_core/run_at5_real.jl --mode unit` が全チェック PASS すること（`cal / dev / eval` は実行しない）。
- 既存 33 正規凍結・`~/bridge-protocol/`・`at5_real_core.jl` に変更がないことを確認し、修正箇所（ファイル:行）を簡潔に報告すること。
