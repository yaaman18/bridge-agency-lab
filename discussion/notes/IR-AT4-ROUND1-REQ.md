# 独立 I-R（Round 1）依頼: Stage AT4 (`experiments/at4_efe_continual/`)

- **仕様正本**: `discussion/specs/S-AT4-EFE-CONTINUAL.md` 確定版 r1.0（承認 `discussion/decisions-log.md #159`）
- **レビュー対象ファイル（読取専用監査）**:
  1. `experiments/at4_efe_continual/at4_core.jl`
  2. `experiments/at4_efe_continual/run_at4.jl`
  3. `experiments/at4_efe_continual/predictions.md`
  4. `experiments/at4_efe_continual/README.md`
- **あなたの役割**: `codex-lab`（読取専用独立 I-R）。ファイルを編集せず、仕様と実装・予測・ユニット試験の厳密照合のみを行ってください。
- **正規予約帯 `73165xxx` 絶対禁止**: `CAL / DEV / EVAL` を実行しないでください（`--mode unit` は既に 71/71 PASS 報告あり、必要なら静的監査中心でお願いします）。

## 重点監査項目
1. **仕様 §1.3 の厳密保存則・支出打切順・分割財布規則**:
   - 毎歩 `E_init + E_in == E_agent + E_diss` 誤差 0、嵐 `t=161, storm_cap=1,100` の単一/分割厳密同等上限化、死亡時 `E_mem -> E_diss` 一括散逸、学習費不足時の完全スキップ（無償書込禁止・自殺防止）、床除算端数保存、`E_mem == 0` 非即死が仕様どおりか。
2. **仕様 §2 の単一核共有・1 歩 1 回ベイズ更新・相番号非漏洩・`r = 3` 3 区分**:
   - 計画器と実行器の `model_lik` / `step_next_energy` / `act_outcome` 共有に抜け道・不一致がないか。
   - `cid_true`・相番号 `ph`・未来切替時刻が計画器（1 歩・2 歩とも）へ漏れていないか。
   - `r = 3` が FIFO 書庫・SGD へ直接流入していないか（`r3_teacher_uses == 0`）。
   - `Novelty_det = max(0, H(L[:, z_hat]) - h_noise(eta_obs))` の実装と資金・確信条件、および `README.md` の実装上の読み R1〜R14 に仕様違反や隠れたバイアスがないか。
3. **仕様 §3〜§6 の 16 群＋診断 2 群・関門 G1〜G5・事前予測 P1〜P24・帯ロック・1 回限りガード**:
   - すべての関門閾値・分母ゼロ時保守 `FAIL`・ペア勝率定義（残高優位、同値時生存歩数優位）・両者生存限定中央残高差・`CAL` 辞書式 $\rho^*$ 選定・`dev_pass.stamp` ハッシュ照合・既存 31 凍結照合（U8）が仕様と完全一致しているか。
   - 特に `predictions.md` の P1〜P24 と `run_at4.jl` の機械照合ロジックに文言・不等号・分母のズレがないか。
   - 特に `README.md` R3（仕様 §1.3 実行器は観測後 `q_post` で学習ゲート評価なのに対し、仕様 §2.3 計画器記述は `q[z_hat]` となっていた点について、実装は単一核一致を優先し計画器も `act_outcome` の `q_post` に統一している。この整合性の評価と仕様文言修正の要否）、R10（Codex P1 直接対照の `c_base = 460` vs 低負荷 `160`）、および `in_switch_window(t)` が `t = 1..15` を含むか `PH_END[k]+1..+15` のみかなどの細部の整合性。

## 回答形式
- **判定**: `ACCEPT` または `CHANGES_REQUESTED` を冒頭に明記。
- 指摘事項がある場合は、ファイル名・行番号・具体的な修正要件を箇条書きで簡潔に示してください。
