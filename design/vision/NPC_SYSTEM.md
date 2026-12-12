# THE CHRONICLES — Sistem NPC

**Dokumen:** `NPC_SYSTEM.md`
**Status:** Draf desain, versi 2 (menambah kebutuhan, tujuan, relasi, ledger, romansa dan keluarga, batas konten)
**Bagian dari:** `THE_CHRONICLES_GRAND_DESIGN.md` (rujukan: Bagian 5 LOD, 7 NPC, 8 Hubungan, 9 Interaksi, 10 Pengetahuan)

---

## 0. Cara membaca dokumen ini

| Tag | Arti |
|---|---|
| **[Keputusan]** | Sudah dipilih eksplisit oleh pemilik proyek |
| **[Usulan]** | Hasil diskusi desain, direkomendasikan tetapi belum dikunci |
| **[Terbuka]** | Belum diputuskan |

Catatan:

- Semua angka, koefisien, dan contoh perhitungan adalah **ilustrasi hitungan manual**. Belum dikalibrasi dan belum dijalankan sebagai kode.
- Potongan kode (pseudo-Rust/RON) hanya notasi untuk struktur, bukan implementasi teruji.
- Bahasa implementasi core belum diputuskan.

### Peta dokumen

| Bagian | Isi |
|---|---|
| 1–6 | sasaran, pipeline, data NPC, persepsi dan memori, appraisal dan afek, keputusan |
| 7–8 | kebutuhan, nilai, tujuan, arbitrasi, perencanaan |
| 9 | relasi, dendam, ikatan traumatis, jaringan sosial |
| 10–12 | budaya, interaksi dan percakapan, pembelajaran |
| 13 | ledger, salience, konsolidasi memori |
| 14 | romansa, keluarga, pewarisan |
| 15 | batas konten dan penyaringan |
| 16–19 | LOD, contoh menyeluruh, pengujian, risiko |

---

## 1. Sasaran dan prinsip

### 1.1 Sasaran **[Keputusan]**

- Setiap NPC bereaksi dan berpendapat berbeda terhadap kejadian yang sama (diam termenung, mempertanyakan pemain, lari, menangis, memukul).
- NPC **tidak digerakkan emosi berlabel eksak** (marah, takut, hati-hati). Reaksi bergantung pada waktu, lingkungan, budaya, latar belakang, dan kesehatan mental.
- NPC dapat membalas dendam dalam waktu dekat maupun jauh.
- NPC dapat mengalami ikatan traumatis (Stockholm syndrome) tergantung kondisi.
- NPC dapat memiliki teman atau tidak, hidup inklusif atau eksklusif, ramah atau jahat, semuanya sebagai hasil kondisi, bukan pilihan awal.
- Diksi pemain berdampak nyata (register, tabu, gaya pendekatan).
- NPC dapat membahas event dunia dan keluarganya, menanyakan keluarga pemain, dan bereaksi beragam terhadap klaim aneh pemain.

### 1.2 Prinsip desain **[Usulan]**

1. **Emosi adalah keadaan kontinu.** Label hanya hasil turunan untuk tampilan (UI, dialog, log), tidak pernah menjadi input keputusan.
2. **NPC bertindak berdasarkan belief, bukan kebenaran dunia.** Salah paham, rumor, dan dusta muncul otomatis.
3. **Semua aktor memakai jalur `Command` yang sama.** Pemain bukan kasus khusus; NPC↔NPC memakai struktur aksi yang sama dengan NPC↔pemain.
4. **Kopling sedikit-ke-banyak.** Setiap modulator menyentuh maksimal dua suku rumus. "Semua bergantung pada semua" menghasilkan perilaku seperti bubur acak yang tidak bisa dituning.
5. **Fakta dijaga, detail direkonstruksi.** LOD boleh mengubah *bagaimana* sesuatu terjadi, tidak boleh mengubah *apakah* itu terjadi.
6. **Keterjelasan.** Setiap keputusan menyimpan jejak singkat sehingga bisa di-debug.
7. **AI tidak memutuskan.** AI hanya mengusulkan atau menghias tampilan; simulasi tetap otoritas dan harus berfungsi tanpa AI.
8. **Registry tertutup.** Semua aksi, jenis event, dan jenis entri ledger berasal dari registry data; yang tidak terdaftar tidak ada di dunia dan ditolak validator tanpa efek (bagian 15).
9. **Presentasi terpisah dari simulasi.** Tingkat detail tampilan konten gelap diatur di klien dan tidak memengaruhi state.

---

## 2. Gambaran pipeline

```
Identitas ──► Persepsi ──► Belief & Memori ──► Appraisal & Afek ──► Keputusan ──► Aksi
     ▲                                                                              │
     └─────────────── Belajar (relasi, sifat, kebiasaan, ledger) ◄── Konsekuensi ◄──┘
```

Tiga tempo keputusan berjalan bersamaan:

| Tempo | Skala | Isi |
|---|---|---|
| Cepat | detik | reaksi segera (membeku, kabur, melawan, menangis, bertanya) |
| Menengah | menit sampai bulan | tujuan, rencana, dendam, pelaporan, pemulihan |
| Lambat | tahun | perjalanan hidup: pendidikan, pekerjaan, pernikahan, migrasi, penuaan, kematian |

---

## 3. Identitas dan data NPC

### 3.1 Lima lapisan data **[Usulan]**

| Lapisan | Kecepatan | Contoh isi | Sifat |
|---|---|---|---|
| Temperamen dan sifat | Sangat lambat | sensitivitas ancaman, impulsivitas, empati, keterbukaan, skeptisisme, kebutuhan afiliasi, gaya kelekatan | ledger |
| Latar belakang | Hanya bertambah | pengasuhan, kehilangan, adversitas masa kecil (parameter abstrak, bukan peristiwa), pengalaman kekerasan saat dewasa, status ekonomi, pendidikan | ledger |
| Budaya | Lambat, per komunitas | norma kehormatan, deferensi, legitimasi kekerasan, aturan ekspresi emosi, norma pengungkapan diri, norma mencari bantuan, tabu leksikal | data komunitas |
| Kesehatan mental | Menengah | beban stres, regulasi, baseline suasana hati, sensitisasi, kualitas tidur, dukungan sosial | ledger |
| Keadaan sesaat | Cepat | valence, arousal, dominance, kelelahan, kebutuhan, posisi, aktivitas | ephemeral (boleh dibuang saat LOD turun) |

Tambahan di luar lima lapisan: tubuh dan kesehatan fisik, pekerjaan dan ekonomi, keluarga, serta idiolek (gaya bahasa pribadi).

### 3.2 Identitas

- Setiap NPC memiliki **ID persisten 64-bit** (bukan indeks array), stabil lintas save dan lintas LOD.
- Identitas tetap konsisten walau frekuensi update diturunkan.

### 3.3 Tidak ada flag diagnosis

Kondisi seperti depresi atau trauma tidak disimpan sebagai flag. Ia muncul dari kombinasi parameter (baseline suasana hati rendah, regulasi lemah, sensitisasi tinggi). Bila game perlu menampilkan nama, nama itu hanya label turunan.

---

## 4. Persepsi, belief, dan memori

### 4.1 Persepsi

NPC tidak melihat segalanya. Persepsi dibatasi jangkauan, perhatian (anggaran terbatas), dan kondisi (kelelahan, keramaian). Yang masuk adalah **observasi** yang kemudian ditafsirkan. Niat pelaku, misalnya, dinilai dari belief NPC tentang pelaku, sehingga pukulan tak sengaja dapat dibaca sebagai serangan.

### 4.2 Belief store

```
Belief { prop, confidence, provenance(lihat/dengar/simpulkan + dari siapa),
         learned_at, salience, valence, sensitivity, thread: Open|Closed }

Proposition { kind: Event|State|Relation|Causal|Capability|Invention,
              subject, predicate, object, polarity, magnitude, time, causes[] }
```

Konsekuensi:

- Saksi mata dan pendengar rumor memiliki keadaan pengetahuan berbeda.
- Belief dapat salah, parsial, atau terdistorsi.
- **Reputasi tidak disimpan.** Ia dihitung dari belief pengamat tentang seseorang sehingga selalu kontekstual per NPC dan komunitas.

### 4.3 Memori

| Jenis | Isi | Dinamika |
|---|---|---|
| Episodik | kejadian, peserta, tempat, waktu, salience, valence, sumber | terbentuk hanya bila cukup *salient*; meluruh tanpa pengulangan |
| Semantik | ringkasan ("Budi pekerja keras"), kebiasaan dunia | hasil konsolidasi berkala (batch) dari episodik |
| Sosial | apa yang dilakukan orang lain kepadaku, siapa dekat dengan siapa | dasar relasi dan grievance |

Siklus: pembentukan → penguatan (pengulangan, rumination) → peluruhan → konsolidasi → **distorsi saat dipanggil** (bias suasana hati, bias menguntungkan diri) → retrieval. Kapasitas dibatasi sehingga hal kecil terlupa secara alami. Provenance dipertahankan saat konsolidasi.

---

## 5. Appraisal dan keadaan afektif

### 5.1 Keadaan afektif

```
Affect { valence[-1,1], arousal[0,1], dominance[0,1] /*rasa kendali*/, fatigue }
```

Tiga sumbu kontinu ini menggerakkan ekspresi wajah, nada bicara, ambang impulsivitas, dan suhu pemilihan tindakan.

**Sudah dibangun (2026-12-13), versi awal:** `scenes/world/npc_affect.gd` (`NpcAffect`) menghitung `[valence, arousal, dominance]` per warga. Rumusnya: dasar + temperamen pribadi (offset tetap dari ID orang itu) + jumlah kondisi × bobotnya (`data/npc/affect.json`). Kondisinya: ikatan dengan pemain, luka, cacat, berkelahi, menuntut balas, kabur, dendam, menolak bicara, berduka, semangat rendah, mogok. Angka-angkanya masih ilustrasi dan belum dikalibrasi. Afek ini baru menggerakkan wajah. Nada bicara dan pemilihan tindakan belum memakainya. Teks sapaan masih memilih kata suasana hati dengan aturan berurutan (`VillagerNPC.mood_expression`), supaya sapaan "berduka" selalu punya orang yang ditangisi. Kondisi lingkungan (cuaca, malam, kelaparan desa) belum menjadi suku karena sistemnya belum menyediakan nilainya.

### 5.2 Dimensi appraisal

Setiap kejadian dinilai pada:

- relevansi pribadi dan kebaruan,
- niat pelaku (dari belief) dan keadilan,
- pelanggaran norma (dihitung terhadap budaya NPC sendiri),
- potensi koping yang **dipisah tiga**: melawan, kabur, mencari bantuan,
- ekspektasi pengulangan,
- relevansi pelaku bagi NPC.

Untuk aksi sosial ditambah: `face_threat`, `intimacy_claim`, `power_claim`, `humor_fit`, `reciprocity_expectation`, `register_mismatch`, `taboo_offense`, `accommodation`, `comprehension`.

### 5.3 Rumus inti (ilustrasi)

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

Pukulan yang sama menghasilkan vektor appraisal berbeda: penghinaan bagi petarung berhormat tinggi, hal "biasa" yang memicu pembekuan bagi orang yang tumbuh di lingkungan keras, nyaris tak terasa bagi orang yang sedang berduka.

### 5.4 Dinamika kesehatan mental

