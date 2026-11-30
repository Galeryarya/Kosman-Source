# Kosman 0.6.0

Kosman mengelola beberapa properti kos untuk satu pemilik pada satu ponsel Android. Data operasional disimpan di SQLite lokal melalui Drift. Operasional kos berjalan offline. Asisten memakai Groq bila chat umum diaktifkan.

## Instalasi dan penggunaan

1. Buka APK uji di Android 10 atau lebih baru. Jika Android meminta izin, aktifkan **Izinkan dari sumber ini** untuk aplikasi yang membuka file, lalu pasang Kosman.
2. Buka Kosman, pilih **Mulai**, isi nama dan sapaan (opsional), lalu buat PIN 4 digit. Nama dan sapaan dapat diubah lewat avatar di Beranda atau **Lainnya → Pengaturan**.
3. Tambahkan properti dan kamar melalui **Properti**. Isi tarif standar agar kamar baru mengikuti tarif tersebut. Gunakan penambahan kamar massal, duplikat kamar, atau impor Excel melalui templat yang disediakan.
4. Buka kamar kosong dan pilih **Daftarkan penghuni & sewa**, atau gunakan aksi cepat di Beranda. Pilih penghuni lama atau baru, isi data, durasi, tarif, tagihan awal, deposit, dan status pembayaran. Durasi 1/3/6/12 bulan mengisi tanggal akhir otomatis. Tanggal akhir dapat disesuaikan. Pilih lunas, sebagian, atau belum bayar; transaksi dan tagihan tersimpan bersama.
5. Di **Keuangan → Tagihan**, gunakan filter belum lunas, lunas, dan jatuh tempo. Buat tagihan massal untuk periode terpilih, periksa pratinjau, lalu simpan. Tagihan yang sudah dibuat dilewati. Dari detail tagihan catat pembayaran penuh atau sebagian.
6. **Beranda** menunjukkan tindakan penting, seperti sisa masa sewa, jangka waktu habis, tunggakan, dan kamar tersedia. Buka detail sewa untuk memperpanjang, pindah atau checkout. Sewa habis tetap memblokir kamar sampai diselesaikan; checkout mempertahankan riwayat dan piutang.
7. **Lainnya → Pengingat** menampilkan sewa dan tagihan yang mendekati batas atau sudah lewat. Pilih WhatsApp untuk meninjau dan menyunting pesan, kemudian buka WhatsApp. Pemilik menekan Kirim sendiri. Nomor penghuni harus benar; Kosman tidak mengirim otomatis. Aktifkan izin notifikasi Android dan pilih interval di Pengaturan.
8. Catat pengeluaran dan deposit melalui **Keuangan → Transaksi kas**. Laporan dapat dibuka atau diekspor dari **Lainnya → Laporan**.
9. Gunakan **Lainnya → Cadangan dan pemulihan** untuk mengekspor file `.kosman` dengan kata sandi minimal 8 karakter. Simpan file dan kata sandi secara aman, terpisah dari aplikasi.

APK 0.6.0 menggunakan nama paket dan sertifikat uji yang sama dengan 0.5.1. Format database tetap sama. Buat cadangan manual sebelum memasang pembaruan.

## Asisten Kosman

1. Ketuk bubble **Asisten Kosman**. Mode awal **Data Kos · Offline** bisa membaca catatan lokal dari cakupan properti yang dipilih di Beranda.
2. Buka **Pertanyaan Cepat** di atas kolom ketik. Pilih agenda, tagihan, masa sewa, kamar dan penghuni, calon penghuni dan perawatan, atau keuangan. Ketuk pertanyaan untuk menjalankan pencarian dan buka hasil untuk lanjut ke detail.
3. Pilih **Siapkan WA** untuk meninjau pesan lokal. Kamu bisa menyunting pesan sebelum membuka WhatsApp. **Catat pembayaran** menampilkan tagihan dan membuka formulir pembayaran setelah kamu memilihnya.
4. **Chat Bebas · Online** memerlukan internet dan API key dari menu **⋮ → Pengaturan privasi**. Groq menerima pesan dari mode online dan sebagian riwayat online. Data dari mode offline tetap di HP. Jika pesan berisi identitas yang terdeteksi, edit sebelum mengirim. API key disimpan di penyimpanan terenkripsi Android.
5. Pada menu **⋮ → Hapus percakapan**, Kosman menghapus pesan dan draf mode yang sedang dibuka. Chat berlaku selama halaman asisten terbuka.


