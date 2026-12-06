import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:fitness_tracker/about_licenses.dart';
import 'package:fitness_tracker/muscle_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled catalog matches pluralized free-form exercise names', () async {
    final catalog = await ExerciseMuscleCatalog.load();

    expect(catalog.exercises, hasLength(greaterThan(800)));
    expect(catalog.exactMatch('Hammer curl')?.name, 'Hammer Curls');
    expect(catalog.exactMatch('DB Bench Press')?.name, 'Dumbbell Bench Press');
  });

  test('everyday exercise names resolve to a catalog entry', () async {
    final catalog = await ExerciseMuscleCatalog.load();
    const expected = {
      'Chest Fly Machine': 'Butterfly',
      'Reverse Peck Deck': 'Reverse Machine Flyes',
      'Cable Pushdown': 'Triceps Pushdown',
      'Crunch Machine': 'Ab Crunch Machine',
      'Hammer Curl': 'Hammer Curls',
      'Barbell Row': 'Bent Over Barbell Row',
      'Smith Machine Bench Press': 'Smith Machine Bench Press',
      'Wide Grip Latt Pulldown': 'Wide-Grip Lat Pulldown',
      'Dumbell Lateral Raises': 'Side Lateral Raise',
      'Shoulder Press Machine': 'Machine Shoulder (Military) Press',
      'Strict Curl': 'EZ-Bar Curl',
      'Cable Row': 'Seated Cable Rows',
      'Overhead Cable Triceps Extension':
          'Cable Rope Overhead Triceps Extension',
    };
    for (final MapEntry(:key, :value) in expected.entries) {
      expect(catalog.exactMatch(key)?.name, value, reason: key);
    }
  });

  test('catalog keeps old ids and records sources', () async {
    final catalog = await ExerciseMuscleCatalog.load();

    expect(catalog.byId, hasLength(catalog.exercises.length));
    expect(catalog.byId['Hammer_Curls']?.name, 'Hammer Curls');
    for (final entry in catalog.exercises) {
      expect(entry.primaryMuscles, isNotEmpty, reason: entry.id);
      expect(entry.sources, isNotEmpty, reason: entry.id);
      final muscles = [
        ...entry.primaryMuscles,
        ...entry.secondaryMuscles,
        ...entry.tertiaryMuscles,
      ];
      // Every catalog muscle must be one the app can draw and store.
      expect(
        ExerciseMuscleMapping.isValidJson(
          ExerciseMuscleMapping.manual(
            primaryMuscles: muscles.toSet().toList(),
            secondaryMuscles: const [],
          ).toJson(),
        ),
        isTrue,
        reason: entry.id,
      );
    }
  });

  test('tertiary muscles are optional, stored and weighted', () {
    final mapping = ExerciseMuscleMapping.tryParse(
      const ExerciseMuscleMapping.manual(
        primaryMuscles: ['chest'],
        secondaryMuscles: ['triceps'],
        tertiaryMuscles: ['shoulders'],
      ).toJson(),
    );
    expect(mapping?.tertiaryMuscles, ['shoulders']);
    expect(
      ExerciseMuscleMapping.tryParse(
        '{"primary":["chest"],"secondary":[]}',
      )?.tertiaryMuscles,
      isEmpty,
    );
    expect(
      ExerciseMuscleMapping.tryParse(
        '{"primary":["chest"],"secondary":[],"tertiary":["chest"]}',
      ),
      isNull,
    );
    expect(
      muscleContributions(
        primaryMuscles: ['chest'],
        secondaryMuscles: [],
        tertiaryMuscles: ['shoulders'],
        setCount: 4,
      ),
      {'chest': 4, 'deltoids': 1},
    );
  });

  test('every license text is bundled', () async {
    for (final (_, file) in bundledLicenses) {
      final text = await rootBundle.loadString('assets/licenses/$file');
      expect(text, isNotEmpty, reason: file);
    }
  });

  testWidgets('about card shows attributions and disclaimer', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: LicensesCard())),
      ),
    );

    expect(find.text('Lisanslar ve atıflar'), findsOneWidget);
    expect(find.text('MoveKit (movekit.com)'), findsOneWidget);
    expect(find.text(legalDisclaimer), findsOneWidget);
  });

  test('catalog suggestions rank close names without auto-selecting', () {
    final catalog = ExerciseMuscleCatalog.fromJson([
      {
        'id': 'barbell_bench',
        'name': 'Barbell Bench Press',
        'primaryMuscles': ['chest'],
        'secondaryMuscles': ['triceps'],
      },
      {
        'id': 'incline_bench',
        'name': 'Incline Dumbbell Bench Press',
        'primaryMuscles': ['chest'],
        'secondaryMuscles': ['shoulders'],
      },
    ]);

    expect(catalog.exactMatch('barbell bench'), isNull);
    expect(
      catalog.suggestions('barbell bench').first.name,
      'Barbell Bench Press',
    );
  });

  test('ambiguous normalized names require an explicit choice', () {
    final catalog = ExerciseMuscleCatalog.fromJson([
      {
        'id': 'band_squat',
        'name': 'Squat with Bands',
        'primaryMuscles': ['quadriceps'],
        'secondaryMuscles': ['glutes'],
      },
      {
        'id': 'bands_squat',
        'name': 'Squats - With Bands',
        'primaryMuscles': ['quadriceps'],
        'secondaryMuscles': ['glutes'],
      },
    ]);

    expect(catalog.exactMatch('Squat with Band'), isNull);
    expect(catalog.suggestions('Squat with Band'), hasLength(2));
  });

  test('weighted muscle contribution counts primary and secondary sets', () {
    expect(
      muscleContributions(
        primaryMuscles: ['chest'],
        secondaryMuscles: ['triceps'],
        setCount: 4,
      ),
      {'chest': 4, 'triceps': 2},
    );
  });

  test('manual muscle mapping round-trips and validates group names', () {
    final mapping = const ExerciseMuscleMapping.manual(
      primaryMuscles: ['chest'],
      secondaryMuscles: ['triceps'],
    );

    expect(ExerciseMuscleMapping.tryParse(mapping.toJson()), isNotNull);
    expect(ExerciseMuscleMapping.isValidJson(mapping.toJson()), isTrue);
    expect(
      ExerciseMuscleMapping.isValidJson('{"primary":["unknown"]}'),
      isFalse,
    );
  });

  testWidgets('exercise picker selects a catalog match with muscle details', (
    tester,
  ) async {
    final catalog = ExerciseMuscleCatalog.fromJson([
      {
        'id': 'hammer_curls',
        'name': 'Hammer Curls',
        'primaryMuscles': ['biceps'],
        'secondaryMuscles': ['forearms'],
      },
    ]);
    ExerciseNameSelection? selection;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selection = await showDialog<ExerciseNameSelection>(
                  context: context,
                  builder: (_) => ExerciseNamePickerDialog(catalog: catalog),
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
    await tester.enterText(find.byType(TextField), 'hammer curl');
    await tester.pump();
    expect(find.textContaining('Birincil: Biceps'), findsOneWidget);
    await tester.tap(find.text('Hammer Curls'));
    await tester.pumpAndSettle();

    expect(selection?.name, 'Hammer Curls');
    expect(selection?.catalogEntry?.id, 'hammer_curls');
    expect(tester.takeException(), isNull);
  });

  testWidgets('exercise picker allows a free-form name', (tester) async {
    final catalog = ExerciseMuscleCatalog.fromJson([]);
    ExerciseNameSelection? selection;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selection = await showDialog<ExerciseNameSelection>(
                  context: context,
                  builder: (_) => ExerciseNamePickerDialog(catalog: catalog),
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
    await tester.enterText(find.byType(TextField), 'Custom movement');
    await tester.pump();
    await tester.tap(find.text('“Custom movement” olarak serbest ekle'));
    await tester.pumpAndSettle();

    expect(selection?.name, 'Custom movement');
    expect(selection?.catalogEntry, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('front and back muscle diagrams render bundled SVG assets', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MuscleBodyDiagram(highlights: {'biceps': Color(0xFFE44848)}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
