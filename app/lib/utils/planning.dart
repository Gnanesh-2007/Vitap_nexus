/// Small sums behind the attendance slider and the marks target.
library;

/// Attendance after the next [classes] classes, all attended or all missed.
double attendanceAfter(int attended, int total, int classes, {required bool attend}) {
  final t = total + classes;
  return t <= 0 ? 0 : (attended + (attend ? classes : 0)) * 100 / t;
}

/// What the assessments not yet uploaded must bring for the course total to reach [target].
class MarkTarget {
  /// Weightage (out of 100) already scored, and already assessed.
  final double earned;
  final double assessed;
  const MarkTarget(this.earned, this.assessed);

  double get left => (100 - assessed).clamp(0, 100).toDouble();
  double need(double target) => (target - earned).clamp(0, 100).toDouble();
  bool reachable(double target) => need(target) <= left + 0.001;

  static MarkTarget from(List<dynamic> details) {
    var earned = 0.0, assessed = 0.0;
    for (final d in details.whereType<Map>()) {
      final weight = double.tryParse('${d['weightage']}') ?? 0;
      final got = double.tryParse('${d['weightage_mark']}');
      if (got == null) continue; // not marked yet, so its weightage is still open
      earned += got;
      assessed += weight;
    }
    return MarkTarget(earned, assessed);
  }
}
