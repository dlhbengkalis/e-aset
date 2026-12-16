// Kelola akun e-Aset. Hanya untuk Administrator aktif; setiap pengguna boleh mengganti sandinya sendiri.
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const ASAL = (Deno.env.get("EASET_ORIGINS") ?? "https://easet.dlhbengkalis.id").split(",").map((s) => s.trim());
const DOMAIN = "easet.dlhbengkalis.id";
const PERAN = ["admin", "pengguna", "penatausaha", "pengurus", "pembantu"];
const opsi = { auth: { persistSession: false, autoRefreshToken: false } };
const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, opsi);

Deno.serve(async (req) => {
  const asal = req.headers.get("origin") ?? "";
  const h = { "Access-Control-Allow-Origin": ASAL.includes(asal) ? asal : ASAL[0], "Access-Control-Allow-Headers": "authorization, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS", "Vary": "Origin", "Content-Type": "application/json" };
  const out = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: h });
  if (req.method === "OPTIONS") return new Response("ok", { headers: h });
  if (req.method !== "POST") return out({ error: "Metode tidak didukung." }, 405);
  try {
    const tok = (req.headers.get("authorization") ?? "").replace(/^Bearer /i, "");
    const { data: u, error } = await sb.auth.getUser(tok);
    if (error || !u.user) return out({ error: "Sesi berakhir. Silakan masuk lagi." }, 401);
    const { data: saya } = await sb.from("easet_pengguna").select("*").eq("id", u.user.id).maybeSingle();
    if (!saya?.aktif) return out({ error: "Akun ini tidak aktif." }, 403);
    const b = await req.json();
    const sandi = String(b.sandi ?? "");
    const catat = (aksi: string, ref: string, ket: string) => sb.from("easet_audit").insert({ oleh_id: saya.id, oleh: saya.nama, aksi, koleksi: "pengguna", ref, ket });
    const cekSandi = () => sandi.length >= 10 && sandi.length <= 72 && /[A-Za-z]/.test(sandi) && /\d/.test(sandi);
    const pesanSandi = "Kata sandi minimal 10 karakter, berisi huruf dan angka.";

    if (b.aksi === "sandi_saya") {
      if (!cekSandi()) return out({ error: pesanSandi }, 400);
      const { error: e0 } = await createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, opsi).auth.signInWithPassword({ email: u.user.email!, password: String(b.lama ?? "") });
      if (e0) return out({ error: "Kata sandi lama tidak cocok." }, 400);
      if (sandi === b.lama) return out({ error: "Kata sandi baru harus berbeda." }, 400);
      const { error: e1 } = await sb.auth.admin.updateUserById(saya.id, { password: sandi });
      if (e1) return out({ error: "Kata sandi gagal diganti." }, 400);
      await sb.from("easet_pengguna").update({ ganti_sandi: false }).eq("id", saya.id);
      await catat("Ganti kata sandi", saya.id, saya.nama);
      return out({ ok: true });
    }

    if (saya.peran !== "admin" || saya.ganti_sandi) return out({ error: "Hanya Administrator yang dapat mengelola akun." }, 403);
    const isi = { nama: String(b.nama ?? "").trim().slice(0, 120), jabatan: String(b.jabatan ?? "").trim().slice(0, 120), peran: String(b.peran ?? ""), unit: String(b.unit ?? ""), aktif: b.aktif !== false };
    if (["tambah", "ubah"].includes(b.aksi)) {
      if (!isi.nama || !PERAN.includes(isi.peran)) return out({ error: "Nama dan peran wajib diisi." }, 400);
      const { data: un } = await sb.from("easet_data").select("id").eq("koleksi", "unit").eq("id", isi.unit).maybeSingle();
      if (!un) return out({ error: "Unit tidak dikenal." }, 400);
    }
    if (b.aksi === "tambah") {
      const akun = String(b.akun ?? "").trim().toLowerCase();
      if (!/^[a-z0-9._-]{3,40}$/.test(akun)) return out({ error: "Nama akun 3 sampai 40 karakter: huruf kecil, angka, titik, atau garis." }, 400);
      if (!cekSandi()) return out({ error: pesanSandi }, 400);
      const { data: n, error: e1 } = await sb.auth.admin.createUser({ email: `${akun}@${DOMAIN}`, password: sandi, email_confirm: true });
      if (e1) return out({ error: /already/i.test(e1.message) ? "Nama akun sudah dipakai." : "Akun gagal dibuat." }, 400);
      const { error: e2 } = await sb.from("easet_pengguna").insert({ id: n.user.id, akun, ...isi, ganti_sandi: true });
      if (e2) { await sb.auth.admin.deleteUser(n.user.id); return out({ error: "Akun gagal dibuat." }, 400); }
      await catat("Tambah", n.user.id, isi.nama);
      return out({ ok: true });
    }
    const id = String(b.id ?? "");
    const { data: t } = await sb.from("easet_pengguna").select("*").eq("id", id).maybeSingle();
    if (!t) return out({ error: "Akun tidak ditemukan." }, 404);
    if (b.aksi === "ubah") {
      if (id === saya.id && (isi.peran !== "admin" || !isi.aktif)) return out({ error: "Tidak dapat menurunkan akun yang sedang dipakai." }, 400);
      const { error: e } = await sb.from("easet_pengguna").update(isi).eq("id", id);
      if (e) return out({ error: "Perubahan gagal disimpan." }, 400);
      await catat("Ubah", id, `${isi.nama}: ${isi.peran}${isi.aktif ? "" : ", nonaktif"}`);
      return out({ ok: true });
    }
    if (b.aksi === "reset") {
      if (id === saya.id) return out({ error: "Gunakan menu Ganti kata sandi untuk akun sendiri." }, 400);
      if (!cekSandi()) return out({ error: pesanSandi }, 400);
      await sb.from("easet_pengguna").update({ ganti_sandi: true }).eq("id", id);
      const { error: e } = await sb.auth.admin.updateUserById(id, { password: sandi });
      if (e) return out({ error: "Kata sandi gagal diatur ulang." }, 400);
      await catat("Atur ulang sandi", id, t.nama);
      return out({ ok: true });
    }
    return out({ error: "Perintah tidak dikenal." }, 400);
  } catch (_) {
    return out({ error: "Permintaan gagal diproses." }, 500);
  }
});
