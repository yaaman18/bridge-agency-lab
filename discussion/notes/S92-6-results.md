# S92-6 結果報告: 段階 6 — 自由物質内受容 `mean_A_pre < 0.09` × 早期枯渇 3 相環境での de novo 内受容進化 ＋ 共通土台モジュール化

- **実行日時**: 2026-12-05 06:10〜06:50 JST（`-t 12`、総所要 **2,301.3 s** ＝ 約 38.4 分）
- **ブランチ**: `main`（純粋進化ライン、未 commit）
- **凍結正本**: [freeze-s92-6.txt](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/freeze-s92-6.txt)（厳密 2 行）
  - 仕様書（r2）: [S92-6-draft-intero-signal.md](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/discussion/specs/S92-6-draft-intero-signal.md)（SHA `3364803464f302c5ea9a0dca78fa1cac5bb377b65eb934275103df236b0c9bfe`）
  - 予測 TOML（r2）: [predictions.toml](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/s92_6_intero_signal/predictions.toml)（SHA `6ae29575c35b7d9513593230d6d30a647d13d035f09ca9ae3cfee0201458692b`）
- **新規凍結共通土台（独立 I-R `ACCEPT` 後凍結）**: [freeze-s92-common.txt](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/freeze-s92-common.txt)（厳密 2 行）
  - [spore_bed_common.jl](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/s92_common/spore_bed_common.jl)（SHA `9094d2b895db287a11680d8f39733520b3731df9fd1a72a4d588ab33bd118c8c`）
  - [nc_common.jl](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/s92_common/nc_common.jl)（SHA `ca5814951c88358b5a5e6a34cd7fc17a1ab3aca804011cd8252e657ba6be2098`）
