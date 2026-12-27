# Mimari

[English](../architecture.md) · **Türkçe**

```
App (menü çubuğu, pencereler)
 ├─ Localization   arayüz metinleri, İngilizce ve Türkçe
 ├─ Capture        pano, dışlamalar, denetim sırası
 ├─ FileSecurity   ana anahtar, şifreleme, hassas veri arama
 ├─ Storage        şifreli arşiv, klasörler, temizlik
 ├─ Search         yazım hatalı kelimeler, tam metin, düzenli ifadeler
 ├─ Shelves        raflarda ve Kitaplık'ta ne göründüğü, süzgeçler, seçim, dışa aktarma adları; arayüz kodu yok
 ├─ Markup         görsele çizme ve kırpma
 ├─ ServiceBridge  XPC istemcisi ──► ayrıştırma servisi (ayrı süreç, ayrı sandbox)
 ├─ PeerTrust      iki uç için kod imzası şartı
 ├─ Observability  trace, log dosyaları, log okuyucu
 └─ Core           hata kodları ve ortak tipler
```

Özellik modülleri birbirini import etmez. Onları `App` bağlar.

## Kurallar

- `Core` hiçbir şeye bağlı değildir. `Observability`, `Localization` ve `FileSecurity` yalnızca `Core`'a bağlıdır. `Capture`, denetimler için `FileSecurity` kullanır; ayrıştırıcıyı ve arşivi protokol olarak alır.
- Ayrıştırma servisi yalnızca `Core`, `Observability`, `Parsers`, `PeerTrust` ve `ServiceBridge` ile bağlanır. `Parsers` modülünü yalnızca servis bağlar. Anahtarı okuyan kod içermez.
- Hatalar modül sınırını yalnızca `CodedError` olarak geçer. Yol içerebilecekleri için sistem hata metinleri atılır.
- Her işin tek `traceId`'si vardır. Her adım, tek `step.finished` olayı olan bir alt span'dir. Bkz. [logging.md](logging.md).

## Bir kopyanın yolu

1. `CaptureController` panonun değişim sayacına yaklaşık 0,4 saniyede bir bakar.
2. `ClipboardReader` işaretleri, güvenli girişi ve yok sayılan uygulamaları denetler, sonra tek bir temsili okur.
3. Görsel, RTF ve HTML ayrıştırma servisine gider. Servis düz piksel ve metin döndürür.
4. `SensitiveScanner` metni denetler. Eşleşme, hata veya süre aşımı "saklanmadı" demektir.
5. Arşiv tam olarak denetleneni alır.

Seçilen klasördeki ekran görüntüleri (`ScreenshotWatcher`) ve düzenleyiciden gelen görseller 3. adımda katılır. Düzenleyici yeni kayıt oluşturur, orijinal kalır.

## Anahtar ve şifreleme

1. İlk kullanım rastgele 256 bit ana anahtar üretir.
2. Bu Mac'in Secure Enclave anahtarı onu sarar. Keychain'de yalnızca sarılı hâli durur.
3. Her amaç (content, details, thumbnail, settings) HKDF ile türetilen ayrı anahtar kullanır.
4. AES-GCM her değeri yeni nonce ile şifreler. Amaç, kayıt kimliği ve şema sürümü doğrulanır; değer başka yere taşınamaz.

Secure Enclave'i olmayan Mac'te keychain ana anahtarın kendisini tutar. Şifreli veri var ama anahtar yoksa uygulama bunu bildirir, asla yeni anahtar üretmez.

## Arşiv

- `archive.db` (macOS'un SQLite'ı) her kayıt için bir satır tutar: ayrıntılar, tam metin ve küçük resim, her biri ayrı şifreli. `Pictures/` her görsel için bir şifreli dosya tutar.
- Görseller sıkıştırılmış piksel olarak saklanır (LZFSE). Böylece uygulama onları göstermek için görsel çözücüye ihtiyaç duymaz.
- Ayrıntılar açılışta çözülür ve bellekte kalır. Birim testinde 10.000 kayıt yaklaşık 80 ms sürdü.
- Bellek ancak disk değiştikten sonra değişir. Kaydı olmayan görsel dosyası sonraki açılışta silinir.
- Bozuk kayıtlar gizlenir ve sayılır, asla silinmez.

## Raflar

- `ShelfController` paneli, genel kısayolu, üst kenarda beklemeyi ve bütün tuşları yönetir. Panel, uygulamayı öne geçirmeden klavyeyi alır; kullanıcının uygulaması önde kalır.
- `ShelfState` neyin göründüğüne, odağa ve seçime karar verir. `LibraryModel` önce arşivi değiştirir, sonra yeniden okur. Geri alma, değişen kayıtların önceki ayrıntılarını geri koyar.
- Her raf en fazla 200 kart gösterir. Daha eskiler yazarak bulunur.

## Kitaplık

- `LibraryState` bölümü, süzgeçleri ve aramayı uygular, seçimi tutar. `RecordActions` ad, onay ve dışa aktarma klasörü sorar; raflar da aynı işlemleri kullanır.
- Klasör, içindeki klasörlerin kayıtlarını da gösterir. Silinen klasörün içindekiler bir üst düzeye taşınır.

## Arama

- `SearchEngine` her farklı kelimeyi bir kez tutar ve sorguyu bu listeyle karşılaştırır. I, ı, İ ve i tek harf sayılır, aksanlar önemsizdir.
- Kelimeler: her kelime geçmelidir; 4 harften itibaren bir, 8 harften itibaren iki hataya izin verilir. Tam metin: kelimeler bu sırayla. Düzenli ifade: tehdit modelinde T12'ye bak.
- Metnin yalnızca ilk 20.000 karakteri aranır.
- Apple silicon bir Mac'te, 25 kelimelik 10.000 kayıtla bir kez ölçüldü: kelimeler 4-5 ms, tam metin 1 ms, düzenli ifade 49 ms, dizini kurmak 370 ms.

## Denetimler

`scripts/test.sh` hepsini çalıştırır: kaynak kuralları, ürün adı, birim testleri, yayın paketi ve gerçek keychain, Secure Enclave ve XPC servisiyle öz denetim. Debug derlemesinde `--picture <welcome|general|capture|privacy|log|shelves> <en|tr>` bir pencerenin resmini yazar, `--trial` uygulamayı kendi boş arşivi, anahtarı ve panosuyla başlatır. `--trial --samples` uydurma kopyalar ekler. Öz denetim rafların bütün tuşlarına da basar.
