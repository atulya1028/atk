# NovTek ATK — Complete System Guide, Story & Change Report

> [!NOTE]
> Written in plain, approachable language from Day 1 (`5706713`, Nov 16, 2026) through the live release (`cd67790`, Dec 2, 2026) running on AWS EC2 at `http://novtekatk.51.20.4.247.nip.io/`.

---

## Welcome to NovTek ATK (The Big Picture)

**NovTek ATK** is a multi-role digital healthcare & clinical screening platform that connects three groups of people on one shared system:

- **Patients:** Sign in once with email + password (or register with email OTP verification), complete their personal profile, choose between **Addiction Assessment** or **Mental Health** check-ins, track every assessment's score and status in **View Progress**, and stay signed in until they log out.
- **Doctors (Clinicians):** Sign in with email + password (or OTP-verified registration), review patients within their assigned pincodes/postcodes, inspect critical clinical alerts, filter cohorts (`Area`, `Critical`, `All`), and manage their clinician profile.
- **Administrators:** Sign in with master credentials (`POST /auth/admin/password`), monitor live KPIs and risk distributions, manage doctors/participants/submissions, edit survey questions and threshold rules (`unlockScore` / `criticalValue`), inspect audit logs, and run AWS cloud & SMTP diagnostics.

---

## 1. Tech Stack — What Powers NovTek ATK

