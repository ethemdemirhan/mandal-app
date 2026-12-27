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
| `kind` | text, link veya image |
| `size` | Kabaca boyut, örneğin 1-16KB. Kesin boyut bir belgeyi ele verebilir |
| `result` | stored veya skipped |
| `reason` | Kopyanın neden atlandığı, aşağıya bak |
| `appVersion`, `osVersion` | Sürüm numaraları |

## Olaylar

| Olay | Düzey | Açıklama |
|---|---|---|
| `app.started` | INFO | Uygulama başladı |
| `settings.language_changed` | INFO | Arayüz dili değişti |
| `settings.preferences_changed` | INFO | Günlük, raf veya kısayol ayarları değişti |
| `settings.security_changed` | INFO | Korumalı ayarlar değişti |
| `capture.started` | INFO | Panoda yeni içerik görüldü |
| `capture.completed` | INFO | Pano içeriği işlendi. `result` saklanıp saklanmadığını söyler |
| `capture.failed` | ERROR | Pano içeriği işlenemedi ve saklanmadı |
| `capture.cancelled` | INFO | Pano içeriğinin işlenmesi iptal edildi |
| `capture.paused` | INFO | Yakalama panoyu izlemeyi bıraktı |
| `capture.resumed` | INFO | Yakalama panoyu izlemeye başladı |
| `ocr_prepare.started` | INFO | Metin tanımanın hazırlığı başladı |
| `ocr_prepare.completed` | INFO | Metin tanıma hazır |
| `ocr_prepare.failed` | ERROR | Metin tanıma hazırlanamadı, görseller saklanmıyor |
| `ocr_prepare.cancelled` | INFO | Metin tanımanın hazırlığı iptal edildi |
| `settings_load.started` | INFO | Korumalı ayarların yüklenmesi başladı |
| `settings_load.completed` | INFO | Korumalı ayarlar kullanımda |
| `settings_load.failed` | ERROR | Korumalı ayarlar kullanılamadı, yakalama kapalı kalıyor |
| `settings_load.cancelled` | INFO | Korumalı ayarların yüklenmesi iptal edildi |
| `archive.records_damaged` | WARN | Bazı kayıtlar çözülemedi ve gizlendi. `recordCount` sayısıdır |
| `archive_access.started` | INFO | Arşivle ilgili bir iş başladı |
| `archive_access.completed` | INFO | Arşivle ilgili iş tamamlandı |
| `archive_access.failed` | ERROR | Arşivle ilgili iş başarısız |
| `archive_access.cancelled` | INFO | Arşivle ilgili iş iptal edildi |
| `unlock.started` | INFO | Kullanıcıdan görüntüleme kilidini açması istendi |
| `unlock.completed` | INFO | Görüntüleme kilidi açıldı |
| `unlock.failed` | WARN | Kullanıcı doğrulanamadı, görüntüleme kilitli kaldı |
| `unlock.cancelled` | INFO | Kilit açma iptal edildi |
| `viewing.locked` | INFO | Görüntüleme kilitlendi |
| `search.completed` | INFO | Arama tamamlandı |
| `search.failed` | WARN | Arama durdu: ifade geçersiz veya çok uzun sürdü |
| `search.cancelled` | INFO | Aramanın yerini daha yenisi aldı |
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
| `content.scan` | İçerikte hassas veri arandı |
| `content.save` | İçerik arşive verildi |
| `archive.open` | Arşiv açıldı |
| `archive.update` | Kayıtlar değiştirildi, çöpe taşındı veya silindi |
| `archive.read` | Bir kaydın içeriği okundu |
| `archive.export` | Kayıtlar, kullanıcının seçtiği klasöre okunabilir dosyalar olarak yazıldı |
| `archive.clean` | Süresi dolan kayıtlar kaldırıldı |
| `archive.erase` | Anahtar, arşiv ve ayarlar silindi |
| `settings.load` | Korumalı ayarlar okundu ve doğrulandı |
| `settings.save` | Korumalı ayarlar şifrelenip kaydedildi |
| `picture.decode` | Servis görseli çözüp yeniden çizdi |
| `picture.read` | Servis görselde metin aradı |
| `rich_text.read` | Servis biçimli metnin düz hâlini çıkardı |
| `xpc.request` | Servis isteği bitti |
| `service.check` | Servis kendi sürecinden yanıt verdi |

