# Backend framework

**This file is waiting for the stack decision.** Fill it in once the project chooses its stack.

## What goes here

Once the backend language and framework are chosen (e.g., Node.js + Express, Python + FastAPI, Go + Gin), this file will document:

- Project structure and naming conventions
- How to structure routes and middleware
- Testing patterns (unit, integration, end-to-end)
- Configuration and environment variables
- Dependency management
- Logging and error handling in the framework
- Database integration and ORM/query builder patterns
- Authentication middleware integration
- OpenTelemetry integration for traces, metrics, logs
- Build, test, and deployment commands

## Recommended sources

The source for this file depends on the stack chosen:

| Stack | Recommended source |
|-------|-------------------|
| Node.js / Express | Official Express guide + community patterns |
| Node.js / NestJS | Official NestJS documentation |
| Python / FastAPI | Official FastAPI guide + SQL Alchemy patterns |
| Python / Django | Official Django documentation |
| Go / Gin | Official Gin guide |
| Go / Echo | Official Echo guide |
| Rust / Actix | Official Actix documentation |

## See also

- API contract: `api-contract.md` (spec-first design)
- Errors: `errors.md` (RFC 9457 format)
- Auth: `auth.md` (server-side validation)
- Observability: `observability.md` (traces, metrics, logs)
