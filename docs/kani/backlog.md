# Backlog

Items the owner has asked for that are queued behind the current work.

## Next sprint (after the step-flow build and the release)

### Portfolio charts on the Dashboard or in Reports (owner, 2026-12-30)

Design each one in Stitch first (project `486838724538681405`, design system "Nordic Ledger v2") and show the owner before building.

1. **Concentration by customer.** How much of the money lent out sits with each borrower: e.g. the top borrowers' share of the total outstanding principal.
2. **New loans by month.** The count, and the amount disbursed, of loans created each month (new loans, onboarded and rollovers counted separately or labelled).
3. **Rate of return per ₹100.** Across both loan types (upfront interest and interest per period), the average return on every ₹100 lent. Define the measure with the owner (e.g. interest earned ÷ average principal out, per year), and reuse the domain replay; never stored figures.
4. **New customers by month.** Borrowers added each month.

Constraints carried from CLAUDE.md:
- computed on the device from the cached snapshot (no `count()` / `sum()` queries);
- `fl_chart` rules: single y-axis, tabular labels, tooltip on tap, a semantics summary for every chart, and no unlabelled amber / terracotta neighbours;
- the Vault and money figures are owner only.
