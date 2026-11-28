# Architecture

> Reconstructed from the code on 2026-11-28.
> Product decisions only; the harness itself is described in
> `docs/harness/architecture.md`.

## Shape

A single Spring Boot application (one deployable) organised as a modular
monolith with **hexagonal layering** per bounded context.

```
            ┌──────────────────────────────┐
 Browser ──►│  REST / WebSocket (adapter)  │
            └──────────────┬───────────────┘
                           ▼
            ┌──────────────────────────────┐
            │ infrastructure/{context}      │  controllers, DTOs, JPA, security,
            │                               │  mail, images, websocket, seed
            └──────────────┬───────────────┘
                           ▼
            ┌──────────────────────────────┐
            │ application/{context}         │  use case services, bean wiring
            └──────────────┬───────────────┘
                           ▼
            ┌──────────────────────────────┐
            │ domain/{context}              │  entities, value objects, ports,
            │                               │  exceptions, Logger, Money
            └──────────────────────────────┘
                           │
                           ▼
                    MySQL 8 (Flyway)
```

The dependency arrow points inward. `domain/` has no Spring or JPA imports; the
harness enforces it.

## Bounded contexts

| Context | Responsibility |
| ------- | -------------- |
| `order` | order lifecycle: take, prepare per area, ready, deliver, cancel, totals |
| `product` | products, options, option groups, prices, recipes, prep time |
| `category` | product categories |
| `area`, `table` | service areas, tables and their status |
| `floorlayout` | floor layout document and table placements |
| `inventory` | supplies, variants, stock, movements, transfers, recipes |
| `purchase` | purchase orders, suppliers, purchase items |
| `user`, `auth`, `twofactor` | users, workers, JWT, refresh, 2FA, password flows |
| `schedule`, `payroll` | shift templates, assignments, time logs, payroll periods, events, settlements |
| `cashshift`, `payment` | cash shifts, payments, tenders, cash movements |
| `analytics` | rollups, prime cost, menu engineering, cohorts, alerts |
| `specialselection` | admin/public special selections tied to schedules |
| `systemconfig` | grouped key/value configuration |
| `notification` | user notifications and preferences |
| `image`, `email`, `device` | uploads, mail, device registration |
| `common` | `Money`, `Logger`, envelope and shared errors |

## Runtime containers

1. **API process** — Spring Boot, stateless JWT auth, scheduler jobs for
   analytics alerts and rollups (ShedLock for distributed safety).
2. **MySQL 8** — single schema, Flyway migrations `V1..V74`, no `ddl-auto`.
3. **Mail** — SMTP for password reset/setup (`compose.yml` MailHog in dev).
4. **Static uploads** — image files written under `uploads/` and served by the
   API.
5. **WebSocket** — topic-based notifications for order and alert events.

## Cross-cutting decisions

| Topic | Decision |
| ----- | -------- |
| HTTP envelope | every 2xx is `{data, meta?}` via `ApiEnvelopeAdvice`; errors are RFC 7807 |
| Money | `Money` value object; wire shape `MoneyDto {amount, currency}` |
| Auth | access + refresh JWT, `areaTypes` claim for worker scopes, 2FA login, public JWKS |
| Persistence | JPA entities only in infrastructure; mappers keep domain pure |
| Migrations | append-only Flyway files; no editing a released migration |
| Scheduling | ShedLock-backed jobs registered programmatically |
| Time | `Instant` for audit/events; business timezone from `system_configuration` |

See `docs/planning/c4/` for the diagrams and `docs/planning/adr/` for decisions.
