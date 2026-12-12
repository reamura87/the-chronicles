# THE CHRONICLES — Grand Design

**Dokumen:** `THE_CHRONICLES_GRAND_DESIGN.md`
**Status:** Draf desain, merangkum diskusi arsitektur lanjutan
**Melengkapi:** `THE_CHRONICLES_ARCHITECTURE.md` (spesifikasi awal; belum ada di repo)

---

## 0. Cara membaca dokumen ini

Setiap keputusan diberi status:

| Tag | Arti |
|---|---|
| **[Keputusan]** | Sudah dipilih secara eksplisit oleh pemilik proyek |
| **[Usulan]** | Hasil diskusi desain, direkomendasikan tetapi belum dikunci |
| **[Terbuka]** | Belum diputuskan, perlu keputusan sebelum implementasi terkait |

Catatan penting:

- Semua angka, koefisien, dan contoh perhitungan adalah **ilustrasi hitungan manual**. Belum dikalibrasi dan belum dijalankan sebagai kode.
- Potongan kode (Rust/pseudo-kode/RON) adalah ilustrasi struktur, bukan implementasi teruji.
- Bahasa implementasi core belum diputuskan; pseudo-kode memakai sintaks mirip Rust hanya sebagai notasi.

---

## 1. Visi dan prinsip desain

The Chronicles adalah simulasi dunia dan kehidupan otonom yang open-source. Pemain memilih sendiri identitas dan jalan hidupnya, dunia terus berjalan tanpa pemain, dan kreasi pemain maupun NPC dapat mengubah budaya serta sejarah.

### 1.1 Prinsip dari spesifikasi awal **[Keputusan]**

1. Dunia tidak berpusat pada pemain.
2. Kehidupan biasa adalah pengalaman kelas satu.
3. Setiap NPC punya identitas individual yang persisten.
4. Simulasi berjalan mandiri.
5. Tindakan bermakna menghasilkan konsekuensi.
6. Budaya dan peradaban dapat berevolusi.
7. Kreativitas pemain dan NPC dapat mengubah dunia.
8. Karya kreatif punya representasi terstruktur dan persisten.
9. AI boleh membantu, tetapi tidak pernah menjadi otoritas atas state dunia.
10. Simulasi harus berfungsi tanpa layanan AI eksternal.
11. Rendering dan logika simulasi dipisahkan.
12. Optimasi performa tidak boleh merusak identitas individu dan konsistensi sejarah.

### 1.2 Prinsip tambahan dari diskusi lanjutan **[Usulan]**

13. **Fakta dijaga, detail direkonstruksi.** Level of detail boleh mengubah *bagaimana* sesuatu terjadi, tidak boleh mengubah *apakah* hal itu terjadi.
14. **Semua aktor memakai jalur yang sama.** Pemain, NPC, dan institusi sama-sama mengeluarkan `Command`. Pemain bukan kasus khusus.
15. **Emosi adalah keadaan kontinu.** Label emosi (marah, takut, dan sebagainya) hanya hasil turunan untuk tampilan, tidak pernah menjadi input keputusan.
16. **Kata adalah data.** Diksi, register, dan tabu adalah variabel simulasi, bukan sekadar teks tampilan.
17. **Dunia menyimpan kebenaran; ucapan hanyalah klaim.** Pemain dan NPC dapat mengubah apa yang dipercayai orang, bukan kenyataan itu sendiri.
18. **Kontrak keluaran AI.** Semua keluaran AI berupa *usulan* terstruktur yang divalidasi simulasi, dan yang diterima dicatat sebagai event agar replay tetap deterministik.

---

## 2. Keputusan arsitektur inti

| Aspek | Keputusan | Status |
|---|---|---|
| Simulasi NPC | Individual | **[Keputusan]** |
| Generasi dunia | Planet bulat | **[Keputusan]** |
| Arsitektur AI | Hibrid | **[Keputusan]** |
| Presentasi awal | Godot 2D | **[Keputusan]** |
| Model simulasi | Dunia otonom | **[Keputusan]** |
| Pengembangan | Open-source, kontribusi komunitas | **[Keputusan]** |
| Bentuk core | Library headless dengan API berbasis pesan | **[Usulan]** |
| Model waktu | Multi-rate + discrete event | **[Usulan]** |
| Grid planet | Geodesik hierarkis | **[Usulan]** |
| Dialog | Berbasis aksi sosial terstruktur + leksikon, tanpa LLM sebagai syarat | **[Usulan]** (arah dipilih, LLM dinilai terlalu riskan secara device) |
| Ekspresi potret | `FaceParams` kontinu | **[Keputusan]** |

---

## 3. Arsitektur sistem

### 3.1 Simulasi sebagai fungsi murni **[Usulan]**

```
(State, Commands) → (State', Events)
```

- **Core** berjalan *headless* dan tidak mengetahui keberadaan Godot.
- **Client** (Godot) mengirim `Command`, menerima aliran `Event`, dan membaca `Snapshot`/`Query`.
- NPC, institusi, dan pemain memakai jalur Command yang sama.

**Batas Godot ↔ core.** Core berupa library in-process (misalnya lewat GDExtension), tetapi API-nya dirancang seolah berada di proses lain: hanya pesan (command/event/query), tanpa berbagi pointer atau objek. Dengan begitu server headless, benchmark 100 tahun, dan klien 3D/VR kelak hanyalah klien baru, bukan refactor.

### 3.2 Peta modul

```
┌────────────────────── Klien (Godot / lainnya) ──────────────────────┐
│ Creative Canvas · Komposer dialog · Potret (FaceParams) · Peta lokal │
└───────────────▲──────────────────────────────┬───────────────────────┘
        Event / Snapshot / Query            Command
┌───────────────┴──────────────────────────────▼───────────────────────┐
│                         SIMULATION CORE (headless)                    │
│  Waktu & LOD ── Planet/Ekologi ── Ekonomi/Politik ── Budaya/Agama     │
│  NPC: afek · relasi · memori/belief · percakapan · riset              │
│  Kreativitas: blueprint · validator · variasi · difusi                │
│  Persistensi: snapshot + event log + catatan sejarah                  │
│  Antarmuka AI (provider-agnostik, boleh kosong)                       │
└───────────────────────────────────────────────────────────────────────┘
```

