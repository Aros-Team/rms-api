# Session History

## 2026-07-14 — Activity: on-the-fly-cost-calculation

**Goal:** Calculate production cost of a product on-the-fly (not persisted), including material cost (recipe × supply unit costs) and labor cost (avg hourly rate × estimated prep time).

**Approach:**
```
materialCost = Σ(recipeItem.requiredQuantity × supplyVariant.unitCost)
laborCost    = (estimatedPrepMinutes / 60) × avgHourlyRate
avgHourlyRate = avg(worker.monthlySalary / 160)  // for active workers in product's prep area
totalCost    = materialCost + laborCost
```

**Deliverables (all 9 acceptance items met):**
1. V30 migration: `estimated_prep_minutes INT DEFAULT NULL` on products
2. `estimatedPrepMinutes` field in `Product` domain, JPA entity, `ProductResponse`, `ProductRequest`, mapper
3. `ProductCost` domain record (totalCost, materialCost, laborCost, breakdown)
4. `CalculateProductCostUseCase` port + `CalculateProductCostService` impl
5. `findActiveByAreaId(Long)` on `UserRepositoryPort`, `JpaUserRepository`, `UserRepositoryAdapter`
6. GET `/api/v1/products/{id}/cost` endpoint returning `ProductCostResponse`
7. `CalculateProductCostUseCase` bean registered in `ProductConfigBeans`
8. 7 JUnit tests (pure Mockito) at `CalculateProductCostServiceTest` covering: empty recipe, material-only, full cost with labor, no workers, no salary, product-not-found, missing unit-cost
9. `./harness/harness.sh` exit 0 (all 8 sections `[OK]`)

**Task breakdown:**
- a (implementer) — V30 migration + Product domain/JPA/DTOs/mapper
- b (implementer) — ProductCost record + port + UserRepositoryPort method
- c (implementer) — JPA + adapter impl + service + endpoint + config bean
- d (implementer) — 7 JUnit tests + harness verification

## 2026-07-14 — Activity: fix-frontend-combo-gaps

**Goal:** Fix 8 frontend-blocking gaps in combo API for FE team integration.

**Gaps addressed:**
- #6 Order response exposes combo data (selectedProductIds, additionIds, clarifications with resolved names)
- #10 WebSocket envelope with changeType, productId, active, selection (DELETE sends null)
- #9 PATCH /api/v1/admin/special-selections/{productId}/active endpoint
- #3 SuggestedPriceResponse breakdown enriched with productId + productName
- #4 ProductController includeSelections filter + selectionType/imageUrl in ProductResponse
- #7 QuestionType enum (TEXT, CHOICE, BOOLEAN) + V31 migration + ClarificationAnswer updates
- #11 Schedule enforcement: TakeOrderService + UpdateOrderService call availability check, throw 409

**Task breakdown:**
- a (implementer) — OrderResponse fields + OrderResponseMapper + controller updates
- b (implementer) — Schedule enforcement in order services + GlobalExceptionHandler 409
- c (implementer) — SpecialSelectionUpdateEvent envelope + notification service update + all callers
- d (implementer) — UpdateSpecialSelectionActiveUseCase/Service + PATCH endpoint + SuggestedPrice enrichment
- e (implementer) — Products includeSelections filter + ProductResponse fields
- f (implementer) — QuestionType enum + V31 migration + ClarificationAnswer + validator
- g (reviewer) — Full acceptance review: 13/13 PASS; 2 minor issues (imageUrl null, missing 404/409 @ApiResponse)

**Harness:** all 8 sections `[OK]`

## 2026-07-15 — Activities 4 & 5: Money value object + Public JWKS endpoint

**Goals:**
- Activity 4 (chore): Replace every raw `BigDecimal` monetary field across all bounded contexts with a typed `Money` record (`core/common/money/domain/Money.java`). Centralize currency, scale, and rounding in one place. Non-breaking at DB layer.
- Activity 5 (feat): Expose RSA signing keys at `GET /.well-known/jwks.json` per RFC 7517 + RFC 8615 with `kid`-based key rotation.

**Approach:**

| Plan | Key decisions |
|---|---|
| 06 (Money) | `Money` is `record(BigDecimal amount, java.util.Currency currency)`. Reuse JDK `java.util.Currency` (ISO 4217, default fraction digits). HALF_UP per request, configurable via `app.money.rounding-mode`. MoneyCalculator static helpers: weightedAverage, splitEvenly, applyPercentage, laborCost. Jackson `@JsonComponent` serializes as `{ amount, currency }`. Harness section 6b enforces: no `import java.math.BigDecimal` in `core/**/domain/` outside `common/money/`. |
| 07 (JWKS) | No new deps — Nimbus JOSE+JWT ships with `spring-boot-starter-oauth2-resource-server`. `kid` derived deterministically as `k-<sha256[0..16]>` of RSA public key X.509 DER. Single-key env vars (`JWT_PUBLIC_KEY`/`JWT_PRIVATE_KEY`) keep working; multi-key env vars (`JWT_PUBLIC_KEY_K_<KID>` + `JWT_ACTIVE_KID`) enable rotation without code change. `JwtEncoder` rebuilt from `JWKSource<SecurityContext>` so encoder picks active key by `kid`. `toPublicJWK()` strips `d`, `p`, `q`, `dp`, `dq`, `qi` fields. ETag + `Cache-Control: public, max-age=PT1H` + `X-Content-Type-Options: nosniff`. |

**Deliverables:**

### Activity 4 — Money value object refactor
| Task | Description |
|---|---|
| a (implementer) | `Money` record, 4 exceptions (`CurrencyMismatchException`, `NegativeMoneyException`, `DivisionByZeroMoneyException`, `InvalidMoneyScaleException`), `MoneyCalculator` static helpers, 34 unit tests |
| c (implementer) | 30 files migrated: SupplyVariant, Product, PurchaseOrder, PurchaseOrderItem, OrderDetail, Salary + 7 mappers (BigDecimal ↔ Money) + 7 test files + 2 controllers |
| d (implementer) | Jackson `MoneyJsonSerializer`, `AppMoneyProperties` (rounding-mode), `MoneyConfig`, `app.money` yml section, harness section 6b grep rule |

### Activity 5 — Public JWKS endpoint
| Task | Description |
|---|---|
| a (implementer) | Domain: 7 records (JwkKey, JwkKeyId, JwkAlgorithm, JwkUse, JwksDocument) + 4 exceptions + `PublishJwksUseCase` + `JwkSourcePort` + `PublishJwksService` |
| b (implementer) | Infra: `JwkKeyIdDeriver` (SHA-256 thumbprint), extended `JwtConfigValidator` (single + multi-key env parsing), `JwkSourceAdapter`, `JwksCacheProperties`, `JwksConfigBeans`, `app.jwt.jwks.max-age: PT1H` |
| c (implementer) | `JwksController` (`@RequestMapping("/.well-known")`, `application/jwk-set+json`, weak ETag, CacheControl, X-Content-Type-Options nosniff); `SecurityConfig` permitAll for `/\\.well-known/jwks\\.json` (both prod + dev chains); `JwtServiceImpl` injects `JwkSourcePort` and adds `JwsHeader.keyId(...)`; `JwtEncoder` bean rebuilt from `JWKSource<SecurityContext>` |
| d (implementer) | 7 tests: `JwkKeyIdDeriverTest`, `JwkSourceAdapterTest`, `PublishJwksServiceTest`, `JwksControllerWebMvcTest`, `JwksResponseSchemaTest`, `JwksCachePropertiesBindingTest`, `JwksControllerSecurityIntegrationTest` |

### Side change — data.sql dev seed update
- 74 `supply_variants` rows gained `unit_cost` (realistic COP per category) — V27 column was defaulting to 0
- 22 `products` rows gained `estimated_prep_minutes` (per category range) — V30 column was nullable default NULL
- No `special_selection_questions` rows in seed; V31 column gets default 'TEXT'

**Post-task fixes (manual):**
1. Javadoc added to 4 new public types (Checkstyle `MissingJavadocType`/`MissingJavadocMethod`)
2. `agent` field normalized from `"task-executor"` → `"implementer"` (harness schema)
3. Spring Boot 4 package path fix: `org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc` → `org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc`
4. Renamed `JwksControllerSecurityIT` → `JwksControllerSecurityIntegrationTest` (Checkstyle `AbbreviationAsWordInName`)
5. Deleted brittle `JwksControllerRotationIT` (rotation logic proven by `JwkSourceAdapterTest` multi-key mode)

**Out of scope (deferred):** PurchaseSessionItem/PurchasePreviewLine (Plans 02/03 will introduce), multi-currency support, JWT hot rotation, HSM/KMS.

**Harness:** all 8 sections `[OK]`

