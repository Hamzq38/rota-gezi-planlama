# ROTA — Akıllı Gezi Planlama Uygulaması

**ROTA**, başlangıç (A) ve varış (B) noktaları arasındaki güzergâh boyunca gezilecek yerleri otomatik olarak tarayan, durakları cihaz içinde en kısa sıraya göre optimize eden ve tek dokunuşla Google Maps navigasyonuna aktaran hibrit mimarili bir Flutter uygulamasıdır.

## Öne Çıkan Özellikler

* **Maliyet Odaklı Hibrit Mimari:** Harita katmanı (**OpenStreetMap**) ve rota çizimi (**OSRM**) açık kaynaklı servislerle ücretsiz çözülürken, yalnızca zengin mekan verisi ve fotoğraflar için **Google Places API (New)** kullanılır.
* **Dinamik Yol Taraması (Radar):** A–B rotası boyunca yol uzunluğuna göre dinamik olarak yerleştirilen tarama noktalarından paralel isteklerle popüler müze, park, anıt ve tarihi yerler bulunur; yorum sayısı ve pin mesafesine göre filtrelenir.
* **Cihaz İçi Rota Optimizasyonu (Oto Sırala):** Ekstra API maliyeti olmadan cihaz içinde **En Yakın Komşu (Nearest Neighbor) + 2-Opt** algoritması çalışır. Çift liste mimarisi sayesinde kullanıcı **Oto Sırala** seçeneğini kapattığında kendi sürükle-bırak sırasına kayıpsız geri döner.
* **Ada ve Karayolu Olmayan Durak Desteği:** Karayolu bağlantısı bulunmayan duraklarda (ör. Adalar) ikili arama (Binary Search) ile en yakın sahil yolları tespit edilir; karada gerçek yol, deniz geçişinde ise kesikli feribot çizgisi çizilir.
* **Rota Özet Bilgisi:** OSRM üzerinden hesaplanan toplam mesafe (km), tahmini süre ve durak sayısı harita üzerinde anlık olarak gösterilir.
* **Sıfır Maliyetli Google Maps Aktarımı:** Oluşturulan durak sırası `url_launcher` ile Google Maps Universal URL formatında yürüyerek veya araçla navigasyon için doğrudan aktarılır.
* **Kullanıcı Hesabı, Profil ve Keşfet:** **Supabase** altyapısı ile e-posta/şifre ve Google OAuth girişi, rotaları gizli veya herkese açık kaydetme, profilde yönetme ve **Keşfet** sekmesinde paylaşılan rotaları arayıp haritaya yükleme özellikleri sunar.

## Kullanılan Teknolojiler

| Katman | Teknoloji / Servis |
| :--- | :--- |
| **Arayüz (Mobil & Web)** | Flutter, Dart |
| **Harita & Koordinat** | `flutter_map` (OpenStreetMap), `latlong2` |
| **Rota Çizimi & Mesafe** | OSRM (Open Source Routing Machine) |
| **Mekan Verisi** | Google Places API (New) |
| **Backend & Kimlik Doğrulama** | Supabase (PostgreSQL + Auth) |
| **Navigasyon Aktarımı** | `url_launcher` (Google Maps Universal URL) |
| **Ortam Değişkenleri** | `flutter_dotenv` |

## Proje Yapısı

```text
rota_mobil/
├── lib/
│   ├── main.dart                  # Uygulama girişi ve Supabase başlatma
│   └── screens/
│       ├── ana_ekran.dart         # Sekme yönetimi (IndexedStack) ve 2-Opt optimizasyon motoru
│       ├── harita_ekrani.dart     # OpenStreetMap, OSRM çizimi ve Google Places radar taraması
│       ├── rotam_ekrani.dart      # Sürükle-bırak durak listesi, kaydetme ve Google Maps aktarımı
│       ├── kesfet_ekrani.dart     # Herkese açık rotalar ve lokal arama
│       ├── profil_ekrani.dart     # Kayıtlı rotalar, gizlilik ayarları ve hesap yönetimi
│       └── giris_ekrani.dart      # E-posta ve Google ile oturum açma
├── pubspec.yaml
└── .env                           # API anahtarları (GitHub'a gönderilmez)
