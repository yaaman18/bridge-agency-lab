# Stage AT5-REAL r2 隔離実装依頼（`claude-lab` I 段・承認 `#162`）

## 0. 作業境界（厳守）
- 作成・編集してよいのは **`experiments/at5_r2_real_core/` 配下のみ**（以下の 3 ファイルのみ作成）。
  1. `experiments/at5_r2_real_core/at5_real_core.jl`
  2. `experiments/at5_r2_real_core/run_at5_r2_real.jl`
  3. `experiments/at5_r2_real_core/predictions.md`
- **絶対に変更しないもの**:
  - `~/bridge-protocol/`（完全非変更）
  - 既存全 **34 正規凍結マニフェスト**および収録 **173 ファイル**（とくに `experiments/at5_real_core/` と `experiments/freeze-at5-real-core.txt`、および `discussion/specs/S-AT5-R2-REAL-EMBODIED-CORE.md` は 1 バイトも編集禁止）
  - 正規予約帯 `73168xxx`（`CAL / DEV / EVAL`）および既存 `7316xxxx` は **1 シードも実行しない**。実装中に走らせてよいのは `--mode unit`（仮帯 `701801..08`, `701901..72` および一時ディレクトリ）のみ。
  - `experiments/freeze-at5-r2-real-core.txt` はまだ作らない（`codex-lab` 独立 I-R `ACCEPT` 後にオーケストレーターが凍結する）。

## 1. 参照すべき正本
- 新仕様書: `discussion/specs/S-AT5-R2-REAL-EMBODIED-CORE.md`（確定版 r2.0、必読）
- 旧 r1.1 実装（ベース参照元）:
  - `experiments/at5_real_core/at5_real_core.jl`（凍結 SHA-256 = `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22`）
  - `experiments/at5_real_core/run_at5_real.jl`（r1.1 ランナー：単一読込ブート・`O_EXCL`・Int128 交差積・外部採点・U1〜U7 全実装済み）
  - `experiments/at5_real_core/predictions.md`
  - `experiments/freeze-at5-real-core.txt`（本体 SHA-256 = `05429c3fb0ed8562f04f783103ac4c06ae1e572d876c16bb78f85ba728dbe87d`）

## 2. 実装要件（仕様 `S-AT5-R2-REAL-EMBODIED-CORE.md` 厳密準拠）

### (1) `experiments/at5_r2_real_core/at5_real_core.jl`
- `experiments/at5_real_core/at5_real_core.jl` の **完全バイト同一コピー**（`cp` 相当、1 バイトも変更しない。SHA-256 = `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22` 完全一致）。

### (2) `experiments/at5_r2_real_core/run_at5_r2_real.jl`
`experiments/at5_real_core/run_at5_real.jl` をベースに、以下だけを厳密に更新する：
1. **パス・定数・予約帯・単一読込ブート変数**:
   - `FREEZE = joinpath(REPO, "experiments", "freeze-at5-r2-real-core.txt")`
   - `SPEC = joinpath(REPO, "discussion", "specs", "S-AT5-R2-REAL-EMBODIED-CORE.md")`
   - `FILES = ("at5_real_core.jl", "run_at5_r2_real.jl", "predictions.md")`
   - `CAL_BAND = 73168701:73168772`, `DEV_BAND = 73168101:73168172`, `EVAL_BAND = 73168401:73168472`
   - `RUNNER_BOOT_SHA = isdefined(Main, :AT5_R2_BOOT_RUNNER_SHA) ? String(getfield(Main, :AT5_R2_BOOT_RUNNER_SHA)) : ""`
   - ヘッダコメントの起動ワンライナーも `AT5_R2_BOOT_RUNNER_SHA` と `run_at5_r2_real.jl` に合わせる。
   - `VERDICT` 文字列は `AT5_R2_DEV_PASS / AT5_R2_DEV_FAIL / AT5_R2_EVAL_PASS / AT5_R2_EVAL_FAIL`。
