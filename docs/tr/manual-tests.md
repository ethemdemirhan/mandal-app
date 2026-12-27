# Elle denemeler

[English](../manual-tests.md) · **Türkçe**

Gerisini `scripts/test.sh` dener. Bunlar bir insan veya gerçek donanım ister. Yalnızca uydurma veri kullan. `--trial --samples`, Debug derlemesini kendi arşivi ve panosuyla açar.

| Deneme | Beklenen | Son sonuç |
|---|---|---|
| Kilidi aç, sonra rafları aç | macOS Touch ID veya parola ister. Vazgeçince hiçbir şey görünmez | Yapılmadı |
| Kitaplık açıkken ekranı kilitle | Kitaplık gizlenir ve yeniden sorar | Yapılmadı |
| Oturum açınca başlat: aç, oturumu kapatıp aç | Uygulama menü çubuğunda | Yapılmadı |
| Metin kartını bir düzenleyiciye, görseli Finder'a bırak | İçerik gelir | Yapılmadı |
| Yeni klasör, ad değiştirme, etiket, kalıcı silme, dışa aktarma | Her pencere açıkça sorar, vazgeçmek bir şey değiştirmez | Yapılmadı |
| VoiceOver: rafları aç, gezin, oku, kopyala | Her kartın ve düğmenin adı var | Yapılmadı |
| Tam ekran uygulama üstünde ve ikinci ekranda raflar | İmlecin olduğu yerde açılır | Yapılmadı |
| Ekran görüntüsü klasörünü seç, çık, aç, görüntü al | Saklanır | Yeniden açmadan: çalışıyor, 2026-12-27 |
| Düzenleyicinin her aracı, kırpma, ⌘Z, kaydetme, kaydetmeden kapatma | Yeni görselde işaretler var, orijinal duruyor | Çalışıyor, 2026-12-27 |
| Raflar açıkken görüntülü görüşmede ekran paylaş | Karşı taraf rafları görmez | Yapılmadı |
