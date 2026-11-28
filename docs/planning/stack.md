# Stack

> What is actually installed and used, read from `build.gradle`, the wrapper and
> `application.yml` on 2026-11-28.

## Runtime

| Piece | Version | Why |
| ----- | ------- | --- |
| Java | 21 (toolchain) | records, pattern matching, current LTS |
| Spring Boot | 4.0.3 | web, security, data JPA, validation, mail, websocket |
| Gradle | 9.3.1 (wrapper) | one build tool, configuration cache |
| MySQL | 8 (compose + prod) | relational consistency for money and stock |
| Flyway | Boot-managed | append-only schema history `V1..V74` |
| Hibernate/JPA | Boot-managed | entities only in infrastructure |

## Libraries

| Library | Use |
| ------- | --- |
| `spring-boot-starter-*` | web, security, data-jpa, validation, mail, actuator, websocket |
| `springdoc-openapi-starter-webmvc-ui` 3.0.2 | OpenAPI + Swagger UI |
| `flyway-mysql` | migrations |
| Lombok | `@Data`, `@Builder`, `@Slf4j` (infrastructure only) |
| JWT (jjwt/nimbus, see build) | access/refresh tokens, JWKS |
| ShedLock | single-runner scheduled jobs |
| JUnit 5 | tests |

## Tooling and gates

| Concern | Command |
| ------- | ------- |
| Format | `./gradlew spotlessApply` / `spotlessCheck` (Google Java Format + import order) |
| Lint | `./gradlew checkstyleMain checkstyleTest` |
| Compile | `./gradlew compileJava compileTestJava` |
| Test | `./gradlew test` |
| Package | `./gradlew assemble` |
| Docs | `./gradlew dokkaHtml` (Dokka) |
| Harness | `./scripts/harness.sh` |
| Containers | `docker compose` (MySQL + MailHog) |

## Configuration

- `.env` (local, never committed) + `.env.example` (contract).
- `application.yml` reads DB, mail, JWT keys and business settings.
- Business timezone and money defaults live in `system_configuration`.

## Notable choices and their ADRs

| Decision | ADR |
| -------- | --- |
| Adopt the two-stage harness | `docs/planning/adr/0001-adopt-two-stage-harness.md` |
| Hexagonal layering per context | `docs/planning/adr/0002-hexagonal-per-context.md` |
| `Money` value object | `docs/planning/adr/0003-money-value-object.md` |
| Dokka as the documentation generator | `docs/planning/adr/0004-dokka-docs-generator.md` |
| Public JWKS endpoint | `docs/adr` (reconstructed: shipped in `infraestructure/auth/jwk/`) |
