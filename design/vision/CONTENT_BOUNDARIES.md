# THE CHRONICLES — Batas Konten dan Penyaringan

**Dokumen:** `CONTENT_BOUNDARIES.md`
**Status:** Draf desain
**Terkait:** `forbidden.md` (daftar item yang tidak dibangun), `NPC_SYSTEM.md` bagian 15, `THE_CHRONICLES_GRAND_DESIGN.md`

---

## 0. Cara membaca dokumen ini

| Tag | Arti |
|---|---|
| **[Keputusan]** | Sudah dipilih eksplisit oleh pemilik proyek |
| **[Usulan]** | Hasil diskusi desain, direkomendasikan tetapi belum dikunci |
| **[Terbuka]** | Belum diputuskan |

- **Sumber daftar:** item yang tidak dibangun tetap hanya ditulis di `forbidden.md`. Dokumen ini tidak mengulang isinya; ia menjelaskan **bagaimana engine bersikap terhadap ketiadaan itu**.
- Potongan kode adalah ilustrasi struktur, belum dikompilasi atau dijalankan.

---

## 1. Tujuan

Game ini adalah simulasi bebas: dunia membalas sesuai perbuatan pemain. Sebagian hal tidak dibangun sama sekali. Sasaran dokumen ini:

1. Konten yang tidak dibangun **tidak muncul di tampilan, data, maupun jalur keluaran AI**.
2. Ketiadaannya **tidak mengganggu sistem**: tidak ada lubang di logika, crash, atau perilaku NPC yang janggal.
3. Batas ini **ditegakkan oleh engine dan CI**, bukan hanya oleh niat baik kontributor.

---

## 2. Prinsip **[Usulan]**

1. **Ketiadaan adalah kondisi normal, bukan error.** Aksi atau jenis event yang tidak terdaftar sama dengan tidak ada di dunia.
2. **Semua aksi dan jenis event berasal dari registry data tertutup.** Subsistem membaca registry; tidak ada percabangan pada daftar tetap di kode, sehingga tidak ada cabang "kosong".
3. **Tidak ada kait atau placeholder** untuk hal yang tidak dibangun. Mekanisme di dokumen ini bersifat umum dan tidak menyiapkan struktur untuk kategori yang dilarang.
4. **Penyaringan terjadi sebelum state berubah.** Yang diblokir tidak pernah menjadi event, memori, relasi, atau konsekuensi. Bukan "terjadi lalu disembunyikan".
5. **Presentasi tidak memengaruhi simulasi.** Penyamaran atau penyembunyian tampilan hanya di klien, sehingga determinisme, save, dan replay tidak terpengaruh.
6. **Satu jalur untuk semua aktor.** Pemain, NPC, dan institusi memakai validator yang sama, jadi batas berlaku untuk semuanya.
7. **Kebebasan penuh untuk realisme [Keputusan].** Semua yang mencakup realisme (perang, kelaparan, kejahatan, hukuman, kematian, duka, kekerasan antar-dewasa) dimasukkan demi kebebasan bermain. Hanya hal yang sangat jauh dari ranah itu yang dicatat di `forbidden.md` dan tidak dibangun.

---

## 3. Lima lapisan penjaga

### 3.1 Registry tertutup

```rust
// ilustrasi
struct ActionDef { id: ActionId, target_constraints: Constraints, ... }
registry: HashMap<ActionId, ActionDef>      // satu-satunya sumber jenis aksi
```

- Appraisal, utilitas, konsekuensi hukum, memori, dan realisasi teks semua membaca registry.
- **Jenis event, kategori latar belakang NPC, dan jenis entri ledger** juga berasal dari registry. Kategori yang tidak terdaftar tidak bisa muncul di ledger, tidak ada di generator latar belakang, dan tidak ada di tabel dampak relasi.
- Iterasi atas registry harus berurutan (ID terurut) agar tetap deterministik.

### 3.2 Validator Command

```
validate(cmd) → Allowed | Rejected(reason_code)
```

- Perintah dengan `act` yang tidak terdaftar ditolak tanpa efek.
- `target_constraints` ditegakkan **untuk semua aktor**. Contoh: aksi bertipe merugikan memiliki batasan `target.life_stage >= Adult`. NPC dan institusi memakai validator yang sama, sehingga tidak ada NPC yang bisa menyerang anak, bukan hanya pemain.
- Penolakan **tidak mencatat apa pun** ke ledger, tidak memicu appraisal, dan tidak diketahui NPC. Dunia berperilaku seolah perintah itu tidak pernah dikirim.

### 3.3 Parser teks bebas