- **実験スクリプト・出力 SHA-256**:
  - [s92_6_run.jl](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/s92_6_intero_signal/s92_6_run.jl): `1a0d29d6f13e57a18cceea0473f24c53192c042a91eaf5bf4739be07d6a09dd7`
  - [neg_controls.jl](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/s92_6_intero_signal/neg_controls.jl): `80f63e542abc1ca03eb2f1dfbbc1de55cfdf60376de01ef39a7fffaad98821a1`
  - [out/smoke.out](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/s92_6_intero_signal/out/smoke.out): `232ac0da7dd89001ff8e2e43e05b049abc3cecf0110d697f48269c82b11632dd`
  - [out/s92_6.out](file:///Users/yamaguchimitsuyuki/bridge-agency-lab/experiments/s92_6_intero_signal/out/s92_6.out): `4356fe0de827dddafedc12792e5ae403e8e08834059d232ae1dd2a0bfde7c1a1`
- **独立レビュー証跡**:
  - 3 者 S-R: Round 1（`.claude-turns/20261204-220500-medium.json` / `.codex-turns/20261204-220459-medium.jsonl`）→ Round 2（`.claude-turns/20261204-220754-low.json` / `.codex-turns/20261204-220753-low.jsonl`、`ALL ACCEPT`・`BLOCK 0`）
  - 独立 I-R（`codex-lab`）: Round 1（`.codex-turns/20261205-001103-high.jsonl`、`REVISE` P1〜P3）→ `claude-lab` 修正・再取得（`.claude-turns/20261205-054425-code-medium.json`）→ Round 2（`.codex-turns/20261205-060937-low.jsonl`、**`P1〜P4 ALL ACCEPT`**）
- **総合判定**: **凍結予測 3/9 `HIT`・6/9 `MISS`** → **`stage6_gate: HOLD_NO_INTERO_GAIN`（`e2_passed_components=E2c`）**
- **主張境界**: `phenomenal_claim = :not_certified` 固定。外れた予測は書き換えず忠実に報告する。

---

## 1. 確認した事実（完全性・決定性・消費種子・非変更境界）

1. **凍結・不変参照・共通土台回帰 (`GS-0`)・全関門 (`GS-1..GS-7`)**:
   - 全 11 凍結ファイル（`freeze-s90.txt`〜`freeze-s92-6.txt` ＋ `freeze-s92-common.txt`、計 23 件）すべて `shasum -a 256 -c` で `OK`。
   - 既存 12 `[unchanged_refs]` すべて SHA-256 一致、`out/common_sha.txt` 4 ソース一致、`neg_controls.out` 32/32 `REJECTED_AS_EXPECTED`（`script_sha256` 厳密 1 行 4 値）。
   - **`GS-0`（共通土台 `s92_common` 回帰関門）**: SHA 照合済み正本 `experiments/s92_5_depl_intero/out/smoke.out` に対し、既消費テスト種子 `929501`（`G=4`・S92-5 旧設定）の全 **78 行**（創始担体 1・4 腕・4 DIG・60 DONOR・9 REEVAL・`flip[...]`）が **欠落 0・重複 0・余分 0・不一致 0** で 100% ビット一致。
   - `GS-1..GS-7` 全 PASS（`GS-6` は環境指紋 24 項目・`smoke.out` SHA 一致で再利用、`GS-7` で `script_sha256` 2 行注入拒否・`s92_common` 1 桁改変拒否・有理数相分離 `3//20` 境界回帰テスト PASS）。
2. **本番 64 系統ラン＋160 再評価ランの完全性・決定性**:
   - **64/64 系統ラン** valid & finite、外部資本台帳 64/64 一致、`zero_cost_spores = 0`、`port_boundary_deferred = 0`、Gen 0 4 腕一致＆MUT 3 腕 `bank_0`/`g=1` 一致 16/16。
   - **160/160 再評価ラン**（主 128 ＋ `REEVAL_NOMUT_REF` 16 ＋ `REEVAL_TIME_GATE` 16）valid & finite・実発芽外部資本台帳 160/160 一致（実行 `159/160`・欠損 `1/160`［`926005` の `INTERO_LIVE_NOMUT` が `g=20` で絶滅］、総発芽 `1,908`、総外部資本 `572,400 = 1,908 × 300.0`）。
   - **単スレッド逆順決定性監査（代表 2 種子 `926001, 926002`）**: ドナー **`792/792`**（249.3 s）、系統 **`8/8`**（`8/64`, 807.3 s）、再評価 **`20/20`**（`20/160`, audit 867.1 s）すべて 100% ビット一致。
   - フェーズ別所要時間：ドナー生成 `370.3 s`・64 系統 `824.7 s`・160 再評価 `72.5 s`・代表決定性監査 `867.1 s`・合計 **`2,301.3 s`**。
3. **消費種子・非変更境界・残置一時ファイル**:
   - 消費種子（再利用禁止）：本番評価 `926001..926016`、S92-6 dev/smoke/NC/創始担体 `929601..929604`（創始担体 `FOUNDER_PATCH_929601` SHA `c0998b21d6279767ade16e918155aae9d5d7f8940d40b4d40cc800d471df2a60`）。未使用温存：評価余白 `926017..926024`、予備 `929605..929608`。
   - 絶対非変更境界（`~/bridge-protocol/`, `core/`, `rust/`, `formal/`, 過去凍結物・過去実験ディレクトリ）は無傷。
   - 残置一時ファイル（削除禁止規律により開示）：`/tmp/jl_*`（`GS-7` 隔離 CLI テスト由来）、`/tmp/s92_5_run.before.jl`、`/tmp/s92_6_dev.out`。

---

## 2. 凍結予測（`E0..E3d`）の判定表と主要定量結果

| 項目 | 事前予想 | 実測結果 | 判定 |
|---|---|---|---|
| **E0**（全関門・32 NC・完全性・決定性） | `HIT` | `GS-0..GS-7` PASS・32/32 NC・64/64・160/160・代表 `8/8`+`20/20` 一致 | **`HIT`** |
| **E1**（Gen 0 即絶滅 `<= 5/16`） | `HIT` | `INTERO_LIVE_MUT` Gen 0 絶滅 **`0/16`**（全 32 世代でも絶滅 `0/16`） | **`HIT`** |
| **E2a**（`LIVE > OFF` 後期 `g=24..31` `>= 12/16`） | `HIT` | **7/16 勝**（同値 0、中央値差 `-107`、総数 `11,087` vs `11,598`；`cum` 7/16・`-93.5`） | **`MISS`** |
| **E2b**（`LIVE > YOKED` 後期 `>= 12/16`） | `HIT` | **9/16 勝**（同値 0、中央値差 `+39`、総数 `11,087` vs `11,279`；`cum` 8/16・`+60.5`） | **`MISS`** |
| **E2c**（`LIVE > NOMUT` 後期 `>= 12/16`） | `HIT` | **12/16 勝**（同値 0、中央値差 **`+112.5`**、総数 **`11,087` vs `8,660`［+28.0%］**；`cum` 9/16・`+208.5`；Holm 13/16 未達） | **`HIT`** |
| **E3a**（`REEVAL_LIVE > REEVAL_OFF` `>= 12/16`） | `HIT` | **2/16 勝**（`926001` `+12`、`926005` `+5`；他 14 系統は `k_rb = 0` で差 0） | **`MISS`** |
| **E3b**（`REEVAL_LIVE > REEVAL_YOKED` `>= 12/16`） | `HIT` | **2/16 勝**（`926001` `+47`、`926005` `+11`） | **`MISS`** |
| **E3c**（`REEVAL_LIVE > REEVAL_FORCED_DIV` `>= 12/16`） | `HIT` | **4/16 勝**（`926001` `+32`, `926008` `+4`, `926010` `+7`, `926011` `+3`; `926005` `-22`, `926013` `-1`） | **`MISS`** |
| **E3d**（`REEVAL_LIVE > REEVAL_MD_RB_OFF` `>= 12/16`） | `HIT` | **1/16 勝**（**`926001` のみ `+12`**） | **`MISS`** |
| **総合ゲート (`stage6_gate`)** | `STAGE6_INTERO_PASS` | **`HOLD_NO_INTERO_GAIN` (`e2_passed_components=E2c`)** | **`MISS`** |

### 4 腕集計（16 系統・全 32 世代）
| 腕 | `late_spores (g=24..31)` 合計 / 中央値 | `cum_spores` 合計 / 中央値 | 絶滅系統 (`g<=31`) | `g=31` 平均辺数 | 枯渇末生存 / 総発芽 |
|---|---:|---:|---:|---:|---:|
| `INTERO_LIVE_MUT` | `11,087` / `662.5` | `37,769` / `2,054` | **`0/16`** | `18.52` | `2,245 / 6,024` (`37.3%`) |
| `INTERO_OFF_MUT` | `11,598` / `848.5` | `40,310` / `2,565` | `2/16` (`g=2, 15`) | `18.45` | `2,535 / 5,567` (`45.5%`) |
| `INTERO_YOKED_MUT` | `11,279` / `753.0` | `38,514` / `2,393` | `1/16` (`g=2`) | `17.78` | `2,365 / 5,724` (`41.3%`) |
| `INTERO_LIVE_NOMUT` | `8,660` / `520.0` | `35,849` / `2,156` | `1/16` (`g=20`) | `22.00` | `1,911 / 5,882` (`32.5%`) |

### 記述参照・診断指標（確認した事実）
1. **相分離診断（`mean_A_pre < 0.09`、`INTERO_LIVE_MUT`, `g = 0..31`, 厳密有理数判定 `3//20`）**:
   - **`phase_sep_insufficient = false`**、**`low_sep_seed_count = 0/16`**（`NA` 0 系統）。
   - 全 16 系統で `diff(seed) = ON_depl - ON_supply` が `+0.1609..+0.3274`、中央値 **`+0.244051`**、プール ON 率：供給 **`64.74%`** / 枯渇 **`88.48%`** / 回復 **`49.52%`**（プール差 **`+0.237368`**；回復期と枯渇期の差は **`+0.3896`**）。
   - `YOKED` 3 系列監査（`g=0..31`）：循環前 1000 歩 `ON[sup=0.776, depl=0.930, rec=0.713, all=0.766]`（平均継ぎ `2.27` 回、最大 `8`）→ 循環後 `ON[0.763, 0.764, 0.767]` → 実読 `ON[0.762, 0.763, 0.771]`（対 `LIVE` 差：実読 `[+0.115, -0.121, +0.275, all=+0.106]`）。
2. **固定時刻外部時計ベンチマーク `REEVAL_TIME_GATE`（`150 <= s <= 349` 抑制、主ゲート外）**:
   - 総胞子数：**`TIME_GATE 1,964`**（中央値 `113`、枯渇末生存 `141/192`、1000 歩生存 `96/192`）vs **`LIVE 1,560`**（中央値 `79.5`）vs **`FORCED_DIV 1,537`**（中央値 `89.5`）。
   - `REEVAL_LIVE - REEVAL_TIME_GATE`: **`3/16` 勝**、中央値差 **`-16.5`**、対 `FORCED_DIV` 上積み比 **`-0.425532`**。
   - `REEVAL_NO_DIV`: 総胞子 `0`、枯渇末生存 `172/192`、1000 歩生存 `138/192`、総生存歩 `164,705`。
   - `transgressive_gain`（`W_live_final` vs `W_nomut_final`）: **`9/16` 勝**（`nomut_extinct_wins = 1`［`926005`］、中央値差 `+6.5`）。
3. **3 段階出現率監査・経路別実効分裂抑制率**:
   - `INTERO_LIVE_MUT`: `rb→md` 直接辺 出現 **`168` 回**（期待 `160.22`）→ 発芽保有 `179/5,832`（`3.07%`）→ 最終世代保有 **`2/16` 系統**。`rb⇝md` 経路 出現 **`232` 回**（期待 `213.16`）→ 発芽保有 `305/5,832`（`5.23%`）→ 最終世代保有 **`4/16` 系統**。
   - 対照腕：`INTERO_OFF_MUT` 最終世代保有 `direct = 2/16, path = 2/16`；`INTERO_YOKED_MUT` 最終世代保有 `direct = 3/16, path = 5/16`。
   - 実効分裂抑制率（`INTERO_LIVE_MUT` 全世代 `direct` 179 個体）：`suppression_decision` 供給 **`84.32%`** / 枯渇 **`96.83%`** / 回復 **`81.48%`**（`suppression_head` `88.89% / 97.73% / 87.44%`）。
4. **系統 `926001` の全 4 機構関門＋1 ビット `rb` 反転診断突破（単独実例）**:
   - `926001` の `W_live_final`（`g = 32`）：`REEVAL_LIVE = 248`（12/12 生存）> `REEVAL_OFF = 236`（`+12`）、`REEVAL_YOKED = 201`（`+47`）、`REEVAL_FORCED_DIV = 216`（`+32`, 10/12 生存）、**`REEVAL_MD_RB_OFF = 236`（`+12`）**、`REEVAL_NOMUT_REF = 196`（`+52`）。
   - 1 ビット `rb` 反転診断（`926001`, 代表歩頭 `60` 件）：`md(t+1)` `27 → 60`（**`+33`**）、`divisions(t+1)` **`33 → 0`（`-33`）**、`divisions(t+1..t+3)` `57 → 50`（`-7`）。（他の 15 系統は代表歩頭なしまたは `diff = 0`）。

---

## 3. 推論（なぜ `HOLD_NO_INTERO_GAIN` に終わったか — 4 大構造知見）

1. **物理的ヘッドルーム自体は 16 系統全体で明確に実在した**:
   - `REEVAL_TIME_GATE` が `REEVAL_FORCED_DIV` を `1,964` vs `1,537`（`+27.8%`、中央値 `113` vs `89.5`）で圧倒したことから、「早期 200 歩枯渇環境で枯渇期のみ分裂を抑制すれば総繁殖が大きく増える」という物理的余地は 16 系統全体で確実に存在する。
2. **内受容信号の相分離も全 16/16 系統で成立したが、「供給期 64.7%・回復期 49.5% ON」による過抑制が残った**:
   - `mean_A_pre < 0.09` は S92-5 の `min_B < 0.65`（供給 94.6% ON、差 +2.4%）を劇的に改善し、16/16 系統すべてで `diff >= 0.16`（中央値 `+0.244`）を達成した。
   - しかし、`rb → md` 直接辺を 1 本でも持つ個体（`direct`, 179 体）は、枯渇期 `96.8%` 抑制できる代償として **供給期も `84.3%`・回復期も `81.5%` 分裂を止めてしまった**（`md` の閾値 `theta = 1`・OR 結合により、`rb` の 65%/50% ON と他 `md` 入辺が合わさって平常時の繁殖を強く阻害）。
   - その結果、`rb → md` は 168 回出現しても 16 系統全体では `OFF`（`2/16`）・`YOKED`（`3/16`）を上回る正の選択を受けられず、最終世代保有は `2/16`（うち因果的利得突破は `926001` の `1/16`）に留まった。
3. **de novo 点変異の一般適応利得（`E2c` 12/16 勝・+28%）は初到達**:
   - `S92-4`（`env_stat` 定常環境・`6/12`）や `S92-5`（400 歩枯渇・`9/16`）では届かなかった `E2c`（`MUT > NOMUT`）が今回 `12/16` 勝で初めて `HIT` した。ただし `OFF_MUT`・`YOKED_MUT` も同様に `NOMUT` を上回り、全 MUT 腕で辺数が `22.0 → 17.8–18.5` へ強く圧縮されたことから、これは内受容固有ではなく **枯渇ストレス下での省エネ配線圧縮＋`C→M`/`R→M` 構造最適化の一般的 de novo 進化** と推論される。
4. **`926001` の単独突破は機構の存在証明（proof of feasibility）**:
   - 統計ゲートは未達だが、`926001` において `rb → md` が de novo 獲得され、1 ビット反転で `div(t+1): 33 → 0` の直接抑制を起こしつつ `E3a (+12)・E3b (+47)・E3c (+32)・E3d (+12)` すべてを同時突破した事実は、物理系・回路系として内受容分裂抑制の進化経路自体が実在することを示す。

---

## 4. 次手への提案（反証条件つき・ユーザー判断待ち）

1. **案 A（足元の棚卸し＋体系的次段階への移行 — ユーザー直前議論整合）**:
   - まず `main` の成果（`S92-4`〜`S92-6`＋凍結済み `experiments/s92_common/`）を整理・チェックポイント化し、① 既存 `core/matter.jl` の 24×24 2D 物理空間の能力監査、② 計算速度の壁（現状 1 本約 38 分）に対する Rust 高速エンジン化方針、③ `main`・`AUE-1st`・`rust/onelife-trm`（ラズパイ Pi 5 基盤）の 1 枚合流設計図を策定した上で、Phase 2（最小 2D 空間・局所視野）へ進む。
   - *反証条件*: 既存 `core/` 監査で 2D 空間・複数個体実験が Julia で 1 ラン 1 時間超と見積もられる場合は、Phase 2 実験より先に Rust ビット一致バックエンド化を優先する。
2. **案 B（Phase 1 の信号精度をもう 1 段詰める `S92-7`：偽陽性率 `< 0.25` の内受容信号）**:
   - 今回凍結した `experiments/s92_common/` を無変更再利用（実装・I-R 大幅短縮）し、供給期 ON 率を `65%` から `< 25%` へ落とす低偽陽性内受容信号（例：より低い閾値 `THETA_A` または `mean_A` の枯渇特化指標、あるいは `rb`＋`C` の 2 入力 AND 条件 `theta = 2`）で `E2a..E3d` の 12/16 突破を狙う。
   - *反証条件*: 事前診断で供給期実効抑制率 `< 0.30` かつ枯渇期 `> 0.80` を満たす信号が存在しなければ、単一スカラー内受容での 12/16 突破を打ち切り案 A へ移行する。
3. **案 C（正規成果の `git commit` / `git push`）**:
   - `S92-5`・`S92-6`・`experiments/s92_common/`・`freeze-s92-{5,6,common}.txt` を `main` へチェックポイント記録（ユーザー明示許可後のみ実行）。
