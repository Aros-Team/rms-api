# 0002 — Hexagonal layering per bounded context

- Status: accepted; reconstructed from the code on 2026-11-28
- Date: reconstructed 2026-11-28

## Context

The API has ~24 bounded contexts (order, product, inventory, payroll, ...).
Each one needs entities, use cases and adapters, and the business rules must be
testable without Spring.

## Decision

Every context uses ports and adapters inside one deployable:

```
domain/          entities, value objects, ports, exceptions, Logger, Money
application/     use case services, bean wiring
infraestructure/ REST, DTOs, JPA entities, repositories, adapters
```

- `domain/` imports no framework.
- JPA entities live only in `infraestructure/*/persistence/entity/`.
- Use cases are named `{Verb}{Entity}UseCase` with a matching input port.

## Consequences

- Domain tests are plain JUnit with fakes.
- The harness fails the build when `domain/` imports Spring or
  `jakarta.persistence`.
- Adapter mapping is explicit; no entity leaks into the domain.
