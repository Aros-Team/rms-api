# 0004 — Dokka as the documentation generator

- Status: accepted
- Date: 2026-11-28
- Deciders: project owner

## Context

The harness requires a documentation generator: in-code documentation must be
publishable, and a decision is documented as an ADR rather than a markdown
feature spec. The stack is Java + Gradle; the code documents public symbols with
Javadoc, and Checkstyle already enforces Javadoc rules.

## Decision

Use **Dokka** (`org.jetbrains.dokka`) through Gradle:

- `./gradlew dokkaHtml` generates HTML documentation into `build/dokka/`.
- The `docsgen` gate runs at activity close and at story close, not on every save.
- Generated output is build output and is never committed.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| Javadoc only (`./gradlew javadoc`) | zero dependencies, but weaker navigation and no Markdown-friendly output |
| Both Javadoc + Dokka | duplicate generation time for the same content |

## Consequences

- One new Gradle plugin (`org.jetbrains.dokka`) with no runtime impact.
- The docblock policy is real: Checkstyle + Dokka together.
- If Dokka cannot run on a legacy module, the gate fails visibly; the fix is a
  baseline story, never a silent skip.
