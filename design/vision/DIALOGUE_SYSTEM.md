# THE CHRONICLES — Sistem Dialog dan Interaksi Sosial

**Dokumen:** `DIALOGUE_SYSTEM.md`
**Status:** Draf desain terperinci. Langkah 1 dibangun 2026-12-13: `SocialAct`, registry aksi tertutup, pemilih respons (utilitas + softmax, RNG berkunci splitmix64/FNV-1a), 9 aksi pemain dan 7 aksi respons di `rulesets/<id>/social.json`, layanan desa di "Urusan Lain". Perbedaan dari bagian 14.1 dan 15: data aksi dan kalimatnya disimpan di satu `social.json` dalam ruleset (paket konten yang sudah ada), belum di `content/acts/` dan paket bahasa terpisah. Keadaan afek NPC masih diwakili rasa sayang, dendam, luka, dan sifat. Langkah 2 dibangun 2026-12-13: `Realizer` dan `Idiolect` (bagian 9, 10) dengan leksikon dan pola kalimat di `rulesets/<id>/speech.json`; narasi gestur tetap dari baris `social.json`, hanya ucapan yang direalisasi. Belum: dialek, tabu, domain metafora, frame proposisi (10.5), dan pergeseran idiolek (9.3).
**Terkait:** `NPC_SYSTEM.md` (bagian 11, 13, 14), `CONTENT_BOUNDARIES.md`, `THE_CHRONICLES_GRAND_DESIGN.md`, `forbidden.md`

---

## 0. Cara membaca dokumen ini

| Tag | Arti |
|---|---|
| **[Keputusan]** | Sudah dipilih eksplisit oleh pemilik proyek |
| **[Usulan]** | Hasil diskusi desain, direkomendasikan tetapi belum dikunci |
| **[Terbuka]** | Belum diputuskan |

Catatan penting:

- Semua angka, koefisien, dan contoh perhitungan adalah **ilustrasi hitungan manual**. Belum dikalibrasi dan belum dijalankan.
- Potongan kode (GDScript bertipe, JSON, pseudo-kode) adalah ilustrasi struktur, **belum dikompilasi atau diuji**.
- Contoh kata dan kalimat memakai bahasa Indonesia sebagai pengganti. Bahasa dan budaya di game adalah fiksi (berakar Nusantara purba), sehingga isi leksikon nyata akan berbeda.
- Dokumen ini mengasumsikan simulasi dipisah dari tampilan lewat Command/Event dan registry tertutup (lihat `CONTENT_BOUNDARIES.md`). Bahasa implementasi core masih **[Terbuka]**, dan kerangka kode di bagian 14 memakai GDScript sebagai tahap awal.

---

## 1. Masalah dan tujuan

### 1.1 Masalah

Prototipe saat ini menampilkan dialog sebagai kotak teks dan daftar pilihan tetap (misalnya daftar pekerjaan dari kepala desa). Dengan puluhan aksi sosial yang mungkin dilakukan pemain (berteman, bermusuhan, bercanda, romantis, menyuruh, meminta, menawar, dan seterusnya), pendekatan ini bermasalah:

1. **Menu tumbuh secara perkalian** (aksi × konteks × nada). Setiap NPC, budaya, atau situasi baru menambah kasus.
2. **Teks harus beragam.** Percakapan tidak boleh terasa seragam antar-NPC.
3. **Kata-kata punya makna sosial.** Bahasa kasar kepada bangsawan, kata tabu saat menyatakan cinta, atau sapaan yang keliru harus berdampak pada hubungan dan keselamatan.
4. **Potret butuh banyak ekspresi** tanpa membuat aset gambar per ekspresi (potret dihasilkan prosedural).
5. **LLM terlalu riskan** sebagai syarat (beban device, tidak deterministik, dan fitur sosial tetap harus eksplisit).

### 1.2 Tujuan **[Keputusan, kecuali dinyatakan lain]**

- Pemain dapat menyatakan niat sosial yang beragam tanpa menu yang membengkak.
- Pilihan kata (diksi) berdampak nyata pada reaksi NPC.
- Setiap NPC berbicara berbeda (bahasa pribadi) dan bereaksi berbeda.
- Dialog dan ekspresi lahir dari keadaan simulasi (afek, relasi, budaya, belief), bukan skrip.
- Seluruh sistem berfungsi **tanpa LLM**; ML atau LLM hanya opsional.
- Potret mendapat ekspresi kontinu lewat `FaceParams`.

### 1.3 Bukan tujuan

- Memahami bahasa alami arbitrer secara penuh.
- Membiarkan teks menentukan state dunia. Teks selalu hasil turunan dari keputusan simulasi.
- Menyediakan LLM sebagai syarat.

---

## 2. Prinsip desain **[Usulan]**

1. **Niat dipisah dari input dan dari tampilan.** Simulasi hanya mengenal `SocialAct`.
2. **Kata adalah data.** Diksi, register, tabu, dan dialek adalah variabel simulasi yang dihitung dari leksikon bertanda.
3. **Teks adalah realisasi, bukan sumber kebenaran.** Teks tidak pernah mengubah state.
4. **Aksi dan kata ditambahkan lewat data**, bukan kode (satu file per aksi, leksem, pola kalimat).
5. **Satu jalur untuk semua aktor.** NPC memakai `SocialAct` yang sama saat membalas dan saat berinteraksi dengan NPC lain.
6. **Tidak ada emosi berlabel sebagai input keputusan.** Ekspresi dan nada diturunkan dari keadaan afektif kontinu.
7. **Ketiadaan adalah kondisi normal.** Aksi atau teks yang tidak terdaftar menghasilkan `NoAct` tanpa efek (`CONTENT_BOUNDARIES.md`).
8. **Determinisme.** Semua pemilihan (pola, leksem, ekspresi mikro) memakai RNG berkunci sehingga replay konsisten.

---

## 3. Gambaran sistem

### 3.1 Aliran data

```
INPUT                        NIAT                    SIMULASI                         OUTPUT
komposer / saran /     ┌───────────────┐      ┌────────────────────────┐      ┌────────────────────┐
penjelajah verba /  ─► │  SocialAct +  │ ───► │ profil diksi → appraisal│ ───► │ SocialAct balasan  │
teks bebas / aksi      │  Utterance    │      │ → afek → utilitas →     │      │ + keadaan afektif  │
dunia                  └───────────────┘      │ relasi/belief/ledger    │      └─────────┬──────────┘
                                              └────────────────────────┘                │
                                                                       ┌────────────────┴─────────────┐
                                                                       ▼                              ▼
                                                              Realisasi teks                  Ekspresi potret
                                                          (tata bahasa + leksikon          (FaceParams + narasi
                                                           + idiolek + frame)               gestur)
```

### 3.2 Tanggung jawab per lapisan

| Lapisan | Mengetahui | Tidak boleh mengetahui |
|---|---|---|
| Input | cara pemain menyatakan niat (UI, ketikan) | state dunia selain yang dilihat pemain |
| SocialAct | struktur niat: aksi, nada, topik, diksi | teks tampilan, widget UI |
| Simulasi | belief, relasi, budaya, afek, ledger | cara input, bentuk tampilan |
| Realisasi teks | SocialAct, fitur gaya NPC, belief yang boleh disebut | mengubah state |
| Presentasi | FaceParams, teks, narasi gestur | menentukan hasil simulasi |

### 3.3 Alur satu giliran (contoh singkat)

1. Pemain memilih aksi `Confess` lalu menyusun kalimat di komposer.
2. Komposer menghasilkan `SocialAct` dengan `Utterance` (slot terpilih + profil diksi).
3. Validator Command memeriksa aksi terdaftar, wewenang, dan batasan target.
4. Appraisal NPC memakai dimensi aksi sosial (`face_threat`, `intimacy_claim`, ...) ditambah dimensi diksi (`register_mismatch`, `taboo_offense`, `accommodation`, `comprehension`).
5. Afek NPC diperbarui, lalu NPC memilih balasan lewat utilitas dan softmax.
6. Balasan berupa `SocialAct` (misalnya `Accept` halus atau `Refuse` kasar).
7. Realizer menyusun kalimat dari tata bahasa, leksikon, idiolek NPC, dan afek.
8. Pemetaan afek ke `FaceParams` dan narasi gestur menyusul secara paralel.
9. Hasil memperbarui relasi, belief, dan ledger.

Contoh lengkap dengan angka ada di Lampiran A.

---

## 4. SocialAct

### 4.1 Skema **[Usulan]**

```
SocialAct {
  id: int                       # urutan event
  actor: int                    # npc_id (pemain juga punya id)
  target: int                   # npc_id atau kelompok
  act: StringName               # kunci registry, mis. &"Joke"
  topic: Proposition?           # opsional
  manner: Manner                # nada
  channel: Speech | Gesture | Touch | Gift
  utterance: Utterance?         # hanya untuk channel Speech
  context: { place_id, audience: [npc_id], setting, tick }
}

Manner {
  warmth:     float  # -1 dingin .. +1 hangat
  dominance:  float  # -1 tunduk .. +1 menguasai
  directness: float  # -1 tersirat .. +1 langsung
  humor:      float  # -1 serius .. +1 jenaka
  intensity:  float  #  0 lemah   ..  1 kuat
}
```

Aksi fisik di dunia (memberi benda, menyentuh, mengusir, dan seterusnya) ada di registry aksi dunia dan memakai jalur appraisal sendiri (lihat 4.6). `SocialAct` fokus pada komunikasi.

### 4.2 Sumbu nada (manner)

| Sumbu | −1 / 0 / +1 | Efek utama pada simulasi | Efek pada tampilan |
|---|---|---|---|
| warmth | dingin / netral / hangat | `affection`, `trust`, penilaian ketulusan | pilihan leksem hangat, ekspresi mulut dan pipi |
| dominance | tunduk / setara / menguasai | `power_claim`, `face_threat` terhadap lawan berstatus tinggi | pilihan sapaan, postur dalam narasi |
| directness | tersirat / seimbang / langsung | kecocokan dengan skrip budaya (terutama romansa dan permintaan) | pola kalimat, penggunaan metafora |
| humor | serius / netral / jenaka | `humor_fit`, risiko salah tangkap | partikel jenaka, ekspresi |
| intensity | lemah / – / kuat | pengali dampak pada relasi dan afek | tanda baca, panjang kalimat, gestur |

Nada tidak membuat aksi baru: "menyuruh dengan ramah" dan "menyuruh dengan mengancam" adalah satu `Command` dengan `warmth` dan `intensity` berbeda.

### 4.3 Definisi aksi sebagai data

