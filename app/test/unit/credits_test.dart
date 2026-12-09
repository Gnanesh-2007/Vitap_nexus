import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/screens/credits_screen.dart';
import 'package:vitap_nexus_app/utils/credits.dart';

const _rows = [
  {'category': 'University Core', 'total': 89, 'earned': 65},
  {'category': 'University Elective', 'total': 9, 'earned': 0},
  {'category': 'Total Credits', 'total': 160, 'earned': 91},
];

void main() {
  test('the total row is the headline, not a category', () {
    final rows = CreditRow.parse(_rows);
    expect(overall(rows).earned, 91);
    expect(categories(rows), hasLength(2));
    expect(rows.first.summary, '65 of 89 earned · 24 to go');
    expect(overall(categories(rows)).total, 98);
  });

  testWidgets('a category opens into its baskets and shares as a picture', (t) async {
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: CreditsScreen(
          loadRows: () async => _rows,
          loadBaskets: (o) async => o == 'UC'
              ? [
                  {'name': 'English Basket', 'minimum': 6, 'earned': 6, 'remaining': 0}
                ]
              : [],
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('57% of your degree'), findsOneWidget);
    await t.tap(find.text('University Core'));
    await t.pumpAndSettle();
    expect(find.text('English Basket'), findsOneWidget);

    await t.tap(find.byTooltip('Share as picture'));
    await t.pumpAndSettle();
    expect(find.text('My credits'), findsOneWidget);
    expect(find.text('Share picture'), findsOneWidget);
  });
}