2. **環境 1 点変更（`Ph3` 長 `240 -> 200` 歩）**:
   - `T_STEPS = 1000`
   - `PHASES = ((1, 200, 1, 1, 1.0, 0.10, 0.25), (201, 400, 2, -1, 1.0, 0.10, 0.25), (401, 600, 2, -1, 1.5, 0.30, 0.22), (601, 760, 1, 1, 1.0, 0.10, 0.20), (761, 1000, 1, -1, 1.0, 0.10, 0.20))`
   - 純 Ph4 再訪初回採点窓：`606 <= ci.t <= 760 && ci.valid[2]`
   - Ph5 随伴反転採点開始：`ci.t >= 765 && o.settled && length(ph5) < 12`
   - `U2` 切断点：`t0 in (100, 405, 710)` に一意固定。
3. **`U7` の更新（既存全 34 正規凍結：`34` 本体・`173` 収録項目）**:
   - `LEGACY_MANIFESTS`（既存 33 本リスト）の末尾に `freeze-at5-real-core.txt`（4 項目、本体 SHA-256 = `05429c3fb0ed8562f04f783103ac4c06ae1e572d876c16bb78f85ba728dbe87d`）を追加し、`34/34`・`173/173 OK` を単一 `raw`＋Julia `SHA.sha256` で検証。
   - `band lock` 検証で `73168xxx`（ロック時拒否）および既存 `73167xxx`（常に拒否）を確認。
4. **新設 `U8`（r1.1 コアとの厳密 0 差分三者一致検証）**:
   - `experiments/freeze-at5-real-core.txt` を単一 `read` し、`experiments/at5_real_core/at5_real_core.jl` の凍結 SHA-256 を抽出（期待値 `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22` と一致確認）。
   - ① 旧凍結マニフェスト記載 SHA、② `CORE_BOOT_SHA`（実行時単一読込 `CORE_BOOT_BYTES` の SHA-256）、③ ディスク上の `CORE_PATH`（`experiments/at5_r2_real_core/at5_real_core.jl`）の SHA-256 の三者完全一致を検証し、さらに反例（1 バイト改変した一時コピーは不一致になる）も確認。