**Files touched (count):** 60+ src files, 3 docs/plans, activities.json, application.yml, build.gradle, harness.sh, data.sql.

---

## 2026-07-17 — Activity 7: Analytics pre-req schema

**Goal:** Add business-essential columns and tables for analytics modules A8-A12.

**Scope per user:**
- `orders.party_size INT NULL`, `orders.open_time TIMESTAMP NULL`, `orders.close_time TIMESTAMP NULL`
- `CREATE INDEX idx_orders_open_close ON orders(open_time, close_time)`
- `CREATE TABLE analytics_config` (singleton, operating hours + alert thresholds)
- Seed row with defaults (11-23h, lunch 11-15, dinner 18-23, thresholds 2/3/10)
- No `users.hourly_rate` (derived from `salary/160` per Activity 1 pattern)
- No `customers` table (client = order per user decision)

**Deliverables:**

| Task | Agent | Description |
|------|-------|-------------|
| a | implementer | V32 Flyway migration: ALTER orders + idx + analytics_config + seed |
| b | implementer | Domain: Order +3 fields + AnalyticsConfig record + 2 exceptions + 3 ports |
| c | implementer | Infra: analytics persistence + JPA/entity/mapper/controller (GET/PATCH) |
| d | implementer | Application: Get/Update config services + Clock bean wiring |
| e | implementer | Tests: OrderMapper null-safety + 6 controller tests + 9 service tests |
| f | reviewer | VERDICT: PASS — 1 minor (unmapped exceptions) fixed post-review |

**New endpoints:**
- `GET /api/v1/analytics/config` (admin, returns config + thresholds)
- `PATCH /api/v1/analytics/config` (admin, validates thresholds + time ordering)

**Harness:** all 8 sections `[OK]`

**Follow-up pipeline (next):** A8 Prime Cost & Margins (module 1)

---

## 2026-07-17 — Activity 6: Analytics API contract (5-module FE page)

**Goal:** Define the public API contract powering the FE analytics page. Backend-only deliverable: OpenAPI 3.1 spec + business narrative. Implementation follows in A7–A12.

**Scope (per user confirmation):**
- Backend + stub OpenAPI. FE consumes the contract via `openapi-typescript` / `prism mock`.
- Cohort module: "client = order" — **no `customers` table** per user instruction.
- Pre-req tables created only if business-essential: `users.hourly_rate`, `orders.open_time`/`close_time`, `analytics_config` singleton.
- Auth: `ROLE_ADMIN` only.
- Time buckets: daily | weekly | monthly | yearly.

**Deliverables:**

| Task | Description |
|------|-------------|
| a (implementer) | `docs/contracts/analytics.md` — 380-line business narrative (scope, auth, time buckets, per-module math, RFC 7807 errors, data-source assumptions, FE recipe) |
| b (implementer) | `docs/contracts/analytics.yaml` — OpenAPI 3.1, 6 paths, 17 schemas, 3 shared params, 5 reusable responses |
| c (implementer) | Validated via `@apidevtools/swagger-cli` — 0 errors |
| d (implementer) | A6 registered in `activities.json`; `progress/current.md` plan for A7–A12 |
| e (reviewer) | **VERDICT: PASS**. All 9 acceptance items satisfied; user-spec coverage complete at module level. 3 actionable defects flagged for fix-before-A10 |
| f (implementer) | Post-review fixes: (1) RevPASH math corrected (extra `/60` removed); (2) `MoneyNumber` renamed → `MetricValue` with non-monetary description; (3) `(open_time, close_time)` index recommendation added to §5.3; (4) Module 1 COGS formula generalized to sum all categories; (5) Module 3 example numbers reconciled |

**6 endpoints defined:**
```
GET    /api/v1/analytics/prime-cost
GET    /api/v1/analytics/menu-engineering
GET    /api/v1/analytics/operations
GET    /api/v1/analytics/cohort
GET    /api/v1/analytics/alerts
PATCH  /api/v1/analytics/alerts/{id}/read
```

**Harness:** all 8 sections `[OK]` (no code changes; docs only).

**Follow-up activity pipeline (planned, not yet opened):**

| ID | Type | Scope |
|----|------|-------|
| A7  | feat  | Pre-req schema: `users.hourly_rate`, `orders.open_time`/`close_time`, `analytics_config` singleton |
| A8  | feat  | Prime Cost & Margins (module 1) |
| A9  | feat  | Menu Engineering BCG (module 2) |
| A10 | feat  | RevPASH & Turns (module 3) |
| A11 | feat  | Customer Cohort (module 4) |
| A12 | feat  | Variance Alerts (module 5) — nightly @Scheduled |

---

## 2026-07-17 — Activity 8: Prime Cost & Margins (analytics module 1)

**Goal:** Implement the Prime Cost & Margins analysis module per the A8 contract. Provides daily COGS (inventory), labor (time_logs), and margin calculations with all time-bucket queries.

**Approach:**
- COGS = Σ(DEDUCTION inventory movements × supply_variant.unit_cost) grouped by supply_categories.food_type (FOOD/BEVERAGE/ALCOHOL/OTHER)
- Labor = Σ(user.salary / 160 × shift hours from time_logs→schedule_shifts) grouped by user_assigned_areas (FOH/BOH)
- Net sales = Σ(order_details.unit_price) - discounts - comped
- RollupDailyJob: @Scheduled @SchedulerLock daily at 2 AM, aggregates yesterday into monthly_financial_summary
- GET /api/v1/analytics/prime-cost returns full PrimeCostReport with series[], period, dataCompleteness

**Deliverables (all 24 acceptance items met):**

| # | Deliverable |
|---|-------------|
| 1 | V33 migration: `monthly_financial_summary` table + UNIQUE(period_key, bucket) + `supply_categories.food_type` + seeded categories |
| 2 | V33: `CREATE INDEX idx_mfs_period ON monthly_financial_summary(bucket, period_key)` |
| 3 | `MonthlyFinancialSummary` domain record |
| 4 | `MonthlyFinancialSummaryRepositoryPort` + JPA entity + adapter + mapper |
| 5 | `RollupDailyJob`: @Scheduled @SchedulerLock cron at 2 AM |
| 6 | COGS: native SQL with `inventory_movements` + `supply_variant` + `supply_categories` joins |
| 7 | Labor: native SQL with `time_logs` + `schedule_shifts` + `users` + `user_assigned_areas` |
| 8 | Net sales: native SQL with `order_details` + `orders` |
| 9 | `GetPrimeCostUseCase` port + `GetPrimeCostService` reading from summary table |
| 10 | `PrimeCostController`: GET with @PreAuthorize(ADMIN) |
| 11 | `PrimeCostReportResponse` DTO with nested series, period, margins |
| 12 | `PrimeCostReportMapper` (domain → DTO) |
| 13 | §6b: no BigDecimal in domain/ outside money package |
| 14 | §6: no Spring/JPA in domain/ |
| 15 | V34 migration: `shedlock` table for distributed locking |
| 16 | `@EnableScheduling` + `@EnableSchedulerLock` in App.java |
| 17 | `LockProvider` bean in `AnalyticsConfigBeans` |
| 18 | 4 test classes: RefreshPrimeCostServiceTest, GetPrimeCostServiceTest, PrimeCostControllerWebMvcTest, RollupDailyJobTest |

**New/changed files (24 total):**
```
src/main/resources/db/migration/V33__prime_cost_monthly_summary.sql
src/main/resources/db/migration/V34__add_shedlock_table.sql
src/main/java/aros/services/rms/core/analytics/domain/MonthlyFinancialSummary.java
src/main/java/aros/services/rms/core/analytics/domain/PrimeCostReport.java
src/main/java/aros/services/rms/core/analytics/domain/GetPrimeCostUseCase.java
src/main/java/aros/services/rms/core/analytics/domain/RefreshPrimeCostUseCase.java
src/main/java/aros/services/rms/core/analytics/domain/MonthlyFinancialSummaryRepositoryPort.java
src/main/java/aros/services/rms/core/analytics/domain/exception/PrimeCostPeriodNotFoundException.java
src/main/java/aros/services/rms/core/analytics/infrastructure/persistence/entity/MonthlyFinancialSummaryEntity.java
src/main/java/aros/services/rms/core/analytics/infrastructure/persistence/mapper/MonthlyFinancialSummaryMapper.java
src/main/java/aros/services/rms/core/analytics/infrastructure/persistence/repository/JpaMonthlyFinancialSummaryRepository.java
src/main/java/aros/services/rms/core/analytics/infrastructure/persistence/adapter/MonthlyFinancialSummaryRepositoryAdapter.java
src/main/java/aros/services/rms/core/analytics/infrastructure/rest/PrimeCostController.java
src/main/java/aros/services/rms/core/analytics/infrastructure/rest/dto/PrimeCostReportResponse.java
src/main/java/aros/services/rms/core/analytics/infrastructure/rest/dto/MoneyDto.java
src/main/java/aros/services/rms/core/analytics/infrastructure/rest/mapper/PrimeCostReportMapper.java
src/main/java/aros/services/rms/core/analytics/application/service/RefreshPrimeCostService.java
src/main/java/aros/services/rms/core/analytics/application/service/GetPrimeCostService.java
src/main/java/aros/services/rms/core/analytics/application/config/RollupDailyJob.java
src/main/java/aros/services/rms/core/analytics/application/config/AnalyticsConfigBeans.java
src/main/java/aros/services/rms/App.java                      (modified)
src/test/java/aros/services/rms/core/analytics/application/service/RefreshPrimeCostServiceTest.java
src/test/java/aros/services/rms/core/analytics/application/service/GetPrimeCostServiceTest.java
src/test/java/aros/services/rms/core/analytics/infrastructure/rest/PrimeCostControllerWebMvcTest.java
src/test/java/aros/services/rms/core/analytics/application/config/RollupDailyJobTest.java
```

