# 📶 WiFiDrop

**Kompyuter ↔ iPhone o'rtasida Wi-Fi orqali fayl, rasm, video va matn almashish.**
Kabel kerak emas, internet kerak emas. Faqat ikkala qurilma bitta Wi-Fi tarmog'ida bo'lsin.

Iliq, zamonaviy dizayn: ochiq va qorong'i rejim, terrakota rangli aksent.

## Nimalar bor

| Qism | Papka | Tavsif |
|---|---|---|
| 💻 Kompyuter dasturi | `desktop/` | Windows / macOS / Linux. Python'da yozilgan, qo'shimcha kutubxona talab qilmaydi |
| 📱 iPhone ilovasi | `ios/` | SwiftUI'da yozilgan native ilova (iOS 16+) |
| 🌐 Veb-ilova | `desktop/web/` | Ilova o'rnatmasdan Safari orqali ishlaydi |

### Imkoniyatlar
- 🖼️ iPhone'dan kompyuterga rasm va videolarni birdaniga yuborish (100 tagacha), HEIC → JPEG avtomatik
- 📁 Istalgan faylni ikki tomonga yuborish (kompyuterda sudrab tashlash ham bor)
- ⬇️ Kompyuterdagi fayllarni iPhone'ga yuklab olish, galereyaga yoki Fayllar ilovasiga saqlash
- 📝 Umumiy bufer: matn va havolalarni bir zumda almashish
- 🔒 4 xonali PIN bilan himoya
- 📷 QR kod orqali tezkor ulanish
- 📊 Yuborish jarayoni va tezligi ko'rinadi

---

## 💻 Kompyuterda ishga tushirish

### Variant A: tayyor dastur (tavsiya etiladi)
[**Releases**](../../releases) bo'limidan yuklab oling:
- Windows: `WiFiDrop-Windows.exe` faylini ikki marta bosing
- macOS: `WiFiDrop-macOS` (Terminal: `chmod +x WiFiDrop-macOS && ./WiFiDrop-macOS`)

> Windows birinchi marta "Firewall" ruxsatini so'rasa, **Private networks** ga ruxsat bering.

### Variant B: Python orqali
```bash
cd desktop
python wifidrop.py
```
Python 3.8+ kerak; boshqa hech narsa o'rnatish shart emas.

Ishga tushgach, brauzerda **kompyuter paneli** ochiladi: QR kod, manzil va PIN kod ko'rinadi.
Qabul qilingan fayllar `~/WiFiDrop` papkasiga tushadi.

Parametrlar:
```bash
python wifidrop.py --port 8765 --folder "D:/Telefon" --pin 1234
```

---

## 📱 iPhone'da ishlatish

### Variant 1: Safari orqali (darhol, o'rnatmasdan)
1. iPhone kamerasi bilan kompyuter ekranidagi QR kodni skanerlang
2. PIN kodni kiriting
3. Ulashish (⬆️) tugmasi → **"Bosh ekranga qo'shish"**: ilova kabi ikonka paydo bo'ladi

### Variant 2: Native iOS ilova (`ios/` papka)
Mac va Xcode kerak:
```bash
brew install xcodegen
cd ios
xcodegen generate
open WiFiDrop.xcodeproj
```
Xcode'da **Signing & Capabilities** → o'z Apple ID'ingizni tanlang → iPhone'ni ulab ▶️ Run bosing.

Mac bo'lmasa, [Releases](../../releases) dagi `WiFiDrop-iOS-unsigned.ipa` faylini
**Sideloadly** yoki **AltStore** orqali o'z Apple ID'ingiz bilan o'rnatishingiz mumkin.

---

## Muammolar bo'lsa
- **Ulanmayapti:** iPhone va kompyuter bitta Wi-Fi'da ekanini tekshiring. Mehmon (guest) Wi-Fi tarmoqlari ko'pincha qurilmalarni bir-biridan ajratib qo'yadi.
- **Windows:** Firewall'da Python yoki WiFiDrop.exe'ga ruxsat bering.
- **iOS ilova:** birinchi ochilganda "Lokal tarmoq" ruxsatini bering (Sozlamalar → WiFiDrop → Local Network).

## Xavfsizlik
Ma'lumotlar faqat sizning lokal tarmog'ingizda uzatiladi, internetga chiqmaydi. Har safar yangi PIN yaratiladi.
Ulanish shifrlanmagan HTTP orqali ishlaydi, shuning uchun jamoat Wi-Fi tarmoqlarida maxfiy fayllar yubormang.

## Litsenziya
MIT. QR generator: [qrcode-generator](https://github.com/kazuhikoarase/qrcode-generator) (MIT, Kazuhiko Arase).
