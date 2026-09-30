# LEARNING.md

Lessons picked up while working, reviewed bi-weekly.

Each entry: the concept and the research behind it. At review time, mark each
entry as Keep, Promote (move into a CLAUDE.md as a standing rule), or Drop.

---

## 2026-09-29 - Name functions after purpose, not current fields

**Concept:**

1. Name a function after *what* it is for, not *how* or *which fields* it
   touches today. A field-level name goes stale the moment a second field is
   added.
2. One word per concept. If the codebase already uses one word for an idea
   (e.g. "enrich"), do not introduce a synonym (e.g. "overlay") for the same
   idea elsewhere.
3. When sibling helpers differ only by input shape, let the name say the shape
   (e.g. "Orders" for a list vs "PaginatedOrders" for a page result), instead
   of near-synonyms like "OrderList" vs "Orders".
4. YAGNI does not forbid good naming. Do not build a generic mechanism for
   guessed future needs, but do pick names that stay true when the code grows.
   Making code easier to change is not a presumptive feature.

**Research:**

- Martin Fowler, Function Length: "name the function after that 'what'", so
  that "the purpose of the function leaps right out at you".
  https://martinfowler.com/bliki/FunctionLength.html
- Martin Fowler, Yagni: "Yagni only applies to capabilities built into the
  software to support a presumptive feature, it does not apply to effort to
  make the software easier to modify."
  https://martinfowler.com/bliki/Yagni.html
- Google TypeScript Style Guide: names "must be descriptive and clear to a new
  reader". https://google.github.io/styleguide/tsguide.html
- Robert C. Martin, Clean Code, ch. 2 "Meaningful Names" ("Pick One Word per
  Concept"). Book, not fetched.

**Review status:** pending
