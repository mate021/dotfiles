# Samsung Buds 2 Pro – A2DP sztereó hang Fedora 43-on

**Probléma:** Csatlakoztatás után csak HSP/HFP (monó) profil érhető el, A2DP (sztereó) hiányzik.  
**Gyökér ok:** Hiányzó `mesa-va-drivers-freeworld` csomag – a VA-API driver nélkül a PipeWire/WirePlumber nem tud A2DP codec tárgyalást végezni AMD GPU-n.  
**Eszközök:** Framework 13 AMD (Ryzen AI 340), Fedora 43, PipeWire + WirePlumber, bluetoothctl  
**Earbuds MAC:** `DC:C4:9C:D8:25:FA` *(cseréld le a saját eszközöd címére)*

---

## Diagnosztika – mi a helyzet most?

```bash
pactl list cards | grep -A 30 "bluez_card"
```

**Ha csak ezt látod, baj van:**
```
Profiles:
  headset-head-unit-cvsd: Headset Head Unit (HSP/HFP, codec CVSD)
  headset-head-unit:      Headset Head Unit (HSP/HFP, codec mSBC)
  # a2dp-sink HIÁNYZIK ← ez a probléma
Active Profile: headset-head-unit
```

**Miért?** Az A2DP codec tárgyaláshoz a Bluetooth stack használja a VA-API réteget. AMD GPU-n a Mesa szabad drivert (`mesa-va-drivers`) az RPM Fusion `freeworld` verziójával kell felváltani, különben a codec negotiation csendben meghiúsul.

---

## 1. lépés – RPM Fusion engedélyezése

Ha még nincs aktív:

```bash
sudo dnf install \
  https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm \
  https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm
```

**Ellenőrzés:**
```bash
dnf repolist | grep rpmfusion
```

---

## 2. lépés – Mesa freeworld VA-API driver telepítése

```bash
sudo dnf swap mesa-va-drivers mesa-va-drivers-freeworld
```

> **`dnf swap`**: egyszerre cseréli le az egyik csomagot a másikra, ütközés nélkül. A `mesa-va-drivers` (Fedora alap repo) helyére kerül a `mesa-va-drivers-freeworld` (RPM Fusion), ami AMD-en teljes codec támogatást ad.

**Ellenőrzés:**
```bash
rpm -q mesa-va-drivers-freeworld
# Várható: mesa-va-drivers-freeworld-XX.X.X-X.fcXX.x86_64
```

---

## 3. lépés – Bluetooth codec csomagok

```bash
sudo dnf install pipewire-codec-aptx libfreeaptx
```

**Mik ezek?**
- `pipewire-codec-aptx` – aptX codec támogatás PipeWire-hez
- `libfreeaptx` – nyílt aptX implementáció

**Meglévő PipeWire csomagok ellenőrzése:**
```bash
rpm -qa | grep -E "^pipewire|^wireplumber"
```

Legalább ezeknek kell lenniük:
```
pipewire
pipewire-alsa
pipewire-pulseaudio
wireplumber
```

---

## 4. lépés – Audio stack újraindítása

```bash
systemctl --user restart pipewire pipewire-pulse wireplumber
```

**Állapot ellenőrzés:**
```bash
systemctl --user status pipewire wireplumber
```

---

## 5. lépés – Earbuds újrapárosítása

A meglévő párosítás "régi" codec tárgyalással jött létre → el kell távolítani és újra párosítani.

```bash
bluetoothctl
```

A `bluetoothctl` promptban:
```
disconnect DC:C4:9C:D8:25:FA
remove DC:C4:9C:D8:25:FA
scan on
```

Várd meg, amíg megjelenik: `[NEW] Device DC:C4:9C:D8:25:FA Máté's Buds2 Pro`

```
pair DC:C4:9C:D8:25:FA
trust DC:C4:9C:D8:25:FA
connect DC:C4:9C:D8:25:FA
exit
```

---

## 6. lépés – Ellenőrzés

```bash
pactl list cards | grep -A 30 "bluez_card.DC_C4_9C_D8_25_FA"
```

**Helyes kimenet:**
```
Profiles:
  a2dp-sink:     High Fidelity Playback (A2DP Sink, codec SBC)   ← megjelent!
  a2dp-sink-aac: High Fidelity Playback (A2DP Sink, codec AAC)
  headset-head-unit: Headset Head Unit (HSP/HFP)
Active Profile: a2dp-sink
```

Ha az `a2dp-sink` megjelent, de nem aktív, váltás manuálisan:
```bash
pactl set-card-profile bluez_card.DC_C4_9C_D8_25_FA a2dp-sink
```

**Sztereó teszt:**
```bash
speaker-test -t wav -c 2
# Hallani kell: "front left" ... "front right" felváltva
# Ctrl+C a leállításhoz
```

---

## Opcionális – A2DP rögzítése WirePlumber konfiggal

Ha újracsatlakozáskor visszavált HSP/HFP-re:

```bash
mkdir -p ~/.config/wireplumber/bluetooth.lua.d
cat > ~/.config/wireplumber/bluetooth.lua.d/51-samsung-buds.lua << 'EOF'
-- Samsung Buds 2 Pro: force A2DP, disable HSP/HFP auto-switch
bluez_monitor.rules = {
  {
    matches = {
      {
        { "device.name", "matches", "bluez_card.DC_C4_9C_D8_25_FA" },
      },
    },
    apply_properties = {
      ["bluez5.auto-connect"]  = "[ a2dp_sink ]",
      ["bluez5.hw-volume"]     = "[ a2dp_sink ]",
    },
  },
}
EOF
```

```bash
systemctl --user restart wireplumber
```

**Mit csinál ez?** A WirePlumber csak `a2dp_sink`-et engedélyez auto-connecthez ennél az eszköznél, HSP/HFP-re nem vált automatikusan (pl. ha egy app mikrofont kér).

**Visszavonás:**
```bash
rm ~/.config/wireplumber/bluetooth.lua.d/51-samsung-buds.lua
systemctl --user restart wireplumber
```

---

## Gyors összefoglaló (fresh install esetén)

```bash
# 1. RPM Fusion (ha nincs)
sudo dnf install https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm

# 2. Mesa freeworld swap
sudo dnf swap mesa-va-drivers mesa-va-drivers-freeworld

# 3. Codec csomagok
sudo dnf install pipewire-codec-aptx libfreeaptx

# 4. Audio stack restart
systemctl --user restart pipewire pipewire-pulse wireplumber

# 5. Earbuds eltávolítása és újrapárosítása (bluetoothctl)
```

---

## Hibakeresés – ha még mindig nem jelenik meg A2DP

```bash
# WirePlumber logok a codec tárgyaláshoz
journalctl --user -u wireplumber -n 100 --no-pager | grep -iE "a2dp|bluetooth|DC:C4:9C"

# Bluetooth kernel modul újratöltése
sudo modprobe -r btusb && sudo modprobe btusb
sudo systemctl restart bluetooth
systemctl --user restart pipewire pipewire-pulse wireplumber
```