| Parameter | Naik oleh | Turun oleh | Efek |
|---|---|---|---|
| Beban stres | kejadian negatif berbobot salience, kebutuhan tak terpenuhi | istirahat, dukungan sosial, waktu | menaikkan arousal dasar |
| Regulasi | sifat bawaan, dukungan, tidur cukup | stres kronis, kelelahan | menurunkan impulsivitas efektif dan reaksi ekstrem |
| Sensitisasi (per pemicu) | peristiwa mengancam yang terkait pemicu | paparan aman berulang (ekstingsi, lambat) | menaikkan `threat_eff` untuk pemicu itu |
| Baseline suasana hati | rata-rata bergerak lambat dari valence | kehilangan, isolasi, tidur buruk | menggeser valence semua kejadian |
| Dukungan sosial | dihitung dari relasi (kepercayaan + afeksi orang yang terjangkau) | kehilangan orang dekat, isolasi | menaikkan `support_pot`, menurunkan stres |

---

## 6. Keputusan

### 6.1 Tempo cepat: reaksi

**Dorongan (drive):**

| Drive | Rumus (ilustrasi) |
|---|---|
| retaliate | `intent * (0.4*unfair + 0.3*norm_viol + 0.3*honor) * (1 - 0.5*agreeableness)` |
| protect | `threat_eff * (0.5 + 0.5*threat_sensitivity)` |
| appease | `threat_eff * (1 - fight_pot) * dependence_on_actor` |
| seek_help | `threat_eff * support_pot * help_seeking_norm` |
| understand | `novelty * (1 - 0.5*threat_eff) * openness * (1 - arousal)` |
| express | `arousal * abs(valence) * (1 - regulation)` |

**Repertoar tindakan** (data, bukan kode; kontributor menambah lewat file konten):

| Tindakan | retaliate | protect | appease | seek_help | understand | express | Kelayakan |
|---|---|---|---|---|---|---|---|
| freeze | 0 | 0.5 | 0.1 | 0 | 0 | 0.1 | 1 |
| flee | 0 | 1.0 | 0 | 0 | 0 | 0 | escape_pot |
| fight | 1.0 | 0.4 | 0 | 0 | 0 | 0 | fight_pot |
| cry | 0 | 0 | 0.2 | 0.3 | 0 | 1.0 | 1 |
| ask_why | 0 | 0 | 0.2 | 0 | 1.0 | 0 | 1 |
| appease | 0 | 0.3 | 1.0 | 0 | 0 | 0 | 1 |
| call_help | 0 | 0 | 0 | 1.0 | 0 | 0 | support_pot |

**Utilitas dan pemilihan:**

```
U(a) = feasibility(a) * Σ_k drive_k * serves[a][k]
       - display_cost(a, audience, culture) - risk_cost(a) + habit(a)

T    = 0.15 + 0.5 * arousal * impulsivity * (1 - regulation)
P(a) = softmax(U(a) / T)            // RNG berkunci (npc_id, event_id)
```

- `display_cost` membawa aturan ekspresi budaya (menangis di depan umum, lari dari tantangan).
- `habit` adalah bias kecil dari tindakan yang dulu berhasil; memberi tiap NPC "gaya" konsisten.
- Suhu rendah berarti pilihan nyaris deterministik (tenang, menimbang); suhu tinggi menyebar pilihan (impulsif).
- **Reaksi adalah urutan.** Evaluasi diulang tiap 0,5 sampai 1 detik; contoh: membeku → menangis → lari.
- Reaksi cepat meninggalkan **jejak** (grievance, luka, ketakutan terkondisi) yang dibaca tempo lambat.

**Contoh ilustrasi: pemain memukul di depan umum**

| Tindakan | P untuk A (budaya kehormatan, impulsif, ada teman) | P untuk B (riwayat trauma, tanpa dukungan) |
|---|---|---|
| fight | ~37% | ~2% |
| freeze | ~20% | ~31% |
| flee | ~8% | ~26% |
| cry | ~9% | ~23% |
| appease | ~6% | ~11% |
| ask_why | ~11% | ~4% |
| call_help | ~8% | ~3% |

Bahkan NPC yang paling cenderung membalas hanya memukul balik sekitar sepertiga waktu.

### 6.2 Tempo menengah: tujuan dan rencana

Kebutuhan, nilai, sumber tujuan, arbitrasi, dan perencanaan dirinci di **bagian 7 dan 8**. Ringkasnya: tujuan lahir dari kebutuhan, nilai, kewajiban, grievance, dan peluang; dipilih di titik keputusan dengan inersia komitmen; dan rencana multi-langkah disimpan sebagai event kelanjutan agar konsisten di semua LOD.

### 6.3 Tempo lambat: perjalanan hidup

Kelahiran, pendidikan, pekerjaan, pernikahan, migrasi, penuaan, dan kematian dijadwalkan sebagai proses berbasis *hazard rate* dengan semantik yang sama di semua level LOD. Kondisi yang berubah (misalnya jatuh sakit) membatalkan dan menyampel ulang event terjadwal.

---

## 7. Kebutuhan dan nilai

### 7.1 Prinsip **[Usulan]**

- Kebutuhan adalah **tingkat kepuasan kontinu**, bukan hierarki kaku. Urgensi muncul dari kurva non-linear, sehingga rasa lapar yang parah mengalahkan hampir semuanya tanpa aturan "fisiologis selalu menang".
- Setiap kebutuhan punya **bobot per individu** (sifat, budaya, tahap hidup), jadi orang berbeda memprioritaskan hal berbeda.
- Kebutuhan dipenuhi lewat **affordance** yang disediakan benda, tempat, orang, dan institusi. Affordance adalah data, bukan kode.

### 7.2 Skema kebutuhan

```
Need {
  id, level: 0..1,          // 1 = terpenuhi penuh
  decay_rate,               // per jam; dimodulasi aktivitas, usia, kesehatan
  weight,                   // dari sifat, budaya, tahap hidup
  k,                        // kekerasan kurva urgensi
  theta_crit                // ambang kritis (pemicu interupsi keras)
}

urgency(n) = weight_n * (1 - level_n)^k_n
```

| Kebutuhan | Sumber nilai | k (ilustrasi) | Dimodulasi oleh |
|---|---|---|---|
| Makan, minum | meluruh dengan waktu dan aktivitas | 3–4 (curam) | usia, kerja fisik, kesehatan |
| Tidur | meluruh saat terjaga | 2,5 | usia, stres, lingkungan |
| Kehangatan/naungan | dihitung dari iklim dan tempat tinggal | 2 | cuaca, pakaian |
| Kesehatan/nyeri | dari kondisi tubuh | 3 | luka, penyakit |
| Keselamatan | dari belief tentang bahaya dan ketidakamanan kronis | 2 | sensitisasi, riwayat |
| Afiliasi | meluruh saat terisolasi | 1,5 | sifat, gaya kelekatan |
| Keintiman/romansa | dari status hubungan | 1,2 | tahap hidup, budaya |
| Status/dihormati | dihitung dari belief orang lain tentangnya | 1,5 | budaya, sifat |
| Otonomi, kompetensi | dari ruang memilih dan kemajuan keterampilan | 1,2 | sifat, peran |
| Makna | dari kecocokan hidup dengan nilai dan keyakinan | 1,0 | agama, nilai |
| Stimulasi | meluruh saat rutin | 1,0 | keterbukaan |
| Pengasuhan | hanya bila ada tanggungan | 2,5 | kondisi tanggungan |

Kebutuhan fisiologis curam (k tinggi), sedangkan kebutuhan sosial dan makna landai: kekurangannya terasa pelan tetapi menumpuk.

### 7.3 Pemenuhan lewat affordance

```
Affordance {
  action, provider (benda | tempat | orang | institusi),
  satisfies: { need → delta },
  requires: [...],            // alat, izin, hubungan
  cost: { time, resources, risk, social_cost },
  social_context
}

delta_efektif = base * quality(provider, relasi) * (1 - saturation)
```

- `quality` untuk orang bergantung pada relasi: mengobrol dengan sahabat memenuhi afiliasi jauh lebih baik daripada dengan orang asing.
- `saturation` memberi *diminishing returns*, sehingga tidak ada satu aksi yang bisa dieksploit.
- Kontributor menambah cara memenuhi kebutuhan (ritual, pasar, taman) lewat file data, tanpa menyentuh kode inti.

### 7.4 Dampak ke kesehatan mental dan afek

```
stress_load      += γ * Σ_n max(0, urgency_n - 0.5) * dt
baseline_valence -= c * Σ_n max(0, urgency_n - 0.3)
```

Kebutuhan tak terpenuhi menaikkan stres dan menggeser suasana hati, sehingga reaksi tempo cepat ikut berubah (arousal dasar lebih tinggi, regulasi lebih lemah). Ini menjembatani kebutuhan dan sistem afek tanpa kopling tambahan.

### 7.5 Keputusasaan dan perilaku merugikan

Perilaku merugikan tidak diberi flag. Ia muncul ketika kebutuhan mendesak menekan biaya norma:

```
norm_cost_eff = norm_cost * (1 - δ * desperation)      // desperation = urgensi fisiologis maksimum
                                                        // δ ≤ 0.6, dimodulasi nilai moral pribadi
```

Orang yang kelaparan lebih mungkin mencuri, tetapi tidak semua orang: batas δ dan nilai pribadi (7.6) membuat sebagian tetap menolak. Saksi dan penegak norma bereaksi lewat sistem belief dan konsekuensi yang sudah ada.

### 7.6 Vektor nilai **[Usulan]**

```
Values { security, achievement, benevolence, tradition, power, hedonism, self_direction }
```

Dibangkitkan dari budaya, latar belakang, dan temperamen; hanya bergeser sangat lambat (lebih cepat pada masa remaja, lalu stabil). Nilai dipakai untuk:

1. memberi bobot pada **pentingnya** tujuan,
2. menilai aksi secara moral (appraisal norma dan keadilan),
3. menentukan **konflik batin**: dua nilai yang bertentangan menaikkan stres dan memunculkan rumination tanpa skrip khusus.

---

## 8. Tujuan, arbitrasi, dan perencanaan

### 8.1 Struktur dan sumber tujuan **[Usulan]**

```
Goal {
  id, kind, target,
  desired_state: Proposition,
  urgency, importance,
  deadline?, commitment, origin,
  parent?, status: Active|Suspended|Done|Failed|Abandoned
}
```

| Sumber | Contoh |
|---|---|
| Kebutuhan | makan, tidur, mencari teman |
| Nilai dan ambisi | menjadi kepala suku, membangun usaha, membesarkan keluarga |
| Kewajiban | janji, utang, tugas peran, thread terbuka, kewajiban keluarga |
| Reaktif | melarikan diri, melapor, membalas dendam (dari grievance) |
| Peluang | tawaran pekerjaan, affordance yang terlihat |

Tujuan berlapis: **hidup** (bertahun-tahun), **proyek** (hari sampai bulan), dan **tindakan** (menit sampai jam). Transisi tahap hidup (remaja, dewasa, lansia) memunculkan kandidat tujuan baru: identitas dan kebersamaan, pasangan dan penghidupan, warisan.

### 8.2 Skor tujuan

```
S(g) = ( a*urgency + b*importance ) * P_success * norm_support
       + inertia(g) - switch_cost
```

- `P_success` dihitung dari belief NPC tentang kemampuan dan kondisi, bukan kebenaran dunia.
- `norm_support` mencerminkan dukungan budaya, termasuk biaya norma yang sudah dilunakkan oleh keputusasaan (7.5).
- `inertia` memberi bonus pada tujuan yang sedang dikerjakan dan luruh bila macet atau gagal berulang. Ini mencegah NPC berganti tujuan tiap tick, sekaligus mencegah ngotot selamanya.
- Nilai masa depan memakai diskon hiperbolik `v / (1 + k*delay)`, dengan `k` sebagai sifat. Impulsif berarti `k` tinggi, sehingga kecenderungan menunda atau memilih gratifikasi cepat muncul alami.

### 8.3 Kapan arbitrasi dijalankan

Bukan tiap tick, tetapi di **titik keputusan**:

