# Loglama

[English](../logging.md) · **Türkçe**

Günlük `~/Library/Containers/<bundle id>/Data/Library/Logs/Events/` içinde, `events-YYYY-MM-DD-NNN.jsonl` adlı dosyalardadır. Klasör izni `0700`, dosya izni `0600`. 5 MB dolunca veya yeni günde (UTC) yeni dosya başlar. Dosyalar 14 gün saklanır. İkisi de Ayarlar'dan değişir. Aynı olaylar sistem günlüğüne de yazılır.

Bir işi izlemek için trace ID'yi Olay Günlüğü penceresinde ara veya `scripts/trace.sh <traceId>` çalıştır. Terminal için Tam Disk Erişimi gerekebilir.

Her metin değeri kapalı bir enum'dan gelir (`Vocabulary.swift`, `ErrorCode.swift`). Pano içeriği, OCR metni, arama sorgusu, dosya adı, yol veya kullanıcı adı taşıyabilecek alan yoktur. Yeni alan eklemek bir gizlilik kararıdır.

## Alanlar

| Alan | Anlamı |
|---|---|
| `schemaVersion` | Biçim sürümü, şu an 1 |
| `timestamp` | Milisaniyeli UTC zamanı |
| `level` | DEBUG, INFO, WARN veya ERROR |
| `event` | Aşağıdaki tablodan ad |
| `message` | Olayın, adımın veya hata kodunun sabit metni |
| `component` | Uygulamanın bölümü |
| `traceId` | Bir işe ait her şeyi birleştirir |
| `spanId`, `parentSpanId` | Adımın iş içindeki yeri |
| `step`, `outcome` | Adım ve sonucu: ok, failed veya cancelled |
| `errorCode` | Hatanın nedeni |
| `durationMs` | Milisaniye olarak süre |
| `recordCount` | Etkilenen günlük kaydı sayısı |
| `appVersion`, `osVersion` | Sürüm numaraları |

## Olaylar

| Olay | Düzey | Açıklama |
|---|---|---|
| `app.started` | INFO | Uygulama başladı |
| `settings.language_changed` | INFO | Arayüz dili değişti |
| `settings.log_changed` | INFO | Günlük boyutu veya saklama süresi değişti |
| `check.started` | INFO | Öz denetim başladı (yalnızca Debug derlemesi) |
| `check.completed` | INFO | Öz denetim tamamlandı |
| `check.failed` | ERROR | Öz denetim başarısız, nedeni `errorCode` içinde |
| `check.cancelled` | INFO | Öz denetim iptal edildi |
| `step.finished` | INFO | Bir adım bitti. İlk `failed` adım sorunun yeridir |
| `service.event_rejected` | WARN | Servisten gelen geçersiz olay reddedildi. Sürümler farklı veya servis ele geçirilmiş olabilir |
| `log.records_dropped` | WARN | Yazılamayan eski kayıtlar düştü. `recordCount` sayısıdır |

Her iş tek sonuç olayıyla biter: `completed`, `failed` veya `cancelled`.

## Adımlar

| Adım | Açıklama |
|---|---|
| `key.load` | Anahtar okundu veya oluşturuldu |
| `key.erase` | Anahtar silindi |
| `record.seal` | Veri şifrelendi |
| `record.open` | Veri çözüldü ve doğrulandı |
| `xpc.request` | Servis isteği bitti |
| `service.check` | Servis kendi sürecinden yanıt verdi |

## Hata kodları

Kodlar kalıcıdır, başka anlamda yeniden kullanılmaz.

| Kod | Günlükteki mesaj | Uygulamadaki metin |
|---|---|---|
| `KEY_MISSING` | Stored data exists but its key is not in the keychain | Arşivinin anahtarı Anahtar Zinciri'nde yok. Anahtar olmadan arşiv açılamaz. |
| `KEY_DAMAGED` | The key in the keychain is damaged or belongs to another Mac | Arşivinin anahtarı bozuk veya başka bir Mac'e ait. |
| `KEY_ACCESS_DENIED` | The keychain did not allow access to the key | macOS anahtara erişime izin vermedi. Uygulamayı yeniden açıp izin ver. |
| `KEY_STORE_FAILED` | The keychain could not complete the request | Anahtar Zinciri isteği tamamlayamadı. |
| `RECORD_DAMAGED` | Encrypted data was changed, damaged or sealed for another place | Bu öğe bozuk veya değiştirilmiş, açılamıyor. |
| `RECORD_SEAL_FAILED` | Data could not be encrypted | Öğe şifrelenemedi, bu yüzden saklanmadı. |
| `LOG_READ_FAILED` | Log files could not be read | Günlük okunamadı. |
| `LOG_WRITE_FAILED` | Log file could not be written | Günlük yazılamadı. |
| `EXPORT_FAILED` | Diagnostics file could not be written | Dosya kaydedilemedi. Yeni bir ad veya başka bir klasör seç. |
| `SERVICE_CRASHED` | Parser service stopped before it finished | İçeriği okuyan bölüm beklenmedik biçimde durdu. |
| `SERVICE_TIMEOUT` | Parser service did not finish within the time limit | İçeriği okumak çok uzun sürdü ve durduruldu. |
| `SERVICE_PROTOCOL_ERROR` | Parser service sent or received an invalid message | İçeriği okuyan bölüm geçersiz bir yanıt verdi. |
| `INTERNAL_ERROR` | An unexpected internal error stopped the operation | Beklenmeyen bir sorun oluştu. |
