# I-R Round 1 修正指示書: Stage AT4 (`experiments/at4_efe_continual/`)

`codex-lab` 独立 I-R Round 1（`CHANGES_REQUESTED`、ログ `discussion/.codex-turns/20261229-124304-high.jsonl`）の全 6 指摘（P1〜P6）に対応するため、`experiments/at4_efe_continual/` 配下のみ修正せよ。
**厳守**: `at4_core.jl` の中核物理・保存・単一核・学習ロジックは P7 `accept` 済みのため原則非変更（必要最小限のヘルパー追加のみ）、既存 31 凍結および `~/bridge-protocol/` は完全非変更、正規帯 `73165xxx` は一切実行禁止。

## 必須修正 6 件（P1〜P6 すべて対応）

1. **P1（G3 の全シード分母ゼロ明示検査＋複数シード反例ユニット試験）**:
   - `run_at4.jl` の `gates(R; ...)` において、G3 の分母ゼロを保守値で平均に混ぜるだけでなく、以下を明示必須条件（1 シードでも分母ゼロなら即 `FAIL`）として AND 結合せよ：
     - `G3.1`: `all(x -> x.n_sw > 0 && x.n_cm > 0, a) && (psw - pcm >= 0.02) && (pcm <= 0.03)`
     - `G3.2`: `all(x -> x.n_can_probe > 0, a) && all(x -> x.n_can_probe > 0, R[:CURIOSITY_ERR]) && (cmean(tv, a, 1.0) <= 0.01) && (cmean(tv, R[:CURIOSITY_ERR], 0.0) >= 0.30)`
     - `G3.3`: `all(x -> x.n_lo > 0 && x.n_hi > 0, a) && all(x -> x.n_lo > 0, R[:Q_LINEAR_PLUS_I]) && (slo - cmean(s_hi, a, 1.0) >= 0.50) && (slo - cmean(s_lo, R[:Q_LINEAR_PLUS_I], 1.0) >= 0.50)`
   - `U7` に「72 件（または複数件）中 1 件だけ `n_cm == 0`（他 71 件は `p_cm == 0`）の反例集合で G3.1 が確実に `FAIL` になること」等の複数シード反例ユニット試験を追加せよ（G3.1 / G3.2 / G3.3 すべて）。
   - `README.md` R12 の記述も P1 と整合させよ。

2. **P2（`cal_done.stamp` による CAL 完了＋凍結ハッシュ＋$\rho^*$ 結合、および `dev_pass.stamp` への $\rho^*$ 固定照合）**:
   - `--mode cal` では `SPLIT` 9 点掃引＋感度 9 点開示＋補助診断 2 群開示の **全完了後** に `out/cal_done.stamp` を書き出せ（中身：`CAL_DONE\nrho_star <rho>\nfreeze-at4-efe-continual.txt <freeze_sha256>\n`）。`out/cal_rho_star.txt` も併記するか `cal_done.stamp` 完了後にのみ成立させること（途中の異常終了で `DEV` が進めないようにする）。
   - `--mode dev` は `out/cal_done.stamp` の存在と凍結ハッシュ一致および `rho_star` の読込・検証を必須とせよ（`cal_rho_star.txt` がある場合は同値も照合）。
   - `dev_pass.stamp`（`pass_body`）に **`rho_star <rho>`** を含め、`--mode eval` では `at4_core.jl`・`run_at4.jl`・`freeze-at4-efe-continual.txt` の 3 つの SHA-256 に加えて **`cal_done.stamp` と `dev_pass.stamp` の `rho_star` 完全一致** を必須照合せよ（`DEV` 後に $\rho$ を別値へ書き換えたら `eval_guard` が確実に拒否することを `U8` でユニット試験せよ）。

3. **P3 & P5（G1.4・予測 P3/P4 の本走全 72 シード検査＋嵐実負荷 `c_base = 160` & 高負荷 `c_base = 460` 双方検査）**:
   - 仕様 `S-AT4-EFE-CONTINUAL.md` §5 G1.4（更新済み）に従い、`DEV` / `EVAL` 本走の全 72 シードの `Streams`（各シードの `laws`）それぞれについて、以下の関数 `band_g14(band_streams)` を実行せよ：
     - **Codex P1 直接対照（P3）**: 各シードの `canon_agent(:AT4_EFE / :Q_LINEAR_PLUS_I, st, 1, st.laws[1])`（嵐実状況：A 既習・B 未習）および `canon_agent(..., 2, st.laws[2])`（B 既習）の双方で、同一信念 `q = (0.01, 0.98, 0.01)`, `x0 = 1, r = 1` に対し **`c_base = 160`（嵐時実負荷）と `c_base = 460`（高負荷）の両方** で `E = 1,100 -> (SAFE_ACT, ACT)`・`E = 10,000 -> (ACT, ACT)` が成立すること（全 72 シードすべて成立で PASS）。`U4` では `x0 = 1..6` の併記開示も `c_base = 160, 460` 双方で出力せよ。
     - **Claude 8 情報利得比（P4）**: 各シードの `canon_agent(:AT4_EFE, st, 1, st.laws[1])` で `info_ratio(ag, (0.50, 0.25, 0.25))` を計算し、G1.4 は **全 72 シード最大 `< 0.50`**、事前予測 P4 は **全 72 シード平均が `0.34 <= mean <= 0.40`** で判定し、`(min, mean, max)` をログへ出力せよ。
   - `predictions.md` の P3・P4 の表および `README.md` R10 を上記集約規則（全 72 シード・`c_base ∈ {160, 460}`・P4 は全 72 シード平均）に完全一致させよ。

