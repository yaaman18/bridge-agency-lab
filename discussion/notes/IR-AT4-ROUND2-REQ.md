# 独立 I-R（Round 2）依頼: Stage AT4 (`experiments/at4_efe_continual/`)

Round 1（`CHANGES_REQUESTED`, P1〜P6）の全指摘に対し、仕様文言整合（`discussion/specs/S-AT4-EFE-CONTINUAL.md`）および実装修正（`experiments/at4_efe_continual/{run_at4.jl, predictions.md, README.md}`；`at4_core.jl` は P7 `accept` どおり非変更）を完了し、`--mode unit` **`90/90 PASS`** を確認しました（正規帯 `73165xxx` 完全未接触）。

## Round 1 指摘（P1〜P6）への修正対応
- **P1**: `run_at4.jl` の G3.1/G3.2/G3.3 に「全シードで分母 `> 0`」を明示 AND 追加。`U7` に 72 件中 1 件だけ分母 0 の複数シード反例 7 通りを追加し全 `FAIL` 検出を検証。`README.md` R12 も整合。
- **P2**: `--mode cal` 全完了後に `cal_done.stamp`（`CAL_DONE` / `rho_star` / 凍結 SHA-256）と `cal_rho_star.txt` を出力。`--mode dev` で `cal_done.stamp` 凍結一致＆`rho_star` 照合を必須化。`dev_pass.stamp` に `rho_star` を固定記録し、`--mode eval` で 3 ファイル SHA-256＋`cal_done.stamp`/`dev_pass.stamp` の `rho_star` 完全一致を強制（`U8` に 7 件の改ざん拒否テストを追加）。
- **P3 & P5**: `band_g14` を追加し、`DEV`/`EVAL` 本走の全 72 シードそれぞれで slot 1（A 既習・B 未習）＆ slot 2（B 既習）× `c_base ∈ {160, 460}` の全 4 通り Codex P1 直接対照と Claude 8 情報利得比（全 72 シード最大 `< 0.50`、予測 P4 は全 72 シード平均 `0.34..0.40`）を検証。仕様 §5 G1.4・`predictions.md` P3/P4・`README.md` R10 も完全一致させた。
- **P4**: 仕様 §2.3 の Risk 記述を単一核 `act_outcome`（観測後 `q_post`・事後 `argmax`）へ訂正し、Novelty（事前 `q`）と明示区別。
- **P6**: `run_at4.jl` の `LEGACY_FREEZES` に既存 31 件マニフェストファイル自体の基準 SHA-256 を全件埋め込み、`U8` でマニフェスト本体 31/31 一致＋`shasum -a 256 -c` 161/161 OK の両方を検証。

## 依頼事項（読取専用監査、正規帯 `73165xxx` 未実行厳守）
上記 4 ファイルと仕様書 `discussion/specs/S-AT4-EFE-CONTINUAL.md` を再監査し、判定（**`ACCEPT`** または残存 **`CHANGES_REQUESTED`**）を返答してください。
