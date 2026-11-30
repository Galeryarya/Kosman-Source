# Kosman

Acuan antarmuka adalah ekspor Google Stitch dan Kosman Master Blueprint v1.0.

| Token | Nilai | Penggunaan |
| --- | --- | --- |
| Forest Green | `#244A3C` | Aksi utama, ikon, dan kartu pemasukan |
| Warm Ivory | `#F5F5F0` | Latar halaman |
| Sage | `#D8E3D9` | Pilihan aktif dan indikator |
| Charcoal | `#252A27` | Teks utama |
| White | `#FFFFFF` | Permukaan kartu dan input |
| Outline | `#DFE4DF` | Garis kartu dan pembatas |
| Warning | `#9B4500` | Status belum lunas |
| Error | `#BA1A1A` | Tunggakan dan validasi |

Judul menggunakan Plus Jakarta Sans. Isi dan nominal memakai Inter. Kedua font dibundel agar tersedia offline. Angka di komponen nominal memakai tabular figures.

Halaman 390 dp menggunakan satu kolom, margin 18 dp, radius kartu 12 dp, dan lebar konten maksimal 620 dp. Navigasi bawah memiliki lima tujuan. Tombol aksi memakai tinggi minimal 48 dp. Status operasional ditampilkan dengan label. Formulir memakai komponen Material, label tetap, dan validasi lokal. Tabel laporan bisa digulir horizontal.

## Penyempurnaan antarmuka 0.2

- Tema terang dipilih secara eksplisit. Teks umum memakai Charcoal, teks pendukung memakai #515C54, dan isi tombol utama serta angka pada kartu saldo Forest Green memakai putih. Warna fokus, hint, dropdown, dialog, kalender, snackbar dan label navigasi disesuaikan dengan palet.
- Beranda mengikuti hierarki Stitch dengan sapaan pemilik, pemilih properti, pemasukan utama, tagihan tertunggak, okupansi, aksi cepat, pengingat dan transaksi terakhir.
- Kartu properti memiliki foto lokal apabila tersedia, alamat, status, bar okupansi dan tiga statistik kamar. Daftar penghuni memiliki inisial, informasi kamar, pencarian dan filter.
- Keuangan menampilkan saldo kas keseluruhan, periode yang dapat dipilih, pemasukan/pengeluaran pada periode pilihan, piutang, deposit, akses ke transaksi, laporan dan grafik empat bulan dari database lokal.
- Formulir mempunyai batas input yang jelas dan tombol simpan tetap di bagian bawah layar, dengan ruang penyesuaian keyboard.


## Penyempurnaan 0.3

- Dashboard menonjolkan kebutuhan tindakan; kartu ringkasan mengarah ke daftar yang relevan dan memakai filter properti yang sama.
- Alur pendaftaran terpadu menghubungkan kamar, penghuni, kontrak, tagihan pertama, deposit, dan penerimaan dalam satu transaksi. Pilihan cepat durasi dan pembayaran mengurangi ketikan. Input uang berformat Rupiah dan kolom yang tidak diperlukan disembunyikan.
- Daftar dan detail penyewaan menampilkan sisa hari, status berakhir, serta aksi perpanjang, pindah, checkout dan WhatsApp. Detail penghuni, kamar, tagihan dan penyewaan saling terhubung.
- Pratinjau tagihan massal dan impor Excel memungkinkan pemilik meninjau sebelum menyimpan. Input berulang, tarif standar, duplikasi dan penambahan kamar massal mengurangi pengisian manual.
- Pengingat dalam aplikasi dan notifikasi lokal mengarah ke tindakan relevan. Pesan WhatsApp dapat diperiksa dan disunting sebelum dibuka di aplikasi WhatsApp.

## Penyempurnaan 0.4

- Kalender memakai grid bulanan pada satu kartu. Titik menandai agenda, pilihan tanggal memfilter daftar, dan label agenda membedakan akhir kontrak, checkout terjadwal, serta checkout selesai. Baris bisa dibuka ke detail sumber.
- Form penyewaan menampilkan durasi dan periode tagihan pertama sesuai jenis sewa melalui pilihan cepat dan kolom kondisional.
- Impor Excel memisahkan pemilihan file, pemetaan judul, dan pratinjau. Ringkasan jumlah ditempatkan di atas daftar, kesalahan mencantumkan tab dan baris, dan aksi simpan tetap terlihat di bawah.

## Penyempurnaan 0.5

- Sel kalender menampilkan nama singkat pada agenda prioritas, warna dan teks status, serta jumlah agenda tambahan. Rincian hari menampilkan nama lengkap dan tindakan tagihan.
- Asisten menggunakan gelembung chat dengan sumber jawaban Kosman atau Groq. Mode online bersifat opsional, dan bidang key menggunakan isian tersembunyi.

## Penyempurnaan 0.5.1

- Tombol asisten berbentuk bubble bulat 56 dp dan menggunakan Forest Green. Letakkan di kanan bawah halaman yang sudah dibuka dengan PIN, di atas bilah navigasi atau aksi tetap. Pada formulir, bubble berada di atas baris Simpan. Saat keyboard atau percakapan tampil, bubble disembunyikan.

## Penyempurnaan 0.6

- Letakkan pilihan mode Data Kos dan Chat Bebas di atas percakapan menggunakan chip Material. Pertahankan draf masing-masing mode saat beralih dan minta persetujuan sebelum mengaktifkan chat online.
- Pertanyaan Cepat berada di atas kolom ketik pada mode offline. Panel bawah berisi kategori yang dapat dibuka dan daftar pilihan dengan label tindakan. Gunakan lebar maksimal 620 dp dan tinggi 84% layar dengan daftar yang bisa digulir.
- Mode offline menampilkan hasil, sisa hari, dan tautan detail. Pembuatan draf WhatsApp dan pencatatan pembayaran membuka formulir untuk ditinjau.
