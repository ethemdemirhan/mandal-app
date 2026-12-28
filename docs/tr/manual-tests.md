# Elle denemeler

[English](../manual-tests.md) · **Türkçe**

Bunları bir insanın denemesi gerekiyor. Gerisini `scripts/test.sh` kendisi dener. Hepsi yaklaşık 20 dakika sürer. Sırayla gitmen gerekmez, ama önce **Hazırlık** bölümünü yap.

Denerken gerçek parola, kart numarası veya özel bilgi kopyalama. "deneme bir" gibi uydurma yazılar kullan.

## Kalan testler

En son sürümle (0.1.1) bunlar kaldı. Yaptıkça işaretle, sorun varsa altına yaz.

- [ ] **Raflar ekranı kaplıyor mu?** Rafları aç, sonra boş bir yere tıkla. Raflar kapanmalı.
- [ ] **Tam ekran raflardan sürükleme.** Aşağıda 4. deneme. Kart kendi rafından çıkınca raflar soluklaşmalı ve kart arkadaki masaüstüne veya belgeye bırakılabilmeli.
- [ ] **VoiceOver** (isteğe bağlı). Aşağıda 9. deneme.
- [ ] **Ekran paylaşımı.** Aşağıda 8. deneme.

## Hazırlık

1. Finder'da proje klasörünün içindeki `dist` klasörünü aç, `.dmg` dosyasına çift tıkla.
2. Açılan pencerede uygulamayı **Applications** klasörüne sürükle.
3. Uygulamalar klasöründen uygulamayı aç. macOS bir şey sorarsa oku ve kabul ediyorsan izin ver.
4. İlk açılışta "Neyin saklanacağını seç" penceresi gelir. Üç anahtarı da aç, **Bitti**'ye bas.
5. Uygulamanın Dock'ta simgesi yoktur. Ekranın sağ üstünde, saatin olduğu çubukta küçük bir **pano simgesi** belirir. Her şeye oradan ulaşırsın. Aşağıda buna "pano simgesi" diyorum.
6. Uygulama İngilizce açıldıysa: pano simgesi > **Settings…** > **General** > **Language** > Türkçe.
7. TextEdit'e "deneme bir", "deneme iki" yaz. Her birini seçip ⌘C ile kopyala. Bir de herhangi bir görseli açıp kopyala.

**Sık gereken üç hareket**

| Ne | Nasıl |
|---|---|
| Rafları açmak | Klavyede **Control (⌃) + Option (⌥) + V** tuşlarına birlikte bas. Ya da pano simgesi > **Rafları Aç**. Ekranın üstünden bir pencere iner, kopyaladıkların kart olarak görünür |
| Rafları kapatmak | **Esc** tuşu veya aynı tuşlara yeniden basmak |
| Kitaplık'ı açmak | Pano simgesi > **Kitaplık…** |

Raflarda "deneme bir" kartını görüyorsan hazırsın.

## 1. Kilit (Touch ID)

1. Pano simgesi > **Ayarlar…** > **Gizlilik** sekmesi.
2. En üstteki **Saklananları göstermeden önce Touch ID veya parola iste** anahtarını aç. macOS parmak izi veya parola ister, onayla.
3. Mac'in ekranını kilitle: **Control + Command + Q**. Sonra parolanla geri gir.
4. Rafları aç (⌃⌥V).

- [x] Kartlar görünmeden önce macOS parmak izi veya parola istedi.
- [x] **Vazgeç** deyince hiçbir kart görünmedi.
- [x] Yeniden açıp onaylayınca kartlar geldi.

## 2. Ekran kilitlenince Kitaplık gizleniyor mu?

Önce 1. denemeyi yap, kilit açık kalsın.

1. Kitaplık'ı aç ve açık bırak.
2. **Control + Command + Q** ile ekranı kilitle, sonra geri gir.

- [x] Kitaplık penceresi artık görünmüyor.
- [x] Yeniden açmak isteyince parmak izi veya parola istiyor.

Bitince kilidi istersen aynı anahtardan kapat. Kapatırken de parmak izi ister, bu doğru.

## 3. Mac açılınca kendiliğinden başlıyor mu?

1. Pano simgesi > **Ayarlar…** > **Genel** > **Oturum açınca başlat** anahtarını aç. Bir uyarı çıkarsa yazdığı yerden izin ver.
2. Açık işlerini kaydet. Sol üstteki elma menüsü > **Oturumu Kapat**, sonra yeniden gir.

- [ ] Hiçbir şeye basmadan pano simgesi sağ üstte göründü.
- [ ] Rafları açınca eski kartların duruyor.

## 4. Kartı başka yere sürüklemek

1. TextEdit'te boş bir belge aç, ekranın alt yarısına koy.
2. Rafları aç. "deneme bir" kartına basılı tut, bırakmadan belgenin içine sürükle, orada bırak.
3. Rafları yeniden aç. Bu kez bir görsel kartını masaüstüne sürükleyip bırak.

- [x] Yazı belgeye geldi.
- [x] Görsel masaüstünde bir dosya oldu ve açılıyor.

## 5. Klasör, etiket, silme, dışa aktarma

Kitaplık'ı aç.

1. Soldaki **Yeni Klasör…**'e bas, ad olarak "Deneme" yaz, kaydet.
2. Bir karta sağ tıkla > **Klasöre Taşı** > Deneme.
3. Aynı karta sağ tıkla > **Etiketler** > **Yeni Etiket…**, "önemli" yaz.
4. Bir karta sağ tıkla > **Dışa Aktar…**, bir klasör seç.
5. "deneme iki" kartına sağ tıkla > **Sil**. Solda **Çöp Kutusu**'na gir, karta sağ tıkla > **Kalıcı Olarak Sil…**

