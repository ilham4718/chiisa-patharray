# Chiisa Path Array

Array objek sepanjang edge/path - jarak dibagi rata atau jarak tetap, dengan dialog satu layar.

| Item | Isi |
| --- | --- |
| Versi | 0.2.1 |
| SketchUp | 2020 |
| Paket | `dist/chiisa_patharray_v0.2.1.rbz` |

## Fungsi

- Klik satu group/component, lalu klik satu edge sebagai path.
- Rantai edge tersambung dibaca berurutan: lurus, patah-patah, atau busur.
- Mode Bagi rata: isi jumlah objek (n).
- Mode Jarak tetap: isi jarak antar objek (mm), jumlah boleh kosong = semua yang muat.
- Sumbu maju objek X/Y/Z dan titik tempel (origin group, alas bbox, tengah bbox).
- Preview arah sebelum apply, setelan disimpan di preferensi SketchUp.

## Cara pakai

1. Extensions > Chiisa Path Array > Path Array (atau tombol toolbar).
2. Klik objek yang mau di-array.
3. Klik edge sebagai path.
4. Atur mode di dialog, lalu Apply.

## Instalasi

1. Tutup SketchUp.
2. Extension Manager > Install Extension -> pilih `dist/chiisa_patharray_v0.2.1.rbz`.
3. Atau salin manual: `chiisa_patharray.rb` dan folder `chiisa_patharray/` ke `%APPDATA%\SketchUp\SketchUp 20XX\SketchUp\Plugins\`.

## Struktur

```text
chiisa_patharray.rb           # loader extension
chiisa_patharray/          # modul plugin + ikon
_test/                     # uji headless (tanpa SketchUp)
dist/                      # riwayat rbz
```

## Catatan

- Berisi 107 self-test (`_test/`) yang jalan tanpa SketchUp.
- Objek wajib group/component; geometri lepas ditolak.

## Lisensi

MIT, lihat [LICENSE](LICENSE). Bebas dipakai, diubah, dan dibagikan asal atribusi dipertahankan.

Plugin ini tidak resmi dan tidak berafiliasi dengan Trimble Inc. atau SketchUp. Merek dan data katalog yang disebut adalah milik pemiliknya masing-masing.