| Layer | Technology Used | Why It Is Here (In Plain Terms) |
| :--- | :--- | :--- |
| **Client App** | **Flutter** (Dart SDK `^3.14.0`) — Web, Android & iOS | One shared app codebase builds the hosted website, Android APK, and iOS app with Material 3 + custom `Inter` typography and [novtek_brand_widgets.dart](file:///Users/atulyaagrawal/Desktop/atk/app/lib/common/widgets/novtek_brand_widgets.dart). |
| **Reactive State** | `flutter_bloc: ^9.1.1` + `StreamController.broadcast()` + `StreamBuilder` | Every interactive screen updates directly through typed streams (`0` remaining `setState` calls in `app/lib`), keeping tab switches, search filters, dropdowns, and live refreshes fast and predictable. |
| **Motion & Feedback** | `lottie: ^3.8.2` + [lottie_progress_widgets.dart](file:///Users/atulyaagrawal/Desktop/atk/app/lib/common/widgets/lottie_progress_widgets.dart) | Smooth animated loaders, determinate survey progress bar (`LottieLinearProgressBar`), and completion checkmarks across portals. |
| **Persistent Token Storage** | `window.localStorage` (Web) + `shared_preferences: ^2.3.5` + `flutter_secure_storage: ^9.2.4` ([app_storage.dart](file:///Users/atulyaagrawal/Desktop/atk/app/lib/patient/services/app_storage.dart)) | Keeps user tokens safely stored across refreshes and restarts without timing out, and wipes them only when clicking **Log out**. |
| **API Server** | **Node.js `v22`** + **Express `^5.1.0`** ([server.js](file:///Users/atulyaagrawal/Desktop/atk/backend/express_server/server.js)) | Handles REST JSON endpoints, password hashing (`crypto.scrypt`), non-expiring JWT authentication (`jsonwebtoken`), OTP verification, clinical scoring, and serves the compiled Flutter Web bundle from `app/build/web`. |
| **Database & ORM** | **PostgreSQL** + **Prisma `7.10.1`** + `@prisma/adapter-pg` ([schema.postgres.prisma](file:///Users/atulyaagrawal/Desktop/atk/backend/prisma/schema.postgres.prisma)) | Stores users (`password_hash`), patients, doctors, admins, OTP challenges, refresh tokens, survey sections/questions, submissions, wellbeing check-ins, and system settings. |
| **Email Gateway** | `nodemailer: ^10.6.0` ([config.js](file:///Users/atulyaagrawal/Desktop/atk/backend/express_server/config.js)) | Sends 6-digit email verification OTPs during registration and email notifications on high-risk clinical alerts. |
| **Cloud Infrastructure** | **AWS EC2 (`51.20.4.247`)** + **Nginx (`:80`)** + **PM2 (`novtek-atk`)** | Nginx forwards HTTP traffic to Express on `:8080`, managed reliably by PM2 without Docker overhead. |

---

## 2. How Data Flows Through the System

### A. App Startup, Persistent Login & Password Authentication
1. **Instant Dashboard Bypass (`SessionRouter`):** Before `runApp(...)` even renders a widget, [main.dart](file:///Users/atulyaagrawal/Desktop/atk/app/lib/main.dart) calls [session_router.dart](file:///Users/atulyaagrawal/Desktop/atk/app/lib/common/services/session_router.dart) to read `localStorage` / `SharedPreferences`. If a Patient, Doctor, or Admin token is already saved, the app jumps **straight to their dashboard** — never flashing the welcome slider or login page.
2. **Sign-In vs OTP-Verified Registration:**
   - **Sign-In:** Email + Password -> `POST /auth/login` -> server verifies `scrypt` password hash (`crypto.timingSafeEqual`) -> returns persistent JWT + refresh token (`no expiresIn timeout`, `ignoreExpiration: true` in [auth.js](file:///Users/atulyaagrawal/Desktop/atk/backend/express_server/middleware/auth.js)).
   - **Register (Email Verified by OTP):** User fills Email -> Password -> Confirm Password -> taps **Send OTP** (`POST /auth/send-otp` with `purpose: "register"`) -> enters 6-digit code -> taps **Register** (`POST /auth/register`). PostgreSQL locks the email (`pg_advisory_xact_lock`), validates the HMAC-SHA256 OTP (`max 5 attempts`), hashes the password with `scrypt`, and issues a session.

### B. Clinical Assessments, Screen Separation & View Progress
1. **Path-Specific Home Screens:**
   - **Addiction Assessment (`/addiction`):** Displays only Addiction-track actions (**Initial Assessment** Start/Resume/Retake + **Detailed Assessment** once unlocked).
   - **Mental Health (`/mental_health`):** Always displays only **Mental Assessment** Start/Resume/Retake (with no Initial Assessment card cluttering it).
2. **Smart Survey Execution & Return to Dashboard:**
   - Questions dynamically hide/show based on patient gender and conditional branching ([scoring.js](file:///Users/atulyaagrawal/Desktop/atk/backend/express_server/services/scoring.js)). Users can step **Previous / Next** cleanly, edit answers, and submit via `POST /v1/surveys/:id/complete`.
   - After finishing **Initial Assessment**, the app routes **directly back to the dashboard** without interrupting by auto-launching Mental Assessment.
3. **Complete View Progress Summary:**
   - Across `HomePage`, `AddictionAssignmentPage`, and `MentalHealthPage`, the **View Progress** tab renders `AssessmentProgressSection` showing **Initial Assessment**, **Mental Assessment**, and **Detailed Assessment** with live status (`Completed`, `In Progress`, `Not Started`, `Unlocked`, or `Locked`) and preserved completed scores during retakes.

### C. Doctor & Admin Operations
- **Doctor Portal:** Fetches `/doctor/patients` scoped to the clinician's pincodes (`servicePincode`) with stream-driven filtering (`Area`, `Critical`, `All`) and cache-busted manual refresh.
- **Admin Portal:** Manages Submissions, Doctors, Participants, Analytics & Trends, Survey Editor (live threshold & question management), Audit Logs, and AWS Cloud Diagnostics.

---

## 3. Updates & Milestones ("Updation" From Start to Today)

1. **Phase 1 — Foundation & Survey Engine (`Nov 16 – Nov 20`):** Initial Flutter + Node/Express + Prisma scaffolding, section grouping on Initial survey, SvelteKit/Admin full CRUD integration, and local/LAN support.
2. **Phase 2 — Branding, Visual Polish & AWS Migration (`Nov 21 – Nov 24`):** Minimalist NovTek logo suite & `Inter` font integration, Docker removal in favor of native PM2 + PostgreSQL on AWS EC2 (`ade88a2`), master-password Admin auth, dynamic Start/Retake action titles, and release APK builds.
3. **Phase 3 — Navigation, Branching & Responsive Overhaul (`Nov 27 – Dec 1`):** Back/Next answer editing, conditional branching, Patient first-name greeting (`Welcome, Atulya`), responsive Admin sidebar drawer, Doctor header profile dropdown, Lottie animated loaders/progress bars (`LottieLinearProgressBar`), and `Save Changes` button sizing (`height: 40`, `radius: 10`).
4. **Phase 4 — Auth Modernization, Zero Timeouts, Streams & UX Polish (`Dec 1 – Dec 2`):**
   - Full QA hardening (`b213535`)
   - Patient & Doctor **Password Sign-In** + **Email -> Password -> Confirm Password -> OTP + Send OTP Register** flow (`e37db55`)
   - Legacy passwordless backfill (`Atulya@123` hashed with `scrypt` only on the 7 legacy `user`/`doctor` rows with `password_hash = NULL`; existing passwords and `admin` password untouched)
   - Persistent `localStorage` + `SharedPreferences` sessions with **zero timeout** (`d545706`) & direct **slider bypass to dashboard** for all three panels (`70991c5`)
   - Direct return to dashboard after Initial Assessment completion (`9b9e2fc`) and strict screen separation between Addiction & Mental cards (`6e5e577`)
   - Full conversion of every remaining `setState` value to `StreamBuilder` + simplified `Log out`-only Patient profile dropdown (`6d0d1b8`)
   - Unified **View Progress** card displaying every assessment status and score across all Patient dashboards (`cd67790`).

---

## 4. Bugs, Errors & Corrections ("Correction")

- **Duplicate / Confusing Clinical Prompts & Scoring Bugs:** Retired duplicate withdrawal Q72; prevented age numeric prompts (`Q1`, `Q59`) from inflating addiction risk scores; fixed female-only conditional questions (`pregnancy`) when gender was unknown.
- **Admin & Doctor Portal Data Bugs:** Fixed male/female demographic aggregation counts; normalized clinician name mapping & prefill in Admin Edit Doctor modal; prevented `RangeError` when participant name is blank.
- **Security & Session Fixes:** Locked production CORS/CSP allowlists (`isAllowedOrigin`), enforced server-side answer validation (`isAnswerValid`), added PostgreSQL advisory transaction locks on OTP and refresh rotation, fixed Doctor sign-out redirecting to `/doctor` instead of `/login`, and removed JWT `1h` expiration + network-failure token clearing so sessions stay logged in until manual logout.
- **Responsive Overflow & Startup Redirect Fixes:** Resolved desktop/tablet/phone (`360px` & `1.3x` large text) layout overflows including the narrow-phone Register `OTP + Send OTP` row (`FittedBox` + constrained constraints), and moved session detection before `runApp` via `SessionRouter` so logged-in users never flash the intro slider.
- **Eliminated `setState` Bottlenecks:** Replaced all 34 remaining `setState` / `FutureBuilder` spots across `ProfileScreen`, `LoginPage`, `MentalHealthPage`, `ProfileSetupPage`, `DoctorDashboardPage`, and `AdminDashboardPage` with broadcast `StreamController` + `StreamBuilder` (`ZERO setState calls` left in `app/lib`).

---

## 5. Git Commit History (`61` Commits: `5706713` → `cd67790`)

> Every single commit from initial creation (`2026-11-16`) through the latest production release (`2026-12-02`) is verified below from `git log`.

| Hash | Date | Summary |
| :--- | :--- | :--- |
| `cd67790` | 2026-12-02 | Show all assessment statuses and scores in View Progress across all patient dashboards |
| `6d0d1b8` | 2026-12-02 | Stream every reactive state value via StreamBuilder and keep Log out only in patient profile dropdown |
| `6e5e577` | 2026-12-02 | Keep Initial Assessment and Mental Assessment cards on their respective screens only |
| `9b9e2fc` | 2026-12-02 | Return directly to dashboard after initial assessment completion |
| `70991c5` | 2026-12-02 | Redirect logged-in users directly past slider to dashboard across all panels |
| `d545706` | 2026-12-02 | Persist sessions in local storage/preferences with no session timeout |
| `e37db55` | 2026-12-02 | Add password sign-in and OTP registration for patient and doctor panels |
| `b213535` | 2026-12-01 | fix(qa): resolve backend security, scoring, and frontend portal bugs across roles |
| `0fd04d8` | 2026-12-01 | style: set patient Save Changes button height 40 and radius 10 |
| `9372b43` | 2026-12-01 | feat: replace linear progress bars with LottieLinearProgressBar |
| `00487ea` | 2026-12-01 | feat: add Lottie loading, determinate progress, and completion animations across portals |
| `4d97a35` | 2026-12-01 | fix(doctor): add loading indicator, cache-busting, and feedback to dashboard refresh |
| `f8162ae` | 2026-12-01 | Remove patient dashboard back button and reset stack on path selection |
| `33636f9` | 2026-12-01 | Fix remaining responsive overflows across Doctor and Admin portals and expand viewport tests |
| `46d24b6` | 2026-12-01 | Move admin header navigation choices into responsive sidebar |
| `a176a07` | 2026-12-01 | Improve responsive layout across mobile, tablet, and desktop views |
| `9f7f8b9` | 2026-11-30 | feat: add header profile dropdown with logout to Doctor and Admin dashboards |
| `3366386` | 2026-11-30 | fix(doctor): remove back button from Doctor Dashboard header |
| `89780ed` | 2026-11-30 | fix: hide Next button on the last survey question |
| `aa3fa24` | 2026-11-30 | feat: replace survey header back button with home button returning to dashboard |
| `d64419c` | 2026-11-30 | fix(admin): remove back and logout buttons from Admin Dashboard header |
| `3d55fb2` | 2026-11-30 | fix: remove logout button from mobile AppBar when sidebar drawer is present |
| `ff2129d` | 2026-11-30 | fix: remove back button from mobile AppBar when sidebar drawer is shown |
| `d5afc6a` | 2026-11-30 | docs: add Mental Assessment Questions PDF report |
| `8d996b9` | 2026-11-30 | style: increase padding on profile setup save button |
| `02555fc` | 2026-11-30 | feat: pin Log out action at the bottom of the mobile sidebar drawer |
| `7ed3a1b` | 2026-11-30 | feat: add responsive small-screen sidebar drawer and instant Welcome <firstname> greeting |
| `c9fdf1c` | 2026-11-30 | feat: add desktop profile dropdown and responsive AppBar/BottomNav for patient dashboards |
| `2d0f5da` | 2026-11-30 | feat: allow navigating back to previous survey questions and editing answers |
| `a2ae67d` | 2026-11-30 | feat: conditional survey branching, direct mental routing without score dialogs, and patient first-name greeting |
| `1ec077c` | 2026-11-30 | chore: remove tracked macOS AppleDouble files and ignore ._* |
| `b845382` | 2026-11-29 | changes |
| `3ca60e3` | 2026-11-27 | Redesign doctor login for responsive layouts |
| `8954e84` | 2026-11-27 | refactor: fix login/threshold bugs and decouple shared UI, HTTP, and Express modules |
| `55ad06c` | 2026-11-27 | feat(ui): set patient login slogan to Continue your journey to wellness |
| `aa5ced2` | 2026-11-24 | feat: dynamic Start/Retake assessment titles across paths and auto-navigate to Mental Assessment on score > 30 |
| `ade88a2` | 2026-11-24 | feat: deploy Postgres backend and updated Flutter UI to AWS, add master password admin auth, and track Postgres schema |
| `ca8a520` | 2026-11-23 | chore(infra): completely remove Docker configurations and transition to native Node.js and PM2 runtime |
| `8b8969b` | 2026-11-23 | build(release): compile hardened release APK with resilient error handling |
| `b636a48` | 2026-11-23 | fix(resilience): eliminate unhandled FormatException and TypeError by adding safe JSON parsing across all HTTP services |
| `07308cf` | 2026-11-23 | fix(hardening): add comprehensive try-catch wrappers, timeout protections, and safe error handling across all async services and screens |
| `c85d6ff` | 2026-11-23 | fix(ui): parse and display clean first name with welcome greeting (Welcome, Atulya) |
| `1cf63f8` | 2026-11-23 | feat(ui): display only first name on home screen without welcome prefix |
| `b4240c2` | 2026-11-23 | style(ui): reduce size of 'Welcome, [name]' heading and balance header proportions |
| `4d9c796` | 2026-11-23 | refactor(ui): simplify screen backgrounds to clean, minimalist clinical layout while retaining Inter font and modern brand identity |
| `d2ef62a` | 2026-11-23 | feat(ui): add interactive ambient background mesh across all screens with cursor tracking and gentle breathing animation |
| `dbe5941` | 2026-11-23 | feat(typography): integrate Inter font family across Flutter mobile and web apps, elevate path selection and assessment UI |
| `ca83da8` | 2026-11-23 | feat(ui): elevate clinician dialogs, territory cards, and onboarding screens with Figma tokens |
| `507f52b` | 2026-11-23 | feat(branding): integrate minimalist logo into Flutter web, mobile UI, launcher icons, and update APK |
| `f3b5096` | 2026-11-23 | feat(branding): add simple, minimalist, and attractive logo suite with vector SVGs and identity boards |
| `c81f1e8` | 2026-11-23 | fix(admin): resolve male/female and demographic distribution counts across API and dashboard UI |
| `2a7e55e` | 2026-11-23 | fix(admin): resolve clinician name mapping, prefill edit modal, and deploy to AWS |
| `1363fd5` | 2026-11-21 | fix(mobile): enable cleartext traffic, target AWS cloud server by default, and update APK |
| `1dc1333` | 2026-11-21 | fix(mobile): resolve physical device socket timeout with LAN IP fallback and server settings UI |
| `8bb0115` | 2026-11-20 | feat(app): enhance admin dashboard and patient client for local port 3000 compatibility |
| `dc83867` | 2026-11-20 | chore: optimize backend scripts with npx |
| `e66e1d5` | 2026-11-20 | feat: integrate ezyZip SvelteKit Admin Panel, full CRUD, AWS deployment, and presentation slides into ATK project |
| `d70cc55` | 2026-11-18 | fix(backend): retire duplicate withdrawal question Q72 and prune sync bank |
| `51e539b` | 2026-11-18 | feat(app): add section progress and question grouping to initial survey |
| `78209d7` | 2026-11-18 | Some Changes |
| `5706713` | 2026-11-16 | first commit |

---

## Verification Snapshot (Latest Production Build)
- **Backend (`node --test`)**: **6/6** unit tests passing (`scoring.js`, `config.js`, `auth.js` scrypt & non-expiring JWT checks).
- **Flutter Static Analysis (`flutter analyze`)**: **0 issues**, **0 remaining `setState` calls** in `app/lib`.
- **Flutter Chrome Widget Suite**: **27/27** tests passing across 5 viewports (`360px` to `1440px` + `1.3x` text scale).
- **Live Cloud Deployment (`http://novtekatk.51.20.4.247.nip.io/`)**: `200 OK` on `/` and `{"status":"ready"}` on `/health/ready` managed by PM2 `novtek-atk`.
