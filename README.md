<p align="center">
  <img src="docs/media/banner.png" alt="Boda Fix: job cards for the garage floor" width="100%">
</p>

<p align="center">
  <a href="https://github.com/danielmg29/boda-fix/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/danielmg29/boda-fix/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/danielmg29/boda-fix/releases/latest"><img alt="Latest APK" src="https://img.shields.io/github/v/release/danielmg29/boda-fix?label=APK&logo=android&color=3DDC84"></a>
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter">
  <img alt="Dart" src="https://img.shields.io/badge/Dart-3.13-0175C2?logo=dart">
  <img alt="Django" src="https://img.shields.io/badge/Django-6.1-092E20?logo=django">
  <img alt="Android" src="https://img.shields.io/badge/Android-targetSdk%2036-3DDC84?logo=android">
  <img alt="Offline first" src="https://img.shields.io/badge/offline-first-F6C21D">
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-lightgrey"></a>
</p>

<p align="center">
  <b>Boda Fix</b> is the job-card app for a boda-boda garage in Kenya.<br>
  A bike comes in, the mechanic opens a ticket, adds the parts, and the rider gets an SMS when it's ready.<br>
  <b>It keeps working when the network doesn't.</b>
</p>

<p align="center">
  <img src="docs/media/demo.gif" alt="Boda Fix in one minute: sign in, the job board, a job card, a live update, offline mode, dark mode" width="300">
  <br><sub>▶️ One minute in the app. <a href="docs/media/demo.mp4">Watch the full-quality video</a>.</sub>
</p>

---

## 📚 Contents