Satu file per aksi (JSON; pilihan format akhir di bagian 15):

```json
{
  "id": "Joke",
  "group": "relationship",
  "manner_axes": { "warmth": 0.3, "dominance": 0.0, "humor": 0.6 },
  "appraisal": {
    "face_threat": 0.2,
    "intimacy_claim": 0.4,
    "power_claim": 0.1,
    "humor_fit_weight": 1.0,
    "reciprocity": 0.2
  },
  "channels": ["Speech", "Gesture"],
  "preconditions": ["actor.can_speak", "target.awake", "not target.in_combat"],
  "target_constraints": [],
  "responses": ["Joke", "Accept", "Deflect", "Refuse", "Challenge"],
  "slots": ["address", "core", "particle"],
  "grammar": "joke.*",
  "expression_cue": { "mouth_curve": 0.3, "brow_height": 0.1 },
  "gesture_tags": ["smile_small", "glance_audience"],
  "hint_tags": ["risk_status_gap", "risk_audience"],
  "cooldown_ticks": 30
}
```

Arti bidang:

- `manner_axes`: sumbu yang bermakna untuk aksi ini beserta nilai bawaannya (UI hanya menampilkan sumbu yang relevan).
- `appraisal`: profil dasar yang masuk ke appraisal sebelum dikoreksi diksi dan nada.
- `preconditions` dan `target_constraints`: dievaluasi simulasi dan validator. Aksi bertipe merugikan menolak target di bawah usia dewasa.
- `responses`: repertoar respons yang masuk akal (pasangan berdekatan, 4.5).
- `slots` dan `grammar`: bahan untuk komposer dan realizer.
- `hint_tags`: petunjuk risiko yang boleh ditampilkan ke pemain bila pengetahuan pemain mendukung (bagian 13).

### 4.4 Katalog awal (37 aksi) **[Usulan]**

Nilai `ft` (face_threat), `int` (intimacy_claim), dan `pow` (power_claim) adalah profil dasar ilustrasi.

| Aksi | Kelompok | Sumbu relevan | ft | int | pow | Catatan |
|---|---|---|---|---|---|---|
| Greet | hubungan | warmth, dominance | 0,0 | 0,1 | 0,0 | pembuka; register paling kentara |
| Farewell | hubungan | warmth | 0,0 | 0,1 | 0,0 | penutup; bisa dingin |
| SmallTalk | hubungan | warmth, humor | 0,0 | 0,2 | 0,0 | pemeliharaan keakraban |
| Compliment | hubungan | warmth, directness | 0,0 | 0,3 | 0,0 | ketulusan dinilai |
| Thank | hubungan | warmth | 0,0 | 0,2 | 0,0 | melunasi `obligation_balance` |
| Joke | hubungan | warmth, humor, dominance | 0,2 | 0,4 | 0,1 | `humor_fit` dan status penting |
| Tease | hubungan | warmth, humor, dominance | 0,4 | 0,5 | 0,2 | rawan salah tangkap |
| Confide | hubungan | warmth, directness | 0,1 | 0,7 | 0,0 | pengungkapan diri |
| Ask | informasi | directness | 0,1 | 0,2 | 0,1 | pertanyaan menuntut jawaban |
| Tell | informasi | directness | 0,0 | 0,2 | 0,1 | menyampaikan proposisi |
| Gossip | informasi | warmth | 0,2 | 0,5 | 0,0 | menyebarkan belief tentang pihak ketiga |
| Boast | informasi | dominance | 0,2 | 0,1 | 0,4 | klaim status |
| Complain | informasi | warmth | 0,2 | 0,4 | 0,0 | mengungkap keluhan |
| Warn | informasi | intensity | 0,1 | 0,3 | 0,3 | peringatan bahaya |
| Request | arahan | dominance, directness | 0,3 | 0,2 | 0,2 | meminta tindakan |
| Command | arahan | dominance, intensity | 0,5 | 0,0 | 0,8 | peran dan wewenang menentukan |
| Persuade | arahan | warmth, directness | 0,3 | 0,3 | 0,4 | membujuk dengan alasan |
| Offer | arahan | warmth | 0,0 | 0,3 | 0,1 | menawarkan benda atau bantuan |
| Bargain | arahan | directness | 0,1 | 0,1 | 0,2 | tawar-menawar |
| Invite | arahan | warmth | 0,1 | 0,4 | 0,0 | mengajak beraktivitas |
| Promise | komisif | warmth | 0,0 | 0,4 | 0,0 | membuat `Commitment` |
| Threaten | komisif | dominance, intensity | 0,8 | 0,0 | 0,9 | ancaman lisan; target dewasa |
| Apologize | perbaikan | warmth | 0,0 | 0,3 | 0,0 | kualitas dinilai (9.6 NPC_SYSTEM) |
| Forgive | perbaikan | warmth | 0,0 | 0,4 | 0,2 | menurunkan `resentment` |
| Comfort | perbaikan | warmth | 0,0 | 0,5 | 0,0 | mendukung NPC dalam duka |
| Insult | konflik | dominance, intensity | 0,9 | 0,0 | 0,4 | merusak relasi |
| Mock | konflik | humor, dominance | 0,7 | 0,0 | 0,5 | merendahkan |
| Flirt | romantis | warmth, humor, directness | 0,2 | 0,7 | 0,1 | skrip budaya menentukan |
| Confess | romantis | warmth, directness | 0,3 | 0,9 | 0,1 | pengakuan perasaan; skrip dan tabu |
| Accept | respons | warmth | 0,0 | 0,3 | 0,0 | menerima permintaan atau pengakuan |
| Refuse | respons | warmth, directness | 0,3 | 0,0 | 0,2 | cara menolak dinilai |
| Deflect | respons | directness | 0,1 | 0,0 | 0,0 | mengalihkan topik |
| Challenge | konflik | dominance, intensity | 0,7 | 0,0 | 0,8 | menantang kehormatan |
| Claim | pengetahuan | directness | 0,2 | 0,1 | 0,3 | mengklaim fakta atau penemuan |
| Deceive | pengetahuan | (tersamar) | – | – | – | tampil sebagai aksi lain; kebenaran tersembunyi dicatat |
| Admit | pengetahuan | warmth | 0,3 | 0,5 | 0,0 | mengakui kesalahan |
| Entreat | arahan | warmth, intensity | 0,2 | 0,4 | 0,0 | memohon; menyerahkan diri pada kebaikan lawan |

Aksi yang tidak terdaftar tidak ada di dunia (aturan registry tertutup). Penambahan aksi baru berarti menambah satu file data.

### 4.5 Pasangan berdekatan (respons yang wajar)

Registry mendefinisikan repertoar respons per aksi agar NPC tidak memilih respons yang tidak masuk akal. Pemilihan akhir tetap lewat utilitas dan softmax.

| Aksi pemain | Respons yang mungkin |
|---|---|
| Greet | Greet, Deflect (mengabaikan), Refuse (menolak berbicara) |
| Ask | Tell, Deflect, Refuse, Ask balik, Claim (menjawab dengan klaim) |
| Request | Accept, Refuse, Bargain, Deflect, Challenge |
| Command | Accept (patuh), Refuse, Challenge, Entreat, Deflect |
| Offer | Accept, Refuse, Thank, Bargain |
| Joke / Tease | Joke balik, Accept (tertawa), Deflect, Refuse (tak lucu), Challenge |
| Compliment | Thank, Deflect (merendah), Compliment balik, Refuse (tidak percaya) |
| Confess | Accept, Defer ke keluarga (bila skrip mensyaratkan), Refuse halus, Refuse kasar, Deflect |
| Insult / Mock | Insult balik, Challenge, Deflect, Apologize, Entreat, Refuse berbicara |
| Threaten | Entreat, Challenge, Accept (menurut), Deflect, memanggil bantuan (aksi dunia) |
| Apologize | Forgive, Refuse, Deflect, Bargain (minta kompensasi) |
| Claim | Accept, Refuse, Ask (minta bukti), Mock, Challenge |
| Confide | Comfort, Accept, Deflect, Gossip (melanggar kepercayaan) |

### 4.6 Aksi sosial versus aksi dunia

| Aspek | SocialAct | Aksi dunia |
|---|---|---|
| Isi | komunikasi (kata, gestur, nada) | perubahan fisik (memberi, menyentuh, mengusir, memukul) |
| Registry | registry aksi sosial | registry aksi dunia |
| Appraisal | profil dasar + diksi + nada | profil dunia (ancaman, manfaat) |
| Sumber di UI | komposer, saran, penjelajah verba, teks bebas | menu konteks pada karakter dan dunia |

Keduanya melewati validator yang sama, dengan batasan target yang berlaku untuk semua aktor (`CONTENT_BOUNDARIES.md`).

### 4.7 Percakapan sebagai urutan giliran

```
ConversationState {
  participants: [id], place, setting,
  topic_stack: [Proposition],        # topik aktif dan tertunda
  pending_questions: [PendingQuestion],
  turn: int, last_acts: ring<SocialAct>,
  mood_trace: [valence per giliran]  # tren suasana
}
```

- **Giliran:** pemain mengirim `SocialAct`, NPC merespons dalam jendela tertentu (bisa berupa diam atau gestur). NPC juga dapat memulai (membuka topik dari belief, menanyakan thread terbuka).
- **Interupsi:** event dunia (ancaman, orang ketiga, kebutuhan mendesak) dapat memotong percakapan.
- **Berakhir:** `Farewell`, jarak, interupsi, atau NPC memutuskan pergi karena utilitas percakapan turun di bawah ambang (kebosanan, tujuan lain yang mendesak, ketidaknyamanan).
- **Pencegahan siklus:** penalti pengulangan pada aksi dan topik, dan batas giliran tanpa kemajuan.

---

## 5. Lapisan input: banyak jalur ke SocialAct yang sama

Semua jalur menghasilkan struktur yang sama dan melewati validator yang sama. Pemain boleh memakai jalur mana pun kapan saja.

### 5.1 Saran kontekstual (3–6 pilihan) **[Usulan]**

Daftar pendek aksi yang paling relevan sekarang, dihitung oleh simulasi (hanya dari informasi yang sah diketahui pemain):

```
score(act) = w1 * stage_fit(act, tahap_hubungan)
           + w2 * topic_continuity(act, topic_stack)
           + w3 * mood_fit(act, mood_trace_npc_terlihat)
           + w4 * opportunity(act, situasi)        # ada pertanyaan menunggu, ada benda untuk ditawar, dst.
           + w5 * player_habit(act)                # kebiasaan pemain (kecil)
           - w6 * repetition_penalty(act, last_acts)
           - w7 * known_risk(act, NPC)             # risiko yang sudah diketahui pemain
```