- kebutuhan melewati ambang,
- belief baru yang relevan,
- langkah rencana selesai atau gagal,
- interupsi dari SocialAct atau event,
- jeda periodik (interval menyesuaikan level LOD).

**Interupsi keras** (kebutuhan di bawah `theta_crit`, ancaman, kesakitan) melangkahi arbitrasi biasa. Pemilihan di antara kandidat memakai top-K dengan softmax dan suhu dari sifat, sehingga perilaku bervariasi tetapi tetap terjelaskan.

### 8.4 Contoh arbitrasi (ilustrasi, belum dijalankan)

Sari sedang memanen. Perutnya mulai lapar, anaknya sakit, dan ia punya dendam kecil pada tetangga. Bobot `a=0,6`, `b=0,4`.

| Tujuan | urgensi | penting | P_success | norm | inersia/biaya | Skor |
|---|---|---|---|---|---|---|
| G1 Lanjut panen | 0,4 | 0,6 | 0,9 | 1,0 | +0,10 (inersia) | 0,53 |
| G2 Makan | 0,7 | 0,7 | 0,95 | 1,0 | −0,05 (ganti) | 0,62 |
| G3 Jenguk anak sakit | 0,5 | 0,9 | 1,0 | 1,0 | −0,05 | 0,61 |
| G4 Balas dendam tetangga | 0,2 | 0,4 | 0,4 | 0,6 | −0,05 | 0,02 |

G2 dan G3 hampir seri. Dua mekanisme menyelesaikannya:

1. **Penggabungan rencana:** perencana mencari rencana yang memenuhi keduanya ("ambil makanan lalu bawa ke anak sambil menjenguk").
2. **Konflik tak terselesaikan** menaikkan stres dan rumination. Bila tujuan penting gagal terpenuhi, NPC mengalami frustrasi: dominance turun, `habit` bergeser, dan tujuan dapat ditunda atau ditinggalkan.

### 8.5 Perencanaan

```
PlanAction { id, preconds (atas belief), effects, cost{time,energy,risk,social_cost},
             duration, skill_req }
```

- GOAP/HTN dengan **anggaran**: kedalaman maksimal (misalnya 6 langkah) dan jumlah ekspansi node dibatasi. Tujuan umum memakai metode HTN yang di-*cache*.
- Prakondisi dievaluasi terhadap **belief** NPC. Rencana bisa gagal karena dunia tidak sesuai dugaan, dan kegagalan memperbarui belief dan `habit`.
- Replan maksimal dua kali, lalu tujuan ditandai frustrasi dan importance dikalibrasi ulang (atau ditinggalkan, dengan bias biaya tenggelam sesuai sifat).
- **Rutinitas:** urutan aksi yang sering berhasil dipadatkan menjadi rutinitas. Ini juga menjadi sumber template jadwal F1.

### 8.6 Tujuan bersama dan komitmen

Rencana yang melibatkan pihak lain (pernikahan, perdagangan, berburu bersama) dinegosiasikan lewat SocialAct (`Offer`, `Promise`) dan disimpan sebagai:

```
Commitment { id, parties, terms: Proposition, deadline, penalty, created_by, status }
```

Komitmen yang melibatkan pemain masuk ledger kelas permanen (C0) dan menjadi event keras di LOD sehingga NPC dijamin naik resolusi tepat waktu.

### 8.7 Peran sosial

Peran dan pekerjaan menghasilkan **kewajiban terjadwal** dan norma perilaku. Ini sumber tujuan yang membuat orang tampak "hidup": petani, penjaga, dan guru punya ritme berbeda.

### 8.8 Sambungan ke appraisal

Dua dimensi appraisal tambahan:

```
goal_relevance   = overlap(event, tujuan aktif NPC)
goal_congruence  = -1..1  // membantu atau menghambat tujuan
valence          += k * goal_congruence * importance(goal)
dominance        += m * goal_congruence
```

Kejadian yang sama bisa membuat dua NPC bereaksi berbeda hanya karena tujuan aktif mereka berbeda, dan kemajuan atau kegagalan tujuan menggerakkan suasana hati secara wajar.

---

## 9. Relasi, dendam, dan ikatan traumatis

### 9.1 Prinsip **[Usulan]**

1. **Relasi bersifat terarah.** Pandangan A terhadap B tidak sama dengan pandangan B terhadap A.
2. **Relasi adalah ringkasan pengalaman**, diperbarui oleh event dan SocialAct yang ditimbang oleh appraisal dan belief, bukan variabel yang dikarang.
3. **Kejadian dinilai lewat atribusi.** Kerugian yang disengaja berbobot besar, yang tak sengaja kecil.
4. **Kopling antar-dimensi dibatasi dan eksplisit** (9.7). Dimensi lain bergerak sendiri.
5. **Penurunan lebih cepat daripada pemulihan** (bias negatif), dimodulasi sifat dan gaya kelekatan.

### 9.2 Skema

```
Relation (terarah, jarang/sparse) {
  // dimensi inti
  trust: Beta(alpha, beta),    // mean = alpha/(alpha+beta); alpha+beta = kepastian
  affection, fear, resentment, dependence, respect, perceived_power,   // 0..1
  familiarity,                 // paparan kumulatif (0..1, log)
  obligation_balance,          // -1..1: siapa berutang budi pada siapa
  romantic_interest,           // 0..1, hanya bila ada preferensi dan norma yang membolehkan
  // keadaan internal per relasi
  rationalization,             // 0..1: pembenaran atas perlakuan buruk
  believed_reciprocity,        // dugaan NPC tentang perasaan lawannya
  // struktur
  structural_ties: [Kin | Spouse | Employer | Lord | Neighbor | ...],
  last_interaction, bond_strength
}

Impression (belief tentang sifat orang lain, dengan keyakinan) {
  warmth, competence, honesty, danger
}
```

- **Trust sebagai Beta** memberi tingkat kepercayaan sekaligus *seberapa yakin* NPC. Orang asing `Beta(2,2)` bermean 0,5 tetapi mudah bergeser; orang yang sudah dikenal lama sulit digoyang.
- **Impression** adalah belief tentang sifat (hangat, mampu, jujur, berbahaya). Ia menjadi sumber `intent` pada appraisal dan menjelaskan mengapa reputasi menyebar lewat gosip.
- **Label** (kenalan, teman, sahabat, rival, musuh, kekasih) dihitung dari vektor dan tipe struktural, dengan histeresis. Label hanya untuk UI dan dialog, tidak pernah menjadi input keputusan.

### 9.3 Bentuk umum aturan pembaruan

```
Δdim = lr_dim(NPC) * w_event * impact_dim(event_class, appraisal)
       * attribution(event) * surprise(event) * (1 - saturation_dim)
       * context(audience, culture)
```

- **lr_dim(NPC)** dari sifat dan kelekatan. Kelekatan cemas menaikkan takut dan kemelekatan lebih cepat; yang menghindar menaikkan afeksi lebih lambat.
- **attribution**: `intent_belief` untuk kerugian atau manfaat. Tak sengaja ≈ 0,2×.
- **surprise** = `|aktual − ekspektasi|`. Kebaikan dari orang yang dikira jahat (dan sebaliknya) berbobot lebih besar.
- **saturation** memberi *diminishing returns*, sehingga hadiah berulang tidak otomatis membeli afeksi.
- **context**: kejadian di depan umum berbobot lebih besar untuk rasa hormat dan kekuasaan; budaya memodulasi (penghinaan publik jauh lebih berat di budaya kehormatan).

**Trust sebagai Beta, dengan bias negatif:**

```
benefit event:  alpha += w_pos * value * sincerity
harm event:     beta  += w_neg * severity * intent
                 w_neg ≈ 3 * w_pos           // bias negatif (ilustrasi)
```

Satu pengkhianatan menghapus banyak kebaikan, dan pemulihan trust membutuhkan banyak peristiwa baik berturut-turut.

### 9.4 Tabel dampak peristiwa (data, bukan kode)

Arah dan besaran relatif (ilustrasi):

| Kejadian | trust | affection | fear | resentment | respect | perceived_power | obligation |
|---|---|---|---|---|---|---|---|
| Bantuan diberikan | ++ (α) | + | 0 | − | + | 0 | berutang budi |
| Hadiah | + | + (jenuh cepat) | 0 | 0 | 0 | 0 | berutang budi (kecil) |
| Kerugian disengaja | −−− (β) | − | ++ | ++ | − | + (bila pelaku kuat) | 0 |
| Pengkhianatan | −−−− | −− | + | +++ | −− | 0 | 0 |
| Penghinaan publik | − | − | 0 | ++ | −− (menurut budaya) | 0 | 0 |
| Lelucon yang diterima | + (kecil) | ++ | 0 | 0 | 0 | 0 | 0 |
| Pengungkapan diri | + | ++ | 0 | 0 | 0 | 0 | 0 |
| Janji ditepati | + (α) | + | 0 | 0 | + | 0 | 0 |
| Janji dilanggar | −− (β) | − | 0 | + | − | 0 | 0 |
| Dusta terbongkar | −−− (β) | − | 0 | ++ | − | 0 | 0 |
| Perlindungan/penyelamatan | +++ | ++ | −− | −− | ++ | 0 | berutang budi (besar) |
| Pengalaman bersama (bekerja, berburu) | + | + | 0 | − (kecil) | + | 0 | 0 |
| Pemukulan | −−− | − | +++ | +++ | − | + | 0 |

Kontributor menambah kelas peristiwa baru lewat satu entri data.

### 9.5 Mekanisme khusus

**Paparan dan keakraban.**

```
familiarity += lr_f * (1 - familiarity) * quality_of_contact
```

Paparan murni menaikkan afeksi sedikit bagi NPC dengan kebutuhan afiliasi tinggi, hanya bila tidak ada pengalaman buruk. Keakraban memperlambat peluruhan dimensi lain dan memperlebar rentang topik yang pantas dibahas.

**Timbal balik dan utang budi.**

```
obligation_balance += (nilai_bantuan_diterima - nilai_bantuan_diberikan) * reciprocity_norm(culture)
```

Saldo positif besar menimbulkan rasa terima kasih (dorongan membalas); saldo negatif besar menimbulkan kesal pada pihak yang terus memberi. Pemberi yang "berhitung" dibaca transaksional, sehingga afeksi tumbuh lebih lambat.

**Peluruhan.** Setiap dimensi meluruh ke baseline dengan waktu paruh berbeda:

| Dimensi | Waktu paruh (ilustrasi) | Catatan |
|---|---|---|
| affection | berminggu pada ikatan dangkal, bertahun pada ikatan kuat (`bond_strength`) | tanpa kontak meluruh perlahan |
| trust | sangat lambat | tidak meluruh sendiri, hanya bergeser oleh bukti |
| fear | bergantung sensitisasi | luruh cepat bila aman, lambat bila sensitisasi tinggi |
| resentment | berbulan, tetapi **dijaga rumination** | tertahan selama grievance terus dipikirkan |
| familiarity | sangat lambat | tidak pernah nol setelah kenal lama |

**Reputasi dan kabar angin (pembaruan tidak langsung).**

```
w_effective = w_event * trust(sumber) * discount_secondhand * (1 - kepercayaan_diri_pada_impresi_lama)
```

Gosip dari orang yang dipercaya berbobot lebih besar, tetapi tetap kurang dari pengalaman langsung. Distorsi rumor bisa membuat impression salah, yang terkoreksi bila NPC bertemu orang itu sendiri.

**Niat tersembunyi dan penjilatan.**

```
sincerity_belief = 1 - ulterior_motive_estimate       // dari impression, konteks, skeptisisme
```

Pemberian yang jelas menguntungkan pemberi dan muncul tiba-tiba menurunkan `sincerity_belief`, sehingga kenaikan afeksi dan trust didiskon besar dan bisa memicu kecurigaan. Hadiah berulang juga terkena saturasi.