### 3.3 Model data: panas, hangat, dingin **[Usulan]**

| Kelas | Isi | Penyimpanan |
|---|---|---|
| Hot | posisi, kebutuhan, aktivitas saat ini | array kolom (ECS/struct-of-arrays), dipindai tiap tick |
| Warm | relasi, pekerjaan, keluarga | graf jarang, diakses saat ada event |
| Cold | biografi, memori lama, riwayat | record, dibaca saat dibutuhkan (dialog, UI, retrieval) |

- Identitas NPC memakai **ID persisten 64-bit**, bukan indeks array, agar stabil lintas save dan lintas LOD.
- Institusi (pemerintah, agama, bisnis) adalah **entitas aktor** dengan antarmuka keputusan yang sama seperti NPC, bukan sistem global terpisah.

### 3.4 Persistensi **[Usulan]**

- **State otoritatif:** snapshot biner berkala + log command/event sejak snapshot terakhir.
- **Catatan sejarah:** tabel terindeks (SQLite untuk tahap awal) berisi event bermakna, biografi, dan provenance, dibaca UI dan "sejarawan dunia".
- Event sourcing penuh untuk 10.000 NPC × 100 tahun akan membengkak. Log hanya mencatat event bermakna; detail rutin diringkas.
- Keluaran AI yang diterima dicatat sebagai event.

### 3.5 Ekstensibilitas **[Usulan]**

- Konten (spesies, budaya, pekerjaan, aksi sosial, leksikon, tata bahasa, preset) sebagai **data bersekema dan ber-versi** (RON/JSON).
- Untuk aturan yang tidak bisa dinyatakan sebagai data, pertimbangkan plugin berbasis **WASM**: terisolasi, aman bagi kontribusi komunitas, dan lebih mudah dijaga deterministik daripada skrip bebas.

---

## 4. Determinisme **[Usulan]**

Tiga penyebab utama kerusakan determinisme dan penangkalnya:

1. **Urutan eksekusi memengaruhi RNG.** Gunakan RNG *counter-based* dengan stream turunan dari `(seed, subsistem, entity_id, tick/event_id)`. Hasil tidak bergantung pada urutan pemrosesan sehingga paralelisme aman.
2. **Iterasi hash map.** Dilarang di jalur simulasi; gunakan struktur terurut atau ID terurut.
3. **Float lintas platform.** Gunakan integer/fixed-point untuk ekonomi dan logika diskret. Float boleh untuk generasi dunia dan fisika, tetapi diuji lewat *state hash* per tick (golden hash di CI).

Paralelisme berbasis fase: setiap sistem membaca state beku, menulis ke buffer command, lalu buffer di-*commit* dalam urutan tetap.

Target determinisme adalah **determinisme terhadap log command**, bukan invariansi terhadap jadwal LOD.

---

## 5. Waktu, LOD, dan materialisasi NPC

### 5.1 Prinsip **[Usulan]**

Data dibagi dua:

- **Fakta (ledger):** identitas, silsilah, relasi bermakna, pekerjaan, tempat tinggal, kepemilikan, kondisi kesehatan, peristiwa penting, kepribadian, tujuan. Tidak boleh hilang atau berubah akibat LOD.
- **Detail (ephemeral):** posisi tepat, kebutuhan sesaat, suasana hati, aktivitas, percakapan sepele. Boleh dibuang saat turun resolusi dan dibangkitkan ulang saat naik.

**Proses peristiwa hidup memakai semantik yang sama di semua level.** Kematian, kelahiran, pernikahan, ganti pekerjaan, dan migrasi dimodelkan sebagai proses berbasis *hazard rate* yang dijadwalkan sebagai event, bukan aturan berbeda per level.

### 5.2 Tingkat fidelitas

| Level | Isi | Dipakai untuk |
|---|---|---|
| **F0 Penuh** | Per-tick: gerak, aksi, dialog, persepsi, memori episodik detail | NPC di sekitar pemain, adegan aktif |
| **F1 Jadwal** | Aktivitas harian dari template; posisi adalah fungsi `(npc, waktu)` | Kota/desa yang "hidup" tetapi tidak dilihat langsung |
| **F2 Event** | Hanya proses peristiwa hidup dan drift relasi per periode | Sebagian besar dunia |
| **F3 Laten** | Hanya agregat kohort; individu diturunkan deterministik dari `(seed, wilayah, indeks)` | Hanya bila skala melampaui ratusan ribu |

Untuk target 10.000 NPC, F2 untuk semua orang sudah murah; F3 tidak diperlukan di tahap awal. Individu laten yang berinteraksi "dipromosikan" dan identitasnya dicatat permanen.

### 5.3 Alokasi fidelitas

```
priority(npc) = max over sources of weight(source) * decay(distance(source, npc))
```

Sumber minat: fokus pemain, entitas yang diamati, kerabat dan kenalan dekat pemain (jarak di graf sosial), pihak dalam komitmen aktif, institusi dalam krisis, dan penanda manual.

- Alokasi memakai **anggaran**: isi slot F0 sampai kuota, lalu F1, sisanya F2.
- **Histeresis** (ambang naik lebih rendah dari ambang turun, plus waktu tunggu minimum) mencegah NPC berkedip antar-level.

### 5.4 Simulasi kasar

- Peristiwa hidup dijadwalkan dengan waktu yang disampel dari hazard rate memakai RNG berkunci `(npc_id, jenis_proses, nomor_urut)`. Event dibatalkan dan disampel ulang saat kondisi berubah.
- Relasi bergerak lewat *drift* per periode.
- Memori hanya terbentuk dari event yang cukup *salient*; sisanya menjadi ringkasan semantik.
- Komitmen multi-langkah (membangun rumah, merantau) menjadi **event kelanjutan**.

