# Güvenlik incelemesi

[English](../security-review.md) · **Türkçe**

Tarih: 2026-12-27. İncelemeyi kodu yazan yaptı. Bağımsız biri denetlemedi, bu bir sertifika değildir. Tehditler ve önlemler [threat-model.md](threat-model.md) içinde.

## Neye bakıldı

| Konu | Nasıl | Sonuç |
|---|---|---|
| Diskte düz metin | Öz denetim; yakalama, arama, dışa aktarma, sürükleme, düzenleme ve logdan sonra uygulamanın yazabildiği her dosyada uydurma metinleri arar (UTF-8 ve UTF-16). Bir kontrol metni aramanın çalıştığını kanıtlar | 81 dosyada bir şey bulunmadı |
| Dosya izinleri | Öz denetim | Dosyaları başka kimse açamaz |
| Ağ | Yetkiler, bağlanan kütüphaneler ve kaynak | Ağ yetkisi, ağ kütüphanesi ve ağ kodu yok |
| Yetkiler | `scripts/verify-bundle.sh` sabit bir listeye izin verir | Sandbox ve kullanıcının seçtiği dosyalar. Serviste yalnızca sandbox var |
| Deneme anahtarları | Yayın programında arama | `--trial`, `--self-check` ve diğerleri içinde yok |
| Zararlı girdi | Bozuk, dev ve iç içe dosyalar, bağlantılar, borular ve yavaş ifadelerle birim testleri | Reddedildi veya durduruldu |
| Servis sınırı | Yeniden okundu: iki uçta imza şartı, boyut sınırı, tek yanıt, süre sınırı, iptal | Bulgu yok |
| Güvensiz kod | Kaynak araması | İki `@unchecked Sendable`, SQLite için bir C işaretçisi. Her birinin nedeni yanında |
| Bağımlılıklar | Paket dosyası | macOS dışında yok |

## Bulgular

| Bulgu | Yapılan |
|---|---|
| macOS pencerelerin durumunu saklayabiliyordu | İçerik gösteren bütün pencerelerde kapatıldı |
| Tehdit modeli, çökmede açık kalan işlemin sonradan kapatıldığını söylüyordu. Bunu yapan kod yok | Metin düzeltildi |
| Yakalama durduktan sonra denetleyici bellekte kalıyordu, bu yüzden düzenlenen bir görsel hâlâ arşive gönderilebiliyordu | Düzeltildi, testi eklendi |
| Düzenli ifade araması meşgul bir Mac'te zaman aşımına uğrayabiliyordu | İş işlemci çekirdeklerine bölündü |

## Bilinen sınırlar

- Aynı kullanıcının programları panoyu kendileri okuyabilir. Tehdit modelinin 6. bölümüne bak.
- Metin tanıma, görseldeki bir numarayı kaçırabilir. Sonucu macOS sürümüne bağlıdır: macOS 26 "İzmir"i "Izmir" okur, macOS 27 doğru okur. Arama ikisini de bulur.
- Metinlerin başı, adlar, notlar ve etiketler uygulama çalışırken bellektedir, kilitliyken de.
- Eski bir arşivin veya ayar dosyasının geri konması fark edilmez. Ayar dosyasını silmek yakalamayı ve kilidi kapatır.
- Ücretli Apple üyeliği olmadığı için Developer ID imzası ve notarization yok.
- Otomatik güncelleme ve güncelleme bildirimi yok.

## Ölçümler

Apple silicon bir Mac, macOS 27.3.1, optimize edilmemiş derleme, 25 kelimelik 10.000 metin.

| Hedef | Sonuç |
|---|---|
| Raflar 100 ms altında açılır | 43-89 ms, on kez |
| Arama 50 ms altında | 4-5 ms (optimize derleme, birim testi) |
| Boşta işlemci %1 altında | 20 saniyede yaklaşık %0,15 |
| Raflar kapalıyken bellek 100 MB altında | Açılıştan sonra 43 MB, rafları on kez açtıktan sonra 67 MB |
| Uygulama 20 MB altında | 4,3 MB (yayın, iki işlemci türü) |

Büyük görseller okunurken daha çok bellek gerekir. Bu, serviste olur.