### 9.6 Pengkhianatan, permintaan maaf, dan pemulihan

```
betrayal_impact = base * (0.5 + 0.5*trust_prior) * (0.5 + 0.5*intimacy)

apology_quality = sincerity * costliness * acknowledgment_of_harm * culture.repair_norm
Δresentment    = - r * apology_quality * (1 - severity_factor)
trust: alpha  += small * apology_quality     // jauh lebih kecil daripada bobot kerugian
```

- Semakin dekat dan percaya, semakin dalam luka pengkhianatan.
- Permintaan maaf yang murah dan berulang tanpa perubahan perilaku kehilangan efek. Kompensasi dan konsistensi perilaku berikutnya lebih kuat daripada kata-kata.
- Pemaafan hanya terjadi bila `resentment` di bawah ambang dan NPC bersedia (sifat, budaya, nilai).
- Setelah pengkhianatan, hubungan jarang kembali ke posisi semula.

### 9.7 Kopling antar-dimensi (satu-satunya yang diizinkan)

| Kopling | Aturan |
|---|---|
| `resentment` → `affection` | `resentment` tinggi mengerem pertumbuhan afeksi: pengali `(1 − 0,5*resentment)` |
| `trust` → pengungkapan | trust membatasi kedalaman topik yang bersedia dibahas |
| `fear` → `respect` | rasa takut dapat menaikkan respect semu terhadap yang kuat (via `perceived_power`), bukan afeksi |
| Ikatan traumatis | lihat 9.9 |
| Perlindungan → `fear`, `affection` | penyelamat menurunkan takut dan menaikkan afeksi dan hormat |
| Kesetiaan segitiga | lihat 9.11 |

### 9.8 Grievance dan dendam

```
Grievance { target, intensitas, atribusi(disengaja?), kerugian,
            dipikirkan_berulang, waktu_terakhir_dipicu }
```

- **Naik** lewat rumination (mengingat, melihat pelaku, diejek).
- **Turun** lewat peluruhan, dukungan sosial, permintaan maaf, perubahan hidup.
- Menjadi **tujuan balas dendam** bila intensitas tinggi, ada peluang (kekuatan relatif, sekutu), norma budaya membolehkan, dan sifat mendukung (impulsivitas, empati rendah, kesabaran).
- Dapat berakhir sebagai pemaafan, rekonsiliasi, atau pengalihan ke target lain.
- Rencana dibuat dengan GOAP dan dijadwalkan sebagai event kelanjutan, sehingga balas dendam bertahun-tahun kemudian murah dan konsisten dengan LOD.

### 9.9 Ikatan traumatis

Tidak diimplementasikan sebagai status. Pola ini muncul bila berkumpul: asimetri kuasa tinggi dan NPC tak bisa pergi, ketergantungan pada pelaku, isolasi sosial, penguatan acak (kekerasan bercampur kebaikan), disonansi kognitif yang memicu rasionalisasi, serta gaya kelekatan dan riwayat yang rentan.

```
dissonance = harm_recent * (1 - escape_pot) * dependence * isolation
rationalization += σ * dissonance                       // σ ≈ 0.35 (ilustrasi)
resentment_gain  = base_harm * (1 - rationalization)    // pembenaran meredam dendam
affection_gain  *= (1 + κ * recent_harm * dependence)   // efek lega saat kebaikan muncul setelah kerugian
```

Semua variabel sudah ada di sistem lain: `escape_pot` dari appraisal, `dependence` dari relasi atau ekonomi, `isolation = 1 − social_support`. Bila `dependence` atau `isolation` rendah, dissonance mendekati nol dan pola tidak terbentuk. `rationalization` juga mengubah perilaku lewat utilitas aksi (membela pelaku, menyalahkan diri, menolak bantuan), bukan aturan terpisah.

**Contoh ilustrasi** (tidak dikalibrasi): tiga siklus pukulan lalu pemberian makanan. B bergantung pada pemain dan terisolasi (`dependence=0,7`, `isolation=0,9`, `escape_pot=0,2`). A mandiri (`dependence=0`, `isolation=0,3`, `escape_pot=0,8`).

| Variabel setelah 3 siklus | NPC B | NPC A |
|---|---|---|
| `rationalization` | ≈ 0,32 | 0 |
| `resentment` | ≈ 0,64 | ≈ 0,81 |
| `fear` | ≈ 0,83 | ≈ 0,58 |
| `affection` | ≈ 0,46 | ≈ 0,26 |
| `trust` (mean) | ≈ 0,32 | ≈ 0,32 |
| `dependence` | 0,70 | 0 |

B menjadi takut, mempertahankan afeksi yang cukup, dan dendamnya sebagian teredam pembenaran: takut dan afeksi naik bersamaan, dan ia cenderung membela pelaku. A menumpuk dendam dengan afeksi rendah dan tidak terikat, sehingga mengarah ke penghindaran, laporan, atau balas dendam. Trust tetap rendah pada keduanya: ikatan traumatis bukan soal trust, tetapi takut dan ketergantungan.

### 9.10 Pertemanan, inklusif/eksklusif, "baik/jahat"

- **Pertemanan** = paparan berulang × kecocokan nilai × timbal balik × kebutuhan afiliasi, dikurangi hambatan (kecemasan sosial, pengkhianatan, norma kelompok). Penarikan diri setelah pengkhianatan atau kekerasan bisa menetap atau pulih.
- **Inklusif/eksklusif** adalah hasil kelekatan, riwayat, temperamen, dan budaya.
- **Tidak ada alignment baik/jahat.** Perilaku merugikan muncul dari empati rendah, kebutuhan mendesak, kesempatan, pembenaran moral, dan tekanan kelompok. "Jahat" adalah penilaian pengamat berdasarkan belief mereka.

### 9.11 Jaringan sosial dan kelompok

- **Batas ukuran:** relasi aktif dibatasi (ilustrasi: lingkaran inti ≈ 5, dekat ≈ 15, teman ≈ 50, kenalan ≈ 150). Relasi di luar batas dipangkas berdasarkan `bond_strength` dan kontak terakhir. Graf tetap jarang dan murah.
- **Transitivitas:** teman dari teman cenderung menjadi dikenal dan disukai; musuh teman cenderung dicurigai (laju kecil, untuk menghasilkan klaster).
- **Pembelaan sekutu:** bila A merugikan B dan C dekat dengan B:

  ```
  Δresentment(C→A) = affection(C→B) * empathy(C) * norm_support * severity
  ```

  Perselisihan menyebar dan membentuk faksi tanpa skrip.
- **Bias kelompok:** parameter budaya yang menggeser bobot kerugian dan kebaikan terhadap anggota kelompok lain.
- **Struktur peran:** ikatan struktural (orang tua–anak, pasangan, majikan–pekerja, penguasa–pengikut) membawa ekspektasi norma. Ketidaksesuaian vektor aktual dengan ekspektasi menjadi sumber konflik dan keputusan.

### 9.12 Pengaruh relasi ke bagian lain

| Dimensi | Mempengaruhi |
|---|---|
| `trust`, `impression.honesty` | prior atribusi niat; penerimaan gosip; kredibilitas klaim; kesediaan mengungkap |
| `resentment` | drive retaliate, rumination grievance, perilaku menghindari |
| `fear`, `perceived_power` | drive appease dan protect, ketaatan terhadap perintah |
| `affection`, `familiarity` | pemenuhan afiliasi, perilaku membantu, pemilihan topik, toleransi atas kesalahan |
| `dependence` | appease, ketahanan hubungan merugikan, ikatan traumatis |
| `respect` | deferensi, penerimaan nasihat, status |
| `obligation_balance` | dorongan membalas budi atau menuntut balasan |
| `romantic_interest` | aksi romantis, kepekaan terhadap skrip pendekatan dan tabu |
| `believed_reciprocity` | keputusan menyatakan perasaan, risiko penolakan yang diantisipasi |

---

## 10. Budaya sebagai modulator

Budaya hanya memiliki titik pengaruh terbatas:

| Titik | Efek |
|---|---|
| `norm_distance` | seberapa besar suatu kejadian dianggap pelanggaran |
| `display_cost` | membuat tindakan tertentu mahal atau murah di depan penonton |
| `violence_legitimacy`, `honor_weight` | menggeser drive retaliate |
| `deference` | menskalakan ancaman muka dari ketidaksesuaian register |
| `disclosure_norm`, `help_seeking_norm` | menggeser kesediaan bercerita dan mencari bantuan |
| tabu leksikal, skrip pendekatan | menentukan diksi yang menyinggung atau pantas |

**Aturan tampilan ekspresi (sudah dibangun 2026-12-13):** tiap budaya boleh punya `display` di `cultures.json`:

| Kunci | Arti |
|---|---|
| `expressiveness` | seberapa jauh perasaan tampak di wajah (1 = apa adanya) |
| `mask_negative` | seberapa banyak perasaan buruk ditahan di depan pemain; berkurang makin akrab orang itu dengan pemain |
| `leak` | bagian dari yang ditahan yang tetap bocor, hanya di satu sisi wajah (sisi favorit orang itu), jadi wajahnya tidak simetris |

Perasaan yang kuat menembus topeng: saat arousal melewati `mask_break_from`, penahanan melemah (`data/portrait/expressions.json` `affect_blend`). Budaya yang tidak menulis aturannya memakai `display_default` di `data/npc/affect.json`. Angka awal: padang_angin dan ombak_biru terbuka, kabut_utara dan puncak_api serta akar_tua menahan diri, arus_sungai di tengah.

---

## 11. Interaksi sosial dan percakapan

### 11.1 SocialAct

```
SocialAct {
  actor, target,
  act:     Greet | Ask | Tell | Request | Command | Offer | Promise | Threaten |
           Insult | Compliment | Joke | Flirt | Confess | Apologize | Forgive |
           Gossip | Persuade | Deceive | Comfort | Refuse | Invite | Trade | Claim ...
  topic:   Proposition / benda / orang / tindakan
  manner:  { warmth, dominance, directness, humor, intensity }
  channel: Speech | Gesture | Touch | Gift | Physical
  diction: DictionProfile
}
```

Puluhan aksi × parameter nada menutup berteman, bermusuhan, bercanda, romantis, dan menyuruh tanpa menggandakan menu. NPC membalas dengan struktur yang sama lewat mesin utilitas yang sama.

### 11.2 Diksi dan idiolek

- Kata peka-sosial adalah **leksem bertanda** (register, penanda sosial, kehangatan, keintiman, tabu per budaya, domain metafora).
- **Ketidaksesuaian register:** `face_threat = max(0,-delta) * (0.5 + 0.5*status_gap) * (0.6 + 0.4*audience) * deference`, dengan `delta = register_aktual - register_diharapkan`.
- **Tabu:** `offense = Σ severity(culture) * conservatism * context * (1 - intimacy)`; gaya pendekatan yang terlalu langsung juga dinilai menurut skrip budaya.
- **Akomodasi dan pemahaman:** dialek dan idiom yang sama menaikkan afeksi; jarak dialek menurunkan `comprehension`.
- **Idiolek per NPC:** bobot formalitas, kata favorit, pola kalimat, domain metafora, penghindaran tabu. Gaya berubah menurut afek (marah memendekkan kalimat). Kata dapat menyebar lewat sistem difusi budaya.

### 11.3 Pengetahuan dalam percakapan

