# Customer-facing documentation

Docs we show customers answer one question: *can we be trusted with their money and their
data?* They are written to reassure, not to explain how the system is built — and they live
behind a boundary that only exposes a subset of the repo. These rules keep what we publish
safe to publish.

## Where they live

All customer-facing docs go in [`docs/customer/`](../customer/). **Customers are served only
this directory** — nothing above or beside it exists from their side.

⚠ Every doc must therefore be **self-contained**. No link or path may escape the directory:
no `../`, no absolute repo paths (`/src/...`), no pointers to other `docs/` subtrees or to
any repo file. Relative links *within* `docs/customer/` are fine. A link that works for us
but 404s for the customer is worse than no link.

## No internal implementation details

Don't name internal modules, file paths, service or class names, database tables, queue
names, environment variables, or how a vendor is wired in. A customer doc should read the
same whether we rewrite the backend tomorrow or not.

✅ You *may* reference **public, searchable standards and algorithms** — anything a customer
could type into a search engine and read about: TLS, AES-256, Argon2/bcrypt, double-entry
bookkeeping, SOC 2, GDPR, PCI DSS. Naming the standard builds trust; naming our code leaks
our attack surface.

## Write to what customers actually care about

Customers care that we handle their money and data correctly. For each concern a feature
touches, answer **how we guarantee it** — not just that we do:

1. **Their money is correct** — accurate amounts, rounding, and reconciliation.
2. **Their private data isn't leaked** — encryption, access control, retention and deletion.
3. **We comply with relevant regulations** — which ones apply, and how we meet them.

Cover only the concern(s) the feature actually touches. Most customer docs are scoped to a
single feature and hit just one or two of these — don't pad a doc with concerns that don't
apply.

## Writing a doc

Copy [`docs/customer/_template.md`](../customer/_template.md) to a new file in
`docs/customer/` and fill in the sections that apply (delete the rest).

## Before sharing: verify

Run the checker and fix anything it flags:

```bash
scripts/check-customer-docs.sh
```

It mechanically catches **self-containment and internal-leak violations** — escaping links
and repo-internal tokens (paths, env prefixes, module names). ⚠ It **cannot** judge prose:
whether you've described an *implementation detail* vs a *public algorithm*, and whether a
money/data/compliance claim is actually true, is a **human review** item. A clean checker
run is necessary, not sufficient — have a person read it before it reaches a customer.
