# Architecture Decision Records (ADRs)

Any **significant architectural change** gets a short record explaining *why we decided
the way we did* — written when the decision is made, not reconstructed months later. The
record lets future engineers understand the reasoning, and keeps the team from
relitigating a settled decision without new information.

Artifacts live in [`docs/decisions/`](../decisions/), one file per decision named
`NNNN-<short-slug>.md` (zero-padded, e.g. `0001-worker-autoscaling.md`). Run
`scripts/new_adr.sh "<short title>"` to copy
[`_template.md`](../decisions/_template.md) to the next-numbered file.

**Numbering:** the script picks the next number off the highest local file. It can't see
what lands on `main` after you branch, so if the number collides at PR time, bump it — see
[github-hygiene.md](./github-hygiene.md).

## Principle

Beyond "what we chose," a good ADR captures four things every time:

- **The customer requirement(s) that sparked it** — the real-world need driving the
  change, so the decision stays anchored to *why*, not just *what*.
- **Options considered** — the alternatives and why they lost, so nobody re-proposes a
  rejected option without new information.
- **Limitations of the chosen approach** — the honest downsides and risks you're accepting.
- **When to revisit** — the concrete conditions (scale thresholds, new requirements, cost)
  that should reopen the decision. This turns "we'll deal with it later" into a trigger.

## The process

1. **Write the ADR when the decision is made** — during or alongside the implementing PR —
   in `docs/decisions/NNNN-<short-slug>.md` (see numbering above).
2. **Status lifecycle:** `Proposed → Accepted → (later) Superseded by <link>`. Never edit
   a decided ADR to reverse it — supersede it with a new one that links back.
3. **Keep it short** — a page or two.

### What counts as "significant"?

A new service or worker; adopting or swapping a vendor (auth, email, SMS, LLM, a social
platform); a new datastore, or a schema/boundary change that's hard to reverse; a scaling
or security-posture change. When in doubt: if a future engineer would ask "why is it like
this?", write the ADR.

## Template

The fillable template is [`docs/decisions/_template.md`](../decisions/_template.md). Its
sections: **Context** (the situation and constraints, including the customer requirement
that sparked it), **Decision** (what we're doing, specifically), **Alternatives
considered** (each option and why it lost), **Consequences** (positive, and
negative/limitations you're knowingly accepting), **Revisit when** (concrete triggers that
should reopen the decision), and optional **Implementation** and **Sources**.