- Pertanyaan yang menunggu jawaban (`PendingQuestion`) mendapat bobot besar agar respons terhadap NPC selalu mudah dijangkau.
- Hasil dipetakan ke pintasan angka yang sudah ada di antarmuka (1–6).

### 5.2 Penjelajah kata kerja

Tombol "Lainnya" membuka kategori (Sosial, Minta, Tawar, Tantang, Romantis, Hubungan, Informasi) berdasarkan `group` di definisi aksi, dengan pencarian cepat. Semua aksi terdaftar tersedia; urutan tampil hanya mengikuti relevansi. Aksi yang prakondisinya belum terpenuhi ditampilkan redup dengan alasan singkat.

### 5.3 Pengubah nada

Setelah memilih aksi, pemain dapat menggeser nada dengan tombol modifier atau slider kecil. Hanya sumbu di `manner_axes` aksi itu yang muncul. Preset cepat memudahkan: "lembut" (warmth +, intensity −), "tegas" (dominance +, directness +), "bercanda" (humor +), "menusuk" (warmth −, directness +, intensity +). Preset hanyalah pintasan ke nilai sumbu.

### 5.4 Komposer terstruktur (jalur utama untuk ucapan) **[Usulan]**

Untuk aksi yang melibatkan ucapan, kalimat dibangun dari slot yang bisa ditukar:

| Slot | Isi | Contoh opsi (ilustrasi) |
|---|---|---|
| address | sapaan atau kata ganti orang kedua | "kau", "kamu", "engkau", "Tuan" |
| core | inti pernyataan (dari definisi aksi dan topik) | "aku suka berada di dekatmu" |
| particle | partikel kesopanan atau penegas | "ya", "lho", "mohon" |
| metaphor | metafora opsional (domain: alam, buru, sakral, kerajinan) | "seperti embun pagi" |
| closer | penutup | "bila berkenan", "itu saja" |

Perilaku komposer:

1. **Slot terisi otomatis** dari **gaya bawaan karakter pemain** (idiolek pemain, diturunkan dari latar belakang dan status). Pemain hanya mengubah yang penting, sehingga komposer tidak terasa seperti formulir.
2. **Opsi ditandai** ("halus", "akrab", "kasar", "tabu di sini") menurut pengetahuan pemain; tanda hanya muncul bila karakter pemain mengetahui (misalnya budaya setempat sudah dipelajari).
3. **Kompetensi bahasa karakter:** hanya register dan kosakata yang dikuasai karakter yang tersedia. Bila kompetensi rendah, ada peluang **slip**: slot terisi bentuk yang salah (`honorific_use = Wrong`). Pemain dapat belajar kosakata dan register baru lewat pengalaman (mendengar, diajari, membaca), sehingga kemajuan sosial berupa kemampuan berbahasa.
4. **Pratinjau kalimat** selalu tampil sebelum dikirim, dengan petunjuk risiko untuk slot yang diketahui berbahaya.
5. Slot yang tidak bermakna untuk aksi tersebut tidak ditampilkan.

### 5.5 Aksi dunia

Memberi, menyentuh, mengusir, memukul, dan sejenisnya dipicu dari menu konteks pada karakter di dunia, bukan dari kotak dialog. Mereka masuk registry aksi dunia dan melewati validator yang sama (bagian 4.6).

### 5.6 Teks bebas (opsional) **[Usulan]**

Pipeline tanpa ML:

```
teks mentah
 → normalisasi (huruf kecil, rapikan spasi dan tanda baca)
 → tokenisasi
 → normalisasi morfologi ringan (buang afiks umum, per paket bahasa)
 → pencocokan leksikon (trie, pencocokan terpanjang)
 → kumpulkan leksem bertanda → bangun profil diksi
 → deteksi aksi (aturan: petunjuk dari leksem, tanda tanya, bentuk perintah, pola)
 → pratinjau (chip): "Kamu bermaksud: Mengajak, hangat, register akrab"
 → pemain mengonfirmasi atau mengoreksi → SocialAct
```

- **Deteksi aksi** memakai skor dari `act_hint` pada leksem, penanda kalimat (tanda tanya → `Ask`, bentuk imperatif + partikel permintaan → `Request`, kata pengakuan perasaan + kata ganti orang kedua → `Confess`), dan konteks percakapan (jawaban atas `PendingQuestion`).
- **Kata tak dikenal** dianggap netral. Tidak ada upaya memahami kalimat penuh; hanya hal bermakna sosial yang dideteksi.
- **Ambigu atau tidak terpetakan:** hasilnya `NoAct` dengan pesan netral seragam, tanpa menebak ke aksi yang lebih berat dan tanpa efek ke state.
- **Pemain boleh mengoreksi** aksi atau nada di chip sebelum mengirim.
- Tingkat opsional: classifier kecil untuk memperbaiki deteksi aksi (keluarannya tetap usulan yang divalidasi, dicatat sebagai event bila diterima).

---

## 6. Leksikon: kata sebagai data bertanda

### 6.1 Skema leksem **[Usulan]**

```json
{
  "id": "addr.kau.v1",
  "concept": "sapaan_kamu",
  "lang": "id-fiksi",
  "dialect": "cakra",
  "surface": "kau",
  "slot": "address",
  "pos": "pronoun",
  "register": 0.15,
  "social_marker": "neutral",
  "warmth": 0.0,
  "intimacy": 0.5,
  "vulgarity": 0.1,
  "taboo": { "cakra": 0.0, "bukit": 0.0 },
  "metaphor_domain": "none",
  "era_min": 1,
  "act_hint": ["Greet"],
  "known_by_default": ["peasant", "warrior", "noble", "elder", "child"],
  "learn_cost": 0.0
}
```

Arti bidang:

- `concept`: makna, terlepas dari bentuk. Satu konsep punya banyak `surface` (dialek, register).
- `slot`: tempat leksem biasa muncul (`address`, `core`, `particle`, `closer`, `metaphor`).
- `register`: 0 = kasar/akrab, 1 = sangat halus/hormat.
- `social_marker`: kelompok penutur yang biasa memakainya (Peasant, Warrior, Noble, Priest, Child, Elder, Neutral).
- `warmth` (−1..1), `intimacy` (0..1, hanya pantas untuk yang dekat), `vulgarity` (0..1).
- `taboo`: tingkat tabu per budaya (0..1). Budaya yang tidak tercantum dianggap 0.
- `metaphor_domain`: Nature, Hunt, Sacred, Body, Craft, None.
- `era_min`: era paling awal kata itu ada (kosakata Zaman Batu pendek dan konkret).
- `act_hint`: petunjuk aksi untuk pengurai teks bebas.
- `known_by_default` dan `learn_cost`: bagian dari model kompetensi bahasa pemain.

### 6.2 Contoh: satu konsep, banyak bentuk (ilustrasi)

| Konsep | Bentuk | register | Penanda | Catatan |
|---|---|---|---|---|
| sapaan_kamu | kau | 0,15 | neutral | akrab atau merendahkan, tergantung status |
| sapaan_kamu | kamu | 0,35 | neutral | umum |
| sapaan_kamu | engkau | 0,55 | elder/priest | agak formal |
| sapaan_kamu | Tuan / Nyai (gelar) | 0,90 | noble | wajib untuk bangsawan di budaya tertentu |
| permintaan | tolong | 0,45 | neutral | partikel permintaan |
| permintaan | mohon | 0,75 | noble | meminta dengan hormat |

Gaya bahasa bertingkat (seperti ngoko dan krama) dimodelkan persis begini: satu konsep, beberapa bentuk dengan register berbeda.

### 6.3 Kategori leksem yang diprioritaskan

Mulai dari kata yang **membawa makna sosial**; kata konten lain boleh netral:

1. sapaan dan kata ganti orang,
2. gelar dan istilah kekerabatan,
3. penanda permintaan dan perintah,
4. partikel kesopanan dan penegas,
5. panggilan sayang,
6. hinaan,
7. kata tabu dan eufemisme,
8. salam dan penutup,
9. metafora (alam, buru, sakral, kerajinan),
10. penanda ketidakpastian atau pengelakan (hedging).

Untuk versi awal, 300–1.000 leksem per paket bahasa diperkirakan cukup menutup sebagian besar efek sosial.

### 6.4 Paket bahasa dan budaya

- **Paket bahasa** (`lang`) berisi leksem, pola tata bahasa, dan aturan morfologi ringan.
- **Budaya** (`culture`) terpisah dari bahasa: memuat norma register, tabu, skrip pendekatan, aturan ekspresi, dan skala deferensi.
- Satu bahasa bisa dipakai beberapa budaya (tabu dan norma berbeda), dan satu budaya bisa menguasai beberapa dialek.
- **Dialek** punya jarak yang dihitung dari tumpang tindih kosakata dan pilihan leksem favorit; jarak ini memengaruhi pemahaman (bagian 8.4).
- Untuk budaya prosedural, bentuk tulis dibangkitkan generator fonotaktik, sedangkan fitur sosial (register, tabu) berasal dari parameter budaya. Simulasi tidak peduli bagaimana kata itu terdengar.

### 6.5 Skrip pendekatan dan norma register per budaya

```json
{
  "id": "cakra",
  "base_register": { "public": 0.45, "private": 0.30, "ritual": 0.80 },
  "deference": 0.9,
  "courtship": {
    "expected_directness": -0.5,
    "metaphor_pref": ["nature", "hunt"],
    "intermediary": "family",
    "family_approval_required": true
  },
  "taboo_notes": ["menyebut nama ayah gadis secara langsung"],
  "display_rules": { "cry_public": 0.6, "anger_public": 0.5, "laugh_loud_elder": 0.7 }
}
```

(Contoh fiktif; budaya di game ditulis sendiri.)

---

## 7. Profil diksi: dari kata ke fitur

### 7.1 Bidang profil

```
DictionProfile {
  register_level   # rata-rata berbobot (0..1)
  address_form     # leksem sapaan yang dipakai (atau tidak ada)
  honorific_use    # Correct | Absent | Wrong
  vulgarity        # 0..1
  directness       # -1..1
  hedging          # 0..1
  taboo_hits       # [(leksem, tingkat_tabu_budaya_pendengar)]
  dialect_markers  # penanda dialek
  metaphor_domain  # domain dominan
  unknown_ratio    # porsi token tak dikenal (untuk teks bebas)
}
```

