### 150% Fractional Scaling – Framework 13 AMD + Fedora 43 + GNOME 49

## Probléma

A GNOME a natív `2256x1504` felbontáson csak `100%`, `133%`, `200%`, `266%` scale értékeket kínál.
A `150%` azért hiányzik, mert `1504 / 1.5 = 1002.6` — nem egész szám, a Mutter kizárja.

## Megoldás logikája

Egy egyedi `2160x1440` felbontást adunk a kernelnek kernel paraméteren keresztül.
Ennél a felbontásnál `1440 / 1.5 = 960` és `2160 / 1.5 = 1440` — mindkettő egész szám,
a Mutter elfogadja, és megjelenik az `1.5` (150%) scale opció.

---

## 1. lépés – Fractional scaling engedélyezése Mutterben

```bash
gsettings set org.gnome.mutter experimental-features \
  "['scale-monitor-framebuffer', 'xwayland-native-scaling']"
```

**Ellenőrzés:**
```bash
gsettings get org.gnome.mutter experimental-features
# Várt kimenet: ['scale-monitor-framebuffer', 'xwayland-native-scaling']
```

> `scale-monitor-framebuffer`: framebuffer szintű fractional scaling Wayland alatt  
> `xwayland-native-scaling`: XWayland alkalmazások natív skálázása (élesebb megjelenítés)

---

## 2. lépés – Kernel cmdline frissítése

A `/etc/kernel/cmdline` fájlba kerül a paraméter — ez biztosítja, hogy új kernel telepítésekor
automatikusan bekerüljön az új boot entry-be.

```bash
sudo sed -i 's/$/ video=eDP-1:2160x1440@60/' /etc/kernel/cmdline
```

**Ellenőrzés:**
```bash
cat /etc/kernel/cmdline
# Várható végén: ... loglevel=1 video=eDP-1:2160x1440@60
```

---

## 3. lépés – Aktuális boot entry frissítése

A GRUB BLS rendszer a `/boot/loader/entries/*.conf` fájlokat használja.
Az aktuális kernel conf fájlját kézzel kell frissíteni (az `/etc/kernel/cmdline` csak
új kernel telepítésekor kerül be automatikusan).

Keresd meg az aktuális kernel conf fájlját:
```bash
sudo ls /boot/loader/entries/
```

A futó kernelhez tartozó fájlba add hozzá a paramétert:
```bash
sudo sed -i 's/\$tuned_params/\$tuned_params video=eDP-1:2160x1440@60/' \
  /boot/loader/entries/<UUID>-<kernel-verzió>.conf
```

> A `<UUID>-<kernel-verzió>` helyére a saját fájlneved kerül,
> pl. `7c83cc95c7be4b2782b560bedb3e2d9e-6.19.12-200.fc43.x86_64.conf`

**Ellenőrzés:**
```bash
sudo grep options /boot/loader/entries/<UUID>-<kernel-verzió>.conf
# Az options sor végén meg kell jelennie: video=eDP-1:2160x1440@60
```

---

## 4. lépés – Reboot

```bash
sudo reboot
```

---

## 5. lépés – Ellenőrzés reboot után

Győződj meg róla hogy a kernel paraméter aktív:
```bash
cat /proc/cmdline | grep video
```

Ellenőrizd hogy a Mutter felvette-e az új felbontást:
```bash
gdbus call --session \
  --dest org.gnome.Mutter.DisplayConfig \
  --object-path /org/gnome/Mutter/DisplayConfig \
  --method org.gnome.Mutter.DisplayConfig.GetCurrentState 2>&1 \
  | grep -o '[0-9]*x[0-9]*@[0-9]*\.[0-9]*'
```

A listában meg kell jelennie: `2160x1440@60.007`

---

## 6. lépés – Scale beállítása GNOME-ban

**Settings → Displays → Scale → válaszd a `2160x1440` felbontást → állítsd `150%`-ra → Apply**

---

## Visszaállítás

Ha vissza szeretnél térni az eredeti állapothoz:

```bash
# Kernel cmdline visszaállítása
sudo sed -i 's/ video=eDP-1:2160x1440@60//' /etc/kernel/cmdline

# Boot entry visszaállítása
sudo sed -i 's/ video=eDP-1:2160x1440@60//' \
  /boot/loader/entries/<UUID>-<kernel-verzió>.conf

# Mutter experimental features törlése (opcionális)
gsettings reset org.gnome.mutter experimental-features

sudo reboot
```

---

## Megjegyzések

| Felbontás | Scale | Logikai pixel | Arány |
|-----------|-------|---------------|-------|
| 2256×1504 | 1.333 | 1692×1128 | 3:2 ✓ |
| 2256×1504 | 1.500 | 1504×1002.6 | — ✗ (nem egész) |
| 2160×1440 | 1.500 | 1440×960 | 3:2 ✓ |

- A `2160x1440` egyedi mód — a panel EDID-je nem tartalmazza, de a kernel `video=` paramétere
  force-olja a KMS driverbe, amit a Mutter felvesz elérhető módként.
- A `text-scaling-factor` maradjon `1.0` — a 150% scale mellett nincs szükség külön font scaling-re:
  ```bash
  gsettings set org.gnome.desktop.interface text-scaling-factor 1.0
  ```
- Új kernel telepítésekor az `/etc/kernel/cmdline` alapján automatikusan bekerül a `video=` paraméter
  az új boot entry-be — nincs szükség manuális ismétlésre.
