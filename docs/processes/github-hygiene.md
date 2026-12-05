# GitHub hygiene

How we turn a customer requirement into tracked work and close it out cleanly. The goal
is that the issue tree always reflects *why* we're building something and in *what order*,
and that merged PRs leave the tracker tidy.

## From customer requirement to an epic

Describe every new feature or requirement in terms of the **customer requirement** — the
real-world need, not the implementation. Create one **epic** per customer requirement; its
body states the requirement and the work order (below), and it tracks the issues under it.

## Issues under the epic

Break the epic into this standard series of issues:

1. **Design** — define the database schema, the interfaces between backend and frontend,
   and draft an ADR if the change is significant (see
   [architecture-decision-records.md](./architecture-decision-records.md)).
2. **Core business logic** — implement it in the backend under
   `src/app/lib/services/`, with thorough test coverage.
3. **Infrastructure** — any `.env.example`, docker, or terraform changes the feature needs.
4. **API & worker** — wire up the API routes and any worker processing, if necessary.
5. **Frontend** — the frontend work needed to make the feature usable for customers.

Not every feature needs all five (e.g. no infra change, or a backend-only feature with no
frontend). Drop the issues that don't apply.

> **Don't hard-code migration or ADR numbers in issue text** — those numbers are assigned
> when the files are created. Use `#NNNN` as a placeholder (e.g. "adds migration `#NNNN`"
> / "see ADR `#NNNN`").

## Work order (describe this in the epic)

Dependencies between the issues:

- **1 → 2**: design before business logic; these are sequential.
- **2 → {3, 4}**: once business logic lands, infrastructure (3) and API/worker (4) can
  proceed in **either order** (or in parallel).
- **4 → 5**: frontend comes after the API/worker it consumes.

```
1 ──▶ 2 ──┬──▶ 3
          └──▶ 4 ──▶ 5
```

### Splitting large features

For particularly large features, the business logic (2) and the frontend work (5) may be
split into multiple tickets along any natural split line — for example producer vs.
consumer, or admin functionality vs. end-user functionality. Keep the same ordering
constraints across the split tickets.

## Pull requests

- **Close issues explicitly.** In the PR description, close each issue the PR completes
  with its own separate line: `Closes #X` (one per issue, not a combined list).
- **Resolve ordering conflicts for sequenced artifacts.** Several kinds of file are
  sequenced off whatever is latest on `main`, and all follow the same rule: take the latest
  committed to `main` and go after it. Check when you create the file, re-check when you
  raise the PR, and **again before merging** — if something landed on `main` in the
  meantime and now conflicts, move yours above it.
  - **ADRs and postmortems** — numbered `NNNN-<slug>.md`; increment the number and rename
    the file (see [architecture-decision-records.md](./architecture-decision-records.md)
    and [postmortems.md](./postmortems.md)).
  - **Alembic migrations** — revision IDs are the same zero-padded numbers (`0001`,
    `0002`, …). A hook in `migrations/env.py` assigns the next number and chains
    `down_revision` automatically when you run `uv run alembic revision -m "..."`, so you
    don't pick the number by hand — but it only sees *your* local revisions, so it can't
    prevent a collision with something that lands on `main` after you branch. Re-check
    before merging: a conflict shows up as a duplicate number and/or divergent heads
    (`alembic heads` returns more than one); resolve it by renumbering above `main`'s
    latest **and** re-pointing `down_revision` onto it.
- **If the PR includes an ADR**, ask whether its status can be updated to **Accepted**
  (see [architecture-decision-records.md](./architecture-decision-records.md)).
- **If the PR includes a postmortem**, ask whether its status can be updated to
  **mitigated** or **resolved** (see [postmortems.md](./postmortems.md)).
- **Never change an ADR or postmortem status without explicit developer approval** — agents
  may propose the update, but the developer decides.
