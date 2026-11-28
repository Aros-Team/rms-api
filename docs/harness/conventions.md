# Conventions and Architecture Rules

> Style, names and layering. Read before writing code.

## Hexagonal architecture (Ports & Adapters)

The dependency arrow points **inward**:

```
infrastructure/   REST, JPA, Security, Mail, WebSocket   (Spring, JPA, third-party)
      |
      v
application/      use case services (orchestration)
      |
      v
domain/           entities, value objects, ports         (no framework imports)
```

| Layer | Allowed | Forbidden |
| ----- | ------- | --------- |
| `domain/` | plain Java, `@Data`, `@Builder`, `Logger` interface, `Money` | `org.springframework.*`, `jakarta.persistence.*`, any framework |
| `application/` | domain types, domain ports, `Logger` | framework annotations, JPA |
| `infrastructure/` | anything — the framework layer | new abstractions that belong in `domain/` |

Core must not depend on infrastructure. If you want `@Service` in `domain/`,
move the logic to `application/` and inject a port.

## Package layout

```
aros/services/rms/core/{context}/
  domain/
    model/        entities, value objects
    exception/    *NotFoundException, *AlreadyExistsException, Invalid*Exception
    port/in/      use case interfaces
    port/out/     repository ports
  application/
    service/      @Service use case implementations
    config/       bean wiring
  infraestructure/{context}/    (yes, this spelling is the project's)
    api/          @RestController, DTOs, mappers
    persistence/  @Entity, JpaRepository, adapters
```

Shared code lives in `aros/services/rms/core/common/` (`money`, `logger`,
`envelope` helpers).

## Naming

### Classes

- Use cases: `{Verb}{Entity}UseCase` — `TakeOrderUseCase`, `CreateUserUseCase`.
- Ports: `{Verb}{Entity}Port` (input), `{Entity}RepositoryPort` (output).
- Adapters: `{Technology}{Purpose}Adapter` — `JpaOrderRepositoryAdapter`.
- Controllers: `{Entity}Controller`.
- Exceptions: see the suffix → HTTP mapping below.

### Methods

- Verbs, not nouns: `take()`, `cancel()`, `findById()`.
- Booleans: `is*`, `has*`, `can*` — never `get*Active()`.
- Streams: name by content — `findActiveOrders()`.

### DTOs

- Request: `{Action}{Entity}Request` — `TakeOrderRequest`.
- Response: `{Entity}Response` — `OrderResponse`.

## Validation

- Every `@RequestBody` carries `@Valid`.
- Bean Validation on DTOs (`@NotNull`, `@NotBlank`, `@Size`, ...).
- Domain invariants validated in constructors (fail fast).

## Exceptions

| Suffix | HTTP status |
| ------ | ----------- |
| `*NotFoundException` | 404 |
| `*AlreadyExistsException` | 409 |
| `Invalid*Exception` / `*ValidationException` | 400 |
| `*BusinessException` | 500 |

Single `@RestControllerAdvice` in `infraestructure/common/exception/`. Never
expose stack traces. Never swallow exceptions silently.

## Money

- Monetary values use `Money`; never raw `BigDecimal` outside `common/money/`.
- The structure gate enforces this with `docs/harness/bigdecimal-baseline.txt`
  for legacy files.
- The wire shape is `MoneyDto` — `{"amount": "123.45", "currency": "COP"}`.

## Lombok

| Annotation | When |
| ---------- | ---- |
| `@Data` | simple DTOs and entities with no custom behavior |
| `@Builder` | objects with many fields |
| `@Builder.Default` | fields with non-null initial values |
| `@Slf4j` | **infrastructure only** — never `domain/` or `application/` |

## Logging

- `domain/` and `application/` depend on the `Logger` interface.
- `infrastructure/` provides the implementation backed by `@Slf4j`.
- Never `System.out.println`; never `LoggerFactory.getLogger()` outside
  `infrastructure/`.

## Database

- `@Entity` only in `infraestructure/*/persistence/entity/`.
- Flyway migrations in `src/main/resources/db/migration/`; never `ddl-auto`.
- Pessimistic locks on adapters that mutate critical rows, inside
  `@Transactional`.

## Imports and style

- No wildcard imports. Spotless sorts groups.
- No `org.springframework.*` in `domain/`.
- Line length and formatting come from Spotless and Checkstyle; run
  `./gradlew spotlessApply` before closing an activity.
- Checkstyle trap: never put text blocks inside `@Schema(example = """...""")`.

## Git

- Branch: `feat/<scope>-<desc>`, `fix/<scope>-<desc>`, `chore/<scope>-<desc>`.
- Commits: imperative, lowercase, scoped — `feat(order): reject double-take`.
- Never commit `build/`, `.gradle/`, `.env`, `*.log`, `uploads/`, JWT keys or
  session state.