### 5.5 Materialisasi (naik resolusi)

1. Muat fakta dari ledger dan hitung selang waktu sejak simulasi halus terakhir.
2. Bangkitkan dalam urutan dependensi dan **per kelompok**: tempat → rumah tangga → tempat kerja → individu → keramaian.
3. Rekonstruksi detail dari fungsi deterministik dengan seed `(npc_id, epoch_materialisasi)` (posisi, kebutuhan, suasana hati, aktivitas).
4. Patuhi catatan "detail yang pernah teramati" agar tidak ada kontradiksi.
5. **Aturan komit:** detail yang dibangkitkan bebas sampai ada yang mengamatinya secara bermakna; begitu pemain melihat atau berinteraksi, detail relevan di-*commit* ke ledger (mencegah retcon).

### 5.6 Dematerialisasi (turun resolusi)

- Tulis delta ledger untuk semua yang bermakna.
- Konsolidasi memori episodik berkadar salience rendah menjadi ringkasan semantik, dengan provenance dipertahankan.
- Ubah rencana berjalan dan **thread terbuka** menjadi event kelanjutan.
- Ubah janji dan komitmen dengan pemain menjadi event keras yang menjamin NPC naik resolusi tepat waktu.
- Buang posisi, kebutuhan sesaat, dan aktivitas.

### 5.7 Interaksi lintas level dan sinkronisasi

- **Promosi lazy:** command yang menargetkan NPC F2 mempromosikannya, dengan batas kedalaman dan anggaran.
- **Layanan abstrak:** pasar punya stok dan kapasitas dari ekonomi kasar; pedagang spesifik baru dimaterialisasi bila diperlukan.
- **Satu jam global, langkah berbeda:** langkah kasar suatu wilayah tidak boleh melebihi latensi minimum antar-wilayah (waktu tempuh surat, pedagang, pengungsi), mengikuti prinsip *conservative parallel DES*.
- **Fast-forward** berarti seluruh dunia turun ke F2 dengan langkah besar.

### 5.8 Kontrak subsistem

```rust
trait LodParticipant {
    fn summarize(live: &LiveState)                      -> FactsDelta;
    fn expand(facts: &Facts, rng: &mut Rng, t: Time)    -> LiveState;
    fn advance_coarse(facts: &Facts, dt: Duration, rng) -> Vec<Event>;
}
```

Setiap subsistem (gerak, kebutuhan, relasi, memori, belief, ekonomi) mengimplementasikan ketiganya. LOD manager hanya memanggil, tidak tahu isinya.

---

## 6. Planet dan generasi dunia

### 6.1 Representasi **[Usulan]**

Grid lintang-bujur memiliki distorsi kutub dan sel tidak seragam. Gunakan **grid geodesik hierarkis** (ikosahedral atau cube-sphere, ala H3/HEALPix):

- **Level kasar:** geologi, iklim, hidrologi, biome.
- **Level halus:** peta lokal untuk gameplay, dibangkitkan *on demand* dari seed + data sel induk, ditambah **delta** untuk perubahan (bangunan, erosi, tanaman).
- Godot 2D hanya menampilkan jendela lokal pada bidang singgung. Wrap-around dan circumnavigation diselesaikan di core.

### 6.2 Pipeline generasi

Geologi → hidrologi → iklim → biome → ekologi → populasi → peradaban → sejarah, dimodelkan sebagai **DAG** dengan artefak ber-versi dan ter-cache, agar perubahan algoritma iklim tidak memaksa regenerasi geologi. Seed menentukan kondisi awal saja; perubahan sesudahnya dicatat sebagai state persisten.

### 6.3 Keputusan skala **[Terbuka]**

Planet berskala Bumi membuat 20 pemukiman terlalu jarang. Pertimbangkan skala terkompresi agar perjalanan keliling dunia tetap masuk akal.

---

## 7. Sistem NPC: afek, appraisal, dan tindakan

Sasaran: setiap NPC bereaksi berbeda terhadap kejadian yang sama (diam, bertanya, lari, menangis, membalas) sebagai hasil waktu, lingkungan, budaya, latar belakang, dan kesehatan mental, bukan enum emosi.

### 7.1 Lima lapisan data **[Usulan]**

| Lapisan | Perubahan | Isi |
|---|---|---|
| Temperamen dan sifat | Sangat lambat | sensitivitas ancaman, impulsivitas, empati, keterbukaan, kebutuhan afiliasi, gaya kelekatan, skeptisisme |
| Latar belakang | Hanya bertambah | pengasuhan, kehilangan, adversitas masa kecil (parameter abstrak, bukan peristiwa), pengalaman kekerasan saat dewasa, status ekonomi (ledger) |
| Budaya | Lambat, per komunitas | norma kehormatan, deferensi, legitimasi kekerasan, aturan ekspresi emosi, norma mencari bantuan, norma pengungkapan diri |
| Kesehatan mental | Menengah | beban stres, kapasitas regulasi, baseline suasana hati, sensitisasi trauma, dukungan sosial, kualitas tidur |
| Keadaan sesaat | Cepat | valence, arousal, dominance, kelelahan, kebutuhan, konteks sekitar |

Kondisi seperti depresi atau trauma tidak berupa flag; ia muncul dari kombinasi parameter. Nama hanya label turunan bila game memerlukannya.

### 7.2 Alur dari kejadian ke reaksi

```
Persepsi → Appraisal → Update afek → Bangkitkan opsi → Pilih tindakan → Eksekusi → Belajar
```

**Appraisal** (berbasis *belief* NPC, bukan kebenaran dunia):

```
threat_eff   = clamp(threat_raw * (1 + 0.5 * sensitization(trigger)))
intent       = belief(actor.intentional)
norm_viol    = culture.norm_distance(event)
fight_pot    = f(strength_rel, allies_nearby, weapon, injury)
escape_pot   = f(exits, speed_rel, mobility)
support_pot  = f(known_allies_in_range, authority_trust)
arousal      = clamp(0.5*threat_eff + 0.3*novelty + 0.2*norm_viol + stress_carry)
valence      = -(0.6*threat_eff + 0.4*unfairness) + mood_baseline*0.3
```

