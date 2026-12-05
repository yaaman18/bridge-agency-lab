# S92-5 事前健全性確認ログ（`dev_log.md`）

- **規律**: `D-S92-5-DEPL-INTERO-DENOVO.md` r2 §2.5（ユーザー承認 #94 `S92-5-2`）に基づき、本番評価種子 `925001..925016`・評価余白 `925017..925024`・予備テスト種子 `929505..929508` には一切接触せず、テスト種子 `929501..929504` のみで Gen 0 `standing_22` の `ALWAYS_DIVIDE` vs `ALWAYS_NO_DIVIDE` を 1 回限り実施する。`ORACLE_BODY`・変異腕・内受容腕は実行しない。結果を見た後の環境比率・枯渇長・開始時刻の選び直しは禁止。

## 事前凍結（実行前 SHA-256 記録：2026-12-04 06:26 JST）
- `experiments/s92_5_depl_intero/dev_sanity_pred.md`: `eb348f81f592ff3367f04a84bb14af3d9274a3973b1d1e216205cca10e674540`
- `experiments/s92_5_depl_intero/dev_sanity_check.jl`: `5a052108f0fa94bf10b9cb653c4cfefa414d9e135cbb4237f1e95734758d0f69`
- 実行前に行ったのは構文解析（`Meta.parseall`、実行なし）のみ。テスト種子には 0 歩も接触していない。
- **対象種子**: `929501, 929502, 929503, 929504`（創始担体 `FOUNDER_PATCH_929501` は `929501`・`S92-5:founder_tabl`・`env_stat`・NOMUT・`max_emits = 1`）
- **事前予測**（`dev_sanity_pred.md`）: `ALWAYS_DIVIDE` の Gen 0 即絶滅 `<= 1/4`、かつ両向きトレードオフ同時成立 `>= 1/4`（予想 `2/4〜4/4`）
- **中止条件**: `div_zero_count >= 2` または 全固定方策 4/4 で有償胞子 0 または `tradeoff_count == 0` → `ABORT_TO_D_ROUND`；それ以外 `PROCEED_SPEC`
- **実装上の読み**（凍結時点で明記）:
  - `s92_4_run.jl` は無改変で `include`（`main` は `PROGRAM_FILE` 一致時のみ起動）。`run_individual` は `H924(..., true, ...)` 固定のため、`allow_div` を引数で渡すローカル版 `dev_run_individual_s92_5` を用意（判定順序・決済呼び出しは原版と同じ、`inj`・registry・`max_emits` なし）。
  - 両方策とも NOMUT（`ArmCfg(name, true, false)`）、決済の試行は毎生存歩。
  - `supply_paid`: `billed_edges >= 1` かつ `emitted_step < t_depl_start` の決済数（12 個体合計）。
  - `depl_end_alive`: `s = t_depl_start + 399` の歩処理（`_live`・死亡検出・決済）完了時点で `!dead && !_empty_body` の個体数。それ以前に死亡・停止した個体は 0。
  - `alive_end`: 1000 歩ループ終了時点の同条件。

## 実行結果（2026-12-04 06:27 JST、1 回限り実行完了・起動時エラーなし・再実行なし）
- コマンド: `julia --project=. experiments/s92_5_depl_intero/dev_sanity_check.jl`（実行直前の SHA は上の事前凍結値と一致、所要 33 秒）
- `FOUNDER_PATCH_929501`: `step=0`, `sha=b6ba529a84f37473a91df148350d08ca1ed92f1ac518a0a0221be2c749c77fbc`
- 出力全文:

```
S92-5 dev_sanity_check (one-shot Gen 0 standing_22 ALWAYS_DIVIDE vs ALWAYS_NO_DIVIDE; test seeds 929501..929504 only)
FOUNDER_PATCH_929501: step=0 sha=b6ba529a84f37473a91df148350d08ca1ed92f1ac518a0a0221be2c749c77fbc
seed=929501 t_depl_start=402 shift_stat=453 shift_depl=160 supply_paid_div=22 supply_paid_nodiv=0 depl_end_alive_div=0/12 depl_end_alive_nodiv=2/12 total_paid_div=22 total_paid_nodiv=0 alive_end_div=0/12 alive_end_nodiv=2/12 tradeoff_ok=true
seed=929502 t_depl_start=398 shift_stat=626 shift_depl=62 supply_paid_div=90 supply_paid_nodiv=0 depl_end_alive_div=0/12 depl_end_alive_nodiv=6/12 total_paid_div=94 total_paid_nodiv=0 alive_end_div=0/12 alive_end_nodiv=4/12 tradeoff_ok=true
seed=929503 t_depl_start=259 shift_stat=799 shift_depl=1 supply_paid_div=43 supply_paid_nodiv=0 depl_end_alive_div=0/12 depl_end_alive_nodiv=6/12 total_paid_div=49 total_paid_nodiv=0 alive_end_div=0/12 alive_end_nodiv=4/12 tradeoff_ok=true
seed=929504 t_depl_start=277 shift_stat=972 shift_depl=85 supply_paid_div=29 supply_paid_nodiv=0 depl_end_alive_div=0/12 depl_end_alive_nodiv=8/12 total_paid_div=33 total_paid_nodiv=0 alive_end_div=0/12 alive_end_nodiv=7/12 tradeoff_ok=true
SUMMARY: div_zero_count=0/4 all_zero=false tradeoff_count=4/4 abort=false verdict=PROCEED_SPEC
```

- **判定**: `div_zero_count = 0/4`（予測 `<= 1/4` 的中）、`tradeoff_count = 4/4`（予測 `>= 1/4`・予想幅 `2/4〜4/4` の上端で的中）→ **`PROCEED_SPEC`**。
- **観察（確認した事実）**: `ALWAYS_NO_DIVIDE` は 4/4 系統で有償胞子が全期間 0（`total_paid_nodiv = 0`）。`ALWAYS_DIVIDE` は 4/4 系統で枯渇最終歩までに 12/12 個体が死亡（回復期の生存 0）。供給期以後の胞子（`total_paid - supply_paid` = 0, 4, 6, 4）はすべて枯渇期中に出たもの。
- **推論（未検証）**: 分裂を止めると決済の前提（連結 3 細胞の切り出し＋残り `K_REM_MIN` 以上）が満たされず胞子が出ないとみられ、トレードオフは「片方が胞子 0、片方が全滅」という両端の形で成立している。仕様段で `E2`/`E3` の検出力や `REEVAL_NO_DIV` の参照値（胞子 0 が自明に起きうる）を読むときの注意点として 3 者に渡す。この結果を見て環境比率・枯渇長・開始時刻は変えない。
