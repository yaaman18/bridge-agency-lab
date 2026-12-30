# log（2026-12-30、claude-lab、imozuru Gear 2、--no-auto-gear3）

## 実行
- frontier.py init（gear 2・論点 I1/I2/I3・枝 R1/R2/R3）
- scholar.py search ×8（openalex/arxiv/s2）→ candidates.jsonl・queries.jsonl
- fetch.py ×19 → OK 19。ただし次の2本は ID の記憶違いで**中身が別の論文**（削除はせず、分析から除外）:
  - sources/mardt-2018-vampnets.md = 実体は Peng et al. "Sim-to-Real Transfer..."（arXiv 1710.06537）
  - sources/mardt-2018-vampnets-correct.md = 実体は "Superradiant and Lasing States..."（arXiv 1710.06212）
  - 正しい VAMPnets は sources/mardt-2018-vampnets-natcomms.md（Nature Comms、DOI で取り直し）
  - sources/tian-2021-ssl-noncontrastive-dynamics.md は補遺から始まる版。本文は sources/tian-2021-ssl-dynamics-ar5iv.md
- paper_check.py check --no-open-data --check-remote ×16 → 16本とも「データ整合性: 公開データなし」、retraction_state=clear（arXiv の DataCite DOI は Crossref で 404、OpenAlex の照会だけ）。verify-topic --require-checked ok
- frontier.py record: R1 接地3（CPC は非接地）、R2 接地4、R3 接地2（VAMPnets は非接地。引用文の照合で落ちた）
- frontier.py issue I1/I2/I3 satisfied
- probe: 10件中10件が既知（既知率 1.0）、停止候補=False、保留: single_route。
  **手順の誤り**: probe 用の検索を scholar.py --log で同じ queries.jsonl に先に記録したため、既知率は汚れていて使えない。経路も1つだけ。
- 停止理由: 予算の天井（壁時計15分を超過）。飽和は未確認。
