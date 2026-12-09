# Masofaviy sinov: tartib va Telegram xabarlari

Bu fayl PROTOCOL.md 9-bo'limidagi masofaviy sinov uchun. Xabarlarni nusxa olib Telegram'ga
yuboring. `[...]` bilan yozilgan joylarni to'ldiring.

## 0. Tadqiqotchi uchun tartib

**Bir kun oldin**

1. Rollarni taqsimlang: **H1, W1, W2, W3** do'stlarga. **H2** ni beshinchi do'st oladi, yoki
   uni o'zingiz o'ynaysiz (unda siz *confederate* bo'lasiz: H2 vazifalari baholanmaydi va
   so'rovnoma to'ldirmaysiz). Kim qaysi rolda ekanini va og'zaki rozilik bergan sanasini faqat
   qog'ozga yozing. Bu ro'yxat git'ga ham, AI chatga ham tushmaydi.
2. **Sinov o'tkazib ko'ring.** O'z telefoningizda ikki hisob bilan butun jarayonni bir marta o'ting.
   Hisoblarga «Sinov A» va «Sinov B» deb nom bering, **rol kodi yozmang**. Keyin ularni o'chirib
   qo'yish uchun menga ayting.
3. Dr. Castro'dan bu kurs uchun etika ruxsati kerakmi, so'rang (protokol, 7-bo'lim).
4. «TerraJobs sinovi» degan Telegram guruh oching. **1-xabar** va `TerraJobs.apk` ni yuboring.

**Sinov kuni**

5. Boshlanish vaqtini yozib qo'ying, masalan `2026-12-10 15:00` (Toshkent vaqti). Undan oldin
   ochilgan hisoblar hisobga olinmaydi.
6. Har bir ishtirokchiga shaxsiy xabarda uning **rol kartasini** yuboring (2-xabar).
7. Guruhga **3-xabar**ni yuboring: sinov boshlandi.
8. Uchala ishchi «ro'yxatdan o'tdim» deb yozgach, hamyonlariga kredit qo'shing. Buning uchun
   menga «ishchilar ro'yxatdan o'tdi, boshlanish 15:00» deb yozing. Yoki kompyuterda
   `docs/usability-test/` papkasidan:
   ```bash
   tools/collect.sh credit "2026-12-10 15:00"
   ```
   Keyin guruhga **3b-xabar**ni yuboring.
9. **Yordam so'rashsa**, faqat shaxsiy xabarda javob bering va har birini darhol
   `data/help-log.txt` ga bir qatorda yozing: vaqt, rol, vazifa, nima so'radi va nima dedingiz.
   Masalan: `15:42 W1 T4 e'lonni topa olmadi; Ish topish bo'limini aytdim`.
   Kimdir 3 daqiqadan ko'p qotib qolsa, o'zingiz yozib yordam bering: u boshqalarni ham
   to'xtatib qo'yadi. Buni ham jurnalga yozing.
10. H2 ni o'zingiz o'ynasangiz, oddiy ish beruvchidek harakat qiling. W3 ga chatda ham,
    guruhda ham qayerni bosishni aytmang.
11. Hamma tugatgach, guruhga **3c-xabar**ni, har kimga shaxsiy **4-xabar**ni (so'rovnoma)
    yuboring.
12. Javoblarni `data/answers.txt` ga **ismsiz**, har birini `Rol: W1` qatoridan boshlab joylang.
13. Menga «sinov tugadi, boshlanish 15:00» deb yozing. Server ma'lumotlarini yig'ib, natija
    hisobotini men tayyorlayman.

---

## 1-xabar · guruhga, sinovdan oldin (APK bilan)

> Salom! TerraJobs ilovamni sinashga rozi bo'lganingiz uchun rahmat 🙏
>
> **Nima:** TerraJobs kunbay ish uchun ilova: ish beruvchi e'lon beradi, ishchi ariza beradi.
> Biz sizni emas, ilovani sinayapmiz. Biror joyda qiynalsangiz, bu ilovaning kamchiligi.
>
> **Qachon:** [sana], soat [vaqt]. Taxminan 40–60 daqiqa davom etadi. O'z telefoningizdan
> qatnashasiz, bir joyga yig'ilish shart emas.
>
> **Hozir:** biriktirilgan `TerraJobs.apk` ni o'rnating. Telefon «noma'lum manba»dan
> o'rnatishga ruxsat so'rasa, ruxsat bering. «Ilova o'rnatilmadi» chiqsa, menga yozing: eski
> telefonlar uchun boshqa fayl bor. **Ro'yxatdan hali o'tmang.**
>
> **Qanday ma'lumot saqlanadi:** ilovaga kiritgan telefon raqamingiz, emailingiz, e'lonlar, chat
> xabarlari, rasmlar va baholar. Ular men boshqaradigan serverda, Fransiyada saqlanadi va eng
> kechi **2027-yil 31-yanvarda o'chiriladi**. Natijalar SRC prezentatsiyasi va maqolada faqat
> umumlashtirilgan holda, ismsiz ko'rsatiladi.
>
> **Ism o'rniga kod:** ilovadagi «To'liq ism» maydoniga ismingizni emas, **rol kodingizni**
> yozasiz (masalan `W1`). Rolingizni shaxsiy xabarda yuboraman. Haqiqiy manzil yozmang.
> Rasmga yuz, hujjat yoki uy raqami tushmasin.
>
> **Pul:** haqiqiy pul ishlatilmaydi. Ishchilarga 100 000 so'm sinov krediti beraman.
> «To'ldirish» tugmasini bosmang.
>
> Istalgan payt to'xtashingiz mumkin. Shunda ma'lumotlaringizni o'chirib yuboraman.

---

## 2-xabar · har kimga shaxsiy: rol kartasi

Hammasi uchun boshlanishiga bir xil matn qo'shing:

> Sizning rolingiz: **[KOD]**. Qadamlarni tartib bilan bajaring. Har qadamdan keyin guruhga
> qisqa yozing (masalan «[KOD]: tayyor, T3»), chunki boshqalar sizni kutayotgan bo'lishi
> mumkin. Yo'l topa olmasangiz, guruhga emas, **menga shaxsiy yozing**.

### H1 · Ish beruvchi 1

> Siz uyingizni ko'chiryapsiz. Sizga 2 kunga 2 ta ishchi kerak.
>
> **T1. Ro'yxatdan o'ting.** Hisobingiz yo'qmi? Ro'yxatdan o'ting → **Ish beruvchi** → «To'liq
> ism»ga `H1` yozing, keyin telefon raqam, email, parol → **Hisob yaratish**. Emailingizga kelgan
> 6 xonali kodni kiriting → **Tasdiqlash**.
>
> **T3. E'lon bering.** *E'lon berish* bo'limida:
> Sarlavha: *Kvartira ko'chirish — 2 kishi kerak* · Kategoriya: *Yuk tashish* · Shahar:
> Toshkent · Tuman: istalgan · Manzil: *Sinov manzili* · Kunlar: **2** · Ishchilar: **2**.
> Keyin **E'lon berish** tugmasini bosing.
> ⏳ Ikki ishchi ariza berishini kuting.
>
> **T5. Ikkala nomzodga taklif yuboring.** *E'lonlarim* → e'loningiz → *Nomzodlar* → har bir
> nomzodga **Taklif qilish**.
> ⏳ Ishchilar taklifni qabul qilishini kuting.
>
> **T7. Chatda javob bering.** Ikkala ishchi sizga yozadi. Har biriga javob bering, masalan
> «Yaxshi, kutaman».
>
> **T8. Ishni boshlang.** Ishni oching → **Ish boshlanganligini belgilash**. Holat *Jarayonda*
> bo'ladi.
> ⏳ Ishchilar har kun uchun rasm yuklashini kuting.
>
> **T10. Kunlarni tasdiqlang.** Har bir ishchining har bir kunini **Tasdiqlash** tugmasi bilan
> tasdiqlang. Hammasi tasdiqlangach, holat *Yakunlangan* bo'ladi.
>
> **T11. Ishchilarni baholang.** Har bir ishchiga yulduzcha qo'ying → **Baholashni yuborish**.
>
> Tamom! Guruhga «H1: tugatdim» deb yozing.

### H2 · Ish beruvchi 2

> Siz hovlingizni tozalatmoqchisiz. Sizga 1 kunga 1 ta ishchi kerak.
>
> **T1. Ro'yxatdan o'ting.** Hisobingiz yo'qmi? Ro'yxatdan o'ting → **Ish beruvchi** → «To'liq
> ism»ga `H2` yozing, keyin telefon raqam, email, parol → **Hisob yaratish**. Emailingizga kelgan
> 6 xonali kodni kiriting → **Tasdiqlash**.
>
> **T3. E'lon bering.** *E'lon berish* bo'limida:
> Sarlavha: *Hovlini tozalash* · Kategoriya: *Tozalash* · Shahar: Toshkent · Tuman: istalgan ·
> Manzil: *Sinov manzili* · Kunlar: **1** · Ishchilar: **1**.
> Keyin **E'lon berish** tugmasini bosing.
> ⏳ Ishchi ariza berishini kuting.
>
> **T5. Nomzodga taklif yuboring.** *E'lonlarim* → e'loningiz → *Nomzodlar* → **Taklif qilish**.
> ⏳ Ishchi taklifni qabul qilishini kuting.
>
> **T7. Chatda javob bering.** Ishchi sizga yozadi, javob bering.
>
> **T8. Ishni boshlang.** Ishni oching → **Ish boshlanganligini belgilash**. Holat *Jarayonda*
> bo'ladi.
> ⏳ Ishchi rasm yuklashini kuting.
>
> **T10. Kunni tasdiqlang.** Ishchining kunini **Tasdiqlash** tugmasi bilan tasdiqlang. Holat
> *Yakunlangan* bo'ladi.
>
> **T11. Ishchini baholang.** Yulduzcha qo'ying → **Baholashni yuborish**.
>
> Tamom! Guruhga «H2: tugatdim» deb yozing.

### W1 va W2 · Ishchi 1 va Ishchi 2 (kodni almashtiring)

> Siz kunbay ishlaysiz. Bugun *Kvartira ko'chirish — 2 kishi kerak* degan ishni olmoqchisiz.
> Ish 2 kun davom etadi.
>
> **T1. Ro'yxatdan o'ting.** Hisobingiz yo'qmi? Ro'yxatdan o'ting → **Ishchi** → «To'liq ism»ga
> `[W1 yoki W2]` yozing, keyin telefon raqam, email, parol → **Hisob yaratish**. Emailingizga
> kelgan 6 xonali kodni kiriting → **Tasdiqlash**. Guruhga «[KOD]: ro'yxatdan o'tdim» deb yozing.
>
> **T2. Kunlik narxingizni belgilang.** *Profil* → *Kunlik narx* → 150 000 → **Saqlash**.
> ⏳ H1 e'lon berishini kuting.
>
> **T4. Ishga ariza bering.** *Ish topish* bo'limida «Kvartira ko'chirish — 2 kishi kerak»
> ishini toping → **Ushbu ishga murojaat qilish**.
> ⏳ Ish beruvchi taklif yuborishini kuting.
>
> **T6. Taklifni qabul qiling.** Taklifni toping → **Qabul qilish**. Hamyoningizda sinov krediti
> bo'lishi kerak; yo'q bo'lsa, menga yozing.
>
> **T7. Ish beruvchiga yozing.** Ish sahifasida *Buyurtmachi bilan suhbat* → «Salom, ertaga
> soat 9 da boraman.»
> ⏳ Ish beruvchi ishni boshlashini kuting (holat *Jarayonda*).
>
> **T9. Har bir kun uchun dalil yuklang (2 kun).** 1-kun → **Rasm yuklash** → atrofdagi biror
> narsani (stol, devor, daraxt) rasmga oling → **Topshirish**. Keyin 2-kun uchun ham shunday
> qiling.
>
> Tamom! Guruhga «[KOD]: tugatdim» deb yozing. Hamyoningizni yopmang: so'rovnomada undan
> bitta savol bo'ladi.

### W3 · Ishchi 3

> Siz kunbay ishlaysiz. Bugun *Hovlini tozalash* degan ishni olmoqchisiz. Ish 1 kun davom etadi.
>
> **T1. Ro'yxatdan o'ting.** Hisobingiz yo'qmi? Ro'yxatdan o'ting → **Ishchi** → «To'liq ism»ga
> `W3` yozing, keyin telefon raqam, email, parol → **Hisob yaratish**. Emailingizga kelgan 6
> xonali kodni kiriting → **Tasdiqlash**. Guruhga «W3: ro'yxatdan o'tdim» deb yozing.
>
> **T2. Kunlik narxingizni belgilang.** *Profil* → *Kunlik narx* → 150 000 → **Saqlash**.
> ⏳ H2 e'lon berishini kuting.
>
> **T4. Ishga ariza bering.** *Ish topish* bo'limida «Hovlini tozalash» ishini toping →
> **Ushbu ishga murojaat qilish**.
> ⏳ Ish beruvchi taklif yuborishini kuting.
>
> **T6. Taklifni qabul qiling.** Taklifni toping → **Qabul qilish**. Hamyoningizda sinov krediti
> bo'lishi kerak; yo'q bo'lsa, menga yozing.
>
> **T7. Ish beruvchiga yozing.** Ish sahifasida *Buyurtmachi bilan suhbat* → «Salom, ertaga
> soat 9 da boraman.»
> ⏳ Ish beruvchi ishni boshlashini kuting (holat *Jarayonda*).
>
> **T9. Dalil yuklang (1 kun).** 1-kun → **Rasm yuklash** → atrofdagi biror narsani rasmga oling
> → **Topshirish**.
>
> Tamom! Guruhga «W3: tugatdim» deb yozing.

---

## 3-xabar · guruhga: boshlanish

> Boshladik! 🚀 Shaxsiy xabardagi rol kartangizni oching va qadamlarni tartib bilan bajaring.
> Har qadamdan keyin bu yerga qisqa yozing. Savol bo'lsa, menga shaxsiy yozing. Uch daqiqadan
> ko'p qotib qolsangiz, albatta yozing.

## 3b-xabar · guruhga: ishchilar hamyoni

> Ishchilar (W1, W2, W3) hamyoniga 100 000 so'm sinov krediti qo'shildi. Davom etaveringlar.

## 3c-xabar · guruhga: tugadi

> Hammasi tugadi, katta rahmat! 🙌 Har biringizga shaxsiy xabarda qisqa so'rovnoma yuboraman,
> 5 daqiqa oladi.

---

## 4-xabar · har kimga shaxsiy: so'rovnoma

> Oxirgi qadam. Har bir gap bo'yicha 1 dan 5 gacha raqam tanlang. Uzoq o'ylamang.
> **1** mutlaqo qo'shilmayman · **2** qo'shilmayman · **3** betarafman · **4** qo'shilaman ·
> **5** to'liq qo'shilaman
>
> 1. Menimcha, bu ilovadan tez-tez foydalanishni xohlardim.
> 2. Ilova keraksiz darajada murakkab tuyuldi.
> 3. Ilovadan foydalanish oson ekan.
> 4. Bu ilovadan foydalanish uchun menga texnik mutaxassisning yordami kerak bo'ladi.
> 5. Ilovadagi turli imkoniyatlar bir-biri bilan yaxshi bog'langan.
> 6. Ilovada bir-biriga mos kelmaydigan joylar juda ko'p.
> 7. Menimcha, ko'pchilik bu ilovadan foydalanishni juda tez o'rganib oladi.
> 8. Ilovadan foydalanish juda noqulay tuyuldi.
> 9. Ilovadan foydalanayotganda o'zimni ishonchli his qildim.
> 10. Ilovadan foydalanishni boshlashdan oldin ko'p narsani o'rganishim kerak bo'ldi.
>
> Javobingizni pastdagi shaklni nusxa olib, to'ldirib yuboring.
> **SUS** qatoriga 10 ta raqamni gaplar tartibida yozing.
> **Yordam** qatoriga mendan yoki boshqa ishtirokchidan yordam olgan qadamlaringizni yozing
> (masalan `T4, T9`). Yordam olmagan bo'lsangiz, `yo'q` deb yozing.

Ishchilarga (W1, W2, W3) shakl:

```
Rol: W1
SUS: 
Yordam: 
Komissiya: (Hamyon → Tranzaksiyalar tarixi: bu ish uchun sizdan qancha komissiya olindi?)
A: (Ilovada sizga eng ko'p nima yoqdi?)
B: (Qayerda qiynaldingiz yoki chalkashdingiz?)
C: (Haqiqatan ishchi bo'lganingizda bu ilovadan foydalanarmidingiz? Nega?)
```

Ish beruvchilarga (H1, H2) shakl:

```
Rol: H1
SUS: 
Yordam: 
Ish haqi: (Har bir ishchiga qancha to'laysiz?)
Ilova orqali: (Bu pul ilova orqali o'tadimi? ha / yo'q)
A: (Ilovada sizga eng ko'p nima yoqdi?)
B: (Qayerda qiynaldingiz yoki chalkashdingiz?)
C: (Haqiqatan ish beruvchi bo'lganingizda bu ilovadan foydalanarmidingiz? Nega?)
```

`Rol:` qatoriga o'sha odamning kodini yozib yuboring.

---

## 5. Sinovdan keyin

- Ishtirokchilarning hisoblari kurs baholangandan keyin, eng kechi **2027-yil 31-yanvarda**
  o'chiriladi. Kimdir oldinroq so'rasa, darhol o'chiriladi.
- Qog'ozdagi ism ↔ rol ro'yxati ham o'sha vaqtda yo'q qilinadi.