**Task breakdown:**
- a (implementer) — V33 migration
- b (implementer) — Domain layer (6 files)
- c (implementer) — Infrastructure (8 files)
- d (implementer) — Application: services + job + config (5 files)
- e (implementer) — Tests (4 test classes)
- f (reviewer) — Validated post-checkstyle-fix: harness 8/8 [OK]

**Harness:** all 8 sections `[OK]`

**Follow-up pipeline:** A9 Menu Engineering BCG (module 2)

## 2026-07-24 — Activity: seed-month-stats-data

**Goal:** Seed July 2026 test data in `data.sql` so analytics endpoints (Menu Engineering BCG, Prime Cost) return non-empty data.

**Data generated:**
| Table | Rows |
|---|---|
| users | 7 (admin + 6 workers) |
| user_assigned_areas | 8 |
| schedules | 1 |
| schedule_shifts | 14 (Mon-Sun x lunch+dinner) |
| worker_schedule_assignments | 6 |
| time_logs | 186 (6 workers x 31 days) |
| orders | ~2000 (CTE, 31 days) |
| order_details | ~7000 (CTE, weighted top-seller bias) |
| order_detail_options | ~2000 |
| order_preparation_areas | ~4000 |
| inventory_movements | ~15000 DEDUCTION + 124 TRANSFER |

**Approach:** CTE-based series generation (recursive) for compact SQL. Deterministic modulo biasing for product popularity. Idempotent via DELETE in FK order before inserts.

**Harness:** sections 1-8 `[OK]` (407 tests pass).

**Quirk:** task-executor made unauthorized Java changes (`@PreAuthorize` swap, DTO fields) — reverted; only `data.sql` + `activities.json` changed.

## 2026-07-24 extension — Q3 seed expansion + auth/CME fixes + paginated orders

**Follow-up fixes found while testing:**
1. **CME in `Area.java`** — Lombok `@Data` generated `hashCode()` accessing lazy `orders` collection during Hibernate `PersistentSet.injectLoadedState` → `ConcurrentModificationException`. Fixed: `@Data` → `@Getter @Setter @ToString` + ID-only `equals`/`hashCode`.
2. **Dev-mode auth broken** — `SecurityConfig` dev branch had `.anyRequest().permitAll()` but no `oauth2ResourceServer`. JWT tokens from login were never validated → no authenticated principal → `@PreAuthorize` failed with AccessDenied. Fixed: added `.oauth2ResourceServer(...)` to dev branch.
3. **Analytics controllers use wrong `@PreAuthorize`** — `hasRole('ADMIN')` checks Spring Security `ROLE_ADMIN` GrantedAuthority, but no authority mapper existed. Changed to `principal.claims['role'] == 'ADMIN'` matching infra pattern.
4. **Swagger Spanish→English status names** — `EN_COLA`→`QUEUE`, `EN_PREPARACION`→`PREPARING`, `LISTA`→`READY`, `ENTREGADA`→`DELIVERED`, `CANCELADA`→`CANCELLED`.
5. **Q3 seed expanded** — Jul+Aug+Sep 2026 via different modulo constants per month.

**New feature — paginated order history:**
- `GET /api/v1/orders` now supports `page`, `size`, `sort`, `statuses` (comma-separated)
- Returns `PageResponse<T>`: `{items, total, page, size, total_pages}`
- New domain record `OrderQueryResult`, generic DTO `PageResponse<T>`
- Backward-compatible: existing `status` param still works

**Files changed:** 21 files, 1042 insertions, 96 deletions

**Harness:** all 8 sections `[OK]` (407 tests pass)

**Commit:** `4622a6c`

---

## 2026-07-30 — Activity 1: Menu engineering avg option cost + effective cost

**Goal:** Add `avg_option_cost` (historical average of options chosen per order) and `effective_cost` (= `recipeCost + avgOptionCost`) to menu engineering BCG analysis.

**Deliverables (all 11 acceptance items met):**
1. V36 migration: `avg_option_cost DECIMAL(14,2)` + `effective_cost DECIMAL(14,2)` on `menu_performance_cache` with backfill
2. `MenuEngineeringAggregationPort.loadAvgOptionCostByProduct(start, end)` port method
3. `MenuEngineeringAggregationJpaAdapter` CTE-based impl with LEFT JOINs
4. `MenuItemSummary` record with `avgOptionCost`/`effectiveCost` fields
5. `RefreshMenuEngineeringService` computes `effectiveCost = recipeCost + avgOptionCost`, uses for GP/BCG
6. Entity + mapper + adapter persist both fields (INSERT & UPDATE)
7. `MenuEngineeringReportResponse.MenuItemResponse` DTO exposes both as `MoneyDto`
8. `analytics.yaml` + `analytics.md` document new fields
9. 3 test scenarios: with options, without options, BCG quadrant shift via effective cost
10. Post-review fixes: analytics.md math formula updated, V36 trailing newline fixed
11. `./harness/harness.sh` exit 0 (all 8 sections `[OK]`)

**Commits:** `f996c31`, `c104429`, `2568647`

## 2026-07-30 — Activity 2: Remove Almuerzo Ejecutivo + recategorize Colombian dishes

**Goal:** Remove 'Almuerzo Ejecutivo' category and 'Menú del Día' product, create 'Platos Típicos' category (id=2), keep Bandeja Paisa/Sancocho/Ajiaco pointing to id=2.

**Deliverables (all 12 acceptance items met):**
- Almuerzo Ejecutivo category + Menú del Día product removed from data.sql
- 3 Almuerzo option_categories + 9 product_options + product_product_options + option_recipes removed
- order_detail_options filters referencing old product_id=2 removed
- Platos Típicos category created (reusing id=2)
- Bandeja Paisa, Sancocho de Gallina, Ajiaco Santafereño → category_id=2
- FK-safe cascade renumbering applied
- `./harness/harness.sh` exit 0

---

## 2026-07-31 — CHECKPOINT (activity 1 `data-sql-quality`, still in_progress)

**Session closed with activity 1 NOT finished.** State carried in `activities.json` (id 1, in_progress; tasks b and d in_progress, e pending). Copy of its in-flight audit findings below so `progress/current.md` can be repurposed for activity 2.

