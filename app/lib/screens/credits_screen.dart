import '../widgets/count_up.dart';
import '../widgets/nexus_app_bar.dart';
import '../widgets/skeleton.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/auth_provider.dart';
import '../services/api_client.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/credits.dart';

TextStyle _big(double size, Color c) => GoogleFonts.bricolageGrotesque(fontSize: size, fontWeight: FontWeight.w800, color: c, height: 1.1);
TextStyle _small(double size, Color c, [FontWeight w = FontWeight.w600]) => GoogleFonts.dmSans(fontSize: size, color: c, fontWeight: w);

/// VTOP's Credits Distribution: the whole degree as one ring, then each category, which
/// opens into its baskets.
class CreditsScreen extends ConsumerStatefulWidget {
  /// Replaceable so the screen can be shown without VTOP.
  final Future<List<dynamic>> Function()? loadRows;
  final Future<List<dynamic>> Function(String option)? loadBaskets;
  const CreditsScreen({super.key, this.loadRows, this.loadBaskets});

  @override
  ConsumerState<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends ConsumerState<CreditsScreen> {
  List<CreditRow>? _rows;
  bool _failed = false;
  bool _preparing = false;
  final _baskets = <String, Future<List<dynamic>>>{};
  final _open = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<(String, String)> _login() async {
    final creds = await StorageService.getCredentials();
    final auth = ref.read(authProvider);
    return (auth.username ?? creds['username'] ?? '', auth.password ?? creds['password'] ?? '');
  }

  Future<List<dynamic>> _fetchRows() async {
    final (u, pw) = await _login();
    return apiService.fetchCreditDistribution(username: u, password: pw);
  }

  Future<List<dynamic>> _fetchBaskets(String option) async {
    final (u, pw) = await _login();
    return apiService.fetchCreditBaskets(username: u, password: pw, option: option);
  }

  String? get _user => ref.read(authProvider).username ?? StorageService.currentUsername;

  /// Asks VTOP and keeps the answer; when that fails, the last answer is used.
  Future<List<dynamic>> _kept(String key, Future<List<dynamic>> Function() fetch) async {
    try {
      final fresh = await fetch();
      if (fresh.isNotEmpty) await StorageService.setCache(key, fresh, username: _user);
      return fresh;
    } catch (_) {
      final saved = await StorageService.getCache(key, username: _user);
      if (saved is List && saved.isNotEmpty) return saved;
      rethrow;
    }
  }

  Future<List<dynamic>> _basketsOf(String option) => _baskets.putIfAbsent(option, () async {
        final saved = await StorageService.getCache('credit_baskets_$option', username: _user);
        if (saved is List && saved.isNotEmpty) return saved;
        return _kept('credit_baskets_$option', () => (widget.loadBaskets ?? _fetchBaskets)(option));
      });

  Future<void> _load() async {
    setState(() => _failed = false);
    // what was saved last time shows at once; VTOP's answer replaces it
    final saved = await StorageService.getCache('credits', username: _user);
    if (mounted && saved is List && saved.isNotEmpty) setState(() => _rows = CreditRow.parse(saved));
    try {
      final raw = await _kept('credits', widget.loadRows ?? _fetchRows);
      if (!mounted) return;
      setState(() => _rows = CreditRow.parse(raw));
      for (final r in _rows!) {
        final option = r.option;
        if (option == null) continue;
        try {
          await _kept('credit_baskets_$option', () => (widget.loadBaskets ?? _fetchBaskets)(option));
        } catch (_) {}
      }
    } catch (_) {
      if (mounted && _rows == null) setState(() => _failed = true);
    }
  }

  Future<void> _refresh() async {
    _baskets.clear();
    await _load();
  }

  Future<void> _share(List<CreditRow> rows) async {
    setState(() => _preparing = true);
    final baskets = <String, List<CreditBasket>>{};
    for (final r in rows) {
      final option = r.option;
      if (option == null) continue;
      try {
        baskets[option] = CreditBasket.parse(await _basketsOf(option));
      } catch (_) {
        _baskets.remove(option); // shared without this category's baskets
      }
    }
    if (!mounted) return;
    setState(() => _preparing = false);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ShareCard(rows: rows, baskets: baskets)));
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final rows = _rows;
    return Scaffold(
      backgroundColor: p.paper,
      appBar: NexusAppBar(
        title: 'Credits',
        subtitle: 'Earned and left to go',
        actions: [
          if (rows != null && rows.isNotEmpty)
            _preparing
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : IconButton(tooltip: 'Share as picture', icon: const Icon(Icons.ios_share_rounded), onPressed: () => _share(rows)),
        ],
      ),
      body: rows == null && !_failed
          ? const SkeletonList(label: 'Loading credits')
          : rows == null || rows.isEmpty
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_failed ? "Couldn't load your credits." : 'VTOP returned no credit details.', style: _small(14, p.inkMuted)),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _load, child: const Text('Try again')),
                    ]),
            )
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  _Hero(rows: rows),
                  const SizedBox(height: 16),
                  for (final r in categories(rows)) _category(p, r, Theme.of(context).colorScheme.primary),
                ],
              ),
            ),
    );
  }

  Widget _category(AppPalette p, CreditRow r, Color color) {
    final option = r.option;
    final open = option != null && _open.contains(option);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: option == null
                ? null
                : () => setState(() {
                      if (!_open.remove(option)) {
                        _open.add(option);
                      } else {
                        _baskets.remove(option); // a failed load is tried again next time
                      }
                    }),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                _Ring(value: r.progress, color: color, size: 52, stroke: 6, child: Text('${(r.progress * 100).round()}%', style: _small(11, p.ink, FontWeight.w800))),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.category, style: _big(16, p.ink)),
                    const SizedBox(height: 3),
                    Text(r.summary, style: _small(12.5, p.inkMuted)),
                  ]),
                ),
                if (option != null)
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(Icons.keyboard_arrow_down_rounded, color: p.inkMuted),
                  ),
              ]),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open ? _basketList(p, option, color) : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }

  Widget _basketList(AppPalette p, String option, Color color) => FutureBuilder<List<dynamic>>(
        future: _basketsOf(option),
        builder: (context, snap) {
          Widget note(Widget child) => Container(width: double.infinity, color: p.soft, padding: const EdgeInsets.all(16), child: Center(child: child));
          if (snap.connectionState != ConnectionState.done) {
            return note(const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)));
          }
          final list = CreditBasket.parse(snap.data ?? const []);
          if (list.isEmpty) {
            return note(Text(snap.hasError ? "Couldn't load. Close and open to try again." : 'VTOP listed no baskets here.', style: _small(12.5, p.inkMuted)));
          }
          return Container(
            color: p.soft,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
            child: Column(children: [for (final b in list) _BasketRow(basket: b, color: color)]),
          );
        },
      );
}

