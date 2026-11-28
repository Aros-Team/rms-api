# Product Overview

> Reconstructed from the code and the existing docs on 2026-11-28. Facts come
> from `src/`; intent comes from the user.

RMS API is the backend of a restaurant management system ("RMS") for a
single-venue operation in Colombia. It serves the operational staff (waiters,
cashiers, kitchen and bar preparation), the administrators and the owner, and it
is consumed by the RMS frontend over JSON/HTTP and WebSocket.

## What it does

- **Floor and tables**: areas, tables, an editable floor layout with table
  placements, and an operational map for waiters.
- **Catalog and products**: categories, option groups, product options,
  products with prices, images, recipes and preparation areas.
- **Orders**: take, prepare (per area), mark ready, deliver, cancel; per-line
  preparation timing; totals with options and required workers.
- **Inventory and purchasing**: supplies, supply variants, recipes and stock,
  inventory transfers, purchase orders and suppliers.
- **People**: users and workers, areas and area activities, job titles, salary
  history, schedules and shift assignments, time logs (clock in/out), payroll
  periods, events and settlements.
- **Money operations**: cash shifts, payments and tenders, cash movements.
- **Business insight**: analytics rollups, prime cost, menu engineering,
  cohort reports and system alerts.
- **Platform**: JWT auth with 2FA, password reset/setup, JWKS, system
  configuration groups, notifications, audit log, image uploads and demo seed
  data.

## Who uses it

| Actor | Needs |
| ----- | ----- |
| Waiter | floor map, take orders, deliver ready orders |
| Cashier | cash shifts, payments, tables |
| Kitchen / bar | preparation board scoped to its area |
| Admin / manager | catalog, workers, schedules, payroll, suppliers |
| Owner | costs, analytics, alerts, monthly closing |

## Non-goals (current scope)

- Multi-venue or multi-currency (single currency: COP; `Money` is ready for
  more).
- Customer-facing ordering or delivery apps.
- Native mobile clients (the frontend is a web app).

## Open questions

- Which story comes after the pending cost-accounting plans (01–05)?
- Should the public JWKS endpoint be advertised to third-party clients?