Simulasi hanya membaca profil ini. Teks permukaan hanya disimpan sebagai sumber di memori ("ia memanggilku 'kau' di depan umum").

### 7.2 Perhitungan

Bobot register menurut slot (ilustrasi): `address 0,35 · pronoun 0,20 · particle 0,15 · core verb 0,20 · lain-lain 0,10`.

```
register_level = Σ (bobot_slot * rata_rata_register_leksem_di_slot) / Σ bobot_slot_yang_terisi
```

- `honorific_use`:
  - `Absent` bila slot `address` kosong padahal lawan berstatus yang mensyaratkan,
  - `Wrong` bila bentuk dipakai berada di bawah batas minimum yang disyaratkan untuk lawan itu,
  - `Correct` bila memenuhi.
- `directness`: bergeser ke tersirat bila ada metafora dan penanda hedging, ke langsung bila pernyataan inti tanpa pelembut.
- `taboo_hits`: leksem yang tabu bagi **budaya pendengar** (bukan penutur).
- `hedging`: kepadatan penanda pelembut (partikel, "mungkin", "kalau berkenan").

### 7.3 Kerangka GDScript bertipe (ilustrasi, belum dijalankan)

```gdscript
class_name DictionProfiler
extends RefCounted

var _lex: LexiconIndex

func profile(tokens: Array[String], listener: NpcView, ctx: ConvContext) -> DictionProfile:
    var p := DictionProfile.new()
    var weighted_sum := 0.0
    var weight_total := 0.0
    var unknown := 0
    for tok in tokens:
        var lx: Lexeme = _lex.match(tok, listener.dialect)
        if lx == null:
            unknown += 1
            continue
        var w: float = SlotWeights.get_weight(lx.slot)
        weighted_sum += w * lx.register
        weight_total += w
        p.vulgarity = maxf(p.vulgarity, lx.vulgarity)
        var tab: float = lx.taboo_for(listener.culture_id)
        if tab > 0.0:
            p.taboo_hits.append([lx.id, tab])
        if lx.slot == &"address":
            p.address_form = lx.id
    p.register_level = weighted_sum / weight_total if weight_total > 0.0 else -1.0
    p.unknown_ratio = float(unknown) / maxf(1.0, tokens.size())
    p.honorific_use = _honorific(p, listener, ctx)
    return p
```

---

## 8. Bagaimana NPC menilai diksi

Keempat mekanisme di bawah menambah dimensi appraisal (`register_mismatch`, `taboo_offense`, `accommodation`, `comprehension`) ke jalur yang sudah ada di `NPC_SYSTEM.md`.

### 8.1 Ketidaksesuaian register

```
expected = clamp( base_register(culture, setting)
                  + 0.4 * status_gap          # + bila lawan lebih tinggi dari penutur
                  + 0.25 * (0.5 - intimacy)
                  + 0.1  * (audience - 0.5) )
delta    = register_level - expected          # negatif = terlalu rendah
```

Komponen status gap dan audience mengacu pada belief NPC tentang status dan penonton, bukan kebenaran dunia.

Ancaman terhadap muka dari kata-kata:

```
ft_words  = max(0, -delta) * (0.5 + 0.5*status_gap) * (0.6 + 0.4*audience) * culture.deference
```

Terlalu tinggi (`delta` positif besar) dibaca sebagai sindiran, penjilat, atau menjaga jarak, dengan dampak pada `trust` dan `sincerity_belief`.

**Contoh (ilustrasi):** petani menyapa bangsawan dengan "kau" di depan umum. `base_register=0,40`, `status_gap=0,8`, `intimacy=0,1`, `audience=1,0` memberi `expected = 0,40 + 0,32 + 0,10 + 0,05 = 0,87`. Register ucapan `0,20`, sehingga `delta = −0,67`. Dengan `deference=0,9`:
`ft_words = 0,67 × 0,90 × 1,0 × 0,9 ≈ 0,54`.
Nilai ini masuk ke appraisal sebagai `face_threat` dan `norm_violation` tinggi. NPC memilih balasan dari repertoar (menegur, mengabaikan, memanggil penjaga, menghukum), dan saksi membentuk belief "orang ini kurang ajar" sehingga reputasi tercipta tanpa skrip.

### 8.2 Muka dari nada dan aksi

Selain kata, nada dan aksi mempengaruhi ancaman muka:

```
allowed_dominance = 0.3 - 0.8 * status_gap_signed        # + bila penutur lebih tinggi
ft_manner         = 0.5 * max(0, manner.dominance - allowed_dominance)
face_threat       = ( act.base_ft + ft_manner ) * (0.6 + 0.4*audience) * culture.deference
                    + ft_words
```

**Contoh (ilustrasi):** pemain bercanda (`Joke`, `base_ft=0,2`) kepada Sekar (kepala suku; `status_gap=0,7`, `audience=0,8`, `deference=0,9`), `allowed_dominance = 0,3 − 0,56 = −0,26`:

| Nada pemain | dominance | ft_manner | face_threat (tanpa ft_words) |
|---|---|---|---|
| Rendah hati | −0,3 | 0 | 0,2 × 0,92 × 0,9 ≈ **0,17** |
| Menguasai | +0,7 | 0,5 × 0,96 = 0,48 | (0,2 + 0,48) × 0,92 × 0,9 ≈ **0,56** |

Aksi dan kata yang sama menjadi keakraban atau penghinaan menurut nada, status, dan penonton.

### 8.3 Tabu dan skrip pendekatan

```
offense = Σ severity(culture_pendengar) * conservatism_npc * context(public/private) * (1 - intimacy_with_actor)
```

Untuk aksi romantis, penilaian pengakuan memakai kecocokan skrip: `script_fit` dari `directness`, `metaphor_domain`, saluran (langsung atau lewat perantara), dan waktu. Utilitas penerimaan memakai `script_fit` dan `taboo_offense` (rumus lengkap ada di `NPC_SYSTEM.md` 14.3). Contoh ilustrasi di sana: pengakuan langsung dengan kata tabu ≈ 16% diterima, sedangkan pengakuan tidak langsung dengan metafora alam sesuai skrip ≈ 85%.

Contoh tabu fiktif yang aman: **menyebut nama ayah si gadis secara langsung**, **memuji rambut terurai di depan umum**, atau **membandingkan pasangan dengan hewan buruan sakral**.

### 8.4 Akomodasi dan pemahaman

- **Akomodasi:** menggunakan dialek, idiom, atau metafora yang sama dengan NPC menaikkan afeksi dan kepercayaan, dikalikan ketulusan yang dipersepsi. Peniruan berlebihan dalam waktu singkat dibaca ejekan (`overdo`).

  ```
  accommodation = overlap(favored_variants_npc, lexeme_dipakai) * (1 - overdo)
  Δaffection   += k_acc * accommodation * sincerity_belief
  ```

- **Pemahaman:**

  ```
  dialect_dist  = jarak(dialek_penutur, dialek_NPC)            # 0..1
  comprehension = clamp(1 - 0.5*dialect_dist - 0.5*unknown_ratio_bagi_NPC)
  ```

  `comprehension < 1` membuat NPC meminta pengulangan atau salah menangkap. Salah paham ini sah menjadi sumber konflik atau komedi, dan isi yang diterima NPC bisa berbeda dari yang dimaksud pemain.

### 8.5 Mencegah eksploitasi diksi

- **Spam kata sopan:** register yang jauh di atas ekspektasi tanpa hubungan dibaca penjilat atau sindiran; `sincerity_belief` turun.
- **Pengulangan:** frasa yang sama diulang kehilangan efek (penalti pengulangan pada ketulusan).
- **Mencocokkan kata tabu dengan bahasa tersembunyi:** tabu dihitung pada pendengar yang ada, dan saksi juga menilai berdasarkan budayanya sendiri.
- **Tes populasi:** ucapan yang sama kepada 1.000 NPC berprofil berbeda harus menghasilkan distribusi respons yang masuk akal.

---

### 8.6 Catatan implementasi (2026-12-13)

- `sim/dialogue/diction_judge.gd` menjalankan 8.1 dan 8.2 apa adanya, ditambah tabu 8.3 dan sanjungan 8.5. Hasilnya menggantikan `face_threat` aksi dan mengalikan afeksi yang didapat.
- Pemain memilih nada dari `social.json` "tones" lewat pilihan "Nada" di menu (5.3, preset saja; belum ada slider).
- Setiap budaya memuat `base_register`, `deference`, `conservatism` dan `taboos` di `cultures.json` "speech".
- Kata yang terlalu menyakitkan membuat NPC "tersinggung" (istilah afek `affronted`) selama beberapa hari.
- Keluarga pemain (orang tua, kakak/adik, pasangan, anak) punya sapaan pembuka, aksi, label, kalimat dan kata panggilan sendiri. Mereka tidak pernah diperlakukan sebagai orang asing.
- Belum dibuat: akomodasi dan pemahaman (8.4), penonton sebagai saksi yang membentuk reputasi, serta komposer 5.4.

## 9. Idiolek: bahasa pribadi tiap NPC

### 9.1 Skema **[Usulan]**

```
Idiolect {
  formality_bias: float          # -0.3..+0.3, pergeseran dari register yang diharapkan
  verbosity: float               # 0..1
  directness_bias: float         # -1..1
  favored_variants: Dictionary   # concept -> bobot per leksem
  fillers: Array[String]         # "anu", "begini", ...
  catchphrases: Array[String]    # ungkapan khas (jarang, konsisten)
  metaphor_domain_weights: Dictionary  # {Nature, Hunt, Sacred, Body, Craft}
  taboo_avoidance: float         # 0..1, seberapa dijauhi kata tabu/vulgar
  dialect_id: StringName
  vocab_size: float              # 0..1, keluasan kosakata (pendidikan, usia)
  sentence_pattern_weights: Dictionary  # pola kalimat -> bobot
}
```

### 9.2 Pembangkitan dari latar belakang

Seluruhnya deterministik dari seed `hash(world_seed, npc_id, "idiolect", kunci)`:

```
formality_bias = clamp( 0.5*status_norm + 0.3*education + 0.2*culture.formality - 0.5 + N(0, 0.08) ) * 0.6
verbosity      = clamp( 0.4*extraversion + 0.2*age_factor + 0.2*education + N(0, 0.12) )
directness_bias= culture.directness_base + 0.3*(assertiveness - 0.5) + N(0, 0.1)
vocab_size     = clamp( 0.5*education + 0.3*age_factor + 0.2*occupation_verbal + N(0, 0.1) )
```