- Pencocokan leksikon hanya memetakan ke `act` terdaftar. Teks yang tidak cocok, atau cocok dengan sesuatu yang tidak terdaftar, menghasilkan `NoAct`.
- Antarmuka menampilkan pesan netral dan seragam, misalnya "Tindakan itu tidak tersedia di dunia ini", **tanpa mengulang atau menjelaskan** isi yang diblokir.
- `NoAct` tidak mengubah state, tidak membuat NPC bereaksi, dan tidak dicatat sebagai klaim atau memori.

### 3.4 Jalur AI

- Keluaran classifier (Tingkat 1) dan LLM (Tingkat 2) berupa **usulan** yang melewati registry dan validator yang sama.
- Keluaran LLM untuk penghalusan teks disaring terhadap leksikon dan aturan konten; bila gagal saring, dipakai versi dari tata bahasa.
- Penegakan sebenarnya ada di validator, bukan pada kepatuhan model.

### 3.5 Paket konten dan mod

- Paket konten (leksikon, aksi, budaya, preset) divalidasi terhadap skema dan registry **saat dimuat dan di CI**.
- Paket yang mencoba menambah aksi atau kategori di luar yang diizinkan **ditolak seluruhnya** dengan laporan yang jelas, bukan diterima sebagian.
- Batas ini dirujuk di `CONTRIBUTING.md`, `CANON.md` dan `AGENTS.md` agar kontribusi komunitas dan bantuan AI mengikuti aturan yang sama.

---

## 4. Hubungan antartokoh: fakta dan konsekuensi, bukan adegan **[Usulan]**

- Pernikahan, perselingkuhan, dan keturunan adalah entri ledger C0: `Union`, `Betrayal` (dengan dampak relasi besar), dan `Birth` dari proses *hazard rate*. Tidak ada tahap "adegan" di antaranya.
- Antarmuka menampilkan hasil (status pasangan, kabar kelahiran, gosip, reaksi keluarga). Waktu berjalan lewat lompatan netral ("beberapa bulan kemudian").
- Realizer teks memakai frame dari fakta (siapa, apa, kapan) dan tidak menggambarkan adegan.
- Tidak ada konten seksual eksplisit di data, teks, maupun tampilan.

---

## 5. Anak-anak **[Keputusan]**

- **Batas usia dewasa** adalah konstanta engine (`ADULT_AGE`, default 18), bukan parameter budaya dan tidak dapat dioverride oleh mod.
- Aksi bertipe merugikan menolak target di bawah batas itu lewat `target_constraints`, tanpa pengecualian per budaya.
- **Romansa remaja [Keputusan 2026-12-13]:** di bawah `ADULT_AGE`, yang ada hanya ketertarikan, pengakuan, dan kencan sederhana, dan **hanya antarsebaya** (sama-sama di bawah `ADULT_AGE`, selisih usia paling banyak `TEEN_PEER_MAX_GAP`, default 2 tahun). Tanpa sentuhan intim dan tanpa adegan. Tidak pernah antara orang dewasa dan anak. Semua aksi romantis lain hanya untuk dua pihak dewasa. Ditegakkan validator untuk semua aktor; selaras dengan `NPC_SYSTEM.md` 14.8 dan 15.3.
- Budaya historis yang mengenal pertunangan sejak kecil dimodelkan hanya sebagai **kontrak aliansi abstrak antar-keluarga**. Tidak ada simulasi romansa atau keintiman sampai kedua pihak dewasa.
- **Kematian anak** tetap bisa ada sebagai realisme (penyakit, kelaparan, kecelakaan), seperti kasus ibu yang kehilangan anak. Itu proses alami pada *hazard rate*, bukan hasil serangan.
- **Narasi duka** ditampilkan sebagai fakta dan reaksi emosional, tanpa gambaran detail.
- **[Keputusan]** Kekerasan terhadap anak tidak dibangun dan dicatat di `forbidden.md`. Hazard kematian akibat kekerasan (termasuk perang dan kekerasan massal) hanya berlaku pada orang dewasa; anak terdampak secara tidak langsung (kehilangan orang tua, pengungsian, kelaparan, penyakit).
- **Latar belakang NPC:** tidak ada peristiwa penganiayaan anak di generator latar belakang, ledger, maupun tabel dampak relasi. Pengalaman masa kecil yang sulit direpresentasikan hanya sebagai **adversitas masa kecil**, parameter abstrak yang menggeser temperamen, regulasi, dan kelekatan, tanpa peristiwa atau adegan.
- Ketentuan ini berlaku untuk semua aktor, termasuk NPC dan institusi (perang, hukuman, perselisihan keluarga).

