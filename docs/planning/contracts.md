# Contracts

> The published surface of the API. Detailed references live in
> `docs/contracts/` and `docs/domains/`.

## HTTP envelope

- **2xx**: `{"data": <payload>, "meta": {...}?}` applied once by
  `ApiEnvelopeAdvice`. Controllers return DTOs, never the envelope.
- **4xx/5xx**: RFC 7807 `application/problem+json` with `type`, `title`,
  `status`, `detail`, `instance`. Errors are never enveloped. Filter-level
  401/403 use the same shape.
- **204 / binary / `/.well-known/jwks.json`**: not enveloped.

Reference: `docs/contracts/api-envelope.md`.

## Pagination

- Page-shaped collections: `data: {content, page, size, totalElements,
  totalPages}`.
- Unpaged collections: `data: [...]`.
- Query parameters: `page` (0-based), `size`, sort fields per endpoint.

Reference: `docs/contracts/pagination.md`.

## Money

- Every monetary value on the wire is `MoneyDto`:
  `{"amount": "123.45", "currency": "COP"}`. `amount` is a decimal **string**.
- Percentages, ratios and quantities stay numeric.
- In code, `Money`; raw `BigDecimal` is not allowed outside `common/money/`.

## Errors

| Suffix | Status |
| ------ | ------ |
| `*NotFoundException` | 404 |
| `*AlreadyExistsException` | 409 |
| `Invalid*Exception` | 400 |
| `Authentication*` | 401 |
| authorization failures | 403 |

`detail` is user-facing Spanish; identifiers and logs stay English.

## Authentication

- `POST /api/v1/auth/login` → tokens (2FA challenge when enabled).
- `POST /api/v1/auth/refresh` → new access token.
- Access token claims include `areaTypes` (worker activities: `PREPARATION`,
  `SERVE`, `CASH`).
- `GET /.well-known/jwks.json` publishes public keys for verification.
- Password reset/setup uses single-use tokens.

## Realtime

- WebSocket topics for order and alert events; payloads carry ids and the
  affected area, not full aggregates.

## Per-domain references

`docs/domains/{order,products,inventory,payroll,auth,payments,...}.md`, and the
analytics contract in `docs/contracts/analytics.md` + `analytics.yaml`.
