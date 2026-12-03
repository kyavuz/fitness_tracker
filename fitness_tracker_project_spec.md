# Fitness Tracker -- Project Specification

## 1. Amaç ve teknoloji

Android için Flutter/Dart tabanlı, çevrimdışı çalışabilen, çok profilli
bir antrenman takip uygulaması geliştir. Hesaplamalar uygulama içinde
yapılır; Excel yalnızca içe/dışa aktarma ve yedekleme formatıdır.

Önerilen yapı: Riverpod (state management), Drift + SQLite (kalıcı
veri), XLSX kütüphanesi (aktar/geri yükle), dosya seçici/Android SAF
(kullanıcının seçtiği klasöre yedek), fl_chart (grafikler). Paketlerin
güncelliğini ve Flutter uyumluluğunu doğrula.

## 2. Profil sistemi

-   Uygulama açılışında profil seçme ekranı göster.
-   Kullanıcı istediği sayıda profil oluşturabilsin, adını
    değiştirebilsin ve silebilsin.
-   Her profilin programı, workoutları, hareketleri, kuralları, geçmişi,
    ölçümleri ve yedekleri bağımsız olsun.
-   Tüm profil verileri `profile_id` ile ilişkilendirilsin. Profil
    değiştirilirken açık oturum güvenle kaydedilsin.

## 3. Program ve workout yönetimi

-   Kullanıcı istediği isimle ve istediği sayıda workout oluşturabilsin;
    tek workout da desteklensin.
-   Workoutlara hareketleri manuel ekleyebilsin, silebilsin,
    sıralayabilsin ve düzenleyebilsin.
-   Hareket bazında set sayısı, tekrar hedefi/aralığı, başlangıç
    ağırlığı ve progresyon kuralları tanımlanabilsin.
-   Sabit haftalık takvim veya zorunlu A→B→C sırası olmasın. Kullanıcı
    antrenman yapacağı workoutu kendisi seçsin.
-   Deload/dinlenme haftası mantığı ve dinlenme sayacı/timer eklenmesin.

## 4. Ağırlık hesaplama ve yapılan ağırlık

-   Her hareket için Hesaplanan ağırlık ve Yapılan ağırlık ayrı alanlarda/sekme veya sütunlarda gösterilsin.
-   Hesaplanan ağırlık uygulamanın önerdiği değerdir. Yapılan ağırlık, kullanıcının ekipmana göre gerçekten kullandığı ve manuel girdiği değerdir; ikisi birbirinin üzerine yazılmamalıdır.
-   Progresyon değerlendirmesi, ilgili hareketin en son gerçekleştirildiği antrenman oturumundaki set sonuçlarını esas alsın. Arada başka workoutlar yapılmış olması bu değerlendirmeyi etkilemesin.
-   Ağırlık artış/azalış kararı, hareketin son oturumunda tamamlanan setlerin gerçekleşen tekrar sayılarının aritmetik ortalamasına göre verilsin.
-   Her hareket için kullanıcı başlangıçta şu değerleri tanımlayabilsin:
        Set sayısı.
        Minimum tekrar hedefi.
        Maksimum tekrar hedefi.
        Başlangıç ağırlığı.
        Ağırlık artış/azalış miktarı.
-   Progresyon kuralları şu şekilde uygulansın:
-   Ortalama tekrar minimum hedefin altındaysa: Bir sonraki antrenman için ağırlık azaltılsın.
-   Ortalama tekrar minimum ve maksimum hedef arasındaysa (alt sınır dahil): Ağırlık değiştirilmesin, önceki yapılan ağırlık korunsun.
-   Ortalama tekrar maksimum hedefe eşit veya üzerindeyse: Bir sonraki antrenman için ağırlık, kullanıcının hareketi tanımlarken belirlediği artış miktarı kadar yükseltilsin.
        Örnek: 3x12-15 hedefi olan bir harekette son oturumdaki tekrarlar 10, 12 ve 14 ise ortalama 12 olduğundan ağırlık aynı kalır. Tekrarlar 10, 11 ve 12 ise ortalama 11 olduğundan ağırlık azaltılır. Tekrarlar 15, 15 ve 15 ise ortalama 15 olduğundan ağırlık artırılır.
