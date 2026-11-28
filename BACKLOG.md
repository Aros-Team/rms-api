# Backlog

> User stories live here. They are written by the user and are deliberately
> coarse: a want, the value behind it and what is already known.
>
> The orchestrator derives activities and tasks from a story **only after it is
> selected**. Do not turn this file into a specification.

## Status legend

| Status | Meaning |
| ------ | ------- |
| `pending` | Not selected. No activities exist for it. |
| `active` | The only story being worked on. Activities are derived. |
| `awaiting-approval` | Work is finished and waiting for the user's verdict. |
| `done` | User-approved and closed. |
| `dropped` | Deliberately discarded; keep it for context. |

Exactly one story may be `active` and one may be `awaiting-approval`.

---

## US-001 — Insumo (raw material) management

- status: pending
- value: the kitchen and purchasing staff need a single, trustworthy list of raw materials with weighted-average cost, so recipe costs stop drifting.
- acceptance:
  - supplies and their variants carry a weighted average unit cost computed from purchases and manual adjustments
  - stock movements (in, out, adjustment) are recorded and reconcile with the current stock
  - invalid adjustments (negative stock below zero, unknown variant) fail with a 400/422 problem detail
- open questions:
  - should the weighted average be recalculated on every purchase or nightly?
  - which roles may perform a manual adjustment?
- plan: `docs/plans/01-insumo-management.md`

## US-002 — Purchase invoice preview and confirm

- status: pending
- value: purchases arrive as bulk invoices; the admin needs to review what the system matched before committing stock and costs.
- acceptance:
  - uploading or pasting an invoice produces a preview session with resolved and unresolved lines
  - confirming moves stock and cost exactly once, even on retry with the same Idempotency-Key
  - an expired or cancelled session cannot be confirmed
- open questions:
  - which invoice formats must be parsed in the first version?
  - who can cancel a session?
- plan: `docs/plans/02-purchase-invoice-preview-confirm.md`

## US-003 — Monthly fixed costs

- status: pending
- value: the owner needs the month's operating expenses recorded so the dish cost includes fixed costs per dish.
- acceptance:
  - fixed costs are registered per month with a total and a breakdown
  - duplicate months are rejected or merged predictably
  - every money mutation writes an audit log entry
- open questions:
  - is the fixed-cost total entered manually or summed from categories?
- plan: `docs/plans/03-fixed-costs.md`

## US-004 — Dish cost calculation

- status: pending
- value: the owner needs to know the real cost of each dish (materials + labor + fixed share) to price the menu.
- acceptance:
  - `GET /products/{id}/cost?year=&month=` returns materials, labor, fixed share and total
  - dish counts use the configured status filter and the business timezone
  - prep minutes are clamped and validated
- open questions:
  - labor per area or a single global hourly rate in v1?
- plan: `docs/plans/04-dish-cost-calculation.md`

## US-005 — Monthly closing snapshot

- status: pending
- value: financial history must be immutable; last month's dish costs cannot change when this month's prices change.
- acceptance:
  - a scheduled job snapshots every dish cost once per month
  - snapshots are immutable (DB triggers + integrity hash)
  - an admin can replay a missed period idempotently
- open questions:
  - retention window for snapshots?
- plan: `docs/plans/05-monthly-closing.md`

## US-006 — Documentation and structure baseline

- status: pending
- value: the legacy code should meet the same documentation and layering rules as new code, without freezing delivery.
- acceptance:
  - `docs/harness/bigdecimal-baseline.txt` and `docs/harness/test-header-baseline.txt` shrink to empty
  - every public symbol in migrated files has Javadoc
  - `./gradlew dokkaHtml` runs clean on the migrated packages
- open questions:
  - which contexts are migrated first?

---

## How to add a story

1. Append a `## US-00N — Title` section.
2. Fill `status`, `value`, `acceptance` and `open questions`.
3. Keep acceptance observable, not an implementation plan.
4. Do not write activities or tasks here.

## Rules

- The user owns this file. The orchestrator changes only `status`, with the
  user's agreement.
- Sparse stories are valid. `open questions` is where ambiguity lives.
- A story is `done` only after the user approves it; the harness records the
  approval, not the agent.
