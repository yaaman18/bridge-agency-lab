# I-AT5-REAL 独立 I-R Round 2 残存 P3（1 点のみ）修正依頼（`claude-lab` 宛て）

`codex-lab` I-R Round 2 で P2・P4・P6・P7・P8・P9 はすべて `accept` となりました。残る P3 1 点のみを修正してください（`at5_real_core.jl`・`predictions.md` 非変更、`cal/dev/eval` 実行禁止）：

- **P3 修正内容（`experiments/at5_real_core/run_at5_real.jl`）**:
  - Julia が `run_at5_real.jl` を直接読んだ後に `read(@__FILE__)` で再読込する TOCTOU を排除するため、`--mode cal | dev | eval` 実行時は「外部ブート処理がランナーの単一読込バイト列 `raw` から `AT5_BOOT_RUNNER_SHA = bytes2hex(sha256(raw))` を `Main` に定数設定したうえで `include_string(Main, String(copy(raw)), runner_path)` で起動したこと」を必須条件とする：
    - `const RUNNER_BOOT_SHA = isdefined(Main, :AT5_BOOT_RUNNER_SHA) ? String(getfield(Main, :AT5_BOOT_RUNNER_SHA)) : ""`（`@__FILE__` の再読込は一切しない！）
    - `verify_freeze()` は `isempty(RUNNER_BOOT_SHA)` なら即エラー拒否（`cal/dev/eval` の直接起動を禁止し、ファイル冒頭コメントに単一読込起動ワンライナーを明記）。
    - `verify_freeze()` はマニフェスト単一読込 `raw` のハッシュが `CORE_BOOT_SHA`（`include_string` 済みの単一読込バイト列 SHA）および `RUNNER_BOOT_SHA`（外部単一読込 `include_string` のバイト列 SHA）の両方と一致することを必須検証する。
    - `U7` の負の対照テストに「版 A の SHA を `RUNNER_BOOT_SHA` に持つ実行状態のまま、ディスク上のランナーとマニフェストを凍結版 B へ差し替えても、`verify_freeze` が必ず拒否する」検証を追加する。
  - `--mode unit` は直接起動でも実行可能とし、`U7` の負の対照および単一読込ブート実行（`julia -e 'using SHA; p="experiments/at5_real_core/run_at5_real.jl"; raw=read(p); const AT5_BOOT_RUNNER_SHA=bytes2hex(sha256(raw)); push!(ARGS,"--mode","unit"); include_string(Main, String(copy(raw)), abspath(p))'`）の双方で全チェック PASS を確認すること。
