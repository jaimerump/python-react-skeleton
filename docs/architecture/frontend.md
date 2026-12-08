# Frontend architecture (`ui/`)

A React 18 + TypeScript + Vite 6 single-page app, organized as a **feature-slice**
architecture: an application shell, self-contained feature slices, and a domain-agnostic
shared layer. Most cross-cutting concerns (auth, flags, logging, toasts) are deliberate
**stubs/seams** meant to be swapped without touching call sites — this is a skeleton.

## Layout

```
ui/src/
├── app/                  # application shell — no business logic
│   ├── main.tsx          # entry: createRoot, StrictMode, ErrorBoundary, error wiring
│   ├── App.tsx           # the ordered provider tree
│   ├── routes.tsx        # route table (lazy-loaded pages)
│   ├── AppLayout.tsx      # header + <Outlet/> shell
│   ├── pages/            # shell-level pages (e.g. LoginPage)
│   └── providers/        # app-state contexts (e.g. ViewProvider)
├── features/<domain>/    # one self-contained slice per domain
│   └── health/           # the worked example (exercises the full stack)
│       ├── api.ts        # typed fns over the shared fetch wrapper
│       ├── queries.ts    # TanStack Query hooks
│       ├── types.ts      # domain types
│       ├── pages/        # route-level screens
│       └── index.ts      # public barrel — the ONLY import surface
├── shared/               # cross-cutting, domain-agnostic
│   ├── api/              # core.ts (fetch wrapper) + errors.ts
│   ├── query/            # queryClient.ts + queryKeys.ts
│   ├── auth/             # AuthContext/AuthProvider/ProtectedRoute
│   ├── flags/            # FeatureFlagProvider + useFlag
│   ├── theme/            # ThemeProvider (light/dark)
│   ├── ui/               # shadcn-style primitives + ErrorBoundary
│   ├── hooks/            # useForm, etc.
│   ├── lib/              # cn.ts, logger.ts
│   └── styles/           # Tailwind layers + CSS-variable tokens
├── test/                 # setup.ts + test-utils.tsx (renderWithProviders)
└── e2e/                  # Playwright Page Object Model (pages/, fixtures/)
```

### Import boundaries