- `favored_variants`: untuk setiap konsep yang punya ≥ 2 bentuk di dialek NPC,

  ```
  w_i ∝ exp( -(register_i - (expected_register + formality_bias))^2 / (2σ²) )
          * dialect_match_i * (1 + ε_i)             # ε_i dari seed per (npc, leksem)
  ```

  NPC yang terbiasa formal condong ke bentuk halus, yang akrab condong ke bentuk santai, dengan preferensi unik per orang.
- `catchphrases`: 0 sampai 3 ungkapan dari kumpulan budaya, dipilih menurut sifat dan pekerjaan.
- `metaphor_domain_weights`: pemburu condong ke domain buru, petani ke musim dan panen, imam ke sakral.
- **Anak** mewarisi idiolek awal dari pengasuh (`NPC_SYSTEM.md` 14.6) dan bergeser lewat pergaulan.

### 9.3 Perubahan dan penyebaran

- **Akomodasi jangka panjang:** bila NPC sering berbicara dengan penutur yang dihormati atau diakrabi, bobot `favored_variants` bergeser pelan ke arah penutur itu. Kata baru bisa ditambahkan ke kosakata.
- **Difusi kata:** penyebaran slang, perubahan dialek antar-desa, dan kata yang menjadi tabu atau halus antar-generasi memakai model difusi budaya yang sama dengan kreasi lain.
- Idiolek **tidak diubah oleh ucapan sekali**; pergeserannya lambat dan tercatat di ledger sebagai keadaan lambat.

### 9.4 Idiolek pemain

Karakter pemain juga punya idiolek yang diturunkan dari latar belakang (status, budaya asal, pendidikan). Idiolek ini menjadi **isian otomatis komposer** (5.4) dan membuat ucapan pemain konsisten dengan identitas karakternya. Pemain bisa menggantinya per slot atau sepenuhnya, tetapi kompetensi bahasa tetap membatasi opsi.

---

## 10. Realisasi teks: dari SocialAct ke kalimat

Realizer murni fungsi dari `(SocialAct balasan, keadaan afektif, idiolek, budaya, belief yang boleh disebut, seed)`. Tidak mengubah state.

### 10.1 Tahapan

```
1. Perencanaan isi    → pilih Message frame dari SocialAct + belief (apa yang boleh dikatakan)
2. Register target    → r* untuk penutur→pendengar
3. Pemilihan pola     → pola kalimat dari tata bahasa (berbobot)
4. Pemilihan leksem   → isi slot (register, dialek, idiolek, hangat, penalti pengulangan)
5. Realisasi frame    → kalimat isi (proposisi, evidensialitas, sikap)
6. Modulasi afek      → pemendekan, hedging, pengulangan, jeda
7. Penyelesaian       → kapitalisasi, tanda baca
8. Narasi gestur      → kanal terpisah (bagian 11)
```

### 10.2 Register target

```
r* = clamp( expected_register(penutur→pendengar, setting)
            + idiolect.formality_bias
            + affect_shift )

affect_shift = -0.25 * max(0, arousal - 0.6) * (1 - regulation)     # marah/terpicu cenderung kasar
               -0.10 * max(0, -valence)                              # suasana buruk menurunkan kesopanan
               +0.15 * fear_like * (1 - dominance)                   # takut pada yang kuat cenderung lebih formal
```

Karena `affect_shift` berasal dari keadaan kontinu, NPC yang tenang dan terpicu berbicara dengan kehalusan berbeda tanpa label emosi. `fear_like` di sini hanyalah fitur turunan (`threat_eff × (1 − dominance)`), bukan input keputusan.

### 10.3 Pola kalimat (tata bahasa berfitur)

Format file (JSON; gaya Tracery dengan syarat berfitur):

```json
{
  "id": "greet.basic",
  "act": "Greet",
  "conditions": { "manner.warmth": [-1, 1], "setting": ["public", "private"] },
  "patterns": [
    { "w": 3.0, "tpl": "{address}{sep}{greeting}{particle}" },
    { "w": 1.0, "tpl": "{greeting}, {address}{particle}" },
    { "w": 0.5, "tpl": "{greeting}{particle}" }
  ],
  "slots": {
    "address":  { "concept": "sapaan_lawan", "pick": "by_relation" },
    "greeting": { "concept": "salam",        "pick": "by_register" },
    "particle": { "concept": "partikel_sopan", "optional": 0.6, "pick": "by_register" }
  },
  "modifiers": {
    "arousal_high": "truncate",
    "fear": "hedge",
    "intensity_high": "emphasize"
  }
}
```

Mode pemilihan slot:

| Mode | Perilaku |
|---|---|
| `by_register` | kandidat dipilih paling dekat ke `r*`, ditimbang preferensi idiolek |
| `by_relation` | sapaan menurut hubungan dan status (gelar, istilah kekerabatan, nama) |
| `by_metaphor` | memilih metafora dari `metaphor_domain_weights` |
| `fixed` | bentuk tetap (misalnya salam ritual) |

### 10.4 Pemilihan leksem

Kandidat disaring (dialek, era, tabu menurut `taboo_avoidance`), lalu diberi skor:

```
score(l) = - a * |register(l) - r*|
           + b * idiolect.pref(l)
           + c * warmth_match(l, manner.warmth)
           - d * repetition_penalty(l, riwayat_penutur)
           + e * (1 - vulgarity_penalty)
```

Pilihan memakai softmax dengan suhu kecil dan RNG berkunci:

```
seed = hash(world_seed, speaker_id, act_event_id, slot_index)
```

Dengan seed ini, replay menghasilkan teks yang sama, tetapi dua NPC (atau dua kejadian) tetap bervariasi.

### 10.5 Realisasi frame proposisi

Untuk `Tell` dan topik dunia, isi berasal dari **frame** (bukan teks langsung):

```
Frame Event(war, actor=Kerajaan_A, target=Kerajaan_B)
Frame Change(good="biji-bijian", direction=down, magnitude=large)
Frame Causal(cause=Event(war), effect=Change(...))
```

Setiap tipe frame punya leksikalisasi per bahasa, sikap (dari afek dan stake), dan **penanda evidensialitas** dari provenance belief:

| Provenance | Penanda (ilustrasi) |
|---|---|
| lihat sendiri | "kulihat sendiri...", "aku saksinya" |
| dengar dari sumber tepercaya | "kata si pedagang...", "kudengar dari ..." |
| rumor | "katanya...", "orang-orang bilang..." |
| simpulan sendiri | "kurasa...", "pasti karena..." |

Dengan begitu, jenis pengetahuan NPC terlihat langsung dalam kalimat.

### 10.6 Modulasi afek

| Fitur keadaan | Efek pada teks |
|---|---|
| arousal tinggi, regulasi rendah | kalimat pendek dan terputus, pengulangan, tanda seru |
| dominance rendah | hedging, partikel pelembut, kalimat tidak selesai |
| valence rendah, arousal rendah | jawaban singkat, jeda ("..."), minim detail |
| membeku (tindakan terpilih `freeze`) | tidak menjawab; hanya narasi gestur |
| arousal tinggi, dominance tinggi | pernyataan langsung, perintah |

### 10.7 Anti-pengulangan dan variasi

- **Riwayat penggunaan:** ring buffer N pola dan leksem terakhir per pasangan penutur–pendengar; yang baru dipakai dapat penalti.
- **Variasi bersumber dari kombinasi:** 30 pola × register × idiolek × isi memberi ruang yang jauh lebih luas daripada menulis tiap kalimat.
- **Pengukuran:** n-gram unik per 1.000 dialog dan tingkat pengulangan (bagian 18).

### 10.8 Kerangka GDScript (ilustrasi, belum dijalankan)

```gdscript
class_name Realizer
extends RefCounted

var _grammar: GrammarDB
var _lex: LexiconIndex

func realize(reply: SocialAct, speaker: NpcView, listener: NpcView, ctx: ConvContext) -> Utterance:
    var rng := KeyedRng.new(ctx.world_seed, speaker.id, reply.id)
    var r_star := RegisterModel.target(speaker, listener, ctx)
    var gr: Grammar = _grammar.pick(reply.act, reply.manner, ctx, rng)
    var pattern: String = gr.pick_pattern(speaker.idiolect, rng)
    var out := pattern
    for slot_name in gr.slots_in(pattern):                     # urutan tetap
        var cand := _lex.candidates(gr.slot(slot_name), speaker, listener)
        var chosen := _pick_lexeme(cand, r_star, speaker.idiolect, reply.manner, rng)
        out = out.replace("{%s}" % slot_name, chosen.surface)
    out = AffectModulator.apply(out, speaker.affect, speaker.idiolect, rng)
    return Utterance.new(out, r_star)
```

Aturan: tidak ada referensi ke Node atau scene tree. Iterasi hanya pada struktur berurutan.

---

## 11. Narasi gestur dan topik dunia

### 11.1 Narasi gestur sebagai kanal terpisah

Kalimat seperti "Kepala Desa duduk tegak di atas tumpukan kulit beruang, mata menyipit menilaimu" adalah kanal tersendiri yang diturunkan dari tubuh dan afek, bukan dari skrip. Tabel aturan (ilustrasi):

| Kondisi (fitur kontinu) | Tag gestur | Contoh frasa |
|---|---|---|
| dominance tinggi, arousal rendah | `posture_upright` | "duduk tegak" |
| kepercayaan rendah terhadap pemain, perhatian tinggi | `eyes_narrow` | "mata menyipit menilaimu" |
| dominance rendah, valence rendah | `posture_slump`, `gaze_down` | "bahunya turun, pandangan jatuh ke tanah" |
| arousal tinggi, regulasi rendah | `fidget`, `breath_fast` | "jemarinya gelisah" |
| valence tinggi, keintiman tinggi | `lean_in`, `smile_small` | "condong sedikit ke arahmu, tersenyum kecil" |
| penekanan budaya tinggi (menahan ekspresi) | `jaw_tight`, `blink_fast` | "rahangnya mengeras, ia berkedip cepat" |
| membeku | `still` | "ia diam, tak bergerak" |

Tag dipilih lewat aturan berfitur, kemudian direalisasi oleh tata bahasa `gesture.*` dengan variasi idiolek dan penalti pengulangan. Gestur dapat muncul tanpa ucapan (NPC memilih diam).

### 11.2 Topik dunia dan pertanyaan balik

Dialog dunia (perang yang menjatuhkan harga pangan, NPC yang berduka, NPC menanyakan kabar anak pemain, klaim pemain) memakai lapisan proposisi dan belief di `NPC_SYSTEM.md` (11.3 dan `THE_CHRONICLES_GRAND_DESIGN.md` bagian 10). Hubungannya dengan dialog:

- **Pemilihan topik** oleh NPC menghasilkan `Tell` atau `Ask` dengan `topic` berupa proposisi. Realizer mengubahnya lewat frame (10.5).
- **`PendingQuestion`** muncul sebagai saran kontekstual berbobot tinggi (5.1). Pilihan jawaban dibangun dari kebenaran dunia, ditambah menghindar, menolak, atau berbohong dengan nada tertentu.
- **Topik sensitif:** kesediaan menjawab dihitung dari `willingness` (kepercayaan, keintiman, `sensitivity`, penonton, norma pengungkapan). Penolakan berupa diam atau gestur adalah informasi bagi pemain.
- **Klaim pemain** dicatat sebagai `Claim`, dinilai oleh model kredibilitas, dan menghasilkan reaksi yang beragam (tertawa, memarahi, meminta bukti, percaya).

---

## 12. Ekspresi potret: FaceParams

### 12.1 Parameter **[Keputusan]**

```
FaceParams { brow_height, brow_tilt, brow_furrow, eye_open, gaze_x, gaze_y,
             mouth_curve, mouth_open, mouth_tension, cheek_flush, tear, head_tilt }
```

| Parameter | Rentang | Netral | Arti |
|---|---|---|---|
| brow_height | −1..1 | 0 | alis turun (−) sampai naik (+) |
| brow_tilt | −1..1 | 0 | ujung dalam turun (−, kesan tegas/marah) sampai ujung dalam naik (+, cemas/sedih) |
| brow_furrow | 0..1 | 0 | kerutan antar-alis |
| eye_open | 0..1 | ≈ 0,6 | kelopak menutup (0) sampai terbuka lebar (1) |
| gaze_x, gaze_y | −1..1 | 0, 0 | pergeseran pandangan dari kontak mata langsung (y − = ke bawah) |
| mouth_curve | −1..1 | 0 | sudut mulut turun (−) sampai naik (+) |
| mouth_open | 0..1 | 0 | mulut menutup sampai terbuka (bicara dan terkejut) |
| mouth_tension | 0..1 | 0 | bibir menegang atau mengatup |
| cheek_flush | 0..1 | 0 | rona pipi (malu, romantis, marah) |
| tear | 0..1 | 0 | genangan sampai air mata mengalir |
| head_tilt | −1..1 | 0 | kemiringan kepala (penasaran, ragu, empati); sisi dari seed NPC |

### 12.2 Fitur turunan untuk tampilan

Pemetaan memakai fitur yang diturunkan dari appraisal dan afek. Ini **bukan label emosi sebagai input keputusan**; ia hanya dihitung untuk tampilan:

| Fitur | Definisi (ilustrasi) |
|---|---|
| surprise_f | `novelty` |
| anger_f | `unfairness × intent × dominance` |
| worry_f | `threat_eff × (1 − dominance)` |
| shame_f | `face_threat_diterima × (1 − dominance)` |
| grief_f | `loss_magnitude × (1 − 0,6 × regulation)` |
| delight_f | `max(0, valence) × arousal` |
| romantic_f | `romantic_interest × arousal` |
| effort_f | dorongan `understand` atau konsentrasi |
| smirk | `humor_aksi × (1 − face_threat)` |

### 12.3 Pemetaan dasar (titik awal, bukan kalibrasi)

```
brow_height   = clamp(  0.6*surprise_f + 0.3*(arousal - 0.5) - 0.35*anger_f )
brow_tilt     = clamp(  0.8*worry_f + 0.5*grief_f - 0.8*anger_f )
brow_furrow   = clamp(  0.7*anger_f + 0.4*effort_f + 0.3*pain )
eye_open      = clamp(  0.6 + 0.35*surprise_f + 0.2*(arousal - 0.5) - 0.3*fatigue - 0.15*grief_f )
gaze_y        = clamp( -0.7*shame_f - 0.3*grief_f )
gaze_x        = side * clamp( 0.8 * max(shame_f, 0.6*worry_f) )
mouth_curve   = clamp(  0.9*delight_f - 0.7*max(0, -valence) + 0.3*smirk )
mouth_open    = clamp(  0.5*surprise_f + 0.3*arousal*speech_gate )
mouth_tension = clamp(  0.6*suppression + 0.5*anger_f + 0.3*worry_f )
cheek_flush   = clamp(  0.6*shame_f*arousal + 0.5*romantic_f )
tear          = smoothstep(0.5, 0.9, grief_f*(1 - 0.6*regulation) + 0.3*worry_f )
head_tilt     = side * clamp( 0.5*effort_f + 0.3*doubt )
```

`side` (−1 atau +1) berasal dari seed NPC agar konsisten. Koefisien perlu disetel lewat alat pratinjau (slider afek → wajah) sebelum dipakai.

### 12.4 Aturan ekspresi budaya (penekanan dan kebocoran)

```
suppression_p = clamp( culture.display_rules[kelas_ekspresi] * (0.5 + 0.5*audience) * (0.3 + 0.7*regulation) )
shown_p       = neutral_p + (raw_p - neutral_p) * (1 - suppression_p)
```

- **Kebocoran (mikro-ekspresi):** untuk parameter pada himpunan `{brow_furrow, mouth_tension, eye_open}`, dengan peluang per detik `≈ suppression × arousal`, muncul denyut singkat (120–250 ms) berukuran ≈ 40% nilai mentah. Ini memungkinkan pemain jeli membaca emosi yang disembunyikan.
- Aturan ini adalah **presentasi**: diturunkan dari state simulasi, tidak mengubahnya.

### 12.5 Dinamika waktu

Penghalusan tiap parameter dengan konstanta waktu berbeda:

```
p += (target - p) * (1 - exp(-dt / tau_p))
```

| Parameter | tau (detik) |
|---|---|
| alis | 0,08 |
| kelopak mata (kedipan) | 0,05 |
| pandangan | 0,15 |
| sudut mulut | 0,12 |
| mulut terbuka (bicara) | 0,06 |
| tegang bibir | 0,20 |
| kemiringan kepala | 0,40 |
| rona pipi | 1,5 |
| air mata | 2,5 |

Elemen hidup tambahan:

- **Kedipan:** interval `lerp(6 s, 2 s, arousal)` dengan jitter bersandar seed, durasi ≈ 0,15 s.
- **Napas:** gerak halus bahu atau dada dengan laju naik seiring arousal.
- **Mikro-saccade:** getaran kecil pandangan (amplitudo ≈ 0,02) beberapa kali per detik.
- **Lip-sync sederhana:** `mouth_open` mengikuti pola suku kata saat teks ditampilkan, tanpa audio.

### 12.6 Implementasi di Godot 2D

Potret dibangun berlapis (kulit, rambut, wajah, pakaian). Karena wajah sudah prosedural, fitur wajah paling hemat **digambar dari kode** menurut parameter, tanpa aset per ekspresi:

| Elemen | Implementasi |
|---|---|
| Alis kiri dan kanan | `Line2D` dengan 3 titik; `brow_height`, `brow_tilt`, `brow_furrow` menggeser titik |
| Kelopak dan mata | pupil sebagai offset pada sprite, kelopak atas sebagai kurva atau masker; `eye_open`, `gaze_*` |
| Mulut | `Line2D` 5 titik untuk bibir, poligon dalam untuk `mouth_open`; `mouth_curve`, `mouth_tension` |
| Rona pipi | lapisan semi-transparan dengan alfa = `cheek_flush` |
| Air mata | lapisan kecil atau partikel di sepanjang pipi dengan intensitas = `tear` |
| Kemiringan kepala | rotasi lapisan kepala terhadap pivot leher (beberapa derajat) |

Agar generator potret dan rig wajah saling kompatibel, tetapkan **jangkar standar** yang diekspos setiap bentuk wajah:

```
FaceAnchors { brow_l[3], brow_r[3], eye_l, eye_r, lid_l, lid_r,
              mouth_l, mouth_r, lip_upper, lip_lower, cheek_l, cheek_r, jaw, neck_pivot }
```

Kerangka (ilustrasi; bagian UI boleh memakai Node):

```gdscript
class_name FaceRig
extends Node2D

var _smoothed := FaceParams.new()

func apply(target: FaceParams, dt: float) -> void:
    _smoothed.smooth_toward(target, dt)          # konstanta waktu per parameter
    _update_brows(_smoothed)
    _update_eyes(_smoothed)
    _update_mouth(_smoothed)
    _update_overlays(_smoothed)                  # rona, air mata
    $Head.rotation_degrees = _smoothed.head_tilt * 6.0
```

Pemetaan afek → `FaceParams` (12.2–12.4) adalah fungsi murni di paket simulasi tanpa Node; `FaceRig` hanya menggambar.

---

## 13. Antarmuka pemain

### 13.1 Tata letak yang diusulkan **[Usulan]**

```
┌──────────────────────────────────────────────────────────────┐
│ [Potret]  Nama · gelar · relasi              (konteks dunia   │
│ [FaceRig] ───────────────────────────        diredam)         │
│           Narasi gestur (kanal tersendiri)                    │
│ ┌──────────────────────────────────────────────────────────┐ │
│ │ Ucapan NPC (teks dari realizer)                          │ │
│ └──────────────────────────────────────────────────────────┘ │
│ Bilah tanggapan:  [1 Saran] [2 Saran] [3 Saran] [Lainnya] [⌨]│
│ Komposer (muncul bila memilih aksi berucap):                  │
│   [address ▾] [core ▾] [particle ▾] [metaphor ▾]  Nada: ◄─►  │
│   Pratinjau kalimat + petunjuk risiko                         │
└──────────────────────────────────────────────────────────────┘
```

### 13.2 Perilaku

- **Bilah tanggapan:** 3–6 saran kontekstual dengan pintasan angka (sudah ada di antarmuka), tombol "Lainnya" (penjelajah verba), dan kolom teks bebas opsional.
- **Komposer:** hanya muncul untuk aksi berucap; slot bawaan terisi otomatis dari idiolek pemain; pratinjau selalu tampil.
- **Chip pratinjau teks bebas:** menampilkan aksi dan nada yang terdeteksi; pemain dapat mengoreksi sebelum mengirim.
- **Petunjuk risiko:** ikon dan teks pendek (misalnya "mungkin dianggap kurang ajar"), hanya bila pemain mengetahuinya (budaya sudah dipelajari, kejadian serupa pernah dilihat). Tanpa angka. Tidak bergantung pada warna saja.
- **Layanan domain** (misalnya daftar pekerjaan) muncul sebagai panel saat topik atau aksi sedang `Request(pekerjaan)`, bukan sebagai menu utama.
- **Panel debug (pengembang):** jejak keputusan NPC, profil diksi, kontribusi appraisal, `FaceParams`; tidak tampil bagi pemain.
- **Aksesibilitas:** ukuran teks dapat diatur, kontras cukup, navigasi keyboard dan gamepad, opsi mempercepat atau melewati animasi teks.

