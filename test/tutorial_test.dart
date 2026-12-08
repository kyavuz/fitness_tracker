import 'dart:io';

import 'package:fitness_tracker/tutorial/tutorial.dart';
import 'package:fitness_tracker/tutorial/tutorial_steps.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _steps = [
  TutorialStep('first', 'Birinci', 'bir', initial: true),
  TutorialStep('second', 'İkinci', 'iki', initial: true),
];
const _later = TutorialStep('later', 'Yeni özellik', 'üç');

Future<TutorialStore> _store({
  bool hasProfiles = false,
  List<TutorialStep> steps = _steps,
}) async {
  final store = TutorialStore(
    hasProfiles: () async => hasProfiles,
    steps: steps,
  );
  await store.load();
  return store;
}

Widget _app({List<TutorialStep> steps = _steps}) => TutorialHost(
  createStore: () =>
      TutorialStore(hasProfiles: () async => false, steps: steps),
  child: const MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          // Reversed on purpose: the step list decides the order.
          TutorialTarget(id: 'second', child: Text('hedef 2')),
          TutorialTarget(id: 'first', child: Text('hedef 1')),
        ],
      ),
    ),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(tutorialStartDelay);
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a seen step does not come back', () async {
    final store = await _store();
    expect(store.isPending('first'), isTrue);

    await store.markSeen(['first']);

    final reopened = await _store();
    expect(reopened.isPending('first'), isFalse);
    expect(reopened.isPending('second'), isTrue);
  });

  test('existing users only see steps added after the first release', () async {
    final store = await _store(hasProfiles: true, steps: [..._steps, _later]);

    expect(store.isPending('first'), isFalse);
    expect(store.isPending('second'), isFalse);
    expect(store.isPending('later'), isTrue);
  });

  test('a new install that creates a profile keeps its tutorial', () async {
    await _store();

    final reopened = await _store(hasProfiles: true);

    expect(reopened.isPending('first'), isTrue);
  });

  test('closing everything still lets later steps appear', () async {
    await (await _store()).skipAll();

    final updated = await _store(steps: [..._steps, _later]);

    expect(updated.isPending('first'), isFalse);
    expect(updated.isPending('later'), isTrue);
  });

  test('reset brings every step back, also for existing users', () async {
    final store = await _store(hasProfiles: true);

    await store.reset();

    final reopened = await _store(hasProfiles: true);
    expect(reopened.isPending('first'), isTrue);
  });

  test('step ids are unique and each has a target in the app', () {
    final ids = tutorialSteps.map((step) => step.id).toList();
    expect(ids.toSet().length, ids.length);

    final source = File('lib/main.dart').readAsStringSync();
    for (final id in ids) {
      expect(source, contains("'$id'"), reason: id);
    }
  });

  testWidgets('walks through the steps once', (tester) async {
    await tester.pumpWidget(_app());
    await _settle(tester);
    expect(find.text('Birinci'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);

    await tester.tap(find.text('İleri'));
    await _settle(tester);
    expect(find.text('İkinci'), findsOneWidget);

    await tester.tap(find.text('Anladım'));
    await _settle(tester);
    expect(find.text('İkinci'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app());
    await _settle(tester);
    expect(find.text('Birinci'), findsNothing);
  });

  testWidgets('tapping the highlighted widget counts as seen', (tester) async {
    await tester.pumpWidget(_app());
    await _settle(tester);

    await tester.tapAt(tester.getCenter(find.text('hedef 1')));
    await _settle(tester);
    expect(find.text('2/2'), findsOneWidget);

    await tester.tapAt(tester.getCenter(find.text('hedef 2')));
    await _settle(tester);
    expect(find.text('Tümünü kapat'), findsNothing);
  });

  testWidgets('back button skips the tour without leaving the page', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await _settle(tester);

    await tester.binding.handlePopRoute();
    await _settle(tester);

    expect(find.text('Birinci'), findsNothing);
    expect(find.text('hedef 1'), findsOneWidget);
  });
}