class _BasketRow extends StatelessWidget {
  final CreditBasket basket;
  final Color color;
  const _BasketRow({required this.basket, required this.color});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final done = basket.remaining <= 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(basket.name, style: _small(13, p.ink, FontWeight.w700))),
          const SizedBox(width: 10),
          done
              ? Icon(Icons.check_circle_rounded, size: 17, color: p.green)
              : Text('${fmtCredits(basket.remaining)} left', style: _small(12, p.ink, FontWeight.w800)),
        ]),
        const SizedBox(height: 5),
        Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: basket.progress, minHeight: 4, backgroundColor: p.line, valueColor: AlwaysStoppedAnimation(done ? p.green : color)),
            ),
          ),
          const SizedBox(width: 10),
          Text('${fmtCredits(basket.earned)} / ${fmtCredits(basket.minimum)}', style: _small(11.5, p.inkMuted)),
        ]),
      ]),
    );
  }
}

/// The whole degree.
class _Hero extends StatelessWidget {
  final List<CreditRow> rows;
  const _Hero({required this.rows});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final total = overall(rows);
    final left = math.max(0.0, total.total - total.earned);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
      child: Row(children: [
        _Ring(
          value: total.progress,
          color: Theme.of(context).colorScheme.primary,
          size: 124,
          stroke: 12,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CountUp(value: total.earned, style: _big(30, p.ink), format: (v) => fmtCredits(v == total.earned ? v : v.roundToDouble())),
            Text('of ${fmtCredits(total.total)}', style: _small(11.5, p.inkMuted)),
          ]),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${(total.progress * 100).round()}% of your degree', style: _big(19, p.ink)),
            const SizedBox(height: 6),
            Text(left > 0 ? '${fmtCredits(left)} credits to go' : 'All credits earned', style: _small(13, p.inkMuted)),
          ]),
        ),
      ]),
    );
  }
}

class _Ring extends StatelessWidget {
  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Widget child;
  const _Ring({required this.value, required this.color, required this.size, required this.stroke, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Stack(alignment: Alignment.center, children: [
          SizedBox.expand(
            child: CircularProgressIndicator(value: v, strokeWidth: stroke, strokeAlign: -1, strokeCap: StrokeCap.round, color: color, backgroundColor: p.line),
          ),
          child,
        ]),
      ),
    );
  }
}

/// The picture that gets sent: what is on it is exactly what is shared.
class _ShareCard extends StatefulWidget {
  final List<CreditRow> rows;
  final Map<String, List<CreditBasket>> baskets;
  const _ShareCard({required this.rows, required this.baskets});

  @override
  State<_ShareCard> createState() => _ShareCardState();
}

class _ShareCardState extends State<_ShareCard> {
  final _card = GlobalKey();

  Future<void> _send() async {
    try {
      final boundary = _card.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File('${(await getTemporaryDirectory()).path}/my_credits.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'image/png')]));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't make the picture. Try again.")));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.paper,
      appBar: const NexusAppBar(title: 'Preview', subtitle: 'This is what gets sent'),
      floatingActionButton: FloatingActionButton.extended(onPressed: _send, icon: const Icon(Icons.ios_share_rounded), label: const Text('Share picture')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        child: RepaintBoundary(
          key: _card,
          child: Container(
            color: p.paper,
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('My credits', style: _big(24, p.ink)),
              const SizedBox(height: 12),
              _Hero(rows: widget.rows),
              for (final r in categories(widget.rows)) ...[
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: Text(r.category, style: _big(15, p.ink))),
                  Text('${fmtCredits(r.earned)} / ${fmtCredits(r.total)}', style: _small(13, p.ink, FontWeight.w800)),
                ]),
                const SizedBox(height: 10),
                for (final b in widget.baskets[r.option] ?? const <CreditBasket>[]) _BasketRow(basket: b, color: Theme.of(context).colorScheme.primary),
              ],
              const SizedBox(height: 8),
              Text('VITAP Nexus', textAlign: TextAlign.center, style: _small(11, p.inkMuted)),
            ]),
          ),
        ),
      ),
    );
  }
}
