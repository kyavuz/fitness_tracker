import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about_licenses.dart';
import 'database.dart';
import 'muscle_support.dart';
import 'progression.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAssetLicenses();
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
      appBar: AppBar(
        title: const Text('Profiller'),
        actions: [
          TextButton.icon(
            onPressed: () => _openAbout(context),
            icon: const Icon(Icons.info_outline),
            label: const Text('Hakkında'),
          ),
        ],
      ),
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
          TextButton.icon(
            onPressed: () => _openAbout(context),
            icon: const Icon(Icons.info_outline),
            label: const Text('Hakkında'),
          ),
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

void _openAbout(BuildContext context) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
  );
}

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<PackageInfo> _packageInfo;

  @override
  void initState() {
    super.initState();
    _packageInfo = PackageInfo.fromPlatform();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Hakkında')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // CircleAvatar(
                //   radius: 54,
                //   backgroundColor: colors.primaryContainer,
                //   child: ClipOval(
                //     child: Image.asset(
                //       'assets/fitness_logo.png',
                //       width: 92,
                //       height: 92,
                //       fit: BoxFit.contain,
                //     ),
                //   ),
                // ),
                Image.asset(
                  'assets/fitness_logo.png',
                  width: 92,
                  height: 92,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 20),
                Text(
                  'Fitness Tracker',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                FutureBuilder<PackageInfo>(
                  future: _packageInfo,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Text('Sürüm bilgisi alınamadı.');
                    }
                    if (!snapshot.hasData) {
                      return const SizedBox(height: 20);
                    }
                    return Text(
                      'V${snapshot.data!.version}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'Antrenmanlarını planla, gelişimini takip et ve yedeklerini güvenle sakla.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 28),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.favorite,
                          color: Colors.pinkAccent,
                          size: 32,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Projeyi destekle',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'İstersen GitHub Sponsors üzerinden tek seferlik veya aylık bağış yaparak projeyi destekleyebilirsin.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _openSponsors(context),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('GitHub Sponsors’ta destek ol'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _openGithubProject(context),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('GitHub projesini görüntüle'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const LicensesCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _openSponsors(BuildContext context) async {
  try {
    final opened = await launchUrl(
      Uri.parse('https://github.com/sponsors/kyavuz'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) throw StateError('GitHub Sponsors bağlantısı açılamadı.');
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Bağlantı açılamadı: $error')));
  }
}

Future<void> _openGithubProject(BuildContext context) async {
  try {
    final opened = await launchUrl(
      Uri.parse('https://github.com/kyavuz/fitness_tracker'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) throw StateError('GitHub proje bağlantısı açılamadı.');
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Bağlantı açılamadı: $error')));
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
                      } else if (value == 'muscles') {
                        await showExerciseMuscles(context, db, exercise);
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
                        value: 'muscles',
                        child: Text('Kas grupları'),
                      ),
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
          final selection = await showExerciseNamePicker(context);
          if (selection == null || !context.mounted) return;
          final name = selection.name.trim();
          final candidates = await (db.select(
            db.exercises,
          )..where((e) => e.profileId.equals(profile.id))).get();
          Exercise? existing;
          for (final candidate in candidates) {
            if (candidate.name == name) {
              existing = candidate;
              break;
            }
          }
          if (existing != null) {
            final entry = selection.catalogEntry;
            if (entry != null) {
              await db.setExerciseMuscleMapping(
                exerciseId: existing.id,
                muscleMappingJson: ExerciseMuscleMapping.catalog(
                  entry.id,
                ).toJson(),
              );
            }
            if (!context.mounted) return;
            await _editProfileExercise(context, db, existing);
            return;
          }
          final id = await db.createExercise(profile.id, name);
          final entry = selection.catalogEntry;
          if (entry != null) {
            await db.setExerciseMuscleMapping(
              exerciseId: id,
              muscleMappingJson: ExerciseMuscleMapping.catalog(
                entry.id,
              ).toJson(),
            );
          }
          if (!context.mounted) return;
          final exercise = await (db.select(
            db.exercises,
          )..where((e) => e.id.equals(id))).getSingle();
          if (!context.mounted) return;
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
  if (!context.mounted) return;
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
                              IconButton(
                                tooltip: 'Tüm programın kas dağılımı',
                                onPressed: () => showWorkoutMuscleSummary(
                                  context,
                                  db,
                                  profile.id,
                                ),
                                icon: const Icon(Icons.accessibility_new),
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
          IconButton(
            tooltip: 'Workout kas dağılımı',
            onPressed: () => showWorkoutMuscleSummary(
              context,
              db,
              widget.profile.id,
              workoutId: widget.workout.id,
            ),
            icon: const Icon(Icons.accessibility_new),
          ),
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
                                      if (rule == null) {
                                        return const Text(
                                          'Kurallar tanımlanmadı',
                                        );
                                      }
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
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Kas grupları',
                                        onPressed: () => showExerciseMuscles(
                                          context,
                                          db,
                                          exercise,
                                        ),
                                        icon: const Icon(
                                          Icons.accessibility_new,
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        onSelected: (value) async {
                                          if (value == 'edit') {
                                            await _editRule(
                                              context,
                                              db,
                                              exercise,
                                            );
                                          } else if (value == 'remove') {
                                            final confirmed = await _confirm(
                                              context,
                                              '${exercise.name} bu workouttan çıkarılsın mı?',
                                            );
                                            if (confirmed) {
                                              await (db.delete(
                                                    db.workoutExercises,
                                                  )..where(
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
  late Future<Map<int, ExerciseLastPerformance>> _previousPerformances;
  Future<void> _pendingSave = Future<void>.value();
  Object? _lastSaveError;
  bool saving = false;
  bool allowPop = false;
  bool showingExitDialog = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _previousPerformances = _loadPreviousPerformances();
  }

  Future<Map<int, ExerciseLastPerformance>> _loadPreviousPerformances() async {
    final db = ref.read(databaseProvider);
    final links = await (db.select(
      db.workoutExercises,
    )..where((link) => link.workoutId.equals(widget.workout.id))).get();
    return db.latestExercisePerformances(
      profileId: widget.profile.id,
      exerciseIds: links.map((link) => link.exerciseId).toSet(),
      excludedSessionId: widget.sessionId,
    );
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
            return FutureBuilder<Map<int, ExerciseLastPerformance>>(
              future: _previousPerformances,
              builder: (context, performanceSnapshot) {
                if (performanceSnapshot.hasError) {
                  return Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text('Son kayıtlar yüklenemedi.'),
                            ),
                            TextButton(
                              onPressed: () => setState(
                                () => _previousPerformances =
                                    _loadPreviousPerformances(),
                              ),
                              child: const Text('Yeniden dene'),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _sessionExerciseList(db, links, const {}),
                      ),
                    ],
                  );
                }
                if (!performanceSnapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return _sessionExerciseList(
                  db,
                  links,
                  performanceSnapshot.data!,
                );
              },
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

  Widget _sessionExerciseList(
    AppDatabase db,
    List<WorkoutExercise> links,
    Map<int, ExerciseLastPerformance> previousPerformances,
  ) {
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
          return _exerciseCard(db, exercise, previousPerformances[exercise.id]);
        },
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

  Widget _exerciseCard(
    AppDatabase db,
    Exercise exercise,
    ExerciseLastPerformance? previousPerformance,
  ) {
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exercise.name,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (previousPerformance != null)
                            Text(
                              'Son kayıt: ${DateFormat('d MMM').format(previousPerformance.performedAt)}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kas gruplarını görüntüle',
                      onPressed: () =>
                          showExerciseMuscles(context, db, exercise),
                      icon: const Icon(Icons.accessibility_new),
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
                StreamBuilder<String?>(
                  stream: db.watchSessionExerciseComment(
                    sessionId: widget.sessionId,
                    exerciseId: exercise.id,
                  ),
                  builder: (context, noteSnapshot) {
                    final comment = noteSnapshot.data ?? '';
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextButton.icon(
                          onPressed: () => _editSessionExerciseComment(
                            context,
                            db,
                            sessionId: widget.sessionId,
                            exerciseId: exercise.id,
                            initialComment: comment,
                          ),
                          icon: const Icon(Icons.comment_outlined, size: 18),
                          label: Text(
                            comment.isEmpty ? 'Yorum ekle' : 'Yorumu düzenle',
                          ),
                        ),
                        if (comment.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(comment),
                            ),
                          ),
                      ],
                    );
                  },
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
                                  decoration: InputDecoration(
                                    labelText: 'Tekrar',
                                    helperText: previousPerformance == null
                                        ? null
                                        : 'Son: ${previousPerformance.repsBySet[setIndex] ?? '—'} tekrar',
                                    helperStyle: TextStyle(fontSize: 10),
                                    helperMaxLines: 1,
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
      await _exportProfile(db, widget.profile, context, true);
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
                          FutureBuilder<String?>(
                            future: db.sessionExerciseComment(
                              sessionId: session.id,
                              exerciseId: exerciseId,
                            ),
                            builder: (_, noteSnapshot) {
                              final comment = noteSnapshot.data;
                              if (comment == null || comment.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.comment_outlined,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(comment)),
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
              await _exportSqliteBackup(db, context);
            },
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.folder_open),
            title: const Text('Otomatik yedekleme konumu'),
            subtitle: const Text(
              'Her tamamlanan antrenmandan sonra Excel yedeği kaydedilir; klasör seçilmezse Downloads/FitnessTracker kullanılır',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              if (!Platform.isAndroid) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Klasör seçimi Android cihazlarda kullanılabilir',
                    ),
                  ),
                );
                return;
              }
              try {
                final uri = await _fileAccessChannel.invokeMethod<String>(
                  'chooseBackupDirectory',
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      uri == null
                          ? 'Klasör seçimi iptal edildi'
                          : 'Otomatik yedekleme klasörü kaydedildi',
                    ),
                  ),
                );
              } catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Klasör seçilemedi: $error')),
                );
              }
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
  return showDialog<String>(
    context: context,
    builder: (_) => TextInputDialog(
      title: title,
      initialValue: initial,
      confirmLabel: 'Tamam',
    ),
  );
}

class TextInputDialog extends StatefulWidget {
  final String title;
  final String? initialValue;
  final String confirmLabel;
  final String? hintText;
  final int minLines;
  final int maxLines;
  final TextCapitalization textCapitalization;

  const TextInputDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    this.initialValue,
    this.hintText,
    this.minLines = 1,
    this.maxLines = 1,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  State<TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<TextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: widget.minLines,
        maxLines: widget.maxLines,
        textCapitalization: widget.textCapitalization,
        decoration: InputDecoration(
          hintText: widget.hintText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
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

Future<void> _editSessionExerciseComment(
  BuildContext context,
  AppDatabase db, {
  required int sessionId,
  required int exerciseId,
  required String initialComment,
}) async {
  try {
    final comment = await showDialog<String>(
      context: context,
      builder: (_) => TextInputDialog(
        title: 'Hareket yorumu',
        initialValue: initialComment,
        confirmLabel: 'Kaydet',
        hintText: 'Bu antrenmandaki hareket için not ekle',
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
      ),
    );
    if (comment == null) return;
    await db.updateSessionExerciseComment(
      sessionId: sessionId,
      exerciseId: exerciseId,
      comment: comment,
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Yorum kaydedilemedi: $error')));
  }
}

String _cellText(Data? cell) {
  final value = cell?.value;
  if (value is TextCellValue) return value.value.text ?? '';
  if (value is IntCellValue) return value.value.toString();
  if (value is DoubleCellValue) return value.value.toString();
  if (value is BoolCellValue) return value.value.toString();
  return '';
}

int? _cellInt(Data? cell) => int.tryParse(_cellText(cell));
double? _cellDouble(Data? cell) => double.tryParse(_cellText(cell));

enum _ProfileImportMode { full, movementsOnly, structureOnly }

class ParsedProfileBackup {
  final String sourceName;
  final ProfileBackupData data;
  final List<String> warnings;

  const ParsedProfileBackup({
    required this.sourceName,
    required this.data,
    required this.warnings,
  });
}

String? _cellValueAt(List<Data?> row, int index) =>
    index < row.length ? _cellText(row[index]) : null;

int _requiredInt(List<Data?> row, int index, String field) {
  final value = index < row.length ? _cellInt(row[index]) : null;
  if (value == null) throw FormatException('$field alanı sayı olmalı.');
  return value;
}

double _requiredDouble(List<Data?> row, int index, String field) {
  final value = index < row.length ? _cellDouble(row[index]) : null;
  if (value == null) throw FormatException('$field alanı sayı olmalı.');
  return value;
}

DateTime _requiredDate(List<Data?> row, int index, String field) {
  final value = _cellValueAt(row, index);
  final date = value == null ? null : DateTime.tryParse(value);
  if (date == null) throw FormatException('$field tarihi okunamadı.');
  return date;
}

bool _requiredBool(List<Data?> row, int index, String field) {
  final value = _cellValueAt(row, index)?.toLowerCase();
  if (value == 'true' || value == '1' || value == 'evet') return true;
  if (value == 'false' || value == '0' || value == 'hayır') return false;
  throw FormatException('$field alanı true/false olmalı.');
}

String _validatedJsonObject(String value, String field) {
  if (jsonDecode(value) is! Map<String, dynamic>) {
    throw FormatException('$field bir JSON nesnesi olmalı.');
  }
  return value;
}

bool _sheetHasColumns(Excel excel, String name, List<String> columns) {
  final sheet = excel.tables[name];
  if (sheet == null || sheet.rows.isEmpty) return false;
  final headers = sheet.rows.first.map(_cellText).toList();
  return columns.length <= headers.length &&
      columns.asMap().entries.every(
        (entry) => headers[entry.key] == entry.value,
      );
}

ParsedProfileBackup? parseFitnessBackup(Excel excel) {
  if (!_sheetHasColumns(excel, 'Profiles', ['profile_id', 'name']) ||
      !_sheetHasColumns(excel, 'Workouts', [
        'workout_id',
        'profile_id',
        'name',
        'sort_order',
      ]) ||
      !_sheetHasColumns(excel, 'Exercises', [
        'exercise_id',
        'profile_id',
        'name',
      ])) {
    return null;
  }

  final warnings = <String>[];
  final profiles = excel.tables['Profiles']!.rows;
  if (profiles.length < 2) {
    throw const FormatException('Yedekte profil satırı yok.');
  }
  if (profiles.length > 2 &&
      profiles
          .skip(2)
          .any((row) => row.any((cell) => _cellText(cell).trim().isNotEmpty))) {
    throw const FormatException(
      'Birden fazla profil içeren yedek bu akışta desteklenmiyor.',
    );
  }
  final sourceProfileId = _requiredInt(profiles[1], 0, 'profile_id');
  final sourceName = _cellValueAt(profiles[1], 1)?.trim() ?? '';
  if (sourceName.isEmpty) {
    throw const FormatException('Yedekte profil adı boş.');
  }
  if (!excel.tables.containsKey('Program')) {
    warnings.add(
      'Program sayfası yok; workout programı yalnızca workout ve hareket sayfalarından kurulacak.',
    );
  }
  DateTime? sourceProfileCreatedAt;
  final programRows = excel.tables['Program']?.rows;
  if (programRows != null) {
    if (!_sheetHasColumns(excel, 'Program', [
          'program_type',
          'profile_created_at',
          'week_progression',
        ]) ||
        programRows.length < 2) {
      throw const FormatException('Program sayfası desteklenmiyor.');
    }
    sourceProfileCreatedAt = _requiredDate(
      programRows[1],
      1,
      'profile_created_at',
    );
  }
  if (!excel.tables.containsKey('Settings')) {
    warnings.add(
      'Settings sayfası yok; bu dosya eski uygulama yedeği veya harici bir dosya olabilir.',
    );
  }

  final workouts = <BackupWorkout>[];
  final workoutRows = excel.tables['Workouts']!.rows;
  final workoutIds = <int>{};
  for (final row in workoutRows.skip(1)) {
    if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
    final id = _requiredInt(row, 0, 'workout_id');
    final name = _cellValueAt(row, 2)?.trim() ?? '';
    if (name.isEmpty || !workoutIds.add(id)) {
      throw FormatException('Workout satırı geçersiz veya tekrarlı: $id');
    }
    if (_requiredInt(row, 1, 'Workouts.profile_id') != sourceProfileId) {
      throw FormatException('Workout yanlış profile bağlı: $id');
    }
    workouts.add(
      BackupWorkout(
        sourceId: id,
        name: name,
        sortOrder: _cellInt(row.length > 3 ? row[3] : null) ?? workouts.length,
      ),
    );
  }

  final exercises = <BackupExercise>[];
  final exerciseRows = excel.tables['Exercises']!.rows;
  final hasMuscleMappingColumn = _sheetHasColumns(excel, 'Exercises', [
    'exercise_id',
    'profile_id',
    'name',
    'muscle_mapping_json',
  ]);
  final exerciseIds = <int>{};
  for (final row in exerciseRows.skip(1)) {
    if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
    final id = _requiredInt(row, 0, 'exercise_id');
    final name = _cellValueAt(row, 2)?.trim() ?? '';
    if (name.isEmpty || !exerciseIds.add(id)) {
      throw FormatException('Hareket satırı geçersiz veya tekrarlı: $id');
    }
    if (_requiredInt(row, 1, 'Exercises.profile_id') != sourceProfileId) {
      throw FormatException('Hareket yanlış profile bağlı: $id');
    }
    final muscleMappingJson = hasMuscleMappingColumn
        ? _cellValueAt(row, 3)?.trim()
        : null;
    if (!ExerciseMuscleMapping.isValidJson(muscleMappingJson)) {
      throw FormatException('Kas eşlemesi geçersiz: $id');
    }
    exercises.add(
      BackupExercise(
        sourceId: id,
        name: name,
        muscleMappingJson: muscleMappingJson?.isEmpty == true
            ? null
            : muscleMappingJson,
      ),
    );
  }

  final rules = <BackupRule>[];
  final ruleRows = excel.tables['Rules']?.rows;
  if (ruleRows == null) {
    warnings.add('Rules sayfası bulunamadı; hareket kuralları aktarılmayacak.');
  } else {
    if (!_sheetHasColumns(excel, 'Rules', [
      'exercise_id',
      'set_count',
      'min_reps',
      'max_reps',
      'starting_weight',
      'increase_weight',
      'decrease_weight',
    ])) {
      throw const FormatException(
        'Rules sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    final ruleExerciseIds = <int>{};
    for (final row in ruleRows.skip(1)) {
      if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
      final exerciseId = _requiredInt(row, 0, 'Rules.exercise_id');
      if (!exerciseIds.contains(exerciseId) ||
          !ruleExerciseIds.add(exerciseId)) {
        throw FormatException(
          'Kural hareketi eksik veya tekrarlı: $exerciseId',
        );
      }
      rules.add(
        BackupRule(
          sourceExerciseId: exerciseId,
          setCount: _requiredInt(row, 1, 'set_count'),
          minReps: _requiredInt(row, 2, 'min_reps'),
          maxReps: _requiredInt(row, 3, 'max_reps'),
          startingWeight: _requiredDouble(row, 4, 'starting_weight'),
          increaseWeight: _requiredDouble(row, 5, 'increase_weight'),
          decreaseWeight: _requiredDouble(row, 6, 'decrease_weight'),
        ),
      );
    }
  }

  final workoutExercises = <BackupWorkoutExercise>[];
  final linksRows = excel.tables['WorkoutExercises']?.rows;
  if (linksRows == null) {
    warnings.add(
      'WorkoutExercises sayfası bulunamadı; hareket bağlantıları aktarılmayacak.',
    );
  } else {
    if (!_sheetHasColumns(excel, 'WorkoutExercises', [
      'workout_id',
      'exercise_id',
      'sort_order',
    ])) {
      throw const FormatException(
        'WorkoutExercises sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    final seenLinks = <String>{};
    for (final row in linksRows.skip(1)) {
      if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
      final workoutId = _requiredInt(row, 0, 'WorkoutExercises.workout_id');
      final exerciseId = _requiredInt(row, 1, 'WorkoutExercises.exercise_id');
      final key = '$workoutId:$exerciseId';
      if (!workoutIds.contains(workoutId) ||
          !exerciseIds.contains(exerciseId) ||
          !seenLinks.add(key)) {
        throw FormatException('Workout-hareket bağlantısı geçersiz: $key');
      }
      workoutExercises.add(
        BackupWorkoutExercise(
          sourceWorkoutId: workoutId,
          sourceExerciseId: exerciseId,
          sortOrder:
              _cellInt(row.length > 2 ? row[2] : null) ??
              workoutExercises.length,
        ),
      );
    }
  }

  final sessions = <BackupSession>[];
  final sessionIds = <int>{};
  final sessionsRows = excel.tables['Sessions']?.rows;
  final sessionsHeaders = sessionsRows?.isNotEmpty == true
      ? sessionsRows!.first.map(_cellText).toList()
      : <String>[];
  if (sessionsRows == null ||
      !_sheetHasColumns(excel, 'Sessions', [
        'session_id',
        'workout_id',
        'started_at',
        'completed_at',
      ])) {
    warnings.add(
      'Sessions sayfası eksik veya uyumsuz; antrenman geçmişi aktarılamayacak.',
    );
  } else {
    for (final row in sessionsRows.skip(1)) {
      if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
      final id = _requiredInt(row, 0, 'session_id');
      final workoutId = _requiredInt(row, 1, 'Sessions.workout_id');
      if (!sessionIds.add(id) || !workoutIds.contains(workoutId)) {
        throw FormatException('Oturum satırı geçersiz veya tekrarlı: $id');
      }
      final startedAt = _requiredDate(row, 2, 'started_at');
      final completedText = _cellValueAt(row, 3)?.trim() ?? '';
      final snapshotColumn = sessionsHeaders.indexOf('snapshot_json');
      final snapshotJson = _validatedJsonObject(
        snapshotColumn < 0 ? '{}' : _cellValueAt(row, snapshotColumn) ?? '{}',
        'Sessions.snapshot_json',
      );
      final snapshot = jsonDecode(snapshotJson) as Map<String, dynamic>;
      if (!snapshot.containsKey('workoutWeek') &&
          sourceProfileCreatedAt != null) {
        snapshot['workoutWeek'] = _weekNumber(
          sourceProfileCreatedAt,
          startedAt,
        );
      }
      sessions.add(
        BackupSession(
          sourceId: id,
          sourceWorkoutId: workoutId,
          startedAt: startedAt,
          completedAt: completedText.isEmpty
              ? null
              : DateTime.tryParse(completedText),
          snapshotJson: jsonEncode(snapshot),
        ),
      );
      if (completedText.isNotEmpty && sessions.last.completedAt == null) {
        throw FormatException('completed_at tarihi okunamadı: $completedText');
      }
    }
  }

  final exerciseNotes = <BackupSessionExerciseNote>[];
  final exerciseNotesRows = excel.tables['Exercise Comments']?.rows;
  if (exerciseNotesRows == null) {
    warnings.add(
      'Exercise Comments sayfası yok; hareket yorumları aktarılmayacak.',
    );
  } else {
    if (!_sheetHasColumns(excel, 'Exercise Comments', [
      'session_id',
      'exercise_id',
      'comment',
    ])) {
      throw const FormatException(
        'Exercise Comments sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    final sessionById = {
      for (final session in sessions) session.sourceId: session,
    };
    final workoutExerciseKeys = {
      for (final link in workoutExercises)
        '${link.sourceWorkoutId}:${link.sourceExerciseId}',
    };
    final seenNotes = <String>{};
    for (final row in exerciseNotesRows.skip(1)) {
      if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
      final sessionId = _requiredInt(row, 0, 'Exercise Comments.session_id');
      final exerciseId = _requiredInt(row, 1, 'Exercise Comments.exercise_id');
      final comment = _cellValueAt(row, 2)?.trim() ?? '';
      final session = sessionById[sessionId];
      final key = '$sessionId:$exerciseId';
      if (comment.isEmpty) continue;
      if (session == null ||
          !exerciseIds.contains(exerciseId) ||
          !workoutExerciseKeys.contains(
            '${session.sourceWorkoutId}:$exerciseId',
          ) ||
          !seenNotes.add(key)) {
        throw FormatException('Hareket yorumu eşleşmesi geçersiz: $key');
      }
      exerciseNotes.add(
        BackupSessionExerciseNote(
          sourceSessionId: sessionId,
          sourceExerciseId: exerciseId,
          comment: comment,
        ),
      );
    }
  }

  final settingsRows = excel.tables['Settings']?.rows;
  if (settingsRows != null) {
    if (!_sheetHasColumns(excel, 'Settings', ['key', 'value'])) {
      throw const FormatException(
        'Settings sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    for (final row in settingsRows.skip(1)) {
      if (_cellValueAt(row, 0) != 'format_version') continue;
      final version = _cellInt(row.length > 1 ? row[1] : null);
      if (version == null || version < 1 || version > 4) {
        throw FormatException(
          'Yedek biçimi desteklenmiyor: ${_cellValueAt(row, 1) ?? 'bilinmiyor'}',
        );
      }
    }
  }

  final setLogs = <BackupSetLog>[];
  final setRows = excel.tables['Set Details']?.rows;
  final setHeaders = setRows?.isNotEmpty == true
      ? setRows!.first.map(_cellText).toList()
      : <String>[];
  if (setRows == null ||
      !_sheetHasColumns(excel, 'Set Details', [
        'session_id',
        'exercise_id',
        'set_index',
        'reps',
        'performed_weight',
        'calculated_weight',
      ]) ||
      !setHeaders.contains('completed')) {
    warnings.add(
      'Set Details sayfası eksik veya uyumsuz; set geçmişi aktarılamayacak.',
    );
  } else {
    final headers = setHeaders;
    int column(String name) {
      final index = headers.indexOf(name);
      if (index < 0) throw FormatException('Set Details alanı eksik: $name');
      return index;
    }

    final sessionColumn = column('session_id');
    final exerciseColumn = column('exercise_id');
    final indexColumn = column('set_index');
    final repsColumn = column('reps');
    final weightColumn = column('performed_weight');
    final calculatedWeightColumn = column('calculated_weight');
    final completedColumn = column('completed');
    final snapshotColumn = headers.indexOf('rule_snapshot_json');
    final lastUpdatedAtColumn = headers.indexOf('last_updated_at');
    final uniqueSetRows = <String>{};
    for (final row in setRows.skip(1)) {
      if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
      final sessionId = _requiredInt(
        row,
        sessionColumn,
        'Set Details.session_id',
      );
      final exerciseId = _requiredInt(
        row,
        exerciseColumn,
        'Set Details.exercise_id',
      );
      final setIndex = _requiredInt(row, indexColumn, 'set_index');
      final repsText = _cellValueAt(row, repsColumn)?.trim() ?? '';
      final weightText = _cellValueAt(row, weightColumn)?.trim() ?? '';
      final rowKey = '$sessionId:$exerciseId:$setIndex';
      if (!sessionIds.contains(sessionId) ||
          !exerciseIds.contains(exerciseId) ||
          !uniqueSetRows.add(rowKey)) {
        throw FormatException('Set kaydı eşleşmesi geçersiz: $rowKey');
      }
      if (repsText.isNotEmpty && int.tryParse(repsText) == null) {
        throw FormatException('Tekrar sayısı sayı olmalı: $repsText');
      }
      if (weightText.isNotEmpty && double.tryParse(weightText) == null) {
        throw FormatException('Ağırlık sayı olmalı: $weightText');
      }
      setLogs.add(
        BackupSetLog(
          sourceSessionId: sessionId,
          sourceExerciseId: exerciseId,
          setIndex: setIndex,
          reps: repsText.isEmpty ? null : int.tryParse(repsText),
          performedWeight: weightText.isEmpty
              ? null
              : double.tryParse(weightText),
          calculatedWeight: _requiredDouble(
            row,
            calculatedWeightColumn,
            'calculated_weight',
          ),
          ruleSnapshotJson: snapshotColumn < 0
              ? '{}'
              : _validatedJsonObject(
                  _cellValueAt(row, snapshotColumn) ?? '{}',
                  'Set Details.rule_snapshot_json',
                ),
          completed: _requiredBool(row, completedColumn, 'completed'),
          lastUpdatedAt:
              lastUpdatedAtColumn < 0 ||
                  (_cellValueAt(row, lastUpdatedAtColumn)?.trim().isEmpty ??
                      true)
              ? null
              : _requiredDate(
                  row,
                  lastUpdatedAtColumn,
                  'Set Details.last_updated_at',
                ),
        ),
      );
    }
  }

  final measurements = <BackupMeasurement>[];
  final measurementRows = excel.tables['Measurements']?.rows;
  if (measurementRows != null) {
    if (!_sheetHasColumns(excel, 'Measurements', [
      'measured_at',
      'values_json',
    ])) {
      throw const FormatException(
        'Measurements sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    for (final row in measurementRows.skip(1)) {
      if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
      measurements.add(
        BackupMeasurement(
          measuredAt: _requiredDate(row, 0, 'measured_at'),
          valuesJson: _validatedJsonObject(
            _cellValueAt(row, 1) ?? '{}',
            'Measurements.values_json',
          ),
        ),
      );
    }
  } else {
    warnings.add('Measurements sayfası yok; ölçüm kayıtları aktarılamayacak.');
  }

  return ParsedProfileBackup(
    sourceName: sourceName,
    data: ProfileBackupData(
      workouts: workouts,
      exercises: exercises,
      rules: rules,
      workoutExercises: workoutExercises,
      sessions: sessions,
      setLogs: setLogs,
      exerciseNotes: exerciseNotes,
      measurements: measurements,
    ),
    warnings: warnings,
  );
}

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
  bool automatic = false,
]) async {
  try {
    final excel = Excel.createExcel();
    excel['Program'].appendRow([
      TextCellValue('program_type'),
      TextCellValue('profile_created_at'),
      TextCellValue('week_progression'),
    ]);
    excel['Program'].appendRow([
      TextCellValue('workout_cycle'),
      TextCellValue(profile.createdAt.toIso8601String()),
      TextCellValue('advance_after_all_workouts_complete'),
    ]);

    final settingsSheet = excel['Settings'];
    settingsSheet.appendRow([TextCellValue('key'), TextCellValue('value')]);
    settingsSheet.appendRow([TextCellValue('format_version'), IntCellValue(5)]);
    settingsSheet.appendRow([
      TextCellValue('exported_at'),
      TextCellValue(DateTime.now().toIso8601String()),
    ]);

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
      TextCellValue('muscle_mapping_json'),
    ]);
    for (final exercise in exercises) {
      exercisesSheet.appendRow([
        IntCellValue(exercise.id),
        IntCellValue(exercise.profileId),
        TextCellValue(exercise.name),
        TextCellValue(exercise.muscleMappingJson ?? ''),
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
      TextCellValue('snapshot_json'),
    ]);
    for (final session in sessions) {
      sessionsSheet.appendRow([
        IntCellValue(session.id),
        IntCellValue(session.workoutId),
        TextCellValue(session.startedAt.toIso8601String()),
        TextCellValue(session.completedAt?.toIso8601String() ?? ''),
        TextCellValue(session.snapshotJson),
      ]);
    }

    final exerciseCommentsSheet = excel['Exercise Comments'];
    exerciseCommentsSheet.appendRow([
      TextCellValue('session_id'),
      TextCellValue('exercise_id'),
      TextCellValue('comment'),
    ]);
    if (sessions.isNotEmpty) {
      final notes =
          await (db.select(db.sessionExerciseNotes)..where(
                (note) =>
                    note.sessionId.isIn(sessions.map((session) => session.id)),
              ))
              .get();
      for (final note in notes) {
        exerciseCommentsSheet.appendRow([
          IntCellValue(note.sessionId),
          IntCellValue(note.exerciseId),
          TextCellValue(note.comment),
        ]);
      }
    }

    final setSheet = excel['Set Details'];
    setSheet.appendRow([
      TextCellValue('session_id'),
      TextCellValue('exercise_id'),
      TextCellValue('set_index'),
      TextCellValue('reps'),
      TextCellValue('performed_weight'),
      TextCellValue('calculated_weight'),
      TextCellValue('rule_snapshot_json'),
      TextCellValue('completed'),
      TextCellValue('last_updated_at'),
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
          TextCellValue(log.ruleSnapshotJson),
          TextCellValue(log.completed ? 'true' : 'false'),
          TextCellValue(log.lastUpdatedAt?.toIso8601String() ?? ''),
        ]);
      }
    }

    final measurementsSheet = excel['Measurements'];
    measurementsSheet.appendRow([
      TextCellValue('measured_at'),
      TextCellValue('values_json'),
    ]);
    final measurements = await (db.select(
      db.bodyMeasurements,
    )..where((item) => item.profileId.equals(profile.id))).get();
    for (final measurement in measurements) {
      measurementsSheet.appendRow([
        TextCellValue(measurement.measuredAt.toIso8601String()),
        TextCellValue(measurement.valuesJson),
      ]);
    }

    final fileProfileName = profile.name.replaceAll(
      RegExp(r'[\\/:*?"<>|]'),
      '_',
    );
    final encoded = excel.save(
      fileName: 'fitness_tracker_$fileProfileName.xlsx',
    );
    if (encoded == null || encoded.isEmpty) {
      throw StateError('Excel yedeği oluşturulamadı.');
    }
    final bytes = Uint8List.fromList(encoded);
    final fileName =
        'fitness_tracker_${fileProfileName}_${DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now())}.xlsx';
    final savedLocation = automatic
        ? await _fileAccessChannel.invokeMethod<String>('saveAutoExcelBackup', {
            'fileName': fileName,
            'mimeType': _excelMimeType,
            'bytes': bytes,
          })
        : await _saveBackupFile(
            fileName: fileName,
            mimeType: _excelMimeType,
            bytes: bytes,
          );
    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedLocation == null
                ? (automatic
                      ? 'Otomatik Excel yedeği kaydedilemedi'
                      : 'Kayıt iptal edildi')
                : '${automatic ? 'Otomatik Excel yedeği' : 'Excel yedeği'} kaydedildi: $savedLocation',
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

Future<void> _exportSqliteBackup(AppDatabase db, BuildContext context) async {
  try {
    await db.customStatement('PRAGMA wal_checkpoint(FULL)');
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

Future<_ProfileImportMode?> _chooseProfileImportMode(
  BuildContext context,
  ParsedProfileBackup backup,
) {
  var selected = _ProfileImportMode.full;
  final data = backup.data;
  return showDialog<_ProfileImportMode>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('İçe aktarma seçenekleri'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${backup.sourceName} yedeği\n'
                  '${data.workouts.length} workout • '
                  '${data.exercises.length} hareket • '
                  '${data.sessions.length} oturum • '
                  '${data.setLogs.length} set',
                ),
                const SizedBox(height: 12),
                if (backup.warnings.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      backup.warnings.join('\n'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                RadioGroup<_ProfileImportMode>(
                  groupValue: selected,
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selected = value);
                    }
                  },
                  child: Column(
                    children: [
                      const RadioListTile<_ProfileImportMode>(
                        contentPadding: EdgeInsets.zero,
                        value: _ProfileImportMode.full,
                        title: Text('Tam aktarım'),
                        subtitle: Text(
                          'Workoutlar, hareketler, kurallar, geçmiş ve ölçümler',
                        ),
                      ),
                      const RadioListTile<_ProfileImportMode>(
                        contentPadding: EdgeInsets.zero,
                        value: _ProfileImportMode.movementsOnly,
                        title: Text('Yalnızca hareketler ve kurallar'),
                        subtitle: Text('Workoutlar ve geçmiş boş kalır'),
                      ),
                      const RadioListTile<_ProfileImportMode>(
                        contentPadding: EdgeInsets.zero,
                        value: _ProfileImportMode.structureOnly,
                        title: Text('Workout yapısı ve hareketler'),
                        subtitle: Text('Geçmiş ve ölçümler aktarılmaz'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Devam edersen seçili profilin mevcut workout, hareket ve geçmiş verileri seçeneğe göre değiştirilir. Profil adı korunur.',
                  style: TextStyle(fontWeight: FontWeight.w600),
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
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, selected),
            child: const Text('Seçeneği belirle'),
          ),
        ],
      ),
    ),
  );
}

Future<({String sheetName, int columnIndex, bool firstRowIsHeader})?>
_mapExternalWorkbook(BuildContext context, Excel excel) async {
  final nonEmptySheets = excel.tables.entries
      .where((entry) => entry.value.rows.isNotEmpty)
      .toList();
  if (nonEmptySheets.isEmpty) {
    throw const FormatException('Excel dosyasında kullanılabilir sayfa yok.');
  }
  var selectedSheet = nonEmptySheets.first.key;
  var selectedColumn = 0;
  var firstRowIsHeader = true;
  final mapping =
      await showDialog<
        ({String sheetName, int columnIndex, bool firstRowIsHeader})
      >(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            final rows = excel.tables[selectedSheet]!.rows;
            final headers = rows.first;
            if (selectedColumn >= headers.length) selectedColumn = 0;
            String headerLabel(int index) {
              final label = firstRowIsHeader
                  ? _cellText(headers[index]).trim()
                  : '';
              return label.isEmpty ? 'Sütun ${index + 1}' : label;
            }

            final previewRowIndex = firstRowIsHeader ? 1 : 0;
            final previewValue = rows.length > previewRowIndex
                ? _cellValueAt(rows[previewRowIndex], selectedColumn) ?? ''
                : '';
            return AlertDialog(
              title: const Text('Harici Excel eşlemesi'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Bu dosya uygulama yedeği biçiminde değil. Yalnızca hareket adları aktarılabilir; workout, kural, set geçmişi ve ölçüm sütunları otomatik yorumlanmayacak.',
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey(selectedSheet),
                      initialValue: selectedSheet,
                      decoration: const InputDecoration(labelText: 'Sayfa'),
                      items: [
                        for (final entry in nonEmptySheets)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.key),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          selectedSheet = value;
                          selectedColumn = 0;
                        });
                      },
                    ),
                    DropdownButtonFormField<int>(
                      key: ValueKey('$selectedSheet-$selectedColumn'),
                      initialValue: headers.isEmpty ? null : selectedColumn,
                      decoration: const InputDecoration(
                        labelText: 'Hareket adı sütunu',
                      ),
                      items: [
                        for (var index = 0; index < headers.length; index++)
                          DropdownMenuItem(
                            value: index,
                            child: Text(headerLabel(index)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedColumn = value);
                        }
                      },
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: firstRowIsHeader,
                      onChanged: (value) => setDialogState(
                        () => firstRowIsHeader = value ?? firstRowIsHeader,
                      ),
                      title: const Text('İlk satır sütun başlıkları içeriyor'),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Örnek değer: $previewValue'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('İptal'),
                ),
                FilledButton(
                  onPressed: headers.isEmpty
                      ? null
                      : () => Navigator.pop(dialogContext, (
                          sheetName: selectedSheet,
                          columnIndex: selectedColumn,
                          firstRowIsHeader: firstRowIsHeader,
                        )),
                  child: const Text('Sütunu eşle'),
                ),
              ],
            );
          },
        ),
      );
  return mapping;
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
    final backup = parseFitnessBackup(excel);
    if (!context.mounted) return;
    if (backup == null) {
      final mapping = await _mapExternalWorkbook(context, excel);
      if (mapping == null || !context.mounted) return;
      final sourceRows = excel.tables[mapping.sheetName]!.rows;
      final rows = sourceRows.skip(mapping.firstRowIsHeader ? 1 : 0);
      final names = <String>{};
      for (final row in rows) {
        final name = _cellValueAt(row, mapping.columnIndex)?.trim() ?? '';
        if (name.isNotEmpty) names.add(name);
      }
      if (names.isEmpty) {
        throw const FormatException('Eşlenen sütunda hareket adı bulunamadı.');
      }
      final existingExercises = await (db.select(
        db.exercises,
      )..where((exercise) => exercise.profileId.equals(profile.id))).get();
      if (!context.mounted) return;
      final existingNames = existingExercises
          .map((exercise) => exercise.name.toLowerCase())
          .toSet();
      final newNames = names
          .where((name) => !existingNames.contains(name.toLowerCase()))
          .toList();
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Harici dosyayı içe aktar'),
          content: Text(
            '${names.length} hareket adı bulundu; ${newNames.length} yeni hareket eklenecek.\n\nWorkoutlar, kurallar, set geçmişi ve ölçümler eşlenmediği için aktarılmayacak. Mevcut veriler silinmeyecek.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Hareketleri ekle'),
            ),
          ],
        ),
      );
      if (accepted != true) return;
      for (final name in newNames) {
        await db.createExercise(profile.id, name);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${newNames.length} hareket eklendi')),
        );
      }
      return;
    }

    final mode = await _chooseProfileImportMode(context, backup);
    if (mode == null || !context.mounted) return;
    final includeWorkouts = mode != _ProfileImportMode.movementsOnly;
    final includeHistory = mode == _ProfileImportMode.full;
    final modeName = switch (mode) {
      _ProfileImportMode.full => 'tam aktarım',
      _ProfileImportMode.movementsOnly => 'yalnızca hareketler ve kurallar',
      _ProfileImportMode.structureOnly => 'workout yapısı ve hareketler',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mevcut veriler değiştirilecek'),
        content: Text(
          '"${profile.name}" profilindeki mevcut içerik silinip "${backup.sourceName}" yedeğinden $modeName aktarılacak. Profil adı korunacak.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sil ve içe aktar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await db.importProfileBackup(
      profileId: profile.id,
      backup: backup.data,
      includeWorkouts: includeWorkouts,
      includeHistory: includeHistory,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$modeName tamamlandı')));
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('İçe aktarma hatası: $error')));
    }
  }
}
