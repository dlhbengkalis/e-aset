import subprocess,threading,http.server,json,sys,os
sys.path.insert(0,os.path.dirname(__file__));import server_tiruan as S
from playwright.sync_api import sync_playwright
P=["psql","-h","/tmp","-p","5544","-U","postgres","-q","-v","ON_ERROR_STOP=1"];d=os.path.dirname(os.path.abspath(__file__))
subprocess.run(P+["-c","drop database if exists e2e","-c","create database e2e"],check=True,stderr=-3)
for f in(d+"/stub.sql",d+"/../supabase/setup.sql"):subprocess.run(P+["-d","e2e","-f",f],check=True,stderr=-3)
X=json.load(open(d+"/../web/contoh.json"));
for c in "unit kategori pengaturan aset rkbmd pengadaan tiket kegiatan periksa rawat polis klaim evaluasi wasdal idle".split():
    S.sql("insert into easet_data(koleksi,id,data) values "+",".join(f"({S.q(c)},{S.q(o['id'])},{S.q(json.dumps(o))})" for o in X[c]),su=1)
A="00000000-0000-0000-0000-000000000001";S.sql(f"insert into auth.users values('{A}','admin');insert into easet_pengguna(id,akun,nama,peran,unit) values('{A}','admin','Admin Uji','admin','sek')",su=1);S.SANDI[A]=("admin@easet.dlhbengkalis.id","awal12345x")
srv=http.server.ThreadingHTTPServer(("127.0.0.1",8124),S.H);threading.Thread(target=srv.serve_forever,daemon=True).start()
LIB="/home/claude/easet/lib/";peta={"xlsx.full":"xlsx.full.min.js","jspdf.umd":"jspdf.umd.min.js","autotable":"jspdf.plugin.autotable.min.js","qrcode":"qrcode.js"}
R=[];ok=lambda n,c:(R.append(bool(c)),print("OK   " if c else "GAGAL",n))
with sync_playwright() as p:
    b=p.chromium.launch(executable_path="/usr/bin/google-chrome");U="http://127.0.0.1:8124/";errs=[]
    def baru():
        cx=b.new_context(viewport=dict(width=1360,height=850),accept_downloads=True);cx.route("**/fonts.g*",lambda r:r.abort())
        cx.route("**/cdnjs.cloudflare.com/**",lambda r:r.fulfill(path=LIB+next(v for k,v in peta.items() if k in r.request.url),headers={"Access-Control-Allow-Origin":"*","Content-Type":"text/javascript"}))
        g=cx.new_page();g.on("pageerror",lambda e:errs.append(str(e)));g.goto(U);g.wait_for_timeout(300);return g
    def masuk(g,a,s):
        g.click("#masuk");g.fill("#f_akun",a);g.fill("#f_sandi",s);g.click("footer >> text=Masuk");g.wait_for_timeout(900)
    simpan=lambda g:(g.click("footer >> text=Simpan"),g.wait_for_timeout(900))
    def ganti(g,l,n):
        g.fill("#f_lama",l);g.fill("#f_baru",n);g.fill("#f_ulang",n);simpan(g);g.wait_for_timeout(1500)
    g=baru();masuk(g,"admin","salah");ok("sandi salah ditolak","salah" in g.inner_text("#fe"));g.evaluate("close()");masuk(g,"admin","awal12345x");ok("wajib ganti sandi","Buat kata sandi baru" in g.inner_text(".dlg h2"));ganti(g,"awal12345x","RahasiaUji99");ok("masuk admin",g.inner_text("main h1").startswith("Selamat"));ok("tanpa pita contoh",g.locator(".warn").count()==0)
    g.evaluate("go('admin')");g.wait_for_timeout(200)
    for a,n,pr,un in(("kadis","Kadis Uji","pengguna","sek"),("sekdis","Sekdis Uji","penatausaha","sek"),("barang","Barang Uji","pengurus","sek"),("mandau","Mandau Uji","pembantu","uptm")):
        g.click("main >> text=Tambah pengguna")
        for k,v in dict(akun=a,sandi="awal12345x",nama=n,jabatan="Uji").items():g.fill("#f_"+k,v)
        for k,v in dict(peran=pr,unit=un,ak="Aktif").items():g.select_option("#f_"+k,v)
        simpan(g)
    ok("4 akun dibuat",g.evaluate("all('pengguna').length")==5)
    W={}
    for a in("kadis","sekdis","barang","mandau"):W[a]=baru();masuk(W[a],a,"awal12345x");ganti(W[a],"awal12345x","RahasiaUji99");ok("masuk "+a,W[a].locator("main h1").count()==1)
    m=W["mandau"];ok("Mandau hanya unitnya",m.evaluate("all('aset').length>0&&all('aset').every(a=>a.unit==='uptm')"))
    m.evaluate("go('pengelolaan')");m.click("main >> text=Buat tiket");m.fill("#f_judul","Usul hapus bulldozer");m.select_option("#f_jb","Penghapusan|Usul penghapusan");m.fill("#f_aset",m.evaluate("asetLabel(all('aset').find(a=>a.nama.startsWith('Bulldozer')))"));m.select_option("#f_prioritas","Tinggi");m.fill("#f_uraian","Uji");simpan(m)
    ok("nomor tiket dari server",m.evaluate("all('tiket').find(t=>t.judul==='Usul hapus bulldozer').no")=="TKT/2026/006")
    def langkah(w,t,n=None):
        w.evaluate("segar()");w.wait_for_timeout(700);w.evaluate("detail('tiket',all('tiket').find(t=>t.judul==='Usul hapus bulldozer').id)");w.click(f"footer >> text={t}");w.wait_for_timeout(80)
        if n:w.fill("#nt",n)
        w.click(f"footer >> text={t}");w.wait_for_timeout(1200)
    langkah(m,"Ajukan");langkah(W["sekdis"],"Verifikasi","lengkap");langkah(W["kadis"],"Setujui");langkah(m,"Catat SK","SK 9/2026")
    ok("aset Dihapus di layar Mandau",m.evaluate("all('aset').find(a=>a.nama.startsWith('Bulldozer')).status")=="Dihapus")
    r=m.evaluate("all('tiket').find(t=>t.judul==='Usul hapus bulldozer').riwayat.map(x=>x.oleh)");ok("riwayat nama asli "+str(r),r==["Mandau Uji","Mandau Uji","Sekdis Uji","Kadis Uji","Mandau Uji"])
    # dua orang mengubah aset yang sama
    x=W["barang"];x.evaluate("go('aset-a001')");g.evaluate("go('aset-a001')");g.wait_for_timeout(300)
    for w in(x,g):w.click("main .acts >> text=Ubah")
    x.fill("#f_lokasi","Lokasi dari Barang");g.fill("#f_lokasi","Lokasi dari Admin");simpan(x);simpan(g);ok("bentrok versi diberitahu","orang lain" in (g.inner_text("#fe") if g.locator("#fe").count() else ""));g.evaluate("close()");ok("data terbaru dimuat",g.evaluate("get('aset','a001').lokasi")=="Lokasi dari Barang")
    x.evaluate("go('aset')");x.click("main >> text=Tambah aset")
    for k,v in dict(nama="Aset Uji",tglPerolehan="2025-01-10",nilai="700000000",lokasi="Pool").items():x.fill("#f_"+k,v)
    for k,v in dict(kategori="angkut",unit="sek",asal="Pembelian",dana="DAK",kondisi="Baik",status="Digunakan").items():x.select_option("#f_"+k,v)
    simpan(x);ok("aset baru, register server","DLH-2025-00071" in x.inner_text("main"));ok("QR",x.locator("#qrbox svg").count()==1)
    open("/tmp/f.png","wb").write(__import__('base64').b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="));x.set_input_files("#up","/tmp/f.png") if x.evaluate("$('#up').dataset.id=all('aset').find(a=>a.nama==='Aset Uji').id") else 0;x.wait_for_timeout(1500);ok("foto terunggah dan tampil",x.evaluate("document.querySelector('img[data-b]')?.naturalWidth")==1)
    ok("riwayat dari server","Admin" in g.inner_text("main") or "Barang Uji" in g.inner_text("main"))
    x.evaluate("put('aset',{...get('aset','a002'),status:'Dihapus'}).catch(()=>{})");x.wait_for_timeout(600);ok("server menolak jalan pintas","tiket" in x.inner_text("#toast"))
    ids=x.evaluate("LAP().map(r=>r.id)")
    for i in ids:
        t=x.evaluate(f"lap='{i}',location.hash='laporan',render(),document.querySelector('main').innerText");assert "undefined" not in t and "NaN" not in t,i
    with x.expect_download() as dl:x.click("main .acts >> text=PDF")
    ok("PDF "+dl.value.suggested_filename,os.path.getsize(dl.value.path())>30000)
    for h in x.evaluate("NAV.map(n=>n[0])"):
        x.evaluate(f"go('{h}')");x.wait_for_timeout(60);t=x.inner_text("main");ok("hal "+h,"undefined" not in t and "NaN" not in t)
    for c in "rkbmd pengadaan kegiatan rawat polis klaim evaluasi wasdal idle unit kategori".split():
        g.evaluate(f"edit('{c}',all('{c}').find(r=>!M['{c}'].lock?.(r)))");simpan(g);e=g.inner_text("#fe") if g.locator("#fe").count() else "";ok("ubah "+c+" "+e,e=="");g.evaluate("close()")
    g.evaluate("go('admin')");g.click(".lnk:has-text('Mandau Uji')");g.click("footer >> text=Ubah");g.select_option("#f_ak","Nonaktif");simpan(g);m.evaluate("SRV.muat().then(r=>window.__n=r.data.length)");m.wait_for_timeout(500);ok("akun nonaktif langsung terkunci",m.evaluate("window.__n")==0)
    x.reload();x.wait_for_timeout(1200);ok("sesi bertahan",x.locator("main h1").count()==1);x.click(".who");x.click("footer >> text=Keluar");x.wait_for_timeout(300);ok("keluar bersih",x.is_visible("#masuk") and x.evaluate("all('aset').length")==0)
    g.evaluate("go('dashboard')");g.wait_for_timeout(200);g.screenshot(path="/tmp/srv.png");print("ERR",errs);b.close()
print(sum(R),"/",len(R))
