# Stage AT5-REAL Phase B（`experiments/at5_mac_live/`）読取専用独立 I-R（`codex-lab` 宛）

Phase A（`Stage AT5-REAL r2`, `freeze-at5-r2-real-core.txt`）が `DEV 10/10 PASS` → 完全未見 `EVAL 10/10 PASS` を突破したのち、無改変凍結コア直結の Phase B を隔離実装しました。読取専用で以下 4 点を重点監査してください（編集禁止）。

## 監査対象
1. `experiments/at5_mac_live/at5_mac_server.jl`
2. `experiments/at5_mac_live/ui/index.html`
3. `experiments/at5_mac_live/rpi_sensor_bridge_template.py`
4. `experiments/at5_mac_live/README.md`

## 重点監査観点
1. **認証凍結コア無改変・単一読込ブート**:
   - `experiments/freeze-at5-r2-real-core.txt` と `experiments/at5_r2_real_core/at5_real_core.jl` の SHA-256（`e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22`）を単一読込バイト列で照合し、まさにそのバイト列を `include_string` しているか（TOCTOU 抜け道がないか）。
   - コアへ外部採点タグや通訳結果を戻していないか。
2. **ローカル限定セキュリティ（`127.0.0.1`・CSRF・Host・Origin・16KB 上限・入力検証）**:
   - 外部インタフェースにバインドする経路がないか。
   - 全 `POST` で `Host`, `Origin`（存在時）, `X-AT5-CSRF`, 16 KB 上限、NaN/Inf/範囲外入力の拒否が抜けていないか。
   - `ui/index.html` に外部 CDN・外部送信先（`http://`/`https://` 外部 URL）がなく、`getUserMedia` の生映像・生音声が外部送信されないか。
3. **読取専用通訳・保存則・不復活・リプレイ完全一致**:
   - 一方向読取専用通訳がコア状態（重み・財布・FIFO・pending・slot 等）を一切書き換えないか。
   - `phenomenal_claim = :not_certified` 固定が維持されているか。
   - 死亡個体の途中復活がなく、明示的別試行 `/api/reset` のみで初期化されるか。
   - `--mode replay` が録画 JSONL から凍結コアを再実行し逐歩 `act / state_hash / E_body` 一致と保存誤差 `0` を厳密検証しているか。
4. **Raspberry Pi テンプレート＆主張範囲の誠実さ**:
   - `rpi_sensor_bridge_template.py` が Python 標準ライブラリのみで動作し、`POST /api/step_multi`（`project_to_core_input`）経由で任意 $(M \ge 2, d_m \ge 2)$ を渡せるか。
   - `README.md` に「Phase B は実演・リプレイ検証であり認証ではない」「Mac〜Pi 異機種ビット一致と効果器作用は実機未検証」「`phenomenal_claim = :not_certified`」「用語：運用中の重み更新（連続学習）」が誠実に書かれているか。

読取専用監査のうえ、日本語で簡潔に回答し、末尾に `VERDICT: ACCEPT` または `VERDICT: CHANGES_REQUESTED` を明記してください。
