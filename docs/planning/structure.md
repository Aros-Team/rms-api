# Structure

> Reconstructed from the tree on 2026-11-28.

## Top level

```
.
├── src/main/java/aros/services/rms/
│   ├── App.java                 Spring Boot entry point
│   ├── core/{context}/          domain <- application <- infraestructure
│   ├── config/                  security, OpenAPI, websocket, beans
│   ├── seed/                    deterministic demo data (SeedRunner, SeedVerifier)
│   └── infraestructure/         shared adapters (websocket, audit, common)
├── src/main/resources/
│   ├── application.yml          configuration
│   └── db/migration/V*.sql      Flyway, append-only
├── src/test/java/               mirrors main; every *Test.java has a Javadoc header
├── docs/planning/               foundation
├── docs/harness/                harness contract
├── docs/domains/                per-domain reference
├── docs/contracts/              envelope, pagination, analytics
├── docs/plans/                  implementation plans for pending stories
├── BACKLOG.md                   user stories
├── scripts/                     harness engine, logic, self-test, bootstrap
└── .harness/                    stage (tracked) + runtime state (ignored)
```

## Context layout

```
core/{context}/
├── domain/
│   ├── model/        entities, value objects
│   ├── exception/    domain exceptions
│   └── port/
│       ├── in/       use case interfaces
│       └── out/      repository ports
├── application/
│   ├── service/      use-case implementations
│   └── config/       Spring bean wiring
└── infraestructure/{context}/
    ├── api/          controllers, DTOs, mappers
    └── persistence/  entities, JpaRepositories, adapters
```

`infraestructure` (with the extra "e") is the project's spelling; keep it for
new packages.

## Rules

- New code goes in the context that owns the behavior, not in `common/`.
- `common/` holds only cross-cutting primitives: `money`, `logger`, envelope.
- Migrations are sequential and append-only: `V75__...sql` is the next number.
- Tests mirror the main package; no `src/test` package for another context.

See `docs/harness/structure.md` for the enforced tree rules.
