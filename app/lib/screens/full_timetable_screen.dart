import '../widgets/nexus_app_bar.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../utils/vtop_helpers.dart';

const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String _v(Map m, String key) => (m[key] ?? '').toString().trim();

/// The whole week on one page, like VTOP's Time Table: the courses, then a day by time grid.
/// It is drawn in fixed light colours so the shared picture reads the same everywhere.
class FullTimetableScreen extends StatefulWidget {
  final Map<String, dynamic> timetable;
  const FullTimetableScreen({super.key, required this.timetable});

  @override
  State<FullTimetableScreen> createState() => _FullTimetableScreenState();
}

class _FullTimetableScreenState extends State<FullTimetableScreen> {
  final _sheet = GlobalKey();
  bool _sharing = false;

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final boundary = _sheet.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File('${(await getTemporaryDirectory()).path}/my_timetable.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'image/png')]));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't make the picture. Try again.")));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const NexusAppBar(title: 'Full week', subtitle: 'Pinch to zoom'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _sharing ? null : _share,
        icon: const Icon(Icons.ios_share_rounded),
        label: const Text('Share'),
      ),
      body: InteractiveViewer(
        constrained: false,
        minScale: 0.3,
        maxScale: 3,
        boundaryMargin: const EdgeInsets.all(80),
        child: RepaintBoundary(key: _sheet, child: TimetableSheet(timetable: widget.timetable)),
      ),
    );
  }
}

class TimetableSheet extends StatelessWidget {
  final Map<String, dynamic> timetable;
  const TimetableSheet({super.key, required this.timetable});

  Widget _cell(String text, {bool head = false, Color? fill}) => Container(
        color: fill ?? (head ? const Color(0xFF3E6D90) : null),
        padding: const EdgeInsets.all(6),
        child: Text(text, style: TextStyle(fontSize: 11, color: head ? Colors.white : Colors.black87, fontWeight: head ? FontWeight.w700 : FontWeight.w500)),
      );

  @override
  Widget build(BuildContext context) {
    final byDay = {for (final d in _days) d: VtopHelpers.getClassesForDay(timetable, d).whereType<Map>().toList()};
    final days = [for (final d in _days) if (byDay[d]!.isNotEmpty) d];

    final courses = <String, List<String>>{};
    final slots = <String, Set<String>>{};
    final times = <String>{};
    for (final c in days.expand((d) => byDay[d]!)) {
      final key = '${_v(c, 'course_code')}|${_v(c, 'course_type')}';
      courses[key] = [
        '${_v(c, 'course_code')} - ${_v(c, 'course_name')}',
        _v(c, 'course_type'),
        '',
        _v(c, 'venue'),
        _v(c, 'faculty'),
      ];
      slots.putIfAbsent(key, () => {}).addAll(_v(c, 'slot').split('+').where((s) => s.isNotEmpty));
      times.add(_v(c, 'start_time'));
    }
    final keys = courses.keys.toList()..sort();
    final columns = times.toList()..sort();
    final border = TableBorder.all(color: const Color(0xFFB9C7D6));

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('My timetable', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.black)),
          const SizedBox(height: 10),
          Table(
            border: border,
            defaultColumnWidth: const FixedColumnWidth(110),
            columnWidths: const {0: FixedColumnWidth(260), 4: FixedColumnWidth(190)},
            children: [
              TableRow(children: [for (final h in ['Course', 'Type', 'Slot', 'Venue', 'Faculty']) _cell(h, head: true)]),
              for (final k in keys)
                TableRow(children: [for (var i = 0; i < 5; i++) _cell(i == 2 ? slots[k]!.join('+') : courses[k]![i])]),
            ],
          ),
          const SizedBox(height: 16),
          Table(
            border: border,
            defaultColumnWidth: const FixedColumnWidth(90),
            children: [
              TableRow(children: [_cell('Day', head: true), for (final t in columns) _cell(t, head: true)]),
              for (final d in days)
                TableRow(children: [
                  _cell(d.substring(0, 3).toUpperCase()),
                  for (final t in columns)
                    () {
                      final here = byDay[d]!.where((c) => _v(c, 'start_time') == t);
                      if (here.isEmpty) return _cell('-');
                      return _cell(
                        here.map((c) => '${_v(c, 'slot')}\n${_v(c, 'course_code')}\n${_v(c, 'venue')}').join('\n'),
                        fill: const Color(0xFFBBCB86),
                      );
                    }(),
                ]),
            ],
          ),
        ],
      ),
    );
  }
}
