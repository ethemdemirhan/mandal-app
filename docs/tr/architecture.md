# Mimari

[English](../architecture.md) · **Türkçe**

```
App (menü çubuğu, pencereler)
 ├─ Localization   arayüz metinleri, İngilizce ve Türkçe
 ├─ Capture        pano, dışlamalar, denetim sırası
 ├─ FileSecurity   ana anahtar, şifreleme, hassas veri arama
 ├─ ServiceBridge  XPC istemcisi ──► ayrıştırma servisi (ayrı süreç, ayrı sandbox)
 ├─ PeerTrust      iki uç için kod imzası şartı
 ├─ Observability  trace, log dosyaları, log okuyucu
 └─ Core           hata kodları ve ortak tipler
```

`Storage` ve `Search` gerektikleri aşamada eklenir. Özellik modülleri birbirini import etmez. Onları `App` bağlar.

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

## Anahtar ve şifreleme

1. İlk kullanım rastgele 256 bit ana anahtar üretir.
2. Bu Mac'in Secure Enclave anahtarı onu sarar. Keychain'de yalnızca sarılı hâli durur.
3. Her amaç (content, details, thumbnail, settings) HKDF ile türetilen ayrı anahtar kullanır.
4. AES-GCM her değeri yeni nonce ile şifreler. Amaç, kayıt kimliği ve şema sürümü doğrulanır; değer başka yere taşınamaz.

Secure Enclave'i olmayan Mac'te keychain ana anahtarın kendisini tutar. Şifreli veri var ama anahtar yoksa uygulama bunu bildirir, asla yeni anahtar üretmez.

## Denetimler

`scripts/test.sh` hepsini çalıştırır: kaynak kuralları, ürün adı, birim testleri, yayın paketi ve gerçek keychain, Secure Enclave ve XPC servisiyle öz denetim. Debug derlemesinde `--picture <welcome|general|capture|privacy|log> <en|tr>` bir pencerenin resmini yazar, `--trial` uygulamayı kendi boş arşivi, anahtarı ve panosuyla başlatır.
