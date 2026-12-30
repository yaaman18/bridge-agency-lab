# Stage AT5-REAL Phase B I-R Round 1 指摘 5 点の最小修正依頼（`claude-lab`）

`codex-lab` 独立読取専用 I-R（`.codex-turns/20261230-084706-medium.jsonl.last`）で以下 5 点の指摘を受けました。`experiments/at5_mac_live/` 配下のみを最小修正してください（既存凍結・`at5_r2_real_core/`・`~/bridge-protocol/` には一切触れないこと）。

## 修正 5 点
1. **P2.1 (`at5_mac_server.jl` `as_int`)**:
   - `as_int(v, name, lo, hi)` で `Int(v)` へ変換する前に、`v isa Integer` か `v isa AbstractFloat && isfinite(v) && isinteger(v) && Float64(lo) <= v <= Float64(hi)` を検査し、巨大値（例 `dt_ms = 1e30`）でも `InexactError` (500) にせず必ず `400 Bad Request` を返すようにすること。
   - `--mode verify` に `dt_ms = 1e30 -> 400` の試験を追加すること。
2. **P3.1 (`at5_mac_server.jl` `replay_lines`)**:
   - `replay_lines` で、① 外側の `"t"` が期待歩数 `step_idx`（および `ci` の `t`）と厳密一致すること、② `env_stress` と `storm_ratio` の可読値がそれぞれ `env_stress_bits` / `storm_ratio_bits` を復元した `Float64` と一致（ビット一致 `===`、または数値一致確認済み上で厳密照合：JSON 出力が丸めない `Float64` 表現なので `Float64(val) === bits_val` 等で厳密検証）することを確認し、不一致なら `REPLAY: FAIL` とすること（あわせて `x1 / x2` の可読値と `x1_bits / x2_bits` の整合も確認してよい）。
   - `--mode verify` に `env_stress` 可読値単独改変・`storm_ratio` 可読値単独改変・外側 `t` 単独改変の 3 種の改竄がすべて `replay` で拒否される試験を追加すること。
3. **P4 (`README.md` および `rpi_sensor_bridge_template.py` コメント)**:
   - 「任意 $(M, d_m)$」の曖昧表現を、実際の実装上限に合わせて「`2 <= M <= 16`, `2 <= d_m <= 64`, 1 リクエスト JSON 本文 `<= 16 KiB`（コア `project_to_core_input` 自体は任意 $M \ge 2, d_m \ge 2$ を受け取るが、ローカル HTTP ブリッジでは DoS 防止のため上記上限を課す）」と正確に明記すること。
4. **P4.1 (`rpi_sensor_bridge_template.py`)**:
   - `urllib.request.urlopen` の代わりに、環境プロキシ無効 (`urllib.request.ProxyHandler({})`) かつ HTTP リダイレクト全面拒否（カスタム `NoRedirect(urllib.request.HTTPRedirectHandler)` で `redirect_request` が例外を送出）の専用 `opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())` を使い、ローカル限定 (`127.0.0.1` / `localhost`) 以外への迂回経路を完全に塞ぐこと。
5. **P4.2 (`README.md`)**:
   - 「Phase B は実演・リプレイ検証であり Phase A のような認証対象ではないこと」「運動効果器による外界作用は Raspberry Pi 実機接続まで未検証であること」を明記すること。

## 完了条件
- `julia experiments/at5_mac_live/at5_mac_server.jl --mode verify` が新試験込みで `VERIFY: PASS` すること。
- `python3 experiments/at5_mac_live/rpi_sensor_bridge_template.py --dry-run --steps 5` が正常終了すること。
- `shasum -a 256 -c experiments/freeze-at5-r2-real-core.txt` が `4/4 OK` であること。