Enforced by `no-restricted-imports` in `ui/eslint.config.js` (the JS analog of the
backend's import-linter):

- `shared/` must never import from `features/` or `app/`.
- A feature may import `shared/` and its own slice; it reaches **another** feature only
  through that feature's public barrel (`@/features/<name>`), never its internals.
- Features must not import `app/`.

Each feature exposes exactly one `index.ts` barrel (e.g. `health/` exports `HealthPage`,
`useReadinessQuery`, and the `HealthStatus` type). Keep imports flowing through it.

## Tech stack

- **React** 18 with `<StrictMode>`; **Vite** 6 (`@vitejs/plugin-react`) for dev/build.
- **TypeScript** 5 strict, project references, `@/* → ./src/*` path alias.
- **Routing:** React Router 6 — lazy-loaded routes + `Outlet`.
- **Server state:** TanStack Query 5 over a native `fetch` wrapper (no axios).
- **Forms:** react-hook-form + `@hookform/resolvers` + zod; plus a lightweight
  `shared/hooks/useForm.ts` for trivial local state.
- **Styling:** Tailwind CSS 3 + shadcn-style primitives built with
  class-variance-authority, `clsx`, `tailwind-merge` (the `cn()` helper) and Radix.
  Theme tokens are HSL CSS variables in `shared/styles/index.css` (`:root` + `.dark`).
- **Toasts:** `sonner`.
- **Testing:** Vitest + Testing Library (jsdom) for unit/component; Playwright for e2e.
- **Linting:** ESLint 9 flat config + typescript-eslint.

## Bootstrap and provider tree

`index.html` mounts `/src/app/main.tsx`, which initializes the error-reporting seam,
registers global `error`/`unhandledrejection` listeners (the `error` handler auto-reloads
once on a stale-chunk error after a deploy), imports global CSS, and renders
`<StrictMode><ErrorBoundary><App/></ErrorBoundary></StrictMode>`.

`app/App.tsx` is the ordered provider tree:

```
FeatureFlagProvider → QueryClientProvider → ThemeProvider → TooltipProvider
  → Toaster → BrowserRouter → AuthProvider → ViewProvider → ErrorBoundary
  → <Suspense fallback=spinner> → AppRoutes
```

Order matters: `BrowserRouter` sits **above** auth/app-state so those contexts can use
`useNavigate`/`useLocation`. The single `<Suspense>` boundary serves all lazy routes.

### Routing

`app/routes.tsx` lazy-loads pages for code-splitting:

- `/login` → `LoginPage` (placeholder; auth not configured yet).
- `/` → `AppLayout` shell, with index → `HealthPage`, `account` → wrapped in
  `ProtectedRoute` (demo guard), and `*` → redirect to `/`.

`ProtectedRoute` shows a spinner while loading, redirects to `/login` (carrying
`state.from`) when unauthenticated, else renders children.

## Backend API communication

Two tiers, both over native `fetch`:

- **Tier 1 — `shared/api/core.ts`** (`fetchApi<T>()`): the single wrapper every feature
  goes through.
  - **Base URL:** `(import.meta.env.VITE_API_URL ?? '') + '/api'`. In dev `VITE_API_URL`
    is empty, so the base is `/api` and the Vite proxy forwards it; in prod set
    `VITE_API_URL` to the backend origin.
  - **Auth:** a non-React `TokenProvider` bridge (`registerTokenProvider`) supplies the
    bearer token and a refresh callback to this non-hook module.
  - **CSRF:** double-submit — echoes the `csrftoken` cookie as `X-CSRF-Token` on unsafe
    methods (pairs with the backend's `app/api/middleware/csrf.py`).
  - **Timeout:** 30s via `AbortController` → `ApiTimeoutError`.
  - **401:** refreshes the token once and retries; if still 401, dispatches an
    `app:session-expired` window event that `AuthProvider` listens for to auto-logout.
  - **Errors:** normalizes FastAPI shapes (string `detail`, 422 validation arrays, typed
    `{message, error_code}`) into `ApiError` (`shared/api/errors.ts`), whose
    `ApiErrorCode` union mirrors the backend's `ErrorCode`. Sends `credentials: 'include'`.
- **Tier 2 — per-feature `api.ts`**, e.g. `features/health/api.ts` →
  `healthApi.liveness()` / `readiness()` call `fetchApi('/health')` / `fetchApi('/ready')`.

The dev proxy in `ui/vite.config.ts` targets `VITE_PROXY_TARGET` (default
`http://localhost:8000`) and **strips the `/api` prefix**, since the backend serves
`/health`, `/ready` at the root.

## State management

- **Server state** is owned by TanStack Query. `shared/query/queryClient.ts` defines
  named `STALE_TIME` tiers, sane defaults (one retry, exponential backoff, no refetch on
  focus), and **global error surfacing** via `QueryCache`/`MutationCache` `onError` →
  Sonner toasts (per-call `meta.errorMessage` overrides, or `false` to silence).
  `shared/query/queryKeys.ts` is a central hierarchical key factory enabling prefix-based
  invalidation.
- **App-state contexts** are intentionally limited:
  - `ThemeProvider` — light/dark, toggles `.dark` on `<html>`, persists to `localStorage`.
  - `ViewProvider` — example view-mode context; the pattern to copy for selected-entity
    or view-mode state.
  - `AuthProvider` / `useAuth` — currently a **fail-open stub**: `RealAuthProvider`
    reports an unauthenticated user with a null token (no auth vendor wired in yet); a
    build-flag-gated `TestAuthProvider` returns a fixed admin user for tests/local dev.
    Handles cross-tab logout (`storage` events) and the `app:session-expired` event.
  - `FeatureFlagProvider` / `useFlag` — a no-op seam; every flag is off.

### Swappable seams

Auth, feature flags, logging/error reporting (`shared/lib/logger.ts`,
`initErrorReporting`), and toasts are all stubs designed to be replaced without touching
call sites. The error-recovery path (stale-chunk reload, global listeners,
`ErrorBoundary`) is wired once in `main.tsx`.

## Scripts and config

| Script | Purpose |
| --- | --- |
| `npm run dev` | Vite dev server (port 5173) |
| `npm run build` | `tsc -b && vite build` |
| `npm run lint` | ESLint |
| `npm run typecheck` | `tsc -b --noEmit` |
| `npm run test` / `test:watch` | Vitest |
| `npm run e2e` | Playwright |

Config lives in `vite.config.ts` (React plugin, `@` alias, dev proxy, prod console
stripping, manual vendor chunk splitting), `vitest.config.ts` (jsdom, `test/setup.ts`),
`tsconfig*.json`, `eslint.config.js` (incl. the boundary rules), `tailwind.config.ts`,
and `playwright.config.ts`.

Under Tilt (see the [README](../../README.md#getting-started)) the UI runs containerized
from `ui/Dockerfile` (`dev` target: `npm run dev -- --host 0.0.0.0`) with `ui/src/` hot-reloaded.
Compose sets `VITE_PROXY_TARGET=http://api:8000` and leaves `VITE_API_URL` empty, so the
`/api` dev proxy still works — just pointed at the `api` service instead of localhost.

Client env vars (only `VITE_`-prefixed vars reach the browser; see `ui/.env.example`):
`VITE_API_URL` (empty in dev), `VITE_PROXY_TARGET` (default `http://localhost:8000`),
`VITE_TEST_AUTH` (`true` enables in-memory test auth, dev only).

See [backend.md](backend.md) for the API this app talks to.
