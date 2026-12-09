/// Version, links and the change list shown inside the app.
library;

class AppInfo {
  AppInfo._();

  /// Keep in step with `version:` in pubspec.yaml (a test checks it).
  static const version = '1.2.2';

  static const repository = 'https://github.com/Gnanesh-2007/Vitap_nexus';
  static const releases = '$repository/releases/latest';
  static const issues = '$repository/issues';
  static const privacy = '$repository/blob/main/app/PRIVACY.md';
  static const engine = 'https://github.com/Udhay-Adithya/vitap_student_app';

  static const changes = [
    (
      version: "1.2.2",
      groups: [
        (title: "Fixed", lines: [
          "A VTOP code arriving every time you opened the app",
          "Subjects with no marks or exams being fetched again on every open",
        ]),
        (title: "New look", lines: [
          "Faculty: filter by school, A to Z headings, department on every card",
          "Mentor: one card with Call, Email and Copy number",
          "Assignments: soonest deadline first, with a next-due line",
          "Exams: a big countdown to the next exam with venue, room and seat",
          "Attendance: bigger percentages and a 75% marker on every bar",
          "Courses and Payments match the rest of the app; Payments shows what is still to pay",
          "Pages slide in instead of fading",
        ]),
        (title: "Removed", lines: [
          "Rolling numbers and the mark predictor on the Marks screen",
        ]),
      ],
    ),
    (
      version: "1.2.1",
      groups: [
        (title: "Widgets", lines: [
          "A bold new look for all six: dark cards, one strong colour each",
          "Clearer red, amber and green for attendance",
        ]),
        (title: "Also", lines: [
          "Try the app with sample data from the sign-in screen",
          "Fewer permissions",
          "Opening the app no longer syncs by itself; you choose when",
        ]),
      ],
    ),
    (
      version: "1.2.0",
      groups: [
        (title: "Fixed", lines: [
          "Timetable losing course names and faculty after VTOP added a column",
          "Exams showing a grey screen when VTOP dropped the connection",
          "A second sign-in sending a new OTP while you were typing the first",
          "Saved but empty results showing a connection error",
          "The academic calendar inventing days and holidays when VTOP could not be reached",
          "Subjects with no classes yet now appear on Home and widgets",
          "Dropped connections are retried once, with a plain message",
        ]),
        (title: "Credits", lines: [
          "Credits distribution: earned and remaining for every category",
          "Every basket inside a category",
          "Share it as a picture",
          "Saved on your phone for offline viewing",
        ]),
        (title: "Attendance and leave", lines: [
          "New Summary page with a water tank, hearts and Skip and Attend counters",
          "Leave planner with a calendar synced to VTOP",
          "Attendance warnings on Home",
          "The overall card was removed",
        ]),
        (title: "Marks", lines: [
          "Finish-on target: how much you still need",
          "Scores count up",
          "Cleaner course cards",
        ]),
        (title: "Timetable", lines: [
          "Full week view you can share as a picture",
          "Classes slide in, and the live class pulses",
        ]),
        (title: "Home", lines: [
          "A new live class card with a large room number and countdown",
          "A calmer layout with every subject folded away",
          "Search for any screen",
          "Jump to shows two rows with a button for more",
          "Pull-down sync removed",
        ]),
        (title: "Profile", lines: [
          "Sync everything with the last synced time",
          "Swipe your student pass to reveal your ID card",
          "New colour themes",
          "Tools in a grid, settings in one folding card",
          "Help, FAQ, Share, Privacy, What is new and About",
          "Replay tour removed",
          "Built-in characters removed: add your own picture to widgets",
        ]),
        (title: "Design and motion", lines: [
          "Neon colours removed, one accent colour",
          "A navigation bar with a gliding pill",
          "Campus and Social switch moved to the top left",
          "Tiles grow into their pages",
          "Placeholders while loading",
          "A line telling you when you are seeing saved data",
          "Matching headers and cards",
        ]),
        (title: "Widgets", lines: [
          "Redesigned full day timetable with clock times",
          "Softer colours",
        ]),
      ],
    ),
    (
      version: "1.1.0",
      groups: [
        (title: "Social", lines: [
          "Add friends by username, with block and report",
          "End-to-end encrypted chat",
          "Sent, delivered and read ticks, typing and unread badges",
          "Replies, reactions and delete for everyone",
          "Photos from gallery or camera, kept 30 days",
          "Free time sharing",
          "Message alerts that never show the text",
          "Warning when a friend's key changes, and a recovery code",
        ]),
        (title: "Also", lines: [
          "Any kind of emailed OTP is accepted, with Paste",
          "A full day timetable widget",
          "Unused screens removed",
        ]),
      ],
    ),
    (
      version: "1.0.0",
      groups: [
        (title: "First release", lines: [
          "Attendance, timetable, marks, exams and grades",
          "Courses, assignments, calendar, faculty and mentor",
          "Outings, payments and biometric records",
          "Exam war room, goals and CGPA calculator",
          "Home screen widgets",
          "App lock, PIN and hidden numbers",
          "Optional class and exam reminders",
        ]),
      ],
    ),
  ];
}
