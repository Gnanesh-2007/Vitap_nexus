import 'attendance_planner_screen.dart';
import '../utils/attendance_calculator.dart';
import '../widgets/attendance_summary.dart';
import '../widgets/grow_route.dart';
import '../widgets/skeleton.dart';
import 'package:flutter/material.dart';
import '../widgets/day_wise_view.dart';
import '../widgets/nexus_segmented.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/auth_provider.dart';
import '../providers/vtop_providers.dart';
import '../services/api_client.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/error_formatter.dart';
import '../utils/vtop_helpers.dart';
import '../widgets/shadcn/shadcn_ui.dart';
import '../widgets/motion/nexus_motion.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen>
    with TickerProviderStateMixin {
  TabController? _tabController;
  List<String> _tabs = ['THEORY', 'LAB / PRACTICAL'];
  final double _targetThreshold = 75.0;
  Map<String, dynamic>? _capstoneData;

  AppPalette get _palette => AppPalette.of(context);
  Color get _background => _palette.paper;
  Color get _surface => _palette.surface;
  Color get _ink => _palette.ink;
  Color get _inkSoft => _palette.inkSoft;
  Color get _muted => _palette.inkMuted;
  Color get _line => _palette.line;
  Color get _navy => _palette.navy;
  Color get _blue => _palette.blue;
  Color get _orange => _palette.orange;
  Color get _green => _palette.green;
  Color get _red => _palette.red;
  Color get _soft => _palette.soft;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _loadCapstoneFromCache();
  }

  Future<void> _loadCapstoneFromCache() async {
    final mem = StorageService.getMemoryCache('capstone_attendance');
    if (mem is Map && mem.isNotEmpty) {
      if (mounted) {
        setState(() {
          _capstoneData = Map<String, dynamic>.from(mem);
        });
      }
      return;
    }
    final disk = await StorageService.getCache('capstone_attendance');
    if (disk is Map && disk.isNotEmpty && mounted) {
      setState(() {
        _capstoneData = Map<String, dynamic>.from(disk);
      });
    }
  }

  void _syncTabs(bool hasCapstone) {
    final desired = <String>[
      'THEORY',
      'LAB / PRACTICAL',
      if (hasCapstone) 'CAPSTONE',
    ];
    if (_tabController == null || _tabs.length != desired.length) {
      final prevIndex = _tabController?.index ?? 0;
      _tabController?.dispose();
      _tabs = desired;
      _tabController = TabController(
        length: desired.length,
        vsync: this,
        initialIndex: prevIndex.clamp(0, desired.length - 1),
      );
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  Color _getStatusColor(double percentage) {
    if (percentage >= 85) return _green;
    if (percentage >= 75) return _blue;
    if (percentage >= 65) return _orange;
    return _red;
  }

  String _formatLastSynced(DateTime? dt) {
    return StorageService.formatLastSynced(dt);
  }

  Map<String, dynamic> _calculateBunkStats(int attended, int total, {double? target}) {
    return AttendanceCalculator.calculateBunkStats(
      attended,
      total,
      target: target ?? _targetThreshold,
    );
  }

  void _openPlanner() => Navigator.of(context).push(growRoute<void>(const AttendancePlannerScreen()));

  void _showAttendanceDetailModal(BuildContext context, Map<String, dynamic> course, {int initialTabIndex = 0}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AttendanceDetailModal(
        course: course,
        initialTabIndex: initialTabIndex,
      ),
    );
  }

  Future<void> _onRefresh() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await refreshAttendance(ref);
      await _loadCapstoneFromCache();
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: _palette.isDark ? const Color(0xFF2A1C1C) : const Color(0xFF1E293B),
            content: Text(
              'No internet connection. Showing saved data.',
              style: GoogleFonts.dmSans(color: Colors.white, fontSize: 12),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final attendanceAsync = ref.watch(attendanceProvider);
    final lastSyncedTime = StorageService.getMemoryTimestamp('attendance');
    final memCap = StorageService.getMemoryCache('capstone_attendance');
    final Map<String, dynamic>? capstone = (memCap is Map && memCap.isNotEmpty)
        ? Map<String, dynamic>.from(memCap)
        : _capstoneData;
    final bool hasCapstone = capstone != null && capstone.isNotEmpty;
    _syncTabs(hasCapstone);

    List<dynamic>? list;
    if (attendanceAsync.valueOrNull?.isNotEmpty ?? false) {
      list = attendanceAsync.valueOrNull!;
    } else if (StorageService.getMemoryCache('attendance') is List &&
        (StorageService.getMemoryCache('attendance') as List).isNotEmpty) {
      list = List<dynamic>.from(StorageService.getMemoryCache('attendance'));
    }

    Widget body;
    if (list != null) {
      body = _buildAttendanceContent(list, capstone: capstone);
    } else {
      body = attendanceAsync.when(
        data: (l) => _buildAttendanceContent(l, capstone: capstone),
        loading: () => _buildLoadingView(),
        error: (err, stack) => _buildErrorView(err.toString()),
      );
    }

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeaderBlock(list, lastSyncedTime, attendanceAsync.isLoading),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderBlock(List<dynamic>? list, DateTime? synced, bool loading) {
    Widget iconBtn(IconData i, String tip, VoidCallback? onTap) => Tooltip(
          message: tip,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: _soft, shape: BoxShape.circle),
              child: Icon(i, size: 20, color: onTap == null ? _muted : _ink),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Attendance',
                        style: GoogleFonts.bricolageGrotesque(
                            fontSize: 38, fontWeight: FontWeight.w800, color: _ink, height: 1.05, letterSpacing: -1)),
                    const SizedBox(height: 2),
                    Text(_formatLastSynced(synced),
                        style: GoogleFonts.dmSans(fontSize: 12, color: _muted, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              Builder(builder: (b) => iconBtn(Icons.luggage_rounded, 'Leave planner', () {
                growFrom(b);
                _openPlanner();
              })),
              const SizedBox(width: 8),
              iconBtn(Icons.refresh_rounded, 'Refresh', loading ? null : _onRefresh),
            ],
          ),
          const SizedBox(height: 12),
          _buildSegments(),
        ],
      ),
    );
  }

  Widget _buildSegments() {
    final c = _tabController!;
    final labels = _tabs.map((t) => t == 'LAB / PRACTICAL' ? 'Lab' : t == 'THEORY' ? 'Theory' : 'Capstone').toList();
    return AnimatedBuilder(
      animation: c.animation!,
      builder: (context, _) => NexusSegmented(
        labels: labels,
        position: c.animation!.value,
        onSelect: (i) => c.animateTo(i),
      ),
    );
  }

  Widget _buildAttendanceContent(
    List<dynamic> attendanceList, {
    Map<String, dynamic>? capstone,
  }) {
    if (attendanceList.isEmpty && (capstone == null || capstone.isEmpty)) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.5,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.event_busy_rounded, size: 48, color: _muted),
                  const SizedBox(height: 12),
                  Text(
                    'No attendance records found',
                    style: GoogleFonts.dmSans(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final theoryList = <dynamic>[];
    final labList = <dynamic>[];

    for (var item in attendanceList) {
      final isLab = VtopHelpers.isLabCourse(
        courseType: item['course_type']?.toString(),
        courseSlot: item['course_slot']?.toString(),
        courseTypeCode: item['course_type_code']?.toString(),
      );
      if (isLab) {
        labList.add(item);
      } else {
        theoryList.add(item);
      }
    }

    return TabBarView(
      controller: _tabController,
      children: [
        _buildAttendanceList(
          theoryList,
          allCourses: attendanceList,
          isLabTab: false,
        ),
        _buildAttendanceList(
          labList,
          allCourses: attendanceList,
          isLabTab: true,
        ),
        if (capstone != null && capstone.isNotEmpty)
          _buildCapstoneTab(capstone),
      ],
    );
  }

  Widget _buildCapstoneTab(Map<String, dynamic> capstone) {
    final title = (capstone['title'] ?? 'Capstone / SDP').toString().trim();
    final status =
        (capstone['guide_evaluation_status'] ?? '').toString().trim();
    final regDate =
        (capstone['date_of_registration'] ?? '').toString().trim();
    final present = int.tryParse((capstone['present'] ?? '0').toString()) ?? 0;
    final onDuty = int.tryParse((capstone['on_duty'] ?? '0').toString()) ?? 0;
    final absent = int.tryParse((capstone['absent'] ?? '0').toString()) ?? 0;
    final rawPct = (capstone['percentage'] ?? '')
        .toString()
        .replaceAll('%', '')
        .trim();
    final punches = (capstone['punches'] as List<dynamic>?) ?? const [];

    return RefreshIndicator(
      onRefresh: _onRefresh,
      color: _navy,
      backgroundColor: _surface,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 90),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'CAPSTONE / SDP ATTENDANCE',
                      style: GoogleFonts.bricolageGrotesque(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: _orange,
                        letterSpacing: 1.1,
                      ),
                    ),
                    if (rawPct.isNotEmpty)
                      Text(
                        '$rawPct%',
                        style: GoogleFonts.bricolageGrotesque(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _green,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: GoogleFonts.dmSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                if (status.isNotEmpty || regDate.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (status.isNotEmpty) 'Guide Eval: $status',
                      if (regDate.isNotEmpty) 'Registered: $regDate',
                    ].join('  ·  '),
                    style: GoogleFonts.dmSans(
                      fontSize: 12.5,
                      color: _inkSoft,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildCapstoneCountPill(
                        label: 'Present',
                        count: present,
                        color: _green,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildCapstoneCountPill(
                        label: 'On Duty',
                        count: onDuty,
                        color: _blue,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildCapstoneCountPill(
                        label: 'Absent',
                        count: absent,
                        color: _red,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (punches.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'PUNCH LOG (${punches.length} DAYS)',
              style: GoogleFonts.bricolageGrotesque(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: _muted,
                letterSpacing: 0.9,
              ),
            ),
            const SizedBox(height: 10),
            ...punches.whereType<Map>().map((raw) {
              final p = Map<String, dynamic>.from(raw);
              final date = (p['date'] ?? '-').toString();
              final day = (p['day'] ?? '').toString();
              final pStatus = (p['status'] ?? '').toString();
              final punchTime = (p['punch_time'] ?? '').toString();
              final bool isPresent =
                  pStatus.toLowerCase().contains('present');
              final bool isOd = pStatus.toLowerCase().contains('duty') ||
                  pStatus.toLowerCase() == 'od';
              final Color tone =
                  isPresent ? _green : (isOd ? _blue : _red);

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _line),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          day.isNotEmpty ? '$date · $day' : date,
                          style: GoogleFonts.dmSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        if (punchTime.isNotEmpty && punchTime != '-') ...[
                          const SizedBox(height: 2),
                          Text(
                            'Punch: $punchTime',
                            style: GoogleFonts.bricolageGrotesque(
                              fontSize: 11.5,
                              color: _inkSoft,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tone.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        pStatus.isEmpty ? 'Logged' : pStatus,
                        style: GoogleFonts.bricolageGrotesque(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: tone,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildCapstoneCountPill({
    required String label,
    required int count,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: GoogleFonts.bricolageGrotesque(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceList(
    List<dynamic> list, {
    required List<dynamic> allCourses,
    required bool isLabTab,
  }) {
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _onRefresh,
        color: _navy,
        backgroundColor: _surface,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.45,
              child: Center(
                child: Text(
                  isLabTab ? 'No lab courses found.' : 'No theory courses found.',
                  style: GoogleFonts.dmSans(
                    color: _muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _onRefresh,
      color: _navy,
      backgroundColor: _surface,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 90),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final course = list[index] as Map<String, dynamic>;
          return AnimeStaggerItem(
            index: index,
            child: _buildCourseCard(course),
          );
        },
      ),
    );
  }

  /// A flat bar with a tick at the 75% line.
  Widget _attendanceBar(double value, Color tone, bool counted) {
    return SizedBox(
      height: 8,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          clipBehavior: Clip.none,
          children: [
            Container(decoration: BoxDecoration(color: _line, borderRadius: BorderRadius.circular(4))),
            if (counted)
              Container(
                width: box.maxWidth * value,
                decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(4)),
              ),
            Positioned(
              left: box.maxWidth * (_targetThreshold / 100) - 1,
              top: -3,
              bottom: -3,
              child: Container(width: 2, color: _muted.withValues(alpha: 0.7)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCourseCard(Map<String, dynamic> course) {
    final courseName = (course['course_name'] ?? course['course_title'] ?? 'Course').toString();
    final courseCode = (course['course_code'] ?? '').toString();
    final slot = (course['course_slot'] ?? '').toString();
    final faculty = (course['faculty'] ?? '').toString();
    final attended = int.tryParse(course['attended_classes']?.toString() ?? '0') ?? 0;
    final total = int.tryParse(course['total_classes']?.toString() ?? '0') ?? 0;
    final rawPercentageStr = course['attendance_percentage']?.toString().replaceAll('%', '').trim() ?? '';
    final percentage = double.tryParse(rawPercentageStr) ?? (total > 0 ? (attended / total) * 100 : 0.0);

    final bunkStats = _calculateBunkStats(attended, total);
    final canBunk = bunkStats['canBunk'] as bool;
    final count = bunkStats['count'];
    final counted = total > 0; // VTOP lists a subject before it has counted a single class
    final tone = counted ? _getStatusColor(percentage) : _muted;
    final verdict = !counted ? 'No classes counted yet' : (canBunk ? (count == 0 ? 'On the edge' : 'Miss up to $count') : 'Attend next $count');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        button: true,
        label: '$courseCode $courseName, ${percentage.toStringAsFixed(1)}% attendance, $attended of $total attended, $verdict',
        child: GestureDetector(
          onTap: () => _showAttendanceDetailModal(context, course),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(courseName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.bricolageGrotesque(fontSize: 16.5, fontWeight: FontWeight.w800, color: _ink, height: 1.12, letterSpacing: -0.2)),
                          const SizedBox(height: 3),
                          Text(
                            [courseCode, if (slot.isNotEmpty) slot].join('  ·  '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(fontSize: 12, color: _muted, fontWeight: FontWeight.w600),
                          ),
                          if (faculty.isNotEmpty)
                            Text(faculty, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 11.5, color: _muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(counted ? '${percentage.round()}%' : '–',
                            style: GoogleFonts.bricolageGrotesque(fontSize: 28, fontWeight: FontWeight.w800, height: 1, color: counted ? tone : _muted)),
                        const SizedBox(height: 2),
                        Text('$attended of $total', style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w600, color: _muted)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _attendanceBar((percentage / 100).clamp(0.0, 1.0), tone, counted),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: tone.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                      child: Text(verdict, style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, color: tone)),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => _showAttendanceDetailModal(context, course, initialTabIndex: 1),
                      child: Row(
                        children: [
                          Icon(Icons.calendar_month_rounded, size: 15, color: _inkSoft),
                          const SizedBox(width: 4),
                          Text('Days', style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w700, color: _inkSoft)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            )
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingView() {
    return const SkeletonList(label: 'Loading attendance');
  }

  Widget _buildErrorView(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded, size: 48, color: _red),
            const SizedBox(height: 16),
            Text(
              'Failed to load attendance',
              style: GoogleFonts.dmSans(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              ErrorFormatter.format(error),
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(color: _muted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _navy,
                foregroundColor: _palette.isDark ? const Color(0xFF0F172A) : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// ATTENDANCE DETAILS MODAL (SUMMARY & DAY-WISE TABS)
// ============================================================

class _AttendanceDetailModal extends ConsumerStatefulWidget {
  final Map<String, dynamic> course;
  final int initialTabIndex;

  const _AttendanceDetailModal({
    required this.course,
    this.initialTabIndex = 0,
  });

  @override
  ConsumerState<_AttendanceDetailModal> createState() => _AttendanceDetailModalState();
}

class _AttendanceDetailModalState extends ConsumerState<_AttendanceDetailModal>
    with SingleTickerProviderStateMixin {
  late TabController _modalTabController;
  Future<List<dynamic>>? _dayWiseFuture;

  AppPalette get _palette => AppPalette.of(context);
  Color get _surface => _palette.surface;
  Color get _ink => _palette.ink;
  Color get _inkSoft => _palette.inkSoft;
  Color get _muted => _palette.inkMuted;
  Color get _line => _palette.line;
  Color get _navy => _palette.navy;
  Color get _orange => _palette.orange;
  Color get _green => _palette.green;
  Color get _soft => _palette.soft;

  @override
  void initState() {
    super.initState();
    _modalTabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    _loadDayWiseAttendance();
  }

  @override
  void dispose() {
    _modalTabController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _AttendanceDetailModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course != widget.course) {
      _loadDayWiseAttendance();
    }
  }

  void _loadDayWiseAttendance() {
    _dayWiseFuture = _fetchDayWiseData();
  }

  Future<List<dynamic>> _fetchDayWiseData({bool forceRefresh = false}) async {
    final auth = ref.read(authProvider);
    final user = auth.username ?? StorageService.currentUsername;
    final semId = auth.activeSemesterId ?? '';

    final rawCourseId = (widget.course['course_id'] ?? '').toString().trim();
    final rawCourseCode = (widget.course['course_code'] ?? '').toString().trim();
    final rawClassNumber = (widget.course['class_number'] ?? '').toString().trim();

    final rawCourseTypeCode = (widget.course['course_type_code'] ?? widget.course['courseTypeCode'] ?? '').toString().trim();
    final rawCourseType = (widget.course['course_type'] ?? widget.course['courseType'] ?? '').toString().trim();

    String courseType = rawCourseTypeCode;
    if (courseType.isEmpty) {
      final ct = rawCourseType.toLowerCase();
      if (ct.contains('embedded lab') || ct == 'ela') {
        courseType = 'ELA';
      } else if (ct.contains('embedded theory') || ct == 'eth') {
        courseType = 'ETH';
      } else if (ct.contains('lab') || ct == 'lo') {
        courseType = 'LO';
      } else if (ct.contains('project') || ct == 'epj') {
        courseType = 'EPJ';
      } else if (ct.contains('theory') || ct == 'th') {
        courseType = 'TH';
      } else if (ct == 'ss' || ct.contains('soft skills')) {
        courseType = 'SS';
      } else {
        courseType = rawCourseType;
      }
    }

    final uniqueSubjectKey = [
      if (rawCourseCode.isNotEmpty) rawCourseCode,
      if (courseType.isNotEmpty) courseType,
      if (rawClassNumber.isNotEmpty) rawClassNumber,
      if (rawCourseId.isNotEmpty) rawCourseId,
    ].join('_');

    final cacheKey = 'att_detail_${semId}_$uniqueSubjectKey';

    if (!forceRefresh) {
      final mem = StorageService.getMemoryCache(cacheKey, username: user);
      if (mem is List && mem.isNotEmpty) {
        return List<dynamic>.from(mem);
      }
      final disk = await StorageService.getCache(cacheKey, username: user);
      if (disk is List && disk.isNotEmpty) {
        return List<dynamic>.from(disk);
      }
    }

    if (auth.username != null && auth.password != null) {
      final candidateIds = <String>[
        if (rawCourseId.isNotEmpty) rawCourseId,
        if (rawClassNumber.isNotEmpty && rawClassNumber != rawCourseId) rawClassNumber,
        if (rawCourseCode.isNotEmpty && rawCourseCode != rawCourseId && rawCourseCode != rawClassNumber) rawCourseCode,
      ];

      for (final cid in candidateIds) {
        try {
          final fresh = await apiService.fetchAttendanceDetail(
            username: auth.username ?? '',
            password: auth.password ?? '',
            semSubId: semId,
            courseId: cid,
            courseType: courseType,
          );
          if (fresh.isNotEmpty) {
            await StorageService.setCache(cacheKey, fresh, username: user, semesterId: semId);
            return fresh;
          }
        } catch (e) {
          debugPrint('Failed to fetch attendance detail with id $cid ($e)');
        }
      }
    }

    final fallback = StorageService.getMemoryCache(cacheKey, username: user) ??
        await StorageService.getCache(cacheKey, username: user);
    if (fallback is List && fallback.isNotEmpty) {
      return List<dynamic>.from(fallback);
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final courseName = (widget.course['course_name'] ?? widget.course['course_title'] ?? 'Course').toString();
    final courseCode = (widget.course['course_code'] ?? '').toString();
    final courseType = (widget.course['course_type'] ?? widget.course['course_type_code'] ?? '').toString();
    final slot = (widget.course['course_slot'] ?? '').toString();

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
        border: Border(top: BorderSide(color: _line, width: 1)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: _line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ATTENDANCE DETAILS',
                        style: GoogleFonts.bricolageGrotesque(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: _orange,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        courseName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: _ink,
                        ),
                      ),
                      if (courseCode.isNotEmpty || courseType.isNotEmpty || slot.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (courseCode.isNotEmpty)
                              Text(
                                courseCode,
                                style: GoogleFonts.bricolageGrotesque(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: _green,
                                ),
                              ),
                            if (courseType.isNotEmpty) ...[
                              Text(
                                ' • $courseType',
                                style: GoogleFonts.dmSans(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _inkSoft,
                                ),
                              ),
                            ],
                            if (slot.isNotEmpty) ...[
                              Text(
                                ' • $slot',
                                style: GoogleFonts.bricolageGrotesque(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh Day-wise Attendance',
                  icon: Icon(Icons.refresh_rounded, color: _navy, size: 20),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _dayWiseFuture = _fetchDayWiseData(forceRefresh: true);
                    });
                  },
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: _inkSoft),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Container(
            height: 44,
            margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: _soft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _line),
            ),
            child: TabBar(
              controller: _modalTabController,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              indicator: BoxDecoration(
                color: _navy,
                borderRadius: BorderRadius.circular(9),
              ),
              labelColor: _palette.isDark ? const Color(0xFF0F172A) : Colors.white,
              unselectedLabelColor: _muted,
              labelStyle: GoogleFonts.bricolageGrotesque(
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
              unselectedLabelStyle: GoogleFonts.bricolageGrotesque(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
              tabs: const [
                Tab(text: 'Summary'),
                Tab(text: 'Day-wise'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _modalTabController,
              children: [
                _buildSummaryTab(),
                _buildDayWiseTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryTab() {
    final attended = int.tryParse(widget.course['attended_classes']?.toString() ?? '0') ?? 0;
    final total = int.tryParse(widget.course['total_classes']?.toString() ?? '0') ?? 0;
    final raw = widget.course['attendance_percentage']?.toString().replaceAll('%', '').trim() ?? '';
    final percentage = double.tryParse(raw) ?? (total > 0 ? (attended / total) * 100 : 0.0);
    String v(String key) => (widget.course[key] ?? '-').toString();
    return AttendanceSummary(
      attended: attended,
      total: total,
      percentage: percentage,
      details: [('Faculty', v('faculty')), ('Slot', v('course_slot')), ('Type', v('course_type')), ('Debar status', v('debar_status'))],
    );
  }

  Widget _buildDayWiseTab() {
    if (_dayWiseFuture == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_month_rounded, size: 36, color: _muted),
            const SizedBox(height: 12),
            Text(
              'No day-wise session data available.',
              style: GoogleFonts.dmSans(color: _muted, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return FutureBuilder<List<dynamic>>(
      future: _dayWiseFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SkeletonList(label: 'Loading attendance');
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline_rounded, size: 36, color: _palette.red),
                  const SizedBox(height: 12),
                  Text(
                    'Failed to load attendance history',
                    style: GoogleFonts.dmSans(fontSize: 15, fontWeight: FontWeight.bold, color: _ink),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ErrorFormatter.format(snapshot.error, fallback: 'Could not retrieve session details.'),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dmSans(fontSize: 12, color: _muted),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _navy,
                      foregroundColor: _palette.onNavy,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      setState(() {
                        _dayWiseFuture = _fetchDayWiseData(forceRefresh: true);
                      });
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }

        final list = snapshot.data ?? [];
        if (list.isEmpty) {
          return NexusEmptyState(
            icon: Icons.event_busy_rounded,
            title: 'No attendance sessions found',
            description: 'No individual class records were returned for this course.',
            lottieHeight: 110,
            action: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _navy,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                setState(() {
                  _dayWiseFuture = _fetchDayWiseData(forceRefresh: true);
                });
              },
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Refresh'),
            ),
          );
        }

        return RefreshIndicator(
          color: _navy,
          onRefresh: () async {
            setState(() {
              _dayWiseFuture = _fetchDayWiseData(forceRefresh: true);
            });
            await _dayWiseFuture;
          },
          child: DayWiseView(rows: list),
        );
      },
    );
  }
}

// ============================================================
// ATTENDANCE BUNK & CALCULATOR MODAL
// ============================================================
