# Tehdit modeli

English: [../threat-model.md](../threat-model.md)

Durum: 5. aşama, 2026-12-27. Bölüm 9'da yapıldı denmeyen önlemler **planlanmıştır**. Atılabilir denemeyle ölçülenler bölüm 8'dedir. Yeni girdi, izin veya süreç eklendiğinde bu dosya güncellenir.

Yöntem: her güven sınırı için STRIDE. NIST SSDF ve OWASP ASVS referans alınır; sertifika veya tam güvenlik iddiası yoktur.

## 1. Korunan varlıklar

| No | Varlık | Neden önemli |
|---|---|---|
| A1 | Pano geçmişi: metin, bağlantı, görsel | Kişisel veya işe ait sır içerebilir |
| A2 | Türetilmiş veri: OCR metni, küçük resim, işaretleme, arama indeksi | Orijinali kadar bilgi verir |
| A3 | Düzen verisi: ad, not, etiket, klasör, kaynak uygulama, zaman | Alışkanlıkları ve bağlamı gösterir |
| A4 | Ana anahtar | A1–A3'ü açar |
| A5 | Loglar ve tanılama dışa aktarımı | Paylaşılınca cihazdan çıkar |
| A6 | Ayarlar: dışlamalar, denetimler, yakalama anahtarları | Zayıflatılırsa koruma sessizce kalkar |
| A7 | İmzalı uygulama paketi | Değiştirilirse bütün önlemler boşa gider |

## 2. Veri akışı ve güven sınırları

```
diğer uygulamalar --> [B1 pano] --> Capture --> [B2 XPC] --> ayrıştırma servisi
ekran görüntüsü klasörü --> [B3 dosya] --^          (çözme, metin, OCR)
                                         |
                      dışlama ve hassas veri denetimi (ana uygulama)
                                         |
                                      Storage --> [B4 disk], [B5 Keychain]
                                         |
     kullanıcı <-- raflar, Library --> [B6 dışarı: kopyala, sürükle, dışa aktar, yapıştır]
                         loglar -----> [B7 log dosyası, tanılama dışa aktarımı]
```

B1, B2 ve B3'ten gelen her şey doğrulanana kadar düşmanca sayılır. Ayrıştırma servisinin yanıtları da güvenilmezdir: sınırlanır ve yeniden doğrulanır.

## 3. Saldırganlar

| Saldırgan | Kapsamda mı |
|---|---|
| Zararlı pano içeriği hazırlayan web sayfası veya belge | Evet |
| Diski, yedeği veya kopyalanmış container'ı ele geçiren kişi | Evet, Keychain korunduğu sürece |
| Kilidi açık Mac'in başındaki kişi | Kısmen, isteğe bağlı Touch ID kilidiyle |
| Tanılama dosyasını alan kişi | Evet |
| Tedarik zinciri saldırganı | Evet: varsayılan olarak üçüncü taraf bağımlılık yok, sürümler imzalı |
| Aynı kullanıcıyla çalışan zararlı yazılım | **Sınırlı**, bkz. bölüm 6 |
| Root, ele geçirilmiş çekirdek, fiziksel bellek saldırısı | Hayır |

## 4. Ayrıştırma neden XPC servisinde

Görsel, RTF ve HTML ayrıştırıcıları karmaşıktır ve saldırganın denetlediği baytları işler. Birindeki hata anahtarı veya arşivi açığa çıkarmamalıdır.

- Ana uygulama ana anahtarı, çözülmüş indeksi ve kullanıcının seçtiği klasöre erişimi tutar. Ayrıştırma servisinde bunların hiçbiri yoktur.
- Servisin ayrı sandbox'ı vardır; ağ ve dosya erişimi entitlement'ı yoktur. Bayt alır, sınırlı sonuç döndürür: yeniden kodlanmış bitmap, düz metin, OCR metni.
- Çökme veya takılma uygulamayı değil servisi bitirir. Uygulama süre sınırı uygular, işi failed olarak kaydeder ve öğeyi **saklamaz**.
- Uygulama servisin, servis de uygulamanın kod imzasını şart koşar.
- HTML hiçbir zaman görüntülenmez. `NSAttributedString` HTML içe aktarıcısı kullanılmaz; WebKit'e dayanır ve uzak kaynak yükleyebilir. HTML küçük bir çıkarıcıyla metne indirgenir.
- OCR da serviste çalışır, çünkü aynı zararlı görseli çözer.