4. **P4（仕様 §2.3 訂正との整合確認）**:
   - 仕様 `S-AT4-EFE-CONTINUAL.md` §2.3 の Risk 記述を単一核 `act_outcome`（観測後 `q_post`・事後 `argmax`）へ訂正済み。`README.md` R3・`predictions.md` に矛盾が残っていないか確認し整合させよ。

5. **P6（`U8` に既存 31 件マニフェスト自体の基準 SHA-256 照合を追加）**:
   - `run_at4.jl` の `LEGACY_FREEZES` に以下の基準 SHA-256（各 `experiments/freeze-*.txt` ファイル自体の SHA-256）を 31 件すべて埋め込み、`U8` で「各マニフェスト自身の `digest(path) == expected_sha256`」と「`shasum -a 256 -c` 全 161/161 OK」の**両方**を検証せよ：
     ```
     freeze-ubm-0a.txt               caf3f73643706790fc8dfa35676186d9c9f97c63ddd75d2f706375d37930dc12
     freeze-ubm-0b.txt               8cf95a10794d78b04e2e35e5426959e9c20d9eea2baa1389324b50b315b055c0
     freeze-ubm-1a.txt               12a4686984321635ee7e263fbf3c0a8acfd89002aaf0dbc63307a4f557f92318
     freeze-ubm-1a-r2.txt            20d1daa3ef330025d3c2dde6b3d92e9acac9d2aef1dfdf6de2e6c8bea04bfd7b
     freeze-ubm-1a-r3.txt            0ff02a6faee86c62a2d4ed9b94370d61e36af99a69e460d633e2eeb2919a7cf5
     freeze-ubm-1b.txt               16c5e1bbc9aa82ba08cdceeeafb2e6bfbd12435400bfe4deed49e61cf7d45192
     freeze-ubm-2.txt                c0f6b5a3cfaed5bcdb96ec21838b3aaf91e3c8b1818ae2ba94d6a03955a89bf8
     freeze-ubm-2r2.txt              2605cb4f827b5c86218cf6f601e7bac549174a260f6993de14b3b84bbd2731b4
     freeze-ubm-3-dev.txt            6a5167b2ab504bcb848d3be7b8fa820b74ecb22546bea594d8a0688de98196a0
     freeze-ubm-4-dev.txt            d4618a6dadd1163f786461be756ac9bfad75441dcfa14a86cc0134ac0921d7e0
     freeze-ubm-4r2-dev.txt          47de5cc1137f191b75af13023cd6081c146bd5e002004069506b6208f190222f
     freeze-ubm-4r3-dev.txt          598ff2be4d2795f6b4d814700e3d410dca68262768ed37296293817f375ebf27
     freeze-ubm-4r3-eval.txt         771ac66c8c4069f648fb2b00c534d63dd5b3b1e33a0df894ace67bbd4a3e317d
     freeze-aue-u1.txt               05081e7be48892d5e84400442e4a79327cb5a93f44186d8cdb89b013bc1be7e1
     freeze-aue-u1r2.txt             3f416d3d2b30b0f914295dff6e4f3175bbe36a3c3984ce2abe457187b834b31e
     freeze-aue-u1v2.txt             b983ece2e3f64b198df8a6a28ef8ec4e5882defcd50afab4a7f8c650af2585dd
     freeze-aue-u1v3.txt             2a7bf6778d9684ee04870f5ce88e65580b7482184708c4b78a5cc886cbdde0d8
     freeze-aue-u1v3r2.txt           2138a9b99cd5eb7fa2fa94e2d6cd5716ab32f64c75eabc2b3348275a7541bfc3
     freeze-aue-u1v4.txt             7dc8c8eeb4aad970fa6679418429ceeb06e339374c5b53a6e01991748943c480
     freeze-at1-pre.txt              d9b7e67db7c44e8f7d008cf674d8fcc029c869a74d62093fdcbb88862418de03
     freeze-at1-pre-r2.txt           0f112ec3686fce650d6d5330d5e18fe2842def013a559d17e828e85430657218
     freeze-at1-single-wallet.txt    bf2a9a19b0c77fdb8f1d3747e2d92f071a93482c2403cb1f95e83407551c3e71
     freeze-at1-r2-single-wallet.txt f21b5025b035d75bc9a90a2c0b2d12d60e66deea7451e5ae06cf6e2bd3a14ce6
     freeze-at2-pre-cpc.txt          49b0d989f2e315e027984bd46594a6534be4b95759b9fcbf5d0633cf4f839726
     freeze-at2-single-wallet.txt    220df780df100ffd0814ae0418974218d8270bf2fec04bfd282841414b901f25
     freeze-at2-r2-single-wallet.txt 96786316599a53afa841d0b59e554aeb0cca59acdb9ee1524a8ba38dd5548b6a
     freeze-at3-pre-nonopt.txt       14155aa9f3b4cb2b2c3d3b9210836a1825fb81d62d657d0b2725463c628d79c0
     freeze-at3-pre-r2-nonopt.txt    d6aa3c580af2bd97c0e2f139a32183ab390cc355023e37d89b4df60f22168c05
     freeze-at3-single-wallet.txt    077d9fd80afef663bff2917e0d5932186e7ae548626cd0fe1972b6dd618291ac
     freeze-at3b-continual-trace.txt 51c38e8fae54a325ecbc40ff09ae390ae20b07e1039854806ef1db6d4f840a97
     freeze-at3b-r2-continual-trace.txt 758c82c80d8ec9f8fdc6d6216fd0710510c0efd5d11fb77fdc3c86e495c85e6f
     ```

## 完了条件
- 修正後、`julia experiments/at4_efe_continual/run_at4.jl --mode unit` を実行し、新設テストを含め全件 PASS（`UNIT: PASS`）を確認すること（正規予約帯 `73165xxx` は一切実行しないこと）。
- 変更点と unit 結果を簡潔に報告せよ。
