# Implemented Hanafi cash rules

| Rule | Behavior in Sure | Supplied research |
| --- | --- | --- |
| Cash and ownership | Exact dated closing cash is multiplied by the confirmed beneficial share. Confirmed attributable entrusted and remaining prohibited funds are removed once. Unapproved exclusions require review. | [Cash and bank accounts](research/zakat_hanafi_en.md#1-cash--bank-accounts) |
| Lunar Hawl | The calculator checks a confirmed 354- or 355-day lunar period, personal eligibility, continuity and separate endpoints. A confirmed interruption through complete depletion ends eligibility for that period. A temporary dip alone preserves an otherwise eligible Hawl. | [Nisab and Hawl](research/zakat_hanafi_en.md#2-nisab--hawl) |
| Monetary threshold and rate | Each endpoint uses 595 grams of pure silver and a positive exact-date quote with a source and currency. Exact-date stored FX converts cross-currency amounts. Equality meets Nisab. The rate is exactly 2.5% of the qualifying net base. Currency precision and half-up rounding apply at display. | [Nisab and Hawl](research/zakat_hanafi_en.md#2-nisab--hawl) |
| Asset purpose | Confirmed personal-use, rental, and operating assets in supported source types are excluded from asset value. Retained rent and other income are already in their cash balances. | [Properties and vehicles](research/zakat_hanafi_en.md#4-properties--vehicles), [Newly acquired wealth](research/zakat_hanafi_en.md#5-newly-acquired-wealth-new-income) |
| Debts | The calculator can deduct substantiated, dated, already-attributable qualifying principal under a matching approved policy. One Sure liability account represents one candidate obligation. A positive native liability total remains in review until a reliable dated principal source can substantiate the deduction. | [Debts and loans](research/zakat_hanafi_en.md#6-debts--loans-liabilities--receivables) |

## Active policy and limits

The production preview uses the team-approved `hanafi-monetary-v1` policy. Save dated settings for both endpoints under this policy and confirm that the wealth inventory is complete and no unresolved essential-needs exclusion affects it. Money allocated to a Sure goal remains part of cash. An unresolved material liability or essential-needs question keeps the assessment in review. [Team decision](to-be/DECISIONS.md#hanafi-monetary-v1-team-approval)

Unsupported holdings, crypto, trade assets, receivables, crops and livestock remain in review. Investment cash needs credible separation and source evidence. Dates with missing history, uncertain source conversion or incomplete confirmations stay in review. After confirmed complete depletion, enter a new Hawl start when eligible wealth reaches Nisab again and confirm its lunar anniversary. The preview uses user-confirmed dates and continuity. [Hanafi research](research/zakat_hanafi_en.md)