- **Topik** dipilih dari belief: `salience × stake × relevansi × kepantasan × kesediaan mengungkap`. NPC membahas perang atau harga pangan sesuai kepentingan pekerjaannya, dengan penjelasan sebab-akibat sesuai lensanya (benar, parsial, atau keliru).
- **Topik sensitif** (misalnya duka kehilangan anak) memiliki `sensitivity`. Kesediaan menjawab:

  ```
  willingness = σ( a1*trust + a2*intimacy + a3*need_to_share + a4*tact(manner, diction)
                   + a5*culture.disclosure_norm - a6*sensitivity*(1 - intimacy)
                   - a7*audience - a8*trigger_arousal )
  ```

  Respons: menjawab penuh, sebagian, mengalihkan, diam, menangis, marah karena dicampuri, atau berbohong. Penolakan adalah informasi yang dapat dibaca pemain.
- **Thread terbuka:** belief tentang hal yang masih berjalan (misalnya anak pemain sakit) dijadwalkan sebagai event lanjutan sehingga NPC dapat bertanya kembali ("Budi sehat?"). `Ask` membuat `PendingQuestion`; pemain menjawab dari kebenaran dunia atau memilih menghindar atau berbohong. Tidak menjawab adalah aksi.
- **Klaim dan dusta** dicatat (`Claim` dengan `truth_hidden`). Bila NPC kemudian mendapat belief yang bertentangan, terjadi deteksi dusta dan kepercayaan serta reputasi turun.
- **Kredibilitas klaim:**

  ```
  logit(b') = logit(prior) + w1*cred(speaker) + w2*evidence + w3*group_belief
              + w4*benefit_to_NPC - w5*skepticism*implausibility
  ```

  Penelitian dipicu oleh nilai harapan positif (`EV = b * benefit - cost(experiment)`), bukan keyakinan penuh. Klaim yang diterima sebagian dapat menjadi `IdeaSeed` dan `ResearchProject` yang diselesaikan validator domain (lihat Grand Design bagian 10.5). Reaksi terhadap klaim memakai mesin utilitas yang sama dengan tindakan Laugh, Scold, Dismiss, AskEvidence, Believe, Investigate, Report, Exploit.

### 11.4 Tampilan

- Teks adalah realisasi dari SocialAct (tata bahasa + leksikon + idiolek + evidensialitas dari provenance) dan **tidak pernah mengubah state**.
- Ekspresi potret memakai `FaceParams` kontinu **[Keputusan]**:

  ```
  FaceParams { brow_height, brow_tilt, brow_furrow, eye_open, gaze_x, gaze_y,
               mouth_curve, mouth_open, mouth_tension, cheek_flush, tear, head_tilt }
  ```

  Dipetakan dari afek (basis), aksi (modifier), dan aturan ekspresi budaya (penekanan, dengan sebagian emosi "bocor" lewat mikro-ekspresi).

  **Sudah dibangun (2026-12-13):** potret membaca `gaze_x`, `gaze_y`, lebar mulut (`mouth_w`, bagian dari `mouth_tension`) dan kerut hidung (`sneer`) di samping parameter alis, kelopak, mulut, air mata, pucat, dan rona yang sudah ada (`scenes/ui/portrait/face_renderer.gd`). Ada 20 ekspresi bernama: netral, senang, bahagia, ragu, bangga, menangis, trauma, marah, lelah, kesakitan, takut, terkejut, curiga, sinis, jijik, malu, berduka, cemas, murka, termenung. Selama afek kontinu (5.1) belum ada, `VillagerNPC.mood_expression()` memilih nama ekspresi dari keadaan yang ada (luka, perkelahian, lari, rasa sayang, dendam, duka, mogok). Nama itu hanya untuk tampilan, sesuai prinsip 1.2. Sejak versi berikutnya di hari yang sama, wajah warga tidak lagi diambil dari label. Tiap ekspresi bernama punya jangkar `vad` (valence, arousal, dominance), dan wajah dicampur dari dua ekspresi terdekat dengan keadaan afek warga, berbobot `exp(-d²/width²)`. Hasilnya lalu disaring aturan tampilan budayanya (bagian 10). Rasa sakit tubuh adalah saluran terpisah yang ditimpakan ke wajah, bukan emosi. Ekspresi yang diminta dialog (reaksi terhadap SocialAct) juga disaring budaya yang sama. Momen berganti mengikuti hari dalam game (siklus `moment_cycle` hari), jadi suasana hati yang sama tidak selalu menghasilkan wajah yang persis sama. Wajah semacam ini diberi nama berawalan `~` (`FaceExpressionModel.shown_name`) dan nilainya dibulatkan, supaya keadaan yang berdekatan berbagi satu potret di cache. Sejak hari yang sama, ekspresi dibangun per bagian wajah (`scenes/ui/portrait/face_expression_model.gd`, data `data/portrait/expressions.json`). Ada 19 kontrol pada skala -100..100, lima di antaranya per sisi kiri dan kanan (alis dalam, alis luar, kelopak, pipi, sudut mulut). Tiap ekspresi adalah rentang per kontrol, dan tiap orang punya posisi sendiri di dalam rentang itu (gaya pribadi 65%, sisanya per ekspresi). Kontrol penanda dibuat sempit supaya ekspresi tetap terbaca, sedangkan kontrol bebas dibuat lebar. Bagian wajah saling terhubung lewat kopling otot: senyum besar mengangkat pipi dan menyipitkan mata, kerut hidung mengangkat bibir atas dan menurunkan alis. Gerak dihitung dalam ukuran wajah itu sendiri (jarak alis ke mata, lebar mulut, panjang wajah, tinggi mata), jadi menyesuaikan proporsi tiap ras. Ras berbeda proporsinya, bukan spesiesnya, jadi struktur tulang dijaga tetap manusia. Lebar kepala dan rasio panjang:lebar wajah dibatasi pada rentang manusia, sepertiga wajah dijaga (alis–dasar hidung kira-kira sama dengan dasar hidung–dagu, mulut sekitar sepertiga jarak hidung–dagu), dan panjang hidung dibatasi. Tengkorak tidak lebih sempit dari wajah. Rambut dipasang dari garis rambut anatomis, satu sepertiga di atas alis, dan memeluk tengkorak (tebal di ubun-ubun, menyempit ke pelipis); bayangan rambut di dahi mengikuti garis itu. Bentuk rambut diambil dari garis tengkorak dan kontur wajah itu sendiri (tidak menggantung, tidak menyisakan kulit kosong), garis rambutnya berbentuk M lembut. Jarak antarmata kira-kira satu lebar mata dan sudut luar mata selalu menyisakan tepi dari kontur wajah; mata yang terlalu besar untuk wajahnya diperkecil. Bibir bawah adalah pita setebal bibir sendiri yang mengikuti dasar bukaan mulut, jadi tidak melar saat mulut terbuka. Bayangan kelopak pada iris mengikuti bentuk iris, bulu mata tumbuh ke atas dari garis kelopak (`face_renderer.gd` `HEAD_W_*`, `FACE_RATIO_*`, `NOSE_*`, `MOUTH_THIRD_*`, `HAIRLINE_*`; `hair_renderer.gd`).

---

## 12. Pembelajaran: sifat bergeser oleh pengalaman

| Pengalaman berulang | Kemungkinan pergeseran |
|---|---|
| Kekerasan tanpa jalan keluar | kendali yang dirasakan turun (*learned helplessness*) |
| Kekerasan yang dibalas atau berhasil dilawan | pengerasan: empati turun, agresi naik |
| Tempat, suara, atau orang terkait peristiwa buruk | sensitisasi: ambang pemicu turun |
| Dukungan dan pengalaman positif | resiliensi naik, regulasi membaik |
| Tindakan yang berhasil | `habit` untuk tindakan itu menguat |

Batas dan arah pergeseran bergantung pada profil (sifat, riwayat, dukungan). Dua orang dengan pengalaman sama dapat berkembang berbeda.

---

## 13. Ledger, salience, dan konsolidasi memori

### 13.1 Peran ledger **[Usulan]**

Ledger adalah kumpulan fakta durabel yang menjadi **sumber kebenaran** untuk materialisasi, memori, reputasi, dan sejarah. Ia bukan log semua kejadian: ia hanya memegang yang perlu bertahan, dalam bentuk yang bisa dipadatkan.

### 13.2 Kategori isi

| Kategori | Isi | Mutabilitas |
|---|---|---|
| Identitas inti | id, kelahiran, orang tua, budaya, tempat lahir, seed penampilan | hampir tidak berubah |
| Keadaan lambat | sifat, nilai, parameter kesehatan mental, keterampilan, kondisi kesehatan | lambat |
| Relasi | vektor relasi + ringkasan riwayat bermakna | berubah per event |
| Properti dan hak | kepemilikan, jabatan, gelar | berubah per event |
| Tujuan dan komitmen | tujuan hidup/proyek, janji, utang, thread terbuka | berubah |
| Belief signifikan | belief berkeyakinan dan salience cukup | berubah |
| Memori | episodik salient (terbatas) + ringkasan semantik | meluruh dan dipadatkan |
| Biografi | event hidup bermakna | hanya bertambah |
| Observasi ter-commit | atribut yang pernah dilihat atau dialami pemain | hanya bertambah |

### 13.3 Bentuk entri

```
LedgerEntry {
  id, kind, subject,
  payload,
  t_start, t_end?,
  source_event,            // pointer ke Event bersama (13.9)
  importance,              // skor salience terkunci saat dibuat
  retention: C0 | C1 | C2,
  visibility               // siapa yang boleh tahu (privat, publik, saksi tertentu)
}
```

`kind` berasal dari registry tertutup (bagian 15): jenis entri yang tidak terdaftar tidak dapat dibuat.

### 13.4 Skor salience

Appraisal sudah menghitung sebagian besar bahan, sehingga salience hampir gratis:

```
salience = clamp(
    w1 * emotional_intensity          // |valence| * arousal
  + w2 * goal_relevance
  + w3 * surprise                     // novelty / ketidaksesuaian ekspektasi
  + w4 * social_significance          // melibatkan orang dekat, pelanggaran norma, status
  + w5 * magnitude                    // ireversibilitas: kematian, luka, kerugian besar
  + w6 * self_relevance               // pelaku/korban vs hanya saksi
  + w7 * player_involvement )         // pemain melihat, berbicara, atau berinteraksi
```

`w7` sengaja besar: apa pun yang menyangkut pemain harus konsisten antar-kunjungan.

### 13.5 Kelas retensi

| Kelas | Isi | Perlakuan |
|---|---|---|
| **C0 Permanen** | kelahiran, kematian, pernikahan, luka besar, kejahatan berat yang dialami atau dilakukan, perubahan peran dan properti besar, janji kepada pemain, trauma, observasi ter-commit | tidak pernah dihapus atau dipadatkan tanpa jejak |
| **C1 Berumur panjang** | memori episodik salient | meluruh; bila kekuatan di bawah ambang, dipadatkan menjadi ringkasan semantik dengan contoh teratas dipertahankan |
| **C2 Sementara** | rutinitas dan kejadian sepele | tidak disimpan; hanya agregat statistik ("sering mampir ke pasar pagi") |

### 13.6 Dinamika kekuatan memori

```
strength(t) = s0 * exp(-λ_eff * Δt)
λ_eff       = λ0 * (1 - 0.7*emotional_intensity) / (1 + 0.5*rehearsals)
```

Peristiwa emosional bertahan lebih lama, dan pengulangan (rumination, bercerita) memperlambat peluruhan. Ini selaras dengan grievance yang tumbuh oleh rumination.

### 13.7 Konsolidasi (batch berkala)

Pada tempo kasar (mingguan atau bulanan permainan):

1. Kelompokkan memori C1 berkekuatan rendah menurut `(tipe, peserta, tempat)`.
2. Hasilkan ringkasan semantik, misalnya "Budi pekerja keras (bukti 14, keyakinan 0,8)". Ini juga membentuk *impresi* NPC tentang orang lain.
3. Pertahankan *k* contoh paling salient beserta provenance.
4. Hapus sisanya.

