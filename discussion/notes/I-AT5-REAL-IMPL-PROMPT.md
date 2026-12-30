# I-AT5-REAL Phase A 実装依頼（`claude-lab` 宛て、承認 `#161`）

## 実装対象（完全隔離フォルダ `experiments/at5_real_core/`）
確定仕様 **`discussion/specs/S-AT5-REAL-EMBODIED-CORE.md`（確定版 r1.0）** に 100% 厳密準拠し、以下の 3 ファイルを作成する（`experiments/freeze-at5-real-core.txt` は独立 I-R `ACCEPT` 後に作成するためまだ作らない。また **正規帯 `73167xxx` の `--mode cal / dev / eval` は一切実行しないこと**！実行してよいのは `--mode unit` のみ）：

1. `experiments/at5_real_core/at5_real_core.jl`
2. `experiments/at5_real_core/run_at5_real.jl`
3. `experiments/at5_real_core/predictions.md`

## 厳守事項（1 箇所でも逸脱しないこと）
- **既存全 33 正規凍結マニフェスト（`experiments/freeze-*.txt` および参照ファイル）と `~/bridge-protocol/` は 1 バイトも触らないこと**。
- **`phenomenal_claim = :not_certified` 固定**。用語は「運用中の重み更新（連続学習）」。
- **`at5_real_core.jl` の厳密仕様**：
  - モジュール名 `AT5RealCore`（外部依存は Julia 標準ライブラリ `Random, Statistics, SHA` のみ。**BLAS 依存なし・全内積/ノルム/和は固定順自前スカラループ**）。
  - `CoreInput`（§1.1 の 8 フィールド：`t, dt_ms, wake, x1, x2, valid, env_stress, storm_ratio`。外部採点タグ `target_active / target_sign / is_tv_step / regime_id` は `CoreInput` にもコア関数にも一切含めない！`EvalFrame(core::CoreInput, target_active::Bool, target_sign::Int, is_tv_step::Bool, regime_id::Int)` はランナー側または外部評価構造体として完全分離）。
  - `project_to_core_input(t, dt_ms, wake_vec, feats_vec, valid_vec; env_stress=1.0, storm_ratio=0.0)`：Raspberry Pi の任意 $(M \ge 2, d_m \ge 2)$ 入力を因果的・決定論的に `CoreInput` へ写像（先頭 2 モダリティを使用、各モダリティ 4 次元未満はゼロ埋め、4 次元超は先頭 3 次元＋残り自乗和平方根へ集約、`wake` は `clamp(w, 0, 3)`）。
  - §1.2 の厳密 `Int64` 3 プール保存・決済順序 ①〜⑦（丸めクランプ `E_info = min(E_body, E_info - di)` ＆ 排他 `if / elseif` により負残高ゼロ・二重決済ゼロ・死亡後復活ゼロ）。
  - §2.1〜§2.5 の全定数・数式・初期値・EMA 係数・タイブレーク順（`0 < 1 < 2 < 3`）・全 12 群差分表に 1 ビットも違わず一致させること。
  - `step_agent!(a, ci::CoreInput)` は `NamedTuple` で `(act, pred_sign, settled, hit_obs, bonus, pen, risk_val, sal_val, nov_val, slot_used, e_body, alive)` を返し、Phase B の Mac ライブ UI からもそのまま 1 バイトも改変せず呼び出せる設計にすること（テレメトリ追加だけで行動・状態・乱数は一切変えない）。
  - `state_hash(a::RealAUEAgent)::String`（全状態フィールド＋重み `reinterpret(UInt64)`＋FIFO＋財布の SHA-256）をエクスポートし、Phase B のリプレイ逐歩ビット一致監査で直接使えるようにすること。
