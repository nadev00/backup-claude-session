---
name: Cloudinary presigned URLs investigation
description: User wants to explore Cloudinary signed/presigned URLs for secure uploads — reference blog post saved
type: project
originSessionId: ec591613-5dec-47d1-961e-200567f5402d
---
Investigate whether Cloudinary supports presigned URLs (similar to S3 presigned uploads).

**Reference:** https://cloudinary.com/blog/signed-urls-the-why-and-how

**Why:** Currently uploads go through the backend (buffer → CloudinaryStorageProvider). Presigned URLs would let the frontend upload directly to Cloudinary, reducing backend load and latency.

**How to apply:** When user brings this up, read the blog post and evaluate whether to add a `getPresignedUrl()` method to `IStorageProvider` interface.
