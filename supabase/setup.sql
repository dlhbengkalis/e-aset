-- e-Aset DLH Kabupaten Bengkalis: basis data, hak akses, dan alur persetujuan.
-- Aman dijalankan ulang. Semua objek memakai awalan easet_ atau skema easet_priv.
create schema if not exists easet_priv;
revoke all on schema easet_priv from public;
grant usage on schema easet_priv to authenticated;

create table if not exists public.easet_pengguna (
  id uuid primary key references auth.users(id) on delete cascade,
  akun text not null unique check (akun ~ '^[a-z0-9._-]{3,40}$'),
  nama text not null check (length(nama) between 1 and 120),
  jabatan text not null default '',
  peran text not null check (peran in ('admin','pengguna','penatausaha','pengurus','pembantu')),
  unit text not null default '',
  aktif boolean not null default true,
  ganti_sandi boolean not null default true,
  dibuat timestamptz not null default now()
);

-- Satu baris per catatan. Isi formulir disimpan di data, kolom kunci diturunkan oleh trigger.
create table if not exists public.easet_data (
  koleksi text not null check (koleksi in ('unit','kategori','pengaturan','aset','rkbmd','pengadaan','tiket','kegiatan','periksa','rawat','polis','klaim','evaluasi','wasdal','idle')),
  id text not null check (id ~ '^[A-Za-z0-9_-]{1,80}$'),
  data jsonb not null check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 200000),
  unit text not null default '',
  versi integer not null default 1,
  diubah timestamptz not null default now(),
  diubah_oleh uuid,
  primary key (koleksi, id)
);
create index if not exists easet_data_unit_idx on public.easet_data (unit);
create index if not exists easet_data_diubah_idx on public.easet_data (diubah);
create index if not exists easet_data_aset_idx on public.easet_data ((data->>'aset')) where data ? 'aset';
create unique index if not exists easet_data_reg_uq on public.easet_data ((data->>'reg')) where koleksi = 'aset';
create unique index if not exists easet_data_no_uq on public.easet_data (koleksi, (data->>'no')) where koleksi in ('tiket','rkbmd','pengadaan','wasdal','klaim');

create table if not exists public.easet_audit (
  id bigint generated always as identity primary key,
  waktu timestamptz not null default clock_timestamp(),
  oleh_id uuid, oleh text not null default '',
  aksi text not null, koleksi text not null, ref text not null,
  unit text not null default '', ket text not null default ''
);
create index if not exists easet_audit_ref_idx on public.easet_audit (ref);
create index if not exists easet_audit_waktu_idx on public.easet_audit (waktu);

-- Peran dan unit pemanggil. Akun nonaktif atau yang belum mengganti sandi awal tidak punya peran.
create or replace function easet_priv.peran() returns text language sql stable security definer set search_path = '' as $$
  select p.peran from public.easet_pengguna p where p.id = (select auth.uid()) and p.aktif and not p.ganti_sandi $$;
create or replace function easet_priv.unit_saya() returns text language sql stable security definer set search_path = '' as $$
  select p.unit from public.easet_pengguna p where p.id = (select auth.uid()) and p.aktif $$;
create or replace function easet_priv.nama_saya() returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select p.nama from public.easet_pengguna p where p.id = (select auth.uid())), 'Sistem') $$;

create or replace function easet_priv.boleh_tulis(k text, u text) returns boolean language sql stable security definer set search_path = '' as $$
  select case easet_priv.peran()
    when 'admin' then true
    when 'pengurus' then k not in ('unit','kategori','pengaturan')
    when 'pembantu' then k in ('aset','rkbmd','pengadaan','tiket','kegiatan','periksa','rawat','polis','klaim','idle') and u <> '' and u = easet_priv.unit_saya()
    when 'penatausaha' then k in ('tiket','rkbmd','evaluasi','wasdal')
    when 'pengguna' then k in ('tiket','rkbmd')
    else false end $$;