- **`run_at5_real.jl` の厳密仕様**：
  - CLI：`--mode unit | cal | dev | eval`。
  - `experiments/at4_r2_efe_continual/run_at4_r2.jl` の凍結検証パターンを踏襲：
    - `verify_freeze()` は `experiments/freeze-at5-real-core.txt` を **単一読込バイト列 `raw` から SHA-256 と収録 4 項目照合を同時に行い TOCTOU を排除**。`--mode cal / dev / eval` は必ず先頭で `verify_freeze()` 通過を要求。
    - `O_EXCL` 原子的排他で `out/dev_started.stamp`（`DEV` 1 回限り）・`out/eval_started.stamp`（`EVAL` 1 回限り、かつ `out/dev_pass.stamp` の凍結 SHA 一致必須）。
    - `cal_done.stamp` には選出 `rho_star` と凍結 SHA を固定記録し、`DEV / EVAL` はそこから `rho_star` を読み込む。
  - **`--mode unit`（`U1〜U7` すべて実装・全項目アサート）**：
    - `U1`：仮帯 8 シード (`701801..08`) × 全 12 群で全歩 `E_env + E_body + E_diss == TOTAL_E`・`E_env >= 0`・`E_body >= 0`・`E_diss >= 0`・死亡後復活 `0`・`SPLIT_WALLET` 全歩 `E_info >= 0 && E_act >= 0 && E_info + E_act == E_body`（残高 100 で誤答罰 340 や `storm_ratio` 境界の明示エッジケース含む）。
    - `U2`：接頭辞打ち切り不変性（未来リーク厳密 `0`：時刻 $t_0 \in \{100, 405, 750\}$ 以降のフレームを全改変しても $1..t_0$ の全歩で `act` と `state_hash` が完全一致）。
    - `U3`：反事実非漏洩（仮帯 8 シードで未選択モダリティの `x1 / x2` を極端値へ全置換しても、正規化器・書庫・財布・重み・次行動まで全歩 `state_hash` 完全一致＋負の対照［選択側を改変すると必ず不一致］）。
    - `U4`：粗ウェイクアップ抜け道プローブ（仮帯 `701901..72` の前半 36 訓練・後半 36 検証で `wake` 過去 `Δ=4` 歩履歴のみから `target_sign` を予測するリッジ線形および k-NN プローブの正答率が `0.44..0.56` 内、かつ正の対照［真の特徴を与えると `> 0.85`］でプローブの検出力を確認）。※ 本番 `--mode cal` でも `CAL 73167701..72` で同じ `U4` 分割プローブを自動実行し合否を出力すること！
    - `U5`：欠測（`valid == false`）vs 無音（`valid == true, wake == 0`）分離・零入力 `en <= 1e-12` 保護・排他決済（満期時に二重決済が起きない負の対照含む）・正定数スケール乗算（`100.0 * x`）での厳密スケール不変性。
    - `U6`：本 Mac での 1 歩計算時間（ウォームアップ後 1000 歩で最悪歩 `<= 2.0 ms`）＋ 任意 $(M=3, d_m=3)$ ラズパイ契約テスト（`project_to_core_input` の保存・決定論・非漏洩）。
    - `U7`：既存全 **33 正規凍結マニフェスト**（`experiments/at4_r2_efe_continual/run_at4_r2.jl` の `U8` 収録 32 件＋33 件目 `experiments/freeze-at4-r2-efe-continual.txt` 本体 SHA-256 `826c7afcfb22828ffc9f4ba42776ee16fa4d8f8cf7cfdbe15b8908572fe3d389`＝計 **33 本体・169 収録項目**）を全照合し `33/33`・`169/169 OK` を確認。
  - **本番帯実行（`--mode cal / dev / eval`）**：
    - `CAL 73167701..72`：`SPLIT_WALLET` の `rho ∈ 10:10:90` 掃引（①完走数最大 → ②中央終端残高最大 → ③最小 `rho`）で `rho_star` 選定、`CAL` 上の `U4` プローブ、感度 6 点開示（`E_REF ±20%`, `TAU_SURV ±20%`, `K_LIN ±20%`）。
    - `DEV 73167101..72` / `EVAL 73167401..72`：§3.3 の全関門 `G1.1, G1.2, G2.1, G2.2`（全 11 対照のペア勝敗・片側正確二項検定 `p < 0.01` ＆ Bonferroni 参考 `p < 0.01/11`）, `G3.1〜G3.5`（ITT 固定分母＋精査済み限定正答率の補助開示）, `G4` を厳密判定し、さらに `predictions.md` の事前予測 P1〜P18 を機械照合して `VERDICT: AT5_DEV_PASS / FAIL`（または `AT5_EVAL_PASS / FAIL`）を出力する。
- **`predictions.md` の厳密仕様**：
  - 仮帯プローブ結果（`701801..32`, 探索結果・独立検証非算入）を透明開示した上で、正規未見帯 `N=72` に対する事前予測 **P1〜P18**（G1 全項、CAL 選定 `rho_star`、G2.1 完走数区間・中央残高、G2.2 全 11 対照それぞれの勝敗＆最難関対照の予測、G3.1〜G3.5 各指標＆`YOKED` 精査済み正答率 `45..55%`、G4 同時達成数、および反証条件）を具体的に記すこと。

## 完了条件
1. 上記 3 ファイルを作成し、`julia experiments/at5_real_core/run_at5_real.jl --mode unit` が全チェック PASS することを確認（**`cal / dev / eval` は絶対に実行しない**）。
2. 既存 33 正規凍結・`~/bridge-protocol/` に一切変更がないことを確認し、実装要約と `--mode unit` 結果を報告すること。