-   Ağırlık artırma ve azaltma hesaplamalarında son oturumun yapılan ağırlığı başlangıç alınsın. Önceki oturumun hesaplanan ağırlığı başlangıç olarak kullanılmasın.
-   Son oturumda yapılan ağırlık bulunmuyorsa ilk tanımlı başlangıç ağırlığı kullanılsın.
-   Hesaplanan yeni ağırlık, bir sonraki antrenmanda önerilen ağırlık olarak gösterilsin. Kullanıcı bu öneriyi kabul etmek veya ekipmanına göre farklı bir ağırlık girmek konusunda serbest olsun.
-   Kullanıcı önerilenden farklı bir ağırlık kullandığında bu fark geçmişte korunsun. Sonraki progresyon hesaplamaları kullanıcının son kaydettiği yapılan ağırlığı esas alsın.
-   Progresyon kuralları hareket bazında saklansın; hesaplamalar Excel formüllerine bağlı olmasın.
-   Hareketin set sayısı, tekrar hedefi veya progresyon kuralları değiştirildiğinde eski oturumların hesaplamaları geriye dönük değiştirilmesin. Her oturum kendi güncel hedeflerinin ve kurallarının snapshot'ını saklasın.
-   Eksik veya tamamlanmamış setler progresyon ortalamasına sessizce dahil edilmesin. Hangi setlerin değerlendirmeye alındığı açıkça tanımlansın ve kullanıcıya gösterilebilsin.
-   Geçmiş oturum düzenlendiğinde ilgili hareketin sonraki hesaplanan ağırlıklarının değişebileceği kullanıcıya bildirilsin. Gerekirse sonraki öneriler yeniden hesaplansın.

## 5. Antrenman ve geçmiş

-   Her antrenman tarihli bir oturum olarak kaydedilsin.
-   Her oturumda hareket, set, gerçekleşen tekrar ve yapılan ağırlık
    saklansın; hesaplanan ağırlık da öneri geçmişi için korunsun.
-   Geçmiş oturumlar ve setler ayrıntılı görüntülenebilsin. Grafiklerle
    ağırlık/tekrar gelişimi izlenebilsin.
-   Hareket veya hedef ayarları değiştiğinde eski kayıtlar geriye dönük
    değişmesin; oturum kayıtları o günkü değerlerin snapshot'ını
    saklasın.
-   Eski kayıtlar düzenlenebilsin; düzenleme sonrası progresyonun nasıl
    etkileneceği kullanıcıya bildirilsin.

## 6. Excel, içe aktarma ve yedekleme

-   Kullanıcı istediği zaman Excel dışa aktarabilsin. Tamamlanan her
    antrenmandan sonra otomatik Excel yedeği oluşturulsun.
-   Excel dosyası programı, workoutları, hareketleri, kuralları,
    ayarları ve tüm geçmişi yeniden kurmaya yetecek veriyi içersin.
    Önerilen sayfalar: Profiles, Program, Workouts, Exercises, Rules,
    Sessions, Set Details, Measurements, Settings.
-   Kullanıcı Android dosya/klasör seçiciyle yedek konumunu
    belirleyebilsin. Ayrıca SQLite veritabanının bağımsız yerel yedeği
    tutulsun.
-   Uygulamanın ürettiği Excel daha sonra içe aktarıldığında program ve
    geçmiş kaldığı yerden devam edebilsin.
-   İçe aktarmadan önce doğrulama ve önizleme göster. Mevcut veriyi
    değiştirme/silme açık onay gerektirsin. Tekrarlı import mükerrer
    oturum üretmesin.
-   İçe aktarma seçenekleri: (1) tam aktarım, (2) yalnızca
    hareketleri/ayarlarını aktararak boş workout ve geçmişle
    başlama, (3) workout yapısını ve hareketleri aktararak geçmiş
    olmadan başlama.
-   Eski/harici Excel dosyaları için ayrı bir eşleme akışı tasarla;
    desteklenmeyen veya belirsiz alanları sessizce uydurma, kullanıcıya
    bildir.

## 7. Veri modeli ve kalite

Asgari tablolar: `Profiles`, `Workouts`, `Exercises`,
`WorkoutExercises`, `ExerciseRules`, `Sessions`, `SetLogs`,
`BodyMeasurements` (isteğe bağlı). Gerekli ilişkileri, indeksleri, şema
sürümlemesini ve güvenli migration'ları ekle.

-   Önce temel akışı tamamla: profil oluştur/seç → workout oluştur →
    hareket ekle → antrenman kaydet → geçmişi görüntüle → Excel
    yedekle/geri yükle.
-   Her aşamada derlenebilir ve test edilebilir kod üret. Hesaplama,
    veritabanı ve Excel aktarımı için birim testleri yaz.
-   Veri kaybı riski olan işlemlerde onay ve hata kurtarma mekanizması
    sağla.
-   Arayüz sade, hızlı ve mobil kullanıma uygun olsun. Veriler cihazda
    yerel işlensin; kullanıcı onayı olmadan dış servislere
    gönderilmesin.
