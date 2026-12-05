# S92-6 事前健全性確認ログ（`dev_log.md`）

- **規律**: `D-S92-6-INTERO-SIGNAL.md` r1 §2.5（ユーザー承認 #95 `S92-6-3`）に基づき、本番評価種子 `926001..926016`・評価余白 `926017..926024`・予備テスト種子 `929605..929608` には一切接触せず、テスト種子 `929601..929604` のみで Gen 0 `standing_22` の `ALWAYS_DIVIDE` vs `ALWAYS_NO_DIVIDE` を 1 回限り実施する。`PHASE_ORACLE`・`ORACLE_BODY`・変異腕・内受容腕は実行しない。結果を見た後の環境比率・枯渇長・開始時刻・閾値の選び直しは禁止。

## 事前凍結（実行前 SHA-256 記録：2026-12-04 21:57 JST）
- `experiments/s92_6_intero_signal/dev_sanity_pred.md`: `7464133a43561e70505f3dc810861a501d55662a37a9fa848f1fd86bdeba6795`
- `experiments/s92_6_intero_signal/dev_sanity_check.jl`: `aaac8d4f683085a4562bc9969e43b7f14d7d52eb19df7ba63c1ac25a8f6409a6`
- 実行前に行ったのは構文解析（`Meta.parseall`、実行なし）のみ。テスト種子には 0 歩も接触していない。
- **対象種子**: `929601, 929602, 929603, 929604`（創始担体 `FOUNDER_PATCH_929601` は `929601`・`S92-6:founder_tabl`・`env_stat`・NOMUT・`max_emits = 1`）
- **事前予測**（`dev_sanity_pred.md`）: `ALWAYS_DIVIDE` の Gen 0 即絶滅 `<= 1/4`、かつ両向きトレードオフ同時成立 `>= 1/4`（予想 `2/4〜4/4`）
- **中止条件**: `div_zero_count >= 2` または 両固定方策 4/4 で有償胞子 0 または `tradeoff_count == 0` → `ABORT_TO_D_ROUND`；それ以外 `PROCEED_SPEC`
- **実装上の読み**（凍結時点で明記）:
  - `s92_5_depl_intero/s92_5_run.jl` を無改変で `include`（`main` は `PROGRAM_FILE` 一致時のみ起動）。14 節点の S92-5 エンジン（`live925`、KC = `nk_active + n_md`）をそのまま使う。`standing_22` は `U_48` 内なので rb・md への辺はない。
  - 原版 `run_individual` は生存の探り位置が `t0 + 399`（`DEPL_LEN = 400`）固定、`compute_founder` は種子 `929501` 固定のため、ローカル版 `dev_run_individual_s92_6`（探り位置 `t0 + 199`、歩頭 `mean_A_pre` 診断つき）と `dev_compute_founder926` を用意。歩の順序・検査（`check_bf!`・`check_div!`・`check_kc!`）・決済呼び出し（`try_emit_s92_5!`）は原版と同じ。registry・`inj`・相別メーターなし。`check_seed` は呼ばない（S92-5 の種子範囲用のため）。
  - 2 方策: `RunCfg("ALWAYS_DIVIDE", false, :off_zero, :forced_div, nothing)` と `RunCfg("ALWAYS_NO_DIVIDE", false, :off_zero, :no_div, nothing)`（NOMUT、体の旗は常に偽 = 内受容なし）。創始担体の採取は原版どおり `CFG_FOUNDER`（`:normal`、md 入力辺なし）。
  - `supply_paid`: `billed_edges >= 1` かつ `emitted_step < t_depl_start` の決済数（12 個体合計）。
  - `depl_end_alive`: `s = t_depl_start + 199` の歩処理（`_live`・死亡検出・決済）完了時点で `!dead && !_empty_body` の個体数。それ以前に死亡した個体は 0。
  - `alive_end`: 1000 歩ループ終了時点の同条件。
  - 参考診断: `ALWAYS_DIVIDE` の生存歩頭（`_live` の前）で `body = body_cells(w)` 上の `mean_A_pre < 0.09` の歩数 / 生存歩頭数を供給期・枯渇期別に 12 個体合計で出す。判定には使わない。

## 実行結果（2026-12-04 21:57 JST、1 回限り実行完了・起動時エラーなし・再実行なし）
- コマンド: `julia --project=. experiments/s92_6_intero_signal/dev_sanity_check.jl`（実行直前の SHA は上の事前凍結値と一致、所要 42.6 秒、終了コード 0）
- `FOUNDER_PATCH_929601`: `step=0`, `sha=c0998b21d6279767ade16e918155aae9d5d7f8940d40b4d40cc800d471df2a60`
- 出力全文:

