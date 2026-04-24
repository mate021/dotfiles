# AMD Hardware Video Acceleration on Fedora
## VA-API for HEVC, H.264, AV1 — Radeon 840M (gfx1152 / RDNA 3.5)

**Tested on:** Fedora 43 · Mesa 25.3.6 · Framework Laptop 13 AMD (Ryzen AI 300)

---

## Mi ez és miért kell?

Az AMD Radeon 840M (és általában az RDNA 3/3.5 GPU-k) alapból nem dekódolnak HEVC-t vagy H.264-et
hardveresen a szabadalmi korlátozások miatt. Az alap Fedora repo-ban lévő `mesa-va-drivers`
csomag nem tartalmazza ezeket a codec-eket.

A `mesa-va-drivers-freeworld` csomag az RPM Fusion **nonfree** tárolóból tartalmazza a teljes
VA-API implementációt, beleértve a compute-alapú HEVC/H.264 hybrid dekódot, amely a Mesa 25.x
radeonsi driverrel teljesen stabil.

**Eredmény:** H.264, HEVC (Main + Main10/HDR), VP9, AV1 — mind hardveresen fut.

---

## Követelmények

- Fedora 40+ (tesztelve: Fedora 43)
- AMD Radeon GPU (RDNA 1–3.5, Vega, GCN 5+)
- RPM Fusion free + nonfree repo

---

## 1. lépés — RPM Fusion engedélyezése

Ha még nincs engedélyezve:

```bash
sudo dnf install -y \
  https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm \
  https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm
```

**Ellenőrzés:**
```bash
dnf repolist | grep rpmfusion
# Várható kimenet: rpmfusion-free és rpmfusion-nonfree sorok
```

---

## 2. lépés — `mesa-va-drivers-freeworld` telepítése

```bash
sudo dnf install -y mesa-va-drivers-freeworld
```

Ez felváltja az alap `mesa-va-drivers` csomagot (vagy mellé települ, az RPM Fusion kezeli a
konfliktust).

**Ellenőrzés:**
```bash
rpm -q mesa-va-drivers mesa-va-drivers-freeworld
# Mindkét sor megjelenik, pl:
# mesa-va-drivers-25.3.6-3.fc43.x86_64
# mesa-va-drivers-freeworld-25.3.6-1.fc43.x86_64
```

---

## 3. lépés — VA-API ellenőrzése

```bash
sudo dnf install -y libva-utils   # ha nincs telepítve
vainfo
```

**Várható kimenet (részlet):**
```
vainfo: Driver version: Mesa Gallium driver 25.x for AMD Radeon 840M (radeonsi, gfx1152, ...)
    VAProfileH264Main               : VAEntrypointVLD       ← HW decode
    VAProfileH264Main               : VAEntrypointEncSlice  ← HW encode
    VAProfileHEVCMain               : VAEntrypointVLD       ← HW decode
    VAProfileHEVCMain10             : VAEntrypointVLD       ← HW decode (4K HDR)
    VAProfileVP9Profile0            : VAEntrypointVLD
    VAProfileAV1Profile0            : VAEntrypointVLD
    VAProfileAV1Profile0            : VAEntrypointEncSlice
```

Ha a `VAProfileH264Main : VAEntrypointVLD` és `VAProfileHEVCMain : VAEntrypointVLD` sorok
megjelennek — a hardveres dekód aktív.

---

## 4. lépés — MPV tesztelés (opcionális)

Az `mpv` automatikusan felismeri és használja a VA-API-t, ha elérhető.

```bash
mpv --hwdec=vaapi <videofájl>
```

Lejátszás közben nyomj `Shift+I`-t kétszer az OSD statisztikák megjelenítéséhez.
A `Video codec:` sorban `h264 (vaapi)` vagy `hevc (vaapi)` értéket kell látni.

**GPU terhelés megfigyelése lejátszás közben:**
```bash
sudo dnf install -y radeontop
radeontop
```

A `Video` vagy `VCN` sor aktivitást mutat HW dekód esetén.

---

## Codec-támogatás összefoglalója

| Codec        | Dekód | Enkód | Megjegyzés               |
|--------------|:-----:|:-----:|--------------------------|
| H.264        | ✅ HW | ✅ HW | Minden profil            |
| HEVC Main    | ✅ HW | ✅ HW | 1080p, 4K                |
| HEVC Main10  | ✅ HW | ✅ HW | 4K HDR, 10-bit (DJI stb) |
| VP9          | ✅ HW | —     | YouTube WebM             |
| AV1          | ✅ HW | ✅ HW | Modern streaming         |
| JPEG         | ✅ HW | —     | Thumbnails               |

---

## Visszaállítás / eltávolítás

```bash
sudo dnf remove mesa-va-drivers-freeworld
sudo dnf install mesa-va-drivers   # alap csomag visszaállítása
```

---

## Megjegyzések

- **Nincs szükség** `RADV_PERFTEST=video_decode` környezeti változóra — a Mesa 25.x-től
  ez automatikusan stabil
- **Nincs szükség** `mpv.conf` módosításra — az mpv auto-detektál
- A `mesa-va-drivers-freeworld` rendszerfrissítéseknél automatikusan frissül a Mesa-val együtt
- Más VA-API-kompatibilis alkalmazások (Kdenlive, Firefox, Chromium) szintén profitálnak ebből
