# D-AT6-ROUND3B-FINAL（Round 3 指摘全反映・仕様確定前最終確認）

Round 3 で `claude-lab` が `APPROVE_TO_SPEC`（P1〜P4 仕様追記条件）、`codex-lab` が `O-AT6-1..3` 全件 `accept` のうえで P1〜P5 の仕様厳密化を求めました。全指摘を以下の 6 項へ漏れなく反映します（仕様書 `S-AT6-PERSISTENT-REAL-CORE.md` r1.0 へそのまま記載）。

1. **吸収死の確定位置（`codex-lab` P1）**:
   - 毎歩の **① 嵐散逸直後・④ 行動費控除直後・⑧ 罰則控除直後** の各点で `alive = split ? (E_act > 0 && E_body > 0) : (E_body > 0)` を即確定。① または ④ で死亡した場合、その歩の ⑤ 決済・⑥ M1・⑧ 補充・学習を一切実行せず即終了（残高＝行動費かつ的中歩でも死亡・更新ゼロの単体反証試験を `U1` へ追加）。
2. **`win_all_valid`・`win_saw_m2_edge`・`FIXED_LAG_ONLY` の厳密定義（`codex-lab` P2・`claude-lab` P2）**:
   - `win_all_valid` は窓スパンの全歩で **`ci.valid[2] == true`**（M2 のみ対象）。
   - 通常群（`AT6_CORE` 等）はスパン `[win_open + 1, win_open + 8]` の全歩で `valid[2]` と `m2_edge` を監視。
   - `FIXED_LAG_ONLY` は旧 AT5 と厳密同等に `win_expire = win_open + 4`・**評価対象歩は `t == win_open + 4` の 1 歩のみ**（`τ=2` で M2 発火しても `t == win_open + 4` で有効かつ無発火なら TV 負更新される；`τ=2 発火・τ=4 無発火` の単体試験を追加）。
3. **`SPLIT_WALLET` 終端残高と `hm` 定義（`codex-lab` P3・`claude-lab` P1）**:
   - `SPLIT_WALLET` は毎歩恒等式 `E_body == E_info + E_act`（両財布合計）を保ち、`CAL / DEV / EVAL` の有効終端残高は **生存時＝両財布合計 `E_body (= E_info + E_act)`、死亡時＝`0`** に統一（`U1` で生存時恒等式および同一総残高ペアの配分非依存引分を検証）。
   - `has_mem(kind) = !(kind in (:FIXED_WEIGHT, :WAKE_BANDIT, :ALWAYS_REST))` を固定。平穏常駐試験 `U5` は `AT6_CORE (hm=true, b=2)` で `L=17,999` 生存・`18,000` 死亡、および `hm=false (b=1)` で `35,999` 生存・`36,000` 死亡の両方を検証。
4. **`FWD / REV` の波単位厳密移送と境界規則（`codex-lab` P4）**:
   - 同一シードから独立サブストリームで `Ph1 (900歩)`, `Wave A (450歩)`, `Wave B (440歩)`, `Ph4 (360歩)`, `Ph5 (600歩)` の外生列（イベント・雑音・負荷）を生成し、`FWD = [Ph1, A, B, Ph4, Ph5]`、`REV = [Ph1, B, A, Ph4, Ph5]` として**波単位で完全同一列を移送**。
   - 各波の末尾 `LAG_MAX = 8` 歩は新規構造イベントを開始しない（境界を跨ぐ遅延イベント＝ゼロ）。コア側の `win_active` は波境界を知らないためそのまま継続。`U2` で並べ戻した外生列・総収益機会・総外生負荷 $D(H)$ の完全一致を機械検証。
5. **`G3.4` 生存歩限定 TV 注目率による `FWD / REV` 対称閾値化（`codex-lab` P5・`claude-lab` F3/P4）**:
   - 死亡後の TV 歩を分母に含めると早死にで注目率が下がる抜け道を塞ぐため、`G3.4` の公式指標を **生存歩限定 TV 注目率 `tv_alive`**（`alive == true` かつ `is_tv == true` の歩を分母、`ACT_A1/ALL` を分子）へ統一。
   - `FWD / REV` 完全対称の単一閾値：**`AT6_CORE tv_alive <= 0.25` かつ `CURIOSITY_ERR tv_alive - AT6_CORE tv_alive >= +0.30`**（全歩 ITT TV 率も参考併記；死亡時刻だけで注目抑制と判定されない単体試験を追加）。
6. **その他透明開示・仮定記録（`claude-lab` P3〜P5）**:
   - 窓中に棄却された M1 立上りエッジ数・誤帰属決済率を評価側で群別集計開示（`AT6_CORE` 誤帰属決済率 `<= 5%` を監査項目として明記）。
   - `73169xxx` 帯は `grep` で消費 0 件確認済み（旧 `at5` 単体試験の拒否上限表記 `73169999` のみ）。
   - `U6 (<= 2.0 ms)` は Mac 実測（RPi は実機未検証）と明記。連続指数減衰トレースは `Stage AT6b` 変種候補（仮定 `H-AT6b-TRACE`）として記録。

上記 6 項の反映に不足・新たな反例がなければ **`VERDICT: APPROVE_TO_SPEC`**、残存ブロッカーがあれば **`VERDICT: REVISE_DRAFT`**（具体箇所のみ）を簡潔に返答してください。
