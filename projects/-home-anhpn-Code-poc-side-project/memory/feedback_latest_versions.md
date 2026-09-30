---
name: Always use latest versions and Alpine images
description: User requires latest stable versions for all tech and Alpine-based Docker images for local dev
type: feedback
originSessionId: b9dedb9d-429c-4217-a55a-c95657043093
---
Always use the latest stable versions for all technologies (NestJS, Next.js, PostgreSQL, Redis, Node.js, etc.). For Docker Compose local dev, use Alpine-based images from Docker Hub for smallest footprint.
**Why:** POC should start with the newest stack — no legacy baggage.
**How to apply:** Before scaffolding, check latest stable versions. Docker images should be `*-alpine` variants (e.g. `node:22-alpine`, `postgres:17-alpine`, `redis:7-alpine`).
