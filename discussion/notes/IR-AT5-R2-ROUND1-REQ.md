# Stage AT5-REAL r2 独立読取専用 I-R（Round 1、`codex-lab` 宛）

## 監査対象（凍結前・読取専用・編集禁止）
1. 確定仕様: `discussion/specs/S-AT5-R2-REAL-EMBODIED-CORE.md`（確定版 r2.0・承認 `#162`）
2. コア: `experiments/at5_r2_real_core/at5_real_core.jl`（r1.1 凍結版との 0 差分コピー）
3. ランナー: `experiments/at5_r2_real_core/run_at5_r2_real.jl`
4. 事前予測: `experiments/at5_r2_real_core/predictions.md`
5. 比較参照（変更禁止の r1.1 凍結正本）: `experiments/at5_real_core/at5_real_core.jl`, `experiments/at5_real_core/run_at5_real.jl`, `experiments/freeze-at5-real-core.txt`

## 重点監査項目
1. **コア 0 差分と `U8` の厳密性**:
   - `experiments/at5_r2_real_core/at5_real_core.jl` が r1.1 凍結 `at5_real_core.jl`（SHA-256 `e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22`）と 1 バイトも相違ないか。
   - `U8` が ① 旧凍結マニフェスト記載 SHA、② `CORE_BOOT_SHA`（実行時単一読込バイト列）、③ ディスク実ファイル `CORE_PATH` の三者一致と反例拒否を抜け道なく検証しているか（また `cal / dev / eval` 実行前チェックでも `U8` が走るか）。
2. **環境 1 点変更の正確性と非漏洩**:
   - r1.1 ランナーからの差分が仕様どおり ① `Ph3` 期間 `240 -> 200` 歩（`T_STEPS=1000`, `Ph4=601..760`, `Ph5=761..1000`, 採点窓 `606..760` / `t>=765`, `U2={100,405,710}`）、② 新帯 `73168xxx`（旧帯 `73167xxx` 含む他 `7316xxxx` 永久拒否）・新ブート変数 `AT5_R2_BOOT_RUNNER_SHA`・新凍結パス、③ `U7` 既存 34 本（173 項目）、④ `U8`、⑤ `P1〜P18` および関門外 `over_relaxation_flag` のみに限定されているか。
   - 12 群・10 関門・全閾値・Int128 交差積・外部採点・単一読込ブート TOCTOU 防御・`O_EXCL` に劣化や抜け漏れがないか。
3. **`predictions.md` と `run_at5_r2_real.jl` `predictions()` の 1 対 1 一致**:
   - 仕様 §3.2 の機械的区間導出規則（各指標 $\hat{p} = \text{sum}_5/360$, $\sigma = \sqrt{72\hat{p}(1-\hat{p})}$）の数値誤りがないか。
   - `P1〜P18` の式と文面が 1 対 1 一致しているか（とくに `P6` の公式合否と Bonferroni 開示の分離、`P10` の Int128、`P18` の stamp 後判定、`over_relaxation_flag` の Int128 式）。
4. **未接触・非変更確認**:
   - 正規帯 `73168xxx` 未開封、`experiments/freeze-at5-r2-real-core.txt` 未作成、既存 34 凍結および `~/bridge-protocol/` 非変更。

※ 読取専用監査のみ行い、ファイルを編集しないでください。最後に `VERDICT: ACCEPT` または `VERDICT: CHANGES_REQUESTED` を日本語で簡潔に返してください。
