# S92-4 事前開発健全性確認ログ（`dev_log.md`）

- **規律**: `D-S92-4-LONGTERM-DENOVO.md` r2 §2.5（ユーザー承認 #93 `S92-4-4`）に基づき、本番評価種子 `924001..924024` および予備テスト種子 `929405..929408` には一切接触せず、テスト種子 `929401..929404` のみで `clonal_22` の Gen 0 生存性確認を 1 回限り実施する。腕間差からの変異率・B 案チューニングは禁止。

## 事前凍結（実行前 SHA-256 記録：2026-12-03 19:13 JST）
- `experiments/s92_4_longterm_denovo/dev_sanity_pred.md`: `b22ffcafbaa1d2a2f47f5c5d02f223d02c1b1a14fa32676e855b1a786fc63d19`
- `experiments/s92_4_longterm_denovo/dev_sanity_check.jl`: `c66d2fe22e72e5157e5424dbd2891143f4122d5474c6ae45366f60bc7c190d91`
- **対象種子**: `929401, 929402, 929403, 929404`
- **事前予測**: 4 系統中 3/4 系統以上が Gen 0 有償胞子 `>= 1`（即絶滅 `<= 1/4`）
- **中止条件**: 即絶滅 `>= 2/4` 系統で `ABORT_TO_D_ROUND`（D 段差し戻し）；`<= 1/4` 系統で `PROCEED_SPEC`

### 事前改訂記録（0 歩実行・起動時エラー修正：2026-12-03 19:15 JST）
- 初回起動時に `germinate_founder_s92_3!` 内部の S92-3 側 `FOUNDER_SEED=929301` SHA 照合で発芽前停止（テスト 4 系統は 0 歩未実行）。`_build_and_verify_germinated_life` を直接呼ぶ 1 行修正のみ実施（予測・対象種子・中止条件は不変）。
- 更新後 `experiments/s92_4_longterm_denovo/dev_sanity_check.jl`: `0b4f77a41edf4512eb3c6db2fa5c6b720187be0eeb57c42fc8121ccc6ebacf03`

## 実行結果（2026-12-03 19:15 JST、1 回限り実行完了）
- コマンド: `julia --project=. experiments/s92_4_longterm_denovo/dev_sanity_check.jl`
- `FOUNDER_PATCH_929401`: `step=0`, `sha=851407e570cc07b22b2278eb56510f06463aa6eb52c2e41de2bbeab1d4ad4661`
- 結果（`clonal_22`, Gen 0 `T_GEN=1000`, `N_POP=12`）:
  - `929401` (`shift=309`, `CC=2, CM=2`): `gen0_paid_spores=108`, `alive_end=10/12`, `steps=11059`, `extinct=false`
  - `929402` (`shift=482`, `CC=0, CM=2`): `gen0_paid_spores=236`, `alive_end=11/12`, `steps=11217`, `extinct=false`
  - `929403` (`shift=655`, `CC=1, CM=2`): `gen0_paid_spores=284`, `alive_end=12/12`, `steps=12000`, `extinct=false`
  - `929404` (`shift=828`, `CC=3, CM=3`): `gen0_paid_spores=104`, `alive_end=3/12`, `steps=8206`, `extinct=false`
- **判定**: `gen0_zero_spore = 0/4`（事前予測 `<= 1/4` 的中）→ **`PROCEED_SPEC`**（仕様書＋予測 TOML 起草へ進む；腕間比較・チューニングは一切未実施）。