Dimensi: relevansi, kebaruan, niat, pelanggaran norma, keadilan, potensi melawan/kabur/mencari bantuan (dipisah), ekspektasi pengulangan, dan relevansi pelaku. Untuk aksi sosial ditambah: `face_threat`, `intimacy_claim`, `power_claim`, `humor_fit`, `reciprocity_expectation`, `register_mismatch`, `taboo_offense`, `accommodation`, `comprehension`.

### 7.3 Dorongan (drive)

| Drive | Rumus (ilustrasi) |
|---|---|
| retaliate | `intent * (0.4*unfair + 0.3*norm_viol + 0.3*honor) * (1 - 0.5*agreeableness)` |
| protect | `threat_eff * (0.5 + 0.5*threat_sensitivity)` |
| appease | `threat_eff * (1 - fight_pot) * dependence_on_actor` |
| seek_help | `threat_eff * support_pot * help_seeking_norm` |
| understand | `novelty * (1 - 0.5*threat_eff) * openness * (1 - arousal)` |
| express | `arousal * abs(valence) * (1 - regulation)` |

### 7.4 Repertoar tindakan dan utilitas

Tindakan didefinisikan sebagai **data** (matriks "melayani" per drive):

| Tindakan | retaliate | protect | appease | seek_help | understand | express | Kelayakan |
|---|---|---|---|---|---|---|---|
| freeze | 0 | 0.5 | 0.1 | 0 | 0 | 0.1 | 1 |
| flee | 0 | 1.0 | 0 | 0 | 0 | 0 | escape_pot |
| fight | 1.0 | 0.4 | 0 | 0 | 0 | 0 | fight_pot |
| cry | 0 | 0 | 0.2 | 0.3 | 0 | 1.0 | 1 |
| ask_why | 0 | 0 | 0.2 | 0 | 1.0 | 0 | 1 |
| appease | 0 | 0.3 | 1.0 | 0 | 0 | 0 | 1 |
| call_help | 0 | 0 | 0 | 1.0 | 0 | 0 | support_pot |

```
U(a) = feasibility(a) * Σ_k drive_k * serves[a][k]
       - display_cost(a, audience, culture) - risk_cost(a) + habit(a)

T    = 0.15 + 0.5 * arousal * impulsivity * (1 - regulation)
P(a) = softmax(U(a) / T)          // RNG berkunci (npc_id, event_id)
```

- `display_cost` mewakili aturan ekspresi budaya (menangis di depan umum, lari dari tantangan).
- `habit` adalah bias kecil dari tindakan yang dulu berhasil bagi NPC itu.
- Reaksi adalah **urutan**: evaluasi ulang tiap 0,5 sampai 1 detik. Contoh: membeku → menangis → lari.

### 7.5 Contoh ilustrasi: pemain memukul di depan umum

Dua profil (hitungan manual, tidak dikalibrasi):

| Tindakan | P untuk NPC A (budaya kehormatan, impulsif, ada teman) | P untuk NPC B (riwayat trauma, tanpa dukungan) |
|---|---|---|
| fight | ~37% | ~2% |
| freeze | ~20% | ~31% |
| flee | ~8% | ~26% |
| cry | ~9% | ~23% |
| appease | ~6% | ~11% |
| ask_why | ~11% | ~4% |
| call_help | ~8% | ~3% |

Bahkan NPC yang paling cenderung membalas hanya memukul balik sekitar sepertiga waktu.

### 7.6 Jalur cepat dan lambat

- **Cepat (detik):** appraisal → reaksi segera. Meninggalkan jejak (grievance, luka, ketakutan terkondisi).
- **Lambat (menit sampai tahun):** deliberasi, tujuan, rencana (dendam, pelaporan, pemulihan). Membaca jejak tadi.

### 7.7 Pembelajaran dan perubahan sifat

Kejadian berulang menggeser parameter lambat dengan batas dan arah yang bergantung profil: *learned helplessness*, pengerasan, sensitisasi, atau peningkatan resiliensi. Sensitisasi disimpan sebagai asosiasi di memori (tempat, suara, atau orang yang terkait peristiwa traumatis memicu appraisal lebih keras).

### 7.8 Rekayasa wajib **[Usulan]**

1. **Keterjelasan:** setiap keputusan menyimpan jejak singkat (appraisal utama, faktor pendorong/penahan, opsi terpilih).
2. **Keterbacaan:** reaksi harus punya sinyal (gestur, ekspresi, nada) agar tidak terasa acak.
3. **Kopling sedikit-ke-banyak:** setiap modulator menyentuh maksimal dua suku rumus.
4. **Tes populasi dan sensitivitas:** lihat Bagian 13.
5. **LOD:** pipeline penuh hanya untuk F0/F1; pada F2 yang bergerak adalah grievance, vektor relasi, dan parameter kesehatan mental per periode.
6. **Konten sensitif:** karena sistem memodelkan kekerasan, trauma, dan kehilangan secara realistis, sediakan pengaturan konten dan penanda tema. Model kesehatan mental diperlakukan sebagai dinamika, bukan stereotip.

---

## 8. Hubungan, dendam, dan ikatan traumatis

### 8.1 Relasi sebagai vektor **[Usulan]**

```
Relasi { kepercayaan, afeksi, takut, dendam, ketergantungan, hormat, persepsi_kuasa }
```

### 8.2 Grievance dan dendam

```
Grievance { target, intensitas, atribusi(disengaja?), kerugian,
            dipikirkan_berulang, waktu_terakhir_dipicu }
```

