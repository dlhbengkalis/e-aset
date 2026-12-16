'use strict';
/* Penghubung e-Aset ke Supabase, tanpa pustaka tambahan. Hak akses dijaga oleh basis data. */
window.SRV = (() => {
  const C = window.EASET_CONFIG || {}; if (!C.url) return null;
  const B = C.url.replace(/\/+$/, ''), KEY = 'easet_sesi', DOMAIN = 'easet.dlhbengkalis.id', V = new Map();
  let s = null, rf = null, akhir = '', aud = 0;
  const baca = () => { try { return JSON.parse(localStorage.getItem(KEY) || 'null'); } catch (e) { return null; } };
  const simpanS = x => { s = x; try { x ? localStorage.setItem(KEY, JSON.stringify(x)) : localStorage.removeItem(KEY); } catch (e) {} };
  const sub = x => { try { return JSON.parse(atob(x.a.split('.')[1].replace(/-/g, '+').replace(/_/g, '/'))).sub; } catch (e) { return null; } };
  // Akun berganti di tab lain: muat ulang agar data akun lama tidak tertinggal di layar.
  addEventListener('storage', e => { if (e.key !== KEY) return; const b = baca(); if (sub(b) !== sub(s)) location.reload(); else s = b; });
  const E = (pesan, code) => Object.assign(new Error(pesan), { code });
  async function http(url, o = {}) {
    const c = new AbortController(), t = setTimeout(() => c.abort(), 45000);
    try { return await fetch(B + url, { ...o, signal: c.signal }); } catch (e) { throw E('Koneksi ke server gagal. Periksa jaringan lalu coba lagi.', 'NET'); } finally { clearTimeout(t); }
  }
  const pakai = j => simpanS({ a: j.access_token, r: j.refresh_token, x: Date.now() / 1000 + (j.expires_in || 3600) });
  async function token() {
    s = s || baca(); if (!s) throw E('Silakan masuk.', 'AUTH');
    if (s.x - 60 > Date.now() / 1000) return s.a;
    return (rf ??= (async () => {
      const baru = baca(); if (baru && baru.x - 60 > Date.now() / 1000) { s = baru; return; }
      const r = await http('/auth/v1/token?grant_type=refresh_token', { method: 'POST', headers: { apikey: C.kunci, 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: s.r }) });
      if (r.ok) pakai(await r.json()); else if (r.status === 400 || r.status === 401 || r.status === 403) { simpanS(null); throw E('Sesi berakhir. Silakan masuk lagi.', 'AUTH'); } else throw E('Server sedang sibuk. Coba lagi.', 'NET');
    })().finally(() => { rf = null; })).then(() => s.a);
  }
  async function api(url, o = {}) {
    const a = await token(), r = await http(url, { ...o, headers: { apikey: C.kunci, Authorization: 'Bearer ' + a, ...(o.body && !(o.body instanceof Blob) ? { 'Content-Type': 'application/json' } : {}), ...o.headers } });
    if (r.ok) return r;
    const j = await r.json().catch(() => ({}));
    if (r.status === 401) { simpanS(null); throw E('Sesi berakhir. Silakan masuk lagi.', 'AUTH'); }
    const m = j.error && typeof j.error === 'string' ? j.error : j.code === 'P0001' ? j.message : j.code === '23505' ? 'Nomor atau register sudah dipakai data lain.' : j.code === '42501' ? 'Akun ini tidak berwenang melakukan perubahan tersebut.' : r.status === 413 ? 'Berkas terlalu besar.' : 'Permintaan ditolak server (' + r.status + ').';
    throw E(m, j.code || 'SRV');
  }
  const semua = async (tbl, q, urut) => { const L = []; for (let i = 0; ; i += 1000) { const d = await (await api(`/rest/v1/${tbl}?${q}&order=${urut}&limit=1000&offset=${i}`)).json(); L.push(...d); if (d.length < 1000) return L; } };
  const catat = r => { V.set(r.koleksi + '/' + r.id, r.versi); if (r.diubah > akhir) akhir = r.diubah; return { ...r.data, id: r.id }; };
  const mundur = t => new Date(new Date(t).getTime() - 5000).toISOString(); // tumpang tindih kecil untuk transaksi yang selesai belakangan
  const A = r => { if (r.id > aud) aud = r.id; return { id: String(r.id), waktu: r.waktu, oleh: r.oleh, aksi: r.aksi, koleksi: r.koleksi, ref: r.ref, ket: r.ket }; };
  const KOL = 'koleksi,id,data,versi,diubah';
  return {
    adaSesi: () => !!(s || baca()),
    async masuk(akun, sandi) {
      const r = await http('/auth/v1/token?grant_type=password', { method: 'POST', headers: { apikey: C.kunci, 'Content-Type': 'application/json' }, body: JSON.stringify({ email: akun.trim().toLowerCase() + '@' + DOMAIN, password: sandi }) });
      if (r.status === 429) throw E('Terlalu banyak percobaan. Tunggu beberapa menit.', 'LIMIT');
      if (!r.ok) throw E(r.status < 500 ? 'Nama akun atau kata sandi salah.' : 'Server sedang sibuk. Coba lagi.', 'LOGIN');
      pakai(await r.json());
    },
    async keluar() { const a = (s || baca())?.a; simpanS(null); V.clear(); akhir = ''; aud = 0; if (a) try { await http('/auth/v1/logout?scope=local', { method: 'POST', headers: { apikey: C.kunci, Authorization: 'Bearer ' + a } }); } catch (e) {} },
    async saya() { await token(); const id = sub(s); return (await (await api('/rest/v1/easet_pengguna?select=*&id=eq.' + id)).json())[0]; },
    pengguna: () => semua('easet_pengguna', 'select=*', 'nama'),
    async muat() { V.clear(); akhir = ''; aud = 0; const [d, a] = await Promise.all([semua('easet_data', 'select=' + KOL, 'koleksi,id'), api('/rest/v1/easet_audit?select=*&order=id.desc&limit=1000').then(r => r.json())]); return { data: d.map(r => [r.koleksi, catat(r)]), audit: a.map(A) }; },
    async segar() {
      const [d, a] = await Promise.all([akhir ? semua('easet_data', `select=${KOL}&diubah=gt.${encodeURIComponent(mundur(akhir))}`, 'koleksi,id') : [], semua('easet_audit', 'select=*&id=gt.' + aud, 'id')]);
      const baru = d.filter(r => V.get(r.koleksi + '/' + r.id) !== r.versi);
      return { data: baru.map(r => [r.koleksi, catat(r)]), audit: a.map(A), hapus: a.filter(r => r.aksi === 'Hapus').map(r => { V.delete(r.koleksi + '/' + r.ref); return [r.koleksi, r.ref]; }) };
    },
    async simpan(c, o) {
      const k = c + '/' + o.id, v = V.get(k), H = { Prefer: 'return=representation' };
      const r = v ? await api(`/rest/v1/easet_data?koleksi=eq.${c}&id=eq.${encodeURIComponent(o.id)}&versi=eq.${v}&select=${KOL}`, { method: 'PATCH', headers: H, body: JSON.stringify({ data: o }) })
        : await api('/rest/v1/easet_data?select=' + KOL, { method: 'POST', headers: H, body: JSON.stringify({ koleksi: c, id: o.id, data: o }) });
      const d = await r.json(); if (!d.length) throw E('Data ini baru saja diubah orang lain atau di luar kewenangan Anda. Versi terbaru dimuat, silakan ulangi.', 'VERSI');
      return catat(d[0]);
    },
    async hapus(c, id) { const d = await (await api(`/rest/v1/easet_data?koleksi=eq.${c}&id=eq.${encodeURIComponent(id)}&select=id`, { method: 'DELETE', headers: { Prefer: 'return=representation' } })).json(); if (!d.length) throw E('Akun ini tidak berwenang menghapus data tersebut.', '42501'); V.delete(c + '/' + id); },
    akun: async b => (await api('/functions/v1/easet-akun', { method: 'POST', body: JSON.stringify(b) })).json(),
    async unggah(aset, f) { const ext = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'application/pdf': 'pdf' }[f.type]; if (!ext) throw E('Gunakan JPG, PNG, WEBP, atau PDF.'); if (f.size > 10485760) throw E('Berkas melebihi 10 MB.'); const p = `aset/${aset}/${crypto.randomUUID()}.${ext}`; await api('/storage/v1/object/easet/' + p, { method: 'POST', headers: { 'Content-Type': f.type }, body: f }); return { id: p, contentType: f.type }; },
    async url(p) { const j = await (await api('/storage/v1/object/sign/easet/' + p, { method: 'POST', body: JSON.stringify({ expiresIn: 3600 }) })).json(); return B + '/storage/v1' + j.signedURL; },
    hapusBerkas: p => api('/storage/v1/object/easet/' + p, { method: 'DELETE' })
  };
})();
