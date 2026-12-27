# Mimari

[English](../architecture.md) · **Türkçe**

```
App (menü çubuğu, pencereler)
 ├─ Localization   arayüz metinleri, İngilizce ve Türkçe
 ├─ FileSecurity   ana anahtar, şifreleme
 ├─ ServiceBridge  XPC istemcisi ──► ayrıştırma servisi (ayrı süreç, ayrı sandbox)
 ├─ PeerTrust      iki uç için kod imzası şartı
 ├─ Observability  trace, log dosyaları, log okuyucu
 └─ Core           hata kodları ve ortak tipler
```

`Capture`, `Storage` ve `Search` gerektikleri aşamada eklenir. Özellik modülleri birbirini import etmez. Onları `App` bağlar.

## Kurallar

- `Core` hiçbir şeye bağlı değildir. `Observability`, `Localization` ve `FileSecurity` yalnızca `Core`'a bağlıdır.
- Ayrıştırma servisi yalnızca `Core`, `Observability`, `PeerTrust` ve `ServiceBridge` ile bağlanır. Anahtarı okuyan kod içermez.
- Hatalar modül sınırını yalnızca `CodedError` olarak geçer. Yol içerebilecekleri için sistem hata metinleri atılır.
- Her işin tek `traceId`'si vardır. Her adım, tek `step.finished` olayı olan bir alt span'dir. Bkz. [logging.md](logging.md).

## Anahtar ve şifreleme

1. İlk kullanım rastgele 256 bit ana anahtar üretir.
2. Bu Mac'in Secure Enclave anahtarı onu sarar. Keychain'de yalnızca sarılı hâli durur.
3. Her amaç (content, details, thumbnail, settings) HKDF ile türetilen ayrı anahtar kullanır.
4. AES-GCM her değeri yeni nonce ile şifreler. Amaç, kayıt kimliği ve şema sürümü doğrulanır; değer başka yere taşınamaz.

Secure Enclave'i olmayan Mac'te keychain ana anahtarın kendisini tutar. Şifreli veri var ama anahtar yoksa uygulama bunu bildirir, asla yeni anahtar üretmez.

## Denetimler

`scripts/test.sh` hepsini çalıştırır: kaynak kuralları, ürün adı, birim testleri, yayın paketi ve gerçek keychain, Secure Enclave ve XPC servisiyle öz denetim. Debug derlemesinde `App --picture <settings|log> <en|tr>` bir pencerenin resmini yazar.
