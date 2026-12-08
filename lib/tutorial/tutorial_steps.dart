/// One tutorial balloon, shown the first time its `TutorialTarget` is on screen.
///
/// To explain a new feature, add a step here and wrap its widget with a
/// `TutorialTarget` using the same [id]. People who update the app see only the
/// steps they have not seen yet.
class TutorialStep {
  /// Saved on the device once seen, so never rename or reuse it.
  final String id;
  final String title;
  final String text;

  /// Part of the first tutorial release. People who already used the app by
  /// then do not see these. Leave it off for every step added later.
  final bool initial;

  const TutorialStep(this.id, this.title, this.text, {this.initial = false});
}

/// Steps visible at the same time are shown in this order.
const tutorialSteps = <TutorialStep>[
  TutorialStep(
    'profiles.create',
    'Hoş geldin',
    'Başlamak için bir profil oluştur. Her profilin programı ve geçmişi ayrı tutulur.',
    initial: true,
  ),
  TutorialStep(
    'home.navigation',
    'Bölümler',
    'Önce Hareketler sekmesinde hareketlerini tanımla, sonra Workoutlar sekmesinde antrenman günlerini kur.',
    initial: true,
  ),
  TutorialStep(
    'home.settings',
    'Ayarlar',
    'Ağırlık birimini (kg/lb) ve Excel klasörünü buradan seçersin.',
    initial: true,
  ),
  TutorialStep(
    'exercises.add',
    'Hareket ekle',
    'Listeden ara veya kendi hareket adını yaz. Ardından set, tekrar ve ağırlık kurallarını belirle.',
    initial: true,
  ),
  TutorialStep(
    'exercises.menu',
    'Hareket menüsü',
    'Kuralları düzenlemek veya çalışan kas gruplarını görmek için burayı aç.',
    initial: true,
  ),
  TutorialStep(
    'workouts.add',
    'Workout oluştur',
    'Her antrenman günün için bir workout ekle, örneğin "İtiş" veya "Bacak".',
    initial: true,
  ),
  TutorialStep(
    'workouts.week',
    'Haftalık takip',
    'Bu hafta kaç workout tamamladığını gösterir.',
    initial: true,
  ),
  TutorialStep(
    'workouts.muscles',
    'Kas dağılımı',
    'Tüm programının hangi kasları ne kadar çalıştırdığını gösterir.',
    initial: true,
  ),
  TutorialStep(
    'workouts.item',
    'Workout kartı',
    'Hareket eklemek ve antrenmana başlamak için karta dokun.',
    initial: true,
  ),
  TutorialStep(
    'detail.add',
    'Workouta hareket ekle',
    'Hareketler sekmesinde tanımladığın hareketlerden seç.',
    initial: true,
  ),
  TutorialStep(
    'detail.menu',
    'Hareket seçenekleri',
    'Kuralları düzenle veya hareketi bu workouttan çıkar.',
    initial: true,
  ),
  TutorialStep(
    'detail.start',
    'Antrenmana başla',
    'Hazır olduğunda buradan başlat.',
    initial: true,
  ),
  TutorialStep(
    'session.reps',
    'Tekrar',
    'Her setten sonra yaptığın tekrarı yaz. Girdiklerin otomatik kaydedilir.',
    initial: true,
  ),
  TutorialStep(
    'session.weight',
    'Ağırlık',
    'Kullandığın ağırlığı yaz. Önerilen değerle dolu gelir.',
    initial: true,
  ),
  TutorialStep(
    'session.suggestion',
    'Öneri',
    'Kurallarına ve önceki antrenmanlarına göre hesaplanan ağırlık.',
    initial: true,
  ),
  TutorialStep(
    'session.unit',
    'kg ⇄ lb',
    'Makine farklı birimdeyse bu hareketi diğer birimle girebilirsin.',
    initial: true,
  ),
  TutorialStep(
    'session.finish',
    'Antrenmanı bitir',
    'Tüm setler bitince buraya dokun. Sonraki ağırlıklar buna göre hesaplanır.',
    initial: true,
  ),
  TutorialStep(
    'history.week',
    'Geçmiş',
    'Antrenmanların hafta hafta listelenir. Ayrıntı için bir oturuma dokun.',
    initial: true,
  ),
  TutorialStep(
    'sessionDetail.outcome',
    'Sonuç',
    'Başarılı: ağırlık artacak. Başarısız: azalacak. Ağırlık aynı: tekrar aralığında kaldın.',
    initial: true,
  ),
  TutorialStep(
    'backup.export',
    'Excel dışa aktar',
    'Programını ve geçmişini Excel dosyası olarak kaydet.',
    initial: true,
  ),
  TutorialStep(
    'backup.import',
    'Excel içe aktar',
    'Bir yedeği geri yükle veya kendi Excel dosyandan veri al.',
    initial: true,
  ),
  TutorialStep(
    'backup.sqlite',
    'Yerel SQLite yedeği',
    'Excel tek profili okunabilir biçimde kaydeder ve geri yüklenebilir. Bu ise tüm profillerin veritabanını olduğu gibi kopyalayan ek bir güvencedir; uygulama içinden geri yüklenemez.',
    initial: true,
  ),
  TutorialStep(
    'settings.unit',
    'Ağırlık birimi',
    'Bu profilde ağırlıkların kg mı lb mi gösterileceğini seç.',
    initial: true,
  ),
  TutorialStep(
    'settings.folder',
    'Excel klasörü',
    'Antrenman sonrası otomatik yedeklerin kaydedileceği klasörü seç.',
    initial: true,
  ),
  TutorialStep(
    'settings.replay',
    'Tutorial',
    'Bu ipuçlarını tekrar görmek istersen buraya dokun.',
    initial: true,
  ),
];
