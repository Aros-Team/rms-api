# Structure

> Where code lives and which tree rules the harness enforces.

## Repository tree

```
.
├── AGENTS.md                     agent entry point
├── BACKLOG.md                    user stories
├── activities.json               plan of the selected story (ignored)
├── .harness/                     stage, schedule, claims, approvals (ignored)
├── docs/
│   ├── planning/                 foundation: overview, architecture, stack, structure, contracts
│   │   ├── adr/                  decisions
│   │   ├── c4/                   context, container, component diagrams
│   │   └── sequences/            flows
│   ├── harness/                  how the harness works
│   │   └── activities.schema.json  JSON Schema for activities.json
│   ├── domains/                  per-domain API/behaviour reference
│   ├── contracts/                envelope, pagination, analytics contracts
│   └── plans/                    implementation plans for pending stories
├── progress/                     current.md (ignored) + history.md
├── scripts/                      harness.sh, harness-lib.sh, specs, bootstrap
├── src/
│   ├── main/java/aros/services/rms/
│   │   ├── core/{context}/       domain, application, infraestructure
│   │   ├── config/               Spring configuration
│   │   ├── seed/                 demo data
│   │   └── App.java
│   ├── main/resources/
│   │   ├── db/migration/         Flyway V1..V74
│   │   ├── db/catalog/           catalog seed SQL
│   │   └── application*.yml
│   └── test/java/                mirrors main; *Test.java
├── build.gradle                  Java 21, Spring Boot 4, Spotless, Checkstyle, Dokka
├── Taskfile.yml                  human convenience commands
└── compose.yml / Dockerfile      local DB+mail / production image
```

## Rules enforced by `structure`

1. Required directories: `src/main/java`, `src/test/java`, `docs/planning`,
   `docs/harness`, `scripts`.
2. `domain/` never imports `org.springframework.*` or `jakarta.persistence.*`.
3. No `java.math.BigDecimal` import in `domain/` outside `common/money/`, except
   the legacy files listed in `docs/harness/bigdecimal-baseline.txt`.
4. Every `src/test/java/**/*Test.java` carries a `Tests for {@link ...}` header,
   except the legacy files listed in `docs/harness/test-header-baseline.txt`.

Baselines are debt with an owner: the `US-005 — Documentation and structure
baseline` story. Adding a new exception to a baseline is not allowed; write the
Javadoc, or move the type to `Money`.

## Where a new feature goes

| Concern | Path |
| ------- | ---- |
| Entity, value object, port | `src/main/java/.../core/{context}/domain/` |
| Use case service | `.../core/{context}/application/service/` |
| Bean wiring | `.../core/{context}/application/config/` |
| Controller, DTOs, mapper | `.../infraestructure/{context}/api/` |
| JPA entity, repository, adapter | `.../infraestructure/{context}/persistence/` |
| Migration | `src/main/resources/db/migration/V{n}__{snake_case}.sql` |
| Tests | `src/test/java/...` mirroring the main package |