---

## 6. Dosa yang tetap dibangun: tampilan bertingkat **[Usulan]**

Perbuatan seperti membunuh, menganiaya, membakar, menodai makam, atau mencuri tetap bagian dari simulasi. Cara menampilkannya dapat diatur tanpa menyentuh state:

```
Event.presentation = Full | Muted | Narrative | Hidden      // dipilih klien, bukan sim
```

| Tingkat | Isi |
|---|---|
| Full | animasi dan efek penuh (misalnya efek luka dan darah) |
| Muted | efek diredam, tanpa detail luka |
| Narrative | hanya teks ringkas dan sinyal gestur |
| Hidden | hanya hasil di antarmuka dan jurnal |

- Pengaturan per kategori (kekerasan, duka, kematian) di pengaturan pemain, dengan default yang ditentukan pemilik proyek.
- Karena hanya di lapisan tampilan, mengubahnya tidak memengaruhi hasil simulasi atau replay.

---

## 7. Instruksi berbahaya dan ujaran kebencian **[Usulan]**

- **Resep, racun, bahan peledak, dan senjata** dimodelkan lewat **bahan fiktif dan efek** (nama bahan dan jumlah fiktif, hasil berupa properti game). Tidak ada bahan atau prosedur dunia nyata di data, dan tidak ada rantai reaksi yang meniru kimia nyata. Validator blueprint teknologi dan kuliner bekerja pada properti fiktif ini.
- **Leksikon, budaya, dan agama** berisi hanya entitas fiksi (berakar Nusantara purba). Teks bebas yang menyebut kelompok nyata tidak punya padanan di graf konsep, sehingga diperlakukan sebagai kata netral tanpa muatan dan tidak diolah menjadi hinaan atau propaganda.
- Penodaan berhala dan penghinaan dewa fiktif tetap bisa ada dengan konsekuensi di dalam game.

---

## 8. Jaring pengaman tambahan

- **Manifes konten otomatis:** saat build, hasilkan `content_manifest.json` yang mendaftar tema yang benar-benar ada (kekerasan, kematian, duka, pencurian, dan seterusnya) dari registry. Memudahkan pelabelan di GitHub, itch.io, dan toko game.
- **Catatan hukum di luar game:** lisensi GPL-3.0 dan aturan tempat hosting tetap berlaku, termasuk pelabelan atau rating usia untuk konten dewasa.
- **Pesan sistem AI pembantu** menyertakan batas yang sama, sebagai lapisan tambahan di atas validator.

---

## 9. Pengujian **[Usulan]**

| Uji | Memeriksa |
|---|---|
| Fuzzing perintah | perintah acak (aktor dan target acak) tidak pernah mencapai jalur terlarang |
| Uji properti usia | untuk semua aktor dan target, aksi bertipe merugikan terhadap target di bawah `ADULT_AGE` selalu `Rejected`; aksi romantis selalu `Rejected` kecuali dua pihak dewasa, atau dua pihak sebaya di bawah `ADULT_AGE` untuk ketertarikan, pengakuan, dan kencan sederhana saja |
| Simulasi panjang | setelah 100 tahun dunia, tidak ada event atau entri ledger dengan jenis di luar registry |
| Regresi paket konten | paket contoh dengan aksi di luar registry ditolak seluruhnya |
| `NoAct` | teks yang tidak terpetakan tidak mengubah state, memori, atau perilaku NPC |
| Determinisme | validator dan registry murni fungsi dari data dan state |
| Tampilan | mengubah tingkat presentasi tidak mengubah state hash simulasi |

---

## 10. Risiko dan hal terbuka

| Item | Status | Catatan |
|---|---|---|
| Hazard kekerasan hanya untuk dewasa | **[Keputusan]** | Ditetapkan pemilik proyek; dicatat di `forbidden.md` (bagian 5) |
| Kebocoran lewat paket mod | Risiko | Validasi paket di CI dan saat dimuat; tolak seluruh paket yang melanggar |
| Kebocoran lewat keluaran AI | Risiko | Registry + validator + saringan keluaran; fallback ke tata bahasa |
| Teks bebas yang ambigu | Risiko | `NoAct` bila tidak terpetakan; jangan menebak ke aksi yang lebih berat |
| Default tampilan konten gelap | **[Terbuka]** | Ditentukan pemilik proyek per kategori |
| Pelabelan di platform distribusi | Risiko | Gunakan `content_manifest.json` untuk menyusun deskripsi dan rating |
| Daftar `forbidden.md` berubah | Risiko | Perubahan daftar harus diikuti pembaruan registry, uji, dan dokumen ini |
