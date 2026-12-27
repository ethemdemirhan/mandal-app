# Kararlar

[English](../decisions.md) · **Türkçe**

| Karar | Neden |
|---|---|
| Ağ ve otomatik güncelleme yok | Kopyalanan içerik uygulama üzerinden çıkamamalı. Bedeli: yeni sürüme kullanıcı bakar |
| Otomatik yapıştırma yok | macOS bunun için geniş bir izin ister. Enter kopyalar, kullanıcı yapıştırır |
| Yalnızca düz metin | Denetlenen neyse o saklanır |
| Görsel ancak metin tanıma çalıştıktan sonra saklanır | Yoksa görsel denetlenemez |
| Görseller piksel olarak saklanır | Göstermek için uygulamada görsel çözücü gerekmez |
| Görsel, RTF ve HTML'yi ayrı bir servis okur | Zararlı dosya, anahtarı ve dosya erişimi olmayan bir süreçle karşılaşır |
| Dosya tabanlı keychain ve Secure Enclave | Data protection keychain ücretli üyelik ister |
| Arama dizini yalnızca bellekte | Saklanan dizin, içeriğin bir kopyası daha olurdu |
| Kilit yalnızca görüntülemeyi korur | Saklama sürmeli, bu yüzden anahtar bellekte kalır |
| Ekran görüntüsü klasörden alınır, macOS ayarına dokunulmaz | Sandbox daha fazlasına izin vermez |
| Hiç değişmeyen nötr kimlikler | Yeni bir ürün adı veri veya izin kaybettirmemeli |
