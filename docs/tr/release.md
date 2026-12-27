# Yayın

[English](../release.md) · **Türkçe**

1. `Config/Shared.xcconfig` içinde `MARKETING_VERSION` değerini ayarla, sürümü iki dilde `CHANGELOG.md` dosyasına ekle.
2. `scripts/test.sh` çalıştır ve [manual-tests.md](manual-tests.md) listesinden geç.
3. `scripts/package.sh` çalıştır. Derler, görüntünün içindeki paketi denetler, görüntüyü ve SHA-256 sağlama toplamını `dist/` içine yazar.
4. Görüntüyü, uygulamanın hiç bulunmadığı bir Mac'e veya kullanıcı hesabına kur ve başlat.
5. Önceki sürümün üstüne kur, eski kayıtların açıldığına bak.
6. Etiketi ve GitHub sürümünü oluştur: görüntü, sağlama toplamı ve uygulamanın notarize edilmediği notu.

Betik her zaman ad hoc imzalar. Ücretsiz geliştirme sertifikası, sahibinin adını ve e-posta adresini her indirmeye koyardı. Sağlama toplamı bozulmayı gösterir, dosyayı kimin yaptığını kanıtlamaz.
