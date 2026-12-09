/// "Try with sample data": a made-up student, answered inside the app. Nothing here reaches
/// VTOP or any server. It exists so people without a VTOP account (including app store
/// reviewers) can see the app.
library;

import 'package:intl/intl.dart';

class DemoData {
  DemoData._();

  static const user = 'DEMO';
  static const semesterId = 'DEMO';
  static const semesterName = 'Sample semester';

  static bool isDemo(String? username) => username?.trim().toUpperCase() == user;

  // code, name, type, slot, teacher, room, attended, total
  static const _courses = [
    ('DEM1001', 'Programming Fundamentals', 'TH', 'A1+TA1', 'Sample Teacher A', 'B-101', 22, 24),
    ('DEM2002', 'Data Structures', 'TH', 'B1+TB1', 'Sample Teacher B', 'B-204', 17, 23),
    ('DEM2003', 'Discrete Mathematics', 'TH', 'C1+TC1', 'Sample Teacher C', 'C-012', 19, 22),
    ('DEM3004', 'Web Technologies', 'ETH', 'D1+TD1', 'Sample Teacher D', 'C-110', 15, 20),
    ('DEM3004', 'Web Technologies', 'ELA', 'L1+L2', 'Sample Teacher D', 'LAB-3', 10, 10),
  ];

  static Map<String, dynamic> _class(int i, String start, String end) {
    final c = _courses[i];
    return {
      'course_code': c.$1, 'course_name': c.$2, 'course_type': c.$3, 'slot': c.$4, 'faculty': c.$5, 'venue': c.$6,
      'start_time': start, 'end_time': end,
    };
  }

  static Map<String, dynamic> timetable() => {
        'Monday': [_class(0, '09:00', '09:50'), _class(1, '11:00', '11:50'), _class(3, '14:00', '14:50')],
        'Tuesday': [_class(2, '10:00', '10:50'), _class(4, '14:00', '15:40')],
        'Wednesday': [_class(0, '09:00', '09:50'), _class(2, '11:00', '11:50'), _class(1, '15:00', '15:50')],
        'Thursday': [_class(3, '10:00', '10:50'), _class(1, '12:00', '12:50')],
        'Friday': [_class(0, '09:00', '09:50'), _class(2, '14:00', '14:50'), _class(3, '16:00', '16:50')],
        'Saturday': <Map<String, dynamic>>[],
        'Sunday': <Map<String, dynamic>>[],
      };

  static List<Map<String, dynamic>> attendance() => [
        for (final c in _courses)
          {
            'course_code': c.$1, 'course_name': c.$2, 'course_type': c.$3, 'course_slot': c.$4, 'faculty': c.$5,
            'attended_classes': '${c.$7}', 'total_classes': '${c.$8}',
            'attendance_percentage': '${(c.$7 * 100 / c.$8).round()}', 'debar_status': '-',
          },
      ];

  static Map<String, dynamic> _mark(String title, int scored, int max, int weight) => {
        'mark_title': title, 'scored_mark': '$scored', 'max_mark': '$max', 'weightage': '$weight',
        'weightage_mark': (scored * weight / max).toStringAsFixed(1),
      };

  static List<Map<String, dynamic>> marks() => [
        for (final (i, c) in _courses.indexed)
          {
            'course_code': c.$1, 'course_title': c.$2, 'course_type': c.$3, 'faculty': c.$5, 'slot': c.$4,
            'details': [_mark('Assessment 1', 38 - i * 3, 50, 15), _mark('Assignment', 9, 10, 10), _mark('Assessment 2', 41 - i * 2, 50, 15)],
          },
      ];

  static List<Map<String, dynamic>> exams(DateTime now) => [
        {
          'exam_type': 'FAT',
          'subjects': [
            for (final (i, c) in _courses.take(4).indexed)
              {
                'course_code': c.$1, 'course_name': c.$2, 'slot': c.$4,
                'exam_date': DateFormat('dd-MMM-yyyy').format(now.add(Duration(days: 12 + i * 2))),
                'exam_session': 'FN', 'reporting_time': '09:15 AM', 'exam_time': '09:30 AM - 12:30 PM',
                'venue': 'B-101', 'seat_location': 'R${i + 1}C2', 'seat_number': '${14 + i}',
              },
          ],
        },
      ];

  static Map<String, dynamic> profile() => {'student_name': 'Sample Student', 'application_number': 'DEMO', 'email': '', 'blood_group': '', 'dob': ''};

  static Map<String, dynamic> grades() => {'cgpa': '8.42', 'credits_earned': '91.0', 'credits_registered': '91.0', 'courses': <dynamic>[]};

  static List<Map<String, dynamic>> credits() => [
        {'category': 'University Core', 'total': 89, 'earned': 65},
        {'category': 'Programme Core', 'total': 40, 'earned': 20},
        {'category': 'Programme Elective', 'total': 22, 'earned': 6},
        {'category': 'University Elective', 'total': 9, 'earned': 0},
        {'category': 'Total Credits', 'total': 160, 'earned': 91},
      ];

  static List<Map<String, dynamic>> baskets() => [
        {'name': 'Sample foundation basket', 'minimum': 20, 'earned': 20, 'remaining': 0},
        {'name': 'Sample project basket', 'minimum': 22, 'earned': 2, 'remaining': 20},
      ];

  /// Two months from [now]: weekdays teach, Sundays and Saturdays do not.
  static Map<String, dynamic> calendar(DateTime now) => {
        'semester_id': semesterId,
        'class_group_id': 'COMB',
        'months': [
          for (var m = 0; m < 2; m++)
            {
              'label': DateFormat('MMM-yyyy').format(DateTime(now.year, now.month + m)).toUpperCase(),
              'cal_date': DateFormat('01-MMM-yyyy').format(DateTime(now.year, now.month + m)).toUpperCase(),
            },
        ],
        'days': [
          for (var d = DateTime(now.year, now.month); d.isBefore(DateTime(now.year, now.month + 2)); d = DateTime(d.year, d.month, d.day + 1))
            {
              'date': DateFormat('yyyy-MM-dd').format(d),
              'day': d.day,
              'weekday': DateFormat('EEEE').format(d),
              'events': [
                d.weekday >= DateTime.saturday
                    ? {'description': 'No Instructional Day', 'label': 'Holiday'}
                    : {'description': 'Instructional Day', 'label': 'WorkingDay'}
              ],
            },
        ],
      };

  /// What a VTOP request is answered with in the demo.
  static dynamic answer(String path, [DateTime? at]) {
    final now = at ?? DateTime.now();
    return switch (path) {
      '/student/semesters' => <String, dynamic>{
          'semesters': [
            {'id': semesterId, 'name': semesterName}
          ]
        },
      '/student/all_data' => <String, dynamic>{
          'profile': profile(), 'attendance': attendance(), 'timetable': timetable(), 'marks': marks(),
          'grade_history': grades(), 'exam_schedule': exams(now),
        },
      '/student/profile' => profile(),
      '/student/attendance' => attendance(),
      '/student/timetable' => timetable(),
      '/student/marks' => marks(),
      '/student/exam_schedule' => exams(now),
      '/student/grade_history' => grades(),
      '/student/credits' => credits(),
      '/student/credit_baskets' => baskets(),
      '/student/academic_calendar' => calendar(now),
      _ => throw Exception('Not available in the demo. Sign in with VTOP to use this.'),
    };
  }
}
