# Stage AT6 Phase B（`experiments/at6_mac_live/`）独立読取専用 I-R 依頼

`experiments/at6_mac_live/`（4 ファイル：`at6_mac_server.jl`, `ui/index.html`, `rpi_sensor_bridge_template.py`, `README.md`）を `claude-lab` が実装し、`--mode verify`（77/77 PASS）を通過しました。
読取専用で独立 I-R を実施し、問題があれば具体的な箇所・理由を指摘、ブロッカーがなければ `VERDICT: ACCEPT`（あれば `VERDICT: CHANGES_REQUESTED`）を返してください。

## 監査対象ファイル
- `experiments/at6_mac_live/at6_mac_server.jl`
- `experiments/at6_mac_live/ui/index.html`
- `experiments/at6_mac_live/rpi_sensor_bridge_template.py`
- `experiments/at6_mac_live/README.md`

## 重点確認項目
1. **凍結コア無改変＆単一読込ブート**: `experiments/freeze-at6-persistent-core.txt` と `experiments/at6_persistent_core/at6_persistent_core.jl`（SHA-256 `c5badf2fe1eb55d6bce691df6006a71894ff174196473ec683d90c5a901d6fbc`）を単一 `read` で三者照合し、そのバイト列をそのまま `include_string` しているか。コアへの呼び出しは公開 API だけか。既存凍結・`at6_persistent_core/` が 1 バイトも変更されていないか。
2. **セキュリティ境界**: `127.0.0.1` 限定バインド、全要求 `Host` 検査、全 `POST` の `Origin` / `X-AT6-CSRF`（`GET /` の `<meta name="at6-csrf">` のみ、`/api/status` 非露出）/ `<= 16 KiB` / JSON・範囲検査（拒否時に歩を進めない）、CSP（`default-src 'none'`、応答ごと nonce、`connect-src 'self'`、`frame-ancestors 'none'`）、外部 CDN・外部 URL ゼロ、Python ブリッジのプロキシ無効・リダイレクト全面拒否・127.0.0.1/localhost 限定。
3. **AT6 固有の誠実性（仕様 `S-AT6-PERSISTENT-REAL-CORE.md` §3）**:
   - 既定レート `1 Hz`（`dt_ms = 1000`）。
   - 宿主停止スリープ偽装なし（毎歩厳密に 1 歩進める）。
   - `any_win_active == true` の間にクロック間引き・低速化を保留するガードが JS/API で破綻・抜け穴なく実装されているか（例：停止ボタンやリセット、レート変更との整合、フェッチ競合）。
   - 一方向読取専用通訳の非干渉（生成前後の `state_hash` ビット一致）と `phenomenal_claim = :not_certified` 固定。
4. **録画・リプレイ・検証の厳密さ**: `--mode replay` が全群・全歩で `act / alive / state_hash / E_env / E_body / E_diss / E_info / E_act` ビット一致・保存誤差 0・非負・不復活を検査しているか、`--mode verify` が `recordings/` を汚さず意味のある反証検査になっているか。
5. **未検証境界の誠実記載**: `README.md` に Phase B は認証対象外・Mac〜RPi 異機種ビット一致未検証・効果器未検証・5 時間実時間常駐未実測が明記されているか。