## Kalender, survei, dan sewa fleksibel

- **Beranda → Kalender operasional** menampilkan jadwal masuk, akhir sewa, checkout, pindah kamar, jatuh tempo, perawatan, dan survei. Ketuk tanggal atau jenis agenda untuk menyaring. Berdasarkan kalender, akhir sewa adalah tanggal kontrak, checkout terjadwal adalah rencana, dan checkout selesai adalah pengosongan yang sudah dicatat.
- **Penghuni → Calon penghuni** mencatat nama, WhatsApp, kamar, target masuk, dan jadwal survei. Dari detail kamar, buka daftar calon yang berminat. Pilih **Jadikan penyewa** agar data calon terbawa. Status berubah menjadi **Sudah menyewa** setelah sewa berhasil disimpan.
- **Pusat pengingat** menyediakan pesan untuk tagihan, sewa, dan survei. Notifikasi survei lokal dijadwalkan pada H−1 dan hari H saat diaktifkan. Pesan ditinjau di Kosman dan dikirim oleh pemilik melalui WhatsApp.
- Pada **Tambah/Edit kamar**, isi satu atau lebih tarif harian, mingguan, atau bulanan. Saat membuat sewa, pilih jenisnya dan sesuaikan harga. **Custom** memakai tanggal akhir dan harga total yang disepakati.
- Hari mulai dan hari terakhir dihitung dalam durasi. Untuk sewa harian/mingguan, **Akhir tagihan pertama** bisa membatasi tagihan awal bila pembayaran bertahap per periode. Kosongkan agar tagihan awal mencakup seluruh durasi. Periode yang beririsan ditolak. Pembuatan tagihan bulanan massal tetap khusus sewa bulanan. Untuk laporan laba rugi, tagihan rentang tanggal masuk bulan awal periode, dan penerimaan kas memakai tanggal pembayaran.

## Impor Excel

1. Buka **Penghuni → Impor Excel**, lalu pilih **Templat** atau pilih file `.xlsx` milik sendiri.
2. Untuk membuat profil, cukup isi nama. Untuk membuat sewa, isi properti/kamar yang ada, tanggal masuk, jenis sewa, dan durasi atau hari terakhir. Jika hanya ada satu properti, kolom properti dapat dikosongkan. Bila tarif default belum ada, isi tarif sewa. Untuk **Custom**, isi harga total.
3. Bila perlu menyiapkan kamar sekaligus, isi tab **Kamar** dalam templat. Aktifkan pilihan membuat properti baru hanya bila nama yang dimasukkan memang properti baru. Kamar yang cocok dengan data yang sudah ada dipakai kembali.
4. Di tab **Penghuni**, **Total tagihan** mengubah nominal tagihan awal. Untuk sewa bulanan, tagihan awal adalah tagihan bulan masuk. Kolom **Uang masuk** memerlukan tanggal pembayaran aktual. Deposit memerlukan tanggal penerimaan tersendiri dan dicatat terpisah. Untuk membawa sisa piutang lama tanpa membuat transaksi kas, isi nominal sisa pada Total tagihan dan kosongkan Uang masuk.
5. Periksa hasil pemetaan kolom dan pratinjau. Baris dapat diedit, dilewati, atau menggunakan profil penghuni yang cocok. Koreksi bentrok kamar sebelum menyimpan. Jika dipilih, simpan baris siap dan ekspor sisanya ke Excel untuk diperbaiki.
6. Kosman memeriksa impor berulang. Isi **Kode impor** yang unik bila sumber memiliki kode stabil. Untuk menambah pembayaran atas sewa yang sudah ada, gunakan detail tagihan agar transaksi sebelumnya tetap jelas.

Kolom boleh dipindah. Bila judul berbeda, gunakan **Cocokkan kolom**. Tulis nomor WhatsApp dan identitas sebagai teks, tanggal sebagai tanggal Excel, YYYY-MM-DD, atau DD/MM/YYYY, dan nominal dalam Rupiah bulat. Impor menerima hingga 500 baris per tab.

