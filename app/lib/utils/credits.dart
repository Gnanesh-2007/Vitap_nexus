/// Rows of the credits distribution and the baskets inside them.
library;

String fmtCredits(double v) => v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

double _fraction(double earned, double needed) => needed <= 0 ? 0 : (earned / needed).clamp(0, 1).toDouble();

class CreditRow {
  final String category;
  final double total;
  final double earned;
  const CreditRow(this.category, this.total, this.earned);

  double get progress => _fraction(earned, total);

  bool get isTotal => category.toLowerCase().startsWith('total');

  String get summary {
    final left = total - earned;
    return '${fmtCredits(earned)} of ${fmtCredits(total)} earned · ${left > 0 ? '${fmtCredits(left)} to go' : 'done'}';
  }

  /// VTOP's code for the category, or null for rows that cannot be opened.
  String? get option => const {
        'university core': 'UC',
        'programme core': 'PC',
        'programme elective': 'PE',
        'university elective': 'UE',
      }[category.toLowerCase().trim()];

  static List<CreditRow> parse(List<dynamic> raw) => [
        for (final r in raw.whereType<Map>())
          CreditRow('${r['category']}', (r['total'] as num).toDouble(), (r['earned'] as num).toDouble()),
      ];
}

List<CreditRow> categories(List<CreditRow> rows) => [for (final r in rows) if (!r.isTotal) r];

/// VTOP's own total row, or the sum of the categories when it sends none.
CreditRow overall(List<CreditRow> rows) {
  for (final r in rows) {
    if (r.isTotal) return r;
  }
  return CreditRow('Total', rows.fold(0, (a, r) => a + r.total), rows.fold(0, (a, r) => a + r.earned));
}

class CreditBasket {
  final String name;
  final double minimum;
  final double earned;
  final double remaining;
  const CreditBasket(this.name, this.minimum, this.earned, this.remaining);

  double get progress => _fraction(earned, minimum);

  static List<CreditBasket> parse(List<dynamic> raw) => [
        for (final b in raw.whereType<Map>())
          CreditBasket('${b['name']}', (b['minimum'] as num).toDouble(), (b['earned'] as num).toDouble(), (b['remaining'] as num).toDouble()),
      ];
}
