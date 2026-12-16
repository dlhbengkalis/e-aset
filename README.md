# e-Aset DLH Kabupaten Bengkalis

Pengelolaan barang milik daerah: master aset (KIB A sampai F), RKBMD dan pengadaan, tiket pengelolaan, inventarisasi, armada dan pemeliharaan, asuransi, evaluasi, wasdal, aset idle, serta laporan Excel dan PDF.

- `web/` tampilan statis tanpa proses build. Bila `web/config.js` kosong, aplikasi berjalan sebagai demo dengan data contoh.
- `supabase/setup.sql` tabel, hak akses per peran (RLS), penomoran, dan alur persetujuan. Aman dijalankan ulang.
- `supabase/data-awal.sql` unit kerja, kategori, dan pengaturan awal.
- `supabase/functions/easet-akun/` fungsi pembuatan akun dan penggantian kata sandi.
- `test/` uji lokal dengan PostgreSQL 16.

e-Aset memakai proyek Supabase sendiri, terpisah dari e-Outsourcing dan e-Retribusi.

## Pemasangan

1. SQL Editor Supabase: jalankan `setup.sql`, lalu `data-awal.sql`.
2. Authentication: matikan pendaftaran mandiri (Allow new users to sign up).
3. Pasang fungsi `easet-akun` dengan verifikasi JWT aktif. Isi secret `EASET_ORIGINS` dengan alamat web aplikasi.
4. Buat administrator pertama di Authentication > Users > Add user: email `admin@easet.dlhbengkalis.id`, kata sandi awal bebas, centang Auto Confirm. Lalu jalankan:
   ```sql
   insert into public.easet_pengguna (id, akun, nama, jabatan, peran, unit)
   select id, 'admin', 'Administrator e-Aset', 'Pengelola aplikasi', 'admin', 'sek'
   from auth.users where email = 'admin@easet.dlhbengkalis.id';
   ```
   Saat masuk pertama kali, kata sandi wajib diganti. Nama akun untuk masuk: `admin`.
5. Isi `web/config.js` dengan URL proyek dan kunci publishable, lalu unggah isi `web/` ke hosting.

Jangan pernah menyimpan kunci `service_role`, kata sandi, atau data aset sungguhan di repo ini.