Untuk membangun APK uji dengan sertifikat yang sama, letakkan file `Kosman-Test-Signing.jks` di folder `signing/` pada akar proyek sebelum menjalankan build. Folder kunci tidak disertakan dalam arsip kode sumber. File ini khusus pengujian internal dan tidak boleh digunakan sebagai kunci distribusi produksi.

## Aturan yang dipakai

- Hari mulai dan hari terakhir sewa termasuk dalam periode. Pindah kamar menutup periode lama pada hari sebelum perpindahan. Tarif sewa disalin saat kontrak dibuat. Tagihan pertama otomatis dibuat pada pendaftaran terpadu. Nilai awal mengikuti tarif bulanan dan dapat disesuaikan, misalnya untuk prorata. Tagihan lanjutan dibuat sesuai kebutuhan atau massal oleh pemilik, satu tagihan per bulan untuk sewa bulanan atau per rentang tanggal yang tidak beririsan untuk jenis lain, termasuk saat penghuni pindah kamar.
- Piutang adalah nominal tagihan dikurangi pembayaran bersih. Pembayaran dapat dicatat secara bertahap dan refund pembayaran dicatat sebagai transaksi yang merujuk pembayaran awal.
- Arus kas mencatat pembayaran bersih, pemasukan lain, pengeluaran, deposit masuk, dan pengembalian deposit. Laba rugi operasional memakai bulan tagihan untuk sewa dan tanggal transaksi untuk pemasukan lain dan pengeluaran. Deposit tidak masuk laba rugi. Biaya pemeliharaan yang sudah dibayar dicatat sebagai pengeluaran tersendiri di transaksi kas.
- Android menjadwalkan pengingat gabungan secara perkiraan di sekitar 08.00 sesuai zona waktu pilihan. Jadwal H-7, H-3, H-1, dan hari H (sesuai pengaturan) serta pengingat lewat waktu diperbarui ketika aplikasi dibuka atau data berubah, dengan batas 400 alarm. Pengingat dalam aplikasi dihitung langsung dari data. Pengiriman WhatsApp memerlukan aplikasi WhatsApp dan koneksi internet di luar Kosman.
- PIN disimpan sebagai verifikator bersalt dalam penyimpanan terenkripsi Android. Lima kesalahan mengunci percobaan berikutnya selama lima menit. PIN perangkat terpisah dari cadangan. Jika PIN lupa, pemulihan data memerlukan file cadangan dan kata sandinya.
- Cadangan memakai AES-GCM dan memuat data, lampiran, serta preferensi. Impor mengganti isi basis data dalam satu transaksi. Lampiran individual maksimal 5 MB, total lampiran untuk satu cadangan versi ini maksimal 24 MB, dan paket cadangan maksimal 48 MB.
- Aktivasi lisensi komersial dan penggantian perangkat berlisensi menunggu mekanisme yang ditetapkan pemilik produk. APK ini dapat digunakan untuk uji coba lokal.

## Pengembangan

Syarat build acuan adalah Flutter 3.32.8, Dart 3.8.1, JDK 17 atau 21, Android SDK 35, Build Tools 35, NDK 27.0.12077973, dan CMake 3.22.1.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release --no-shrink
```

Pada Linux, pengujian memerlukan pustaka pengembangan SQLite (`libsqlite3-dev` pada Debian/Ubuntu). Output Flutter adalah `build/app/outputs/flutter-apk/app-release.apk`.

| Folder | Isi |
| --- | --- |
| `lib/data` | Skema SQLite, repository, dan aturan transaksi |
| `lib/services` | PIN, cadangan, penjadwalan, dan ekspor laporan |
| `lib/ui` | Layar Flutter, navigasi, dan komponen UI |
| `test` | Pengujian operasi bisnis, cadangan, PIN, dan antarmuka |
| `android` | Konfigurasi build, keamanan jendela, dan integrasi notifikasi |

Lihat `DESIGN.md` untuk token tampilan. Lisensi font tersedia di `assets/fonts/`.