### 13.3 Perbaikan dari prototipe saat ini

- Label dan teks dunia di belakang overlay dialog masih terlihat; redam atau sembunyikan saat mode dialog aktif.
- Daftar pekerjaan menimpa panel profil NPC di kanan; pindahkan ke panel layanan yang tidak menutup informasi profil.

---

## 14. Implementasi dalam GDScript (tahap awal) **[Usulan]**

Bagian ini mengasumsikan keputusan arsitektur tahap awal: simulasi dan tampilan dipisah dengan batas pesan, simulasi tidak bergantung pada scene tree. Bila core dipindah ke bahasa lain kelak, antarmuka pesan di bawah ini tetap berlaku.

### 14.1 Struktur folder

```
sim/
  core/        command.gd  event.gd  registry.gd  keyed_rng.gd  sim_clock.gd
  dialogue/    social_act_def.gd  social_act.gd  utterance.gd
               lexicon_index.gd  lexicon_matcher.gd  diction_profiler.gd
               register_model.gd  idiolect.gd  grammar_db.gd  realizer.gd
               frame_realizer.gd  gesture_rules.gd  suggestion_ranker.gd
  face/        face_params.gd  face_mapper.gd
content/
  acts/        *.json
  lexicon/<lang>/  *.json
  grammar/<lang>/  *.json
  cultures/    *.json
ui/
  dialogue/    dialogue_panel.tscn  composer.tscn  face_rig.gd  response_bar.tscn
tools/
  validate_content.gd   golden_tests/   population_tests/
```

**Aturan batas:** tidak ada referensi ke `Node`, `Control`, `SceneTree`, atau `get_node` di dalam `sim/`. UI hanya mengirim `Command` dan membaca `Event` dan `Snapshot`. Satu aturan tinjauan kode cukup untuk menjaganya: "tidak ada kelas UI di folder `sim/`".

### 14.2 Kelas utama

| Kelas | Tanggung jawab |
|---|---|
| `ActRegistry` | memuat dan menyediakan definisi aksi; sumber tunggal jenis aksi |
| `LexiconIndex` | indeks leksem per konsep, dialek, slot; pencarian cepat |
| `LexiconMatcher` | trie untuk teks bebas (pencocokan terpanjang) |
| `DictionProfiler` | teks atau slot → `DictionProfile` |
| `RegisterModel` | `expected_register` dan `target` untuk realizer |
| `Idiolect` / `IdiolectFactory` | bangkitkan dan kelola gaya bahasa NPC |
| `GrammarDB` | memuat pola kalimat berfitur, memilih menurut aksi dan syarat |
| `Realizer` / `FrameRealizer` | SocialAct dan frame → teks |
| `GestureRules` | fitur kontinu → tag gestur → narasi |
| `SuggestionRanker` | saran kontekstual |
| `FaceMapper` | afek dan appraisal → `FaceParams` (fungsi murni) |
| `KeyedRng` | RNG berkunci deterministik |

### 14.3 Struktur data (ilustrasi)

```gdscript
class_name SocialAct
extends RefCounted

var id: int
var actor: int
var target: int
var act: StringName
var manner: Manner
var channel: StringName
var topic: Proposition          # opsional
var utterance: Utterance        # opsional
var context: ConvContext
```

```gdscript
class_name KeyedRng
extends RefCounted
# RNG deterministik berkunci (world_seed, kunci...). Implementasi (splitmix64 atau xoshiro)
# harus ditulis dan DIUJI dengan golden vector. Catatan teknis yang perlu diverifikasi:
# - int GDScript 64-bit; operator >> adalah shift aritmetika, sehingga perlu masking
#   untuk meniru shift logika.
# - jangan mengandalkan hash() bawaan; urutan atau nilainya tidak dijamin stabil antar versi.
func _init(world_seed: int, k1: int, k2: int = 0, k3: int = 0) -> void: pass
func next_u32() -> int: return 0
func next_float() -> float: return 0.0
func pick_weighted(weights: PackedFloat32Array) -> int: return 0
```

### 14.4 Pedoman determinisme dan performa dalam GDScript

- Iterasi hanya pada array atau kunci yang diurutkan; jangan bergantung pada urutan iterasi `Dictionary`.
- Gunakan integer atau fixed-point untuk logika diskret; float untuk nilai kontinu yang dirata-ratakan, dan uji hash state lintas platform.
- Data berbasis kolom (`PackedFloat32Array`, `PackedInt32Array`) untuk struktur yang dipindai sering; objek `RefCounted` untuk data yang jarang.
- Indeks leksikon dan tata bahasa dibangun saat pemuatan, bukan saat realisasi.
- GDScript bertipe statis di seluruh `sim/`.
- Simulasi dijalankan headless lewat skrip uji, dengan tes regresi hash dan benchmark kecil.

### 14.5 Antarmuka pesan

```
Command:  SendSocialAct(act: SocialAct)  |  ConfirmFreeText(parse_id) | CancelFreeText(parse_id)
Event:    SocialActPerformed(act)  |  NpcReplied(reply_act, utterance, face_params, gesture_text)
          |  FreeTextParsed(parse_id, candidate_act, preview)  |  NoAct(reason_code)
Query:    SuggestedActs(npc_id)  |  ComposerOptions(act_id, npc_id)  |  Snapshot(npc_id)
```

UI tidak pernah memanggil fungsi di dalam `sim/` selain lewat antarmuka ini.

---

## 15. Format data dan struktur konten **[Usulan]**

- **Format:** JSON untuk tahap awal (mudah diparsing di GDScript dan ramah kontributor); format lain dapat dipakai belakangan selama skemanya sama.
- **Satu file per entri besar** (aksi, budaya); leksem dapat dikelompokkan per kategori file agar mudah ditinjau.
- **Konvensi ID:** `addr.kau.v1` (kategori.bentuk.versi); ID stabil karena dirujuk dari ledger dan memori.
- **Versi skema:** setiap file memuat `schema_version`; pemuat menolak versi yang tidak dikenal.
- **Paket konten:** manifest berisi `id`, `version`, `lang`, `depends_on`, dan daftar file. Paket divalidasi saat dimuat dan di CI; paket yang melanggar registry ditolak seluruhnya.
- **Validator (`tools/validate_content.gd`)** memeriksa:
  - rentang nilai (`register`, `warmth`, `taboo`, dan seterusnya),
  - ID unik dan rujukan valid (konsep, budaya, tata bahasa),
  - setiap konsep yang dipakai tata bahasa punya minimal satu bentuk di setiap dialek yang didukung,
  - tata bahasa tidak siklik dan semua slot terselesaikan,
  - setiap aksi merujuk tata bahasa yang ada dan respons yang terdaftar.
- **Pengodean:** UTF-8; teks pemain dinormalisasi sebelum dicocokkan.
- **Lokalisasi:** paket bahasa terpisah dari definisi aksi (yang bahasa-netral).

---

## 16. Anggaran performa (perkiraan kasar, belum diukur)

| Operasi | Target ilustrasi | Catatan |
|---|---|---|
| Realisasi satu ucapan | < 1 ms | indeks leksikon dan tata bahasa dibangun saat pemuatan |
| Profil diksi (teks bebas pendek) | < 0,5 ms | trie, tanpa alokasi besar |
| Saran kontekstual | < 2 ms | dihitung saat giliran berganti, bukan tiap frame |
| Pemetaan `FaceParams` | beberapa mikrodetik | fungsi murni, diperbarui saat afek berubah |
| Memori leksikon (1.000 leksem) | ratusan KB | perkiraan, tergantung representasi |

- Realisasi dan diksi dihitung hanya untuk interaksi F0 dan F1; interaksi NPC↔NPC di F2 dirangkum sebagai aksi + nada tanpa teks.
- Seluruh angka di tabel hanya anggaran perancangan. Ukur lewat benchmark kecil sejak awal, dan sesuaikan.

---

## 17. Batas konten dan penyaringan

Ringkasan dari `CONTENT_BOUNDARIES.md` yang berlaku untuk sistem dialog. Daftar item yang tidak dibangun tetap hanya ada di `forbidden.md`.

- **Registry tertutup:** hanya aksi, leksem, dan pola tata bahasa terdaftar yang ada di dunia. Teks yang tidak terpetakan menghasilkan `NoAct` dengan pesan netral seragam, tanpa mengulang isi, tanpa efek ke state, memori, atau reaksi NPC.
- **Validator Command** berlaku untuk semua aktor. Aksi bertipe merugikan (termasuk `Threaten`) menolak target di bawah usia dewasa melalui `target_constraints`.
- **Konten leksikon:** hanya entitas fiksi (agama, suku, budaya fiktif). Tidak ada leksem yang merujuk kelompok nyata atau berfungsi sebagai hinaan terhadap kelompok nyata. Paket konten ditinjau manusia dan diperiksa lint di CI; paket yang melanggar ditolak seluruhnya.
- **Jalur ML dan LLM (opsional):** keluaran berupa usulan yang melewati registry dan validator; keluaran penghalusan teks disaring dan jatuh kembali ke teks tata bahasa bila gagal.
- **Hubungan antartokoh** hanya berupa fakta dan konsekuensi (status, kabar, reaksi), tanpa adegan. Romansa remaja terbatas pada ketertarikan, pengakuan, dan kencan sederhana, dan tidak melibatkan interaksi lintas batas usia.
- **Tampilan konten gelap yang diizinkan** (kekerasan antar-dewasa, duka) dapat diatur per kategori di klien dan tidak memengaruhi simulasi.

---

## 18. Pengujian

