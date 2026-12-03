import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import 'database.dart';
import 'progression.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ProviderScope(child: FitnessApp()));
}

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

const _fileAccessChannel = MethodChannel('fitness_tracker/file_access');
const _excelMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

class FitnessApp extends StatelessWidget {
  const FitnessApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF64D3A8);
    final lightScheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'Fitness Tracker',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: const Color(0xFFF3F7F5),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: const Color(0xFF111713),
        cardTheme: CardThemeData(
          elevation: 0,
          color: const Color(0xFF1A221E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF202A24),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      themeMode: ThemeMode.dark,
      home: const ProfileScreen(),
    );
  }
}

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Profiller')),
      body: StreamBuilder<List<Profile>>(
        stream: db.select(db.profiles).watch(),
        builder: (context, snapshot) {
          final profiles = snapshot.data ?? [];
          if (profiles.isEmpty) {
            return const Center(
              child: Text('Başlamak için bir profil oluşturun.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: profiles.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, index) {
              final profile = profiles[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(profile.name.characters.first.toUpperCase()),
                  ),
                  title: Text(profile.name),
                  subtitle: Text(
                    'Oluşturuldu: ${DateFormat('d MMM y').format(profile.createdAt)}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'rename') {
                        final name = await _prompt(
                          context,
                          'Profil adı',
                          profile.name,
                        );
                        if (name != null && name.trim().isNotEmpty) {
                          await (db.update(
                            db.profiles,
                          )..where((t) => t.id.equals(profile.id))).write(
                            ProfilesCompanion(name: Value(name.trim())),
                          );
                        }
                      } else if (value == 'delete') {
                        final confirmed = await _confirm(
                          context,
                          '${profile.name} profili silinsin mi? Tüm veriler kaybolur.',
                        );
                        if (confirmed) {
                          await (db.delete(
                            db.profiles,
                          )..where((t) => t.id.equals(profile.id))).go();
                        }
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'rename',
                        child: Text('Adı değiştir'),
                      ),
                      PopupMenuItem(value: 'delete', child: Text('Sil')),
                    ],
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => HomeScreen(profile: profile),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await _prompt(context, 'Yeni profil');
          if (name != null && name.trim().isNotEmpty) {
            await db.createProfile(name.trim());
          }
        },
        icon: const Icon(Icons.person_add),
        label: const Text('Profil oluştur'),
      ),
    );
  }
}

class HomeScreen extends ConsumerStatefulWidget {
  final Profile profile;
  const HomeScreen({super.key, required this.profile});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      ExercisesPage(profile: widget.profile),
      WorkoutsPage(profile: widget.profile),
      HistoryPage(profile: widget.profile),
      BackupPage(profile: widget.profile),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.profile.name),
        actions: [
          IconButton(
            tooltip: 'Profili değiştir',
            icon: const Icon(Icons.switch_account),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.sports_gymnastics),
            label: 'Hareketler',
          ),
          NavigationDestination(
            icon: Icon(Icons.fitness_center),
            label: 'Workoutlar',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'Geçmiş'),
          NavigationDestination(icon: Icon(Icons.backup), label: 'Yedek'),
        ],
      ),
    );
  }
}

