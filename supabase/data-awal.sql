-- Data induk awal: unit kerja, kategori, pengaturan. Jalankan sekali sesudah setup.sql.
-- Periksa daftar UPT, masa manfaat, dan kode barang sebelum dipakai resmi.
insert into public.easet_data(koleksi,id,data) values
  ('unit','sek','{"id": "sek", "nama": "Sekretariat", "singkat": "Sekretariat", "lokasi": "Kantor DLH", "urut": 1}'),
  ('unit','tl','{"id": "tl", "nama": "Bidang Tata Lingkungan", "singkat": "Tata Lingkungan", "lokasi": "Kantor DLH", "urut": 2}'),
  ('unit','psl','{"id": "psl", "nama": "Bidang Pengelolaan Sampah dan Limbah B3", "singkat": "Sampah & LB3", "lokasi": "Kantor DLH", "urut": 3}'),
  ('unit','ppkl','{"id": "ppkl", "nama": "Bidang Pengendalian Pencemaran dan Kerusakan Lingkungan", "singkat": "Pengendalian Pencemaran", "lokasi": "Kantor DLH", "urut": 4}'),
  ('unit','ppk','{"id": "ppk", "nama": "Bidang Penaatan dan Peningkatan Kapasitas Lingkungan Hidup", "singkat": "Penaatan & Kapasitas", "lokasi": "Kantor DLH", "urut": 5}'),
  ('unit','uptm','{"id": "uptm", "nama": "UPT Pengelolaan Sampah Kecamatan Mandau", "singkat": "UPT Sampah Mandau", "lokasi": "Kecamatan Mandau", "urut": 6}')
on conflict do nothing;
insert into public.easet_data(koleksi,id,data) values
  ('kategori','tanah','{"id": "tanah", "kode": "1.3.1.01", "nama": "Tanah", "kib": "A", "umur": 0, "kendaraan": false}'),
  ('kategori','berat','{"id": "berat", "kode": "1.3.2.01", "nama": "Alat Besar", "kib": "B", "umur": 10, "kendaraan": true}'),
  ('kategori','angkut','{"id": "angkut", "kode": "1.3.2.02", "nama": "Kendaraan Operasional Sampah", "kib": "B", "umur": 7, "kendaraan": true}'),
  ('kategori','roda4','{"id": "roda4", "kode": "1.3.2.02", "nama": "Kendaraan Dinas Roda Empat", "kib": "B", "umur": 7, "kendaraan": true}'),
  ('kategori','roda2','{"id": "roda2", "kode": "1.3.2.02", "nama": "Kendaraan Roda Dua dan Roda Tiga", "kib": "B", "umur": 7, "kendaraan": true}'),
  ('kategori','bengkel','{"id": "bengkel", "kode": "1.3.2.03", "nama": "Alat Bengkel dan Alat Ukur", "kib": "B", "umur": 5, "kendaraan": false}'),
  ('kategori','tani','{"id": "tani", "kode": "1.3.2.04", "nama": "Alat Pertanian dan Pertamanan", "kib": "B", "umur": 4, "kendaraan": false}'),
  ('kategori','kantor','{"id": "kantor", "kode": "1.3.2.05", "nama": "Alat Kantor dan Rumah Tangga", "kib": "B", "umur": 5, "kendaraan": false}'),
  ('kategori','studio','{"id": "studio", "kode": "1.3.2.06", "nama": "Alat Studio dan Komunikasi", "kib": "B", "umur": 5, "kendaraan": false}'),
  ('kategori','lab','{"id": "lab", "kode": "1.3.2.08", "nama": "Alat Laboratorium Lingkungan", "kib": "B", "umur": 8, "kendaraan": false}'),
  ('kategori','komputer','{"id": "komputer", "kode": "1.3.2.10", "nama": "Komputer dan Perangkat", "kib": "B", "umur": 4, "kendaraan": false}'),
  ('kategori','gedung','{"id": "gedung", "kode": "1.3.3.01", "nama": "Bangunan Gedung", "kib": "C", "umur": 50, "kendaraan": false}'),
  ('kategori','jalan','{"id": "jalan", "kode": "1.3.4.01", "nama": "Jalan dan Jembatan", "kib": "D", "umur": 10, "kendaraan": false}'),
  ('kategori','air','{"id": "air", "kode": "1.3.4.02", "nama": "Bangunan Air dan Drainase", "kib": "D", "umur": 40, "kendaraan": false}'),
  ('kategori','instalasi','{"id": "instalasi", "kode": "1.3.4.03", "nama": "Instalasi Pengolahan", "kib": "D", "umur": 30, "kendaraan": false}'),
  ('kategori','jaringan','{"id": "jaringan", "kode": "1.3.4.04", "nama": "Jaringan", "kib": "D", "umur": 30, "kendaraan": false}'),
  ('kategori','lain','{"id": "lain", "kode": "1.3.5.01", "nama": "Aset Tetap Lainnya", "kib": "E", "umur": 0, "kendaraan": false}'),
  ('kategori','kdp','{"id": "kdp", "kode": "1.3.6.01", "nama": "Konstruksi Dalam Pengerjaan", "kib": "F", "umur": 0, "kendaraan": false}')
on conflict do nothing;
insert into public.easet_data(koleksi,id,data) values
  ('pengaturan','umum','{"id": "umum", "contoh": false, "tahun": 2026, "kadisNama": "", "kadisNip": "", "pengurusNama": "", "pengurusNip": "", "ingatHari": 30}')
on conflict do nothing;