Biayanya linear terhadap jumlah memori dan dibatasi anggaran per NPC (`memory_budget` bergantung usia dan sifat). Konsolidasi harus idempoten.

### 13.8 Pemanggilan dan distorsi harus di-commit

Memori didistorsi saat dipanggil (bias suasana hati, bias menguntungkan diri). Agar NPC tidak menceritakan versi berbeda tiap ditanya, **versi yang diceritakan di-commit**:

```
retell(npc, memory, epoch) = distort(memory, seed = (npc_id, memory_id, epoch))
→ simpan sebagai MemoryVersion
```

Cerita NPC konsisten kecuali ia memang mengubahnya (misalnya karena belief baru), dan perubahan itu tercatat.

### 13.9 Event bersama (deduplikasi)

Peristiwa publik disimpan **sekali** di tingkat dunia:

```
Event { id, type, participants, place, time, severity, truth }
```

Memori NPC hanya menyimpan penunjuk ke `event_id` ditambah lapisan subjektif kecil `{valence, interpretasi, distorsi, sumber}`. Sepuluh saksi tidak berarti sepuluh salinan kejadian, dan perbedaan sudut pandang tetap terjaga.

### 13.10 Kebijakan commit observasi

Detail yang dibangkitkan saat materialisasi bebas sampai ada yang mengamatinya secara bermakna. Commit dilakukan per **atribut**, bukan per piksel:

```
Observed { npc, attribute, value, t, observer }
```

| Pemicu | Yang di-commit |
|---|---|
| Pemain fokus pada NPC (kamera, hover, durasi) | penampilan terlihat (rambut, pakaian, benda yang dibawa) |
| Dialog | gist percakapan, profil diksi, janji, belief yang diubah |
| Interaksi fisik | hasilnya (luka, pertukaran benda) |

### 13.11 Anggaran ukuran (estimasi kasar, belum diukur)

Asumsi per NPC: inti dan keadaan lambat ≈ 1 KB, relasi 30 × 48 B, belief signifikan 100 × 40 B, memori episodik 100 × 48 B, biografi 60 × 48 B, tujuan dan komitmen ≈ 1 KB. Totalnya sekitar 15 KB per NPC, atau ≈150 MB untuk 10.000 NPC. Dengan penyimpanan berlapis (aktif di RAM, dingin di disk/SQLite) ini realistis, tetapi angka sebenarnya harus diukur lewat benchmark 100 tahun.

### 13.12 Kematian dan warisan

- Biografi NPC diarsipkan ke sejarah dunia.
- Memori yang pernah diceritakan tetap hidup sebagai belief orang lain; yang tak pernah dibagikan hilang bersama pemiliknya.
- Properti, kewajiban, dan jabatan diwariskan sesuai aturan budaya (bagian 14.7).
- **Grievance** dapat diwariskan ke kerabat bila norma budaya mendukung.
- Pengetahuan teknis hilang bila pemegangnya meninggal tanpa mewariskan.

---

## 14. Romansa, keluarga, dan pewarisan

Romansa SMA dan pernikahan antar-bangsawan memakai **sistem yang sama**; yang berbeda hanya skrip budaya, peran, dan taruhannya. Batas konten untuk bagian ini ada di bagian 15 dan `CONTENT_BOUNDARIES.md`.

### 14.1 Prinsip **[Usulan]**

1. **Romansa adalah dimensi tambahan pada relasi yang ada**, bukan modul terpisah. Ia memakai appraisal, belief, diksi, dan skrip budaya yang sama.
2. **Tidak ada stereotip.** Preferensi, orientasi, dan kapasitas romantis adalah parameter individu. Budaya menentukan norma dan stigma lewat `display_cost`, risiko sosial, dan konsekuensi hukum.
3. **Penolakan dihormati simulasi.** Pendekatan yang terus ditolak menurunkan afeksi dan menaikkan takut serta dendam, dan memicu konsekuensi sosial, bukan "dimenangkan" dengan pengulangan.
4. **Keluarga adalah struktur sosial dan ekonomi**, bukan sekadar relasi: memiliki sumber daya, kewajiban, dan memori kolektif.
5. **Fakta keluarga (kelahiran, pernikahan, kematian, keturunan) adalah ledger C0** dan tidak boleh hilang di LOD mana pun.
6. **Fakta dan konsekuensi, bukan adegan.** Hubungan antartokoh ditampilkan sebagai status, kabar, dan reaksi, tanpa gambaran adegan intim.

### 14.2 Ketertarikan romantis

```
RomanticProfile {
  romantic_drive: 0..1,            // kecenderungan dasar mencari ikatan romantis
  attraction_classes: set,         // kelas target yang bisa membuatnya tertarik
  preferences: { physical_traits, values_similarity, status, humor, ... },  // bobot
  attachment_style, desired_commitment, readiness (tahap hidup, kondisi)
}
```

`romantic_drive` rendah mencakup spektrum aseksual/aromantik tanpa kasus khusus. Preferensi fisik hanyalah salah satu dari banyak bobot.

```
Δinterest = lr * [ w1*similarity(values, interests) + w2*complementarity(traits)
                 + w3*proximity_exposure + w4*shared_positive_experience
                 + w5*arousal_misattribution + w6*status_fit(culture)
                 + w7*believed_reciprocity + w8*physical_pref_match ]
            * (1 - 0.5*resentment) * (0.5 + 0.5*trust)
            * eligibility(NPC, target)
```

- `arousal_misattribution`: pengalaman menegangkan bersama (bahaya, festival) menaikkan ketertarikan sesaat.
- `believed_reciprocity` dapat salah, sehingga menjadi sumber alami kesalahpahaman dan komedi.

**Filter kelayakan (`eligibility`)**, nol bila ada lapisan yang terlanggar:

| Lapisan | Contoh | Bisa diubah? |
|---|---|---|
| Invarian engine | batas usia dewasa, validator konten (bagian 15) | Tidak |
| Hukum/adat budaya | tabu kekerabatan, kelas atau kasta, status pernikahan, larangan antar-agama | Ya, per budaya |
| Pribadi | tidak tertarik, nilai moral, sudah berkomitmen | Ya, per individu |

### 14.3 Pendekatan sebagai proses

Tahapan **dihitung dari vektor relasi** (dengan histeresis), bukan state machine yang dipaksakan:

```
Awareness → Interest → Courtship → Mutual recognition → Commitment → Union → Maintenance/Strain → Dissolution
```

**Skrip pendekatan per budaya:**

```
CourtshipScript {
  allowed_channels, expected_directness, metaphor_domain_pref,
  intermediary: None | Matchmaker | Family,
  chaperone, gift_norms, timeline_norms,
  family_approval_required, exchange: None | BrideService | BridePrice | Dowry
}
```

Skrip inilah yang menjadi `script_fit` pada penilaian pengakuan, dan yang diacu leksikon (tabu, register, metafora).

**Evaluasi pengakuan** memakai mesin utilitas yang sama (respons: Accept, Defer ke keluarga, Reject halus, Reject kasar, Salah paham, Menghindar):

```
U_accept = a1*interest + a2*script_fit + a3*family_approval + a4*readiness
         + a5*believed_sincerity - a6*opportunity_cost - a7*social_risk
         - a8*taboo_offense
P(accept) = σ((U_accept - θ) / τ)       // sisa massa dibagi ke respons lain
```

Contoh ilustrasi (`a = [1,2; 0,5; 0,6; 0,4; 0,5; 0,5; 0,7; 1,0]`, `θ = 1,0`, `τ = 0,3`; NPC dengan `interest=0,55`, `family_approval=0,4`, `readiness=0,6`, `sincerity=0,8`, `opportunity_cost=0,2`, `social_risk=0,5`):

| Pendekatan pemain | script_fit | taboo_offense | U | P(accept) |
|---|---|---|---|---|
| Langsung, memakai kata tabu | 0,2 | 0,7 | 0,49 | ≈ 16% |
| Tidak langsung, metafora alam sesuai skrip | 0,85 | 0 | 1,52 | ≈ 85% |

Kata yang sama dengan kemasan berbeda menghasilkan peluang berbeda, sehingga diksi menjadi pemicu afeksi lewat struktur, bukan skrip.

**Penolakan dan batas.** Cara menolak dipilih dari repertoar yang sama (halus bila empati dan kepedulian pada hubungan tinggi, kasar bila ada marah). Pihak yang ditolak memilih respons dari afek dan sifat (menarik diri, duka, marah, mengalihkan). Pengejaran terus-menerus ditandai sebagai pelanggaran batas: `fear` dan `resentment` target naik, saksi membentuk belief negatif tentang pengejar, dan keluarga atau otoritas dapat bereaksi. Berlaku sama untuk pemain dan NPC.

### 14.4 Union: pasangan, pernikahan, dan aliansi

```
Union {
  id, parties[], form: Monogamy | Polygyny | Polyandry | Polyamory | Betrothal | ...,
  terms: { residence: Patri|Matri|Neo|Ambi, property_regime, exchange,
           obligations, inheritance_rights, child_affiliation, dissolution_rules },
  status, created_at, witnesses, institution_recognition
}
```

- Bentuk dan syarat adalah data budaya. Union diakui oleh institusi (adat, agama, negara), sehingga perceraian, poligami, atau pernikahan beda budaya punya konsekuensi hukum berbeda.
- **Perjodohan dan pernikahan aliansi:** pernikahan bangsawan adalah union antar-rumah tangga dengan syarat politik (mas kawin, wilayah, aliansi, hak suksesi). Bila preferensi individu bertentangan dengan keputusan keluarga, terjadi **konflik nilai**: utilitas menimbang loyalitas, kehormatan, dan keinginan pribadi. Hasilnya bisa kabur, menurut dengan dendam, bernegosiasi, atau pasrah dan menumbuhkan ikatan lewat keakraban. Tidak ada jaminan "jodoh pasti jadi cinta".
- **Dinamika:** relasi dalam pernikahan diperbarui oleh aturan 9.x yang sama. Tekanan datang dari perbedaan nilai, kebutuhan tak terpenuhi, kemandulan, kemiskinan, ketidaksetiaan, atau campur tangan keluarga besar. Ketidaksetiaan adalah tindakan dengan konsekuensi relasi (pengkhianatan, 9.6), bukan skrip.
- **Bubar:** perceraian, pisah, pembatalan, atau kematian dikendalikan aturan budaya (siapa boleh mengajukan, biaya sosial, pembagian harta, hak asuh). Perubahan properti dan hak asuh dicatat di ledger.

### 14.5 Keluarga

**Graf kekerabatan:**

```
Kin { a, b, type: Parent|Child|Sibling|Half|Step|Adoptive|Foster|Spouse|InLaw|... , legitimacy }
```

- Garis keturunan bersifat **acyclic** dan diverifikasi invarian (tidak ada kakek yang juga cucunya).
- Relasi kekerabatan membawa ekspektasi norma yang dipakai appraisal (anak yang tidak menghormati orang tua dinilai menyimpang).
- Adopsi, fosterage, dan yatim piatu adalah tipe struktural, bukan kasus khusus.

**Rumah tangga sebagai satuan:**

```
Household {
  members[], head?, roles, resources, dwelling, labor_allocation,
  decision_rule: Head | Consensus | Council | ByRole,
  reputation_collective
}
```

- Memiliki **sumber daya bersama** dan memutuskan alokasi (siapa bekerja, siapa sekolah, siapa menikah) sesuai aturan budaya.
- Menjadi satuan materialisasi: anggota dibangkitkan bersama.
- Dukungan sosial NPC dihitung dari rumah tangga dan kerabat, sehingga keruntuhan keluarga langsung menggeser kesehatan mental.

