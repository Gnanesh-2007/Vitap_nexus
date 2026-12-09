import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/widgets/grow_route.dart';

void main() {
  testWidgets('a page opens out of the tapped tile and closes again', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (tile) => TextButton(
            onPressed: () {
              growFrom(tile);
              Navigator.of(tile).push(growRoute<void>(const Scaffold(body: Text('INSIDE'))));
            },
            child: const Text('TILE'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('TILE'));
    await t.pump(const Duration(milliseconds: 150));
    expect(t.takeException(), isNull);
    await t.pumpAndSettle();
    expect(find.text('INSIDE'), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    expect(find.text('INSIDE'), findsNothing);
  });
}
