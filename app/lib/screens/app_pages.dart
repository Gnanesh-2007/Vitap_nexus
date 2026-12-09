import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';
import '../utils/app_info.dart';
import '../widgets/nexus_app_bar.dart';

TextStyle _big(double s, Color c) => GoogleFonts.bricolageGrotesque(fontSize: s, fontWeight: FontWeight.w800, color: c, height: 1.15);
TextStyle _body(double s, Color c, [FontWeight w = FontWeight.w500]) => GoogleFonts.dmSans(fontSize: s, color: c, fontWeight: w, height: 1.45);

Future<void> _open(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Couldn't open the link. It is $url")));
  }
}

class _Page extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;
  const _Page({required this.title, required this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppPalette.of(context).paper,
        appBar: NexusAppBar(title: title, subtitle: subtitle),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 6, 20, 40), children: children),
      );
}

Widget _card(BuildContext context, Widget child) {
  final p = AppPalette.of(context);
  return Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
    child: child,
  );
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _Page(title: 'Help', subtitle: 'Something broken or missing?', children: [
      _card(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Report a problem or suggest something', style: _big(17, p.ink)),
          const SizedBox(height: 6),
          Text('Say which screen, what you expected and what happened. A screenshot helps. The report is public, so hide your register number first.',
              style: _body(13, p.inkMuted)),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: () => _open(context, AppInfo.issues), icon: const Icon(Icons.open_in_new_rounded, size: 18), label: const Text('Open on GitHub')),
        ]),
      ),
      _card(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Try this first', style: _big(17, p.ink)),
          const SizedBox(height: 6),
          Text('1. You → Sync everything.\n2. Check that VTOP itself opens.\n3. Update to the newest release.', style: _body(13.5, p.ink)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => _open(context, AppInfo.releases), child: const Text('Newest release')),
        ]),
      ),
    ]);
  }
}

class FaqPage extends StatelessWidget {
  const FaqPage({super.key});

