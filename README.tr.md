# Mandal

<img src="docs/images/icon.png" width="128" alt="Uygulama ikonu: gözleri olan, kâğıt tutan ahşap çamaşır mandalı">

**My Archive, Neatly Displayed And Locked** · [English](README.md) · **Türkçe**

Hiçbir ağa bağlanmayan bir macOS pano yöneticisi. Kopyaladığın metinleri, bağlantıları ve görselleri Mac'inde şifreli saklar ve ekranın üstündeki raflara asar.

> İlk sürüm, şimdilik tek bir Mac'te denendi. Bağımsız bir güvenlik denetimi yapılmadı.

## Ne yapar

- **Raflar:** ⌃⌥V'ye bas, yazarak ara, Enter ile kopyala. Sonra istediğin yere ⌘V ile yapıştır.
- **Kitaplık:** klasör, etiket, ad, not, süzgeç, çöp kutusu ve dışa aktarma.
- **Arama:** yazım hatasını affeder, görsellerin içindeki yazıyı bulur, tam metin veya düzenli ifade de arar.
- **Görseller:** çiz, kapat, kırp. Orijinal kalır.
- **Ekran görüntüleri:** seçtiğin klasördeki yenileri saklar.
- Türkçe ve İngilizce.

## Neyi saklamaz

Sen açana kadar her şey kapalıdır. Uygulama bir şeyi saklamadan önce kart numarası, IBAN, TC kimlik numarası, oturum anahtarı, özel anahtar, API anahtarı, gizli bilgi içeren bağlantı ve kendi kurallarını arar. Eşleşen saklanmaz. Parola yöneticilerinden gelen ve gizli işaretli kopyalar da atlanır.

Hiçbir denetim kusursuz değildir. Bulanık bir görseldeki numara kaçabilir.

## Koruma ve sınırları

- İçerik AES-GCM ile şifrelenir. Anahtarı, varsa Mac'inin Secure Enclave'i sarar.
- Uygulama macOS sandbox'ında, ağ kullanma hakkı olmadan çalışır. Görseller ve biçimli metinler daha da az hakkı olan ayrı bir süreçte okunur.
- İsteğe bağlı kilit, bir şey göstermeden önce Touch ID veya parolanı ister.
- Senin hesabında çalışan başka bir program panoyu yine de kendisi okuyabilir. Bu uygulama bunu önleyemez.

Devamı: [kullanım kılavuzu](docs/tr/user-guide.md) · [gizlilik](docs/tr/privacy.md) · [tehdit modeli](docs/tr/threat-model.md) · [güvenlik incelemesi](docs/tr/security-review.md)

## Gerekenler

macOS 14 veya yenisi. Yalnızca Apple silicon ve macOS 27'de denendi.

## Kurulum

Disk görüntüsünü [Releases sayfasından](https://github.com/ethemdemirhan/mandal-app/releases) indir ve [kullanım kılavuzunu](docs/tr/user-guide.md#kurulum) izle. Uygulama Apple tarafından onaylanmadığı için macOS ilk açılışta durdurur.

## Kaynaktan derleme

```sh
git clone https://github.com/ethemdemirhan/mandal-app.git
cd mandal-app
scripts/build.sh Release
open .build/Release/Mandal.app
```

Xcode 27.3 ile derlendi. Xcode 26 da yetmeli ama denenmedi. Bağımlılık yoktur.

Geliştirme için:

```sh
scripts/test.sh            # bütün denetimler
scripts/package.sh         # dist/ içinde disk görüntüsü ve sağlama toplamı
```

## Güncelleme

Yeni sürümler [Releases sayfasında](https://github.com/ethemdemirhan/mandal-app/releases) yayımlanır. Haber almak için GitHub'da **Watch > Custom > Releases** seç. Uygulama hiçbir ağa bağlanmaz, bu yüzden güncellemeyi kendisi aramaz.

Önce menü çubuğundaki simgesinden uygulamadan çık. Saklanan kartlar, klasörler, etiketler ve ayarlar durur. ⌘Z ile geri alınabilecek adımlar ve kaydetmediğin görsel işaretlemeleri kaybolur. macOS sonrasında oturum açma parolanı sorabilir: [nedeni](docs/tr/user-guide.md#güncelleme).

**Disk görüntüsü:** uygulamadan çık, yeni görüntüyü aç, uygulamayı Uygulamalar klasörüne sürükle ve **Değiştir**'i seç. macOS durdurursa [ilk kurulumdaki](docs/tr/user-guide.md#kurulum) gibi izin ver.

**Kaynaktan:** proje klasöründe şunu çalıştır. Uygulamadan çıkar, yeni hâlini çeker, derler ve açar. macOS bir kez, Terminal'in uygulamayı denetlemesine izin verip vermediğini sorabilir.

```sh
osascript -e 'quit app "Mandal"' &&
  git pull --ff-only &&
  scripts/build.sh Release &&
  open .build/Release/Mandal.app
```

Uygulamayı Uygulamalar klasörüne kopyaladıysan oradakini `.build/Release` içindeki yenisiyle değiştir.

[Mimari](docs/tr/architecture.md) · [Katkı](docs/tr/CONTRIBUTING.md) · [Değişiklikler](docs/tr/CHANGELOG.md) · [MIT Lisansı](LICENSE)
