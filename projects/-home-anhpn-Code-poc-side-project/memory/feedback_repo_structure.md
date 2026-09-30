---
name: Repo structure preference - separate repos
description: User explicitly wants 2 separate repos (frontend + backend), not a monorepo, deployed separately
type: feedback
originSessionId: b9dedb9d-429c-4217-a55a-c95657043093
---
User wants separate repositories for frontend (Next.js) and backend (NestJS), deployed independently.
**Why:** Prefers clear separation and independent deployment.
**How to apply:** Design with API contracts between frontend and backend. Shared types need a strategy (e.g., OpenAPI codegen or shared npm package).