```
S92-6 dev_sanity_check (one-shot Gen 0 standing_22 ALWAYS_DIVIDE vs ALWAYS_NO_DIVIDE; test seeds 929601..929604 only)
FOUNDER_PATCH_929601: step=0 sha=c0998b21d6279767ade16e918155aae9d5d7f8940d40b4d40cc800d471df2a60
seed=929601 t_depl_start=160 shift_stat=597 shift_depl=46 supply_paid_div=19 supply_paid_nodiv=0 depl_end_alive_div=1/12 depl_end_alive_nodiv=7/12 total_paid_div=25 total_paid_nodiv=0 alive_end_div=1/12 alive_end_nodiv=5/12 tradeoff_ok=true
  REF(diagnostic only, not used in verdict) ALWAYS_DIVIDE mean_A_pre<0.09 ON rate: supply=1157/1631(0.7094) depl=830/892(0.9305)
seed=929602 t_depl_start=165 shift_stat=770 shift_depl=160 supply_paid_div=25 supply_paid_nodiv=0 depl_end_alive_div=3/12 depl_end_alive_nodiv=8/12 total_paid_div=49 total_paid_nodiv=0 alive_end_div=3/12 alive_end_nodiv=4/12 tradeoff_ok=true
  REF(diagnostic only, not used in verdict) ALWAYS_DIVIDE mean_A_pre<0.09 ON rate: supply=1205/1815(0.6639) depl=1569/1599(0.9812)
seed=929603 t_depl_start=182 shift_stat=943 shift_depl=195 supply_paid_div=11 supply_paid_nodiv=0 depl_end_alive_div=2/12 depl_end_alive_nodiv=6/12 total_paid_div=44 total_paid_nodiv=0 alive_end_div=2/12 alive_end_nodiv=3/12 tradeoff_ok=true
  REF(diagnostic only, not used in verdict) ALWAYS_DIVIDE mean_A_pre<0.09 ON rate: supply=1541/1960(0.7862) depl=1255/1281(0.9797)
seed=929604 t_depl_start=132 shift_stat=117 shift_depl=8 supply_paid_div=5 supply_paid_nodiv=0 depl_end_alive_div=1/12 depl_end_alive_nodiv=4/12 total_paid_div=7 total_paid_nodiv=0 alive_end_div=0/12 alive_end_nodiv=2/12 tradeoff_ok=true
  REF(diagnostic only, not used in verdict) ALWAYS_DIVIDE mean_A_pre<0.09 ON rate: supply=1408/1558(0.9037) depl=1380/1406(0.9815)
SUMMARY: div_zero_count=0/4 all_zero=false tradeoff_count=4/4 abort=false verdict=PROCEED_SPEC
```

- **判定**: `div_zero_count = 0/4`（予測 `<= 1/4` 的中）、`tradeoff_count = 4/4`（予測 `>= 1/4`・予想幅 `2/4〜4/4` の上端で的中）→ **`PROCEED_SPEC`**。
- **観察（確認した事実）**:
  - `ALWAYS_NO_DIVIDE` は 4/4 系統で有償胞子が全期間 0（`total_paid_nodiv = 0`）。S92-5 と同じく、トレードオフの供給側は「片方が 0」の形で成立。
  - S92-5（枯渇 400 歩）と違い、`ALWAYS_DIVIDE` は枯渇最終歩で 4/4 系統に生存個体が残る（1, 3, 2, 1 / 12）。回復期終了時の生存は 1, 3, 2, 0 / 12（3/4 系統）。
  - 枯渇期以後の胞子（`total_paid_div - supply_paid_div`）は 6, 24, 33, 2。
  - 参考診断（採否不使用）: `ALWAYS_DIVIDE` の `mean_A_pre < 0.09` ON 率は供給期 0.709 / 0.664 / 0.786 / 0.904、枯渇期 0.931 / 0.981 / 0.980 / 0.982。相別差は 0.221 / 0.317 / 0.194 / 0.078（929604 は 0.15 未満）。
- **推論（未検証）**: 内受容の信号は供給期でも 66〜90% の歩で ON になっており、相の識別子としては「枯渇でほぼ常時 ON、供給でも多くの歩で ON」の片寄った形。`S92-6-2` の「相別 ON 率差 < 0.15 なら分離不足を明記」は評価種子で判定するもので、ここでは閾値 0.09 を含め何も変えない。仕様段で E2/E3 の検出力を読むときの注意点として 3 者に渡す。
