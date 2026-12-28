<div align="center">

<img src="docs/images/icon.png" width="128" alt="Uygulama ikonu: gözleri olan, kâğıt tutan ahşap çamaşır mandalı">

# Mandal

**My Archive, Neatly Displayed And Locked**

macOS için, kopyaladıklarını şifreleyen ve asla internete bağlanmayan pano yöneticisi.
Bir şey kopyala, sana gerekene kadar ipte asılı dursun.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
[![Lisans: MIT](https://img.shields.io/badge/lisans-MIT-blue)](LICENSE)

[English](README.md) · **Türkçe**

<img src="docs/images/shelves-tr.png" width="820" alt="Raflar: görseller, metinler ve bağlantılar üç çamaşır ipinde ahşap mandallarla asılı">

</div>

## Önce güvenlik

Parolalar, kart numaraları ve özel mesajlar hep panodan geçer. Mandal bunun üzerine kuruldu:

| | |
|---|---|
| 🔐 **Mac'inde şifreli** | Metinler, görseller, küçük resimler ve adlar AES-GCM ile şifrelenir. Anahtarı, varsa Mac'inin Secure Enclave'i sarar. |
| 📡 **Ağ yok, bunu macOS uygular** | Mandal'ın ağ izni yoktur, bu yüzden kopyaladıklarını hiçbir yere gönderemez. Hesap, kullanım verisi toplama ve güncelleme denetimi de yoktur. |
| 🙈 **Gizli bilgiler saklanmaz** | Kart numarası, IBAN, TC kimlik numarası, oturum anahtarı, özel anahtar, API anahtarı, gizli bilgi içeren bağlantı ve kendi kuralların, bir şey saklanmadan önce denetlenir. Parola yöneticilerinden gelen ve gizli işaretli kopyalar atlanır. |
| 🧱 **Görseller ayrı bir süreçte açılır** | Bu sürecin yetkisi uygulamadan da azdır: ağ yok, dosyalarına erişim yok. Zararlı bir görsel onu ele geçirse bile orada kapalı kalır. |
| ✋ **Sen açana kadar kapalı** | Metin, bağlantı ve görsellerin saklanıp saklanmayacağını sen seçersin. İsteğe bağlı kilit, bir şey göstermeden önce Touch ID veya parolanı ister. |
| 🕶️ **Günlükte verilerin yoktur** | Kopyalanan içerik, aramalar, dosya adları ve yollar hiçbir zaman günlüğe yazılmaz. Günlük Mac'inden çıkmaz. |

Sözümüze güvenmek zorunda değilsin. Şu komutlar kurulu uygulamanın bütün izinlerini gösterir, aralarında ağ izni yoktur:

```sh
codesign -d --entitlements - /Applications/Mandal.app
codesign -d --entitlements - /Applications/Mandal.app/Contents/XPCServices/ParserService.xpc
```

**Yapamadıkları:** Hiçbir denetim kusursuz değildir, örneğin bulanık bir görseldeki numara kaçabilir. Senin hesabında çalışan başka bir program panoyu yine de kendisi okuyabilir.

[Tehdit modeli](docs/tr/threat-model.md) 41 tehdidi, her birine karşı ne yapıldığını ve kalan riskleri listeler. Bağımsız bir denetim yapılmadı. Bir sorun bulursan lütfen [gizli olarak bildir](docs/tr/SECURITY.md).

## Ne yapar

| | |
|---|---|
| **Raflar** | Görseller, metinler ve bağlantılar üç ipte. Ara, önizle, sabitle, yerini değiştir veya birden çok kartı birlikte başka uygulamaya sürükle. |
| **Kitaplık** | Klasör, etiket, ad, not, süzgeç, çöp kutusu ve dışa aktarma. |
| **Arama** | Yazım hatasını affeder, görsellerin içindeki yazıyı bulur, tam metin veya düzenli ifade de arar. |
| **Görseller** | Çiz, kapat, kırp. Orijinal kalır. |
| **Ekran görüntüleri** | Seçtiğin klasördeki yenileri saklar. |
| **Diller** | Türkçe ve İngilizce. |

## Kısayollar

| Tuş | İş |
|---|---|
| ⌃⌥V | Rafları aç veya kapat. Ayarlar'dan değişir |
| Yazmak | Ara |
| Ok tuşları, Enter | Kart seç ve kopyala. Sonra ⌘V ile yapıştır |
| Boşluk | Önizle |
| ⌘K veya sağ tık | Diğer her şey: sabitle, klasör, etiket, işaretle, sil |

Gerisi [kullanım kılavuzunda](docs/tr/user-guide.md).

## Kurulum

1. [Son sürümden](https://github.com/ethemdemirhan/mandal-app/releases/latest) `.dmg` dosyasını indir. macOS 14 veya sonrası için, Apple silicon ve Intel Mac'lere göre derlenir.
2. Dosyayı açıp Mandal'ı **Applications** klasörüne sürükle.
3. Mandal'ı aç. macOS uygulamayı doğrulayamadığını söyler, nedeni aşağıda.
4. Kaynağa güveniyorsan **Sistem Ayarları → Gizlilik ve Güvenlik** bölümünü aç, aşağı in ve Mandal'ın yanındaki **Yine de Aç** düğmesine bas.

Mandal'ın Dock'ta simgesi yoktur. Menü çubuğunda yaşar, ilk penceresi neyin saklanabileceğini sorar.

**Neden uyarı çıkıyor?** Apple yalnızca ücretli üyeliği olan geliştiricilerin uygulamalarını denetler, bu projenin üyeliği yok. Bu yüzden uygulama Apple onaylı (notarized) değil. İndirilen dosyaya güvenmek istemezsen uygulamayı kaynağından derleyebilirsin. İndirdiğin dosyayı yayımlanan sağlama toplamıyla karşılaştırmak için:

```sh
shasum -a 256 ~/Downloads/Mandal-*.dmg
```

### Kaynaktan derleme

Xcode gerekir. 27.3 sürümü kullanıldı; Xcode 26 da yetmeli ama denenmedi. Bağımlılık yoktur.

```sh
git clone https://github.com/ethemdemirhan/mandal-app.git
cd mandal-app
scripts/build.sh Release
open .build/Release/Mandal.app
```

Mandal elle yalnızca Apple silicon ve macOS 27'de denendi. macOS 14, 15, 26 ve Intel Mac'ler henüz elle denenmedi, geri bildirimini bekleriz.

### Güncelleme

Mandal güncellemeleri kendisi denetlemez. Yeni sürümler [sürümler sayfasında](https://github.com/ethemdemirhan/mandal-app/releases) yayımlanır, GitHub'da **Watch → Custom → Releases** seçersen sana bildirilir.

Saklanan kartlar, klasörler, etiketler ve ayarlar durur. ⌘Z ile geri alınabilecek adımlar ve kaydetmediğin görsel işaretlemeleri kaybolur.

- **İndirilen uygulama:** menü çubuğundaki simgesinden Mandal'dan çık, yeni `.dmg` dosyasını yukarıdaki gibi kur ve **Değiştir**'i seç.
- **Kaynaktan derlenen uygulama:** `mandal-app` klasöründe şunu çalıştır. Mandal'dan çıkar, yeni hâlini çeker, derler ve açar:

```sh
osascript -e 'quit app "Mandal"' &&
  git pull --ff-only &&
  scripts/build.sh Release &&
  open .build/Release/Mandal.app
```

Uygulamayı Applications klasörüne kopyaladıysan oradakini `.build/Release` içindeki yenisiyle değiştir. macOS bir kez, Terminal'in uygulamayı denetlemesine izin verip vermediğini, güncellemeden sonra da oturum açma parolanı sorabilir: [nedeni](docs/tr/user-guide.md#güncelleme).

## Belgeler

| Belge | İçerik |
|---|---|
| [Kullanım kılavuzu](docs/tr/user-guide.md) | Raflar, Kitaplık, ayarlar, güncelleme, kaldırma |
| [Gizlilik](docs/tr/privacy.md) | Ne, nerede, ne kadar süre saklanır |
| [Tehdit modeli](docs/tr/threat-model.md) | Neler ters gidebilir, ne yapıldı, kalan riskler |
| [Güvenlik incelemesi](docs/tr/security-review.md) | Neler denetlendi ve ölçüldü |
| [Mimari](docs/tr/architecture.md) | Süreçler ve modüller |
| [Loglama](docs/tr/logging.md) | Olaylar ve hata kodları |
| [Yayın](docs/tr/release.md) | Paketleme ve yayımlama |
| [Değişiklikler](docs/tr/CHANGELOG.md) | Sürümlerde ne değişti |

## Katkı

Hata bildirimleri ve pull request'ler memnuniyetle karşılanır. Önce [katkı rehberini](docs/tr/CONTRIBUTING.md) oku. Güvenlik sorunlarını [güvenlik politikasında](docs/tr/SECURITY.md) anlatıldığı gibi gizli bildir.

```sh
scripts/test.sh            # bütün denetimler
scripts/package.sh         # dist/ içinde disk görüntüsü ve sağlama toplamı
```

## Lisans

[MIT](LICENSE). Ayrıca bak: [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
