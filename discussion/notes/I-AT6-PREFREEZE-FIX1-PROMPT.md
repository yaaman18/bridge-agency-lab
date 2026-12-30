# Stage AT6 凍結前修正依頼（`claude-lab` I 段・未凍結・正規帯 `73169xxx` 完全非接触）

凍結前の丁寧な自己診断をありがとうございます。原因は仕様 §2.1 の簡潔な記述による `Wave B`（`E4`）の読み違い（暴風夜に 86% の収益イベント `C2(-1)` が入ったため、`Q_LINEAR_PLUS_I` が暴風夜に稼ぎ続けた）と TV バースト長（10 歩 vs 4..7 歩）でした。

`discussion/specs/S-AT6-PERSISTENT-REAL-CORE.md` §2.1 に波内事象規則を明文化しましたので、以下のみを最小修正してください（**`at6_persistent_core.jl` 本体は変更不要**。既存全 35 凍結・`~/bridge-protocol/`・正規帯 `73169xxx` は一切触らないこと）。

## 修正内容（`experiments/at6_persistent_core/run_at6.jl` および必要なら `predictions.md`）
1. `run_at6.jl` の `gen_wave(seed, w)` を `S-AT6-PERSISTENT-REAL-CORE.md` §2.1 の確定記述に一致させる：
   - **`Wave B`（`w == 3`）**: 収益構造イベント `C1/C2` および TV バーストは **0 件**。毎判定歩で確率 `0.14` のみ `C3` ランダム罠（`use_ctx = 3`, ランダム符号 `±1`, `tau ~ Uniform{2..6}`, 次の判定まで `11` 歩、波末尾 `LAG_MAX=8` 歩では開始しない）、それ以外は静寂（`+1` 歩）。
   - **能動波（`w ∈ {1, 2, 4, 5}`）**: 判定歩で確率 `p_tv`（`Wave A` は `0.55`, 他は `0.28`）で長さ `4..7` 歩の連続 TV バースト（終了後 `8..12` 歩空ける、波内に収まらない場合は開始せずスキップ）、それ以外は構造イベント（`M1` は確率 `0.25` で 2 歩連続・それ以外は 1 歩、`M2` は `tau ~ Uniform{2..6}` 歩後に 1 歩、次の判定まで `10..14` 歩、波末尾 `LAG_MAX=8` 歩では開始しない）。
   - **背景偽 M2 雑音（`p_spur = 0.008`, ランダム符号）**: 構造 M2 がなく前歩の `w2 == 0` の歩にのみ混入。欠測は各モダリティ独立に `2%`。
   - **L1(ITT) の分母（E7）**: `Wave B` の `C3` ランダム罠は正解ラベルが原理的に存在しない（ランダム符号）ため、`L1(ITT)` の分母からは `wave_id == 3`（`Wave B`）を除外し、構造随伴のある波（`Ph1, Wave A, Ph4, Ph5`）の `target_active` のみを集計する（仕様と整合・`E7` に明記）。
2. `predictions.md` の §1 限界記述を最新の `E1..E8` に合わせて更新（`73169xxx` 未開封・凍結前のため、もし `P8` の `tv_alive` 予測区間等を整合させる必要があれば整合させ、変更有無を明記）。
3. `julia experiments/at6_persistent_core/run_at6.jl --mode unit` を実行して `UNIT: PASS`（`out/unit.log` 更新）を確認し、さらに診断用の仮帯 `U1_BAND (701901..08)`（8 シード, `rho=20`）で `AT6_CORE` vs `Q_LINEAR_PLUS_I / SPLIT_WALLET / CURIOSITY_ERR / FIXED_LAG_ONLY / ALWAYS_REST` の完走・`medE`・`tv_alive` を確認して報告してください（`cal/dev/eval`・凍結ファイル作成・`git commit` は厳禁）。
