import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_tracker/database.dart';
import 'package:fitness_tracker/excel_backup.dart';
import 'package:fitness_tracker/units.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('converts with two stored decimals and survives the round trip', () {
    expect(WeightUnit.lb.toKg(2), 0.91);
    expect(WeightUnit.lb.toKg(80), 36.29);
    expect(WeightUnit.lb.format(36.29), '80');
    expect(WeightUnit.kg.format(36), '36');
    for (var pounds = 0.0; pounds <= 600; pounds += 0.5) {
      expect(WeightUnit.lb.fromKg(WeightUnit.lb.toKg(pounds)), pounds);
    }
    expect(parseNumber('36,5'), 36.5);
    expect(parseNumber(''), isNull);
  });

  /// A pound profile with one exercise: 3x5-8, 100 lb, +/- 5 lb.
  Future<(Profile, int, int)> poundProfile() async {
    final profileId = await db.createProfile('Pound');
    await db.setProfileWeightUnit(profileId, WeightUnit.lb);
    final workoutId = await db.createWorkout(profileId, 'A');
    final exerciseId = await db.createExercise(profileId, 'Squat');
    await db.addExerciseToWorkout(workoutId, exerciseId);
    await db.saveRule(
      exerciseId: exerciseId,
      setCount: 3,
      minReps: 5,
      maxReps: 8,
      startingWeight: WeightUnit.lb.toKg(100),
      increaseWeight: WeightUnit.lb.toKg(5),
      decreaseWeight: WeightUnit.lb.toKg(5),
    );
    final profile = await db.select(db.profiles).getSingle();
    return (profile, workoutId, exerciseId);
  }

  Future<void> train(int profileId, int workoutId, int exerciseId) async {
    final sessionId = await db.createWorkoutSession(
      profileId: profileId,
      workoutId: workoutId,
    );
    final weight = await db.calculatedWeightFor(exerciseId);
    for (var set = 0; set < 3; set++) {
      await db.updateSessionSet(
        sessionId: sessionId,
        exerciseId: exerciseId,
        setIndex: set,
        reps: 8,
        performedWeight: weight,
        repsText: '8',
        weightText: WeightUnit.lb.format(weight),
      );
    }
    await db.completeWorkoutSession(sessionId);
  }

  test('progression in pounds does not collect fractions', () async {
    final (profile, workoutId, exerciseId) = await poundProfile();
    for (var week = 0; week < 20; week++) {
      await train(profile.id, workoutId, exerciseId);
    }
    final next = await db.calculatedWeightFor(exerciseId);
    expect(WeightUnit.lb.fromKg(next), 200);
  });

  test('a pound profile exports pounds and imports them back', () async {
    final (profile, workoutId, exerciseId) = await poundProfile();
    await train(profile.id, workoutId, exerciseId);

    final workbook = await buildWeeklyWorkbook(db, profile);
    final sheet = workbook['hafta ${workbook.tables.keys.first.split(' ')[1]}'];
    String cell(String id) => cellText(sheet.cell(CellIndex.indexByString(id)));
    expect(cell('B2'), 'hesaplanan ağırlık (lb)');
    expect(cell('C2'), 'yapılan ağırlık (lb)');
    expect(cell('B3'), '100');
    expect(cell('C3'), '100');

    final data = parseWeeklyWorkbook(workbook)!.data;
    expect(data.setLogs.first.performedWeight, WeightUnit.lb.toKg(100));
    expect(data.rules.single.increaseWeight, WeightUnit.lb.toKg(5));

    sheet.cell(CellIndex.indexByString('C3')).value = IntCellValue(110);
    final edited = parseWeeklyWorkbook(workbook)!.data;
    expect(edited.setLogs.first.performedWeight, WeightUnit.lb.toKg(110));
  });

  test('a kilogram profile shows pound entries in kilograms', () async {
    final (profile, workoutId, exerciseId) = await poundProfile();
    await train(profile.id, workoutId, exerciseId);
    await db.setProfileWeightUnit(profile.id, WeightUnit.kg);
    final updated = await db.select(db.profiles).getSingle();

    final workbook = await buildWeeklyWorkbook(db, updated);
    final sheet = workbook.tables.values.first;
    expect(cellText(sheet.rows[1][2]), 'yapılan ağırlık');
    expect(cellText(sheet.rows[2][2]), '45.36');
  });

  test('a hand written workbook is read in the target unit', () async {
    final (profile, workoutId, exerciseId) = await poundProfile();
    await train(profile.id, workoutId, exerciseId);
    final workbook = await buildWeeklyWorkbook(db, profile);
    workbook.delete('veri');
    final sheet = workbook.tables.values.first;
    sheet.cell(CellIndex.indexByString('B2')).value = TextCellValue(
      'hesaplanan ağırlık',
    );
    sheet.cell(CellIndex.indexByString('C2')).value = TextCellValue(
      'yapılan ağırlık',
    );

    final data = parseWeeklyWorkbook(
      workbook,
      defaultUnit: WeightUnit.lb,
    )!.data;
    expect(data.setLogs.first.performedWeight, WeightUnit.lb.toKg(100));
    expect(data.rules.single.increaseWeight, WeightUnit.lb.toKg(5));
  });
}
