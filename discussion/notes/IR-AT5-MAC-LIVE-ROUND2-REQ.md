# Stage AT5-REAL Phase B 独立読取専用 I-R Round 2（`codex-lab` 宛）

Round 1 の 5 指摘（P2.1・P3.1・P4・P4.1・P4.2）を修正しました。以下箇所のみご確認のうえ、最終判定をお願いします（読取専用・編集禁止）。

## 修正内容と確認箇所
1. **P2.1 (`as_int` の巨大値 400 処理)**:
   - `experiments/at5_mac_live/at5_mac_server.jl:284-296`：`Int(x)` 変換前に整数/有限浮動小数・範囲検査を実施し `BadRequest (400)` を送出。
   - `experiments/at5_mac_live/at5_mac_server.jl:739-740`：verify に `V3g2 huge dt_ms = 1e30 -> 400` 追加。
2. **P3.1 (`replay_lines` の 3 項目照合と単独改変拒否)**:
   - `experiments/at5_mac_live/at5_mac_server.jl:480-495`：外側 `r["t"] == n + 1`、`env_stress`・`storm_ratio` の可読値と `*_bits` の `===` 一致を照合。
   - `experiments/at5_mac_live/at5_mac_server.jl:829-836`：verify に `V5c`（`env_stress text` / `storm_ratio text` / `outer t` の各単独改変拒否 3 件）を追加。
3. **P4 (`2 <= M <= 16, 2 <= d_m <= 64, JSON <= 16 KiB` 明記)**:
   - `experiments/at5_mac_live/rpi_sensor_bridge_template.py:1-15, 65-75` および `experiments/at5_mac_live/README.md`（Raspberry Pi 節）。
4. **P4.1 (`ProxyHandler({})` ＋ `NoRedirect` 専用 Opener)**:
   - `experiments/at5_mac_live/rpi_sensor_bridge_template.py:85-108`：`OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())` でプロキシ無効・リダイレクト全面拒否。
5. **P4.2 (`README.md` 主張範囲の明記)**:
   - `experiments/at5_mac_live/README.md` 冒頭および末尾に「Phase B は実演・リプレイ検証であり認証対象外」「運動効果器による外界作用は実機未検証」「異機種ビット一致は実機未検証」「`phenomenal_claim = :not_certified`」を明記。

読取専用監査のうえ、日本語で簡潔に回答し、末尾に `VERDICT: ACCEPT` または `VERDICT: CHANGES_REQUESTED` を明記してください。