## Atlama nedenleri

| Neden | Anlamı |
|---|---|
| `concealed` | Gizli olarak işaretli |
| `transient` | Geçici olarak işaretli |
| `auto_generated` | Uygulama üretimi olarak işaretli |
| `other_device` | Başka cihazda kopyalandı |
| `secure_input` | Güvenli giriş açıktı |
| `excluded_app` | Uygulama yok sayılanlar listesinde |
| `own_content` | Bu uygulamanın kendi kopyası |
| `kind_off` | Bu tür kapalı |
| `unsupported` | Bilinmeyen biçim veya dosya |
| `empty` | İçinde metin yok |
| `too_large` | Boyut sınırını aşıyor |
| `sensitive` | Hassas veri bulundu. Türü loglanmaz |
| `ocr_not_ready` | Metin tanıma hazır değildi |
| `changed` | Okunurken pano değişti |
| `busy` | Bekleyen kopya çok fazlaydı |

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
| `FILE_READ_FAILED` | Private data file could not be read | Özel bir dosya okunamadı. |
| `FILE_WRITE_FAILED` | Private data file could not be written | Değişiklik kaydedilemedi. Diskindeki boş alanı kontrol et. |
| `SETTINGS_DAMAGED` | Protected settings could not be verified, so capture stays off | Korumalı ayarlar bozulmuş veya dışarıdan değiştirilmiş. Yakalama kapalı kalıyor. |
| `SCAN_TIMEOUT` | The check for sensitive data exceeded its time limit, so nothing was saved | Hassas veri denetimi çok uzun sürdü, bu yüzden kopya saklanmadı. |
| `RULE_INVALID` | A rule for sensitive data is not a valid pattern | Bu kural çalışmıyor. Düzenli ifadeyi kontrol et. |
| `SEARCH_TIMEOUT` | Search with a regular expression exceeded its time limit | Arama çok uzun sürdü. Daha basit bir ifade kullan. |
| `CONTENT_TOO_LARGE` | Copied content is larger than the limit for its kind | İçerik çok büyük. |
| `CONTENT_UNSUPPORTED` | Copied content has a format that is not accepted | Bu biçim desteklenmiyor. |
| `CONTENT_DAMAGED` | Copied content is damaged or does not match its declared type | İçerik bozuk. |
| `OCR_FAILED` | Text recognition failed, so the picture could not be checked | Görseldeki metin denetlenemedi. |
| `ARCHIVE_DAMAGED` | Archive database could not be opened or used | Arşiv açılamıyor. Hiçbir şey değiştirilmedi. |
| `ARCHIVE_TOO_NEW` | Archive was made by a newer version of the app | Arşiv daha yeni bir sürümle oluşturulmuş. Uygulamayı güncelle. |
| `RECORD_MISSING` | Record or its data does not exist | Bu kopya artık yok. |
| `LOG_READ_FAILED` | Log files could not be read | Günlük okunamadı. |
| `LOG_WRITE_FAILED` | Log file could not be written | Günlük yazılamadı. |
| `EXPORT_FAILED` | Exported file could not be written | Dosya kaydedilemedi. Yeni bir ad veya başka bir klasör seç. |
| `SERVICE_CRASHED` | Parser service stopped before it finished | İçeriği okuyan bölüm beklenmedik biçimde durdu. |
| `SERVICE_TIMEOUT` | Parser service did not finish within the time limit | İçeriği okumak çok uzun sürdü ve durduruldu. |
| `SERVICE_PROTOCOL_ERROR` | Parser service sent or received an invalid message | İçeriği okuyan bölüm geçersiz bir yanıt verdi. |
| `UNLOCK_FAILED` | The user could not be verified, so nothing was shown | Kimliğin doğrulanamadı, bu yüzden hiçbir şey gösterilmedi. Yeniden dene. |
| `INTERNAL_ERROR` | An unexpected internal error stopped the operation | Beklenmeyen bir sorun oluştu. |