- Intensitas naik lewat rumination (dipicu mengingat, melihat pelaku, diejek) dan turun lewat peluruhan, dukungan sosial, permintaan maaf, perubahan hidup.
- Grievance menjadi **tujuan balas dendam** bila intensitas tinggi, ada peluang (kekuatan relatif, sekutu), norma budaya membolehkan, dan sifat mendukung.
- Rencana dibuat dengan GOAP dan dijadwalkan sebagai event kelanjutan, sehingga balas dendam bertahun-tahun kemudian murah dan konsisten dengan LOD.
- Jalur sebaliknya: pemaafan, rekonsiliasi, pengalihan ke target lain.

### 8.3 Ikatan traumatis (Stockholm syndrome)

Tidak diimplementasikan sebagai status, tetapi muncul ketika kondisi berikut berkumpul:

- asimetri kuasa tinggi dan NPC tak bisa pergi,
- ketergantungan (makanan, tempat tinggal, perlindungan) pada pelaku,
- isolasi sosial,
- penguatan acak (kekerasan bercampur kebaikan),
- disonansi kognitif yang memicu rasionalisasi,
- gaya kelekatan dan riwayat yang rentan.

Afeksi dan ketakutan dapat naik bersamaan. NPC lain dengan dukungan, jalan keluar, atau norma budaya berbeda akan melapor, kabur, atau membalas.

### 8.4 Sosial: pertemanan, inklusif/eksklusif, "baik/jahat"

- **Pertemanan** = paparan berulang × kecocokan nilai × timbal balik × kebutuhan afiliasi, dikurangi hambatan (kecemasan sosial, pengkhianatan, norma kelompok).
- **Inklusif/eksklusif** adalah hasil gaya kelekatan, riwayat, temperamen, dan budaya.
- **Tidak ada alignment baik/jahat.** Perilaku merugikan muncul dari empati rendah, kebutuhan mendesak, kesempatan, pembenaran moral, dan tekanan kelompok. "Jahat" adalah penilaian pengamat berdasarkan belief mereka, sama seperti reputasi.

---

## 9. Interaksi dan dialog

### 9.1 Masalah dan pendekatan **[Usulan]**

Menu yang mendaftar tiap aksi tumbuh secara perkalian (aksi × konteks × nada). Solusinya: pisahkan **niat**, **input**, dan **tampilan**.

```
INPUT (komposer/saran/teks bebas/aksi dunia) → SocialAct → SIMULASI
                                                              ↓
                       SocialAct balasan + keadaan afektif NPC
                              ↓                       ↓
                      Realisasi teks            Ekspresi potret
```

### 9.2 SocialAct

```
SocialAct {
  actor, target,
  act:     Greet | Ask | Tell | Request | Command | Offer | Promise | Threaten |
           Insult | Compliment | Joke | Flirt | Confess | Apologize | Forgive |
           Gossip | Persuade | Deceive | Comfort | Refuse | Invite | Trade | Claim ...
  topic:   Proposition / benda / orang / tindakan (opsional)
  manner:  { warmth, dominance, directness, humor, intensity }   // -1..1
  channel: Speech | Gesture | Touch | Gift | Physical
  diction: DictionProfile
}
```

Puluhan jenis aksi ditambah beberapa parameter nada menutup berteman, bermusuhan, bercanda, romantis, dan menyuruh. "Menyuruh dengan ramah" dan "menyuruh dengan mengancam" adalah satu `Command` dengan `manner` berbeda. NPC memakai struktur yang sama saat membalas atau berinteraksi dengan NPC lain; pada LOD rendah interaksi NPC↔NPC berjalan sebagai SocialAct tanpa teks.

### 9.3 Lapisan input

1. **Saran kontekstual (3–6 pilihan)**, diranking dari tahap hubungan, mood NPC, topik terakhir, budaya, dan kejadian terbaru.
2. **Penjelajah kata kerja** dengan kategori dan pencarian cepat.
3. **Pengubah nada** (lembut, tegas, bercanda, menusuk).
4. **Aksi dunia** (memukul, memberi, menyentuh) lewat menu konteks karakter.
5. **Teks bebas (opsional)**: pencocok leksikon mendeteksi leksem bertanda dan membangun profil diksi; chip pratinjau menampilkan hasil dan pemain mengonfirmasi.

Semua opsi sosial tetap tersedia; petunjuk risiko berasal dari pengetahuan pemain sendiri, dan konsekuensi nyata datang dari simulasi.

### 9.4 Diksi sebagai variabel simulasi

Kata atau frasa peka-sosial disimpan sebagai **leksem** bertanda:

```
Lexeme {
  concept,                           // makna, terlepas dari bentuk
  surface: { dialect_id → string },
  register: 0..1,                    // 0 = kasar/akrab, 1 = sangat halus/hormat
  social_marker: Peasant | Warrior | Noble | Priest | Child | Elder | Neutral,
  warmth: -1..1, intimacy: 0..1, vulgarity: 0..1,
  taboo: { culture_id → severity },
  metaphor_domain: Nature | Hunt | Sacred | Body | Craft | None,
  era_min
}
```

Cakupan awal 300–1.000 leksem per paket bahasa cukup untuk sapaan, kata ganti, istilah kekerabatan, penanda permintaan, partikel kesopanan, panggilan sayang, hinaan, kata tabu, eufemisme, dan metafora. Kata konten lain boleh netral. Gaya bahasa bertingkat (seperti ngoko/krama) dimodelkan sebagai satu `concept` dengan beberapa `surface` berregister berbeda. Untuk budaya prosedural, bentuk tulis dibangkitkan generator fonotaktik, sedangkan fitur sosial berasal dari parameter budaya.

**Profil diksi pada ucapan:**

```
diction: { register_level, address_form, honorific_use(Correct|Absent|Wrong),
           vulgarity, directness, hedging, taboo_hits[], dialect_markers, metaphor_domain }
```

**Mekanisme penilaian oleh NPC:**

- **Ketidaksesuaian register:**
  ```
  expected    = f(status_gap, relationship, setting, audience)
  delta       = actual_register - expected
  face_threat = max(0,-delta) * (0.5 + 0.5*status_gap) * (0.6 + 0.4*audience) * culture.deference
  ```
  Terlalu rendah dibaca kurang ajar; terlalu tinggi bisa dibaca sindiran, penjilat, atau menjaga jarak.
