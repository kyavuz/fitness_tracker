import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const _directory = 'assets/licenses';

/// Title and file of every license text bundled with the app.
const bundledLicenses = <(String, String)>[
  ('Egzersiz kataloğu bildirimi', 'EXERCISE_CATALOG_NOTICE.md'),
  ('wger yazar atıfları', 'EXERCISE_ATTRIBUTIONS.md'),
  ('CC BY-SA 4.0', 'CC_BY_SA_4.0.txt'),
  ('CC BY 4.0', 'CC_BY_4.0.txt'),
  ('Free Exercise DB (Unlicense)', 'FREE_EXERCISE_DB_UNLICENSE.md'),
  ('Kas görselleri (MIT)', 'MUSCLE_MAP_MIT.txt'),
];

const _sourceLinks = <(String, String, String)>[
  (
    'Free Exercise DB',
    'Egzersiz verisi • Unlicense',
    'https://github.com/yuhonas/free-exercise-db',
  ),
  (
    'MoveKit (movekit.com)',
    'Exercise data by MoveKit • CC BY 4.0',
    'https://movekit.com',
  ),
  ('wger', 'wger.de katkıcıları • CC BY-SA 3.0 / 4.0, CC0', 'https://wger.de'),
  (
    'React Human Muscles',
    'Kas görselleri • MIT',
    'https://github.com/soroojshehryar/react-muscle-highlighter',
  ),
];

const _catalogSummary =
    'Egzersiz kataloğu aşağıdaki kaynaklardan uyarlanıp birleştirilmiştir ve '
    'CC BY-SA 4.0 ile lisanslanmıştır.';

const legalDisclaimer =
    'Bu uygulama tıbbi veya profesyonel antrenman tavsiyesi vermez. Egzersize '
    'başlamadan önce bir sağlık uzmanına danışın; ağrı veya rahatsızlık '
    'hissederseniz bırakın.\n\n'
    'Kas grubu bilgileri ve ağırlık önerileri yaklaşıktır, hatalı olabilir. '
    'Antrenman sırasındaki seçimlerin sorumluluğu size aittir.\n\n'
    'Uygulama hiçbir garanti verilmeden, olduğu gibi sunulur. Verilerinizi '
    'düzenli olarak yedekleyin.\n\n'
    'Veri ve görsel kaynaklarının bu uygulamayla bir bağlılığı veya onayı '
    'yoktur.';

/// Adds the bundled texts to Flutter's open source license page.
void registerAssetLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (title, file) in bundledLicenses) {
      yield LicenseEntryWithLineBreaks([
        title,
      ], await rootBundle.loadString('$_directory/$file'));
    }
  });
}

Future<void> _openLink(BuildContext context, String url) async {
  try {
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) throw StateError(url);
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Bağlantı açılamadı: $error')));
  }
}

class LicensesCard extends StatelessWidget {
  const LicensesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text('Lisanslar ve atıflar', style: heading),
                const SizedBox(height: 8),
                const Text(_catalogSummary, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                for (final (name, description, url) in _sourceLinks)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(name),
                    subtitle: Text(description),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _openLink(context, url),
                  ),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const LicenseTextsScreen(),
                    ),
                  ),
                  child: const Text('Lisans metinleri ve yazarlar'),
                ),
                TextButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'Fitness Tracker',
                  ),
                  child: const Text('Açık kaynak paket lisansları'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text('Yasal uyarı', style: heading),
                const SizedBox(height: 8),
                const Text(legalDisclaimer),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class LicenseTextsScreen extends StatelessWidget {
  const LicenseTextsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lisans metinleri')),
      body: ListView(
        children: [
          for (final (title, file) in bundledLicenses)
            ListTile(
              title: Text(title),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => _LicenseTextScreen(title, file),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LicenseTextScreen extends StatefulWidget {
  final String title;
  final String file;

  const _LicenseTextScreen(this.title, this.file);

  @override
  State<_LicenseTextScreen> createState() => _LicenseTextScreenState();
}

class _LicenseTextScreenState extends State<_LicenseTextScreen> {
  late final Future<List<String>> _lines = rootBundle
      .loadString('$_directory/${widget.file}')
      .then((text) => text.split('\n'));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: FutureBuilder<List<String>>(
        future: _lines,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Lisans metni yüklenemedi.'));
          }
          final lines = snapshot.data;
          if (lines == null) {
            return const Center(child: CircularProgressIndicator());
          }
          // Built lazily: the attribution list has hundreds of lines.
          return SelectionArea(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: lines.length,
              itemBuilder: (_, index) => Text(lines[index]),
            ),
          );
        },
      ),
    );
  }
}