| Uji | Memeriksa |
|---|---|
| Validasi konten | rentang nilai, ID unik, rujukan valid, tata bahasa tidak siklik, cakupan konsep per dialek |
| Golden test teks | untuk seed dan keadaan tetap, keluaran realizer identik di semua platform |
| Determinisme | `KeyedRng` lulus golden vector; hasil realizer dan `FaceMapper` murni fungsi dari state dan seed |
| Monotonisitas register | `expected_register` yang lebih tinggi menghasilkan pemilihan leksem yang tidak lebih kasar |
| Populasi diksi | ucapan yang sama ke 1.000 NPC berprofil beragam menghasilkan distribusi respons masuk akal dan tidak didominasi satu respons |
| Tabu dan skrip | pengakuan dengan kata tabu atau gaya terlalu langsung secara konsisten menurunkan peluang penerimaan di budaya yang relevan |
| Anti-eksploitasi | spam kata sopan dan pengulangan frasa tidak menghasilkan keuntungan relasi tak terbatas |
| Variasi teks | n-gram unik per 1.000 dialog, tingkat pengulangan, jumlah pola yang tidak pernah terpilih |
| Pengurai teks bebas | akurasi aksi dan nada pada himpunan kalimat berlabel; kalimat ambigu menghasilkan `NoAct` atau koreksi, bukan tebakan berat |
| `NoAct` | teks tak terpetakan tidak mengubah state dan tidak memicu reaksi NPC |
| Fuzzing perintah | aksi dan target acak tidak pernah mencapai jalur terlarang; aksi merugikan terhadap target di bawah dewasa selalu ditolak |
| FaceParams | rentang valid, tidak ada lonjakan tak wajar, penekanan budaya mengurangi ekspresi sesuai arah, kebocoran hanya pada himpunan yang ditentukan |
| UI | pintasan, navigasi keyboard, tidak ada teks atau panel yang tumpang tindih, petunjuk risiko hanya muncul bila diketahui pemain |
| Performa | realisasi dan profil diksi dalam anggaran (bagian 16) pada perangkat target |
| Sensitivitas | perturbasi ±10% pada koefisien diksi dan afek tidak membuat distribusi respons melompat |

---

## 19. Risiko dan hal yang masih terbuka

| Item | Status | Catatan |
|---|---|---|
| Biaya penulisan leksikon dan tata bahasa | Risiko | mulai dari slot paling berdampak, satu bahasa dan dua budaya, lalu perluas |
| Kualitas teks tanpa LLM terasa datar | Risiko | ukur pengulangan, tulis ulang pola yang paling sering muncul, tambah lapisan idiolek dan register |
| Kesalahan pengurai teks bebas | Risiko | pratinjau dan konfirmasi wajib; `NoAct` bila ambigu |
| Komposer terasa seperti formulir | Risiko | isian otomatis dari idiolek pemain; tampilkan hanya slot yang bermakna |
| Ekspresivitas pragmatik (sarkasme, ironi) | Risiko | tidak terbaca dari kata; tangkap lewat nada yang dipilih eksplisit |
| Mesh dan rig wajah tidak seragam antar-gaya potret | Risiko | tetapkan jangkar standar (`FaceAnchors`) pada generator potret |
| Kalibrasi koefisien (diksi, afek, ekspresi) | **[Terbuka]** | butuh harness dan alat pratinjau |
| Bahasa utama game (Indonesia modern, bahasa fiksi, atau campuran) | **[Terbuka]** | memengaruhi leksikon, morfologi, dan penulisan |
| Jumlah dan jarak dialek | **[Terbuka]** | memengaruhi pemahaman dan kompetensi pemain |
| Model register (kontinu 0–1 atau beberapa tingkat diskret) | **[Terbuka]** | usulan: kontinu di data, tingkat diskret hanya untuk tampilan tanda |
| Teks bebas di rilis awal atau ditunda | **[Terbuka]** | komposer dan saran sudah cukup untuk fungsi inti |
| Format akhir data (JSON atau lainnya) | **[Terbuka]** | JSON untuk tahap awal |
| Bahasa implementasi core | **[Terbuka]** | kerangka kode di sini GDScript; antarmuka pesan tetap berlaku bila core dipindah |
| Pembelajaran kosakata pemain (cara memperoleh dan batasnya) | **[Terbuka]** | perlu keputusan desain progres sosial |
| Suara (voice) | Di luar cakupan | belum dibahas; teks dan ekspresi saja |

---

## Lampiran A. Contoh menyeluruh: pengakuan perasaan (ilustrasi)

Semua angka adalah ilustrasi hitungan manual, tidak dikalibrasi.

**Tokoh:** Wira (pemain, 24 tahun, petani, budaya Cakra) dan Laras (22 tahun, budaya Cakra, konservatif, persetujuan keluarga dibutuhkan). Setting pribadi (tidak ada penonton).

### A.1 Dua cara menyusun ucapan

| | Opsi 1 | Opsi 2 |
|---|---|---|
| Aksi | `Confess` | `Confess` |
| Nada | directness +0,8, warmth +0,4 | directness −0,5, warmth +0,6 |
| Slot | address: "kau"; core: "Laras, putri Ki Arga, aku ingin jadi pendampingmu" | address: "engkau"; metafora: "seperti embun di lereng pagi"; core: "maukah berjalan bersamaku di musim panen" |
| Profil diksi | `register ≈ 0,30`, `honorific = Correct`, `directness ≈ +0,8`, `taboo_hits = [(menyebut nama ayah langsung, 0,7)]` | `register ≈ 0,55`, `directness ≈ −0,5`, `metaphor = Nature`, tanpa tabu |

SocialAct untuk opsi 2 (ringkas):

```json
{
  "act": "Confess", "actor": 1, "target": 42,
  "manner": { "warmth": 0.6, "dominance": 0.0, "directness": -0.5, "humor": 0.0, "intensity": 0.5 },
  "channel": "Speech",
  "utterance": {
    "slots": { "address": "addr.engkau.v1", "metaphor": "met.nature.embun.v1", "core": "core.ajak_musim_panen.v1" },
    "diction": { "register_level": 0.55, "honorific_use": "Correct", "directness": -0.5,
                 "metaphor_domain": "Nature", "taboo_hits": [] }
  },
  "context": { "setting": "private", "audience": [] }
}
```

### A.2 Penilaian oleh Laras

Parameter Laras: `interest = 0,55`, `family_approval = 0,4`, `readiness = 0,6`, `sincerity = 0,8`, `opportunity_cost = 0,2`, `social_risk = 0,5`. Rumus utilitas penerimaan ada di `NPC_SYSTEM.md` 14.3.

| | script_fit | taboo_offense | U | P(menerima atau menunda) |
|---|---|---|---|---|
| Opsi 1 | 0,2 | 0,7 | 0,49 | ≈ 16% |
| Opsi 2 | 0,85 | 0 | 1,52 | ≈ 85% |

Bila persetujuan keluarga diwajibkan oleh skrip budaya, sebagian massa pada "menerima" beralih ke respons **Defer ke keluarga**.

### A.3 Respons dan realisasi

Hasil sampel (seed tetap): opsi 2 menghasilkan respons `Accept` dengan bentuk Defer, dan opsi 1 menghasilkan `Refuse` kasar.

Realizer menghasilkan teks berbeda bergantung idiolek dan afek:

- **Laras** (formalitas tinggi, verbosity 0,7, domain metafora alam): "Kata-katamu menenangkan seperti embun, Wira. Bicaralah dengan ayahku setelah panen."
- **Tetangga bernama Sari** (formalitas rendah, singkat, langsung) pada situasi yang sama: "Hm. Boleh. Tapi bicara dulu sama keluargaku, ya."
- **Laras pada opsi 1** (arousal naik, ada pelanggaran tabu): "Jangan sebut nama ayahku seperti itu."

Narasi gestur (kanal terpisah): opsi 2: "Laras menunduk sejenak, ujung bibirnya terangkat." Opsi 1: "Rahang Laras mengeras; ia memalingkan wajah."

### A.4 FaceParams Laras (hasil pemetaan 12.3)

Fitur turunan opsi 2: `surprise_f=0,3`, `worry_f=0,05`, `shame_f=0,15`, `romantic_f=0,30`, `effort_f=0,1`, `valence=+0,4`, `arousal=0,5`, `suppression=0,3`. Opsi 1: `surprise_f=0,2`, `anger_f=0,24`, `worry_f=0,04`, `shame_f=0,16`, `effort_f=0,1`, `valence=−0,3`, `arousal=0,6`, `suppression=0,4`.

| Parameter | Opsi 2 (hangat) | Opsi 1 (tersinggung) |
|---|---|---|
| brow_height | 0,18 | 0,07 |
| brow_tilt | 0,04 | −0,16 |
| brow_furrow | 0,04 | 0,21 |
| eye_open | 0,71 | 0,69 |
| gaze_y | −0,11 | −0,11 |
| mouth_curve | 0,18 | −0,21 |
| mouth_tension | 0,20 | 0,37 |
| cheek_flush | 0,20 | 0,06 |

Aturan ekspresi budaya mengurangi ekspresi yang tampak sebesar `suppression`, dan pada opsi 1 `brow_furrow` dan `mouth_tension` dapat "bocor" sebagai mikro-ekspresi bila ekspresi ditekan.

### A.5 Dampak ke state

- **Opsi 2:** `romantic_interest` naik, `trust` naik sedikit, tercatat `Commitment` untuk bertemu keluarga setelah panen (thread terbuka dan event kelanjutan, tetap ada saat Laras diturunkan resolusinya).
- **Opsi 1:** `resentment` dan `fear` naik sedikit, `affection` turun, belief "Wira kurang tahu adat" terbentuk (sumber: pengalaman langsung). Tanpa penonton, tidak ada saksi yang menyebarkan kabar.

---

## Lampiran B. Glosarium

| Istilah | Arti |
|---|---|
| SocialAct | struktur tunggal untuk aksi komunikasi pemain dan NPC |
| Manner | nada: warmth, dominance, directness, humor, intensity |
| Utterance | ucapan: slot terpilih + profil diksi |
| Leksem | kata atau frasa bertanda fitur sosial |
| Register | tingkat kehalusan atau keakraban kata (0–1) |
| Profil diksi | ringkasan fitur sosial sebuah ucapan yang dibaca simulasi |
| Idiolek | gaya bahasa pribadi satu NPC |
| Akomodasi | penyesuaian bahasa penutur ke lawan bicara |
| Frame | struktur makna (peristiwa, perubahan, sebab-akibat) sebelum menjadi kalimat |
| Evidensialitas | penanda sumber pengetahuan (lihat, dengar, rumor, simpulan) |
| FaceParams | parameter kontinu ekspresi wajah |
| FaceAnchors | jangkar standar pada wajah prosedural untuk rig |
| NoAct | hasil untuk teks yang tidak terpetakan ke aksi terdaftar; tanpa efek |
| Registry tertutup | satu-satunya sumber jenis aksi, leksem, dan entri yang diizinkan |
| PendingQuestion | pertanyaan yang menunggu jawaban pemain |
| Pasangan berdekatan | pasangan aksi dan respons yang wajar (misalnya Request → Accept atau Refuse) |