- **Tabu:** `offense = Σ severity(culture) * conservatism * context * (1 - intimacy)`. Budaya juga memiliki skrip pendekatan (misalnya merayu tidak langsung lewat metafora alam), sehingga `directness` dan `metaphor_domain` ikut dinilai.
- **Akomodasi:** memakai dialek dan idiom yang sama menaikkan afeksi dan kepercayaan; berlebihan dibaca ejekan.
- **Pemahaman:** jarak dialek dan kosakata asing menurunkan `comprehension`; salah paham menjadi sumber konflik atau komedi.

**Kompetensi bahasa pemain:** pemain hanya melihat register dan kosakata yang dikuasai karakternya, dan dapat terpeleset (`honorific_use = Wrong`) bila kompetensi rendah. Pemain dapat belajar kosakata dan register baru lewat pengalaman.

### 9.5 NPC berbicara: idiolek

```
Idiolect { formality_bias, verbosity, directness_bias, favored_variants[concept→lexeme],
           fillers, catchphrases, metaphor_domain_weights, taboo_avoidance,
           dialect_id, vocab_size, sentence_pattern_weights }
```

Dibangkitkan dari latar belakang dan seed `npc_id`, lalu disesuaikan `manner` dan keadaan afektif (marah memendekkan kalimat, takut menambah hedging). Karena kata adalah data, **kata dapat menyebar** lewat sistem difusi budaya: slang baru, divergensi dialek antar-desa, kata yang menjadi tabu atau halus antar generasi.

### 9.6 Realisasi teks

- **Perencanaan isi** dari belief store NPC (hanya yang ia ketahui, dengan sumbernya).
- **Realisasi permukaan** oleh generator berbasis tata bahasa dengan slot yang dikondisikan register budaya dan zaman, idiolek, afek, hubungan, dan memori template yang baru dipakai.
- **Frame realizer** mengubah proposisi menjadi kalimat dengan penanda **evidensialitas** dari provenance ("kulihat sendiri", "katanya", "kudengar dari ...").
- **Narasi gestur** sebagai kanal tersendiri, diturunkan dari tubuh dan afek.
- Teks tidak pernah mengubah state.

### 9.7 Ekspresi potret **[Keputusan]**

Potret dihasilkan prosedural tanpa aset gambar manual. Ekspresi dikendalikan parameter kontinu:

```
FaceParams { brow_height, brow_tilt, brow_furrow, eye_open, gaze_x, gaze_y,
             mouth_curve, mouth_open, mouth_tension, cheek_flush, tear, head_tilt }
```

Pemetaan tiga lapis:

1. **Basis** dari afek (`valence/arousal/dominance`).
2. **Modifier dari aksi** (seringai saat bercanda, tatapan turun saat menolak).
3. **Penekanan budaya:** aturan ekspresi mengurangi ekspresi tampak, sebagian "bocor" lewat mikro-ekspresi (rahang kaku, kedipan cepat).

Tambahan: inersia per parameter, kedipan, mikro-gerak mata, napas. Implementasi disarankan lewat mesh deformasi 2D atau shader pada layer wajah, bukan sprite per ekspresi.

---

## 10. Pengetahuan, percakapan, klaim, dan riset

### 10.1 Fondasi **[Usulan]**

```
Proposition { kind: Event|State|Relation|Causal|Capability|Invention,
              subject, predicate, object, polarity, magnitude, time, causes[] }

Belief  { prop, confidence, provenance(lihat/dengar/simpulkan, dari siapa),
          learned_at, salience, valence, sensitivity, thread: Open|Closed }

Claim   { prop, speaker, listener, time, truth_hidden }
```

Dunia menyimpan **kebenaran**. Ucapan adalah klaim. Reputasi tidak disimpan, tetapi dihitung dari belief pengamat tentang seseorang. SocialAct tambahan: `Tell(prop)`, `Ask(prop)`, `Claim(prop)`.

### 10.2 NPC membuka topik

```
topic_score = salience * stake(NPC, prop) * relevance(listener, prop)
              * appropriateness(context, culture) * disclosure_ok(prop)
```

- `stake` dari pekerjaan dan kondisi NPC (petani dan pedagang lebih peduli harga pangan).
- Event menyebar lewat graf sosial; NPC hanya membahas yang sampai kepadanya.
- **Atribusi kausal:** simulasi ekonomi mencatat penyebab guncangan besar (`price_delta ← event_id, pangsa`). NPC memegang `Causal` belief yang bisa benar, parsial, atau salah menurut lensa pekerjaan, pendidikan, dan budaya (pedagang: jalur dagang; petani: harga jatuh; pendeta: murka dewa).

### 10.3 Topik sensitif dan pengungkapan

Setiap belief membawa `sensitivity` yang diturunkan dari appraisal saat terbentuk (kehilangan, malu, rasa bersalah, rahasia).

```
willingness = σ( a1*trust + a2*intimacy + a3*need_to_share + a4*tact(manner, diction)
                 + a5*culture.disclosure_norm - a6*sensitivity*(1 - intimacy)
                 - a7*audience - a8*trigger_arousal )
```

Respons yang mungkin: menjawab penuh, menjawab sebagian atau dengan eufemisme, mengalihkan, diam, menangis, marah karena dicampuri, bertanya balik, atau berbohong. Penolakan adalah informasi yang dapat dibaca pemain (gestur, ekspresi). Pengungkapan diri timbal balik menaikkan keintiman; pertanyaan yang memicu trauma menaikkan sensitisasi dan menurunkan kepercayaan.

### 10.4 NPC bertanya kepada pemain

