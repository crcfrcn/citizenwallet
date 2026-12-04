<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Dil"> <strong>Türkçe</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English</a><br>
<a href="../es/README.md" lang="es" hreflang="es">Español</a><br>
<a href="../fr/README.md" lang="fr" hreflang="fr">Français</a><br>
<a href="../de/README.md" lang="de" hreflang="de">Deutsch</a><br>
<a href="../it/README.md" lang="it" hreflang="it">Italiano</a><br>
<a href="../pt/README.md" lang="pt" hreflang="pt">Português</a><br>
<a href="../ru/README.md" lang="ru" hreflang="ru">Русский</a><br>
<a href="../ar/README.md" lang="ar" hreflang="ar">العربية</a><br>
<a href="../hi/README.md" lang="hi" hreflang="hi">हिन्दी</a><br>
<a href="../ja/README.md" lang="ja" hreflang="ja">日本語</a><br>
<a href="../ko/README.md" lang="ko" hreflang="ko">한국어</a><br>
<a href="../id/README.md" lang="id" hreflang="id">Bahasa Indonesia</a><br>
<a href="../vi/README.md" lang="vi" hreflang="vi">Tiếng Việt</a><br>
<a href="../th/README.md" lang="th" hreflang="th">ไทย</a><br>
<a href="../tr/README.md" lang="tr" hreflang="tr">Türkçe ✓</a><br>
</p>
</details>
</div>
<!-- readme-language-menu:end -->

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="CitizenWallet işareti"></p>

# Vatandaş Cüzdanı · CitizenWallet

**Bu sizin kendi cüzdanınızdır ve kararı kendiniz verirsiniz. Önce neyi imzalamak istediğinizi açıkça okuyun ve ardından şahsen onaylayın.**

CitizenWallet, iOS ve Android için çevrimdışı hesap yönetimi ve QR kod imzalama ürünüdür. Hesapları bağımsız cihazlarda saklar, CitizenApp, düğümler veya diğer desteklenen ürünlerden gelen talepleri inceler ve QR kodlarına yanıt vererek imza sonuçlarını döndürür.