Bedeli: ek kopyalama, başlangıç gecikmesi ve daha çok kod. Sınırı: ele geçirilmiş servis o an işlenen öğeyi görebilir ve yalan söyleyebilir; örneğin OCR metnini boş döndürüp görseldeki sırrın kaçmasına yol açabilir. Ana uygulama metni yine sistemin metin yerleşimiyle çizer; bu da bir saldırı yüzeyidir.

Reddedilen seçenek: ana uygulamada ayrıştırma. Daha basittir ama tek bir ayrıştırıcı hatası anahtara ulaşır.

## 5. Tehditler ve planlanan önlemler

S kimlik taklidi, T kurcalama, R inkâr, I bilgi sızması, D hizmet engelleme, E yetki yükseltme.

### B1 Pano

| No | STRIDE | Tehdit | Önlem | Kalan risk |
|---|---|---|---|---|
| T01 | I | Parola yöneticisi içeriği yakalanır | Concealed, transient, auto-generated işaretleri ve dışlama listesi içerik okunmadan denetlenir | Kaynak uygulamanın işaret koymasına bağlı |
| T02 | S | Kaynak uygulama yanlış belirlenir | Öndeki uygulama ile `org.nspasteboard.source` karşılaştırılır; **biri bile** eşleşirse dışlanır | Tespit tahmindir: arka plan uygulaması yazabilir, iki yoklama arasında odak değişebilir, işaret taklit edilebilir |
| T03 | T | Denetim ile okuma arasında içerik değişir | Okuma öncesi ve sonrası `changeCount` karşılaştırılır; farklıysa atılır ve yeniden değerlendirilir | Çok hızlı ardışık kopyalar tamamen kaçabilir |
| T04 | I | Güvenli giriş sırasında sır yakalanır | `IsSecureEventInputEnabled` açıkken durulur ve durum simgesinde gösterilir | Başka uygulama bayrağı açık bırakırsa yakalama duraklı kalır |
| T05 | I | Başka cihazın içeriği saklanır | `com.apple.is-remote-clipboard` varsayılan olarak atlanır | Sistem işaretine bağlı |
| T06 | D | Çok büyük veya yavaş (promised) içerik | Tür başına sınır, öğe sayısı sınırı, süre sınırı, aynı anda tek öğe | API veriyi bütün döndürür; boyut bilinmeden bellek sıçrayabilir |
| T07 | E | Bozuk görsel, RTF veya HTML ayrıştırıcıyı sömürür | XPC servisi (bölüm 4), tür doğrulama, tam çözmeden önce piksel sınırı | Sistem framework'ünde sandbox kaçışı |
| T08 | I | Bilgilendirilmiş onay olmadan yakalama | İlk açılışta hepsi kapalı; tek tıkla duraklatma; sistemin pano iznine uyulur | Belirlenmedi |

### Hassas veri denetimi

| No | STRIDE | Tehdit | Önlem | Kalan risk |
|---|---|---|---|---|
| T10 | I | Sır denetimden kaçar | Doğrulamalı denetimler varsayılan açık, ek kullanıcı kuralları; her yazmadan önce çalışır | Kalıbı olmayan parola, bilinmeyen token biçimi, bölünmüş veya kodlanmış değer **kaçar** |
| T11 | I | Görseldeki sır kaçar | OCR, sonra aynı denetim; OCR hata verirse veya süresini aşarsa görsel saklanmaz | OCR sessizce yanlış okuyabilir. Arayüzde yazılır |
| T12 | D | Zararlı metin veya kullanıcı kuralı felaket geri izlemeye yol açar | Hazır denetimlerde sınırlı tarayıcılar; regex için uzunluk sınırı, zaman bütçesi, iptal | Bütçe dolarsa öğe saklanmaz |
| T13 | I | Denetlenen gösterim ile saklanan farklıdır | Yalnızca denetlenen saklanır. Denetlenmeyen gösterimler atılır | Zengin biçim kaybolur |
| T14 | I | "Saklanmadı" bildirimi değeri gösterir | Yalnızca tür gösterilir, içerik asla | Tür ekranda görünür |

