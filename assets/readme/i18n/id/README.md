<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Bahasa"> <strong>Bahasa Indonesia</strong></summary>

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
<a href="../id/README.md" lang="id" hreflang="id">Bahasa Indonesia ✓</a><br>
<a href="../vi/README.md" lang="vi" hreflang="vi">Tiếng Việt</a><br>
<a href="../th/README.md" lang="th" hreflang="th">ไทย</a><br>
<a href="../tr/README.md" lang="tr" hreflang="tr">Türkçe</a><br>
</p>
</details>
</div>
<!-- readme-language-menu:end -->

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="Logo CitizenWallet"></p>

# Dompet Warga · CitizenWallet

**Ini adalah dompet Anda sendiri dan Anda yang membuat keputusan sendiri. Bacalah dengan jelas apa yang ingin Anda tandatangani terlebih dahulu, lalu konfirmasikan secara langsung.**

CitizenWallet adalah produk manajemen akun offline dan tanda tangan kode QR untuk iOS dan Android. Ini menyimpan akun di perangkat independen, meninjau permintaan dari CitizenApp, node atau produk lain yang didukung, dan mengembalikan hasil yang ditandatangani dengan merespons kode QR.

[Mulailah](#start) · [Pindai kode QR untuk ditandatangani](#signing) · [Tinjau batas](#review) · [Pengembangan dan Konstruksi](#build) · [Navigasi kode sumber](#source)

![Ilustrasi pengalaman produk untuk manajemen, ulasan, dan konfirmasi dompet offline](../../../../icons/story.gif)

## Pembagian kerja produk

Permintaan pembuatan produk terhubung ![Produk yang terhubung secara jaringan menghasilkan permintaan, offline CitizenWallet meninjau tanda tangan, dan produk yang terhubung terus mengirimkan dan melakukan query](overview.svg)

| Produk | Hal-hal yang bertanggung jawab |
|---|---|
| CitizenApp, simpul atau meja kerja | Memulai bisnis, menyiapkan permintaan yang dapat ditinjau, menyiarkan transaksi, dan membaca hasil on-chain |
| CitizenWallet | Buat dan pulihkan akun, tinjau secara offline, otorisasi tanda tangan, berikan kode respons |
| Waktu Proses CitizenChain | Verifikasi tanda tangan, kualifikasi bisnis, dan aturan on-chain untuk menentukan hasil eksekusi sebenarnya |

Perangkat dompet tidak perlu terhubung ke Internet. Otorisasi tanda tangan ditujukan untuk permintaan khusus, dan penyelesaian tanda tangan serta efektivitas transaksi akhir dikonfirmasi secara terpisah.

<a id="start"></a>

## Mulailah

### Dapatkan perangkat lunak

Periksa data pengiriman dan verifikasi platform terkait di halaman rilis resmi [Halaman rilis resmi](https://github.com/crcfrcn/citizenwallet/releases), atau gunakan saluran toko yang telah dibuka di situs web resmi. APK Android digunakan untuk instalasi, AAB digunakan untuk distribusi toko; iOS diinstal melalui toko yang berlaku atau saluran pengujian resmi, dan IPA memerlukan kualifikasi penandatanganan dan distribusi yang sesuai.

### Siapkan akun Anda sendiri

1. Buat dompet baru atau impor dengan frase mnemonik Anda sendiri dan informasi pemulihan yang diperlukan.
2. Ikuti petunjuk untuk menyelesaikan konfirmasi pencadangan, dan simpan frasa mnemonik serta data pemulihan yang sesuai.
3. Kelola akun derivatif di dompet yang sama, lihat jenis dan alamat akun; nama dompet dan nama akun maksimal 10 karakter.
4. Tunjukkan kode QR akun atau alamat publik ke produk yang terhubung. Kunci pribadi dan frasa mnemonik tetap ada di perangkat penandatanganan dan cadangan Anda.

Metode tanda tangan yang berbeda memperoleh akun menurut aturannya sendiri; aturan tahapan yang digunakan dalam transaksi asli ditentukan oleh rantai target. Pembaruan perangkat lunak atau perubahan tahapan tidak akan secara otomatis mengkonversi akun atau memigrasikan saldo.

<a id="signing"></a>

## Selesaikan pemindaian dan tanda tangan

![Proses menyiapkan akun, mengamankan cadangan, memindai permintaan, meninjau item, dan menyajikan kode respons](workflow.svg)

1. Pilih akun bisnis dan tanda tangan di produk online dan buat kode permintaan tanda tangan.
2. Gunakan CitizenWallet untuk memindai permintaan untuk memeriksa akun saat ini dan arti bisnis sebenarnya.
3. Periksa bidang yang relevan seperti penerima pembayaran, jumlah, identitas rantai, institusi, CID, atau objek tata kelola.
4. Konfirmasikan tanda tangan melalui otorisasi perangkat dan tunjukkan kode QR respons tanda tangan; permintaan yang tidak disetujui dapat dibatalkan.
5. Produk jaringan memindai kembali kode respons dan terus mengirimkan, dan hasil eksekusi akhir dilihat pada produk asli.

Permintaan seperti kedaluwarsa, tidak dapat dikenali, konflik penguraian, inkonsistensi akun, hash pembuatan atau ekor tanda tangan yang tidak valid, dan versi transaksi yang tidak didukung akan ditolak. Data sensitif hanya akan ditampilkan ketika kondisi perlindungan perangkat terpenuhi; tangkapan layar, rekaman layar, atau kegagalan perlindungan akan memengaruhi tampilan terkait dan proses otorisasi.

<a id="review"></a>

## Bisnis apa saja yang bisa ditinjau?

| Kategori | Sudah terhubung ke tempat kejadian |
|---|---|
| Identitas dan Otorisasi | Login, konfirmasi kewarganegaraan, pengikatan pertama, perubahan pengikatan yang didukung, dan akses pekerjaan |
| Operasi dana | Transfer biasa, multi-tanda tangan pribadi, dana institusional, transfer lintas rantai, dan transfer aset eksternal dalam rantai ini |
| Tukarkan dengan dompet | Untuk pertukaran langsung pembayaran tetap atau deposito tetap, rekening penerima harus merupakan rekening tanda tangan yang sama |
| pemerintahan publik | Proposal terdaftar, pemungutan suara, undang-undang, peningkatan dan kunci verifikasi, dll. |
| Otorisasi lainnya | Dekripsi likuidasi, konfirmasi informasi isi ulang, dan otorisasi pelepasan dan penyebaran terdaftar |

Transfer lintas rantai memindahkan aset asli yang diterbitkan, dan penerima pembayaran bisa berbeda; pertukaran di dompet yang sama menukar satu mata uang yang dipegang oleh orang tersebut dengan mata uang lain, dan hasilnya dikembalikan ke akun tanda tangan yang sama. Dompet meninjau konten yang diperiksa dalam permintaan dan tidak membuat tugas lintas rantai untuk produk jaringan.

Tanda tangan hijau **menunjukkan bahwa permintaan pendaftaran telah diuraikan sepenuhnya dan akun serta verifikasi offline lainnya telah lulus. Saldo**, kumpulan dana, harga pasar, tarif aktual, pendaftaran on-chain, finalitas dan kedatangan masih perlu diverifikasi oleh sisi jaringan. Jika data tidak mencukupi, hash pembuatan, nomor aset, dan unit asli akan ditampilkan, dan mata uang serta akurasi tidak akan disimpulkan berdasarkan nomor tersebut.

<a id="build"></a>

## Mengembangkan, membangun, dan menyampaikan

Antarmukanya menggunakan Flutter/Dart, dan inti tanda tangan disediakan oleh implementasi Rust dan pengkabelan protokol bersama di gudang ini `signing/`. Itu dipelihara dan diterbitkan secara independen dari Aplikasi Internet.

Konstruksi kode sumber memerlukan level `citizenchain/` yang sama, yang digunakan untuk berbagi bahasa, protokol kode QR, otentikasi tanda tangan, dan aturan rantai lengkap yang unik. Untuk dependensi dan versi, lihat [pubspec.yaml](../../../../pubspec.yaml), pernyataan inti tanda tangan [Tandatangani pernyataan inti](../../../../signing/Cargo.toml), dan pernyataan alat [Deklarasi alat](../../../../scripts/config.mjs).

Alat deklarasi saat ini mencakup Node.js `25.2.1`, Rust `1.97.1`, dan Flutter `3.47.2`; build asli seluler juga memerlukan Android SDK/NDK, Xcode, dan CocoaPods yang sesuai. Versi spesifik dan langkah pengiriman resmi tunduk pada alur kerja [Alur Kerja](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Pilih satu platform pada satu waktu. Entri asli saat ini membaca direktori alat asli yang dinyatakan, memverifikasi versi resmi CC58 yang telah diperbaiki, menyusun spesifikasi rantai lengkap dan perpustakaan tanda tangan Rust, dan membangunnya dalam proyek independen. Ini menghasilkan `TATA_COMPILE` untuk tanda tangan, instalasi dan produksi, dan membersihkan putaran situs sementara saat ini setelah selesai; penelepon perlu menyelesaikan produksi produk sebelum situs dirilis. Kompilasi asli iOS menggunakan aplikasi yang tidak ditandatangani, dan distribusi resmi menggunakan alur kerja yang ada.

Saat membuat produk, Anda harus memeriksa apakah inti tanda tangan, aturan rantai, protokol kode QR, dan antarmuka dompet dikirimkan dengan cara yang sama. Tinjauan offline dan penerimaan pengembalian dan peralatan dari rantai isolasi terminal-dompet-jaringan lengkap dilakukan secara terpisah.

<a id="source"></a>

## Navigasi kode sumber

| jalan | Tanggung jawab |
|---|---|
| [`lib/`](../../../../lib/) | Halaman, interaksi akun, tinjauan pemindaian kode QR, perlindungan perangkat, dan pengaturan proses |
| [`signing/`](../../../../signing/) | Produk ini tanda tangan Rust dan inti derivasi akun |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Input platform seluler dan kemampuan perangkat |
| [`test/`](../../../../test/) | Dompet, ulasan, perlindungan perangkat, dan pengembalian kontrak pembangunan |
| [`scripts/`](../../../../scripts/) | Deklarasi alat, pemeriksaan ketergantungan tetap, dan perakitan teknik independen |
| [`icons/`](../../../../icons/) | Ikon dompet ini dan instruksi pengalaman produk |

## Dokumentasi dan Lisensi

[Fitur detail dan instruksi tinjauan](../../../../CitizenWallet.md) · [CitizenApp Jaringan](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

Kode independen sendiri mengadopsi [MIT](../../../../LICENSE), dan kode serta dependensi pihak ketiga tetap mempertahankan lisensinya masing-masing.

---

Terjemahan ini adalah terjemahan mesin; perintah, jalur, dan nama antarmuka tetap sama, dan arti teknisnya tunduk pada teks asli Mandarin Sederhana. [简体中文](../../../../README.md)