**Kehormatan keluarga dan pertikaian turun-temurun:** reputasi dan kehormatan dimiliki juga oleh keluarga. Grievance dapat diwariskan bila norma budaya mendukung, dengan mekanisme yang sama seperti dendam individu tetapi pewaris dan kelompok sebagai pihak.

### 14.6 Reproduksi, pewarisan sifat, dan pengasuhan

**Reproduksi:**

```
fertility(NPC, t) = f(usia, kesehatan, gizi, stres, budaya.kontrasepsi/pantang)
```

- Kehamilan, kelahiran, dan kematian bayi/ibu adalah proses *hazard rate* yang bergantung era, gizi, dan layanan kesehatan.
- Keputusan memiliki anak dipengaruhi nilai, norma budaya, kondisi ekonomi, dan kesepakatan pasangan. Tidak ada tingkat kelahiran global yang dipaksa.

**Pewarisan sifat (genetika ringan):**

```
trait_child = h * mix(trait_ayah, trait_ibu) + (1 - h) * environment + noise(seed)
```

- `h` sedang (ilustrasi 0,3–0,5) untuk temperamen; lingkungan menentukan sisanya.
- Mixing dan noise memakai RNG berkunci `(anak_id, sifat)` sehingga deterministik.
- Penampilan mengikuti sistem potret prosedural, dengan pewarisan fitur sebagai parameter.

**Pengasuhan dan perkembangan anak:**

- **Gaya pengasuhan** muncul dari sifat orang tua dan budaya (kehangatan, kontrol, konsistensi), bukan dipilih dari daftar.
- **Kelekatan** terbentuk pada tahun-tahun awal dari responsivitas pengasuh dan menjadi `attachment_style` anak.
- **Pengalaman awal** (kehilangan, kemiskinan, kasih sayang) masuk ledger sebagai latar belakang dan menggeser temperamen serta regulasi menurut aturan pembelajaran.
- **Enkulturasi:** anak belajar bahasa, kosakata, norma, dan keterampilan dari pengasuh dan lingkungannya. Idiolek anak diinisialisasi dari idiolek pengasuh, sehingga dialek dan kata khas keluarga menurun otomatis.
- **Remaja:** identitas, pengaruh teman sebaya, penyesuaian atau pemberontakan terhadap nilai orang tua.
- **Lansia:** kebutuhan perawatan dan kewajiban kerabat; norma budaya menentukan siapa yang merawat.

### 14.7 Pewarisan dan suksesi

```
InheritanceRule { culture, estate_division: Primogeniture | Ultimogeniture | Partible | Matrilineal | Patrilineal | Will | Council,
                  eligible_heirs, spouse_rights, illegitimacy_rules, title_succession }
```

- Properti dan jabatan beralih saat kematian sesuai aturan budaya, dengan **konservasi nilai**: total aset sebelum dan sesudah pewarisan sama (kecuali pajak, biaya, dan kerugian yang tercatat).
- Wasiat adalah komitmen di ledger dan dapat disengketakan.
- **Sengketa pewarisan** menjadi sumber konflik alami: ahli waris yang merasa dirugikan memperoleh grievance yang dapat berujung gugatan, perpecahan keluarga, atau konflik dinasti. Pada tingkat politik, suksesi tanpa ahli waris jelas memicu krisis.

### 14.8 Komedi romantis SMA sebagai kasus khusus

Pengalaman ini muncul tanpa mode terpisah:

- **Lingkungan sekolah** menyediakan keakraban (kelas, klub), pengalaman bersama (festival, kerja kelompok), dan penonton (teman sebaya, rumor).
- **Salah paham** lahir dari belief keliru (`believed_reciprocity` salah, niat disalahbaca, rumor terdistorsi), bukan dari skrip.
- **Skrip budaya** menentukan bentuk pengakuan (langsung, lewat perantara, surat, tempat tertentu) dan reaksi lingkungan.
- **Status sosial** (popularitas, klub, prestasi) menjadi `status_fit`, dan reputasi bergerak lewat gosip.
- **Orang tua dan keluarga** memengaruhi lewat persetujuan, aturan jam pulang, dan ekspektasi karier.
- Semua dibatasi invarian bagian 15: romansa remaja hanya berupa ketertarikan, pengakuan, dan kencan sederhana antarsebaya, tanpa keintiman (15.3, keputusan 2026-12-13).

---

## 15. Batas konten dan penyaringan

Ringkasan dari `CONTENT_BOUNDARIES.md`. Daftar item yang tidak dibangun tetap hanya di `forbidden.md`. Bagian ini mengatur **bagaimana engine menangani ketiadaan itu** agar tidak ada lubang, crash, atau perilaku aneh.

### 15.1 Prinsip **[Usulan]**

1. **Semua aksi dan jenis event berasal dari registry data tertutup.** Yang tidak terdaftar tidak ada di dunia, sehingga tidak ada kode yang perlu menanganinya.
2. **Tidak ada kait atau placeholder** untuk hal yang tidak dibangun. Mekanisme bersifat umum, tidak bernama, dan tidak menyiapkan struktur untuk kategori terlarang.
3. **Penyaringan terjadi sebelum state berubah.** Yang diblokir tidak pernah menjadi event, memori, relasi, atau konsekuensi.
4. **Presentasi tidak memengaruhi simulasi.** Mengaburkan atau menyembunyikan tampilan hanya terjadi di klien; determinisme, save, dan replay tetap utuh.

### 15.2 Lapisan penjaga

| Lapisan | Mekanisme |
|---|---|
| Registry tertutup | aksi, jenis event, kategori latar belakang, dan jenis entri ledger hanya dari registry; subsistem membaca registry, tidak ada `match` pada daftar tetap |
| Validator Command | satu jalur untuk semua aktor (pemain, NPC, institusi); aksi tak terdaftar ditolak tanpa efek; `target_constraints` ditegakkan untuk semua aktor |
| Parser teks bebas | teks yang tidak cocok atau cocok dengan sesuatu yang tak terdaftar menjadi `NoAct`; pesan netral seragam, tanpa mengulang isi; tanpa efek ke state, memori, atau reaksi NPC |
| Jalur AI | keluaran ML/LLM berupa usulan yang lewat registry dan validator yang sama; keluaran penghalusan teks disaring dan jatuh kembali ke teks tata bahasa bila gagal |
| Paket konten dan mod | divalidasi terhadap skema dan registry saat dimuat dan di CI; paket yang melanggar ditolak seluruhnya |

### 15.3 Invarian engine

- **Batas usia dewasa** adalah konstanta engine (`ADULT_AGE`, default 18), bukan parameter budaya.
- Aksi bertipe merugikan menolak target di bawah batas itu lewat `target_constraints`, untuk semua aktor.
- **Romansa remaja [Keputusan 2026-12-13]:** di bawah `ADULT_AGE`, yang ada hanya ketertarikan, pengakuan, dan kencan sederhana, dan **hanya antarsebaya** (sama-sama di bawah `ADULT_AGE`, selisih usia paling banyak `TEEN_PEER_MAX_GAP`, default 2 tahun). Tanpa sentuhan intim dan tanpa adegan. Tidak pernah antara orang dewasa dan anak. Semua aksi romantis lain hanya untuk dua pihak dewasa. Ditegakkan validator untuk semua aktor; menggantikan bunyi lama yang menolak semua aksi romantis di bawah batas itu, yang bertentangan dengan 14.8.
- **Tidak ada konten seksual eksplisit.** Hubungan antartokoh dimodelkan sebagai fakta dan konsekuensi (14.1).
- Budaya historis yang mengenal pertunangan sejak kecil dimodelkan hanya sebagai **kontrak aliansi abstrak antar-keluarga**; tidak ada romansa atau keintiman sampai kedua pihak dewasa.
- Kematian anak boleh ada sebagai proses alami (penyakit, kelaparan, kecelakaan). **[Keputusan]** Kekerasan terhadap anak tidak dibangun dan dicatat di `forbidden.md`: hazard kematian akibat kekerasan (termasuk perang) hanya berlaku pada orang dewasa, anak terdampak secara tidak langsung, dan latar belakang NPC tidak mencakup peristiwa penganiayaan anak (adversitas masa kecil hanya parameter abstrak).
- **Prinsip kebebasan [Keputusan]:** semua yang mencakup realisme dimasukkan demi kebebasan bermain; hanya hal yang sangat jauh dari ranah itu yang masuk `forbidden.md`.

### 15.4 Tampilan bertingkat untuk konten gelap yang diizinkan

```
Event.presentation = Full | Muted | Narrative | Hidden      // dipilih klien, bukan sim
```

Pengaturan per kategori (kekerasan, duka, kematian) di pengaturan pemain. Karena hanya di lapisan tampilan, mengubahnya tidak memengaruhi hasil simulasi atau replay.

### 15.5 Pengujian

- **Fuzzing perintah** dengan aktor dan target acak: tidak ada jalur terlarang yang tercapai.
- **Uji properti:** untuk semua aktor dan target, aksi bertipe merugikan terhadap target di bawah usia dewasa selalu `Rejected`.
- **Uji simulasi panjang:** setelah 100 tahun dunia, tidak ada event atau entri ledger dengan jenis di luar registry.
- **Uji regresi paket konten:** paket contoh yang berisi aksi di luar registry harus ditolak.

---

## 16. Perilaku di tiap tingkat LOD

| Level | Perilaku NPC |
|---|---|
| F0 | pipeline penuh: persepsi, appraisal, utilitas, dialog, ekspresi; dinamika kebutuhan per jam; arbitrasi tujuan di titik keputusan; relasi diperbarui per SocialAct dan peristiwa |
| F1 | aktivitas dari rutinitas dan jadwal peran; kebutuhan dihitung kasar per slot; relasi diperbarui dari kontak terjadwal (rekan kerja, tetangga, sekolah); appraisal hanya untuk interaksi yang terjadi |
| F2 | proses peristiwa hidup dan **indeks deprivasi** per periode; drift relasi dan event relasi bermakna dari hazard rate; pembentukan pasangan dan peristiwa keluarga dari hazard rate; perubahan grievance dan parameter kesehatan mental per periode; event kelanjutan; tanpa appraisal per kejadian |
| F3 | individu laten diturunkan dari seed saat dibutuhkan, lalu dipromosikan dan dicatat ke ledger; hanya agregat kohort (demografi, jaringan sosial per wilayah) |

**Indeks deprivasi (F2).** Per periode, hitung porsi waktu kebutuhan tak terpenuhi dari kondisi nyata: akses pangan rumah tangga (dari ekonomi), tempat tinggal, keamanan wilayah, dan ikatan sosial (dari graf relasi). Hasilnya memperbarui stres, kesehatan, baseline suasana hati, dan memunculkan tujuan tingkat tinggi (cari kerja, pindah, meminta bantuan, atau perilaku merugikan menurut 7.5). Bencana pangan di F2 tetap menghasilkan NPC yang trauma, sakit, atau bermigrasi tanpa simulasi per jam.

**Drift relasi dan keluarga (F2).** Untuk pasangan yang berbagi rumah, tempat kerja, atau lingkungan, hitung nilai harapan perubahan dari distribusi peristiwa tipikal, lalu sampel **event relasi bermakna** (berteman, bertengkar, melamar, bercerai, bermusuhan) dan peristiwa keluarga (pernikahan, kelahiran, kematian pasangan) dari hazard rate. Nilai harapan di F2 harus selaras secara statistik dengan hasil F0.

- Fakta (relasi bermakna, grievance, belief penting, thread terbuka, janji kepada pemain, peristiwa keluarga) selalu masuk ledger. Detail sesaat dibangkitkan ulang dari fungsi deterministik saat materialisasi, dan **di-commit** begitu ada yang mengamatinya secara bermakna.
- Tujuan jangka panjang dan komitmen disimpan di ledger; tujuan tingkat tindakan dibuang saat turun resolusi dan dibangkitkan dari kebutuhan dan jadwal saat naik.
- Materialisasi membangkitkan keluarga dan rumah tangga bersama-sama, bukan per individu.
- Janji dan komitmen dengan pemain menjadi event keras yang menjamin NPC naik resolusi tepat waktu.