- **Thread terbuka:** belief tentang sesuatu yang masih berjalan (misalnya anak pemain sakit) dengan ekspektasi pembaruan. `followup_score = care * thread_age_factor * closeness`. Dijadwalkan sebagai event lanjutan agar konsisten dengan LOD.
- **Pertanyaan yang menuntut jawaban:** `Ask` membuat `PendingQuestion` dengan jendela waktu. Opsi jawaban pemain diisi dari **kebenaran dunia**, ditambah menghindar, menolak, atau berbohong. Tidak menjawab adalah aksi (`Ignore`) yang dibaca sesuai budaya.
- Kebohongan dicatat sebagai `Claim`. Bila NPC kemudian mendapat belief yang bertentangan dari sumber lain, terjadi deteksi dusta: kepercayaan dan reputasi turun.

### 10.5 Klaim bebas dan penemuan

**Batasan jujur:** tanpa model ML, sistem tidak memahami kalimat bebas arbitrer. Tiga jalur yang andal:

1. **Komposer teknologi** (bagian Creative Canvas): klaim disusun dari konsep (bahan, proses, alat, prinsip) menjadi *Technology Blueprint*.
2. **Pencocokan kata kunci** ke graf konsep untuk teks bebas.
3. **Klaim fantastis/tak terurai:** tetap menghasilkan reaksi sosial (bingung, tawa, dianggap gila) tanpa efek teknologis.

**Penilaian kredibilitas:**

```
logit(b') = logit(prior) + w1*cred(speaker) + w2*evidence + w3*group_belief
            + w4*benefit_to_NPC - w5*skepticism*implausibility
```

`prior` dan `implausibility` berasal dari jarak klaim ke model dunia NPC dan kecocokan dengan agama serta tradisi.

**Penelitian tidak membutuhkan kepercayaan:**

```
EV = b * benefit - cost(experiment)       // eksperimen bila EV > 0
```

Contoh ilustrasi (klaim "batu merah bisa dilebur jadi logam", `prior=0,05`): dukun skeptis ~3,5% yakin dan EV negatif (memarahi atau melapor); pengrajin penasaran ~10% yakin dengan EV positif (mencoba); pengikut yang mengagumi ~18% yakin (menyebarkan sebagai rumor).

Tindakan reaksi: Laugh, Scold, Dismiss, AskEvidence, Believe, Investigate, Report, Exploit.

**Dari klaim ke kemajuan teknologi:**

```
IdeaSeed        { claim, concept_graph, originator, cred }
ResearchProject { owner, hipotesis, syarat: bahan/alat/pengetahuan/keterampilan,
                  progres, percobaan }
```

- Tiap percobaan diselesaikan oleh **validator domain** (sifat bahan, fisika sederhana) dengan RNG berkunci `(npc, proyek, percobaan)`.
- Hasil: gagal (NPC belajar mengapa, mungkin menemukan prasyarat), sebagian (varian), berhasil, atau penemuan tak disengaja.
- Tidak ada gerbang era kaku, tetapi biaya prasyarat membuat lompatan tidak gratis.
- **Teknologi adalah pengetahuan yang dipegang manusia**, bukan buka-kunci global; dapat hilang bila pemegangnya meninggal. Penyebarannya memakai model difusi budaya, dengan perlawanan institusi agama atau politik.
- Provenance menyimpan garis keturunan ("ide berasal dari klaim pemain pada waktu T").

---

## 11. Sistem kreatif dan evolusi budaya

(Memperluas Bagian 7–9 spesifikasi awal.)

### 11.1 Creative Blueprint **[Usulan penguatan]**

- **Content-addressed:** ID blueprint = hash isinya; turunan dilacak sebagai DAG (`parent_hash`), sehingga provenance dan silsilah gaya gratis.
- **Skema bertipe per kategori** (arsitektur, kuliner, busana, objek, teknologi) dengan inti umum: komponen, parameter, batasan, material, rentang variasi.
- **Validator sebagai plugin per domain**, semua mengembalikan `valid | valid-dengan-penyesuaian | ditolak + alasan`.
- **Variasi** adalah fungsi murni `(blueprint, seed_lokal, konteks) → instans` dalam rentang parameter blueprint.
- **Editor:** pendekatan komponen/parametrik jauh lebih andal daripada menginterpretasi gambar bebas; gambar bebas menjadi lapisan opsional yang hasilnya tetap wajib lolos validator.

### 11.2 Difusi dan adopsi budaya **[Usulan]**

- Keputusan adopsi = utilitas pribadi (estetika, biaya, manfaat, kesesuaian budaya) + pengaruh sosial (model *threshold* atau Bass).
- Adaptasi lokal = mutasi parameter blueprint terhadap material dan teknologi setempat, menghasilkan turunan baru di DAG.
- "Gaya khas kota X" dapat dianalisis sebagai klaster turunan blueprint.
- Mekanisme yang sama menyebarkan **kata**, **teknologi**, dan **tren**.

### 11.3 Ekonomi kreatif dan kepemilikan

Sesuai spesifikasi awal: kepemilikan, lisensi, penyalinan, dan atribusi sebagai aturan dunia yang dapat dikonfigurasi dan berbeda antar-masyarakat.

---

## 12. Lapisan AI hibrid

### 12.1 Tingkat keputusan NPC **[Usulan]**

1. **Utility AI** untuk keputusan harian (hampir semua NPC, hampir sepanjang waktu).
2. **GOAP/HTN** untuk rencana multi-langkah (membangun rumah, merantau, balas dendam).
3. **LLM** hanya untuk dialog dan interpretasi kreatif opsional, tidak untuk loop simulasi.

### 12.2 Tiga tingkat teknologi dialog

| Tingkat | Isi | Biaya | Status |
|---|---|---|---|
| 0 | Leksikon + tata bahasa + komposer, tanpa ML | Mikrodetik, ukuran KB | Fondasi, wajib |
| 1 | Classifier kecil untuk teks bebas → usulan SocialAct | Beberapa MB | Opsional |
| 2 | LLM lokal/API hanya untuk memperhalus kalimat | Besar | Opsional, tidak mengubah state |

### 12.3 Aturan untuk semua keluaran AI