-- Unit pemilik catatan: dari isian sendiri, atau dari aset, polis, dan kegiatan induknya.
create or replace function easet_priv.unit_catatan(k text, d jsonb) returns text language plpgsql stable security definer set search_path = '' as $$
declare u text;
begin
  if k in ('unit','kategori','pengaturan') then return ''; end if;
  if k = 'klaim' then
    select t.unit into u from public.easet_data t where t.koleksi = 'polis' and t.id = d->>'polis';
  elsif k = 'periksa' then
    select t.unit into u from public.easet_data t where t.koleksi = 'kegiatan' and t.id = d->>'kegiatan';
  elsif k in ('tiket','rawat','polis','idle') then
    select t.unit into u from public.easet_data t where t.koleksi = 'aset' and t.id = d->>'aset';
  else u := d->>'unit'; end if;
  if coalesce(u,'') = '' then raise exception 'Unit atau data induk catatan ini tidak ditemukan.' using errcode = 'P0001'; end if;
  return u;
end $$;

-- Nomor register, NUP, dan nomor permohonan dibuat di server agar tidak ganda.
create or replace function easet_priv.beri_nomor(k text, d jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare th text; pre text; n int;
begin
  if k = 'aset' then
    perform pg_advisory_xact_lock(hashtext('easet_aset'));
    if coalesce(d->>'reg','') = '' then
      select coalesce(max(substring(t.data->>'reg' from '^DLH-\d{4}-(\d{1,8})$')::int),0)+1 into n from public.easet_data t where t.koleksi='aset';
      d := d || jsonb_build_object('reg', 'DLH-' || coalesce(nullif(left(d->>'tglPerolehan',4),''),'0000') || '-' || lpad(n::text, greatest(5,length(n::text)), '0'));
    end if;
    select coalesce(max((t.data->>'nup')::int),0)+1 into n from public.easet_data t join public.easet_data kt on kt.koleksi='kategori' and kt.id=t.data->>'kategori'
      where t.koleksi='aset' and kt.data->>'kode' = (select x.data->>'kode' from public.easet_data x where x.koleksi='kategori' and x.id=d->>'kategori');
    return d || jsonb_build_object('nup', n);
  end if;
  pre := case k when 'tiket' then 'TKT' when 'rkbmd' then 'RKBMD' when 'pengadaan' then 'PBJ' when 'wasdal' then 'WSD' when 'klaim' then 'KLM' end;
  if pre is null then return d; end if;
  th := case when k='rkbmd' and d->>'tahun' ~ '^\d{4}$' then d->>'tahun' else to_char(now() at time zone 'Asia/Jakarta','YYYY') end;
  perform pg_advisory_xact_lock(hashtext('easet_' || k));
  select coalesce(max(split_part(t.data->>'no','/',3)::int),0)+1 into n from public.easet_data t where t.koleksi=k and t.data->>'no' ~ ('^' || pre || '/' || th || '/\d{1,8}$');
  return d || jsonb_build_object('no', pre || '/' || th || '/' || lpad(n::text, greatest(3,length(n::text)), '0'));
end $$;

create or replace function easet_priv.sebelum_simpan() returns trigger language plpgsql security definer set search_path = '' as $$
declare p text := easet_priv.peran(); s0 text; s1 text; ok boolean; cat text; alur boolean := new.koleksi in ('tiket','rkbmd'); sistem boolean := (select auth.uid()) is null; dalam boolean := pg_trigger_depth() > 1; r record;
begin
  new.data := new.data || jsonb_build_object('id', new.id);
  new.unit := easet_priv.unit_catatan(new.koleksi, new.data);
  if new.koleksi = 'tiket' then new.data := new.data || jsonb_build_object('unit', new.unit); end if;
  new.diubah := clock_timestamp(); new.diubah_oleh := (select auth.uid());
  if tg_op = 'UPDATE' then
    if new.koleksi <> old.koleksi or new.id <> old.id then raise exception 'Kunci catatan tidak dapat diubah.'; end if;
    new.versi := old.versi + 1;
  else new.versi := 1; end if;
  if sistem or dalam then return new; end if;
  if tg_op = 'INSERT' then new.data := easet_priv.beri_nomor(new.koleksi, new.data);
  elsif old.data ? 'no' and new.koleksi <> 'polis' then new.data := new.data || jsonb_build_object('no', old.data->'no'); end if;

  if new.koleksi = 'aset' then
    if coalesce(new.data->>'nama','') = '' or coalesce(new.data->>'reg','') = '' then raise exception 'Nama dan nomor register aset wajib diisi.'; end if;
    if jsonb_typeof(new.data->'nilai') is distinct from 'number' or (new.data->>'nilai')::numeric < 0 then raise exception 'Nilai perolehan tidak sah.'; end if;
    if not exists (select 1 from public.easet_data t where t.koleksi='kategori' and t.id = new.data->>'kategori') then raise exception 'Kategori aset tidak dikenal.'; end if;
    if tg_op = 'UPDATE' and p <> 'admin' and new.data->>'status' is distinct from old.data->>'status'
       and (new.data->>'status' in ('Dihapus','Dipindahtangankan') or old.data->>'status' in ('Dihapus','Dipindahtangankan')) then
      raise exception 'Status Dihapus dan Dipindahtangankan hanya berubah melalui tiket pengelolaan yang selesai.'; end if;
    if tg_op = 'UPDATE' and p = 'pembantu' and new.unit <> old.unit then raise exception 'Pemindahan unit dilakukan oleh Pengurus Barang.'; end if;
  elsif new.koleksi = 'evaluasi' and p <> 'admin' and tg_op = 'UPDATE' and old.data->>'status' = 'Final' then
    raise exception 'Evaluasi yang sudah final hanya dapat diubah Administrator.';
  elsif new.koleksi = 'periksa' and not exists (select 1 from public.easet_data t where t.koleksi='kegiatan' and t.id=new.data->>'kegiatan' and t.data->>'status'='Pelaksanaan')
    and not (tg_op='UPDATE' and (new.data - 'terap') = (old.data - 'terap')) then
    raise exception 'Pemeriksaan hanya dapat diisi saat kegiatan berstatus Pelaksanaan.';
  end if;

  if alur then
    s1 := new.data->>'status';
    if tg_op = 'INSERT' then
      if p not in ('admin','pengurus','pembantu') then raise exception 'Peran ini tidak dapat membuat permohonan.'; end if;
      if s1 is distinct from 'Draft' then raise exception 'Permohonan baru harus berstatus Draft.'; end if;
      if new.koleksi = 'tiket' then
        if exists (select 1 from public.easet_data t where t.koleksi='tiket' and t.data->>'aset'=new.data->>'aset' and t.data->>'status' not in ('Selesai','Ditolak')) then raise exception 'Aset ini masih punya tiket berjalan.'; end if;
        new.data := new.data || jsonb_build_object('pemohon', easet_priv.nama_saya());
      end if;
      new.data := new.data || jsonb_build_object('riwayat', jsonb_build_array(jsonb_build_object('status','Draft','oleh',easet_priv.nama_saya(),'tgl',to_char(now() at time zone 'Asia/Jakarta','YYYY-MM-DD'),'catatan','Permohonan dibuat')));
    else
      s0 := old.data->>'status';
      if s1 is not distinct from s0 then
        if s0 not in ('Draft','Revisi','Ditolak') or p not in ('admin','pengurus','pembantu') then raise exception 'Permohonan berstatus % tidak dapat diubah.', s0; end if;
        new.data := new.data || jsonb_build_object('riwayat', old.data->'riwayat') || case when old.data ? 'pemohon' then jsonb_build_object('pemohon', old.data->'pemohon') else '{}'::jsonb end;
      else
        ok := case
          when s1 = 'Diajukan' and (s0 = 'Draft' or (new.koleksi='tiket' and s0='Ditolak') or (new.koleksi='rkbmd' and s0='Revisi')) then p in ('admin','pengurus','pembantu')
          when s0 = 'Diajukan' and s1 in ('Diverifikasi', case new.koleksi when 'tiket' then 'Draft' else 'Revisi' end) then p in ('admin','penatausaha')
          when s0 = 'Diverifikasi' and s1 in ('Disetujui','Ditolak') then p in ('admin','pengguna')
          when new.koleksi='tiket' and s0 = 'Disetujui' and s1 = 'Selesai' then p in ('admin','pengurus','pembantu')
          else false end;
        if not ok then raise exception 'Peran ini tidak dapat mengubah status % menjadi %.', s0, s1; end if;
        cat := left(coalesce(new.data->'riwayat'->-1->>'catatan',''), 500);
        if s1 in ('Ditolak','Revisi','Draft','Selesai') and btrim(cat) = '' then raise exception 'Alasan atau nomor dokumen wajib diisi.'; end if;
        -- Saat status berubah, isi permohonan dikunci; hanya status, riwayat, dan nomor SK yang bergerak.
        new.data := old.data || jsonb_build_object('status', s1, 'ubah', to_char(now() at time zone 'Asia/Jakarta','YYYY-MM-DD'),
          'riwayat', coalesce(old.data->'riwayat','[]'::jsonb) || jsonb_build_array(jsonb_build_object('status',s1,'oleh',easet_priv.nama_saya(),'tgl',to_char(now() at time zone 'Asia/Jakarta','YYYY-MM-DD'),'catatan',cat)));
        if s1 = 'Selesai' then new.data := new.data || jsonb_build_object('sk', cat); end if;
        new.unit := old.unit;
      end if;
    end if;
  end if;
  return new;
end $$;

create or replace function easet_priv.sesudah_simpan() returns trigger language plpgsql security definer set search_path = '' as $$
declare d jsonb := case when tg_op='DELETE' then old.data else new.data end; k text := case when tg_op='DELETE' then old.koleksi else new.koleksi end; i text := case when tg_op='DELETE' then old.id else new.id end; u text := case when tg_op='DELETE' then old.unit else new.unit end; a text; st text; lbl text;
begin
  if (select auth.uid()) is null then return null; end if;
  lbl := left(coalesce(nullif(d->>'no',''),'') || case when coalesce(d->>'no','')<>'' then ' · ' else '' end || coalesce(nullif(d->>'judul',''),nullif(d->>'nama',''),nullif(d->>'uraian',''),nullif(d->>'rencana',''),i),300);
  a := case tg_op when 'INSERT' then 'Tambah' when 'DELETE' then 'Hapus' else 'Ubah' end;
  if tg_op='UPDATE' and new.data->>'status' is distinct from old.data->>'status' then a := 'Ubah status'; lbl := lbl || ': ' || coalesce(old.data->>'status','-') || ' menjadi ' || coalesce(new.data->>'status','-'); end if;
  insert into public.easet_audit(oleh_id,oleh,aksi,koleksi,ref,unit,ket) values ((select auth.uid()),easet_priv.nama_saya(),a,k,i,u,lbl);
  if k='tiket' and tg_op='UPDATE' and new.data->>'status'='Selesai' and old.data->>'status' is distinct from 'Selesai' then
    st := case new.data->>'jenis' when 'Pemanfaatan' then 'Dimanfaatkan' when 'Pemindahtanganan' then 'Dipindahtangankan' when 'Pemusnahan' then 'Dihapus' when 'Penghapusan' then 'Dihapus' else 'Digunakan' end;
    update public.easet_data t set data = t.data || jsonb_build_object('status',st) where t.koleksi='aset' and t.id=new.data->>'aset' and t.data->>'status' is distinct from st;
    update public.easet_data t set data = t.data || jsonb_build_object('status','Ditindaklanjuti') where t.koleksi='idle' and t.data->>'aset'=new.data->>'aset' and t.data->>'status'<>'Ditindaklanjuti';
  end if;
  return null;
end $$;

create or replace function easet_priv.sebelum_hapus() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null or pg_trigger_depth() > 1 then return old; end if;
  if old.koleksi = 'pengaturan' then raise exception 'Pengaturan tidak dapat dihapus.'; end if;
  if old.koleksi in ('tiket','rkbmd') and old.data->>'status' not in ('Draft','Revisi','Ditolak') then raise exception 'Permohonan berstatus % tidak dapat dihapus.', old.data->>'status'; end if;
  if old.koleksi = 'evaluasi' and old.data->>'status'='Final' and easet_priv.peran()<>'admin' then raise exception 'Evaluasi final tidak dapat dihapus.'; end if;
  if old.koleksi = 'aset' and exists (select 1 from public.easet_data t where t.data->>'aset'=old.id) then raise exception 'Aset punya riwayat. Gunakan tiket Penghapusan.'; end if;
  if old.koleksi = 'polis' and exists (select 1 from public.easet_data t where t.koleksi='klaim' and t.data->>'polis'=old.id) then raise exception 'Polis masih punya klaim.'; end if;
  if old.koleksi = 'unit' and (exists (select 1 from public.easet_data t where t.unit=old.id) or exists (select 1 from public.easet_pengguna p where p.unit=old.id)) then raise exception 'Unit masih dipakai.'; end if;
  if old.koleksi = 'kategori' and exists (select 1 from public.easet_data t where t.koleksi='aset' and t.data->>'kategori'=old.id) then raise exception 'Kategori masih dipakai.'; end if;
  if old.koleksi = 'kegiatan' then delete from public.easet_data t where t.koleksi='periksa' and t.data->>'kegiatan'=old.id; end if;
  return old;
end $$;

drop trigger if exists easet_sebelum_simpan on public.easet_data;
create trigger easet_sebelum_simpan before insert or update on public.easet_data for each row execute function easet_priv.sebelum_simpan();
drop trigger if exists easet_sesudah_simpan on public.easet_data;
create trigger easet_sesudah_simpan after insert or update or delete on public.easet_data for each row execute function easet_priv.sesudah_simpan();
drop trigger if exists easet_sebelum_hapus on public.easet_data;
create trigger easet_sebelum_hapus before delete on public.easet_data for each row execute function easet_priv.sebelum_hapus();

-- Hak akses baris
alter table public.easet_pengguna enable row level security;
alter table public.easet_data enable row level security;
alter table public.easet_audit enable row level security;
revoke all on public.easet_pengguna, public.easet_data, public.easet_audit from anon, authenticated;
grant select on public.easet_pengguna, public.easet_audit to authenticated;
grant select, insert, delete on public.easet_data to authenticated;
grant update (data) on public.easet_data to authenticated;
grant all on public.easet_pengguna, public.easet_data, public.easet_audit to service_role;

drop policy if exists easet_pengguna_baca on public.easet_pengguna;
create policy easet_pengguna_baca on public.easet_pengguna for select to authenticated
  using (id = (select auth.uid()) or (select easet_priv.peran()) = 'admin');
drop policy if exists easet_data_baca on public.easet_data;
create policy easet_data_baca on public.easet_data for select to authenticated
  using ((select easet_priv.peran()) in ('admin','pengguna','penatausaha','pengurus')
      or ((select easet_priv.peran()) = 'pembantu' and (unit = '' or unit = (select easet_priv.unit_saya()))));
drop policy if exists easet_data_tambah on public.easet_data;
create policy easet_data_tambah on public.easet_data for insert to authenticated with check (easet_priv.boleh_tulis(koleksi, unit));
drop policy if exists easet_data_ubah on public.easet_data;
create policy easet_data_ubah on public.easet_data for update to authenticated
  using (easet_priv.boleh_tulis(koleksi, unit)) with check (easet_priv.boleh_tulis(koleksi, unit));
drop policy if exists easet_data_hapus on public.easet_data;
create policy easet_data_hapus on public.easet_data for delete to authenticated
  using (easet_priv.boleh_tulis(koleksi, unit) and ((select easet_priv.peran()) in ('admin','pengurus','pembantu') or koleksi in ('wasdal','evaluasi')));
drop policy if exists easet_audit_baca on public.easet_audit;
create policy easet_audit_baca on public.easet_audit for select to authenticated
  using ((select easet_priv.peran()) in ('admin','pengguna','penatausaha','pengurus')
      or ((select easet_priv.peran()) = 'pembantu' and (unit = '' or unit = (select easet_priv.unit_saya()))));

revoke execute on all functions in schema easet_priv from public, anon, authenticated;
grant execute on function easet_priv.peran(), easet_priv.unit_saya(), easet_priv.boleh_tulis(text,text) to authenticated;

-- Berkas foto dan dokumen: aset/<id aset>/<nama berkas>, bucket privat.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('easet','easet',false,10485760,array['image/jpeg','image/png','image/webp','application/pdf']) on conflict (id) do nothing;
create or replace function easet_priv.berkas(nama text, tulis boolean) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.easet_data t where t.koleksi='aset' and t.id = split_part(nama,'/',2) and split_part(nama,'/',1)='aset'
    and case when tulis then easet_priv.boleh_tulis('aset', t.unit) else easet_priv.peran() is not null and (easet_priv.peran() <> 'pembantu' or t.unit = easet_priv.unit_saya()) end) $$;
revoke execute on function easet_priv.berkas(text,boolean) from public, anon;
grant execute on function easet_priv.berkas(text,boolean) to authenticated;
drop policy if exists easet_berkas_baca on storage.objects;
create policy easet_berkas_baca on storage.objects for select to authenticated using (bucket_id = 'easet' and easet_priv.berkas(name, false));
drop policy if exists easet_berkas_tambah on storage.objects;
create policy easet_berkas_tambah on storage.objects for insert to authenticated with check (bucket_id = 'easet' and easet_priv.berkas(name, true));
drop policy if exists easet_berkas_hapus on storage.objects;
create policy easet_berkas_hapus on storage.objects for delete to authenticated using (bucket_id = 'easet' and easet_priv.berkas(name, true));
