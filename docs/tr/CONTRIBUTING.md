# Katkı

[English](../../CONTRIBUTING.md) · **Türkçe**

Büyük bir değişiklikten önce kayıt aç. Şunlar kabul edilmez: ağ erişimi, telemetri, otomatik güncelleme; konuşulmadan yeni bağımlılık veya yetki.

1. Testi kodla birlikte yaz. Hata düzeltirken önce hatayı yakalayan testi yaz.
2. `scripts/test.sh` çalıştır. Tamamı geçmeli.
3. Testte gerçek pano içeriği, kart numarası, kimlik veya anahtar kullanma.
4. İçerik, arama, ad veya yol loglama. Yeni olay ve hata kodları `docs/logging.md` içine girer.
5. Yeni girdi, izin veya süreç `docs/threat-model.md` içine girer.
6. Arayüz metinleri String Catalog'a Türkçe ve İngilizce yazılır. `docs/` belgeleri iki dilde bulunur.
7. Ürün adı yalnızca `Config/Brand.xcconfig` içinde durur, kodda asla.
8. Commit'ler küçük, tek konulu ve İngilizce olsun.
