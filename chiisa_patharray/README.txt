Chiisa Path Array v0.2.1
=======================

Array objek sepanjang path untuk SketchUp 2020 (Ruby 2.7).
Dibuat oleh Chiisa, 2026.


CARA PAKAI
----------
1. Extensions > Chiisa Path Array > Path Array
   (atau tombol toolbar Chiisa Path Array)
2. Klik OBJEK yang mau di-array. Harus group atau component.
3. Klik salah satu EDGE sebagai path. Rantai edge yang tersambung
   otomatis dibaca berurutan (lurus, patah-patah, atau busur).
4. Atur di dialog setelan (satu layar). Field yang tidak dipakai mode
   terpilih otomatis mati:
   - Mode jarak : Bagi rata / Jarak tetap
   - Bagi rata  : Jumlah objek (n)
   - Jarak tetap: Jarak antar objek (mm) + Jumlah objek (boleh kosong =
                  semua yang muat)
   - Sumbu maju objek (X / Y / Z)
   - Titik tempel (Origin group / Alas bbox / Tengah bbox)
   Di bawah field ada ringkasan hidup: panjang path, hasil objek, sisa,
   dan batas maksimum menurut panjang path.
5. Klik Preview, lihat bayangan hijau. Atur kalau perlu, lalu Enter atau
   klik di mana saja untuk memasang.


ATURAN HITUNG
-------------
Ada dua mode, pilih di dialog (bisa juga diganti saat preview dengan M).

Mode BAGI RATA (default), kamu isi JUMLAH OBJEK n:
  Jarak antar objek = panjang path / (n - 1)
  Objek pada s = i * jarak, i = 0 .. n-1.
  Ujung awal DAN ujung akhir selalu terisi.
  n = 1 -> hanya satu objek di titik awal.

Mode JARAK TETAP, kamu isi JARAK d (mm) dan boleh isi JUMLAH OBJEK:
  Maksimum yang muat = floor(L / d) + 1
  Jumlah objek = permintaan kamu, TAPI tidak pernah melebihi maksimum.
  Objek pada s = i * d.
  Sisa L - (jumlah-1)*d di ujung path DIBIARKAN KOSONG (jarak tidak
  di-stretch). Kalau jumlah objek dikosongkan, dipakai semua yang muat.

PENTING: jumlah objek termasuk objek sumber yang kamu klik (objek itu
dipindah ke titik awal path, sisanya copy).

Contoh (path 1000 mm):
  bagi rata n = 6          -> jarak 200 mm, 6 objek, ujung terisi
  jarak 200 mm, objek kosong -> 6 objek, sisa 0 mm
  jarak 150 mm, objek 3     -> 3 objek (0 / 150 / 300 mm), sisa 550 mm
  jarak 150 mm, objek 20    -> tetap 7 objek (batas path), sisa 100 mm
  jarak 1200 mm, objek 5    -> 1 objek (jarak > path)


ARAH OBJEK
----------
- Objek diputar supaya sumbu maju yang kamu pilih (default Z) mengikuti
  arah path (tangent) di titik itu. Path berbelok -> objek ikut berbelok.
- Path datar (satu bidang): rotasi memakai sumbu normal bidang, jadi tidak
  ada puntiran (roll) yang aneh.
- Path 3D (bengkok keluar bidang): rotasi minimal, bisa ada twist halus
  antar copy. Ini batasan versi 0.2.x.
- Panjang dan ukuran objek tidak pernah di-scale.
- Di ujung path, arah objek = arah segmen pertama / terakhir, karena di
  titik itu memang hanya ada satu segmen. Di dalam path, arah di titik
  sudut memakai miter (rata-rata dua segmen) supaya tidak menyentak.

Yang perlu diingat: satu segmen busur SketchUp adalah chord lurus. Kalau
arah objek terasa "kasar" di busur, tambah jumlah segmen busur (klik kanan
busur > Entity Info) atau bagi path jadi lebih banyak edge.


TOMBOL SAAT PREVIEW
-------------------
  M          ganti mode jarak: Bagi rata <-> Jarak tetap
  Tab        sumbu maju: X -> Y -> Z
  O          titik tempel: origin -> bbox_bottom -> bbox_center
  R          balik arah hadap 180 derajat
  + / -      nilai aktif naik / turun (jumlah objek, atau jarak 10 mm)
  Enter/klik pasang
  Esc        batal


TITIK TEMPEL
------------
Origin group : titik origin group/component. Paling presisi, tapi kalau
               origin objek jauh dari badannya, objek akan "menggantung".
               Betulkan dengan memindah sumbu group (klik kanan > Change Axes).
Alas bbox    : tengah alas bounding box (Z minimum). Cocok untuk bracket
               atau tiang yang harus "berdiri" di path.
Tengah bbox  : pusat bounding box.


BATASAN v0.2.x
--------------
- Objek sumber dipakai sebagai elemen ke-0 (dipindah ke titik awal path),
  jadi jumlah objek di model tetap sesuai hitungan, bukan +1 lagi.
- Mode jarak tetap: sisa di ujung path dibiarkan kosong (tidak di-stretch).
  Kalau kamu mau ujungnya selalu terisi, pakai mode bagi rata.
- Objek dan path harus berada di konteks gambar yang sama (kalau objeknya
  di dalam group lain, buka dulu group-nya).
- Path bercabang: rantai dipilih yang paling lurus dari edge yang kamu
  klik. Cabang yang menikung lebih dari ~60 derajat tidak diikuti.
- Loop tertutup terbaca satu kali putaran (tidak dobel).
- Jumlah objek di atas 5000 ditolak (dihitung dari mode & ukuran).
- Copy memakai definisi yang sama dengan sumber (component tetap hemat,
  group ikut berbagi definisi). Kalau mau tiap copy unik, klik kanan >
  Make Unique setelah array.


FILE
----
chiisa_patharray.rb            loader + SketchupExtension
chiisa_patharray/main.rb       menu, toolbar, preferensi
chiisa_patharray/layout.rb     vektor, rotasi, stasiun, apply
chiisa_patharray/path.rb       pembacaan rantai edge -> polyline
chiisa_patharray/dialog.rb     dialog setelan (HtmlDialog)
chiisa_patharray/tool.rb       tool 2 klik + preview
chiisa_patharray/selftest.rb   Self Test (menu)
chiisa_patharray/icons/        ikon 24 & 32 px


SELF TEST
---------
Extensions > Chiisa Path Array > Self Test
Menguji matematika (stasiun, jarak, rotasi, miter) dan geometri sungguhan
(path lurus 2 edge, busur 90 derajat, titik tempel bbox). Semua geometri
uji dibuat di dalam satu group sementara (terisolasi dari geometri kamu),
lalu dihapus lagi di akhir, jadi model kembali bersih (ada 1 entri undo
tambahan yang isinya kosong).
Hasilnya juga ditulis ke %TEMP%\chiisa_patharray_selftest.log

Error runtime ditulis ke %TEMP%\chiisa_patharray_error.log