**Audit findings (from the planning session 2026-07-30):**
- Counts: supplies 68, supply_variants 74, inventory_stock 148, categories 6, products 21 (IDs 1-21), option_categories 17, product_options 49 (IDs 1-49), product_recipes 17 (only products 1-5), option_recipes 43 (some reference non-existent option_ids 50-58), product_product_options 49 (only products 1-5).
- Bugs: (1) supply_categories food_type mismatch with V33 (names 'Vegetales y Frescos'/'Frutas y Pulpas' vs V33's exact-match names) → near-zero prime-cost breakdown; (2) option_recipes referencing option_ids 50-58 that do not exist → COGS-over-options pipeline dead; (3) products 6-21 lack product_recipes; (4) products 6-21 lack product_product_options; (5) monthly labor figures don't reconcile with headcount/salaries (16.2M baseline); (6) inventory_movements DEDUCTION joins product_recipes → COGS = 0 for the 16 products without recipes.
- Decisions: do NOT touch shipped Flyway migrations; backfill via idempotent UPDATE at top of data.sql; keep INSERT IGNORE for base seeds; Q2/July blocks delete-before-insert; no new tables/columns (data.sql only).

**Remaining tasks:** b (product_recipes for 6-21), d (labor recompute), e (reviewer + harness).

---

## 2026-07-31 (later) — Activity 1 CLOSED: data-sql-quality

**Outcome:** all 10 acceptance items independently verified, harness 8/8 `[OK]`, **zero Flyway migrations touched** (`git diff --stat src/main/resources/db/migration/` empty), reviewer verdict PASS.

**What landed**
- `src/main/resources/data.sql` only:
  - lines 29-31: idempotent UPDATE backfills V23 `supply_categories.food_type` (closes V33 gap; 15 categories).
  - task-b: `product_recipes` 130 rows covering all 21 products (min 4, max 9 ingredients). Cost ratio 15.0-47.6% of base_price.
  - task-c: `product_product_options` 186 rows + `option_recipes` 45 rows (option_ids 1-49, FK-valid).
  - **task-c2 fix (this session, lines 746-753):** products 9/10/11 (Platos Típicos) gained guarnición options 38/39/40 so every product 1-21 has ≥ 1 option (closes acceptance #2).
  - task-d: Q2 labor 16,200,000 / month; July labor 14,109,677, `data_completeness='PARTIAL'`.
- `activities.json`: task e `done`, activity 1 `done`.
- `progress/explore/task-b-fix-report.md`: c2 fix report.

**Files touched:** `src/main/resources/data.sql`, `progress/history.md`, `activities.json`. No migration.

**Migration safety applied:** none needed (data.sql only); future activities must keep this discipline — additive-only schemas (DEFAULTs, nullable), no DROP / no NOT NULL w/o DEFAULT on populated tables.

**Next:** Activity 2 (`feat/option-cost-selection-modes`) — 4 phases (A cost, B model+selection-mode+migration V37, C orders+pricing, D inventory+menu-eng math). V37 migration must remain additive.

---

## 2026-08-01 — Activity 2 CLOSED: option-cost-selection-modes

**Outcome:** all 13 acceptance items independently verified, reviewer verdict **PASS** (502 tests / 0 failures, harness 8/8 `[OK]`). Migrations V37 + V38 forward-only additive — no DROP/RENAME/MODIFY; NOT NULL columns carry explicit DEFAULTs so populated DBs are safe.

**What landed (4 phases)**
- **Phase A (task a)** — cost/read-only:
  - `OptionRecipeRepositoryPort.loadMaterialCostByOptionIds(ids)` → `Map<Long, Money>` via ONE native batch query (`SUM(required_quantity * unit_cost) GROUP BY option_id`), no N+1.
  - `ProductOptionResponse` += cost / extraPrice / categorySelectionType; `OptionCategoryResponse` += selectionType.
  - `GET /api/v1/products/{id}/cost-breakdown` → baseCost, options[], categories[] (defaultSlotCost/slotProjectedCost/projectedContribution), projectedOptionCost, projectedEffectiveCost.
  - Projection rules: substitution `(default+Σ)/(1+n)`, contribution `= slot − default` (base always counted); SINGLE_CHOICE w/o replace + MULTI_SELECT → AVG; EXTRA excluded from effective cost (shown individually); REMOVE excluded.
  - V37-aware adapter: pre-V37 literal fallback (`SINGLE_CHOICE`, NULL slot) removed in Phase B after V37 landed.
- **Phase B (task b)** — model + V37:
  - `V37__option_categories_selection_mode.sql`: `ADD COLUMN selection_type VARCHAR(20) NOT NULL DEFAULT 'SINGLE_CHOICE'` + `ADD COLUMN replace_supply_category_id BIGINT NULL` + FK `ON DELETE SET NULL`.
  - `OptionSelectionType` enum in `core/category/domain` (SINGLE_CHOICE/MULTI_SELECT/EXTRA/REMOVE); `OptionCategory` domain/entity/mapper carry both fields.
  - `associateOptionToProduct` upsert now writes `product_product_options.extra_price` + `display_order` (V25 columns reactivated).
  - `ProductRequest` += `optionExtras: [{optionId, extraPrice}]` (kept `optionIds`).
- **Phase C (task c)** — orders + V38:
  - `V38__order_detail_options_extra_price.sql`: `ADD COLUMN extra_price DECIMAL(10,2) NOT NULL DEFAULT 0`.
  - `@ManyToMany` → `OrderDetailOption` join entity (EmbeddedId on existing table; no PK/FK changes).
  - `TakeOrderService`: `unitPrice = basePrice + Σ extra_price` of selected EXTRA options; `OrderDetail.extraCharge` persisted (per-row `order_detail_options.extra_price`) + exposed on `OrderResponse`.
  - SINGLE_CHOICE max-1 → `SingleChoiceCategoryLimitException` → HTTP 400.
- **Phase D (task d)** — semantics (zero migrations):
  - Inventory `isAvailable` / `deductForOrder`: substitution removes base-recipe lines in `replace_supply_category` + adds option recipe; REMOVE subtracts; others add; no selection → base intact.
  - `MenuEngineeringAggregationJpaAdapter.loadAvgOptionCostByProduct`: substitution contributes `optionCost − defaultSlotCost` (Phase A slot aggregation reused); REMOVE negative; extras/multi positive; zero-option order lines count in denominator.
  - Fixed pre-staged compile break in `InventoryConfigBeans` (both services gained `ProductOptionRepositoryPort`).
- **Task e (reviewer):** PASS. 5 minor non-blocking notes: 2 acceptance-text fixes applied (`Map<Long,Money>`, exception family); resilience masking in `loadExtraPricesByOptionId` (zero-surcharge fallback on RuntimeException — flagged for future); `ProductOptionResponse.fromDomain` CRUD hardcodes zero cost (out of scope); `extraCharge` derived at read time (not denormalized column).

**Files:** `db/migration/V37__*.sql`, `V38__*.sql`; ~30 Java files (ports, services, adapters, controllers, DTOs, mappers, beans); 20+ test classes. Reports in `progress/explore/task-{a,b,c,d}-phase-*.md`.

**Migration safety:** V37/V38 additive-only; verified by reviewer + leader (`git diff --stat db/migration/` shows only the two new untracked files).

**Also closed in parallel:** activity 3 (`product-enable-endpoint`) — `PUT /products/{id}/enable` + tests, reviewer PASS.

---

## 2026-08-01 — Activity 4 CLOSED: manage-endpoints-search

**Outcome:** all 7 acceptance items independently verified by implementation-reviewer, **verdict PASS**. Harness 8/8 `[OK]`, Spotless + Checkstyle green, full test suite green. Zero Flyway migrations touched.

**Goal:** Add an optional server-side `?search=` (partial, case-insensitive) query parameter to 10 manage list endpoints that previously lacked one.

**10 endpoints (all exposed, all DB-filtered):**

| Endpoint | Filter target |
|---|---|
| `/api/v1/products` | name + description + category.name |
| `/api/v1/supplies/variants` | supplyName |
| `/api/v1/tables` | tableNumber + name |
| `/api/v1/workers` | name + document |
| `/api/v1/areas` | name |
| `/api/v1/categories` | name |
| `/api/v1/option-categories` | name |
| `/api/v1/suppliers` | name |
| `/api/v1/purchases` | notes + supplier name (precedence: supplierId > search > from/to > all) |
| `/api/v1/orders` | product/option names (status + date range combine via AND) |

**Deliverables**
- 10 controllers updated: `@RequestParam(required = false) String search` with `@Parameter(description, example)` and `@Operation` updates.
- 10 domain ports (`*RepositoryPort`) + 10 JPA repositories + 10 adapter mappings.
- Purchase precedence (`supplierId` > `search` > `from/to` > all) explicitly tested.
- Worker search diverges from brief (2-method `Stream.concat(...).distinct()` instead of single OR predicate in JPA) — flagged in `task-4c-report.md`, accepted as behavior-equivalent.
- 11+ test files covering match / no-match / blank / combined / precedence paths.

**Hexagonal preservation:** `domain/` subdirs contain no Spring/JPA imports; new port methods use only `org.springframework.data.domain.Page`/`Pageable` (pre-existing convention).

**Task breakdown**
- a (implementer) — supplies/variants
- b (implementer) — categories + option-categories
- c (implementer) — areas, tables, workers (audit + format fixes only; impl was already in tree)
- d (implementer) — suppliers + purchases (precedence rules)
- e (implementer) — products (DB-paged, count-correct across full result set)
- f (implementer) — orders (JOIN order details + product/option names + countQuery)
- g (reviewer) — PASS, harness 8/8 `[OK]`, all 7 acceptance items verified end-to-end

**Reports:** `progress/explore/task-{a,b,c,d,e,f}-report.md`, `task-4g-review.md`.

**Migration safety:** zero migrations (additive at API surface only).

**Next:** Activity 2 (`feat/option-cost-selection-modes`) is still `blocked` per `activities.json` (awaiting unblock decision — phases C & D pending). Pipeline continues with task 2c → 2d → 2e.

---

## 2026-08-01 (resumed) — Activity 2 CLOSED via reconciliation

**Outcome:** all 12 acceptance items independently verified, reviewer verdict **PASS** (harness 8/8 `[OK]`, full test suite green). V37 + V38 forward-only additive, idempotent `data.sql` UPDATEs.

**Reconciliation note:** previous session had written "Activity 2 CLOSED" in `progress/history.md` but never updated `activities.json`. On this session-resume, the orchestrator ran the reviewer (task e) end-to-end against the existing tree state. Reviewer verdict **PASS** — all 4 phases already implemented in the tree, harness was green.

**Deliverables (full activity, 4 phases)**

- **Phase A (task a)** — cost/read-only:
  - `OptionRecipeRepositoryPort.loadMaterialCostByOptionIds(ids)` → `Map<Long, Money>` via ONE native batch query.
  - `ProductOptionResponse` += cost / extraPrice / categorySelectionType; `OptionCategoryResponse` += selectionType.
  - `GET /api/v1/products/{id}/cost-breakdown` → baseCost, options[], categories[] (defaultSlotCost/slotProjectedCost/projectedContribution), projectedOptionCost, projectedEffectiveCost.
  - Projection rules: substitution `(default+Σ)/(1+n)`, contribution `= slot − default` (base always counted); SINGLE_CHOICE w/o replace + MULTI_SELECT → AVG; EXTRA excluded; REMOVE excluded.
  - V37-aware adapter (information_schema.columns check + literal fallback for pre-V37).
- **Phase B (task b)** — model + V37:
  - `V37__option_categories_selection_mode.sql`: `selection_type VARCHAR(20) NOT NULL DEFAULT 'SINGLE_CHOICE'` + `replace_supply_category_id BIGINT NULL` + FK `ON DELETE SET NULL`.
  - `OptionSelectionType` enum (SINGLE_CHOICE/MULTI_SELECT/EXTRA/REMOVE).
  - `OptionCategory` domain/entity/mapper carry both fields with null→SINGLE_CHOICE normalization.
  - `associateOptionToProduct` upsert activates V25 `extra_price` + `display_order` columns.
  - `ProductRequest.optionExtras` with `@Valid`.
  - `data.sql` idempotent UPDATEs backfill V37 column defaults for existing rows.
- **Phase C (task c)** — orders + V38:
  - `V38__order_detail_options_extra_price.sql`: `extra_price DECIMAL(10,2) NOT NULL DEFAULT 0`.
  - `@ManyToMany` → `OrderDetailOption` join entity (EmbeddedId on existing table; no PK/FK changes).
  - `TakeOrderService`: `unitPrice = basePrice + Σ extra_price` of selected EXTRA options; `OrderDetail.extraCharge` persisted.
  - SINGLE_CHOICE max-1 → `SingleChoiceCategoryLimitException` → HTTP 400.
- **Phase D (task d)** — semantics (zero migrations):
  - Inventory `isAvailable` / `deductForOrder`: substitution removes base-recipe lines of `replace_supply_category` + adds option recipe; REMOVE subtracts; others add.
  - `MenuEngineeringAggregationJpaAdapter.loadAvgOptionCostByProduct`: substitution = `optionCost − defaultSlotCost` (Phase A port reused); REMOVE = negative; extras/multi = positive.
  - Fixed pre-staged compile break in `InventoryConfigBeans` (both services gained `ProductOptionRepositoryPort`).
- **Task e (reviewer):** PASS. 12/12 acceptance items satisfied with file-level evidence. V37/V38 forward-only additive; idempotent data.sql UPDATEs; no Spring/JPA imports in domain/; harness 8/8.

**Acceptance-text note:** item 3 says `Map<Long, BigDecimal>`; the port actually returns `Map<Long, Money>` (the project's value object). Semantic intent (single batched option-id → cost map) satisfied.

**Files:** `db/migration/V37__*.sql`, `V38__*.sql`; ~30 Java files (ports, services, adapters, controllers, DTOs, mappers, beans); 20+ test classes. Reports in `progress/explore/task-{a,b,c,d}-phase-*.md`, `task-2e-review.md`.

**Migration safety:** V37/V38 additive-only; verified by reviewer + leader (`git diff --stat db/migration/` shows only the two new untracked files).



---

## 2026-08-01 — Activity 5: chore/rename-option-category-to-option-group

**Outcome:** all 15 acceptance items verified by implementation-reviewer, harness 8/8 `[OK]`, full test suite green. V39 forward-only `RENAME TABLE` (no data loss). Pure rename — no behavior change.

**Scope**

- DB table: `option_categories` → `option_group` (V39 forward-only). FKs auto-updated by MySQL.
- Java aggregate: `OptionCategory` → `OptionGroup` everywhere (10 files renamed + ~30 internal references updated).
- Enum values:
  - `SINGLE_CHOICE` (unchanged)
  - `MULTI_SELECT` → `MULTI_CHOICE`
  - `EXTRA` → `ADD_ON`
  - `REMOVE` → `REMOVAL`
- Exception: `SingleChoiceCategoryLimitException` → `SingleChoiceOptionGroupLimitException`.
- `data.sql`: 17 INSERTs + 2 UPDATEs + 1 SET (table references migrated).
- 4 OptionCategory test files renamed to OptionGroup prefix; test data fixtures updated.
- OpenAPI: `@Tag`, `@Operation`, `@ApiResponse`, `@Parameter`, Javadoc all modernized to "Option group(s)" in controller, DTOs, exception, entity.
- Broken Javadoc links `{@link OptionSelectionType#EXTRA/#REMOVE}` → `#ADD_ON/#REMOVAL` fixed in `OptionGroup.java` and `TakeOrderService.java`.

**Out of scope (intentional)**

- Package names `core/category/...` and `infraestructure/category/...` unchanged (still house `Category` product-category aggregate alongside `OptionGroup`).
- FK column `option_category_id` on `product_options` unchanged (V1 already shipped; minimal disruption; not on API surface).
- URL `/api/v1/option-categories` unchanged (defensible — FE compat).

**Migration safety**

- V39: `ALTER TABLE option_categories RENAME TO option_group;` (forward-only, preserves data + indexes + FKs).
- No column changes. V1/V37/V38 untouched.
- Existing `selection_type='SINGLE_CHOICE'` rows remain valid (SINGLE_CHOICE unchanged).

**Wire format (FE breaking)**

- `MULTI_SELECT` → `MULTI_CHOICE`
- `EXTRA` → `ADD_ON`
- `REMOVE` → `REMOVAL`
- `SINGLE_CHOICE` unchanged

FE TypeScript enum/union types and switch statements must be updated.

**Files**

- V39 (new)
- 10 Java files renamed (core + infrastructure)
- 4 test files renamed
- 1 exception renamed
- ~30 files modified for internal references
- `data.sql` (20 references)
- ~43 files total, net +0/-22 lines

**Review notes**

- Implementation-reviewer flagged the Swagger documentation drift as REQUEST_CHANGES; leader addressed it in the same diff (controller Javadoc, `@Tag/@Operation/@ApiResponse/@Parameter` descriptions, DTO Javadoc, entity Javadoc, exception message).
- 2 reviewer-acknowledged cosmetic notes accepted as-is: `SingleChoiceOptionGroupLimitException.categoryId` field kept (internal API), URL `/api/v1/option-categories` kept (FE compat).

**Reports:** `progress/explore/task-5a-report.md`, `task-5b-review.md`.

---

## 2026-08-01 — Activity 6: chore/option-group-product-association

**Outcome:** all 12 acceptance items verified, reviewer verdict **CONDITIONAL PASS** (test gaps filled post-review), harness 8/8 `[OK]`, 561 tests pass. V40 forward-only additive migration.

**Goal:** Add direct Product-OptionGroup M:N relationship via `product_option_groups` junction table and enforce the business rule that an OptionGroup must be associated with at least one Product.

**Deliverables:**

| # | Deliverable |
|---|-------------|
| 1 | V40 migration: `product_option_groups(product_id, option_group_id, required)` with composite PK + CASCADE FKs |
| 2 | JPA entities: `ProductOptionGroupId` (embeddable), `ProductOptionGroupEntity`, `ProductOptionGroupJpaRepository` (5 queries + projection) |
| 3 | `OptionGroupRequiresProductException` → HTTP 400 mapped in `GlobalExceptionHandler` |
| 4 | `OptionGroupRepositoryPort`: `findByProductId`, `loadProductIdsByOptionGroupIds`, `replaceProductAssociations` |
| 5 | `OptionGroupUseCase`: `create(OptionGroup, List<Long> productIds, boolean required)`, `update(...)`, `findByProductId`, `loadProductIdsByOptionGroupIds` |
| 6 | `OptionGroupService`: business rule enforcement (throws on empty productIds) + retry/recover |
| 7 | `OptionGroupPersistenceAdapter`: implements new port methods via JPA + native queries + `@Transactional` replace |
| 8 | `OptionGroupController`: POST/PUT accept `OptionGroupRequest` with `productIds` + `required`; `GET ?productId=X` filter; `enrichAndMap` helper (2 bulk queries, no N+1) |
| 9 | `OptionGroupRequest` DTO: `name`, `description`, `productIds` (@NotEmpty), `required` |
| 10 | `OptionGroupResponse`: `id`, `name`, `description`, `selectionType`, `productIds` |
| 11 | `ProductController`: `GET /products/{id}` populates `optionGroupIds`; new `GET /products/{id}/option-groups` endpoint |
| 12 | `Product` domain + `ProductResponse`: `optionGroupIds` field (detail only, list stays lean) |
| 13 | `ProductOptionRepositoryPort`: `loadOptionsByProductAndGroup` batch method |
| 14 | `data.sql`: idempotent `INSERT IGNORE INTO product_option_groups` seed (5 CROSS JOIN subqueries by product name) |
| 15 | Tests: `OptionGroupServiceTest` (9 tests), updated `OptionGroupControllerTest` (7 tests), `ProductControllerTest`, `OptionGroupPersistenceAdapterSelectionProjectionTest` |

**New endpoints:**

| Method | Path | Description |
|--------|------|-------------|
| `POST` | `/api/v1/option-groups` | Create option group with product associations |
| `PUT` | `/api/v1/option-groups/{id}` | Update option group + replace product associations |
| `GET` | `/api/v1/option-groups` | List all (filters: `?search=`, `?productId=`) |
| `GET` | `/api/v1/option-groups/{id}` | Detail with productIds |
| `GET` | `/api/v1/products/{id}/option-groups` | Option groups for a product |

**Wire format (FE relevant):**

- `OptionGroupResponse` now includes `productIds: number[]`
- `ProductResponse` (detail only) now includes `optionGroupIds: number[]`
- `POST/PUT /option-groups` requires `productIds: number[]` (min 1) + `required: boolean`
- `selectionType` values: `SINGLE_CHOICE`, `MULTI_CHOICE`, `ADD_ON`, `REMOVAL`

**Migration safety:** V40 additive-only (CREATE TABLE + FKs); no existing tables modified.

**Commits:** `c3a7836`

---

## 2026-08-02 — Activity 8: Payroll Events, Settlements & Aggregation

**Outcome:** all 12 tasks completed, harness 8/8 `[OK]`, full test suite green.

**Goal:** Add daily event tracking (overtime, bonuses, deductions) and settlement (payment) recording to payroll. Events aggregate into payroll bonuses/deductions/hoursWorked/netAmount. Settlements track paid amounts against the payroll net.

**Deliverables:**

| # | Deliverable |
|---|-------------|
| 1 | V45 migration: `payroll_events` table with constraints and indexes |
| 2 | V46 migration: `payroll_settlements` table with constraints and indexes |
| 3 | V47 migration: adds `paid_amount` column to payroll table |
| 4 | `PayrollEventType` enum: OVERTIME, NIGHT_SURCHARGE, ABSENCE, BONUS_ATTENDANCE, BONUS_PERFORMANCE, DEDUCTION |
| 5 | `SettlementType` enum: DAILY, WEEKLY, BIWEEKLY, MONTHLY |
| 6 | `PayrollEvent` + `PayrollSettlement` domain records with factory methods |
| 7 | 5 input ports (Register/List/Delete events, Register/List settlements) |
| 8 | 2 output ports (PayrollEventRepositoryPort, PayrollSettlementRepositoryPort) |
| 9 | 5 application services with `@Service` annotation |
| 10 | 2 JPA entities + 2 repositories + 2 adapters + 2 mappers |
| 11 | 2 controllers: `PayrollEventController` + `PayrollSettlementController` |
| 12 | 4 DTOs: Request/Response for events and settlements |
| 13 | `/calculate` endpoint returning suggested unitRate from hourly_rate |
| 14 | `PayrollConfigBeans` updated with 5 new use case beans |
| 15 | `Payroll` domain/entity/mapper/response updated with `paidAmount` field |
| 16 | 50+ test methods across 12 test classes |

**New endpoints:**

| Method | Path | Description |
|--------|------|-------------|
| POST | `/api/v1/payroll/events` | Register event |
| GET | `/api/v1/payroll/events/{userId}/{year}/{month}` | List events for period |
| DELETE | `/api/v1/payroll/events/{id}` | Delete event |
| POST | `/api/v1/payroll/events/calculate` | Calculate suggested rate |
| POST | `/api/v1/payroll/settle` | Register settlement |
| GET | `/api/v1/payroll/settlements/{userId}/{year}/{month}` | List settlements |

**Event multipliers:**
- OVERTIME: hourly_rate × 1.5
- NIGHT_SURCHARGE: hourly_rate × 1.75
- ABSENCE: hourly_rate × -1
- BONUS_ATTENDANCE: hourly_rate × 0.5
- BONUS_PERFORMANCE: manual
- DEDUCTION: manual

**Migration safety:** V45-V47 additive-only; no existing tables modified.

**Harness:** all 8 sections `[OK]`

---

## 2026-09-08 — Activity 9: Testing Policy & Compliance

**Outcome:** all tasks completed, harness 8/8 `[OK]`, 579+ tests pass.

**Goal:** Adopt comprehensive testing policy, add Javadoc headers to all test files, fix weak assertions.

**Deliverables:**

| # | Deliverable |
|---|-------------|
| 1 | `docs/testing.md` — comprehensive testing policy for Java/Spring Boot (mutation mindset, AAA, assertions, mocking, test file headers) |
| 2 | `AGENTS.md` updated to reference `docs/testing.md` |
| 3 | `harness/harness.sh` section 6c added: verifies test headers exist, no duplicates |
| 4 | Javadoc headers added to 115+ test files (feature, expected behavior, how test works) |
| 5 | Fixed 81 duplicate headers |
| 6 | Fixed weak assertions: removed assertDoesNotThrow, added ArgumentCaptor for verify().save() |

**Harness:** all 8 sections `[OK]`

**Commit:** `4f02ccb`

## 2026-11-10 — Activity 11: API Envelope, MoneyDto & Order Total

**Outcome:** all tasks completed, harness 8/8 `[OK]`, 694 tests pass.

**Goal:** Standardize every HTTP response on one envelope, one monetary wire type, and a server-computed order total.

**Decisions (locked with user):**

| Topic | Decision |
|-------|----------|
| 2xx envelope | `{ "data": <payload>, "meta": <optional> }` |
| Errors | RFC 7807 `application/problem+json`, never wrapped |
| Rollout | all controllers, single breaking change |
| Money | one `MoneyDto` with `String amount` |
| Order total | `OrderResponse.total` as `MoneyDto` = Σ `details[].unitPrice` |

**Deliverables:**

| # | Deliverable |
|---|-------------|
| 1 | `ApiResponse<T>` + `ApiEnvelopeAdvice` (wraps all 2xx JSON exactly once; skips 204, binary, `/.well-known`, JWKS, ProblemDetail) |
| 2 | `ApiEnvelopeOpenApiCustomizer` documents the envelope with the concrete data schema |
| 3 | Shared `MoneyDto` in `infraestructure/common/dto`; analytics copy deleted; all response money fields converted |
| 4 | Dead Jackson 2 `MoneyConfig`/`MoneyJsonSerializer` retired; no domain `Money` on the wire |
| 5 | `GlobalExceptionHandler` + `UserAdvice` migrated to `ProblemDetail` (52 + 2 handlers); `ErrorResponse` deleted |
| 6 | `OrderResponse.total` computed by one shared helper used by `fromDomain` and the mapper |
| 7 | 27 web test files migrated to `$.data` / `$.detail`; new envelope/JWKS/total tests |
| 8 | `docs/contracts/api-envelope.md` for frontend coordination; architecture + analytics contracts updated |

**Coordination:** frontend must unwrap `data`, switch money to `{amount, currency}` strings, read `detail` on errors, and replace `calculateTotalPrice` with `order.total`. See `docs/contracts/api-envelope.md`.

**Harness:** all 8 sections `[OK]` (694 tests, 0 failures, 1 skipped)

**Commit:** pending

## 2026-11-10 — Activity 12: Contract Hardening (OpenAPI truth + uniform auth errors)

**Outcome:** all tasks completed, harness 8/8 `[OK]`, 715 tests pass.

**Problems reported:**
1. `/v3/api-docs` published flat 200s (`*/*` media type skipped by the customizer) — spec diverged from runtime.
2. Filter-level 401 was bodyless while application errors were RFC 7807.

**Deliverables:**

| # | Deliverable |
|---|-------------|
| 1 | `ApiEnvelopeOpenApiCustomizer` now wraps `*/*` and `application/*` (still skips JWKS/well-known) |
| 2 | `ApiDocsEnvelopeIntegrationTest` fetches real `/v3/api-docs` and fails if ANY 2xx JSON response is flat; asserts wildcard traversal + JWKS raw |
| 3 | `ProblemDetailAuthenticationEntryPoint` + `ProblemDetailAccessDeniedHandler` return `application/problem+json` with `type/title/status/detail/instance`; 401 preserves `WWW-Authenticate` |
| 4 | `ProblemDetailInstanceAdvice` adds `instance` + `about:blank` type to application errors, unifying both surfaces |
| 5 | SecurityConfig wires both handlers in all branches; security integration tests assert real 401/403 bodies |
| 6 | `docs/contracts/api-envelope.md` + `docs/architecture.md` updated (instance, auth failures, spec truth) |

**Verification:** harness all `[OK]`; 715 tests, 0 failures (1 pre-existing `@Disabled`); independent reviewer PASS.

**Note:** a dev server may still be running an older build on `:8080`; restart it to serve the corrected spec.

**Commit:** pending

---

## 2026-11-12 — Activity: fix-systemconfig-group-createdat

**Outcome:** harness 8/8 `[OK]`, MapStruct warning gone, full test suite green.

**Problem:** `compileJava` warned `Unmapped target property: "createdAt"` on `SystemConfigurationMapper.toEntityGroup(SystemConfigurationGroup)`. `SystemConfigurationGroupEntity.createdAt` was `@Column(nullable = false)` with nothing populating it, so any JPA insert of a group would send `NULL` and violate the NOT NULL constraint (the `DEFAULT CURRENT_TIMESTAMP` in `V48__create_system_configuration_groups.sql` is bypassed by an explicit NULL). Dormant only because the adapter currently reads groups, never writes them.

**Change (server-managed timestamp, mirrors `PayrollEventEntity`):**
- `SystemConfigurationGroupEntity`: added `@PrePersist protected void onCreate() { createdAt = Instant.now(); }`, column now `nullable = false, updatable = false`.
- `SystemConfigurationMapper.toEntityGroup`: `@Mapping(target = "createdAt", ignore = true)` + Javadoc explaining the entity lifecycle callback owns the field.
- New `SystemConfigurationMapperTest` (2 tests): field-by-field mapping with `createdAt` still null; `onCreate()` sets a timestamp inside a captured `Instant.now()` range.

**Verification:** `./gradlew compileJava --rerun-tasks` → no warnings at all; `./gradlew test` green; `./harness/harness.sh` all sections `[OK]`.

**Files:** 2 modified sources + 1 new test. No migrations, no domain change (domain still has no `createdAt`).

**Task breakdown:** t1-entity-timestamp (implementer).

---

## 2026-11-21 — Activities 41-45: API/frontend contract alignment

**Outcome:** clean `spotlessApply` + `checkstyleMain/Test` + full test suite green; API restarted and smoke-tested live.

Changes on the API side:

- **Errors** — new RFC 7807 handlers: password-reset/setup token invalid/expired (400), inactive/deleted user (401), schedule/payroll 404s, supply/supplier/purchase order/invalid purchase item (400/404/409), special selection not-found/invalid (404/400) and missing supply-variant unit cost (422 with `missingVariants`). Forgot-password for an unknown email now returns the documented 404.
- **Users** — worker address is optional on update (matches create); salary history is readable by admins (any worker) and by the owning worker only.
- **Payroll** — `POST /payroll` resolves `registeredBy` from the JWT (was null → DB constraint 500); new `PayrollUpdateRequest` makes `PATCH /payroll/{id}` genuinely partial; period lookups throw typed 404s.
- **Schedules** — assignment deletion is keyed by `(workerId, scheduleId)` so the client cannot target another worker's row.
- **Inventory** — `CreateSupplyVariantRequest` accepts and persists `unitCost`.
- **Special selections** — persistence now saves name/description/basePrice/active, nulls child ids before re-inserting (no more optimistic-locking 500s), links new groups to their products positionally, carries `productId` on DELETE events, and honours `active` on create.
- **System configuration** — `PUT /api/v1/config` upserts by key instead of inserting a duplicate: existing entries keep group/sort/description, new ones append to the first group. The documented `[{key,value}]` body now returns 200.
- `basePrice` allows 0 so draft products can be created before pricing; time-log schema doc corrected to `IN`.

**Verification:** `./gradlew clean spotlessApply checkstyleMain checkstyleTest test` → BUILD SUCCESSFUL. Live checks: config PUT (existing + new key), payroll create/patch, `registeredBy=1007`, 404 problem documents, reset-password invalid token 400.

## Activity 46 — spanish-user-facing-messages

- Translated every user-facing exception message, Bean Validation message and problem-detail literal that reaches the API response (order, payment, cash shift, table, catalog, schedules, payroll, analytics, settings, auth, images, seed).
- Dynamic messages keep their parameters; only the prose is Spanish. Field names, enum values, error types and statuses are unchanged. Logs and OpenAPI `@Schema` descriptions stay in English.
- Updated tests that asserted the old English text (1071 tests).
- Precondition fix: `WorkerClockControllerTest` Javadoc header now matches the harness `Tests for {@...` check.
- Verification: `./harness/harness.sh` → environment ready; all tests pass.

---

## Session archive — 2026-11-26/28 (moved from progress/current.md)

# Current Session

## Session ID

2026-11-26 — worker roster, portraits and realistic pay

## Activity

feat(seed,workers): replace the demo staff with the seven real workers, seed their shifts and
payroll, and allow a portrait when creating/editing a worker.

## Task log

- `SeedConstants`: seven `WorkerSpec` entries (ids 1011–1017) with their weekly `ShiftSpec`s,
  pay and derived gross labor totals (15.3M total / 6.5M FOH / 8.8M BOH).
- `SeedRunner`: deletes every `WORKER` user (QA included) plus its images and upload folders;
  writes schedules/time logs from the real weekly pattern; sets per-worker
  `expected_hours_per_month`; payroll hours come from the generated time logs; seeds the bundled
  portraits as three WebP variants and one `entity_images` row per worker.
- `SeedVerifier`: 7 workers, 42 payroll rows/events, 7 salary-history rows, time logs from the
  schedules, workers with images, and payroll-hours consistency.
- API: `UserResponse.imageUrl` + `GetImagesUseCase.getFirstByEntities` (batch).
- Frontend: `WorkerImage` service, portrait picker in the create/edit dialog, photo on the card.

## Notes

- Fixed the weekly patterns: Monday is closed (the reset restores it), Tue–Fri 08–22 and Sat–Sun
  08–17 are fully covered (0 coverage gaps) and every worker stays within 42 h/week.
- The seed now writes anchor-day attendance up to the seed instant (open `IN` for shifts still in
  progress) and stores `seed_logged_until`, so the "Registros de Ingreso" panel has records today.
- `./gradlew spotlessCheck checkstyleMain checkstyleTest test` green (1,074 tests).
- `./gradlew seedReset -PdbPassword=123` + `seedVerify`: 72/72 checks pass.
- Frontend `lint:check` and `vitest run`: 178 files / 1,663 tests green.

## 2026-11-27 — Floor layout API

- V73 adds the singleton `floor_layout` and one row per region (`segments_json`), with
  `ON DELETE RESTRICT` from regions to areas.
- Pure `FloorGeometry` normalizes row runs and rejects overlaps/out-of-bounds cells.
- `FloorLayoutService` validates the full document and all area references before the adapter
  replaces layout + regions in one transaction.
- `GET/PUT /api/v1/floor-layout`, admin-only, envelope response, 400 problem detail for invalid
  layouts or unknown areas.
- Verification: spotless, checkstyle and full Gradle tests green.

## 2026-11-26 — Authoritative schedule update validation

- `UpdateScheduleService` now loads the assignments of the edited schedule and re-validates
  every affected worker against their other templates: shift overlap (`ShiftOverlapException`)
  and the 42 h weekly cap (`WeeklyHoursExceededException`).
- Wired `WorkerScheduleAssignmentRepositoryPort` in `ScheduleConfigBeans`.
- Added tests for cross-template overlap, weekly-cap breach and the existing success path.

Verification: `./harness/harness.sh` green.

### Follow-up: PUT /schedules/{id} returned 500

Root cause: `ScheduleRepositoryAdapter.save` cleared every `schedule_shift` row and re-inserted it,
but `time_logs.related_shift_id` references those rows, so MySQL rejected the delete
(`fk_timelog_shift`).

Fix: the adapter now loads the managed `ScheduleEntity` and reconciles shifts in place
(exact match → same start → same end → first unused row of the day), updating times and preserving
shift ids. Only genuinely new/removed shifts are added/removed. New regression test:
`ScheduleRepositoryAdapterTest`. Live PUT verified: 200, ids preserved, move and restore clean.

## 2026-11-27 — Seeded bar workers lacked PREPARATION

- Root cause: `SeedRunner.upsertUsers` wrote `user_assigned_areas` but never
  `worker_area_activities`. The only rows came from migration V71, which maps Bar to `SERVE`
  only, so the access token had no `PREPARATION` claim and the preparation workspace returned 403
  even when the worker had the Bar area.
- Fix: after assigning areas, seed every activity configured in `area_activities` for each
  seeded worker/area (`SeedRunner.seedWorkerAreaActivities`), matching ADR-0007 ("the seed grants
  both activities to its three bar workers").
- Added `SeedVerifier` check: the three bar workers have both `PREPARATION` and `SERVE` in area 3.
- Applied a one-time insert for workers 1013/1014/1018 in the local dev DB so their existing
  assignment matches the seed.
- Verification: `spotlessApply`, `checkstyleMain`, `compileJava`, `compileTestJava` and
  `./gradlew test` green.

## 2026-11-27 — Worker 403 on every workspace (GET /tables)

- Root cause: `JustWaiterOrCashierOrAdmin` still checked the pre-V71 area types
  (`SERVICE`, `BAR`, `CASH`). After the migration the token claim carries activities
  (`PREPARATION`, `SERVE`, `CASH`), so a waiter with `SERVE` was denied `GET /api/v1/tables`;
  the global error interceptor turned that 403 into the `/forbidden` page on every worker
  landing (`/worker`, `/worker/waiter`, `/worker/kitchen`).
- Fix: security annotations now reference `AreaActivity` enum constants instead of hardcoded
  strings (`JustWaiterOrCashierOrAdmin`, `JustWaiterOrAdmin`, `JustKitchenOrAdmin`,
  `JustCashierOrAdmin`). `SecurityExpressions` accepts `AreaActivity` values, so renaming the
  enum fails at compile time instead of silently denying access.
- `RefreshPrimeCostService` also derives its FOH/BOH activity lists from `AreaActivity`.
- `SeedVerifier` builds its activity filters from `AreaActivity` and `SeedConstants.BAR_AREA`.
- Test fixtures now use `AreaActivity.*.name()` instead of literal `"SERVE"`/`"SERVICE"` etc.;
  the old literals made deny-tests pass for the wrong reason.
- Verified end to end with a real session in the running app: `/worker`, `/worker/waiter` and
  `/worker/kitchen` load with no 403; `GET /api/v1/tables` returns 200.
- Full `spotlessApply`, `checkstyleMain`, `checkstyleTest` and `./gradlew test` green.

## 2026-11-27 — Kitchen board leaked other preparation areas

- A worker assigned to Bar/PREPARATION saw every station (Cocina and Bar) because the board
  listed stations from the whole product catalogue and fetched orders without an `areaId`.
- `Kitchen.applyAssignedPrepAreas()` now scopes the board to the worker's own preparation areas:
  - a single assigned area starts the board already filtered (`area:<id>` + server-side `areaId`);
  - several assigned areas keep "Todas" but counts, tickets, station chips and line groups are
    filtered to those areas;
  - the station filter is hidden when the worker has only one preparation area, and the page
    title is "Preparación" instead of "Cocina".
- Ticket-level actions (`prepareNext`, `prepareOrder`, `markReady`) now operate per assigned area
  (`startArea` / `markAreaReady`) instead of the global order endpoints, so a Bar worker cannot
  start or finish kitchen lines from a mixed ticket.
- Tests: `kitchen.spec.ts` covers a Bar-only worker (only Bar station and only Bar lines) and the
  area-scoped ready action. Frontend lint and the full suite are green (186 files / 1,731 tests).

## 2026-11-27 — Stale access token blocked Bar actions

- After the Bar/PREPARATION row was restored, the browser still held an access token issued while
  the row was missing (`areaTypes: ["SERVE"]`). `/auth` reported the new activities, so the board
  showed Bar, but `PUT /orders/{id}/areas/3/start` returned 403 because the token claim was old.
- `Auth.loadUserInfo()` now compares the token's `areaTypes` claim with the activities returned by
  `/auth`. When they differ it refreshes once (using the stored refresh token) before the guard
  resolves, so the next request carries the current claim.
- The check only runs when the `areaTypes` claim is present and a refresh token exists; a failed
  refresh still routes to login instead of leaving a half-dead session.
- Added `auth.spec.ts` coverage: stale claim triggers exactly one `auth/refresh`; a matching claim
  triggers none.
- Verified end to end in the running app with a deliberately stale `SERVE`-only token: the page
  refreshed once and `PUT /orders/900153/areas/3/start` returned 200.
- Frontend lint and full suite green (186 files / 1,730 tests).

## 2026-11-27 — Waiter delivery, separation from preparation, READY label

- Delivery was failing with 409/500:
  - the seeded READY order had `order_details.ready = 0`, so the order-level deliver was
    rejected with `409 Todavía hay líneas sin terminar`;
  - once the lines were ready, `OrderPersistenceAdapter.save` cleared and re-added the details,
    which removed a detail that still had `order_detail_options` rows and blew up with
    `Could not set value of type Long: OrderDetailOptionId.optionId`.
- Fixes:
  - `SeedRunner` now writes `preparation_started_at`, `ready` and `ready_at` for active seed
    orders (READY has every line ready; PREPARING has a start time; QUEUE stays pending).
  - `OrderPersistenceAdapter.syncDetails` updates the managed detail rows in place instead of
    clearing the collection; selected-option rows are left untouched on preparation/delivery
    transitions, which is what caused the composite-key error.
  - Delivery endpoints are now `@JustWaiterOrAdmin` (SERVE), not `@JustOperationsStaff`; the
    Preparación board no longer renders an Entregar button or dialog. Kitchen/bar only mark lines
    ready.
  - READY is labeled `Listo` (was `Preparado`) in the kitchen and waiter boards, including the
    waiter status filter and the kitchen announcement.
- One-time data patch: order 900156's two lines were marked ready in the local dev DB.
- Verified: `PUT /orders/900156/deliver` returns 200 as a waiter (SERVE); a PREPARATION-only token
  gets 403. The waiter card shows `Listo` + `Entregar`; the kitchen board shows no deliver action.
- `./gradlew test` green; frontend lint + full suite green (186 files / 1,728 tests). Note:
  `checkstyleMain` still reports pre-existing violations in the in-progress floor-layout files.

## 2026-11-27 — Table placements

- V74 adds `floor_layout_table` with unique table and cell constraints and cascading deletes.
- `GET/PUT /v1/floor-layout/tables` validates existing tables, unique cells and enabled SERVE areas.
- Service and controller tests added; live PUT valid/invalid checks passed.

## 2026-11-27 — Operational floor map

- Added `GET /api/v1/floor-layout/map` for WORKER/ADMIN with layout + table placements.
- Waiter table picker consumes it and selects tables from the map.

## 2026-11-27 — Seed floor distribution

- `seedReset` now writes the current 40×26 plan (Cocina, Salón Principal, Bar, Entrada) from
  `seed/floor-layout.json`.
- All 20 seeded tables are placed on SERVED areas so the waiter map starts populated.

## Harness migration — two-stage model

- at: 2026-11-28T17:30:00Z
- from: v1 (shell verifier, typed activities, agent reviewer)
- engine: `scripts/harness.sh` + `scripts/harness-lib.sh` + `scripts/harness-lib.spec.sh` (bash, jq, git, gradle)
- bootstrap: `scripts/build-harness.sh`
- guard: `.opencode/plugins/harness-guard.js`
- foundation: reconstructed from the code on 2026-11-28 (`docs/planning/**`)
- docs generator: Dokka 2.1.0 (`./gradlew dokkaGenerate`), ADR-0004
- ADR: `docs/planning/adr/0001-adopt-two-stage-harness.md`
- removed: `harness/*.sh|bat`, `implementation-reviewer.md`, old `docs/{architecture,conventions,testing,verification,CHECKPOINTS}.md`
- verification: planning gates green; 20/20 fixture protocol checks; 10/10 plugin checks; gradle gates green
- approved by: pending (stage is still `planning`)

## PLANNING -> DEVELOPMENT

- at: 2026-11-28T18:11:13Z
- approved by: Jorge
- planning is closed: it cannot be re-entered.
