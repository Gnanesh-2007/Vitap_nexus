<p align="center">
  <img src="docs/banner-v2.png" alt="VITAP Nexus" width="100%">
</p>

<p align="center">
  <a href="https://github.com/Gnanesh-2007/Vitap_nexus/releases/latest"><img src="https://img.shields.io/github/v/release/Gnanesh-2007/Vitap_nexus?label=release&color=3DDC84" alt="Latest release"></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-Dart_3-02569B?logo=flutter&logoColor=white" alt="Flutter"></a>
  <a href="https://www.rust-lang.org"><img src="https://img.shields.io/badge/Rust-on--device_engine-DEA584?logo=rust&logoColor=white" alt="Rust"></a>
  <img src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" alt="Android">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow.svg" alt="License: MIT"></a>
</p>

# VITAP Nexus

An offline-first Android client for **VTOP**, the VIT-AP University student portal. It turns your timetable, attendance, marks and exam schedule into a fast, phone-sized app, keeps them on your home screen through widgets, and helps you plan: how many classes you can skip, which grades you need for a target CGPA, and what to study before each exam.

> **Unofficial project.** VITAP Nexus is built by a student. It is not affiliated with, or endorsed by, VIT-AP University or the VTOP team. You sign in with your own VTOP account and use the app at your own risk.

<p align="center">
  <a href="https://github.com/Gnanesh-2007/Vitap_nexus/releases/latest"><img src="https://img.shields.io/badge/Download-VITAP--Nexus.apk-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Download the latest APK"></a>
</p>

## Contents

