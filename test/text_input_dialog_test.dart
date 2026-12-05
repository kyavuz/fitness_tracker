import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_tracker/main.dart';

void main() {
  testWidgets('disposes the text controller after closing the dialog', (
    tester,
  ) async {
    final results = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                results.add(
                  await showDialog<String>(
                    context: context,
                    builder: (_) => const TextInputDialog(
                      title: 'Yeni profil',
                      confirmLabel: 'Tamam',
                    ),
                  ),
                );
              },
              child: const Text('Aç'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Yeni profil');
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    expect(results, ['Yeni profil']);
    expect(tester.takeException(), isNull);
  });
}
