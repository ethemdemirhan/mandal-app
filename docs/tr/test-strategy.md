# Test stratejisi

[English](../test-strategy.md) · **Türkçe**

`scripts/test.sh` hepsini yaklaşık bir dakikada çalıştırır. Her yayından önce geliştiricinin Mac'inde çalıştırılır; GitHub'da otomatik çalışma yoktur.

| Bölüm | Neyi kanıtlar |
|---|---|
| Kaynak kuralları (`lint.sh`) | Ağ kodu, `print` ve yok sayılan hata yok, yalnızca izinli import'lar |
| Ürün adı (`check-brand.sh`) | Ad tek dosyada |
| Birim testleri | Her modülün kuralları; özel pano, geçici klasör ve uydurma veriyle |
| Yayın (`verify-bundle.sh`) | İmza, sandbox, yetkiler, kütüphaneler, kullanıcı yolu yok. `test-verify-bundle.sh` kopyaları bilerek bozar ve reddedilmesini bekler |
| Öz denetim | Derlenen uygulama; gerçek keychain, Secure Enclave, servis, metin tanıma, arşiv, raflar, dışa aktarma, düzenleyici ve kilitle. Sonunda dosyalarında düz metin arar |

- Her hata için önce başarısız olan bir test yazılır.
- Testlerde sağlaması tutan uydurma numaralar kullanılır, gerçekleri asla.
- İnsan gerektirenler [manual-tests.md](manual-tests.md) içinde.