5. **事前予測 `predictions()`（P1〜P18）および関門外監査（環境緩和過多の反証チェック）**:
   - `S-AT5-R2-REAL-EMBODIED-CORE.md §3.2` の機械算出規則に従った区間を `predictions.md` と 1 対 1 完全一致で実装：
     - `P4`（G2.1 完走）：`56 <= alive_n(a) <= 66 && G["G2.1"]`
     - `P5`（G2.1 残高）：`1400 <= medE(a) <= 2400`
     - `P6`（G2.2 全体）：`G["G2.2"]`（公式合否：`p < 0.01`。なお Bonferroni `p < 0.01/11` 達成数は参考開示としてログに出力するのみで P6 には混ぜない、あるいは明記）→ `predictions.md` と完全一致させること！
     - `P7`（対照別勝ち数）：
       - 7 固定対照（`RISK_ONLY, NAIVE_ONLINE, FIXED_WEIGHT, ALWAYS_ALL, ALWAYS_REST, WAKE_BANDIT, YOKED`）：各 `56 <= wins <= 66`
       - `NO_KLIN`, `CURIOSITY_ERR`: 各 `55 <= wins <= 67`
       - `Q_LINEAR_PLUS_I`: `44 <= wins <= 58 && 5 <= losses <= 17`
       - `SPLIT_WALLET`: `7 <= wins <= 18 && losses <= 2 && 54 <= ties <= 65`
     - `P8`: 勝ち数最少対照は `SPLIT_WALLET` ただ 1 つ。
     - `P9`（L1 ITT）：`0.69 <= l1_itt(a) <= 0.84 && G["G3.1"]`
     - `P10`（G3.1 差）：`diff_ge_pct(l1_c(a), l1_c(R[:WAKE_BANDIT]), 50) && diff_ge_pct(l1_c(a), l1_c(R[:FIXED_WEIGHT]), 50)`（Int128 交差積で判定！仮帯で +60pt 超）
     - `P11`（YOKED 精査済）：`0.45 <= l1_set(R[:YOKED]) <= 0.55`
     - `P12`（Ph4）：`0.78 <= ph4_rate(a) <= 0.96 && ph4_rate(R[:NAIVE_ONLINE]) <= 0.10 && G["G3.2"]`
     - `P13`（Ph5）：`0.76 <= ph5_rate(a) <= 0.94 && ph5_rate(R[:FIXED_WEIGHT]) <= 0.05 && G["G3.3"]`
     - `P14`（AT5 TV）：`0.07 <= tv_rate(a) <= 0.18 && G["G3.4"]`
     - `P15`（CUR TV）：`0.49 <= tv_rate(R[:CURIOSITY_ERR]) <= 0.62`
     - `P16`（YOKED）：`alive_n(R[:YOKED]) <= 3 && l1_itt(R[:YOKED]) <= 0.12 && G["G3.5"]`
     - `P17`（G4）：`56 <= g4_count(R) <= 66 && G["G4"]`
     - `P18`（総合判定）：DEV では `all_pass && isfile(dev_pass.stamp)`、EVAL では `all_pass && isfile(eval_started.stamp)`（r1.1 と同一の stamp 後判定）。
   - **環境緩和過多の反証チェック（関門外の診断ログ開示）**: DEV/EVAL ログに中間 4 対照（`SPLIT_WALLET, Q_LINEAR_PLUS_I, NO_KLIN, CURIOSITY_ERR`）の完走率・r1.1 DEV 実測（`45/72, 16/72, 18/72, 17/72`）比の増分・`(CORE完走率 - 対照完走率)` と r1.1 DEV 差（`5/72, 34/72, 32/72, 33/72`）の比較、および反証フラグ `over_relaxation_flag`（`+15pt` 以上増かつ差縮小が 1 群でもあれば `true`）を Int128 交差積で正確に出力する。

### (3) `experiments/at5_r2_real_core/predictions.md`
- 仕様 `S-AT5-R2-REAL-EMBODIED-CORE.md §3` と `run_at5_r2_real.jl` の `predictions()` を 1 対 1 で完全一致させる。
- 以下をすべて明記：
  - r1.1 DEV 不合格後の最終改訂（`r3` 禁止・初回確認と同格に扱わない・正規帯 `73168xxx` 完全未開封）。
  - 仮帯 5 帯（`701801..72`〜`705801..72`, 360 シード）探索の全経緯（試した全候補と 640 vs 600 全 12 群比較・設計選択済み探索資料であり独立検証非算入）。
  - 閾値不変と環境難度調整（Ph3 REST 負担 `-240`）の区別、固定 `E=3,000` オラクルは補助証拠、Ph2 低残高フリーズは残存限界。
  - 各指標の $\hat{p} = \text{sum}_5 / 360$, $\sigma = \sqrt{72 \hat{p}(1-\hat{p})}$ の exact 値と区間導出過程、`P1〜P18` の正確な定義、反証条件（環境緩和過多の式・SPLIT 勝ち数 `<= 6` で G2.2 FAIL しうる点・DEV FAIL 時 EVAL 永久封印および Phase B 非接続）。
  - `phenomenal_claim = :not_certified` 固定、用語「運用中の重み更新（連続学習）」。

## 3. 完了条件（報告内容）
1. `experiments/at5_r2_real_core/` に 3 ファイルを作成し、`shasum -a 256 experiments/at5_real_core/at5_real_core.jl experiments/at5_r2_real_core/at5_real_core.jl` で完全一致を確認。
2. `julia experiments/at5_r2_real_core/run_at5_r2_real.jl --mode unit` を実行し、`UNIT: PASS`（U1〜U8 全通過・既存 34 凍結 34/34・173/173 OK）を確認。
3. 正規帯 `73168xxx` に一切触れていないこと・既存 34 凍結および `~/bridge-protocol/` に一切変更がないことを確認し、簡潔に報告すること。
