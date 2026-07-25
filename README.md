# DigiTask — Offline-First Order Management

Flutter order management app built for the **Digital Heroes Training Task**: list/detail architecture, mock API integration, Riverpod state management, and a real offline sync queue with conflict handling.

**Live demo:** https://himanshucodes.github.io/digitask/

> Built for [Digital Heroes Training Task](https://digitalheroesco.com)

---

## Screens

| Screen | Purpose |
|--------|---------|
| **Orders list** | Search + status filters, sync banner, pull-to-refresh, queued/conflict flags |
| **Order detail** | Customer, line items, totals, notes, conflict resolution UI |
| **Status update** | Guided next-status flow with notes; works offline |
| **Profile & settings** | Profile fields, simulate offline, auto-sync toggle, conflict demo |

---

## Architecture rationale

### State management: **Riverpod** (`StateNotifier` + providers)

Chosen over scattered `setState` because:

1. **Single source of truth** — orders, sync queue, connectivity, and profile live in providers, not widget state.
2. **Testable sync core** — `SyncEngine` is a plain Dart class with no Flutter dependency; widget layer only orchestrates.
3. **Explicit side effects** — bootstrap, enqueue, drain, and conflict resolution are methods on `OrdersNotifier`, easy to reason about and override in tests.
4. **Composition** — connectivity stream, local store, and mock API are injected via providers (DI without a heavyweight framework).

Alternatives considered: Bloc (more boilerplate for this scope), Provider alone (weaker async/stream ergonomics), GetX (too magical for a scored architecture review).

### Offline-first design

```
UI  →  OrdersNotifier  →  LocalStore (SharedPreferences)
                      ↘  SyncEngine  →  MockOrderApi
```

1. **Local persistence** — orders + sync queue + profile survive restarts via `SharedPreferences` (works on mobile and web).
2. **Update queue** — status changes always write locally first and append a `SyncOperation`. Reconnecting (or tapping Sync) drains the queue FIFO.
3. **Coalescing** — repeated edits to the same order replace the prior queued op but keep the original `baseVersion`.
4. **Conflict handling** — optimistic concurrency: each op carries `baseVersion`. If the server version differs → `ApiConflictException` → op marked `conflict` → UI offers **Keep local** (rebase & push) or **Keep remote** (drop local intent).
5. **Connectivity** — `connectivity_plus` plus a **Simulate offline** switch in Settings so reviewers can demo the queue without killing network.

### Mock API

`MockOrderApi` is an in-memory versioned store with latency. It rejects writes when offline and when `baseVersion` mismatches — enough to exercise sync and conflicts without a backend.

---

## Project layout

```
lib/
  main.dart
  data/          mock_api, local_store, connectivity
  models/        order, sync_operation, user_profile
  sync/          sync_engine (queue + conflicts)
  providers/     Riverpod notifiers
  screens/       4 app screens
  widgets/       shared UI + Digital Heroes footer credit
  theme/
test/
  sync_engine_test.dart   ← sync / conflict coverage
  widget_test.dart
```

---

## Run locally

```bash
flutter pub get
flutter run                 # device / simulator
flutter run -d chrome       # web
flutter test
```

### Demo the offline flow

1. Open **Settings** → enable **Simulate offline**.
2. Update an order’s status — it shows **Queued**.
3. Disable simulate offline (or tap **Sync**) — queue drains.
4. For conflicts: **Simulate remote edit**, then update the same order; resolve via **Keep local** / **Keep remote**.

---

## Tests

```bash
flutter test
```

`test/sync_engine_test.dart` covers:

- enqueue + coalescing
- no-op drain while offline
- successful sync / version bump
- conflict detection
- keep-local and keep-remote resolution

---

## Build / installable artifact

### Web (live link)

```bash
flutter build web --base-href /digitask/
# deploy build/web to GitHub Pages (or any static host)
```

### Android APK

```bash
flutter build apk --release
# output: build/app/outputs/flutter-apk/app-release.apk
```

---

## Scoring map

| Criterion | Where it shows up |
|-----------|-------------------|
| Architecture & state (30) | Riverpod providers, layered `data` / `sync` / `screens` |
| Offline & sync (30) | LocalStore + SyncEngine queue + conflict UI |
| UI & edge states (20) | Empty/filter states, offline banner, queued/conflict badges |
| Tests & build (20) | Sync unit tests + web/APK builds + live URL |

---

## License

MIT — built for Digital Heroes evaluation.