class ExercisesPage extends ConsumerWidget {
  final Profile profile;
  const ExercisesPage({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final query = db.select(db.exercises)
      ..where((e) => e.profileId.equals(profile.id));

    return Scaffold(
      body: StreamBuilder<List<Exercise>>(
        stream: query.watch(),
        builder: (context, snapshot) {
          final exercises = snapshot.data ?? [];
          if (exercises.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Henüz hareket tanımlanmamış.\nWorkout içinde bir hareket adı girerek oluşturabilirsin.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: exercises.length,
            itemBuilder: (_, index) {
              final exercise = exercises[index];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.sports_gymnastics),
                  ),
                  title: Text(exercise.name),
                  subtitle: FutureBuilder<ExerciseRule?>(
                    future: db.ruleForExercise(exercise.id),
                    builder: (_, ruleSnapshot) {
                      final rule = ruleSnapshot.data;
                      if (rule == null) {
                        return const Text('Kurallar tanımlanmadı');
                      }
                      return Text(
                        '${rule.setCount} set • ${rule.minReps}-${rule.maxReps} tekrar • ${rule.startingWeight} kg',
                      );
                    },
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'edit') {
                        await _editProfileExercise(context, db, exercise);
                      } else if (value == 'delete') {
                        final confirmed = await _confirm(
                          context,
                          '${exercise.name} hareketi silinsin mi? İlişkili workout kayıtlarından kaldırılır.',
                        );
                        if (confirmed) {
                          await (db.delete(
                            db.exercises,
                          )..where((e) => e.id.equals(exercise.id))).go();
                        }
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('Kuralları düzenle'),
                      ),
                      PopupMenuItem(value: 'delete', child: Text('Sil')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await _prompt(context, 'Yeni hareket adı');
          if (name == null || name.trim().isEmpty) return;
          final candidates = await (db.select(
            db.exercises,
          )..where((e) => e.profileId.equals(profile.id))).get();
          Exercise? existing;
          for (final candidate in candidates) {
            if (candidate.name == name.trim()) {
              existing = candidate;
              break;
            }
          }
          if (existing != null) {
            await _editProfileExercise(context, db, existing);
            return;
          }
          final id = await db.createExercise(profile.id, name.trim());
          final exercise = await (db.select(
            db.exercises,
          )..where((e) => e.id.equals(id))).getSingle();
          await _editProfileExercise(context, db, exercise);
        },
        icon: const Icon(Icons.add),
        label: const Text('Hareket'),
      ),
    );
  }
}

Future<void> _editProfileExercise(
  BuildContext context,
  AppDatabase db,
  Exercise exercise,
) async {
  final existing = await db.ruleForExercise(exercise.id);
  final values = await showDialog<Map<String, double>>(
    context: context,
    builder: (_) =>
        _RuleDialog(exerciseName: exercise.name, existing: existing),
  );
  if (values == null) return;
  await db.saveRule(
    exerciseId: exercise.id,
    setCount: values['setCount']!.round(),
    minReps: values['minReps']!.round(),
    maxReps: values['maxReps']!.round(),
    startingWeight: values['startingWeight']!,
    increaseWeight: values['increaseWeight']!,
    decreaseWeight: values['decreaseWeight']!,
  );
}

DateTime _weekMonday(DateTime date) {
  final local = DateTime(date.year, date.month, date.day);
  return local.subtract(Duration(days: local.weekday - DateTime.monday));
}

int _sessionWorkoutWeek(Profile profile, Session session) {
  final snapshot = jsonDecode(session.snapshotJson) as Map<String, dynamic>;
  final storedWeek = snapshot['workoutWeek'];
  if (storedWeek is num && storedWeek > 0) return storedWeek.toInt();
  return _weekNumber(profile.createdAt, session.startedAt);
}

int _activeWorkoutWeekNumber(
  Profile profile,
  List<Workout> workouts,
  List<Session> sessions,
) {
  final currentWeek = sessions.isEmpty
      ? _weekNumber(profile.createdAt, DateTime.now())
      : sessions
            .map((session) => _sessionWorkoutWeek(profile, session))
            .reduce((a, b) => a > b ? a : b);
  if (workouts.isEmpty) return currentWeek;
  final workoutIds = workouts.map((workout) => workout.id).toSet();
  final completed = sessions
      .where(
        (session) =>
            session.completedAt != null &&
            _sessionWorkoutWeek(profile, session) == currentWeek &&
            workoutIds.contains(session.workoutId),
      )
      .map((session) => session.workoutId)
      .toSet();
  return completed.length == workoutIds.length ? currentWeek + 1 : currentWeek;
}

int _weekNumber(DateTime profileCreatedAt, DateTime weekStart) {
  final firstWeek = _weekMonday(profileCreatedAt);
  final difference = weekStart.difference(firstWeek).inDays;
  return (difference / 7).floor() + 1;
}

class WorkoutsPage extends ConsumerWidget {
  final Profile profile;
  const WorkoutsPage({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    return StreamBuilder<List<Workout>>(
      stream: (db.select(
        db.workouts,
      )..where((w) => w.profileId.equals(profile.id))).watch(),
      builder: (context, workoutSnapshot) {
        final workouts = workoutSnapshot.data ?? [];
        final sessionQuery = db.select(db.sessions)
          ..where((s) => s.profileId.equals(profile.id));
        return StreamBuilder<List<Session>>(
          stream: sessionQuery.watch(),
          builder: (context, sessionSnapshot) {
            final sessions = sessionSnapshot.data ?? [];
            final completedSessions = sessions
                .where((session) => session.completedAt != null)
                .toList();
            final weekNumber = _activeWorkoutWeekNumber(
              profile,
              workouts,
              sessions,
            );
            final completedIds = completedSessions
                .where(
                  (session) =>
                      _sessionWorkoutWeek(profile, session) == weekNumber,
                )
                .map((session) => session.workoutId)
                .toSet();
            return Scaffold(
              body: workouts.isEmpty
                  ? const Center(
                      child: Text('Henüz workout yok. İlk workoutunu oluştur.'),
                    )
                  : Column(
                      children: [
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Hafta $weekNumber',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(
                                '${completedIds.where((id) => workouts.any((w) => w.id == id)).length}/${workouts.length} tamamlandı',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: workouts.length,
                            itemBuilder: (_, i) {
                              final completed = completedIds.contains(
                                workouts[i].id,
                              );
                              final statusColor = completed
                                  ? Colors.green
                                  : Colors.redAccent;
                              return Card(
                                color: statusColor.withValues(alpha: 0.12),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: statusColor,
                                    foregroundColor: Colors.white,
                                    child: Icon(
                                      completed ? Icons.check : Icons.close,
                                    ),
                                  ),
                                  title: Text(workouts[i].name),
                                  subtitle: Text(
                                    completed
                                        ? 'Bu hafta tamamlandı'
                                        : 'Bu hafta bekliyor',
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (value) async {
                                      if (value == 'delete') {
                                        final confirmed = await _confirm(
                                          context,
                                          '${workouts[i].name} workoutu silinsin mi?',
                                        );
                                        if (confirmed) {
                                          await (db.delete(db.workouts)..where(
                                                (w) =>
                                                    w.id.equals(workouts[i].id),
                                              ))
                                              .go();
                                        }
                                      } else if (value == 'clear') {
                                        final confirmed = await _confirm(
                                          context,
                                          '${workouts[i].name} içindeki tüm hareketler çıkarılsın mı? Workout ve geçmiş oturumlar korunur.',
                                        );
                                        if (confirmed) {
                                          await db.clearWorkout(workouts[i].id);
                                        }
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'clear',
                                        child: Text('İçeriğini temizle'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Sil'),
                                      ),
                                    ],
                                  ),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => WorkoutDetailPage(
                                        profile: profile,
                                        workout: workouts[i],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
              floatingActionButton: FloatingActionButton(
                onPressed: () async {
                  final name = await _prompt(context, 'Workout adı');
                  if (name != null && name.trim().isNotEmpty) {
                    await db.createWorkout(profile.id, name.trim());
                  }
                },
                child: const Icon(Icons.add),
              ),
            );
          },
        );
      },
    );
  }
}

class WorkoutDetailPage extends ConsumerStatefulWidget {
  final Profile profile;
  final Workout workout;
  const WorkoutDetailPage({
    super.key,
    required this.profile,
    required this.workout,
  });

  @override
  ConsumerState<WorkoutDetailPage> createState() => _WorkoutDetailPageState();
}

class _WorkoutDetailPageState extends ConsumerState<WorkoutDetailPage> {
  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final links = (db.select(db.workoutExercises)
      ..where((w) => w.workoutId.equals(widget.workout.id)));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.workout.name),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: () => _startWorkout(db),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Başlat'),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<WorkoutExercise>>(
        stream: links.watch(),
        builder: (context, snapshot) {
          final items = snapshot.data ?? [];
          return Column(
            children: [
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('Bu workoutta hareket yok'))
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: items.length,
                        onReorder: (oldIndex, newIndex) async {},
                        itemBuilder: (_, i) {
                          final link = items[i];
                          return FutureBuilder<Exercise?>(
                            key: ValueKey(link.id),
                            future:
                                (db.select(db.exercises)..where(
                                      (e) => e.id.equals(link.exerciseId),
                                    ))
                                    .getSingleOrNull(),
                            builder: (_, exerciseSnapshot) {
                              final exercise = exerciseSnapshot.data;
                              if (exercise == null)
                                return const SizedBox.shrink(
                                  key: ValueKey('empty'),
                                );
                              return Card(
                                key: ValueKey(link.id),
                                child: ListTile(
                                  title: Text(exercise.name),
                                  subtitle: FutureBuilder<ExerciseRule?>(
                                    future: db.ruleForExercise(exercise.id),
                                    builder: (_, ruleSnapshot) {
                                      final rule = ruleSnapshot.data;
                                      if (rule == null)
                                        return const Text(
                                          'Kurallar tanımlanmadı',
                                        );
                                      return FutureBuilder<double>(
                                        future: db.calculatedWeightFor(
                                          exercise.id,
                                        ),
                                        builder: (_, weightSnapshot) {
                                          final weight =
                                              weightSnapshot.data ??
                                              rule.startingWeight;
                                          return Text(
                                            '${rule.setCount} set • ${rule.minReps}-${rule.maxReps} tekrar • Hesaplanan: ${weight.toStringAsFixed(1)} kg',
                                          );
                                        },
                                      );
                                    },
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (value) async {
                                      if (value == 'edit') {
                                        await _editRule(context, db, exercise);
                                      } else if (value == 'remove') {
                                        final confirmed = await _confirm(
                                          context,
                                          '${exercise.name} bu workouttan çıkarılsın mı?',
                                        );
                                        if (confirmed) {
                                          await (db.delete(db.workoutExercises)
                                                ..where(
                                                  (l) => l.id.equals(link.id),
                                                ))
                                              .go();
                                        }
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Kuralları düzenle'),
                                      ),
                                      PopupMenuItem(
                                        value: 'remove',
                                        child: Text('Workouttan çıkar'),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  onPressed: () async {
                    final linked =
                        await (db.select(db.workoutExercises)..where(
                              (link) =>
                                  link.workoutId.equals(widget.workout.id),
                            ))
                            .get();
                    final linkedIds = linked
                        .map((link) => link.exerciseId)
                        .toSet();
                    final candidates =
                        await (db.select(db.exercises)..where(
                              (exercise) =>
                                  exercise.profileId.equals(widget.profile.id),
                            ))
                            .get();
                    final available = candidates
                        .where((exercise) => !linkedIds.contains(exercise.id))
                        .toList();
                    if (available.isEmpty) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Eklenebilecek yeni hareket yok. Önce Hareketler sekmesinden hareket tanımlayın.',
                          ),
                        ),
                      );
                      return;
                    }
                    if (!context.mounted) return;
                    final exercise = await showModalBottomSheet<Exercise>(
                      context: context,
                      showDragHandle: true,
                      builder: (_) => SafeArea(
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                              child: Text(
                                'Hareket seç',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            for (final candidate in available)
                              Card(
                                child: ListTile(
                                  leading: const Icon(Icons.sports_gymnastics),
                                  title: Text(candidate.name),
                                  trailing: const Icon(
                                    Icons.add_circle_outline,
                                  ),
                                  onTap: () =>
                                      Navigator.pop(context, candidate),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                    if (exercise == null) return;
                    await db.addExerciseToWorkout(
                      widget.workout.id,
                      exercise.id,
                    );
                    if (!context.mounted) return;
                    await _editRule(context, db, exercise);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Hareket ekle'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _startWorkout(AppDatabase db) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final unfinished = await db.unfinishedSessionForWorkout(
        profileId: widget.profile.id,
        workoutId: widget.workout.id,
      );
      var resumeSession = false;
      if (unfinished != null) {
        if (!mounted) return;
        final choice = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Yarım kalan antrenman bulundu'),
            content: const Text(
              'Bu workoutta daha önce başladığın bir oturum var. Kaldığın yerden devam edebilir veya kayıtlı ilerlemeyi silip sıfırdan başlayabilirsin.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'cancel'),
                child: const Text('İptal'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'discard'),
                child: const Text('Sıfırdan başlat'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, 'resume'),
                child: const Text('Devam et'),
              ),
            ],
          ),
        );
        if (choice == null || choice == 'cancel' || !mounted) return;
        if (choice == 'discard') {
          await db.discardWorkoutSession(unfinished.id);
        } else {
          resumeSession = true;
        }
      }

      final sessionId = unfinished != null && resumeSession
          ? unfinished.id
          : await db.createWorkoutSession(
              profileId: widget.profile.id,
              workoutId: widget.workout.id,
            );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SessionPage(
            profile: widget.profile,
            workout: widget.workout,
            sessionId: sessionId,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Antrenman başlatılamadı: $error')),
      );
    }
  }

  Future<void> _editRule(
    BuildContext context,
    AppDatabase db,
    Exercise exercise,
  ) async {
    final existing = await db.ruleForExercise(exercise.id);
    final values = await showDialog<Map<String, double>>(
      context: context,
      builder: (_) =>
          _RuleDialog(exerciseName: exercise.name, existing: existing),
    );
    if (values == null) return;
    await db.saveRule(
      exerciseId: exercise.id,
      setCount: values['setCount']!.round(),
      minReps: values['minReps']!.round(),
      maxReps: values['maxReps']!.round(),
      startingWeight: values['startingWeight']!,
      increaseWeight: values['increaseWeight']!,
      decreaseWeight: values['decreaseWeight']!,
    );
  }
}

class _RuleDialog extends StatefulWidget {
  final String exerciseName;
  final ExerciseRule? existing;
  const _RuleDialog({required this.exerciseName, this.existing});

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  late final TextEditingController sets;
  late final TextEditingController min;
  late final TextEditingController max;
  late final TextEditingController start;
  late final TextEditingController increase;
  late final TextEditingController decrease;

  @override
  void initState() {
    super.initState();
    sets = TextEditingController(text: '${widget.existing?.setCount ?? 3}');
    min = TextEditingController(text: '${widget.existing?.minReps ?? 8}');
    max = TextEditingController(text: '${widget.existing?.maxReps ?? 12}');
    start = TextEditingController(
      text: '${widget.existing?.startingWeight ?? 0}',
    );
    increase = TextEditingController(
      text: '${widget.existing?.increaseWeight ?? 2.5}',
    );
    decrease = TextEditingController(
      text: '${widget.existing?.decreaseWeight ?? 2.5}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.exerciseName),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(sets, 'Set sayısı'),
            _field(min, 'Minimum tekrar'),
            _field(max, 'Maksimum tekrar'),
            _field(start, 'Başlangıç ağırlığı (kg)'),
            _field(increase, 'Artış miktarı (kg)'),
            _field(decrease, 'Azalış miktarı (kg)'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, {
            'setCount': double.tryParse(sets.text) ?? 3,
            'minReps': double.tryParse(min.text) ?? 8,
            'maxReps': double.tryParse(max.text) ?? 12,
            'startingWeight': double.tryParse(start.text) ?? 0,
            'increaseWeight': double.tryParse(increase.text) ?? 2.5,
            'decreaseWeight': double.tryParse(decrease.text) ?? 2.5,
          }),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }

  Widget _field(TextEditingController controller, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

class SessionPage extends ConsumerStatefulWidget {
  final Profile profile;
  final Workout workout;
  final int sessionId;
  const SessionPage({
    super.key,
    required this.profile,
    required this.workout,
    required this.sessionId,
  });

  @override
  ConsumerState<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends ConsumerState<SessionPage>
    with WidgetsBindingObserver {
  final Map<String, TextEditingController> reps = {};
  final Map<String, TextEditingController> weights = {};
  Future<void> _pendingSave = Future<void>.value();
  Object? _lastSaveError;
  bool saving = false;
  bool allowPop = false;
  bool showingExitDialog = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      await _pendingSave;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final controller in [...reps.values, ...weights.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final linksQuery = db.select(db.workoutExercises)
      ..where((l) => l.workoutId.equals(widget.workout.id));
    return PopScope(
      canPop: allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeaveSession();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.workout.name),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _confirmLeaveSession,
          ),
        ),
        body: StreamBuilder<List<WorkoutExercise>>(
          stream: linksQuery.watch(),
          builder: (context, snapshot) {
            final links = snapshot.data ?? [];
            if (links.isEmpty)
              return const Center(
                child: Text('Önce workouta hareket ekleyin.'),
              );
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              itemCount: links.length,
              itemBuilder: (_, index) => FutureBuilder<Exercise?>(
                future:
                    (db.select(db.exercises)
                          ..where((e) => e.id.equals(links[index].exerciseId)))
                        .getSingleOrNull(),
                builder: (_, exerciseSnapshot) {
                  final exercise = exerciseSnapshot.data;
                  if (exercise == null) return const SizedBox.shrink();
                  return _exerciseCard(db, exercise);
                },
              ),
            );
          },
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: saving ? null : () => _finish(db),
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(saving ? 'Kaydediliyor...' : 'Antrenmanı tamamla'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _queueSetSave(AppDatabase db, int exerciseId, int setIndex) {
    final key = '$exerciseId-$setIndex';
    final repsValue = int.tryParse(reps[key]?.text ?? '');
    final weightValue = double.tryParse(weights[key]?.text ?? '');
    final repsText = reps[key]?.text ?? '';
    final weightText = weights[key]?.text ?? '';
    _pendingSave = _pendingSave
        .then((_) {
          _lastSaveError = null;
          return db.updateSessionSet(
            sessionId: widget.sessionId,
            exerciseId: exerciseId,
            setIndex: setIndex,
            reps: repsValue,
            performedWeight: weightValue,
            repsText: repsText,
            weightText: weightText,
          );
        })
        .catchError((Object error) {
          _lastSaveError = error;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Set otomatik kaydedilemedi: $error')),
            );
          }
        });
  }

  Future<void> _confirmLeaveSession() async {
    if (showingExitDialog) return;
    showingExitDialog = true;
    await _pendingSave;
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Antrenmandan çıkılsın mı?'),
        content: const Text(
          'Setlerin otomatik kaydediliyor. İstersen daha sonra bu antrenmana kaldığın yerden devam edebilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'stay'),
            child: const Text('Antrenmana dön'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, 'save'),
            child: const Text('Kaydedip çık'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'discard'),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Kaydetmeden çık'),
          ),
        ],
      ),
    );
    showingExitDialog = false;
    if (!mounted || (action != 'save' && action != 'discard')) return;
    if (action == 'discard') {
      try {
        await ref
            .read(databaseProvider)
            .discardWorkoutSession(widget.sessionId);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Antrenman silinemedi: $error')),
          );
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() => allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Widget _exerciseCard(AppDatabase db, Exercise exercise) {
    return FutureBuilder<ExerciseRule?>(
      future: db.ruleForExercise(exercise.id),
      builder: (context, snapshot) {
        final rule = snapshot.data;
        final setCount = rule?.setCount ?? 3;
        final minReps = rule?.minReps ?? 8;
        final maxReps = rule?.maxReps ?? 12;
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        exercise.name,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        rule == null ? 'Kural yok' : '$minReps-$maxReps tekrar',
                        style: TextStyle(
                          color: Theme.of(
                            context,
                          ).colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (var setIndex = 0; setIndex < setCount; setIndex++)
                  FutureBuilder<SetLog?>(
                    future: db.setLogForSession(
                      sessionId: widget.sessionId,
                      exerciseId: exercise.id,
                      setIndex: setIndex,
                    ),
                    builder: (_, weightSnapshot) {
                      final key = '${exercise.id}-$setIndex';
                      if (weightSnapshot.connectionState !=
                          ConnectionState.done) {
                        return const SizedBox(
                          height: 50,
                          child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      }
                      if (weightSnapshot.hasError) {
                        return Text('Set yüklenemedi: ${weightSnapshot.error}');
                      }
                      final draftSet = weightSnapshot.data;
                      final savedInput = draftSet == null
                          ? <String, dynamic>{}
                          : jsonDecode(draftSet.ruleSnapshotJson)
                                as Map<String, dynamic>;
                      final calculated =
                          draftSet?.calculatedWeight ??
                          rule?.startingWeight ??
                          0;
                      weights.putIfAbsent(
                        key,
                        () => TextEditingController(
                          text:
                              savedInput['inputWeight'] as String? ??
                              draftSet?.performedWeight?.toStringAsFixed(1) ??
                              calculated.toStringAsFixed(1),
                        ),
                      );
                      reps.putIfAbsent(
                        key,
                        () => TextEditingController(
                          text:
                              savedInput['inputReps'] as String? ??
                              draftSet?.reps?.toString() ??
                              '',
                        ),
                      );
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${setIndex + 1}',
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: reps[key],
                                  textAlign: TextAlign.center,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) =>
                                      _queueSetSave(db, exercise.id, setIndex),
                                  decoration: const InputDecoration(
                                    labelText: 'Tekrar',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: weights[key],
                                  textAlign: TextAlign.center,
                                  onChanged: (_) =>
                                      _queueSetSave(db, exercise.id, setIndex),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: const InputDecoration(
                                    labelText: 'Ağırlık kg',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 58,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'Öneri',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                    Text(
                                      '${calculated.toStringAsFixed(1)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _finish(AppDatabase db) async {
    setState(() => saving = true);
    try {
      await _pendingSave;
      if (_lastSaveError != null) {
        throw StateError(
          'Son set değişiklikleri kaydedilemedi: $_lastSaveError',
        );
      }
      await db.completeWorkoutSession(widget.sessionId);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Antrenman kaydedildi')));
      setState(() => allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Kayıt hatası: $error')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}

class HistoryPage extends ConsumerWidget {
  final Profile profile;
  const HistoryPage({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final query = db.select(db.sessions)
      ..where((s) => s.profileId.equals(profile.id));
    return StreamBuilder<List<Session>>(
      stream: query.watch(),
      builder: (context, snapshot) {
        final sessions =
            (snapshot.data ?? [])
                .where((session) => session.completedAt != null)
                .toList()
              ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
        if (sessions.isEmpty)
          return const Center(child: Text('Henüz tamamlanmış oturum yok.'));
        final groupedByWeek = <int, List<Session>>{};
        for (final session in sessions) {
          final week = _sessionWorkoutWeek(profile, session);
          groupedByWeek.putIfAbsent(week, () => []).add(session);
        }
        final weeks = groupedByWeek.keys.toList()
          ..sort((a, b) => b.compareTo(a));
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: weeks.length,
          itemBuilder: (_, i) {
            final week = weeks[i];
            final weekSessions = groupedByWeek[week]!
              ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
            final oldestSession = weekSessions.last.startedAt;
            final newestSession = weekSessions.first.startedAt;
            final dateRange =
                DateFormat('d MMM y').format(oldestSession) ==
                    DateFormat('d MMM y').format(newestSession)
                ? DateFormat('d MMM y').format(oldestSession)
                : '${DateFormat('d MMM y').format(oldestSession)} - ${DateFormat('d MMM y').format(newestSession)}';
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                initiallyExpanded: i == 0,
                leading: const Icon(Icons.calendar_view_week),
                title: Text(
                  'Hafta $week',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(dateRange),
                children: weekSessions.map((session) {
                  return FutureBuilder<Workout?>(
                    future:
                        (db.select(db.workouts)
                              ..where((w) => w.id.equals(session.workoutId)))
                            .getSingleOrNull(),
                    builder: (_, workoutSnapshot) {
                      final workoutName =
                          workoutSnapshot.data?.name ?? 'Workout';
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.event_available),
                        ),
                        title: Text(
                          '${DateFormat('d MMMM y • HH:mm').format(session.startedAt)} - $workoutName',
                        ),
                        subtitle: Text(
                          session.completedAt == null
                              ? 'Devam ediyor'
                              : 'Tamamlandı',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SessionDetailPage(
                              profile: profile,
                              session: session,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
              ),
            );
          },
        );
      },
    );
  }
}

class SessionDetailPage extends ConsumerWidget {
  final Profile profile;
  final Session session;
  const SessionDetailPage({
    super.key,
    required this.profile,
    required this.session,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Oturum ayrıntısı')),
      body: StreamBuilder<List<SetLog>>(
        stream: (db.select(
          db.setLogs,
        )..where((l) => l.sessionId.equals(session.id))).watch(),
        builder: (context, snapshot) {
          final logs = snapshot.data ?? [];
          if (logs.isEmpty) return const Center(child: Text('Set kaydı yok.'));
          final grouped = <int, List<SetLog>>{};
          for (final log in logs) {
            grouped.putIfAbsent(log.exerciseId, () => []).add(log);
          }
          final exerciseIds = grouped.keys.toList();
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: exerciseIds.length,
            itemBuilder: (_, i) {
              final exerciseId = exerciseIds[i];
              final exerciseLogs = grouped[exerciseId]!
                ..sort((a, b) => a.setIndex.compareTo(b.setIndex));
              return FutureBuilder<Exercise?>(
                future: (db.select(
                  db.exercises,
                )..where((e) => e.id.equals(exerciseId))).getSingleOrNull(),
                builder: (_, exerciseSnapshot) {
                  final name = exerciseSnapshot.data?.name ?? 'Hareket';
                  final evaluatedCount = exerciseLogs
                      .where((log) => log.completed)
                      .length;
                  final ruleSnapshot = exerciseLogs
                      .firstWhere(
                        (log) => log.completed,
                        orElse: () => exerciseLogs.first,
                      )
                      .ruleSnapshotJson;
                  final snapshotData =
                      jsonDecode(ruleSnapshot) as Map<String, dynamic>?;
                  final minReps = (snapshotData?['minReps'] as num?)?.toInt();
                  final maxReps = (snapshotData?['maxReps'] as num?)?.toInt();
                  final outcome = minReps == null || maxReps == null
                      ? ProgressionOutcome.unavailable
                      : classifyProgressionOutcome(
                          completedReps: exerciseLogs
                              .where((log) => log.completed)
                              .map((log) => log.reps?.toDouble())
                              .toList(),
                          minReps: minReps,
                          maxReps: maxReps,
                        );
                  final outcomeLabel = switch (outcome) {
                    ProgressionOutcome.successful => 'BAŞARILI',
                    ProgressionOutcome.unsuccessful => 'BAŞARISIZ',
                    ProgressionOutcome.unchanged => 'AĞIRLIK AYNI',
                    ProgressionOutcome.unavailable => 'DEĞERLENDİRİLEMEDİ',
                  };
                  final outcomeColor = switch (outcome) {
                    ProgressionOutcome.successful => Colors.green,
                    ProgressionOutcome.unsuccessful => Colors.redAccent,
                    ProgressionOutcome.unchanged => Colors.white,
                    ProgressionOutcome.unavailable => Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant,
                  };
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(
                                '$evaluatedCount/${exerciseLogs.length} tamamlandı',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: outcomeColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              outcomeLabel,
                              style: TextStyle(
                                color: outcomeColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: exerciseLogs.map((log) {
                              final reps = log.reps?.toString() ?? '-';
                              final weight =
                                  log.performedWeight?.toStringAsFixed(1) ??
                                  '-';
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${log.setIndex + 1}: $reps tekrar • $weight kg',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class BackupPage extends ConsumerWidget {
  final Profile profile;
  const BackupPage({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Yedekleme',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.file_download),
            title: const Text('Excel dışa aktar'),
            subtitle: const Text(
              'Profil, workout, hareket, kurallar ve geçmiş',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Excel dosyası oluşturuluyor...')),
              );
              await _exportProfile(db, profile, context);
            },
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.file_upload),
            title: const Text('Excel içe aktar'),
            subtitle: const Text('Dosyayı doğrula ve önizle'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await _importProfile(context, db, profile);
            },
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.storage),
            title: const Text('Yerel SQLite yedeği'),
            subtitle: const Text('Veritabanının güvenli kopyasını dışa aktar'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('SQLite yedeği hazırlanıyor...')),
              );
              await _exportSqliteBackup(context);
            },
          ),
        ),
      ],
    );
  }
}

Future<String?> _prompt(
  BuildContext context,
  String title, [
  String? initial,
]) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(border: OutlineInputBorder()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: const Text('Tamam'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

Future<bool> _confirm(BuildContext context, String message) async {
  return await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Onay'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Devam et'),
            ),
          ],
        ),
      ) ??
      false;
}

String _cellText(Data? cell) {
  final value = cell?.value;
  if (value is TextCellValue) return value.value.text ?? '';
  if (value is IntCellValue) return value.value.toString();
  if (value is DoubleCellValue) return value.value.toString();
  return '';
}

int? _cellInt(Data? cell) => int.tryParse(_cellText(cell));
double? _cellDouble(Data? cell) => double.tryParse(_cellText(cell));

Future<String?> _saveBackupFile({
  required String fileName,
  required String mimeType,
  required Uint8List bytes,
}) async {
  try {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Yedeği kaydet',
      fileName: fileName,
      mimeType: mimeType,
      bytes: bytes,
    );
    return uri?.toString();
  } on PlatformException catch (error) {
    if (!Platform.isAndroid || error.code != 'explorer_not_found') rethrow;
    return _fileAccessChannel.invokeMethod<String>('saveBackupToDownloads', {
      'fileName': fileName,
      'mimeType': mimeType,
      'bytes': bytes,
    });
  }
}

Future<Uint8List?> _pickExcelBackup() async {
  try {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    return file?.readAsBytes();
  } on PlatformException catch (error) {
    if (!Platform.isAndroid || error.code != 'explorer_not_found') rethrow;
    return _fileAccessChannel.invokeMethod<Uint8List>('pickBackupFile');
  }
}

Future<Uint8List?> _chooseExcelBackup(BuildContext context) async {
  if (!Platform.isAndroid) return _pickExcelBackup();

  final rawBackups = await _fileAccessChannel.invokeMethod<List<dynamic>>(
    'listExcelBackups',
  );
  final backups = <Map<String, String>>[];
  for (final item in rawBackups ?? const []) {
    if (item is Map) {
      final name = item['name'];
      final uri = item['uri'];
      if (name is String && uri is String) {
        backups.add({'name': name, 'uri': uri});
      }
    }
  }
  if (backups.isEmpty) return _pickExcelBackup();
  if (!context.mounted) return null;

  const browseFiles = '__browse_files__';
  final selectedUri = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Yedek dosyası seç'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final backup in backups)
                ListTile(
                  leading: const Icon(Icons.table_view),
                  title: Text(backup['name']!),
                  onTap: () => Navigator.pop(dialogContext, backup['uri']),
                ),
              ListTile(
                leading: const Icon(Icons.folder_open),
                title: const Text('Başka dosya seç'),
                onTap: () => Navigator.pop(dialogContext, browseFiles),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('İptal'),
        ),
      ],
    ),
  );
  if (selectedUri == null) return null;
  if (selectedUri == browseFiles) return _pickExcelBackup();

  return _fileAccessChannel.invokeMethod<Uint8List>('readExcelBackup', {
    'uri': selectedUri,
  });
}

Future<void> _exportProfile(
  AppDatabase db,
  Profile profile, [
  BuildContext? context,
]) async {
  try {
    final excel = Excel.createExcel();

    final profilesSheet = excel['Profiles'];
    profilesSheet.appendRow([
      TextCellValue('profile_id'),
      TextCellValue('name'),
    ]);
    profilesSheet.appendRow([
      IntCellValue(profile.id),
      TextCellValue(profile.name),
    ]);

    final workouts = await (db.select(
      db.workouts,
    )..where((w) => w.profileId.equals(profile.id))).get();
    final workoutsSheet = excel['Workouts'];
    workoutsSheet.appendRow([
      TextCellValue('workout_id'),
      TextCellValue('profile_id'),
      TextCellValue('name'),
      TextCellValue('sort_order'),
    ]);
    for (final workout in workouts) {
      workoutsSheet.appendRow([
        IntCellValue(workout.id),
        IntCellValue(workout.profileId),
        TextCellValue(workout.name),
        IntCellValue(workout.sortOrder),
      ]);
    }

    final exercises = await (db.select(
      db.exercises,
    )..where((e) => e.profileId.equals(profile.id))).get();
    final exercisesSheet = excel['Exercises'];
    exercisesSheet.appendRow([
      TextCellValue('exercise_id'),
      TextCellValue('profile_id'),
      TextCellValue('name'),
    ]);
    for (final exercise in exercises) {
      exercisesSheet.appendRow([
        IntCellValue(exercise.id),
        IntCellValue(exercise.profileId),
        TextCellValue(exercise.name),
      ]);
    }

    final rulesSheet = excel['Rules'];
    rulesSheet.appendRow([
      TextCellValue('exercise_id'),
      TextCellValue('set_count'),
      TextCellValue('min_reps'),
      TextCellValue('max_reps'),
      TextCellValue('starting_weight'),
      TextCellValue('increase_weight'),
      TextCellValue('decrease_weight'),
    ]);
    for (final exercise in exercises) {
      final rule = await db.ruleForExercise(exercise.id);
      if (rule != null) {
        rulesSheet.appendRow([
          IntCellValue(rule.exerciseId),
          IntCellValue(rule.setCount),
          IntCellValue(rule.minReps),
          IntCellValue(rule.maxReps),
          DoubleCellValue(rule.startingWeight),
          DoubleCellValue(rule.increaseWeight),
          DoubleCellValue(rule.decreaseWeight),
        ]);
      }
    }

    final linksSheet = excel['WorkoutExercises'];
    linksSheet.appendRow([
      TextCellValue('workout_id'),
      TextCellValue('exercise_id'),
      TextCellValue('sort_order'),
    ]);
    for (final workout in workouts) {
      final links = await (db.select(
        db.workoutExercises,
      )..where((l) => l.workoutId.equals(workout.id))).get();
      for (final link in links) {
        linksSheet.appendRow([
          IntCellValue(link.workoutId),
          IntCellValue(link.exerciseId),
          IntCellValue(link.sortOrder),
        ]);
      }
    }

    final sessions = await (db.select(
      db.sessions,
    )..where((s) => s.profileId.equals(profile.id))).get();
    final sessionsSheet = excel['Sessions'];
    sessionsSheet.appendRow([
      TextCellValue('session_id'),
      TextCellValue('workout_id'),
      TextCellValue('started_at'),
      TextCellValue('completed_at'),
    ]);
    for (final session in sessions) {
      sessionsSheet.appendRow([
        IntCellValue(session.id),
        IntCellValue(session.workoutId),
        TextCellValue(session.startedAt.toIso8601String()),
        TextCellValue(session.completedAt?.toIso8601String() ?? ''),
      ]);
    }

    final setSheet = excel['Set Details'];
    setSheet.appendRow([
      TextCellValue('session_id'),
      TextCellValue('exercise_id'),
      TextCellValue('set_index'),
      TextCellValue('reps'),
      TextCellValue('performed_weight'),
      TextCellValue('calculated_weight'),
      TextCellValue('completed'),
    ]);
    for (final session in sessions) {
      final logs = await db.setLogsForSession(session.id);
      for (final log in logs) {
        setSheet.appendRow([
          IntCellValue(log.sessionId),
          IntCellValue(log.exerciseId),
          IntCellValue(log.setIndex),
          log.reps == null ? null : IntCellValue(log.reps!),
          log.performedWeight == null
              ? null
              : DoubleCellValue(log.performedWeight!),
          DoubleCellValue(log.calculatedWeight),
          TextCellValue(log.completed ? 'true' : 'false'),
        ]);
      }
    }

    final bytes = Uint8List.fromList(
      excel.save(fileName: 'fitness_tracker_${profile.name}.xlsx') ?? [],
    );
    final savedLocation = await _saveBackupFile(
      fileName:
          'fitness_tracker_${profile.name}_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx',
      mimeType: _excelMimeType,
      bytes: bytes,
    );
    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedLocation == null
                ? 'Kayıt iptal edildi'
                : 'Excel yedeği kaydedildi: $savedLocation',
          ),
        ),
      );
    }
  } catch (error) {
    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Excel dışa aktarma hatası: $error')),
      );
    }
  }
}

Future<void> _exportSqliteBackup(BuildContext context) async {
  try {
    final directory = await getApplicationDocumentsDirectory();
    final source = File('${directory.path}/fitness_tracker.sqlite');
    if (!await source.exists()) {
      throw Exception('Yerel veritabanı bulunamadı');
    }
    final bytes = await source.readAsBytes();
    final savedLocation = await _saveBackupFile(
      fileName:
          'fitness_tracker_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.sqlite',
      mimeType: 'application/vnd.sqlite3',
      bytes: bytes,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedLocation == null
                ? 'Kayıt iptal edildi'
                : 'SQLite yedeği kaydedildi: $savedLocation',
          ),
        ),
      );
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('SQLite yedeği oluşturulamadı: $error')),
      );
    }
  }
}

Future<void> _importProfile(
  BuildContext context,
  AppDatabase db,
  Profile profile,
) async {
  try {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Excel dosyası seçiliyor...')));
    final bytes = await _chooseExcelBackup(context);
    if (bytes == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dosya seçimi iptal edildi')),
        );
      }
      return;
    }
    final excel = Excel.decodeBytes(bytes);
    final required = [
      'Profiles',
      'Workouts',
      'Exercises',
      'Rules',
      'Sessions',
      'Set Details',
    ];
    final missing = required
        .where((name) => !excel.tables.containsKey(name))
        .toList();
    if (missing.isNotEmpty) {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Dosya doğrulanamadı'),
          content: Text('Eksik sayfalar: ${missing.join(', ')}'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Kapat'),
            ),
          ],
        ),
      );
      return;
    }

    final profilesRows = excel.tables['Profiles']!.rows;
    final workoutRows = excel.tables['Workouts']!.rows;
    final exerciseRows = excel.tables['Exercises']!.rows;
    final setRows = excel.tables['Set Details']!.rows;
    final importedName = profilesRows.length > 1
        ? _cellText(profilesRows[1][1])
        : 'İçe aktarılan profil';
    if (!context.mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('İçe aktarma önizleme'),
        content: Text(
          '$importedName yedeği\n${workoutRows.length - 1} workout • ${exerciseRows.length - 1} hareket • ${setRows.length - 1} set\n\nVeriler "${profile.name}" profiline aktarılacak; profil adı korunacak.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mevcut profili değiştir'),
          ),
        ],
      ),
    );
    if (accepted != true) return;

    await db.clearProfileData(profile.id);
    final newProfileId = profile.id;

    final workoutIdMap = <int, int>{};
    final workoutSheet = excel.tables['Workouts']!.rows;
    for (var i = 1; i < workoutSheet.length; i++) {
      final row = workoutSheet[i];
      final oldId = _cellInt(row.length > 0 ? row[0] : null);
      final name = row.length > 2 ? _cellText(row[2]) : '';
      if (oldId != null && name.isNotEmpty) {
        workoutIdMap[oldId] = await db.createWorkout(newProfileId, name);
      }
    }

    final exerciseIdMap = <int, int>{};
    final exerciseSheet = excel.tables['Exercises']!.rows;
    for (var i = 1; i < exerciseSheet.length; i++) {
      final row = exerciseSheet[i];
      final oldId = _cellInt(row.length > 0 ? row[0] : null);
      final name = row.length > 2 ? _cellText(row[2]) : '';
      if (oldId != null && name.isNotEmpty) {
        exerciseIdMap[oldId] = await db.createExercise(newProfileId, name);
      }
    }

    final ruleSheet = excel.tables['Rules']!.rows;
    for (var i = 1; i < ruleSheet.length; i++) {
      final row = ruleSheet[i];
      final oldExerciseId = _cellInt(row.length > 0 ? row[0] : null);
      final newExerciseId = oldExerciseId == null
          ? null
          : exerciseIdMap[oldExerciseId];
      if (newExerciseId != null) {
        await db.saveRule(
          exerciseId: newExerciseId,
          setCount: _cellInt(row.length > 1 ? row[1] : null) ?? 3,
          minReps: _cellInt(row.length > 2 ? row[2] : null) ?? 8,
          maxReps: _cellInt(row.length > 3 ? row[3] : null) ?? 12,
          startingWeight: _cellDouble(row.length > 4 ? row[4] : null) ?? 0,
          increaseWeight: _cellDouble(row.length > 5 ? row[5] : null) ?? 2.5,
          decreaseWeight: _cellDouble(row.length > 6 ? row[6] : null) ?? 2.5,
        );
      }
    }

    final linkSheet = excel.tables['WorkoutExercises']?.rows ?? [];
    for (var i = 1; i < linkSheet.length; i++) {
      final row = linkSheet[i];
      final oldWorkoutId = _cellInt(row.length > 0 ? row[0] : null);
      final oldExerciseId = _cellInt(row.length > 1 ? row[1] : null);
      final workoutId = oldWorkoutId == null
          ? null
          : workoutIdMap[oldWorkoutId];
      final exerciseId = oldExerciseId == null
          ? null
          : exerciseIdMap[oldExerciseId];
      if (workoutId != null && exerciseId != null) {
        await db.addExerciseToWorkout(workoutId, exerciseId);
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('İçe aktarma tamamlandı')));
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('İçe aktarma hatası: $error')));
    }
  }
}