### B2 XPC

| No | STRIDE | Tehdit | Önlem | Kalan risk |
|---|---|---|---|---|
| T20 | S | Başka süreç uçlardan birini taklit eder | Bağlantıda kod imzası şartı; servis paketin içindedir | Ücretli takım olmadan şart yalnızca kimlik adını denetleyebilir; ad hoc imzalı başka program bunu kopyalayabilir |
| T21 | T | Servis bozuk veri döndürür | Sınırlı tipler, boyut ve uzunluk denetimi, secure coding | Ele geçirilmiş servis yanlış ama geçerli metin döndürebilir |
| T22 | D | Servis takılır veya sürekli çöker | Süre sınırı, artan bekleme, hatada saklamama | Bu sırada görsel yakalanmaz |

### B3 Ekran görüntüsü klasörü

| No | STRIDE | Tehdit | Önlem | Kalan risk |
|---|---|---|---|---|
| T30 | E | Sembolik bağ veya yol oyunuyla başka dosyaya ulaşılır | Yalnızca kullanıcının seçtiği klasör, security-scoped bookmark, yalnızca normal dosya, sembolik bağ yok, bir kez açılıp tanıtıcı kullanılır | Belirlenmedi |
| T31 | T | Yarım yazılmış veya değiştirilmiş dosya okunur | Boyut sabitlenene kadar beklenir, sonra doğrulanır | Geç veya kaçan içe alma |
| T32 | I | Kullanıcı reddedilen görüntünün silindiğini sanır | Orijinal dosyaya dokunulmadığı yazılır | Düz dosya kullanıcının klasöründe kalır |

### B4 Disk ve B5 Keychain

| No | STRIDE | Tehdit | Önlem | Kalan risk |
|---|---|---|---|---|
| T40 | I | Dosyalar diskten veya yedekten okunur | A1–A3'ün tamamı AES-GCM; her yazmada yeni nonce, amaca göre alt anahtar. Düz indeks veya küçük resim yok | Kayıt sayısı, boyutlar ve dosya zamanları görünür |
| T41 | T | Kayıtlar değiştirilir veya yer değiştirir | Kayıt kimliği, alan ve şema sürümü ek veri olarak doğrulanır | Deponun tümüyle eski hâline döndürülmesi **anlaşılmaz** |
| T42 | I | Ana anahtar kopyalanır | Dosya tabanlı keychain kaydı, eşitleme yok, Secure Enclave anahtarıyla sarılı; kopyalanan keychain başka Mac'te işe yaramaz | Provisioning profile olmadan data protection keychain kullanılamaz. Secure Enclave'i olmayan Mac'te cihaza bağlılık yoktur. Ad hoc imzalı güncellemeden sonra macOS erişim onayını yeniden ister |
| T43 | D | Anahtar kaybolur veya bozulur | Açık mesaj; var olan verinin üstüne sessizce yeni anahtar üretilmez | Veri kurtarılamaz |
| T44 | I | Silinen veri kalır | Şifreli veri silinir; "Her şeyi sil" anahtarı da yok eder | Yedeklerde eski şifreli veri ve keychain türüne göre eski anahtar kalabilir |
| T45 | I | Sürükle-bırak için düz geçici dosya sızar | Önce promised dosya; `0700` klasör, rastgele ad, işlem sonunda ve açılışta silme | Aynı kullanıcının süreçleri kısa süre okuyabilir; çökmede sonraki açılışa kadar kalır |
| T46 | I | Çözülmüş veri swap'e veya çökme raporuna düşer | Düz metin kısa tutulur, assertion mesajında içerik yok | Swift belleğin silindiğini garanti edemez |