[Başlayın](#start) kullanmaya başlayın · [İmzalamak için QR kodunu tarayın](#signing) · [Sınırı gözden geçirin](#review) · [Gelişim ve İnşaat](#build) · [Kaynak kodu navigasyonu](#source)

![Çevrimdışı cüzdan yönetimi, inceleme ve onay için ürün deneyimi illüstrasyonu](../../../../icons/story.gif)

## Ürün işbölümü

![Ağ bağlantılı ürünler istek oluşturur, çevrimdışı CitizenWallet imzaları inceler ve bağlı ürünler göndermeye ve sorgulamaya devam eder](overview.svg) göndermeye ve sorgulamaya devam ediyor

| Ürünler | Sorumluluk |
|---|---|
| CitizenApp, düğüm veya çalışma tezgahı | İş başlatın, incelenebilir talepler hazırlayın, işlemleri yayınlayın, zincir üzerindeki sonuçları okuyun |
| CitizenWallet | Hesaplar oluşturun ve geri yükleyin, çevrimdışı gözden geçirin, imzaları yetkilendirin ve yanıt kodlarını sunun |
| CitizenChain Çalışma Süresi | Gerçek yürütme sonucunu belirlemek için imzaları, iş kimlik bilgilerini ve zincir içi kuralları doğrulayın |

Cüzdan cihazları çevrimdışı olabilir. İmza yetkilendirmesi, belirli talepler için ayrı olarak onaylanır; hem imza tamamlanır hem de işlemin nihai geçerliliği tamamlanır.

<a id="start"></a>

## Başlayın

### Yazılım edinin

Resmi [Resmi yayın sayfası](https://github.com/crcfrcn/citizenwallet/releases) ilgili platformun teslimat ve doğrulama verilerini kontrol edebilir veya resmi web sitesinde zaten bulunan mağaza kanallarını kullanabilirsiniz. Kurulum için Android için APK, mağaza dağıtımı için AAB; iOS, ilgili mağazalar veya yetkili test kanalları aracılığıyla kurulur ve IPA, eşleşen imza ve dağıtım uygunluğu gerektirir.

### Kendi hesabınızı hazırlayın

1. Yeni bir cüzdan oluşturun veya kendi mnemonik ifadelerinizi ve gerekli kurtarma bilgilerini içe aktarın.
2. Yedekleme onayını tamamlamak için talimatları izleyin ve mnemonik ifadeyi ile ilgili kurtarma verilerini güvende tutun.
3. Aynı cüzdan içinde türetilmiş hesapları yönetin ve hesap türleri ile adreslerini görüntüleyin; Cüzdan ve hesap adları en fazla 10 karakter olabilir.
4. Bağlı ürünün QR kodunu veya genel adresini gösterin. Özel anahtar ve mnemonik imza cihazınızda ve yedekte kalır.

Farklı imza yöntemleri, hesapları kendi kurallarına göre türetmektedir; Native işlemlerde kullanılan aşama kuralları hedef zincir tarafından belirlenir. Yazılım güncellemeleri veya aşama değişiklikleri, hesapları otomatik olarak dönüştürmez veya bakiyeleri taşımaz.

<a id="signing"></a>

## Bir QR kod imza taramasını tamamlayın

![Hesapların hazırlanması, yedeklerin güvenliğinin altına alınması, isteklerin taranması, öğelerin gözden geçirilmesi ve yanıt kodlarının sunulması süreci](workflow.svg)

1. Ağ ürünündeki İş ve İmza Hesabı'nı seçerek imza isteği kodu oluşturun.
2. Cari hesapları ve gerçek iş sonuçlarını kontrol etmek için CitizenWallet ile istekleri tara.
3. Alıcı, tutar, zincir kimliği, kurum, CID veya yönetişim hedefi gibi ilgili alanları doğrulayın.
4. Cihaz yetkilendirmesiyle imzayı onaylayın ve imza yanıtı QR kodunu sunun; Kabul edilmeyen istekler iptal edilebilir.
5. Ağ bağlantılı ürünler yanıt kodunu geri tarar ve göndermeye devam eder, ardından orijinal üründeki nihai yürütme sonucunu görüntüler.

Süresi dolmuş, tanınamıyor, ayrıştırma çakışmaları, hesap uyumsuzlukları, geçersiz genesis hash veya imza sonları ya da desteklenmeyen işlem sürümleri gibi istekler reddedilir. Hassas malzemeler yalnızca ekipman koruma koşulları sağlandığında sergilenir; Ekran görüntüleri, ekran kayıtları veya koruma hataları, ilgili görüntüleme ve yetkilendirme süreçlerini etkiler.

<a id="review"></a>

## Hangi işletmeler incelenebilir

| Kategori | Erişim Yeri |
|---|---|
| Kimlik ve yetkilendirme | Giriş, vatandaşlık doğrulaması, ilk bağlama, desteklenen yeniden bağlama ve iş erişimi |
| Fon tabanlı operasyonlar | Sıradan transferler, kişisel çoklu imza, kurumsal fonlar, zincirler arası transferler ve aynı zincir içindeki dış varlık transferleri |
| Cüzdanlı değişim | Sabit ödemeler veya sabit kredili doğrudan borsalar için, alıcı hesap aynı imza hesabı olmalıdır |
| Kamu yönetimi | Kayıtlı teklifler, oy kullanma, mevzuat, yükseltmeler ve doğrulama anahtarları gibi konular |
| Diğer yetkilendirmeler | Temizleme ve şifre çözme, depozito bilgilerinin onaylanması ve kayıtlı yayınlama ve dağıtım yetkilendirmeleri |

Zincirler arası transferler, orijinal olarak çıkarılan varlıkları taşır ve alıcı farklı olabilir; Aynı Cüzdan Borsası, kullanıcının elindeki bir para birimini başka bir para birimiyle değiştirir ve çıktı aynı imza hesabına geri döner. Cüzdan, istekte kontrol edilen içeriği inceler ve bağlı ürünler için çapraz zincir görevleri oluşturmaz.

**yeşil işaret, kayıt isteğinin tamamen ayrıştırıldığını ve hesabın ve diğer çevrimdışı doğrulamanın geçtiğini gösterir.** bakiyesi, fon havuzu, piyasa fiyatı, fiili oran, zincir içi kayıt, kesinlik ve varışın hala ağ tarafı tarafından doğrulanması gerekiyor. Veriler yetersiz olduğunda oluşturma karması, varlık numarası ve orijinal birim görüntülenecek ve sayıya dayalı olarak para birimi ve doğruluğu çıkarımı yapılmayacaktır.

<a id="build"></a>

## Geliştirme, inşa etme ve teslim etme

Arayüz Flutter / Dart kullanır ve imza çekirdeği Rust uygulaması ve bu depo `signing/` paylaşılan protokol kablolaması tarafından sağlanır. Bağımsız olarak yönetilir ve bağlı uygulamalarla yayınlanır.

Kaynak kodu oluşturmak, paylaşılan dil, QR kod protokolleri, imza doğrulaması ve benzersiz tam zincir özellikleri için eş düzeyinde `citizenchain/` gerektirir. Bağımlılıklar ve sürümler [pubspec.yaml](../../../../pubspec.yaml), [Çekirdek ifadeyi imzala](../../../../signing/Cargo.toml) ve [Araç beyanı](../../../../scripts/config.mjs) içinde bulunabilir.

Mevcut deklarasyon araçları arasında Node.js `25.2.1`, Rust `1.97.1`, Flutter `3.47.2`; Mobil yerel sürümler ayrıca ilgili Android SDK/NDK, Xcode ve CocoaPods'u gerektirir. Belirli sürüm ve resmi teslimat adımları [İş akışı](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Her seferinde bir platform seçin. Mevcut yerel girdi, beyan edilmiş yerel araç dizinini okur, sabit resmi CC58 sürümünü doğrular, zincir ölçer ve Rust imza kütüphanesinin tamamını bir araya getirir ve bağımsız bir projede derler. Imza, kurulum ve tüketim için `TATA_COMPILE` çıkarır ve turdan sonra geçici alanı temizler; Ürün tüketimi, arayan tarafından yerinde serbest bırakmadan önce tamamlanmalıdır. iOS yerel derleme imzasız uygulamaları kullanırken, resmi dağıtım mevcut iş akışlarını kullanır.

İnşaat ürünü, imza çekirdeği, zincir özellikleri, QR kod protokolü ve cüzdan arayüzünün aynı şekilde teslim edildiğini doğrulamalıdır. Çevrimdışı inceleme, regresyon ve cihazın tüm ağ uçu—cüzdan—izole zincirin kabulü ayrı ayrı yapılır.

<a id="source"></a>

## Kaynak kodu navigasyonu

| Yol | Sorumluluklar |
|---|---|
| [`lib/`](../../../../lib/) | Sayfa, hesap etkileşimi, QR kod incelemesi, cihaz koruması ve süreç organizasyonu |
| [`signing/`](../../../../signing/) | Bu ürün, Rust imzalama ve hesap türetmenin temelini oluşturur |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Mobil platform girişi ve cihaz yetenekleri |
| [`test/`](../../../../test/) | Cüzdanlar, inceleme, cihaz koruması ve inşaat için sözleşme regresyonu |
| [`scripts/`](../../../../scripts/) | Takım bildirimleri, sabit bağımlılık doğrulaması ve bağımsız mühendislik montajı |
| [`icons/`](../../../../icons/) | Cüzdan simgesi ve ürün deneyimi illüstrasyonu |

## Dokümantasyon ve lisanslar

[Detaylı özellikler ve inceleme talimatları](../../../../CitizenWallet.md) · [Ağ bağlantılı CitizenApp](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

Bağımsız tescilli kod [MIT](../../../../LICENSE) kullanırken, üçüncü taraf kod ve bağımlılıklar ilgili lisanslarını korur.

---

Bu çeviri makine çevirisi; Komutlar, yollar ve arayüz adları değişmeden kalır ve teknik anlamları Çince Basitleştirilmiş orijinaline dayanır. [简体中文](../../../../README.md)