  static const questions = [
    (topic: "Basics", items: [
      ("Is this the official VIT-AP app?", "No. It is built by a student and is not affiliated with or endorsed by VIT-AP University."),
      ("Which phones does it work on?", "Android phones with a 64-bit processor, which covers almost every phone from recent years. There is no iPhone build."),
      ("How do I update?", "Download the newest APK from the releases page (You → Help) and install it over the old one. If Android refuses, uninstall first."),
      ("Does it work without internet?", "Yes for what was already saved: timetable, attendance, marks, exams and credits. New data needs VTOP."),
      ("Is it free?", "Yes. No ads and no analytics."),
    ]),
    (topic: "Signing in", items: [
      ("Is my password safe?", "It is kept in Android's secure storage on your phone and sent only to VTOP when signing in."),
      ("Why does it ask for an OTP?", "VTOP decides when to ask, for example after a while or on a new network."),
      ("The OTP is a strange mix of letters and symbols", "Type it exactly as written, or copy it from the email and tap Paste. Capitals and symbols matter."),
      ("It says my OTP is incorrect", "Use the newest email, because an older code stops working. If it still fails, tap Resend and try that one."),
      ("I changed my VTOP password", "Open You → VTOP sign-in and save the new one."),
      ("How do I switch semester?", "Tap the semester name on your student pass. The whole app follows your choice."),
    ]),
    (topic: "Data and syncing", items: [
      ("How do I know the data is live?", "You → Sync everything shows when it last synced. A line saying VTOP is unreachable means you are seeing the saved copy."),
      ("Does it sync when I open the app?", "No. It shows what was saved and only contacts VTOP when you ask: You → Sync everything, or the refresh button on a screen. The very first time, when nothing is saved yet, it loads once."),
      ("Does it sync while the app is closed?", "No. It syncs while the app is open."),
      ("Why is something blank or old?", "The app reads VTOP's pages. When VTOP is down you see the saved copy, and when VTOP changes a page the app needs an update."),
      ("It says VTOP closed the connection", "That is VTOP dropping the request. Try again, or switch between Wi-Fi and mobile data."),
      ("Why do my marks look empty?", "Nothing may be published yet. Compare with VTOP."),
    ]),
    (topic: "Attendance and leave", items: [
      ("How is \"you can miss\" worked out?", "It is how many classes in a row you can skip and still be at 75% or more."),
      ("Where is the bunk calculator?", "Tap a subject on Attendance. The Summary page has Skip and Attend counters."),
      ("How does the leave planner work?", "Tap the suitcase on Attendance, then the day you leave and the day you are back. It uses your timetable and the VTOP academic calendar."),
      ("How accurate is the leave planner?", "It is an estimate: one timetable entry counts as one class, and it starts from today. Treat anything close to 75% as risky."),
      ("What do the hearts mean?", "Each heart is a class you can still afford to miss."),
    ]),
    (topic: "Marks and credits", items: [
      ("What is \"finish on 80 out of 100\"?", "It shows how much you need from what is not yet marked to reach that total. It does not predict your grade, which can depend on the class."),
      ("Where are my credits?", "You → Credits. Tap a category to see its baskets, and use the share button for a picture."),
      ("Can I change my marks in the app?", "No. Marks come from VTOP."),
    ]),
    (topic: "Timetable and widgets", items: [
      ("How do I share my timetable?", "On Timetable, tap the share button to see your whole week and send it as a picture."),
      ("How do I add a widget?", "Long-press your home screen, choose Widgets and pick VITAP Nexus."),
      ("The widget is not updating", "Open the app once to sync. On phones that restrict background work, set the app's battery use to Unrestricted."),
      ("Can I put a picture on my widgets?", "Yes. You → Settings → Widget picture, then choose one from your gallery."),
    ]),
    (topic: "Social", items: [
      ("Do I have to use Friends mode?", "No. It is off until you create a Social account."),
      ("How do I add a friend?", "Send a request to their username. You can chat once they accept."),
      ("Can others read my chats?", "Messages and photos are encrypted on your phone. The server sees who talked to whom and when, but not the words."),
      ("What is the recovery code?", "It brings back your account and chats on a new phone. Keep it private. Without it and the old phone, the account cannot be recovered."),
      ("How long do photos stay?", "30 days. A friend can still save or screenshot one."),
      ("Why are message alerts late?", "Some phones delay them to save battery. Set battery use to Unrestricted."),
    ]),
    (topic: "Privacy and looks", items: [
      ("Where is my ID card picture?", "Swipe your student pass sideways. The picture is kept only in this app on your phone and is never uploaded."),
      ("How do I lock the app?", "You → Settings → App lock or PIN."),
      ("How do I hide my CGPA?", "Tap the eye on your student pass."),
      ("How do I change colours?", "You → Settings → Colours, plus Dark mode and Pure black."),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _Page(title: 'FAQ', subtitle: 'Quick answers', children: [
      for (final group in questions) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
          child: Text(group.topic, style: _big(18, p.ink)),
        ),
        for (final (q, a) in group.items)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              shape: const Border(),
              title: Text(q, style: _body(14, p.ink, FontWeight.w700)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(a, style: _body(13.5, p.inkMuted))],
            ),
          ),
      ],
    ]);
  }
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  static const _parts = [
    ('Your VTOP data', 'Login, attendance, marks, timetable and exams stay on your phone. They come straight from VTOP and never go to a Nexus server. No analytics, no ads.'),
    ('Friends mode (optional)', 'Only if you turn it on, a server stores your username, friend list and encrypted messages and photos. It can see who talked to whom and when, not what was said.'),
    ('Message alerts', 'Sent through Google Firebase with the sender\'s username only, never the message.'),
    ('Your ID card picture', 'Kept in this app on your phone only.'),
    ('Deleting', 'Delete your social account from Social settings. Uninstalling removes everything kept on the phone.'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _Page(title: 'Privacy', subtitle: 'What stays where', children: [
      for (final (title, text) in _parts)
        _card(
          context,
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: _big(16, p.ink)),
            const SizedBox(height: 6),
            Text(text, style: _body(13.5, p.inkMuted)),
          ]),
        ),
      TextButton(onPressed: () => _open(context, AppInfo.privacy), child: const Text('Read the full privacy page')),
    ]);
  }
}

class WhatsNewPage extends StatelessWidget {
  const WhatsNewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _Page(title: "What's new", subtitle: 'Version by version', children: [
      for (final release in AppInfo.changes)
        _card(
          context,
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(release.version, style: _big(22, Theme.of(context).colorScheme.primary)),
            for (final group in release.groups) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Text(group.title, style: _big(15, p.ink)),
              ),
              for (final line in group.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(top: 7, right: 10), child: Icon(Icons.circle, size: 6, color: p.inkMuted)),
                    Expanded(child: Text(line, style: _body(13.5, p.ink))),
                  ]),
                ),
            ],
          ]),
        ),
    ]);
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _Page(title: 'About', subtitle: 'VITAP Nexus ${AppInfo.version}', children: [
      _card(context, Text('An independent app built by a VIT-AP student. Not affiliated with, endorsed by, or operated by VIT-AP University.', style: _body(14, p.ink))),
      _card(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Thanks', style: _big(17, p.ink)),
          const SizedBox(height: 6),
          Text('The engine that talks to VTOP, lib_vtop, comes from Udhay-Adithya/vitap_student_app by the VIT-AP student community (Apache-2.0).',
              style: _body(13.5, p.inkMuted)),
          const SizedBox(height: 8),
          TextButton(onPressed: () => _open(context, AppInfo.engine), child: const Text('Their project')),
        ]),
      ),
      OutlinedButton(onPressed: () => _open(context, AppInfo.repository), child: const Text('Source code')),
      TextButton(
        onPressed: () => showLicensePage(context: context, applicationName: 'VITAP Nexus', applicationVersion: AppInfo.version),
        child: const Text('Open-source licences'),
      ),
    ]);
  }
}