### B6 Dışarı çıkış

| No | STRIDE | Tehdit | Önlem | Kalan risk |
|---|---|---|---|---|
| T50 | I | Kopyalanan öğe Universal Clipboard ile başka cihazlara gider | `currentHostOnly` ile yazılır | Yerel her uygulama panoyu okuyabilir |
| T51 | I | Yanlış uygulamaya yapıştırılır | İlk sürümde yok: uygulama yalnızca kopyalar, kullanıcı yapıştırır | Belirlenmedi |
| T52 | E | Yapıştırma izni özellikten geniştir | İlk sürümde istenmez | Belirlenmedi |
| T53 | I | Dışa aktarma düz metin yazar | Açık kullanıcı eylemi, hedef seçme penceresi, uyarı | Dışa aktarılan dosya uygulamanın denetiminde değildir |
| T54 | I | Raflar ekran paylaşımında veya kaydında görünür | Pencere yakalamadan çıkarılması istenir | Yeni yakalama API'leri bunu yok sayabilir; ölçülecek |
| T55 | I | Kilidi açık Mac'i başkası kullanır | İsteğe bağlı Touch ID kilidi | Kilit arayüzü korur, zararlı sürece karşı değildir |
| T56 | S | Saklanan bağlantı beklenmedik bir şey açar | Yalnızca `http` ve `https`, açık eylemle, gerçek alan adı gösterilerek | Sitenin kendisi zararlı olabilir |

### B7 Loglar

| No | STRIDE | Tehdit | Önlem | Kalan risk |
|---|---|---|---|---|
| T60 | I | İçerik, sorgu, ad veya yol loga düşer | Tipli allowlist: serbest metin alanı yoktur. İşaretli değerlerle sızıntı testi | Sistem framework'leri kendi loglarını yazar |
| T61 | I | Üst veri kullanıcıyı profiller | Boyut yerine boyut aralığı; kaynak uygulama yok; denetim türü loglanmaz | Olay zamanları etkinliği gösterir |
| T62 | R | İş iz bırakmadan biter | Her iş tek sonuç olayı: completed, failed veya cancelled | Çökme, logda sonucu olmayan bir işlem bırakır. Sonradan kapatan bir şey yok |
| T63 | T | Loglar değiştirilir veya sınırsız büyür | `0600`, 14 gün, boyut sınırı | Aynı kullanıcı düzenleyebilir; loglar tanılama içindir, denetim kanıtı değildir |

### Uygulama ve tedarik zinciri

| No | STRIDE | Tehdit | Önlem | Kalan risk |
|---|---|---|---|---|
| T70 | T | Paket veya sürüm değiştirilir | Hardened Runtime, imza, notarization, yayımlanan sağlama değerleri | Notarization Developer ID sertifikası ister |
| T71 | E | Sonradan ağ erişimi eklenir | Ağ entitlement'ı yok; eklenirse `scripts/verify-bundle.sh` derlemeyi düşürür | Kullanıcının tarayıcıda açtığı bağlantılar kapsam dışıdır |
| T72 | D | Kullanıcı açık içeren sürümde kalır | Güvenlik notları ve belgelenmiş elle güncelleme yolu | **Tasarım gereği otomatik güncelleme ve bildirim yoktur** |
| T73 | T | Ayarlar korumayı zayıflatacak biçimde değiştirilir | Güvenlik ayarları doğrulamalı saklanır; doğrulanmazsa yakalama kapalı kalır | Aynı kullanıcının zararlı yazılımı arayüzü yine kullanabilir |

## 6. Aynı kullanıcıyla çalışan zararlı yazılım

Uygulama buna karşı tam koruma sağlayamaz. Böyle bir süreç:

