# 0003 — Money value object for all monetary values

- Status: accepted; reconstructed from the code on 2026-11-28
- Date: reconstructed 2026-11-28

## Context

Money was raw `BigDecimal` in domain models, with scale and rounding decided per
call site, and the wire sent bare numbers. `BigDecimal.divide(BigDecimal)` can
throw on non-terminating decimals, and mixing currencies was impossible to
detect.

## Decision

- `Money` (in `core/common/money/`) is the canonical monetary type in domain and
  application code.
- Division requires an explicit scale and `RoundingMode`; `HALF_UP` is the
  default.
- The wire shape is `MoneyDto {"amount": "123.45", "currency": "COP"}` with the
  amount as a decimal string.
- Raw `BigDecimal` is forbidden in `domain/` outside `common/money/`; the
  harness enforces it with a baseline for legacy files.

## Consequences

- Adding, multiplying and rounding money is consistent and testable.
- Legacy files that still use `BigDecimal` are listed in
  `docs/harness/bigdecimal-baseline.txt` and must be migrated by the baseline
  story.
