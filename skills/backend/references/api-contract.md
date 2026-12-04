# API contracts

The OpenAPI specification is the **source of truth** for the API. Code and spec must stay in sync.

## Principle: Spec-first

1. **Write the spec first.** OpenAPI defines endpoints, request/response shapes, status codes, errors.
2. **Then write tests** against the spec.
3. **Then implement** the code to pass the tests and match the spec.
4. **Review:** Breaking changes require a `!` commit and an ADR.

## Breaking changes

A breaking change is:
- Removing an endpoint
- Removing a field from a response
- Changing a field's type
- Changing HTTP method or status code
- Making a previously optional field required

**Mark with `!` in the commit** (e.g., `feat(api)!: deprecate v1 endpoints`) and **write an ADR** explaining why and the migration path.

## Versioning

This is pending: will we use URL versioning (`/v1/`, `/v2/`) or header versioning? See `docs/future/stack-decision.md`.

For now, all breaking changes are avoided or documented in ADRs.

## References

- OpenAPI spec format: <!-- link: add -->
- Errors: `errors.md`
- Observability: `observability.md`
- ADR template: `docs/adr/_template.md`