- genel panoyu uygulamayla aynı anda kendisi okuyabilir,
- izin verilmişse ekranı veya tuşları yakalayabilir,
- geçici sürükleme dosyalarını okuyabilir, depoyu silebilir veya eski hâline döndürebilir,
- uygulamanın arayüzünü taklit edebilir.

Sandbox, Hardened Runtime ve keychain erişim denetimi, anahtarı okumayı ve kod enjeksiyonunu zorlaştırır; imkânsız kılmaz.

## 7. İzinler ve entitlement'lar

| Öğe | Amaç | Varsayılan |
|---|---|---|
| App Sandbox, Hardened Runtime | Yalıtım | Her zaman açık |
| Pano erişimi (sistem gizlilik ayarı) | Yakalama | Sistem zorunlu kılıyorsa, kullanıcı yakalamayı açınca istenir |
| Kullanıcının seçtiği dosyalar, app-scoped bookmark | Ekran görüntüsü klasörü, dışa aktarma | Yalnızca kullanıcı seçince |
| Keychain kaydı (dosya tabanlı, entitlement yok) | Ana anahtar | Açık |
| Erişilebilirlik / olay gönderme | Yok | İstenmez |
| Ağ | Yok | Asla |

## 8. 2. aşamada ölçülenler

macOS 27.3.1, Apple silicon, tek Mac. Deneme yapay veri kullandı, kullanıcının panosunu okumadı.

| Konu | Sonuç |
|---|---|
| Profilsiz data protection keychain | Geliştirici ve ad hoc imzanın ikisinde de reddedildi, `-34018` |
| İki derleme arasında dosya tabanlı keychain | Geliştirici imzası: okunuyor. Ad hoc imza: soru kapalıyken `-25293` ile reddedildi |
| Sandbox'ta, iki ad hoc derleme arasında Secure Enclave anahtarı | Entitlement olmadan çalışıyor |
| Geliştirici imzasından ad hoc imzaya geçiş | macOS var olan container'ı açmadan önce kullanıcıya sordu |
| XPC eş şartı | Yanlış kimlik reddedildi. Her bağlantıya ayrı konmalı: `NSXPCListener.service()` üzerinde çöküyor |
| Doğru (accurate) OCR | Yeniden başlatmadan sonra düz araçta, sandbox'lı uygulamada ve serviste yapay kart numarasını ve Türkçe metni hatasız okudu; ısındıktan sonra yaklaşık 45 ms. **Yeni bir uygulama kimliğinin ilk kullanımı** sistemde bir dakikayı aşabilen model derlemesi başlatıyor; bitene kadar OCR hata veriyor veya takılıyor. Yalnızca CPU modu bunu önlemedi. Bu sürede görsel saklanmamalı |
| Hızlı (fast) OCR | Yaklaşık 14 ms; yapay kart numarasını okuyor, Türkçe harfleri yanlış okuyor |
| Yeni uygulamanın pano erişimi | "Her zaman izinli" bildirildi; sahte metin izin sorulmadan okundu |
| Başka uygulamaya yapıştırma izni | İstek `false` döndü, sistem penceresi bulunmadı, metin yapışmadı. Elle izin verildikten sonrası denenmedi |
| Klasör bookmark'ı | Erişim yeniden açılışta korundu |
| Tam ekran uygulama üstünde panel | Tam ekran alanda, durum çubuğu katmanında yer aldı |
| Yakalamadan çıkarma | Panel ekrandaydı ama tek bir yakalama aracının görüntülerinde yoktu; başka araç denenmedi |
| Global kısayol, güvenli giriş bayrağı, concealed işareti | Sandbox altında çalışıyor |

Açık kalanlar: elle izinden sonra yapıştırma, başka araçlarla yakalamadan çıkarma.

## 9. Şimdiye kadar yapılanlar

