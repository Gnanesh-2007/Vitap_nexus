import '../widgets/poster_card.dart';
import 'package:flutter/material.dart';
import '../widgets/nexus_segmented.dart';
import '../widgets/nexus_app_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/auth_provider.dart';
import '../services/api_client.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/error_formatter.dart';
import '../widgets/shadcn/shadcn_ui.dart';
import '../widgets/motion/nexus_motion.dart';

class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Future<List<dynamic>> _pendingPaymentsFuture;
  late Future<List<dynamic>> _receiptsFuture;

  AppPalette get _palette => AppPalette.of(context);
  Color get _background => _palette.paper;
  Color get _surface => _palette.surface;
  Color get _ink => _palette.ink;
  Color get _muted => _palette.inkMuted;
  Color get _line => _palette.line;
  Color get _navy => _palette.navy;
  Color get _green => _palette.green;
  Color get _red => _palette.red;
  Color get _soft => _palette.soft;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadPayments();
  }

  void _loadPayments({bool forceRefresh = false}) {
    _pendingPaymentsFuture = _getPendingPayments(forceRefresh: forceRefresh);
    _receiptsFuture = _getReceipts(forceRefresh: forceRefresh);
  }

  Future<List<dynamic>> _getPendingPayments({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final mem = StorageService.getMemoryCache('payments');
      if (mem is List && mem.isNotEmpty) {
        return List<dynamic>.from(mem);
      }
      final disk = await StorageService.getCache('payments');
      if (disk is List && disk.isNotEmpty) {
        return List<dynamic>.from(disk);
      }
    }

    final auth = ref.read(authProvider);
    try {
      final fresh = await apiService.fetchPendingPayments(
        username: auth.username ?? '',
        password: auth.password ?? '',
      );
      if (fresh.isNotEmpty) {
        await StorageService.setCache('payments', fresh);
        return fresh;
      }
    } catch (e) {
      debugPrint('PaymentsScreen: Pending payments fetch failed ($e). Checking cache...');
      final fallback = StorageService.getMemoryCache('payments') ??
          await StorageService.getCache('payments');
      if (fallback is List && fallback.isNotEmpty) {
        return List<dynamic>.from(fallback);
      }
      rethrow;
    }

    final fallback = StorageService.getMemoryCache('payments') ??
        await StorageService.getCache('payments');
    if (fallback is List && fallback.isNotEmpty) {
      return List<dynamic>.from(fallback);
    }
    return [];
  }

  Future<List<dynamic>> _getReceipts({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final mem = StorageService.getMemoryCache('receipts');
      if (mem is List && mem.isNotEmpty) {
        return List<dynamic>.from(mem);
      }
      final disk = await StorageService.getCache('receipts');
      if (disk is List && disk.isNotEmpty) {
        return List<dynamic>.from(disk);
      }
    }

    final auth = ref.read(authProvider);
    try {
      final fresh = await apiService.fetchPaymentReceipts(
        username: auth.username ?? '',
        password: auth.password ?? '',
      );
      if (fresh.isNotEmpty) {
        await StorageService.setCache('receipts', fresh);
        return fresh;
      }
    } catch (e) {
      debugPrint('PaymentsScreen: Receipts fetch failed ($e). Checking cache...');
      final fallback = StorageService.getMemoryCache('receipts') ??
          await StorageService.getCache('receipts');
      if (fallback is List && fallback.isNotEmpty) {
        return List<dynamic>.from(fallback);
      }
      rethrow;
    }

    final fallback = StorageService.getMemoryCache('receipts') ??
        await StorageService.getCache('receipts');
    if (fallback is List && fallback.isNotEmpty) {
      return List<dynamic>.from(fallback);
    }
    return [];
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: NexusAppBar(
        title: 'Payments',
        subtitle: 'Fees and dues',
        actions: [
          IconButton(
              tooltip: 'Refresh Payments',
              icon: Icon(Icons.refresh_rounded, color: _navy, size: 20),
              onPressed: () {
                setState(() => _loadPayments(forceRefresh: true));
              },
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(58),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: AnimatedBuilder(
              animation: _tabController.animation!,
              builder: (context, _) => NexusSegmented(
                labels: const ['Pending dues', 'Receipts'],
                position: _tabController.animation!.value,
                onSelect: (i) => _tabController.animateTo(i),
              ),
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPendingTab(),
          _buildReceiptsTab(),
        ],
      ),
    );
  }

  Widget _buildSkeletonPayments() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
      itemCount: 4,
      itemBuilder: (context, index) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        height: 90,
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _line),
        ),
      ),
    );
  }

  /// What is owed in total, on the poster card.
  Widget _dueSummary(List<dynamic> payments) {
    var total = 0.0;
    var counted = 0;
    for (final p in payments) {
      final n = double.tryParse(((p['amount'] ?? '') as Object).toString().replaceAll(RegExp(r'[^0-9.]'), ''));
      if (n != null) {
        total += n;
        counted++;
      }
    }
    final amount = counted == 0 ? '${payments.length}' : '₹${total.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+\d)'), (m) => '${m[1]},')}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PosterCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('STILL TO PAY', style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: Colors.white70)),
          const SizedBox(height: 4),
          Text(amount, style: GoogleFonts.bricolageGrotesque(fontSize: 44, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05, letterSpacing: -1)),
          Text('${payments.length} ${payments.length == 1 ? 'payment' : 'payments'} waiting', style: GoogleFonts.dmSans(fontSize: 12.5, color: Colors.white70)),
        ]),
      ),
    );
  }

  Widget _buildPendingTab() {
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _loadPayments(forceRefresh: true));
        await _pendingPaymentsFuture;
      },
      color: _navy,
      backgroundColor: _surface,
      child: FutureBuilder<List<dynamic>>(
        future: _pendingPaymentsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _buildSkeletonPayments();
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 44, color: _red),
                    const SizedBox(height: 12),
                    Text(
                      'Failed to load pending dues',
                      style: GoogleFonts.dmSans(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ErrorFormatter.format(snapshot.error),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            );
          }

          final payments = snapshot.data ?? [];
          if (payments.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.55,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: _green.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.check_circle_rounded,
                              size: 38,
                              color: _green,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No Pending Dues! 🎉',
                            style: GoogleFonts.dmSans(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'All university tuition, hostel, and academic fees are completely cleared.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              color: _muted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            itemCount: payments.length + 1,
            itemBuilder: (context, row) {
              if (row == 0) return _dueSummary(payments);
              final index = row - 1;
              final p = payments[index];
              final feeDesc = (p['fee_description'] ?? p['fee_desc'] ?? 'Fee Description').toString();
              final dueDate = (p['due_date'] ?? 'Immediate').toString();
              final amount = (p['amount'] ?? '0').toString();
              return AnimeStaggerItem(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: NexusCard(
                    variant: NexusCardVariant.standard,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                        decoration: BoxDecoration(
                          color: _red.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Icon(Icons.pending_actions_rounded, color: _red, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              feeDesc,
                              style: GoogleFonts.bricolageGrotesque(
                                fontSize: 16.5,
                                height: 1.12,
                                letterSpacing: -0.2,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: _soft,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: _line),
                              ),
                              child: Text(
                                'Due: $dueDate',
                                style: GoogleFonts.bricolageGrotesque(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _red,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '₹$amount',
                        style: GoogleFonts.bricolageGrotesque(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          color: _red,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
          );
        },
      ),
    );
  }

  Widget _buildReceiptsTab() {
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _loadPayments(forceRefresh: true));
        await _receiptsFuture;
      },
      color: _navy,
      backgroundColor: _surface,
      child: FutureBuilder<List<dynamic>>(
        future: _receiptsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _buildSkeletonPayments();
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 44, color: _red),
                    const SizedBox(height: 12),
                    Text(
                      'Failed to load payment receipts',
                      style: GoogleFonts.dmSans(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ErrorFormatter.format(snapshot.error),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            );
          }

          final receipts = snapshot.data ?? [];
          if (receipts.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.55,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: _soft,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.receipt_long_rounded,
                              size: 34,
                              color: _muted,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No Payment Receipts',
                            style: GoogleFonts.dmSans(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Your completed payment receipts will show up here.',
                            style: GoogleFonts.dmSans(fontSize: 12.5, color: _muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            itemCount: receipts.length,
            itemBuilder: (context, index) {
              final r = receipts[index];
              final receiptNo = (r['receipt_number'] ?? r['receipt_no'] ?? 'Receipt').toString();
              final date = (r['transaction_date'] ?? r['receipt_date'] ?? '').toString();
              final amount = (r['amount'] ?? '0').toString();

              return AnimeStaggerItem(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: NexusCard(
                    variant: NexusCardVariant.standard,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _green.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.receipt_rounded, color: _green, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                receiptNo,
                                style: GoogleFonts.dmSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              if (date.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  date,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 12,
                                    color: _muted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '₹$amount',
                              style: GoogleFonts.bricolageGrotesque(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _green,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: _green.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'PAID',
                                style: GoogleFonts.bricolageGrotesque(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: _green,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
