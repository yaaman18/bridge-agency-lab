# I-AT5-REAL 凍結前 r1.1 差分修正依頼（`claude-lab` 宛て、正規帯 `73167xxx` 非接触厳守）

r1.0 実装での `SPLIT_WALLET` 相互融通バグ発見、素晴らしい報告でした。
まだ未凍結・正規帯 `73167xxx` 完全未接触の段階ですので、仕様を確定版 **`discussion/specs/S-AT5-REAL-EMBODIED-CORE.md` (r1.1)** へ修正しました。以下の 4 点差分を `experiments/at5_real_core/{at5_real_core.jl, run_at5_real.jl, predictions.md}` へ反映してください：

1. **相互融通禁止 `SPLIT_WALLET`（仕様 §1.2 ①・③・④・⑦）**:
   - `choose_action_real`: `a.split` 時に `att1 && a.E_info < cost` だけでなく `act == ACT_A2 && a.E_act < cost` も禁止。
   - 危機ショック①：`di = min(a.E_info, round(Int64, Float64(a.E_info) * storm_ratio))`; `da = sd - di`; `if da > a.E_act; da = a.E_act; di = sd - da; end`; `a.E_info -= di; a.E_act -= da`、`E_body <= 0 || (a.split && a.E_act <= 0)` で死亡。
   - 行動費④：`a.split` 時は `att1` なら `E_info` のみから、それ以外は `E_act` のみから支払（`E_info` から借用しない！）。`E_body <= 0 || (a.split && a.E_act <= 0)` で死亡。
   - 補充・誤答罰⑦：`a.split` 時は `sup` を `add_i = round(Int64, Float64(sup)*(rho/100.0))` と `sup - add_i` へ配分、`pen` は `E_act` のみから控除（`dp = min(a.E_act, pen); a.E_act -= dp; a.E_body -= dp; a.E_diss += dp`）、`alive = (a.split ? (a.E_act > 0 && a.E_body > 0) : (a.E_body > 0))`。
   - ペア勝敗・中央残高評価の有効終端残高は全群とも `alive ? E_body : Int64(0)` とする（死亡個体の `E_info` 死蔵残高を生存残高として数えない）。
2. **長期夜間省エネ危機期 `Ph3`（仕様 §3.1・§3.3）**:
   - `T = 1040`、`Ph3 (401..640)`: `t=401` で `storm_ratio = 0.62`, `stress = 1.5, p_sil = 0.30, p_tv = 0.22`、`Ph4 (641..800)`（G3.2 窓 `646 <= t <= 800`）、`Ph5 (801..1040)`（G3.3 起因 `t >= 805`）。
3. **`U1` 相互融通禁止エッジケース追加 ＆ `U6` 生存中ステップ限定計測**:
   - `U1`: `SPLIT_WALLET` で `E_act` 枯渇時に `E_info > 0` でも借用せず死亡確定し、`E_env + E_body + E_diss == TOTAL_E && E_info + E_act == E_body && E_act == 0` となることを明示検証。
   - `U6`: 生存中ステップ（`a.alive == true`）のみを 1,000 歩以上計測して最悪 1 歩 `<= 2.0 ms` を検証。
4. **`predictions.md` の更新**:
   - r1.1（相互融通禁止 `SPLIT_WALLET`＋長期夜間危機期 `Ph3`）に基づく仮帯 `701801..32` 探索結果の開示と、正規未見帯 `N=72` に対する事前予測 P1〜P18（`AT5_DEV_PASS` 予測および反証条件）を更新すること。

## 完了条件
- `julia experiments/at5_real_core/run_at5_real.jl --mode unit` が全チェック PASS すること（**`cal / dev / eval` は絶対に実行しない**）。
- 既存 33 正規凍結・`~/bridge-protocol/` に一切変更がないこと。