- [x] Klasör ve etiket solda göründü, kart içlerinde.
- [x] Dışa aktarılan dosya seçtiğin klasörde ve açılıyor.
- [x] Kalıcı silmeden önce emin misin diye sordu. **Vazgeç** deyince kart yerinde kaldı.
- [x] Onaylayınca kart gitti.

## 6. Ekran görüntüsü klasörü

1. Pano simgesi > **Ayarlar…** > **Yakalama** > **Klasör Seç…**. macOS'in ekran görüntülerini koyduğu klasörü seç. Değiştirmediysen bu Masaüstü'dür.
2. Pano simgesi > en alttaki **… Uygulamasından Çık**. Uygulamayı Uygulamalar klasöründen yeniden aç.
3. **Command + Shift + 3** ile ekran görüntüsü al. Yaklaşık 15 saniye bekle, rafları aç.

- [x] Ekran görüntüsü **Görseller** rafında.
- [x] Dosya kendi klasöründe de duruyor.

Gelmediyse pano simgesine tıkla, menüde son kopyanın neden saklanmadığı yazar. Ekranda kart numarası gibi bir şey varsa saklanmaması doğrudur.

## 7. Tam ekran ve ikinci ekran

1. Herhangi bir uygulamayı tam ekran yap (yeşil düğme). ⌃⌥V'ye bas.
2. İkinci ekranın varsa imleci oraya götür, ⌃⌥V'ye bas.

- [x] Raflar tam ekran uygulamanın üstünde açıldı.
- [x] İkinci ekranda, imlecin olduğu yerde açıldı. (İkinci ekranın yoksa atla.)

## 8. Ekran paylaşımı

1. Bir görüntülü görüşmede ekranını paylaş ve karşıdakinden ne gördüğünü söylemesini iste.
2. Rafları aç.

- [ ] Sen rafları görüyorsun, karşıdaki görmüyor.

## 9. VoiceOver (isteğe bağlı)

VoiceOver, ekranı sesli okuyan macOS özelliğidir.

1. **Command + F5** ile aç. Touch ID'li klavyede Command'e basılı tutup Touch ID düğmesine üç kez bas.
2. Ayarlar > **Genel** > **Kısayol**'dan ⌃⌥ içermeyen bir kısayol seç, çünkü VoiceOver bu iki tuşu kendisi kullanır.
3. Rafları aç, ok tuşlarıyla gezin, sonra fareyi kartların üzerinde gezdir. Enter ile kopyala. Aynı tuşlarla VoiceOver'ı kapat.

Beklenen: kartın türünü ve üstündeki yazıyı okur, örneğin "Metin, deneme bir". Görselde "Görsel" der, varsa adını veya içindeki yazıyı da okur. Fareyle okumuyorsa VoiceOver İzlencesi > Navigasyon bölümünde farenin VoiceOver imlecini hareket ettirmesi kapalıdır.

- [ ] Ok tuşlarıyla geçtiğin her kartı okudu.
- [ ] Fareyle üzerine geldiğin kartı okudu.

## Bir şey ters giderse

Deneme numarasını ve ne gördüğünü yaz, örneğin "4: görsel masaüstüne gelmedi". Hata penceresi çıktıysa yazısını da ekle.

## Daha önce denenenler

| Deneme | Sonuç |
|---|---|
| Ekran görüntüsü klasörü, uygulamayı yeniden açmadan | Çalışıyor, 2026-12-27 |
| Görsel düzenleyicinin her aracı, kırpma, ⌘Z, kaydetme, kaydetmeden kapatma | Çalışıyor, 2026-12-27 |
| 1, 2, 4, 5, 7 | Çalışıyor, 2026-12-27, gerçek bir kullanıcı denedi |
| 6. Ekran görüntüsü klasörü | Çalışıyor, 2026-12-28, uygulamayı kapatıp açtıktan sonra da |
| Eski sürümün üstüne kurma | Çalışıyor, 2026-12-27, eski kartlar durdu |
| 3. Oturum açınca başlama | Çalışıyor, 2026-12-28 |
| Kilit açıkken Kitaplık öne geliyor, Ayarlar'daki anahtarlar mavi | Çalışıyor, 2026-12-28 |
| 8 | Henüz yapılmadı |

## Bu denemelerde bulunan hatalar

| Hata | Durum |
|---|---|
| Hazırlık: ilk pencere öne gelmedi. macOS onu Stage Manager'da kenara koyuyordu | Düzeltildi, ekranda denendi |
| 1: Touch ID onayından sonra raflar açılıp hemen kapanıyordu | Düzeltildi, gerçek Touch ID ile denendi |
| 2: kilit açıkken Kitaplık başka uygulamanın arkasında açılıyordu | Düzeltildi, `--accessory --front` ile ölçüldü. Gerçek Touch ID ile denendi |
| Ayarlar'daki açık anahtarlar tıklanana kadar kapalı gibi gri duruyordu | Düzeltildi, aynı sebep: uygulama etkin olmuyordu |
| 9: VoiceOver kartları okumuyordu. Farenin altında kartı bulamıyor, ok tuşlarıyla geçilen kartı da öğrenmiyordu | Düzeltildi. Farenin altındaki kart erişilebilirlik arayüzüyle ölçüldü, sesli deneme kullanıcıda |
