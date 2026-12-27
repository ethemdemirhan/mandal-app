# Güvenlik politikası

[English](../../SECURITY.md) · **Türkçe**

## Sorun bildirme

Lütfen herkese açık bir kayıt açma. Projenin GitHub sayfasında **Security → Report a vulnerability** yolunu kullan. Gerçek pano içeriği, anahtar veya numara gönderme.

Yardımcı olur: saldırganın ne yapabileceği, uydurma veriyle adımlar, uygulamanın ve macOS'in sürümü, olay günlüğündeki trace ID.

Küçük bir proje olduğu için yanıt süresi sözü yok. Ayrıntıları yayımlamadan önce düzeltme için zaman tanı.

## Desteklenen sürümler

Yalnızca en yeni sürüm düzeltme alır. Uygulamanın ağ erişimi olmadığı için güncelleme arayamaz. GitHub'daki sürümleri izle.

## Özellikle önemli

- Denetimi açık olduğu hâlde saklanan hassas veri
- Logda veya şifresiz dosyada pano içeriği, ad veya arama
- Uygulamaya ya da servisine yabancı kod çalıştıran veya sandbox'tan çıkaran içerik
- Herhangi bir ağ bağlantısı
- Uygulamanın arayüzünde kilidi aşmanın bir yolu

Bilinen sınırlar [tehdit modelinde](threat-model.md) ve [güvenlik incelemesinde](security-review.md).