[Install](#install) · [Highlights](#highlights) · [Screenshots](#screenshots) · [Widgets](#home-screen-widgets) · [Features](#features) · [Friends mode](#friends-mode-optional) · [Architecture](#architecture) · [Build from source](#build-from-source) · [Privacy and security](#privacy-and-security) · [Roadmap](#roadmap) · [Acknowledgements](#acknowledgements) · [License](#license)

## Install

1. Open the [latest release](https://github.com/Gnanesh-2007/Vitap_nexus/releases/latest) on your phone and download **VITAP-Nexus.apk**.
2. Open the file. If Android asks, allow your browser or file manager to **install unknown apps**.
3. Open VITAP Nexus and sign in with your VTOP account.

The APK targets 64-bit ARM phones, which covers almost every Android phone sold in recent years. It is signed with a development key, so a build you compile yourself cannot be installed over it: uninstall one before installing the other.

## Highlights

| | |
| :--- | :--- |
| **Fast and offline** | Cached data appears instantly and refreshes in the background. The timetable, attendance, marks and exams stay available without a connection. |
| **No middleman** | A Rust engine signs in to VTOP and parses the pages on your device. Your VTOP data never touches a Nexus server, and there is no analytics. |
| **Direct answers** | What is happening now, whether the next class is safe to skip, and how a grade changes your CGPA. |
| **Planning tools** | Exam war room with a study plan, focus timer and streak. Goal planner for a target CGPA. |
| **Home-screen widgets** | Five widgets drawn natively, kept current by the system clock even when the app is closed. |
| **Friends (optional)** | Chat with classmates, end-to-end encrypted, and see who is free between classes. Off until you turn it on. |
| **Private by design** | The password lives in the Android Keystore. Optional app lock with biometrics or a PIN, and a mode that hides CGPA. |

## Screenshots

<p align="center"><img src="docs/app/tour-dark.png" alt="Today, attendance, timetable, marks and exams"></p>

<sub>Rendered from the application code with sample data. No real student records are shown.</sub>

## Home-screen widgets

Five Android widgets, drawn directly with `Canvas` so they look the same on every launcher. A subject keeps the same colour across all of them.

<table>
  <tr>
    <td width="33%" valign="top"><b>Day timeline</b> (4×2)<br>Current and next class, and the whole day as a live strip.<br><br><img src="docs/widgets/timetable.png" alt="Day timeline widget"></td>
    <td width="33%" valign="top"><b>Attendance</b> (4×2)<br>A ring per subject, with classes you can miss or must attend.<br><br><img src="docs/widgets/attendance.png" alt="Attendance widget"></td>
    <td width="33%" valign="top"><b>Exam countdown</b> (2×2, resizable)<br>Days to the next exam. Enlarge it for date, time, venue and seat.<br><br><img src="docs/widgets/exam-list.png" alt="Exam countdown widget"></td>
  </tr>
</table>

The set also includes a **skip check** widget (the effect of skipping each upcoming class) and a **next class** countdown. Widgets can use a translucent glass style over your wallpaper, and can show a character of your choice.

After each sync the app stores a small snapshot of your data. The widgets work out "now" and "next" from the system clock and refresh at every class start and end and at midnight. They never sign in to VTOP themselves, so they show the most recently synced data.

To add one: sign in once and let the app sync, then long-press the home screen, choose **Widgets** and pick **VITAP Nexus**.

## Features

**Home and planning**
- **Today:** live current and next class, a strip showing the day, a skip verdict, and a ring for every subject, over an animated background that reacts to touch. A calm mode in Settings freezes it to save battery.
- **Exam war room:** a day-by-day study plan built from your exam dates, your weaker subjects and the topics you add. It includes a focus timer and a daily streak.
- **Goals:** choose a target CGPA and see which grades you need, and which retakes would help most.
- **Journey:** CGPA across semesters, with a "try different grades" mode and PDF or image export.
- **Semester picker** after sign-in, showing the year of each semester, and a **day-wise attendance** view.
- Optional class and exam reminders as local notifications.

**Academics**
- **Attendance:** per-course percentages with 75% and 85% thresholds, a calculator for classes you can miss or must attend, day-wise logs and capstone attendance.
- **Timetable:** weekly view with a live indicator for the class in progress.
- **Exam schedule:** dates, slots, venues, rooms and seats.
- **Marks and grades:** component-wise marks, grade history and a CGPA calculator.
- **Courses, assignments, academic calendar, faculty directory and mentor details.**

**Campus life**
- Hostel outings with status tracking and a gate-pass PDF, biometric attendance records, and payments with receipts.

**Personalisation and security**
- A Settings screen built around a student pass, with switches for theme, pure black, hidden numbers, app lock, PIN, reminders and calm mode.
- Seven colour themes with light, dark and AMOLED modes, and a command palette for jumping to any screen.
- Widget characters: a bundled character, your own pictures, or none. Pictures you add can be removed individually or all at once.
- Biometric unlock with a PIN fallback, and in-app handling of the email OTP that VTOP may ask for.

## Friends mode (optional)

A private, invite-by-username layer for you and your classmates. It is off until you create a Social account in the app, and everything else in Nexus works without it.

- **Requests by username.** Nobody appears in your list until they accept. You can block and report.
- **End-to-end encrypted chat.** Messages are encrypted on your phone (X25519, HKDF-SHA256, AES-256-GCM) and only your friend's phone can read them. The server stores ciphertext.
- **Chat that feels finished:** sent, delivered and read ticks, typing indicator, unread badges, replies, emoji reactions, and delete for everyone.
- **Photos.** Send from the gallery or camera. They are resized and encrypted on your phone, can be saved to the gallery, and expire after 30 days.
- **Free time.** Let a friend see the hours you are in class, and see who is free right now. Subjects and rooms are never shared, and the hours are encrypted like chat.
- **Message alerts.** A push notification says who wrote, never what. The text is only ever decrypted on your phone.
- **Safety.** A warning appears if a friend's encryption key changes, and a recovery code restores your account, friends and history on a new phone.

It is Android only, and one account lives on one phone at a time. The full list of what the server can and cannot see is in [PRIVACY.md](app/PRIVACY.md). To run your own server, use [`app/supabase/schema.sql`](app/supabase/schema.sql) and follow [`app/supabase/PUSH_SETUP.md`](app/supabase/PUSH_SETUP.md).
## Architecture

```
┌──────────────────────────────────────────────────────────────┐
│                       Flutter app (Dart)                     │
│   Screens · Riverpod providers · Stale-while-revalidate cache│
│   Secure and local storage · Theming · Fragment shaders      │
└───────────────┬──────────────────────────────┬───────────────┘
                │ flutter_rust_bridge          │ SharedPreferences snapshot
                ▼                              ▼
┌───────────────────────────────┐   ┌─────────────────────────────┐
│   lib_vtop (Rust, on-device)  │   │  Android home-screen widgets │
│   Sign-in · captcha · session │   │  Kotlin and Canvas rendering │
│   HTML parsing to JSON        │   │  Alarm-driven refresh        │
└───────────────┬───────────────┘   └─────────────────────────────┘
                │ HTTPS
                ▼
        VTOP (VIT-AP student portal)
```

- **Rust engine.** Handles sign-in (including captcha and OTP), fetches the pages and parses them into JSON, natively on the device.
- **Offline-first cache.** Each feature has its own freshness window, for example 15 minutes for attendance and 8 hours for the timetable. The interface shows cached data first, then refreshes.
- **Single-flight sign-in.** Several screens asking at once share one VTOP sign-in, which avoids duplicate logins and duplicate OTP emails.
- **Pure, tested logic.** The skip verdict, grade planner, study plan and semester grouping are plain Dart modules with unit tests.
- **Friends backend.** An optional Supabase project (anonymous sign-in, row-level security, realtime for typing and read signals, private storage for photos) plus one edge function that sends push alerts through Firebase. It is the only server Nexus ever talks to, and only when you use Friends mode.
- **Widgets.** The app writes a compact JSON snapshot. Kotlin draws each widget to a bitmap, and a JVM test renders every widget to PNG for the images above.

| Layer | Technology |
| :--- | :--- |
| Application | Flutter, Dart 3, Riverpod, Dio, flutter_animate, Lottie, a GLSL fragment shader |
| Native engine | Rust ([`lib_vtop`](#acknowledgements)), `reqwest`, `flutter_rust_bridge` |
| Storage | `flutter_secure_storage`, `shared_preferences` |
| Documents | `pdf`, `printing`, `share_plus`, `open_filex` |
| Widgets | Kotlin, `AppWidgetProvider`, `Canvas`, Robolectric (preview rendering) |

```
.
├── app/            The Flutter application
│   ├── lib/        Screens, providers, services, theme and pure logic
│   ├── shaders/    GLSL fragment shaders
│   ├── rust/       lib_vtop, the on-device VTOP engine
│   ├── android/    Android host app, including the home-screen widgets
│   └── assets/     Images, animations and bundled data
├── docs/           Images used in this document
└── src/, api/,     Legacy FastAPI gateway from the first version of Nexus.
    vitap_vtop_client/   The current application does not use it.
```

## Build from source

**Requirements:** Flutter (Dart `^3.12.2`), a Rust toolchain from [rustup](https://rustup.rs), and the Android SDK with NDK `28.2.13676358`. The Rust library is built automatically as part of the Android build.

```bash
git clone https://github.com/Gnanesh-2007/Vitap_nexus.git
cd Vitap_nexus/app

flutter pub get
flutter run        # on a connected device or emulator
```

```bash
# Release build (arm64 covers nearly all current phones)
flutter build apk --release --split-per-abi --target-platform android-arm64

# Static analysis and tests
flutter analyze lib
flutter test

# Render every widget to PNG without a device
cd android && ./gradlew :app:testDebugUnitTest --tests "*WidgetRenderTest*"
```

## Privacy and security

- **Direct connection.** The app talks to VTOP from your device. Your VTOP data never goes through a Nexus server, there is no analytics, and signing in needs no account with this project. Only the optional Friends mode uses a server, and it cannot read your messages or any VTOP data (see [PRIVACY.md](app/PRIVACY.md)).
- **Local storage.** Credentials and cached data stay on the device. Credentials are sent only to VTOP, when signing in.
- **Password storage.** The saved password is held in the Android Keystore (`flutter_secure_storage`) and nowhere else. If the Keystore is unavailable, it stays in memory for that session and you sign in again at the next launch. Older installs that kept a plain copy are migrated and the copy is deleted.
- **Reminders.** Local notifications scheduled on the device. They are off by default and ask for notification permission only when you turn them on.
- **App lock and privacy mode.** Require biometrics or a PIN to open the app, and hide CGPA and credits on screen.

If you find a security problem, please contact the maintainer privately rather than opening a public issue.

## Roadmap

- [x] Password stored only in secure storage
- [x] Class and exam reminders (optional)
- [x] Goal planner, exam war room with focus timer and streak
- [x] Friends mode: encrypted chat, photos, reactions, free-time sharing, message alerts
- [ ] Daily study reminder for the war room
- [ ] Class notes vault
- [ ] Leave planner: projected attendance for a planned absence
- [ ] End-of-semester summary
- [ ] Group chats and message search
- [ ] iOS home-screen widgets (SwiftUI)

## Acknowledgements

- **[`lib_vtop`](app/rust)**, the Rust engine for VTOP, originates from [Udhay-Adithya/vitap_student_app](https://github.com/Udhay-Adithya/vitap_student_app) by the VIT-AP student community and is licensed under **Apache-2.0** (see [`app/rust/LICENSE`](app/rust/LICENSE)). Nexus builds on that work.
- The rest of the application, including the interface, navigation, widgets and planning tools, was written for this project.
- The bundled Naruto character artwork is third-party material and is not covered by this project's MIT licence. Other character packs are not included in this repository. Replace the artwork with your own, or choose "None" under Settings, Your character, before redistributing a modified build.

## License

The Nexus application code is released under the **MIT License**; see [LICENSE](LICENSE). The bundled `lib_vtop` crate keeps its own Apache-2.0 licence.