- Berjalan asinkron, tidak memblokir tick.
- Keluaran = `Proposal` terstruktur → divalidasi → menjadi Command.
- Yang diterima **dicatat sebagai event** (syarat replay deterministik).
- Antarmuka provider generik: lokal, API, atau *null-provider* yang mengembalikan "tidak ada saran".

---

## 13. Pengujian dan benchmark

**Determinisme dan LOD**

- **Round-trip fakta:** `facts → expand → summarize` tidak boleh mengubah fakta (property test).
- **Ekuivalensi statistik:** populasi yang sama di F0 dan F2 selama beberapa dekade menghasilkan distribusi usia kematian, usia menikah, jumlah anak, dan mobilitas pekerjaan yang setara dalam toleransi.
- **Konsistensi observasi:** lihat NPC, pergi, kembali; detail yang di-commit harus sama.
- **Ketergantungan pengamat:** jalur kamera berbeda tanpa intervensi pemain idealnya menghasilkan fakta identik di wilayah tak tersentuh (target, selisih harus terukur dan terjelaskan).
- **Ketahanan batas:** NPC di tepi zona tidak menimbulkan event ganda atau hilang.
- **State hash per tick** (golden hash lintas platform di CI).

**Sistem NPC dan dialog**

- **Tes populasi:** satu kejadian ke 1.000 NPC berprofil beragam; reaksi harus beragam, berkorelasi masuk akal (riwayat paparan kekerasan atau adversitas naik → membeku/lari naik; honor naik → melawan naik), dan tidak didominasi satu reaksi.
- **Uji sensitivitas:** perturbasi tiap input ±10%; distribusi reaksi berubah halus, tidak melompat.
- **Variasi teks:** ukur pengulangan (n-gram unik per 1.000 dialog) dan tulis ulang template yang paling sering muncul.
- **Klaim:** klaim yang sama ke 1.000 NPC harus menghasilkan campuran tawa, penolakan, keraguan, dan sedikit peneliti.
- **Thread dan klaim di LOD:** thread yang tersimpan saat NPC diturunkan harus muncul kembali saat dimaterialisasi.

**Benchmark 100 tahun** (dari spesifikasi awal): 1 planet, 20 pemukiman, 10.000 NPC, 100 tahun, tanpa pemain, AI eksternal mati. Disarankan dijadikan tes regresi sejak awal dengan skala yang dinaikkan bertahap.

---

## 14. Risiko utama

1. **Lingkup sangat besar.** Gabungan ekologi, NPC individual, politik, budaya, dan editor kreatif.
2. **Kopling berlebihan antar-variabel NPC** menghasilkan perilaku seperti bubur acak. Dikendalikan lewat batas kopling dan tes populasi.
3. **Kalibrasi koefisien** (afek, kredibilitas, pengungkapan, diksi) membutuhkan harness yang menjalankan ribuan kejadian dan menampilkan distribusi.
4. **Biaya penulisan konten:** leksikon, tata bahasa, dan aksi sosial. Mulai dari slot yang paling berdampak.
5. **Ekspresivitas teks bebas terbatas** tanpa ML; sarkasme dan ironi lebih baik lewat `manner` eksplisit.
6. **Pemain "memecahkan" dunia** lewat klaim cerdas. Dikendalikan lewat biaya prasyarat, validator, dan kredibilitas yang diperoleh lewat bukti.
7. **Biaya promosi berantai** pada skenario teleportasi ke kota padat.
8. **Janji "observer-independence"** sulit dijaga penuh.
9. **Konten sensitif** (kekerasan, trauma, duka) memerlukan pengaturan konten dan penanda tema.
10. **UX antar-peran** (siswa, raja, pemilik restoran) belum dirancang.

---

## 15. Keputusan yang perlu dikunci dan topik lanjutan

### 15.1 Keputusan yang sulit diubah belakangan **[Terbuka]**

1. Bahasa dan bentuk integrasi core (in-process library dengan API pesan).
2. Representasi dan skala planet.
3. Kebijakan LOD dan aturan materialisasi.
4. Strategi determinisme (fixed-point vs float, RNG counter-based).
5. Skema inti blueprint dan kontrak validator.
6. Skema `Proposition/Belief/Claim` dan `SocialAct`.
7. Pencatatan keluaran AI sebagai event.
8. Kebijakan konten sensitif dan tingkat realisme model trauma.

### 15.2 Topik yang masih perlu didalami

- Skema ledger dan kebijakan salience (apa yang wajib tersimpan).
- Model relasi dan aturan perubahan vektor relasi secara rinci.
- Skema leksikon dan katalog awal aksi sosial (sekitar 30 aksi) dengan contoh dua budaya.
- Mesin tata bahasa dan realisasi frame.
- Aturan propagasi belief, rumor, dan verifikasi dusta.
- Model `ResearchProject` dan validator teknologi.
- Pemetaan afek ke `FaceParams` dan landmark standar generator potret.
- Antarmuka pemain untuk peran yang sangat berbeda.

---

## Lampiran A. Glosarium

| Istilah | Arti |
|---|---|
| Ledger | Kumpulan fakta tak boleh hilang tentang NPC, dunia, dan sejarah |
| LOD | Level of detail; di sini tingkat fidelitas simulasi per NPC/wilayah |
| Materialisasi | Menaikkan resolusi NPC dari ringkasan ke detail |
| Appraisal | Penilaian kejadian oleh NPC pada dimensi psikologis |
| SocialAct | Struktur tunggal untuk aksi sosial pemain dan NPC |
| Leksem | Kata/frasa bertanda fitur sosial (register, tabu, kehangatan) |
| Idiolek | Gaya bahasa pribadi satu NPC |
| Proposition/Belief/Claim | Pernyataan terstruktur, keyakinan NPC atasnya, dan log ucapan |
| Thread terbuka | Topik yang statusnya masih berjalan dan layak ditanyakan ulang |
| Blueprint | Definisi terstruktur dan ber-versi dari sebuah karya kreatif |