| Tehdit | Yapılan | Denetleyen |
|---|---|---|
| T01, T02 | İşaretler ve yok sayılan uygulamalar içerik okunmadan denetlenir. Son bakıştan beri öne gelen her uygulama sayılır, yok sayılan uygulamanın yardımcıları da o uygulama sayılır | Özel panoyla birim testleri |
| T03, T04, T05 | Okumadan sonra değişim sayacı karşılaştırılır; güvenli girişte, duraklatmada veya başka cihazda yapılan kopyalar sonradan da alınmaz | Birim testleri |
| T06 | Tür başına sınır, en çok 20 bekleyen kopya ve 100 MB. 20 megapiksellik görsel, görseli de üreten bir test sürecinde 0,33 sn ve yaklaşık 690 MB tuttu | Birim testleri, tek ölçüm |
| T07 | Yalnızca uygulamanın kendi koyduğu türler okunur. macOS, RTF'den ürettiği düz metni de sunar ve onu istemek RTF'yi uygulamanın içinde ayrıştırırdı. Servis beş görsel biçimi kabul eder, çözmeden önce piksel sayısına bakar, RTF ve HTML'yi sistem ayrıştırıcısı yerine küçük Swift okuyucularla okur | Bozuk dosyalarla birim testleri, gerçek servisle öz denetim |
| T08 | Kullanıcı ilk ekranda karar verene kadar her şey kapalı | Birim testleri |
| T10, T12 | Yedi veri türü ve kullanıcı kuralları; yabancı rakamlar, görünmez karakterler ve yüzde işaretleri numarayı gizleyemez; kullanıcı kuralı 250 ms sonra durur ve o zaman hiçbir şey saklanmaz | Birim testleri |
| T12 (arama) | Aramalar arayüzün dışında çalışır. Düzenli ifade en fazla 500 karakterdir, bütün kayıtlar için 1 saniyesi vardır ve yeni sorgu eskisini iptal eder. Arama dizini yalnızca bellektedir, kayıt silinince baştan kurulur | Zararlı desenlerle birim testleri |
| T11 | Görseller ancak metin tanıma bir kez çalıştıktan sonra saklanır, her hata "saklanmadı" demektir | Birim testleri, gerçek tanımayla öz denetim |
| T13, T14 | Yalnızca denetlenen düz metin ilerler; bildirim türü söyler, log söylemez | Birim testleri |
| T73 | Ayarlar şifreli. Bozulursa yakalama kapalı kalır. Dosyayı silmek yalnızca her şeyi kapatır. Eski bir ayar dosyasının geri konması fark **edilmez** | Birim testleri |
| T20 | İki uçta da kod imzası şartı, her bağlantıya ayrı | Birim testleri, gerçek servisle öz denetim |
| T21, T22 | İletilerde boyut sınırı, sürüm denetimi, süre sınırı ve iptal; servis olayları kapıdan geçer | Birim testleri |
| T30, T31, T32 | Tek bir klasörden, salt okuma izniyle, yalnızca macOS'in ekran görüntüsü işaretini taşıyan yeni dosyalar okunur. Her dosya bağlantı izlenmeden bir kez açılır; tür, sahip, tarih ve boyut açık dosya üzerinde denetlenir, okunurken değişen dosya sonra yeniden denenir. Aynı kullanıcının her programı bu işareti koyabilir, bu yüzden içerik kopyalanan görselle aynı denetimden geçer. Önceki 15 saniyede yok sayılan bir uygulama öndeyse görüntü alınmaz | Bağlantı, boru ve dev dosyalarla birim testleri; çalışan uygulamada bir gerçek ekran görüntüsü |
| İşaretlenen görseller | Sonuç yeni pikseller olarak çizilir, kapatılan ve kesilen yerler içinde yoktur. Metin tanıma ve hassas veri denetiminden yeniden geçer. Orijinal, kullanıcı silene kadar arşivde kalır; düzenleyici bunu yazar | Birim testleri, öz denetim |
| T40, T41 | Her seferinde yeni nonce ile AES-GCM, amaca göre ayrı anahtar, yer bilgisi doğrulanır. Veritabanı ve görsel dosyaları yalnızca şifreli veri, rastgele kimlik ve boyut içerir. Yeri değiştirilmiş, bozuk ve yabancı veri reddedilir | Her dosyada düz metin arayan birim testleri |
| T42, T43 | Anahtar Secure Enclave ile sarılı; kayıp veya bozuk anahtarın yerine yenisi konmaz | Birim testleri, gerçek keychain ile öz denetim |
| T44 | "Her Şeyi Sil" önce anahtarı, sonra dosyaları yok eder. Silinen veritabanı satırlarının üzerine yazılır (`secure_delete`); görsel dosyaları yalnızca silinir, SSD'de kalabilecek izleri şifrelidir | Birim testleri, öz denetim |
| T46 | Çözülmedi: metinlerin başı (her biri 20.000 karakter), adlar, notlar ve etiketler uygulama çalışırken bellekte durur, çünkü listeler ve arama bunlara muhtaç | Yok |
| T50 | Uygulamanın yaptığı kopyalar kendi işaretini taşır, bu yüzden yeniden saklanmaz ve bu Mac'te kalır (`currentHostOnly`). Sürüklenen içerik, sürükleme başlarken sürükleme panosuna konur (çok uzun metinler yalnızca başka uygulama isteyince) ve kimse almazsa oradan silinir. Sürüklerken ve bıraktıktan sonra, bir sonraki sürüklemeye kadar diğer uygulamalar onu orada okuyabilir. Klasöre bırakılan görseli uygulama oraya şifresiz yazar; var olan dosyanın yerine asla yazmaz. macOS'in veya diğer uygulamanın ne sakladığı ölçülmedi | Öz denetim |
| T54 | Raflar ve Kitaplık, macOS'ten yakalamaların dışında tutulmayı ister. Raflar açık oldukları halde bir yakalama aracının tam ekran görüntüsünde yer almadılar. Ayarlar ve olay günlüğü bunun dışında değildir | Tek ölçüm |
| T53 | Dışa aktarma yalnızca kullanıcı bir klasör seçince olur ve o pencere dosyaların şifreli olmadığını söyler. Dosya adları temizlenir, var olan dosyanın üzerine asla yazılmaz | Birim testleri, öz denetim |
| T45 | Geçici dosya yok: sürüklenen içerik bellekten verilir veya doğrudan kullanıcının seçtiği klasöre yazılır. Pencereler geri yüklenebilir değil, bu yüzden macOS pencere durumu saklamaz | Öz denetim, uygulamanın yazabildiği her dosyada uydurma metinleri UTF-8 ve UTF-16 olarak arar |
| T51, T52 | Yok: uygulama hiç yapıştırmaz ve bunun için izin istemez | Yetkilerin paket denetimi |
| T55 | İsteğe bağlı kilit (Touch ID veya oturum parolası), varsayılan kapalı. 5 dakika kullanılmayınca, ekran kilitlenince veya uyuyunca kilitler. Kapatmak da aynı kanıtı ister. Yakalama sürer. Ayar dosyasını silebilen kilidi de kaldırır. Ayarlar penceresi kilitli değildir | Birim testleri, uydurma yanıtla öz denetim. Gerçek macOS penceresini bir insan denedi |
| T56 | Yok: bağlantılar yalnızca kopyalanır, uygulama hiçbirini açmaz | Kaynak araması |
| T61 | Alanlar kademeli boyut, tür ve nedendir. Kopyanın geldiği uygulama ve hassas verinin türü loglanmaz | Birim testleri |
| T62 | Her işlem için üç sonuç olayı | Birim testleri |
| T60, T63 | Kapalı sözlük, `0600` dosyalar, boyut ve yaş sınırı | Birim testleri |
| T71 | Ağ entitlement'ı yok; kaynak ve paket denetimi | `scripts/lint.sh`, `scripts/verify-bundle.sh` ve onun testi |

Ayrıştırma servisi, anahtarı okuyan kod olmadan derlenir. `scripts/verify-bundle.sh` bunu denetler.
