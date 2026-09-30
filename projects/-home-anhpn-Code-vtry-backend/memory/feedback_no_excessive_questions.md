---
name: Skip excessive brainstorming questions when spec exists
description: When a detailed spec/OpenSpec already exists, don't ask redundant clarifying questions — map the spec to the codebase and move forward
type: feedback
originSessionId: b73f8674-c951-4d84-aac6-ea1fe28a123a
---
When the user provides a detailed spec (like OpenSpec with proposal, design, tasks, and capability specs), don't re-ask questions that the spec already answers. Map the spec to the existing codebase pragmatically and propose a design directly.

**Why:** The user found excessive brainstorming questions frustrating when the spec already contains clear requirements and decisions. They want to move fast.

**How to apply:** If an OpenSpec or detailed requirements doc exists, read it, identify any genuine ambiguities between spec and codebase, resolve them with reasonable defaults, and present the design. Only ask questions for true blockers.
