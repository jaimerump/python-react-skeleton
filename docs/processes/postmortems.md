# Postmortems

When a bug is found, the fix is the **floor, not the goal**. Every non-trivial bug or
incident gets a blameless postmortem whose real output is a guardrail that makes the
*whole class* of bug impossible to ship again — not just a regression test for this one
instance.

Artifacts live in [`docs/postmortems/`](../postmortems/), one file per incident named
`NNNN-<short-slug>.md` (zero-padded, e.g. `0001-silent-scheduled-job.md`). Run
`scripts/new_postmortem.sh "<short title>"` to copy
[`_template.md`](../postmortems/_template.md) to the next-numbered file.

**Numbering:** the script picks the next number off the highest local file. It can't see
what lands on `main` after you branch, so if the number collides at PR time, bump it — see
[github-hygiene.md](./github-hygiene.md).

## Principle

A postmortem asks two questions and acts on the second:

1. **How was it introduced?** Trace it to the change, the assumption, or the gap that let
   it in.
2. **Why did no automated check catch it?** Which layer *should* have — types, lint,
   unit/integration/e2e tests, a schema constraint, code review, a checklist — and why
   didn't it?

Then the key move: **don't just add a narrow regression test — eliminate the entire
class.** A regression test prevents *this* bug from recurring; a guardrail prevents
*every bug of this shape* from ever shipping. Reach for the strongest guardrail that's
practical (the ladder below).

> This isn't hypothetical — it's why this repo's checklists exist. A fully-implemented,
> fully-tested scheduled job once shipped with **no schedule wired up**, so nothing ever
> enqueued it and zero work ran — with no error and no log line. The fix wasn't "add a
> test for that job"; it was [`adding-an-automated-job.md`](./adding-an-automated-job.md),
> a checklist that makes the silent gap impossible to miss for *any* future job.

## The ladder of guardrails

Climb as high as is practical — higher rungs fail **louder and earlier**:

1. **Make it impossible** — a type, a non-nullable column, an enum/`CHECK` constraint, an
   API shape that can't express the bad state. The compiler/DB rejects it. (In this repo:
   SQLAlchemy columns + Postgres enums/constraints, the `Job.version` optimistic-lock
   column, pydantic schemas with `extra="forbid"`, TypeScript types.)
2. **Fail it in CI** — a static check or test that asserts the invariant. (In this repo:
   `uv run lint-imports` for the `lib`/`api`/`worker` import boundaries, `ruff`, `mypy
   src`, `pytest`; on the frontend, the ESLint boundary rules and `tsc` typecheck.)
3. **Fail it locally** — a pre-commit hook so it never even reaches CI.
4. **A reusable checklist** — when the step spans systems that can't (yet) be statically
   enforced (infra + code + a registry), codify it as a checklist that lists every
   easy-to-miss step and *why each fails silently*. This is the
   [`adding-an-automated-job.md`](./adding-an-automated-job.md) pattern.
5. **A doc** — last resort; the weakest guardrail, because it relies on someone reading it.

If you find yourself writing a doc (rung 5), ask whether it could be a checklist (4) or a
CI check (2) instead. The narrow regression test is the **baseline** you add *alongside*
the class-level guardrail, not instead of it.

## The process

1. **Open a postmortem** in `docs/postmortems/` as soon as a non-trivial bug/incident is
   understood. Blameless — the target is the system that allowed it, not the author.
   When an agent drafts the postmortem it may **suggest** a severity, but a developer
   makes the final call on the severity level.
2. **Reconstruct the timeline and root cause** — the change that introduced it, the
   assumption that failed. Link the commit/PR.
3. **Diagnose the detection gap** — walk the automated layers (types → lint → unit →
   integration → e2e → review → checklist) and name which one *should* have caught it and
   why it didn't.
4. **Design the class-elimination guardrail** — pick the highest practical rung of the
   ladder; capture it as an action item with an owner.
5. **Add the regression test too** — cheap insurance alongside the guardrail.
6. **Land the guardrail** and link it from the postmortem (the PR, the new checklist, the
   new lint rule).

## Template

The fillable template is [`docs/postmortems/_template.md`](../postmortems/_template.md).
Its sections: **Summary**, **Impact**, **Timeline**, **Root cause** (how it was
introduced), **Detection gap** (why no automated check caught it), **Class of bug** (the
general shape, not just this instance), **Fix** (immediate fix → narrow regression test →
class-elimination guardrail with its ladder rung), and **Follow-ups** (owner + link each).