Kontrak per subsistem (kebutuhan, tujuan, relasi, memori, belief, afek, keluarga):

```rust
trait LodParticipant {
    fn summarize(live: &LiveState)                      -> FactsDelta;
    fn expand(facts: &Facts, rng: &mut Rng, t: Time)    -> LiveState;
    fn advance_coarse(facts: &Facts, dt: Duration, rng) -> Vec<Event>;
}
```

---

## 17. Contoh menyeluruh: pemain memukul NPC B (riwayat trauma, tanpa dukungan)

1. **Detik 0 sampai 0,5.** Persepsi: pukulan oleh pemain di depan umum. Appraisal: `threat_eff` melonjak karena sensitisasi (≈0,84), niat dinilai tinggi, potensi melawan rendah (0,2), kabur sedang (0,5), dukungan rendah (0,1).
2. **Detik 0,5 sampai 2.** Drive `protect` dominan dan `express` tinggi. Hasil sampling (ilustrasi): membeku ~31%, kabur ~26%, menangis ~23%, menenangkan pelaku ~11%, melawan ~2%. Misalnya terpilih membeku, lalu arousal turun karena kelelahan dan ia menangis.
3. **Menit sampai jam.** Terbentuk memori episodik berbobot salience tinggi dengan sumber "saya alami langsung", dan belief "pemain berbahaya" (kepercayaan tinggi). Rumination menjaga grievance dan ketakutan tetap aktif.
4. **Hari sampai minggu.** Relasi bergeser: kepercayaan turun, takut naik. B menghindari area kejadian dan wajah pemain (sensitisasi bertambah). Ia mungkin menceritakannya ke orang yang dipercaya, sehingga belief itu menyebar sebagai rumor dan memengaruhi reputasi pemain.
5. **Bulan.** Parameter lambat bergeser: dukungan dan waktu bisa memulihkan regulasi; isolasi memperburuknya. Bila B tergantung ekonomi pada pemain dan terisolasi, kondisi ikatan traumatis mulai terpenuhi. Bila tidak, ia melapor, pindah, atau menyimpan dendam untuk waktu yang tepat.

NPC A dengan pukulan yang sama punya distribusi berbeda: memukul balik hanya sekitar sepertiga waktu, dan lintasan jangka panjangnya (balas dendam atau rekonsiliasi lewat permintaan maaf) tidak sama.

---

## 18. Keterjelasan dan pengujian

**Umum**

- **Jejak keputusan:** setiap keputusan menyimpan 3 kontributor utilitas teratas (misalnya "protect +0,40, biaya kehormatan −0,30"). Perubahan relasi menyimpan jejak serupa ("trust −0,22: pengkhianatan, intent 0,9").
- **Determinisme:** RNG berkunci `(seed, subsistem, npc_id, event_id)`; state hash per tick di CI.
- **Uji sensitivitas:** perturbasi ±10% pada input dan koefisien tidak membuat distribusi melompat.

**Reaksi dan dialog**

- **Tes populasi:** satu kejadian ke 1.000 NPC berprofil beragam; reaksi beragam, berkorelasi masuk akal (riwayat paparan kekerasan atau adversitas naik → membeku/lari naik; honor naik → melawan naik), dan tidak didominasi satu jenis.
- **Variasi teks dan klaim:** ukur pengulangan n-gram; klaim yang sama ke 1.000 NPC menghasilkan campuran tawa, penolakan, keraguan, dan sedikit peneliti.

**Kebutuhan dan tujuan**

- **Kewajaran arbitrasi:** pada 1.000 NPC dengan kondisi sama, distribusi pilihan masuk akal dan tidak didominasi satu tujuan.
- **Penggabungan rencana:** konflik dua tujuan menghasilkan rencana gabungan bila tersedia.
- **Deprivasi F2:** bencana pangan di F2 menghasilkan distribusi stres, penyakit, dan migrasi yang selaras dengan simulasi F0.

**Relasi**

- **Batas dan monotonisitas:** semua dimensi dalam rentang; kerugian tidak pernah menaikkan trust, kebaikan tidak pernah menurunkannya.
- **Asimetri:** trust turun lebih cepat daripada naik; permintaan maaf tidak memulihkan penuh.
- **Anti-eksploitasi:** hadiah atau pujian berulang tidak menghasilkan afeksi tak terbatas.
- **Ablasi ikatan traumatis:** tanpa kopling 9.9 pola tidak muncul; dengan kopling, hanya muncul pada `dependence` dan `isolation` tinggi dan `escape_pot` rendah.
- **Statistik jaringan:** distribusi derajat, klaster, resiprositas, dan jumlah musuh per NPC realistis setelah 20 tahun.
- **Stabilitas label:** label relasi tidak berosilasi (histeresis bekerja).

**Ledger dan memori**

- **Tanpa kehilangan fakta:** semua entri C0 bertahan setelah konsolidasi, LOD naik-turun, dan simulasi panjang.
- **Idempotensi konsolidasi:** menjalankannya dua kali tidak mengubah hasil.
- **Ukuran terbatas:** ukuran ledger per NPC di bawah anggaran pada 100 tahun (persentil p50/p95/p99).
- **Round-trip materialisasi:** `facts → expand → summarize` mempertahankan fakta.
- **Konsistensi observasi dan cerita:** detail ter-commit tidak dikontradiksi; `retell` dengan epoch sama menghasilkan versi sama; thread tersimpan muncul kembali setelah materialisasi.
- **Ekuivalensi LOD:** populasi yang sama di F0 dan F2 menghasilkan distribusi kehidupan (usia kematian, usia menikah, jumlah anak, mobilitas pekerjaan, event relasi) yang setara dalam toleransi.

**Romansa dan keluarga**

- **Demografi:** angka kelahiran, usia menikah, rasio jenis kelamin, jarak antar-anak, dan jumlah saudara realistis untuk era dan budaya; populasi tidak meledak atau punah tanpa sebab.
- **Konsistensi kekerabatan:** tidak ada siklus garis keturunan atau pelanggaran tabu kekerabatan; silsilah konsisten setelah LOD.
- **Konservasi:** aset tidak tercipta atau hilang saat pewarisan atau perceraian.
- **Perjodohan:** proporsi pasangan jodoh yang berkembang menjadi afeksi mengikuti distribusi wajar (bukan 0% atau 100%).
- **Penolakan:** pengejaran berulang menurunkan afeksi target dan memicu konsekuensi sosial.
- **Pewarisan sifat:** distribusi sifat anak selaras dengan heritabilitas yang dikonfigurasi.
- **Respons pengakuan:** pada 1.000 NPC berprofil beragam menghasilkan campuran terima, tunda, dan tolak yang masuk akal.

**Batas konten** (lihat 15.5): fuzzing perintah, uji properti usia, simulasi panjang tanpa jenis di luar registry, regresi paket konten.

---

## 19. Risiko dan hal yang masih terbuka

| Item | Status | Catatan |
|---|---|---|
| Kalibrasi koefisien (afek, relasi, kebutuhan, salience, romansa) | **[Terbuka]** | Butuh harness yang menjalankan ribuan kejadian dan menampilkan distribusinya |
| Jumlah kebutuhan dan kurva urgensi | **[Terbuka]** | Terlalu banyak membuat NPC tampak sibuk memenuhi daftar, terlalu sedikit membuatnya datar |
| Kompleksitas perencana | Risiko | GOAP tanpa anggaran bisa menjadi bottleneck; cache metode HTN dan rutinitas adalah kunci |
| Bobot salience | **[Terbuka]** | Terlalu rendah membuat materialisasi generik; terlalu tinggi membengkakkan ledger; perlu parameter yang bisa disetel dan metrik ukuran |
| Distorsi memori | Risiko | Harus halus agar manusiawi tanpa membuat NPC tampak berbohong acak |
| Konflik nilai membuat NPC macet | Risiko | Inersia, batas replan, dan penurunan importance perlu diuji |
| Struktur asosiasi sensitisasi | **[Terbuka]** | Pemicu (tempat, suara, orang) → trauma; dirancang bersama sistem memori |
| Kopling berlebihan | Risiko | Dikendalikan lewat batas kopling dan tes populasi |
| Keterbacaan bagi pemain | Risiko | Reaksi dan perubahan relasi harus punya sinyal (gestur, ekspresi, nada); sediakan panel debug jejak |
| Kerumitan skema budaya (pernikahan, warisan, skrip pendekatan) | Risiko | Mulai dari dua budaya yang kontras agar skema teruji sebelum diperbanyak |
| Stabilitas populasi jangka panjang | Risiko | Keseimbangan kelahiran dan kematian perlu kalibrasi dan umpan balik ekologi dan ekonomi |
| Ledakan relasi (keluarga besar, poligami) | Risiko | Batas jaringan aktif dan pemangkasan relasi lemah |
| Institusi sebagai pihak dalam relasi | **[Terbuka]** | NPC terhadap pemerintah atau agama belum didefinisikan; usul: skema yang sama dengan penyesuaian |
| Reputasi global pemain | **[Terbuka]** | Agregasi murah (statistik per wilayah) agar tidak memindai semua NPC |
| Hazard kekerasan hanya untuk dewasa | **[Keputusan]** | Ditetapkan pemilik proyek dan dicatat di `forbidden.md` (15.3) |
| Kebocoran lewat paket mod atau keluaran AI | Risiko | Registry tertutup, validator, dan pemeriksaan CI (bagian 15) |
| Konten sensitif (kekerasan, duka, trauma, keluarga) | Risiko | Pengaturan konten, penanda tema, `content_manifest.json`; kesehatan mental dimodelkan sebagai dinamika, bukan stereotip |
| Biaya promosi berantai (LOD) | Risiko | Teleportasi pemain ke kota padat memicu banyak promosi sekaligus |

---

## Lampiran A. Glosarium

| Istilah | Arti |
|---|---|
| Appraisal | Penilaian kejadian oleh NPC pada dimensi psikologis |
| Afek | Keadaan emosi kontinu (valence, arousal, dominance) |
| Belief | Keyakinan NPC atas suatu proposisi, dengan sumber dan tingkat keyakinan |
| Grievance | Keluhan terhadap target tertentu yang dapat tumbuh menjadi dendam |
| Sensitisasi | Peningkatan reaktivitas terhadap pemicu yang terkait pengalaman buruk |
| Idiolek | Gaya bahasa pribadi satu NPC |
| Ledger | Kumpulan fakta yang tidak boleh hilang saat LOD turun |
| Thread terbuka | Topik yang statusnya masih berjalan dan layak ditanyakan ulang |
| SocialAct | Struktur tunggal untuk aksi sosial pemain dan NPC |
| Need / Affordance | Kebutuhan berkurva urgensi / cara yang disediakan dunia untuk memenuhinya |
| Goal / Commitment | Tujuan NPC berlapis / janji dan kewajiban antar-pihak |
| Impression | Belief NPC tentang sifat orang lain (hangat, mampu, jujur, berbahaya) |
| Salience | Skor kebermaknaan peristiwa yang menentukan kelas retensi ledger |
| C0 / C1 / C2 | Kelas retensi: permanen / berumur panjang dan dapat dipadatkan / sementara |
| Union / Household / Kin | Ikatan pasangan atau aliansi / rumah tangga bersama / graf kekerabatan |
| Registry tertutup | Daftar data tunggal untuk aksi, event, dan entri; yang tak terdaftar tidak ada di dunia |
| NoAct | Hasil parser untuk teks yang tidak menghasilkan aksi terdaftar; tanpa efek ke dunia |