- [Why this exists](#-why-this-exists)
- [What it does](#-what-it-does)
- [Screenshots](#-screenshots)
- [How it works](#-how-it-works)
- [Build timeline](#-build-timeline)
- [Run it yourself](#-run-it-yourself)
- [Project layout](#-project-layout)
- [Testing](#-testing)
- [Releases](#-releases)
- [Bugs worth learning from](#-bugs-worth-learning-from)
- [Licence](#-licence)

---

## 🛵 Why this exists

Otieno runs **Otieno Motors**, a garage of three people next to a busy stage. Twenty bikes a day, a
paper job book, and a basement workshop where the phone signal disappears. Riders call every hour:
*"Is my bike ready?"*

Boda Fix replaces the paper book:

| 👤 Who | 📱 What they do in the app |
|---|---|
| **Wanjiru** (front desk) | opens a job card for each bike, restocks parts, tells the rider by SMS |
| **Brian** (mechanic) | diagnoses, adds the parts he fits, marks the bike ready — even in the basement |
| **Otieno** (owner) | sees *Today at the garage*: bikes in, waiting for parts, ready, money taken |

It's also the companion project of the book **Adaptive Convergence for Android**. Every line of the
code is explained there, in plain English, step by step.

## ✨ What it does

- 🔌 **Works offline.** Every change is saved on the phone first and sent later, in order, exactly once.
- ⚡ **Updates live.** When Wanjiru marks a bike *ready*, Brian's phone shows it within a second.
- 📷 **Photos that wait.** A photo of a cracked brake disc queues like any other change and uploads when it can.
- 🔁 **Syncs in the background.** Android wakes the app every 15 minutes to send what's waiting, even when it's closed.
- 🔐 **Roles from the server.** A mechanic never sees *Invitations*, and buttons come from what the server allows.
- 🧾 **One contract.** The backend exports `contract/ac-contract.json`, and the app's screens, fields, filters and actions are generated from it.
- 🎨 **Not a generic app.** Steel checker plate, tyre tread, Kenyan number plates, rubber stamps and hazard tape. Each texture *means* something.
- 🌙 **Dark mode**, big touch targets, TalkBack labels on every plate, stamp and amount.

## 📸 Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-sign-in.png" width="200"><br><sub>Sign in</sub></td>
    <td align="center"><img src="docs/screenshots/02-today.png" width="200"><br><sub>Today at the garage</sub></td>
    <td align="center"><img src="docs/screenshots/03-jobs.png" width="200"><br><sub>The job board</sub></td>
    <td align="center"><img src="docs/screenshots/04-job-detail.png" width="200"><br><sub>A job card</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/05-parts-used.png" width="200"><br><sub>Parts used &amp; total</sub></td>
    <td align="center"><img src="docs/screenshots/06-new-job.png" width="200"><br><sub>New job (the plate types itself)</sub></td>
    <td align="center"><img src="docs/screenshots/07-parts.png" width="200"><br><sub>Parts in stock</sub></td>
    <td align="center"><img src="docs/screenshots/08-offline.png" width="200"><br><sub>No network: keep working</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/09-jobs-dark.png" width="200"><br><sub>Dark mode</sub></td>
    <td align="center"><img src="docs/screenshots/10-detail-dark.png" width="200"><br><sub>A job card, dark</sub></td>
    <td colspan="2"><b>🎨 The visual language</b><br><br>
      🟦 <b>Checker plate</b>: the garage around your work (top bars)<br>
      🟨 <b>Tyre tread</b>: where the bar meets the work<br>
      🚧 <b>Hazard tape</b>: <i>only</i> when there is no network<br>
      🎫 <b>Perforated tickets</b>: a job card torn from a duplicate book<br>
      🔖 <b>Rubber stamps</b>: every status is a word, never colour alone
    </td>
  </tr>
</table>

## 🧠 How it works

The phone never waits for the network. Screens read the **local store**, the network fills the store, and
every write goes through the **outbox**.

```mermaid
flowchart LR
  subgraph Phone["📱 Flutter app"]
    UI["Screens<br/>(generated from the contract)"]
    Store[("Local store<br/>Drift / SQLite")]
    Outbox[["Outbox<br/>UUIDv7 = Idempotency-Key"]]
    Sync["Sync loop<br/>+ WorkManager"]
    Live["Realtime client"]
    UI -- reads --> Store
    UI -- every write --> Outbox
    Outbox --> Sync
    Live -- "which records changed" --> Store
  end
  subgraph Server["🖥️ Django backend"]
    API["Operations API<br/>policies · rules · If-Match"]
    DB[("PostgreSQL<br/>+ transactional outbox")]
    Relay["Outbox relay"]
    WS["WebSocket gateway<br/>topics + replay"]
    API --> DB --> Relay --> WS
  end
  Sync -- "HTTPS, in order, retried safely" --> API
  WS -- "t:garage:m:job" --> Live
  Contract{{"contract/ac-contract.json"}}
  API -. exports .-> Contract -. generates .-> UI
```

What happens when Brian marks a bike ready in the basement:

```mermaid
sequenceDiagram
  autonumber
  participant B as Brian's phone
  participant O as Outbox (on the phone)
  participant S as Server
  participant W as Wanjiru's phone
  B->>O: "Mark ready" (no network)
  Note over B: The job shows "waiting to sync".<br/>Brian keeps working.
  O-->>S: (network back) POST /job/42/ready/<br/>Idempotency-Key, If-Match: "7"
  S->>S: rule check, version 7 → 8,<br/>event saved in the same transaction
  S-->>O: 200 + the new job
  S-)W: event: job 42 changed (seq 913)
  W->>S: GET /job/?id__in=42 (same permissions)
  Note over W: The stamp turns READY
```

## 🗓️ Build timeline

How the app was built, in the order the book teaches it. Every stage was built and tested for real on a
Windows PC with an Android emulator.

| | Stage | What got built | ✅ Proof |
|---|---|---|---|
| 🧱 | **Day 1 · The backend** | Django kernel, `Job` / `Part` / `JobPart`, rules (job numbers, totals, stock), commands, roles, phone tokens | 70 backend tests |
| 📜 | **Day 2 · The contract** | `manage.py contract export` → `ac-contract.json`, plus Dart generators for tokens and record types | contract check in CI |
| 🎨 | **Day 3 · The look** | design tokens, recipes, four textures painted in code, number plates, stamps, tickets | the component gallery, light and dark |
| 🗄️ | **Day 4 · The phone's memory** | Drift store: records, query windows, cursors; outbox; serial executor; supervisor | store tests on real SQLite |
| 🧭 | **Day 5 · The screens** | field registry, slots, list / detail / form screens, actions, Today board, sign-in, router | 10 screens against the real API |
| 🐛 | **Day 6 · The hard bugs** | CSRF on phone sign-in, a future that waited for itself, raw SQL that never told the screen | a test for every one |
| ⚡ | **Day 7 · Live & background** | WebSocket topics with replay, photo uploads through the outbox, WorkManager sync | live update on camera |
| 🚀 | **Day 8 · Ship it** | release key, signed APK, GitHub Actions CI and releases | this page |

```mermaid
timeline
  title Boda Fix, from paper book to APK
  Backend : models & rules : roles & tokens
  Contract : export : generators
  Design : tokens : textures
  Local store : outbox : paging sync
  Screens : list : detail : form : today
  Live : websockets : photos : background sync
  Release : signed APK : CI : GitHub Releases
```

## 🚀 Run it yourself

You need **Docker Desktop**, **Flutter 3.47+** and an **Android emulator** (or a phone).

```bash
# 1. the backend: API, WebSocket gateway, outbox relay, worker, Postgres, Redis
docker compose -f infra/compose.yaml up -d --build
docker compose -f infra/compose.yaml exec api python manage.py seed_demo

# 2. the app (the emulator reaches your computer at 10.0.2.2)
cd app
flutter pub get
dart run tool/gen_tokens.dart && dart run tool/gen_contract.dart
dart run build_runner build --delete-conflicting-outputs
flutter run --dart-define=DEMO=true
```

Or, with [`just`](https://github.com/casey/just): `just up && just seed && just app-gen && just run`.

**Demo garage: Otieno Motors** (password `boda-demo-2026`)

| Account | Role |
|---|---|
| `otieno@bodafix.test` | 👑 owner |
| `brian@bodafix.test` | 🔧 mechanic |
| `wanjiru@bodafix.test` | 🗂️ front desk |

## 🗂️ Project layout

```text
boda-fix/
├── backend/          🐍 Django: kernel (core/), accounts, the garage app, tests
├── contract/         📜 ac-contract.json, the one artefact both sides are generated from
├── design/tokens/    🎨 colours, type, radii, density, textures
├── app/              📱 Flutter
│   ├── lib/kernel/   ⚙️  store, outbox, sync, realtime, session, projected UI (no garage words here)
│   ├── lib/features/ 🧩 the few things the contract can't say ("parts used" on a job)
│   ├── lib/theme/    🎨 recipes + generated tokens
│   ├── tool/         🛠️  generators: tokens and contract → Dart
│   └── test/         ✅ widget, store and sync tests
├── infra/            🐳 compose.yaml, the backend image
├── render.yaml       ☁️  one-click backend deploy on Render's free plans
└── .github/workflows 🤖 ci.yml (every push), release.yml (every tag)
```

## ✅ Testing

```bash
just check        # what CI runs
```

- **Backend:** 70 tests (operations, permissions, tenancy, tokens, uploads, realtime, contract, property-based).
- **App:** widget tests (tickets, action bar, gallery in both themes), store tests on in-memory SQLite, and a sync test that proves a refresh always *finishes*.
- **CI:** both suites run on every push. The app job regenerates everything from the contract first, so a backend change that would break the phone fails before it reaches a phone.

## 📦 Releases

Every tag builds a **signed** APK on GitHub and attaches it to a release:

```bash
just release 0.2.0          # = git tag v0.2.0 && git push origin v0.2.0
```

📥 Download the latest APK from the [Releases page](https://github.com/danielmg29/boda-fix/releases/latest).
The signing key never enters the repository: it lives in encrypted GitHub secrets.

## 🐛 Bugs worth learning from

Real bugs found while building this, each now guarded by a test. The book tells each story in full.

| 🐞 Symptom | 🔍 Cause | 🛠️ Fix |
|---|---|---|
| Phone sign-in refused with **403** | Django's CSRF check on a token endpoint the phone calls without cookies | `@csrf_exempt` on token endpoints only, plus a test client that enforces CSRF |
| A list spinner that **never stopped** (the rows still showed) | `whenComplete(() => map.remove(key))` returns the removed future, so it **waited for itself** | a block body `{ map.remove(key); }` and a test that a refresh finishes |
| Parts used **never appeared** on an open job | raw `customStatement` writes don't tell Drift's live queries which table changed | every raw write goes through `write(sql, args, {tables})` |
| Live updates **dropped every 5 s** | redis-py 8 made 5 s the default read timeout, the same as Channels' blocking wait | a longer timeout for the channel layer, plus a test that it stays longer |
| The job's buttons **filled the screen** | a `Column` in a bottom bar takes all the height it's offered | `mainAxisSize: MainAxisSize.min`, plus a layout test |

## 📄 Licence

[MIT](LICENSE). Use it, learn from it, run your own garage on it. 🛵💨
